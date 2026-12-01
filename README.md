# MD05 · SS13 · Bài 02 — Spring Boot Actuator & Prometheus

**Kết quả:** Gradle build thành công, 4 integration tests đạt; metrics thật được
Prometheus scrape (`up=1`); endpoint nhạy cảm không được expose. Hạ tầng Bài 01
được giữ nguyên. Runtime tạm của Bài 02 đã dừng sau khi thu bằng chứng.

## 1. Nguồn và phạm vi được phê duyệt

- Repository gốc: <https://github.com/ng-trng-phcc/md05_ss06_bai_04>
- Commit: **`39e09fe56035123c9c8e922a8226ef36dfc46c59`** (local = GitHub).
- Thư mục được sao chép: `transaction-service/`; đưa nội dung lên root repo mới.
- Giữ **Java 21, Spring Boot 4.1.0, Gradle Wrapper 9.5.1** và dependency-management
  plugin 1.1.7. Không dùng Maven, không sao chép `.git`, account-service hay database.
- 16 Java source files nghiệp vụ, wrapper và settings được so sánh byte-for-byte;
  hash tại [`docs/source-integrity.json`](docs/source-integrity.json). Repo gốc sạch.
- Có sẵn: Spring Web, Validation, **Actuator**; không có Prometheus registry,
  Spring Security, database dependency hoặc test source trong service này.

Kiến trúc gốc: `POST /api/transactions/transfer` → validate request →
`AccountServiceClient` gọi account-service qua RestTemplate (connect/read timeout).
Luồng thành công cần account-service → PostgreSQL. Theo phê duyệt **Option 2**,
bài này chỉ kiểm tra validation và upstream-unavailable bằng request HTTP thật.
**Xác minh tài khoản thành công không nằm trong phạm vi và KHÔNG được kiểm thử.**
Không khởi động database/service cũ, không dựng mock, không sửa nghiệp vụ để tạo 200.

## 2. Trước và sau thay đổi

| Nội dung | Baseline thật | Sau tích hợp |
|---|---|---|
| `./gradlew clean test bootJar` | BUILD SUCCESSFUL; `test NO-SOURCE` | BUILD SUCCESSFUL; 4 tests, 0 lỗi/fail/skip |
| Actuator | Đã có sẵn | Giữ nguyên dependency, không khai báo trùng |
| Web exposure | `health,info` | `health,prometheus`; exclude `env,shutdown` |
| Health | 200 UP, có chi tiết disk/components | 200 UP, không details/components |
| `/actuator/prometheus` | **404** (registry thiếu và chưa expose) | **200**, text exposition thật |
| Offline business checks | 4 trường hợp 400 + upstream 503 | Cùng kết quả, correlation ID được giữ |

Cấu hình, build.gradle, dependency tree và kết quả baseline:
[`docs/baseline/`](docs/baseline/). Log sau thay đổi:
[`docs/verification/`](docs/verification/).

## 3. Gradle, Actuator và bẫy thiếu registry

Dependency có sẵn được **giữ lại**:

```groovy
implementation 'org.springframework.boot:spring-boot-starter-actuator'
```

Thêm registry, dùng BOM của Spring Boot, không gán Micrometer version tùy ý:

```groovy
runtimeOnly 'io.micrometer:micrometer-registry-prometheus'
```

Gradle `dependencyInsight --configuration runtimeClasspath` xác nhận
**`micrometer-registry-prometheus:1.17.0`**. Thêm starter-test và JUnit launcher
ở test scope để kiểm tra HTTP thật, mappings, metrics và shutdown policy.

**Bẫy dependency:** Actuator cung cấp management endpoints và tích hợp metrics.
Endpoint tổng quát `/actuator/metrics`, **nếu được expose**, trả **JSON** để tra
cứu meter. `micrometer-registry-prometheus` cung cấp registry/exporter cần cho
`/actuator/prometheus`; nếu thiếu registry, endpoint này thường **không tồn tại**,
không phải tự chuyển sang trả JSON. Cần cả dependency registry **và** exposure
đúng để có Prometheus/OpenMetrics exposition. Cấu hình cuối không expose `metrics`.

## 4. `application.yml` cuối cùng

Giữ nguyên name, default port, upstream settings, timeout và logging; script chạy
ghi đè port thành **8082**, bind **172.17.0.1**, upstream thành cổng đóng
`http://127.0.0.1:18082`. Không sửa default nghiệp vụ của source.

```yaml
spring:
  application:
    name: transaction-service
  main:
    banner-mode: "off"

server:
  port: ${SERVER_PORT:8081}

account-service:
  base-url: ${ACCOUNT_SERVICE_BASE_URL:http://account-service:8080}
  connect-timeout-ms: ${ACCOUNT_SERVICE_CONNECT_TIMEOUT_MS:2000}
  read-timeout-ms: ${ACCOUNT_SERVICE_READ_TIMEOUT_MS:3000}

management:
  endpoints:
    web:
      exposure:
        include: health,prometheus
        exclude: env,shutdown
    jmx:
      exposure:
        exclude: '*'
  endpoint:
    health:
      show-details: never
    env:
      access: none
    shutdown:
      access: none

logging:
  pattern:
    console: "%d{yyyy-MM-dd HH:mm:ss.SSS} %-5level [requestId=%X{requestId:-none}] %logger{36} - %msg%n"
  level:
    com.rikkei.banking.transaction: INFO
```

`env.access`/`shutdown.access` được xác minh trong metadata **Spring Boot 4.1.0**;
không trộn các property `enabled` cũ. `exclude: '*'` chỉ ở **JMX exclusion**,
không phải wildcard web exposure. JMX mặc định disabled; exclusion phòng ngừa
expose Actuator qua JMX nếu bật sau này. Không có SecurityFilterChain trong source;
không thêm auth giả, không disable Spring Security/CSRF. Giới hạn truy cập ở bind
address + UFW; cách triển khai này không được mở trực tiếp ra Internet.

## 5. Ma trận kiểm thử runtime (Ubuntu guest)

Base URL thật: **`http://172.17.0.1:8082`**, không dùng localhost vì app chỉ bind
Docker-host gateway. Chạy native user `deploy`, PID kiểm chứng **8449**.

| Request | Kết quả thực tế |
|---|---|
| POST transfer `{}` | 400, required-field validation |
| POST transfer amount -1 / 0 | 400, `amount must be greater than zero` |
| POST transfer cùng account | 400, `must differ` |
| POST transfer hợp lệ về input, upstream không chạy | 503, `account-service is unavailable` |
| GET `/actuator/health` | 200, JSON `status=UP`, không chi tiết nhạy cảm |
| GET `/actuator/prometheus` | 200, `text/plain;version=0.0.4;charset=utf-8` |
| GET `/actuator` | Chỉ links self, health, health-path, prometheus |
| GET `/actuator/env`, beans, configprops, mappings, info, metrics | **404** |
| HEAD `/actuator/heapdump` | **404**; không tải heap dump |
| POST `/actuator/shutdown` | **404**, sau khi kiểm tra config + mappings |
| Health sau shutdown POST | **200 UP**, process vẫn sống |

4 integration tests mới dùng server thật trên random port và upstream loopback
đóng, không mock. Có test kiểm tra `WebEndpointsSupplier` chỉ chứa health/prometheus
trước khi gửi POST shutdown. Không có test cũ bị bỏ qua.

Metric thật được quan sát: `jvm_memory_used_bytes` (8 series),
`jvm_memory_max_bytes`, `process_cpu_usage`, `system_cpu_usage`,
`jvm_threads_live_threads`, `http_server_requests_seconds_count`.
Request validation và upstream 503 tạo HTTP counters đúng, không tạo fake metrics
hoặc artificial load. Snapshot cuối được lưu trong log; số counter thay đổi theo
request thật (18 response 400 và 2 response 503 trong lần scrape đã ghi).

## 6. Prometheus độc lập và bảo toàn Bài 01

```
openSUSE / browser → SSH localhost:9092 → guest 127.0.0.1:9092
                                             ↓
prom/prometheus:v3.16.0 (bridge 172.19.0.0/16, container 172.19.0.2)
       → host.docker.internal:8082 → 172.17.0.1:8082 (native Java)

Bài 01: native :8080 + Prometheus 127.0.0.1:9090 + data volume: giữ nguyên.
```

Job trong [`monitoring/prometheus-job.yml`](monitoring/prometheus-job.yml):

```yaml
job_name: 'backend-actuator'
metrics_path: '/actuator/prometheus'
static_configs:
  - targets: ['host.docker.internal:8082']
```

Container cấu hình `extra_hosts: host.docker.internal:host-gateway`; thực tế
resolve **172.17.0.1**. `promtool` SUCCESS. Ban đầu bị timeout vì UFW chặn INPUT
8082; thêm **tạm** rule chỉ cho bridge `br-3aa30601ef49`, source `172.19.0.0/16`,
destination `172.17.0.1`, TCP 8082. Không allow 8082 từ mọi nguồn, không sửa
`SS10_UFW_DOCKER`. Rule đã xóa sau kiểm tra, firewall before/after giống nhau.

Kết quả HTTP API và Prometheus UI thật:

- target `http://host.docker.internal:8082/actuator/prometheus`: **UP**, lastError rỗng.
- `up{job="backend-actuator"}` = **1**.
- `scrape_samples_scraped{job="backend-actuator"}` = **121** ở snapshot cuối
  (lần đầu 106, tăng khi thêm HTTP metric series).
- `jvm_memory_used_bytes{job="backend-actuator"}`: **8 series**, giá trị JVM thật.
- HTTP counters cho `/api/transactions/transfer`: đã query thành công.

## 7. Build, chạy lại và dọn runtime

Host đã có JDK 21.0.13.1, guest có headless JRE 21.0.13.1; không cài thêm package.
Gradle Wrapper tải distribution 9.5.1; không cài system Gradle trong VM.

```bash
# HOST — build, test, kiểm tra dependency
./gradlew --no-daemon --max-workers=2 clean test bootJar
./gradlew dependencyInsight --dependency micrometer-registry-prometheus --configuration runtimeClasspath
ssh rikkei-deploy 'mkdir -p /home/deploy/ss13-bai-02/{scripts,monitoring}'
scp build/libs/transaction-service.jar rikkei-deploy:/home/deploy/ss13-bai-02/
scp scripts/*.sh scripts/*.py rikkei-deploy:/home/deploy/ss13-bai-02/scripts/
scp monitoring/* rikkei-deploy:/home/deploy/ss13-bai-02/monitoring/
ssh rikkei-deploy /home/deploy/ss13-bai-02/scripts/start-backend.sh
ssh rikkei-deploy 'python3 /home/deploy/ss13-bai-02/scripts/offline-business-tests.py'

# GUEST (deploy) — chỉ monitoring stack Bài 02
cd /home/deploy/ss13-bai-02/monitoring
docker compose up -d
docker exec ss13-bai02-prometheus-test promtool check config /etc/prometheus/prometheus.yml
NET_ID=$(docker network inspect ss13-bai02-monitoring_default --format '{{.Id}}')
BRIDGE="br-${NET_ID:0:12}"
SUBNET=$(docker network inspect ss13-bai02-monitoring_default --format '{{(index .IPAM.Config 0).Subnet}}')
printf 'Bridge=%s Subnet=%s\n' "$BRIDGE" "$SUBNET"
```

Nếu UFW chặn, từ **admin guest shell** (`ssh rikkei-staging`) dùng bridge/subnet
**vừa kiểm tra** ở trên, không hardcode subnet cho lần chạy mới:

```bash
sudo ufw allow in on "$BRIDGE" from "$SUBNET" to 172.17.0.1 port 8082 proto tcp comment 'ss13-bai02-temporary-scrape'
```

```bash
# HOST — tunnel quản lý riêng, không ảnh hưởng tunnel Bài 01
ssh -M -S /tmp/opencode/ss13-bai02/tunnel.sock -fNT \
  -o ExitOnForwardFailure=yes -L 127.0.0.1:9092:127.0.0.1:9092 rikkei-deploy
# UI: http://localhost:9092/targets
# GUEST, sau ít nhất một lần scrape thật
python3 /home/deploy/ss13-bai-02/scripts/verify.py

# DỌN: dừng đúng backend Bài 02, xóa đúng rule và stack tạm
/home/deploy/ss13-bai-02/scripts/stop-backend.sh
# admin guest, dùng đúng BRIDGE/SUBNET của phiên kiểm thử:
sudo ufw --force delete allow in on "$BRIDGE" from "$SUBNET" to 172.17.0.1 port 8082 proto tcp
# deploy guest:
cd /home/deploy/ss13-bai-02/monitoring && docker compose down --volumes
# HOST:
ssh -S /tmp/opencode/ss13-bai02/tunnel.sock -O exit rikkei-deploy
```

Start/stop dùng PID file + xác minh exact JAR trong `/proc`, không pkill chung.
Heap giới hạn 256 MiB để giữ tài nguyên VM. Dockerfile gốc được giữ để bảo toàn
source nhưng **không dùng** trong bài này: backend được chạy native.

## 8. Bằng chứng

Ảnh chụp thật bằng `grim`, workspace **8**, Kitty / VS Code / Firefox; không
chỉnh sửa ảnh, không OpenCode/credentials. PNG 2560×1440 đã verify giải mã và
đọc lại; hash trong [`SHA256SUMS`](homework/session_13/exercise_02/SHA256SUMS).

![Gradle dependencies](homework/session_13/exercise_02/01_gradle_dependencies.png)
![Actuator configuration](homework/session_13/exercise_02/02_actuator_configuration.png)
![Health and offline validation](homework/session_13/exercise_02/03_health_endpoint.png)
![Prometheus text metrics](homework/session_13/exercise_02/04_prometheus_metrics.png)
![Sensitive endpoints blocked](homework/session_13/exercise_02/05_sensitive_endpoints_blocked.png)
![Prometheus up equals 1](homework/session_13/exercise_02/06_prometheus_target_up.png)

Lệnh thật theo thời gian, phân biệt HOST/GUEST/CONTAINER:
[`linux_commands.txt`](homework/session_13/exercise_02/linux_commands.txt).

## 9. Trạng thái cuối và giới hạn

- VM vẫn running; UFW active và policy cũ được phục hồi hoàn toàn; SSH hardening
  không thay đổi. Không mở public port, không Grafana/Alertmanager hay database.
- Bài 01 PID 3674, Prometheus :9090, cấu hình và volume giữ nguyên, target **UP**.
- Bài 02 PID 8449 đã dừng; container/network/tunnel/rule và anonymous TSDB volume
  tạm đã xóa. Dùng `down --volumes` để lần tái hiện không để lại volume tạm.
- JAR giữ ngoài Git tại `build/libs/transaction-service.jar` trên host và
  `/home/deploy/ss13-bai-02/transaction-service.jar` trên guest.
- Successful account verification **không kiểm thử theo phạm vi đã phê duyệt**;
  timeout/404 upstream/success flow cũng không được tuyên bố kiểm thử runtime.
- Không cần thao tác thủ công để hoàn tất bài; chỉ chạy lại nếu muốn tái hiện.
