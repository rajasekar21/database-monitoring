# PostgreSQL Monitoring

Open-source monitoring stack for PostgreSQL with streaming replication on bare metal servers.
No Prometheus. No Grafana. Full OS isolation.

## Choose Your OS

| OS | Directory | Status |
|---|---|---|
| [RHEL 8 / 9](./RHEL/README.md) | `postgresql/RHEL/` | Active |
| [Ubuntu 20.04 / 22.04](./Ubuntu/README.md) | `postgresql/Ubuntu/` | Active |

---

## Stack (Both OS)

| Tool | Role | Interface |
|---|---|---|
| **repmgr** | Replication management + auto-failover | CLI + DB table |
| **Netdata** | Real-time metrics dashboard | Web `:19999` |
| **check_postgres** | Threshold alerting | Cron + email/log |
| **pg_activity** | Live query/connection monitor | Terminal TUI |

---

## Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    MONITORING STACK                         │
│                                                             │
│  ┌──────────┐    ┌──────────┐    ┌────────────────────┐    │
│  │ repmgrd  │    │ Netdata  │    │  check_postgres    │    │
│  │(all nodes)│   │(all nodes)│   │  (cron alerts)     │    │
│  └────┬─────┘    └────┬─────┘    └─────────┬──────────┘    │
│       │               │                     │               │
│       ▼               ▼                     ▼               │
│  Failover +      Web Dashboard         Email/Log            │
│  Lag History     :19999                Threshold Alerts     │
└─────────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────────┐
│                   CLUSTER TOPOLOGY                          │
│                                                             │
│   pg-primary (node 1)        192.168.1.10                  │
│        │                                                    │
│        ├──── pg-standby01 (node 2)  192.168.1.11           │
│        └──── pg-standby02 (node 3)  192.168.1.12           │
│                                                             │
│   Replication: streaming (async/sync configurable)         │
└─────────────────────────────────────────────────────────────┘
```

---

## Directory Structure

```
postgresql/
├── README.md               ← this file
├── RHEL/
│   ├── README.md
│   ├── setup/
│   │   ├── 00-bare-metal.md    bare metal prep (RHEL-specific)
│   │   ├── 01-repmgr.md        repmgr install & config
│   │   ├── 02-netdata.md       Netdata + firewalld + SELinux
│   │   └── 03-check-postgres.md alert checks (manual install)
│   ├── monitoring/
│   │   ├── lag-monitoring.md   SQL views + repmgr history queries
│   │   └── rbac.md             roles, pg_hba, sudoers, .pgpass
│   ├── scripts/
│   │   ├── notify.sh
│   │   ├── pg_daily_report.sh
│   │   └── lag_monitor_cron.sh
│   └── config/
│       ├── repmgr-primary.conf
│       ├── repmgr-standby.conf
│       ├── netdata-postgres.conf
│       └── pg_hba_template.conf
└── Ubuntu/
    ├── README.md
    ├── setup/
    │   ├── 00-bare-metal.md    bare metal prep (Ubuntu-specific)
    │   ├── 01-repmgr.md        repmgr install & config
    │   ├── 02-netdata.md       Netdata + ufw
    │   └── 03-check-postgres.md alert checks (apt install)
    ├── monitoring/
    │   ├── lag-monitoring.md
    │   └── rbac.md
    ├── scripts/
    │   ├── notify.sh
    │   ├── pg_daily_report.sh
    │   └── lag_monitor_cron.sh
    └── config/
        ├── repmgr-primary.conf
        ├── repmgr-standby.conf
        ├── netdata-postgres.conf
        └── pg_hba_template.conf
```
