#!/usr/bin/env python3
"""CI 覆盖率门禁：统计 lib/ 下 Dart 源码行覆盖率（默认排除生成文件）。

用法:
    python3 tool/check_coverage.py coverage/lcov.info --min 65
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

GENERATED_SUFFIXES = (".g.dart", ".freezed.dart", ".mocks.dart")


def parse_lcov(path: Path) -> dict[str, list[int]]:
    stats: dict[str, list[int]] = {}
    current: str | None = None
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if line.startswith("SF:"):
            name = line[3:].replace("\\", "/")
            if name.startswith("./"):
                name = name[2:]
            current = name
            stats.setdefault(current, [0, 0])
        elif current is None:
            continue
        elif line.startswith("LF:"):
            stats[current][0] += int(line[3:])
        elif line.startswith("LH:"):
            stats[current][1] += int(line[3:])
    return stats


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("lcov", nargs="?", default="coverage/lcov.info")
    parser.add_argument("--min", type=float, default=65.0)
    parser.add_argument("--include-generated", action="store_true")
    args = parser.parse_args()
    path = Path(args.lcov)
    if not path.is_file():
        print(f"coverage: {path} not found", file=sys.stderr)
        return 2
    stats = parse_lcov(path)
    selected: list[tuple[str, int, int]] = []
    for name, (lf, lh) in stats.items():
        if not name.startswith("lib/"):
            continue
        if not args.include_generated and name.endswith(GENERATED_SUFFIXES):
            continue
        selected.append((name, lf, lh))
    total = sum(lf for _, lf, _ in selected)
    hit = sum(lh for _, _, lh in selected)
    if total == 0:
        print("coverage: no executable lines found for lib/", file=sys.stderr)
        return 2
    pct = hit / total * 100
    print(f"coverage: lib/** (excluding generated) {hit}/{total} = {pct:.1f}%")
    if pct < args.min:
        print(f"coverage gate FAILED: {pct:.1f}% < {args.min:.1f}%", file=sys.stderr)
        low = sorted(
            (lh / lf * 100 if lf else 100.0, name, lf, lh)
            for name, lf, lh in selected
            if lf >= 50
        )[:10]
        for cov, name, lf, lh in low:
            print(f"  {cov:5.1f}% {lh:5d}/{lf:<5d} {name}", file=sys.stderr)
        return 1
    print(f"coverage gate OK: {pct:.1f}% >= {args.min:.1f}%")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
