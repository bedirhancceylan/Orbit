"""Private local delivery and GitHub main updater. Checks never open the working tree."""
import contextlib
import datetime
import fcntl
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import uuid

REF = "refs/heads/main"
LABEL = "local.kiyi.desktop.developer-update"
HOME = Path.home()
BASE = HOME / "Library/Application Support/Orbit Developer Update"
INSTALLED = BASE / "Orbit Developer Update.app"
PLIST = HOME / "Library/LaunchAgents" / (LABEL + ".plist")
TARGET = Path("/Applications/Orbit.app")
RES = Path(__file__).resolve().parent
REMOTE = (RES / "remote.txt").read_text().strip() if (RES / "remote.txt").is_file() else None
BUNDLE = RES.parent.parent
BIN = RES.parent / "MacOS"
BUSY = BIN / "OrbitBusy"
UPDATE = BIN / "Update"
ENV = dict(PATH="/usr/bin:/bin:/usr/sbin:/sbin", HOME=str(HOME), LANG="en_US.UTF-8",
           GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null",
           GIT_TERMINAL_PROMPT="0", GIT_ALLOW_PROTOCOL="https")
JOURNAL = BASE / "installation-transaction.json"
STATE = BASE / "state.json"
DOMAIN = "gui/" + str(os.getuid())
PAUSE = "Oturum devam ediyor, duraklatılmış veya kayıt henüz hazır değil. Yeniden denenecek."


class Problem(Exception):
    """Only these messages, never raw subprocess output, go to notifications."""


class Pending(Problem):
    pass


def atomic(path, data):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as tmp:
        tmp.write(data.encode() if isinstance(data, str) else data)
        tmp.flush()
        os.fsync(tmp.fileno())
    try:
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def status(message, notify=False):
    path = BASE / "status.txt"
    stamp = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
    previous = path.read_text().partition("\n")[2] if path.is_file() else ""
    if message != previous:
        if notify:
            atomic(BASE / "notification.txt", message)
        else:
            (BASE / "notification.txt").unlink(missing_ok=True)
    atomic(path, stamp + "\n" + message)


def run(*args, cwd=None, env=None, timeout=60, allowed=(0,), error="Denetim başarısız.", log=None):
    with subprocess.Popen(args, cwd=cwd, env=env or ENV, stdin=subprocess.DEVNULL,
                          stdout=log or subprocess.PIPE, stderr=subprocess.STDOUT,
                          start_new_session=True) as child:
        try:
            output = child.communicate(timeout=timeout)[0]
        except subprocess.TimeoutExpired:
            # Signal only this helper's private process group, never Orbit.
            os.killpg(child.pid, signal.SIGKILL)
            child.wait()
            raise Problem(error + " Süre doldu.")
        if child.returncode not in allowed:
            raise Problem(error)
        return child.returncode, output


def sha(value):
    if not isinstance(value, str) or not re.fullmatch("[a-f0-9]{40}", value):
        raise Problem("Commit SHA doğrulanamadı.")
    return value


def github_origin(value):
    # Setup records only the project HTTPS URL in the signed helper. Never
    # carry Git userinfo, config, a query string or credentials into the job.
    match = re.fullmatch(r"(?:https://github\.com/|git@github\.com:)([a-zA-Z0-9-]+)/Orbit(?:\.git)?", value)
    if not match:
        raise Problem("Orbit için GitHub origin adresi doğrulanamadı.")
    return "https://github.com/" + match[1] + "/Orbit.git"


def remote_head():
    _, response = run("/usr/bin/git", "-c", "http.followRedirects=false",
                      "ls-remote", "--exit-code", "--refs", REMOTE, REF, timeout=25,
                      error="GitHub main okunamadı. Bağlantı kurulunca yeniden denenecek.")
    match = re.fullmatch(rb"([0-9a-f]{40})\trefs/heads/main\n", response)
    if not match:
        raise Problem("GitHub beklenen main referansını döndürmedi.")
    return sha(match[1].decode())


def digest(value):
    if not isinstance(value, str) or not re.fullmatch("[a-f0-9]{64}", value):
        raise Problem("Paket özeti geçersiz.")
    return value


def source_id(root):
    # Match Git's blob identifiers without writing objects or accessing the index.
    entries = {}
    for name in ("Sources", "Resources"):
        parent = root / name
        if not parent.is_dir() or parent.is_symlink():
            raise Problem("Kaynak klasörü eksik.")
        for path in parent.rglob("*"):
            if path.is_symlink():
                raise Problem("Bağlantı içeren kaynak ağacı kullanılamaz.")
            key = path.relative_to(root).as_posix()
            if path.is_file() and source_file(key):
                data = path.read_bytes()
                entries[key] = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
    return source_hash(entries)


def source_file(key):
    return key.endswith(".swift") or key in ("Resources/Info.plist", "Resources/ReadMe.txt")


def source_hash(entries):
    return hashlib.sha256(json.dumps(entries, sort_keys=True).encode()).hexdigest()


def includes_local(git, commit, local):
    # A working tree may contain code which HEAD has never contained. Only
    # advance past it when that exact source has entered main's ancestry.
    base, wanted = sha(local["base"]), digest(local["source"])
    run(*git, "merge-base", "--is-ancestor", base, commit,
        error="Yerel sürümün dayandığı commit henüz main geçmişinde yok.")
    def matches(rev):
        listing = run(*git, "ls-tree", "-rz", rev, "--", "Sources", "Resources")[1]
        entries = {}
        for line in listing.split(b"\0"):
            if not line:
                continue
            header, name = line.split(b"\t", 1)
            key = name.decode()
            if source_file(key):
                if header.split()[0] not in (b"100644", b"100755"):
                    return False
                entries[key] = header.split()[-1].decode()
        return source_hash(entries) == wanted
    if matches(commit):
        return True
    if matches(base):
        return False
    history = run(*git, "rev-list", "--ancestry-path", "--first-parent", base + ".." + commit,
                  "--", "Sources", "Resources")[1].decode().splitlines()
    if any(matches(sha(rev)) for rev in history if rev != commit):
        return False
    raise Pending("Yerel değişiklikler main geçmişinde henüz doğrulanmadı. Yerel sürüm korundu.")


def file_digest(path):
    # The universal executable can be much larger than the helper itself.
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for block in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(block)
    return digest.digest()


def package_id(app, info):
    # Ad hoc signing seals Info.plist into the executable. Compare the
    # unsigned payload of a *temporary copy*, including all app resources.
    values = dict(info)
    for key in ("OrbitDeveloperCommit", "OrbitDeveloperHandoff"):
        values.pop(key, None)
    h = hashlib.sha256(plistlib.dumps(values, sort_keys=True))
    with tempfile.TemporaryDirectory() as tmp:
        binary = Path(tmp) / "Orbit"
        shutil.copyfile(app / "Contents/MacOS/Orbit", binary)
        run("/usr/bin/codesign", "--remove-signature", binary)
        h.update(file_digest(binary))
    for name in ("Orbit.icns", "Beni Oku.txt"):
        h.update(file_digest(app / "Contents/Resources" / name))
    return h.hexdigest()


def workspace():
    root = Path.cwd().resolve()
    if not (root / ".git").exists() or not (root / "Scripts/DeveloperUpdate/local.py").is_file():
        raise Problem("Orbit çalışma ağacının kökünü kullan.")
    info = root.stat()
    return dict(path=str(root), device=info.st_dev, inode=info.st_ino)


def read_json(path):
    if path.is_symlink():
        raise Problem("Bağlantı içeren güncelleme kaydı kullanılamaz.")
    if not path.exists():
        return {}
    data = json.loads(path.read_text())
    if not isinstance(data, dict) or not data:
        raise Problem("Güncelleme kaydı geçersiz.")
    return data


@contextlib.contextmanager
def queue_lock():
    # Never hold this during a network request, compilation or a busy wait.
    fd = os.open(BASE / "delivery.lock", os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        os.close(fd)


def pending():
    item = read_json(BASE / "pending.json")
    if item:
        digest(item["id"])
        digest(item["slot"])
        sha(item["base"])
        digest(item["source"])
    return item


def queued_app(item):
    return BASE / ("local-" + digest(item["slot"]) + ".app")


def require_idle(label):
    if run(BUSY, allowed=(0, 75), error="Oturum kontrolü çalışmadı.")[0] == 75:
        raise Pending(label + " bekliyor. " + PAUSE)


def apply_local(item, current, previous):
    key = item["id"]
    label = "yerel paket " + key[:12]
    # After a successful swap the process could exit before committing state.
    # A valid, already installed matching bundle is the durable receipt.
    installed = current.get("OrbitDeveloperHandoff") == "1" and package_id(TARGET, current) == key
    if not installed:
        require_idle(label)
    with tempfile.TemporaryDirectory(prefix="orbit-local-") as tmp:
        work = Path(tmp).resolve()
        app = work / "dist/Orbit.app"
        if not installed:
            app.parent.mkdir()
            with queue_lock():
                if pending() != item:
                    raise Pending("Daha yeni bir yerel paket geldi.")
                run("/usr/bin/ditto", "--norsrc", "--noextattr", queued_app(item), app)
            candidate = validate(app, require_handoff=True)
            if candidate.get("OrbitDeveloperCommit") or package_id(app, candidate) != key:
                raise Problem("Kuyruktaki yerel paket doğrulanamadı.")
            if current.get("OrbitServiceURL") != candidate.get("OrbitServiceURL"):
                raise Problem("Hesap sunucusu değişti. Kurulum durduruldu.")
        with queue_lock():
            if pending() != item or validate(TARGET) != current:
                raise Pending("Yeni bir paket geldi. Yeniden denetlenecek.")
            if not installed:
                transaction(work)
            result = validate(TARGET, require_handoff=True)
            if package_id(TARGET, result) != key:
                raise Problem("Kurulu Orbit yerel paketle eşleşmedi.")
            atomic(STATE, json.dumps(dict(commit=previous, remote=False, local=item, delivered=key)))
            (BASE / "pending.json").unlink()
            shutil.rmtree(queued_app(item), ignore_errors=True)
    status("Orbit güncel · " + label, notify=not installed)


def fetch_history(work, commit, previous, metadata=False):
    # No shell, credential helpers, user Git config, hooks or submodule checkout.
    repo = work / "objects.git"
    git = ["/usr/bin/git", "-c", "core.hooksPath=/dev/null", "-c", "http.followRedirects=false",
           "-c", "fetch.fsckObjects=true", "-c", "core.autocrlf=false"]
    run(*git, "init", "--bare", "--template=", repo)
    git += ["--git-dir", repo]
    options = ["--filter=blob:none"] if metadata else []
    run(*git, "fetch", "--no-tags", "--no-recurse-submodules", *options, REMOTE, REF,
        timeout=180, error="GitHub indirmesi doğrulanamadı.")
    if run(*git, "rev-parse", "FETCH_HEAD^{commit}")[1].strip().decode() != sha(commit):
        raise Pending("İndirme sırasında main değişti. Yeni sürüm yeniden denetlenecek.")
    run(*git, "merge-base", "--is-ancestor", sha(previous), commit,
        error="main geçmişi değişmiş. Otomatik geri sürüm kurulmadı.")
    return git


def reconcile(state, current, commit, previous):
    # Comparing Git trees neither builds nor touches Orbit. Cache a different
    # tree even when a timer prevents a build for several consecutive checks.
    if state.get("inspected") == commit:
        if state.get("blocked"):
            raise Pending("Yerel değişiklikler henüz main geçmişinde yok. Yerel sürüm korundu.")
        return False
    with tempfile.TemporaryDirectory(prefix="orbit-history-") as folder:
        git = fetch_history(Path(folder).resolve(), commit, previous, metadata=True)
        try:
            same = includes_local(git, commit, state["local"])
        except Pending:
            atomic(STATE, json.dumps(dict(state, inspected=commit, blocked=True)))
            raise
    if not same:
        atomic(STATE, json.dumps(dict(state, inspected=commit, blocked=False)))
        return False
    if remote_head() != commit:
        raise Pending("Denetim sırasında main değişti.")
    with queue_lock():
        latest = validate(TARGET, require_handoff=True)
        if pending() or latest != current or package_id(TARGET, latest) != state["local"]["id"]:
            raise Pending("Yerel sürüm değişti.")
        atomic(STATE, json.dumps(dict(commit=commit, remote=False, local=state["local"],
                                      delivered=state["delivered"])))
    status("Yerel sürüm main ile eşleşiyor · " + commit[:8])
    return True


def checkout(work, commit, previous):
    git = fetch_history(work, commit, previous)
    tree = work / "source"
    tree.mkdir()
    paths = ("Sources", "Resources", "Tests")
    listing = run(*git, "ls-tree", "-rz", commit, "--", *paths)[1]
    for entry in listing.rstrip(b"\0").split(b"\0"):
        if not re.fullmatch(rb"100(?:644|755) blob [0-9a-f]{40}\t(?:Sources|Resources|Tests)/[A-Za-z0-9_./ -]+", entry):
            raise Problem("Kaynak ağacında izin verilmeyen dosya veya bağlantı var.")
    run(*git, "--work-tree", tree, "checkout", commit, "--", *paths, cwd=work)
    # Never execute a downloaded shell script or package manifest.
    shutil.copytree(RES / "Tools", tree, dirs_exist_ok=True)
    if not (tree / "Sources/Desk/Desktop/DeveloperHandoff.swift").is_file():
        raise Problem("main henüz güvenli oturum devrini içermiyor. Yerel sürüm korundu.")
    return tree


def validate(app, commit=None, *, require_handoff=False):
    run("/usr/bin/codesign", "--verify", "--deep", "--strict", app,
        error="Orbit paketinin imzası geçersiz.")
    details = run("/usr/bin/codesign", "-dv", app)[1]
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    if (app.is_symlink() or app.stat().st_uid != os.getuid() or b"Signature=adhoc" not in details
            or info.get("CFBundleIdentifier") != "local.kiyi.desktop"
            or info.get("CFBundleExecutable") != "Orbit"
            or (commit is not None and info.get("OrbitDeveloperCommit") != sha(commit))):
        raise Problem("Yalnızca bu kullanıcıya ait yerel Orbit paketi güncellenebilir.")
    if require_handoff and info.get("OrbitDeveloperHandoff") != "1":
        raise Problem("Yeni paket güvenli oturum devrini desteklemiyor.")
    for arch in ("arm64", "x86_64"):
        run("/usr/bin/xcrun", "lipo", "-verify_arch", arch, app / "Contents/MacOS/Orbit",
            error=f"Orbit paketinde {arch} doğrulanamadı.")
    return info


def build(work, commit, previous, service):
    tree = checkout(work, commit, previous)
    home, tmp = work / "home", work / "tmp"
    home.mkdir()
    tmp.mkdir()
    env = dict(ENV, HOME=str(home), CFFIXED_USER_HOME=str(home), TMPDIR=str(tmp),
               CLANG_MODULE_CACHE_PATH=str(work / "modules"), ORBIT_DEVELOPER_SHA=commit)
    if service:
        env["ORBIT_SERVICE_URL"] = service
    # Run regression tests against this exact source. No user profile or live services.
    failures = "Derleme veya test başarısız. Kurulu sürüm korundu. Ayrıntılar build.log içinde."
    with (BASE / "build.log").open("wb") as log:
        run("/usr/bin/swift", "test", "-j", "3", "--filter",
            "CountdownTests|FinderIconsTests|FreePlacementTests|DeveloperHandoffTests",
            cwd=tree, env=env, timeout=900, log=log, error=failures)
        results = (BASE / "build.log").read_bytes()
        for case in (b"CountdownTests", b"FinderIconsTests", b"FreePlacementTests", b"DeveloperHandoffTests"):
            if not re.search(rb"Test Suite '[^']*" + case + rb"' passed", results):
                raise Problem(failures)
        run("/bin/bash", "Scripts/build.sh", "--developer", cwd=tree, env=env,
            timeout=1200, log=log, error=failures)
    stage = work / "dist"
    stage.mkdir()
    (tree / ".build/Developer/Orbit.app").rename(stage / "Orbit.app")


def local_build(work):
    run("/usr/bin/ditto", "-x", "-k", RES / "local.zip", work / "dist",
        error="İlk yerel paket açılamadı.")


def transaction(work, recover=False):
    mode = "--recover-developer" if recover else "--developer"
    code, _ = run(UPDATE, mode, BUSY, BASE, cwd=work, timeout=180, allowed=(0, 75, 76),
                  error="Kurulum tamamlanmadı. Günlük varsa önce kurtarma yapılacak.")
    if code == 75:
        raise Pending("Orbit kullanımda veya kayıt henüz hazır değil. Güncelleme ertelendi.")
    if code == 76:
        raise Pending("Kesilen kurulumdan önceki Orbit sürümüne dönüldü.")


def check():
    if JOURNAL.exists():
        transaction(BASE, recover=True)
    initial = sha((RES / "baseline.txt").read_text().strip())
    state = read_json(STATE)
    previous = sha(state.get("commit", initial))
    current = validate(TARGET)
    if not state and current.get("OrbitDeveloperCommit"):
        previous = sha(current["OrbitDeveloperCommit"])
        state = {"commit": previous, "remote": True}
        atomic(STATE, json.dumps(state))
    item = pending()
    if item:
        return apply_local(item, current, previous)
    if (BASE / "worktree.json").exists() and not state.get("delivered"):
        raise Pending("İlk doğrulanmış yerel paket bekleniyor.")
    if state.get("remote") and current.get("OrbitDeveloperCommit") != previous:
        raise Problem("Kurulu paket dışarıdan değişti. Otomatik değiştirme durduruldu.")
    if state.get("local") and (current.get("OrbitDeveloperHandoff") != "1"
                               or package_id(TARGET, current) != state["local"]["id"]):
        raise Problem("Kurulu yerel paket değişti. Otomatik değiştirme durduruldu.")
    seed = not state
    commit = initial if seed else remote_head()
    label = "yerel geliştirme sürümü" if seed else commit[:8]
    if not seed and commit == previous:
        status("Güncel · " + ("yerel sürüm · temel " if not current.get("OrbitDeveloperCommit") else "") + label)
        return
    if state.get("failed") == commit and time.time() < state.get("retry", 0):
        raise Pending(label + " için son deneme başarısız. Bir saat içinde tekrar denenecek.")
    try:
        if state.get("local") and reconcile(state, current, commit, previous):
            return
        require_idle(label)
        if pending():
            raise Pending("Yeni bir yerel paket geldi.")
        status(label + " hazırlanıyor.")
        with tempfile.TemporaryDirectory(prefix="orbit-build-") as folder:
            work = Path(folder).resolve()
            service = current.get("OrbitServiceURL")
            if seed:
                local_build(work)
            else:
                build(work, commit, previous, service)
            app = work / "dist/Orbit.app"
            candidate = validate(app, None if seed else commit, require_handoff=True)
            if service != candidate.get("OrbitServiceURL"):
                raise Problem("Hesap sunucusu değişti. Kurulum durduruldu.")
            if not seed and remote_head() != commit:
                raise Pending("Derleme sırasında main değişti. En yeni commit beklenecek.")
            with queue_lock():
                if pending() or validate(TARGET) != current:
                    raise Pending("Daha yeni bir yerel paket geldi veya kurulu paket değişti.")
                transaction(work)
                result = dict(commit=commit, remote=not seed)
                if state.get("delivered"):
                    result["delivered"] = state["delivered"]
                atomic(STATE, json.dumps(result))
    except Pending:
        raise
    except Problem:
        if not seed:
            atomic(STATE, json.dumps(dict(state, failed=commit, retry=int(time.time()) + 3600)))
        raise
    status("Orbit güncellendi · " + label, notify=True)


def job():
    return dict(Label=LABEL, ProgramArguments=[str(INSTALLED / "Contents/MacOS/Agent"), "--check"],
                RunAtLoad=True, StartInterval=600, WatchPaths=[str(BASE / "pending.json")], ProcessType="Background", Nice=10,
                LimitLoadToSessionType="Aqua", LowPriorityIO=True, Umask=0o077)


def verify(bundle):
    run("/usr/bin/codesign", "--verify", "--deep", "--strict", bundle,
        error="Yardımcı uygulamanın imzası geçersiz.")
    run(bundle / "Contents/MacOS/OrbitBusy", "--self-test", error="Oturum denetimi başarısız.")


def verify_setup():
    verify(BUNDLE)
    if not REMOTE or github_origin(REMOTE) != REMOTE:
        raise Problem("Yardımcı uygulamada geçerli bir proje adresi yok.")
    base = sha((RES / "baseline.txt").read_text().strip())
    source = digest((RES / "seed-source.txt").read_text().strip())
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp).resolve()
        local_build(work)
        app = work / "dist/Orbit.app"
        info = validate(app, require_handoff=True)
        (work / "job.plist").write_bytes(plistlib.dumps(job()))
        run("/usr/bin/plutil", "-lint", work / "job.plist")
        run(UPDATE, "--check", cwd=work, error="Kurulu Orbit bu paketle güncellenemiyor.")
        return dict(base=base, source=source, id=package_id(app, info))


def setup(register=False):
    seed = verify_setup()
    registration = BASE / "worktree.json"
    prior = read_json(registration)
    if register:
        root = workspace()
        if prior and prior.get("root") != root:
            raise Problem("Başka bir çalışma ağacı kayıtlı.")
    if JOURNAL.exists():
        raise Problem("Yarım kalmış kurulum var. Önce mevcut yardımcı kurtarma yapmalı.")
    if not os.access(TARGET.parent, os.W_OK):
        raise Problem("Uygulamalar klasörüne yazma izni yok. Yönetici izni istenmedi.")
    PLIST.parent.mkdir(mode=0o700, exist_ok=True)
    if PLIST.is_symlink() or INSTALLED.is_symlink() or PLIST.parent.is_symlink():
        raise Problem("Bağlantı içeren kurulum yolu kullanılamaz.")
    if INSTALLED.exists():
        info = plistlib.loads((INSTALLED / "Contents/Info.plist").read_bytes())
        if info.get("CFBundleIdentifier") != LABEL:
            raise Problem("Kurulum konumunda başka bir uygulama var.")
    data = PLIST.read_bytes() if PLIST.exists() else None
    if data and plistlib.loads(data).get("ProgramArguments") != job()["ProgramArguments"]:
        raise Problem("Aynı kimlikte farklı bir görev var.")
    ctl = "/bin/launchctl"
    service = DOMAIN + "/" + LABEL
    loaded = run(ctl, "print", service, allowed=(0, 3, 113))[0] == 0
    if loaded and not data:
        raise Problem("Başka bir güncelleme görevi etkin.")
    with tempfile.TemporaryDirectory(dir=BASE) as tmp:
        new = Path(tmp) / "stage.app"
        run("/usr/bin/ditto", BUNDLE, new)
        verify(new)
        old = BASE / ("previous-" + uuid.uuid4().hex + ".app")
        if loaded:
            run(ctl, "bootout", service, error="Önceki görev durdurulamadı.")
        try:
            if INSTALLED.exists():
                INSTALLED.rename(old)
            new.rename(INSTALLED)
            atomic(PLIST, plistlib.dumps(job()))
            if register:
                atomic(registration, json.dumps(dict(root=root, seed=seed)))
            run(ctl, "bootstrap", DOMAIN, PLIST, error="Görev yüklenemedi. Arka plan öğelerini kontrol et.")
            run(ctl, "print", service, error="Güncelleme görevi doğrulanamadı.")
        except Exception:
            run(ctl, "bootout", service, allowed=(0, 3, 113))
            if register:
                if prior:
                    atomic(registration, json.dumps(prior))
                else:
                    registration.unlink(missing_ok=True)
            if not new.exists():
                INSTALLED.rename(new)
            if old.exists():
                old.rename(INSTALLED)
            if data is None:
                PLIST.unlink(missing_ok=True)
            else:
                atomic(PLIST, data)
                if loaded:
                    run(ctl, "bootstrap", DOMAIN, PLIST)
            raise
    (BASE / "setup-error.txt").unlink(missing_ok=True)


def private_base():
    info = BASE.lstat()
    if BASE.is_symlink() or info.st_uid != os.getuid() or info.st_mode & 0o077:
        raise Problem("Güncelleme dizini kullanıcıya özel olmalı.")


@contextlib.contextmanager
def exclusive():
    BASE.mkdir(mode=0o700, parents=True, exist_ok=True)
    private_base()
    fd = os.open(BASE / "runner.lock", os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o600)
    try:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise Pending("Başka bir denetim çalışıyor.")
        yield
    finally:
        os.close(fd)


def main(action):
    os.umask(0o077)
    if os.getuid() == 0:
        return 64
    if action == "verify":
        verify_setup()
        return 0
    if action == "source-id":
        print(source_id(Path.cwd()))
        return 0
    if action == "origin":
        print(github_origin(run("/usr/bin/git", "config", "--local", "--get", "remote.origin.url")[1].decode().strip()))
        return 0
    if action not in ("check", "setup", "setup-local") or (action == "check" and BUNDLE != INSTALLED):
        return 64
    try:
        with exclusive():
            try:
                if action != "check":
                    with queue_lock():
                        setup(register=action == "setup-local")
                else:
                    before = pending()
                    try:
                        check()
                    except Problem:
                        if not pending() or pending() == before or JOURNAL.exists():
                            raise
                    # kickstart does not interrupt an existing main check.
                    after = pending()
                    if after and after != before and not JOURNAL.exists():
                        check()
                return 0
            except (OSError, KeyError, ValueError, plistlib.InvalidFileException, Problem) as exc:
                reason = str(exc) if isinstance(exc, Problem) else "Dosya, araç veya izin hatası. Güncelleme tamamlanmadı."
                if action != "check":
                    atomic(BASE / "setup-error.txt", reason)
                else:
                    status(reason, notify="GitHub main okunamadı" not in reason)
                print(reason, file=sys.stderr)
                return 1
    except Pending:
        return 75


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]) if len(sys.argv) == 2 else 64)
