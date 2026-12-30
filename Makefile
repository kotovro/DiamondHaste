# Test pipeline: import + GdUnit4 tests + scan of the run log.
#
# The single implementation is tools/run_tests.py (Python 3, stdlib only), so the same
# command runs on Windows, Linux and macOS, locally and in GitHub Actions. This Makefile is
# a convenience for Unix-like systems; on Windows use `tools\run_tests.cmd`.
#
#   make test                      # all tests
#   make test-unit                 # tests/unit only
#   make test-integration          # tests/integration only
#   make verify                    # generic headless verification (CI)
#   make verify TASK=docs/work/<ID>-<slug>   # task scope + checks
#   make review-bundle TASK=docs/work/<ID>-<slug>
#   make review-check  TASK=docs/work/<ID>-<slug>
#   make test-tools                # tests for the Python tooling
#   make test TARGET=res://tests/unit/test_stamina.gd
#   make test GODOT=/opt/godot/godot
#
# Godot is taken from --godot (GODOT=...), then GODOT_BIN / GODOT, then PATH.

PYTHON ?= python3
GODOT ?=
TARGET ?= res://tests
TASK ?=
GODOT_ARG = $(if $(GODOT),--godot "$(GODOT)",)
TASK_ARG = $(if $(TASK),--task "$(TASK)",)

.PHONY: test test-unit test-integration verify verify-tools review-bundle review-check

test:
	$(PYTHON) tools/run_tests.py $(GODOT_ARG) "$(TARGET)"

test-unit:
	$(PYTHON) tools/run_tests.py $(GODOT_ARG) res://tests/unit

test-integration:
	$(PYTHON) tools/run_tests.py $(GODOT_ARG) res://tests/integration

verify:
	$(PYTHON) tools/verify.py $(GODOT_ARG) $(TASK_ARG)

verify-tools:
	$(PYTHON) -m unittest discover -s tools/tests -p "test_*.py"

review-bundle:
	$(PYTHON) tools/review_bundle.py --task "$(TASK)"

review-check:
	$(PYTHON) tools/review_bundle.py --check --task "$(TASK)"
