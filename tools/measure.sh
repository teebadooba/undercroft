#!/bin/sh
# Measures how much decisions, planning and taps matter. Each kit is played through the same seeded runs by four
# test players: one that repeats a routine, one that takes the best move at once, and ones that look 2 and 3 turns ahead.
# tools/measure.sh [--runs=40] [--hands=average] [--kit=shadow] [--turns=1,2]   (in --turns, 0 is the routine player)
# Without --kit the four kits are measured side by side, one process each. The players that look ahead take minutes.
cd "$(dirname "$0")/.."
tools/godot.sh --headless --path game --import >/dev/null 2>&1 || true
case " $* " in
*" --kit="*)
	tools/godot.sh --headless --path game --script res://tests/measure.gd -- "$@" 2>&1
	;;
*)
	out=$(mktemp -d)
	for kit in hook flame bell shadow; do
		tools/godot.sh --headless --path game --script res://tests/measure.gd -- "$@" --kit=$kit >"$out/$kit" 2>&1 &
	done
	wait
	first=1
	for kit in hook flame bell shadow; do
		if [ $first = 1 ]; then cat "$out/$kit"; first=0; else grep -v "^Godot Engine\|^$\|runs each" "$out/$kit"; fi
	done
	rm -rf "$out"
	;;
esac
