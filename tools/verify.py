#!/usr/bin/env python3
"""Headless task verification: scope, engine, UID, tests, C#, evidence.

Python 3 standard library only. No Node.js, no shell commands through a shell.
The same command runs locally and in CI and writes machine-readable evidence.

Exit codes:
    0 — every required check passed (checks marked not applicable are fine);
    1 — a check failed;
    2 — the check could not run (bad manifest, no Godot, broken tool, stale base).

Usage:
    python tools/verify.py                           # generic project check (CI)
    python tools/verify.py --task docs/work/<ID>    # task manifest: verify.json
    python tools/verify.py --files scripts/x.gd --files tests/unit/test_x.gd
    python tools/verify.py --task docs/work/<ID> --base dev
"""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import run_tests  # noqa: E402
import sdd_common as common  # noqa: E402

EXIT_OK = 0
EXIT_FAILED = 1
EXIT_ERROR = 2
SCHEMA = 1
ANSI_RE = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


def _display_path(path: Path) -> str:
    try:
        return common.relative_posix(ROOT, path)
    except ValueError:
        return str(path)


def _clean_output(text: str) -> str:
    return ANSI_RE.sub("", text)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Verification gate: scope, Godot import, .uid sidecars, GdUnit4 tests, "
            "dotnet build for C#. Writes JSON, JUnit XML and logs."
        )
    )
    parser.add_argument("--task", help="task directory (docs/work/<ID>-<slug>)")
    parser.add_argument("--manifest", help="path to verify.json (default: <task>/verify.json)")
    parser.add_argument(
        "--files",
        action="append",
        default=None,
        metavar="PATTERN",
        help="declared file or glob; repeatable; overrides the manifest's files",
    )
    parser.add_argument("--base", help="base git ref (default: manifest base or auto)")
    parser.add_argument("--godot", help="path to the Godot executable")
    parser.add_argument("--tests", help="GdUnit4 target; default: manifest tests or res://tests")
    parser.add_argument("--out", help="evidence directory (default: <task>/verify or reports/verify)")
    parser.add_argument("--verbose", action="store_true", help="print complete command output")
    return parser


class Reporter:
    def __init__(self, out_dir: Path) -> None:
        self.out_dir = out_dir
        self.lines: list[str] = []

    def say(self, text: str = "") -> None:
        self.lines.append(text)
        print(text, flush=True)

    def write(self) -> None:
        self.out_dir.mkdir(parents=True, exist_ok=True)
        (self.out_dir / "verify.log").write_text(
            "\n".join(self.lines) + "\n", encoding="utf-8"
        )


def _as_root_path(value: str) -> Path:
    path = Path(value)
    if not path.is_absolute():
        path = ROOT / path
    return path.resolve()


def _tail(text: str, lines: int = 12) -> list[str]:
    parts = text.splitlines()
    return parts[-lines:] if len(parts) > lines else parts


def _run_command(
    command: list[str],
    *,
    log_path: Path,
    verbose: bool,
    timeout: int | None = None,
) -> tuple[int, str]:
    try:
        proc = subprocess.run(
            command,
            cwd=str(ROOT),
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
        code = proc.returncode
        output = proc.stdout or ""
    except FileNotFoundError as exc:
        log_path.parent.mkdir(parents=True, exist_ok=True)
        log_path.write_text(f"command not found: {exc}\n", encoding="utf-8")
        raise common.ToolError(f"command not found: {command[0]}") from exc
    except subprocess.TimeoutExpired as exc:
        output = (exc.stdout or "") if isinstance(exc.stdout, str) else ""
        log_path.parent.mkdir(parents=True, exist_ok=True)
        log_path.write_text(output + f"\nTIMEOUT after {timeout}s\n", encoding="utf-8")
        raise common.ToolError(f"command timed out after {timeout}s: {' '.join(command)}") from exc

    output = _clean_output(output)
    log_path.parent.mkdir(parents=True, exist_ok=True)
    log_path.write_text(output, encoding="utf-8")
    if verbose:
        print(output, end="", flush=True)
    return code, output


def _check(
    name: str,
    status: str,
    **details: Any,
) -> dict[str, Any]:
    item: dict[str, Any] = {"name": name, "status": status}
    item.update(details)
    return item


def _import_check(
    godot: str | None,
    out_dir: Path,
    reporter: Reporter,
    verbose: bool,
) -> dict[str, Any]:
    if godot is None:
        reporter.say("import   ERROR  Godot not found")
        return _check("import", "error", reason="Godot not found (--godot or GODOT_BIN)")

    command = [godot, "--headless", "--path", ".", "--import"]
    try:
        code, output = _run_command(command, log_path=out_dir / "import.log", verbose=verbose)
    except common.ToolError as exc:
        reporter.say(f"import   ERROR  {exc}")
        return _check("import", "error", reason=str(exc), command=command, log="import.log")
    errors = [line for line in output.splitlines() if run_tests.IMPORT_ERROR.search(line)]
    if code != 0:
        reason = f"import exited with code {code}"
    elif errors:
        reason = f"{len(errors)} script/import error(s) in output"
    else:
        reason = ""
    status = "fail" if reason else "pass"
    if status == "pass":
        reporter.say("import   PASS")
    else:
        reporter.say(f"import   FAIL  {reason}")
        for line in _tail("\n".join(errors) if errors else output, 8):
            reporter.say(f"   {line}")
    return _check(
        "import",
        status,
        reason=reason or None,
        exit_code=code,
        command=command,
        log="import.log",
        errors=errors[:20],
    )


def _scope_check(
    args: argparse.Namespace,
    manifest: dict[str, Any],
    patterns: list[str],
    manifest_path: Path | None,
    task_dir: Path | None,
    out_dir: Path,
    reporter: Reporter,
) -> tuple[dict[str, Any], dict[str, Any] | None]:
    if not patterns:
        reporter.say("scope    N/A    no task manifest or --files")
        return (
            _check("scope", "not_applicable", reason="no task manifest or --files"),
            None,
        )

    base_info = common.resolve_base(ROOT, args.base or manifest.get("base"))
    ignore = list(manifest.get("ignore", []))
    if manifest_path is not None:
        try:
            ignore.append(common.relative_posix(ROOT, manifest_path))
        except ValueError:
            pass
    try:
        ignore.append(common.relative_posix(ROOT, out_dir) + "/**")
    except ValueError:
        pass

    changes = common.changed_files(ROOT, base_info["merge_base"])
    result = common.scope_check(
        changes,
        patterns,
        ignore=ignore,
        count_ignore=manifest.get("count_ignore", ["**/*.uid", "**/*.import"]),
        max_files=manifest.get("max_files"),
    )
    reporter.say(
        f"scope    {result['status'].upper():<5}  "
        f"changed={len(result['changed'])} counted={result['count']}"
        + (f"/{result['max_files']}" if result["max_files"] is not None else "")
        + f" base={base_info['base_input']} ({base_info['merge_base'][:8]})"
    )
    if result["out_of_scope"]:
        reporter.say("   out of scope:")
        for path in result["out_of_scope"]:
            reporter.say(f"     {path}")
    for reason in result["reasons"]:
        reporter.say(f"   {reason}")

    excluded: list[str] = []
    if task_dir is not None:
        try:
            excluded.append(common.relative_posix(ROOT, task_dir / "review.md"))
        except ValueError:
            pass
    try:
        excluded.append(common.relative_posix(ROOT, out_dir))
    except ValueError:
        pass

    allowed_set = set(result["allowed"])
    untracked_allowed = [
        change["path"]
        for change in changes
        if change["status"] == "??" and change["path"] in allowed_set
    ]
    fingerprint = common.diff_fingerprint(
        ROOT,
        base_info["merge_base"],
        excluded=excluded,
        untracked_paths=untracked_allowed,
    )

    scope = _check(
        "scope",
        result["status"],
        base=base_info["base_input"],
        base_commit=base_info["base_commit"],
        merge_base=base_info["merge_base"],
        auto_base=base_info["auto"],
        patterns=list(patterns),
        ignore=ignore,
        changed=result["changed"],
        allowed=result["allowed"],
        sidecars=result["sidecars"],
        out_of_scope=result["out_of_scope"],
        ignored=result["ignored"],
        count=result["count"],
        max_files=result["max_files"],
        count_ignore=result["count_ignore"],
        reasons=result["reasons"],
        changes=changes,
        diff_sha256=fingerprint,
        excluded=excluded,
    )
    return scope, base_info


def _uid_check(reporter: Reporter) -> dict[str, Any]:
    files = common.find_files(ROOT, {".gd", ".cs", ".gdshader", ".gdshaderinc"})
    missing: list[str] = []
    for path in files:
        if not path.with_name(path.name + ".uid").is_file():
            missing.append(common.relative_posix(ROOT, path))
    if missing:
        reporter.say(f"uid      FAIL  {len(missing)} script/shader file(s) without .uid")
        for path in missing[:10]:
            reporter.say(f"   {path}")
        if len(missing) > 10:
            reporter.say(f"   ... and {len(missing) - 10} more")
        return _check("uid", "fail", files=len(files), missing=missing)
    reporter.say(f"uid      PASS  {len(files)} script/shader file(s)")
    return _check("uid", "pass", files=len(files), missing=[])


def _report_dirs() -> set[Path]:
    reports = ROOT / "reports"
    if not reports.is_dir():
        return set()
    return {path for path in reports.iterdir() if path.is_dir() and path.name.startswith("report_")}


def _tests_check(
    args: argparse.Namespace,
    manifest: dict[str, Any],
    godot: str | None,
    out_dir: Path,
    reporter: Reporter,
    verbose: bool,
) -> dict[str, Any]:
    if godot is None:
        reporter.say("tests    ERROR  Godot not found")
        return _check("tests", "error", reason="Godot not found")

    target = args.tests or manifest.get("tests") or run_tests.DEFAULT_TARGET
    before = _report_dirs()
    command = [
        sys.executable,
        str(TOOLS_DIR / "run_tests.py"),
        "--skip-import",
        "--godot",
        godot,
        target,
    ]
    try:
        code, output = _run_command(
            command,
            log_path=out_dir / "tests.log",
            verbose=verbose,
            timeout=1800,
        )
    except common.ToolError as exc:
        reporter.say(f"tests    ERROR  {exc}")
        return _check("tests", "error", reason=str(exc), target=target, log="tests.log")
    after = _report_dirs()
    new_reports = sorted(after - before)
    report_files = [path / "results.xml" for path in new_reports if (path / "results.xml").is_file()]

    reason = ""
    totals: dict[str, int] = {"tests": 0, "failures": 0, "errors": 0, "skipped": 0, "suites": 0}
    if not report_files:
        reason = "GdUnit4 produced no JUnit report"
    else:
        try:
            totals = common.merge_junit(report_files, out_dir / "junit.xml")
        except common.ToolError as exc:
            reporter.say(f"tests    ERROR  {exc}")
            return _check("tests", "error", reason=str(exc), exit_code=code, log="tests.log")
        if totals["tests"] == 0:
            reason = "no tests ran (0 test cases in the report)"
        elif totals["failures"] or totals["errors"]:
            reason = f"{totals['failures']} failure(s), {totals['errors']} error(s)"
        elif code != 0:
            reason = f"test runner exited with code {code}"
    if not reason and code == 2:
        reason = "test runner could not start"

    status = "error" if code == 2 else ("fail" if reason else "pass")
    if status == "pass":
        reporter.say(
            f"tests    PASS  {totals['tests']} test(s), {totals['suites']} suite(s)"
        )
        for line in _tail(output, 5):
            reporter.say(f"   {line}")
    else:
        reporter.say(f"tests    {status.upper():<5}  {reason}")
        for line in _tail(output, 20):
            reporter.say(f"   {line}")

    return _check(
        "tests",
        status,
        reason=reason or None,
        target=target,
        command=command,
        exit_code=code,
        tests=totals["tests"],
        failures=totals["failures"],
        errors=totals["errors"],
        skipped=totals["skipped"],
        suites=totals["suites"],
        log="tests.log",
        junit="junit.xml" if report_files else None,
    )


def _dotnet_check(
    out_dir: Path,
    reporter: Reporter,
    verbose: bool,
) -> dict[str, Any]:
    projects = common.find_files(ROOT, {".csproj"})
    sources = common.find_files(ROOT, {".cs"})
    if not projects:
        if sources:
            reporter.say("dotnet   FAIL  C# sources exist but no .csproj")
            return _check(
                "dotnet",
                "fail",
                reason="C# sources exist but no .csproj",
                projects=[],
                sources=len(sources),
            )
        reporter.say("dotnet   N/A   no C# project")
        return _check("dotnet", "not_applicable", reason="no C# project")

    dotnet = shutil.which("dotnet")
    if dotnet is None:
        reporter.say("dotnet   ERROR  dotnet not found")
        return _check("dotnet", "error", reason="dotnet not found", projects=[
            common.relative_posix(ROOT, project) for project in projects
        ])

    logs: list[str] = []
    for index, project in enumerate(projects, start=1):
        rel = common.relative_posix(ROOT, project)
        command = [dotnet, "build", rel, "--nologo", "--verbosity", "minimal"]
        log_path = out_dir / ("dotnet.log" if len(projects) == 1 else f"dotnet-{index}.log")
        try:
            code, output = _run_command(command, log_path=log_path, verbose=verbose)
        except common.ToolError as exc:
            reporter.say(f"dotnet   ERROR  {rel}: {exc}")
            return _check(
                "dotnet",
                "error",
                reason=str(exc),
                projects=[common.relative_posix(ROOT, p) for p in projects],
                logs=logs + [log_path.name],
            )
        logs.append(log_path.name)
        if code != 0:
            reporter.say(f"dotnet   FAIL  {rel} (exit {code})")
            for line in _tail(output, 12):
                reporter.say(f"   {line}")
            return _check(
                "dotnet",
                "fail",
                reason=f"dotnet build failed for {rel}",
                projects=[common.relative_posix(ROOT, p) for p in projects],
                logs=logs,
                exit_code=code,
            )

    reporter.say(f"dotnet   PASS  {len(projects)} project(s)")
    return _check(
        "dotnet",
        "pass",
        projects=[common.relative_posix(ROOT, p) for p in projects],
        logs=logs,
    )


def _expand(command: list[str]) -> list[str]:
    return [
        part.replace("{python}", sys.executable).replace("{root}", str(ROOT))
        for part in command
    ]


def _custom_checks(
    manifest: dict[str, Any],
    out_dir: Path,
    reporter: Reporter,
    verbose: bool,
) -> list[dict[str, Any]]:
    results: list[dict[str, Any]] = []
    for index, item in enumerate(manifest.get("checks", []), start=1):
        name = item["name"]
        safe = re.sub(r"[^A-Za-z0-9_.-]+", "_", name)
        log_name = f"check-{index}-{safe}.log"
        command = _expand(item["command"])
        try:
            code, output = _run_command(
                command,
                log_path=out_dir / log_name,
                verbose=verbose,
            )
        except common.ToolError as exc:
            reporter.say(f"check    ERROR  {name}: {exc}")
            results.append(_check(f"check:{name}", "error", reason=str(exc), log=log_name))
            continue
        status = "pass" if code == 0 else "fail"
        if status == "pass":
            reporter.say(f"check    PASS  {name}")
        else:
            reporter.say(f"check    FAIL  {name} (exit {code})")
            for line in _tail(output, 10):
                reporter.say(f"   {line}")
        results.append(
            _check(
                f"check:{name}",
                status,
                exit_code=code,
                command=command,
                log=log_name,
            )
        )
    return results


def _results(
    manifest: dict[str, Any],
    task_dir: Path | None,
    manifest_path: Path | None,
    out_dir: Path,
    patterns: list[str],
    checks: list[dict[str, Any]],
    scope: dict[str, Any] | None,
    base_info: dict[str, Any] | None,
    head: str,
    branch: str,
    started_at: str,
    finished_at: str,
) -> dict[str, Any]:
    statuses = [check["status"] for check in checks]
    if "error" in statuses:
        overall = "error"
        exit_code = EXIT_ERROR
    elif "fail" in statuses:
        overall = "fail"
        exit_code = EXIT_FAILED
    else:
        overall = "pass"
        exit_code = EXIT_OK

    payload: dict[str, Any] = {
        "schema": SCHEMA,
        "tool": "tools/verify.py",
        "started_at": started_at,
        "finished_at": finished_at,
        "task": manifest.get("task") or (task_dir.name if task_dir else None),
        "task_dir": _display_path(task_dir) if task_dir else None,
        "manifest": _display_path(manifest_path) if manifest_path else None,
        "base": base_info,
        "branch": branch,
        "head": head,
        "files": list(patterns),
        "scope": scope,
        "checks": checks,
        "overall": overall,
        "exit_code": exit_code,
        "evidence_dir": common.relative_posix(ROOT, out_dir) if _inside(out_dir, ROOT) else str(out_dir),
    }
    return payload


def _inside(path: Path, root: Path) -> bool:
    try:
        path.resolve().relative_to(root.resolve())
        return True
    except ValueError:
        return False


def run(args: argparse.Namespace) -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")

    common.ensure_git_repo(ROOT)

    task_dir: Path | None = None
    if args.task:
        task_dir = _as_root_path(args.task)
        if not task_dir.is_dir():
            raise common.ToolError(f"task directory not found: {task_dir}")

    manifest_path: Path | None = None
    if args.manifest:
        manifest_path = _as_root_path(args.manifest)
        if not manifest_path.is_file():
            raise common.ToolError(f"manifest not found: {manifest_path}")
    elif task_dir is not None:
        candidate = task_dir / "verify.json"
        if candidate.is_file():
            manifest_path = candidate

    manifest: dict[str, Any] = {}
    if manifest_path is not None:
        manifest = common.load_manifest(manifest_path)
        if task_dir is None:
            task_dir = manifest_path.parent

    patterns = list(args.files) if args.files else list(manifest.get("files", []))
    if args.files:
        patterns = [pattern.strip() for pattern in args.files if pattern.strip()]
    if not patterns and task_dir is not None and manifest_path is not None:
        raise common.ToolError(f"manifest has no files: {manifest_path}")
    if not patterns and task_dir is not None and manifest_path is None:
        raise common.ToolError(
            f"no verify.json in {task_dir}; pass --files or add a manifest"
        )
    if manifest_path is not None and not patterns:
        raise common.ToolError(f"manifest has no files: {manifest_path}")

    if args.out:
        out_dir = _as_root_path(args.out)
    elif task_dir is not None:
        out_dir = task_dir / "verify"
    else:
        out_dir = ROOT / "reports" / "verify"
    out_dir.mkdir(parents=True, exist_ok=True)

    started_at = common.utc_now()
    reporter = Reporter(out_dir)

    branch = common.current_branch(ROOT)
    head = common.current_head(ROOT)
    reporter.say(f"verify: task={manifest.get('task') or (task_dir.name if task_dir else 'generic')}")
    reporter.say(f"verify: branch={branch} head={head[:12]}")
    if task_dir is not None:
        reporter.say(f"verify: task dir={_display_path(task_dir)}")
    reporter.say(f"verify: evidence={_display_path(out_dir)}")
    if not patterns:
        reporter.say("verify: no manifest/files; scope check is not applicable (generic mode)")

    godot = run_tests.find_godot(args.godot)
    if godot is not None:
        reporter.say(f"verify: godot={godot}")

    checks: list[dict[str, Any]] = []
    scope: dict[str, Any] | None = None
    base_info: dict[str, Any] | None = None

    checks.append(_import_check(godot, out_dir, reporter, args.verbose))

    try:
        scope, base_info = _scope_check(
            args,
            manifest,
            patterns,
            manifest_path,
            task_dir,
            out_dir,
            reporter,
        )
        checks.append(scope)
    except common.ToolError as exc:
        reporter.say(f"scope    ERROR  {exc}")
        checks.append(_check("scope", "error", reason=str(exc)))
    if base_info is not None:
        reporter.say(
            f"verify: base={base_info['base_input']} merge-base={base_info['merge_base'][:12]}"
        )

    checks.append(_uid_check(reporter))
    checks.append(_tests_check(args, manifest, godot, out_dir, reporter, args.verbose))
    checks.append(_dotnet_check(out_dir, reporter, args.verbose))
    checks.extend(_custom_checks(manifest, out_dir, reporter, args.verbose))

    finished_at = common.utc_now()
    payload = _results(
        manifest,
        task_dir,
        manifest_path,
        out_dir,
        patterns,
        checks,
        scope,
        base_info,
        head,
        branch,
        started_at,
        finished_at,
    )
    common.write_json(out_dir / "verify.json", payload)
    reporter.say("")
    reporter.say(f"overall: {payload['overall'].upper()}")
    reporter.say(f"evidence: {out_dir / 'verify.json'}")
    reporter.write()

    return payload["exit_code"]


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return run(args)
    except common.ToolError as exc:
        print(f"verify: ERROR: {exc}", file=sys.stderr)
        return EXIT_ERROR
    except Exception as exc:  # pragma: no cover - last-resort diagnostic
        print(f"verify: INTERNAL ERROR: {exc}", file=sys.stderr)
        return EXIT_ERROR


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
