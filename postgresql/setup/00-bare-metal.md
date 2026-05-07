# Bare Metal Server Preparation

Pre-requisite for all nodes (primary and standbys) before installing PostgreSQL or any monitoring tool.
Complete every section on **all nodes** unless marked otherwise.

---

## OS Reference

| Item | Ubuntu 20.04 / 22.04 | RHEL 8 / 9 |
|---|---|---|
| Filesystem (recommended) | XFS or ext4 | XFS |
| I/O scheduler tool | `tuned` or manual `/sys` | `tuned` |
| NIC bonding tool | `netplan` + `networkd` | `nmcli` / `nmtui` |
| Time sync daemon | `chrony` or `systemd-timesyncd` | `chrony` |
| Hugepages config | `/etc/sysctl.d/` | `/etc/sysctl.d/` |
| THP disable | `rc.local` or `tuned` | `tuned` |
| CPU governor | `cpufrequtils` | `tuned` |
| ulimits | `/etc/security/limits.d/` | `/etc/security/limits.d/` |
| SELinux | AppArmor (not default on Ubuntu) | SELinux (enforcing) |

---

## 1. Hardware Prerequisites

### Recommended Layout — Separate Mount Points

| Mount Point | Content | Filesystem | Notes |
|---|---|---|---|
| `/` | OS | XFS / ext4 | 50 GB min |
| `/var/lib/postgresql` (Ubuntu) `/var/lib/pgsql` (RHEL) | PG data | XFS | Dedicated disk/LUN |
| `/pg/wal` | WAL (`pg_wal`) | XFS | Separate spindle or SSD |
| `/pg/archive` | WAL archive | XFS | Separate disk |
| `/var/log` | All logs | XFS / ext4 | Separate disk |

> Keeping WAL on a separate mount isolates write spikes from the data directory and makes recovery predictable.

### NIC Layout

```
eth0  — application / management traffic   (192.168.1.x)
eth1  — dedicated replication traffic      (10.10.1.x)
```

Dedicated replication NIC prevents application burst from delaying WAL streaming.

---

## 2. Filesystem — Format & Mount Options

### XFS (Recommended for Both OS)

```bash
# Format data disk
mkfs.xfs -f -d agcount=$(nproc) /dev/sdb

# Format WAL disk
mkfs.xfs -f /dev/sdc
```

```bash
# /etc/fstab entries
# noatime: skip access time updates on every read
# nodiratime: same for directories
# allocsize=1m: larger preallocation — reduces fragmentation under heavy write

/dev/sdb  /var/lib/postgresql  xfs  defaults,noatime,nodiratime,allocsize=1m  0 2   # Ubuntu
/dev/sdb  /var/lib/pgsql       xfs  defaults,noatime,nodiratime,allocsize=1m  0 2   # RHEL
/dev/sdc  /pg/wal              xfs  defaults,noatime,nodiratime                0 2
/dev/sdd  /pg/archive          xfs  defaults,noatime,nodiratime                0 2
```

```bash
mount -a
# Verify
df -hT | grep xfs
```

### Symlink WAL to Separate Mount (After PostgreSQL Install)

```bash
# Ubuntu
systemctl stop postgresql@16-main
mv /var/lib/postgresql/16/main/pg_wal /pg/wal/pg_wal
ln -s /pg/wal/pg_wal /var/lib/postgresql/16/main/pg_wal
chown -h postgres:postgres /var/lib/postgresql/16/main/pg_wal

# RHEL
systemctl stop postgresql-16
mv /var/lib/pgsql/16/data/pg_wal /pg/wal/pg_wal
ln -s /pg/wal/pg_wal /var/lib/pgsql/16/data/pg_wal
chown -h postgres:postgres /var/lib/pgsql/16/data/pg_wal
```

---

## 3. I/O Scheduler

### Check Current Scheduler

```bash
cat /sys/block/sdb/queue/scheduler
# e.g.: [mq-deadline] kyber bfq none
```

| Disk Type | Recommended Scheduler |
|---|---|
| NVMe SSD | `none` |
| SATA/SAS SSD | `mq-deadline` |
| HDD (spinning) | `mq-deadline` |

### Set Permanently via udev Rule (Both OS)

```bash
# /etc/udev/rules.d/60-pg-scheduler.rules

# NVMe — no scheduler needed
ACTION=="add|change", KERNEL=="nvme[0-9]*", ATTR{queue/scheduler}="none"

# SSD (SATA/SAS) — mq-deadline
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"

# HDD — mq-deadline with read_expire tuning
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="mq-deadline"
```

```bash
udevadm control --reload-rules
udevadm trigger --type=devices --action=change

# Verify
cat /sys/block/sdb/queue/scheduler
```

### Also Set Queue Depth

```bash
# /etc/udev/rules.d/60-pg-scheduler.rules (add to same file)
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/nr_requests}="256"
ACTION=="add|change", KERNEL=="nvme[0-9]*", ATTR{queue/nr_requests}="1024"
```

---

## 4. Disable Transparent Huge Pages (THP)

THP causes latency spikes and memory fragmentation under PostgreSQL workloads.

### Ubuntu — systemd Unit

```bash
cat > /etc/systemd/system/disable-thp.service <<'EOF'
[Unit]
Description=Disable Transparent Huge Pages
DefaultDependencies=no
After=sysinit.target local-fs.target
Before=postgresql.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo never > /sys/kernel/mm/transparent_hugepage/enabled'
ExecStart=/bin/sh -c 'echo never > /sys/kernel/mm/transparent_hugepage/defrag'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now disable-thp
```

### RHEL — tuned Profile

```bash
# Check active profile
tuned-adm active

# Use throughput-performance or create custom profile
tuned-adm profile throughput-performance

# Verify THP is disabled
cat /sys/kernel/mm/transparent_hugepage/enabled
# Expected: always madvise [never]
```

---

## 5. Kernel Parameters (sysctl)

Apply on all nodes:

```bash
cat > /etc/sysctl.d/90-postgresql.conf <<'EOF'
# ── Virtual Memory ────────────────────────────────────────────────────────────
# Keep swap usage minimal; PostgreSQL manages its own memory
vm.swappiness = 1

# Reduce dirty page writeback pressure
vm.dirty_ratio            = 10
vm.dirty_background_ratio = 3
vm.dirty_expire_centisecs = 500
vm.dirty_writeback_centisecs = 100

# Overcommit — PostgreSQL pre-allocates shared_buffers at startup
vm.overcommit_memory = 2
vm.overcommit_ratio  = 80

# ── Huge Pages ────────────────────────────────────────────────────────────────
# Set after calculating shared_buffers size — see Section 6
vm.nr_hugepages = 0             # placeholder — update per Section 6

# ── Semaphores — PostgreSQL needs many IPC semaphores ─────────────────────────
# Format: semmsl semmns semopm semmni
kernel.sem = 250 32000 100 128

# ── Shared Memory ─────────────────────────────────────────────────────────────
kernel.shmmax = 17179869184     # 16 GB — adjust to RAM size
kernel.shmall = 4194304

# ── Network ──────────────────────────────────────────────────────────────────
net.core.somaxconn              = 65535
net.core.netdev_max_backlog     = 65535
net.core.rmem_max               = 134217728
net.core.wmem_max               = 134217728
net.ipv4.tcp_rmem               = 4096 131072 134217728
net.ipv4.tcp_wmem               = 4096 131072 134217728
net.ipv4.tcp_keepalive_time     = 60
net.ipv4.tcp_keepalive_intvl    = 10
net.ipv4.tcp_keepalive_probes   = 6
net.ipv4.tcp_fin_timeout        = 30
net.ipv4.ip_local_port_range    = 1024 65535

# Replication network — reduce retransmit window for faster lag detection
net.ipv4.tcp_retries2           = 8
EOF

sysctl --system

# Verify
sysctl vm.swappiness vm.dirty_ratio kernel.sem
```

---

## 6. Huge Pages

Huge pages reduce TLB pressure for large `shared_buffers`. Required when `shared_buffers` > 8 GB.

### Calculate Required Pages

```bash
# Run AFTER PostgreSQL is installed and shared_buffers is configured
# Get the PostgreSQL postmaster PID
PG_PID=$(head -1 /var/lib/postgresql/16/main/postmaster.pid 2>/dev/null || \
         head -1 /var/lib/pgsql/16/data/postmaster.pid)

# Check VmPeak from /proc to see how many huge pages are needed
grep -i hugepages /proc/${PG_PID}/status

# Quick formula: shared_buffers / hugepage_size + 10% headroom
# Hugepage size is usually 2 MB
SHARED_BUFFERS_MB=8192          # <CHANGE> match your shared_buffers setting
HUGEPAGE_SIZE_MB=2
REQUIRED=$(( (SHARED_BUFFERS_MB / HUGEPAGE_SIZE_MB) + (SHARED_BUFFERS_MB / HUGEPAGE_SIZE_MB / 10) ))
echo "Recommended vm.nr_hugepages = $REQUIRED"
```

### Apply

```bash
# Update the sysctl file from Section 5
sed -i "s/^vm.nr_hugepages = 0/vm.nr_hugepages = ${REQUIRED}/" \
  /etc/sysctl.d/90-postgresql.conf

sysctl -p /etc/sysctl.d/90-postgresql.conf

# Verify allocation
grep HugePages /proc/meminfo
```

### Enable in postgresql.conf

```ini
huge_pages = on       # PostgreSQL will use huge pages if available
```

---

## 7. CPU Governor — Performance Mode

Prevents CPU frequency scaling from adding latency spikes.

### Ubuntu

```bash
apt install -y cpufrequtils

# Set all CPUs to performance
for cpu in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
    echo performance > $cpu
done

# Persist via rc.local or systemd
cat > /etc/systemd/system/cpu-performance.service <<'EOF'
[Unit]
Description=Set CPU governor to performance
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/bin/bash -c 'for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do echo performance > $f; done'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
systemctl enable --now cpu-performance
```

### RHEL

```bash
dnf install -y tuned

# throughput-performance profile sets CPU governor to performance
tuned-adm profile throughput-performance

systemctl enable --now tuned

# Verify
tuned-adm active
cpupower frequency-info | grep governor
```

---

## 8. ulimits — postgres OS User

```bash
cat > /etc/security/limits.d/99-postgresql.conf <<'EOF'
# PostgreSQL process limits
postgres  soft  nofile    65536
postgres  hard  nofile    65536
postgres  soft  nproc     65536
postgres  hard  nproc     65536
postgres  soft  stack     unlimited
postgres  hard  stack     unlimited
postgres  soft  memlock   unlimited
postgres  hard  memlock   unlimited
EOF
```

```bash
# Verify after re-login as postgres
su - postgres -c "ulimit -a" | grep -E "open files|max user processes|stack size|max locked"
```

### systemd Service Override (also required for systemd-managed PostgreSQL)

```bash
# Ubuntu
mkdir -p /etc/systemd/system/postgresql@16-main.service.d/
cat > /etc/systemd/system/postgresql@16-main.service.d/limits.conf <<'EOF'
[Service]
LimitNOFILE=65536
LimitNPROC=65536
LimitSTACK=infinity
LimitMEMLOCK=infinity
EOF

# RHEL
mkdir -p /etc/systemd/system/postgresql-16.service.d/
cat > /etc/systemd/system/postgresql-16.service.d/limits.conf <<'EOF'
[Service]
LimitNOFILE=65536
LimitNPROC=65536
LimitSTACK=infinity
LimitMEMLOCK=infinity
EOF

systemctl daemon-reload
```

---

## 9. Time Synchronization

Clock drift causes replication timestamp skew and false lag readings. Chrony is mandatory.

### Ubuntu

```bash
apt install -y chrony
systemctl enable --now chrony
```

### RHEL

```bash
dnf install -y chrony
systemctl enable --now chronyd
```

### Configure NTP Servers (Both OS)

```bash
# /etc/chrony.conf (Ubuntu) or /etc/chrony.conf (RHEL — same file)

# Replace pool lines with your internal NTP servers
server ntp1.yourcompany.com iburst
server ntp2.yourcompany.com iburst

# Restrict drift to a low maximum
maxdistance 1.0
makestep 1.0 3
```

```bash
# Restart and verify
# Ubuntu
systemctl restart chrony && chronyc tracking

# RHEL
systemctl restart chronyd && chronyc tracking

# Expected: "System time" offset < 1ms on all nodes
```

---

## 10. NIC Bonding — Replication Network HA

Prevents replication disruption from a single NIC failure.

### Ubuntu — netplan

```yaml
# /etc/netplan/01-bond.yaml
network:
  version: 2
  ethernets:
    eth1: {}
    eth2: {}
  bonds:
    bond-repl:
      interfaces: [eth1, eth2]
      addresses: [10.10.1.10/24]       # <CHANGE> replication IP
      parameters:
        mode: active-backup
        primary: eth1
        mii-monitor-interval: 100
      nameservers:
        addresses: []
```

```bash
netplan apply
ip link show bond-repl
```

### RHEL — nmcli

```bash
# Create bond
nmcli con add type bond ifname bond-repl con-name bond-repl \
  bond.options "mode=active-backup,miimon=100"

# Add slave NICs
nmcli con add type ethernet ifname eth1 con-name bond-repl-slave1 master bond-repl
nmcli con add type ethernet ifname eth2 con-name bond-repl-slave2 master bond-repl

# Assign replication IP
nmcli con mod bond-repl ipv4.addresses 10.10.1.10/24 ipv4.method manual

nmcli con up bond-repl
nmcli device status
```

### Jumbo Frames (Optional — if switch supports it)

```bash
# Ubuntu
ip link set bond-repl mtu 9000
# Persist: add mtu: 9000 under bond-repl in netplan config

# RHEL
nmcli con mod bond-repl 802-3-ethernet.mtu 9000
nmcli con up bond-repl
```

---

## 11. PostgreSQL Tuning for Bare Metal

Update `postgresql.conf` after installation. Scale to available RAM.

```ini
# ── Memory — scale to server RAM ─────────────────────────────────────────────
# shared_buffers: 25% of total RAM
shared_buffers           = 8GB          # <CHANGE> 25% of RAM

# effective_cache_size: 75% of total RAM (hint to query planner only)
effective_cache_size     = 24GB         # <CHANGE> 75% of RAM

# work_mem: RAM / (max_connections × 2) — conservative starting point
work_mem                 = 64MB         # <CHANGE>

# maintenance_work_mem: for VACUUM, CREATE INDEX, etc.
maintenance_work_mem     = 1GB          # <CHANGE>

# ── WAL ───────────────────────────────────────────────────────────────────────
wal_buffers              = 64MB         # set to 1/32 of shared_buffers, max 64MB
checkpoint_completion_target = 0.9
max_wal_size             = 4GB
min_wal_size             = 512MB

# ── I/O ───────────────────────────────────────────────────────────────────────
# SSD: set to number of concurrent I/O operations the disk supports
effective_io_concurrency = 200          # SSD — set to 1 for HDD

# random_page_cost: 1.1 for SSD, 4.0 for HDD
random_page_cost         = 1.1          # SSD

# ── Huge Pages ────────────────────────────────────────────────────────────────
huge_pages               = on           # requires vm.nr_hugepages set in Section 6

# ── Parallelism ───────────────────────────────────────────────────────────────
max_worker_processes     = 16           # <CHANGE> match CPU cores
max_parallel_workers     = 8            # <CHANGE> half of max_worker_processes
max_parallel_workers_per_gather = 4

# ── Connection ────────────────────────────────────────────────────────────────
max_connections          = 200          # <CHANGE> size with PgBouncer in mind
```

---

## 12. NUMA Awareness

On multi-socket servers, NUMA topology affects memory latency. Verify and optionally pin PostgreSQL to a single NUMA node.

```bash
# Check NUMA topology
numactl --hardware
lstopo --of txt 2>/dev/null || hwloc-info

# Check if PostgreSQL is NUMA-aware (check memory policy)
PG_PID=$(head -1 /var/lib/postgresql/16/main/postmaster.pid 2>/dev/null || \
         head -1 /var/lib/pgsql/16/data/postmaster.pid)
numastat -p $PG_PID
```

```bash
# Pin PostgreSQL to NUMA node 0 (single-socket workload)
# Ubuntu — add to systemd override
cat >> /etc/systemd/system/postgresql@16-main.service.d/limits.conf <<'EOF'
ExecStartPre=/bin/numactl --cpunodebind=0 --membind=0
EOF

# RHEL
cat >> /etc/systemd/system/postgresql-16.service.d/limits.conf <<'EOF'
ExecStartPre=/bin/numactl --cpunodebind=0 --membind=0
EOF

systemctl daemon-reload
```

---

## Pre-flight Checklist

Run on every node before proceeding to `01-repmgr.md`:

```bash
echo "=== Bare Metal Pre-flight Check ==="

echo -n "THP disabled:       " && cat /sys/kernel/mm/transparent_hugepage/enabled
echo -n "Swappiness:         " && sysctl -n vm.swappiness
echo -n "Huge pages:         " && grep HugePages_Total /proc/meminfo
echo -n "CPU governor:       " && cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || echo "N/A"
echo -n "NTP sync:           " && chronyc tracking | grep "System time"
echo -n "postgres nofile:    " && su - postgres -c "ulimit -n"
echo -n "postgres memlock:   " && su - postgres -c "ulimit -l"
echo -n "I/O scheduler sdb:  " && cat /sys/block/sdb/queue/scheduler
echo -n "XFS data mount:     " && df -T /var/lib/postgresql 2>/dev/null || df -T /var/lib/pgsql
echo -n "WAL mount:          " && df -T /pg/wal 2>/dev/null || echo "not mounted separately"

echo "=== Done ==="
```

Expected output on a correctly prepared node:

```
THP disabled:       always madvise [never]
Swappiness:         1
Huge pages:         HugePages_Total: 4096
CPU governor:       performance
NTP sync:           System time     :  +0.000012345 seconds
postgres nofile:    65536
postgres memlock:   unlimited
I/O scheduler sdb:  [mq-deadline]
XFS data mount:     /dev/sdb xfs  ...
WAL mount:          /dev/sdc xfs  ...
```
