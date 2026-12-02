class_name EndScreen
extends CanvasLayer
## A simple end-of-level screen: "YOU WIN!" or "YOU LOSE" and the final stats.
##
## WHERE ITS DATA COMES FROM:
##   Whoever listens to LevelController.level_finished(won) calls
##   show_result(won, score_manager). The stats are read from ScoreManager's
##   getters at that moment, so they're the final numbers.
##
## WHO LISTENS TO IT:
##   The gameplay scene (gameplay/gameplay.gd) listens to restart_pressed and
##   menu_pressed and decides what they do. This screen never changes game
##   data or scenes itself; it only shows the result and reports which button
##   the player chose. That keeps it reusable: tests/test_win_lose.gd shows it
##   without connecting the buttons at all.
##
## HOW THE GAME USES IT:
##   var end_screen: EndScreen = EndScreen.new()
##   add_child(end_screen)                 # starts hidden
##   end_screen.restart_pressed.connect(_on_restart_pressed)
##   end_screen.menu_pressed.connect(_on_menu_pressed)
##   level_controller.level_finished.connect(
##       func(won: bool) -> void: end_screen.show_result(won, score_manager))
##
## KEYBOARD (only while the screen is showing):
##   - Restart has focus, so Enter (or Space) presses it.
##   - R presses Restart from anywhere on the screen.
##   - Arrow keys move focus between the buttons.
##   Escape is handled by the gameplay scene, because it means "back to the
##   menu" at any time, not just on this screen.
##
## LAYOUT (the nodes are built in code, so there is no .tscn to set up):
##   - A semi-transparent black rectangle over the whole window dims the game.
##   - A panel in the centre holds the title, a two-column table of stats
##     (name on the left, value on the right) and a row of buttons:
##     [Restart] [Back to menu].
##   - Under the panel, outside it, one button switches the panel between the
##     stats and this song's leaderboard ("Leaderboard" / "Back to Stats").
##
## LEADERBOARD:
##   A song's scores are stored under its song id: "<name> <input> <difficulty>",
##   e.g. "Pinky Up keyboard medium" (see _song_id()). The same id is used to
##   submit the score (when logged in) and to fetch the leaderboard.
##   The scores are fetched with ApiClient.get_leaderboard(song_id) each time
##   the player switches to the leaderboard, so the server address and the
##   request code live in ApiClient only. While the leaderboard shows, the
##   stats are hidden and its text takes their place in the panel.

## Emitted when the player presses Restart (by click, Enter or R).
signal restart_pressed()

## Emitted when the player presses Back to menu.
signal menu_pressed()

## Draw order. The HUD uses the default layer (1), so a higher layer puts this
## screen above the HUD as well as above the highway.
const SCREEN_LAYER: int = 10

## The dimming colour. Black at 60% opacity keeps the frozen notes and HUD
## faintly visible behind the panel, but clearly "in the background".
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)

const PANEL_COLOR: Color = Color(0.1, 0.1, 0.14)
const WIN_COLOR: Color = Color(0.3, 0.9, 0.4)
const LOSE_COLOR: Color = Color(0.9, 0.25, 0.25)

var _title: Label = null
var _stats: GridContainer = null
var _button_row: HBoxContainer = null
var _restart_button: Button = null

var _leaderboard_button: Button = null   # outside the panel; toggles stats <-> leaderboard
var _leaderboard_label: Label = null     # the leaderboard text, inside the panel
var _showing_leaderboard: bool = false
var _songname: String = ""               # the song id (see _song_id()) for this result
var _request_id: int = 0                 # bumped to make a late leaderboard answer be ignored


# Builds every node, then hides the screen until show_result() is called.
#
# The node tree is:
#   EndScreen (CanvasLayer)
#     Dim (ColorRect, fills the window)
#     CenterContainer (fills the window and centres its child)
#       VBoxContainer (stacks the box and the toggle button)
#         PanelContainer (dark rounded box)
#           MarginContainer (padding inside the box)
#             VBoxContainer (stacks its children top to bottom)
#               Title (Label)
#               Stats (GridContainer, 2 columns)
#               ButtonRow (HBoxContainer)
#                 Restart (Button)
#                 Back to menu (Button)
#               Leaderboard text (Label, hidden until toggled)
#         Leaderboard / Back to Stats (Button, outside the box)
# Containers size and position their children automatically, so the panel
# grows to fit its contents and stays centred whatever the window size.
func _ready() -> void:
	layer = SCREEN_LAYER

	# Dim: covers the whole window. It also stops mouse clicks from reaching
	# anything behind it, which will matter once there are buttons.
	var dim: ColorRect = ColorRect.new()
	dim.color = DIM_COLOR
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel: PanelContainer = PanelContainer.new()
	var panel_style: StyleBoxFlat = StyleBoxFlat.new()
	panel_style.bg_color = PANEL_COLOR
	panel_style.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", panel_style)

	# outer stacks the panel and, underneath it, the Leaderboard/Stats toggle,
	# so that button sits outside the box and the pair stays centred together.
	var outer: VBoxContainer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 16)
	center.add_child(outer)
	outer.add_child(panel)

	var margin: MarginContainer = MarginContainer.new()
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 40)
	panel.add_child(margin)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	margin.add_child(column)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 64)
	column.add_child(_title)

	_stats = GridContainer.new()
	_stats.columns = 2
	_stats.add_theme_constant_override("h_separation", 60)
	_stats.add_theme_constant_override("v_separation", 6)
	column.add_child(_stats)

	# The buttons, centred under the stats. Restart comes first: it's the most
	# common choice after a level, and it gets keyboard focus (see show_result()).
	_button_row = HBoxContainer.new()
	_button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_button_row.add_theme_constant_override("separation", 16)
	column.add_child(_button_row)

	_restart_button = _add_button("Restart (R)")
	_restart_button.pressed.connect(_on_restart_button_pressed)
	var menu_button: Button = _add_button("Back to menu")
	menu_button.pressed.connect(_on_menu_button_pressed)

	# Leaderboard text: sits in the panel below the buttons, but only shows
	# while the leaderboard view is on (the stats are hidden then).
	_leaderboard_label = Label.new()
	_leaderboard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_leaderboard_label.add_theme_font_size_override("font_size", 22)
	_leaderboard_label.visible = false
	column.add_child(_leaderboard_label)

	# The toggle: below the panel, not inside it.
	_leaderboard_button = Button.new()
	_leaderboard_button.text = "Leaderboard"
	_leaderboard_button.custom_minimum_size = Vector2(240.0, 48.0)
	_leaderboard_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_leaderboard_button.pressed.connect(_on_leaderboard_button_pressed)
	outer.add_child(_leaderboard_button)

	visible = false


# ---- showing the result ----

# Fills in the title and stats, shows the screen, and gives Restart keyboard
# focus so Enter restarts straight away.
# The title says whether the player won, in green or red. The stats come
# straight from score_manager's getters, so they match what the HUD showed at
# the moment the level ended. Calling it again replaces the old stats rather
# than adding a second copy.
func show_result(won: bool, score_manager: ScoreManager) -> void:
	if not is_node_ready():
		push_error("EndScreen: add it to the scene tree before calling show_result()")
		return

	_title.text = "YOU WIN!" if won else "YOU LOSE"
	_title.add_theme_color_override("font_color", WIN_COLOR if won else LOSE_COLOR)

	# Clear any rows from a previous show_result(). free() rather than
	# queue_free() so the old rows are gone before the new ones are added.
	for child: Node in _stats.get_children():
		child.free()

	if score_manager != null:
		_add_stat("Score", "%d" % score_manager.get_score())
		_add_stat("Accuracy", "%.1f%%" % score_manager.get_accuracy())  # "%%" prints a "%"
		_add_stat("Max combo", "%d" % score_manager.get_max_combo())
		# One row per judgment, in enum order: PERFECT, GREAT, GOOD, MISS.
		var counts: Dictionary = score_manager.get_judgment_counts()
		for judgment: int in HitJudge.Judgment.values():
			_add_stat(HitJudge.Judgment.keys()[judgment], "%d" % counts[judgment])

	# Always open on the stats, even if the leaderboard was showing last time.
	_songname = _song_id()
	_show_stats_view()

	# submit the score if logged in
	if ApiClient.loggedin() and score_manager != null:
		ApiClient.submit_score(_songname, score_manager.get_score())

	visible = true
	# Deferred so the focus is taken once the screen has actually become
	# visible; a Control that isn't visible yet can't take focus.
	_restart_button.call_deferred("grab_focus")


# Hides the screen again.
func hide_result() -> void:
	_show_stats_view()
	visible = false


# The row holding Restart and Back to menu, in case another button needs
# adding next to them.
func get_button_row() -> HBoxContainer:
	return _button_row


# ---- leaderboard ----

# Runs when the toggle button below the panel is pressed: switches between the
# stats and the leaderboard. Going to the leaderboard asks the server for the
# current scores, so it is never stale.
func _on_leaderboard_button_pressed() -> void:
	if _showing_leaderboard:
		_show_stats_view()
		return

	_showing_leaderboard = true
	_stats.visible = false
	_leaderboard_label.text = "Loading leaderboard..."
	_leaderboard_label.visible = true
	_leaderboard_button.text = "Back to Stats"
	_load_leaderboard()


# Shows the stats and hides the leaderboard. Also makes any leaderboard answer
# still on its way get ignored, so it can't write into the hidden label.
func _show_stats_view() -> void:
	_showing_leaderboard = false
	_request_id += 1
	if _stats != null:
		_stats.visible = true
	if _leaderboard_label != null:
		_leaderboard_label.visible = false
	if _leaderboard_button != null:
		_leaderboard_button.text = "Leaderboard"


# Fetches this song's leaderboard through ApiClient and shows it in the label.
#
# Step by step:
#   1. Note which request this is (_request_id) and which song it is for.
#   2. Wait for ApiClient.get_leaderboard(). It answers { "<song id>": [ { "<player>":
#      <score> }, ... ] }, best first, or { "no scores": 0 } when the song has none.
#   3. Show the answer, unless the player has since switched back to the stats,
#      pressed the button again, or left the screen: then it's stale, so drop it.
# If ApiClient can't reach the server it may never answer; the label then stays
# on "Loading leaderboard..." (ApiClient doesn't handle a downed server yet).
func _load_leaderboard() -> void:
	_request_id += 1
	var my_request: int = _request_id
	var song: String = _songname

	var result: Dictionary = await ApiClient.get_leaderboard(song)

	if not is_inside_tree() or not _showing_leaderboard or my_request != _request_id:
		return
	_leaderboard_label.text = _format_leaderboard(result, song)


# Turns ApiClient's answer into lines like "1. sam - 4200". Anything that isn't
# a list of scores for song (no scores yet, an empty answer) gives a short message.
func _format_leaderboard(result: Dictionary, song: String) -> String:
	if not (result.get(song) is Array):
		return "No scores yet."

	var lines: PackedStringArray = PackedStringArray()
	var rank: int = 1
	for row: Variant in result[song]:
		if not (row is Dictionary):
			continue
		for player: Variant in row:
			lines.append("%d. %s - %d" % [rank, str(player), int(row[player])])
			rank += 1
	return "\n".join(lines) if not lines.is_empty() else "No scores yet."


# The id the backend stores this level's scores under: "<name> <input>
# <difficulty>", e.g. "Pinky Up keyboard medium". The same song on a different
# input or difficulty is a different leaderboard.
func _song_id() -> String:
	var level: Dictionary = GameState.selected_level
	return "%s %s %s" % [level.get("name", ""), level.get("input", ""), level.get("difficulty", "")]


# ---- input ----

# R presses Restart, but only while this screen is showing; otherwise R would
# restart the level mid-song. The key press is marked as handled so nothing
# else reacts to it. Enter needs no code here: Godot presses whichever button
# has focus, and show_result() gives Restart the focus.
func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo and key_event.keycode == KEY_R:
		get_viewport().set_input_as_handled()
		_on_restart_button_pressed()


# Runs when Restart is clicked (or pressed with Enter or R). Just reports it;
# the gameplay scene decides how to restart.
func _on_restart_button_pressed() -> void:
	restart_pressed.emit()


# Runs when Back to menu is clicked. Just reports it; the gameplay scene
# decides how to leave.
func _on_menu_button_pressed() -> void:
	menu_pressed.emit()


# ---- helpers ----

# Makes a button with the given text, adds it to the button row and returns it.
func _add_button(text: String) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(200.0, 44.0)
	_button_row.add_child(button)
	return button


# Adds one row to the stats table: the name on the left, the value on the
# right. A 2-column GridContainer fills left to right, so adding two labels
# makes one row.
func _add_stat(stat_name: String, value: String) -> void:
	var name_label: Label = Label.new()
	name_label.text = stat_name
	name_label.add_theme_font_size_override("font_size", 26)
	_stats.add_child(name_label)

	var value_label: Label = Label.new()
	value_label.text = value
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.add_theme_font_size_override("font_size", 26)
	_stats.add_child(value_label)
