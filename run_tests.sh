#!/usr/bin/env bash
# Usage: GODOT=/path/to/godot ./run_tests.sh
# JOBS=4 ./run_tests.sh runs the same tests in 4 parts at once (each file in exactly one part).
set -euo pipefail
GODOT="${GODOT:-godot}"
JOBS="${JOBS:-1}"
cd "$(dirname "$0")"
# Build the global class cache (needed for class_name lookups in headless script mode).
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
# The runner reads its log to fail tests that hit a GDScript runtime error (SCRIPT ERROR).
DIR="$(mktemp -d "${TMPDIR:-/tmp}/haven_tests_XXXXXX")"
trap 'rm -rf "$DIR"' EXIT
# On Windows (Git Bash) Godot needs a native path.
if command -v cygpath >/dev/null 2>&1; then DIR_ARG="$(cygpath -m "$DIR")"; else DIR_ARG="$DIR"; fi
run() { "$GODOT" --headless --path . --log-file "$DIR_ARG/$1.log" --script res://tests/run_tests.gd -- "--error-log=$DIR_ARG/$1.log" "--shard=$1/$JOBS"; }
if [ "$JOBS" -le 1 ]; then
	run 0
	exit
fi
pids=()
for ((i = 0; i < JOBS; i++)); do
	# Its own user:// folder (APPDATA on Windows, XDG_DATA_HOME on Linux), so parts never share a save.
	mkdir -p "$DIR/user$i"
	APPDATA="$DIR_ARG/user$i" XDG_DATA_HOME="$DIR/user$i" run "$i" >"$DIR/$i.out" 2>&1 &
	pids+=($!)
done
status=0
for ((i = 0; i < JOBS; i++)); do
	wait "${pids[$i]}" || status=1
	cat "$DIR/$i.out"
	# A part that died before its totals must not pass unnoticed.
	grep -qE '^[0-9]+ tests, ' "$DIR/$i.out" || { echo "FAIL  part $i did not finish"; status=1; }
done
cat "$DIR"/*.out | awk '/^[0-9]+ tests, /{t+=$1; p+=$3; f+=$5; s+=$7} END {printf "ALL PARTS: %d tests, %d passed, %d failed, %d skipped\n", t, p, f, s}'
exit $status
