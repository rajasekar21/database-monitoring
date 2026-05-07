#!/bin/bash
# Daily PostgreSQL cluster health report
# Cron: 0 8 * * * postgres /usr/local/bin/pg_daily_report.sh
# Works on Ubuntu and RHEL — detects OS automatically

REPORT="/tmp/pg_report_$(date +%F).txt"
EMAIL="dba@yourcompany.com"
REPMGR_CONF="/etc/repmgr.conf"
PG_USER="dba_monitor"
REPMGR_USER="repmgr_readonly"

# ── OS detection ──────────────────────────────────────────────────────────────
if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS_ID="${ID}"
else
    OS_ID="unknown"
fi

# Detect mail command
if command -v mail &>/dev/null; then
    MAIL_CMD="mail"
elif command -v mailx &>/dev/null; then
    MAIL_CMD="mailx"
else
    MAIL_CMD=""
fi

# ── Build report ──────────────────────────────────────────────────────────────
{
echo "======================================================"
echo " PostgreSQL Daily Health Report — $(date)"
echo " OS: $OS_ID"
echo "======================================================"

echo -e "\n--- Cluster Status ---"
repmgr -f "$REPMGR_CONF" cluster show

echo -e "\n--- Replication Lag (Live) ---"
psql -U "$PG_USER" -c "SELECT standby_name, total_lag_pretty, write_lag, flush_lag, apply_lag FROM v_replication_status;"

echo -e "\n--- Standby Health ---"
for HOST in 192.168.1.11 192.168.1.12; do
    echo "  Node: $HOST"
    psql -h "$HOST" -U "$PG_USER" -c "SELECT is_standby, replication_delay, lag_status FROM v_standby_health;"
done

echo -e "\n--- Max / Avg Lag Last 24h (repmgr history) ---"
psql -U "$REPMGR_USER" -d repmgr -c "
SELECT
    n.node_name,
    max(mh.replication_lag) AS max_lag,
    avg(mh.replication_lag)::interval(0) AS avg_lag
FROM repmgr.monitoring_history mh
JOIN repmgr.nodes n ON mh.standby_node_id = n.node_id
WHERE mh.recorded_at > now() - interval '24 hours'
GROUP BY n.node_name
ORDER BY max_lag DESC;"

echo -e "\n--- Lag Spikes > 60s Last 24h ---"
psql -U "$REPMGR_USER" -d repmgr -c "
SELECT n.node_name, mh.recorded_at, mh.replication_lag
FROM repmgr.monitoring_history mh
JOIN repmgr.nodes n ON mh.standby_node_id = n.node_id
WHERE mh.replication_lag > interval '60 seconds'
  AND mh.recorded_at > now() - interval '24 hours'
ORDER BY mh.recorded_at DESC
LIMIT 20;"

echo -e "\n--- Active Connections by State ---"
psql -U "$PG_USER" -c "
SELECT state, count(*) AS connections
FROM pg_stat_activity
GROUP BY state
ORDER BY connections DESC;"

echo -e "\n--- Replication Slots ---"
psql -U "$PG_USER" -c "
SELECT slot_name, active, pg_size_pretty(
    pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)
) AS retained_wal
FROM pg_replication_slots
ORDER BY retained_wal DESC;"

echo -e "\n--- Top 5 Largest Databases ---"
psql -U "$PG_USER" -c "
SELECT datname, pg_size_pretty(pg_database_size(datname)) AS size
FROM pg_database
ORDER BY pg_database_size(datname) DESC
LIMIT 5;"

echo -e "\n======================================================"
echo " End of Report"
echo "======================================================"
} > "$REPORT" 2>&1

# Send report
if [ -n "$MAIL_CMD" ]; then
    $MAIL_CMD -s "PostgreSQL Daily Report — $(date +%F)" "$EMAIL" < "$REPORT"
else
    echo "[WARN] No mail command found — report saved to $REPORT only"
fi

rm -f "$REPORT"
