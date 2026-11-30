class_name HUD
extends CanvasLayer
## The in-game heads-up display: score, accuracy, combo and the health bar.
##
## WHERE ITS DATA COMES FROM:
##   ScoreManager (see set_score_manager()). The HUD listens to its
##   score_changed, combo_changed, accuracy_changed and health_changed signals
##   and redraws the matching piece of the screen each time one fires.
##
## WHO LISTENS TO IT:
##   Nobody. The HUD is display only: it never changes the score, health or
##   anything else, so it can be removed or swapped out without affecting how
##   the game plays.
##
## HOW THE GAME USES IT:
##   var hud: HUD = HUD.new()
##   add_child(hud)
##   hud.set_score_manager(score_manager)
##
## LAYOUT (the nodes are built in code, so there is no .tscn to set up):
##   - Health bar: a ProgressBar across the top of the window. Green normally,
##     red below LOW_HEALTH.
##   - Score: top left, under the health bar.
##   - Accuracy: top right, under the health bar, as a percentage, e.g. "97.4%".
##   - Combo: large text in the middle of the window, above NoteHighway's
##     judgment popup. Hidden when the combo is 0 or 1.
## Being a CanvasLayer, it always draws on top of the highway. Its Controls
## are anchored to the window edges, so they stay in place if it's resized.

## Below this much health the bar turns red as a warning. At that point about
## three more misses (10 each, see ScoreManager.HEALTH_CHANGES) empty the bar.
const LOW_HEALTH: int = 30

## The combo is only shown from this value up. A "combo" of 1 is just one hit,
## so showing it would only add flicker after every miss.
const MIN_COMBO_SHOWN: int = 2

const HEALTH_COLOR: Color = Color(0.3, 0.85, 0.4)
const LOW_HEALTH_COLOR: Color = Color(0.9, 0.2, 0.2)
const HEALTH_BACKGROUND_COLOR: Color = Color(0.15, 0.15, 0.2)

## Gap between the HUD and the window edges, in pixels.
const MARGIN: float = 16.0

var _score_manager: ScoreManager = null
var _health_bar: ProgressBar = null
var _score_label: Label = null
var _accuracy_label: Label = null
var _combo_label: Label = null
var _health_fill: StyleBoxFlat = null       # the bar's fill; its colour turns red when low


# Builds every HUD node. If a ScoreManager was set before this node entered
# the tree, its values are shown now that the nodes exist.
func _ready() -> void:
	_build_health_bar()

	# Score: anchored to the top-left corner, just below the health bar.
	_score_label = _make_label(28, HORIZONTAL_ALIGNMENT_LEFT)
	_place(_score_label, 0.0, 0.0, MARGIN, 36.0, MARGIN + 300.0, 76.0)

	# Accuracy: anchored to the top-right corner. Both anchors sit on the right
	# edge, so negative offsets measure leftwards from it, and the text is
	# right-aligned so it hugs the edge however wide the number is.
	_accuracy_label = _make_label(28, HORIZONTAL_ALIGNMENT_RIGHT)
	_place(_accuracy_label, 1.0, 1.0, -MARGIN - 300.0, 36.0, -MARGIN, 76.0)

	# Combo: anchored to the horizontal centre, 200-280 px from the top. That
	# keeps it over the middle of the highway (which is centred too) and clear
	# of NoteHighway's judgment popup just above the hit line.
	_combo_label = _make_label(64, HORIZONTAL_ALIGNMENT_CENTER)
	_place(_combo_label, 0.5, 0.5, -200.0, 200.0, 200.0, 280.0)

	_show_all()


# ---- setup ----

# Starts showing manager's values. Connects to its four *_changed signals so
# each part of the HUD updates the moment that value changes, then shows the
# current values straight away; otherwise the HUD would stay blank until the
# first note is judged. Any previous ScoreManager is disconnected first, so an
# old one can't keep writing over the new one's numbers.
func set_score_manager(manager: ScoreManager) -> void:
	if _score_manager != null:
		_disconnect_signal(_score_manager.score_changed, _on_score_changed)
		_disconnect_signal(_score_manager.combo_changed, _on_combo_changed)
		_disconnect_signal(_score_manager.accuracy_changed, _on_accuracy_changed)
		_disconnect_signal(_score_manager.health_changed, _on_health_changed)

	_score_manager = manager
	if _score_manager != null:
		_score_manager.score_changed.connect(_on_score_changed)
		_score_manager.combo_changed.connect(_on_combo_changed)
		_score_manager.accuracy_changed.connect(_on_accuracy_changed)
		_score_manager.health_changed.connect(_on_health_changed)

	_show_all()


# ---- signal handling ----
# Each handler below runs when ScoreManager emits the matching signal and only
# updates its own piece of the screen. They are also called by _show_all() to
# fill the HUD in with the current values.

# Shows the new score.
func _on_score_changed(score: int) -> void:
	_score_label.text = "Score: %d" % score


# Shows the new combo, or hides it when it's too small to be worth showing
# (0 right after a miss, or 1 for a single hit; see MIN_COMBO_SHOWN).
func _on_combo_changed(combo: int) -> void:
	_combo_label.visible = combo >= MIN_COMBO_SHOWN
	_combo_label.text = "%d COMBO" % combo


# Shows the new accuracy with one decimal place, e.g. "97.4%".
# "%%" is how a literal percent sign is written in a format string.
func _on_accuracy_changed(accuracy: float) -> void:
	_accuracy_label.text = "%.1f%%" % accuracy


# Moves the health bar, and turns its fill red while health is below LOW_HEALTH
# (green otherwise). Only the colour of the shared fill StyleBox changes, so no
# new StyleBox is made each time health moves.
func _on_health_changed(health: int) -> void:
	_health_bar.value = health
	_health_fill.bg_color = LOW_HEALTH_COLOR if health < LOW_HEALTH else HEALTH_COLOR


# ---- helpers ----

# Fills every part of the HUD with the ScoreManager's current values, by
# calling the same handlers the signals use. Does nothing until both the nodes
# exist (_ready has run) and a ScoreManager has been set, because either can
# happen first.
func _show_all() -> void:
	if _score_manager == null or not is_node_ready():
		return
	_on_score_changed(_score_manager.get_score())
	_on_combo_changed(_score_manager.get_combo())
	_on_accuracy_changed(_score_manager.get_accuracy())
	_on_health_changed(_score_manager.get_health())


# Builds the health bar: a 0-100 ProgressBar stretched across the top of the
# window. Its background and fill are plain coloured StyleBoxes so it reads
# clearly without any art. The built-in percentage text is turned off; the
# bar's length says enough.
func _build_health_bar() -> void:
	_health_bar = ProgressBar.new()
	_health_bar.min_value = 0.0
	_health_bar.max_value = ScoreManager.MAX_HEALTH
	_health_bar.value = ScoreManager.MAX_HEALTH
	_health_bar.show_percentage = false
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var background: StyleBoxFlat = StyleBoxFlat.new()
	background.bg_color = HEALTH_BACKGROUND_COLOR
	_health_bar.add_theme_stylebox_override("background", background)

	_health_fill = StyleBoxFlat.new()
	_health_fill.bg_color = HEALTH_COLOR
	_health_bar.add_theme_stylebox_override("fill", _health_fill)

	add_child(_health_bar)
	# Left anchor on the left edge, right anchor on the right edge, so the bar
	# stretches with the window, MARGIN px in from each side.
	_place(_health_bar, 0.0, 1.0, MARGIN, 8.0, -MARGIN, 28.0)


# Makes a Label with a font size and alignment, adds it to the HUD and returns it.
func _make_label(font_size: int, alignment: HorizontalAlignment) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = alignment
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


# Positions a Control relative to the window. Anchors are fractions of the
# window width (0 = left edge, 0.5 = centre, 1 = right edge); offsets are
# pixels from those anchors. Both top anchors are left at 0 (the top edge),
# so top and bottom are simply pixels down from the top of the window.
func _place(control: Control, anchor_left: float, anchor_right: float,
		left: float, top: float, right: float, bottom: float) -> void:
	control.anchor_left = anchor_left
	control.anchor_right = anchor_right
	control.anchor_top = 0.0
	control.anchor_bottom = 0.0
	control.offset_left = left
	control.offset_right = right
	control.offset_top = top
	control.offset_bottom = bottom


# Disconnects callable from sig if it is connected.
func _disconnect_signal(sig: Signal, callable: Callable) -> void:
	if sig.is_connected(callable):
		sig.disconnect(callable)
