#!/usr/bin/env python3
"""Общие функции для tools/verify.py и tools/review_bundle.py.

Только стандартная библиотека Python 3. Node.js и сторонние пакеты не нужны.
Модуль не запускается сам: это библиотека для двух CLI-скриптов рядом.
"""

from __future__ import annotations

import copy
import hashlib
import json
import os
import re
import subprocess
from datetime import datetime, timezone
from functools import lru_cache
from pathlib import Path
from typing import Any, Iterable, Sequence
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent

# Third-party and generated trees are not part of the project's own scope checks.
EXCLUDED_DIRS = {
    ".git",
    ".godot",
    "addons",
    "reports",
    "build",
    "export",
    "node_modules",
    ".tmp",
    "__pycache__",
    ".venv",
    "venv",
}

# Godot 4.4+ writes a .uid sidecar next to every script/shader it imports.
UID_SUFFIXES = (".uid",)
SIDECAR_SUFFIXES = (".uid", ".import")


class ToolError(RuntimeError):
    """Environment or input problem (exit code 2), not a failed check."""


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def git(root: Path, *args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    proc = subprocess.run(
        ["git", "-c", "core.quotepath=false", *args],
        cwd=str(root),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if check and proc.returncode != 0:
        detail = (proc.stderr or proc.stdout).strip()
        raise ToolError(f"git {' '.join(args)} failed: {detail}")
    return proc


def git_text(root: Path, *args: str, check: bool = True) -> str:
    return git(root, *args, check=check).stdout.strip()


def git_bytes(root: Path, *args: str, check: bool = True) -> bytes:
    proc = subprocess.run(
        ["git", "-c", "core.quotepath=false", *args],
        cwd=str(root),
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if check and proc.returncode != 0:
        detail = proc.stderr.decode("utf-8", "replace").strip()
        raise ToolError(f"git {' '.join(args)} failed: {detail}")
    return proc.stdout


def ensure_git_repo(root: Path) -> None:
    proc = git(root, "rev-parse", "--is-inside-work-tree", check=False)
    if proc.returncode != 0 or proc.stdout.strip() != "true":
        raise ToolError(f"{root} is not a git work tree")


def current_branch(root: Path) -> str:
    return git_text(root, "rev-parse", "--abbrev-ref", "HEAD")


def current_head(root: Path) -> str:
    return git_text(root, "rev-parse", "HEAD")


def resolve_base(root: Path, base: str | None = None) -> dict[str, Any]:
    """Resolve --base and return the commit used for the task diff.

    Without --base: on a feature branch the merge-base with origin/dev (or dev)
    is used, so committed work on the branch is included. On dev/main the base is
    HEAD, i.e. only uncommitted changes. A task manifest should name its base
    when the branch is based on another feature branch.
    """
    ensure_git_repo(root)
    branch = current_branch(root)
    auto = base is None
    base_input = base
    if base_input is None:
        if branch in ("dev", "main", "HEAD"):
            base_input = "HEAD"
        else:
            for candidate in ("origin/dev", "dev"):
                probe = git(root, "rev-parse", "--verify", f"{candidate}^{{commit}}", check=False)
                if probe.returncode == 0:
                    base_input = candidate
                    break
            if base_input is None:
                base_input = "HEAD"

    proc = git(root, "rev-parse", "--verify", f"{base_input}^{{commit}}", check=False)
    if proc.returncode != 0:
        raise ToolError(f"base ref not found: {base_input}")
    base_commit = proc.stdout.strip()

    merge_base = base_commit
    mb = git(root, "merge-base", base_commit, "HEAD", check=False)
    if mb.returncode == 0 and mb.stdout.strip():
        merge_base = mb.stdout.strip()

    head = current_head(root)
    dirty = bool(git_text(root, "status", "--porcelain"))
    return {
        "branch": branch,
        "base_input": base_input,
        "base_commit": base_commit,
        "merge_base": merge_base,
        "head": head,
        "auto": auto,
        "dirty": dirty,
    }


def _parse_name_status_z(text: str) -> list[dict[str, str]]:
    """Parse `git diff --name-status -z` output.

    Rename entries carry both the old and the new path; the scope check must
    allow both, otherwise a rename is treated as an unauthorized delete.
    """
    parts = text.split("\0")
    changes: list[dict[str, str]] = []
    index = 0
    while index < len(parts):
        token = parts[index]
        index += 1
        if not token:
            continue
        if token[0] in ("R", "C"):
            if index + 1 >= len(parts):
                break
            old_path = parts[index]
            new_path = parts[index + 1]
            index += 2
            changes.append({"status": token, "path": new_path, "old_path": old_path})
        else:
            if index >= len(parts):
                break
            changes.append({"status": token, "path": parts[index]})
            index += 1
    return changes


def changed_files(root: Path, base_commit: str) -> list[dict[str, str]]:
    """All tracked changes relative to base_commit plus untracked files."""
    raw = git(
        root,
        "diff",
        "--name-status",
        "-z",
        "-M",
        "--no-ext-diff",
        base_commit,
    ).stdout
    changes = _parse_name_status_z(raw)

    untracked = git(root, "ls-files", "--others", "--exclude-standard", "-z").stdout
    for path in untracked.split("\0"):
        if path:
            changes.append({"status": "??", "path": path})

    # Deduplicate while keeping a deterministic order.
    seen: set[tuple[str, str, str]] = set()
    unique: list[dict[str, str]] = []
    for item in changes:
        key = (item.get("status", ""), item.get("path", ""), item.get("old_path", ""))
        if key in seen:
            continue
        seen.add(key)
        unique.append(item)
    unique.sort(key=lambda item: (item.get("path", ""), item.get("status", "")))
    return unique


def change_paths(changes: Iterable[dict[str, str]]) -> list[str]:
    paths: set[str] = set()
    for change in changes:
        if change.get("path"):
            paths.add(change["path"])
        if change.get("old_path"):
            paths.add(change["old_path"])
    return sorted(paths)


@lru_cache(maxsize=512)
def _glob_regex(pattern: str) -> re.Pattern[str]:
    pattern = pattern.replace("\\", "/")
    if pattern.endswith("/"):
        pattern += "**"
    out: list[str] = ["^"]
    index = 0
    while index < len(pattern):
        char = pattern[index]
        if char == "*":
            if index + 1 < len(pattern) and pattern[index + 1] == "*":
                index += 2
                if index < len(pattern) and pattern[index] == "/":
                    out.append("(?:.*/)?")
                    index += 1
                else:
                    out.append(".*")
            else:
                out.append("[^/]*")
                index += 1
        elif char == "?":
            out.append("[^/]")
            index += 1
        else:
            out.append(re.escape(char))
            index += 1
    out.append("$")
    return re.compile("".join(out))


def glob_match(path: str, pattern: str) -> bool:
    normalized = path.replace("\\", "/")
    return bool(_glob_regex(pattern).match(normalized))


def matches_any(path: str, patterns: Sequence[str]) -> bool:
    return any(glob_match(path, pattern) for pattern in patterns)


def _is_allowed_sidecar(path: str, patterns: Sequence[str]) -> bool:
    for suffix in SIDECAR_SUFFIXES:
        if path.endswith(suffix):
            base = path[: -len(suffix)]
            if matches_any(base, patterns):
                return True
    return False


def scope_check(
    changes: Sequence[dict[str, str]],
    patterns: Sequence[str],
    *,
    ignore: Sequence[str] = (),
    count_ignore: Sequence[str] = (),
    max_files: int | None = None,
) -> dict[str, Any]:
    """Check that every changed path is declared or is a declared file's sidecar."""
    changed = change_paths(changes)
    ignored: list[str] = []
    allowed: list[str] = []
    sidecars: list[str] = []
    out_of_scope: list[str] = []

    for path in changed:
        if matches_any(path, ignore):
            ignored.append(path)
            continue
        if matches_any(path, patterns):
            allowed.append(path)
            continue
        if _is_allowed_sidecar(path, patterns):
            allowed.append(path)
            sidecars.append(path)
            continue
        out_of_scope.append(path)

    counted = [
        path
        for path in changed
        if not matches_any(path, ignore) and not matches_any(path, count_ignore)
    ]
    count = len(counted)
    reasons: list[str] = []
    if out_of_scope:
        reasons.append("changed files outside the declared scope")
    if max_files is not None and count > max_files:
        reasons.append(f"changed files count {count} exceeds max_files {max_files}")

    return {
        "status": "fail" if reasons else "pass",
        "patterns": list(patterns),
        "ignore": list(ignore),
        "count_ignore": list(count_ignore),
        "changed": changed,
        "ignored": ignored,
        "allowed": allowed,
        "sidecars": sidecars,
        "out_of_scope": out_of_scope,
        "count": count,
        "max_files": max_files,
        "reasons": reasons,
    }


def _require_list(value: Any, field: str) -> list[Any]:
    if value is None:
        return []
    if not isinstance(value, list):
        raise ToolError(f"manifest field '{field}' must be a list")
    return value


def load_manifest(manifest_path: Path) -> dict[str, Any]:
    try:
        data = json.loads(manifest_path.read_text(encoding="utf-8"))
    except OSError as exc:
        raise ToolError(f"cannot read manifest {manifest_path}: {exc}") from exc
    except json.JSONDecodeError as exc:
        raise ToolError(f"invalid JSON in {manifest_path}: {exc}") from exc
    if not isinstance(data, dict):
        raise ToolError(f"manifest must be a JSON object: {manifest_path}")

    files = _require_list(data.get("files"), "files")
    if not all(isinstance(item, str) and item.strip() for item in files):
        raise ToolError("manifest 'files' must contain non-empty strings")

    ignore = _require_list(data.get("ignore"), "ignore")
    if not all(isinstance(item, str) and item.strip() for item in ignore):
        raise ToolError("manifest 'ignore' must contain non-empty strings")

    count_ignore = data.get("count_ignore")
    if count_ignore is None:
        count_ignore = ["**/*.uid", "**/*.import"]
    else:
        count_ignore = _require_list(count_ignore, "count_ignore")
        if not all(isinstance(item, str) and item.strip() for item in count_ignore):
            raise ToolError("manifest 'count_ignore' must contain non-empty strings")

    max_files = data.get("max_files")
    if max_files is not None:
        if isinstance(max_files, bool) or not isinstance(max_files, int) or max_files < 1:
            raise ToolError("manifest 'max_files' must be a positive integer")

    base = data.get("base")
    if base is not None and not isinstance(base, str):
        raise ToolError("manifest 'base' must be a string")

    tests = data.get("tests")
    if tests is not None and not isinstance(tests, str):
        raise ToolError("manifest 'tests' must be a string")

    checks = _require_list(data.get("checks"), "checks")
    normalized_checks: list[dict[str, Any]] = []
    for index, item in enumerate(checks, start=1):
        if not isinstance(item, dict):
            raise ToolError(f"manifest 'checks[{index}]' must be an object")
        command = item.get("command")
        if not isinstance(command, list) or not command or not all(
            isinstance(part, str) and part != "" for part in command
        ):
            raise ToolError(f"manifest 'checks[{index}].command' must be a non-empty string array")
        name = item.get("name") or f"check-{index}"
        if not isinstance(name, str) or not name.strip():
            raise ToolError(f"manifest 'checks[{index}].name' must be a string")
        normalized_checks.append(
            {
                "name": name,
                "command": list(command),
                "required": bool(item.get("required", True)),
            }
        )

    task = data.get("task")
    if task is not None and not isinstance(task, str):
        raise ToolError("manifest 'task' must be a string")

    return {
        "version": data.get("version", 1),
        "task": task,
        "base": base,
        "files": list(files),
        "ignore": list(ignore),
        "count_ignore": list(count_ignore),
        "max_files": max_files,
        "tests": tests,
        "checks": normalized_checks,
        "raw": data,
    }


def find_files(
    root: Path,
    suffixes: Iterable[str],
    excluded_dirs: Iterable[str] = EXCLUDED_DIRS,
) -> list[Path]:
    wanted = {suffix.lower() for suffix in suffixes}
    excluded = set(excluded_dirs)
    found: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [name for name in dirnames if name not in excluded]
        for filename in filenames:
            if Path(filename).suffix.lower() in wanted:
                found.append(Path(dirpath) / filename)
    return sorted(found)


def relative_posix(root: Path, path: Path) -> str:
    return path.resolve().relative_to(root.resolve()).as_posix()


def write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def is_excluded_path(path: str, excluded: Iterable[str]) -> bool:
    """True when a repository-relative path is an exact excluded path or under one."""
    for item in excluded:
        item = item.rstrip("/")
        if not item:
            continue
        if path == item or path.startswith(item + "/"):
            return True
    return False


def diff_fingerprint(
    root: Path,
    base_commit: str,
    *,
    excluded: Iterable[str] = (),
    untracked_paths: Iterable[str] = (),
) -> str:
    """Hash the working tree change relative to base_commit.

    The review file and evidence directory are excluded: a reviewer writes one
    and may re-run verification, and neither is a code change. Tracked files
    excluded through Git pathspecs; untracked files via the supplied paths.
    """
    excluded_list = sorted({path.replace("\\", "/").strip("/") for path in excluded if path})
    args = [
        "diff",
        "--no-color",
        "--find-renames",
        "--no-ext-diff",
        "--binary",
        base_commit,
        "--",
        ".",
    ]
    for path in excluded_list:
        args.append(f":(exclude){path}")
    digest = hashlib.sha256()
    digest.update(git_bytes(root, *args))
    for path in sorted(set(untracked_paths)):
        if is_excluded_path(path, excluded_list):
            continue
        digest.update(b"\0UNTRACKED\0")
        digest.update(path.encode("utf-8"))
        file_path = root / path
        if file_path.is_file():
            digest.update(b"\0")
            with file_path.open("rb") as handle:
                for chunk in iter(lambda: handle.read(1024 * 1024), b""):
                    digest.update(chunk)
        else:
            digest.update(b"\0MISSING\0")
    return digest.hexdigest()


def _parse_junit_file(path: Path) -> tuple[ET.Element, dict[str, int]]:
    root = ET.parse(path).getroot()
    cases = root.findall(".//testcase")
    totals = {
        "tests": len(cases),
        "failures": sum(1 for case in cases if case.find("failure") is not None),
        "errors": sum(1 for case in cases if case.find("error") is not None),
        "skipped": sum(1 for case in cases if case.find("skipped") is not None),
    }
    return root, totals


def merge_junit(paths: Sequence[Path], out_path: Path) -> dict[str, Any]:
    """Merge GdUnit4 JUnit reports into one XML file and return totals."""
    totals = {"tests": 0, "failures": 0, "errors": 0, "skipped": 0}
    suites: list[ET.Element] = []
    for path in paths:
        try:
            root, file_totals = _parse_junit_file(path)
        except (OSError, ET.ParseError) as exc:
            raise ToolError(f"cannot read JUnit report {path}: {exc}") from exc
        for key in totals:
            totals[key] += file_totals[key]
        if root.tag == "testsuite":
            suites.append(copy.deepcopy(root))
        else:
            for child in list(root):
                if child.tag == "testsuite":
                    suites.append(copy.deepcopy(child))

    merged = ET.Element(
        "testsuites",
        {
            "name": "verify",
            "tests": str(totals["tests"]),
            "failures": str(totals["failures"]),
            "errors": str(totals["errors"]),
            "skipped": str(totals["skipped"]),
        },
    )
    for suite in suites:
        merged.append(suite)
    ET.indent(merged, space="  ")
    out_path.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(merged).write(out_path, encoding="utf-8", xml_declaration=True)
    totals["suites"] = len(suites)
    return totals
