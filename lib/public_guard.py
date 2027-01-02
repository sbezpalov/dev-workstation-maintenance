"""Read the index or outbound Git objects without filters, checkout or network.

Exit codes: 0 clean, 1 private or opaque content, 2 incomplete scan, 3 email.
Never print repository data, paths, command arguments, or tracebacks.
"""

import csv
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile


class PrivateData(Exception):
    pass


class PersonalEmail(Exception):
    pass


# A literal pathspec turns the root selector :/ into an empty selection.
GIT_ENV = {k: v for k, v in os.environ.items()
           if not k.startswith("GIT_TRACE") and not (k.startswith("GIT_") and k.endswith("_PATHSPECS"))}
GIT_ENV.update(GIT_OPTIONAL_LOCKS="0", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="none",
               GIT_TERMINAL_PROMPT="0", GIT_NO_REPLACE_OBJECTS="1")
OID = re.compile(rb"(?:[a-f0-9]{40}|[a-f0-9]{64})")
MAX_BLOB = 8 * 1024 * 1024
PRIVATE = re.compile(
    r"-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----"
    r"|https?://[^/\s@]+@|ssh://[^/@\s]+:[^/@\s]+@"
    r"|(?:/users/|/home/)[\w.-]+/"
    r"|[a-z]:[\\/]+users[\\/]+[\w-]"
    r"|(?<![\d.])(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01]))\.\d{1,3}\.\d{1,3}(?![\d.])"
    r'|"developerProfile(?:Version|Sources)"\s*:'
    r"|<[!]-- private-developer-profile -->"
    r"|^[ \t]*\[private-inventory\]"
    r"|^[ \t]*(?:Saved developer profile|Сохранённый набор разработчика)[ \t]*\r?$"
    r"|^[ \t]*(?:cli|desktop|workspace|\.agents/skills|\.codex/skills) / [^\n]+  "
    r"|(?:AKIA[A-Z0-9]{16}|eyJ[\w-]{18,}\.[\w-]{18,}\.[\w-]{10,})"
    r"|(?:gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{35,}|sk-(?:proj-|or-v1-)[\w-]{25,})",
    re.I | re.M,
)
COLUMNS = {"type", "scope", "name", "version", "source", "branch"}
TYPES = {"application", "command", "skill", "repository", "ref", "script", "extension",
         "python", "npm", "plugin", "mcp"}
TOOL_ROW = re.compile(r"(required|optional)\|(command|skill)\|[\w.-]+(?:\|[\d.]+)?", re.I)
NOTICE_FILES = {b"LICENSE", b"README.md", b"README.ru.md"}
COPYRIGHT_CONTACT = "copyright@" + "bezpalov.com"
# The former contact was published in this exact commit. Never exempt its
# blobs in a new tree, or allow the old address on a new destination.
LEGACY_NOTICE_COMMIT = "f680859f81dd4c29285da6ee4fe83cbf4200692d"
COPYRIGHT = re.compile(
    r"Copyright \(c\) (?P<year>[0-9]{4}(?:-[0-9]{4})?) "
    r"(?P<holder>[\w .'’-]+|\[[\w .'’-]+\]\(https://github\.com/[\w-]+\)) "
    r"<(?P<contact>[\w.+-]+@[\w.-]+)>"
)


def git(*args, data=b"", allowed=(0,), cwd=None):
    proc = subprocess.run(
        ["git", "-c", "core.fsmonitor=false", "-c", "core.untrackedCache=false", *args],
        input=data, capture_output=True, timeout=60, cwd=cwd, env=GIT_ENV,
    )
    if proc.returncode not in allowed:
        raise ValueError
    return proc.stdout


def text_of(data):
    # This project ships text. Reject uninspectable archives and binaries,
    # including files deliberately marked binary in .gitattributes.
    if len(data) > MAX_BLOB or data.startswith((b"PK\x03\x04", b"\x1f\x8b", b"7z\xbc\xaf", b"Rar!")):
        raise PrivateData
    encoding = "utf-8-sig"
    if data.startswith((b"\xff\xfe\x00\x00", b"\x00\x00\xfe\xff")):
        encoding = "utf-32"
    elif data.startswith((b"\xff\xfe", b"\xfe\xff")):
        encoding = "utf-16"
    elif data.startswith((b"{\x00", b"[\x00")):
        encoding = "utf-16-le"
    elif data.startswith((b"\x00{", b"\x00[")):
        encoding = "utf-16-be"
    try:
        text = data.decode(encoding)
    except UnicodeError:
        raise PrivateData from None
    if re.search(r"[\x00-\x08\x0b\x0e-\x1f]", text):
        raise PrivateData
    return text


def has_entry(obj):
    if isinstance(obj, dict):
        keys = {str(k).lower(): v for k, v in obj.items()}
        if (COLUMNS.issubset(keys) or "developerprofileversion" in keys or "developerprofilesources" in keys
                or ({"type", "name", "version"}.issubset(keys) and str(keys["type"]).lower() in TYPES)):
            return True
        return any(has_entry(v) for v in obj.values())
    if isinstance(obj, list):
        return any(has_entry(v) for v in obj)
    return False


def contains_email(text, emails):
    if not emails or "@" not in text:
        return False
    folded = text.casefold()
    return any(email in folded for email in emails)


def copyright_notice(text, emails):
    """Parse once per blob. Authorization depends on its path and commit."""
    if "@" not in text:
        return None
    lines = [line for line in text.splitlines() if "@" in line and
             (re.match(r"\s*copyright\b", line, re.I) or contains_email(line, emails))]
    if not lines:
        return None
    match = COPYRIGHT.fullmatch(lines[0]) if len(lines) == 1 else None
    if not match:
        raise PersonalEmail
    holder = match["holder"].split("](", 1)[0].lstrip("[")
    return match["year"], holder, match["contact"]


def inspect(data, emails=()):
    text = text_of(data)
    if contains_email(text, emails):
        raise PersonalEmail
    if PRIVATE.search(text) or all(re.search(r'"' + name + r'"\s*:', text)
                                   for name in ("schemaVersion", "startedAtUtc", "repositories")):
        raise PrivateData
    stripped = text.lstrip()
    if stripped.startswith(("{", "[")):
        try:
            if has_entry(json.loads(stripped)):
                raise PrivateData
        except json.JSONDecodeError:
            pass
    head = stripped[:4096].splitlines()
    if head and head[0].startswith("#TYPE "):
        head = head[1:]
    if not head:
        return text
    for separator in (",", ";", "\t"):
        if separator not in head[0]:
            continue
        rows = csv.reader(head[:2], delimiter=separator)
        columns = [field.strip().lower() for field in next(rows)]
        if COLUMNS.issubset(columns):
            raise PrivateData
        if {"type", "name", "version"}.issubset(columns):
            row = dict(zip(columns, next(rows, [])))
            if row.get("type", "").lower() in TYPES:
                raise PrivateData
    return text


def is_tool_catalog(text):
    found = False
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if not TOOL_ROW.fullmatch(line):
            return False
        found = True
    return found


def private_path(path):
    parts = path.lower().split(b"/")
    name = parts[-1]
    if any(p.startswith((b"developer-profile", b"workspace-audit", b"audit-tools.local")) for p in parts) and (
            path not in (b"developer-profile.ps1", b"lib/developer-profile.ps1", b"lib/workspace-audit.ps1")):
        return True
    return (b".ssh" in parts or b"audit-results" in parts or parts[0] == b"logs" or
            name in (b"id_rsa", b"id_ed25519", b"id_ecdsa") or
            name.endswith((b".env", b".key", b".pfx", b".p12", b".log")) or
            (name.startswith(b".env.") and not name.endswith(b".example")))


def objects(ids):
    # Read raw blobs. No diff drivers, textconv or working-tree attributes.
    pending = list(ids)
    if not pending:
        return
    with subprocess.Popen(["git", "cat-file", "--batch"], env=GIT_ENV,
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as reader:
        try:
            for oid in pending:
                reader.stdin.write(oid + b"\n")
                reader.stdin.flush()
                actual, kind, size = reader.stdout.readline().split()
                if actual != oid or kind != b"blob":
                    raise ValueError
                if int(size) > MAX_BLOB:
                    raise PrivateData
                payload = reader.stdout.read(int(size))
                if len(payload) != int(size) or reader.stdout.read(1) != b"\n":
                    raise ValueError
                yield oid, payload
            reader.stdin.close()
            if reader.wait(timeout=10):
                raise ValueError
        finally:
            if reader.poll() is None:
                reader.kill()


def check_snapshot(rev, seen, emails, *, new):
    raw = (git("ls-tree", "-r", "-z", "--full-tree", rev) if rev else
           git("ls-files", "--cached", "--stage", "-z", "--full-name", "--", ":/"))
    files = {}
    for entry in raw.split(b"\0"):
        if not entry:
            continue
        meta, path = entry.split(b"\t", 1)
        mode, second, third = meta.split()
        inspect(path, emails)
        if private_path(path):
            raise PrivateData
        if mode not in (b"100644", b"100755") or (not rev and third != b"0"):
            raise ValueError
        files[path] = third if rev else second
    new_ids = set(files.values()) - seen.keys()
    for oid, data in objects(new_ids):
        text = inspect(data)
        seen[oid] = is_tool_catalog(text), copyright_notice(text, emails)
    # A blob can be moved or copied to another path without changing its ID.
    notices = {}
    for path, oid in files.items():
        catalog, notice = seen[oid]
        if catalog and path != b"config/audit-tools.list":
            raise PrivateData
        if notice:
            notices[path] = notice
    # Check agreement per tree, even when the blobs came from prior commits.
    project = b"lib/public_guard.py" in files or NOTICE_FILES <= files.keys()
    if notices or (new and project):
        if notices.keys() != NOTICE_FILES or len(set(notices.values())) != 1:
            raise PersonalEmail
        if notices[b"LICENSE"][2] != COPYRIGHT_CONTACT and (new or rev != LEGACY_NOTICE_COMMIT):
            raise PersonalEmail
    # Use the rules from the inspected snapshot, never an unstaged edit.
    ignores = {path: oid for path, oid in files.items() if path.split(b"/")[-1] == b".gitignore"}
    if ignores:
        git_dir = os.fsdecode(git("rev-parse", "--absolute-git-dir").rstrip(b"\r\n"))
        with tempfile.TemporaryDirectory(prefix="dwm-rules-") as work:
            for path, oid in ignores.items():
                # Materialize rules only, never repository files or links.
                parts = os.fsdecode(path).split("/")
                if any(p in ("", ".", "..") or "\\" in p or ":" in p or p.rstrip(". ") != p
                       for p in parts):
                    raise ValueError
                dest = Path(work).joinpath(*parts)
                dest.parent.mkdir(parents=True, exist_ok=True)
                with dest.open("xb") as output:
                    output.write(git("cat-file", "blob", oid.decode()))
            found = git("--git-dir=" + git_dir, "--work-tree=" + work, "-c", "core.excludesFile=" + os.devnull,
                        "check-ignore", "--no-index", "-z", "--stdin", data=b"\0".join(files) + b"\0",
                        allowed=(0, 1), cwd=work)
            if found:
                raise PrivateData


def configured_emails():
    values = git("config", "--null", "--get-all", "user.email", allowed=(0, 1)).decode("utf-8")
    addresses = {value.strip().casefold() for value in values.split("\0")}
    return {value for value in addresses if "@" in value and not value.endswith("@users.noreply.github.com")}


def commit_target(oid, emails, check=True):
    # Annotated tags can contain private text independently of their target.
    for _ in range(32):
        kind = git("cat-file", "-t", oid).strip()
        if kind == b"commit":
            return oid
        if kind != b"tag":
            raise ValueError
        tag = git("cat-file", "tag", oid)
        if check:
            inspect(tag, emails)
        target = tag.splitlines()[0].split()
        if len(target) != 2 or target[0] != b"object" or not OID.fullmatch(target[1]):
            raise ValueError
        oid = target[1].decode("ascii")
    raise ValueError


def revisions(*args):
    if git("rev-parse", "--is-shallow-repository").strip() != b"false":
        raise ValueError
    return {oid.decode("ascii") for oid in git("rev-list", *args, "--").splitlines()}


def outgoing(remote, records, emails):
    commits, check_identity = set(), set()
    for line in records:
        _, new, remote_ref, old = line.split()
        if not OID.fullmatch(new) or not OID.fullmatch(old) or len(new) != len(old):
            raise ValueError
        if not new.strip(b"0"):  # A ref deletion sends no objects.
            continue
        inspect(remote_ref, emails)
        tip = commit_target(new.decode("ascii"), emails)
        if old.strip(b"0"):
            base = commit_target(old.decode("ascii"), (), check=False)
            batch = revisions(tip, "--not", base)
            check_identity.update(batch)
        else:
            batch = revisions(tip)
            # New refs share previously published ancestry. Never use cached
            # remote refs to omit a content check, only for the email baseline.
            if re.fullmatch(r"[a-zA-Z0-9._-]+", remote):
                check_identity.update(revisions(tip, "--not", "--remotes=" + remote))
            else:
                check_identity.update(batch)
        commits.update(batch)
    return commits, check_identity


def main(args):
    seen = {}
    emails = {COPYRIGHT_CONTACT}
    if args == ["--index"]:
        check_snapshot(None, seen, emails | configured_emails(), new=True)
        return
    if args == ["--history"]:
        commits, check_identity = revisions("HEAD"), set()
    elif len(args) == 2 and args[0] == "--pre-push":
        emails.update(configured_emails())
        commits, check_identity = outgoing(args[1], sys.stdin.buffer, emails)
    else:
        raise ValueError
    for rev in commits:
        # Include author, committer and trailers such as Signed-off-by.
        new = rev in check_identity
        inspect(git("cat-file", "commit", rev), emails if new else {COPYRIGHT_CONTACT})
        check_snapshot(rev, seen, emails, new=new)


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except PrivateData:
        sys.exit(1)
    except PersonalEmail:
        sys.exit(3)
    except Exception:
        # Fail closed without logging a secret from a filename or command.
        sys.exit(2)
