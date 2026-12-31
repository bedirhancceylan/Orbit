#!/usr/bin/env python3
"""Runs count.py against an invented GitHub. No network and no real release."""
import datetime as dt
import importlib.util
import os
from pathlib import Path

os.environ["GITHUB_REPOSITORY"] = "owner/Orbit"
os.environ.pop("GITHUB_STEP_SUMMARY", None)
spec = importlib.util.spec_from_file_location("count", Path(__file__).with_name("count.py"))
count = importlib.util.module_from_spec(spec)
spec.loader.exec_module(count)


class GitHub:
    def __init__(self):
        self.releases, self.uploads, self.waits, self.broken = {}, [], 0, set()

    def __call__(self, *args, check=True):
        if args[:2] == ("release", "create"):
            assert "--prerelease" in args and "--latest=false" in args, "a count must never become the latest version"
            self.releases[args[2]] = {"id": str(len(self.releases) + 1), "assets": {}, "notes": ""}
            return ""
        if args[:2] == ("release", "upload"):
            files = args[3:args.index("--repo")]
            assert 0 < len(files) <= count.BATCH and "--clobber" not in args, "a number must never be replaced"
            for path in map(Path, files):
                assert path.name not in self.releases[args[2]]["assets"], path.name
                assert path.stat().st_size < 16
                self.releases[args[2]]["assets"][path.name] = 0
            self.uploads.append(len(files))
            return ""
        if args[:2] == ("release", "edit"):
            self.releases[args[2]]["notes"] = args[args.index("--notes") + 1]
            return ""
        path = next(part for part in args if part.startswith("repos/"))
        if "/releases/tags/" in path:
            release = self.releases.get(path.rsplit("/", 1)[1])
            return release["id"] + "\n" if release else None
        if "DELETE" in args:
            name = path.rsplit("/", 1)[1]
            assert name in self.broken, "only a broken upload is deleted"
            self.broken.discard(name)
            for release in self.releases.values():
                release["assets"].pop(name, None)
            return ""
        number = path.split("/releases/")[1].split("/")[0]
        release = next(row for row in self.releases.values() if row["id"] == number)
        # The name stands in for the number of the file.
        return "".join(f"{name}\t{'starter' if name in self.broken else 'uploaded'}\t{name}\t{value}\n" for name, value in release["assets"].items())


class Clock(dt.datetime):
    moment = None

    @classmethod
    def now(cls, tz=None):
        return cls.moment


def run(github, day):
    Clock.moment = dt.datetime(*day, 1, 37, tzinfo=dt.timezone.utc)
    count.gh = github
    count.dt.datetime = Clock
    count.time.sleep = lambda seconds: setattr(github, "waits", github.waits + 1)
    count.main()


def main():
    # Python and the app agree on the names, also around the turn of the year.
    assert count.names(dt.date(2026, 12, 30)) == ["day-2026-12-30", "week-2026-53", "month-2026-12"]
    assert count.names(dt.date(2027, 1, 2)) == ["day-2027-01-02", "week-2026-53", "month-2027-01"]
    assert count.tag("week-2026-53") == "orbit-active-2026" and count.tag("day-2027-01-01") == "orbit-active-2027"

    github = GitHub()
    run(github, (2026, 12, 31))
    old, new = github.releases["orbit-active-2026"]["assets"], github.releases["orbit-active-2027"]["assets"]
    assert {"day-2026-12-30", "day-2026-12-31", "week-2026-53", "month-2026-12"} == set(old)
    assert "day-2027-03-01" in new and "day-2027-03-02" not in new and "week-2027-01" in new and "month-2027-03" in new
    assert sum(github.uploads) == len(old) + len(new)
    files = sum(github.uploads)

    # A second run adds nothing and never touches a number.
    old.update({"day-2026-12-30": 7, "day-2026-12-31": 12, "week-2026-53": 1234, "month-2026-12": 2045})
    run(github, (2026, 12, 31))
    assert sum(github.uploads) == files
    notes = github.releases["orbit-active-2026"]["notes"]
    for row in ("| Bugün, şu ana kadar | 12 |", "| Dün | 7 |", "| Bu hafta | 1.234 |", "| Bu ay | 2.045 |", "| Geçen hafta | – |", "| 30.12.2026 | 7 |"):
        assert row in notes, row

    # A file whose upload broke off is sent once more, all others stay.
    assert "releases/tag/orbit-active-2026" in github.releases["orbit-active-2027"]["notes"], "the page of the next year leads here"
    github.broken.add("month-2027-02")
    run(github, (2026, 12, 31))
    assert github.uploads[-1] == 1 and not github.broken and new["month-2027-02"] == 0 and old["day-2026-12-31"] == 12

    # January still shows the last week and month of the old year.
    new.update({"day-2027-01-01": 9})
    run(github, (2027, 1, 2))
    notes = github.releases["orbit-active-2027"]["notes"]
    for row in ("| Dün | 9 |", "| Bu hafta | 1.234 |", "| Geçen ay | 2.045 |", "| 31.12.2026 | 12 |"):
        assert row in notes, row
    assert "day-2027-03-03" in new
    assert "releases/tag/orbit-active-2027" in github.releases["orbit-active-2026"]["notes"], "an old link leads to the new page"
    run(github, (2027, 6, 1))
    assert "releases/tag/orbit-active-2027" in github.releases["orbit-active-2026"]["notes"]

    # Sixty days without a run still leave a file for every day.
    assert all(f"day-{dt.date(2027, 1, 2) + dt.timedelta(days=n):%Y-%m-%d}" in new for n in range(count.AHEAD + 1))
    print("Active count · invented GitHub, turn of the year, second run and report passed")


if __name__ == "__main__":
    main()
