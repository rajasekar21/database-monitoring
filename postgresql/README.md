# PostgreSQL Monitoring

Open-source monitoring stack for PostgreSQL with streaming replication — no Prometheus, no Grafana.

## Stack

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

## Setup Order

> **Bare metal deployments:** Complete Step 0 on all nodes before anything else.

0. [Bare Metal Server Preparation](./setup/00-bare-metal.md) — storage, kernel, hugepages, ulimits, NTP, NIC bonding
1. [repmgr — Replication Manager](./setup/01-repmgr.md)
2. [Netdata — Real-time Dashboard](./setup/02-netdata.md)
3. [check_postgres — Alert Checks](./setup/03-check-postgres.md)

---

## Monitoring Guides

- [Lag Monitoring — SQL Views & Queries](./monitoring/lag-monitoring.md)
- [RBAC — Role-Based Access Control](./monitoring/rbac.md)

---

## Scripts

| Script | Purpose |
|---|---|
| [notify.sh](./scripts/notify.sh) | repmgr event-driven email alerts |
| [pg_daily_report.sh](./scripts/pg_daily_report.sh) | Daily cluster health report |
| [lag_monitor_cron.sh](./scripts/lag_monitor_cron.sh) | Cron lag check runner |

## Config Templates

| File | Purpose |
|---|---|
| [repmgr-primary.conf](./config/repmgr-primary.conf) | repmgr config for primary node |
| [repmgr-standby.conf](./config/repmgr-standby.conf) | repmgr config for standby nodes |
| [netdata-postgres.conf](./config/netdata-postgres.conf) | Netdata PostgreSQL job |
| [pg_hba_template.conf](./config/pg_hba_template.conf) | pg_hba access control template |

---

## Prerequisites

- Bare metal servers with dedicated disks for data, WAL, and archive (see [00-bare-metal.md](./setup/00-bare-metal.md))
- Ubuntu 20.04 / 22.04 or RHEL 8 / 9
- PostgreSQL 14+
- Streaming replication already configured
- `mailutils` (Ubuntu) or `s-nail` (RHEL) for email notifications
