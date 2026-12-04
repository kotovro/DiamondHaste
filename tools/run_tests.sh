#!/usr/bin/env sh
# Cross-platform pipeline: import + GdUnit4 tests + log scan (tools/run_tests.py).
# Usage: tools/run_tests.sh [res://tests/unit | res://tests/unit/test_stamina.gd]
set -eu
target="${1:-res://tests}"
exec python3 "$(dirname "$0")/run_tests.py" "$target"
