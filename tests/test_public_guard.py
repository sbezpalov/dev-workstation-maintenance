"""Offline checks for accidental publication. Data and Git endpoints are disposable."""

import io
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile


PROJECT = Path(__file__).resolve().parents[1]
GUARD = PROJECT / "lib/public_guard.py"
INSTALL = PROJECT / "install-privacy-hook.ps1"
ENTRY = dict(type="command", scope="cli", name="fixture-client", version="2.0.0",
             branch="", source="repo:fixture")
PROFILE = json.dumps(dict(entries=[ENTRY], developerProfileVersion=1))
ZERO = "0" * 40
CONTACT = "copyright@" + "bezpalov.com"


class PublicGuardTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="dwm-privacy-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.work = self.root / "example (work) & test"
        self.work.mkdir()
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
        self.env.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull,
                        GIT_ALLOW_PROTOCOL="file", GIT_TERMINAL_PROMPT="0")
        self.git("init", "-q", "--object-format=sha1", "-b", "main")
        self.git("config", "user.name", "Fixture")
        self.git("config", "user.email", "fixture@users.noreply.github.com")
        self.git("config", "core.autocrlf", "false")
        shutil.copyfile(PROJECT / ".gitignore", self.work / ".gitignore")
        self.add("README.md", b"Safe")
        self.git("add", ".gitignore")
        self.commit()

    def run_program(self, *args, data=b"", expect=0, cwd=None):
        proc = subprocess.run(args, cwd=cwd or self.work, env=self.env, input=data,
                              capture_output=True, timeout=60)
        if expect is not None:
            self.assertEqual(proc.returncode, expect, "unexpected return code")
        return proc

    def git(self, *args, **kwargs):
        return self.run_program("git", *args, **kwargs).stdout.decode("utf-8").strip()

    def add(self, name, data):
        dest = self.work / name
        dest.parent.mkdir(exist_ok=True, parents=True)
        dest.write_bytes(data)
        self.git("add", "-f", "--", name)

    def commit(self):
        self.git("commit", "-q", "-m", "offline fixture")
        return self.git("rev-parse", "HEAD")

    def guard(self, mode="--index", *extra, **kwargs):
        proc = self.run_program(sys.executable, "-I", "-B", "-S", str(GUARD), mode, *extra, **kwargs)
        self.assertNotIn(b"fixture-client", proc.stdout + proc.stderr)
        self.assertNotIn(b"example.invalid", proc.stdout + proc.stderr)
        return proc

    def test_index_uses_bytes_and_staged_rules(self):
        self.guard()
        for encoding in ("utf-8", "utf-8-sig", "utf-16", "utf-16-be", "utf-32"):
            with self.subTest(encoding=encoding):
                self.add("sample.dat", PROFILE.encode(encoding))
                (self.work / "sample.dat").write_text("safe", encoding="utf-8")
                self.guard(expect=1)
        self.add("notebook.dat", PROFILE.encode())
        self.add("sample.dat", b"safe")
        self.add(".gitattributes", b"*.dat binary\n")
        self.guard(expect=1)
        self.add("notebook.dat", b"Safe text")
        self.guard()
        self.add(".gitignore", b"custom.local\n")
        self.add("custom.local", b"Safe text")
        (self.work / ".gitignore").write_bytes(b"")
        self.guard(expect=1)

    def test_nested_rules_and_subdirectory_invocation(self):
        self.add("data/.gitignore", b"private-*\n!private-example\n")
        self.add("data/private-example", b"example")
        self.guard()
        self.add("data/private-export", b"details")
        (self.work / "data/.gitignore").unlink()
        self.guard(expect=1)
        subdir = self.work / "unrelated"
        subdir.mkdir()
        self.guard(cwd=subdir, expect=1)
        self.env["GIT_LITERAL_PATHSPECS"] = "1"
        self.guard(cwd=subdir, expect=1)
        tip = self.commit()
        self.guard("--pre-push", "origin", data=self.record(tip), expect=1)

    def test_only_the_public_catalog_can_ship(self):
        catalog = b"# fixture\noptional|command|fixture-client\nrequired|skill|example\n"
        self.add("config/audit-tools.list", catalog)
        self.guard()
        self.commit()
        self.add("renamed.txt", catalog)
        self.guard(expect=1)
        self.guard("--pre-push", "origin", data=self.record(self.commit()), expect=1)
        self.add("renamed.txt", b"Safe")
        self.add(".gitignore", b"")
        self.add("audit-tools.local.list", b"fixture")
        self.guard(expect=1)

    def test_export_formats(self):
        archive = io.BytesIO()
        with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as z:
            z.writestr("a.txt", PROFILE)
        for label, payload in {
            "zip": archive.getvalue(), "opaque": b"\x00\x09\x80\x00\x17\x00",
            "json-row": json.dumps(ENTRY).encode(),
            "json-partial": json.dumps(dict(type="command", name="fixture-client", version="2")).encode(),
            "export-csv": b'"type","scope","name","version","source","branch"\n',
            "partial-csv": b"type,name,version\ncommand,fixture-client,2",
            "localized-csv": b'#TYPE Example\n"Name";"Version";"Type"\n"fixture-client";"2";"command"',
            "token": b"ghp_" + b"A" * 36,
            "key": b"-----BEGIN " + b"PRIVATE KEY-----",
            "home": b"/home/" + b"example/workspace",
            "human": b"Saved developer profile\nCommands 1\n  cli / fixture-client  2.0.0 | repo:fixture",
            "redirection": ("[private-" + "inventory]\nfixture-client").encode("utf-16"),
            "guide": b"<!-- private-" + b"developer-profile -->",
            "settings": json.dumps(dict(developerProfileSources=1, commands={})).encode(),
            "audit": json.dumps(dict(schemaVersion=1, startedAtUtc="fixture", repositories=[])).encode(),
        }.items():
            with self.subTest(label=label):
                self.add("snapshot.txt", payload)
                self.guard(expect=1)
        self.add("snapshot.txt", "Public overview".encode("utf-16"))
        self.guard()
        self.add("snapshot.txt", b"type,name,version\ncourse,example,2")
        self.guard()

    def test_unsupported_content_fails_closed(self):
        self.add("large.txt", b"x" * (8 * 1024 * 1024 + 1))
        self.guard(expect=1)
        blob = self.git("rev-parse", ":large.txt")
        self.guard("--pre-push", "origin", data=self.record(blob), expect=2)
        self.git("update-index", "--add", "--cacheinfo", "120000," + blob + ",large.txt")
        self.guard(expect=2)

    def test_ignore_rules_cannot_be_removed_to_publish_profile(self):
        self.add(".gitignore", b"")
        self.add("nested/developer-profile.backup.csv", b"placeholder")
        self.guard(expect=1)
        tip = self.commit()
        self.guard("--pre-push", "origin", data=self.record(tip), expect=1)

    @staticmethod
    def record(local, remote=ZERO, ref="refs/heads/main"):
        return f"{ref} {local} {ref} {remote}\n".encode()

    def test_check_intermediate_history_and_multiple_updates(self):
        base = self.git("rev-parse", "HEAD")
        self.add("snapshot.md", PROFILE.encode("utf-16"))
        self.commit()
        self.add("snapshot.md", b"clean tip")
        tip = self.commit()
        self.guard()
        self.guard("--pre-push", "origin", data=self.record(base) + self.record(tip, base), expect=1)
        self.guard("--history", expect=1)
        self.guard("--pre-push", "origin", data=self.record(ZERO, tip))
        self.guard("--pre-push", "origin", data=b"bad-input\n", expect=2)
        self.guard("--pre-push", "origin", data=self.record("a" * 40), expect=2)
        self.git("update-ref", "refs/remotes/origin/main", tip)
        self.guard("--pre-push", "origin", data=self.record(tip, ref="refs/heads/copy"), expect=1)

    def test_metadata_and_names(self):
        self.git("commit", "-q", "--allow-empty", "-m", PROFILE)
        tip = self.git("rev-parse", "HEAD")
        self.guard("--pre-push", "origin", data=self.record(tip), expect=1)
        self.add("path-" + "ghp_" + "Z" * 36, b"safe")
        self.guard(expect=1)

    def test_signed_off_email(self):
        base = self.git("rev-parse", "HEAD")
        self.git("commit", "-q", "--allow-empty", "-m", "example", "-m", "Signed-off-by: Fixture <private@example.invalid>")
        self.git("config", "--add", "user.email", "private@example.invalid")
        tip = self.git("rev-parse", "HEAD")
        self.guard("--pre-push", "origin", data=self.record(tip, base), expect=3)

    def test_public_copyright_is_scoped_to_matching_root_notices(self):
        contact = CONTACT
        base = self.git("rev-parse", "HEAD")
        notice = f"Copyright (c) 2026 Example Author <{contact}>\n".encode()
        linked = notice.replace(b"Example Author", b"[Example Author](https://github.com/example)")
        self.add("LICENSE", b"MIT License\n\n" + notice)
        self.add("README.md", linked)
        self.guard(expect=3)  # Partial agreement cannot authorize a contact.
        self.add("README.ru.md", linked)
        self.add("example.py", b'COPYRIGHT_CONTACT = "role@" + "example.invalid"\n')
        self.guard()
        tip = self.commit()
        self.guard("--pre-push", "origin", data=self.record(tip, base))
        self.guard("--history")
        for invalid in (
            linked + linked, linked + b"More details " + contact.encode(),
            linked.replace(b"2026", b"2027"), linked.replace(b"Example Author", b"Another Author"),
            linked.replace(b"copyright@", b"different@"), linked + b" " + contact.encode(),
        ):
            self.add("README.md", invalid)
            self.guard(expect=3)
        self.add("README.md", linked)
        self.add("README.ru.md", linked + PROFILE.encode())
        self.guard(expect=1)
        self.add("README.ru.md", linked)
        self.guard()
        self.add("docs/README.md", linked)
        self.guard(expect=3)
        self.guard("--pre-push", "origin", data=self.record(self.commit(), base), expect=3)
        self.guard("--history", expect=3)

    def test_matching_personal_notices_are_never_an_exception(self):
        private = "private@example.invalid"
        self.git("config", "--add", "user.email", private)
        self.git("config", "--add", "user.email", "fixture@users.noreply.github.com")
        base = self.git("rev-parse", "HEAD")
        for filename in ("LICENSE", "README.md", "README.ru.md"):
            self.add(filename, f"Copyright (c) 2026 Example Author <{private}>\n".encode())
        self.guard(expect=3)
        bad = self.commit()
        self.guard("--pre-push", "origin", data=self.record(bad, base), expect=3)
        self.guard("--history", expect=3)
        # A later fix or a cached remote ref must not authorize reused blobs.
        self.git("update-ref", "refs/remotes/origin/main", bad)
        for filename in ("LICENSE", "README.md", "README.ru.md"):
            self.add(filename, f"Copyright (c) 2026 Example Author <{CONTACT}>\n".encode())
        tip = self.commit()
        self.guard("--pre-push", "origin", data=self.record(tip, bad))
        self.guard("--pre-push", "origin", data=self.record(tip), expect=3)
        self.guard("--history", expect=3)

    def test_project_notices_cannot_be_removed_together(self):
        base = self.git("rev-parse", "HEAD")
        for filename in ("LICENSE", "README.md", "README.ru.md"):
            self.add(filename, b"Copyright (c) 2026 Example Author\n")
        self.guard(expect=3)
        self.guard("--pre-push", "origin", data=self.record(self.commit(), base), expect=3)
        self.add("lib/public_guard.py", b"# project guard\n")
        self.git("rm", "-q", "--", "LICENSE", "README.ru.md")
        self.guard(expect=3)

    def test_project_notices_agree_without_local_email_configuration(self):
        # Compare the public notices in memory, without logging contact details.
        notices = []
        for name in ("LICENSE", "README.md", "README.ru.md"):
            lines = (PROJECT / name).read_text(encoding="utf-8-sig").splitlines()
            rows = [line for line in lines if line.startswith("Copyright (c) ")]
            self.assertEqual(len(rows), 1)
            self.assertTrue(rows[0].endswith(f" <{CONTACT}>"))
            notices.append(re.sub(r"\[([^]]+)\]\(https://github\.com/[\w-]+\)", r"\1", rows[0]))
        self.assertEqual(len(set(notices)), 1)
        self.assertTrue(re.fullmatch(r"Copyright \(c\) \d{4}(?:-\d{4})? Sergey Bezpalov <[^>]+>", notices[0]))

    def test_copyright_does_not_authorize_git_metadata(self):
        contact = CONTACT
        base = self.git("rev-parse", "HEAD")
        notice = f"Copyright (c) 2026 Example Author <{contact}>\n".encode()
        for filename in ("LICENSE", "README.md", "README.ru.md"):
            self.add(filename, notice)
        self.guard()
        self.git("commit", "-q", "-m", "contact update " + contact)
        self.guard("--pre-push", "origin", data=self.record(self.git("rev-parse", "HEAD"), base), expect=3)
        base = self.git("rev-parse", "HEAD")
        self.git("config", "user.email", contact)
        self.git("commit", "-q", "--allow-empty", "-m", "contact update")
        self.guard("--pre-push", "origin", data=self.record(self.git("rev-parse", "HEAD"), base), expect=3)

    def test_email_in_an_export(self):
        self.add("export.txt", "Contact private@example.invalid".encode("utf-16"))
        tip = self.commit()
        self.git("config", "--add", "user.email", "private@example.invalid")
        self.guard(expect=3)
        self.guard("--pre-push", "origin", data=self.record(tip), expect=3)
        self.guard("--history")

    def test_tag_and_local_identity(self):
        base = self.git("rev-parse", "HEAD")
        self.git("tag", "-a", "demo", "-m", PROFILE)
        tag = self.git("rev-parse", "demo")
        self.guard("--pre-push", "origin", data=self.record(tag, ref="refs/tags/demo"), expect=1)
        self.git("config", "user.email", "private@example.invalid")
        self.add("README.md", b"clean content")
        tip = self.commit()
        self.guard("--pre-push", "origin", data=self.record(tip, base), expect=3)
        self.git("update-ref", "refs/remotes/origin/main", tip)
        self.guard("--pre-push", "origin", data=self.record(tip, ref="refs/heads/copy"))
        self.git("tag", "-a", "metadata", "-m", "release")
        tag = self.git("rev-parse", "metadata")
        self.guard("--pre-push", "origin", data=self.record(tag, ref="refs/tags/metadata"), expect=3)

    def install(self, *args, expect=0):
        shell = "powershell.exe" if os.name == "nt" else "pwsh"
        return self.run_program(shell, "-NoProfile", "-NonInteractive", "-ExecutionPolicy",
                                "Bypass", "-File", str(INSTALL), "-Repository", str(self.work),
                                *args, expect=expect)

    def test_existing_hook_and_custom_path_are_preserved(self):
        target = self.work / ".git/hooks/pre-push"
        target.parent.mkdir(exist_ok=True)
        target.write_bytes(b"local original")
        self.install(expect=2)
        self.assertEqual(target.read_bytes(), b"local original")
        self.assertFalse((target.parent / "dwm-public-guard.py").exists())
        target.unlink()
        self.git("config", "core.hooksPath", "another-path")
        self.install(expect=2)
        self.assertFalse(target.exists())
        self.git("config", "--unset", "core.hooksPath")
        self.git("config", "hook.example.event", "pre-push")
        self.install(expect=2)
        self.assertFalse(target.exists())

    def test_hook_offline_includes_hidden_commit(self):
        target = self.work / ".git/hooks/pre-push"
        self.install("-DryRun")
        self.assertFalse(target.exists())
        self.install()
        first = target.read_bytes()
        self.install()
        self.assertEqual(target.read_bytes(), first)
        bare = self.root / "receiver.git"
        self.git("init", "-q", "--bare", str(bare))
        self.git("remote", "add", "origin", str(bare))
        self.git("push", "origin", "main")
        before = self.git("--git-dir", str(bare), "rev-parse", "refs/heads/main")
        copy = target.parent / "dwm-public-guard.py"
        guard_bytes = copy.read_bytes()
        self.assertEqual(guard_bytes, GUARD.read_bytes())
        self.add("README.md", b"another clean commit")
        self.commit()
        copy.write_bytes(b"")
        self.install(expect=2)
        self.assertEqual(copy.read_bytes(), b"")
        damaged = self.run_program("git", "push", "origin", "main", expect=None)
        self.assertNotEqual(damaged.returncode, 0)
        self.assertIn(b"[privacy]", damaged.stderr)
        self.assertEqual(self.git("--git-dir", str(bare), "rev-parse", "refs/heads/main"), before)
        copy.write_bytes(guard_bytes)
        self.add("example.txt", PROFILE.encode())
        self.commit()
        self.add("example.txt", b"safe")
        self.commit()
        proc = self.run_program("git", "push", "origin", "main", expect=None)
        self.assertNotEqual(proc.returncode, 0)
        self.assertIn(b"[privacy]", proc.stderr)
        self.assertNotIn(b"fixture-client", proc.stderr)
        self.assertEqual(self.git("--git-dir", str(bare), "rev-parse", "refs/heads/main"), before)


if __name__ == "__main__":
    unittest.main()
