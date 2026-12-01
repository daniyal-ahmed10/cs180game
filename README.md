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
3. Press **F5**. The main scene is currently the keyboard input test: press D, F, J, K and the Output panel prints the lane and song time. Press Escape to stop input.
4. To play a full level, open `tests/test_win_lose.tscn` and press **F6** (run current scene). After a 3-second countdown, *Pinky Up* plays with falling notes, the score/health HUD and a win/lose screen at the end. Each judgment and the final stats are also printed in the Output panel.

The `.godot/` cache folder is created automatically and is git-ignored. Don't commit it.

### Project layout

| Path | What it is |
| --- | --- |
| `project.godot` | Godot project settings, including the Input Map (`lane_0`–`lane_3` = D, F, J, K) |
| `inputs/input_source.gd` | `InputSource`: base class for all input. Has `start()`, `stop()` and the `input_received(key, time)` signal |
| `inputs/keyboard_input.gd` | `KeyboardInput`: keyboard lanes for Medium/Hard levels. Emits `input_received(lane, song_time)` once per press (held keys don't repeat) and keeps a log of the last 100 inputs (`debug_mode` prints each one) |
| `inputs/input_router.gd` | `InputRouter`: owns the active `InputSource` for the level and re-emits its hits as `input_routed(input_id, song_time)`, corrected for `calibration_offset` and per-source `source_latency`. Inputs are discarded until `set_conductor()` is called |
| `song/conductor.gd` | `Conductor`: the game's **only** clock. `song_time()` returns seconds into the song, corrected for audio latency. With no song loaded it counts from `start_song()`, which is handy for tests |
| `song/note.gd` | `Note`: one note's `time` (song seconds) and `input_id` (an int lane, or a lowercase gesture name) |
| `song/chart.gd` | `Chart`: loads a chart JSON (title, audio file, bpm, offset, notes in beats), loads its audio, and builds `Note`s in seconds for a keyboard or gesture level. Hold notes are skipped for now |
| `song/savedCharts/` | One folder per song: the audio and its chart files (`PinkyUp_test.json` is a short, simple chart for testing) |
| `gameplay/hit_judge.gd` | `HitJudge`: grades each routed input against the nearest matching note (PERFECT / GREAT / GOOD, with timing windows per difficulty), marks notes MISS once their window passes, and emits `note_judged(result)` |
| `gameplay/note_highway.gd` | `NoteHighway`: draws the 4 lanes, hit line and falling notes (positioned only from `song_time()`), flashes pressed lanes and pops up each judgment |
| `gameplay/score_manager.gd` | `ScoreManager`: turns judgments into score, combo, max combo, accuracy, health and judgment counts. Emits `*_changed` signals and `health_depleted()` |
| `gameplay/hud.gd` | `HUD`: shows score, accuracy, combo and the health bar. Only listens to `ScoreManager` |
| `gameplay/level_controller.gd` | `LevelController`: ends the level as a loss when health hits 0, or as a win once every note is judged (after `end_delay`) or the song ends. Stops input and the song, then emits `level_finished(won)` |
| `gameplay/end_screen.gd` | `EndScreen`: simple "YOU WIN!" / "YOU LOSE" panel with the final stats. Has an empty button row for the results screen (#32) |
| `tests/test_keyboard_input.gd` / `.tscn` | Manual test scene for `KeyboardInput` |
| `tests/test_input_router.gd` / `.tscn` | Manual test scene for `InputRouter`: wires it to a `KeyboardInput` and prints each routed input |
| `tests/test_hit_judge.gd` / `.tscn` | Manual test scene for `HitJudge` with evenly spaced generated notes |
| `tests/test_chart_loader.gd` / `.tscn` | Manual test scene for `Chart`: loads `PinkyUp_test.json`, plays the song and judges key presses |
| `tests/test_note_highway.gd` / `.tscn` | Same as the chart loader test, plus the falling-note highway |
| `tests/test_score_hud.gd` / `.tscn` | Same as the highway test, plus `ScoreManager` and the `HUD` |
| `tests/test_win_lose.gd` / `.tscn` | The full level so far: highway, scoring, HUD, `LevelController` and `EndScreen` |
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
- [ ] Results screen with restart (#32)
- [ ] Hold notes (the chart loader skips them for now) and gesture note visuals on the highway
- [ ] `MotionInput`: the Python hand tracker can't run inside Godot, so it will run as a separate process and send results to Godot (e.g. over a local UDP socket). A GDScript `MotionInput extends InputSource` receives them and emits `input_received`, so the rest of the game works the same for both play styles
- [ ] Replace the test scene as the main scene once a real menu/level exists
- [ ] Team to agree on final timing windows (`TIMING_WINDOWS` in `gameplay/hit_judge.gd`) and whether the third tier is called "good" or "okay"
- [ ] Team to agree on final scoring and health values (`POINTS`, `ACCURACY_WEIGHTS` and `HEALTH_CHANGES` in `gameplay/score_manager.gd`)
- [ ] `GestureInput` should lowercase sign names before emitting them (`HitJudge` already tolerates either case)

The old Python `KeyboardInput` prototype has been replaced by `keyboard_input.gd`.

## Built with
- Godot 4 (GDScript)
- Python, MediaPipe and OpenCV for hand tracking
- VS Code with the godot-tools extension
