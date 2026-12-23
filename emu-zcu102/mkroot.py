"""Collect an arm64 userland (busybox, RAUC, D-Bus, libubootenv) with its libraries into a directory."""
import os, shutil, subprocess, sys
SRC, dst = sys.argv[1], sys.argv[2]
BINS = ['usr/bin/busybox', 'usr/bin/rauc', 'usr/bin/dbus-daemon', 'usr/bin/fw_printenv', 'usr/bin/fw_setenv']
LIBDIRS = ['usr/lib/aarch64-linux-gnu', 'lib/aarch64-linux-gnu', 'usr/lib', 'lib']

def find(name):
    for d in LIBDIRS:
        p = os.path.join(SRC, d, name)
        if os.path.exists(p):
            return p
    raise SystemExit('missing library ' + name)

def needed(p):
    out = subprocess.run(['aarch64-linux-gnu-readelf', '-d', p], capture_output=True, text=True).stdout
    return [l.split('[')[1].split(']')[0] for l in out.splitlines() if '(NEEDED)' in l]

seen, todo = set(), []
for b in BINS:
    p = os.path.join(SRC, b)
    os.makedirs(os.path.join(dst, os.path.dirname(b)), exist_ok=True)
    shutil.copy(p, os.path.join(dst, b), follow_symlinks=True)
    todo += needed(p)
os.makedirs(dst + '/usr/lib/aarch64-linux-gnu', exist_ok=True)
while todo:
    n = todo.pop()
    if n in seen:
        continue
    seen.add(n)
    p = find(n)
    shutil.copy(p, dst + '/usr/lib/aarch64-linux-gnu/' + n, follow_symlinks=True)
    todo += needed(p)
os.makedirs(dst + '/lib', exist_ok=True)
shutil.copy(find('ld-linux-aarch64.so.1'), dst + '/lib/ld-linux-aarch64.so.1', follow_symlinks=True)
for a in ('sh ash mount umount mkdir cat echo ls sleep grep sed head tail tr sync poweroff reboot dmesg cp mv rm ln find '
          'date dd uname cut printf basename dirname readlink stat sha256sum wc cmp chmod touch test true false sort').split():
    link = os.path.join(dst, 'usr/bin', a)
    if not os.path.lexists(link):
        os.symlink('busybox', link)
if not os.path.lexists(dst + '/bin'):
    shutil.rmtree(dst + '/bin', ignore_errors=True)
    os.symlink('usr/bin', dst + '/bin')
print(len(seen), 'libraries')
