#!/bin/bash
# Installs the pg_monitoring cron file
# Run once as root: bash lag_monitor_cron.sh

CRON_FILE="/etc/cron.d/pg_monitoring"
PG_USER="dba_monitor"

cat > "$CRON_FILE" <<'EOF'
# PostgreSQL monitoring — managed by lag_monitor_cron.sh
MAILTO="dba@yourcompany.com"
SHELL=/bin/bash

# ── Service UP checks — every minute, all nodes ──────────────────────────────
* * * * * postgres check_postgres.pl --action=connection --host=192.168.1.10 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1
* * * * * postgres check_postgres.pl --action=connection --host=192.168.1.11 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1
* * * * * postgres check_postgres.pl --action=connection --host=192.168.1.12 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1

# ── Replication lag — every minute ───────────────────────────────────────────
* * * * * postgres check_postgres.pl --action=replica_lag --host=192.168.1.10 --dbuser=dba_monitor --warning=30 --critical=120 >> /var/log/pg_lag.log 2>&1

# ── Connection pool saturation — every 5 minutes ─────────────────────────────
*/5 * * * * postgres check_postgres.pl --action=backends --host=192.168.1.10 --dbuser=dba_monitor --warning=80% --critical=90% >> /var/log/pg_monitor.log 2>&1

# ── Replication slot WAL retention — every 5 minutes ─────────────────────────
*/5 * * * * postgres check_postgres.pl --action=replication_slots --host=192.168.1.10 --dbuser=dba_monitor --warning=200M --critical=1G >> /var/log/pg_monitor.log 2>&1

# ── Long-running transactions — every 5 minutes ──────────────────────────────
*/5 * * * * postgres check_postgres.pl --action=txn_time --host=192.168.1.10 --dbuser=dba_monitor --warning=10m --critical=30m >> /var/log/pg_monitor.log 2>&1

# ── Daily report — 8am ───────────────────────────────────────────────────────
0 8 * * * postgres /usr/local/bin/pg_daily_report.sh
EOF

chmod 644 "$CRON_FILE"
echo "Cron file installed: $CRON_FILE"
echo "Adjust node IPs, email, and thresholds before activating."
