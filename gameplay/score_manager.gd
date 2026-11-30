class_name ScoreManager
extends Node
## Keeps the player's score, combo, accuracy, health and judgment counts for
## one play of a level.
##
## WHERE ITS DATA COMES FROM:
##   HitJudge decides how well each note was hit and emits note_judged(result)
##   once per note. ScoreManager listens to that signal (see set_hit_judge())
##   and is the only place those results are turned into numbers.
##
## WHO LISTENS TO IT:
##   - HUD listens to score_changed, combo_changed, accuracy_changed and
##     health_changed to keep the on-screen numbers up to date.
##   - The win/lose screen (issue #30) will listen to health_depleted.
##   - A results screen can read the final numbers with the getters below.
##
## HOW THE GAME USES IT:
##   score_manager.set_hit_judge(hit_judge)
##   hud.set_score_manager(score_manager)
##   score_manager.health_depleted.connect(_on_player_failed)
##   ...
##   score_manager.reset()                # when restarting the level
##
## ScoreManager only keeps count. It never stops the song or changes the
## notes, so the rest of the game decides what a full or empty health bar means.

## Emitted when the score changes, with the new total.
signal score_changed(score: int)

## Emitted when the combo changes (goes up on a hit, back to 0 on a miss).
signal combo_changed(combo: int)

## Emitted after every judgment with the new accuracy, 0.0 to 100.0.
signal accuracy_changed(accuracy: float)

## Emitted when health changes, with the new value, 0 to 100.
signal health_changed(health: int)

## Emitted once, the first time health reaches 0. It doesn't fire again until
## reset(), even if health climbs back up and drops to 0 a second time, so
## listeners like the lose screen are only triggered once per attempt.
signal health_depleted()

## Points added to the score for each judgment. There is no combo multiplier:
## a PERFECT is always worth 300, however long the combo is.
const POINTS: Dictionary = {
	HitJudge.Judgment.PERFECT: 300,
	HitJudge.Judgment.GREAT: 200,
	HitJudge.Judgment.GOOD: 100,
	HitJudge.Judgment.MISS: 0,
}

## How much each judgment counts towards accuracy, from 0.0 (worthless) to
## 1.0 (perfect). The three hit grades are spread evenly: GREAT is two thirds
## of a PERFECT and GOOD one third, so a GOOD still counts for something but
## is clearly worse than hitting on time.
const ACCURACY_WEIGHTS: Dictionary = {
	HitJudge.Judgment.PERFECT: 1.0,
	HitJudge.Judgment.GREAT: 2.0 / 3.0,
	HitJudge.Judgment.GOOD: 1.0 / 3.0,
	HitJudge.Judgment.MISS: 0.0,
}

## How much health each judgment adds (positive) or takes away (negative).
## A miss costs far more than a hit gives back, so a run of misses drains the
## bar quickly, while recovering needs a long stretch of good play.
## With these numbers, 10 misses in a row from full health empties the bar.
const HEALTH_CHANGES: Dictionary = {
	HitJudge.Judgment.PERFECT: 3,
	HitJudge.Judgment.GREAT: 2,
	HitJudge.Judgment.GOOD: 1,
	HitJudge.Judgment.MISS: -10,
}

## Health at the start of a level, which is also the most it can ever be.
const MAX_HEALTH: int = 100

var _hit_judge: HitJudge = null
var _score: int = 0
var _combo: int = 0
var _max_combo: int = 0
var _health: int = MAX_HEALTH
var _health_depleted_sent: bool = false   # true once health_depleted has fired this attempt
var _counts: Dictionary = {}              # HitJudge.Judgment -> how many notes got it


# Fills the judgment counts with zeros so they are ready before the first note.
func _init() -> void:
	_reset_counts()


# ---- setup ----

# Listens to judge.note_judged so every hit and miss is scored. Any previously
# set HitJudge is disconnected first; otherwise both judges would feed this
# ScoreManager and notes could be counted twice.
func set_hit_judge(judge: HitJudge) -> void:
	if _hit_judge != null and _hit_judge.note_judged.is_connected(_on_note_judged):
		_hit_judge.note_judged.disconnect(_on_note_judged)
	_hit_judge = judge
	if _hit_judge != null and not _hit_judge.note_judged.is_connected(_on_note_judged):
		_hit_judge.note_judged.connect(_on_note_judged)


# Puts everything back to how it is at the start of a level, for restarting.
# Every *_changed signal is emitted so anything showing these values (the HUD)
# updates straight away rather than showing the last attempt's numbers.
func reset() -> void:
	_score = 0
	_combo = 0
	_max_combo = 0
	_health = MAX_HEALTH
	_health_depleted_sent = false   # the new attempt may fail again
	_reset_counts()

	score_changed.emit(_score)
	combo_changed.emit(_combo)
	accuracy_changed.emit(get_accuracy())
	health_changed.emit(_health)


# ---- getters ----

# The total score so far.
func get_score() -> int:
	return _score


# How many notes in a row have been hit since the last miss.
func get_combo() -> int:
	return _combo


# The longest combo reached this attempt. It survives misses, unlike the combo.
func get_max_combo() -> int:
	return _max_combo


# Accuracy from 0.0 to 100.0: the average quality of every note judged so far.
#
# How it works, step by step:
#   1. Every judged note is worth a fraction of a perfect hit (see
#      ACCURACY_WEIGHTS): PERFECT 1.0, GREAT 0.667, GOOD 0.333, MISS 0.0.
#   2. Add those fractions up over all judged notes. Using the counts, that's
#      (PERFECTs x 1.0) + (GREATs x 0.667) + (GOODs x 0.333) + (MISSes x 0.0).
#   3. Divide by how many notes were judged to get the average, then x 100
#      to turn it into a percentage.
# Example: 2 PERFECT, 1 GOOD, 1 MISS -> (2 + 0.333 + 0) / 4 = 0.583 -> 58.3%.
#
# It is worked out from the counts each time rather than kept as a running
# value, so it can never drift from the counts through rounding.
# Before any note is judged there is nothing to average, so it reports 100%:
# the player hasn't done anything wrong yet.
func get_accuracy() -> float:
	var judged: int = get_judged_count()
	if judged == 0:
		return 100.0

	var total_weight: float = 0.0
	for judgment: int in _counts:
		total_weight += ACCURACY_WEIGHTS[judgment] * _counts[judgment]
	return total_weight / judged * 100.0


# Current health, 0 to 100.
func get_health() -> int:
	return _health


# How many notes got one judgment, e.g. get_judgment_count(HitJudge.Judgment.GREAT).
func get_judgment_count(judgment: HitJudge.Judgment) -> int:
	return _counts.get(judgment, 0)


# A copy of every judgment count, HitJudge.Judgment -> int. It's a copy so a
# results screen can't change the real counts by accident.
func get_judgment_counts() -> Dictionary:
	return _counts.duplicate()


# How many notes have been judged so far (hits and misses together).
func get_judged_count() -> int:
	var total: int = 0
	for judgment: int in _counts:
		total += _counts[judgment]
	return total


# ---- signal handling ----

# Runs once for every note HitJudge judges. This is where a judgment turns
# into score, combo, accuracy and health.
func _on_note_judged(result: Dictionary) -> void:
	var judgment: int = result["judgment"]
	if not POINTS.has(judgment):
		push_error("ScoreManager: unknown judgment %s" % judgment)
		return

	# 1. Count it. The counts are what accuracy and the results screen read.
	_counts[judgment] += 1

	# 2. Score: add the fixed points for this judgment (0 for a MISS, so a miss
	#    never takes points away; it just earns nothing).
	var points: int = POINTS[judgment]
	if points != 0:
		_score += points
		score_changed.emit(_score)

	# 3. Combo: any hit (PERFECT, GREAT or GOOD) extends the streak by one. A
	#    MISS breaks it back to 0, because the combo measures how many notes in
	#    a row the player has hit without missing. max_combo remembers the best
	#    streak, since the combo itself is lost on the next miss.
	if judgment == HitJudge.Judgment.MISS:
		if _combo != 0:
			_combo = 0
			combo_changed.emit(_combo)
	else:
		_combo += 1
		_max_combo = maxi(_max_combo, _combo)
		combo_changed.emit(_combo)

	# 4. Accuracy: every judgment adds one more note to the average (see
	#    get_accuracy()), so it is re-sent every time, even if the value
	#    happens to stay the same.
	accuracy_changed.emit(get_accuracy())

	# 5. Health: add or take away this judgment's amount (see HEALTH_CHANGES).
	_change_health(HEALTH_CHANGES[judgment])


# ---- helpers ----

# Moves health by amount and keeps it between 0 and MAX_HEALTH.
#
# Why it's clamped: health is shown as a 0-100 bar, and without limits it
# could run far past either end. Above 100, a long streak would bank extra
# health and a later run of misses wouldn't show on the bar until it had
# eaten through the hidden surplus. Below 0, the player would have to earn
# back the "debt" before the bar moved at all. Clamping keeps the bar honest:
# what you see is exactly what you have.
#
# health_depleted fires the first time health hits 0 in an attempt, and only
# then (see _health_depleted_sent). Health can still go up again afterwards,
# because ScoreManager doesn't end the game; the lose screen does that.
func _change_health(amount: int) -> void:
	var new_health: int = clampi(_health + amount, 0, MAX_HEALTH)
	if new_health == _health:
		return  # already full (or already empty), nothing to report
	_health = new_health
	health_changed.emit(_health)

	if _health == 0 and not _health_depleted_sent:
		_health_depleted_sent = true
		health_depleted.emit()


# Sets every judgment's count to 0.
func _reset_counts() -> void:
	for judgment: int in HitJudge.Judgment.values():
		_counts[judgment] = 0
