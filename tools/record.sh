#!/bin/sh
# Records what the run tests compare against, from the rules as they are now.
# tools/record.sh          writes game/tests/golden/runs.json.gz and the skill texts in texts.json
# tools/record.sh --look   only prints how many runs would change and how far each kind of player gets
cd "$(dirname "$0")/.."
tools/godot.sh --headless --path game --import >/dev/null 2>&1 || true
tools/godot.sh --headless --path game --script res://tests/record.gd -- "$@" 2>&1
