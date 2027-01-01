#!/usr/bin/env python3
"""Tries the cards of Orbit with real key events on a disposable GitHub Mac and reads after every step
which control has the keyboard. The desk is invented, nothing is connected to an account.

keys.py prove TAG       one minute with a published release: do clicks and keys arrive at all, and which click brings the
                        keys to a card? The ways are only written down, they do not stop the run.
keys.py try APP [NAME]  the same ways as a check, then every card, or only the ones whose name begins with NAME

Two things are told apart: who gets the keys (a letter lands in TextEdit or it does not) and which control is marked.
With keyboard navigation every click on a card brings them. Without it they stay in TextEdit, unless the click is on a
text, a chart or the calculator. A move and Esc give them back in both cases. What a card has opened gives them back
when it closes ("closing", only without keyboard navigation: try APP closing runs these rows alone).

Writes results.md, results.tsv, steps.log and a picture after every check to $ORBIT_MEASURE.
Ends with an error if something differs, but only after the last card."""
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import time
import zlib

APP, EPOCH = "/Applications/Orbit.app", 978307200
DATA = os.path.expanduser("~/Library/Application Support/KiyiDesktop")
TOOL, FILES, MARK = "/tmp/orbit-keys", "/Users/Shared/orbit-keys", "# orbit-keys"
TAB, SPACE, RETURN, ESCAPE, DELETE, LEFT, RIGHT = 48, 49, 36, 53, 51, 123, 124
ID = "0A3F3C11-5B0E-4C55-9A43-0D6B4C1C"


# The table: what was expected and what was found.

class Table:
    def __init__(self):
        self.rows = []

    def add(self, card, step, expected, found, ok):
        """`ok` is None for something that is only written down."""
        ok = None if ok is None else bool(ok)
        self.rows.append((card, step, expected, found, ok))
        print(f"{'info' if ok is None else 'ok  ' if ok else 'NOT '} {card} · {step} · expected {expected} · found {found}", flush=True)

    @property
    def wrong(self):
        return [row for row in self.rows if row[4] is False]

    @property
    def checks(self):
        return [row for row in self.rows if row[4] is not None]

    def markdown(self):
        def cell(text):
            return str(text).replace("|", "¦").replace("\n", " ")
        lines = [f"{len(self.checks) - len(self.wrong)} of {len(self.checks)} as expected", "", "| | card | step | expected | found |", "|---|---|---|---|---|"]
        return "\n".join(lines + ["| " + " | ".join(["·" if row[4] is None else "✓" if row[4] else "✗"] + [cell(part) for part in row[:4]]) + " |" for row in self.rows]) + "\n"

    def write(self, folder):
        with open(os.path.join(folder, "results.md"), "w", encoding="utf-8") as file:
            file.write(self.markdown())
        with open(os.path.join(folder, "results.tsv"), "w", encoding="utf-8") as file:
            for row in self.rows:
                file.write("\t".join([*(re.sub(r"\s+", " ", str(part)) for part in row[:4]), "info" if row[4] is None else "ok" if row[4] else "not ok"]) + "\n")


class Stop(Exception):
    """The rest of a card has no meaning without this step."""


# The Mac.

def run(*command, check=False, text=None):
    return subprocess.run(command, capture_output=True, text=True, check=check, input=text).stdout


def tool(*command):
    done = subprocess.run([TOOL, *map(str, command)], capture_output=True, text=True, timeout=60)
    if done.returncode:
        print("the tool failed:", *command[:1], done.returncode, done.stderr.strip()[-300:], flush=True)
    lines = done.stdout.strip().splitlines()
    return json.loads(lines[-1]) if lines else {}


def blue(path):
    """Points in the colour of the ring that macOS draws around the marked control. No card has this colour itself.
    Reads the picture without any library: 8 bits, with or without alpha, as screencapture writes it."""
    with open(path, "rb") as file:
        data = file.read()
    place, head, packed = 8, None, b""
    while place < len(data):
        size, kind = struct.unpack(">I4s", data[place:place + 8])
        part = data[place + 8:place + 8 + size]
        head, packed = (struct.unpack(">IIBBBBB", part) if kind == b"IHDR" else head), packed + (part if kind == b"IDAT" else b"")
        place += size + 12
    wide, high, depth, colour = head[:4]
    step, raw = {2: 3, 6: 4}.get(colour, 0), zlib.decompress(packed)
    if depth not in (8, 16) or not step:
        return -1
    unit, count, above = step * depth // 8, 0, bytearray(wide * step * depth // 8)
    for line in range(high):
        start = line * (len(above) + 1)
        way, row = raw[start], bytearray(raw[start + 1:start + 1 + len(above)])
        for i in range(len(row)):
            left, up, corner = row[i - unit] if i >= unit else 0, above[i], above[i - unit] if i >= unit else 0
            if way == 1:
                row[i] = (row[i] + left) & 255
            elif way == 2:
                row[i] = (row[i] + up) & 255
            elif way == 3:
                row[i] = (row[i] + (left + up) // 2) & 255
            elif way == 4:
                guess = left + up - corner
                near = min((abs(guess - left), 0, left), (abs(guess - up), 1, up), (abs(guess - corner), 2, corner))
                row[i] = (row[i] + near[2]) & 255
        for i in range(0, len(row), unit):
            r, g, b = row[i], row[i + depth // 8], row[i + 2 * depth // 8]
            count += r < 40 <= g <= 95 and 110 <= b <= 190
        above = row
    return count


def hosts(*lines):
    """Orbit must not find a newer release meanwhile, and the invented site of one card must not answer."""
    run("sudo", "sed", "-i", "", f"/{MARK}/d", "/etc/hosts")
    if lines:
        run("sudo", "tee", "-a", "/etc/hosts", text="".join(f"{line} {MARK}\n" for line in lines))
    run("sudo", "dscacheutil", "-flushcache")
    run("sudo", "killall", "-HUP", "mDNSResponder")


QUIET = "127.0.0.1 github.com api.github.com release-assets.githubusercontent.com"


def navigation(on):
    """Keyboard navigation of this disposable Mac. A program reads it when it starts."""
    for value in ("2", "3"):
        if on:
            run("defaults", "write", "-g", "AppleKeyboardUIMode", "-int", value)
        else:
            run("defaults", "delete", "-g", "AppleKeyboardUIMode")
        time.sleep(0.5)
        if tool("state").get("navigation") == on:
            return True
    return False


def layout(kind, panel=None, options=None, minutes=5, sessions=()):
    """One invented card on an empty desk."""
    timer = {"minutes": minutes, "activeMinutes": minutes, "tone": "Sessiz", "length": "Bir kez", "phase": {"ready": {}}}
    card = {"id": ID + "000A", "kind": kind, "origin": [700, 420], "compact": False, "locked": False, "floating": False, "finish": "Gece",
            "accent": "Gökyüzü", "label": "", "options": options or {}, "scale": 1, "timer": timer}
    if panel:
        card["panel"] = panel
    desk = {"version": 1, "items": [card], "preferences": {"style": "Gece", "scale": 1, "hidden": False}}
    if sessions:
        rows = []
        for place, (start, length, label) in enumerate(sessions):
            entry, start = f"{ID}01{place:02d}", start - EPOCH
            rows += [entry, {"id": entry, "widget": card["id"], "label": label, "started": start, "completed": True, "spans": [{"start": start, "end": start + length * 60}]}]
        desk["focus"] = {"sessions": rows, "pots": [], "timeZone": "GMT"}
    return desk


def seed(desk):
    os.makedirs(DATA, mode=0o700, exist_ok=True)
    for name in os.listdir(DATA):
        if os.path.isfile(os.path.join(DATA, name)):
            os.remove(os.path.join(DATA, name))
    with open(os.path.join(DATA, "layout.json"), "w", encoding="utf-8") as file:
        json.dump(desk, file, ensure_ascii=False)


class Typist:
    """TextEdit in front, where somebody types while the cards lie on the desktop behind it."""
    BOX = (60, 90, 480, 320)

    def __init__(self):
        os.makedirs(FILES, exist_ok=True)
        path = os.path.join(FILES, "Yazi.txt")
        with open(path, "w", encoding="utf-8") as file:
            file.write("Orbit ")
        run("open", "-e", path)
        end = time.time() + 20
        while time.time() < end:
            self.process = (run("pgrep", "-x", "TextEdit").split() or ["0"])[0]
            if self.process != "0" and tool("text", self.process).get("there"):
                break
            time.sleep(0.5)
        tool("place", self.process, *self.BOX)
        time.sleep(0.5)

    def text(self):
        return tool("text", self.process).get("text", "")

    def front(self):
        """A click into the text, as somebody does who goes on writing."""
        x, y, w, h = self.BOX
        tool("click", x + w // 2, y + h // 2, x + w // 2, y + h // 2)
        time.sleep(0.3)

    def hears(self):
        """Types a letter. True if it landed here and not in a card."""
        before = self.text()
        tool("type", "k")
        time.sleep(0.25)
        return self.text() != before


# One card and what a person does with it.

def words(row):
    return (row.get("name") or "").strip()


def says(row, pattern):
    return re.search(pattern, words(row), re.I) is not None


class Card:
    def __init__(self, name, table, out, typist=None, look=False):
        self.name, self.table, self.out, self.typist, self.look = name, table, out, typist, look
        self.lost = None
        self.process, self.box, self.pictures, self.log = "0", (0, 0, 0, 0), 0, open(os.path.join(out, "steps.log"), "a", encoding="utf-8")

    def note(self, text):
        self.log.write(f"{time.strftime('%H:%M:%S')} {self.name}: {text}\n")
        self.log.flush()

    def open(self, desk, ready=None):
        run("pkill", "-x", "Orbit")
        time.sleep(1)
        seed(desk)
        problem = tool("start", APP).get("error")
        end, seen = time.time() + 30, {}
        while time.time() < end:
            self.process = (run("pgrep", "-x", "Orbit").split() or ["0"])[0]
            seen = tool("card", self.process) if self.process != "0" else {}
            if seen.get("cards"):
                break
            time.sleep(0.5)
        else:
            self.picture("no-card", whole=True)
            raise Stop(f"the card did not appear: {problem or seen}")
        time.sleep(1.5)
        self.lost = None
        seen = tool("card", self.process)
        self.box = tuple(seen[part] for part in "xywh")
        self.note(f"card at {self.box}, other windows {seen['others']}")
        if seen["others"] and any(int(part) > 400 for box in seen["others"] for part in box.split("x")):
            self.picture("covered", whole=True)
            raise Stop("another window of Orbit stands open: " + " ".join(seen["others"]))
        if ready and not self.wait(lambda: self.find(ready), 15):
            self.picture("not-ready", whole=True)
            raise Stop(f"{ready} did not appear")
        if self.look:  # Nobody has come to the card, so nothing on it may look as if Space would press it.
            row, ring = self.focus(), self.ring()
            self.table.add(self.name, "before anybody comes", "no control is marked", self.tell(row) + (", but a ring" if ring else ""), not words(row) and not ring)

    def picture(self, name, whole=False):
        self.pictures += 1
        path = os.path.join(self.out, f"{re.sub(r'[^a-z0-9]+', '-', self.name.lower()).strip('-')}-{self.pictures:02d}-{re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-')[:40]}.png")
        x, y, w, h = self.box
        run("screencapture", "-x", *([] if whole else ["-R", f"{x - 12},{y - 12},{w + 24},{h + 24}"]), path)
        return path

    def ring(self):
        """Whether macOS draws its ring on the card."""
        path = self.picture("ring")
        try:
            return blue(path) > 100
        finally:
            os.remove(path)

    def wait(self, test, seconds):
        end = time.time() + seconds
        while time.time() < end:
            if test():
                return True
            time.sleep(0.25)
        return False

    # Eyes

    def focus(self):
        row = tool("focus", self.process, *self.box)
        # The card itself is no control, whatever it is called.
        if row.get("w", 0) >= self.box[2] - 4 and row.get("h", 0) >= self.box[3] - 4:
            row["name"] = ""
        return row

    def tell(self, row):
        if not words(row):
            return f"no control ({row.get('role') or 'nothing'})"
        place = f"{row.get('x', 0) - self.box[0]},{row.get('y', 0) - self.box[1]} {row.get('w')}×{row.get('h')}"
        return f"{words(row)[:70]} · {row.get('role', '').removeprefix('AX')}{'' if row.get('enabled', True) else ' · off'} · {place}"

    def list(self):
        return tool("list", self.process, *self.box) or []

    def find(self, pattern, role=None):
        return next((row for row in self.list() if says(row, pattern) and (role is None or row["role"] in role) and row["w"] > 3), None)

    # Hands

    def empty(self):
        """The place on the card that is farthest from every control. The button for the settings comes at the top when
        the pointer is over the card, so that strip does not count."""
        x, y, w, h = self.box
        # A chart or a handle that takes a click can have any role, so only words, pictures and empty groups are quiet.
        still = ("AXStaticText", "AXHeading", "AXImage", "AXWindow", "AXGroup")
        taken = [row for row in self.list() if row["role"] not in still and row["w"] < w - 4] + [{"x": x + w // 2 - 50, "y": y, "w": 100, "h": 32}]

        def far(point):
            return min(max(row["x"] - point[0], point[0] - row["x"] - row["w"], row["y"] - point[1], point[1] - row["y"] - row["h"]) for row in taken)
        places = [(x + w * i // 24, y + h * j // 24) for i in range(2, 23) for j in range(2, 23)]
        return max(places, key=lambda point: (min(far(point), 40), -abs(point[0] - x - w // 2) - abs(point[1] - y - h // 2)))

    def quiet(self, step="a click on a quiet place"):
        """Brings the card to the front as a person does, and says who has the keys then."""
        if self.typist:
            self.typist.front()
        place = self.empty()
        self.click(*place)
        time.sleep(0.4)
        row = self.focus()
        self.note(f"{step} at {place[0] - self.box[0]},{place[1] - self.box[1]}, accessibility calls the card key: {row.get('key')}, marked: {self.tell(row)}")
        if self.typist:
            gone = not self.typist.hears()
            self.table.add(self.name, step, "the card has the keys, no control is marked",
                           ("the card has the keys, " if gone else "TextEdit still has the keys, ") + self.tell(self.focus()), gone and not words(row))
        return row

    def click(self, x, y):
        tool("click", x, y, self.box[0] - 90, self.box[1] + self.box[3] // 2)

    def leave(self, step, check=True, times=1):
        """Esc, as often as something on the card has a use for it and once more. Then TextEdit has the keys again."""
        for _ in range(times):
            self.press(ESCAPE)
            time.sleep(0.5)
        row, ring, back = self.focus(), self.ring(), self.typist.hears()
        self.table.add(self.name, step, "keys in TextEdit, nothing marked" if check else "–",
                       f"keys {'in TextEdit' if back else 'not in TextEdit'}, marked {words(row) or 'nothing'}{', a ring' if ring else ''}",
                       back and not words(row) and not ring if check else None)

    def press(self, code, shift=False):
        tool("tap", code, *(["shift"] if shift else []))

    def reach(self, pattern, label, back=False, limit=26):
        """Tab, or Tab with Shift, until the control has the keyboard."""
        row, way = self.focus(), []
        for count in range(limit + 1):
            if says(row, pattern):
                self.table.add(self.name, f"{'Shift Tab' if back else 'Tab'} to {label}", label, f"{self.tell(row)} after {count}", True)
                return row
            self.press(TAB, back)
            time.sleep(0.15)
            row = self.focus()
            way.append(words(row)[:24] or "–")
            self.note(f"Tab {count + 1}: {self.tell(row)}")
        self.picture("not-reached-" + label, whole=True)
        raise Stop(f"Tab does not reach {label}: " + " → ".join(way))

    def expect(self, step, label, pattern, seconds=2.0, calm=0.35, absent=None, present=None):
        """The keyboard has to come to this control and stay there. `absent` and `present` are words on the card."""
        self.wait(lambda: says(self.focus(), pattern), seconds)
        time.sleep(calm)
        row = self.focus()
        good, found = says(row, pattern) and row.get("enabled", True), self.tell(row)
        if absent or present:
            names = self.list()
            for wanted, there in ((absent, False), (present, True)):
                hit = next((words(name) for name in names if wanted and says(name, wanted)), None)
                if wanted and (hit is not None) != there:
                    good, found = False, found + (f", but “{hit[:40]}” is there" if hit else f", but no “{wanted}”")
        self.table.add(self.name, step, label, found, good)
        self.note(f"{step}: {found}")
        self.picture(step)
        self.lost = None if says(row, pattern) else pattern
        return good

    def tap(self, step, label, pattern, code=SPACE, **more):
        # After a wrong step the next one still starts where it should, so one fault counts once.
        for _ in range(26 if self.lost else 0):
            if says(self.focus(), self.lost):
                break
            self.press(TAB)
            time.sleep(0.15)
        self.press(code)
        return self.expect(step, label, pattern, **more)


BACK, NEXT, TODAY, GOAL = "Önceki hafta|Previous week", "Sonraki hafta|Next week", "Bugüne dön|Back to today", r"^(Günlük hedef|Daily goal)( \||$)"
UNDO, INK = "^(Geri al|Undo)", {"orbitInk": "1"}


def day(back=0):
    """Midnight of Monday in Greenwich, some weeks ago."""
    now = time.gmtime()
    return time.time() - time.time() % 86400 - now.tm_wday * 86400 - back * 7 * 86400


def study(card):
    friends = lambda sessions: layout("clock", 27, INK, sessions=sessions)
    card.open(friends([(day(2) + 2 * 86400 + 36000, 50, "CS 301"), (day(1) + 3 * 86400 + 36000, 35, "CS 310")]), ready=BACK)
    card.quiet()
    card.reach(BACK, "‹")
    card.tap("Space on ‹, one week back", "‹", BACK)
    card.tap("Space on ‹, the first week, ‹ rests", "›", NEXT)
    card.tap("Space on ›, one week on", "›", NEXT)
    card.tap("Space on ›, this week, › rests", "‹", BACK)
    card.tap("Space on ‹, one week back again", "‹", BACK)
    card.reach(TODAY, "Bugün", back=True)
    card.tap("Space on Bugün, which goes away", "‹", BACK, absent=TODAY)
    # With a single week both arrows rest, so the ring of the goal is the only one left.
    start = max(time.time() - time.time() % 86400, time.time() - 1800)
    card.open(friends([(start, 5, "CS 301")]), ready=GOAL)
    card.quiet()
    card.reach(GOAL, "the goal")
    card.tap("an arrow key to another day", "the goal", GOAL, LEFT if time.gmtime().tm_wday == 6 else RIGHT, present=TODAY)
    card.reach(TODAY, "Bugün", back=True)
    card.tap("Space on Bugün with a single week", "the goal", GOAL, absent=TODAY)


LINKS = ["https://example.com/orbit/birinci-yazi", "https://example.com/orbit/ikinci-yazi", "https://example.com/orbit/ucuncu-yazi"]
ADD_LINK, READ = "Adres ekle|Add address", "^(Okundu|Mark as read)"


def reading(card):
    card.open(layout("reading", options={"workItems": json.dumps(LINKS)}), ready="ikinci")
    card.quiet()
    card.reach("ikinci", "the second link")
    card.tap("Delete on a row, which leaves", "Geri al", UNDO, DELETE, absent="ikinci")
    card.tap("Space on Geri al, the row is back", "Adres ekle", ADD_LINK, absent=UNDO, present="ikinci")
    card.reach(READ, "Okundu of the top link")
    card.tap("Space on Okundu, the next link takes the place", "Okundu", READ, present=UNDO)


def shelf_files():
    shutil.rmtree(os.path.join(FILES, "Ders"), ignore_errors=True)
    os.makedirs(os.path.join(FILES, "Ders"))
    paths = [os.path.join(FILES, f"Deneme {number}.txt") for number in (1, 2, 3)]
    for path in paths + [os.path.join(FILES, "Ders", "Not.txt")]:
        with open(path, "w", encoding="utf-8") as file:
            file.write("Orbit\n")
    return paths


ADD_FILE = "Dosya ekle|Add files"


def shelf(card):
    paths = shelf_files()
    card.open(layout("dropZone", options={"workItems": json.dumps(paths)}), ready="Deneme 2")
    card.quiet()
    card.reach("Deneme 2(?!.*(seçenekler|options))", "the second file")
    card.tap("Delete on a file, which leaves", "Geri al", UNDO, DELETE, present="Deneme 2.*(raftan|taken)")
    card.tap("Space on Geri al, the file is back", "Dosya ekle", ADD_FILE, absent=UNDO)
    card.reach("Deneme 3.*(seçenekler|options)", "the menu of the third file")
    letters = "raft" if card.find("Dosya ekle") else "remove"
    card.press(SPACE)
    time.sleep(0.8)
    card.picture("the open menu", whole=True)
    tool("type", letters)
    time.sleep(0.4)
    card.tap("Raftan çıkar in the menu of a file", "Geri al", UNDO, RETURN, seconds=3)
    # A message with the keyboard on its button leaves after ten times its six seconds.
    waited = time.time()
    gone = card.wait(lambda: not card.find(UNDO), 75)
    card.table.add(card.name, "nobody presses Geri al", "gone after about 60 s", f"{'gone' if gone else 'still there'} after {time.time() - waited:.0f} s", gone and time.time() - waited > 45)
    card.expect("the message has left", "Dosya ekle", ADD_FILE)


def ways(card, navigation_on, check):
    """Every way to a card that a person may try, and what Tab, Space and Esc do after it."""
    kind, typist = "navigation on" if navigation_on else "navigation off", card.typist

    def told(step, expected, found, ok):
        card.table.add(card.name, f"{kind}: {step}", expected if check else "–", found, ok if check else None)
    card.open(layout("stopwatch"), ready=START)
    typist.front()
    row = card.focus()
    told("before any click", "no control is marked", card.tell(row), not words(row))
    for name in ("the quiet middle", "the left rim", "a button"):
        typist.front()
        if not typist.hears():
            raise Stop("a click into TextEdit does not bring the keys back to it")
        before = buttons(card, [START, PAUSE, RESUME])
        if name == "a button":
            button = card.find(f"{START}|{PAUSE}|{RESUME}", ("AXButton",))
            place = (button["x"] + button["w"] // 2, button["y"] + button["h"] // 2) if button else None
        else:
            place = card.empty() if name == "the quiet middle" else (card.box[0] + 5, card.box[1] + card.box[3] // 2)
        if not place:
            raise Stop("the stopwatch has no button")
        card.click(*place)
        time.sleep(0.4)
        first, ring, pressed = card.focus(), card.ring(), buttons(card, [START, PAUSE, RESUME])
        gone = not typist.hears()
        keys = f"keys {'in the card' if gone else 'in TextEdit'}, marked {words(first) or 'nothing'}{', a ring' if ring else ''}"
        if navigation_on or gone:
            card.press(TAB)
            time.sleep(0.25)
            second = card.focus()
            card.press(SPACE)
            time.sleep(0.4)
            works = buttons(card, [START, PAUSE, RESUME]) != pressed
            keys += f", after Tab {words(second) or 'nothing'}, Space {'works' if works else 'does nothing'}"
        if navigation_on:
            told(f"click on {name}", "keys in the card, nothing marked, Tab marks a control, Space presses it", keys,
                 gone and not words(first) and not ring and words(second) and works)
        else:
            hit = name != "a button" or pressed != before
            told(f"click on {name}", "keys in TextEdit, nothing marked" + (", the button is pressed" if name == "a button" else ""),
                 keys + ("" if hit else ", but the button did nothing"), not gone and not ring and hit)
        card.picture(f"{kind} {name}")
    if navigation_on:
        card.leave(f"{kind}: Esc", check)
        card.click(*card.empty())
        card.press(TAB)
        typist.front()
        row, back = card.focus(), typist.hears()
        told("click into TextEdit after Tab", "keys in TextEdit, nothing marked", f"keys {'in TextEdit' if back else 'not in TextEdit'}, marked {words(row) or 'nothing'}", back and not words(row))
    typist.front()
    x, y = card.empty()
    tool("drag", x, y, x + 70, y + 20)
    time.sleep(0.6)
    back, seen = typist.hears(), tool("card", card.process)
    moved = seen.get("x", card.box[0]) - card.box[0]
    told("the card was moved", "keys in TextEdit", f"keys {'in TextEdit' if back else 'not in TextEdit'}, moved by {moved}", back and moved > 20)


def middle(row, what):
    if not row:
        raise Stop(f"{what} is not there")
    return row["x"] + row["w"] // 2, row["y"] + row["h"] // 2


def leaked(typist, before):
    """What has come to TextEdit since."""
    now = typist.text()
    return now[len(before):] if now.startswith(before) else now


def typing(card, navigation_on, check):
    """Where the keys go that somebody types before and after work on a card."""
    kind, typist = "navigation on" if navigation_on else "navigation off", card.typist

    def told(step, expected, found, ok):
        card.table.add(card.name, f"{kind}: {step}", expected if check else "–", found, ok if check else None)

    # Somebody writes, starts the stopwatch with the mouse and writes on.
    if not navigation_on:
        card.open(layout("stopwatch"), ready=START)
        typist.front()
        before = typist.text()
        tool("type", "kalem")
        card.click(*middle(card.find(START, ("AXButton",)), "Başlat"))
        tool("type", "defter")
        time.sleep(0.4)
        got, runs = leaked(typist, before), buttons(card, [START, PAUSE, RESUME])
        told("letters, a click on a button, more letters", "kalemdefter in TextEdit, the stopwatch runs", f"“{got}”, {runs}", got == "kalemdefter" and card.find(PAUSE) is not None)
    # The plus of a list opens a line to type in.
    card.open(layout("reading", options={"workItems": json.dumps(LINKS)}), ready=ADD_LINK)
    typist.front()
    before = typist.text()
    card.click(*middle(card.find(ADD_LINK, ("AXButton",)), "the plus"))
    time.sleep(0.6)
    # The empty field calls itself https://…, so these letters are others.
    tool("type", "deneme")
    time.sleep(0.4)
    typed, got = next((words(row) for row in card.list() if row["role"] == "AXTextField"), "no field"), leaked(typist, before)
    told("typing after a click on the plus", "deneme in the field, nothing in TextEdit", f"field “{typed[:40]}”, TextEdit got “{got}”", "deneme" in typed and not got)
    card.picture(f"{kind} field")
    card.leave(f"{kind}: Esc closes the line, Esc again leaves the card", check, times=2)
    # The calculator goes on with the keys after a click on its own.
    card.open(layout("calculator"), ready="^=$")
    typist.front()
    before = typist.text()
    card.click(*middle(card.find("^7$", ("AXButton",)), "the 7"))
    time.sleep(0.4)
    tool("type", "+5")
    card.press(RETURN)
    sum_ = card.wait(lambda: card.find("^12$", ("AXStaticText",)), 2)
    got = leaked(typist, before)
    fields = " ¦ ".join(words(row) for row in card.list() if row["role"] in ("AXTextField", "AXStaticText"))
    told("7 with the mouse, then +5 and Return", "12 on the card, nothing in TextEdit", f"{'12' if sum_ else 'no 12'} on the card ({fields[:80]}), TextEdit got “{got}”", sum_ and not got)
    card.picture(f"{kind} calculator")
    card.leave(f"{kind}: Esc on the calculator", check)
    typist.front()
    before = typist.text()
    card.click(*card.empty())
    time.sleep(0.4)
    tool("type", "8")
    card.press(RETURN)
    eight = card.wait(lambda: card.find("^8$", ("AXStaticText",)), 2)
    got = leaked(typist, before)
    told("a quiet place of the calculator, then 8 and Return", "8 on the card, nothing in TextEdit", f"{'8' if eight else 'no 8'} on the card, TextEdit got “{got}”", eight and not got)
    # A day of the study chart, and the arrows from there.
    card.open(layout("clock", 27, INK, sessions=[(day(2) + 2 * 86400 + 36000, 50, "CS 301"), (day(1) + 3 * 86400 + 36000, 35, "CS 310")]), ready=BACK)
    card.click(*middle(card.find(BACK, ("AXButton",)), "‹"))
    time.sleep(0.8)
    # The seven days are the only narrow buttons as high as the chart.
    days = sorted((row for row in card.list() if row["role"] == "AXButton" and row["h"] > 100 and row["w"] < 50), key=lambda row: row["x"])
    if len(days) != 7:
        raise Stop(f"{len(days)} days in the study chart")
    typist.front()
    card.click(*middle(days[2], "the third day"))
    time.sleep(0.5)
    first = card.focus()
    card.press(RIGHT)
    time.sleep(0.5)
    second, names = card.focus(), [words(row).split(" | ")[0] for row in days]
    card.picture(f"{kind} study chart")
    gone = not typist.hears()
    told("a day of the study chart, then →", f"{names[2]}, then {names[3]}, keys in the card", f"{words(first)[:40] or 'nothing'}, then {words(second)[:40] or 'nothing'}, keys {'in the card' if gone else 'in TextEdit'}",
         gone and words(first).startswith(names[2]) and words(second).startswith(names[3]))
    card.leave(f"{kind}: Esc on the study chart", check)
    # The bars of a website are one chart and no row of days. Prices and revenue are built like them.
    goal = lambda: card.open(layout("clock", 27, INK, sessions=[(day(1) + 3 * 86400 + 36000, 35, "CS 310")]), ready=GOAL)
    hosts(QUIET, "127.0.0.1 orbit-keys.example")
    card.open(layout("uptime", options={"publicSource": "https://orbit-keys.example/"}), ready="^(Bağlan|Connect)$")
    card.click(*middle(card.find("^(Bağlan|Connect)$", ("AXButton",)), "Bağlan"))
    bars = "Son 24 aralık|Last 24 intervals"
    if not card.wait(lambda: card.find(bars), 20):
        raise Stop("the website shows no bars")
    time.sleep(1)
    typist.front()
    card.click(*middle(card.find(bars), "the bars"))
    time.sleep(0.5)
    card.press(LEFT)
    time.sleep(0.3)
    row = card.focus()
    gone = not typist.hears()
    card.picture(f"{kind} website")
    told("the bars of a website, then ←", "the bars have the keys", f"{words(row)[:40] or 'nothing'}, keys {'in the card' if gone else 'in TextEdit'}", gone and says(row, bars))
    card.leave(f"{kind}: Esc leaves the bars, Esc again the card", check, times=2)
    goal()
    # A popover closes with Esc, and only the next Esc leaves the card.
    typist.front()
    windows = lambda: len(tool("card", card.process).get("others") or [])
    alone = windows()
    card.click(*middle(card.find(GOAL, ("AXButton",)), "the goal"))
    came = card.wait(lambda: windows() > alone, 3)
    time.sleep(0.5)
    card.picture(f"{kind} popover", whole=True)
    card.press(ESCAPE)
    left = card.wait(lambda: windows() <= alone, 3)
    told("the goal opens, Esc closes it", "opens and closes", f"{'opens' if came else 'does not open'}, {'closes' if left else 'stays'}", came and left)
    # Without keyboard navigation nothing else on the card needs the keys, so they go back at once.
    card.leave(f"{kind}: " + ("one more Esc" if navigation_on else "the popover has closed"), check, times=1 if navigation_on else 0)


# What a card opens, and where the letters go after it has closed. Without keyboard navigation, TextEdit in front.

def write_on(card, step):
    """Somebody writes on and has not touched TextEdit since."""
    before = card.typist.text()
    tool("type", "defter")
    time.sleep(0.4)
    got = leaked(card.typist, before)
    card.table.add(card.name, f"{step}, then letters", "“defter” in TextEdit", f"“{got}” in TextEdit", got == "defter")


def windows(card):
    return len(tool("card", card.process).get("others") or [])


def opened(card, step, do, patience=1.0):
    """Opens something above the card. Returns how many windows there were before."""
    alone = windows(card)
    do()
    came = card.wait(lambda: windows(card) > alone, 8)
    time.sleep(patience)
    card.picture(step, whole=True)
    if not came:
        raise Stop(f"{step}: no window comes")
    return alone


def closed(card, step, alone, code=ESCAPE):
    """One key closes it, and the letters that follow belong to TextEdit."""
    before = card.typist.text()
    card.press(code)
    left = card.wait(lambda: windows(card) <= alone, 5)
    time.sleep(0.6)
    got = leaked(card.typist, before)
    name = "Return" if code == RETURN else "Esc"
    card.table.add(card.name, f"{step}: {name}", "it closes, nothing in TextEdit",
                   ("closes" if left else "stays") + (f", TextEdit got {got!r}" if got else ""), left and not got)
    if not left:
        card.picture(step + " stays", whole=True)
    write_on(card, f"{step}: {name}")


def choose(card, pattern, letters):
    """A line of the open menu, with the mouse. If nothing says where it is, with the keyboard."""
    time.sleep(0.7)
    row = tool("item", card.process, pattern)
    card.note(f"menu: {row.get('seen')}")
    card.picture("the open menu", whole=True)
    if row.get("name"):
        x, y = middle(row, pattern)
        tool("click", x, y, x, y)
    else:
        card.note("the line was not found, the keyboard chooses it")
        tool("type", letters)
        time.sleep(0.3)
        card.press(RETURN)
    time.sleep(1.2)


def after_popover(card):
    card.open(layout("clock", 27, INK, sessions=[(day(1) + 3 * 86400 + 36000, 35, "CS 310")]), ready=GOAL)
    card.typist.front()
    alone = opened(card, "a popover", lambda: card.click(*middle(card.find(GOAL, ("AXButton",)), "the goal")))
    closed(card, "a popover", alone)


def after_files(card):
    card.open(layout("dropZone", options={"workItems": json.dumps(shelf_files())}), ready="Deneme 2")
    card.typist.front()
    alone = opened(card, "a file panel", lambda: card.click(*middle(card.find(ADD_FILE, ("AXButton",)), "Dosya ekle")), patience=3.0)
    closed(card, "a file panel", alone)


def after_question(card):
    # Nothing is kept awake: the question is always cancelled.
    card.open(layout("toolbox", 23), ready="^(Başlat|Start)")
    card.typist.front()
    alone = opened(card, "a question", lambda: card.click(*middle(card.find("^(Başlat|Start)", ("AXButton",)), "Başlat")))
    closed(card, "a question", alone)


def address(card):
    # The page is never loaded, and the name belongs to nobody.
    card.open(layout("web", options={"publicSource": "https://orbit-keys.example/"}), ready="^(Seçenekler|Options)")
    card.typist.front()
    card.click(*middle(card.find("^(Seçenekler|Options)"), "the menu"))
    choose(card, "Adresi değiştir|Change address", "Adresi d" if card.find("Sayfayı yükle") else "Change")
    before = card.typist.text()
    tool("type", "deneme")
    time.sleep(0.4)
    got, typed = leaked(card.typist, before), next((words(row) for row in card.list() if row["role"] == "AXTextField"), "no field")
    card.table.add(card.name, "the web card: change address, then letters", "“deneme” in the field, nothing in TextEdit", f"field “{typed[:50]}”, TextEdit got “{got}”", "deneme" in typed and not got)
    card.picture("the address")
    card.leave("the web card: Esc closes the field, Esc again leaves the card", times=2)


def settings(card):
    def press():
        # The button only comes while the pointer is over the card.
        x, y, w, _ = card.box
        tool("move", x + w // 2, y + 40)
        tool("move", x + w // 2, y + 16)
        time.sleep(0.7)
        card.click(x + w // 2, y + 16)
    card.open(layout("stopwatch"), ready=START)
    card.typist.front()
    alone = opened(card, "the settings of a card", press)
    closed(card, "the settings of a card", alone)


def quick(card):
    card.open(layout("stopwatch"), ready=START)
    card.typist.front()
    row = tool("status", card.process)
    card.note(f"in the menu bar: {row}")
    if not row.get("w"):
        raise Stop("Orbit is not in the menu bar")
    x, y = middle(row, "Orbit in the menu bar")
    alone = opened(card, "the quick menu", lambda: tool("click", x, y, x, y + 3))
    closed(card, "the quick menu", alone)


def removal(card):
    pause = "^(Duraklat|Pause)"
    card.open(layout("timer", 5, {"orbitInk": "1", "orbitMode": "focus", "orbitGap": "1"}, minutes=25), ready="^(Başlat|Start)")
    card.click(*middle(card.find("^(Başlat|Start)", ("AXButton",)), "Başlat"))
    if not card.wait(lambda: card.find(pause), 5):
        raise Stop("the session did not start")
    card.typist.front()

    def ask():
        x, y = card.empty()
        tool("right", x, y)
        choose(card, "^(Bu profilden kaldır|Remove from this profile)", "Bu profilden")
    alone = opened(card, "the question before a card is removed", ask)
    closed(card, "the question before a card is removed", alone, RETURN)
    there, runs = tool("card", card.process).get("cards") == 1, card.find(pause) is not None
    card.table.add(card.name, "the card after the cancelled question", "still there, the session runs", f"{'still there' if there else 'gone'}, {'the session runs' if runs else 'no session'}", there and runs)


def two_cards(card):
    made, desk = "^(Kopyala|Copy)$", layout("stopwatch")
    desk["items"].append({**layout("password")["items"][0], "id": ID + "000B", "origin": [1060, 420]})
    card.open(desk)

    def at(pattern):
        for box in tool("card", card.process).get("boxes", []):
            card.box = tuple(box)
            row = card.find(pattern, ("AXButton",))
            if row:
                return card.box, middle(row, pattern)
        raise Stop(f"no card with {pattern}")
    (one, start), (two, make) = at(START), at("^(Üret|Generate)$")
    card.typist.front()
    before = card.typist.text()
    tool("type", "kalem")
    tool("click", *start, one[0] - 90, one[1] + 80)
    tool("click", *make, one[0] - 90, one[1] + 80)
    tool("type", "defter")
    time.sleep(0.5)
    got = leaked(card.typist, before)
    card.box = one
    first = card.find(PAUSE) is not None
    card.box = two
    second = card.find(made) is not None
    card.table.add(card.name, "a button, then a button of another card, then letters", "both pressed, “kalemdefter” in TextEdit",
                   f"{'both pressed' if first and second else 'only the first' if first else 'only the second' if second else 'none pressed'}, “{got}” in TextEdit", first and second and got == "kalemdefter")


def entry(card):
    card.open(layout("reading", options={"workItems": json.dumps(LINKS)}), ready=ADD_LINK)
    card.typist.front()
    card.click(*middle(card.find(ADD_LINK, ("AXButton",)), "the plus"))
    time.sleep(0.6)
    before = card.typist.text()
    tool("type", "https://example.com/dorduncu")
    card.press(RETURN)
    added = card.wait(lambda: card.find("dorduncu", ("AXButton", "AXStaticText", "AXLink")), 4)
    got = leaked(card.typist, before)
    card.table.add(card.name, "the reading list: an address and Return", "the address is added, nothing in TextEdit", f"{'added' if added else 'not added'}, TextEdit got “{got}”", added and not got)
    card.picture("the new address")
    card.typist.front()
    write_on(card, "the reading list: a click into TextEdit")


def relatives(card):
    """Other cards whose press opens something to write in."""
    def told(step, role):
        before = card.typist.text()
        tool("type", "deneme")
        time.sleep(0.4)
        got, typed = leaked(card.typist, before), next((words(row) for row in card.list() if row["role"] == role), "no field")
        card.table.add(card.name, f"{step}, then letters", "“deneme” in the field, nothing in TextEdit", f"field “{typed[:50]}”, TextEdit got “{got}”", "deneme" in typed and not got)
        card.picture(step)
    card.open(layout("reading"), ready=ADD_LINK)
    card.typist.front()
    card.click(*middle(card.find(ADD_LINK, ("AXButton",)), "Adres ekle"))
    time.sleep(0.6)
    told("the plus of an empty reading list", "AXTextField")
    card.open(layout("quote"), ready="Söz seçenekleri|Quote options")
    card.typist.front()
    card.click(*middle(card.find("Söz seçenekleri|Quote options"), "the menu"))
    choose(card, "Sözleri düzenle|Edit quotes", "Sözleri d")
    told("edit quotes in the menu", "AXTextArea")


CLOSING = [("popover", after_popover), ("file panel", after_files), ("question", after_question), ("web address", address), ("card settings", settings),
           ("quick menu", quick), ("removal", removal), ("two cards", two_cards), ("field", entry), ("relatives", relatives)]


START, PAUSE, RESUME, RESET = "^(Başlat|Start)$", "^(Duraklat|Pause)$", "^(Sürdür|Resume)$", "^(Sıfırla|Reset)$"


def buttons(card, patterns):
    """Which of these controls stand on the card now."""
    rows = [row for row in card.list() if row["role"] == "AXButton"]
    return ", ".join(words(row)[:30] for row in rows if any(says(row, pattern) for pattern in patterns)) or "none"


def stopwatch(card):
    card.open(layout("stopwatch"), ready=START)
    card.quiet()
    card.reach(START, "Başlat")
    card.tap("Space on Başlat", "Duraklat", PAUSE)
    card.reach(RESET, "Sıfırla")
    card.tap("Space on Sıfırla, which goes away", "Geri al", UNDO, absent=RESET)
    card.tap("Space on Geri al, the time is back", "Duraklat or Sürdür", f"{PAUSE}|{RESUME}", present=RESET)
    card.reach(RESET, "Sıfırla again")
    answer = tool("hold", SPACE, 1.6)
    card.expect("one long Space on Sıfırla", "Geri al, pressed by nobody", UNDO, absent=RESET)
    card.note(f"{answer.get('repeats')} repeats, buttons now: {buttons(card, [UNDO, START, PAUSE, RESUME, RESET])}")


def password(card):
    made, copied = "^(Kopyala|Copy)$", "Kopyalandı|Copied"
    card.open(layout("password"), ready="^(Üret|Generate)$")
    card.quiet()
    card.reach("^(Üret|Generate)$", "Üret")
    tool("hold", SPACE, 1.6)
    card.expect("one long Space on Üret", "Kopyala, pressed by nobody", made, absent=copied)
    card.press(SPACE)
    card.expect("a new Space on Kopyala", "Kopyalandı", copied)


def stamp(card):
    row = card.find(r"(Çalıştı|Ran at).*\d")
    return re.search(r"\d+:\d+:\d+", words(row))[0] if row and re.search(r"\d+:\d+:\d+", words(row)) else "no answer"


def command(card):
    go = "^(Çalıştır|Run)$"
    card.open(layout("terminal"), ready="Tarih ve saat|Date and time")
    card.quiet()
    card.reach("Tarih ve saat|Date and time", "the question about the time")
    card.press(SPACE)
    if not card.wait(lambda: stamp(card) != "no answer", 8):
        raise Stop("the command gave no answer")
    card.quiet()
    card.reach(go, "Çalıştır")
    card.tap("Space on Çalıştır", "Çalıştır", go)
    time.sleep(1.5)
    before = stamp(card)
    finger = subprocess.Popen([TOOL, "hold", str(SPACE), "4"], stdout=subprocess.DEVNULL)
    time.sleep(2.2)
    during = stamp(card)
    finger.wait(timeout=20)
    time.sleep(0.8)
    after = stamp(card)
    runs = len({before, during, after}) - 1
    card.table.add(card.name, "one long Space on Çalıştır", "one run", f"{runs} seen: {before} before, {during} during, {after} after", runs == 1)
    card.expect("after the long Space", "Çalıştır", go)


def website(card):
    check = "Şimdi kontrol et|Check now"
    hosts(QUIET, "127.0.0.1 orbit-keys.example")
    card.open(layout("uptime", options={"publicSource": "https://orbit-keys.example/"}), ready="^(Bağlan|Connect)$")
    card.quiet()
    card.reach("^(Bağlan|Connect)$", "Bağlan")
    card.press(SPACE)
    # Nobody listens there, so the first check ends at once. The next address never answers, so the refresh takes its time.
    if not card.wait(lambda: (card.find(check) or {}).get("enabled"), 20):
        raise Stop("the first check did not end")
    hosts(QUIET, "192.0.2.1 orbit-keys.example")
    card.quiet()
    card.reach(check, "Şimdi kontrol et")
    card.tap("Space on a refresh, which rests", "Şimdi kontrol et, still on", check, seconds=0.5)
    card.tap("Space on the resting refresh", "Şimdi kontrol et", check, seconds=0.5)
    time.sleep(9)
    card.expect("the answer has come", "Şimdi kontrol et", check)


def processor(card):
    load, resume = "İşlemci yükü|CPU load", "Devam et|Resume"
    card.open(layout("activity", 9, INK), ready=rf"({load}).*\d")
    card.quiet()
    card.reach(load, "the load")
    card.tap("Space on the load, the reading stands still", "the load", load, present=resume)
    card.reach(resume, "Devam et", back=True)
    card.tap("Space on Devam et, which goes away", "the load", load, absent=resume)


def message(card):
    show = "Finder’da aç|Open in Finder"
    shelf_files()
    folder = os.path.join(FILES, "Ders")
    card.open(layout("folder", options={"source": folder}), ready=r"Not\.txt")
    card.quiet()
    card.reach(show, "Finder’da aç")
    shutil.rmtree(folder)
    words_ = "Ders.*(açılamadı|bulunamadı|ulaşılam)|Couldn’t open|not found|reached"
    card.tap("Space, a message without a button covers the header", "the message", words_, seconds=3)
    card.tap("Space on the message, nothing happens", "the message", words_, seconds=0.5)
    card.wait(lambda: card.find(show, ("AXButton",)), 14)
    card.expect("the message has left", "Finder’da aç", show)


def nova(card):
    end, cancel, pause = "^(Bitir|Şimdi bitir|End|End now)$", "^(Vazgeç|Cancel)$", "^(Duraklat|Pause)"
    card.open(layout("timer", 5, {"orbitInk": "1", "orbitMode": "focus", "orbitGap": "1"}, minutes=25), ready="^(Başlat|Start)")
    card.quiet()
    card.reach("^(Başlat|Start)", "Başlat")
    card.tap("Space on Başlat", "Duraklat", pause, seconds=3)
    card.reach(end, "Bitir", back=True)
    card.tap("Space on Bitir, a question comes", "Vazgeç", cancel)
    card.tap("Space on Vazgeç, the session goes on", "Bitir", end, present=pause)


def mouse(card):
    """Without keyboard navigation every click has to work, and no ring may come. A few controls, like the days of the
    study chart, take the keyboard even then. That shows only after a key, so the ring is looked for in the picture."""
    def press(step, pattern, proof=None, gone=None, inside=None):
        row = card.find(pattern, ("AXButton",))
        if not row:
            card.note("what is on the card: " + " ¦ ".join(words(row) for row in card.list() if words(row))[:600])
            raise Stop(f"{step}: no such button")
        x, y = (row["x"] + row["w"] // 2, row["y"] + row["h"] // 2) if inside is None else (row["x"] + row["w"] + inside, row["y"] + row["h"] // 2)
        card.click(x, y)
        worked = card.wait(lambda: (not proof or card.find(proof)) and (not gone or not card.find(gone, ("AXButton",))), 3)
        time.sleep(0.5)
        after, ring = card.focus(), card.ring()
        pressed = says(after, pattern)
        card.table.add(card.name, step, "the click works, no ring, the button does not keep the keyboard",
                       f"{'works' if worked else 'no effect'}, {'a ring' if ring else 'no ring'}, keyboard on {card.tell(after)}", worked and not ring and not pressed)
        card.picture(step)

    card.open(layout("clock", 27, INK, sessions=[(day(2) + 2 * 86400 + 36000, 50, "CS 301"), (day(1) + 3 * 86400 + 36000, 35, "CS 310")]), ready=BACK)
    card.quiet()
    press("study: ‹", BACK, proof=TODAY)
    press("study: ‹ to the first week", BACK)
    press("study: Bugün", TODAY, gone=TODAY)
    card.open(layout("stopwatch"), ready=START)
    card.quiet()
    press("stopwatch: Başlat", START, proof=PAUSE)
    press("stopwatch: Sıfırla", RESET, proof=UNDO, gone=RESET)
    press("stopwatch: Geri al", UNDO, proof=RESET, gone=UNDO)
    card.open(layout("activity", 9, INK), ready=r"(İşlemci yükü|CPU load).*\d")
    card.quiet()
    press("processor: the load", "İşlemci yükü|CPU load", proof="Devam et|Resume")
    press("processor: Devam et", "Devam et|Resume", gone="Devam et|Resume")
    card.open(layout("reading", options={"workItems": json.dumps(LINKS)}), ready="ikinci")
    card.quiet()
    press("reading: the check of a row", "ikinci", proof=UNDO, gone="ikinci", inside=-14)
    press("reading: Geri al", UNDO, proof="ikinci", gone=UNDO)


CARDS = [("study", study), ("stopwatch", stopwatch), ("reading", reading), ("processor", processor), ("nova", nova), ("password", password),
         ("command", command), ("message", message), ("website", website), ("shelf", shelf)]


def go(name, work, table, out, typist=None, look=False):
    began, card = time.time(), Card(name, table, out, typist, look)
    try:
        work(card)
    except Stop as reason:
        table.add(name, "the card goes on", "every step", reason, False)
    except Exception as error:  # One broken card must not hide the others.
        table.add(name, "the card goes on", "every step", f"{type(error).__name__}: {error}", False)
    card.picture("the whole screen", whole=True)
    print(f"     {name}: {time.time() - began:.0f} s", flush=True)


def install(source):
    run("pkill", "-x", "Orbit")
    shutil.rmtree(APP, ignore_errors=True)
    run("ditto", source, APP, check=True)


def prove(tag, table, out):
    def work(card):
        """Mouse and keys arrive somewhere. Without that no other row means anything."""
        card.typist.front()
        heard = card.typist.hears()
        table.add(card.name, "a letter typed into TextEdit", "it arrives", "it arrives" if heard else "nothing arrives", heard)
        card.open(layout("stopwatch"), ready=START)
        row = card.find(START, ("AXButton",))
        if not row:
            raise Stop("no such button")
        card.click(row["x"] + row["w"] // 2, row["y"] + row["h"] // 2)
        found = card.wait(lambda: card.find(PAUSE), 3)
        table.add(card.name, "a click on Başlat", "Duraklat", buttons(card, [START, PAUSE, RESUME]), found)
    run("curl", "-fsSL", "-o", "/tmp/orbit.zip", f"https://github.com/bedirhancceylan/Orbit/releases/download/{tag}/Orbit-macOS.zip", check=True)
    run("ditto", "-x", "-k", "/tmp/orbit.zip", "/tmp/release", check=True)
    install("/tmp/release/Orbit.app")
    hosts(QUIET)
    typist = Typist()
    go("prove", work, table, out, typist)
    for on in (True, False):
        navigation(on)
        go("ways", lambda card: ways(card, on, check=False), table, out, typist)
    go("typing", lambda card: typing(card, False, check=False), table, out, typist)


def main(words_):
    if os.environ.get("GITHUB_ACTIONS") != "true" or not os.environ.get("ORBIT_MEASURE"):
        sys.exit("Only for a disposable GitHub Mac.")
    if len(words_) < 2 or words_[0] not in ("prove", "try"):
        sys.exit(__doc__)
    out, table = os.path.join(os.environ["ORBIT_MEASURE"], words_[0]), Table()
    os.makedirs(out, exist_ok=True)
    source = os.path.join(os.path.dirname(os.path.abspath(__file__)), "keys.swift")
    run("xcrun", "swiftc", "-swift-version", "5", "-O", source, "-o", TOOL, check=True)
    print(run("sw_vers").replace("\n", " "), tool("mode"), flush=True)
    time.sleep(2)
    # This Mac belongs to nobody, so it stays out of the count of active installations. And no news of a version here.
    run("defaults", "write", "local.kiyi.desktop", "Orbit.Active.Declined", "-bool", "true")
    run("defaults", "write", "local.kiyi.desktop", "Orbit.Release.Last", "-int", "999999999")
    try:
        ready, state = navigation(True), tool("state")
        for name, text in (("sees", "reading another app is allowed"), ("presses", "sending keys and clicks is allowed")):
            table.add("the Mac", text, "yes", "yes" if state.get(name) else "no", state.get(name))
        table.add("the Mac", "keyboard navigation", "on", "on" if ready else "off", ready)
        if words_[0] == "prove":
            prove(words_[1], table, out)
        else:
            install(words_[1])
            hosts(QUIET)
            typist = Typist()
            wanted = words_[2] if len(words_) > 2 else ""
            if "ways".startswith(wanted):
                go("ways", lambda card: ways(card, True, check=True), table, out, typist)
                go("typing", lambda card: typing(card, True, check=True), table, out, typist)
            for name, work in CARDS:
                if name.startswith(wanted):
                    go(name, work, table, out, typist, look=True)
            if "mouse".startswith(wanted) or "closing".startswith(wanted):
                off = navigation(False)
                table.add("the Mac", "keyboard navigation for the mouse", "off", "off" if off else "on", off)
            if "mouse".startswith(wanted):
                go("ways", lambda card: ways(card, False, check=True), table, out, typist)
                go("typing", lambda card: typing(card, False, check=True), table, out, typist)
                go("mouse", mouse, table, out)
            if "closing".startswith(wanted):
                for name, work in CLOSING:
                    go(f"closing {name}", work, table, out, typist)
    finally:
        run("pkill", "-x", "Orbit")
        run("pkill", "-x", "TextEdit")
        hosts()
        run("defaults", "delete", "-g", "AppleKeyboardUIMode")
        shutil.rmtree(FILES, ignore_errors=True)
        table.write(out)
        print("\n" + table.markdown(), flush=True)
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as file:
                file.write(f"## Keys, {words_[0]}\n\n{table.markdown()}\n")
    if table.wrong or len(table.checks) < 4:
        sys.exit(f"{len(table.wrong)} of {len(table.checks)} differ.")


if __name__ == "__main__":
    main(sys.argv[1:])
