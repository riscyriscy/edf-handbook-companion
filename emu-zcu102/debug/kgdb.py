"""Boot the kernel with an initramfs that runs debug/init: ftrace events and the function graph
tracer, then a gdb session over kgdb on the second UART.  Usage: kgdb.py WORK"""
import os, select, shutil, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
os.chdir(sys.argv[1])
shutil.rmtree('debugroot', ignore_errors=True)
shutil.copytree('base', 'debugroot', symlinks=True)
for d in ('proc', 'sys', 'dev'):
    os.makedirs('debugroot/' + d, exist_ok=True)
shutil.copy(HERE + '/init', 'debugroot/init')
os.chmod('debugroot/init', 0o755)
subprocess.run('cd debugroot && find . | cpio -o -H newc --quiet | gzip -1 > ../debug.cpio.gz', shell=True, check=True)
p = subprocess.Popen(['qemu-system-aarch64', '-M', 'xlnx-zcu102,audiodev=a0', '-audiodev', 'none,id=a0', '-m', '1G', '-display', 'none',
    '-serial', 'stdio', '-serial', 'tcp:127.0.0.1:1235,server=on,wait=off', '-monitor', 'none',
    '-kernel', 'kbuild/arch/arm64/boot/Image', '-dtb', 'emu.dtb', '-initrd', 'debug.cpio.gz',
    '-append', 'console=ttyPS0,115200 earlycon kgdboc=ttyPS1,115200 nokaslr',
    '-drive', 'file=sd.img,if=sd,format=raw,index=1'], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
buf = b''
def until(s, t):
    global buf
    end = time.time() + t
    while time.time() < end:
        if s in buf: return True
        r, _, _ = select.select([p.stdout], [], [], 0.2)
        if r:
            d = os.read(p.stdout.fileno(), 4096)
            if not d: return False
            buf += d
    return False
print('entered', until(b'Entering kdb', 60))
time.sleep(2)
g = subprocess.run(['gdb-multiarch', '-q', '-batch', '-x', HERE + '/cmds.gdb', 'kbuild/vmlinux'], capture_output=True, text=True, timeout=120)
open('gdb.log', 'w').write(g.stdout + g.stderr)
print('continued', until(b'== end of boot', 40))
p.kill()
open('kgdb-console.log', 'wb').write(buf)
