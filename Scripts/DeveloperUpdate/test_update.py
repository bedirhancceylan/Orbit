"""Offline developer update tests. Never touch /Applications or the launchd domain."""
import hashlib
import json
import os
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import runner as u
import local

ROOT = Path(__file__).resolve().parents[2]
A, B = "a"*40, "b"*40


class RunnerTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name).resolve()
        (self.path / "baseline.txt").write_text(A)
        self.state = self.path / "state.json"
        self.state.write_text(json.dumps(dict(commit=A, remote=True)))
        override = patch.multiple(u, BASE=self.path, RES=self.path, STATE=self.state,
                                  JOURNAL=self.path / "installation-transaction.json")
        override.start()
        self.addCleanup(override.stop)

    def test_package_identity_preserves_file_boundaries_and_ignores_handoff_metadata(self):
        app = self.path / "Orbit.app"
        binary = app / "Contents/MacOS/Orbit"
        resources = app / "Contents/Resources"
        binary.parent.mkdir(parents=True)
        resources.mkdir()
        payload = bytes(range(256)) * 8192 + b"tail"
        binary.write_bytes(payload)
        (resources / "Orbit.icns").write_bytes(b"icon")
        (resources / "Beni Oku.txt").write_bytes(b"")
        info = {"CFBundleVersion": "15"}
        expected = hashlib.sha256(plistlib.dumps(info, sort_keys=True))
        for part in (payload, b"icon", b""):
            expected.update(hashlib.sha256(part).digest())
        with patch.object(u, "run") as unsign:
            actual = u.package_id(app, dict(info, OrbitDeveloperCommit=A, OrbitDeveloperHandoff="1"))
        self.assertEqual(actual, expected.hexdigest())
        unsign.assert_called_once()
        self.assertEqual(unsign.call_args.args[:2], ("/usr/bin/codesign", "--remove-signature"))
        self.assertNotEqual(unsign.call_args.args[2], binary)
        self.assertEqual(binary.read_bytes(), payload)

    def test_launch_agent(self):
        job = plistlib.loads(plistlib.dumps(u.job()))
        self.assertTrue(job["RunAtLoad"])
        self.assertGreaterEqual(job["StartInterval"], 300)
        self.assertEqual(job["ProgramArguments"], [str(u.INSTALLED / "Contents/MacOS/Agent"), "--check"])
        self.assertNotIn("KeepAlive", job)

    def test_exclusive(self):
        with u.exclusive(), self.assertRaises(u.Pending):
            with u.exclusive():
                self.fail()

    def test_origin_pin_rejects_userinfo_and_other_projects(self):
        self.assertEqual(u.github_origin("git@github.com:example/Orbit.git"), "https://github.com/example/Orbit.git")
        for bad in ("https://user@github.com/example/Orbit.git", "https://github.com/example/OTHER",
                    "https://github.com/example/Orbit.git?x", "file:///fixture"):
            with self.assertRaises(u.Problem):
                u.github_origin(bad)

    def test_invalid_ref(self):
        for raw in (b"abc", (A + "\trefs/heads/other\n").encode(), (A + "\trefs/heads/main\n" + B).encode()):
            with patch.object(u, "run", return_value=(0, raw)), self.assertRaises(u.Problem):
                u.remote_head()

    def test_unchanged_offline_and_busy_never_build_or_swap(self):
        with patch.object(u, "validate", return_value={"OrbitDeveloperCommit": A}), \
             patch.object(u, "build") as build, patch.object(u, "transaction") as tx, \
             patch.object(u, "remote_head", side_effect=[A, u.Problem("offline"), B]), \
             patch.object(u, "run", return_value=(75, b"")):
            u.check()
            with self.assertRaises(u.Problem):
                u.check()
            with self.assertRaises(u.Pending):
                u.check()
            build.assert_not_called()
            tx.assert_not_called()
            self.assertEqual(json.loads(self.state.read_text())["commit"], A)

    def test_build_failure_and_newer_push_do_not_swap(self):
        for error in (u.Problem("compile"), None):
            self.state.write_text(json.dumps(dict(commit=A, remote=True)))
            with patch.object(u, "validate", return_value={"OrbitDeveloperCommit": A}), \
                 patch.object(u, "build", side_effect=error), patch.object(u, "transaction") as tx, \
                 patch.object(u, "remote_head", side_effect=[B, "c"*40]), \
                 patch.object(u, "run", return_value=(0, b"")), self.assertRaises(u.Problem):
                u.check()
            tx.assert_not_called()
            self.assertEqual(json.loads(self.state.read_text())["commit"], A)

    def test_swap_success_precedes_state_commit(self):
        def install(work):
            self.assertEqual(json.loads(self.state.read_text())["commit"], A)
        with patch.object(u, "validate", return_value={"OrbitDeveloperCommit": A}), \
             patch.object(u, "build"), patch.object(u, "transaction", side_effect=install) as tx, \
             patch.object(u, "remote_head", return_value=B), patch.object(u, "run", return_value=(0, b"")):
            u.check()
            tx.assert_called_once()
            self.assertEqual(json.loads(self.state.read_text())["commit"], B)

    def test_registered_root_only_even_when_source_was_copied(self):
        record = dict(path=str(Path.cwd()), inode=1, device=1)
        with patch.object(u, "private_base"), patch.object(u, "workspace", return_value=record), \
             patch.object(local, "deliver") as deliver:
            self.assertEqual(local.main("publish"), 0)
            reg = self.path / "worktree.json"
            reg.write_text(json.dumps(dict(root=dict(record, path="/unregistered"))))
            self.assertEqual(local.main("publish"), 0)
            reg.write_text(json.dumps(dict(root=dict(record, inode=2))))
            self.assertEqual(local.main("publish"), 0)
            deliver.assert_not_called()
            reg.write_text(json.dumps(dict(root=record)))
            self.assertEqual(local.main("publish"), 0)
            deliver.assert_called_once()

    def test_wake_never_kills_a_running_check(self):
        with patch.object(u, "run") as command:
            local.wake()
            self.assertEqual(command.call_args.args, ("/bin/launchctl", "kickstart", u.DOMAIN + "/" + u.LABEL))
        self.assertEqual(u.job()["WatchPaths"], [str(self.path / "pending.json")])

    def item(self, character="1"):
        return dict(base=A, source="a"*64, id=character*64, slot=character*64)

    def test_newest_wins_and_error_never_exposes_partial_copy(self):
        app = self.path / "dist/Orbit.app"
        app.mkdir(parents=True)
        (app.parent / "SHA256SUMS").write_bytes(b"test")
        root, proof = {}, {"base": A, "source": "a"*64}
        def make_bundle(_, __, path, key):
            path.mkdir()
            (path / "signed").write_text(key)
        with patch.object(local, "check_dist", return_value=(app, {}, (app.stat().st_ino, b"test"))), \
             patch.object(local, "prepare", side_effect=make_bundle) as make, \
             patch.object(local, "registered", return_value=root), patch.object(local, "snapshot", return_value=proof), \
             patch.object(local, "wake") as wake, patch.object(u, "package_id", return_value="1"*64) as identity:
            local.deliver(root, proof)
            first = u.pending()
            identity.return_value = "2"*64
            with patch.object(u, "atomic", side_effect=OSError), self.assertRaises(OSError):
                local.deliver(root, proof)
            self.assertEqual(u.pending(), first)
            self.assertTrue((u.queued_app(u.pending()) / "signed").is_file())
            local.deliver(root, proof)
            self.assertFalse(u.queued_app(first).exists())
            self.assertEqual(u.pending()["id"], "2"*64)
            make.side_effect = u.Problem("invalid")
            with self.assertRaises(u.Problem):
                local.deliver(root, proof)
            self.assertEqual(wake.call_count, 2)
            self.assertEqual(u.pending()["id"], "2"*64)

    def test_pending_local_preempts_main_even_on_error(self):
        (self.path / "pending.json").write_text(json.dumps(self.item()))
        with patch.object(u, "remote_head", side_effect=AssertionError), \
             patch.object(u, "validate", return_value={}), patch.object(u, "transaction") as tx, \
             patch.object(u, "require_idle", side_effect=u.Pending("busy")), self.assertRaises(u.Pending):
            u.check()
        tx.assert_not_called()
        self.assertEqual(u.pending(), self.item())

    def test_swap_survives_state_write_failure_without_reinstall(self):
        (self.path / "pending.json").write_text(json.dumps(self.item()))
        with patch.object(u, "remote_head", side_effect=AssertionError), \
             patch.object(u, "validate", return_value={"OrbitDeveloperHandoff":"1"}), \
             patch.object(u, "package_id", return_value="1"*64), patch.object(u, "transaction") as tx, \
             patch.object(u, "require_idle", side_effect=AssertionError):
            with patch.object(u, "atomic", side_effect=OSError), self.assertRaises(OSError):
                u.check()
            self.assertEqual(u.pending(), self.item())
            u.check()
            self.assertFalse(u.pending())
            self.assertEqual(u.read_json(self.state)["delivered"], "1"*64)
            tx.assert_not_called()

    def test_main_cannot_win_if_local_arrives_during_build(self):
        def build(*args):
            (self.path / "pending.json").write_text(json.dumps(self.item()))
        with patch.object(u, "remote_head", return_value=B), patch.object(u, "build", side_effect=build), \
             patch.object(u, "validate", return_value={"OrbitDeveloperCommit":A}), \
             patch.object(u, "require_idle"), patch.object(u, "transaction") as tx, self.assertRaises(u.Pending):
            u.check()
        tx.assert_not_called()
        self.assertEqual(u.read_json(self.state)["commit"], A)
        self.assertEqual(u.pending(), self.item())

    def test_busy_metadata_check_is_cached_and_never_builds(self):
        for inclusion in (False, u.Pending("not integrated")):
            self.state.write_text(json.dumps(dict(commit=A, local=self.item(), delivered="1"*64)))
            with patch.object(u, "remote_head", return_value=B), patch.object(u, "build", side_effect=AssertionError), \
                 patch.object(u, "validate", return_value={"OrbitDeveloperHandoff":"1"}), \
                 patch.object(u, "package_id", return_value="1"*64), patch.object(u, "fetch_history") as fetch, \
                 patch.object(u, "includes_local", side_effect=[inclusion]), \
                 patch.object(u, "require_idle", side_effect=u.Pending("busy")), patch.object(u, "transaction") as tx:
                for _ in range(2):
                    with self.assertRaises(u.Pending):
                        u.check()
                fetch.assert_called_once()
                self.assertTrue(fetch.call_args.kwargs["metadata"])
                tx.assert_not_called()
                self.assertEqual(u.read_json(self.state)["commit"], A)

    def test_local_git_fixture_preserves_workspace_and_rejects_links(self):
        src = self.path / "fixture"
        src.mkdir()
        (self.path / "Tools").mkdir()
        (self.path / "Tools/Package.swift").write_text("trusted")
        def git(*args):
            return subprocess.check_output(["/usr/bin/git","-c","user.name=QA","-c","user.email=qa@example.invalid",
                                            "-c","core.hooksPath=/dev/null",*args], cwd=src,env=u.ENV).decode().strip()
        git("init", "-q", "--template=", "-b", "main")
        for folder in ["Sources/Desk/Desktop", "Resources", "Tests"]:
            (src / folder).mkdir(parents=True)
            (src / folder / "file").write_text("ok")
        (src / "Package.swift").write_text("untrusted")
        guard = src / "Sources/Desk/Desktop/DeveloperHandoff.swift"
        guard.write_text("v1")
        git("add", ".")
        git("commit", "-qm", "first")
        first = git("rev-parse", "HEAD")
        guard.write_text("v2")
        git("commit", "-qam", "second")
        second = git("rev-parse", "HEAD")
        fingerprint = u.source_id(src)
        guard.write_text("uncommitted")
        with patch.object(u, "REMOTE", str(src)), patch.dict(u.ENV, GIT_ALLOW_PROTOCOL="file"):
            self.assertEqual(u.remote_head(), second)
            item = dict(base=first, source=fingerprint, id="1"*64)
            self.state.write_text(json.dumps(dict(commit=first, local=item, delivered=item["id"])))
            with patch.object(u, "validate", return_value={"OrbitDeveloperHandoff":"1"}), \
                 patch.object(u, "package_id", return_value=item["id"]), \
                 patch.object(u, "require_idle", side_effect=AssertionError), \
                 patch.object(u, "build", side_effect=AssertionError), patch.object(u, "transaction", side_effect=AssertionError):
                u.check()
                self.assertEqual(u.read_json(self.state)["commit"], second)
                u.check()
            work = self.path / "work"
            work.mkdir()
            tree = u.checkout(work, second, first)
            self.assertEqual((tree / guard.relative_to(src)).read_text(), "v2")
            self.assertEqual((tree / "Package.swift").read_text(), "trusted")
            self.assertEqual(guard.read_text(), "uncommitted")
            self.assertEqual(git("rev-parse", "HEAD"), second)
            (src / "Sources/test-link").symlink_to("../Package.swift")
            git("add", "Sources/test-link")
            git("commit", "-qm", "link")
            blocked = self.path / "blocked"
            blocked.mkdir()
            with self.assertRaisesRegex(u.Problem, "bağlantı"):
                u.checkout(blocked, git("rev-parse", "HEAD"), second)


@unittest.skipUnless(sys.platform == "darwin", "macOS atomic swap test")
class TransactionTests(unittest.TestCase):
    def test_developer_package_requires_both_architectures_and_live_handoff(self):
        with tempfile.TemporaryDirectory() as temp:
            work = Path(temp)
            app = work / "Orbit.app"
            binary = app / "Contents/MacOS/Orbit"
            binary.parent.mkdir(parents=True)
            (work / "main.c").write_text("int main(void) { return 0; }")
            info = dict(CFBundleIdentifier="local.kiyi.desktop", CFBundleExecutable="Orbit",
                        CFBundlePackageType="APPL", CFBundleVersion="14")

            def sign():
                (app / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
                u.run("/usr/bin/codesign", "--force", "--sign", "-", app)

            u.run("/usr/bin/xcrun", "clang", "-arch", "arm64", "-arch", "x86_64",
                  work / "main.c", "-o", binary)
            sign()
            u.validate(app)
            with self.assertRaisesRegex(u.Problem, "oturum devrini"):
                u.validate(app, require_handoff=True)
            info["OrbitDeveloperHandoff"] = "1"
            sign()
            u.validate(app, require_handoff=True)
            for arch, missing in (("arm64", "x86_64"), ("x86_64", "arm64")):
                u.run("/usr/bin/xcrun", "clang", "-arch", arch, work / "main.c", "-o", binary)
                sign()
                with self.assertRaisesRegex(u.Problem, missing):
                    u.validate(app, require_handoff=True)

    def test_distribution_privacy_rejects_links_extra_files_and_user_paths(self):
        with tempfile.TemporaryDirectory() as temp:
            work = Path(temp)
            verify = work / "privacy"
            subprocess.run(["/usr/bin/xcrun", "swiftc", ROOT/"Scripts/QA/DistributionPrivacy.swift",
                            "-o", verify], cwd=work, check=True,
                           env=dict(os.environ, CLANG_MODULE_CACHE_PATH=str(work / "Modules")))
            app = work / "Orbit.app"
            for name in ("Info.plist", "MacOS/Orbit", "Resources/Orbit.icns",
                         "Resources/Beni Oku.txt", "Resources/en.lproj/InfoPlist.strings",
                         "Resources/tr.lproj/InfoPlist.strings", "_CodeSignature/CodeResources"):
                file = app / "Contents" / name
                file.parent.mkdir(parents=True, exist_ok=True)
                file.write_bytes(b"sample")

            def check(path, error=None):
                result = subprocess.run([verify, path], cwd=work, capture_output=True)
                self.assertEqual(result.returncode, 1 if error else 0, result.stderr)
                if error:
                    self.assertIn(error, result.stderr)

            contents = app / "Contents"
            info = {"CFBundleIdentifier": "local.kiyi.desktop"}
            (contents / "Info.plist").write_bytes(plistlib.dumps(info))
            check(app)
            check(app.resolve())
            helpers = contents / "Helpers"
            helpers.mkdir()
            (helpers/"OrbitBusy").write_bytes(b"fixture")
            check(app, b"unexpectedFile")
            import base64
            source = (contents/"Info.plist").read_bytes()
            def pin(key, **values):
                (contents/"Info.plist").write_bytes(plistlib.dumps(dict(info, OrbitUpdatePublicKey=key, **values)))
            key = base64.b64encode(bytes(range(32))).decode()
            pin(key)
            check(app, b"invalidBundle")
            (helpers/"OrbitRelease").write_bytes(b"fixture")
            check(app)
            pin("invalid")
            check(app, b"invalidBundle")
            pin(key, OrbitDeveloperHandoff="1")
            check(app, b"invalidBundle")
            (contents/"Info.plist").write_bytes(source)
            shutil.rmtree(helpers)
            check(app)
            alias = work / "Linked.app"
            alias.symlink_to(app)
            check(alias, b"invalidBundle")
            extra = app / "Contents/.hidden"
            extra.write_bytes(b"extra")
            check(app, b"unexpectedFile")
            extra.unlink()
            icon = app / "Contents/Resources/Orbit.icns"
            icon.rename(work / "icon")
            check(app, b"invalidBundle")
            icon.symlink_to(work / "icon")
            check(app, b"unexpectedFile")
            icon.unlink()
            for encoding in ("utf-8", "utf-16-le"):
                icon.write_bytes("/Users/fixture".encode(encoding))
                check(app, b"embeddedPath")

    def test_swift_installer_on_private_fixtures(self):
        with tempfile.TemporaryDirectory() as temp:
            work = Path(temp).resolve()
            def command(*args, expect=0, **env):
                p = subprocess.run(args, cwd=work, capture_output=True,
                                   env=dict(os.environ, CLANG_MODULE_CACHE_PATH=str(work / "Modules"), **env))
                self.assertEqual(p.returncode, expect, (p.stdout+p.stderr).decode(errors="replace")[-1000:])
                return p.stdout
            for name in ["Update", "OrbitBusy"]:
                command("/usr/bin/xcrun","swiftc","-D","ORBIT_UPDATE_TESTS",ROOT/"Scripts/Packaging"/(name+".swift"),"-o",work/name)
            command(work/"OrbitBusy","--self-test")
            for base, build in [("fixture","10"), ("dist","11")]:
                app = work / base / "Orbit.app"
                binary = app / "Contents/MacOS/Orbit"
                binary.parent.mkdir(parents=True)
                shutil.copy2(work / "OrbitBusy", binary)
                info = dict(CFBundleIdentifier="local.kiyi.desktop", CFBundleExecutable="Orbit",
                            CFBundlePackageType="APPL", CFBundleVersion=build)
                if base == "dist":
                    info["OrbitDeveloperHandoff"] = "1"
                (app / "Contents/Info.plist").write_bytes(plistlib.dumps(info))
                command("/usr/bin/codesign","--force","--sign","-",app)
            journal = work / "installation-transaction.json"
            target = work / "fixture/Orbit.app"
            original = target.stat().st_ino
            def swap(mode="--developer", gate="/usr/bin/true", **options):
                return command(work/"Update",mode,gate,work,**options)
            # A background legacy process must never receive a termination request.
            swap(ORBIT_TEST_RUNNING="1", expect=75)
            self.assertEqual(target.stat().st_ino, original)
            self.assertFalse(journal.exists())
            for entry in (target, work/"dist/Orbit.app", work/"dist",
                          work/"dist/Orbit.app/Contents/Info.plist", work/"dist/Orbit.app/Contents/MacOS/Orbit"):
                real = work / "original"
                entry.rename(real)
                entry.symlink_to(real)
                swap(expect=1)
                entry.unlink()
                real.rename(entry)
                self.assertEqual(target.stat().st_ino, original)
                self.assertFalse(journal.exists())
            swap(gate="/usr/bin/false", expect=1)
            self.assertEqual(target.stat().st_ino, original)
            rollback = swap(ORBIT_TEST_SWAP="fail", expect=1)
            self.assertIn("Önceki Orbit kurulumu doğrulandı.".encode(), rollback)
            self.assertEqual(target.stat().st_ino, original)
            self.assertFalse(journal.exists())
            swap(ORBIT_TEST_SWAP="interrupt", expect=77)
            self.assertNotEqual(target.stat().st_ino, original)
            self.assertTrue(journal.exists())
            # A later recovery cannot depend on the temporary build directory.
            # If a session has started since the interruption, retain both bundles.
            (work / "dist").rename(work / "offline")
            busy = work / "busy"
            busy.write_text("#!/bin/sh\nexit 75\n")
            busy.chmod(0o700)
            replacement = target.stat().st_ino
            pending = journal.read_bytes()
            swap("--recover-developer", gate=busy, expect=75)
            self.assertEqual(target.stat().st_ino, replacement)
            self.assertEqual(journal.read_bytes(), pending)
            swap("--recover-developer", expect=76)
            self.assertEqual(target.stat().st_ino, original)
            self.assertFalse(journal.exists())
            (work / "offline").rename(work / "dist")
            swap()
            self.assertNotEqual(target.stat().st_ino, original)
            installed = target.stat().st_ino
            swap()
            self.assertEqual(target.stat().st_ino, installed)
            self.assertFalse(journal.exists())
            command("/usr/bin/diff","-rq",target,work/"dist/Orbit.app")


if __name__ == "__main__":
    unittest.main(verbosity=2)
