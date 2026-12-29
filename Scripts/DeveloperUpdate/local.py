"""Opt-in producer. Only this foreground tool needs access to the worktree."""
import json
import os
from pathlib import Path
import plistlib
import shutil
import secrets
import sys
import tempfile

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import runner as u


def registered():
    path = u.BASE / "worktree.json"
    if not path.exists():
        return None
    u.private_base()
    record = u.read_json(path)
    if record["root"]["path"] != str(Path.cwd().resolve()) or record["root"] != u.workspace():
        return None
    return record


def snapshot():
    base = u.sha(u.run("/usr/bin/git", "rev-parse", "--verify", "HEAD")[1].decode().strip())
    return dict(base=base, source=u.source_id(Path.cwd()))


def check_dist():
    # Re-verify the published paths, including the read-only DMG comparison.
    # A successful staging build or an interrupted Publish.sh never gets here.
    dist = Path.cwd() / "dist"
    app = dist / "Orbit.app"
    for path in (dist, app, dist / "Orbit.dmg", dist / "SHA256SUMS"):
        if path.is_symlink() or path.stat().st_uid != os.getuid():
            raise u.Problem("Yalnızca doğrudan bu kullanıcıya ait dist çıktıları teslim edilebilir.")
    generation = (app.stat().st_ino, (dist / "SHA256SUMS").read_bytes())
    u.run("/bin/bash", "Scripts/verify.sh", env=dict(os.environ), timeout=300,
          error="Yayınlanan Orbit, SHA-256 veya DMG doğrulamasından geçemedi.")
    info = u.validate(app)
    if "OrbitDeveloperCommit" in info or "OrbitDeveloperHandoff" in info:
        raise u.Problem("Yalnızca standart dağıtım paketi kabul edilir.")
    return app, info, generation


def prepare(app, info, destination, key):
    u.run("/usr/bin/ditto", "--norsrc", "--noextattr", app, destination)
    binary = destination / "Contents/MacOS/Orbit"
    with tempfile.TemporaryDirectory() as tmp:
        for arch in ("arm64", "x86_64"):
            part = Path(tmp) / arch
            u.run("/usr/bin/xcrun", "lipo", binary, "-thin", arch, "-output", part)
            if b"Orbit Developer Update/installation-transaction.json" not in part.read_bytes():
                raise u.Problem("Her iki mimaride de canlı devir desteği gerekli.")
    plist = destination / "Contents/Info.plist"
    plist.write_bytes(plistlib.dumps(dict(info, OrbitDeveloperHandoff="1")))
    u.run("/usr/bin/codesign", "--force", "--sign", "-", "--timestamp=none", destination)
    candidate = u.validate(destination, require_handoff=True)
    if u.package_id(destination, candidate) != key:
        raise u.Problem("Geliştirme kopyasının içeriği dağıtımla eşleşmedi.")


def wake():
    # Never use -k. A running check may already be inside the swap journal.
    u.run("/bin/launchctl", "kickstart", u.DOMAIN + "/" + u.LABEL,
          error="Paket kuyrukta. Anlık denetim başlatılamadı, zamanlanmış görev yeniden deneyecek.")


def deliver(record, proof):
    app, info, generation = check_dist()
    key = u.package_id(app, info)
    with tempfile.TemporaryDirectory(dir=u.BASE, prefix="delivery-") as tmp:
        stage = Path(tmp) / "Orbit.app"
        prepare(app, info, stage, key)
        with u.queue_lock():
            if registered() != record or generation != (app.stat().st_ino, (app.parent / "SHA256SUMS").read_bytes()):
                raise u.Problem("Çalışma ağacı veya dist değişti. Son paketi tekrar teslim et.")
            old = u.pending()
            state = u.read_json(u.STATE)
            if not old and state.get("delivered") == key:
                print("Daha önce teslim edildi · " + key[:12])
                return
            if proof:
                if proof != snapshot():
                    raise u.Problem("Derleme sırasında kaynaklar değişti. Tekrar derle.")
                item = dict(proof, id=key)
            else:
                # A manual retry must not assign today's source to an older dist.
                item = next((v for v in (old, state.get("local"), record["seed"])
                             if v and v["id"] == key), None)
                if not item:
                    raise u.Problem("Bu paket için kaynak kaydı yok. Scripts/build.sh ile yeniden derle.")
            # Every publication has its own complete directory. The atomic
            # pointer replacement is the only point at which readers see it.
            item = dict(item, slot=secrets.token_hex(32))
            path = u.queued_app(item)
            stage.rename(path)
            try:
                u.atomic(u.BASE / "pending.json", json.dumps(item))
            except OSError:
                shutil.rmtree(path, ignore_errors=True)
                raise
            if old:
                shutil.rmtree(u.queued_app(old), ignore_errors=True)
    print("Yerel paket kuyrukta · " + key[:12])
    wake()


def status():
    app = Path.cwd() / "dist/Orbit.app"
    expected = u.package_id(app, u.validate(app))
    installed = u.package_id(u.TARGET, u.validate(u.TARGET))
    print("dist", expected)
    print("kurulu", installed)
    if (u.BASE / "status.txt").is_file():
        print((u.BASE / "status.txt").read_text())
    if u.pending() or u.JOURNAL.exists():
        print("Teslim henüz tamamlanmadı.")
        return 75
    if expected != installed or u.read_json(u.STATE).get("delivered") != expected:
        return 1
    u.validate(u.TARGET, require_handoff=True)
    print("Kurulu geliştirme kopyası doğrulandı.")
    return 0


def main(action):
    os.umask(0o077)
    if os.getuid() == 0 or action not in ("snapshot", "publish", "deliver", "status"):
        return 64
    record = registered()
    if not record:
        if action in ("snapshot", "publish"):
            return 0
        raise u.Problem("Bu çalışma ağacı yerel teslim için kayıtlı değil.")
    if action == "snapshot":
        print(json.dumps(snapshot()))
    elif action == "status":
        return status()
    else:
        proof = os.environ.get("ORBIT_LOCAL_SOURCE") if action == "publish" else None
        deliver(record, json.loads(proof) if proof else None)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1]) if len(sys.argv) == 2 else 64)
    except (u.Problem, OSError, KeyError, ValueError, plistlib.InvalidFileException) as error:
        print("Orbit ·", str(error) if isinstance(error, u.Problem) else "Yerel teslim kaydı okunamadı.", file=sys.stderr)
        sys.exit(1)
