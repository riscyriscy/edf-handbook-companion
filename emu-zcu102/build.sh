#!/bin/bash
# Builds what run.py and debug/kgdb.py boot on the QEMU machine xlnx-zcu102:
# linux-xlnx and u-boot-xlnx at the revisions that EDF 26.11 pins, a userland and an SD card image.
# Ubuntu 24.04 host: gcc-aarch64-linux-gnu qemu-system-arm gdb-multiarch rauc squashfs-tools
# device-tree-compiler dosfstools mtools fdisk openssl git make bison flex bc swig python3-dev
# libssl-dev libgnutls28-dev uuid-dev. Needs about 8 GB of disk.
# Usage: build.sh WORK
set -eu
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$1"; W=$(cd "$1" && pwd)
linux_rev=85261a88dc955839e3dabe5339b3a8d86ec545db    # linux-xlnx_6.18.40-v2026.2.bb
uboot_rev=1602a1d0b275303898322d5b3b511ccc43096062    # u-boot-xlnx, branch xlnx_rebase_v2026.01
edf_rev=63046773f8d4daf1291fddc934ea08d4b4797f9d      # meta-amd-edf, branch rel-v2026.2
export CROSS_COMPILE=aarch64-linux-gnu-

fetch() { # url revision directory
  [ -d "$3" ] && return
  git init -q "$3"
  git -C "$3" fetch -q --depth=1 "$1" "$2"
  git -C "$3" checkout -q FETCH_HEAD
}
fetch https://github.com/Xilinx/linux-xlnx.git $linux_rev "$W/linux"
fetch https://github.com/Xilinx/u-boot-xlnx.git $uboot_rev "$W/u-boot"
fetch https://github.com/Xilinx/meta-amd-edf.git $edf_rev "$W/meta-amd-edf"

# Kernel: xilinx_defconfig and the fragments of the companion layer
frag=$here/../meta-handbook/recipes-kernel/linux/files
export ARCH=arm64
make -C "$W/linux" -s O="$W/kbuild" xilinx_defconfig
"$W/linux/scripts/kconfig/merge_config.sh" -m -O "$W/kbuild" "$W/kbuild/.config" \
  "$frag/update.cfg" "$frag/ftrace.cfg" "$frag/kgdb.cfg" >/dev/null
make -C "$W/linux" -s O="$W/kbuild" olddefconfig
make -C "$W/linux" -s O="$W/kbuild" -j"$(nproc)" Image
unset ARCH

# U-Boot: the EDF configuration line for Zynq UltraScale+ and two changes that only an emulator needs
cd "$W/u-boot"
cp "$W/meta-amd-edf/meta-amd-edf-core/recipes-bsp/u-boot/zynqmp/amd_edf.h" include/configs/
git apply --reverse --check "$here/u-boot-qemu.patch" 2>/dev/null || git apply "$here/u-boot-qemu.patch"
make -s xilinx_zynqmp_virt_defconfig
./scripts/config --set-str SYS_CONFIG_NAME amd_edf --set-str DEFAULT_DEVICE_TREE zynqmp-zcu102-rev1.0 -d EFI_LOADER
make -s olddefconfig
make -s -j"$(nproc)" DEVICE_TREE=zynqmp-zcu102-rev1.0 BL31=/dev/null

# Device tree of the runs, userland and SD card image
cpp -nostdinc -I "$W/linux/include" -I "$W/linux/scripts/dtc/include-prefixes" -undef -x assembler-with-cpp \
  "$here/zcu102-emu.dts" | dtc -q -I dts -O dtb -o "$W/emu.dtb" -
[ -d "$W/userland/usr" ] || bash "$here/fetch-userland.sh" "$W"
rm -rf "$W/base"; python3 "$here/mkroot.py" "$W/userland" "$W/base"
python3 "$here/mkimage.py" "$W"
