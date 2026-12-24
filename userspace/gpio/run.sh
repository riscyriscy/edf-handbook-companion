#!/bin/sh
# Boots the device tree of userspace/dt with an initramfs that holds BusyBox and the
# static program gpio_line, which talks to the PL061 controller through /dev/gpiochip0.
# Usage: userspace/gpio/run.sh Image board.dtb busybox
set -eu
here=$(cd "$(dirname "$0")" && pwd)
image=${1:?usage: run.sh Image board.dtb busybox}
dtb=${2:?usage: run.sh Image board.dtb busybox}
busybox=${3:?usage: run.sh Image board.dtb busybox}
work=$(mktemp -d)
mkdir -p "$work/fs/bin" "$work/fs/proc" "$work/fs/sys" "$work/fs/dev"
cp "$busybox" "$work/fs/bin/busybox"
for applet in sh mount ls poweroff; do
    ln -s busybox "$work/fs/bin/$applet"
done
aarch64-linux-gnu-gcc -static -O1 -Wall -Wextra "$here/gpio_line.c" -o "$work/fs/bin/gpio_line"
cp "$here/init" "$work/fs/init"
chmod +x "$work/fs/init"
(cd "$work/fs" && find . | cpio -o -H newc --quiet | gzip -9 > "$work/initramfs.cpio.gz")
timeout 60 qemu-system-aarch64 -machine virt -cpu cortex-a57 -m 128 -smp 1 -nographic \
    -no-reboot -dtb "$dtb" -kernel "$image" -initrd "$work/initramfs.cpio.gz" \
    -append "console=ttyAMA0 rdinit=/init quiet" 2>&1 | tr -d '\r' | grep -a -v 'reboot: Power down'
rm -rf "$work"
