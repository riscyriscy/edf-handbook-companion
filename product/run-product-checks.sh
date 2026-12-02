#!/bin/bash
# Runs every check of the companion repository on the stub tree of the example product, then repeats the tree
# checks with one mistake in the tree. Needs dtc, python3 and, for the boot stage, the sandbox build of
# bootscript/build-sandbox.sh. Writes out/product-checks.txt. Exit status: 0 when every stage gave the result
# that it should give, otherwise the number of stages that did not.
here=$(cd "$(dirname "$0")" && pwd); cd "$here"; mkdir -p out build; tmp=$(mktemp -d)
log=out/product-checks.txt; : > "$log"; unexpected=0; summary=()
say() { echo "$@" | tee -a "$log"; }
stage() {   # stage NAME EXPECTED-STATUS COMMAND...
    local name=$1 want=$2; shift 2
    say "\$ $*"; "$@" 2>&1 | tee -a "$log" | sed -n '$p' > "$tmp/last"; local st=${PIPESTATUS[0]}
    local ok=ok; [ "$st" = "$want" ] || { ok=UNEXPECTED; unexpected=$((unexpected+1)); }
    summary+=("$(printf '%-46s exit status %s, expected %s  %s' "$name" "$st" "$want" "$ok")"); say
}
tree() {    # tree FILE: compile one top level file into build/
    say "\$ dtc -I dts -O dtb -o build/${1%.dts}.dtb $1"; dtc -q -I dts -O dtb -o "build/${1%.dts}.dtb" "$1"
}
for v in "" -pool-overlap -pin-clash; do
    f=product-top$v.dts
    case "$v" in "") wm=0; wp=0;; -pool-overlap) wm=1; wp=0;; -pin-clash) wm=0; wp=3;; esac
    say "== $f"; tree $f || exit 99
    stage "memory: ${f%.dts}" $wm python3 ../rpu/check-rpu-memory.py "build/${f%.dts}.dtb"
    stage "pins and clocks: ${f%.dts}" $wp python3 ../pins/check-pins-clocks.py "build/${f%.dts}.dtb"
done
say "== boot script, case 3: slot B fails three times, then slot A"
if [ -x ../bootscript/u-boot-build/u-boot ]; then
    bash ../bootscript/run-boot-script.sh > "$tmp/boot.txt" 2>&1
    awk '/^== 3\./{on=1;next} /^== 4\./{on=0} on' ../bootscript/out/boot-script.txt > "$tmp/case3.txt"
    order=$(grep -o 'rauc.slot=[AB]' "$tmp/case3.txt" | sed 's/rauc.slot=//' | tr -d '\n')
    say "slots started in case 3: $order (expected BBBA)"
    st=1; [ "$order" = BBBA ] && st=0
    summary+=("$(printf '%-46s %s' 'boot script: case 3 of 10' "$([ $st = 0 ] && echo ok || echo UNEXPECTED)")")
    unexpected=$((unexpected+st))
else
    say "sandbox build not found: boot stage skipped"; summary+=("boot script: skipped")
fi
say; say "== summary"; for s in "${summary[@]}"; do say "$s"; done
rm -rf "$tmp"; exit $unexpected
