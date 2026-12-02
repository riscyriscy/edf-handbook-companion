#!/bin/sh
# Find every INSANE_SKIP in a layer and fail each one that has no stated reason.
# A reason is a comment of at least three words, either after the value on the same
# line or in the comment lines directly above it with no blank line between.
# A reason that starts with TODO, FIXME or XXX does not count.
# Usage: check-insane-skip.sh <layer directory or file> [...]
# Needs find and awk. Exit status: number of INSANE_SKIP lines without a reason,
# or 64 when no recipe file is found.
[ "$#" -gt 0 ] || { echo "usage: $0 <layer directory or file> ..." >&2; exit 64; }
files=$(find "$@" -type f \( -name '*.bb' -o -name '*.bbappend' -o -name '*.bbclass' \
    -o -name '*.inc' -o -name '*.conf' \) 2>/dev/null | sort)
[ -n "$files" ] || { echo "no recipe files found under: $*" >&2; exit 64; }
total=0; bad=0
IFS='
'
for f in $files; do
    out=$(awk -v file="$f" '
function lastq(s,   i, p) {      # position of the last double quote in s
    for (i = 1; i <= length(s); i++) if (substr(s, i, 1) == "\"") p = i
    return p + 0
}
function words(s,   t) {
    t = s; gsub(/^[ \t]+|[ \t]+$/, "", t)
    return t == "" ? 0 : split(t, w, /[ \t]+/)
}
function good(s) { return words(s) >= 3 && s !~ /^[ \t]*(TODO|FIXME|XXX)/ }
/^[ \t]*#/ {                     # a comment line extends the block above the next line
    c = $0; sub(/^[ \t]*#[ \t]*/, "", c); prev = (prev == "" ? c : prev " " c); next
}
{
    if ($0 ~ /INSANE_SKIP/) {
        n++; trail = ""; q = lastq($0)
        if (q > 0) {
            tail = substr($0, q + 1)
            if (match(tail, /#/)) trail = substr(tail, RSTART + 1)
        }
        reason = good(trail) ? trail : (good(prev) ? prev : "")
        v = $0; sub(/^[^"]*"/, "", v); sub(/".*$/, "", v)
        name = $0; sub(/[ \t]*(\+=|\?=|:=|=).*$/, "", name); sub(/^[ \t]+/, "", name)
        gsub(/^[ \t]+|[ \t]+$/, "", reason)
        where = file ":" FNR "  " name " \"" v "\""
        if (reason != "") printf "PASS  %s\n        reason: %s\n", where, reason
        else { printf "FAIL  %s\n        no reason stated\n", where; bad++ }
    }
    prev = ""
}
END { printf "@@ %d %d\n", n + 0, bad + 0 }
' "$f")
    printf '%s\n' "$out" | grep -v '^@@'
    counts=$(printf '%s\n' "$out" | sed -n 's/^@@ //p')
    total=$((total + ${counts% *})); bad=$((bad + ${counts#* }))
done
echo "INSANE_SKIP lines: $total, without a reason: $bad"
exit $bad
