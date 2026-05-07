#!/bin/bash
# repmgr event notification — Ubuntu 20.04 / 22.04
# Mail: mailutils (provides 'mail' command)

NODE_ID=$1; EVENT=$2; SUCCESS=$3; TIMESTAMP=$4; DETAILS=$5

LOG_FILE="/var/log/repmgr/events.log"
EMAIL="dba@yourcompany.com"

echo "[$TIMESTAMP] Node=$NODE_ID Event=$EVENT Success=$SUCCESS | $DETAILS" >> "$LOG_FILE"

case "$EVENT" in
    primary_failure|standby_failure|standby_disconnect|\
    repmgrd_failover_promote|repmgrd_failover_follow|node_rejoin)
        SUBJECT="[PG ALERT] $EVENT on Node $NODE_ID"
        printf "PostgreSQL Cluster Event\n------------------------\nEvent: %s\nNode: %s\nSuccess: %s\nTime: %s\nDetails: %s\n\nCheck: repmgr -f /etc/repmgr.conf cluster show\n" \
          "$EVENT" "$NODE_ID" "$SUCCESS" "$TIMESTAMP" "$DETAILS" \
          | mail -s "$SUBJECT" "$EMAIL"
        ;;
esac
