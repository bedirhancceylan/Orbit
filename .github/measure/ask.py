#!/usr/bin/env python3
"""How does a card of the desktop open a question or a panel for files, so that it has the keys, and how do they go back?
And when does a field that a press has opened take the letters? A small panel stands for a card, TextEdit is the app in
front, clicks and keys are real. No build of Orbit is needed. For a disposable GitHub Mac.

ask.py             tries every way, writes ways.md and pictures to $ORBIT_MEASURE
"""
import importlib.util
import json
import os
import select
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("keys", os.path.join(HERE, "keys.py"))
keys = importlib.util.module_from_spec(spec)
spec.loader.exec_module(keys)
PANEL, ASK, PLUS, AWAY = "/tmp/orbit-ask", (780, 380), (780, 440), (1100, 700)
KEYS = {"alert": ("Return", keys.RETURN), "files": ("Esc", keys.ESCAPE), "save": ("Esc", keys.ESCAPE)}


class App:
    def __init__(self):
        self.process = subprocess.Popen([PANEL], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1)
        time.sleep(1.5)

    def ask(self, *command):
        self.process.stdin.write(" ".join(map(str, command)) + "\n")
        self.process.stdin.flush()
        if not select.select([self.process.stdout], [], [], 10)[0]:
            raise OSError(f"no answer to {command[0]}")
        return json.loads(self.process.stdout.readline())


def until(test, seconds):
    end = time.time() + seconds
    while time.time() < end:
        if test():
            return True
        time.sleep(0.1)
    return False


def table(title, head, rows):
    lines = [f"### {title}", "", "| " + " | ".join(head) + " |", "|" + "---|" * len(head)]
    text = "\n".join(lines + ["| " + " | ".join(str(part).replace("\n", "⏎") for part in row) + " |" for row in rows]) + "\n"
    print("\n" + text, flush=True)
    return text + "\n"


def question(app, typist, out, names, kind, opening, closing, catalog=False):
    """One question: who has the keys, does its key close it, and where do letters go afterwards?"""
    app.ask("catalog", int(catalog))
    time.sleep(0.4 if catalog else 0.1)
    typist.front()
    fine = typist.hears()
    before = app.ask("ask", kind, opening, closing)
    keys.tool("click", *ASK, *AWAY)
    came = until(lambda: app.ask("state")["modal"], 5)
    time.sleep(1.2 if kind != "alert" else 0.6)
    during, text = app.ask("state"), typist.text()
    keys.run("screencapture", "-x", os.path.join(out, f"{kind}-{opening}-{closing}{'-catalog' if catalog else ''}.png"))
    name, code = KEYS[kind]
    keys.tool("tap", code)
    left = until(lambda: not app.ask("state")["modal"], 3)
    time.sleep(0.4)
    after, now = app.ask("state"), typist.text()
    got = now[len(text):] if now.startswith(text) else now
    if not left:
        app.ask("end")
        until(lambda: not app.ask("state")["modal"], 3)
        typist.front()
        back = "–"
    else:
        back = "yes" if typist.hears() else "NO"
    print(kind, opening, closing, "before", before, "during", during, "after", after, flush=True)
    row = [kind + (", catalog open" if catalog else ""), names["openings"][opening], names["closings"][closing], "yes" if fine and came else "NO START",
           "yes" if during["modalKey"] else "no", during["front"], " ".join(during["order"]), f"{name} closes it" if left else f"{name} DOES NOT CLOSE IT",
           repr(got) if got else "nothing", back, after["front"], " ".join(after["order"])]
    app.ask("end")
    return row


HEAD = ["what", "opened", "closed", "it opens", "it has the keys", "in front meanwhile", "windows, front first", "its key", "TextEdit got", "letters go to TextEdit afterwards", "in front afterwards", "windows afterwards"]


def field(app, typist, names, way, held):
    """The press on the plus opens a line with a field. Do the next letters land there?"""
    app.ask("field", way, held)
    typist.front()
    before = typist.text()
    keys.tool("click", *PLUS, *AWAY)
    time.sleep(0.5)
    first = app.ask("state")
    keys.tool("type", "abc")
    time.sleep(0.3)
    after, now = app.ask("state"), typist.text()
    got = now[len(before):] if now.startswith(before) else now
    print("field", way, held, "first", first, "after", after, flush=True)
    app.ask("end")
    time.sleep(0.3)
    return [names["fields"][way], "at the release" if held else "at once", "yes" if first["typing"] else "NO", after["text"] or "nothing", got or "nothing", "yes" if first["card"] else "no", first["responder"]]


def main():
    if os.environ.get("GITHUB_ACTIONS") != "true" or not os.environ.get("ORBIT_MEASURE"):
        sys.exit("Only for a disposable GitHub Mac.")
    out = os.environ["ORBIT_MEASURE"]
    os.makedirs(out, exist_ok=True)
    for source, target in (("keys.swift", keys.TOOL), ("ask.swift", PANEL)):
        done = subprocess.run(["xcrun", "swiftc", "-swift-version", "5", "-O", os.path.join(HERE, source), "-o", target], capture_output=True, text=True)
        if done.returncode:
            sys.exit(done.stderr[-4000:])
    print(keys.run("sw_vers").replace("\n", " "), keys.tool("mode"), keys.tool("state"), flush=True)
    time.sleep(2)
    text, typist = "", keys.Typist()
    try:
        keys.navigation(False)
        app = App()
        names = app.ask("names")
        # The fields first. They are quick, and a question that hangs would take them along.
        rows = [field(app, typist, names, way, held) for held in (1, 0) for way in range(len(names["fields"]))]
        head = ["the field gets the focus", "the card hands on the press", "the line opens", "in the field", "TextEdit got", "the card has the keys", "first responder"]
        text += table("A field after a press, keyboard navigation off", head, rows)
        quiet, loud = (0, 1, 2, 6, 7), (3, 4, 5)
        plan = [("alert", opening, closing, False) for opening in quiet for closing in (0, 1)] + [("alert", opening, closing, False) for opening in loud for closing in (0, 1, 2)]
        plan += [("files", opening, closing, False) for opening in quiet for closing in (0, 1)] + [("files", opening, closing, False) for opening in loud for closing in (1, 2)]
        plan += [("save", opening, 3, False) for opening in (1, 3, 5, 6, 7)] + [("alert", opening, 3, True) for opening in (1, 3, 4, 5, 6, 7)]
        plan += [("files", opening, 3, True) for opening in (5, 6)]
        rows = []
        for kind, opening, closing, catalog in plan:
            try:
                rows.append(question(app, typist, out, names, kind, opening, closing, catalog))
            except (ValueError, OSError) as error:
                # The small program is gone or silent, so a new one takes its place.
                rows.append([kind, names["openings"][opening], names["closings"][closing], f"FAILED {error}"] + [""] * 8)
                keys.run("pkill", "-x", "orbit-ask")
                app = App()
        text += table("Questions and panels for files, keyboard navigation off", HEAD, rows)
        app.ask("quit")
        keys.navigation(True)
        app = App()
        app.ask("only", 0)
        rows = [field(app, typist, names, way, 1) for way in range(len(names["fields"]))]
        text += table("A field after a press, keyboard navigation on", head, rows)
        app.ask("quit")
    finally:
        keys.run("pkill", "-x", "TextEdit")
        keys.run("pkill", "-x", "orbit-ask")
        keys.run("defaults", "delete", "-g", "AppleKeyboardUIMode")
        with open(os.path.join(out, "ways.md"), "w", encoding="utf-8") as file:
            file.write(text)
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as file:
                file.write(text)


if __name__ == "__main__":
    main()
