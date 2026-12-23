#!/bin/bash
# Downloads Ubuntu 24.04 arm64 packages (systemd, udev, D-Bus, RAUC, libubootenv and what they
# need) and unpacks them into WORK/sysroot. Uses its own apt state, so the host is not changed.
# WORK/sysroot must not exist yet.
# Usage: fetch-systemd.sh WORK
set -eu
W=$(mkdir -p "${1:?usage: fetch-systemd.sh WORK}" && readlink -f "$1"); A=$W/apt-systemd; S=$W/sysroot
[ ! -e "$S" ] || { echo "$S exists already" >&2; exit 1; }
mkdir -p "$A/lists/partial" "$A/cache/archives/partial" "$S"
touch "$A/status"
cat > "$A/sources.list" <<EOS
deb [arch=arm64 signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] http://ports.ubuntu.com/ubuntu-ports noble main universe
deb [arch=arm64 signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] http://ports.ubuntu.com/ubuntu-ports noble-updates main universe
EOS
apt=(apt-get -o Dir::Etc::sourcelist="$A/sources.list" -o Dir::Etc::sourceparts=- -o Dir::State::Lists="$A/lists"
     -o Dir::Cache="$A/cache" -o Dir::State::status="$A/status" -o APT::Architecture=arm64 -o APT::Architectures::=arm64
     -o APT::Sandbox::User=root -o Debug::NoLocking=1)
"${apt[@]}" -q update
"${apt[@]}" -q -y --download-only --no-install-recommends install systemd systemd-sysv udev dbus rauc rauc-service \
  libubootenv-tool mount util-linux coreutils dash sed grep
for d in "$A"/cache/archives/*.deb; do dpkg-deb -x "$d" "$S"; done
# merged /usr
for t in bin sbin lib; do
  if [ -d "$S/$t" ] && [ ! -L "$S/$t" ]; then
    mkdir -p "$S/usr/$t"; cp -a "$S/$t/." "$S/usr/$t/"; mv "$S/$t" "$W/unmerged-$t"
  fi
  [ -d "$S/usr/$t" ] && ln -sfn "usr/$t" "$S/$t"
done
