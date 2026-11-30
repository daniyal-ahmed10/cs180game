extends Node
## Manual test for NoteHighway: falling notes, hit line and hit feedback.
##
## Attach this script to the root Node of a new scene and press F6.
## Same setup as test_chart_loader.gd: loads PinkyUp_test.json and, after a
## 3-second countdown, plays the song. Notes fall down the four lanes; press
## D, F, J, K as each one crosses the hit line. Hits vanish, misses fade out
## grey, pressed lanes flash, and the judgment pops up above the hit line.
## Every judgment is also printed to the Output panel, and the totals are
## printed once the last note's window has passed. Escape stops the song.

const CHART_PATH: String = "res://song/savedCharts/KatseyePinkyUp/PinkyUp_test.json"

var _conductor: Conductor
var _keyboard_input: KeyboardInput
var _router: InputRouter
var _hit_judge: HitJudge
var _highway: NoteHighway
var _notes: Array[Note] = []
var _counts: Dictionary = {}        # HitJudge.Judgment -> int
var _finished: bool = false


# Loads the chart, builds a Conductor playing its song, a KeyboardInput, an
# InputRouter, a HitJudge and a NoteHighway, wires them together, and starts
# the song after a 3-second countdown.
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

	for judgment: int in HitJudge.Judgment.values():
		_counts[judgment] = 0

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

	print("Countdown: presses are ignored for 3 seconds.")
	await get_tree().create_timer(3.0).timeout
	_conductor.start_song()
	print("Song started. Press D F J K as notes cross the line (Escape stops the song).")


# Prints the totals once the last note's window has passed.
func _process(_delta: float) -> void:
	if _finished or _conductor == null or not _conductor.is_running():
		return
	var time: float = _conductor.song_time()
	# This node processes before its HitJudge child, so sweep misses here first
	# to make sure the last note is counted before the summary prints.
	_hit_judge.check_misses(time)
	var last_note: Note = _notes.back()
	if time > last_note.time + _hit_judge.good_window():
		_finished = true
		_print_summary()
		_router.stop()


# Stops the song on Escape.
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
	_counts[judgment] += 1

	if judgment == HitJudge.Judgment.MISS:
		print("%s lane %s at %.3f s" % [label, note.input_id, note.time])
	else:
		print("%s lane %s at %.3f s (%+.3f)" % [label, note.input_id, note.time + offset, offset])


# Prints how many notes got each judgment.
func _print_summary() -> void:
	print("---- results ----")
	for judgment: int in HitJudge.Judgment.values():
		print("%s: %d" % [HitJudge.Judgment.keys()[judgment], _counts[judgment]])
	print("total notes: %d" % _notes.size())
