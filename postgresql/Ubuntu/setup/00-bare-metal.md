# Bare Metal Server Preparation — Ubuntu 20.04 / 22.04

Complete every section on **all nodes** (primary and standbys) before installing PostgreSQL.

---

## 1. Hardware Layout — Recommended Mount Points

| Mount Point | Content | Filesystem |
|---|---|---|
| `/` | OS | ext4 or XFS |
| `/var/lib/postgresql` | PG data | XFS — dedicated disk |
| `/pg/wal` | WAL (`pg_wal`) | XFS — separate spindle or SSD |
| `/pg/archive` | WAL archive | XFS — separate disk |
| `/var/log` | Logs | XFS |

### NIC Layout

```
eth0  — application / management    192.168.1.x
eth1  — dedicated replication       10.10.1.x
```

---

## 2. Filesystem — Format & Mount Options

```bash
mkfs.xfs -f -d agcount=$(nproc) /dev/sdb    # data disk
mkfs.xfs -f /dev/sdc                          # WAL disk
mkfs.xfs -f /dev/sdd                          # archive disk
```

```bash
# /etc/fstab
/dev/sdb  /var/lib/postgresql  xfs  defaults,noatime,nodiratime,allocsize=1m  0 2
/dev/sdc  /pg/wal               xfs  defaults,noatime,nodiratime               0 2
/dev/sdd  /pg/archive           xfs  defaults,noatime,nodiratime               0 2

mount -a && df -hT | grep xfs
```

### Symlink WAL to Separate Mount (After PostgreSQL Install)

```bash
systemctl stop postgresql@16-main
mv /var/lib/postgresql/16/main/pg_wal /pg/wal/pg_wal
ln -s /pg/wal/pg_wal /var/lib/postgresql/16/main/pg_wal
chown -h postgres:postgres /var/lib/postgresql/16/main/pg_wal
```

---

## 3. I/O Scheduler

```bash
# /etc/udev/rules.d/60-pg-scheduler.rules
ACTION=="add|change", KERNEL=="nvme[0-9]*", ATTR{queue/scheduler}="none"
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="0", ATTR{queue/scheduler}="mq-deadline"
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/rotational}=="1", ATTR{queue/scheduler}="mq-deadline"
ACTION=="add|change", KERNEL=="sd[a-z]", ATTR{queue/nr_requests}="256"
ACTION=="add|change", KERNEL=="nvme[0-9]*", ATTR{queue/nr_requests}="1024"
```

```bash
udevadm control --reload-rules && udevadm trigger --type=devices --action=change
cat /sys/block/sdb/queue/scheduler
```

---

## 4. Disable Transparent Huge Pages — systemd Unit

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

# Verify
cat /sys/kernel/mm/transparent_hugepage/enabled
# Expected: always madvise [never]
```

---

## 5. Kernel Parameters

```bash
cat > /etc/sysctl.d/90-postgresql.conf <<'EOF'
vm.swappiness                = 1
vm.dirty_ratio               = 10
vm.dirty_background_ratio    = 3
vm.dirty_expire_centisecs    = 500
vm.dirty_writeback_centisecs = 100
vm.overcommit_memory         = 2
vm.overcommit_ratio          = 80
vm.nr_hugepages              = 0        # update after Section 6
kernel.sem                   = 250 32000 100 128
kernel.shmmax                = 17179869184
kernel.shmall                = 4194304
net.core.somaxconn            = 65535
net.core.netdev_max_backlog   = 65535
net.core.rmem_max             = 134217728
net.core.wmem_max             = 134217728
net.ipv4.tcp_rmem             = 4096 131072 134217728
net.ipv4.tcp_wmem             = 4096 131072 134217728
net.ipv4.tcp_keepalive_time   = 60
net.ipv4.tcp_keepalive_intvl  = 10
net.ipv4.tcp_keepalive_probes = 6
net.ipv4.tcp_fin_timeout      = 30
net.ipv4.ip_local_port_range  = 1024 65535
net.ipv4.tcp_retries2         = 8
EOF

sysctl --system
sysctl vm.swappiness vm.dirty_ratio kernel.sem
```

---

## 6. Huge Pages

```bash
SHARED_BUFFERS_MB=8192      # <CHANGE> match postgresql.conf shared_buffers
REQUIRED=$(( (SHARED_BUFFERS_MB / 2) + (SHARED_BUFFERS_MB / 2 / 10) ))
echo "vm.nr_hugepages = $REQUIRED"

sed -i "s/^vm.nr_hugepages.*=.*/vm.nr_hugepages = ${REQUIRED}/" \
  /etc/sysctl.d/90-postgresql.conf
sysctl -p /etc/sysctl.d/90-postgresql.conf

grep HugePages /proc/meminfo
```

```ini
# /etc/postgresql/16/main/postgresql.conf
huge_pages = on
```

---

## 7. CPU Governor — cpufrequtils + systemd Unit

```bash
apt install -y cpufrequtils linux-tools-common linux-tools-$(uname -r)
```

```bash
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

# Verify
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
```

---

## 8. ulimits — postgres OS User

```bash
cat > /etc/security/limits.d/99-postgresql.conf <<'EOF'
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
# systemd service override
mkdir -p /etc/systemd/system/postgresql@16-main.service.d/
cat > /etc/systemd/system/postgresql@16-main.service.d/limits.conf <<'EOF'
[Service]
LimitNOFILE=65536
LimitNPROC=65536
LimitSTACK=infinity
LimitMEMLOCK=infinity
EOF

systemctl daemon-reload
```

```bash
# Verify (re-login as postgres)
su - postgres -c "ulimit -a" | grep -E "open files|max user processes|stack|locked"
```

---

## 9. Time Synchronization — chrony

```bash
apt install -y chrony
```

```bash
# /etc/chrony/chrony.conf — replace pool lines with internal NTP servers
server ntp1.yourcompany.com iburst
server ntp2.yourcompany.com iburst
maxdistance 1.0
makestep 1.0 3
```

```bash
systemctl enable --now chrony
chronyc tracking
# Expected: "System time" offset < 1ms
```

---

## 10. NIC Bonding — netplan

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
```

```bash
netplan apply
ip link show bond-repl

# Optional: jumbo frames
# Add mtu: 9000 under bond-repl in the yaml, then netplan apply
```

---

## 11. PostgreSQL Tuning Hints for Bare Metal

```ini
# /etc/postgresql/16/main/postgresql.conf

shared_buffers              = 8GB      # 25% of RAM  <CHANGE>
effective_cache_size        = 24GB     # 75% of RAM  <CHANGE>
work_mem                    = 64MB
maintenance_work_mem        = 1GB
wal_buffers                 = 64MB
checkpoint_completion_target = 0.9
max_wal_size                = 4GB
min_wal_size                = 512MB
effective_io_concurrency    = 200      # SSD; set 1 for HDD
random_page_cost            = 1.1      # SSD; set 4.0 for HDD
huge_pages                  = on
max_worker_processes        = 16       # match CPU cores  <CHANGE>
max_parallel_workers        = 8
max_connections             = 200
```

---

## Pre-flight Checklist

```bash
echo "=== Ubuntu Bare Metal Pre-flight ==="
echo -n "THP:            " && cat /sys/kernel/mm/transparent_hugepage/enabled
echo -n "Swappiness:     " && sysctl -n vm.swappiness
echo -n "Hugepages:      " && grep HugePages_Total /proc/meminfo
echo -n "CPU governor:   " && cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
echo -n "NTP sync:       " && chronyc tracking | grep "System time"
echo -n "postgres nofile:" && su - postgres -c "ulimit -n"
echo -n "postgres lock:  " && su - postgres -c "ulimit -l"
echo -n "IO scheduler:   " && cat /sys/block/sdb/queue/scheduler
echo -n "XFS data:       " && df -T /var/lib/postgresql
echo -n "WAL mount:      " && df -T /pg/wal 2>/dev/null || echo "not mounted"
echo "=== Done ==="
```
