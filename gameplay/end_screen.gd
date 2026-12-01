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
##   Nobody yet. It is display only and never changes game data. The full
##   results screen with a restart button is issue #32; there is an empty
##   button row at the bottom of the panel (see get_button_row()) ready for it.
##
## HOW THE GAME USES IT:
##   var end_screen: EndScreen = EndScreen.new()
##   add_child(end_screen)                 # starts hidden
##   level_controller.level_finished.connect(
##       func(won: bool) -> void: end_screen.show_result(won, score_manager))
##
## LAYOUT (the nodes are built in code, so there is no .tscn to set up):
##   - A semi-transparent black rectangle over the whole window dims the game.
##   - A panel in the centre holds the title, a two-column table of stats
##     (name on the left, value on the right) and the empty button row.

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


# Builds every node, then hides the screen until show_result() is called.
#
# The node tree is:
#   EndScreen (CanvasLayer)
#     Dim (ColorRect, fills the window)
#     CenterContainer (fills the window and centres its child)
#       PanelContainer (dark rounded box)
#         MarginContainer (padding inside the box)
#           VBoxContainer (stacks its children top to bottom)
#             Title (Label)
#             Stats (GridContainer, 2 columns)
#             ButtonRow (HBoxContainer, empty for now)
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
	center.add_child(panel)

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

	# Empty for now. Issue #32 adds Restart / Menu buttons here; centring it
	# means buttons added later line up under the stats without extra layout.
	_button_row = HBoxContainer.new()
	_button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_button_row.add_theme_constant_override("separation", 16)
	column.add_child(_button_row)

	visible = false


# ---- showing the result ----

# Fills in the title and stats, then shows the screen.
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

	visible = true


# Hides the screen again, e.g. when a restart begins (issue #32).
func hide_result() -> void:
	visible = false


# The empty row under the stats where buttons can be added later (issue #32).
func get_button_row() -> HBoxContainer:
	return _button_row


# ---- helpers ----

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
