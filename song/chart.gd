class_name Chart
extends RefCounted
## One song's chart: its metadata, its audio, and its notes.
##
## Reads the JSON files saved by the Python prototype (song/chartClass.py):
##   { "title", "audio_file", "bpm", "offset_ms",
##     "notes": [ { "position", "lane", "note_type", "gesture", "duration" }, ... ] }
## Note positions are stored in beats. build_notes() turns them into Note
## objects in song seconds, ready for HitJudge.set_notes().
##
## HOW THE GAME USES IT:
##   var chart: Chart = Chart.load_from_file("res://song/savedCharts/KatseyePinkyUp/PinkyUp.json")
##   conductor.stream = chart.load_audio()
##   conductor.bpm = chart.bpm
##   hit_judge.set_notes(chart.build_notes("keyboard"))

## Fields every chart file must have, with the JSON types they may use.
const REQUIRED_FIELDS: Dictionary = {
	"title": [TYPE_STRING],
	"audio_file": [TYPE_STRING],
	"bpm": [TYPE_FLOAT, TYPE_INT],
	"offset_ms": [TYPE_FLOAT, TYPE_INT],
	"notes": [TYPE_ARRAY],
}

## Fields every note must have. The Python prototype always writes all of
## them (gesture is "none" when a note has no gesture). duration is optional.
const REQUIRED_NOTE_FIELDS: Dictionary = {
	"position": [TYPE_FLOAT, TYPE_INT],
	"lane": [TYPE_FLOAT, TYPE_INT],
	"note_type": [TYPE_STRING],
	"gesture": [TYPE_STRING],
}

## Gesture value the Python prototype uses for "this note has no gesture".
const NO_GESTURE: String = "none"

var title: String = ""
var audio_file: String = ""            # relative to the chart's folder, or a full res:// path
var bpm: float = 120.0
var offset_ms: float = 0.0             # delay before beat 0 in the audio
var notes_data: Array[Dictionary] = [] # raw note dictionaries, exactly as in the file
var source_path: String = ""           # the file this chart was loaded from


# Reads and checks a chart file. Returns null (after push_error) if the file
# is missing, isn't valid JSON, or is missing a field.
static func load_from_file(path: String) -> Chart:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Chart: can't open %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return null
	var text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		push_error("Chart: bad JSON in %s at line %d: %s" % [
			path, json.get_error_line(), json.get_error_message()])
		return null

	var data: Variant = json.data
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Chart: %s must contain a JSON object at the top level" % path)
		return null
	if not _has_fields(data, REQUIRED_FIELDS, path):
		return null

	var raw_notes: Array = data["notes"]
	for i in raw_notes.size():
		var raw_note: Variant = raw_notes[i]
		if typeof(raw_note) != TYPE_DICTIONARY:
			push_error("Chart: %s note %d must be a JSON object" % [path, i])
			return null
		if not _has_fields(raw_note, REQUIRED_NOTE_FIELDS, "%s note %d" % [path, i]):
			return null

	if float(data["bpm"]) <= 0.0:
		push_error("Chart: %s has bpm %s; it must be above 0" % [path, data["bpm"]])
		return null

	var chart: Chart = Chart.new()
	chart.title = data["title"]
	chart.audio_file = data["audio_file"]
	chart.bpm = float(data["bpm"])
	chart.offset_ms = float(data["offset_ms"])
	chart.notes_data.assign(raw_notes)
	chart.source_path = path
	return chart


# Converts the chart's notes into Note objects for one input type, sorted by
# time. input_type is "keyboard" (input_id = lane, an int) or "gesture"
# (input_id = gesture name, a String). Only tap notes are supported for now:
# hold notes, unknown note types, and (for gesture levels) notes with no
# gesture are skipped, with one warning per kind of skip.
func build_notes(input_type: String) -> Array[Note]:
	var notes: Array[Note] = []
	if input_type != "keyboard" and input_type != "gesture":
		push_error("Chart: unknown input type %s (expected \"keyboard\" or \"gesture\")" % input_type)
		return notes

	var skipped_holds: int = 0
	var skipped_unknown: int = 0
	var skipped_no_gesture: int = 0

	for raw_note: Dictionary in notes_data:
		var note_type: String = raw_note["note_type"]
		if note_type == "hold":
			skipped_holds += 1
			continue
		if note_type != "tap":
			skipped_unknown += 1
			continue

		var input_id: Variant
		if input_type == "keyboard":
			input_id = int(raw_note["lane"])  # JSON numbers parse as floats
		else:
			var gesture: String = raw_note["gesture"]
			if gesture == NO_GESTURE or gesture == "":
				skipped_no_gesture += 1
				continue
			input_id = gesture

		notes.append(Note.new(beat_to_seconds(float(raw_note["position"])), input_id))

	if skipped_holds > 0:
		push_warning("Chart: skipped %d hold note(s) in %s; hold notes aren't supported yet" % [
			skipped_holds, title])
	if skipped_unknown > 0:
		push_warning("Chart: skipped %d note(s) with an unknown note_type in %s" % [
			skipped_unknown, title])
	if skipped_no_gesture > 0:
		push_warning("Chart: skipped %d note(s) with no gesture in %s" % [
			skipped_no_gesture, title])

	notes.sort_custom(func(a: Note, b: Note) -> bool: return a.time < b.time)
	return notes


# Converts a position in beats to song seconds, counting the chart's offset.
func beat_to_seconds(beat: float) -> float:
	return (offset_ms + beat * 60000.0 / bpm) / 1000.0


# Loads the song audio. audio_file is resolved relative to the chart file's
# folder unless it is already a full res:// path. Returns null (after
# push_error) if it can't be loaded.
func load_audio() -> AudioStream:
	var path: String = audio_path()
	# ResourceLoader rather than FileAccess: in an exported game the original
	# .ogg isn't there, only its imported version, which ResourceLoader finds.
	if not ResourceLoader.exists(path):
		push_error("Chart: audio file %s for %s not found" % [path, title])
		return null

	var stream: AudioStream = load(path) as AudioStream
	if stream == null:
		push_error("Chart: %s for %s is not an audio file Godot can play" % [path, title])
	return stream


# The full res:// path of the song audio.
func audio_path() -> String:
	if audio_file.begins_with("res://"):
		return audio_file
	return source_path.get_base_dir().path_join(audio_file)


# True if data has every field in fields with an allowed type. Otherwise
# push_errors which field is missing or wrong, naming where with context.
static func _has_fields(data: Dictionary, fields: Dictionary, context: String) -> bool:
	for field: String in fields:
		if not data.has(field):
			push_error("Chart: %s is missing \"%s\"" % [context, field])
			return false
		var allowed: Array = fields[field]
		if not allowed.has(typeof(data[field])):
			push_error("Chart: %s has \"%s\" of the wrong type (%s)" % [
				context, field, type_string(typeof(data[field]))])
			return false
	return true
