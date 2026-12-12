#!/usr/bin/env python3
"""Download verified source ZIPs and materialize only the final datasets."""
import argparse
import json
import shutil
import urllib.request
from pathlib import Path
from organize import ROOT, organize_archives, required_bytes, sha256

BASE = 'https://github.com/lichee7/LLM-Multilingual-IPA/releases/download/v1.0.0/'

def fetch(url, path):
    req = urllib.request.Request(url, headers={'User-Agent': 'LLM-Multilingual-IPA-final'})
    temp = path.with_name(path.name + '.partial')
    try:
        with urllib.request.urlopen(req, timeout=120) as response, temp.open('wb') as f:
            while chunk := response.read(8 * 1024 * 1024):
                f.write(chunk)
        temp.replace(path)
    finally:
        if temp.exists():
            temp.unlink()

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--output', type=Path, default=Path('downloads'))
    ap.add_argument('--assets-dir', type=Path, help='Use already-downloaded source ZIPs from this directory')
    args = ap.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    destination = output / 'dataset'
    if destination.exists() and (not destination.is_dir() or any(destination.iterdir())):
        ap.error('dataset/ must be new or empty; existing files will not be overwritten')
    cache = args.assets_dir.resolve() if args.assets_dir else output / 'cache'
    index = json.loads((ROOT / 'metadata/releases/v1.0.0.json').read_text())
    archives, pending = [], []
    for item in index['assets']:
        name = item['name']
        if Path(name).name != name:
            raise ValueError('Unsafe asset name')
        path = cache / name
        valid = path.is_file() and path.stat().st_size == item['bytes'] and sha256(path) == item['sha256']
        if not valid:
            if args.assets_dir:
                raise RuntimeError('Local source ZIP is absent or has a wrong checksum: ' + name)
            pending.append((item, path))
        archives.append(path)
    required = required_bytes() + sum(item['bytes'] for item, _ in pending)
    if shutil.disk_usage(output).free < required:
        raise RuntimeError(f'Insufficient free space before download: need at least {required / 2**30:.2f} GiB')
    cache.mkdir(parents=True, exist_ok=True)
    for item, path in pending:
        fetch(BASE + item['name'], path)
        if path.stat().st_size != item['bytes'] or sha256(path) != item['sha256']:
            raise RuntimeError('Source ZIP verification failed: ' + item['name'])
    organize_archives(archives, destination)
    print('Final datasets ready at', destination)

if __name__ == '__main__':
    main()
