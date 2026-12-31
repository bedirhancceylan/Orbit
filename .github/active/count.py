#!/usr/bin/env python3
"""Keeps the tiny files that Orbit's installations download once per day, week
and month, and writes the numbers that GitHub counted into the release text.
No file holds anything about a person. The only result is a number."""
import datetime as dt
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import time

REPO = os.environ["GITHUB_REPOSITORY"]
AHEAD = 60          # days that already have a file, in case a scheduled run is skipped
BATCH = 40          # GitHub allows about 80 new items per minute


def gh(*args, check=True):
    result = subprocess.run(["gh", *args], text=True, capture_output=True)
    if check and result.returncode:
        sys.exit(f"gh {' '.join(args[:3])} failed: {result.stderr.strip()[:300]}")
    return result.stdout if result.returncode == 0 else None


def names(day):
    week = day.isocalendar()
    return [f"day-{day:%Y-%m-%d}", f"week-{week[0]:04d}-{week[1]:02d}", f"month-{day:%Y-%m}"]


def tag(name):
    return "orbit-active-" + name.split("-")[1]


def assets(release):
    rows = gh("api", "--paginate", f"repos/{REPO}/releases/{release}/assets?per_page=100",
              "--jq", ".[] | [.id, .state, .name, .download_count] | @tsv")
    ready = {}
    for number, state, name, count in (row.split("\t") for row in rows.splitlines()):
        if state == "uploaded":
            ready[name] = int(count)
        else:
            # An upload that broke off leaves a name without a file. It goes, so the file can be sent again.
            gh("api", "--method", "DELETE", f"repos/{REPO}/releases/assets/{number}")
    return ready


def lead(label, current):
    """The page of another year shows the way, so an old link stays useful."""
    gh("release", "edit", label, "--repo", REPO, "--notes",
       f"Güncel sayılar · Current numbers: https://github.com/{REPO}/releases/tag/{current}")


def report(counts, today, now=None):
    def number(name):
        return "–" if name not in counts else f"{counts[name]:,}".replace(",", ".")
    days = [today - dt.timedelta(days=n) for n in range(1, 31)]
    rows = "\n".join(f"| {day:%d.%m.%Y} | {number(names(day)[0])} |" for day in days if names(day)[0] in counts)
    last = today - dt.timedelta(days=today.isoweekday())
    before = today.replace(day=1) - dt.timedelta(days=1)
    now = now or dt.datetime.now(dt.timezone.utc)
    return f"""Bu yayın bir sürüm değildir. Orbit'in o gün, o hafta ve o ay kaç kurulumda açıldığını sayar.
Orbit her dönem için bir kez, içinde yalnızca `Orbit` yazan küçük bir dosyayı ister. GitHub isteği sayar. İsteğe kişi, hesap ya da cihaz kimliği eklenmez. Ayarlar → Gizlilik bölümünden kapatılabilir.

| Dönem | Etkin kurulum |
| --- | ---: |
| Bugün, şu ana kadar | {number(names(today)[0])} |
| Dün | {number(names(days[0])[0])} |
| Bu hafta | {number(names(today)[1])} |
| Geçen hafta | {number(names(last)[1])} |
| Bu ay | {number(names(today)[2])} |
| Geçen ay | {number(names(before)[2])} |

| Gün | Etkin kurulum |
| --- | ---: |
{rows}

Son güncelleme: {now:%d.%m.%Y %H:%M} UTC · Günler, haftalar ve aylar UTC'ye göredir.

Sayı yaklaşıktır. Aynı kişinin iki bilgisayarı iki kurulum sayılır, çevrimdışı kalan kurulum o gün sayılmaz, dosyayı elle indirmek sayıyı artırır. GitHub aynı internet adresinden birkaç saniye içinde gelen istekleri bir kez sayar, bu yüzden aynı ağda aynı anda açılan kurulumlar eksik görünebilir. GitHub, her indirmede olduğu gibi isteğin geldiği IP adresini kendi sunucusunda görür, bu tabloda yalnızca sayı bulunur.

**English** · This is not a version. Orbit asks for one tiny file per day, week and month that only contains the word Orbit, and GitHub counts the requests. The request holds no person, account or device number. It can be turned off in Settings → Privacy. The number is approximate: two computers of one person count as two, a day offline is not counted and a manual download adds to it. GitHub counts requests that come from one internet address within a few seconds once, so installations that start together on one network can be missing. GitHub sees the IP address of a request on its own servers, as with every download. This table only has numbers.
"""


def main():
    today = dt.datetime.now(dt.timezone.utc).date()
    wanted = {}
    for ahead in range(-1, AHEAD + 1):
        for name in names(today + dt.timedelta(days=ahead)):
            wanted.setdefault(tag(name), set()).add(name)
    counts = {}
    current = f"orbit-active-{today.year}"
    for label in sorted(wanted, key=lambda t: (t != current, t)):
        found = gh("api", f"repos/{REPO}/releases/tags/{label}", "--jq", ".id", check=False)
        if not found:
            gh("release", "create", label, "--repo", REPO, "--prerelease", "--latest=false",
               "--title", f"Orbit · Etkin kurulum sayımı {label[-4:]}", "--notes", "Hazırlanıyor.")
            found = gh("api", f"repos/{REPO}/releases/tags/{label}", "--jq", ".id")
        release = found.strip()
        have = assets(release)
        missing = sorted(wanted[label] - have.keys())
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for name in missing:
                path = pathlib.Path(folder) / name
                path.write_text("Orbit\n")
                paths.append(str(path))
            for start in range(0, len(paths), BATCH):
                if start:
                    time.sleep(50)
                gh("release", "upload", label, *paths[start:start + BATCH], "--repo", REPO)
        counts.update(assets(release))
        if label != current:
            lead(label, current)
        print(f"{label}: {len(missing)} new files, {len(have) + len(missing)} in total")
    # January still needs the weeks and the month before it.
    before = f"orbit-active-{today.year - 1}"
    if before not in wanted:
        found = gh("api", f"repos/{REPO}/releases/tags/{before}", "--jq", ".id", check=False)
        if found:
            counts.update(assets(found.strip()))
            lead(before, current)
    text = report(counts, today)
    gh("release", "edit", current, "--repo", REPO, "--notes", text)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        pathlib.Path(summary).write_text(text)
    print(json.dumps({name: counts[name] for name in names(today) + names(today - dt.timedelta(days=1)) if name in counts}))


if __name__ == "__main__":
    main()
