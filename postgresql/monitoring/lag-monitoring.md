# Replication Lag Monitoring

Covers SQL views, repmgr history queries, and pg_activity for streaming replication lag visibility.

---

## SQL Views (Run on Primary)

### v_replication_status — Full Cluster Lag Snapshot

```sql
CREATE VIEW v_replication_status AS
SELECT
    application_name                                            AS standby_name,
    client_addr,
    state,
    sync_state,
    pg_wal_lsn_diff(pg_current_wal_lsn(), sent_lsn)            AS pending_send_bytes,
    pg_wal_lsn_diff(pg_current_wal_lsn(), flush_lsn)           AS pending_flush_bytes,
    pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn)          AS total_lag_bytes,
    pg_size_pretty(
        pg_wal_lsn_diff(pg_current_wal_lsn(), replay_lsn)
    )                                                           AS total_lag_pretty,
    write_lag,
    flush_lag,
    replay_lag                                                  AS apply_lag
FROM pg_stat_replication
ORDER BY total_lag_bytes DESC;
```

### v_standby_health — Run on Each Standby

```sql
CREATE VIEW v_standby_health AS
SELECT
    pg_is_in_recovery()                              AS is_standby,
    now() - pg_last_xact_replay_timestamp()          AS replication_delay,
    CASE
        WHEN now() - pg_last_xact_replay_timestamp() > interval '300 seconds' THEN 'CRITICAL'
        WHEN now() - pg_last_xact_replay_timestamp() > interval '60 seconds'  THEN 'WARNING'
        ELSE 'OK'
    END                                              AS lag_status,
    pg_last_wal_receive_lsn()                        AS received_lsn,
    pg_last_wal_replay_lsn()                         AS replayed_lsn,
    pg_wal_lsn_diff(
        pg_last_wal_receive_lsn(),
        pg_last_wal_replay_lsn()
    )                                                AS apply_lag_bytes;
```

---

## Quick Queries

```bash
# Live lag — all standbys (run on primary)
psql -U dba_monitor -c "SELECT standby_name, total_lag_pretty, apply_lag FROM v_replication_status;"

# Sample output:
#  standby_name  | total_lag_pretty | apply_lag
# ---------------+------------------+--------------
#  pg-standby01  | 0 bytes          | 00:00:00.001
#  pg-standby02  | 2 MB             | 00:00:00.891

# Standby health check (run on each standby)
psql -U dba_monitor -c "SELECT * FROM v_standby_health;"
```

---

## repmgr Lag History

repmgrd writes lag to `repmgr.monitoring_history` every `monitor_interval_secs` (default: 5s).

```sql
-- Last 1 hour lag per standby
SELECT
    n.node_name,
    mh.recorded_at,
    mh.replication_lag,
    mh.apply_lag
FROM repmgr.monitoring_history mh
JOIN repmgr.nodes n ON mh.standby_node_id = n.node_id
WHERE mh.recorded_at > now() - interval '1 hour'
ORDER BY mh.recorded_at DESC;

-- Max / avg lag last 24 hours per standby
SELECT
    n.node_name,
    max(mh.replication_lag)  AS max_lag,
    avg(mh.replication_lag)  AS avg_lag,
    min(mh.replication_lag)  AS min_lag
FROM repmgr.monitoring_history mh
JOIN repmgr.nodes n ON mh.standby_node_id = n.node_id
WHERE mh.recorded_at > now() - interval '24 hours'
GROUP BY n.node_name
ORDER BY max_lag DESC;

-- Detect lag spikes > 60 seconds
SELECT
    n.node_name,
    mh.recorded_at,
    mh.replication_lag
FROM repmgr.monitoring_history mh
JOIN repmgr.nodes n ON mh.standby_node_id = n.node_id
WHERE mh.replication_lag > interval '60 seconds'
  AND mh.recorded_at > now() - interval '24 hours'
ORDER BY mh.recorded_at DESC;
```

---

## Replication Slot Monitoring

Unconsumed slots retain WAL and can fill the disk.

```sql
-- Check all replication slots
SELECT
    slot_name,
    plugin,
    slot_type,
    active,
    pg_size_pretty(
        pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)
    ) AS retained_wal
FROM pg_replication_slots
ORDER BY retained_wal DESC;

-- Alert: slots retaining > 1 GB
SELECT slot_name, pg_size_pretty(
    pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)
) AS retained_wal
FROM pg_replication_slots
WHERE pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn) > 1073741824;
```

---

## pg_activity — Live Terminal Monitor

```bash
pip install pg_activity

pg_activity -U dba_monitor -h localhost -p 5432
```

Shows real-time: active queries, wait events, lock waits, idle connections — sorted by duration.

---

## Netdata Lag Metrics

After Netdata setup, navigate to:

```
http://<node>:19999 → PostgreSQL → Replication → Standby Delta
```

Charts available:
- **Standby Delta** — lag in bytes over time
- **Replication Slot Files** — WAL retained per slot
- **WAL Writes** — write rate on primary
