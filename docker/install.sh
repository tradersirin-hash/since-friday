#!/bin/bash
# Runs once, while the image is built: data, classes, cubes, KPIs, production items, web applications.
set -euo pipefail
cp src/python/*.py /usr/irissys/mgr/python/
cat docker/httpd-local.conf >> /usr/irissys/httpd/conf/httpd-local.conf
iris start IRIS quietly
iris merge IRIS docker/memory.cpf
iris session IRIS -U %SYS < docker/system.script
iris session IRIS -U SC < docker/install.script | tee /tmp/install.log
iris session IRIS -U SC < docker/finish.script
iris stop IRIS quietly
grep -q "Since Friday is installed" /tmp/install.log || { echo "The installation failed, see the lines above."; exit 1; }
rm -f /usr/irissys/mgr/messages.log.old /tmp/install.log
