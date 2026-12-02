# Sources:
## https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/index.html

# Extension of input_source
# This file is needed to connect allow godot to accept Hand_gesture Inputs through input_source

class_name MotionInput
extends InputSource

const MAX_LOG_SIZE: int = 100
const DEFAULT_PORT: int = 4242
const DEFAULT_BIND_ADDRESS: String = "127.0.0.1"


##########  ADD NEW GESTURES HERE OR ELSE IT WONT RECOGNIZE
##########  ^^^^^^^^^^^^^^^^^^
const KNOWN_GESTURES: PackedStringArray = [
	"fist",
	"pointing",
	"peace",
	"rock_on",
	"index_touch",
	"korean_heart",
    "open_palm",
	"pinky_up",
]

# Send to UDP Port Defined in input_source
@export var port: int = DEFAULT_PORT

@export var bind_address: String = DEFAULT_BIND_ADDRESS

# if not known gestures then ignore and discard packet
@export var filter_unknown_gestures: bool = false

# Print identified gestures
@export var debug_mode: bool = false

var input_log: Array[Dictionary] = []

var _udp: PacketPeerUDP = PacketPeerUDP.new()
var _is_active: bool = false
var _conductor: Conductor = null

func _process(_delta: float) -> void:
	if not _is_active or _conductor == null:
		return

	while _udp.get_available_packet_count() > 0:
		var raw: String = _udp.get_packet().get_string_from_utf8().strip_edges()
		if raw.is_empty():
			continue
		if filter_unknown_gestures and not KNOWN_GESTURES.has(raw.to_lower()):
			if debug_mode:
				print("Not Known Hand Gesture: '%s'" % raw)
			continue

		var time: float = _conductor.song_time()
		_add_to_log(raw, time)
		input_received.emit(raw, time)


func start() -> void:
	super.start()
	if _conductor == null:
		push_warning("No Conductor Detecting")

	if not _udp.is_bound():
		var err: Error = _udp.bind(port, bind_address)
		if err != OK:
			push_error("Can't bind UDP %s:%d (error %d)" % [bind_address, port, err])
			_is_active = false
			return

	
	while _udp.get_available_packet_count() > 0:
		_udp.get_packet()

	input_log.clear()
	_is_active = true


func stop() -> void:
	super.stop()
	_is_active = false
	if _udp.is_bound():
		_udp.close()

func _exit_tree() -> void:
	if _udp.is_bound():
		_udp.close()

func set_conductor(conductor: Conductor) -> void:
	_conductor = conductor

func is_active() -> bool:
	return _is_active


func _add_to_log(gesture: String, time: float) -> void:
	input_log.append({ "gesture": gesture, "time": time })
	if input_log.size() > MAX_LOG_SIZE:
		input_log.pop_front()
	if debug_mode:
		print("Gesture Currently: '%s' at %.3f s" % [gesture, time])
