# YugabyteDB Monitoring

> **Status: Planned**

This section will cover open-source monitoring for YugabyteDB clusters — no Prometheus, no Grafana required.

## Planned Stack

| Tool | Role |
|---|---|
| YugabyteDB built-in UI (YugabyteDB UI) | Cluster topology and tablet health |
| yb-admin CLI | Node checks, tablet leader distribution |
| Netdata | Real-time metrics dashboard |
| check_postgres (YSQL compatible) | Alert checks via YSQL API |
| pg_activity | Live query monitor (YSQL) |

## Planned Coverage

- [ ] Master / TServer UP/DOWN monitoring
- [ ] Tablet replication lag
- [ ] YSQL and YCQL connection monitoring
- [ ] Compaction and SST file monitoring
- [ ] RBAC via YugabyteDB roles (YSQL + YCQL)
- [ ] Failover event notifications
- [ ] Daily health report

## Key Differences from PostgreSQL

| Aspect | PostgreSQL | YugabyteDB |
|---|---|---|
| Replication | Streaming (WAL) | Raft-based (per tablet) |
| Lag metric | `pg_stat_replication` | Tablet follower lag |
| Failover | repmgr | Automatic (Raft election) |
| RBAC | pg_hba + roles | YSQL roles + row-level |
| HA manager | repmgr | Built-in (no external tool) |

## Directory Structure (Planned)

```
yugabyte/
├── README.md
├── setup/
│   ├── 01-yugabyte-ui.md
│   ├── 02-netdata.md
│   └── 03-yb-admin-checks.md
├── monitoring/
│   ├── tablet-lag-monitoring.md
│   └── rbac.md
├── scripts/
│   ├── notify.sh
│   ├── daily_report.sh
│   └── health_cron.sh
└── config/
    └── netdata-yugabyte.conf
```

## Contributing

If you have experience monitoring YugabyteDB clusters, contributions are welcome. Follow the same structure as the [PostgreSQL section](../postgresql/README.md).
