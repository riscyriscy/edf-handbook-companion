#!/bin/bash
# Runs edf-ab-boot.cmd in the U-Boot sandbox. Each call of boot() is one start of U-Boot; the saved
# environment lives in an ext4 image that stands in for the SPI flash environment of a board.
# The booti command is replaced by a stub, because the sandbox is x86. The console argument is put
# into /chosen of the sandbox device tree, where the device tree of a board has it. Usage: run-boot-script.sh [build-dir]
set -e
here=$(cd "$(dirname "$0")" && pwd)
build=${1:-$here/u-boot-build}
UBOOT=$build/u-boot
MKIMAGE=$build/tools/mkimage
work=$here/work
rm -rf "$work"; mkdir -p "$work/rootA/boot" "$work/rootB/boot" "$work/rootB-empty/boot" "$here/out"
cd "$work"
echo "kernel of slot A" > rootA/boot/Image
echo "kernel image of slot B" > rootB/boot/Image
"$MKIMAGE" -A arm -T script -C none -n edf-ab-boot -d "$here/edf-ab-boot.cmd" edf-ab-boot.scr > /dev/null

mkdisk() {   # mkdisk image rootB-directory
    truncate -s 80M "$1"; sgdisk -Z "$1" > /dev/null
    sgdisk -n1:2048:+24M -c1:rootA -u1:11111111-1111-4111-8111-111111111111 \
           -n2:0:+24M -c2:rootB -u2:22222222-2222-4222-8222-222222222222 \
           -n3:0:+16M -c3:data -u3:33333333-3333-4333-8333-333333333333 "$1" > /dev/null
    for n in 1 2; do
        s=$(sgdisk -i$n "$1" | awk '/First sector/{print $3}'); e=$(sgdisk -i$n "$1" | awk '/Last sector/{print $3}')
        if [ $n = 1 ]; then d=rootA; else d=$2; fi
        mke2fs -q -t ext4 -O ^has_journal,^metadata_csum,^64bit,^flex_bg,^huge_file,^extent -b 1024 -L "root$([ $n = 1 ] && echo A || echo B)" \
               -d "$d" -E offset=$((s*512)) "$1" $(( (e-s+1)/2 ))k
    done
}
newenv() { rm -f envdisk.img; truncate -s 4M envdisk.img; mke2fs -q -F -t ext4 -O ^has_journal,^metadata_csum,^64bit,^flex_bg,^huge_file,^extent -b 1024 envdisk.img; }
mkdisk disk.img rootB
mkdisk disk-nokernel.img rootB-empty
newenv

STUB='echo BOOT ${bootargs}; poweroff'
common='setenv devtype host; setenv devnum 1; setenv kernel_addr_r 0x2000000; fdt addr -q ${fdtcontroladdr}; fdt set /chosen bootargs console=ttyPS0; setenv ab_boot '"'$STUB'"'; load hostfs - 0x1000000 edf-ab-boot.scr'
filt() { tr -d '\r' | sed -n '/^## Executing script/,$p' | sed '1d' | grep -v '^$' | grep -v '^\[?25h' || true; }
boot() {       # boot [disk-image]: one start of U-Boot that runs the script
    # A board sets fdtcontroladdr after it loads the environment; env load at the prompt drops it, so keep it.
    "$UBOOT" -T -c "host bind 0 envdisk.img; host bind 1 ${1:-disk.img}; ctl=\${fdtcontroladdr}; env select EXT4; env load; setenv fdtcontroladdr \${ctl}; $common; source 0x1000000" 2>&1 | filt
}
fwsetenv() {   # fwsetenv "name value" ...: what fw_setenv does from Linux
    local cmds=""; for kv in "$@"; do cmds="$cmds setenv ${kv%% *} '${kv#* }';"; done
    "$UBOOT" -T -c "host bind 0 envdisk.img; env select EXT4; env load; $cmds saveenv" > /dev/null 2>&1
}
state() { "$UBOOT" -T -c "host bind 0 envdisk.img; env select EXT4; env load; printenv BOOT_ORDER BOOT_A_LEFT BOOT_B_LEFT" 2>&1 | grep '^BOOT_' | tr -d '\r' | tr '\n' ' '; echo; }
case_() { echo; echo "== $*"; }
cmd() { echo "\$ $*"; "$@"; }

{
case_ "1. First boot with an empty environment"
echo '$ boot'; boot; echo -n "saved: "; state

case_ "2. The health check marks slot A good, then the device reboots"
echo '$ fw_setenv BOOT_A_LEFT 3'; fwsetenv "BOOT_A_LEFT 3"
echo '$ boot'; boot; echo -n "saved: "; state

case_ "3. RAUC installs to slot B and sets the order, but slot B never marks itself good"
echo '$ fw_setenv BOOT_ORDER "B A"; fw_setenv BOOT_B_LEFT 3'; fwsetenv "BOOT_ORDER B A" "BOOT_B_LEFT 3"
for i in 1 2 3 4; do echo "\$ boot   # boot $i"; boot; echo -n "saved: "; state; done

case_ "4. Slot B is marked good, so the next boot uses it again"
echo '$ fw_setenv BOOT_B_LEFT 3'; fwsetenv "BOOT_B_LEFT 3"
echo '$ boot'; boot; echo -n "saved: "; state

case_ "5. Both slots are out of attempts"
fwsetenv "BOOT_A_LEFT 0" "BOOT_B_LEFT 0"
echo '$ fw_setenv BOOT_A_LEFT 0; fw_setenv BOOT_B_LEFT 0'
echo '$ boot'; boot; echo -n "saved: "; state

case_ "6. A name in BOOT_ORDER that is not a slot"
fwsetenv "BOOT_ORDER C A" "BOOT_A_LEFT 3"
echo '$ fw_setenv BOOT_ORDER "C A"; fw_setenv BOOT_A_LEFT 3'
echo '$ boot'; boot; echo -n "saved: "; state

case_ "7. Slot B has no /boot/Image"
fwsetenv "BOOT_ORDER B A" "BOOT_A_LEFT 3" "BOOT_B_LEFT 3"
echo '$ fw_setenv BOOT_ORDER "B A"; fw_setenv BOOT_A_LEFT 3; fw_setenv BOOT_B_LEFT 3'
echo '$ boot   # disk image whose slot B has no kernel'; boot disk-nokernel.img; echo -n "saved: "; state

case_ "8. The environment cannot be saved"
fwsetenv "BOOT_ORDER A B" "BOOT_A_LEFT 3" "BOOT_B_LEFT 3"
echo '$ fw_setenv BOOT_ORDER "A B"; fw_setenv BOOT_A_LEFT 3; fw_setenv BOOT_B_LEFT 3'
echo '$ boot   # no environment device'
"$UBOOT" -T -c "host bind 1 disk.img; env select EXT4; setenv devtype host; setenv devnum 1; setenv kernel_addr_r 0x2000000; setenv ab_boot '$STUB'; load hostfs - 0x1000000 edf-ab-boot.scr; source 0x1000000" 2>&1 | filt

case_ "9. An attempt count of 10 is read as hexadecimal"
fwsetenv "BOOT_ORDER A B" "BOOT_A_LEFT 10"
echo '$ fw_setenv BOOT_A_LEFT 10'
echo '$ boot'; boot; echo -n "saved: "; state

case_ "10. The default boot command, with no stub, and no slot that has attempts left"
fwsetenv "BOOT_ORDER A B" "BOOT_A_LEFT 0" "BOOT_B_LEFT 0"
echo '$ fw_setenv BOOT_A_LEFT 0; fw_setenv BOOT_B_LEFT 0'
echo '$ boot   # ab_boot is unset before the script runs; printenv ab_boot afterwards'
"$UBOOT" -T -c "host bind 0 envdisk.img; host bind 1 disk.img; env select EXT4; env load; setenv ab_boot; setenv devtype host; setenv devnum 1; load hostfs - 0x1000000 edf-ab-boot.scr; source 0x1000000; printenv ab_boot" 2>&1 | filt

case_ "11. The product adds its own kernel parameters"
fwsetenv "BOOT_ORDER A B" "BOOT_A_LEFT 3" "bootargs_base uio_pdrv_genirq.of_id=generic-uio"
echo '$ fw_setenv bootargs_base uio_pdrv_genirq.of_id=generic-uio'
echo '$ boot'; boot
} 2>&1 | tee "$here/out/boot-script.txt"
