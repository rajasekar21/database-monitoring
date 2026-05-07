# Netdata — Real-Time Dashboard Setup

Netdata provides a real-time web dashboard covering replication lag, connections, WAL, locks, and transactions — no Prometheus or Grafana required.

## Install (All Nodes)

```bash
wget -O /tmp/netdata-kickstart.sh https://get.netdata.cloud/kickstart.sh
sh /tmp/netdata-kickstart.sh

systemctl enable netdata
systemctl start netdata
```

## Create Netdata DB User

```sql
CREATE USER netdata WITH PASSWORD 'netdata_pass';
GRANT pg_monitor TO netdata;
GRANT pg_read_all_stats TO netdata;
```

## Configure PostgreSQL Plugin

```bash
# Copy template
cp config/netdata-postgres.conf /etc/netdata/go.d/postgres.conf

# Adjust DSN per node, then restart
systemctl restart netdata
```

See [../config/netdata-postgres.conf](../config/netdata-postgres.conf) for the full template.

## Access Dashboard

```
http://<node-ip>:19999
```

Navigate to: **PostgreSQL** section in the left sidebar.

## Key Metrics to Watch

| Dashboard Section | Metric |
|---|---|
| `postgres.connections` | Active / idle / waiting connections |
| `postgres.standby_delta` | Replication lag in seconds |
| `postgres.replication_slot_files` | WAL retained per slot |
| `postgres.wal` | WAL generation rate (bytes/s) |
| `postgres.locks` | Lock types and counts |
| `postgres.checkpoints` | Checkpoint frequency |
| `postgres.databases_size` | DB size growth |

## RBAC for Netdata Dashboard

### Option A — Netdata Cloud (Recommended)

Netdata Cloud provides native RBAC with four roles:

| Role | Permissions |
|---|---|
| Manager | Full access + user management |
| Troubleshooter | View + silence alerts |
| Observer | Read-only dashboard |
| Billing Admin | Account/billing only |

```bash
# Connect agent to Netdata Cloud (free tier)
# Obtain claim token from https://app.netdata.cloud

netdata-claim.sh \
  -token=YOUR_CLAIM_TOKEN \
  -rooms=YOUR_ROOM_ID \
  -url=https://app.netdata.cloud
```

### Option B — Nginx Reverse Proxy (No Cloud)

```nginx
# /etc/nginx/conf.d/netdata.conf
upstream netdata { server 127.0.0.1:19999; }

server {
    listen 443 ssl;
    server_name monitor.yourcompany.com;

    location / {
        auth_basic "DBA Monitoring";
        auth_basic_user_file /etc/nginx/.htpasswd_dba;
        proxy_pass http://netdata;
    }

    # Block config/management endpoints for non-admins
    location ~* ^/api/v1/(alarms/manage|.*config.*) {
        auth_basic "DBA Admin Only";
        auth_basic_user_file /etc/nginx/.htpasswd_admin;
        proxy_pass http://netdata;
    }
}
```

```bash
htpasswd -c /etc/nginx/.htpasswd_admin  dba_admin
htpasswd -c /etc/nginx/.htpasswd_dba   dba_monitor
htpasswd    /etc/nginx/.htpasswd_dba   dba_readonly
```
