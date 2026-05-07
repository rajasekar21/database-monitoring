# Netdata — Real-Time Dashboard Setup (RHEL 8 / 9)

---

## Step 1 — Install

```bash
wget -O /tmp/netdata-kickstart.sh https://get.netdata.cloud/kickstart.sh
sh /tmp/netdata-kickstart.sh --stable-channel --disable-telemetry

systemctl enable netdata
systemctl start netdata
```

## Step 2 — Firewall

```bash
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="192.168.1.0/24" port protocol="tcp" port="19999" accept'
firewall-cmd --reload
```

## Step 3 — SELinux

```bash
# Allow Netdata to connect to PostgreSQL
setsebool -P httpd_can_network_connect_db 1

# Allow Netdata agent port
semanage port -a -t http_port_t -p tcp 19999 2>/dev/null || \
semanage port -m -t http_port_t -p tcp 19999

semanage port -l | grep 19999
```

## Step 4 — Create Netdata DB User

```sql
CREATE USER netdata WITH PASSWORD 'netdata_pass';
GRANT pg_monitor TO netdata;
GRANT pg_read_all_stats TO netdata;
```

## Step 5 — Configure Plugin

```bash
cp config/netdata-postgres.conf /etc/netdata/go.d/postgres.conf
systemctl restart netdata
```

## Step 6 — Access Dashboard

```
http://<node-ip>:19999  →  PostgreSQL section
```

| Metric | Dashboard Section |
|---|---|
| Replication lag (seconds) | `postgres.standby_delta` |
| WAL retained per slot | `postgres.replication_slot_files` |
| Active connections | `postgres.connections` |
| Locks | `postgres.locks` |

---

## RBAC — Option A: Netdata Cloud

```bash
# Get claim token from https://app.netdata.cloud
netdata-claim.sh \
  -token=YOUR_CLAIM_TOKEN \
  -rooms=YOUR_ROOM_ID \
  -url=https://app.netdata.cloud
```

## RBAC — Option B: Nginx Reverse Proxy

```bash
dnf install -y nginx httpd-tools
systemctl enable nginx

# SELinux: allow nginx to proxy
setsebool -P httpd_can_network_connect 1
```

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

# Firewall: open 443
firewall-cmd --permanent --add-service=https
firewall-cmd --reload

systemctl reload nginx
```
