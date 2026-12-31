#!/usr/bin/env python3
"""profile.py seed FILE [quiet] | compare BEFORE AFTER [quiet]
An invented desk for the update rehearsal: a running and a paused counter, notes,
places, study history and a goal. After an update every part must still be there.
On a quiet desk nothing runs, because Orbit never interrupts a running counter
with the card about a new version."""
import json
import sys
import time

EPOCH = 978307200  # Seconds from 1970 to 2001, where Orbit's dates begin.


def seed(path, quiet):
    now = time.time() - EPOCH
    run = "0A3F3C11-5B0E-4C55-9A43-0D6B4C1C0001"
    base = {"compact": False, "locked": False, "floating": False, "finish": "Gece", "accent": "Gökyüzü", "scale": 1, "options": {}}
    timer = {"tone": "Sessiz", "length": "Bir kez"}
    items = [
        # Runs for 40 more minutes, so it is still running after the update.
        dict(base, id="0A3F3C11-5B0E-4C55-9A43-0D6B4C1C000A", kind="timer", panel=5, origin=[40, 560], label="Seminer",
             timer=dict(timer, minutes=90, activeMinutes=90, runID=run, phase={"paused": {"remaining": 2400}} if quiet else {"running": {"until": now + 2400}})),
        dict(base, id="0A3F3C11-5B0E-4C55-9A43-0D6B4C1C000B", kind="timer", panel=5, origin=[40, 372], label="Rapor", locked=True,
             timer=dict(timer, minutes=25, activeMinutes=25, runID="0A3F3C11-5B0E-4C55-9A43-0D6B4C1C0002", phase={"paused": {"remaining": 754}})),
        dict(base, id="0A3F3C11-5B0E-4C55-9A43-0D6B4C1C000C", kind="note", origin=[372, 560], label="", options={"workItems": "[\"Kütüphane kartını yenile\"]"},
             timer=dict(timer, minutes=5, activeMinutes=5, phase={"ready": {}})),
        dict(base, id="0A3F3C11-5B0E-4C55-9A43-0D6B4C1C000D", kind="reminders", panel=25, origin=[372, 220], label="",
             timer=dict(timer, minutes=5, activeMinutes=5, phase={"ready": {}})),
    ]
    sessions = []
    for number, (days, label, minutes) in enumerate([(2, "CS 301", 50), (1, "CS 310", 35), (1, "Nova", 20)]):
        start, entry = now - days * 86400 - number * 7200, f"0A3F3C11-5B0E-4C55-9A43-0D6B4C1C01{number:02d}"
        sessions += [entry, {"id": entry, "widget": items[0]["id"], "label": label, "started": start, "completed": True,
                             "spans": [{"start": start, "end": start + minutes * 60}]}]
    # The first form of the file. Orbit reads it and writes its current one.
    archive = {"version": 1, "items": items, "preferences": {"style": "Gece", "scale": 1, "hidden": False},
               "focus": {"sessions": sessions, "pots": [], "timeZone": "Europe/Istanbul", "goal": 90}}
    with open(path, "w", encoding="utf-8") as file:
        json.dump(archive, file, ensure_ascii=False)


def read(path):
    with open(path, encoding="utf-8") as file:
        data = json.load(file)
    sessions = data.get("focus", {}).get("sessions", [])
    if isinstance(sessions, list):  # A dictionary with other keys than text is stored as a list.
        sessions = dict(zip(sessions[::2], sessions[1::2]))
    return data, {row["id"]: row for row in data["items"]}, sessions


def compare(before, after, quiet):
    (old, cards, history), (new, now_cards, now_history) = read(before), read(after)
    wrong = []
    for key, card in cards.items():
        other = now_cards.get(key)
        if other is None:
            wrong.append(f"card {card['kind']} is gone")
            continue
        for name in ("kind", "panel", "origin", "locked", "label", "scale", "finish"):
            if card.get(name) != other.get(name):
                wrong.append(f"{card['kind']} {name}: {card.get(name)} became {other.get(name)}")
        for name, text in card.get("options", {}).items():
            if other.get("options", {}).get(name) != text:
                wrong.append(f"{card['kind']} option {name}: {text!r} became {other.get('options', {}).get(name)!r}")
        phase, other_phase = card["timer"]["phase"], other["timer"]["phase"]
        if "running" in phase and "running" in other_phase:
            if abs(phase["running"]["until"] - other_phase["running"]["until"]) > 1:
                wrong.append(f"the end of the running counter moved by {other_phase['running']['until'] - phase['running']['until']:.1f} s")
        elif phase != other_phase:
            wrong.append(f"counter {phase} became {other_phase}")
        if card["timer"].get("runID") != other["timer"].get("runID"):
            wrong.append("a counter lost its session")
    for key, entry in history.items():
        if now_history.get(key) is None:
            wrong.append(f"session {entry['label']} is gone")
        elif [entry["label"], entry["spans"]] != [now_history[key]["label"], now_history[key]["spans"]]:
            wrong.append(f"session {entry['label']} changed")
    for name in ("goal", "timeZone"):
        if old["focus"].get(name) != new["focus"].get(name):
            wrong.append(f"{name}: {old['focus'].get(name)} became {new['focus'].get(name)}")
    running = sum("running" in row["timer"]["phase"] for row in cards.values())
    print(f"{len(cards)} cards, {running} running, {len(history)} sessions before; {len(now_cards)} cards, {len(now_history)} sessions after")
    print("\n".join("CHANGED " + line for line in wrong) or "SAME cards, places, notes, counters, history and goal")
    return 1 if wrong or not cards or bool(running) == quiet or not history else 0


if __name__ == "__main__":
    quiet = sys.argv[-1] == "quiet"
    words = sys.argv[1:-1] if quiet else sys.argv[1:]
    if words[:1] == ["seed"] and len(words) == 2:
        seed(words[1], quiet)
    elif words[:1] == ["compare"] and len(words) == 3:
        sys.exit(compare(words[1], words[2], quiet))
    else:
        sys.exit(__doc__)
