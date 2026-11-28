extends Node
## Manual test for HitJudge.
##
## Attach this script to the root Node of a new scene and press F6.
## After a 3-second countdown the song starts. There is one note every 0.5 s
## from 2.0 s to 10.0 s, cycling lanes 0, 1, 2, 3 (keys D, F, J, K). Press the
## matching key on each note and watch the Output panel: every hit and miss is
## printed. Once the last note's window has passed, the totals are printed.

const FIRST_NOTE_TIME: float = 2.0
const LAST_NOTE_TIME: float = 10.0
const NOTE_SPACING: float = 0.5
const LANE_COUNT: int = 4

var _conductor: Conductor
var _keyboard_input: KeyboardInput
var _router: InputRouter
var _hit_judge: HitJudge
var _notes: Array[Note] = []
var _counts: Dictionary = {}        # HitJudge.Judgment -> int
var _finished: bool = false


# Builds a Conductor, a KeyboardInput, an InputRouter and a HitJudge, wires
# them together, and starts the song after a 3-second countdown.
func _ready() -> void:
	_run_matching_checks()

	_conductor = Conductor.new()
	add_child(_conductor)
	# Not started yet: the router ignores presses until start_song() is called.

	_keyboard_input = KeyboardInput.new()
	add_child(_keyboard_input)
	_keyboard_input.set_conductor(_conductor)

	_router = InputRouter.new({"keyboard": _keyboard_input})
	add_child(_router)
	_router.set_conductor(_conductor)
	_router.choose_source_for_level("keyboard")

	_notes = _make_notes()
	for judgment: int in HitJudge.Judgment.values():
		_counts[judgment] = 0

	_hit_judge = HitJudge.new()
	add_child(_hit_judge)
	_hit_judge.set_difficulty("medium")
	_hit_judge.set_notes(_notes)
	_hit_judge.set_conductor(_conductor)
	_hit_judge.set_router(_router)
	_hit_judge.note_judged.connect(_on_note_judged)

	print("HitJudge test running. %d notes, lanes cycle D F J K every %.1f s from %.1f s." % [
		_notes.size(), NOTE_SPACING, FIRST_NOTE_TIME])

	print("Countdown: presses are ignored for 3 seconds.")
	await get_tree().create_timer(3.0).timeout
	_conductor.start_song()  # No stream set, so this runs a silent clock.
	print("Song started.")


# Prints the totals once the last note's window has passed.
func _process(_delta: float) -> void:
	if _finished or not _conductor.is_running():
		return
	var time: float = _conductor.song_time()
	# This node processes before its HitJudge child, so sweep misses here first
	# to make sure the last note is counted before the summary prints.
	_hit_judge.check_misses(time)
	if time > LAST_NOTE_TIME + _hit_judge.good_window():
		_finished = true
		_print_summary()
		_router.stop()
		_conductor.stop_song()


# One note every NOTE_SPACING seconds from FIRST_NOTE_TIME to LAST_NOTE_TIME,
# cycling lanes 0, 1, 2, 3.
func _make_notes() -> Array[Note]:
	var notes: Array[Note] = []
	var count: int = roundi((LAST_NOTE_TIME - FIRST_NOTE_TIME) / NOTE_SPACING) + 1
	for i in count:
		notes.append(Note.new(FIRST_NOTE_TIME + i * NOTE_SPACING, i % LANE_COUNT))
	return notes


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


# Checks input_id matching on a separate HitJudge, without the clock or the
# keyboard, and prints PASS/FAIL for each case.
func _run_matching_checks() -> void:
	print("---- input_id matching checks ----")

	var stored: Note = Note.new(1.0, "Open_Palm")
	_print_check("Note stores sign names lowercase", stored.input_id == "open_palm")

	_print_check("input \"Open_Palm\" matches note \"open_palm\"",
		not _judge_once(Note.new(1.0, "open_palm"), "Open_Palm").is_empty())
	_print_check("input int 0 matches note lane 0",
		not _judge_once(Note.new(1.0, 0), 0).is_empty())
	_print_check("input String \"0\" does not match note lane 0",
		_judge_once(Note.new(1.0, 0), "0").is_empty())


# Judges a single press, exactly on time, against a one-note chart and returns
# the result ({} if the press didn't match the note).
func _judge_once(note: Note, input_id: Variant) -> Dictionary:
	var judge: HitJudge = HitJudge.new()
	judge.set_notes([note])
	var result: Dictionary = judge.judge(input_id, note.time)
	judge.free()  # never added to the tree, so it must be freed by hand
	return result


# Prints one check result as "PASS: ..." or "FAIL: ...".
func _print_check(description: String, passed: bool) -> void:
	print("%s: %s" % ["PASS" if passed else "FAIL", description])


# Prints how many notes got each judgment.
func _print_summary() -> void:
	print("---- results ----")
	for judgment: int in HitJudge.Judgment.values():
		print("%s: %d" % [HitJudge.Judgment.keys()[judgment], _counts[judgment]])
	print("total notes: %d" % _notes.size())
