# repmgr — Replication Manager Setup

repmgr manages streaming replication, monitors node health, and handles automatic failover.

---

## OS Reference

| Item | Ubuntu 20.04 / 22.04 | RHEL 8 / 9 |
|---|---|---|
| Package manager | `apt` | `dnf` |
| repmgr package | `postgresql-16-repmgr` | `repmgr_16` |
| PG data directory | `/var/lib/postgresql/16/main` | `/var/lib/pgsql/16/data` |
| PG config directory | `/etc/postgresql/16/main/` | `/var/lib/pgsql/16/data/` |
| PG service name | `postgresql@16-main` | `postgresql-16` |
| repmgrd service | `repmgrd` | `repmgr16` |
| postgres home | `/var/lib/postgresql/` | `/var/lib/pgsql/` |
| WAL archive dir | `/var/lib/postgresql/wal_archive/` | `/var/lib/pgsql/wal_archive/` |
| Firewall tool | `ufw` | `firewalld` |

---

## Step 1 — PostgreSQL Repository Setup

### Ubuntu

```bash
# Add PGDG repo
apt install -y curl ca-certificates gnupg
curl -fsSL https://www.postgresql.org/media/keys/ACCC4CF8.asc \
  | gpg --dearmor -o /usr/share/keyrings/postgresql.gpg

echo "deb [signed-by=/usr/share/keyrings/postgresql.gpg] \
  https://apt.postgresql.org/pub/repos/apt $(lsb_release -cs)-pgdg main" \
  > /etc/apt/sources.list.d/pgdg.list

apt update
apt install -y postgresql-16
```

### RHEL

```bash
# Add PGDG repo
dnf install -y https://download.postgresql.org/pub/repos/yum/reporpms/EL-$(rpm -E %rhel)-x86_64/pgdg-redhat-repo-latest.noarch.rpm

# Disable built-in PostgreSQL module (RHEL 8+)
dnf -qy module disable postgresql

dnf install -y postgresql16-server postgresql16

# Initialize data directory (RHEL only — Ubuntu auto-initializes)
/usr/pgsql-16/bin/postgresql-16-setup initdb

systemctl enable postgresql-16
systemctl start postgresql-16
```

---

## Step 2 — Install repmgr (All Nodes)

### Ubuntu

```bash
apt install -y postgresql-16-repmgr

mkdir -p /var/log/repmgr
chown postgres:postgres /var/log/repmgr
```

### RHEL

```bash
dnf install -y repmgr_16

mkdir -p /var/log/repmgr
chown postgres:postgres /var/log/repmgr

# SELinux: allow repmgr to manage PostgreSQL
setsebool -P postgresql_can_rsync 1
# If using custom log path, set context:
semanage fcontext -a -t postgresql_log_t "/var/log/repmgr(/.*)?"
restorecon -Rv /var/log/repmgr
```

---

## Step 3 — Firewall Configuration

### Ubuntu (ufw)

```bash
ufw allow from 192.168.1.0/24 to any port 5432
ufw reload
```

### RHEL (firewalld)

```bash
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="192.168.1.0/24" port protocol="tcp" port="5432" accept'
firewall-cmd --reload
```

---

## Step 4 — PostgreSQL Config (Primary Node)

### Ubuntu — `/etc/postgresql/16/main/postgresql.conf`
### RHEL — `/var/lib/pgsql/16/data/postgresql.conf`

```ini
wal_level                   = replica
max_wal_senders             = 10
max_replication_slots       = 10
hot_standby                 = on
wal_log_hints               = on        # required for pg_rewind
archive_mode                = on
shared_preload_libraries    = 'repmgr'

# Ubuntu
archive_command             = 'cp %p /var/lib/postgresql/wal_archive/%f'

# RHEL (comment out Ubuntu line above, uncomment this)
# archive_command           = 'cp %p /var/lib/pgsql/wal_archive/%f'
```

Create WAL archive directory:

```bash
# Ubuntu
mkdir -p /var/lib/postgresql/wal_archive
chown postgres:postgres /var/lib/postgresql/wal_archive

# RHEL
mkdir -p /var/lib/pgsql/wal_archive
chown postgres:postgres /var/lib/pgsql/wal_archive
```

### pg_hba.conf

```ini
host    repmgr      repmgr      192.168.1.0/24    scram-sha-256
host    replication repmgr      192.168.1.0/24    scram-sha-256
```

```bash
# Reload PostgreSQL after config changes

# Ubuntu
systemctl reload postgresql@16-main

# RHEL
systemctl reload postgresql-16
```

### Create repmgr User & Database

```sql
CREATE USER repmgr WITH SUPERUSER PASSWORD 'repmgr_pass';
CREATE DATABASE repmgr OWNER repmgr;
```

---

## Step 5 — repmgr Config Files

Copy and adjust the templates from [../config/](../config/):

```bash
# Primary (all OS)
cp config/repmgr-primary.conf /etc/repmgr.conf

# Standbys
cp config/repmgr-standby.conf /etc/repmgr.conf
# Edit node_id, node_name, conninfo, and data_directory on each standby
```

The config templates include commented OS-specific `data_directory` paths — uncomment the correct one.

---

## Step 6 — Register Nodes

```bash
# --- On PRIMARY ---
repmgr -f /etc/repmgr.conf primary register

# Verify
repmgr -f /etc/repmgr.conf cluster show
```

```bash
# --- On STANDBY01 ---
repmgr -h 192.168.1.10 -U repmgr -d repmgr \
  -f /etc/repmgr.conf standby clone --dry-run   # validate first

repmgr -h 192.168.1.10 -U repmgr -d repmgr \
  -f /etc/repmgr.conf standby clone

repmgr -f /etc/repmgr.conf standby register

# Repeat on STANDBY02 with node_id=3
```

---

## Step 7 — Start repmgrd Daemon (All Nodes)

### Ubuntu

```bash
systemctl enable repmgrd
systemctl start repmgrd
systemctl status repmgrd
```

### RHEL

```bash
# Service name is repmgr16 on RHEL PGDG packages
systemctl enable repmgr16
systemctl start repmgr16
systemctl status repmgr16
```

---

## Verify Cluster

```bash
repmgr -f /etc/repmgr.conf cluster show
```

Expected output:

```
 ID | Name          | Role    | Status    | Upstream      | Lag  | TLI
----+---------------+---------+-----------+---------------+------+-----
 1  | pg-primary    | primary | * running |               |  0   |  3
 2  | pg-standby01  | standby |   running | pg-primary    | 0 MB |  3
 3  | pg-standby02  | standby |   running | pg-primary    | 2 MB |  3
```

---

## Key Commands Reference

```bash
# Full node matrix with lag
repmgr -f /etc/repmgr.conf cluster matrix

# Controlled switchover (planned maintenance)
repmgr -f /etc/repmgr.conf standby switchover --siblings-follow

# Rejoin a failed node after fixing
repmgr -f /etc/repmgr.conf node rejoin \
  -h 192.168.1.10 -U repmgr -d repmgr --force-rewind

# View daemon events
repmgr -f /etc/repmgr.conf node events --event=repmgrd_failover_promote
```

---

## Failover Behavior

```
Primary failure detected
        │
        ▼
repmgrd waits reconnect_attempts × reconnect_interval seconds
        │
        ▼
Standby with lowest lag is promoted
        │
        ▼
Remaining standbys follow new primary (follow_command)
        │
        ▼
notify.sh fires event notification email
```
