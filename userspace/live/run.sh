#!/bin/sh
# Boots a kernel with a device tree blob and an initramfs whose init reads the live tree.
# Usage: live/run.sh Image board.dtb busybox
set -eu
here=$(cd "$(dirname "$0")" && pwd)
image=$1; dtb=$2; busybox=$3
work=$(mktemp -d)
mkdir -p "$work/fs/bin" "$work/fs/proc" "$work/fs/sys" "$work/fs/dev"
cp "$busybox" "$work/fs/bin/busybox"
for applet in sh mount ls cat grep cut sed tr readlink head poweroff; do ln -s busybox "$work/fs/bin/$applet"; done
cp "$here/init" "$work/fs/init"
chmod +x "$work/fs/init"
(cd "$work/fs" && find . | cpio -o -H newc --quiet | gzip -9 > "$work/initramfs.cpio.gz")
timeout 60 qemu-system-aarch64 -machine virt -cpu cortex-a57 -m 128 -smp 1 -nographic \
    -no-reboot -dtb "$dtb" -kernel "$image" -initrd "$work/initramfs.cpio.gz" \
    -append "console=ttyAMA0 rdinit=/init quiet" 2>&1 | tr -d '\r' | grep -a -v 'reboot: Power down'
rm -rf "$work"
