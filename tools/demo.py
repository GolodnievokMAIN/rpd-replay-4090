"""Create two tiny synthetic profiles for demo.ps1."""

import argparse
import csv
from pathlib import Path

from .purpose import decode, encode, prune, sample
from .scan import inventory


def prepare(root: Path) -> None:
    """Write only new files below a new synthetic workspace."""
    root.mkdir()
    graph = sample()
    first = encode(graph, 52)
    second = encode(prune(graph, {1}), 56)
    if decode(first)[0] != graph or decode(second)[0] != prune(graph, {1}):
        raise ValueError("failed round trip")
    print("USR/RSZ    2 objectives -> 1 | shared activity retained | round trip OK")
    source = root / "Source"
    for name, blob in (("Base", first), ("Overlay", second)):
        folder = source / name / "natives" / "stm"
        folder.mkdir(parents=True)
        (folder / "shared.txt").write_bytes(b"same bytes")
        (folder / "goals.bin").write_bytes(blob)
    for profile, layers in (
        ("A", ["Base/natives"]),
        ("B", ["Base/natives", "Overlay/natives"]),
    ):
        rows, conflicts = inventory(source, layers)
        for _, _, status, key, _, _ in conflicts:
            print(f"{status:16} {key}")
        with (root / f"{profile}.csv").open(
            "x", encoding="utf8", newline=""
        ) as manifest:
            writer = csv.writer(manifest)
            writer.writerow(["Mod", "Path", "Hash", "File"])
            writer.writerows(rows)
        for row in rows:
            target = root / profile / Path(*row.key.split("\\"))
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes((root / Path(*row.source.split("\\"))).read_bytes())


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workspace", type=Path)
    args = parser.parse_args()
    try:
        prepare(args.workspace)
    except (ValueError, OSError) as error:
        parser.error(str(error))
