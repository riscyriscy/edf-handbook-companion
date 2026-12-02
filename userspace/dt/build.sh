#!/bin/sh
# Compiles a board file of this directory to a device tree blob: cpp for the #include lines
# and the macros of the bindings, then dtc.
# Usage: LINUX_SRC=<kernel source tree> userspace/dt/build.sh board.dts [output.dtb]
set -eu
here=$(cd "$(dirname "$0")" && pwd)
: "${LINUX_SRC:?set LINUX_SRC to a kernel source tree, which holds include/dt-bindings}"
src=${1:?usage: build.sh board.dts [output.dtb]}
out=${2:-${src%.dts}.dtb}
cpp -nostdinc -undef -x assembler-with-cpp -I "$LINUX_SRC/include" -I "$here" "$src" |
    dtc -I dts -O dtb -o "$out"
ls -l "$out"
