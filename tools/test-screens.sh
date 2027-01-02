#!/bin/sh
# Plays the real screens without a window. tools/test-screens.sh [test_name ...] runs only those tests.
# Fails if a check fails, or if the engine reports an error in a script while they run.
cd "$(dirname "$0")/.."
tools/godot.sh --headless --path game --import >/dev/null 2>&1 || true
out=$(mktemp)
tools/godot.sh --headless --fixed-fps 60 --path game --script res://tests/screens.gd -- "$@" >"$out" 2>&1
code=$?
cat "$out"
if grep -q "SCRIPT ERROR\|^ERROR" "$out"; then echo "The engine reported errors while the screens were played."; code=1; fi
rm -f "$out"
exit $code
