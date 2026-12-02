#!/bin/bash
# Compile the stub trees with dtc and run the checker on each. Output goes to out/.
cd "$(dirname "$0")"; mkdir -p out
{
  for v in good pin-clash controller-disabled clock-clash; do
    dtc -q -I dts -O dtb -o /tmp/pins-$v.dtb stub-$v.dts
    echo "\$ dtc -I dts -O dtb -o top.dtb stub-$v.dts && check-pins-clocks.py top.dtb"
    python3 check-pins-clocks.py /tmp/pins-$v.dtb; echo "exit status $?"; echo
  done
} > out/pins_clocks_check.txt 2>&1
cat out/pins_clocks_check.txt
