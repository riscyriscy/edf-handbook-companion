#!/usr/bin/env python3
"""Writes out/excerpt.txt: five cases of out/boot-script.txt without the console noise (the text of Chapter 12)."""
import re, os
here = os.path.dirname(os.path.abspath(__file__))
t = open(os.path.join(here, 'out/boot-script.txt')).read().split('\n')
keep = re.compile(r'^(\$ |Slot |BOOT |saved:|No slot|Environment not saved|\*\* Unable|\s*do_load)')
cases, cur = {}, None
for l in t:
    m = re.match(r'== (\d+)\. (.*)', l)
    if m: cur = int(m.group(1)); cases[cur] = ['# %s. %s' % (m.group(1), m.group(2))]; continue
    if cur and keep.match(l): cases[cur].append(l.strip() if l.strip().startswith('do_load') else l.rstrip())
out = []
for c in (3, 5, 7, 8, 9): out += cases[c] + ['']
open(os.path.join(here, 'out/excerpt.txt'), 'w').write('\n'.join(out[:-1]) + '\n')
