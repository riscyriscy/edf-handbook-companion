#!/bin/bash
# The journal mount of handbook-diag under systemd, across two boots of a QEMU guest (chapter 8).
# The guest is an initramfs built from the host's systemd and udev, plus a data disk that stays between
# the boots. The first pair of boots has a new machine ID each time, as a read only root has. The
# second pair names one ID on the kernel command line, as handbook-machine-id arranges.
# Needs qemu-system-x86_64, systemd, udev, cpio, mke2fs and a kernel with virtio and ext4 built in
# (../verity-vm/prepare-kernel.sh fetches one). No root and no KVM. Writes out/journal-vm.txt.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd); DIAG=$HERE/../meta-handbook/recipes-core/handbook-diag/files
KERNEL=${KERNEL:-$HERE/../verity-vm/kernel/vmlinuz}
W=$HERE/work; R=$W/root; rm -rf "$W"; mkdir -p "$W" "$HERE/out"
mkdir -p "$R"/{usr/bin,usr/sbin,usr/lib64,usr/lib/systemd/system,usr/lib/udev/rules.d,etc/systemd/journald.conf.d,data,var/log/journal,proc,sys,dev,run,tmp}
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
copy $S/systemd $S/systemd-journald $S/systemd-shutdown $S/systemd-remount-fs $S/system-generators/systemd-fstab-generator
[ -e $S/systemd-executor ] && copy $S/systemd-executor
copy /usr/bin/{journalctl,systemctl,mount,umount,findmnt,ls,sh,cat,sleep,logger,sed,tr}
udevadm=$(command -v udevadm); copy "$udevadm"; ln -s "$udevadm" "$R$S/systemd-udevd"
for l in "$(dirname "$(ls /usr/lib/*-linux-gnu/systemd/libsystemd-shared-*.so | head -1)")"/*.so; do copy "$l"; done

for u in sysinit.target basic.target local-fs.target local-fs-pre.target multi-user.target shutdown.target umount.target final.target \
    poweroff.target systemd-poweroff.service sockets.target paths.target timers.target slices.target swap.target -.slice system.slice \
    systemd-journald.service systemd-journald.socket systemd-journald-dev-log.socket systemd-journal-flush.service systemd-udevd.service \
    systemd-udevd-control.socket systemd-udevd-kernel.socket systemd-udev-trigger.service systemd-remount-fs.service; do
    [ -e $S/system/$u ] && cp $S/system/$u "$R$S/system/"
done
U=$R$S/system; mkdir -p "$U/sysinit.target.wants" "$U/sockets.target.wants"
for u in systemd-journald.service systemd-journal-flush.service systemd-udevd.service systemd-udev-trigger.service; do ln -s ../$u "$U/sysinit.target.wants/"; done
for u in systemd-journald.socket systemd-journald-dev-log.socket systemd-udevd-control.socket systemd-udevd-kernel.socket; do ln -s ../$u "$U/sockets.target.wants/"; done
cp /usr/lib/udev/rules.d/{50-udev-default,60-persistent-storage,99-systemd}.rules "$R/usr/lib/udev/rules.d/"
printf 'root:x:0:0:root:/:/bin/sh\n' > "$R/etc/passwd"
printf 'root:x:0:\nsystemd-journal:x:190:\ndisk:x:6:\ntty:x:5:\nkmem:x:9:\n' > "$R/etc/group"
: > "$R/etc/machine-id"
echo 'LABEL=data /data ext4 defaults,noatime,nofail 0 0' > "$R/etc/fstab"
mkdir -p "$R/etc/systemd/system"
ln -s $S/system/multi-user.target "$R/etc/systemd/system/default.target"

# the two files of the layer that the test is about
cp "$DIAG/10-handbook-journald.conf" "$R/etc/systemd/journald.conf.d/"
cp "$DIAG/var-log-journal.mount" "$R/etc/systemd/system/"
mkdir -p "$R/etc/systemd/system/local-fs.target.wants" "$R/etc/systemd/system/multi-user.target.wants"
ln -s ../var-log-journal.mount "$R/etc/systemd/system/local-fs.target.wants/"

cat > "$R/etc/systemd/system/probe.service" <<'P'
[Unit]
Description=Report the journal state
After=systemd-journal-flush.service
Requires=systemd-journal-flush.service
[Service]
Type=oneshot
StandardOutput=tty
TTYPath=/dev/ttyS0
ExecStart=/bin/sh /etc/probe.sh
ExecStopPost=/usr/bin/systemctl --no-block poweroff
P
ln -s ../probe.service "$R/etc/systemd/system/multi-user.target.wants/"
cat > "$R/etc/probe.sh" <<'P'
n=$(sed -n 's/.*handbook.boot=\([0-9]*\).*/\1/p' /proc/cmdline)
logger -t probe "line written by boot $n"
journalctl --sync
echo "PROBE machine ID $(cat /etc/machine-id)"
echo "PROBE units: $(systemctl is-active data.mount var-log-journal.mount | tr '\n' ' ')"
findmnt -n -o SOURCE,TARGET /var/log/journal | sed 's/^/PROBE mount: /'
ls /data/log/journal | sed 's/^/PROBE on the data disk: /'
journalctl -t probe -o cat | sed 's/^/PROBE journalctl: /'
journalctl --merge -t probe -o cat | sed 's/^/PROBE journalctl --merge: /'
journalctl -b -1 -t probe -o cat 2>&1 | sed 's/^/PROBE journalctl -b -1: /'
P
ln -s usr/lib/systemd/systemd "$R/init"
(cd "$R" && find . | cpio -o -H newc --quiet | gzip -1) > "$W/initramfs.gz"

{
  echo "# systemd $(systemctl --version | sed -n '1s/^systemd \([0-9]*\).*/\1/p'), var-log-journal.mount and 10-handbook-journald.conf of handbook-diag"
  for id in "" systemd.machine_id=0123456789abcdef0123456789abcdef; do
    rm -f "$W/data.img"; truncate -s 256M "$W/data.img"; mke2fs -q -t ext4 -L data "$W/data.img"
    echo; echo "## ${id:-a new machine ID at each boot}"
    for n in 1 2; do
      echo; echo "# boot $n"
      timeout 300 qemu-system-x86_64 -m 1024 -nographic -no-reboot -accel tcg -kernel "$KERNEL" -initrd "$W/initramfs.gz" \
        -drive file="$W/data.img",if=virtio,format=raw \
        -append "console=ttyS0 panic=-1 loglevel=3 systemd.show_status=0 handbook.boot=$n $id" 2>&1 | tr -d '\r' | sed -n 's/.*PROBE //p'
    done
  done
} | tee "$HERE/out/journal-vm.txt"
rm -rf "$W"
