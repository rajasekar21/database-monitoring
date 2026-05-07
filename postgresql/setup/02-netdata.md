# Netdata — Real-Time Dashboard Setup

Netdata provides a real-time web dashboard covering replication lag, connections, WAL, locks, and transactions — no Prometheus or Grafana required.

---

## OS Reference

| Item | Ubuntu 20.04 / 22.04 | RHEL 8 / 9 |
|---|---|---|
| Install method | kickstart script (same) | kickstart script (same) |
| Config dir | `/etc/netdata/` | `/etc/netdata/` |
| htpasswd tool | `apache2-utils` | `httpd-tools` |
| Nginx package | `nginx` | `nginx` |
| Firewall tool | `ufw` | `firewalld` |

---

## Step 1 — Install Netdata (All Nodes)

The kickstart script is OS-agnostic and works on both Ubuntu and RHEL:

```bash
wget -O /tmp/netdata-kickstart.sh https://get.netdata.cloud/kickstart.sh
sh /tmp/netdata-kickstart.sh --stable-channel --disable-telemetry

systemctl enable netdata
systemctl start netdata
```

---

## Step 2 — Firewall — Open Port 19999

### Ubuntu (ufw)

```bash
# Allow dashboard access from monitoring subnet only
ufw allow from 192.168.1.0/24 to any port 19999
ufw reload
```

### RHEL (firewalld)

```bash
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="192.168.1.0/24" port protocol="tcp" port="19999" accept'
firewall-cmd --reload
```

---

## Step 3 — SELinux (RHEL Only)

```bash
# Allow Netdata to connect to PostgreSQL and bind to port 19999
setsebool -P httpd_can_network_connect_db 1

# Allow Netdata agent port
semanage port -a -t http_port_t -p tcp 19999 2>/dev/null || \
semanage port -m -t http_port_t -p tcp 19999

# Verify
semanage port -l | grep 19999
```

---

## Step 4 — Create Netdata DB User

```sql
CREATE USER netdata WITH PASSWORD 'netdata_pass';
GRANT pg_monitor TO netdata;
GRANT pg_read_all_stats TO netdata;
```

---

## Step 5 — Configure PostgreSQL Plugin

```bash
# Copy template
cp config/netdata-postgres.conf /etc/netdata/go.d/postgres.conf

# Adjust DSN per node, then restart
systemctl restart netdata
```

See [../config/netdata-postgres.conf](../config/netdata-postgres.conf) for the full template.

---

## Step 6 — Access Dashboard

```
http://<node-ip>:19999
```

Navigate to: **PostgreSQL** section in the left sidebar.

---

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

---

## RBAC for Netdata Dashboard

### Option A — Netdata Cloud (Recommended, all OS)

Netdata Cloud provides native RBAC with four roles:

| Role | Permissions |
|---|---|
| Manager | Full access + user management |
| Troubleshooter | View + silence alerts |
| Observer | Read-only dashboard |
| Billing Admin | Account/billing only |

```bash
# Obtain claim token from https://app.netdata.cloud
netdata-claim.sh \
  -token=YOUR_CLAIM_TOKEN \
  -rooms=YOUR_ROOM_ID \
  -url=https://app.netdata.cloud
```

### Option B — Nginx Reverse Proxy (No Cloud)

#### Install Nginx + htpasswd tool

```bash
# Ubuntu
apt install -y nginx apache2-utils

# RHEL
dnf install -y nginx httpd-tools
systemctl enable nginx
```

#### SELinux — Allow Nginx to Proxy (RHEL Only)

```bash
setsebool -P httpd_can_network_connect 1
```

#### Nginx Config

```nginx
# /etc/nginx/conf.d/netdata.conf
upstream netdata { server 127.0.0.1:19999; }

server {
    listen 443 ssl;
    server_name monitor.yourcompany.com;

    ssl_certificate     /etc/ssl/certs/monitor.crt;
    ssl_certificate_key /etc/ssl/private/monitor.key;

    location / {
        auth_basic "DBA Monitoring";
        auth_basic_user_file /etc/nginx/.htpasswd_dba;
        proxy_pass http://netdata;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }

    # Restrict config/management endpoints to admins only
    location ~* ^/api/v1/(alarms/manage|.*config.*) {
        auth_basic "Admin Only";
        auth_basic_user_file /etc/nginx/.htpasswd_admin;
        proxy_pass http://netdata;
    }
}
```

```bash
# Create htpasswd files (same command on both OS — tool name differs, not syntax)
htpasswd -c /etc/nginx/.htpasswd_admin dba_admin
htpasswd -c /etc/nginx/.htpasswd_dba   dba_monitor
htpasswd    /etc/nginx/.htpasswd_dba   dba_readonly

systemctl reload nginx
```

#### Firewall — Open Port 443 for Nginx

```bash
# Ubuntu
ufw allow 443/tcp
ufw reload

# RHEL
firewall-cmd --permanent --add-service=https
firewall-cmd --reload
```
