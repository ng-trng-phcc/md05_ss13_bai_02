package com.rikkei.banking.transaction;

import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.Set;
import java.util.stream.Collectors;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.actuate.endpoint.web.WebEndpointsSupplier;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.core.env.Environment;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

import static org.assertj.core.api.Assertions.assertThat;

/** Tests the unchanged application through real sockets. No mock upstream exists. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = {"server.address=127.0.0.1", "management.prometheus.metrics.export.enabled=true"})
class OfflineMonitoringTests {

    @LocalServerPort
    int port;

    @Autowired
    WebEndpointsSupplier endpoints;

    @Autowired
    Environment environment;

    @DynamicPropertySource
    static void closedUpstream(DynamicPropertyRegistry registry) throws Exception {
        // Obtain a free loopback port and close it: no stub server and no fake success.
        int closedPort;
        try (ServerSocket socket = new ServerSocket(0, 1, InetAddress.getLoopbackAddress())) {
            closedPort = socket.getLocalPort();
        }
        registry.add("account-service.base-url", () -> "http://127.0.0.1:" + closedPort);
    }

    HttpResponse<String> request(String method, String path, String body) throws Exception {
        var builder = HttpRequest.newBuilder(URI.create("http://127.0.0.1:" + port + path))
                .header("Content-Type", "application/json")
                .header("X-Request-ID", "ss13-offline-test");
        builder.method(method, body == null ? HttpRequest.BodyPublishers.noBody()
                : HttpRequest.BodyPublishers.ofString(body));
        return HttpClient.newHttpClient().send(builder.build(), HttpResponse.BodyHandlers.ofString());
    }

    @Test
    void realRequestValidationIsPreserved() throws Exception {
        var missing = request("POST", "/api/transactions/transfer", "{}");
        assertThat(missing.statusCode()).isEqualTo(400);
        assertThat(missing.body()).contains("is required", "ss13-offline-test");
        for (String amount : new String[]{"0", "-1"}) {
            var response = request("POST", "/api/transactions/transfer",
                    "{\"sourceAccountId\":1,\"destinationAccountId\":2,\"amount\":" + amount + "}");
            assertThat(response.statusCode()).isEqualTo(400);
            assertThat(response.body()).contains("greater than zero");
        }
        var same = request("POST", "/api/transactions/transfer",
                "{\"sourceAccountId\":1,\"destinationAccountId\":1,\"amount\":10}");
        assertThat(same.statusCode()).isEqualTo(400);
        assertThat(same.body()).contains("must differ");
    }

    @Test
    void realUnavailableUpstreamIs503NotManufacturedSuccess() throws Exception {
        var response = request("POST", "/api/transactions/transfer",
                "{\"sourceAccountId\":1,\"destinationAccountId\":2,\"amount\":10}");
        assertThat(response.statusCode()).isEqualTo(503);
        assertThat(response.body()).contains("account-service is unavailable");
    }

    @Test
    void healthHidesDetailsAndRegistryExportsRealJvmMetrics() throws Exception {
        var health = request("GET", "/actuator/health", null);
        assertThat(health.statusCode()).isEqualTo(200);
        assertThat(health.body()).contains("\"status\":\"UP\"").doesNotContain("details", "components");
        var metrics = request("GET", "/actuator/prometheus", null);
        assertThat(metrics.statusCode()).isEqualTo(200);
        assertThat(metrics.headers().firstValue("Content-Type").orElseThrow()).contains("text/plain");
        assertThat(metrics.body()).contains("# HELP jvm_memory_used_bytes", "# TYPE jvm_memory_used_bytes gauge");
    }

    @Test
    void onlyIntendedEndpointsExistAndShutdownPostCannotStopApp() throws Exception {
        Set<String> exposed = endpoints.getEndpoints().stream()
                .map(endpoint -> endpoint.getEndpointId().toString()).collect(Collectors.toSet());
        assertThat(exposed).containsExactlyInAnyOrder("health", "prometheus");
        assertThat(environment.getProperty("management.endpoint.env.access")).isEqualTo("none");
        assertThat(environment.getProperty("management.endpoint.shutdown.access")).isEqualTo("none");
        assertThat(environment.getProperty("management.endpoints.jmx.exposure.exclude")).isEqualTo("*");
        for (String id : new String[]{"env", "beans", "configprops", "mappings", "info", "metrics", "heapdump"}) {
            assertThat(request("GET", "/actuator/" + id, null).statusCode()).as(id).isEqualTo(404);
        }
        var discovery = request("GET", "/actuator", null);
        assertThat(discovery.body()).contains("prometheus").doesNotContain("shutdown", "configprops");
        // POST only after mapping and effective configuration checks above.
        assertThat(request("POST", "/actuator/shutdown", "{}").statusCode()).isEqualTo(404);
        assertThat(request("GET", "/actuator/health", null).statusCode()).isEqualTo(200);
    }
}
