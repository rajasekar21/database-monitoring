#!/bin/bash
# Installs /etc/cron.d/pg_monitoring — Ubuntu 20.04 / 22.04
# Run as root: bash lag_monitor_cron.sh

CRON_FILE="/etc/cron.d/pg_monitoring"
CHECK_PG="/usr/bin/check_postgres.pl"

if [ ! -x "$CHECK_PG" ]; then
    echo "[ERROR] $CHECK_PG not found. Run setup/03-check-postgres.md first."
    exit 1
fi

cat > "$CRON_FILE" <<EOF
# PostgreSQL monitoring — Ubuntu 20.04/22.04
MAILTO="dba@yourcompany.com"
SHELL=/bin/bash

# Service UP — every minute
* * * * * postgres $CHECK_PG --action=connection --host=192.168.1.10 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1
* * * * * postgres $CHECK_PG --action=connection --host=192.168.1.11 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1
* * * * * postgres $CHECK_PG --action=connection --host=192.168.1.12 --dbuser=dba_monitor --warning=1 --critical=3 >> /var/log/pg_monitor.log 2>&1

# Replication lag — every minute
* * * * * postgres $CHECK_PG --action=replica_lag --host=192.168.1.10 --dbuser=dba_monitor --warning=30 --critical=120 >> /var/log/pg_lag.log 2>&1

# Connection saturation — every 5 minutes
*/5 * * * * postgres $CHECK_PG --action=backends --host=192.168.1.10 --dbuser=dba_monitor --warning=80% --critical=90% >> /var/log/pg_monitor.log 2>&1

# Replication slot WAL — every 5 minutes
*/5 * * * * postgres $CHECK_PG --action=replication_slots --host=192.168.1.10 --dbuser=dba_monitor --warning=200M --critical=1G >> /var/log/pg_monitor.log 2>&1

# Long-running transactions — every 5 minutes
*/5 * * * * postgres $CHECK_PG --action=txn_time --host=192.168.1.10 --dbuser=dba_monitor --warning=10m --critical=30m >> /var/log/pg_monitor.log 2>&1

# Daily report — 8am
0 8 * * * postgres /usr/local/bin/pg_daily_report.sh
EOF

chmod 644 "$CRON_FILE"
echo "Installed: $CRON_FILE"
echo "Adjust node IPs, email, and thresholds before activating."
