#!/usr/bin/env python3
"""Real HTTP requests only: no mock account-service, no successful transfer claim."""
import json
import sys
import urllib.error
import urllib.request

base = sys.argv[1].rstrip('/') if len(sys.argv) > 1 else 'http://172.17.0.1:8082'
opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
cases = [
    ('missing fields', {}, 400, 'required'),
    ('negative amount', {'sourceAccountId': 1, 'destinationAccountId': 2, 'amount': -1}, 400, 'greater than zero'),
    ('zero amount', {'sourceAccountId': 1, 'destinationAccountId': 2, 'amount': 0}, 400, 'greater than zero'),
    ('same accounts', {'sourceAccountId': 1, 'destinationAccountId': 1, 'amount': 10}, 400, 'must differ'),
    ('closed upstream', {'sourceAccountId': 1, 'destinationAccountId': 2, 'amount': 10}, 503, 'account-service is unavailable'),
]
for name, payload, expected, message in cases:
    request = urllib.request.Request(base + '/api/transactions/transfer',
        data=json.dumps(payload).encode(), headers={
            'Content-Type': 'application/json', 'X-Request-ID': 'ss13-bai02-' + name.replace(' ', '-')})
    try:
        response = opener.open(request, timeout=10)
    except urllib.error.HTTPError as error:
        response = error
    with response:
        body = json.load(response)
        assert response.code == expected, (name, response.code, body)
        assert message in body['message'], (name, body)
        assert body['requestId'] == 'ss13-bai02-' + name.replace(' ', '-'), body
        print(f'PASS {name}: HTTP {response.code}; {body["message"]}; requestId={body["requestId"]}')
print('5/5 offline cases passed. Successful account verification NOT TESTED.')
