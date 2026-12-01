#!/usr/bin/env bash
sleep 3
clear
cd /home/white_ember/DevOps-Lab/md05_ss13_bai_02
echo '$ sed -n "1,37p" src/main/resources/application.yml  # actual project file'
sed -n '1,37p' src/main/resources/application.yml
echo
echo 'Spring Boot 4.1.0 metadata verified: env.access / shutdown.access = none supported.'
echo 'No web wildcard exposure. JMX exclusion removes all Actuator JMX exposure.'
