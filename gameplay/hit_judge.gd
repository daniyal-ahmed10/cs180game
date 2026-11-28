class_name HitJudge
extends Node
## Decides how well each player input lines up with the level's notes.
##
## It does two jobs:
##   1. judge(): for each routed input, finds the nearest unjudged note with the
##      same input_id and grades it PERFECT, GREAT or GOOD by timing.
##   2. check_misses(): every frame while the song runs, marks notes whose
##      window has fully passed without a hit as MISS.
## Every hit and every miss is announced once through note_judged(result).
##
## HOW THE GAME USES IT:
##   hit_judge.set_difficulty("hard")
##   hit_judge.set_notes(notes)          # Array of Note
##   hit_judge.set_conductor(conductor)
##   hit_judge.set_router(input_router)
##   hit_judge.note_judged.connect(score_manager.on_note_judged)
##   conductor.start_song()
##
## A result is a Dictionary: { "judgment": Judgment, "note": Note, "offset": float },
## where offset = song_time - note.time in seconds (negative = early). For a
## MISS, offset is how late the miss was noticed, which is always past the
## good window.

enum Judgment { PERFECT, GREAT, GOOD, MISS }

## Emitted for every hit and every miss, with the result Dictionary above.
signal note_judged(result: Dictionary)

## Timing windows per difficulty, in seconds either side of the note.
## These are starting values, to be tuned in playtesting. For reference, the
## older Python prototype (song/scoreMgrClass.py) used 20/70/110 ms and called
## the third tier "okay" instead of "good".
const TIMING_WINDOWS: Dictionary = {
	"easy": { "perfect": 0.09, "great": 0.14, "good": 0.20 },
	"medium": { "perfect": 0.06, "great": 0.11, "good": 0.16 },
	"hard": { "perfect": 0.045, "great": 0.09, "good": 0.13 },
}

const DEFAULT_DIFFICULTY: String = "medium"

var _difficulty: String = DEFAULT_DIFFICULTY
var _windows: Dictionary = TIMING_WINDOWS[DEFAULT_DIFFICULTY]
var _notes: Array[Note] = []        # sorted by time
var _first_open: int = 0            # every note before this index is judged
var _router: InputRouter = null
var _conductor: Conductor = null    # set via set_conductor(); the song clock


# Sweeps for misses every frame, but only while the song is playing.
func _process(_delta: float) -> void:
	if _conductor != null and _conductor.is_running():
		check_misses(_conductor.song_time())


# ---- setup ----

# Selects the timing windows: "easy", "medium" or "hard". Unknown names are
# rejected and the current windows are kept.
func set_difficulty(difficulty: String) -> void:
	if not TIMING_WINDOWS.has(difficulty):
		push_error("HitJudge: unknown difficulty %s" % difficulty)
		return
	_difficulty = difficulty
	_windows = TIMING_WINDOWS[difficulty]


# The difficulty whose windows are in use.
func get_difficulty() -> String:
	return _difficulty


# The outer edge of the hit window, in seconds. A note further than this from
# an input can't be hit by it, and becomes a MISS once this much time has passed.
func good_window() -> float:
	return _windows["good"]


# Stores the level's notes, sorted by time. The caller's array is not modified.
func set_notes(notes: Array) -> void:
	_notes.assign(notes)
	_notes.sort_custom(func(a: Note, b: Note) -> bool: return a.time < b.time)
	_first_open = 0
	_advance_first_open()


# Connects router.input_routed to judge(). Any previously set router is
# disconnected first, so inputs are never judged twice.
func set_router(router: InputRouter) -> void:
	if _router != null and _router.input_routed.is_connected(judge):
		_router.input_routed.disconnect(judge)
	_router = router
	if _router != null and not _router.input_routed.is_connected(judge):
		_router.input_routed.connect(judge)


# Sets the Conductor used as the song clock for miss checks.
func set_conductor(conductor: Conductor) -> void:
	_conductor = conductor


# ---- judging ----

# Judges one input. Finds the nearest unjudged note with the same input_id
# within the good window, marks it judged, emits note_judged and returns the
# result. Returns {} for a stray press with no note in range (not a miss).
func judge(input_id: Variant, song_time: float) -> Dictionary:
	var good: float = good_window()
	var best: Note = null
	var best_distance: float = INF

	for i in range(_first_open, _notes.size()):
		var note: Note = _notes[i]
		if note.time > song_time + good:
			break  # sorted, so every later note is out of range too
		if note.judged or not _same_input(note.input_id, input_id):
			continue
		var distance: float = absf(song_time - note.time)
		if distance <= good and distance < best_distance:  # ties go to the earlier note
			best = note
			best_distance = distance

	if best == null:
		return {}

	var offset: float = song_time - best.time
	return _finish(best, _grade(offset), offset)


# Marks every unjudged note whose time + good window has passed as MISS,
# emits note_judged for each, and returns their results (oldest first).
func check_misses(song_time: float) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	var good: float = good_window()

	for i in range(_first_open, _notes.size()):
		var note: Note = _notes[i]
		if note.time + good >= song_time:
			break  # sorted, so every later note is still hittable
		if not note.judged:
			results.append(_finish(note, Judgment.MISS, song_time - note.time))

	return results


# ---- helpers ----

# Grades a hit by how far it was from the note. Assumes |offset| <= good window.
func _grade(offset: float) -> Judgment:
	var distance: float = absf(offset)
	if distance <= _windows["perfect"]:
		return Judgment.PERFECT
	if distance <= _windows["great"]:
		return Judgment.GREAT
	return Judgment.GOOD


# Marks the note judged, emits note_judged, and returns the result.
func _finish(note: Note, judgment: Judgment, offset: float) -> Dictionary:
	note.judged = true
	_advance_first_open()
	var result: Dictionary = { "judgment": judgment, "note": note, "offset": offset }
	note_judged.emit(result)
	return result


# Moves _first_open past any judged notes at the front, so searches skip them.
func _advance_first_open() -> void:
	while _first_open < _notes.size() and _notes[_first_open].judged:
		_first_open += 1


# True if two input_ids name the same input. Sign names are compared
# lowercase, because charts store gestures as "open_palm" but MediaPipe
# reports "Open_Palm". String and StringName count as the same. Anything else
# (int lanes) must match type and value exactly, so lane 0 never matches "0".
func _same_input(a: Variant, b: Variant) -> bool:
	if _is_text(a) and _is_text(b):
		return String(a).to_lower() == String(b).to_lower()
	return typeof(a) == typeof(b) and a == b


# True for String and StringName values.
func _is_text(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME
