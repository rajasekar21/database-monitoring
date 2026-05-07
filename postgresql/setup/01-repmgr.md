# repmgr — Replication Manager Setup

repmgr manages streaming replication, monitors node health, and handles automatic failover.

## Install (All Nodes)

```bash
apt install postgresql-16-repmgr -y

# Create repmgr OS log directory
mkdir -p /var/log/repmgr
chown postgres:postgres /var/log/repmgr
```

## PostgreSQL — Primary Node

### postgresql.conf

```ini
wal_level                   = replica
max_wal_senders             = 10
max_replication_slots       = 10
hot_standby                 = on
wal_log_hints               = on        # required for pg_rewind
archive_mode                = on
archive_command             = 'cp %p /var/lib/postgresql/wal_archive/%f'
shared_preload_libraries    = 'repmgr'
```

### pg_hba.conf

```ini
host    repmgr      repmgr      192.168.1.0/24    scram-sha-256
host    replication repmgr      192.168.1.0/24    scram-sha-256
```

### Create repmgr User & Database

```sql
CREATE USER repmgr WITH SUPERUSER PASSWORD 'repmgr_pass';
CREATE DATABASE repmgr OWNER repmgr;
```

## repmgr Config Files

Copy and adjust the templates from [../config/](../config/):

```bash
# Primary
cp config/repmgr-primary.conf /etc/repmgr.conf

# Standbys
cp config/repmgr-standby.conf /etc/repmgr.conf
# Edit node_id, node_name, conninfo on each standby
```

## Register Nodes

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

# Repeat on STANDBY02 with matching node_id=3
```

## Start repmgrd Daemon (All Nodes)

```bash
systemctl enable repmgrd
systemctl start repmgrd
systemctl status repmgrd
```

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
