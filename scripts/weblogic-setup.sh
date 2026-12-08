#!/usr/bin/env bash
# One-time N11 setup: database role for WebLogic, then data source + stuck-thread settings, then the test app.
# weblogic/local.properties and local-db.properties (git-ignored) hold the WebLogic admin and db passwords; create it first (see weblogic/README.md).
set -euo pipefail
dbpw=$(cut -d= -f2 weblogic/local-db.properties)
docker exec -i nobetci-postgres-1 psql -q -U keycloak -d keycloak <<SQL
DO \$\$ BEGIN
  IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='wls') THEN CREATE ROLE wls LOGIN; END IF;
END \$\$;
ALTER ROLE wls PASSWORD '$dbpw';
SQL
docker exec nobetci-weblogic-1 bash -c '. /u01/oracle/wlserver/server/bin/setWLSEnv.sh >/dev/null; java weblogic.WLST -skipWLSModuleScanning -loadProperties /u01/oracle/properties/domain.properties /setup/setup.py /u01/oracle/properties/db.properties' | tail -2
docker exec nobetci-weblogic-1 bash -c 'rm -rf /u01/oracle/user_projects/domains/base_domain/autodeploy/dbcheck && cp -r /setup/app/dbcheck /u01/oracle/user_projects/domains/base_domain/autodeploy/'
echo "restart weblogic once so StuckThreadMaxTime applies: docker compose -f compose.yaml -f compose.weblogic.yaml restart weblogic"
