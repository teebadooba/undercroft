#!/bin/sh
# Measures how much decisions and taps matter: a player that reads the villain against one that repeats a routine.
# tools/measure.sh [--runs=40]
cd "$(dirname "$0")/.."
tools/godot.sh --headless --path game --import >/dev/null 2>&1 || true
tools/godot.sh --headless --path game --script res://tests/measure.gd -- "$@" 2>&1
