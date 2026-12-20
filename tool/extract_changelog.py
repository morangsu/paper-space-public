#!/usr/bin/env python3
"""从 CHANGELOG.md 提取指定版本的更新说明，供 GitHub Release 使用。"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def extract_notes(changelog: str, version: str) -> str:
    version = version.lstrip("v")
    # 正式小节标题一般是 `## X.Y.Z — 日期`；也兼容历史 pending 标题
    # `## X.Y.Z+N（pending，待发布）`，但禁止前缀误匹配 `X.Y.10`。
    pattern = re.compile(
        rf"^##\s+{re.escape(version)}(?=[+\s]|$).*?(?=^##\s|\Z)",
        re.MULTILINE | re.DOTALL,
    )
    match = pattern.search(changelog)
    if not match:
        raise SystemExit(f"CHANGELOG.md 中找不到版本 {version} 的小节")
    section = match.group(0)
    lines = section.splitlines()
    if not lines or not lines[0].startswith("## "):
        raise SystemExit(f"版本 {version} 的小节格式异常")
    body = "\n".join(lines[1:]).strip()
    if not body:
        raise SystemExit(f"版本 {version} 的小节为空")
    return body + "\n"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version", help="版本号（3.24.1 或 v3.24.1）")
    parser.add_argument("--changelog", type=Path, default=ROOT / "CHANGELOG.md")
    parser.add_argument("--out", type=Path, help="写入文件；缺省打印到 stdout")
    args = parser.parse_args(argv)
    notes = extract_notes(args.changelog.read_text(encoding="utf-8"), args.version)
    if args.out:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(notes, encoding="utf-8", newline="\n")
        print(f"已写入 {args.out}（{len(notes.encode('utf-8'))} 字节）")
    else:
        sys.stdout.write(notes)
    return 0


if __name__ == "__main__":
    sys.exit(main())
