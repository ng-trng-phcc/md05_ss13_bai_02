#!/usr/bin/env python3
"""Assert live HTTP results, mappings policy and a real Prometheus scrape."""
import json
import sys
import urllib.error
import urllib.parse
import urllib.request

base = sys.argv[1] if len(sys.argv) > 1 else 'http://172.17.0.1:8082'
prom = sys.argv[2] if len(sys.argv) > 2 else 'http://127.0.0.1:9092'
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def get(url, method='GET'):
    try:
        response = opener.open(urllib.request.Request(url, method=method), timeout=15)
    except urllib.error.HTTPError as error:
        response = error
    with response:
        return response.code, dict(response.headers), response.read().decode()


status, headers, body = get(base + '/actuator/health')
assert status == 200 and json.loads(body)['status'] == 'UP', body
assert 'details' not in body and 'components' not in body, body
print('health:', status, body)
status, headers, body = get(base + '/actuator/prometheus')
assert status == 200 and '# TYPE jvm_memory_used_bytes gauge' in body, body[:200]
assert 'text/plain' in headers.get('Content-Type', ''), headers
print('prometheus:', status, headers['Content-Type'])
print('\n'.join(line for line in body.splitlines() if line.startswith('jvm_memory_used_bytes')))
status, _, body = get(base + '/actuator')
assert status == 200
links = set(json.loads(body)['_links'])
assert links == {'self', 'health', 'health-path', 'prometheus'}, links
print('discovery links:', sorted(links))
for endpoint in ['env', 'beans', 'configprops', 'mappings', 'info', 'metrics', 'heapdump']:
    # HEAD for heapdump: avoid ever downloading a dump even if misconfigured.
    method = 'HEAD' if endpoint == 'heapdump' else 'GET'
    status, _, body = get(base + '/actuator/' + endpoint, method)
    assert status == 404, (endpoint, status)
    print(method, '/actuator/' + endpoint, '->', status)
# Run only after test-suite mapping checks and effective JAR config review:
# management.endpoint.shutdown.access=none, web excludes shutdown.
status, _, body = get(base + '/actuator/shutdown', 'POST')
assert status == 404, (status, body)
print('POST /actuator/shutdown ->', status)
status, _, body = get(base + '/actuator/health')
assert status == 200 and json.loads(body)['status'] == 'UP'
print('health AFTER controlled POST:', status, body)


def query(expression):
    status, _, body = get(prom + '/api/v1/query?' + urllib.parse.urlencode({'query': expression}))
    assert status == 200, body
    result = json.loads(body)['data']['result']
    assert result, (expression, body)
    print(expression, '=>', json.dumps(result))
    return result


status, _, body = get(prom + '/api/v1/targets')
targets = [target for target in json.loads(body)['data']['activeTargets']
           if target['labels'].get('job') == 'backend-actuator']
assert len(targets) == 1, targets
target = targets[0]
assert target['health'] == 'up' and target['lastError'] == '', target
assert target['scrapeUrl'] == 'http://host.docker.internal:8082/actuator/prometheus', target
print('TARGET:', json.dumps(target))
assert len(result := query('up{job="backend-actuator"}')) == 1
assert float(result[0]['value'][1]) == 1
assert float(query('scrape_samples_scraped{job="backend-actuator"}')[0]['value'][1]) > 0
assert len(query('jvm_memory_used_bytes{job="backend-actuator"}')) > 0
assert any(float(s['value'][1]) > 0 for s in query(
    'http_server_requests_seconds_count{job="backend-actuator",uri="/api/transactions/transfer"}'))
print('PASS: live metrics, security checks and real scrape verified; successful transfer NOT TESTED.')
