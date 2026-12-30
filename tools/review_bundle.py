#!/usr/bin/env python3
"""Review bundle and review gate.

The lead runs this after a green tools/verify.py run. The bundle contains the
task documents, the diff, verify evidence and screenshots. A reviewer (a person
or a fresh agent) gets this bundle and read access to the repository, and writes
docs/work/<ID>/review.md. The gate checks that the review exists, approves the
current commit and has a test-run section.

Usage:
    python tools/review_bundle.py --task docs/work/<ID>
    python tools/review_bundle.py --check --task docs/work/<ID>

Exit codes:
    0 — bundle written / review gate passed;
    1 — review gate failed;
    2 — input or environment error (missing evidence, stale commit, etc.).
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import sys
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import sdd_common as common  # noqa: E402

EXIT_OK = 0
EXIT_FAILED = 1
EXIT_ERROR = 2
SCHEMA = 1

def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Build a review bundle or check the review gate."
    )
    parser.add_argument("--task", required=True, help="task directory (docs/work/<ID>-<slug>)")
    parser.add_argument("--check", action="store_true", help="check the review gate")
    parser.add_argument("--out", help="bundle directory (default: reports/review/<task dir name>)")
    parser.add_argument("--evidence", help="verify evidence directory (default: <task>/verify)")
    parser.add_argument(
        "--allow-failed",
        action="store_true",
        help="build a bundle even when verify evidence is not green",
    )
    parser.add_argument(
        "--allow-stale",
        action="store_true",
        help="build a bundle even when evidence was produced for another commit",
    )
    return parser


def _as_root_path(value: str) -> Path:
    path = Path(value)
    if not path.is_absolute():
        path = ROOT / path
    return path.resolve()


def _inside(path: Path, root: Path) -> bool:
    try:
        path.resolve().relative_to(root.resolve())
        return True
    except ValueError:
        return False


def _rel(path: Path) -> str:
    return common.relative_posix(ROOT, path)


def _bundle_rel(out_dir: Path, path: Path) -> str:
    return path.resolve().relative_to(out_dir.resolve()).as_posix()


def _write_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _read_json(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except OSError as exc:
        raise common.ToolError(f"cannot read {path}: {exc}") from exc
    except json.JSONDecodeError as exc:
        raise common.ToolError(f"invalid JSON in {path}: {exc}") from exc
    if not isinstance(data, dict):
        raise common.ToolError(f"expected a JSON object: {path}")
    return data


def _extract_section(markdown: str, title: str) -> str:
    pattern = re.compile(
        rf"^##[^\n]*{re.escape(title)}[^\n]*\n(.*?)(?=^##\s|\Z)",
        re.MULTILINE | re.DOTALL,
    )
    match = pattern.search(markdown)
    if not match:
        return ""
    body = match.group(1).strip()
    return f"## {title}\n\n{body}\n" if body else ""


def _last_verdict(text: str) -> str | None:
    matches = re.findall(r"^\s*Вердикт:\s*(.+?)\s*$", text, re.MULTILINE)
    return matches[-1] if matches else None


def _has_execution_section(text: str) -> bool:
    match = re.search(
        r"^##\s+Проверка запуском\s*$\n(.*?)(?=^##\s|\Z)",
        text,
        re.MULTILINE | re.DOTALL,
    )
    return bool(match and match.group(1).strip())


def _review_mentions_head(text: str, head: str) -> bool:
    short = head[:7].lower()
    if not short:
        return False
    lines = [
        line for line in text.splitlines()
        if re.search(r"Ветка\s*/\s*коммит", line, re.IGNORECASE)
    ]
    haystack = (lines[-1] if lines else text).lower()
    return short in haystack


def _verdict_approved(verdict: str | None) -> bool:
    if verdict is None:
        return False
    value = verdict.lower().replace("*", "").replace("`", "").strip()
    if "не одобрено" in value or "нужны правки" in value or "нужен владелец" in value:
        return False
    return "одобрено" in value


def _current_scope(
    base_commit: str,
    patterns: list[str],
    ignore: list[str],
    count_ignore: list[str],
    max_files: int | None,
) -> tuple[dict[str, Any], list[dict[str, str]]]:
    changes = common.changed_files(ROOT, base_commit)
    result = common.scope_check(
        changes,
        patterns,
        ignore=ignore,
        count_ignore=count_ignore,
        max_files=max_files,
    )
    return result, changes


def _untracked_allowed(changes: list[dict[str, str]], allowed: list[str]) -> list[str]:
    allowed_set = set(allowed)
    return sorted(
        change["path"]
        for change in changes
        if change["status"] == "??" and change["path"] in allowed_set
    )


def _fingerprint(
    base_commit: str,
    excluded: list[str],
    untracked: list[str],
) -> str:
    return common.diff_fingerprint(
        ROOT,
        base_commit,
        excluded=excluded,
        untracked_paths=untracked,
    )


def _copy_file(source: Path, destination: Path) -> None:
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, destination)


def _reset_child(out_dir: Path, name: str) -> Path:
    """Recreate one known subdirectory of the bundle; never delete anything else."""
    target = (out_dir / name).resolve()
    if target.parent != out_dir.resolve() or target.name != name:
        raise common.ToolError(f"refusing to reset unexpected path: {target}")
    if target.exists():
        shutil.rmtree(target)
    target.mkdir(parents=True, exist_ok=True)
    return target


def _bundle_task_docs(task_dir: Path, out_dir: Path) -> list[str]:
    written: list[str] = []
    task_out = _reset_child(out_dir, "task")
    for source in sorted(task_dir.glob("*.md")):
        if source.name == "review.md":
            continue
        destination = task_out / source.name
        _copy_file(source, destination)
        written.append(_bundle_rel(out_dir, destination))
    return written


def _write_untracked(changes: list[dict[str, str]], allowed: list[str], out_dir: Path) -> list[str]:
    allowed_set = set(allowed)
    written: list[str] = []
    untracked_out = _reset_child(out_dir, "untracked")
    for change in changes:
        if change["status"] != "??" or change["path"] not in allowed_set:
            continue
        source = ROOT / change["path"]
        if not source.is_file():
            continue
        destination = untracked_out / change["path"]
        _copy_file(source, destination)
        written.append(_bundle_rel(out_dir, destination))
    return written


def _write_evidence(evidence_dir: Path, out_dir: Path) -> list[str]:
    target = _reset_child(out_dir, "evidence")
    shutil.copytree(evidence_dir, target, dirs_exist_ok=True)
    return sorted(_bundle_rel(out_dir, path) for path in target.rglob("*") if path.is_file())


def _write_diff(out_dir: Path, base_commit: str, excluded: list[str]) -> list[str]:
    exclude_args: list[str] = []
    for path in sorted(set(excluded)):
        exclude_args.append(f":(exclude){path.rstrip('/')}")
    pathspec = ["--", ".", *exclude_args]
    written: list[str] = []
    diff = common.git(
        ROOT,
        "diff",
        "--no-color",
        "--find-renames",
        "--no-ext-diff",
        base_commit,
        *pathspec,
    )
    _write_text(out_dir / "diff.patch", diff.stdout)
    written.append("diff.patch")

    stat = common.git(
        ROOT,
        "diff",
        "--stat",
        "--no-color",
        "--find-renames",
        base_commit,
        *pathspec,
    )
    _write_text(out_dir / "diffstat.txt", stat.stdout)
    written.append("diffstat.txt")

    log = common.git(ROOT, "log", "--oneline", "--no-color", f"{base_commit}..HEAD")
    _write_text(out_dir / "commits.txt", log.stdout)
    written.append("commits.txt")

    status = common.git(ROOT, "status", "--short")
    _write_text(out_dir / "status.txt", status.stdout)
    written.append("status.txt")
    return written


def _bundle_readme(bundle: dict[str, Any]) -> str:
    review_file = bundle.get("review_file", "docs/work/<ID>/review.md")
    return f"""# Review bundle

Этот каталог — весь вход для ревьюера, кроме чтения репозитория. Переписка
автора реализации в бандл не входит.

- Задача: `{bundle.get('task')}`
- Коммит: `{bundle.get('head')}`
- База: `{bundle.get('base_commit')}` (merge-base `{bundle.get('merge_base')}`)
- Проверка: `{bundle['verify']['overall']}`, файл `{bundle['verify']['evidence']}`

Что смотреть:

1. `task/` — карточка, план, решения, `qa-manual.md`;
2. `acceptance.md` — критерии приёмки из карточки;
3. `diff.patch`, `diffstat.txt`, `commits.txt` — изменение;
4. `untracked/` — новые файлы, которых ещё нет в diff;
5. `evidence/verify.json`, `evidence/junit.xml`, `evidence/*.log` — вывод проверки;
6. `shots/` — снимки, если задача их приложила.

Ревьюер пишет `{review_file}` по шаблону `review-template.md`. В строке
`Ветка / коммит` должен быть текущий коммит `{bundle.get('head')}`. Гейт:
`python tools/review_bundle.py --check --task docs/work/<ID>` (или
`tools\\review_bundle.cmd`). Гейт проверяет наличие одобренного ревью, текущий
коммит, свежесть изменения и зелёный `verify.json`. Он не умеет доказать, что
ревьюер — другой человек или другой агент: это правило процесса.
"""


def generate(args: argparse.Namespace) -> int:
    task_dir = _as_root_path(args.task)
    if not task_dir.is_dir():
        raise common.ToolError(f"task directory not found: {task_dir}")
    manifest_path = task_dir / "verify.json"
    if not manifest_path.is_file():
        raise common.ToolError(f"no verify.json in {task_dir}")
    manifest = common.load_manifest(manifest_path)
    if not manifest["files"]:
        raise common.ToolError(f"verify.json has no files: {manifest_path}")

    evidence_dir = _as_root_path(args.evidence) if args.evidence else task_dir / "verify"
    evidence_file = evidence_dir / "verify.json"
    if not evidence_file.is_file():
        raise common.ToolError(f"no verification evidence: {evidence_file} (run tools/verify.py first)")
    evidence = _read_json(evidence_file)
    if evidence.get("overall") != "pass" and not args.allow_failed:
        raise common.ToolError("verification evidence is not green; rerun verify or pass --allow-failed")

    head = common.current_head(ROOT)
    if evidence.get("head") != head and not args.allow_stale:
        raise common.ToolError(
            "verification evidence is for another commit; rerun tools/verify.py on the current commit"
        )

    base_info = evidence.get("base")
    scope_evidence = evidence.get("scope")
    if not base_info or not scope_evidence or not scope_evidence.get("patterns"):
        raise common.ToolError("verification evidence has no scope/base; run verify with a task manifest")

    base_commit = base_info["merge_base"]

    out_dir = _as_root_path(args.out) if args.out else ROOT / "reports" / "review" / task_dir.name
    if out_dir == ROOT or out_dir == ROOT.parent:
        raise common.ToolError(f"refusing to use a repository root as bundle directory: {out_dir}")
    if out_dir == task_dir:
        raise common.ToolError("bundle directory must not be the task directory")
    shots_dir = task_dir / "shots"
    for guarded in (evidence_dir, shots_dir):
        if out_dir == guarded.resolve() or _inside(out_dir, guarded) or _inside(guarded, out_dir):
            raise common.ToolError("bundle directory must not overlap evidence or shots")
    out_dir.mkdir(parents=True, exist_ok=True)

    if list(manifest["files"]) != list(scope_evidence["patterns"]):
        raise common.ToolError("verify.json files changed since verification; rerun tools/verify.py")

    review_file = task_dir / "review.md"
    review_rel = _rel(review_file) if _inside(review_file, ROOT) else None
    evidence_rel = _rel(evidence_dir) if _inside(evidence_dir, ROOT) else None
    out_rel = _rel(out_dir) if _inside(out_dir, ROOT) else None

    extras: list[str] = []
    if review_rel:
        extras.append(review_rel)
    if out_rel:
        extras.append(f"{out_rel}/**")
    if evidence_rel:
        extras.append(f"{evidence_rel}/**")
    current_ignore = sorted(set(scope_evidence.get("ignore", [])) | set(extras))
    current_scope, changes = _current_scope(
        base_commit,
        list(scope_evidence["patterns"]),
        current_ignore,
        list(scope_evidence.get("count_ignore", manifest["count_ignore"])),
        scope_evidence.get("max_files"),
    )
    if current_scope["status"] != "pass":
        raise common.ToolError(
            "scope no longer passes since verification; rerun tools/verify.py before bundling"
        )

    excluded = set(scope_evidence.get("excluded", []))
    for item in (review_rel, evidence_rel, out_rel):
        if item:
            excluded.add(item)
    excluded = sorted(excluded)
    untracked = _untracked_allowed(changes, current_scope["allowed"])
    fingerprint = _fingerprint(base_commit, excluded, untracked)
    expected = scope_evidence.get("diff_sha256")
    if expected and fingerprint != expected and not args.allow_stale:
        raise common.ToolError(
            "working tree changed since verification; rerun tools/verify.py before bundling"
        )

    written: list[str] = []
    written.extend(_bundle_task_docs(task_dir, out_dir))
    _copy_file(manifest_path, out_dir / "manifest.json")
    written.append("manifest.json")
    written.extend(_write_evidence(evidence_dir, out_dir))

    shots_out = _reset_child(out_dir, "shots")
    if shots_dir.is_dir():
        shutil.copytree(shots_dir, shots_out, dirs_exist_ok=True)
        written.extend(_bundle_rel(out_dir, path) for path in shots_out.rglob("*") if path.is_file())

    written.extend(_write_diff(out_dir, base_commit, excluded))
    written.extend(_write_untracked(changes, current_scope["allowed"], out_dir))

    card = (task_dir / "card.md").read_text(encoding="utf-8") if (task_dir / "card.md").is_file() else ""
    acceptance = _extract_section(card, "Критерии приёмки")
    _write_text(
        out_dir / "acceptance.md",
        acceptance or "## Критерии приёмки\n\nВ card.md раздел не найден.\n",
    )
    written.append("acceptance.md")

    template = ROOT / "docs" / "agents" / "templates" / "review.md"
    if template.is_file():
        _copy_file(template, out_dir / "review-template.md")
        written.append("review-template.md")

    bundle: dict[str, Any] = {
        "schema": SCHEMA,
        "tool": "tools/review_bundle.py",
        "generated_at": common.utc_now(),
        "task": manifest.get("task") or task_dir.name,
        "task_dir": _rel(task_dir),
        "head": head,
        "branch": common.current_branch(ROOT),
        "base_commit": base_commit,
        "merge_base": base_info.get("merge_base", base_commit),
        "diff_sha256": fingerprint,
        "scope": {
            "patterns": list(scope_evidence["patterns"]),
            "ignore": current_ignore,
            "count_ignore": list(scope_evidence.get("count_ignore", manifest["count_ignore"])),
            "max_files": scope_evidence.get("max_files"),
            "excluded": excluded,
        },
        "verify": {
            "overall": evidence.get("overall"),
            "head": evidence.get("head"),
            "evidence": "evidence/verify.json",
        },
        "review_file": _rel(review_file),
    }
    _write_text(out_dir / "README.md", _bundle_readme(bundle))
    written.append("README.md")

    files = sorted(set(written))
    files.append("bundle.json")
    bundle["files"] = sorted(set(files))
    common.write_json(out_dir / "bundle.json", bundle)

    print(f"review bundle: {out_dir}")
    print(f"review file:   {review_file}")
    print(f"gate:          python tools/review_bundle.py --check --task {_rel(task_dir)}")
    return EXIT_OK


def check(args: argparse.Namespace) -> int:
    task_dir = _as_root_path(args.task)
    if not task_dir.is_dir():
        raise common.ToolError(f"task directory not found: {task_dir}")
    out_dir = _as_root_path(args.out) if args.out else ROOT / "reports" / "review" / task_dir.name
    bundle_file = out_dir / "bundle.json"
    if not bundle_file.is_file():
        raise common.ToolError(f"no review bundle: {bundle_file} (run review_bundle.py first)")
    bundle = _read_json(bundle_file)

    reason = ""
    head = common.current_head(ROOT)
    if bundle.get("head") != head:
        reason = "review bundle is for another commit"
    if not reason and bundle.get("task_dir") != _rel(task_dir):
        reason = "review bundle is for another task directory"
    if not reason:
        base_commit = bundle.get("base_commit")
        scope = bundle.get("scope") or {}
        if not base_commit or not scope.get("patterns"):
            reason = "review bundle has no scope/base"
        else:
            scope_result, changes = _current_scope(
                base_commit,
                list(scope.get("patterns", [])),
                list(scope.get("ignore", [])),
                list(scope.get("count_ignore", [])),
                scope.get("max_files"),
            )
            if scope_result["status"] != "pass":
                reason = "current scope check failed: " + "; ".join(scope_result.get("reasons", []))
            else:
                untracked = _untracked_allowed(changes, scope_result["allowed"])
                fingerprint = _fingerprint(
                    base_commit,
                    list(scope.get("excluded", [])),
                    untracked,
                )
                if fingerprint != bundle.get("diff_sha256"):
                    reason = "working tree changed since the bundle was generated"

    if not reason:
        evidence_file = out_dir / "evidence" / "verify.json"
        evidence = _read_json(evidence_file)
        if evidence.get("overall") != "pass":
            reason = "verification evidence in the bundle is not green"
        elif evidence.get("head") != head:
            reason = "verification evidence in the bundle is for another commit"

    expected_review = _rel(task_dir / "review.md")
    if not reason and bundle.get("review_file") != expected_review:
        reason = "review bundle names another review file"

    if not reason:
        review_file = ROOT / bundle.get("review_file", "")
        if not review_file.is_file():
            reason = f"review file not found: {review_file}"
        else:
            review = review_file.read_text(encoding="utf-8")
            verdict = _last_verdict(review)
            if not _verdict_approved(verdict):
                reason = f"review is not approved (verdict: {verdict!r})"
            elif not _review_mentions_head(review, head):
                reason = "review does not name the current commit"
            elif not _has_execution_section(review):
                reason = "review has no non-empty 'Проверка запуском' section"

    status = "fail" if reason else "pass"
    gate = {
        "schema": SCHEMA,
        "tool": "tools/review_bundle.py",
        "checked_at": common.utc_now(),
        "status": status,
        "reason": reason or None,
        "head": head,
        "bundle_head": bundle.get("head"),
        "review_file": bundle.get("review_file"),
    }
    common.write_json(out_dir / "gate.json", gate)
    if reason:
        print(f"review gate: FAIL  {reason}")
        return EXIT_FAILED
    print("review gate: PASS")
    return EXIT_OK


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        if args.check:
            return check(args)
        return generate(args)
    except common.ToolError as exc:
        print(f"review_bundle: ERROR: {exc}", file=sys.stderr)
        return EXIT_ERROR
    except Exception as exc:  # pragma: no cover - last-resort diagnostic
        print(f"review_bundle: INTERNAL ERROR: {exc}", file=sys.stderr)
        return EXIT_ERROR


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
