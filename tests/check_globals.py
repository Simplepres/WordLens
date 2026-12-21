#!/usr/bin/env python3
"""A file-level local used above its definition is a nil global at load time: the rest of
WordLens.lua then never runs (no minimap button, no windows). The test mock hides this, so
luacheck looks for it here.

    python3 tests/check_globals.py
"""
import re
import subprocess
import sys
from pathlib import Path

src = Path(__file__).resolve().parent.parent / 'WordLens' / 'WordLens.lua'
names = set(re.findall(r'^local\s+([A-Za-z_][A-Za-z0-9_]*)', src.read_text(), re.M))
out = subprocess.run(['luacheck', str(src), '--std', 'lua51', '--codes', '--no-color', '--max-line-length', '400', '--globals', 'L'],
                     capture_output=True, text=True).stdout
bad = [l.strip() for l in out.splitlines() if 'W11' in l and any(f"variable '{n}'" in l for n in names)]
for l in bad:
    print('FAIL', l)
if bad:
    sys.exit(1)
print('PASS globals: no file-level local is used before it is defined')
