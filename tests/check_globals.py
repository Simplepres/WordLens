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

root = Path(__file__).resolve().parent.parent / 'WordLens'
fail = 0
for name in ('Language', 'Learning', 'Voice', 'WordLens', 'Settings', 'Assoc'):
    src = root / f'{name}.lua'
    text = src.read_text()
    names = set(re.findall(r'^local\s+(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)', text, re.M))
    # what moved to another file and is used here without being imported
    for other in ('Language', 'Learning', 'WordLens'):
        if other != name:
            names |= set(re.findall(r'^local\s+(?:function\s+)?([a-z_][A-Za-z0-9_]*)', (root / f'{other}.lua').read_text(), re.M))
    out = subprocess.run(['luacheck', str(src), '--std', 'lua51', '--codes', '--no-color', '--max-line-length', '600'], capture_output=True, text=True).stdout
    for l in out.splitlines():
        if 'W11' in l and any(f"variable '{n}'" in l for n in names - {'date', 'time', '_'}):
            fail += 1; print('FAIL', l.strip())
if fail:
    sys.exit(1)
print('PASS globals: nothing is used before it is defined or without being imported')
