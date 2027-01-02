# Undercroft

A solo roguelite. The Windows version is the one that moves forward. The browser version is kept as the game stood on 2027-01-01.

## The Windows version (Godot)

Download the newest `Undercroft-windows.zip` from the [Releases page](https://github.com/teebadooba/undercroft/releases), unzip it, and run `Undercroft.exe`. Nothing is installed and it needs no internet.

- The first time, Windows may show "Windows protected your PC", because the program is not signed by a known publisher. Choose "More info", then "Run anyway".
- Progress is saved after every step in `%APPDATA%\Undercroft`. "Save file" on the first screen shows the folder, and exports or imports everything as one file.
- To bring progress over from the browser version: there, open "Save file" and press Export (or Copy save text). In the Windows version, open "Save file" and press "Import a save file", or paste the text and press "Load pasted text".
- F11 switches between a window and the whole screen. H shows how to play.

The source is in `game/` (Godot 4.8, GDScript). The rules are in `game/rules/`, and every number in the game (skills, relics, villains, kits, timing) is in `game/data/content.json`, one thing per line. The rules began as a port of the browser version's and matched it move for move; since version 0.2 they have moved on by themselves.

- `tools/test.sh` runs the rules tests without a window (about two minutes). `tools/test-screens.sh` plays the real screens: whole runs by keys, the mouse, the ring, saves, and small and wide windows.
- The run tests compare against recorded runs. After changing a rule or a number on purpose, `tools/record.sh` records them again and prints how many runs changed and how far each kind of player gets (`--look` prints without writing).
- `tools/measure.sh` is the measure of how deep the fights are: each character played by a player that reads the villain and by one that repeats a routine.
- `tools/why.sh` replays those runs and says what ended the lost ones and what the won ones carried.
- `tools/tidy-content.py` lays `content.json` out again after it has been edited by hand.
- `tests/shots.gd` saves a picture of every screen; the command is at the top of the file.
- `tools/godot.sh` fetches Godot 4.8 the first time it is used. To open the project in the editor, open `game/project.godot`.
- Every push that touches `game/` is tested and built by `.github/workflows/godot.yml`, which puts the zip on the Releases page.

## The browser version

Play it at https://teebadooba.github.io/undercroft/ or open index.html from a copy of this folder.

Progress is kept in the browser. Save file, on the first screen, exports it as a file or as text to copy, and imports either.

Tests: `node --test test/rules.test.cjs`, and with Playwright `NODE_PATH=$(npm root -g) node test/page.save.cjs` (also page.smoke.cjs, page.more.cjs and page.look.cjs).
