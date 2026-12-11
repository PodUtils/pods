#!/usr/bin/env python3
# SPDX-License-Identifier: 0BSD
"""Check the source line limit without reading build output."""
from pathlib import Path
import os
import sys

ROOT = Path(__file__).resolve().parent.parent
SKIP = {ROOT / name for name in (".git", ".work", ".claude/worktrees", "target", "dist")}
SOURCE = {".rs", ".sh", ".py", ".c", ".h", ".zig", ".ps1", ".yml", ".yaml"}


def main():
    faults = []
    for directory, names, files in os.walk(ROOT):
        parent = Path(directory)
        names[:] = [name for name in names if parent / name not in SKIP]
        for name in files:
            path = parent / name
            if path.suffix not in SOURCE:
                continue
            lines = len(path.read_bytes().splitlines())
            if lines > 500:
                faults.append(f"{path.relative_to(ROOT).as_posix()}: {lines} lines; limit: 500")
    for fault in faults:
        print(fault, file=sys.stderr)
    return int(bool(faults))


if __name__ == "__main__":
    sys.exit(main())
