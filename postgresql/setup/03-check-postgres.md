# check_postgres — Alert Checks Setup

check_postgres provides Nagios-compatible threshold checks for PostgreSQL — ideal for cron-based alerting on replication lag, connections, and slot bloat.

---

## OS Reference

| Item | Ubuntu 20.04 / 22.04 | RHEL 8 / 9 |
|---|---|---|
| Package name | `check-postgres` (apt) | Manual install (no PGDG RPM) |
| Binary path | `/usr/bin/check_postgres.pl` | `/usr/local/bin/check_postgres.pl` |
| Perl deps | `libdbd-pg-perl` | `perl-DBD-Pg` |
| postgres home | `/var/lib/postgresql/` | `/var/lib/pgsql/` |
| .pgpass location | `/var/lib/postgresql/.pgpass` | `/var/lib/pgsql/.pgpass` |
| Mail command | `mailutils` (`mail`) | `mailx` or `s-nail` (`mail`) |

---

## Step 1 — Install

### Ubuntu

```bash
apt install -y check-postgres libdbd-pg-perl

# Verify
check_postgres.pl --version
```

### RHEL

```bash
# Install Perl PostgreSQL driver
dnf install -y perl-DBD-Pg perl-DBI

# Download check_postgres directly (no PGDG RPM available)
curl -fsSL https://raw.githubusercontent.com/bucardo/check_postgres/master/check_postgres.pl \
  -o /usr/local/bin/check_postgres.pl

chmod +x /usr/local/bin/check_postgres.pl

# Verify
/usr/local/bin/check_postgres.pl --version
```

> **Note:** On RHEL, use the full path `/usr/local/bin/check_postgres.pl` in all cron entries.

---

## Step 2 — Install Mail Utility

### Ubuntu

```bash
apt install -y mailutils
```

### RHEL

```bash
dnf install -y s-nail
# 'mail' command is provided by s-nail on RHEL 8/9
```

---

## Step 3 — Credentials — .pgpass File

Never store passwords in crontab. Use `.pgpass` instead:

```bash
# Ubuntu — postgres home is /var/lib/postgresql/
cat >> /var/lib/postgresql/.pgpass <<EOF
192.168.1.10:5432:*:dba_monitor:your_password
192.168.1.11:5432:*:dba_monitor:your_password
192.168.1.12:5432:*:dba_monitor:your_password
EOF
chmod 600 /var/lib/postgresql/.pgpass
chown postgres:postgres /var/lib/postgresql/.pgpass

# RHEL — postgres home is /var/lib/pgsql/
cat >> /var/lib/pgsql/.pgpass <<EOF
192.168.1.10:5432:*:dba_monitor:your_password
192.168.1.11:5432:*:dba_monitor:your_password
192.168.1.12:5432:*:dba_monitor:your_password
EOF
chmod 600 /var/lib/pgsql/.pgpass
chown postgres:postgres /var/lib/pgsql/.pgpass
```

---

## Step 4 — Core Checks

> Commands below use `check_postgres.pl` — on RHEL replace with `/usr/local/bin/check_postgres.pl`.

```bash
# Service UP / connection check
check_postgres.pl --action=connection \
  --host=192.168.1.10 --port=5432 \
  --dbuser=dba_monitor \
  --warning=2 --critical=5

# Replication lag in seconds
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

---

## Step 5 — Install Cron Schedule

Run the installer script which handles OS detection automatically:

```bash
# As root
bash scripts/lag_monitor_cron.sh
```

Or apply manually:

```bash
# /etc/cron.d/pg_monitoring
MAILTO="dba@yourcompany.com"
SHELL=/bin/bash

# Ubuntu: use check_postgres.pl
# RHEL:   use /usr/local/bin/check_postgres.pl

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

# Long-running transactions — every 5 minutes
*/5 * * * * postgres check_postgres.pl --action=txn_time --host=192.168.1.10 --dbuser=dba_monitor --warning=10m --critical=30m >> /var/log/pg_monitor.log 2>&1

# Daily report — 8am
0 8 * * * postgres /usr/local/bin/pg_daily_report.sh
```

---

## Exit Codes

| Code | Meaning |
|---|---|
| 0 | OK |
| 1 | WARNING — threshold exceeded |
| 2 | CRITICAL — action required |
| 3 | UNKNOWN — check failed |
