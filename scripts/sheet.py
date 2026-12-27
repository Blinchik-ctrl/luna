#!/usr/bin/env python3
"""Склейка снимков в один лист: sheet.py out.png a b c (имена из папки snaps)."""
import sys
from PIL import Image
S = '/tmp/luna-build/snaps/'
ims = [Image.open(f'{S}{n}.png').convert('RGB') for n in sys.argv[2:]]
o = Image.new('RGB', (sum(i.width for i in ims) + 20 * (len(ims) - 1), max(i.height for i in ims)), '#888')
x = 0
for i in ims:
    o.paste(i, (x, 0)); x += i.width + 20
o.resize((o.width // 2, o.height // 2)).save(S + sys.argv[1])
