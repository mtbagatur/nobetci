#!/usr/bin/env bash
# Admin Server log records written at or after epoch second $1, across rotated files (AdminServer.log, .log00001, ...).
docker exec nobetci-weblogic-1 sh -c 'cat /u01/oracle/user_projects/domains/base_domain/servers/AdminServer/logs/AdminServer.log0* /u01/oracle/user_projects/domains/base_domain/servers/AdminServer/logs/AdminServer.log 2>/dev/null' |
  awk -v t="$(( $1 * 1000 ))" '/^####/{ keep=0; if (match($0, /<1[0-9]{12}>/)) keep = (substr($0, RSTART+1, 13) + 0 >= t) } keep'
