# Database Monitoring

Open-source monitoring stack for distributed databases — no Prometheus, no Grafana required.

## Supported Databases

| Database | Status | Stack |
|---|---|---|
| [PostgreSQL](./postgresql/README.md) | Active | repmgr + Netdata + check_postgres |
| [Cassandra](./cassandra/README.md) | Planned | — |
| [YugabyteDB](./yugabyte/README.md) | Planned | — |

---

## Design Principles

- **Zero paid tooling** — fully open-source
- **No Prometheus / Grafana** dependency
- **Database-isolated** — each database has its own self-contained directory
- **HA-aware** — monitoring covers replication, failover, and lag
- **Least-privilege** — RBAC enforced at every layer

---

## Repository Structure

```
database-monitoring/
├── postgresql/
│   ├── README.md               # Overview & architecture
│   ├── setup/
│   │   ├── 01-repmgr.md        # Replication manager setup
│   │   ├── 02-netdata.md       # Real-time dashboard setup
│   │   └── 03-check-postgres.md # Alert checks setup
│   ├── monitoring/
│   │   ├── lag-monitoring.md   # Replication lag guide + SQL views
│   │   └── rbac.md             # Role-based access control
│   ├── scripts/
│   │   ├── notify.sh           # repmgr event notifications
│   │   ├── pg_daily_report.sh  # Daily health report (email)
│   │   └── lag_monitor_cron.sh # Cron-based lag alert runner
│   └── config/
│       ├── repmgr-primary.conf     # repmgr config template (primary)
│       ├── repmgr-standby.conf     # repmgr config template (standby)
│       ├── netdata-postgres.conf   # Netdata PostgreSQL job config
│       └── pg_hba_template.conf    # pg_hba access control template
├── cassandra/
│   └── README.md               # Planned
└── yugabyte/
    └── README.md               # Planned
```

---

## Quick Start

Go to the relevant database directory and follow the setup guides in order:

```bash
# PostgreSQL
cd postgresql/
# Follow: setup/01-repmgr.md → setup/02-netdata.md → setup/03-check-postgres.md
```

---

## Contributing

When adding a new database, create a top-level directory matching the database name and follow the same structure:

```
<database>/
├── README.md
├── setup/
├── monitoring/
├── scripts/
└── config/
```
