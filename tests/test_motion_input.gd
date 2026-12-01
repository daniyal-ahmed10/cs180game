extends Node

var _conductor: Conductor
var _motion_input: MotionInput
var _router: InputRouter
var _hit_judge: HitJudge
var _score_manager: ScoreManager
var _hud: HUD

func _ready() -> void:
	_conductor = Conductor.new()
	_conductor.bpm = 120.0
	add_child(_conductor)

	_motion_input = MotionInput.new()
	_motion_input.debug_mode = true
	add_child(_motion_input)
	_motion_input.set_conductor(_conductor)

	_router = InputRouter.new({ "gesture": _motion_input })
	add_child(_router)
	_router.set_conductor(_conductor)
	_router.choose_source_for_level("gesture")
	_router.input_routed.connect(_on_input_routed)

	var test_notes: Array[Note] = [
		_make_note(3.0, "fist"),
		_make_note(6.0, "peace"),
		_make_note(9.0, "pointing"),
		_make_note(12.0, "korean_heart"),
	]

	_hit_judge = HitJudge.new()
	add_child(_hit_judge)
	_hit_judge.set_difficulty("easy") 
	_hit_judge.set_notes(test_notes)
	_hit_judge.set_conductor(_conductor)
	_hit_judge.set_router(_router)
	_hit_judge.note_judged.connect(_on_note_judged)

	_score_manager = ScoreManager.new()
	add_child(_score_manager)
	_score_manager.set_hit_judge(_hit_judge)

	_hud = HUD.new()
	add_child(_hud)
	_hud.set_score_manager(_score_manager)

	_conductor.start_song()
	print("Listening for UDP gestures on port 4242...")
	print("Expected notes: 'fist' at 3.0s, 'peace' at 6.0s, 'pointing' at 9.0s, 'korean_heart' at 12.0s")

func _make_note(time: float, gesture: String) -> Note:
	var n := Note.new()
	n.time = time
	n.input_id = gesture
	return n

func _on_input_routed(input_id: Variant, song_time: float) -> void:
	print("Routed '%s' at %.3f s" % [input_id, song_time])

func _on_note_judged(result: Dictionary) -> void:
	var label: String = HitJudge.Judgment.keys()[result["judgment"]]
	print("Result: %s -> %s (offset: %+.3f s)" % [result["note"].input_id, label, result["offset"]])
