"""Unit tests for tools/verify.py and tools/review_bundle.py.

Run with:
    python -m unittest discover -s tools/tests -p "test_*.py"
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TOOLS = ROOT / "tools"
if str(TOOLS) not in sys.path:
    sys.path.insert(0, str(TOOLS))

import ci_task  # noqa: E402
import review_bundle as rb  # noqa: E402
import sdd_common as common  # noqa: E402
import verify  # noqa: E402


def _git(root: Path, *args: str) -> None:
    subprocess.run(
        ["git", "-C", str(root), *args],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )


def _make_repo(testcase: unittest.TestCase, files: dict[str, str]) -> Path:
    tmp = tempfile.TemporaryDirectory()
    testcase.addCleanup(tmp.cleanup)
    root = Path(tmp.name)
    _git(root, "init", "-q")
    _git(root, "config", "user.email", "test@example.com")
    _git(root, "config", "user.name", "Test")
    _git(root, "config", "commit.gpgsign", "false")
    for rel, content in files.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    _git(root, "add", "-A")
    _git(root, "commit", "-q", "-m", "initial")
    return root


class GlobAndScopeTests(unittest.TestCase):
    def test_glob_matches_directories_and_extensions(self) -> None:
        self.assertTrue(common.glob_match("scripts/a.gd", "scripts/**"))
        self.assertTrue(common.glob_match("scripts/ui/a.gd", "scripts/**/*.gd"))
        self.assertTrue(common.glob_match("docs/work/F-001/card.md", "docs/work/**"))
        self.assertFalse(common.glob_match("scripts/a.gd.uid", "scripts/*.gd"))

    def test_scope_allows_declared_files_and_sidecars(self) -> None:
        changes = [
            {"status": "M", "path": "scripts/a.gd"},
            {"status": "??", "path": "scripts/a.gd.uid"},
            {"status": "??", "path": "tests/test_a.gd"},
        ]
        result = common.scope_check(
            changes,
            ["scripts/a.gd", "tests/test_a.gd"],
            count_ignore=["**/*.uid", "**/*.import"],
            max_files=2,
        )
        self.assertEqual(result["status"], "pass")
        self.assertEqual(result["sidecars"], ["scripts/a.gd.uid"])
        self.assertEqual(result["count"], 2)
        self.assertEqual(result["out_of_scope"], [])

    def test_scope_reports_out_of_scope_and_max_files(self) -> None:
        changes = [
            {"status": "M", "path": "scripts/a.gd"},
            {"status": "??", "path": "tests/test_a.gd"},
            {"status": "M", "path": "scripts/other.gd"},
        ]
        result = common.scope_check(
            changes,
            ["scripts/a.gd", "tests/test_a.gd"],
            max_files=2,
        )
        self.assertEqual(result["status"], "fail")
        self.assertEqual(result["out_of_scope"], ["scripts/other.gd"])
        self.assertTrue(any("max_files" in reason for reason in result["reasons"]))

        ignored = common.scope_check(
            changes,
            ["scripts/a.gd", "tests/test_a.gd"],
            ignore=["scripts/other.gd"],
            max_files=2,
        )
        self.assertEqual(ignored["status"], "pass")
        self.assertEqual(ignored["ignored"], ["scripts/other.gd"])

    def test_rename_includes_both_paths(self) -> None:
        changes = common._parse_name_status_z(
            "R100\0old/x.gd\0new/x.gd\0M\0scripts/a.gd\0"
        )
        self.assertEqual(
            common.change_paths(changes),
            ["new/x.gd", "old/x.gd", "scripts/a.gd"],
        )


class ManifestAndJunitTests(unittest.TestCase):
    def test_manifest_defaults_and_checks(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "verify.json"
            path.write_text(
                json.dumps(
                    {
                        "files": ["scripts/a.gd"],
                        "max_files": 2,
                        "checks": [{"name": "lint", "command": ["python", "x.py"]}],
                    }
                ),
                encoding="utf-8",
            )
            manifest = common.load_manifest(path)
            self.assertEqual(manifest["files"], ["scripts/a.gd"])
            self.assertEqual(manifest["count_ignore"], ["**/*.uid", "**/*.import"])
            self.assertEqual(manifest["checks"][0]["name"], "lint")

    def test_manifest_rejects_bad_files(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "verify.json"
            path.write_text(json.dumps({"files": "scripts/a.gd"}), encoding="utf-8")
            with self.assertRaises(common.ToolError):
                common.load_manifest(path)

    def test_merge_junit(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            first = Path(tmp) / "one.xml"
            second = Path(tmp) / "two.xml"
            first.write_text(
                '<testsuites><testsuite name="a"><testcase name="t1"/></testsuite></testsuites>',
                encoding="utf-8",
            )
            second.write_text(
                '<testsuites><testsuite name="b"><testcase name="t2">'
                '<failure message="boom"/></testcase>'
                '<testcase name="t3"/></testsuite></testsuites>',
                encoding="utf-8",
            )
            out = Path(tmp) / "merged.xml"
            totals = common.merge_junit([first, second], out)
            self.assertEqual(totals["tests"], 3)
            self.assertEqual(totals["failures"], 1)
            self.assertEqual(totals["suites"], 2)
            self.assertIn("<testsuites", out.read_text(encoding="utf-8"))


class GitTests(unittest.TestCase):
    def test_changed_files_reads_worktree_and_untracked(self) -> None:
        root = _make_repo(self, {"a.txt": "one\n"})
        head = common.current_head(root)
        (root / "a.txt").write_text("two\n", encoding="utf-8")
        (root / "new.txt").write_text("new\n", encoding="utf-8")
        changes = common.changed_files(root, head)
        statuses = {(item["path"], item["status"]) for item in changes}
        self.assertIn(("a.txt", "M"), statuses)
        self.assertIn(("new.txt", "??"), statuses)

    def test_ci_task_discovers_branch_and_changed_manifests(self) -> None:
        root = _make_repo(
            self,
            {"docs/work/foo/verify.json": json.dumps({"files": ["foo.gd"]})},
        )
        (root / "docs/work/bar").mkdir(parents=True, exist_ok=True)
        (root / "docs/work/bar/verify.json").write_text(
            json.dumps({"files": ["bar.gd"]}), encoding="utf-8"
        )
        _git(root, "add", "-A")
        _git(root, "commit", "-q", "-m", "add bar")

        foo_tasks = ci_task.discover_tasks("HEAD~1", "feature/foo", root)
        self.assertEqual([path.name for path in foo_tasks], ["bar", "foo"])

        dev_tasks = ci_task.discover_tasks("HEAD~1", "dev", root)
        self.assertEqual([path.name for path in dev_tasks], ["bar"])

    def test_diff_fingerprint_can_exclude_review_file(self) -> None:
        root = _make_repo(self, {"a.txt": "one\n", "review.md": "old\n"})
        head = common.current_head(root)
        (root / "a.txt").write_text("two\n", encoding="utf-8")
        (root / "review.md").write_text("new\n", encoding="utf-8")
        without_exclusion = common.diff_fingerprint(
            root, head, untracked_paths=[]
        )
        with_exclusion = common.diff_fingerprint(
            root, head, excluded=["review.md"], untracked_paths=[]
        )
        self.assertNotEqual(without_exclusion, with_exclusion)


class ReviewParsingTests(unittest.TestCase):
    def test_last_verdict_is_used(self) -> None:
        review = (
            "# X\n\nВердикт: **нужны правки**.\n\n"
            "## Проверка запуском\n\n```\nVALIDATION OK\n```\n\n"
            "## Ещё круг\n\nВердикт: **одобрено**.\n"
        )
        verdict = rb._last_verdict(review)
        self.assertIsNotNone(verdict)
        self.assertTrue(rb._verdict_approved(verdict))
        self.assertFalse(rb._verdict_approved("нужны правки"))
        self.assertFalse(rb._verdict_approved("не одобрено"))
        self.assertTrue(rb._has_execution_section(review))

    def test_review_mentions_last_commit_line(self) -> None:
        review = (
            "Ветка / коммит: `feature/a` @ `1111111`\n\n"
            "Ветка / коммит: `feature/a` @ `abcdef1`\n"
        )
        self.assertTrue(rb._review_mentions_head(review, "abcdef123456"))
        self.assertFalse(rb._review_mentions_head(review, "2222222"))

    def test_extract_acceptance_section(self) -> None:
        card = (
            "# X\n\n## Критерии приёмки\n\n- [ ] К1. Что-то — авто\n\n"
            "## Другое\n\nТекст\n"
        )
        section = rb._extract_section(card, "Критерии приёмки")
        self.assertIn("К1", section)
        self.assertNotIn("Текст", section)


if __name__ == "__main__":
    unittest.main()
