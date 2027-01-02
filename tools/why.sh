#!/bin/sh
# Says what ended the lost runs and what the won ones had. tools/why.sh [--runs=40] [--hands=average] [--kit=hook]
cd "$(dirname "$0")/.."
tools/godot.sh --headless --path game --import >/dev/null 2>&1 || true
tools/godot.sh --headless --path game --script res://tests/why.gd -- "$@" 2>&1
