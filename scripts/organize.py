#!/usr/bin/env python3
"""Materialize only the selected final results from the fixed source release."""
import argparse
import csv
import hashlib
import shutil
import tempfile
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]

def sha256(path):
    h = hashlib.sha256()
    with Path(path).open('rb') as f:
        for chunk in iter(lambda: f.read(8 * 1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()

def rows(path):
    with Path(path).open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

def safe_path(base, relative):
    p = PurePosixPath(relative)
    if not relative or p.is_absolute() or '..' in p.parts or '\\' in relative:
        raise ValueError('Unsafe relative path: ' + relative)
    result = (Path(base) / Path(*p.parts)).resolve()
    if not result.is_relative_to(Path(base).resolve()):
        raise ValueError('Path escapes dataset root: ' + relative)
    return result

def selection(repo_root=ROOT):
    repo_root = Path(repo_root)
    inventory = {r['path']: r for r in rows(repo_root / 'metadata/provenance/files_v1.0.0.csv')}
    mapping = rows(repo_root / 'metadata/path_map.csv')
    old_paths, destinations = set(), set()
    for row in mapping:
        old, new = row['old_path'], row['new_path']
        safe_path(repo_root, old)
        safe_path(repo_root, new)
        if old not in inventory or old in old_paths or new.casefold() in destinations:
            raise ValueError('Invalid or duplicate final selection: ' + old)
        old_paths.add(old)
        destinations.add(new.casefold())
    if not mapping:
        raise ValueError('The final selection is empty')
    return [(r['old_path'], r['new_path'], inventory[r['old_path']]) for r in mapping]

def required_bytes(repo_root=ROOT):
    selected = sum(int(r['bytes']) for _, _, r in selection(repo_root))
    overlay = sum(p.stat().st_size for p in Path(repo_root).rglob('*') if p.is_file() and '__pycache__' not in p.parts)
    return selected + overlay + 32 * 1024 * 1024

def prepare_output(output, repo_root):
    output = Path(output)
    if output.is_symlink():
        raise ValueError('Output cannot be a symbolic link')
    output = output.resolve()
    if output.exists() and (not output.is_dir() or any(output.iterdir())):
        raise ValueError('Output must be new or empty; existing data will not be overwritten')
    probe = output.parent
    while not probe.exists():
        probe = probe.parent
    required = required_bytes(repo_root)
    if shutil.disk_usage(probe).free < required:
        raise ValueError(f'Insufficient free space for final datasets: need at least {required / 2**30:.2f} GiB')
    output.parent.mkdir(parents=True, exist_ok=True)
    return output

def finish_dataset(output, repo_root, checksums):
    overlay = [Path(repo_root) / x for x in ['README.md', 'CITATION.cff', 'LICENSE', 'manifest.csv']]
    for name in ['docs', 'metadata', 'scripts', 'analysis', 'figures', 'data']:
        overlay.extend(p for p in (Path(repo_root) / name).rglob('*') if p.is_file() and '__pycache__' not in p.parts)
    for src in overlay:
        if not src.is_file():
            continue
        relative = src.relative_to(repo_root).as_posix()
        dst = safe_path(output, relative)
        if dst.exists():
            raise ValueError('Repository overlay collides with selected data: ' + relative)
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        checksums[relative] = sha256(dst)
    for entry in rows(output / 'metadata/manifest_full.csv'):
        for field in ['score_path', 'response_path', 'config_path']:
            if entry[field] and not safe_path(output, entry[field]).is_file():
                raise ValueError('Final manifest path is unresolved: ' + entry[field])
    (output / 'SHA256SUMS.txt').write_text(''.join(h + '  ' + p + '\n' for p, h in sorted(checksums.items())), encoding='utf-8')

def organize_dataset(source, output, repo_root=ROOT):
    source, repo_root = Path(source).resolve(), Path(repo_root).resolve()
    destination = Path(output).resolve()
    if not source.is_dir():
        raise ValueError('Original extracted dataset directory does not exist')
    if source == destination or source.is_relative_to(destination) or destination.is_relative_to(source):
        raise ValueError('Source and output must be separate, non-nested directories')
    plan = selection(repo_root)
    output = prepare_output(output, repo_root)
    for old, _, expected in plan:
        src = safe_path(source, old)
        if not src.is_file() or src.stat().st_size != int(expected['bytes']) or sha256(src) != expected['sha256']:
            raise ValueError('Source file verification failed: ' + old)
    with tempfile.TemporaryDirectory(prefix='.final-dataset-', dir=output.parent) as temp:
        stage = Path(temp) / 'dataset'
        stage.mkdir()
        checksums = {}
        for old, new, expected in plan:
            dst = safe_path(stage, new)
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(safe_path(source, old), dst)
            checksums[new] = expected['sha256']
        finish_dataset(stage, repo_root, checksums)
        stage.replace(output)
    print('Materialized', len(plan), 'selected final files at', output)
    return checksums

def organize_archives(archives, output, repo_root=ROOT):
    """Read selected members directly; unselected stages are never extracted."""
    repo_root = Path(repo_root).resolve()
    plan = {'dataset/' + old: (new, expected) for old, new, expected in selection(repo_root)}
    output = prepare_output(output, repo_root)
    seen = set()
    with tempfile.TemporaryDirectory(prefix='.final-dataset-', dir=output.parent) as temp:
        stage = Path(temp) / 'dataset'
        stage.mkdir()
        checksums = {}
        for archive in archives:
            with zipfile.ZipFile(archive) as z:
                for info in z.infolist():
                    if info.filename not in plan:
                        continue
                    if info.filename in seen:
                        raise ValueError('Duplicate selected archive member: ' + info.filename)
                    new, expected = plan[info.filename]
                    if info.file_size != int(expected['bytes']):
                        raise ValueError('Archive member size mismatch: ' + info.filename)
                    dst = safe_path(stage, new)
                    dst.parent.mkdir(parents=True, exist_ok=True)
                    digest = hashlib.sha256()
                    with z.open(info) as src, dst.open('wb') as target:
                        for chunk in iter(lambda: src.read(8 * 1024 * 1024), b''):
                            digest.update(chunk)
                            target.write(chunk)
                    if digest.hexdigest() != expected['sha256']:
                        raise ValueError('Archive member hash mismatch: ' + info.filename)
                    checksums[new] = expected['sha256']
                    seen.add(info.filename)
        if seen != set(plan):
            raise ValueError('Selected final files are absent from the provided archives')
        finish_dataset(stage, repo_root, checksums)
        stage.replace(output)
    print('Materialized', len(plan), 'selected final files at', output)
    return checksums

def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('source', type=Path, help='Original extracted dataset/ directory')
    ap.add_argument('--output', type=Path, required=True, help='New or empty final dataset directory')
    args = ap.parse_args()
    organize_dataset(args.source, args.output)

if __name__ == '__main__':
    main()
