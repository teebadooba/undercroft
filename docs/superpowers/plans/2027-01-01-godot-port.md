# Undercroft Godot Port Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The browser game as it stands (commit 868fec2), rebuilt in Godot 4.8 as a Windows program that plays offline, behaving step for step like the JavaScript version.

**Architecture:** The Godot project lives in `game/`. Rules are plain GDScript classes in `game/rules/` with no nodes in them, ported file by file from `rules/*.js`. Content tables are not retyped: `tools/golden.cjs` writes them once from the JavaScript into `game/data/content.json`, and the same tool writes golden files that the GDScript tests must reproduce. Screens are Godot Control scenes in `game/screens/` that talk only to `Session`.

**Tech Stack:** Godot 4.8 stable, GDScript. Node 22 for the golden tool. GitHub Actions for tests and the Windows export.

**Spec:** "Undercroft dev path" doc, section "Phase 1 in detail" (https://claude.ai/artifact/HejqCqZviQy7VdKzKW2eGD). The JavaScript in `rules/`, `ui.js`, `art.js`, `sfx.js` is the reference for behaviour.

## Global Constraints

- Godot 4.8 stable. No C#, no add-ons, no engine modules beyond the default build.
- Rules do not change in this plan. A difference from the JavaScript is a bug, even where the JavaScript looks wrong. Note such places in `docs/port-notes.md` instead of fixing them.
- Same seed, same run: a ported part is done only when its golden test passes.
- A save exported from the browser version (`exportText()`) must load in the Godot version.
- Keyboard and mouse, same keys as the browser version. Window 1280x720, resizable, text readable at 1366x768.
- Commit messages end with the two attribution lines used in this repository's last commit.

## JavaScript to GDScript rules (every task)

- `a / b` in JavaScript is float division. In GDScript write `float(a) / b` unless both sides are already float.
- `Math.trunc(x)` is `int(x)`. `Math.floor(x)` is `floori(x)`. `Math.round(x)` and `whole(x)` are `floori(x + 0.5)`, never `round()`.
- 32-bit integer steps (`>>> 0`, `Math.imul`, `^`, `|`) go through `Core.u32()` and `Core.imul()`.
- JavaScript's `sort` is stable and Godot's is not. Use `Core.stable_sort(list, less)`.
- `list.find`, `filter`, `map`, `some`, `every`, `reduce` keep JavaScript's order. Dictionaries keep insertion order in both.
- `x ?? y` and `x?.y`: null only. `x || y` and `!x`: also 0, "" and false. Port each one as written.
- Plain objects become `Dictionary` with the same keys, so saves stay the same shape. Classes stay classes, each with `to_dict()` and `static from_dict(d)`.
- Every number that reaches a save or a golden file as a whole number in JavaScript must be an `int` in GDScript before `JSON.stringify`.
- Names: JavaScript `camelCase` members become `snake_case` in code, but dictionary keys and save keys keep the JavaScript spelling.

## Files

| Path | Holds |
| --- | --- |
| `tools/golden.cjs` | Writes `game/data/content.json` and `game/tests/golden/*.json` from the JavaScript rules |
| `tools/godot.sh` | Fetches Godot 4.8 for Linux into `~/.cache/undercroft-godot/` if missing, then runs it with the given arguments |
| `tools/test.sh` | `tools/godot.sh --headless --path game --script res://tests/run.gd`, exit code 1 on any failure |
| `game/project.godot` | Project settings, main scene `res://screens/main.tscn` |
| `game/rules/core.gd` | `class_name Core`: `Dice`, point helpers, `u32`, `imul`, `whole`, `capped`, `count`, `stable_sort` |
| `game/rules/content.gd` | `class_name Content`: loads `content.json`; finders for skills, relics, items, villains, regions, checks, kits, upgrades, feats, depth rules; the text builders |
| `game/rules/guild.gd` | `class_name Profile`, plus `Tally`, upgrade and feat rules |
| `game/rules/floor.gd` | `class_name Floor` |
| `game/rules/run.gd` | `class_name Run` |
| `game/rules/fight.gd` | `class_name Fight` (fight rules on a `Run`), with `ring.gd` for `Ring` |
| `game/rules/player.gd` | `class_name Player`, the bot, used by tests and later by balance work |
| `game/rules/store.gd`, `session.gd` | `Store` over `user://` files, `Session` |
| `game/tests/run.gd`, `game/tests/test_*.gd` | Test runner and one test file per rules file |
| `game/screens/*.tscn`, `*.gd` | Main, Guild, map, check, fight, reward, over, settings, help, save file |
| `game/art/*.png`, `game/sound/*.wav` | Pictures and sounds saved once from `art.js` and `sfx.js` by `tools/export-assets.cjs` |
| `.github/workflows/godot.yml` | Tests, Windows export, release, screenshots |

## Review Focus

- A save file cut short or edited by hand: the game starts, puts the file aside, and says so (as `Session.open` does today).
- A browser save from a run in the middle of a fight, a check and a reward: each loads on the same screen with the same numbers.
- Window resized very small or to an ultrawide: nothing overlaps or leaves the window.
- Closing the window in the middle of a ring or an animation: on restart the run is where the last finished act left it.
- A key held down or pressed during playback: it does not act twice or skip a turn.

## Tasks

### Task 1: Project, test runner, golden tool, Core

**Files:** create `tools/golden.cjs`, `tools/godot.sh`, `tools/test.sh`, `game/project.godot`, `game/rules/core.gd`, `game/tests/run.gd`, `game/tests/test_core.gd`, `game/tests/golden/dice.json`.

**Produces:** `Core.Dice.new(seed)` with `next() -> float`, `below(n) -> int`, `between(a, b) -> int`, `chance(p) -> bool`, `pick(list, weight := Callable()) -> Variant`, `shuffled(list) -> Array`, `state: int`, `to_dict()`, `static from_dict(d)`. Test files extend `res://tests/case.gd` with `same(a, b, what)` and `ok(cond, what)`; the runner prints one line per file and exits 1 on a failure.

- [ ] `golden.cjs` writes `dice.json`: for seeds 1, 2, 7, 1000, 2147483647, 4294967295 the first 200 `next()` values as the 32-bit integers before division, 50 `below(6)`, 50 `between(3, 9)`, `shuffled([0..19])`, and 50 weighted picks from weights [1, 0, 5, 2].
- [ ] `test_core.gd` compares all of it, plus `whole`, `capped`, `count`, `imul` edge values and `stable_sort` keeping equal items in order. Run `tools/test.sh`: fails before `core.gd` exists, passes after.
- [ ] Commit.

### Task 2: Content

**Files:** `tools/golden.cjs` (add), `game/data/content.json`, `game/rules/content.gd`, `game/tests/test_content.gd`, `game/tests/golden/texts.json`.

**Produces:** `Content.skill(id)`, `relic(id)`, `item(id)`, `villain(id)`, `check(id)`, `kit(id)`, `upgrade(id)` returning Dictionaries with the JavaScript keys; `Content.skills()`, `relics()`, `items()`, `villains()`, `checks()`, `kits()`, `upgrades()`, `feats()`, `depth_rules()`, `regions()` as Arrays in table order; `Content.exists(kind, id) -> bool`; text builders with the JavaScript names in snake_case (`skill_text(skill, level)`, `effect_text(effect)`, and whatever else `golden.cjs` finds as functions on the tables).

- [ ] `golden.cjs` writes the tables after the JavaScript constructors have filled in defaults, and `texts.json` with every built text (each skill at levels 1 to 3, every check outcome and way, every upgrade).
- [ ] `test_content.gd`: counts match (32 school skills plus Strike and Guard, 36 relics, 12 items, 25 villains, 24 checks), every text equal to `texts.json`.
- [ ] Commit.

### Task 3: Guild

**Files:** `game/rules/guild.gd`, `game/tests/test_guild.gd`, golden `guild.json`.

- [ ] Golden: a scripted profile history (buy each upgrade in order while embers last, pick kits and depths, close a list of finished runs taken from Task 6 traces once they exist; until then closed runs are left out) with the profile dictionary after each step. Also `Profile.full`.
- [ ] Port `Profile`, `Upgrade` prices and `has`, `Feat` rules by id, `Tally`, `isSound`. Test and commit.

### Task 4: Floor

**Files:** `game/rules/floor.gd`, `game/tests/test_floor.gd`, golden `floors.json`.

- [ ] Golden: for 60 seeds, with the `kinds` and `guarded` arguments a `Run` passes on floors 1, 3 and 9, the whole floor as saved, plus `path` and `wayOn` answers from three tiles.
- [ ] Port, test, commit.

### Task 5: Run, Fight, Ring, Player

**Files:** `game/rules/run.gd`, `fight.gd`, `ring.gd`, `player.gd`, `game/tests/test_runs.gd`, golden `runs.json.gz`.

- [ ] Golden: 90 bot runs (3 hands x fresh and full profile x 15 seeds, seeds 1000 up and bot seeds 7 up, as `test/balance.cjs`), recording after every bot act: stage, floor number, position, hp, oil, effort, dice state, fight digest (each foe's hp, poise, statuses, next move), and at the end the whole saved run and tally. Plus the `ring(slow)` answer whenever a ring is waiting.
- [ ] Port in the order run.js map and rewards, checks and items, fight.js, ring.js, player.js. The test stops at the first difference and prints the run, the act number, and both values.
- [ ] The 51 cases in `test/rules.test.cjs` ported to `game/tests/test_rules.gd`.
- [ ] Commit when all 90 runs and the 51 cases pass.

### Task 6: Store and Session

**Files:** `game/rules/store.gd`, `session.gd`, `game/tests/test_session.gd`, golden `saves.json`.

- [ ] Golden: `exportText()` from the browser rules at the map, a fight, a check, a reward and the Guild.
- [ ] `Store` keeps `user://undercroft-<name>.json`, writes to a temporary file and renames, and sets unreadable files aside as `-unreadable`. `Session` as in session.js, with `export_text()` and `import_text()`.
- [ ] Tests: each golden save imports and exports again to the same dictionary; a cut-short file is set aside with the notice text from session.js. Commit.

### Task 7: Pictures and sounds as files

**Files:** `tools/export-assets.cjs`, `game/art/*.png`, `game/sound/*.wav`.

- [ ] With Playwright, draw every `Art` sprite at scale 1 to a PNG named by its id, and render each `Sfx` effect through an `OfflineAudioContext` to a 44.1 kHz mono WAV. Check counts: 49 pictures, 18 sounds. Commit.

### Task 8: Screens

**Files:** `game/screens/main.tscn` and one `.gd` per screen, `game/screens/theme.tres`, `game/tests/shots.gd`.

- [ ] Each screen is a `Control` script that builds its children in code from `Session`, with the layout, words and keys of `ui.js`. Order: Guild, map, check, reward, fight with ring and playback, over, then settings, help and save file.
- [ ] `shots.gd` opens every screen from a fixed seed at 1366x768 and 1920x1080 and saves PNGs; they are looked at after every screen is added.
- [ ] A scripted whole run through the real screens with rings off (keys sent as input events) ends on the over screen with the same floor and embers as the rules-only run of that seed. Commit per screen.

### Task 9: Windows download

**Files:** `.github/workflows/godot.yml`, `game/export_presets.cfg`, `README.md`.

- [ ] On push to `godot` or `main`: run `tools/test.sh`, export `Undercroft.exe` with the pack embedded, zip it, and on a manual run or a tag attach it to a release named `godot-N`.
- [ ] README: how to download and start it, the unknown-publisher warning, where saves are kept, how to bring a browser save over. Commit, then merge to `main` once Mike has played it.
