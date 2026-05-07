#!/bin/bash
# Installs /etc/cron.d/pg_monitoring with OS-aware paths
# Run once as root: bash lag_monitor_cron.sh

CRON_FILE="/etc/cron.d/pg_monitoring"

# ── OS detection ──────────────────────────────────────────────────────────────
if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS_ID="${ID}"
else
    OS_ID="unknown"
fi

# Resolve check_postgres binary path
case "$OS_ID" in
    ubuntu|debian)
        CHECK_PG="/usr/bin/check_postgres.pl"
        ;;
    rhel|centos|rocky|almalinux|ol)
        CHECK_PG="/usr/local/bin/check_postgres.pl"
        ;;
    *)
        # Fallback: search PATH
        CHECK_PG=$(command -v check_postgres.pl 2>/dev/null || echo "/usr/local/bin/check_postgres.pl")
        ;;
esac

echo "Detected OS : $OS_ID"
echo "check_postgres: $CHECK_PG"

if [ ! -x "$CHECK_PG" ]; then
    echo "[ERROR] check_postgres.pl not found at $CHECK_PG"
    echo "        Run setup/03-check-postgres.md install steps first."
    exit 1
fi

# ── Write cron file ───────────────────────────────────────────────────────────
cat > "$CRON_FILE" <<EOF
# PostgreSQL monitoring — managed by lag_monitor_cron.sh
# OS: $OS_ID | check_postgres: $CHECK_PG
MAILTO="dba@yourcompany.com"
SHELL=/bin/bash

# ── Service UP checks — every minute, all nodes ──────────────────────────────
* * * * * postgres $CHECK_PG --action=connection --host=192.168.1.10 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1
* * * * * postgres $CHECK_PG --action=connection --host=192.168.1.11 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1
* * * * * postgres $CHECK_PG --action=connection --host=192.168.1.12 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1

# ── Replication lag — every minute ───────────────────────────────────────────
* * * * * postgres $CHECK_PG --action=replica_lag --host=192.168.1.10 --dbuser=dba_monitor --warning=30 --critical=120 >> /var/log/pg_lag.log 2>&1

# ── Connection pool saturation — every 5 minutes ─────────────────────────────
*/5 * * * * postgres $CHECK_PG --action=backends --host=192.168.1.10 --dbuser=dba_monitor --warning=80% --critical=90% >> /var/log/pg_monitor.log 2>&1

# ── Replication slot WAL retention — every 5 minutes ─────────────────────────
*/5 * * * * postgres $CHECK_PG --action=replication_slots --host=192.168.1.10 --dbuser=dba_monitor --warning=200M --critical=1G >> /var/log/pg_monitor.log 2>&1

# ── Long-running transactions — every 5 minutes ──────────────────────────────
*/5 * * * * postgres $CHECK_PG --action=txn_time --host=192.168.1.10 --dbuser=dba_monitor --warning=10m --critical=30m >> /var/log/pg_monitor.log 2>&1

# ── Daily report — 8am ───────────────────────────────────────────────────────
0 8 * * * postgres /usr/local/bin/pg_daily_report.sh
EOF

chmod 644 "$CRON_FILE"
echo "Cron file installed: $CRON_FILE"
echo "Adjust node IPs, email, and thresholds before activating."
