extends Node



var base_url: String = "http://127.0.0.1:8000" # make sure server running
const SIGNUP_PATH: String = "/signup"
const LOGIN_PATH: String = "/login"
const LOGOUT_PATH: String = "/logout"
const SUBMIT_SCORE_PATH: String = "/submitscore"
const LEADERBOARD_PATH: String = "/getleaderboard/"

var _username: String = ""
var _token: String = "" # bearer token from login, blank if logged out

# helper http request
func _request(method: HTTPClient.Method, path: String, body: Dictionary = {}, token: String = "") -> Dictionary:
	var http = HTTPRequest.new()
	var auth: String = token if token != "" else _token
	add_child(http)
	
	# packing metadata for request
	var headers: PackedStringArray = PackedStringArray()
	if auth != "":
		headers.append("Authorization: Bearer %s" % auth)
	var payload: String = ""
	if not body.is_empty():
		headers.append("Content-Type: application/json")
		payload = JSON.stringify(body)
	
	var err = http.request(base_url + path, headers, method, payload)
	if err != OK:
		print("HTTP request failed to start: ", err)
		http.queue_free()
		return {}
	
	# wait for request before returning
	var response: Array = await http.request_completed
	http.queue_free()
	
	var text: String = (response[3] as PackedByteArray).get_string_from_utf8()
	var data: Variant = JSON.parse_string(text) if text != "" else null
	print("data from request: " + str(data))
	return data
	# in the future, we could add more to the return fields, like error codes
	
# sign up, sends a post request containing a dictionary with username and password
func signup(username: String, password: String) -> int:
	var result: Dictionary = await _request(HTTPClient.METHOD_POST, SIGNUP_PATH, {
		"username": username, "password": password 
	})
	# on username taken:
	if result.has("detail"):
		return 1
	return 0
	
func login(username: String, password: String) -> int:
	var result: Dictionary = await _request(HTTPClient.METHOD_POST, LOGIN_PATH, {
		"username": username, "password": password
	})
	# on invalid login
	if result.has("detail"):
		return 1
	
	_token = result["token"]
	_username = username
	return 0

func logout() -> int:
	await _request(HTTPClient.METHOD_POST, LOGOUT_PATH, {}, _token)
	_token = ""
	_username = ""
	return 0
	
# submit score: on success, returns 0, on failure, returns 1
func submit_score(song: String, score: int) -> int:
	if _token == "":
		return 1
	await _request(HTTPClient.METHOD_POST, SUBMIT_SCORE_PATH,
	{ "song": song, "score": score})
	return 0
	
# fetch leaderboard
func get_leaderboard(song: String) -> Dictionary:
	var result: Dictionary = await _request(HTTPClient.METHOD_GET, LEADERBOARD_PATH + song.uri_encode())
	if result.has("detail"):
		return {"no scores" : 0}
	return result
	
# check if logged in (no req here)
func loggedin() -> bool:
	if _username == "":
		return false;
	return true
