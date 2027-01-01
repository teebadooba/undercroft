#!/bin/sh
# Runs the rules tests without a window. tools/test.sh [test_name ...] runs only those files.
set -e
cd "$(dirname "$0")/.."
tools/godot.sh --headless --path game --import >/dev/null 2>&1 || true
exec tools/godot.sh --headless --path game --script res://tests/run.gd -- "$@"
