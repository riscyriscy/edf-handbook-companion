"""Build the SD card image of the emulated update run: ESP, rootA, rootB and data."""
import os, shutil, subprocess as sp, sys
HERE = os.path.dirname(os.path.abspath(__file__))
COMP = os.path.dirname(HERE)
R = os.path.abspath(sys.argv[1])
IMG = R + '/sd.img'
KERNEL = R + '/kbuild/arch/arm64/boot/Image'

def sh(cmd, **kw):
    sp.run(cmd, shell=True, check=True, **kw)

def put(path, text, mode=0o644):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w') as f:
        f.write(text)
    os.chmod(path, mode)

# test keys
P = R + '/pki'
os.makedirs(P, exist_ok=True)
if not os.path.exists(P + '/signer.cert.pem'):
    sh(f'''cd {P}
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout ca.key.pem -out ca.cert.pem -subj "/O=Handbook Test/CN=Handbook Test CA" -days 3650 -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign" 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout signer.key.pem -out signer.csr -subj "/O=Handbook Test/CN=Handbook Test Signer" 2>/dev/null
printf 'basicConstraints=CA:FALSE\\nkeyUsage=digitalSignature\\nextendedKeyUsage=codeSigning\\n' > eku.ext
openssl x509 -req -in signer.csr -CA ca.cert.pem -CAkey ca.key.pem -CAcreateserial -out signer.cert.pem -days 3650 -extfile eku.ext 2>/dev/null''')

conf = open(COMP + '/meta-handbook/recipes-update/rauc/files/system.conf').read()
conf = conf.replace('compatible=handbook-vpk120', 'compatible=handbook-zcu102-emu')
fwenv = open(COMP + '/meta-handbook/recipes-update/handbook-fwenv/files/zynqmp/fw_env.config').read()

for rel in (1, 2, 3):
    d = f'{R}/root{rel}'
    shutil.rmtree(d, ignore_errors=True)
    shutil.copytree(R + '/base', d, symlinks=True)
    for sub in ('proc', 'sys', 'dev', 'tmp', 'run', 'efi', 'data', 'var', 'etc', 'boot', 'sbin'):
        os.makedirs(f'{d}/{sub}', exist_ok=True)
    os.symlink('../run/lock', f'{d}/var/lock')
    shutil.copy(HERE + '/slot-init', f'{d}/sbin/init'); os.chmod(f'{d}/sbin/init', 0o755)
    shutil.copy(KERNEL, f'{d}/boot/Image')
    put(f'{d}/etc/handbook-release', f'RELEASE={rel}\n')
    put(f'{d}/etc/rauc/system.conf', conf)
    shutil.copy(P + '/ca.cert.pem', f'{d}/etc/rauc/ca.cert.pem')
    put(f'{d}/etc/fw_env.config', fwenv)
    put(f'{d}/etc/passwd', 'root:x:0:0:root:/:/bin/sh\n')
    put(f'{d}/etc/group', 'root:x:0:\n')
    put(f'{d}/etc/bus.conf', '<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-Bus Bus Configuration 1.0//EN" '
        '"http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">\n<busconfig><type>system</type>'
        '<listen>unix:path=/run/dbus/system_bus_socket</listen>\n<policy context="default"><allow send_destination="*"/>'
        '<allow eavesdrop="true"/><allow own="*"/></policy></busconfig>\n')
    ext = f'{R}/root{rel}.ext4'
    if os.path.exists(ext):
        os.remove(ext)
    sh(f'mke2fs -q -t ext4 -L release{rel} -d {d} {ext} 128M')

# bundles for releases 2 and 3
for rel in (2, 3):
    b = f'{R}/bundle{rel}'
    shutil.rmtree(b, ignore_errors=True)
    os.makedirs(b)
    shutil.copy(f'{R}/root{rel}.ext4', b + '/rootfs.ext4')
    put(b + '/manifest.raucm', f'[update]\ncompatible=handbook-zcu102-emu\nversion={rel}\n\n[bundle]\nformat=verity\n\n'
        '[image.rootfs]\nfilename=rootfs.ext4\n')
    out = f'{R}/release{rel}.raucb'
    if os.path.exists(out):
        os.remove(out)
    sh(f'rauc bundle --cert {P}/signer.cert.pem --key {P}/signer.key.pem {b} {out} >/dev/null')

# data partition with the two bundles
data = R + '/dataroot'
shutil.rmtree(data, ignore_errors=True); os.makedirs(data)
for rel in (2, 3):
    shutil.copy(f'{R}/release{rel}.raucb', data)
if os.path.exists(R + '/data.ext4'):
    os.remove(R + '/data.ext4')
sh(f'mke2fs -q -t ext4 -L data -d {data} {R}/data.ext4 192M')

# FAT partition: boot script and the device tree of the kernel
esp = R + '/esp.vfat'
if os.path.exists(esp):
    os.remove(esp)
sh(f'truncate -s 64M {esp} && mkfs.vfat -F 32 -n ESP {esp} >/dev/null')
sh(f"{R}/u-boot/tools/mkimage -A arm64 -T script -C none -d {COMP}/bootscript/edf-ab-boot.cmd {R}/boot.scr >/dev/null")
sh(f'mcopy -i {esp} {R}/boot.scr {R}/emu.dtb ::')

# SD card: GPT with the names the boot script and system.conf use
if os.path.exists(IMG):
    os.remove(IMG)
sh(f'truncate -s 1G {IMG}')
table = '''label: gpt
start=2048, size=131072, type=uefi, name="esp"
size=262144, type=linux, name="rootA"
size=262144, type=linux, name="rootB"
size=393216, type=linux, name="data"
'''
sp.run(['sfdisk', '-q', IMG], input=table, text=True, check=True)
for start, part in ((2048, esp), (133120, f'{R}/root1.ext4'), (657408, f'{R}/data.ext4')):
    sh(f'dd if={part} of={IMG} bs=512 seek={start} conv=notrunc,sparse status=none')
sh(f'sfdisk -l {IMG} | tail -5')
