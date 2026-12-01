# Sources:
## https://docs.godotengine.org/en/stable/tutorials/scripting/cpp/index.html

# Extension of input_source
# This file is needed to connect allow godot to accept Hand_gesture Inputs through input_source

const DEFAULT_PORT: int = 4242
const DEFAULT_BIND_ADDRESS: String = "127.0.0.1"


##########  ADD NEW GESTURES HERE OR ELSE IT WONT RECOGNIZE
const KNOWN_GESTURES: PackedStringArray = [
	"fist",
	"pointing",
	"peace",
	"rock_on",
	"index_touch",
	"korean_heart",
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



