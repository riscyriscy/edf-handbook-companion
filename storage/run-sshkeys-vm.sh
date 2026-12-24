#!/bin/bash
# The SSH host keys of handbook-update-image across two boots of a QEMU guest (chapter 17).
# Each boot starts from a fresh root, as a newly installed slot or a read only root does, and only the
# data disk stays. The unit, the key script and sshd_config are the files of OpenEmbedded-Core, set up
# as its openssh recipe and read-only-rootfs feature set them up. sshd and ssh-keygen are the host's.
# Usage: run-sshkeys-vm.sh OECORE      (a checkout of openembedded-core)
# Needs qemu-system-x86_64, systemd, udev, openssh-server, cpio, mke2fs and a kernel with virtio and ext4
# built in (../verity-vm/prepare-kernel.sh fetches one). No root and no KVM. Writes out/sshkeys-vm.txt.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
OE=${1:?usage: run-sshkeys-vm.sh OECORE}/meta/recipes-connectivity/openssh/openssh
BB=$HERE/../meta-handbook/recipes-core/images/handbook-update-image.bb
KERNEL=${KERNEL:-$HERE/../verity-vm/kernel/vmlinuz}
W=$HERE/work/sshkeys; rm -rf "$W"; mkdir -p "$W" "$HERE/out"
eval "$(sed -n '/^handbook_ssh_host_keys () {$/,/^}$/p' "$BB")"   # the function of the layer

copy() {   # copy program ...: the file and the shared libraries that ldd reports
    for p in "$@"; do
        mkdir -p "$R$(dirname "$p")"; cp -L "$p" "$R$p"
        ldd "$p" 2>/dev/null | awk '/=>/ {print $3} /^[ \t]*\/lib/ {print $1}' | grep '^/' | while read -r l; do
            d=$(dirname "$l" | sed 's|^/lib|/usr/lib|'); mkdir -p "$R$d"; [ -e "$R$d/$(basename "$l")" ] || cp -L "$l" "$R$d/"
        done
    done
}

mkroot() {   # mkroot NAME: a root file system in an initramfs
    R=$W/$1
    mkdir -p "$R"/{usr/bin,usr/sbin,usr/lib64,usr/lib/systemd/system,usr/lib/udev/rules.d,usr/libexec/openssh,etc/ssh,etc/default,etc/systemd/system,data,var,proc,sys,dev,run,tmp,root}
    for d in bin sbin lib lib64; do ln -s usr/$d "$R/$d"; done
    ln -s ../run "$R/var/run"
    local S=/usr/lib/systemd u udevadm
    copy $S/systemd $S/systemd-shutdown $S/systemd-remount-fs $S/system-generators/systemd-fstab-generator
    [ -e $S/systemd-executor ] && copy $S/systemd-executor
    copy /usr/bin/{systemctl,mount,umount,ls,sh,cat,sleep,sed,grep,cut,dirname,mkdir,rm,mv,chmod,sync} /usr/bin/{ssh-keygen,ssh-keyscan} /usr/sbin/sshd
    udevadm=$(command -v udevadm); copy "$udevadm"; ln -s "$udevadm" "$R$S/systemd-udevd"
    for l in "$(dirname "$(ls /usr/lib/*-linux-gnu/systemd/libsystemd-shared-*.so | head -1)")"/*.so; do copy "$l"; done
    for u in sysinit.target basic.target local-fs.target local-fs-pre.target multi-user.target shutdown.target umount.target final.target \
        poweroff.target systemd-poweroff.service sockets.target paths.target timers.target slices.target swap.target -.slice system.slice \
        systemd-remount-fs.service systemd-udevd.service systemd-udevd-control.socket systemd-udevd-kernel.socket systemd-udev-trigger.service; do
        [ -e $S/system/$u ] && cp $S/system/$u "$R$S/system/"
    done
    mkdir -p "$R$S/system/sysinit.target.wants" "$R$S/system/sockets.target.wants"
    for u in systemd-udevd.service systemd-udev-trigger.service; do ln -s ../$u "$R$S/system/sysinit.target.wants/"; done
    for u in systemd-udevd-control.socket systemd-udevd-kernel.socket; do ln -s ../$u "$R$S/system/sockets.target.wants/"; done
    cp /usr/lib/udev/rules.d/{50-udev-default,60-persistent-storage,99-systemd}.rules "$R/usr/lib/udev/rules.d/"
    printf 'root:x:0:0:root:/root:/bin/sh\nsshd:x:74:74::/run/sshd:/bin/false\n' > "$R/etc/passwd"
    printf 'root:x:0:\nsshd:x:74:\ndisk:x:6:\ntty:x:5:\nkmem:x:9:\n' > "$R/etc/group"
    echo 0123456789abcdef0123456789abcdef > "$R/etc/machine-id"
    echo 'LABEL=data /data ext4 defaults,noatime,nofail 0 0' > "$R/etc/fstab"
    ln -s $S/system/multi-user.target "$R/etc/systemd/system/default.target"

    # openssh as its recipe installs it, with the default PACKAGECONFIG (an ECDSA host key)
    sed '/HostKey/d' "$OE/sshd_config" > "$R/etc/ssh/sshd_config"
    cp "$R/etc/ssh/sshd_config" "$R/etc/ssh/sshd_config_readonly"
    echo 'HostKey /etc/ssh/ssh_host_ecdsa_key' >> "$R/etc/ssh/sshd_config"
    echo 'HostKey /var/run/ssh/ssh_host_ecdsa_key' >> "$R/etc/ssh/sshd_config_readonly"
    chmod 0600 "$R/etc/ssh/sshd_config" "$R/etc/ssh/sshd_config_readonly"
    sed 's,@LIBEXECDIR@,/usr/libexec/openssh,' "$OE/sshdgenkeys.service" > "$R$S/system/sshdgenkeys.service"
    install -m 0755 "$OE/sshd_check_keys" "$R/usr/libexec/openssh/sshd_check_keys"
    # what the read-only-rootfs feature writes
    printf "SYSCONFDIR=\${SYSCONFDIR:-/var/run/ssh}\nSSHD_OPTS='-f /etc/ssh/sshd_config_readonly'\n" > "$R/etc/default/ssh"

    cat > "$R/etc/systemd/system/probe.service" <<'P'
[Unit]
Description=Start the SSH server and report the host key that it offers
Wants=sshdgenkeys.service
After=sshdgenkeys.service
[Service]
Type=oneshot
StandardOutput=tty
TTYPath=/dev/ttyS0
ExecStart=/bin/sh /etc/probe.sh
ExecStopPost=/usr/bin/systemctl --no-block poweroff
P
    mkdir -p "$R/etc/systemd/system/multi-user.target.wants"
    ln -s ../probe.service "$R/etc/systemd/system/multi-user.target.wants/"
    cat > "$R/etc/probe.sh" <<'P'
. /etc/default/ssh
mkdir -p /run/sshd
eval "/usr/sbin/sshd $SSHD_OPTS"
sleep 2
echo "PROBE data: $(systemctl is-active data.mount), sshdgenkeys: $(systemctl is-active sshdgenkeys.service)"
echo "PROBE key file: $(sed -n 's/^HostKey //p' /etc/ssh/sshd_config_readonly)"
echo "PROBE offered: $(ssh-keyscan -t ecdsa 127.0.0.1 2>/dev/null | ssh-keygen -lf - | cut -d' ' -f2)"
P
    ln -s usr/lib/systemd/systemd "$R/init"
}

mkroot before
mkroot after
IMAGE_ROOTFS=$W/after sysconfdir=/etc handbook_ssh_host_keys
for r in before after; do (cd "$W/$r" && find . | cpio -o -H newc --quiet | gzip -1) > "$W/$r.gz"; done

{
  echo "# sshdgenkeys.service and sshd_check_keys of OpenEmbedded-Core, $(sshd -V 2>&1 | cut -d, -f1)"
  for r in before after; do
    rm -f "$W/data.img"; truncate -s 64M "$W/data.img"; mke2fs -q -t ext4 -L data "$W/data.img"
    echo
    if [ $r = before ]; then echo "## as the openssh recipe installs it"; else echo "## with handbook_ssh_host_keys of the update image"; fi
    for n in 1 2; do
      echo "# boot $n, a fresh root"
      timeout 300 qemu-system-x86_64 -m 1024 -nographic -no-reboot -accel tcg -kernel "$KERNEL" -initrd "$W/$r.gz" \
        -drive file="$W/data.img",if=virtio,format=raw \
        -append "console=ttyS0 panic=-1 loglevel=3 systemd.show_status=0" 2>&1 | tr -d '\r' | sed -n 's/.*PROBE //p'
    done
  done
} | tee "$HERE/out/sshkeys-vm.txt"
rm -rf "$W"
