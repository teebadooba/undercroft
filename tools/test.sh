#!/bin/sh
# Runs the rules tests without a window. tools/test.sh [test_name ...] runs only those files.
# Fails if a test fails, or if the engine reports an error in a script while they run.
cd "$(dirname "$0")/.."
tools/godot.sh --headless --path game --import >/dev/null 2>&1 || true
out=$(mktemp)
tools/godot.sh --headless --path game --script res://tests/run.gd -- "$@" >"$out" 2>&1
code=$?
cat "$out"
if grep -q "SCRIPT ERROR\|^ERROR" "$out"; then echo "The engine reported errors while the tests ran."; code=1; fi
rm -f "$out"
exit $code
