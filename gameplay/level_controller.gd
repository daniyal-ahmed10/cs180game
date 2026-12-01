class_name LevelController
extends Node
## Decides when a level is over and whether the player won or lost.
##
## WHERE ITS DATA COMES FROM:
##   - ScoreManager.health_depleted: health reached 0, so the level is lost.
##   - HitJudge.note_judged: one per note (hit or miss). Counting these tells
##     the controller when every note in the chart has been dealt with.
##   - Conductor.finished: the song audio reached its end (Conductor is an
##     AudioStreamPlayer, so this is the built-in signal).
##
## WHAT IT CONTROLS:
##   When the level ends it stops InputRouter (keys do nothing) and the
##   Conductor (music stops; since every note's position comes from the
##   Conductor's clock, the notes freeze where they are).
##
## WHO LISTENS TO IT:
##   level_finished(won) goes to whatever shows the end of the level: for now
##   EndScreen, later the full results screen (issue #32).
##
## HOW THE GAME USES IT:
##   level_controller.setup(conductor, input_router, hit_judge, score_manager, notes.size())
##   level_controller.level_finished.connect(_on_level_finished)
##   conductor.start_song()
##
## THE RULES:
##   LOSE: health reaches 0 at any time. The level ends straight away.
##   WIN:  every note has been judged and health is still above 0. The level
##         ends end_delay seconds later, so the last judgment can be seen.
##   WIN:  the song audio ends first, with health above 0.
##   A loss always beats a win, and the level only ever ends once.

## Emitted once, when the level ends. won is true for a win, false for a loss.
signal level_finished(won: bool)

## Seconds to wait after the last note is judged before ending the level as a
## win. NoteHighway's judgment popup stays up for 0.4 s, so 2 s lets the player
## see their last PERFECT (or MISS) and hear the music carry on a moment rather
## than having the end screen cut in the instant the last key is pressed.
@export var end_delay: float = 2.0

var _conductor: Conductor = null
var _router: InputRouter = null
var _hit_judge: HitJudge = null
var _score_manager: ScoreManager = null
var _total_notes: int = 0

var _judged_count: int = 0         # note_judged results seen so far
var _delay_left: float = -1.0      # seconds until the win; below 0 means no win is pending
var _finished: bool = false        # true once the level has ended (win or loss)
var _won: bool = false             # only meaningful once _finished is true


# Counts down the end delay while a win is pending, and ends the level as a
# win when it runs out.
func _process(delta: float) -> void:
	if _finished or _delay_left < 0.0:
		return

	# Only count down while the song is actually running. If something else
	# stopped it (the Escape key in the tests, or a pause menu later), the
	# player didn't finish the song, so the win shouldn't suddenly appear.
	if _conductor == null or not _conductor.is_running():
		return

	_delay_left -= delta
	if _delay_left <= 0.0:
		_delay_left = -1.0
		_try_win()


# ---- setup ----

# Stores the pieces of the level this controller watches and drives, and
# connects to the signals it needs. total_notes is how many notes HitJudge was
# given, i.e. how many note_judged results to wait for before the level can
# be won. Calling setup() again (e.g. for a restart) disconnects the old
# pieces first and starts counting from zero.
func setup(conductor: Conductor, router: InputRouter, hit_judge: HitJudge,
		score_manager: ScoreManager, total_notes: int) -> void:
	_disconnect_all()

	_conductor = conductor
	_router = router
	_hit_judge = hit_judge
	_score_manager = score_manager
	_total_notes = total_notes

	_judged_count = 0
	_delay_left = -1.0
	_finished = false
	_won = false

	if _hit_judge != null:
		_hit_judge.note_judged.connect(_on_note_judged)
	if _score_manager != null:
		_score_manager.health_depleted.connect(_on_health_depleted)
	if _conductor != null:
		_conductor.finished.connect(_on_song_finished)

	if _total_notes <= 0:
		# With no notes, the count can never reach the total, so the only way
		# to win is the song ending (see _on_song_finished()).
		push_warning("LevelController: total_notes is %d; the level can only be won when the song ends" % _total_notes)


# ---- getters ----

# True once the level has ended, by a win or a loss.
func is_finished() -> bool:
	return _finished


# True if the level ended as a win. Always false while the level is still going.
func did_win() -> bool:
	return _finished and _won


# ---- signal handling ----

# Runs for every note HitJudge judges, hit or miss.
#
# Why count judged notes: HitJudge judges every note exactly once, either as a
# hit when the player presses on it or as a MISS once its window has passed.
# So when the count reaches total_notes, there is nothing left for the player
# to do. That's a more reliable "level is done" signal than the song ending,
# because songs often have a long outro after the last note.
#
# This doesn't decide the win yet. It starts the end_delay countdown, and
# _try_win() checks health again when the countdown runs out.
func _on_note_judged(_result: Dictionary) -> void:
	if _finished:
		return  # the level is already over; late results don't matter

	_judged_count += 1
	if _judged_count >= _total_notes and _delay_left < 0.0:
		_delay_left = end_delay


# Runs when ScoreManager reports that health has reached 0.
# A loss ends the level immediately, with no delay: the player has failed and
# should see it at once, and the notes should stop. This also cancels a pending
# win (see _end_level()), which is how losing takes priority.
func _on_health_depleted() -> void:
	_end_level(false)


# Runs when the song audio plays to its end (not when it is stopped early;
# AudioStreamPlayer only sends finished for a natural end). If the player is
# still alive, they made it through the song, so it's a win straight away.
# There's no reason to wait: the music has already stopped.
func _on_song_finished() -> void:
	_try_win()


# ---- ending the level ----

# Ends the level as a win, unless health is 0.
#
# Why check health again here: ScoreManager and this controller both listen to
# HitJudge.note_judged, and the order they hear it in depends on which
# connected first. If the very last note is a MISS that takes health to 0,
# this controller might count it (and start the win countdown) before
# ScoreManager has lowered health and sent health_depleted. Checking health at
# the moment of winning, instead of when the last note was judged, means a
# loss always wins out, whatever order the signals arrive in.
func _try_win() -> void:
	if _score_manager != null and _score_manager.get_health() <= 0:
		_end_level(false)
	else:
		_end_level(true)


# Ends the level, once. Every way of ending (win countdown, song end, health
# reaching 0) comes through here, and the _finished flag makes sure only the
# first one counts. Because a loss ends the level immediately while a win waits
# for end_delay, a loss during the delay gets here first and the pending win
# is dropped.
#
# Step by step:
#   1. Mark the level finished and cancel any pending win countdown.
#   2. Stop the InputRouter: it disconnects from the keyboard, so presses no
#      longer reach HitJudge and can't change the score after the end.
#   3. Stop the Conductor: the music stops and its clock freezes. HitJudge
#      only checks for misses while the Conductor is running, and NoteHighway
#      positions notes from its clock, so notes stop falling and no more
#      misses are counted.
#   4. Tell listeners (the end screen) whether the player won.
func _end_level(won: bool) -> void:
	if _finished:
		return
	_finished = true
	_won = won
	_delay_left = -1.0

	if _router != null:
		_router.stop()
	if _conductor != null:
		_conductor.stop_song()

	level_finished.emit(won)


# Disconnects from the previous setup()'s pieces, so a second setup() doesn't
# leave the old HitJudge or ScoreManager able to end the new level.
func _disconnect_all() -> void:
	if _hit_judge != null and _hit_judge.note_judged.is_connected(_on_note_judged):
		_hit_judge.note_judged.disconnect(_on_note_judged)
	if _score_manager != null and _score_manager.health_depleted.is_connected(_on_health_depleted):
		_score_manager.health_depleted.disconnect(_on_health_depleted)
	if _conductor != null and _conductor.finished.is_connected(_on_song_finished):
		_conductor.finished.disconnect(_on_song_finished)
