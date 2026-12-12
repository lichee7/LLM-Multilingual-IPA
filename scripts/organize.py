#!/usr/bin/env python3
"""Build the readable layout from the unchanged v1.0.0 extracted dataset."""
import argparse
import csv
import hashlib
import os
import shutil
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]

def sha256(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(8 * 1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()

def rows(path):
    with path.open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

def safe_path(base, relative):
    p = PurePosixPath(relative)
    if not relative or p.is_absolute() or '..' in p.parts or '\\' in relative:
        raise ValueError('Unsafe relative path: ' + relative)
    result = (base / Path(*p.parts)).resolve()
    if not result.is_relative_to(base.resolve()):
        raise ValueError('Path escapes dataset root: ' + relative)
    return result

def organize_dataset(source, output, repo_root=ROOT):
    source, output, repo_root = Path(source).resolve(), Path(output).resolve(), Path(repo_root).resolve()
    if not source.is_dir():
        raise ValueError('Original extracted dataset directory does not exist')
    if output == source or output.is_relative_to(source) or source.is_relative_to(output):
        raise ValueError('Source and output must be separate, non-nested directories')
    if output.exists() and any(output.iterdir()):
        raise ValueError('Output must be new or empty; existing data will not be overwritten')

    mapping = rows(repo_root / 'metadata/path_map.csv')
    inventory = {r['path']: r for r in rows(repo_root / 'metadata/provenance/files_v1.0.0.csv')}
    if {r['old_path'] for r in mapping} != set(inventory):
        raise ValueError('Path map does not cover the complete original file inventory')
    probe = output.parent
    while not probe.exists():
        probe = probe.parent
    required = sum(int(r['bytes']) for r in inventory.values()) + 32 * 1024 * 1024
    if shutil.disk_usage(probe).free < required:
        raise ValueError(f'Insufficient free space for a separate organized copy: need at least {required / 2**30:.2f} GiB')
    destinations = set()
    plan = []
    for r in mapping:
        src, dst = safe_path(source, r['old_path']), safe_path(output, r['new_path'])
        key = str(dst).casefold()
        if key in destinations:
            raise ValueError('Destination collision: ' + r['new_path'])
        destinations.add(key)
        expected = inventory[r['old_path']]
        if not src.is_file() or src.stat().st_size != int(expected['bytes']) or sha256(src) != expected['sha256']:
            raise ValueError('Source file verification failed: ' + r['old_path'])
        plan.append((src, dst, expected['sha256']))

    # Verify every source before materializing any of the reorganized dataset.
    checksums = {}
    for src, dst, digest in plan:
        dst.parent.mkdir(parents=True, exist_ok=True)
        # Copy rather than hard-link so editing the new layout cannot alter the source archive.
        shutil.copy2(src, dst)
        checksums[dst.relative_to(output).as_posix()] = digest
    for name in ['SHA256SUMS.txt', 'files_manifest.csv']:
        src = source / name
        if src.is_file():
            dst = output / 'metadata/provenance/release-files' / name
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(src, dst)
            checksums[dst.relative_to(output).as_posix()] = sha256(dst)

    # Overlay current documentation and indexes; raw experiment bytes are untouched.
    overlay = []
    for name in ['README.md', 'CITATION.cff', 'LICENSE', 'manifest.csv']:
        if (repo_root / name).is_file():
            overlay.append(repo_root / name)
    for name in ['docs', 'metadata', 'scripts', 'analysis', 'figures', 'data']:
        if (repo_root / name).is_dir():
            overlay.extend(p for p in (repo_root / name).rglob('*') if p.is_file() and '__pycache__' not in p.parts)
    for src in overlay:
        relative = src.relative_to(repo_root).as_posix()
        dst = safe_path(output, relative)
        if dst.exists():
            raise ValueError('Repository overlay would replace archived data: ' + relative)
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        checksums[relative] = sha256(dst)

    for entry in rows(output / 'metadata/manifest_full.csv'):
        for field in ['score_path', 'response_path', 'config_path']:
            if entry[field] and not safe_path(output, entry[field]).is_file():
                raise ValueError('Migrated manifest path is unresolved: ' + entry[field])
    (output / 'SHA256SUMS.txt').write_text(''.join(h + '  ' + p + '\n' for p, h in sorted(checksums.items())), encoding='utf-8')
    print('Organized', len(plan), 'original files at', output)
    return checksums

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('source', type=Path, help='Original extracted dataset/ directory')
    ap.add_argument('--output', type=Path, required=True, help='New or empty output directory')
    args = ap.parse_args()
    organize_dataset(args.source, args.output)

if __name__ == '__main__':
    main()
