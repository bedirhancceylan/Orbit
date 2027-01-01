#!/usr/bin/env python3
"""Measures an installed Orbit on a disposable GitHub Mac: processor time, memory,
threads and open files with 1 to 34 visible cards, hidden, with the catalog and
over a longer time. The desk is invented, nothing is connected to an account.
soak.py TAG MINUTES"""
import json
import os
import re
import shutil
import subprocess
import sys
import time

if os.environ.get("GITHUB_ACTIONS") != "true" or not os.environ.get("ORBIT_MEASURE"):
    sys.exit("Only for a disposable GitHub Mac.")
tag, out = sys.argv[1], os.environ["ORBIT_MEASURE"]
os.makedirs(out, exist_ok=True)
APP, EPOCH = "/Applications/Orbit.app", 978307200
DATA = os.path.expanduser("~/Library/Application Support/KiyiDesktop")
INK, NOVA = {"orbitInk": "1"}, {"orbitInk": "1", "orbitMode": "focus", "orbitGap": "1"}
# (kind, panel, options). The first ones are the cards that change all the time.
CARDS = [("timer", 5, NOVA), ("aiLimits", 28, INK), ("day", 6, {}), ("network", 15, INK), ("activity", 19, {}), ("battery", 14, INK), ("timer", 5, {}), ("system", 7, {}),
         ("clock", 3, {}), ("music", 12, INK), ("reminders", 25, INK), ("activity", 9, INK), ("clock", 27, INK), ("countdown", 2, {}), ("temperature", None, {}), ("disks", 18, {}),
         ("calendar", 20, {}), ("word", None, {}), ("flip", None, {}), ("moon", None, {}), ("simpleClock", None, {}), ("world", None, {}), ("year", None, {}), ("breathe", None, {}),
         ("water", None, {}), ("note", None, {}), ("calculator", None, {}), ("stopwatch", None, {}), ("audio", None, {}), ("servers", None, {}), ("hourglass", None, {}), ("mac", None, {}),
         ("landscape", None, {}), ("stars", None, {})]


def run(*words, check=False):
    return subprocess.run(words, capture_output=True, text=True, check=check).stdout


def seed(count, hidden=False, only=None):
    now, items = time.time() - EPOCH, []
    for n, (kind, panel, options) in enumerate(CARDS[:count]):
        if only is not None and n != only:
            continue
        timer = {"minutes": 25, "activeMinutes": 25, "tone": "Sessiz", "length": "Bir kez", "phase": {"ready": {}}}
        if n == 6:  # One plain counter runs through every measurement.
            timer.update(minutes=90, activeMinutes=90, runID="0A3F3C11-5B0E-4C55-9A43-0D6B4C1C0001", phase={"running": {"until": now + 5000}})
        row = {"id": f"0A3F3C11-5B0E-4C55-9A43-0D6B4C1C1{n:03d}", "kind": kind, "origin": [16 + n % 8 * 226, 60 + n // 8 * 226], "compact": False, "locked": False, "floating": False,
               "finish": "Gece", "accent": "Gökyüzü", "label": "", "options": options, "scale": 0.68, "timer": timer}
        if panel:
            row["panel"] = panel
        items.append(row)
    os.makedirs(DATA, mode=0o700, exist_ok=True)
    for name in os.listdir(DATA):
        path = os.path.join(DATA, name)
        if os.path.isfile(path):
            os.remove(path)
    with open(os.path.join(DATA, "layout.json"), "w", encoding="utf-8") as file:
        json.dump({"version": 1, "items": items, "preferences": {"style": "Gece", "scale": 0.68, "hidden": hidden}}, file)


def pid(name):
    found = run("pgrep", "-x", name).split()
    return found[0] if found else None


def seconds(process):
    text = run("ps", "-o", "time=", "-p", process).strip()
    total = 0.0
    for part in text.split(":"):
        total = total * 60 + float(part or 0)
    return total


def memory(process):
    match = re.search(r"phys_footprint:\s+([\d.]+)\s*(KB|MB|GB)", run("footprint", "-p", process))
    return float(match[1]) * {"KB": 1 / 1024, "MB": 1, "GB": 1024}[match[2]] if match else float("nan")


def state(process):
    threads = max(0, len(run("ps", "-M", "-p", process).splitlines()) - 1)
    return threads, len(run("lsof", "-p", process).splitlines())


results = []


def watch(name, length, work=None):
    orbit, server = pid("Orbit"), pid("WindowServer")
    before, drawn, start = seconds(orbit), seconds(server), time.time()
    while time.time() - start < length:
        if work:
            work()
        else:
            time.sleep(1)
    span = time.time() - start
    row = [name, round((seconds(orbit) - before) / span * 100, 2), round((seconds(server) - drawn) / span * 100, 2), round(memory(orbit), 1), *state(orbit)]
    results.append(row)
    print("\t".join(map(str, row)) + "\t" + seen, flush=True)
    run("screencapture", "-x", os.path.join(out, re.sub(r"\W+", "-", name) + ".png"))


def look():
    """The catalog must not stand in front of the cards. Covered cards rest and would cost nothing."""
    global seen
    seen = run("/tmp/desk", "windows", pid("Orbit") or "0").strip()
    if not seen.endswith("large"):
        run("osascript", "-e", 'tell application "System Events" to tell process "Orbit" to click button 1 of window 1')
        time.sleep(2)
        seen = run("/tmp/desk", "windows", pid("Orbit") or "0").strip()
    if not seen.endswith("large") or seen.startswith("cards 0 inside"):
        run("screencapture", "-x", os.path.join(out, "covered.png"))
        sys.exit("The cards do not stand free: " + seen)


def restart(count, hidden=False, warm=22, only=None):
    run("pkill", "-x", "Orbit")
    time.sleep(2)
    seed(count, hidden, only)
    shutil.rmtree(APP, ignore_errors=True)
    run("ditto", BUILDS[build], APP, check=True)
    run("/tmp/desk", "start", APP)
    time.sleep(warm)
    look()
    if not pid("Orbit"):
        sys.exit("Orbit did not start")


def parts(process):
    """Megabytes of the small blocks, where a growing cache shows first."""
    text, found = run("footprint", "-p", process), {}
    for size, unit, name in re.findall(r"^\s*([\d.]+)\s*(KB|MB|GB)\s.*?(MALLOC_SMALL|MALLOC_TINY|IOSurface|CoreAnimation|IOAccelerator)\b", text, re.M):
        found[name] = found.get(name, 0) + float(size) * {"KB": 1 / 1024, "MB": 1, "GB": 1024}[unit]
    return " ".join(f"{k}={v:.1f}" for k, v in sorted(found.items()))


MOTION = 'import AppKit; print("reduce motion:", NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)'
print(run("swift", "-e", MOTION).strip())
# A hosted Mac starts with Reduce Motion, which hides what moving numbers cost.
home = os.path.expanduser("~/Library/Preferences/com.apple.universalaccess")
run("sudo", "defaults", "write", home, "reduceMotion", "-bool", "false")
run("sudo", "chown", os.environ.get("USER", "runner"), home + ".plist")
run("killall", "cfprefsd")
time.sleep(2)
print(run("swift", "-e", MOTION).strip(), flush=True)

run("swiftc", "-swift-version", "5", "-O", os.path.join(os.path.dirname(os.path.abspath(__file__)), "desk.swift"), "-o", "/tmp/desk", check=True)
print(run("/tmp/desk", "mode").strip(), flush=True)
time.sleep(3)
# The release and this branch take turns on one Mac, so a slower machine or a busy minute meets both.
run("curl", "-fsSL", "-o", "/tmp/orbit.zip", "https://github.com/bedirhancceylan/Orbit/releases/download/orbit-mac-133/Orbit-macOS.zip", check=True)
run("ditto", "-x", "-k", "/tmp/orbit.zip", "/tmp/release", check=True)
BUILDS, build = {"old": "/tmp/release/Orbit.app", "new": tag}, "old"
run("defaults", "write", "local.kiyi.desktop", "Orbit.Active.Declined", "-bool", "true")
# The release must not find a newer one in the middle of the measurement.
subprocess.run(["sudo", "tee", "-a", "/etc/hosts"], input="127.0.0.1 github.com api.github.com release-assets.githubusercontent.com\n", capture_output=True, text=True)
print(run("sw_vers").replace("\n", " "), run("sysctl", "-n", "machdep.cpu.brand_string").strip(), run("sysctl", "-n", "hw.ncpu").strip(), "cores")
if tag == "try":  # One minute before the long build: do the cards stand free?
    shutil.rmtree(APP, ignore_errors=True)
    restart(10)
    watch("try 10 cards", 10)
    run("pkill", "-x", "Orbit")
    run("sudo", "sed", "-i", "", "/127.0.0.1 github.com/d", "/etc/hosts")
    sys.exit(0)
print("state\tOrbit CPU %\tWindowServer CPU %\tmemory MB\tthreads\topen files", flush=True)
try:
    for build in BUILDS:
        restart(1)  # The first start of a build is slower than any later one.
    run("pkill", "-x", "Orbit")
    time.sleep(6)
    server = pid("WindowServer")
    drawn, start = seconds(server), time.time()
    time.sleep(20)
    print(f"no Orbit\t0\t{(seconds(server) - drawn) / (time.time() - start) * 100:.2f}", flush=True)
    for turn in (1, 2):
        for count in (5, 10, 20, 32):
            for build in (("old", "new") if turn == 1 else ("new", "old")):
                restart(count, warm=18)
                run("osascript", "-e", 'tell application "Finder" to activate')
                watch(f"desk {count} {build} {turn}", 30)
    for n in (6, 3, 8, 4, 13, 7, 0, 2, 11, 12, 9):
        for build in BUILDS:
            restart(len(CARDS), warm=11, only=n)
            run("osascript", "-e", 'tell application "Finder" to activate')
            watch(f"card {n} {CARDS[n][0]} {CARDS[n][1] or '-'} {'ink' if CARDS[n][2] else ''} {build}", 18)
finally:
    run("sudo", "sed", "-i", "", "/127.0.0.1 github.com/d", "/etc/hosts")
