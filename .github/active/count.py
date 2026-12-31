#!/usr/bin/env python3
"""Keeps the empty files that Orbit's installations download once per day, week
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
    rows = gh("api", "--paginate", f"repos/{REPO}/releases/{release}/assets?per_page=100", "--jq", ".[] | [.name, .download_count] | @tsv")
    return {name: int(count) for name, count in (row.split("\t") for row in rows.splitlines())}


def report(counts, today, now=None):
    def number(name):
        return "–" if name not in counts else f"{counts[name]:,}".replace(",", ".")
    days = [today - dt.timedelta(days=n) for n in range(1, 31)]
    rows = "\n".join(f"| {day:%d.%m.%Y} | {number(names(day)[0])} |" for day in days if names(day)[0] in counts)
    last = today - dt.timedelta(days=today.isoweekday())
    before = today.replace(day=1) - dt.timedelta(days=1)
    now = now or dt.datetime.now(dt.timezone.utc)
    return f"""Bu yayın bir sürüm değildir. Orbit'in o gün, o hafta ve o ay kaç kurulumda açıldığını sayar.
Orbit her dönem için bir kez boş bir dosyayı ister, GitHub isteği sayar. Dosyaya veya isteğe kişi, hesap ya da cihaz kimliği eklenmez. Ayarlar → Gizlilik bölümünden kapatılabilir.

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

Sayı yaklaşıktır. Aynı kişinin iki bilgisayarı iki kurulum sayılır, çevrimdışı kalan kurulum o gün sayılmaz, dosyayı elle indirmek sayıyı artırır. GitHub, her indirmede olduğu gibi isteğin geldiği IP adresini kendi sunucusunda görür, bu tabloda yalnızca sayı bulunur.

**English** · This is not a version. Orbit asks for one empty file per day, week and month, and GitHub counts the requests. The request holds no person, account or device number. It can be turned off in Settings → Privacy.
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
        print(f"{label}: {len(missing)} new files, {len(have) + len(missing)} in total")
    # January still needs the weeks and the month before it.
    before = f"orbit-active-{today.year - 1}"
    if before not in wanted:
        found = gh("api", f"repos/{REPO}/releases/tags/{before}", "--jq", ".id", check=False)
        if found:
            counts.update(assets(found.strip()))
    text = report(counts, today)
    gh("release", "edit", current, "--repo", REPO, "--notes", text)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        pathlib.Path(summary).write_text(text)
    print(json.dumps({name: counts[name] for name in names(today) + names(today - dt.timedelta(days=1)) if name in counts}))


if __name__ == "__main__":
    main()
