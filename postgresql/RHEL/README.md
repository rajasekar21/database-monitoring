# PostgreSQL Monitoring — RHEL 8 / 9

Open-source monitoring stack for PostgreSQL with streaming replication on RHEL 8 / 9.

## OS Specifics

| Item | Value |
|---|---|
| Package manager | `dnf` |
| PG data directory | `/var/lib/pgsql/16/data` |
| PG config directory | `/var/lib/pgsql/16/data/` |
| PG service | `postgresql-16` |
| repmgrd service | `repmgr16` |
| postgres home | `/var/lib/pgsql/` |
| WAL archive dir | `/var/lib/pgsql/wal_archive/` |
| Firewall | `firewalld` |
| SELinux | Enforcing |
| check_postgres path | `/usr/local/bin/check_postgres.pl` |
| Mail utility | `s-nail` |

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
