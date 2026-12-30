#!/usr/bin/env python3
"""CI helpers for the task gates.

Discovers task directories from the branch name and from changed
docs/work/*/verify.json files, then runs the existing tools:

    python tools/ci_task.py discover --base origin/dev --branch feature/<ID>-<slug>
    python tools/ci_task.py verify   --base origin/dev --branch feature/<ID>-<slug>
    python tools/ci_task.py review   --base origin/dev --branch feature/<ID>-<slug>
    python tools/ci_task.py check    --base origin/dev --branch feature/<ID>-<slug>

The task gate is opt-in: a project without a verify.json in a task directory simply
has nothing to check. `verify` runs tools/verify.py for every found task, then
`review` builds the bundle and checks the review gate. The review gate needs the
feature head commit in review.md; CI must check out that commit, not the synthetic
PR merge commit.
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent
ROOT = TOOLS_DIR.parent
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import sdd_common as common  # noqa: E402

EXIT_OK = 0
EXIT_FAILED = 1
EXIT_ERROR = 2

TASK_MANIFEST_RE = re.compile(r"^docs/work/([^/]+)/verify\.json$")


def _branch_name(value: str | None) -> str:
    if value:
        return value
    for key in ("GITHUB_HEAD_REF", "GITHUB_REF_NAME"):
        env = os.environ.get(key)
        if env:
            return env
    try:
        return common.current_branch(ROOT)
    except common.ToolError:
        return ""


def _branch_slug(branch: str) -> str:
    for prefix in ("refs/heads/", "feature/", "feat/"):
        if branch.startswith(prefix):
            branch = branch[len(prefix):]
    return branch


def discover_tasks(base_ref: str, branch: str, root: Path = ROOT) -> list[Path]:
    base = common.resolve_base(root, base_ref)
    changes = common.changed_files(root, base["merge_base"])
    tasks: set[Path] = set()

    # A feature branch usually has the same name as its task directory.
    slug = _branch_slug(branch)
    if slug and "/" not in slug:
        candidate = (root / "docs" / "work" / slug).resolve()
        if (candidate / "verify.json").is_file():
            tasks.add(candidate)

    # Also catch a task manifest that was added or changed in this branch.
    for change in changes:
        for key in ("path", "old_path"):
            path = change.get(key)
            if not path or not TASK_MANIFEST_RE.match(path):
                continue
            candidate = (root / path).resolve()
            if candidate.is_file():
                tasks.add(candidate.parent)

    return sorted(tasks)


def _run_tool(tool: str, args: list[str]) -> int:
    command = [sys.executable, str(TOOLS_DIR / tool), *args]
    print(f"== {' '.join(command)}", flush=True)
    return subprocess.run(command, cwd=str(ROOT)).returncode


def _verify(tasks: list[Path], base_ref: str) -> int:
    codes: list[int] = []
    for task in tasks:
        rel = common.relative_posix(ROOT, task)
        codes.append(_run_tool("verify.py", ["--task", rel, "--base", base_ref]))
    if any(code == EXIT_ERROR for code in codes):
        return EXIT_ERROR
    return EXIT_FAILED if any(code != EXIT_OK for code in codes) else EXIT_OK


def _review(tasks: list[Path]) -> int:
    codes: list[int] = []
    for task in tasks:
        rel = common.relative_posix(ROOT, task)
        bundle_code = _run_tool("review_bundle.py", ["--task", rel])
        if bundle_code != EXIT_OK:
            codes.append(bundle_code)
            continue
        codes.append(_run_tool("review_bundle.py", ["--check", "--task", rel]))
    if any(code == EXIT_ERROR for code in codes):
        return EXIT_ERROR
    return EXIT_FAILED if any(code != EXIT_OK for code in codes) else EXIT_OK


def _print_tasks(tasks: list[Path]) -> None:
    if not tasks:
        print("ci_task: no task manifests found")
        return
    print("ci_task: found task manifests:")
    for task in tasks:
        print(f"  {common.relative_posix(ROOT, task)}")


def _write_github_output(tasks: list[Path]) -> None:
    output_path = os.environ.get("GITHUB_OUTPUT")
    if not output_path:
        raise common.ToolError("--github-output needs GITHUB_OUTPUT in the environment")
    rel = [common.relative_posix(ROOT, task) for task in tasks]
    with open(output_path, "a", encoding="utf-8") as handle:
        handle.write(f"found={'true' if tasks else 'false'}\n")
        handle.write(f"count={len(tasks)}\n")
        handle.write("tasks=" + ",".join(rel) + "\n")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Discover and run task verification gates in CI.")
    parser.add_argument("command", choices=["discover", "verify", "review", "check"])
    parser.add_argument("--base", default="origin/dev", help="base ref (default: origin/dev)")
    parser.add_argument(
        "--branch",
        default=None,
        help="branch name; default: GITHUB_HEAD_REF / GITHUB_REF_NAME / current branch",
    )
    parser.add_argument(
        "--github-output",
        action="store_true",
        help="write found/count/tasks to GITHUB_OUTPUT (for conditional CI steps)",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        branch = _branch_name(args.branch)
        tasks = discover_tasks(args.base, branch)
        if args.command == "discover":
            _print_tasks(tasks)
            if args.github_output:
                _write_github_output(tasks)
            return EXIT_OK
        if args.command in ("verify", "check"):
            _print_tasks(tasks)
            code = _verify(tasks, args.base)
            if code != EXIT_OK or args.command == "verify":
                return code
        if args.command in ("review", "check"):
            _print_tasks(tasks)
            return _review(tasks)
        return EXIT_OK
    except common.ToolError as exc:
        print(f"ci_task: ERROR: {exc}", file=sys.stderr)
        return EXIT_ERROR


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
