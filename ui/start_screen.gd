extends Control
## The start screen: the game's title, the level select and a Quit button.
## This is the project's main scene, so it is the first thing F5 shows.
##
## WHERE ITS DATA COMES FROM:
##   LevelCatalog.load_grouped() reads song/levels.json and hands back the
##   levels grouped by difficulty. Nothing about specific levels is written
##   in this file, so teammates add levels by editing levels.json only.
##
## WHERE IT SENDS THE PLAYER:
##   Clicking a level calls GameState.start_level(level), which remembers the
##   level and switches to gameplay/gameplay.tscn. The gameplay scene then
##   reads the level back from GameState.
##
## LAYOUT (built in code; start_screen.tscn is just a full-window Control with
## this script attached):
##              Ritmo
##   EASY          MEDIUM        HARD
##   hand tracking keyboard      keyboard
##   [level]       [Pinky Up]    No levels yet
##   coming soon
##               [Quit]
## plus an [ACCOUNT] button pinned to the top-left corner of the window.

## Heading and input description for each difficulty's section. The keys
## must match LevelCatalog.DIFFICULTIES.
const SECTION_TITLES: Dictionary = {
	"easy": "EASY",
	"medium": "MEDIUM",
	"hard": "HARD",
}
const SECTION_SUBTITLES: Dictionary = {
	"easy": "hand tracking",
	"medium": "keyboard",
	"hard": "keyboard",
}

## Shown under a level that can't be played yet (see LevelCatalog.is_input_ready()).
const COMING_SOON_TEXT: String = "Hand tracking coming soon"

const BACKGROUND_COLOR: Color = Color(0.08, 0.08, 0.11)
const SUBTITLE_COLOR: Color = Color(0.65, 0.65, 0.7)
const NOTE_COLOR: Color = Color(0.55, 0.55, 0.6)

## Width of each difficulty column, in pixels. Wide enough for a song name
## and the "coming soon" note without the three columns touching.
const SECTION_WIDTH: float = 260.0

## Gap between the ACCOUNT button and the top-left corner of the window, in pixels.
const ACCOUNT_MARGIN: float = 16.0

var _first_playable_button: Button = null   # gets keyboard focus, so Enter starts it


# Builds the whole screen: background, title, one section per difficulty
# (filled from levels.json) and the Quit button.
func _ready() -> void:
	# Fill the window, whatever size it is.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background: ColorRect = ColorRect.new()
	background.color = BACKGROUND_COLOR
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# CenterContainer keeps everything in the middle of the window; the
	# VBoxContainer inside stacks title, sections and Quit top to bottom.
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 40)
	center.add_child(column)

	var title: Label = _make_label("Ritmo", 80)
	column.add_child(title)

	column.add_child(_build_sections())

	var quit_button: Button = Button.new()
	quit_button.text = "Quit"
	quit_button.custom_minimum_size = Vector2(160.0, 44.0)
	quit_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quit_button.pressed.connect(_on_quit_pressed)
	column.add_child(quit_button)

	# ACCOUNT: pinned to the top-left corner. It's added after the centred
	# layout so it draws on top of it and still receives clicks.
	var account_button: Button = Button.new()
	account_button.text = "ACCOUNT"
	account_button.custom_minimum_size = Vector2(140.0, 40.0)
	account_button.position = Vector2(ACCOUNT_MARGIN, ACCOUNT_MARGIN)
	account_button.pressed.connect(_on_account_pressed)
	add_child(account_button)

	# Give the first playable level keyboard focus, so arrow keys and Enter
	# work without a mouse. Falls back to Quit if nothing is playable.
	if _first_playable_button != null:
		_first_playable_button.grab_focus()
	else:
		quit_button.grab_focus()


# ---- building the level buttons ----

# Turns levels.json into the row of difficulty sections.
#
# How levels.json becomes buttons, step by step:
#   1. LevelCatalog.load_grouped() reads the file, checks every entry (bad ones
#      are reported in the Output panel and skipped) and returns
#      { "easy": [...], "medium": [...], "hard": [...] }, always in that order.
#   2. For each difficulty, in that order, a section column is made with its
#      heading ("MEDIUM") and input type ("keyboard").
#   3. Each level in that difficulty becomes one button in the column (see
#      _make_level_button()). A difficulty with no levels says so instead.
func _build_sections() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 48)

	var grouped: Dictionary = LevelCatalog.load_grouped()
	for difficulty: String in grouped:
		var section: VBoxContainer = VBoxContainer.new()
		section.custom_minimum_size = Vector2(SECTION_WIDTH, 0.0)
		section.add_theme_constant_override("separation", 12)
		row.add_child(section)

		section.add_child(_make_label(SECTION_TITLES.get(difficulty, difficulty.to_upper()), 36))
		var subtitle: Label = _make_label(SECTION_SUBTITLES.get(difficulty, ""), 18)
		subtitle.add_theme_color_override("font_color", SUBTITLE_COLOR)
		section.add_child(subtitle)

		var levels: Array = grouped[difficulty]
		if levels.is_empty():
			var empty_note: Label = _make_label("No levels yet", 18)
			empty_note.add_theme_color_override("font_color", NOTE_COLOR)
			section.add_child(empty_note)
		for level: Dictionary in levels:
			section.add_child(_make_level_button(level))

	return row


# Makes one level's button, and returns it (with its note, if any) ready to go
# in a section.
#
# Whether it can be clicked depends on LevelCatalog.is_input_ready(): keyboard
# levels can; hand-tracking levels are shown greyed out with "Hand tracking
# coming soon" under them until LevelCatalog.GESTURE_INPUT_READY is turned on.
# Showing them (rather than hiding them) lets players see that the mode is
# coming, and lets the team check their levels.json entries are being read.
#
# Clicking a playable button runs _on_level_pressed(level). bind(level) is how
# each button remembers which level it belongs to: every button calls the same
# function, but with its own level attached.
func _make_level_button(level: Dictionary) -> Control:
	var holder: VBoxContainer = VBoxContainer.new()
	holder.add_theme_constant_override("separation", 2)

	var button: Button = Button.new()
	button.text = level["name"]
	button.custom_minimum_size = Vector2(SECTION_WIDTH, 48.0)
	holder.add_child(button)

	if LevelCatalog.is_input_ready(level["input"]):
		button.pressed.connect(_on_level_pressed.bind(level))
		if _first_playable_button == null:
			_first_playable_button = button
	else:
		button.disabled = true
		button.tooltip_text = COMING_SOON_TEXT
		var note: Label = _make_label(COMING_SOON_TEXT, 14)
		note.add_theme_color_override("font_color", NOTE_COLOR)
		holder.add_child(note)

	return holder


# ---- button handlers ----

# Runs when a level button is clicked. Hands the level to GameState, which
# remembers it and switches to the gameplay scene. This screen is freed
# during the switch, which is why the level has to live in GameState.
func _on_level_pressed(level: Dictionary) -> void:
	GameState.start_level(level)


# Runs when ACCOUNT is clicked. Opens the log in / sign up screen.
func _on_account_pressed() -> void:
	GameState.show_account_screen()


# Runs when Quit is clicked. Closes the game.
func _on_quit_pressed() -> void:
	get_tree().quit()


# ---- helpers ----

# Makes a centred Label with the given text and font size.
func _make_label(text: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
