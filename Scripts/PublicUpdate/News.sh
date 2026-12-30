#!/bin/bash
# Prints the lines of ReleaseNews.swift for the release page, one list per
# language. Orbit reads the same lists before it installs an update.
set -euo pipefail
python3 -IB - "$(cd "$(dirname "$0")/../.." && pwd)/Sources/Desk/Desktop/ReleaseNews.swift" <<'PYTHON'
from pathlib import Path
import sys

block = Path(sys.argv[1]).read_text(encoding="utf-8").split('static let text = """\n', 1)[1].split('\n    """', 1)[0]
rows = [[part.strip() for part in line.split("|")] for line in block.splitlines()]
assert rows and all(len(row) == 2 and all(1 <= len(part) <= 160 for part in row) for row in rows)
windows = Path(sys.argv[1]).parents[3] / "Windows/src/orbit/ReleaseNews.java"
if windows.exists():
    other = windows.read_text(encoding="utf-8").split('TEXT="""\n', 1)[1].split('\n        """', 1)[0]
    assert [line.strip() for line in other.splitlines()] == [line.strip() for line in block.splitlines()], "Windows lists other changes"
for title, column in (("Yenilikler", 0), ("What’s new", 1)):
    print(f"### {title}")
    for row in rows[:40]:
        print(f"- {row[column]}")
    print()
PYTHON
