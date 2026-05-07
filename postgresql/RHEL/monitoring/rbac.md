# RBAC — Role-Based Access Control (RHEL 8 / 9)

---

## Coverage Summary

| Tool | RBAC | Approach |
|---|---|---|
| PostgreSQL | Full | pg_monitor built-in role + custom roles |
| Netdata | Cloud only | Nginx reverse proxy for local agent |
| repmgr | None | PostgreSQL roles + OS sudoers |
| check_postgres | Via PG roles | dba_monitor + /var/lib/pgsql/.pgpass |
| pg_hba.conf | Network ACL | IP + role per node |

---

## PostgreSQL Native Roles

```sql
CREATE ROLE dba_admin    LOGIN PASSWORD 'strong_password_1';
CREATE ROLE dba_monitor  LOGIN PASSWORD 'strong_password_2';
CREATE ROLE dba_readonly LOGIN PASSWORD 'strong_password_3';
CREATE ROLE dba_repmgr   LOGIN PASSWORD 'strong_password_4';

GRANT pg_monitor, pg_read_all_stats, pg_signal_backend TO dba_admin;
GRANT pg_monitor, pg_read_all_stats                    TO dba_monitor;

REVOKE ALL ON v_replication_status FROM PUBLIC;
REVOKE ALL ON v_standby_health     FROM PUBLIC;
GRANT SELECT ON v_replication_status TO dba_monitor, dba_admin;
GRANT SELECT ON v_standby_health     TO dba_monitor, dba_admin;

GRANT CONNECT ON DATABASE repmgr TO dba_repmgr;
GRANT USAGE   ON SCHEMA repmgr   TO dba_repmgr;
GRANT SELECT  ON ALL TABLES IN SCHEMA repmgr TO dba_repmgr;
```

---

## pg_hba.conf — `/var/lib/pgsql/16/data/pg_hba.conf`

See [../config/pg_hba_template.conf](../config/pg_hba_template.conf)

---

## repmgr OS-Level Control

```bash
chown postgres:postgres /etc/repmgr.conf
chmod 640 /etc/repmgr.conf

# /etc/sudoers.d/repmgr
# dba_user ALL=(postgres) NOPASSWD: /usr/bin/repmgr standby promote *
# dba_user ALL=(postgres) NOPASSWD: /usr/bin/repmgr standby follow *
```

```sql
CREATE ROLE repmgr_readonly LOGIN PASSWORD 'readonly_pass';
GRANT CONNECT ON DATABASE repmgr TO repmgr_readonly;
GRANT USAGE ON SCHEMA repmgr TO repmgr_readonly;
GRANT SELECT ON ALL TABLES IN SCHEMA repmgr TO repmgr_readonly;
```

---

## check_postgres Credentials — RHEL

```bash
# .pgpass location on RHEL: /var/lib/pgsql/.pgpass
cat >> /var/lib/pgsql/.pgpass <<EOF
192.168.1.10:5432:*:dba_monitor:password
192.168.1.11:5432:*:dba_monitor:password
192.168.1.12:5432:*:dba_monitor:password
EOF
chmod 600 /var/lib/pgsql/.pgpass
```

---

## Netdata RBAC

**Option A — Netdata Cloud:** Manager / Troubleshooter / Observer roles.

```bash
netdata-claim.sh -token=YOUR_TOKEN -rooms=YOUR_ROOM -url=https://app.netdata.cloud
```

**Option B — Nginx (httpd-tools):**

```bash
dnf install -y nginx httpd-tools
setsebool -P httpd_can_network_connect 1
htpasswd -c /etc/nginx/.htpasswd_admin dba_admin
htpasswd -c /etc/nginx/.htpasswd_dba   dba_monitor

firewall-cmd --permanent --add-service=https && firewall-cmd --reload
```
