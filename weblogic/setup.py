# WLST (online): data source jdbc/nobetci on the lab PostgreSQL, small pool, short stuck-thread time.
# Run inside the container: see scripts/weblogic-setup.sh (admin credentials via -loadProperties, db password file as argv[1])
import sys
db_password = open(sys.argv[1]).read().strip().split('=',1)[1]
connect(username, password, 't3://localhost:7001')
edit(); startEdit()
if getMBean('/JDBCSystemResources/nobetci') is None:
    ds = cmo.createJDBCSystemResource('nobetci')
    r = ds.getJDBCResource(); r.setName('nobetci')
    r.getJDBCDataSourceParams().setJNDINames(['jdbc/nobetci'])
    d = r.getJDBCDriverParams()
    d.setDriverName('org.postgresql.Driver')
    d.setUrl('jdbc:postgresql://postgres:5432/keycloak')
    d.setPassword(db_password)
    p = d.getProperties().createProperty('user'); p.setValue('wls')
    pool = r.getJDBCConnectionPoolParams()
    pool.setInitialCapacity(1); pool.setMaxCapacity(5)
    pool.setTestConnectionsOnReserve(True); pool.setTestTableName('SQL SELECT 1')
    pool.setConnectionReserveTimeoutSeconds(10)
    ds.addTarget(getMBean('/Servers/AdminServer'))
# Default StuckThreadMaxTime is 600 s; 60 s so a lab run sees it.
cd('/Servers/AdminServer'); cmo.setStuckThreadMaxTime(60); cmo.setStuckThreadTimerInterval(10)
save(); activate(block='true')
print('setup done')
