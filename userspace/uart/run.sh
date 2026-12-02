#!/bin/sh
# Chapter 6 of the EDF Handbook: the serial port of a program on a pseudo terminal pair. socat makes
# two linked ports, uart_frames reads one, and printf writes to the other. On a board the
# same program opens /dev/ttyS1 or /dev/ttyAMA1 instead.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'kill "$socat_pid" 2>/dev/null || true; rm -rf "$work"' EXIT
gcc -O1 -Wall -Wextra "$here/uart_frames.c" -o "$work/uart_frames"
socat pty,raw,echo=0,link="$work/ttyA" pty,raw,echo=0,link="$work/ttyB" &
socat_pid=$!
while [ ! -e "$work/ttyB" ]; do sleep 0.1; done
"$work/uart_frames" "$work/ttyA" 115200 &
reader=$!
sleep 0.3
echo "# stty -F port -a | head -n 1"
stty -F "$work/ttyA" -a | head -n 1
printf 'S1,1,215\nS1,2,217\nbroken\nS1,3,2' > "$work/ttyB"
wait "$reader"
