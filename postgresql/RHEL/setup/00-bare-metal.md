# Bare Metal Server Preparation — RHEL 8 / 9

Complete every section on **all nodes** (primary and standbys) before installing PostgreSQL.

---

## 1. Hardware Layout — Recommended Mount Points

| Mount Point | Content | Filesystem |
|---|---|---|
| `/` | OS | XFS |
| `/var/lib/pgsql` | PG data | XFS — dedicated disk |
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
/dev/sdb  /var/lib/pgsql  xfs  defaults,noatime,nodiratime,allocsize=1m  0 2
/dev/sdc  /pg/wal          xfs  defaults,noatime,nodiratime               0 2
/dev/sdd  /pg/archive      xfs  defaults,noatime,nodiratime               0 2

mount -a && df -hT | grep xfs
```

### Symlink WAL to Separate Mount (After PostgreSQL Install)

```bash
systemctl stop postgresql-16
mv /var/lib/pgsql/16/data/pg_wal /pg/wal/pg_wal
ln -s /pg/wal/pg_wal /var/lib/pgsql/16/data/pg_wal
chown -h postgres:postgres /var/lib/pgsql/16/data/pg_wal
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

## 4. Disable Transparent Huge Pages — tuned

```bash
dnf install -y tuned
tuned-adm profile throughput-performance
systemctl enable --now tuned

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
# Calculate: shared_buffers(MB) / 2 + 10% headroom
SHARED_BUFFERS_MB=8192      # <CHANGE> match postgresql.conf shared_buffers
REQUIRED=$(( (SHARED_BUFFERS_MB / 2) + (SHARED_BUFFERS_MB / 2 / 10) ))
echo "vm.nr_hugepages = $REQUIRED"

sed -i "s/^vm.nr_hugepages.*=.*/vm.nr_hugepages = ${REQUIRED}/" \
  /etc/sysctl.d/90-postgresql.conf
sysctl -p /etc/sysctl.d/90-postgresql.conf

grep HugePages /proc/meminfo
```

```ini
# postgresql.conf
huge_pages = on
```

---

## 7. CPU Governor — tuned (RHEL)

```bash
# throughput-performance profile already sets governor to performance
tuned-adm profile throughput-performance

# Verify
cpupower frequency-info | grep governor
# or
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

```bash
# Verify (re-login as postgres)
su - postgres -c "ulimit -a" | grep -E "open files|max user processes|stack|locked"
```

---

## 9. Time Synchronization — chrony

```bash
dnf install -y chrony
```

```bash
# /etc/chrony.conf — replace pool lines with internal NTP servers
server ntp1.yourcompany.com iburst
server ntp2.yourcompany.com iburst
maxdistance 1.0
makestep 1.0 3
```

```bash
systemctl enable --now chronyd
chronyc tracking
# Expected: "System time" offset < 1ms
```

---

## 10. NIC Bonding — nmcli

```bash
# Create bond interface
nmcli con add type bond ifname bond-repl con-name bond-repl \
  bond.options "mode=active-backup,miimon=100"

# Attach slave NICs
nmcli con add type ethernet ifname eth1 con-name bond-repl-slave1 master bond-repl
nmcli con add type ethernet ifname eth2 con-name bond-repl-slave2 master bond-repl

# Assign replication IP
nmcli con mod bond-repl ipv4.addresses 10.10.1.10/24 ipv4.method manual   # <CHANGE>

nmcli con up bond-repl
nmcli device status
```

```bash
# Optional: jumbo frames (if switch supports MTU 9000)
nmcli con mod bond-repl 802-3-ethernet.mtu 9000
nmcli con up bond-repl
```

---

## 11. SELinux — PostgreSQL Contexts

```bash
# Allow PostgreSQL to use custom data/archive directories
dnf install -y policycoreutils-python-utils

semanage fcontext -a -t postgresql_db_t    "/var/lib/pgsql(/.*)?"
semanage fcontext -a -t postgresql_db_t    "/pg/wal(/.*)?"
semanage fcontext -a -t postgresql_db_t    "/pg/archive(/.*)?"
semanage fcontext -a -t postgresql_log_t   "/var/log/repmgr(/.*)?"

restorecon -Rv /var/lib/pgsql /pg/wal /pg/archive /var/log/repmgr

# Verify
ls -Z /var/lib/pgsql/
```

---

## 12. PostgreSQL Tuning Hints for Bare Metal

```ini
# /var/lib/pgsql/16/data/postgresql.conf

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
echo "=== RHEL Bare Metal Pre-flight ==="
echo -n "THP:            " && cat /sys/kernel/mm/transparent_hugepage/enabled
echo -n "Swappiness:     " && sysctl -n vm.swappiness
echo -n "Hugepages:      " && grep HugePages_Total /proc/meminfo
echo -n "CPU governor:   " && cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor
echo -n "NTP sync:       " && chronyc tracking | grep "System time"
echo -n "postgres nofile:" && su - postgres -c "ulimit -n"
echo -n "postgres lock:  " && su - postgres -c "ulimit -l"
echo -n "IO scheduler:   " && cat /sys/block/sdb/queue/scheduler
echo -n "XFS data:       " && df -T /var/lib/pgsql
echo -n "WAL mount:      " && df -T /pg/wal 2>/dev/null || echo "not mounted"
echo -n "SELinux:        " && getenforce
echo "=== Done ==="
```
