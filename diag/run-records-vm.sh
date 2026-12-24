#!/bin/bash
# The three log mounts of handbook-diag on a read only root, across a real kernel panic (chapter 8).
# The guest boots an ext4 root image read only, with /var/lib backed by memory as read-only-rootfs does.
# Boot 1 crashes a process, then panics the kernel. Boot 2 looks for the core dump and the panic log.
# Needs qemu-system-x86_64, systemd, systemd-coredump, udev, zstd, apt-get, mke2fs and the kernel of
# ../verity-vm/prepare-kernel.sh (KERNEL and KMODS point elsewhere). No root and no KVM.
# BINDS can name the files directory of the volatile-binds recipe of OpenEmbedded-Core; without it the
# script uses a small stand-in unit of the same name. Writes out/records-vm.txt.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd); DIAG=$HERE/../meta-handbook/recipes-core/handbook-diag/files
KERNEL=${KERNEL:-$HERE/../verity-vm/kernel/vmlinuz}
KMODS=${KMODS:-$HERE/../verity-vm/kernel/x/lib/modules}
BINDS=${BINDS:-}
W=$HERE/work-records; R=$W/root; rm -rf "$W"; mkdir -p "$W" "$HERE/out"
mkdir -p "$R"/{usr/bin,usr/sbin,usr/lib64,usr/lib/systemd/system,usr/lib/udev/rules.d,usr/lib/sysctl.d,data,proc,sys,dev,run,tmp}
mkdir -p "$R"/var/{log/journal,lib/systemd,volatile,tmp} "$R"/etc/systemd/{system,journald.conf.d,coredump.conf.d,pstore.conf.d}
for d in bin sbin lib lib64; do ln -s usr/$d "$R/$d"; done

copy() {   # copy program ...: the file and the shared libraries that ldd reports
    for p in "$@"; do
        mkdir -p "$R$(dirname "$p")"; cp -L "$p" "$R$p"
        ldd "$p" 2>/dev/null | awk '/=>/ {print $3} /^[ \t]*\/lib/ {print $1}' | grep '^/' | while read -r l; do
            d=$(dirname "$l" | sed 's|^/lib|/usr/lib|'); mkdir -p "$R$d"; [ -e "$R$d/$(basename "$l")" ] || cp -L "$l" "$R$d/"
        done
    done
}
S=/usr/lib/systemd
copy $S/systemd $S/systemd-journald $S/systemd-shutdown $S/systemd-remount-fs $S/systemd-sysctl \
    $S/systemd-coredump $S/systemd-pstore $S/system-generators/systemd-fstab-generator
[ -e $S/systemd-executor ] && copy $S/systemd-executor
copy /usr/bin/{journalctl,systemctl,mount,umount,mountpoint,findmnt,ls,sh,cat,cp,rm,mkdir,sleep,sync,grep,find,sed,tr,tail,wc}
copy "$(command -v insmod)"
udevadm=$(command -v udevadm); copy "$udevadm"; ln -s "$udevadm" "$R$S/systemd-udevd"
for l in "$(dirname "$(ls /usr/lib/*-linux-gnu/systemd/libsystemd-shared-*.so | head -1)")"/*.so; do copy "$l"; done

for u in sysinit.target basic.target local-fs.target local-fs-pre.target multi-user.target shutdown.target umount.target final.target \
    reboot.target poweroff.target systemd-reboot.service systemd-poweroff.service sockets.target paths.target timers.target \
    slices.target swap.target -.slice system.slice systemd-journald.service systemd-journald.socket \
    systemd-journald-dev-log.socket systemd-journal-flush.service systemd-udevd.service systemd-udevd-control.socket \
    systemd-udevd-kernel.socket systemd-udev-trigger.service systemd-remount-fs.service systemd-sysctl.service \
    systemd-coredump.socket systemd-coredump@.service systemd-pstore.service; do
    [ -e $S/system/$u ] && cp $S/system/$u "$R$S/system/"
done
U=$R$S/system; mkdir -p "$U/sysinit.target.wants" "$U/sockets.target.wants"
for u in systemd-journald.service systemd-journal-flush.service systemd-udevd.service systemd-udev-trigger.service \
    systemd-sysctl.service systemd-pstore.service; do ln -s ../$u "$U/sysinit.target.wants/"; done
for u in systemd-journald.socket systemd-journald-dev-log.socket systemd-udevd-control.socket systemd-udevd-kernel.socket \
    systemd-coredump.socket; do ln -s ../$u "$U/sockets.target.wants/"; done
cp /usr/lib/udev/rules.d/{50-udev-default,60-persistent-storage,99-systemd}.rules "$R/usr/lib/udev/rules.d/"
cp /usr/lib/sysctl.d/50-coredump.conf "$R/usr/lib/sysctl.d/"
printf 'root:x:0:0:root:/:/bin/sh\nsystemd-coredump:x:991:991::/:/bin/false\n' > "$R/etc/passwd"
printf 'root:x:0:\nsystemd-journal:x:190:\ndisk:x:6:\ntty:x:5:\nkmem:x:9:\nsystemd-coredump:x:991:\n' > "$R/etc/group"
: > "$R/etc/machine-id"
printf 'LABEL=data /data ext4 defaults,noatime,nofail 0 0\ntmpfs /var/volatile tmpfs defaults 0 0\ntmpfs /var/tmp tmpfs defaults 0 0\ntmpfs /tmp tmpfs defaults 0 0\n' > "$R/etc/fstab"
ln -s $S/system/multi-user.target "$R/etc/systemd/system/default.target"

# /var/lib in memory, the part of read-only-rootfs that matters here
if [ -n "$BINDS" ]; then
    mkdir -p "$R/sbin" && cp "$BINDS/mount-copybind" "$R/usr/sbin/"; chmod 755 "$R/usr/sbin/mount-copybind"
    sed -e 's#@what@#/var/volatile/lib#g; s#@where@#/var/lib#g; s#@whatparent@#/var/volatile#g; s#@whereparent@#/var#g' \
        -e 's#@avoid_overlayfs@#0#g' "$BINDS/volatile-binds.service.in" > "$R/etc/systemd/system/var-volatile-lib.service"
    binds="the volatile-binds unit of OpenEmbedded-Core"
else
    cat > "$R/etc/systemd/system/var-volatile-lib.service" <<'P'
[Unit]
Description=Stand-in for volatile-binds: /var/lib in memory
DefaultDependencies=no
Before=local-fs.target
RequiresMountsFor=/var/volatile
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/bin/sh -c 'mkdir -p /var/volatile/lib && cp -a /var/lib/. /var/volatile/lib/ && mount --bind /var/volatile/lib /var/lib'
[Install]
WantedBy=local-fs.target
P
    binds="a stand-in for volatile-binds"
fi
mkdir -p "$R/etc/systemd/system/local-fs.target.wants" "$R/etc/systemd/system/multi-user.target.wants"
ln -s ../var-volatile-lib.service "$R/etc/systemd/system/local-fs.target.wants/"

# the files of the layer that the test is about
cp "$DIAG/10-handbook-journald.conf" "$R/etc/systemd/journald.conf.d/"
cp "$DIAG/10-handbook-coredump.conf" "$R/etc/systemd/coredump.conf.d/"
cp "$DIAG/10-handbook-pstore.conf" "$R/etc/systemd/pstore.conf.d/"
for m in "$DIAG"/*.mount; do
    cp "$m" "$R/etc/systemd/system/"; ln -s "../$(basename "$m")" "$R/etc/systemd/system/local-fs.target.wants/"
done

# overlayfs for the volatile bind, and pstore in RAM: on a board the device tree node reserves the region
if [ -z "$(find "$KMODS" -name ramoops.ko.zst)" ]; then   # ramoops is in the extra modules package
    V=$(cat "$(dirname "$KERNEL")/version")
    (mkdir -p "$W/extra" && cd "$W/extra" && apt-get download "linux-modules-extra-$V" >/dev/null && dpkg-deb -x ./*.deb x)
fi
for m in overlay reed_solomon ramoops; do
    zstd -dqf "$(find "$KMODS" "$W" -name "$m.ko.zst" | head -1)" -o "$R/$m.ko"
done
cat > "$R/etc/systemd/system/ramoops.service" <<'P'
[Unit]
Description=Load ramoops before the pstore archive runs
DefaultDependencies=no
Before=systemd-pstore.service var-volatile-lib.service sysinit.target
[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/sbin/insmod /overlay.ko
ExecStart=/usr/sbin/insmod /reed_solomon.ko
ExecStart=/usr/sbin/insmod /ramoops.ko mem_address=0x30000000 mem_size=0x100000 record_size=0x20000 ecc=1
P
mkdir -p "$R/etc/systemd/system/sysinit.target.wants"
ln -s ../ramoops.service "$R/etc/systemd/system/sysinit.target.wants/"

cat > "$R/etc/systemd/system/probe.service" <<'P'
[Unit]
Description=Make and look for crash records
After=systemd-journal-flush.service multi-user.target
[Service]
StandardOutput=tty
TTYPath=/dev/ttyS0
ExecStart=/bin/sh /etc/probe.sh
P
ln -s ../probe.service "$R/etc/systemd/system/multi-user.target.wants/"
cat > "$R/etc/probe.sh" <<'P'
say() { echo "PROBE $*"; }
n=$(( $(cat /data/boot-count 2>/dev/null || echo 0) + 1 )); echo $n > /data/boot-count; sync
say "# boot $n"
grep -q ' / [a-z0-9]* ro[ ,]' /proc/mounts && say "root file system: read only"
for d in /var/log/journal /var/lib/systemd/coredump /var/lib/systemd/pstore; do
    say "$d: $(findmnt -n -o SOURCE "$d" | tail -n 1)"
done
if [ $n = 1 ]; then
    sleep 60 & pid=$!; sleep 1; kill -SEGV $pid
    i=0; while [ $i -lt 60 ] && ! ls /var/lib/systemd/coredump/core.* >/dev/null 2>&1; do sleep 1; i=$((i+1)); done
    say "core dumps on the data disk: $(ls /data/log/coredump | grep -c '^core\.sleep')"
    say "now: echo c > /proc/sysrq-trigger"
    journalctl --sync; sync
    echo c > /proc/sysrq-trigger
else
    say "core dumps on the data disk: $(ls /data/log/coredump | grep -c '^core\.sleep')"
    say "panic logs on the data disk that name the sysrq crash: $(grep -rl 'sysrq triggered crash' /data/log/pstore | wc -l | sed 's/^0$/none/;s/^[1-9].*/yes/')"
    say "records left in /sys/fs/pstore: $(ls /sys/fs/pstore | wc -l)"
    systemctl --no-block poweroff
fi
P
ln -s usr/lib/systemd/systemd "$R/init"
truncate -s 512M "$W/root.img"; mke2fs -q -t ext4 -L root -d "$R" "$W/root.img"
truncate -s 256M "$W/data.img"; mke2fs -q -t ext4 -L data "$W/data.img"
{
  echo "# systemd $(systemctl --version | sed -n '1s/^systemd \([0-9]*\).*/\1/p'), read only root, $binds, the files of handbook-diag"
  timeout 600 qemu-system-x86_64 -m 1024 -nographic -accel tcg -kernel "$KERNEL" \
      -drive file="$W/root.img",if=virtio,format=raw -drive file="$W/data.img",if=virtio,format=raw \
      -append 'console=ttyS0 root=/dev/vda ro init=/init panic=3 loglevel=3 systemd.show_status=0 memmap=1M$0x30000000' 2>&1 |
      tr -d '\r' | sed -n 's/.*PROBE //p'
} | tee "$HERE/out/records-vm.txt"
rm -rf "$W"
