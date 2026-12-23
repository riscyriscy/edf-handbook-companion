#!/usr/bin/env python3
"""Drive the update run on the QEMU machine xlnx-zcu102: one QEMU process per boot, so each
boot starts from reset and a killed process stands in for the reset of a watchdog.
Usage: run.py WORK [FIRST LAST]     (default: boots 1 to 6 on a fresh WORK/sd.img)"""
import os, re, select, subprocess, sys, time

WORK = os.path.abspath(sys.argv[1])

ANSI = re.compile(rb'\x1b\[[0-9;?]*[A-Za-z]|\r')

class Q:
    def __init__(s, work):
        s.p = subprocess.Popen(['qemu-system-aarch64', '-M', 'xlnx-zcu102,audiodev=a0,secure=on,virtualization=on', '-audiodev', 'none,id=a0', '-m', '2G',
            '-display', 'none', '-serial', 'stdio', '-serial', 'null', '-monitor', 'none', '-no-reboot',
            '-device', f'loader,file={work}/u-boot/u-boot.elf,cpu-num=0', '-device', f'loader,file={work}/u-boot/u-boot.dtb,addr=0x100000,force-raw=on',
            '-drive', f'file={work}/sd.img,if=sd,format=raw,index=1'], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        s.buf = b''
    def expect(s, pat, t=60):
        end = time.time() + t
        start = s.mark
        while time.time() < end:
            if re.search(pat, ANSI.sub(b'', s.buf[start:])): return True
            r, _, _ = select.select([s.p.stdout], [], [], 0.2)
            if r:
                d = os.read(s.p.stdout.fileno(), 4096)
                if not d: return False
                s.buf += d
        return False
    mark = 0
    def send(s, line):
        s.mark = len(s.buf)
        for ch in line + '\n':
            s.p.stdin.write(ch.encode()); s.p.stdin.flush(); time.sleep(0.004)
    def text(s, frm=0): return ANSI.sub(b'', s.buf[frm:]).decode(errors='replace')
    def close(s): s.p.kill()


SETUP = [r"setenv devtype mmc; setenv devnum 0",
         r"setenv bootargs_base 'console=ttyPS0,115200 earlycon rw'",
         r"setenv ab_boot 'booti ${kernel_addr_r} - 0x14000000'",
         r"setenv bootcmd 'fatload mmc 0:1 0x14000000 emu.dtb; fatload mmc 0:1 0x20000000 boot.scr; source 0x20000000'",
         "saveenv"]

def boot(n, first=False, limit=300):
    q = Q(WORK)
    if first:
        assert q.expect(rb'Hit any key', 90), q.text()
        q.send(''); assert q.expect(rb'ZynqMP> ', 30), q.text()
        for c in SETUP:
            q.send(c); assert q.expect(rb'ZynqMP> ', 60), q.text()
        q.send('boot')
    ok = q.expect(rb'== end of boot|Kernel panic|No slot with attempts left|"Synchronous Abort"', limit)
    time.sleep(2)
    q.expect(rb'\Z(?!)', 1)
    q.close()
    open(f'{WORK}/boot{n}.log', 'w').write(q.text())
    return ok, q.text()

if __name__ == '__main__':
    first, last = (int(sys.argv[2]), int(sys.argv[3])) if len(sys.argv) > 3 else (1, 6)
    for n in range(first, last + 1):
        t0 = time.time()
        ok, text = boot(n, first=(n == 1))
        print(f'--- boot {n}: {ok} {time.time() - t0:.0f}s', flush=True)
