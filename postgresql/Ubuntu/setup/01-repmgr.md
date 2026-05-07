# repmgr — Replication Manager Setup (Ubuntu 20.04 / 22.04)

---

## Step 1 — PostgreSQL Repository & Install

```bash
apt install -y curl ca-certificates gnupg
curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc \
  | gpg --dearmor -o /usr/share/keyrings/postgresql.gpg

echo "deb [signed-by=/usr/share/keyrings/postgresql.gpg] \
  https://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" \
  > /etc/apt/sources.list.d/pgdg.list

apt update
apt install -y postgresql-16
```

## Step 2 — Install repmgr

```bash
apt install -y postgresql-16-repmgr

mkdir -p /var/log/repmgr
chown postgres:postgres /var/log/repmgr
```

## Step 3 — Firewall

```bash
ufw allow from 192.168.1.0/24 to any port 5432
ufw reload
```

## Step 4 — PostgreSQL Config (Primary)

### `/etc/postgresql/16/main/postgresql.conf`

```ini
wal_level                   = replica
max_wal_senders             = 10
max_replication_slots       = 10
hot_standby                 = on
wal_log_hints               = on
archive_mode                = on
archive_command             = 'cp %p /var/lib/postgresql/wal_archive/%f'
shared_preload_libraries    = 'repmgr'
```

```bash
mkdir -p /var/lib/postgresql/wal_archive
chown postgres:postgres /var/lib/postgresql/wal_archive
```

### `/etc/postgresql/16/main/pg_hba.conf`

```ini
host    repmgr      repmgr      192.168.1.0/24    scram-sha-256
host    replication repmgr      192.168.1.0/24    scram-sha-256
```

```bash
systemctl reload postgresql@16-main
```

### Create repmgr User & Database

```sql
CREATE USER repmgr WITH SUPERUSER PASSWORD 'repmgr_pass';
CREATE DATABASE repmgr OWNER repmgr;
```

## Step 5 — repmgr Config

```bash
cp config/repmgr-primary.conf /etc/repmgr.conf    # primary
# cp config/repmgr-standby.conf /etc/repmgr.conf  # standbys — adjust node_id, node_name, conninfo
```

## Step 6 — Register Nodes

```bash
# --- PRIMARY ---
repmgr -f /etc/repmgr.conf primary register
repmgr -f /etc/repmgr.conf cluster show

# --- STANDBY01 ---
repmgr -h 192.168.1.10 -U repmgr -d repmgr \
  -f /etc/repmgr.conf standby clone --dry-run
repmgr -h 192.168.1.10 -U repmgr -d repmgr \
  -f /etc/repmgr.conf standby clone
repmgr -f /etc/repmgr.conf standby register
# Repeat for STANDBY02 with node_id=3
```

## Step 7 — Start repmgrd

```bash
systemctl enable repmgrd
systemctl start repmgrd
systemctl status repmgrd
```

## Verify Cluster

```bash
repmgr -f /etc/repmgr.conf cluster show
```

```
 ID | Name          | Role    | Status    | Upstream      | Lag  | TLI
----+---------------+---------+-----------+---------------+------+-----
 1  | pg-primary    | primary | * running |               |  0   |  3
 2  | pg-standby01  | standby |   running | pg-primary    | 0 MB |  3
 3  | pg-standby02  | standby |   running | pg-primary    | 2 MB |  3
```

## Key Commands

```bash
repmgr -f /etc/repmgr.conf cluster matrix
repmgr -f /etc/repmgr.conf standby switchover --siblings-follow
repmgr -f /etc/repmgr.conf node rejoin -h 192.168.1.10 -U repmgr -d repmgr --force-rewind
repmgr -f /etc/repmgr.conf node events --event=repmgrd_failover_promote
```
