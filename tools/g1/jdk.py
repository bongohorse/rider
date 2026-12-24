#!/usr/bin/env python3
"""CI: download the pinned JDK for this runner and check it against tools/toolchain-lock.json.

The file is the one actions/setup-java used to look up through api.adoptium.net. Address and SHA-256 are fixed in the lock
now, so neither an outage of that service nor a changed answer from it reaches a build.
"""
import hashlib
import json
import os
import platform
import shutil
import time
import urllib.request
from pathlib import Path

LOCK = json.loads((Path(__file__).resolve().parents[2] / 'tools/toolchain-lock.json').read_text())['jdk']
ATTEMPTS = 3


def fetch(host, folder, wait=time.sleep):
    """Return the verified archive of host in folder; an unknown host or another content fails."""
    entry = LOCK['archives'].get(host)
    if entry is None:
        raise RuntimeError(f'No pinned JDK for {host}')
    target = Path(folder) / entry['url'].rpartition('/')[2]
    for attempt in range(1, ATTEMPTS + 1):
        try:
            with urllib.request.urlopen(entry['url'], timeout=120) as response, target.open('wb') as output:
                shutil.copyfileobj(response, output)
            break
        except OSError as error:
            print(f'JDK download, attempt {attempt}: {error}', flush=True)
            if attempt == ATTEMPTS:
                raise
            wait(5 * attempt)
    with target.open('rb') as source:
        digest = hashlib.file_digest(source, 'sha256').hexdigest()
    if digest != entry['sha256']:
        target.unlink()
        raise RuntimeError(f'JDK SHA-256 mismatch: {digest}; do not run an unverified JDK')
    return target


if __name__ == '__main__':
    archive = fetch(f'{platform.system()}-{platform.machine()}'.lower(), os.environ['RUNNER_TEMP'])
    with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as output:
        output.write(f'file={archive}\nversion={LOCK["ci_selector"]}\n')
    print(f'PASS JDK {LOCK["build"]}: {archive.name}, SHA-256 as pinned')
