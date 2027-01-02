#!/bin/sh
# Runs Godot 4.8 with the given arguments. Fetches the Linux editor binary once, into ~/.cache/undercroft-godot/.
set -e
V=4.8-stable
BIN="${GODOT:-$HOME/.cache/undercroft-godot/godot-4.8}"
if [ ! -x "$BIN" ]; then
  mkdir -p "$(dirname "$BIN")"
  curl -sSL -o "$BIN.zip" "https://github.com/godotengine/godot/releases/download/$V/Godot_v${V}_linux.x86_64.zip"
  unzip -oq "$BIN.zip" -d "$(dirname "$BIN")" && mv "$(dirname "$BIN")/Godot_v${V}_linux.x86_64" "$BIN" && rm "$BIN.zip"
  chmod +x "$BIN"
fi
exec "$BIN" "$@"
