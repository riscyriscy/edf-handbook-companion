#!/bin/sh
# Run check-insane-skip.sh on the layer of the book and on four small recipe files, and compare each exit status with the expected one.
# Usage: run-insane-skip.sh <meta-handbook directory>   Exit status: number of cases that gave another status than expected.
here=$(cd "$(dirname "$0")" && pwd)
cd "$here" || exit 64
layer=${1:-../meta-handbook}
fx=insane-skip-fixtures
bad=0
case_() { # case_ <label> <expected status> <path>...
    label=$1; want=$2; shift 2
    echo "== $label"
    sh ./check-insane-skip.sh "$@"; got=$?
    if [ "$got" -eq "$want" ]; then echo "-> exit status $got, as expected"; else echo "-> exit status $got, expected $want"; bad=$((bad + 1)); fi
    echo
}
case_ "the layer of the book" 0 "$layer"
case_ "documented.bb: reasons above and beside the value" 0 "$fx/documented.bb"
case_ "no-reason.bbappend: no comment, and a comment separated by a blank line" 2 "$fx/no-reason.bbappend"
case_ "weak-reason.bb: a TODO and the single word needed" 2 "$fx/weak-reason.bb"
case_ "no-skip.bb: a comment that names INSANE_SKIP" 0 "$fx/no-skip.bb"
echo "cases with an unexpected status: $bad"
exit $bad
