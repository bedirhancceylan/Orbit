#!/usr/bin/env python3
"""Tries the cards of Orbit with real key events on a disposable GitHub Mac and reads after every step
which control has the keyboard. The desk is invented, nothing is connected to an account.

keys.py prove TAG       one minute with a published release: do clicks and keys arrive at all?
keys.py try APP [NAME]  every card, or only the ones whose name begins with NAME

Writes results.md, results.tsv, steps.log and a picture after every check to $ORBIT_MEASURE.
Ends with an error if something differs, but only after the last card."""
import json
import os
import re
import shutil
import subprocess
import sys
import time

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
        self.rows.append((card, step, expected, found, bool(ok)))
        print(f"{'ok  ' if ok else 'NOT '} {card} · {step} · expected {expected} · found {found}", flush=True)

    @property
    def wrong(self):
        return [row for row in self.rows if not row[4]]

    def markdown(self):
        def cell(text):
            return str(text).replace("|", "¦").replace("\n", " ")
        lines = [f"{len(self.rows) - len(self.wrong)} of {len(self.rows)} as expected", "", "| | card | step | expected | found |", "|---|---|---|---|---|"]
        return "\n".join(lines + ["| " + " | ".join(["✓" if row[4] else "✗"] + [cell(part) for part in row[:4]]) + " |" for row in self.rows]) + "\n"

    def write(self, folder):
        with open(os.path.join(folder, "results.md"), "w", encoding="utf-8") as file:
            file.write(self.markdown())
        with open(os.path.join(folder, "results.tsv"), "w", encoding="utf-8") as file:
            for row in self.rows:
                file.write("\t".join([*(re.sub(r"\s+", " ", str(part)) for part in row[:4]), "ok" if row[4] else "not ok"]) + "\n")


class Stop(Exception):
    """The rest of a card has no meaning without this step."""


# The Mac.

def run(*command, check=False, text=None):
    return subprocess.run(command, capture_output=True, text=True, check=check, input=text).stdout


def tool(*command):
    done = subprocess.run([TOOL, *map(str, command)], capture_output=True, text=True, timeout=60)
    lines = done.stdout.strip().splitlines()
    return json.loads(lines[-1]) if lines else {}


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


# One card and what a person does with it.

def words(row):
    return (row.get("name") or "").strip()


def says(row, pattern):
    return re.search(pattern, words(row), re.I) is not None


class Card:
    def __init__(self, name, table, out):
        self.name, self.table, self.out = name, table, out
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

    def picture(self, name, whole=False):
        self.pictures += 1
        path = os.path.join(self.out, f"{re.sub(r'[^a-z0-9]+', '-', self.name.lower()).strip('-')}-{self.pictures:02d}-{re.sub(r'[^a-z0-9]+', '-', name.lower()).strip('-')[:40]}.png")
        x, y, w, h = self.box
        run("screencapture", "-x", *([] if whole else ["-R", f"{x - 12},{y - 12},{w + 24},{h + 24}"]), path)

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

    def quiet(self):
        """The empty rim at the top of every card. No control lies there, so the click only brings the card to the front."""
        self.click(self.box[0] + self.box[2] // 2, self.box[1] + 6)
        time.sleep(0.4)
        row = self.focus()
        self.note(f"click on a quiet place, the card has the keys: {row.get('key')}, keyboard on {self.tell(row)}")
        return row

    def click(self, x, y):
        tool("click", x, y, self.box[0] - 90, self.box[1] + self.box[3] // 2)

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
    shutil.rmtree(FILES, ignore_errors=True)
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
    """Without keyboard navigation no click may give a button the keyboard. Every ring of a card hangs on that."""
    def press(step, pattern, proof=None, gone=None, inside=None):
        row = card.find(pattern, ("AXButton",))
        if not row:
            raise Stop(f"{step}: no such button")
        before = card.focus()
        x, y = (row["x"] + row["w"] // 2, row["y"] + row["h"] // 2) if inside is None else (row["x"] + row["w"] + inside, row["y"] + row["h"] // 2)
        card.click(x, y)
        worked = card.wait(lambda: (not proof or card.find(proof)) and (not gone or not card.find(gone, ("AXButton",))), 3)
        time.sleep(0.5)
        after = card.focus()
        still = (after.get("role"), words(after)) == (before.get("role"), words(before)) and not words(after)
        card.table.add(card.name, step, "the click works, no control has the keyboard", ("works, " if worked else "no effect, ") + card.tell(after), worked and still)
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


def go(name, work, table, out):
    began, card = time.time(), Card(name, table, out)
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
        card.open(layout("stopwatch"), ready=START)
        card.quiet()
        card.reach(START, "Başlat")
        card.tap("Space on Başlat", "Duraklat", PAUSE)
        row = card.find(PAUSE, ("AXButton",))
        card.click(row["x"] + row["w"] // 2, row["y"] + row["h"] // 2)
        found = card.wait(lambda: card.find(RESUME), 3)
        table.add(card.name, "a click on Duraklat", "Sürdür", "Sürdür" if found else buttons(card, [START, PAUSE, RESUME]), found)
    run("curl", "-fsSL", "-o", "/tmp/orbit.zip", f"https://github.com/bedirhancceylan/Orbit/releases/download/{tag}/Orbit-macOS.zip", check=True)
    run("ditto", "-x", "-k", "/tmp/orbit.zip", "/tmp/release", check=True)
    install("/tmp/release/Orbit.app")
    hosts(QUIET)
    go("prove", work, table, out)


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
            wanted = words_[2] if len(words_) > 2 else ""
            for name, work in CARDS:
                if name.startswith(wanted):
                    go(name, work, table, out)
            if "mouse".startswith(wanted):
                off = navigation(False)
                table.add("the Mac", "keyboard navigation for the mouse", "off", "off" if off else "on", off)
                go("mouse", mouse, table, out)
    finally:
        run("pkill", "-x", "Orbit")
        hosts()
        run("defaults", "delete", "-g", "AppleKeyboardUIMode")
        shutil.rmtree(FILES, ignore_errors=True)
        table.write(out)
        print("\n" + table.markdown(), flush=True)
        if os.environ.get("GITHUB_STEP_SUMMARY"):
            with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as file:
                file.write(f"## Keys, {words_[0]}\n\n{table.markdown()}\n")
    if table.wrong or len(table.rows) < 4:
        sys.exit(f"{len(table.wrong)} of {len(table.rows)} differ.")


if __name__ == "__main__":
    main(sys.argv[1:])
