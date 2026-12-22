#!/usr/bin/env python3
"""Pack the addon and upload it to CurseForge. Run by .github/workflows/curseforge.yml.

    python3 tools/publish_curseforge.py --dry      # only pack and show what would be sent

Uploads when the version in WordLens.toc differs from the previous commit (or FORCE=true).
The changelog is the section of CHANGELOG.md for this version. The token comes from the
environment (CF_API_TOKEN) and is never printed.
"""
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
API = os.environ.get('CF_API', 'https://wow.curseforge.com')
PROJECT = 1893765


def field(toc, name):
    return re.search(rf'^## {name}: *(.+?)\s*$', toc, re.M).group(1)


def pack(version):
    path = REPO / f'WordLens-{version}.zip'
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in sorted((REPO / 'WordLens').rglob('*')):
            if f.is_file() and '__pycache__' not in f.parts:
                z.write(f, f.relative_to(REPO))
    return path


def changelog(version):
    m = re.search(rf'^## {re.escape(version)}\b[^\n]*\n(.*?)(?=^## |\Z)', (REPO / 'CHANGELOG.md').read_text(encoding='utf-8'), re.M | re.S)
    if not m:
        sys.exit(f'CHANGELOG.md has no section "## {version}"')
    return m.group(1).strip()


def call(path, token, data=None, kind=None):
    req = urllib.request.Request(API + path, data=data, headers={'X-Api-Token': token, 'User-Agent': 'WordLens-release'})
    if kind:
        req.add_header('Content-Type', kind)
    try:
        return json.load(urllib.request.urlopen(req, timeout=180))
    except urllib.error.HTTPError as e:
        sys.exit(f'CurseForge answered {e.code}: {e.read().decode("utf-8", "replace")[:500]}')


def main():
    toc = (REPO / 'WordLens/WordLens.toc').read_text(encoding='utf-8')
    version, dry = field(toc, 'Version'), '--dry' in sys.argv
    if not dry and os.environ.get('FORCE') != 'true':
        old = subprocess.run(['git', 'show', 'HEAD^:WordLens/WordLens.toc'], cwd=REPO, capture_output=True, text=True).stdout
        if old and field(old, 'Version') == version:
            print(f'version {version} did not change, nothing to publish'); return
    # 16001 -> 1.60.1
    games = [f'{int(n) // 10000}.{int(n) // 100 % 100}.{int(n) % 100}' for n in field(toc, 'Interface').split(',')]
    notes, path = changelog(version), pack(version)
    print(f'{path.name}: {path.stat().st_size / 1e6:.1f} MB for {", ".join(games)}\n\n{notes}')
    if dry:
        return
    token = os.environ.get('CF_API_TOKEN')
    if not token:
        print('::warning::Not published: add the secret CF_API_TOKEN (Settings, Secrets and variables, Actions)'); return
    ids = [v['id'] for v in call('/api/game/versions', token) if v['name'] in games]
    if not ids:
        sys.exit(f'CurseForge does not know game version {games}')
    meta = {'changelog': notes, 'changelogType': 'markdown', 'displayName': f'WordLens {version}', 'gameVersions': ids, 'releaseType': 'release'}
    b = uuid.uuid4().hex
    body = (f'--{b}\r\nContent-Disposition: form-data; name="metadata"\r\n\r\n{json.dumps(meta)}\r\n'
            f'--{b}\r\nContent-Disposition: form-data; name="file"; filename="{path.name}"\r\nContent-Type: application/zip\r\n\r\n').encode() \
        + path.read_bytes() + f'\r\n--{b}--\r\n'.encode()
    print('uploaded, file', call(f'/api/projects/{PROJECT}/upload-file', token, body, f'multipart/form-data; boundary={b}')['id'])


if __name__ == '__main__':
    main()
