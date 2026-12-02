extends Node
## The real level scene: plays whichever level the player picked on the start
## screen, from countdown to the win/lose screen.
##
## WHERE ITS DATA COMES FROM:
##   GameState.selected_level, set by the start screen just before it switched
##   to this scene:
##     { "name": "Pinky Up", "difficulty": "medium", "input": "keyboard",
##       "chart": "res://song/savedCharts/KatseyePinkyUp/PinkyUp_test.json" }
##   If the scene is run on its own (F6) with nothing selected, it plays the
##   first playable level in song/levels.json instead, so it can be tested
##   without going through the menu.
##
## WHAT IT BUILDS (the same pieces as tests/test_win_lose.gd):
##   Conductor, KeyboardInput + MotionInput, InputRouter, HitJudge,
##   NoteHighway, ScoreManager, HUD, LevelController, EndScreen, plus an
##   on-screen 3-2-1 countdown. See the README's "How the pieces connect".
##
## WHERE IT SENDS THE PLAYER:
##   - Escape (at any time), or "Back to menu" on the end screen, calls
##     GameState.return_to_menu(), which switches back to the start screen.
##   - "Restart" on the end screen (or Enter / R there) calls
##     GameState.start_level() with this same level, which loads a brand-new
##     copy of this scene (see _on_restart_pressed()).
##   Switching scenes frees this whole scene, which stops the song and closes
##   MotionInput's network port.

## Seconds of countdown before the song starts. Gives the player time to get
## their hands on the keys (or in front of the camera) after the menu.
const COUNTDOWN_SECONDS: float = 3.0

var _level: Dictionary = {}
var _conductor: Conductor
var _keyboard_input: KeyboardInput
var _motion_input: MotionInput
var _router: InputRouter
var _hit_judge: HitJudge
var _highway: NoteHighway
var _score_manager: ScoreManager
var _hud: HUD
var _level_controller: LevelController
var _end_screen: EndScreen
var _countdown_label: Label
var _countdown_left: float = -1.0   # seconds until the song starts; below 0 means not counting
var _leaving: bool = false          # true once a scene change has been asked for


# Builds the level from the selected level's entry and starts the countdown.
#
# How the level entry sets up the level, step by step:
#   1. "chart": Chart.load_from_file() reads the notes, bpm and audio file.
#   2. "input" ("keyboard" or "gesture") is used twice:
#      - chart.build_notes(input) makes notes whose input_id matches what that
#        input sends: lane numbers 0-3 for the keyboard, sign names such as
#        "peace" for hand tracking.
#      - InputRouter.choose_source_for_level(input) turns on the matching
#        input source and turns the other one off.
#   3. "difficulty" ("easy", "medium" or "hard") goes to
#      HitJudge.set_difficulty(), which picks how wide the PERFECT / GREAT /
#      GOOD timing windows are. Easier levels are more forgiving.
#   4. Everything else (highway, score, HUD, win/lose) is the same for every
#      level.
# If something can't be loaded, the error is reported and the player is sent
# back to the menu rather than left on a broken screen.
func _ready() -> void:
	_level = _pick_level()
	if _level.is_empty():
		_fail("No playable level found in %s." % LevelCatalog.LEVELS_PATH)
		return
	var input_type: String = _level["input"]

	# 1. Chart: notes, bpm and the song.
	var chart: Chart = Chart.load_from_file(_level["chart"])
	if chart == null:
		_fail("Chart %s failed to load; see the error above." % _level["chart"])
		return

	# 2a. Notes in the form the chosen input sends.
	var notes: Array[Note] = chart.build_notes(input_type)
	if notes.is_empty():
		_fail("Chart %s has no %s notes to play." % [_level["chart"], input_type])
		return

	_conductor = Conductor.new()
	add_child(_conductor)
	_conductor.bpm = chart.bpm
	_conductor.stream = chart.load_audio()
	if _conductor.stream == null:
		push_warning("Gameplay: audio failed to load; playing on the silent clock.")

	# 2b. Input. Both sources are registered under the names levels.json uses,
	# and the router turns on only the one this level asks for. MotionInput
	# only opens its network port when it is started, so registering it for a
	# keyboard level costs nothing.
	_keyboard_input = KeyboardInput.new()
	add_child(_keyboard_input)
	_keyboard_input.set_conductor(_conductor)

	_motion_input = MotionInput.new()
	add_child(_motion_input)
	_motion_input.set_conductor(_conductor)

	_router = InputRouter.new({"keyboard": _keyboard_input, "gesture": _motion_input})
	add_child(_router)
	_router.set_conductor(_conductor)
	if _router.choose_source_for_level(input_type) == null:
		_fail("No input source for \"%s\"." % input_type)
		return

	# 3. Judging, with the level's timing windows.
	_hit_judge = HitJudge.new()
	add_child(_hit_judge)
	_hit_judge.set_difficulty(_level["difficulty"])
	_hit_judge.set_notes(notes)
	_hit_judge.set_conductor(_conductor)
	_hit_judge.set_router(_router)

	# 4. The rest is the same for every level.
	_highway = NoteHighway.new()
	add_child(_highway)
	_highway.set_conductor(_conductor)
	_highway.set_notes(notes)
	_highway.set_hit_judge(_hit_judge)
	_highway.set_router(_router)

	_score_manager = ScoreManager.new()
	add_child(_score_manager)
	_score_manager.set_hit_judge(_hit_judge)

	_hud = HUD.new()
	add_child(_hud)
	_hud.set_score_manager(_score_manager)

	_level_controller = LevelController.new()
	add_child(_level_controller)
	_level_controller.setup(_conductor, _router, _hit_judge, _score_manager, notes.size())
	_level_controller.level_finished.connect(_on_level_finished)

	_end_screen = EndScreen.new()
	add_child(_end_screen)
	_end_screen.restart_pressed.connect(_on_restart_pressed)
	_end_screen.menu_pressed.connect(_on_menu_pressed)

	_build_countdown()
	_countdown_left = COUNTDOWN_SECONDS


# Runs the countdown and starts the song when it reaches 0.
# It counts with delta rather than await-ing a timer, so if the player presses
# Escape mid-countdown and this scene is freed, there's no paused function
# left waiting to resume on a node that no longer exists.
func _process(delta: float) -> void:
	if _countdown_left < 0.0:
		return

	_countdown_left -= delta
	if _countdown_left > 0.0:
		# Show 3, 2, 1: ceil turns 2.4 seconds left into "3", 0.2 into "1".
		_countdown_label.text = str(ceili(_countdown_left))
		return

	_countdown_left = -1.0
	_countdown_label.visible = false
	_conductor.start_song()


# Escape goes back to the start screen at any time: during the countdown,
# mid-song, or on the end screen.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_on_menu_pressed()


# ---- choosing the level ----

# Returns the level to play: the one picked on the start screen, or (when this
# scene was run directly with F6) the first playable level in levels.json.
func _pick_level() -> Dictionary:
	if GameState.has_selected_level():
		return GameState.selected_level

	for level: Dictionary in LevelCatalog.load_levels():
		if LevelCatalog.is_input_ready(level["input"]):
			push_warning("Gameplay: no level selected (scene run directly?); playing \"%s\"" % level["name"])
			return level
	return {}


# Reports why the level can't be played and goes back to the start screen.
func _fail(message: String) -> void:
	push_error("Gameplay: " + message)
	_on_menu_pressed()


# ---- end of level ----

# Runs once when LevelController ends the level. The controller has already
# stopped the song and input; this just shows the result.
func _on_level_finished(won: bool) -> void:
	_end_screen.show_result(won, _score_manager)


# Runs when the player chooses Restart on the end screen (click, Enter or R).
#
# How Restart gets the same level back, step by step:
#   1. _level is the entry this scene was built from in _ready(): the one the
#      start screen stored in GameState, or the F6 fallback level.
#   2. GameState.start_level(_level) stores it as the selected level again
#      and asks Godot to change to gameplay.tscn, the scene already showing.
#   3. At the end of the frame Godot frees this whole scene, including the
#      Conductor, input sources, HitJudge, ScoreManager, HUD and EndScreen.
#   4. It then loads a fresh gameplay.tscn, whose _ready() reads the same
#      level from GameState and builds everything again from scratch.
#
# Why everything starts fresh: nothing from the old attempt is reused, so
# nothing has to be reset by hand.
#   - The chart file is read again and its notes rebuilt. This matters because
#     HitJudge marks each Note as judged; reusing the old notes would leave
#     every one of them already hit or missed.
#   - The new ScoreManager starts at 0 score, 0 combo, 100% accuracy and full
#     health, with all judgment counts at 0.
#   - The new Conductor starts the song from the beginning, the new
#     LevelController has counted no notes, and the countdown starts at 3.
# Adding new per-attempt state later can't break restart either, because it
# will be built fresh along with everything else.
func _on_restart_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	GameState.start_level(_level)


# Runs when the player chooses Back to menu on the end screen, presses Escape,
# or the level can't be loaded. Switches to the start screen.
func _on_menu_pressed() -> void:
	if _leaving:
		return
	_leaving = true
	GameState.return_to_menu()


# ---- countdown ----

# Makes the big countdown number in the middle of the window, on its own
# CanvasLayer between the HUD (layer 1) and the end screen (layer 10).
func _build_countdown() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 5
	add_child(layer)

	_countdown_label = Label.new()
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 120)
	_countdown_label.text = str(ceili(COUNTDOWN_SECONDS))
	layer.add_child(_countdown_label)
	_countdown_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
