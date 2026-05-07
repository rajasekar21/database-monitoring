# PostgreSQL Monitoring — Ubuntu 20.04 / 22.04

Open-source monitoring stack for PostgreSQL with streaming replication on Ubuntu 20.04 / 22.04.

## OS Specifics

| Item | Value |
|---|---|
| Package manager | `apt` |
| PG data directory | `/var/lib/postgresql/16/main` |
| PG config directory | `/etc/postgresql/16/main/` |
| PG service | `postgresql@16-main` |
| repmgrd service | `repmgrd` |
| postgres home | `/var/lib/postgresql/` |
| WAL archive dir | `/var/lib/postgresql/wal_archive/` |
| Firewall | `ufw` |
| SELinux | AppArmor (optional) |
| check_postgres path | `/usr/bin/check_postgres.pl` |
| Mail utility | `mailutils` |

## Setup Order

0. [Bare Metal Server Preparation](./setup/00-bare-metal.md)
1. [repmgr — Replication Manager](./setup/01-repmgr.md)
2. [Netdata — Real-time Dashboard](./setup/02-netdata.md)
3. [check_postgres — Alert Checks](./setup/03-check-postgres.md)

## Monitoring Guides

- [Lag Monitoring](./monitoring/lag-monitoring.md)
- [RBAC](./monitoring/rbac.md)

## Scripts

| Script | Purpose |
|---|---|
| [notify.sh](./scripts/notify.sh) | repmgr event email alerts |
| [pg_daily_report.sh](./scripts/pg_daily_report.sh) | Daily health report |
| [lag_monitor_cron.sh](./scripts/lag_monitor_cron.sh) | Cron alert installer |

## Config Templates

| File | Purpose |
|---|---|
| [repmgr-primary.conf](./config/repmgr-primary.conf) | repmgr primary config |
| [repmgr-standby.conf](./config/repmgr-standby.conf) | repmgr standby config |
| [netdata-postgres.conf](./config/netdata-postgres.conf) | Netdata PostgreSQL jobs |
| [pg_hba_template.conf](./config/pg_hba_template.conf) | pg_hba access control |
