extends Node
## Manual test for LevelController and EndScreen (win/lose).
##
## Attach this script to the root Node of a new scene and press F6.
## Same setup as test_score_hud.gd: loads PinkyUp_test.json and, after a
## 3-second countdown, plays the song with falling notes, scoring and the HUD.
## On top of that, a LevelController decides when the level ends and an
## EndScreen shows the result.
##
## Things to check:
##   - WIN: play through the chart. About 2 seconds after the last note is
##     judged, the music stops, the notes freeze and "YOU WIN!" appears.
##   - LOSE: let notes go by. When health reaches 0 (10 misses in a row from
##     full health), everything stops at once and "YOU LOSE" appears.
##   - After either, D F J K do nothing.
## "LEVEL WON" or "LEVEL LOST" and the final stats are printed to the Output
## panel too. Escape stops the song and input before the end, without
## showing a result.
##
## How the pieces connect:
##   KeyboardInput -> InputRouter -> HitJudge -> ScoreManager -> HUD
##                                       |            |
##                                       v            v (health_depleted)
##                                   NoteHighway   LevelController -> EndScreen
##   LevelController also hears HitJudge (to count judged notes) and the
##   Conductor (song finished), and stops the Conductor and InputRouter.

const CHART_PATH: String = "res://song/savedCharts/KatseyePinkyUp/PinkyUp_test.json"

var _conductor: Conductor
var _keyboard_input: KeyboardInput
var _router: InputRouter
var _hit_judge: HitJudge
var _highway: NoteHighway
var _score_manager: ScoreManager
var _hud: HUD
var _level_controller: LevelController
var _end_screen: EndScreen
var _notes: Array[Note] = []


# Loads the chart, builds and wires every piece of a level (Conductor,
# KeyboardInput, InputRouter, HitJudge, NoteHighway, ScoreManager, HUD,
# LevelController, EndScreen), and starts the song after a 3-second countdown.
func _ready() -> void:
	var chart: Chart = Chart.load_from_file(CHART_PATH)
	if chart == null:
		print("Chart failed to load; see the error above.")
		return

	_notes = chart.build_notes("keyboard")
	print("Loaded %s: %d notes at %s bpm." % [chart.title, _notes.size(), chart.bpm])
	if _notes.is_empty():
		print("Chart has no playable notes; nothing to test.")
		return

	_conductor = Conductor.new()
	add_child(_conductor)
	_conductor.bpm = chart.bpm
	_conductor.stream = chart.load_audio()
	if _conductor.stream == null:
		print("Audio failed to load; falling back to the silent clock.")

	_keyboard_input = KeyboardInput.new()
	add_child(_keyboard_input)
	_keyboard_input.set_conductor(_conductor)

	_router = InputRouter.new({"keyboard": _keyboard_input})
	add_child(_router)
	_router.set_conductor(_conductor)
	_router.choose_source_for_level("keyboard")

	_hit_judge = HitJudge.new()
	add_child(_hit_judge)
	_hit_judge.set_difficulty("medium")
	_hit_judge.set_notes(_notes)
	_hit_judge.set_conductor(_conductor)
	_hit_judge.set_router(_router)
	_hit_judge.note_judged.connect(_on_note_judged)

	_highway = NoteHighway.new()
	add_child(_highway)
	_highway.set_conductor(_conductor)
	_highway.set_notes(_notes)
	_highway.set_hit_judge(_hit_judge)
	_highway.set_router(_router)

	_score_manager = ScoreManager.new()
	add_child(_score_manager)
	_score_manager.set_hit_judge(_hit_judge)

	_hud = HUD.new()
	add_child(_hud)
	_hud.set_score_manager(_score_manager)

	# LevelController waits for every note to be judged (or health to run
	# out), then stops the song and input and sends level_finished.
	_level_controller = LevelController.new()
	add_child(_level_controller)
	_level_controller.setup(_conductor, _router, _hit_judge, _score_manager, _notes.size())
	_level_controller.level_finished.connect(_on_level_finished)

	# Added last and on a higher CanvasLayer, so it covers the highway and HUD.
	# It starts hidden.
	_end_screen = EndScreen.new()
	add_child(_end_screen)

	print("Countdown: presses are ignored for 3 seconds.")
	await get_tree().create_timer(3.0).timeout
	_conductor.start_song()
	print("Song started. Press D F J K as notes cross the line (Escape stops the song).")


# Stops the song and input on Escape. LevelController only counts down to a
# win while the song is running, so stopping it here means no result appears.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _conductor != null and _conductor.is_running():
			_conductor.stop_song()
			if _router != null:
				_router.stop()
			print("Stopped the song.")


# Prints each hit or miss, e.g. "PERFECT lane 2 at 4.012 s (+0.012)" or
# "MISS lane 0 at 3.500 s".
func _on_note_judged(result: Dictionary) -> void:
	var judgment: int = result["judgment"]
	var note: Note = result["note"]
	var offset: float = result["offset"]
	var label: String = HitJudge.Judgment.keys()[judgment]

	if judgment == HitJudge.Judgment.MISS:
		print("%s lane %s at %.3f s" % [label, note.input_id, note.time])
	else:
		print("%s lane %s at %.3f s (%+.3f)" % [label, note.input_id, note.time + offset, offset])


# Runs once when LevelController ends the level. By now the song and input
# have already been stopped by the controller; this just shows the result.
func _on_level_finished(won: bool) -> void:
	_end_screen.show_result(won, _score_manager)
	print("LEVEL WON" if won else "LEVEL LOST")
	_print_results()


# Prints the final stats, read from ScoreManager's getters.
func _print_results() -> void:
	print("---- results ----")
	print("score: %d" % _score_manager.get_score())
	print("max combo: %d" % _score_manager.get_max_combo())
	print("accuracy: %.1f%%" % _score_manager.get_accuracy())
	print("health: %d" % _score_manager.get_health())
	var counts: Dictionary = _score_manager.get_judgment_counts()
	for judgment: int in HitJudge.Judgment.values():
		print("%s: %d" % [HitJudge.Judgment.keys()[judgment], counts[judgment]])
	print("judged: %d of %d notes" % [_score_manager.get_judged_count(), _notes.size()])
