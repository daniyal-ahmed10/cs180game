extends Node
## Remembers things that must survive a scene change: for now, which level the
## player picked on the start screen.
##
## WHY IT EXISTS:
##   Changing scenes (get_tree().change_scene_to_file()) frees the old scene
##   and everything in it. The start screen can't hand the chosen level to the
##   gameplay scene directly, because the start screen is gone by the time the
##   gameplay scene loads. An autoload is created once when the game starts
##   and is never freed, so it's the hand-off point between the two.
##
## HOW IT IS REGISTERED:
##   project.godot has an [autoload] entry, GameState="*res://gameplay/game_state.gd".
##   Godot creates this node at start-up and makes it reachable everywhere by
##   the name GameState, e.g. GameState.selected_level. (That's also why this
##   script has no class_name: a class_name GameState would clash with the
##   autoload's name.)
##
## HOW THE LEVEL TRAVELS:
##   1. StartScreen: the player clicks a level button, which calls
##      GameState.start_level(level). level is that level's entry from
##      song/levels.json, as checked by LevelCatalog.
##   2. start_level() stores it in selected_level and changes to the gameplay
##      scene. The start screen is freed; GameState stays.
##   3. Gameplay: its _ready() reads GameState.selected_level and builds the
##      level from it (chart, input type, difficulty).
##   4. Escape or "Back to menu" calls GameState.return_to_menu().

## The start screen: the level select menu. Also the project's main scene.
const START_SCREEN_SCENE: String = "res://ui/start_screen.tscn"

## The scene that plays one level.
const GAMEPLAY_SCENE: String = "res://gameplay/gameplay.tscn"

## The account screen: log in or sign up.
const ACCOUNT_SCREEN_SCENE: String = "res://ui/account_screen.tscn"

## The level the player picked, exactly as LevelCatalog returned it:
##   { "name": String, "difficulty": String, "input": String, "chart": String }
## Empty until a level has been picked.
var selected_level: Dictionary = {}


# Remembers level as the selected one and switches to the gameplay scene,
# which reads it back from selected_level. A copy is stored so later changes
# to the caller's Dictionary can't change the level mid-game.
func start_level(level: Dictionary) -> void:
	selected_level = level.duplicate()
	_change_scene(GAMEPLAY_SCENE)


# Goes back to the start screen. selected_level is kept, so a future
# "play again" or "last played" feature can still see it.
func return_to_menu() -> void:
	_change_scene(START_SCREEN_SCENE)


# Goes to the account screen. The account screen sends the
# player back with return_to_menu().
func show_account_screen() -> void:
	_change_scene(ACCOUNT_SCREEN_SCENE)


# True once a level has been picked.
func has_selected_level() -> bool:
	return not selected_level.is_empty()


# Changes to the scene at path. Godot does the swap at the end of the current
# frame, so it is safe to call from a button press or from _ready().
func _change_scene(path: String) -> void:
	var err: Error = get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("GameState: can't change to scene %s (%s)" % [path, error_string(err)])
