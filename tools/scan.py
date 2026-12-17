"""Scan extracted STM layers in ascending priority without changing any input."""

import argparse
import csv
import hashlib
import stat
from collections.abc import Sequence
from pathlib import Path
from typing import NamedTuple


class Entry(NamedTuple):
    mod: str
    key: str
    file: Path
    relative: str


class Row(NamedTuple):
    mod: str
    key: str
    digest: str
    source: str


Overlap = tuple[str, str, str, str, str, str]


def digest(path: Path) -> str:
    """Hash in bounded chunks, including zero-length inputs."""
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest().upper()


def reject_link(path: Path) -> None:
    """Reject symlinks and Windows reparse points before descending."""
    info = path.lstat()
    if (
        stat.S_ISLNK(info.st_mode)
        or getattr(info, "st_file_attributes", 0) & stat.FILE_ATTRIBUTE_REPARSE_POINT
    ):
        raise ValueError(f"Link in layer: {path}")


def discover(source: Path, layers: Sequence[str]) -> list[Entry]:
    """Enumerate ordinary STM files and reject ambiguous names within a layer."""
    source = source.resolve(strict=True)
    entries = []
    for layer in layers:
        parts = Path(layer).parts
        if (
            len(parts) < 2
            or Path(layer).anchor
            or ".." in parts
            or parts[-1].lower() != "natives"
        ):
            raise ValueError(
                f"Expected a relative natives folder inside Source: {layer}"
            )
        root = source
        for part in parts:
            root = root / part
            reject_link(root)
        local: set[str] = set()
        pending = [root]
        while pending:
            for item in sorted(pending.pop().iterdir(), key=lambda p: p.name):
                reject_link(item)
                if item.is_dir():
                    pending.append(item)
                    continue
                if not item.is_file():
                    raise ValueError(f"Not a regular file: {item}")
                rel = item.relative_to(root).as_posix()
                if "\\" in rel or ":" in rel:
                    raise ValueError(f"Invalid filename: {item}")
                key = "natives\\" + rel.replace("/", "\\").lower()
                if not key.startswith("natives\\stm\\"):
                    continue
                if key in local:
                    raise ValueError(f"Case collision in {parts[0]}: {key}")
                local.add(key)
                relative = item.relative_to(source).as_posix().replace("/", "\\")
                entries.append(Entry(parts[0], key, item, "Source\\" + relative))
        if not local:
            raise ValueError(f"Empty STM layer: {layer}")
    return entries


def fingerprint(entries: Sequence[Entry]) -> list[Row]:
    """Attach SHA-256 digests without reordering layers."""
    return [Row(e.mod, e.key, digest(e.file), e.relative) for e in entries]


def resolve(rows: Sequence[Row]) -> tuple[list[Row], list[Overlap]]:
    """Record successive overrides and return the final row for each key."""
    winners: dict[str, Row] = {}
    collisions = []
    for row in rows:
        old = winners.get(row.key)
        if old:
            status = "Identical" if old.digest == row.digest else "Review override"
            collisions.append(
                (old.mod, row.mod, status, row.key, old.digest, row.digest)
            )
        winners[row.key] = row
    return [winners[key] for key in sorted(winners)], collisions


def inventory(source: Path, layers: Sequence[str]) -> tuple[list[Row], list[Overlap]]:
    """Scan each layer once and return a candidate and overlap report."""
    return resolve(fingerprint(discover(source, layers)))


def main() -> None:
    """Write two CSV reports into a new directory."""
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    cli.add_argument("out", type=Path, help="new report directory")
    cli.add_argument("layers", nargs="+", help="paths to natives relative to Source")
    args = cli.parse_args()
    try:
        rows, overrides = inventory(args.source, args.layers)
        args.out.mkdir()
        for name, headings, data in [
            ("candidate", "Mod Path Hash File", rows),
            ("overlaps", "First Second Result Path Hash1 Hash2", overrides),
        ]:
            with (args.out / (name + ".csv")).open(
                "x", encoding="utf-8-sig", newline=""
            ) as f:
                writer = csv.writer(f, quoting=csv.QUOTE_ALL)
                writer.writerow(headings.split())
                writer.writerows(data)
    except (ValueError, OSError) as exc:
        cli.error(str(exc))
    print(
        f"{len(rows)} paths, {len(overrides)} overlaps. Review before changing profiles."
    )


if __name__ == "__main__":
    main()
