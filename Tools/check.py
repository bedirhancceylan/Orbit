#!/usr/bin/env python3
"""Check a snapshot of Orbit. Keep source, user state and release packages out of scratch."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
INPUTS = ("Package.swift", "Sources", "Tests", "Resources", "Scripts", "Windows", "Docs")
GiB = 1024 ** 3


def space(path, minimum=0):
    free = shutil.disk_usage(path).free
    print(f"Scratch volume: {free / GiB:.1f} GiB free", flush=True)
    if free < minimum:
        raise SystemExit("Not enough free space for an isolated check. Use the hosted build.")


def snapshot(dest):
    paths = subprocess.check_output(
        ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", *INPUTS],
        cwd=ROOT,
    )
    for entry in paths.split(b"\0"):
        if not entry:
            continue
        name = Path(os.fsdecode(entry))
        src = ROOT / name
        if src.is_symlink() or src.resolve() != src or not src.is_relative_to(ROOT):
            raise SystemExit(f"Unsafe input path: {name}")
        if not src.exists():  # Local deletion in the working tree
            continue
        if not src.is_file():
            raise SystemExit(f"Expected a regular file: {name}")
        target = dest / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, target)


def commands(mode, selection):
    if mode == "test":
        test = ["swift", "test", "--build-system", "native", "-j", "3"]
        return [test + (["--filter", selection] if selection else [])]
    if mode == "qa":
        return [["bash", "Scripts/qa.sh", selection or "smoke"]]
    if mode == "bench":
        return [["bash", "Scripts/bench.sh"]]
    return [["bash", "Scripts/build.sh", "--stage"], ["bash", "Scripts/verify.sh", "--stage"]]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["test", "qa", "bench", "build", "space"])
    parser.add_argument("selection", nargs="?", help="XCTest filter or QA suite")
    args = parser.parse_args()
    if args.selection and args.mode not in ("qa", "test"):
        parser.error("Only qa and test accept a selection")
    if sys.platform != "darwin":
        parser.error("Use a Mac for these checks")
    # Use the system-provided user temp root even if TMPDIR points inside a synced folder.
    base = Path(subprocess.check_output(
        ["/usr/bin/getconf", "DARWIN_USER_TEMP_DIR"], text=True
    ).strip()).resolve(strict=True)
    if args.mode == "space":
        space(base)
        return
    space(base, 8 * GiB)
    area = Path(tempfile.mkdtemp(prefix="OrbitCheck.", dir=base))
    identity = area.stat().st_ino
    try:
        home, tmp, src = (area / name for name in ("home", "tmp", "source"))
        for path in (home, tmp, src):
            path.mkdir(mode=0o700)
        snapshot(src)
        env = dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home),
                   TMPDIR=str(tmp), ORBIT_TEST_ROOT=str(tmp),
                   CLANG_MODULE_CACHE_PATH=str(tmp / "modules"))
        for cmd in commands(args.mode, args.selection):
            result = subprocess.run(cmd, cwd=src, env=env)
            if result.returncode:
                return result.returncode
    finally:
        # A failed DMG detach must never let cleanup descend into a mounted volume.
        mounted = subprocess.check_output(["/sbin/mount"], text=True)
        if (area.parent != base or area.is_symlink() or area.stat().st_ino != identity
                or str(area) in mounted):
            raise SystemExit(f"Check retained for inspection: {area}")
        shutil.rmtree(area)
        space(base)


if __name__ == "__main__":
    sys.exit(main())
