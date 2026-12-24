#!/usr/bin/env python3
"""Boot the image of mkimage.py until the test ends. One QEMU process per boot: a reboot of the
target ends the process and the next boot starts from reset.
Usage: run.py WORK [MAXBOOTS]"""
import os, re, sys, time
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
WORK = os.path.abspath(sys.argv[1])
MAX = int(sys.argv[2]) if len(sys.argv) > 2 else 14
import run as emu

emu.WORK = WORK
emu.SETUP[1] = r"setenv bootargs_base 'console=ttyPS0,115200 earlycon rw systemd.show_status=0'"
END = rb'reboot: Restarting system|== test done|No slot with attempts left|Kernel panic|"Synchronous Abort"'

def boot(n):
    q = emu.Q(WORK)
    if n == 1:
        assert q.expect(rb'Hit any key', 90), q.text()
        q.send('')
        assert q.expect(rb'ZynqMP> ', 30), q.text()
        for c in emu.SETUP:
            q.send(c)
            assert q.expect(rb'ZynqMP> ', 60), q.text()
        q.send('boot')
    ok = q.expect(END, 420)
    time.sleep(2)
    q.expect(rb'\Z(?!)', 1)
    q.close()
    open(f'{WORK}/st-boot{n}.log', 'w').write(q.text())
    return ok, q.text()

SHOW = re.compile(r'^(Slot |No slot|== |BOOT_|handbook|edf-hello|test step|Environment)|'
                  r'(Installing .*(succeeded|failed)|LastError|marked slot|reboot: Restarting)')

for n in range(1, MAX + 1):
    t0 = time.time()
    ok, text = boot(n)
    print(f'--- boot {n}', flush=True)
    print(f'boot {n}: {time.time() - t0:.0f} s', file=sys.stderr, flush=True)
    for line in text.splitlines():
        s = re.sub(r'^\[[ .0-9]+\] (test-driver|handbook-health-check|handbook-migrate|handbook-machine-id|edf-hello|rauc)\[\d+\]: ', '', line)
        if SHOW.search(s):
            print(s, flush=True)
    if not ok or '== test done' in text or 'No slot with attempts left' in text:
        break
