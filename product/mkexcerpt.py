#!/usr/bin/env python3
"""Writes out/excerpt.txt: the headings, the result lines and the summary of out/product-checks.txt (the listing of Chapter 15)."""
import os, re
here = os.path.dirname(os.path.abspath(__file__))
keep = re.compile(r'^(== |\$ python3 |regions:|failures:|FAIL|slots started|memory: |pins and clocks: |boot script: )')
lines = [l.rstrip() for l in open(os.path.join(here, 'out/product-checks.txt'))]
out = ['$ ./run-product-checks.sh'] + [l for l in lines if keep.match(l)]
open(os.path.join(here, 'out/excerpt.txt'), 'w').write('\n'.join(out) + '\n')
