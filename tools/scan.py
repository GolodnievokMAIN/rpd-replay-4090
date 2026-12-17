"""Inventory extracted RE2 layers in priority order. Last layer wins in the report only."""
import argparse
import csv
import hashlib
from pathlib import Path


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest().upper()


def inventory(source, layers):
    files, collisions = {}, []
    source = source.resolve(strict=True)
    for layer in layers:
        root = (source / layer).resolve(strict=True)
        if not root.is_relative_to(source) or root == source or root.name.lower() != 'natives':
            raise ValueError(f'Expected a natives folder inside Source: {layer}')
        mod = root.relative_to(source).parts[0]
        local = set()
        for item in sorted(root.rglob('*')):
            if not item.resolve().is_relative_to(root) or item.is_symlink():
                raise ValueError(f'External link: {item}')
            if not item.is_file():
                continue
            key = 'natives\\' + item.relative_to(root).as_posix().replace('/', '\\').lower()
            if not key.startswith('natives\\stm\\'):
                continue
            if key in local:
                raise ValueError(f'Case collision in {mod}: {key}')
            local.add(key)
            fingerprint = digest(item)
            if key in files:
                old, _, prior, _ = files[key]
                status = 'Identical' if prior == fingerprint else 'Review override'
                collisions.append((old, mod, status, key, prior, fingerprint))
            relative = item.relative_to(source).as_posix().replace('/', '\\')
            files[key] = (mod, key, fingerprint, 'Source\\' + relative)
        if not local:
            raise ValueError(f'Empty STM layer: {layer}')
    return [files[key] for key in sorted(files)], collisions


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('source', type=Path)
    cli.add_argument('out', type=Path, help='new report directory')
    cli.add_argument('layers', nargs='+', help='paths to natives relative to Source')
    args = cli.parse_args()
    rows, overrides = inventory(args.source, args.layers)
    args.out.mkdir()
    for name, headings, data in [
        ('candidate', 'Mod Path Hash File', rows),
        ('overlaps', 'First Second Result Path Hash1 Hash2', overrides),
    ]:
        with (args.out / (name + '.csv')).open('x', encoding='utf-8-sig', newline='') as f:
            writer = csv.writer(f, quoting=csv.QUOTE_ALL)
            writer.writerow(headings.split())
            writer.writerows(data)
    print(f'{len(rows)} paths, {len(overrides)} overlaps. Review before changing profiles.')
