# CS 180 Project - Ritmo

A 2D rhythm game where you hit notes in time with music, inspired by classic rhythm games such as 'Osu!' and 'Rhythm Doctor'. Ritmo will use Googles Mediapipe Library to add a unique playstyle, where users use their hands in sync to the music to interact with the game, rather than the classic keyboard inputs. A classic play style will be available as well, for users that prefer keyboard inputs.
## Examples
Below is a demo of a popular online rhythm game, 'Rhythm+'. This represents what the keyboard input style gameplay will look like.
https://github.com/user-attachments/assets/df62ee3b-ced7-4ca5-b03e-70756d38089c



## How to play

- **Keyboard levels:** Press **D, F, J, K** when notes reach the hit line.
- **Motion levels:** Match your hand into the target zone to the hand symbol shown on screen. Use blue notes for your left hand and red notes for your right.
- Each note is judged **PERFECT**, **GREAT**, **GOOD** or **MISS** depending on how close to the beat you hit it. Hits build your score and combo; a miss breaks the combo and costs health.
- **Win** by getting through every note with health left. **Lose** if your health bar empties.

## Getting started (for the team)

The `cs180game/` folder is the Godot project (it contains `project.godot`).

1. Install **Godot 4.3 or newer** (standard version, not .NET) from [godotengine.org](https://godotengine.org/download).
2. Open Godot, click **Import**, select `cs180game/project.godot`, then **Import & Edit**.
3. Press **F5** to run the game. The start screen lists the levels by difficulty; click one to play it. After a 3-second countdown the song plays with falling notes, the score/health HUD and a win/lose screen at the end. **Escape** (or **Back to menu** on the end screen) returns to the start screen.
4. Each piece also has its own test scene in `tests/`: open it and press **F6** (run current scene).

### Adding a level

Levels are listed in `song/levels.json`. Adding one needs no code changes:

1. Put the song's audio and chart JSON in their own folder under `song/savedCharts/`.
2. Add an entry to the array in `song/levels.json`:
   ```json
   {
     "name": "My Song",
     "difficulty": "hard",
     "input": "keyboard",
     "chart": "res://song/savedCharts/MySong/MySong.json"
   }
   ```
   `difficulty` is `"easy"`, `"medium"` or `"hard"` and also sets the timing windows. `input` is `"keyboard"` or `"gesture"` (Easy levels are meant for hand tracking).
3. Press F5. The level appears under its difficulty. If an entry has a mistake, the Output panel says which entry and why, and that level is left off the menu.

Gesture levels are shown but disabled ("Hand tracking coming soon") until `GESTURE_INPUT_READY` in `song/level_catalog.gd` is set to `true`.

The `.godot/` cache folder is created automatically and is git-ignored. Don't commit it.

### Project layout

| Path | What it is |
| --- | --- |
| `project.godot` | Godot project settings, including the Input Map (`lane_0`–`lane_3` = D, F, J, K) |
| `inputs/input_source.gd` | `InputSource`: base class for all input. Has `start()`, `stop()` and the `input_received(key, time)` signal |
| `inputs/keyboard_input.gd` | `KeyboardInput`: keyboard lanes for Medium/Hard levels. Emits `input_received(lane, song_time)` once per press (held keys don't repeat) and keeps a log of the last 100 inputs (`debug_mode` prints each one) |
| `inputs/motion_input.gd` | `MotionInput`: hand-tracking input. Receives gesture names from the Python hand tracker over UDP (port 4242) and emits `input_received(gesture, song_time)` |
| `inputs/input_router.gd` | `InputRouter`: owns the active `InputSource` for the level and re-emits its hits as `input_routed(input_id, song_time)`, corrected for `calibration_offset` and per-source `source_latency`. Inputs are discarded until `set_conductor()` is called |
| `song/conductor.gd` | `Conductor`: the game's **only** clock. `song_time()` returns seconds into the song, corrected for audio latency. With no song loaded it counts from `start_song()`, which is handy for tests |
| `song/note.gd` | `Note`: one note's `time` (song seconds) and `input_id` (an int lane, or a lowercase gesture name) |
| `song/chart.gd` | `Chart`: loads a chart JSON (title, audio file, bpm, offset, notes in beats), loads its audio, and builds `Note`s in seconds for a keyboard or gesture level. Hold notes are skipped for now |
| `song/levels.json` | The level list shown on the start screen (see [Adding a level](#adding-a-level)) |
| `song/level_catalog.gd` | `LevelCatalog`: reads and checks `levels.json` and groups the levels by difficulty. `GESTURE_INPUT_READY` switches hand-tracking levels on |
| `song/savedCharts/` | One folder per song: the audio and its chart files (`PinkyUp_test.json` is a short, simple chart for testing) |
| `gameplay/hit_judge.gd` | `HitJudge`: grades each routed input against the nearest matching note (PERFECT / GREAT / GOOD, with timing windows per difficulty), marks notes MISS once their window passes, and emits `note_judged(result)` |
| `gameplay/note_highway.gd` | `NoteHighway`: draws the 4 lanes, hit line and falling notes (positioned only from `song_time()`), flashes pressed lanes and pops up each judgment |
| `gameplay/score_manager.gd` | `ScoreManager`: turns judgments into score, combo, max combo, accuracy, health and judgment counts. Emits `*_changed` signals and `health_depleted()` |
| `gameplay/hud.gd` | `HUD`: shows score, accuracy, combo and the health bar. Only listens to `ScoreManager` |
| `gameplay/level_controller.gd` | `LevelController`: ends the level as a loss when health hits 0, or as a win once every note is judged (after `end_delay`) or the song ends. Stops input and the song, then emits `level_finished(won)` |
| `gameplay/end_screen.gd` | `EndScreen`: "YOU WIN!" / "YOU LOSE" panel with the final stats and **Restart** / **Back to menu** buttons (Enter or R restarts). Emits `restart_pressed` / `menu_pressed`, which the gameplay scene handles |
| `gameplay/game_state.gd` | `GameState` autoload: remembers the level picked on the start screen so the gameplay scene can load it |
| `gameplay/gameplay.gd` / `.tscn` | The level scene: builds the level from `GameState.selected_level` (chart, input type, difficulty) with countdown, highway, HUD and win/lose. Handles the end screen's Restart (replays the same level from scratch) and Back to menu |
| `ui/start_screen.gd` / `.tscn` | The main scene: title, level select built from `levels.json`, and Quit |
| `tests/test_keyboard_input.gd` / `.tscn` | Manual test scene for `KeyboardInput` |
| `tests/test_input_router.gd` / `.tscn` | Manual test scene for `InputRouter`: wires it to a `KeyboardInput` and prints each routed input |
| `tests/test_hit_judge.gd` / `.tscn` | Manual test scene for `HitJudge` with evenly spaced generated notes |
| `tests/test_chart_loader.gd` / `.tscn` | Manual test scene for `Chart`: loads `PinkyUp_test.json`, plays the song and judges key presses |
| `tests/test_note_highway.gd` / `.tscn` | Same as the chart loader test, plus the falling-note highway |
| `tests/test_score_hud.gd` / `.tscn` | Same as the highway test, plus `ScoreManager` and the `HUD` |
| `tests/test_win_lose.gd` / `.tscn` | The full level with `LevelController` and `EndScreen`, printing each judgment and the final stats |
| `tests/test_motion_input.gd` / `.tscn` | Manual test scene for `MotionInput`: listens for gestures over UDP and judges a few test notes |
| `inputs/*.py`, `song/*.py`, `tests/*.py` | Older Python prototypes and the hand-tracking test (see below) |

### How the pieces connect

```
KeyboardInput / MotionInput  --input_received(lane, time)-->  InputRouter
          (InputSource)                 ^                          |
                                        |                    input_routed(input_id, song_time)
                              Conductor.song_time()                |
                                                                   v
                                                               HitJudge
                                                                   |
                                                          note_judged(result)
                                                                   |
                         +-----------------------------------------+-------------------+
                         |                                         |                   |
                         v                                         v                   |
                    NoteHighway                              ScoreManager              |
              (removes hit notes,                     |                    |           |
               fades misses, popups)            *_changed()      health_depleted()     |
                                                      |                    |           |
                                                      v                    v           v
                                                     HUD                 LevelController
                                                                                |
                                                                       level_finished(won)
                                                                                |
                                                                                v
                                                                            EndScreen
```

- `Chart` builds the `Note`s, which go to both `HitJudge` (for judging) and `NoteHighway` (for drawing).
- `NoteHighway` also listens to `input_routed` to flash the pressed lane.
- `LevelController` counts `note_judged` results to know when every note is done, and also listens for the song ending. When the level ends it calls `InputRouter.stop()` and `Conductor.stop_song()`.

- Every input source extends `InputSource` and timestamps inputs with `Conductor.song_time()`, never with system time.
- Give a source its Conductor with `set_conductor(conductor)` instead of hard-coding node paths.
- Inputs are read in `_unhandled_input`, so menus and pause screens can consume keys first.
- Key bindings live in **Project > Project Settings > Input Map** (`lane_0`–`lane_3`), so they can be remapped without code changes.

### Still to do

- [x] `InputRouter`: holds one `InputSource`, corrects for calibration/latency, and re-emits `input_routed` for `HitJudge`
- [x] `HitJudge`: compares input times with note times from the chart
- [x] Port `Chart` / `Note` from Python to GDScript, including the chart loader (beats to seconds with `(offset_ms + beat * 60000 / bpm) / 1000`, and `lane` or `gesture` as each `Note`'s `input_id` depending on the level's input type)
- [x] `NoteHighway`: falling notes, hit line, lane flash and judgment popups
- [x] `ScoreManager` and `HUD`: score, combo, accuracy and health (#29)
- [x] `LevelController` and `EndScreen`: win/lose condition (#30)
- [x] Results screen with restart (#32)
- [ ] Hold notes (the chart loader skips them for now) and gesture note visuals on the highway
- [x] `MotionInput`: the Python hand tracker runs as a separate process and sends gesture names to Godot over UDP; `MotionInput extends InputSource` receives them and emits `input_received`
- [x] Start screen with level select (#31), built from `song/levels.json`
- [ ] Turn on gesture levels (`GESTURE_INPUT_READY` in `song/level_catalog.gd`) once the highway draws gesture notes
- [ ] Team to agree on final timing windows (`TIMING_WINDOWS` in `gameplay/hit_judge.gd`) and whether the third tier is called "good" or "okay"
- [ ] Team to agree on final scoring and health values (`POINTS`, `ACCURACY_WEIGHTS` and `HEALTH_CHANGES` in `gameplay/score_manager.gd`)
- [ ] `GestureInput` should lowercase sign names before emitting them (`HitJudge` already tolerates either case)

The old Python `KeyboardInput` prototype has been replaced by `keyboard_input.gd`.

## Built with
- Godot 4 (GDScript)
- Python, MediaPipe and OpenCV for hand tracking
- VS Code with the godot-tools extension
