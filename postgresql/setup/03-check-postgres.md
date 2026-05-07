# check_postgres — Alert Checks Setup

check_postgres provides Nagios-compatible threshold checks for PostgreSQL — ideal for cron-based alerting on replication lag, connections, and slot bloat.

## Install

```bash
# Debian/Ubuntu
apt install check-postgres -y

# RHEL/CentOS
yum install nagios-plugins-postgres -y

# Verify
check_postgres.pl --version
```

## Credentials — .pgpass File

Never store passwords in crontab. Use `.pgpass` instead:

```bash
# /var/lib/postgresql/.pgpass  (owned by postgres OS user, mode 600)
# Format: host:port:database:user:password

192.168.1.10:5432:*:dba_monitor:your_password
192.168.1.11:5432:*:dba_monitor:your_password
192.168.1.12:5432:*:dba_monitor:your_password

chmod 600 /var/lib/postgresql/.pgpass
```

## Core Checks

```bash
# Service UP / connection check
check_postgres.pl --action=connection \
  --host=192.168.1.10 --port=5432 \
  --dbuser=dba_monitor \
  --warning=2 --critical=5

# Replication lag in seconds (run from standby or primary)
check_postgres.pl --action=replica_lag \
  --host=192.168.1.10 \
  --dbuser=dba_monitor \
  --warning=30 --critical=120

# Replication slot WAL retention — prevent disk bloat
check_postgres.pl --action=replication_slots \
  --host=192.168.1.10 \
  --dbuser=dba_monitor \
  --warning=200M --critical=1G

# Connection pool saturation
check_postgres.pl --action=backends \
  --host=192.168.1.10 \
  --dbuser=dba_monitor \
  --warning=80% --critical=90%

# Long-running transactions
check_postgres.pl --action=txn_time \
  --host=192.168.1.10 \
  --dbuser=dba_monitor \
  --warning=10m --critical=30m

# Bloat check
check_postgres.pl --action=bloat \
  --host=192.168.1.10 \
  --dbuser=dba_monitor \
  --warning='10 GB' --critical='20 GB'
```

## Cron Schedule

Install the cron file from [../scripts/lag_monitor_cron.sh](../scripts/lag_monitor_cron.sh) or apply manually:

```bash
# /etc/cron.d/pg_monitoring
MAILTO="dba@yourcompany.com"
SHELL=/bin/bash

# Service UP — every minute, all nodes
* * * * * postgres check_postgres.pl --action=connection --host=192.168.1.10 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1
* * * * * postgres check_postgres.pl --action=connection --host=192.168.1.11 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1
* * * * * postgres check_postgres.pl --action=connection --host=192.168.1.12 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1

# Replication lag — every minute
* * * * * postgres check_postgres.pl --action=replica_lag --host=192.168.1.10 --dbuser=dba_monitor --warning=30 --critical=120 >> /var/log/pg_lag.log 2>&1

# Connection saturation — every 5 minutes
*/5 * * * * postgres check_postgres.pl --action=backends --host=192.168.1.10 --dbuser=dba_monitor --warning=80% --critical=90% >> /var/log/pg_monitor.log 2>&1

# Replication slots — every 5 minutes
*/5 * * * * postgres check_postgres.pl --action=replication_slots --host=192.168.1.10 --dbuser=dba_monitor --warning=200M --critical=1G >> /var/log/pg_monitor.log 2>&1
```

## Exit Codes

| Code | Meaning |
|---|---|
| 0 | OK |
| 1 | WARNING — threshold exceeded |
| 2 | CRITICAL — action required |
| 3 | UNKNOWN — check failed |
