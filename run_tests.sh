#!/usr/bin/env bash
# Usage: GODOT=/path/to/godot ./run_tests.sh
set -euo pipefail
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")"
# Build the global class cache (needed for class_name lookups in headless script mode).
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --script res://tests/run_tests.gd
