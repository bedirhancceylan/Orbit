#!/usr/bin/env python3
"""Who gets the keys when a card of the desktop is clicked, and what gives them back? A small panel stands for a card,
TextEdit is the app in front, and the clicks and keys are real. No build of Orbit is needed. For a disposable GitHub Mac.

give.py            tries every way, writes ways.md and the film to $ORBIT_MEASURE
"""
import importlib.util
import json
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("keys", os.path.join(HERE, "keys.py"))
keys = importlib.util.module_from_spec(spec)
spec.loader.exec_module(keys)
CARD, MARKER, PANEL = (700, 340, 320, 320), (1200, 120, 80, 80), "/tmp/orbit-panel"
PLACES = {"a quiet place": (760, 620), "the button": (780, 460), "the field": (780, 515), "the bar": (780, 570)}


class App:
    def __init__(self):
        self.process = subprocess.Popen([PANEL, "serve"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
        time.sleep(1.5)

    def ask(self, *command):
        self.process.stdin.write(" ".join(map(str, command)) + "\n")
        self.process.stdin.flush()
        return json.loads(self.process.stdout.readline())


def press(code):
    keys.tool("tap", code)


def click(place):
    keys.tool("click", *PLACES[place], 1100, 700)
    time.sleep(0.25)


def table(title, head, rows):
    lines = [f"### {title}", "", "| " + " | ".join(head) + " |", "|" + "---|" * len(head)]
    text = "\n".join(lines + ["| " + " | ".join(str(part) for part in row) + " |" for row in rows]) + "\n"
    print("\n" + text, flush=True)
    return text + "\n"


def back(app, typist, out):
    """Every way after a click on a quiet place, filmed in one piece. The marker is white while one of them works."""
    names, rows, movie = app.ask("names"), [], os.path.join(out, "ways.mov")
    length = 6 + len(names) * 4
    camera = subprocess.Popen(["screencapture", "-x", "-V", str(length), movie])
    time.sleep(2.5)
    for number, name in enumerate(names):
        typist.front()
        fine = typist.hears()
        click("a quiet place")
        taken = not typist.hears()
        before = app.ask("state")
        app.ask("mark", 1)
        start = time.time()
        app.ask("way", number)
        race = keys.tool("race", typist.process, 0.9)
        ms = round((race["at"] - start) * 1000) if race.get("at") else None
        time.sleep(max(0, 0.45 - (time.time() - start)))
        app.ask("mark", 0)
        time.sleep(0.1)
        after = app.ask("state")
        rows.append([number, name, "yes" if fine and taken else f"no start ({'keys in the card' if taken else 'keys stay in TextEdit'})", f"yes, {ms} ms" if ms else "no",
                     "yes" if after["key"] else "no", "yes" if after["visible"] else "NO", keys.tool("state").get("front", "")])
        print(number, name, "before", before, "after", after, flush=True)
    camera.wait(timeout=length + 30)
    found = subprocess.run([PANEL, "film", movie, ",".join(map(str, CARD)), ",".join(map(str, MARKER))], capture_output=True, text=True).stdout.strip()
    seen = json.loads(found) if found else []
    for place, row in enumerate(rows):
        row.append(f"{seen[place]['without']} of {seen[place]['pictures']} pictures, worst {seen[place]['worst']} %" if place < len(seen) else "not filmed")
    if len(seen) != len(rows):
        print("the film shows", len(seen), "of", len(rows), "ways")
    return table("What gives the keys back after a click on a quiet place",
                 ["", "way", "the click took the keys", "TextEdit hears again", "panel says it has them", "panel is there", "app in front", "card missing in the film"], rows)


def clicks(app, typist, navigation):
    """What a click takes with three kinds of panels, and whether the control still works."""
    rows = []
    for only, asks, kind in ((0, 0, "as today"), (1, 0, "becomesKeyOnlyIfNeeded"), (1, 1, "the same, and the card asks for the bar")):
        app.ask("config", only, asks)
        for place in PLACES:
            typist.front()
            old, before = app.ask("state"), typist.text()
            click(place)
            after = app.ask("state")
            keys.tool("type", "k")
            time.sleep(0.15)
            press(124)
            time.sleep(0.25)
            new, leaked = app.ask("state"), typist.text() != before
            effect = [word for word, there in (("pressed", new["presses"] > old["presses"]), ("typed", new["text"] != old["text"]), ("moved by an arrow", new["arrows"] > old["arrows"])) if there]
            rows.append([kind, place, "TextEdit" if leaked else "card", ", ".join(effect) or "–", "yes" if after["key"] else "no", after["responder"]])
    app.ask("config", 0, 0)
    return table(f"Who gets a letter and an arrow after a click, keyboard navigation {'on' if navigation else 'off'}",
                 ["panel", "click on", "the letter goes to", "in the card", "panel has the keys", "first responder"], rows)


def escape(app, typist):
    """Where Esc ends while a button of the card is marked, and whether macOS calls the app active meanwhile."""
    typist.front()
    click("a quiet place")
    press(48)
    time.sleep(0.3)
    before = app.ask("state")
    press(53)
    time.sleep(0.3)
    after = app.ask("state")
    seen = ", ".join(f"{name} {after['seen'][name] - before['seen'][name]}" for name in sorted(after["seen"]))
    return table("Esc with a marked button, keyboard navigation on", ["first responder", "app is active", "Esc arrived at"], [[before["responder"], "yes" if before["active"] else "no", seen]])


def main():
    if os.environ.get("GITHUB_ACTIONS") != "true" or not os.environ.get("ORBIT_MEASURE"):
        sys.exit("Only for a disposable GitHub Mac.")
    out = os.environ["ORBIT_MEASURE"]
    os.makedirs(out, exist_ok=True)
    for source, target in (("keys.swift", keys.TOOL), ("panel.swift", PANEL)):
        done = subprocess.run(["xcrun", "swiftc", "-swift-version", "5", "-O", os.path.join(HERE, source), "-o", target], capture_output=True, text=True)
        if done.returncode:
            sys.exit(done.stderr[-4000:])
    print(keys.run("sw_vers").replace("\n", " "), keys.tool("mode"), keys.tool("state"), flush=True)
    time.sleep(2)
    text, typist = "", keys.Typist()
    try:
        keys.navigation(False)
        app = App()
        text += back(app, typist, out)
        text += clicks(app, typist, False)
        keys.run("screencapture", "-x", os.path.join(out, "desk.png"))
        app.ask("quit")
        # A program reads the setting when it starts.
        keys.navigation(True)
        app = App()
        text += clicks(app, typist, True)
        text += escape(app, typist)
        app.ask("quit")
    finally:
        keys.run("pkill", "-x", "TextEdit")
        keys.run("pkill", "-x", "orbit-panel")
        keys.run("defaults", "delete", "-g", "AppleKeyboardUIMode")
        with open(os.path.join(out, "ways.md"), "w", encoding="utf-8") as file:
            file.write(text)
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as file:
                file.write(text)


if __name__ == "__main__":
    main()
