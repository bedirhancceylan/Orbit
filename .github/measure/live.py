#!/usr/bin/env python3
# Follows a trial branch on one disposable Mac: builds every new commit step by step, tries it and writes the result to the commit.
import json, os, pathlib, re, shutil, subprocess, sys, time, urllib.request
repo, ref, role = os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_REF_NAME"], os.environ["ROLE"]
end, temp = float(os.environ["END"]), pathlib.Path(os.environ["RUNNER_TEMP"])
last, out = temp / "last", temp / "sheets"

def shell(command, limit=900, **more):
    started = time.time()
    try:
        p = subprocess.run(command, shell=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=limit, env={**os.environ, **more})
        code, text = p.returncode, p.stdout.decode(errors="replace")
    except subprocess.TimeoutExpired as e:
        code, text = 99, (e.stdout or b"").decode(errors="replace") + "\nstopped after %d s" % limit
    print(text[-6000:], flush=True)
    return code, text, time.time() - started

def report(sha, name, good, title, text):
    body = {"name": f"live {role} {name}", "head_sha": sha, "status": "completed", "conclusion": "success" if good else "neutral",
            "output": {"title": title[:200], "summary": title[:900], "text": text[-60000:] or "-"}}
    ask = urllib.request.Request(f"https://api.github.com/repos/{repo}/check-runs", json.dumps(body).encode(), method="POST",
                                 headers={"Authorization": "Bearer " + os.environ["GITHUB_TOKEN"], "Accept": "application/vnd.github+json"})
    for wait in (0, 3, 9):
        time.sleep(wait)
        try: return urllib.request.urlopen(ask, timeout=30).read()
        except Exception as e: print("report", e, flush=True)

def head():
    try: return subprocess.run(["git", "ls-remote", "origin", "refs/heads/" + ref], capture_output=True, text=True, timeout=40).stdout.split("\t")[0].strip()
    except Exception: return ""

known = last.read_text() if last.exists() else ""
while True:
    sha = head()
    if sha and sha != known: break
    if time.time() > end: sys.exit(0)
    time.sleep(4)
shutil.rmtree(out, ignore_errors=True)
for _ in range(3):
    if shell(f"git fetch -q --depth 1 origin {sha} && git checkout -q -f {sha} && git clean -qfd Sources Tests", 120)[0] == 0: break
last.write_text(sha)
plan = json.loads(pathlib.Path(".github/measure/live.json").read_text())
if role in plan.get("skip", []): sys.exit(0)
code, text, took = shell("swift build --build-tests --build-system native -j 3", 1500)
faults = sorted({re.sub(r"^/Users/runner/work/Orbit/Orbit/", "", l) for l in text.splitlines() if "error:" in l})
report(sha, "build", code == 0, f"build {'good' if code == 0 else 'FAILED'} {took:.0f} s", "\n".join(faults) or text[-3000:])
if code: sys.exit(0)
def tries(name, limit, pattern, **more):
    code, text, took = shell(f"bash .github/cards.sh {limit} '{pattern}'", limit + 120, **more)
    lines = [re.sub(r"/Users/runner/work/Orbit/Orbit/", "", l) for l in text.splitlines()]
    keep = [l for l in lines if re.search(r"error:|Fatal|rror Domain|crashed|unexpected signal|Executed \d+ tests|stopped after", l) and "FileIcons" not in l]
    report(sha, name, code == 0, f"{name} {'good' if code == 0 else 'FAILED'} {took:.0f} s", "\n".join(keep)[-30000:] + ("" if code == 0 else "\n----\n" + "\n".join(lines)[-12000:]))
if role == "pictures":
    for name, limit, pattern in plan.get("pictures", []): tries(name, limit, pattern, ORBIT_CARD_SHEETS=str(out))
    report(sha, "done", True, "pictures are on their way", "")
else:
    tries("tests", 700, plan.get("tests", "."))
