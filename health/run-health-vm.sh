#!/bin/bash
# The health check of handbook-health under systemd, with and without the data partition (chapter 12).
# The guest is an initramfs built from the host's systemd and udev, with the unit files and scripts of the
# layer and a stand-in for meta-rauc's mark-good unit. Run 1 has a data disk; run 2 has none, as when the
# data partition does not mount. A reboot of the guest ends QEMU. Needs qemu-system-x86_64, systemd, udev,
# cpio, mke2fs and a kernel with virtio and ext4 built in (../verity-vm/prepare-kernel.sh fetches one).
# No root and no KVM. Writes out/health-vm.txt.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd); L=$HERE/../meta-handbook
KERNEL=${KERNEL:-$HERE/../verity-vm/kernel/vmlinuz}
W=$HERE/work; R=$W/root; rm -rf "$W"; mkdir -p "$W" "$HERE/out"
mkdir -p "$R"/{usr/bin,usr/sbin,usr/lib64,usr/lib/systemd/system,usr/lib/udev/rules.d,usr/lib/handbook,etc/systemd/system,data,proc,sys,dev,run,tmp,var}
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
copy /usr/bin/{systemctl,mount,umount,mountpoint,sh,cat,sleep,sync,touch,rm,mv,sed}
udevadm=$(command -v udevadm); copy "$udevadm"; ln -s "$udevadm" "$R$S/systemd-udevd"
for l in "$(dirname "$(ls /usr/lib/*-linux-gnu/systemd/libsystemd-shared-*.so | head -1)")"/*.so; do copy "$l"; done

for u in sysinit.target basic.target local-fs.target local-fs-pre.target multi-user.target boot-complete.target shutdown.target \
    umount.target final.target reboot.target poweroff.target emergency.target emergency.service systemd-reboot.service \
    systemd-poweroff.service sockets.target paths.target timers.target slices.target swap.target -.slice system.slice \
    systemd-journald.service systemd-journald.socket systemd-journald-dev-log.socket systemd-udevd.service \
    systemd-udevd-control.socket systemd-udevd-kernel.socket systemd-udev-trigger.service systemd-remount-fs.service; do
    [ -e $S/system/$u ] && cp $S/system/$u "$R$S/system/"
done
U=$R$S/system; mkdir -p "$U/sysinit.target.wants" "$U/sockets.target.wants"
for u in systemd-journald.service systemd-udevd.service systemd-udev-trigger.service; do ln -s ../$u "$U/sysinit.target.wants/"; done
for u in systemd-journald.socket systemd-journald-dev-log.socket systemd-udevd-control.socket systemd-udevd-kernel.socket; do ln -s ../$u "$U/sockets.target.wants/"; done
cp /usr/lib/udev/rules.d/{50-udev-default,60-persistent-storage,99-systemd}.rules "$R/usr/lib/udev/rules.d/"
printf 'root:x:0:0:root:/:/bin/sh\n' > "$R/etc/passwd"
printf 'root:x:0:\nsystemd-journal:x:190:\ndisk:x:6:\ntty:x:5:\nkmem:x:9:\n' > "$R/etc/group"
: > "$R/etc/machine-id"
T=$R/etc/systemd/system; mkdir -p "$T"/{multi-user.target.wants,boot-complete.target.requires,handbook-health.service.d,emergency.service.d}
ln -s $S/system/multi-user.target "$T/default.target"

# the fstab line of the base-files bbappend, by label here; a short device timeout keeps run 2 short
sed -n 's/.*echo "PARTLABEL=data \(.*\)" >>.*/LABEL=data \1/p' "$L"/recipes-core/base-files/base-files_%.bbappend |
    sed 's/nofail/nofail,x-systemd.device-timeout=10s/' > "$R/etc/fstab"
# the files of the layer
cp "$L/recipes-apps/edf-hello/files/edf-hello.service" "$T/"; cp "$L/recipes-apps/edf-hello/files/edf-hello.sh" "$R/usr/bin/edf-hello"
H=$L/recipes-update/handbook-health/files; M=$L/recipes-update/handbook-migrate/files
cp "$H/handbook-health.service" "$T/"; cp "$H/handbook-health-check" "$M/handbook-migrate" "$R/usr/bin/"
cp "$M/handbook-migrate.service" "$T/"; cp "$M/data-format" "$R/usr/lib/handbook/"
chmod 755 "$R"/usr/bin/{edf-hello,handbook-health-check,handbook-migrate}
echo test > "$R/etc/handbook-release"
ln -s ../edf-hello.service "$T/multi-user.target.wants/"; ln -s ../handbook-migrate.service "$T/multi-user.target.wants/"
ln -s ../handbook-health.service "$T/boot-complete.target.requires/"
printf '[Service]\nStandardOutput=tty\nStandardError=tty\nTTYPath=/dev/ttyS0\n' > "$T/handbook-health.service.d/console.conf"
cat > "$T/mark-good.service" <<'P'
[Unit]
Description=Stand-in for the mark-good unit of meta-rauc
Requires=boot-complete.target
After=boot-complete.target
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo "PROBE marked good" > /dev/ttyS0; systemctl --no-block poweroff'
[Install]
WantedBy=multi-user.target
P
ln -s ../mark-good.service "$T/multi-user.target.wants/"
# say so and stop if the guest ends in emergency mode
printf '[Service]\nExecStartPre=/bin/sh -c "echo PROBE emergency mode > /dev/ttyS0; systemctl --force --force poweroff"\n' > "$T/emergency.service.d/probe.conf"
ln -s usr/lib/systemd/systemd "$R/init"
(cd "$R" && find . | cpio -o -H newc --quiet | gzip -1) > "$W/initramfs.gz"
truncate -s 64M "$W/data.img"; mke2fs -q -t ext4 -L data "$W/data.img"

run() {   # run [data disk options]
    timeout 300 qemu-system-x86_64 -m 1024 -nographic -no-reboot -accel tcg -kernel "$KERNEL" -initrd "$W/initramfs.gz" "$@" \
        -append "console=ttyS0 panic=-1 systemd.show_status=0" 2>&1 | tr -d '\r' |
        grep -a -o 'handbook-health: .*\|PROBE .*\|reboot: Restarting system\|reboot: Power down' | sed 's/^PROBE //'
}
{
  echo "# systemd $(systemctl --version | sed -n '1s/^systemd \([0-9]*\).*/\1/p'), the health unit, check script and fstab line of the layer"
  echo; echo "# run 1: the data partition is present"; run -drive file="$W/data.img",if=virtio,format=raw
  echo; echo "# run 2: the data partition is missing"; run
} | tee "$HERE/out/health-vm.txt"
rm -rf "$W"
