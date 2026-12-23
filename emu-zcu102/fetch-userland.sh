#!/bin/bash
# Downloads Ubuntu 24.04 arm64 packages (busybox, RAUC, D-Bus, libubootenv and their libraries)
# and unpacks them into WORK/userland. Uses its own apt state, so the host is not changed.
# Usage: fetch-userland.sh WORK
set -eu
W=$(readlink -f "$1"); A=$W/apt
mkdir -p "$A/lists/partial" "$A/cache/archives/partial" "$W/userland"
touch "$A/status"
cat > "$A/sources.list" <<EOS
deb [arch=arm64 signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] http://ports.ubuntu.com/ubuntu-ports noble main universe
deb [arch=arm64 signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] http://ports.ubuntu.com/ubuntu-ports noble-updates main universe
EOS
apt=(apt-get -o Dir::Etc::sourcelist="$A/sources.list" -o Dir::Etc::sourceparts=- -o Dir::State::Lists="$A/lists"
     -o Dir::Cache="$A/cache" -o Dir::State::status="$A/status" -o APT::Architecture=arm64 -o APT::Architectures::=arm64
     -o APT::Sandbox::User=root -o Debug::NoLocking=1)
"${apt[@]}" -q update
"${apt[@]}" -q -y --download-only --no-install-recommends install busybox-static rauc libubootenv-tool dbus-daemon
for d in "$A"/cache/archives/*.deb; do dpkg-deb -x "$d" "$W/userland"; done
