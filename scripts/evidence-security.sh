#!/usr/bin/env bash
sleep 3
clear
echo '$ grep -A 17 "management:" src/main/resources/application.yml'
sed -n '/^management:/,/^logging:/p' /home/white_ember/DevOps-Lab/md05_ss13_bai_02/src/main/resources/application.yml
echo '# Effective configuration and test-suite mappings verified before shutdown POST.'
echo '$ ssh rikkei-deploy "curl ... /actuator/env; curl -X POST ... /actuator/shutdown"'
ssh rikkei-deploy 'for path in env beans configprops mappings; do curl --noproxy "*" -sS -o /dev/null -w "GET /actuator/$path -> HTTP %{http_code}\n" "http://172.17.0.1:8082/actuator/$path"; done; curl --noproxy "*" -X POST -sS -o /dev/null -w "POST /actuator/shutdown -> HTTP %{http_code}\n" http://172.17.0.1:8082/actuator/shutdown; echo "GET /actuator/health AFTER shutdown POST:"; curl --noproxy "*" -sS -i http://172.17.0.1:8082/actuator/health; echo; ps -o pid,user,args -p "$(cat /home/deploy/ss13-bai-02/backend.pid)"'
