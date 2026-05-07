# repmgr — Replication Manager Setup (RHEL 8 / 9)

---

## Step 1 — PostgreSQL Repository & Install

```bash
# Add PGDG repo
dnf install -y https://download.postgresql.org/pub/repos/yum/reporpms/EL-$(rpm -E %rhel)-x86_64/pgdg-redhat-repo-latest.noarch.rpm

# Disable built-in PostgreSQL module
dnf -qy module disable postgresql

dnf install -y postgresql16-server postgresql16

# Initialize data directory (RHEL requires explicit initdb)
/usr/pgsql-16/bin/postgresql-16-setup initdb

systemctl enable postgresql-16
systemctl start postgresql-16
```

## Step 2 — Install repmgr

```bash
dnf install -y repmgr_16

mkdir -p /var/log/repmgr
chown postgres:postgres /var/log/repmgr

# SELinux: allow repmgr to manage PostgreSQL
setsebool -P postgresql_can_rsync 1
semanage fcontext -a -t postgresql_log_t "/var/log/repmgr(/.*)?"
restorecon -Rv /var/log/repmgr
```

## Step 3 — Firewall

```bash
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="192.168.1.0/24" port protocol="tcp" port="5432" accept'
firewall-cmd --reload
```

## Step 4 — PostgreSQL Config (Primary)

### `/var/lib/pgsql/16/data/postgresql.conf`

```ini
wal_level                   = replica
max_wal_senders             = 10
max_replication_slots       = 10
hot_standby                 = on
wal_log_hints               = on
archive_mode                = on
archive_command             = 'cp %p /var/lib/pgsql/wal_archive/%f'
shared_preload_libraries    = 'repmgr'
```

```bash
mkdir -p /var/lib/pgsql/wal_archive
chown postgres:postgres /var/lib/pgsql/wal_archive
```

### `/var/lib/pgsql/16/data/pg_hba.conf`

```ini
host    repmgr      repmgr      192.168.1.0/24    scram-sha-256
host    replication repmgr      192.168.1.0/24    scram-sha-256
```

```bash
systemctl reload postgresql-16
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
# RHEL service name is repmgr16
systemctl enable repmgr16
systemctl start repmgr16
systemctl status repmgr16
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
