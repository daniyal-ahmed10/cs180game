class_name LevelCatalog
extends RefCounted
## Reads the list of playable levels from song/levels.json.
##
## WHERE ITS DATA COMES FROM:
##   song/levels.json, a JSON array with one entry per level:
##     { "name": "Pinky Up", "difficulty": "medium", "input": "keyboard",
##       "chart": "res://song/savedCharts/KatseyePinkyUp/PinkyUp_test.json" }
##
## WHO USES IT:
##   - The start screen calls load_grouped() and makes one button per level.
##   - The gameplay scene calls load_levels() only as a fallback, when it is
##     run on its own (F6) without a level picked on the start screen.
##   - Both ask is_input_ready() whether a level's input type can be played yet.
##
## HOW TO ADD A NEW LEVEL (no code changes needed):
##   1. Put the song's audio and chart JSON in their own folder under
##      song/savedCharts/, like KatseyePinkyUp/.
##   2. Add an entry to the array in song/levels.json (mind the commas):
##        {
##          "name": "My Song",                     <- text on the button
##          "difficulty": "hard",                  <- "easy", "medium" or "hard"
##          "input": "keyboard",                   <- "keyboard" or "gesture"
##          "chart": "res://song/savedCharts/MySong/MySong.json"
##        }
##      Easy levels are meant for hand tracking ("gesture"); Medium and Hard
##      for the keyboard. The difficulty also picks HitJudge's timing windows.
##   3. Run the game. The level appears under its difficulty, in the same order
##      as in the file. If an entry is wrong (missing field, misspelt
##      difficulty or input, chart path that doesn't exist), the Output panel
##      says which entry and why, and that one level is left off the menu.
##
## Every function is static, so nothing needs to be created:
##   var levels: Dictionary = LevelCatalog.load_grouped()

## Where the level list lives.
const LEVELS_PATH: String = "res://song/levels.json"

## The difficulties, in the order the start screen shows them.
const DIFFICULTIES: Array[String] = ["easy", "medium", "hard"]

## The input types a level can use. They match the names InputRouter knows
## its sources by (see InputRouter.choose_source_for_level()).
const INPUT_TYPES: Array[String] = ["gesture", "keyboard"]

## Fields every entry must have. All of them are text.
const REQUIRED_FIELDS: Array[String] = ["name", "difficulty", "input", "chart"]

## ==================== TURN ON HAND-TRACKING LEVELS HERE ====================
## Whether levels with "input": "gesture" can be played. While false, they
## appear on the start screen but are disabled ("Hand tracking coming soon").
##
## MotionInput (inputs/motion_input.gd) now exists and can feed gestures to
## InputRouter, but NoteHighway doesn't draw gesture notes yet (it only draws
## int lanes 0-3), so a gesture level would play with nothing on screen to
## follow. Set this to true once the highway can show gesture notes.
const GESTURE_INPUT_READY: bool = false
## ============================================================================


# Loads levels.json and returns its valid entries grouped by difficulty:
#   { "easy": [ ... ], "medium": [ {Pinky Up entry} ], "hard": [ ... ] }
# Every difficulty is always present (an empty array if it has no levels) and
# the keys come in DIFFICULTIES order, so the start screen can loop over the
# result and get its sections in the right order. Within a difficulty, levels
# keep their order from the file.
static func load_grouped(path: String = LEVELS_PATH) -> Dictionary:
	var grouped: Dictionary = {}
	for difficulty: String in DIFFICULTIES:
		var section: Array[Dictionary] = []
		grouped[difficulty] = section

	for level: Dictionary in load_levels(path):
		grouped[level["difficulty"]].append(level)
	return grouped


# Loads levels.json and returns every valid entry, in file order. Bad entries
# are reported with push_error and left out, so one typo hides one level
# rather than breaking the whole menu. Returns an empty array (after an
# error) if the file itself is missing or isn't a JSON array.
static func load_levels(path: String = LEVELS_PATH) -> Array[Dictionary]:
	var levels: Array[Dictionary] = []

	# Step 1: read the file and parse it as JSON.
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("LevelCatalog: can't open %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return levels
	var text: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		push_error("LevelCatalog: bad JSON in %s at line %d: %s" % [
			path, json.get_error_line(), json.get_error_message()])
		return levels
	if typeof(json.data) != TYPE_ARRAY:
		push_error("LevelCatalog: %s must contain a JSON array of levels, [ {...}, {...} ]" % path)
		return levels

	# Step 2: check each entry on its own and keep only the good ones.
	var entries: Array = json.data
	for i in entries.size():
		var level: Dictionary = _check_entry(entries[i], i, path)
		if not level.is_empty():
			levels.append(level)
	return levels


# True if levels with this input type can be played now. Keyboard levels
# always can; gesture levels depend on GESTURE_INPUT_READY above. This is the
# one place that decides it, so turning hand tracking on is a one-line change.
static func is_input_ready(input_type: String) -> bool:
	if input_type == "gesture":
		return GESTURE_INPUT_READY
	return INPUT_TYPES.has(input_type)


# Checks one entry from levels.json. Returns a clean copy holding just the
# four fields if it is valid, or {} (after a push_error that names the entry
# and the problem) if it isn't. index is the entry's position in the file,
# counting from 0, so the error can point at it even if the name is missing.
static func _check_entry(entry: Variant, index: int, path: String) -> Dictionary:
	if typeof(entry) != TYPE_DICTIONARY:
		push_error("LevelCatalog: %s entry %d must be a JSON object { ... }; skipped" % [path, index])
		return {}

	# Name the entry in errors by its position, plus its name if it has one.
	var where: String = "%s entry %d" % [path, index]
	if typeof(entry.get("name")) == TYPE_STRING:
		where += " (\"%s\")" % entry["name"]

	# Every field must be there and be non-empty text.
	for field: String in REQUIRED_FIELDS:
		if not entry.has(field):
			push_error("LevelCatalog: %s is missing \"%s\"; skipped" % [where, field])
			return {}
		if typeof(entry[field]) != TYPE_STRING or String(entry[field]).strip_edges() == "":
			push_error("LevelCatalog: %s has \"%s\" that isn't non-empty text; skipped" % [where, field])
			return {}

	# difficulty and input are compared lowercase, so "Medium" still works.
	var difficulty: String = String(entry["difficulty"]).to_lower()
	if not DIFFICULTIES.has(difficulty):
		push_error("LevelCatalog: %s has unknown difficulty \"%s\" (expected one of %s); skipped" % [
			where, entry["difficulty"], DIFFICULTIES])
		return {}

	var input_type: String = String(entry["input"]).to_lower()
	if not INPUT_TYPES.has(input_type):
		push_error("LevelCatalog: %s has unknown input \"%s\" (expected one of %s); skipped" % [
			where, entry["input"], INPUT_TYPES])
		return {}

	# Check the chart exists now, so a wrong path shows up as a clear error on
	# the menu rather than as a failed load after the player clicks the level.
	var chart_path: String = entry["chart"]
	if not FileAccess.file_exists(chart_path):
		push_error("LevelCatalog: %s has chart \"%s\", which doesn't exist; skipped" % [where, chart_path])
		return {}

	return {
		"name": entry["name"],
		"difficulty": difficulty,
		"input": input_type,
		"chart": chart_path,
	}
