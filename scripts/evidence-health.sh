#!/usr/bin/env bash
sleep 3
clear
echo '$ ssh rikkei-deploy "curl -i http://172.17.0.1:8082/actuator/health"'
ssh rikkei-deploy 'curl --noproxy "*" -sS -i http://172.17.0.1:8082/actuator/health'
echo; echo
echo '$ ssh rikkei-deploy "python3 /home/deploy/ss13-bai-02/scripts/offline-business-tests.py"'
ssh rikkei-deploy 'python3 /home/deploy/ss13-bai-02/scripts/offline-business-tests.py'
echo; echo '$ ssh rikkei-deploy "ss -ltnp ..."'
ssh rikkei-deploy 'ss -ltnp "( sport = :8080 or sport = :8082 )"'
