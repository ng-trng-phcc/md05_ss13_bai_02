#!/usr/bin/env bash
sleep 3
clear
cd /home/white_ember/DevOps-Lab/md05_ss13_bai_02
echo '$ cat build.gradle  # actual copied project, Spring Boot 4.1.0 / Java 21'
cat build.gradle
echo '$ grep micrometer-registry-prometheus docs/verification/dependency-insight.txt'
grep -m 2 'io.micrometer:micrometer-registry-prometheus' docs/verification/dependency-insight.txt
echo 'Actuator was ALREADY present upstream; only registry and test support were added.'
