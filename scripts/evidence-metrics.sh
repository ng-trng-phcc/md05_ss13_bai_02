#!/usr/bin/env bash
sleep 3
clear
echo '$ ssh rikkei-deploy "curl -i http://172.17.0.1:8082/actuator/prometheus"'
echo '# Headers and selected real samples from ONE live response (not generated data)'
ssh rikkei-deploy 'curl --noproxy "*" -sS -i http://172.17.0.1:8082/actuator/prometheus | awk '\''BEGIN{headers=1} headers{print; if($0=="\r") headers=0; next} /^# (HELP|TYPE) jvm_memory_used_bytes/{print} /^jvm_memory_used_bytes/{print} /^# (HELP|TYPE) process_cpu_usage/{print} /^process_cpu_usage/{print} /^http_server_requests_seconds_count.*uri="\/api\/transactions\/transfer"/{print}'\'''
