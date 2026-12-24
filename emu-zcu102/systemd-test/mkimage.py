#!/usr/bin/env python3
"""SD card image for the systemd test of the Chapter 17 recipes.

Usage: mkimage.py WORK {printed|bundle|fixed} [RECIPES]

WORK holds kbuild/ and u-boot/ from ../build.sh and sysroot/ from fetch-systemd.sh. RECIPES is a
meta-handbook directory (default: the one of this repository).

  printed  the recipes of RECIPES, one release, no install
  bundle   release 2 is an image without the update packages, as a bundle of handbook-image is
  fixed    releases 1 to 4: a good one, one with a failing migration and one with a failing application
"""
import os, shutil, subprocess as sp, sys

HERE = os.path.dirname(os.path.abspath(__file__))
COMP = os.path.dirname(os.path.dirname(HERE))
W = os.path.abspath(sys.argv[1])
MODE = sys.argv[2]
LAYER = os.path.abspath(sys.argv[3]) if len(sys.argv) > 3 else COMP + '/meta-handbook'
assert MODE in ('printed', 'bundle', 'fixed')

def sh(cmd):
    sp.run(cmd, shell=True, check=True)

def put(path, text, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.lexists(path):
        os.remove(path)
    with open(path, 'w') as f:
        f.write(text)
    os.chmod(path, mode)

def copy(src, dst, mode=0o644):
    put(dst, open(src).read(), mode)

def link(target, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if os.path.lexists(path):
        os.remove(path)
    os.symlink(target, path)

def recipe(name, f):
    for d in ('recipes-update', 'recipes-apps', 'recipes-core'):
        p = f'{LAYER}/{d}/{name}/files/{f}'
        if os.path.exists(p):
            return p
    raise SystemExit(f'no {name}/{f} under {LAYER}')

P = W + '/pki'
os.makedirs(P, exist_ok=True)
if not os.path.exists(P + '/signer.cert.pem'):
    sh(f'''cd {P}
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout ca.key.pem -out ca.cert.pem -subj "/O=Handbook Test/CN=Handbook Test CA" -days 3650 -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout signer.key.pem -out signer.csr -subj "/O=Handbook Test/CN=Handbook Test Signer" 2>/dev/null
printf 'basicConstraints=CA:FALSE\\nkeyUsage=digitalSignature\\nextendedKeyUsage=codeSigning\\n' > eku.ext
openssl x509 -req -in signer.csr -CA ca.cert.pem -CAkey ca.key.pem -CAcreateserial -out signer.cert.pem -days 3650 -extfile eku.ext 2>/dev/null''')

def rootfs(name, role, update=True, bad_migration=False, bad_app=False, data_format=1):
    d = f'{W}/st-{name}'
    if os.path.isdir(d):
        shutil.rmtree(d)
    shutil.copytree(W + '/sysroot', d, symlinks=True)
    for sub in ('proc', 'sys', 'dev', 'tmp', 'run', 'efi', 'data', 'var/lib', 'etc', 'boot', 'root'):
        os.makedirs(f'{d}/{sub}', exist_ok=True)
    link('../run', d + '/var/run')
    link('../run/lock', d + '/var/lock')
    shutil.copy(W + '/kbuild/arch/arm64/boot/Image', d + '/boot/Image')
    units = d + '/etc/systemd/system'
    wants = units + '/multi-user.target.wants'
    put(d + '/etc/passwd', 'root:x:0:0:root:/root:/bin/sh\nmessagebus:x:100:101::/nonexistent:/usr/sbin/nologin\n'
        'nobody:x:65534:65534::/nonexistent:/usr/sbin/nologin\n')
    groups = 'root tty disk lp kmem dialout cdrom tape audio video input kvm render sgx utmp plugdev'.split()
    put(d + '/etc/group', ''.join(f'{g}:x:{i}:\n' for i, g in enumerate(groups)) + 'messagebus:x:101:\nnogroup:x:65534:\n')
    put(d + '/etc/os-release', 'ID=handbook-test\nNAME="Handbook test"\n')
    # releases start with an empty ID, as a Yocto image does; the printed layer had no unit for it
    put(d + '/etc/machine-id', '0123456789abcdef0123456789abcdef\n' if MODE == 'printed' else '')
    put(d + '/etc/fstab', 'PARTLABEL=esp  /efi  vfat defaults 0 0\nPARTLABEL=data /data ext4 defaults,nofail 0 0\n')
    link('/usr/lib/systemd/system/multi-user.target', units + '/default.target')
    for u in ('systemd-firstboot.service', 'serial-getty@.service', 'getty@.service', 'systemd-networkd-wait-online.service'):
        link('/dev/null', f'{units}/{u}')
    put(d + '/etc/handbook-release', f'2026.11.{role if role != "p" else 2}\n')
    put(d + '/etc/test-role', role + '\n')
    if MODE == 'printed':
        put(d + '/etc/test-noinstall', '')
    # the application, which every image holds
    copy(recipe('edf-hello', 'edf-hello.sh'), d + '/usr/bin/edf-hello', 0o755)
    if bad_app:
        put(d + '/usr/bin/edf-hello', '#!/bin/sh\necho "edf-hello: broken build"; exit 1\n', 0o755)
    copy(recipe('edf-hello', 'edf-hello.service'), units + '/edf-hello.service')
    link('../edf-hello.service', wants + '/edf-hello.service')
    # harness
    copy(HERE + '/test-driver', d + '/usr/bin/test-driver', 0o755)
    copy(HERE + '/test-driver.service', units + '/test-driver.service')
    link('../test-driver.service', wants + '/test-driver.service')
    for u in ('edf-hello', 'handbook-migrate', 'handbook-health', 'rauc-mark-good'):
        put(f'{units}/{u}.service.d/harness.conf', '[Service]\nStandardOutput=journal+console\nStandardError=journal+console\n')
    # fw_env.config, so that the harness can read the counters in every image
    copy(recipe('handbook-fwenv', 'zynqmp/fw_env.config'), d + '/etc/fw_env.config')
    if not update:
        os.remove(d + '/usr/bin/rauc')
    else:
        conf = open(LAYER + '/recipes-update/rauc/files/system.conf').read()
        put(d + '/etc/rauc/system.conf', conf.replace('compatible=handbook-vpk120', 'compatible=handbook-zcu102-emu'))
        copy(P + '/ca.cert.pem', d + '/etc/rauc/ca.cert.pem')
        # the mark-good unit of meta-rauc
        put(units + '/rauc-mark-good.service', '[Unit]\nDescription=RAUC Good-marking Service\n'
            'ConditionKernelCommandLine=|bootchooser.active\nConditionKernelCommandLine=|rauc.slot\n'
            'After=boot-complete.target\nRequires=boot-complete.target\nDefaultDependencies=no\n\n'
            '[Service]\nType=oneshot\nRemainAfterExit=yes\nExecStart=/usr/bin/rauc status mark-good\n\n'
            '[Install]\nWantedBy=multi-user.target\n')
        link('../rauc-mark-good.service', wants + '/rauc-mark-good.service')
        copy(recipe('handbook-health', 'handbook-health-check'), d + '/usr/bin/handbook-health-check', 0o755)
        copy(recipe('handbook-health', 'handbook-health.service'), units + '/handbook-health.service')
        link('../handbook-health.service', units + '/boot-complete.target.requires/handbook-health.service')
        if os.path.isdir(f'{LAYER}/recipes-update/handbook-machine-id'):
            copy(recipe('handbook-machine-id', 'handbook-machine-id'), d + '/usr/bin/handbook-machine-id', 0o755)
            copy(recipe('handbook-machine-id', 'handbook-machine-id.service'), units + '/handbook-machine-id.service')
            link('../handbook-machine-id.service', wants + '/handbook-machine-id.service')
            put(f'{units}/handbook-machine-id.service.d/harness.conf', '[Service]\nStandardOutput=journal+console\nStandardError=journal+console\n')
        copy(recipe('handbook-migrate', 'handbook-migrate'), d + '/usr/bin/handbook-migrate', 0o755)
        copy(recipe('handbook-migrate', 'handbook-migrate.service'), units + '/handbook-migrate.service')
        link('../handbook-migrate.service', wants + '/handbook-migrate.service')
        os.makedirs(d + '/usr/lib/handbook/migrate.d', exist_ok=True)
        if os.path.exists(f'{LAYER}/recipes-update/handbook-migrate/files/data-format'):
            put(d + '/usr/lib/handbook/data-format', f'{data_format}\n')
            for n in range(1, data_format + 1):
                body = f'echo "test step {n}"\n'
                if bad_migration and n == data_format:
                    body = f'echo "test step {n} has a bug"; exit 1\n'
                put(f'{d}/usr/lib/handbook/migrate.d/{n}.sh', body)
    ext = f'{W}/st-{name}.ext4'
    if os.path.exists(ext):
        os.remove(ext)
    sh(f'mke2fs -q -t ext4 -L {name} -d {d} {ext} 256M')
    return ext

def bundle(rel, ext):
    b = f'{W}/st-bundle'
    if os.path.isdir(b):
        shutil.rmtree(b)
    os.makedirs(b)
    shutil.copy(ext, b + '/rootfs.ext4')
    put(b + '/manifest.raucm', f'[update]\ncompatible=handbook-zcu102-emu\nversion=2026.11.{rel}\n\n'
        '[bundle]\nformat=verity\n\n[image.rootfs]\nfilename=rootfs.ext4\n')
    out = f'{W}/st-release{rel}.raucb'
    if os.path.exists(out):
        os.remove(out)
    sh(f'rauc bundle --cert {P}/signer.cert.pem --key {P}/signer.key.pem {b} {out} >/dev/null')
    return out

first = rootfs('release1', '1')
bundles = []
if MODE == 'bundle':
    bundles = [(2, bundle(2, rootfs('release2', 'p', update=False)))]
elif MODE == 'fixed':
    bundles = [(2, bundle(2, rootfs('release2', '2', data_format=2))),
               (3, bundle(3, rootfs('release3', '3', data_format=3, bad_migration=True))),
               (4, bundle(4, rootfs('release4', '4', data_format=3, bad_app=True)))]

data = W + '/st-data'
if os.path.isdir(data):
    shutil.rmtree(data)
os.makedirs(data)
for rel, path in bundles:
    shutil.copy(path, f'{data}/release{rel}.raucb')
if os.path.exists(W + '/st-data.ext4'):
    os.remove(W + '/st-data.ext4')
sh(f'mke2fs -q -t ext4 -L data -d {data} {W}/st-data.ext4 384M')

esp = W + '/st-esp.vfat'
if os.path.exists(esp):
    os.remove(esp)
sh(f'truncate -s 64M {esp} && mkfs.vfat -F 32 -n ESP {esp} >/dev/null')
sh(f'{W}/u-boot/tools/mkimage -A arm64 -T script -C none -d {COMP}/bootscript/edf-ab-boot.cmd {W}/boot.scr >/dev/null')
sh(f"cpp -nostdinc -I {W}/linux/include -I {W}/linux/scripts/dtc/include-prefixes -undef -x assembler-with-cpp "
   f"{os.path.dirname(HERE)}/zcu102-emu.dts | dtc -q -I dts -O dtb -o {W}/emu.dtb -")
sh(f'mcopy -i {esp} {W}/boot.scr {W}/emu.dtb ::')

img = W + '/sd.img'
if os.path.exists(img):
    os.remove(img)
sh(f'truncate -s 1G {img}')
table = '''label: gpt
start=2048, size=131072, type=uefi, name="esp"
size=524288, type=linux, name="rootA"
size=524288, type=linux, name="rootB"
size=786432, type=linux, name="data"
'''
sp.run(['sfdisk', '-q', img], input=table, text=True, check=True)
for start, part in ((2048, esp), (133120, first), (1181696, W + '/st-data.ext4')):
    sh(f'dd if={part} of={img} bs=512 seek={start} conv=notrunc,sparse status=none')
print('image ready:', MODE)
