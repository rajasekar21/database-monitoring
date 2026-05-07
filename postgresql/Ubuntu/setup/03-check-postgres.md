# check_postgres — Alert Checks Setup (Ubuntu 20.04 / 22.04)

---

## Step 1 — Install

```bash
apt install -y check-postgres libdbd-pg-perl mailutils

/usr/bin/check_postgres.pl --version
```

## Step 2 — .pgpass File

```bash
# postgres home on Ubuntu is /var/lib/postgresql/
cat >> /var/lib/postgresql/.pgpass <<EOF
192.168.1.10:5432:*:dba_monitor:your_password
192.168.1.11:5432:*:dba_monitor:your_password
192.168.1.12:5432:*:dba_monitor:your_password
EOF

chmod 600 /var/lib/postgresql/.pgpass
chown postgres:postgres /var/lib/postgresql/.pgpass
```

## Step 3 — Core Checks

Binary path: `/usr/bin/check_postgres.pl`

```bash
# Service UP
check_postgres.pl --action=connection \
  --host=192.168.1.10 --dbuser=dba_monitor --warning=2 --critical=5

# Replication lag
check_postgres.pl --action=replica_lag \
  --host=192.168.1.10 --dbuser=dba_monitor --warning=30 --critical=120

# Replication slot WAL retention
check_postgres.pl --action=replication_slots \
  --host=192.168.1.10 --dbuser=dba_monitor --warning=200M --critical=1G

# Connection saturation
check_postgres.pl --action=backends \
  --host=192.168.1.10 --dbuser=dba_monitor --warning=80% --critical=90%

# Long-running transactions
check_postgres.pl --action=txn_time \
  --host=192.168.1.10 --dbuser=dba_monitor --warning=10m --critical=30m

# Table bloat
check_postgres.pl --action=bloat \
  --host=192.168.1.10 --dbuser=dba_monitor --warning='10 GB' --critical='20 GB'
```

## Step 4 — Install Cron Schedule

```bash
bash scripts/lag_monitor_cron.sh
```

| Exit Code | Meaning |
|---|---|
| 0 | OK |
| 1 | WARNING |
| 2 | CRITICAL |
| 3 | UNKNOWN |
