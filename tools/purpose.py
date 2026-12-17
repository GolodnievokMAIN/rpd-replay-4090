"""Round-trip the RT PurposeList subset of USR/RSZ. No game assets required to import."""

import argparse
import hashlib
import struct
from collections.abc import Iterator
from pathlib import Path
from typing import Any

# Each type has its own heterogeneous positional record defined by TYPES.
Fields = list[Any]
Graph = list[tuple[int, Fields]]

# RE_RSZ rszre2rt.json. Uppercase fields are arrays. Each digit names a
# referenced type by index in TYPES. Strings retain the UTF-16 terminator.
TYPES = [
    (0, 0, ""),
    (0xC61C69F1, 0x1E8AAC96, "ssssSSSb"),  # activity
    (0x6BE23110, 0xCA762980, "gG1"),  # progress
    (0x1B243323, 0xC69ACB56, "gG*2*511i"),  # objective
    (0xF60659D0, 0x3ED8203B, "sgssssb"),  # replacement
    (0x2F9877CE, 0x27DBE662, "gg1"),  # title
    (0xC225AA1A, 0xB2E749EA, "11"),  # ending
    (0x2349551E, 0x99F18E61, "*3*46"),  # root
]
HEADER = struct.pack("<4s12xQQQ8x", b"USR", 48, 48, 48)
RSZ = struct.Struct("<4sIII8xQQQI")
CLAIRE = "41f60f10a04e044cb454327f5445d0e4849897b84c698ce8ce87f645f6302900"
OPENING = "b72bf9f6af8e54e5e47c92a169efbdad9ecc64f430353618cd5d2273f8a628a7"
EXPECTED = "32c2ee6ae9438022e50366b970bbafc2470398fa8a770638835edd93c237cbb4"


def require(ok: bool, reason: str) -> None:
    """Reject the first structural violation."""
    if not ok:
        raise ValueError(reason)


def layout(kind: int) -> Iterator[tuple[bool, str]]:
    """Yield (is_array, field_code) for a known record."""
    fields = iter(TYPES[kind][2])
    for code in fields:
        yield (
            code.isupper() or code == "*",
            next(fields) if code == "*" else code.lower(),
        )


class Stream:
    """One layout traversal for reading and writing, including per-element alignment."""

    def __init__(self, source: bytes | None = None) -> None:
        self.source = source
        self.out = bytearray()
        self.pos = 0

    def block(self, size: int, data: bytes | None = None) -> bytes:
        if self.source is None:
            require(data is not None and len(data) == size, "wrong field length")
            self.out.extend(data)
        else:
            data = self.source[self.pos : self.pos + size]
            require(len(data) == size, "truncated data")
        self.pos += size
        return data

    def align(self, n: int) -> None:
        pad = bytes(-self.pos % n)
        require(self.block(len(pad), pad) == pad, "nonzero padding")

    def number(self, value: int | None = None) -> int:
        self.align(4)
        return int.from_bytes(
            self.block(4, None if value is None else value.to_bytes(4, "little")),
            "little",
        )

    def scalar(self, code: str, value: Any) -> bytes | int:
        if code == "g":
            self.align(8)
            return self.block(16, value)
        if code == "b":
            return self.block(1, value)
        if code == "s":
            n = self.number(None if value is None else len(value) // 2)
            raw = self.block(2 * n, value)
            raw.decode("utf-16-le", errors="strict")
            return raw
        return self.number(value)

    def fields(self, kind: int, values: Fields | None = None) -> Fields:
        result = []
        for i, (array, code) in enumerate(layout(kind)):
            value = None if values is None else values[i]
            if array:
                n = self.number(None if value is None else len(value))
                require(n <= 4096, "array limit")
                value = [
                    self.scalar(code, None if value is None else value[j])
                    for j in range(n)
                ]
            else:
                value = self.scalar(code, value)
            result.append(value)
        return result


def decode(data: bytes) -> tuple[Graph, int]:
    """Validate a complete canonical RT purpose list, including a byte round trip."""
    require(data.startswith(HEADER) and len(data) >= 100, "unsupported USR")
    magic, version, roots, n, table, start, end, root = RSZ.unpack_from(data, 48)
    require((magic, version, roots, root) == (b"RSZ\0", 16, 1, n - 1), "RSZ header")
    require(
        2 <= n <= 4096
        and table in (52, 56)
        and start == end
        and table + n * 8 <= start <= len(data) - 48,
        "RSZ bounds",
    )
    types = [(t, crc) for t, crc, _ in TYPES]
    reader = Stream(data[48 + start :])
    nodes = []
    for i in range(n):
        pair = struct.unpack_from("<II", data, 48 + table + i * 8)
        require(pair in types, f"unknown type or CRC at instance {i}")
        kind = types.index(pair)
        require(
            (kind == 0) == (i == 0) and (kind == 7) == (i == root), "invalid root/null"
        )
        values = reader.fields(kind)
        for (array, code), value in zip(layout(kind), values):
            if code.isdigit():
                for ref in value if array else [value]:
                    require(
                        ref < i and (not ref or nodes[ref][0] == int(code)),
                        "invalid reference",
                    )
        nodes.append((kind, values))
    require(0 not in nodes[-1][1][0], "null objective reference")
    require(reader.pos == len(reader.source), "trailing bytes")
    require(encode(nodes, table) == data, "noncanonical input")
    return nodes, table


def encode(nodes: Graph, table: int) -> bytes:
    """Serialize a typed graph in its original table layout."""
    require(table in (52, 56), "unsupported table offset")
    n = len(nodes)
    start = (table + 8 * n + 15) & ~15
    header = HEADER + RSZ.pack(b"RSZ", 16, 1, n, table, start, start, n - 1)
    info = b"".join(struct.pack("<II", *TYPES[k][:2]) for k, _ in nodes)
    stream = Stream()
    for kind, fields in nodes:
        stream.fields(kind, fields)
    return (header.ljust(48 + table, b"\0") + info).ljust(
        48 + start, b"\0"
    ) + stream.out


def prune(nodes: Graph, remove: set[int]) -> Graph:
    """Keep reachable nodes in original order and renumber typed references."""
    root = nodes[-1][1]
    require(all(1 <= i <= len(root[0]) for i in remove), "objective out of range")
    goals = [x for i, x in enumerate(root[0], 1) if i not in remove]
    live = {0, len(nodes) - 1}
    result = []
    for i in reversed(range(len(nodes))):
        if i not in live:
            continue
        kind, fields = nodes[i]
        if kind == 7:
            fields = [goals, *fields[1:]]
        for (array, code), value in zip(layout(kind), fields):
            if code.isdigit():
                live.update(value if array else [value])
        result.append((kind, list(fields)))
    remap = {old: new for new, old in enumerate(sorted(live))}
    result.reverse()
    for kind, fields in result:
        for j, (array, code) in enumerate(layout(kind)):
            if code.isdigit():
                fields[j] = [remap[r] for r in fields[j]] if array else remap[fields[j]]
    return result


def merge(claire: bytes, opening: bytes) -> bytes:
    """Reproduce the pinned experiment only when both reductions agree."""
    for data, digest in ((claire, CLAIRE), (opening, OPENING)):
        require(
            hashlib.sha256(data).hexdigest() == digest,
            "unsupported input version or order",
        )
    a, _ = decode(claire)
    b, _ = decode(opening)
    # Opening has already dropped original #4. Later indices shift by one.
    left, right = prune(a, {4}), prune(b, {18, 22, 23})
    require(left == right and len(left[-1][1][0]) == 26, "different retained graphs")
    result = encode(left, 52)
    require(decode(result)[0] == left, "output round-trip")
    require(hashlib.sha256(result).hexdigest() == EXPECTED, "unexpected output digest")
    return result


def sample() -> Graph:
    """Build two invented objectives sharing one activity."""
    activity = [b"\0\0"] * 4 + [[], [], [], b"\0"]
    nodes: Graph = [(0, []), (1, activity)]
    for seed in (1, 2):
        nodes.append((3, [bytes([seed]) * 16, [], [], [], 1, 0, seed]))
    return nodes + [(7, [[2, 3], [], 0])]


def main() -> None:
    """Validate two local inputs or inspect the built-in example."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("inputs", type=Path, nargs="*", metavar="FILE")
    parser.add_argument("--sample", action="store_true")
    parser.add_argument(
        "--output", type=Path, help="optional NEW file outside the game"
    )
    args = parser.parse_args()
    try:
        if args.sample and not args.inputs:
            graph, table = decode(encode(sample(), 52))
            blob = encode(prune(graph, {1}), table)
            print("Synthetic RSZ: removed 1 of 2 objectives, shared activity retained")
        elif len(args.inputs) == 2 and not args.sample:
            blob = merge(*(p.read_bytes() for p in args.inputs))
        else:
            parser.error("use --sample or supply Claire B followed by Opening")
        nodes, _ = decode(blob)
        print(
            f"{len(nodes[-1][1][0])} objective(s), {len(blob)} bytes, SHA-256 {hashlib.sha256(blob).hexdigest()}"
        )
        if args.output:
            with args.output.open("xb") as target:
                target.write(blob)
    except (OSError, ValueError) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
