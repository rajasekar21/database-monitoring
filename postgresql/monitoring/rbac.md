# RBAC — Role-Based Access Control

Access control across the full PostgreSQL monitoring stack.

---

## RBAC Coverage Summary

| Tool | RBAC Support | Approach |
|---|---|---|
| PostgreSQL | Full (native) | pg_monitor built-in role + custom roles |
| Netdata | Cloud only | Nginx reverse proxy for local agent |
| repmgr | None (own UI) | PostgreSQL roles + OS sudoers |
| check_postgres | Via PG roles | Use dba_monitor role + .pgpass |
| pg_hba.conf | Network ACL | IP + role restrictions per node |

---

## PostgreSQL Native Roles

### Built-in Monitoring Roles (PostgreSQL 10+)

| Role | Access |
|---|---|
| `pg_monitor` | All monitoring views (read-only) |
| `pg_read_all_stats` | All `pg_stat_*` views |
| `pg_signal_backend` | Cancel / terminate queries |

### Create Team Roles

```sql
-- Role definitions
CREATE ROLE dba_admin    LOGIN PASSWORD 'strong_password_1';
CREATE ROLE dba_monitor  LOGIN PASSWORD 'strong_password_2';
CREATE ROLE dba_readonly LOGIN PASSWORD 'strong_password_3';
CREATE ROLE dba_repmgr   LOGIN PASSWORD 'strong_password_4';

-- DBA Admin: full monitoring + signal
GRANT pg_monitor         TO dba_admin;
GRANT pg_read_all_stats  TO dba_admin;
GRANT pg_signal_backend  TO dba_admin;

-- DBA Monitor: read-only monitoring
GRANT pg_monitor         TO dba_monitor;
GRANT pg_read_all_stats  TO dba_monitor;

-- Restrict monitoring views to named roles only
REVOKE ALL ON v_replication_status FROM PUBLIC;
REVOKE ALL ON v_standby_health     FROM PUBLIC;
GRANT  SELECT ON v_replication_status TO dba_monitor, dba_admin;
GRANT  SELECT ON v_standby_health     TO dba_monitor, dba_admin;

-- repmgr: minimum required, no superuser
GRANT CONNECT ON DATABASE repmgr TO dba_repmgr;
GRANT USAGE   ON SCHEMA repmgr   TO dba_repmgr;
GRANT SELECT  ON ALL TABLES IN SCHEMA repmgr TO dba_repmgr;
```

### Role Matrix

| Role | pg_monitor | pg_signal_backend | DDL | repmgr schema |
|---|---|---|---|---|
| dba_admin | Yes | Yes | Yes | No |
| dba_monitor | Yes | No | No | Read-only |
| dba_readonly | No | No | No | No |
| dba_repmgr | No | No | No | Read/Write |

### Verify Permissions

```sql
SELECT grantee, privilege_type, table_name
FROM information_schema.role_table_grants
WHERE table_name IN ('v_replication_status', 'v_standby_health')
ORDER BY grantee;
```

---

## pg_hba.conf — Network-Level Access Control

```ini
# /etc/pg_hba.conf

# repmgr — replication nodes only
host  repmgr      dba_repmgr   192.168.1.0/24    scram-sha-256
host  replication dba_repmgr   192.168.1.0/24    scram-sha-256

# Monitoring agent — monitoring server IP only
host  postgres    dba_monitor  192.168.1.50/32   scram-sha-256

# Netdata — localhost only
host  postgres    netdata      127.0.0.1/32       scram-sha-256

# App team — specific database, specific subnet
host  appdb       dba_readonly 10.0.1.0/24        scram-sha-256

# DBA admin — bastion host only
host  all         dba_admin    10.0.0.1/32        scram-sha-256

# Block superuser remote login entirely
host  all         postgres     0.0.0.0/0          reject
```

---

## repmgr — OS-Level Access Control

```bash
# Restrict repmgr.conf to postgres OS user
chown postgres:postgres /etc/repmgr.conf
chmod 640 /etc/repmgr.conf

# Allow specific users to run failover commands only
# /etc/sudoers.d/repmgr
dba_user ALL=(postgres) NOPASSWD: /usr/bin/repmgr standby promote *
dba_user ALL=(postgres) NOPASSWD: /usr/bin/repmgr standby follow *
# switchover and unregister require full sudo — intentional
```

```sql
-- Read-only repmgr user for monitoring team
CREATE ROLE repmgr_readonly LOGIN PASSWORD 'readonly_pass';
GRANT CONNECT ON DATABASE repmgr     TO repmgr_readonly;
GRANT USAGE   ON SCHEMA repmgr       TO repmgr_readonly;
GRANT SELECT  ON ALL TABLES IN SCHEMA repmgr TO repmgr_readonly;
-- Cannot trigger failover or modify nodes
```

---

## Netdata — Dashboard Access Control

### Option A: Netdata Cloud (Full RBAC)

Connect the local agent to Netdata Cloud and manage roles via the web UI:

```bash
netdata-claim.sh \
  -token=YOUR_CLAIM_TOKEN \
  -rooms=YOUR_ROOM_ID \
  -url=https://app.netdata.cloud
```

Cloud roles: **Manager**, **Troubleshooter**, **Observer**, **Billing Admin**

### Option B: Nginx Proxy (No Cloud)

```nginx
upstream netdata { server 127.0.0.1:19999; }

server {
    listen 443 ssl;
    server_name monitor.yourcompany.com;

    location / {
        auth_basic "DBA Monitoring";
        auth_basic_user_file /etc/nginx/.htpasswd_dba;
        proxy_pass http://netdata;
    }

    location ~* ^/api/v1/(alarms/manage|.*config.*) {
        auth_basic "Admin Only";
        auth_basic_user_file /etc/nginx/.htpasswd_admin;
        proxy_pass http://netdata;
    }
}
```

```bash
htpasswd -c /etc/nginx/.htpasswd_admin dba_admin
htpasswd -c /etc/nginx/.htpasswd_dba   dba_monitor
htpasswd    /etc/nginx/.htpasswd_dba   dba_readonly
```

---

## check_postgres — Credential Handling

```bash
# Always use .pgpass — never embed passwords in cron
# /var/lib/postgresql/.pgpass (mode 600, owned by postgres)

echo "192.168.1.10:5432:*:dba_monitor:password" >> ~/.pgpass
echo "192.168.1.11:5432:*:dba_monitor:password" >> ~/.pgpass
echo "192.168.1.12:5432:*:dba_monitor:password" >> ~/.pgpass
chmod 600 ~/.pgpass

# Cron check uses dba_monitor — never postgres superuser
check_postgres.pl --action=replica_lag \
  --host=192.168.1.10 \
  --dbuser=dba_monitor \
  --warning=30 --critical=120
```
