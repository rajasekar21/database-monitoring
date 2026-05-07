#!/bin/bash
# repmgr event notification handler
# Called via event_notification_command in repmgr.conf
# Args: %n=node_id %e=event %s=success %t=timestamp %d=details

NODE_ID=$1
EVENT=$2
SUCCESS=$3
TIMESTAMP=$4
DETAILS=$5

LOG_FILE="/var/log/repmgr/events.log"
EMAIL="dba@yourcompany.com"

echo "[$TIMESTAMP] Node=$NODE_ID Event=$EVENT Success=$SUCCESS | $DETAILS" >> "$LOG_FILE"

# Detect mail command (mailutils on Ubuntu, s-nail/mailx on RHEL)
if command -v mail &>/dev/null; then
    MAIL_CMD="mail"
elif command -v mailx &>/dev/null; then
    MAIL_CMD="mailx"
else
    echo "[WARN] No mail command found — email alert skipped" >> "$LOG_FILE"
    exit 0
fi

# Alert only on critical events
case "$EVENT" in
    primary_failure           | \
    standby_failure           | \
    standby_disconnect        | \
    repmgrd_failover_promote  | \
    repmgrd_failover_follow   | \
    node_rejoin)
        SUBJECT="[PG ALERT] $EVENT on Node $NODE_ID"
        BODY=$(cat <<EOF
PostgreSQL Cluster Event
------------------------
Event     : $EVENT
Node ID   : $NODE_ID
Success   : $SUCCESS
Timestamp : $TIMESTAMP
Details   : $DETAILS

Check cluster status:
  repmgr -f /etc/repmgr.conf cluster show

Log file:
  $LOG_FILE
EOF
)
        echo "$BODY" | $MAIL_CMD -s "$SUBJECT" "$EMAIL"
        ;;
esac
