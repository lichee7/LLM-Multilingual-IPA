#!/usr/bin/env python3
"""Verify and download the fixed data release, then build the readable directory layout."""
import argparse
import json
import shutil
import urllib.request
import zipfile
from pathlib import Path
from organize import ROOT, organize_dataset, safe_path, sha256

BASE = 'https://github.com/lichee7/LLM-Multilingual-IPA/releases/download/v1.0.0/'

def fetch(url, path):
    req = urllib.request.Request(url, headers={'User-Agent': 'LLM-Multilingual-IPA-layout'})
    temp = path.with_name(path.name + '.partial')
    with urllib.request.urlopen(req, timeout=120) as response, temp.open('wb') as f:
        while chunk := response.read(8 * 1024 * 1024):
            f.write(chunk)
    temp.replace(path)

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--output', type=Path, default=Path('downloads'))
    ap.add_argument('--archive-only', action='store_true', help='Download the original release without layout conversion')
    args = ap.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    archive = output / 'archive-v1.0.0'
    archive.mkdir(exist_ok=True)
    # Use the checked-in asset hashes, not a mutable network-supplied checksum list.
    index = json.loads((ROOT / 'metadata/releases/v1.0.0.json').read_text())
    # Reserve room before fetching or extracting any large data.
    from organize import rows
    data_bytes = sum(int(r['bytes']) for r in rows(ROOT / 'metadata/provenance/files_v1.0.0.csv'))
    download_bytes = sum(r['bytes'] for r in index['assets'] if not (output / r['name']).exists())
    extraction_bytes = max(0, data_bytes - sum(p.stat().st_size for p in archive.rglob('*') if p.is_file()))
    required = download_bytes + extraction_bytes + (0 if args.archive_only else data_bytes) + 32 * 1024 * 1024
    if shutil.disk_usage(output).free < required:
        raise RuntimeError(f'Insufficient free space before download/extraction: need at least {required / 2**30:.2f} GiB')
    for item in index['assets']:
        name = item['name']
        if Path(name).name != name:
            raise ValueError('Unsafe asset name')
        path = output / name
        if not path.exists() or sha256(path) != item['sha256']:
            fetch(BASE + name, path)
        if path.stat().st_size != item['bytes'] or sha256(path) != item['sha256']:
            raise RuntimeError('Asset verification failed: ' + name)
        print('Verified', name, flush=True)
        with zipfile.ZipFile(path) as z:
            for info in z.infolist():
                safe_path(archive, info.filename)
            z.extractall(archive)
    if not args.archive_only:
        organize_dataset(archive / 'dataset', output / 'dataset')
    print('Original release retained at', archive / 'dataset')

if __name__ == '__main__':
    main()
