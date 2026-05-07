# Cassandra Monitoring

> **Status: Planned**

This section will cover open-source monitoring for Apache Cassandra clusters — no Prometheus, no Grafana required.

## Planned Stack

| Tool | Role |
|---|---|
| Instaclustr Cassandra Exporter / Metrics Collector | Node and cluster metrics |
| Cassandra Reaper | Repair scheduling + cluster health |
| Netdata (cassandra plugin) | Real-time dashboard |
| DataStax OpsCenter (OSS) | Topology and performance |
| nodetool | CLI health checks and lag equivalent |

## Planned Coverage

- [ ] Node UP/DOWN monitoring
- [ ] Replication consistency checks
- [ ] Compaction lag and pending tasks
- [ ] Read/write latency tracking
- [ ] RBAC via Cassandra internal roles
- [ ] Alert scripts (equivalent of check_postgres)
- [ ] Daily health report

## Directory Structure (Planned)

```
cassandra/
├── README.md
├── setup/
│   ├── 01-reaper.md
│   ├── 02-netdata.md
│   └── 03-nodetool-checks.md
├── monitoring/
│   ├── lag-monitoring.md
│   └── rbac.md
├── scripts/
│   ├── notify.sh
│   ├── daily_report.sh
│   └── health_cron.sh
└── config/
    ├── reaper.yaml
    └── netdata-cassandra.conf
```

## Contributing

If you have experience monitoring Cassandra clusters, contributions are welcome. Follow the same structure as the [PostgreSQL section](../postgresql/README.md).
