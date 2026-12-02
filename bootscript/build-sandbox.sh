#!/bin/sh
# Builds the sandbox of u-boot-xlnx at the revision that EDF 26.11 pins (branch xlnx_rebase_v2026.01).
# Needs git, gcc, make, bison, flex, swig, libssl-dev, libgnutls28-dev, uuid-dev, libncurses-dev, python3-dev and setuptools.
# The EFI capsule signing options are switched off because they need cert-to-efi-sig-list from efitools.
set -e
here=$(cd "$(dirname "$0")" && pwd)
src=${SRC:-$here/u-boot-xlnx}
out=${OUT:-$here/u-boot-build}
[ -d "$src" ] || git clone --depth 1 --branch xlnx_rebase_v2026.01 https://github.com/Xilinx/u-boot-xlnx.git "$src"
git -C "$src" log -1 --format='u-boot-xlnx %H'
make -C "$src" O="$out" sandbox_defconfig
"$src/scripts/config" --file "$out/.config" -d EFI_CAPSULE_AUTHENTICATE -d EFI_CAPSULE_ON_DISK_EARLY -d EFI_CAPSULE_ON_DISK -d EFI_SECURE_BOOT -d EFI_CAPSULE_FIRMWARE_FIT -d EFI_CAPSULE_FIRMWARE_RAW
make -C "$src" O="$out" olddefconfig
make -C "$src" O="$out" -j"$(nproc)" all
ls -l "$out/u-boot" "$out/tools/mkimage"
