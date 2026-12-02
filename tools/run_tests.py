#!/usr/bin/env python3
"""Проверка проекта: импорт + тесты GdUnit4 + скан лога на ошибки скриптов.

Один и тот же конвейер локально и в CI, на Windows, Linux и macOS: Python 3 (только
стандартная библиотека), без PowerShell. Заменяет tools/run_tests.ps1.

Запуск:
    python tools/run_tests.py                    # все тесты (res://tests)
    python tools/run_tests.py res://tests/unit   # папка
    python tools/run_tests.py res://tests/unit/test_stamina.gd
    python tools/run_tests.py --godot /path/to/godot --skip-import

Godot ищется так: --godot, затем GODOT_BIN / GODOT из окружения, затем `godot` /
`godot4` в PATH, затем обычный путь установки на Windows. На Windows предпочитается
консольная сборка (`*_console.exe`): у GUI-сборки нечего читать из stdout.

Коды выхода: 0 — всё зелёное; 1 — провал тестов, ошибки в логе или импорт с ошибкой;
2 — не найден Godot.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_TARGET = "res://tests"
WINDOWS_DEFAULT = Path(
    r"D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
)
# GdUnit пишет отчёт сам; путь нужен только чтобы подсказать, где смотреть провал.
REPORTS = ROOT / "reports"

IMPORT_ERROR = re.compile(r"SCRIPT ERROR|Parse Error|Compile Error|Failed to load script")
RUNTIME_ERROR = re.compile(r"SCRIPT ERROR|^\s*ERROR:")

GDUNIT_TOOL = "res://addons/gdUnit4/bin/GdUnitCmdTool.gd"


def find_godot(explicit: str | None) -> str | None:
    """Путь к исполняемому файлу Godot или None, если не нашли."""
    for candidate in (explicit, os.environ.get("GODOT_BIN"), os.environ.get("GODOT")):
        if not candidate:
            continue
        path = Path(candidate).expanduser()
        if path.is_file():
            return _prefer_console(str(path))
        found = shutil.which(candidate)
        if found:
            return _prefer_console(found)
        print(f"Godot not found: {candidate} (--godot или GODOT_BIN)", file=sys.stderr)
        return None
    for name in ("godot", "godot4"):
        found = shutil.which(name)
        if found:
            return _prefer_console(found)
    if WINDOWS_DEFAULT.is_file():
        return str(WINDOWS_DEFAULT)
    return None


def _prefer_console(path: str) -> str:
    """На Windows у GUI-сборки нет stdout: рядом обычно лежит `*_console.exe`."""
    if os.name != "nt":
        return path
    binary = Path(path)
    if binary.name.endswith("_console.exe"):
        return str(binary)
    console = binary.with_name(binary.stem + "_console.exe")
    if console.is_file():
        return str(console)
    return path


def run(godot: str, args: list[str], title: str, echo: bool) -> tuple[int, list[str]]:
    command = [godot, *args]
    print(f"== {title}", flush=True)
    print("   " + " ".join(command), flush=True)
    completed = subprocess.run(
        command,
        cwd=ROOT,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    lines = completed.stdout.splitlines()
    if echo:
        for line in lines:
            print(line, flush=True)
    return completed.returncode, lines


def import_project(godot: str) -> bool:
    code, lines = run(
        godot, ["--headless", "--path", ".", "--import"], "Import", echo=False
    )
    errors = [line for line in lines if IMPORT_ERROR.search(line)]
    if errors:
        for line in errors:
            print(line, flush=True)
        print("VALIDATION FAILED: script errors during import", file=sys.stderr)
        return False
    if code != 0:
        # Импорт мог упасть и без текста ошибки: тесты всё равно сообщат точнее.
        print(f"Import exited with code {code}; continuing to tests", file=sys.stderr)
    return True


def run_tests(godot: str, target: str) -> bool:
    code, lines = run(
        godot,
        [
            "--headless",
            "--path",
            ".",
            "-s",
            GDUNIT_TOOL,
            "--ignoreHeadlessMode",
            "-c",
            "-a",
            target,
        ],
        f"Tests ({target})",
        echo=True,
    )
    # Ошибка скрипта может прервать тест-функцию, не провалив её, поэтому лог тоже сканируется.
    runtime_errors = [line for line in lines if RUNTIME_ERROR.search(line)]
    if runtime_errors:
        print("\nErrors in log:", file=sys.stderr)
        for line in runtime_errors:
            print(line, file=sys.stderr)
    if code != 0 or runtime_errors:
        if REPORTS.is_dir():
            print(f"Reports: {REPORTS}", file=sys.stderr)
        # GdUnit4: 0 — ок, 100 — провалы, 101 — утечки узлов, 103/104 — проблема запуска.
        print(f"VALIDATION FAILED (exit code {code})", file=sys.stderr)
        return False
    print("VALIDATION OK")
    return True


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Import + GdUnit4 tests + log scan (cross-platform).",
    )
    parser.add_argument(
        "target",
        nargs="?",
        default=DEFAULT_TARGET,
        help=f"папка или файл тестов, по умолчанию {DEFAULT_TARGET}",
    )
    parser.add_argument(
        "--godot",
        default=None,
        help="путь к Godot; по умолчанию GODOT_BIN / GODOT / PATH",
    )
    parser.add_argument(
        "--skip-import",
        action="store_true",
        help="не запускать --import (когда проект уже импортирован)",
    )
    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    godot = find_godot(args.godot)
    if godot is None:
        print(
            "Godot not found. Install Godot 4.7 or set GODOT_BIN (--godot).",
            file=sys.stderr,
        )
        return 2
    print(f"Godot: {godot}", flush=True)

    if not args.skip_import and not import_project(godot):
        return 1
    return 0 if run_tests(godot, args.target) else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
