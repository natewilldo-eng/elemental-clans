#!/usr/bin/env bash
# Usage: GODOT=/path/to/godot ./run_tests.sh
set -euo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")"
# Build the global class cache (needed for class_name lookups in headless script mode).
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
# The runner reads this log to fail tests that hit a GDScript runtime error (SCRIPT ERROR).
LOG="$(mktemp "${TMPDIR:-/tmp}/haven_tests_XXXXXX.log")"
trap 'rm -f "$LOG"' EXIT
# On Windows (Git Bash) Godot needs a native path.
if command -v cygpath >/dev/null 2>&1; then LOG_ARG="$(cygpath -m "$LOG")"; else LOG_ARG="$LOG"; fi
"$GODOT" --headless --path . --log-file "$LOG_ARG" --script res://tests/run_tests.gd -- "--error-log=$LOG_ARG"
