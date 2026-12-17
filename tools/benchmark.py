"""Time three scanner stages on deterministic, synthetic layers."""

import argparse
import platform
import tempfile
from pathlib import Path
from statistics import median
from time import perf_counter_ns

from .scan import discover, fingerprint, resolve


def measure(root: Path, count: int, repeats: int) -> tuple[float, float, float, int]:
    """Generate two layers with 20% collisions and time warm filesystem runs."""
    layers = ["base/natives", "overlay/natives"]
    for layer in layers:
        (root / layer / "stm").mkdir(parents=True)
    for i in range(count):
        layer, index = divmod(i, count // 2)
        if layer and index >= count // 5:
            index = i
        payload = index + int(layer == 1 and index % 2 == 1)
        (root / layers[layer] / "stm" / f"{index:05}.dat").write_bytes(
            payload.to_bytes(4, "little") * 64
        )
    times = []
    for _ in range(repeats):
        start = perf_counter_ns()
        files = discover(root, layers)
        scanned = perf_counter_ns()
        rows = fingerprint(files)
        hashed = perf_counter_ns()
        winners, collisions = resolve(rows)
        done = perf_counter_ns()
        if len(collisions) != count // 5 or len(winners) != count - len(collisions):
            raise RuntimeError("unexpected overlap count")
        times.append((scanned - start, hashed - scanned, done - hashed))
    scan, hashes, lookup = [median(s) / 1e6 for s in zip(*times)]
    return scan, hashes, lookup, len(collisions)


def main() -> None:
    """Report independent stage medians in milliseconds."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repeats", type=int, default=5)
    args = parser.parse_args()
    if args.repeats < 3:
        parser.error("use at least three repeats")
    print(
        platform.system(),
        platform.release(),
        platform.machine(),
        platform.python_version(),
        args.repeats,
    )
    print("files,scan_ms,hash_ms,resolve_ms,overlaps")
    for count in (100, 1000, 10000):
        with tempfile.TemporaryDirectory() as folder:
            a, b, c, n = measure(Path(folder), count, args.repeats)
            print(f"{count},{a:.3f},{b:.3f},{c:.3f},{n}", flush=True)


if __name__ == "__main__":
    main()
