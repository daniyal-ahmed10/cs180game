extends Node
## Manual test for ScoreManager and the HUD.
##
## Attach this script to the root Node of a new scene and press F6.
## Same setup as test_note_highway.gd: loads PinkyUp_test.json and, after a
## 3-second countdown, plays the song with notes falling down the highway.
## On top of that, a ScoreManager scores every judgment from the HitJudge and
## a HUD shows the score, accuracy, combo and health bar.
##
## Things to check:
##   - Score goes up 300 / 200 / 100 per PERFECT / GREAT / GOOD hit.
##   - Combo appears from 2 hits in a row and disappears on a miss.
##   - Accuracy starts at 100.0% and moves after every judgment.
##   - Health drops 10 per miss and turns red below 30. Let notes go by to
##     empty it: "Health depleted!" is printed once, and the song keeps going.
## Every judgment is printed to the Output panel, and the final results are
## printed once the last note's window has passed (or when Escape stops the song).
##
## How the pieces connect:
##   KeyboardInput -> InputRouter -> HitJudge -> ScoreManager -> HUD
##                                         \-> NoteHighway (falling notes, popups)

const CHART_PATH: String = "res://song/savedCharts/KatseyePinkyUp/PinkyUp_test.json"

var _conductor: Conductor
var _keyboard_input: KeyboardInput
var _router: InputRouter
var _hit_judge: HitJudge
var _highway: NoteHighway
var _score_manager: ScoreManager
var _hud: HUD
var _notes: Array[Note] = []
var _finished: bool = false


# Loads the chart, builds a Conductor playing its song, a KeyboardInput, an
# InputRouter, a HitJudge, a NoteHighway, a ScoreManager and a HUD, wires them
# together, and starts the song after a 3-second countdown.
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

	# ScoreManager turns HitJudge's results into numbers; the HUD shows them.
	# The HUD is added after the highway so it is created on top of it (being a
	# CanvasLayer, it would draw above the highway anyway).
	_score_manager = ScoreManager.new()
	add_child(_score_manager)
	_score_manager.set_hit_judge(_hit_judge)
	_score_manager.health_depleted.connect(_on_health_depleted)

	_hud = HUD.new()
	add_child(_hud)
	_hud.set_score_manager(_score_manager)

	print("Countdown: presses are ignored for 3 seconds.")
	await get_tree().create_timer(3.0).timeout
	_conductor.start_song()
	print("Song started. Press D F J K as notes cross the line (Escape stops the song).")


# Prints the final results once the last note's window has passed.
func _process(_delta: float) -> void:
	if _finished or _conductor == null or not _conductor.is_running():
		return
	var time: float = _conductor.song_time()
	# This node processes before its HitJudge child, so sweep misses here first
	# to make sure the last note is counted before the results print.
	_hit_judge.check_misses(time)
	var last_note: Note = _notes.back()
	if time > last_note.time + _hit_judge.good_window():
		_finished = true
		_print_results()
		_router.stop()


# Stops the song and input on Escape, and prints the results so far if the
# song hadn't reached the end yet.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _conductor != null and _conductor.is_running():
			_conductor.stop_song()
			if _router != null:
				_router.stop()
			print("Stopped the song.")
			if not _finished:
				_finished = true
				_print_results()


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


# Runs once, the first time health reaches 0. The song deliberately keeps
# playing: ending the level is the win/lose screen's job (issue #30).
func _on_health_depleted() -> void:
	print("Health depleted!")


# Prints everything a results screen would show, read from ScoreManager's getters.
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
