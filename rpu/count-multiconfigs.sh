#!/bin/sh
# Counts behind the figures of Chapter 18: multiconfig files by distribution,
# Zephyr files by layer, multidomain machines and the OpenAMP example recipes.
# usage: count-multiconfigs.sh <directory that holds meta-amd-adaptive-socs, meta-kria and meta-xilinx>
set -eu
root=${1:?directory of the pinned checkout}
layers="meta-amd-adaptive-socs meta-kria meta-xilinx"
files=$(for l in $layers; do find "$root/$l" -path '*/conf/multiconfig/*.conf'; done)
echo "multiconfig files: $(echo "$files" | wc -l)"
echo "by distribution:"
echo "$files" | xargs grep -hoE '^DISTRO *= *"[^"]+"' | sed 's/ *= */ = /' | sort | uniq -c
echo "amd-zephyr files by layer:"
for l in $layers; do
  n=$(find "$root/$l" -path '*/conf/multiconfig/*.conf' | xargs grep -lE '^DISTRO *= *"amd-zephyr"' 2>/dev/null | wc -l)
  echo "  $l: $n"
done
echo "multidomain machines: $(for l in meta-amd-adaptive-socs meta-kria; do find "$root/$l" -path '*/conf/machine/*multidomain.conf' -not -path '*/include/*'; done | wc -l)"
echo "openamp-fw-examples recipes:"
for l in meta-amd-adaptive-socs meta-kria; do
  echo "  $l: $(find "$root/$l" -name '*-openamp-fw-examples*.bb' | wc -l)"
done
