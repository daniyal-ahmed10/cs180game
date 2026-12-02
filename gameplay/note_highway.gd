class_name NoteHighway
extends Node2D
## Draws the note highway: four lanes, a hit line, falling notes and hit feedback.
##
## It does four jobs:
##   1. Draws the lanes side by side, centred in the window, with the hit line
##      near the bottom and each lane's key letter under it.
##   2. Shows each note as a rectangle falling down its lane. Positions come
##      only from Conductor.song_time(), so notes stay locked to the music.
##   3. Removes a note's rectangle when HitJudge reports it hit, and fades it
##      out when HitJudge reports a MISS.
##   4. Flashes a lane when its key is pressed and pops up the judgment text.
##
## HOW THE GAME USES IT:
##   note_highway.set_conductor(conductor)
##   note_highway.set_notes(notes)          # the same Array of Note HitJudge gets
##   note_highway.set_hit_judge(hit_judge)
##   note_highway.set_router(input_router)
##
## Only int lane input_ids (0-3) are drawn for now. Notes and inputs with
## String input_ids (gesture levels) are ignored until gesture visuals exist.
## Layout is in this node's local coordinates and assumes it sits at (0, 0).

const LANE_COUNT: int = 4

## Key letter shown under each lane. Matches KeyboardInput's default keys.
const KEY_LETTERS: Array[String] = ["D", "F", "J", "K"]

const GESTURE_FOOTER_LABELS: Array[String] = ["FIST", "PALM", "PEACE", "PINKY UP"]

## Note colour per lane. UPDATED SO EACH HAND GETSTURE HAS A DIFFERENT COLOR FOR EASE AND LOWER CONFUSION. 
const NOTE_COLORS: Array[Color] = [
	Color(0.95, 0.35, 0.45), # Lane 0: Coral Red (FIST)
	Color(0.35, 0.75, 0.95), # Lane 1: Sky Blue (PALM)
	Color(0.35, 0.90, 0.55), # Lane 2: Mint Green (PEACE)
	Color(0.95, 0.55, 0.85), # Lane 3: Katseye Pink (PINKY UP)
]

## Popup text colour per judgment, indexed by HitJudge.Judgment.
const JUDGMENT_COLORS: Array[Color] = [
	Color(1.0, 0.85, 0.2),   # PERFECT
	Color(0.3, 0.9, 0.4),    # GREAT
	Color(0.35, 0.65, 1.0),  # GOOD
	Color(0.9, 0.25, 0.25),  # MISS
]

const LANE_COLOR: Color = Color(0.12, 0.12, 0.16)
const LANE_FLASH_COLOR: Color = Color(0.3, 0.3, 0.4)
const LANE_BORDER_COLOR: Color = Color(0.3, 0.3, 0.35)
const HIT_LINE_COLOR: Color = Color(1.0, 1.0, 1.0)
const MISS_COLOR: Color = Color(0.45, 0.45, 0.45)


const GESTURE_LANES: Dictionary = {
	"fist": 0,
	"open_palm": 1,
	"peace": 2,
	"pinky_up": 3,
	"pointing": 0,
	"rock_on": 3,
	"index_touch": 1,
	"korean_heart": 2,
}

const GESTURE_LABELS: Dictionary = {
	"fist": "FIST",
	"open_palm": "PALM",
	"peace": "PEACE",
	"pinky_up": "PINKY UP",
	"pointing": "POINT",
	"rock_on": "ROCK",
	"index_touch": "TOUCH",
	"korean_heart": "HEART",
}


## Width of one lane, in pixels.
@export var lane_width: float = 100.0

## Distance of the hit line from the top of the window, in pixels.
@export var hit_line_y: float = 540.0

## How fast notes fall, in pixels per second of song time.
@export var scroll_speed: float = 400.0

## How far ahead of a note's time its rectangle is created, in seconds.
## Should be at least hit_line_y / scroll_speed so notes appear off screen.
@export var lookahead: float = 2.0

## Height of a note rectangle, in pixels.
@export var note_height: float = 20.0

@export var gesture_note_height: float = 36.0


## How long a lane stays bright after its key is pressed, in seconds.
@export var lane_flash_time: float = 0.1

## How long a judgment popup stays on screen, in seconds.
@export var popup_time: float = 0.4

## How long a missed note takes to fade out before it is freed, in seconds.
@export var miss_fade_time: float = 0.3

var _conductor: Conductor = null
var _hit_judge: HitJudge = null
var _router: InputRouter = null
var _notes: Array[Note] = []        # sorted by time
var _next_spawn: int = 0            # every note before this index has had its chance to spawn
var _visuals: Dictionary = {}       # Note -> ColorRect, falling and not yet judged
var _missed: Dictionary = {}        # Note -> ColorRect, fading out after a MISS
var _flash_left: Array[float] = [0.0, 0.0, 0.0, 0.0]  # seconds of flash left per lane
var _popup_left: float = 0.0
var _popup: Label = null
var _key_labels: Array[Label] = []

var _is_gesture_mode: bool = false

# Builds the key letter labels and the judgment popup, and keeps the layout
# centred when the window is resized.
func _ready() -> void:
	for i in LANE_COUNT:
		var label: Label = Label.new()
		label.text = KEY_LETTERS[i]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 28)
		add_child(label)
		_key_labels.append(label)

	_popup = Label.new()
	_popup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_popup.add_theme_font_size_override("font_size", 40)
	_popup.visible = false
	add_child(_popup)

	_update_footer_labels()
	get_viewport().size_changed.connect(_layout_labels)
	_layout_labels()


# Spawns, moves and frees note rectangles from the song time, and counts down
# the lane flashes and the popup.
func _process(delta: float) -> void:
	if _conductor != null:
		var time: float = _conductor.song_time()
		_spawn_notes(time)
		_move_notes(time)

	for i in LANE_COUNT:
		_flash_left[i] = maxf(_flash_left[i] - delta, 0.0)

	if _popup_left > 0.0:
		_popup_left -= delta
		if _popup_left <= 0.0:
			_popup.visible = false

	queue_redraw()


# Draws the lanes (brighter while flashing), their borders and the hit line.
# Note rectangles and labels are children, so they draw on top of this.
func _draw() -> void:
	var left: float = _lane_left()
	var height: float = get_viewport_rect().size.y
	for i in LANE_COUNT:
		var x: float = left + i * lane_width
		var flash: float = _flash_left[i] / lane_flash_time if lane_flash_time > 0.0 else 0.0
		draw_rect(Rect2(x, 0.0, lane_width, height), LANE_COLOR.lerp(LANE_FLASH_COLOR, flash))
		draw_line(Vector2(x, 0.0), Vector2(x, height), LANE_BORDER_COLOR, 2.0)
	var right: float = left + LANE_COUNT * lane_width
	draw_line(Vector2(right, 0.0), Vector2(right, height), LANE_BORDER_COLOR, 2.0)
	draw_line(Vector2(left, hit_line_y), Vector2(right, hit_line_y), HIT_LINE_COLOR, 4.0)


# ---- setup ----

# Sets the Conductor whose song time positions every note.
func set_conductor(conductor: Conductor) -> void:
	_conductor = conductor


# Stores the level's notes, sorted by time, and clears any note rectangles.
# The caller's array is not modified.
func set_notes(notes: Array[Note]) -> void:
	_clear_visuals()
	_notes.assign(notes)
	_notes.sort_custom(func(a: Note, b: Note) -> bool: return a.time < b.time)
	_next_spawn = 0

	_is_gesture_mode = not _notes.is_empty() and _is_text(_notes[0].input_id)
	_update_footer_labels()


# Connects judge.note_judged so hits and misses update the notes and popup.
# Any previously set HitJudge is disconnected first.
func set_hit_judge(judge: HitJudge) -> void:
	if _hit_judge != null and _hit_judge.note_judged.is_connected(_on_note_judged):
		_hit_judge.note_judged.disconnect(_on_note_judged)
	_hit_judge = judge
	if _hit_judge != null and not _hit_judge.note_judged.is_connected(_on_note_judged):
		_hit_judge.note_judged.connect(_on_note_judged)


# Connects router.input_routed so lane presses flash their lane.
# Any previously set router is disconnected first.
func set_router(router: InputRouter) -> void:
	if _router != null and _router.input_routed.is_connected(_on_input_routed):
		_router.input_routed.disconnect(_on_input_routed)
	_router = router
	if _router != null and not _router.input_routed.is_connected(_on_input_routed):
		_router.input_routed.connect(_on_input_routed)


# ---- notes ----

# Creates rectangles for notes that are now within the lookahead. Notes that
# are already judged or aren't int lanes are skipped.
func _spawn_notes(time: float) -> void:
	while _next_spawn < _notes.size() and _notes[_next_spawn].time - time <= lookahead:
		var note: Note = _notes[_next_spawn]
		_next_spawn += 1

		var lane: int = _lane_for(note.input_id)
		if note.judged or lane < 0:
			continue
		
		var is_gesture: bool = _is_text(note.input_id)
		var h: float = gesture_note_height if is_gesture else note_height

		var rect: ColorRect = ColorRect.new()
		rect.color = NOTE_COLORS[lane]
		rect.size = Vector2(lane_width - 8.0, h)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

		if is_gesture:
			var key: String = String(note.input_id).to_lower()
			var label: Label = Label.new()
			label.text = GESTURE_LABELS.get(key, key.to_upper())
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			label.add_theme_font_size_override("font_size", 15)
			label.add_theme_color_override("font_color", Color.BLACK)
			label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			rect.add_child(label)

		add_child(rect)
		_visuals[note] = rect


# Places every note rectangle from the song time alone:
# y = hit_line_y - (note.time - song_time) * scroll_speed.
# Rectangles that fall off the bottom of the window are freed, in case no
# HitJudge is reporting misses.
func _move_notes(time: float) -> void:
	var bottom: float = get_viewport_rect().size.y + gesture_note_height
	for visuals: Dictionary in [_visuals, _missed]:
		for note: Note in visuals.keys():
			var rect: ColorRect = visuals[note]

			# NEW: Resolve lane index via _lane_for() and read rect.size.y dynamically instead of assuming note.input_id is an int.
			var lane: int = _lane_for(note.input_id)
			var h: float = rect.size.y
			var y: float = hit_line_y - (note.time - time) * scroll_speed
			if y - h / 2.0 > bottom:
				rect.queue_free()
				visuals.erase(note)
				continue
			rect.position = Vector2(_lane_left() + lane * lane_width + 4.0, y - h / 2.0)


# Frees every note rectangle.
func _clear_visuals() -> void:
	for visuals: Dictionary in [_visuals, _missed]:
		for rect: ColorRect in visuals.values():
			rect.queue_free()
		visuals.clear()


# Frees a missed note's rectangle once its fade has finished.
func _remove_missed(note: Note) -> void:
	if _missed.has(note):
		_missed[note].queue_free()
		_missed.erase(note)


# ---- signal handling ----

# Runs for every HitJudge result. A hit frees the note's rectangle straight
# away; a MISS turns it grey and fades it out. Either way the popup updates.
func _on_note_judged(result: Dictionary) -> void:
	var judgment: int = result["judgment"]
	var note: Note = result["note"]

	if _visuals.has(note):
		var rect: ColorRect = _visuals[note]
		_visuals.erase(note)
		if judgment == HitJudge.Judgment.MISS:
			rect.color = MISS_COLOR
			_missed[note] = rect
			var tween: Tween = rect.create_tween()
			tween.tween_property(rect, "modulate:a", 0.0, miss_fade_time)
			tween.tween_callback(_remove_missed.bind(note))
		else:
			rect.queue_free()

	_show_popup(judgment)


# Runs for every routed input. Int lanes flash; anything else (gesture
# names) is ignored for now.
func _on_input_routed(input_id: Variant, _song_time: Variant) -> void:
	var lane: int = _lane_for(input_id)
	if lane >= 0:
		_flash_left[lane] = lane_flash_time

# ---- helpers ----

# Shows the judgment's name in its colour, replacing any current popup.
func _show_popup(judgment: int) -> void:
	_popup.text = HitJudge.Judgment.keys()[judgment]
	_popup.add_theme_color_override("font_color", JUDGMENT_COLORS[judgment])
	_popup.visible = true
	_popup_left = popup_time

func _update_footer_labels() -> void:
	if _key_labels.is_empty():
		return
	var labels: Array[String] = GESTURE_FOOTER_LABELS if _is_gesture_mode else KEY_LETTERS
	for i in LANE_COUNT:
		_key_labels[i].text = labels[i]


# Positions the key letters under their lanes and the popup above the hit line.
func _layout_labels() -> void:
	var left: float = _lane_left()
	for i in LANE_COUNT:
		var label: Label = _key_labels[i]
		label.position = Vector2(left + i * lane_width, hit_line_y + 12.0)
		label.size = Vector2(lane_width, 40.0)
	_popup.position = Vector2(left, hit_line_y - 110.0)
	_popup.size = Vector2(LANE_COUNT * lane_width, 60.0)


# The x of the left edge of lane 0, so the lanes are centred in the window.
func _lane_left() -> float:
	return (get_viewport_rect().size.x - LANE_COUNT * lane_width) / 2.0


func _lane_for(input_id: Variant) -> int:
	if typeof(input_id) == TYPE_INT and input_id >= 0 and input_id < LANE_COUNT:
		return input_id
	if _is_text(input_id):
		return GESTURE_LANES.get(String(input_id).to_lower(), -1)
	return -1


# True if input_id is an int lane this highway draws (0 to LANE_COUNT - 1).
func _is_text(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME
