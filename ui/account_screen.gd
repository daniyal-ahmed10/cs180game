extends Control
## The account screen: type a username and password, then log in or sign up.
## While logged in it shows a Log out button instead.
##
## WHERE IT TALKS TO:
##   ApiClient (autoload). signup(), login() and logout() each return an int:
##   0 for success, 1 for failure. ApiClient gives no error text, so the
##   messages shown here are written for the likely cause. Signing up doesn't
##   log you in on its own, so a successful sign up is followed by a login with
##   the same details. After a successful login the player goes back to the
##   start screen with GameState.return_to_menu().
##
## LAYOUT (built in code; account_screen.tscn is just a full-window Control
## with this script attached):
##   Logged out:               Logged in:
##        Account                   Account
##    [ Username ]              You are logged in
##    [ Password ]                 [ Log out ]
##    [Log in] [Sign up]           status message
##    status message               [ Back ]
##        [ Back ]
##
## Enter in the username field moves to the password field; Enter in the
## password field logs in.

const BACKGROUND_COLOR: Color = Color(0.08, 0.08, 0.11)
const STATUS_COLOR: Color = Color(0.65, 0.65, 0.7)
const ERROR_COLOR: Color = Color(0.9, 0.25, 0.25)

const FIELD_WIDTH: float = 320.0

var _username_field: LineEdit = null
var _password_field: LineEdit = null
var _button_row: HBoxContainer = null       # the Log in / Sign up buttons
var _login_button: Button = null
var _signup_button: Button = null
var _who_label: Label = null                # "You are logged in", only while logged in
var _logout_button: Button = null           # only while logged in
var _status_label: Label = null


# Builds the whole screen.
func _ready() -> void:
	# window fill
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var background: ColorRect = ColorRect.new()
	background.color = BACKGROUND_COLOR
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# CenterContainer keeps everything in the middle of the window; the
	# VBoxContainer inside stacks the pieces top to bottom.
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)

	column.add_child(_make_label("Account", 64))

	_who_label = _make_label("You are logged in", 24)
	column.add_child(_who_label)

	_username_field = _make_field("Username", false)
	column.add_child(_username_field)

	_password_field = _make_field("Password", true)
	column.add_child(_password_field)

	_username_field.text_submitted.connect(func(_text: String) -> void: _password_field.grab_focus())
	_password_field.text_submitted.connect(func(_text: String) -> void: _on_login_pressed())

	_button_row = HBoxContainer.new()
	_button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_button_row.add_theme_constant_override("separation", 16)
	column.add_child(_button_row)

	_login_button = _make_button("Log in")
	_login_button.pressed.connect(_on_login_pressed)
	_button_row.add_child(_login_button)

	_signup_button = _make_button("Sign up")
	_signup_button.pressed.connect(_on_signup_pressed)
	_button_row.add_child(_signup_button)

	# Log out: only visible while logged in (see _refresh_login_state()).
	_logout_button = _make_button("Log out")
	_logout_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_logout_button.pressed.connect(_on_logout_pressed)
	column.add_child(_logout_button)

	# Always takes up its line, even when empty, so the layout doesn't jump
	# when a message appears.
	_status_label = _make_label(" ", 18)
	_status_label.add_theme_color_override("font_color", STATUS_COLOR)
	_status_label.custom_minimum_size = Vector2(FIELD_WIDTH, 0.0)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_status_label)

	var back_button: Button = _make_button("Back")
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back_button.pressed.connect(GameState.return_to_menu)
	column.add_child(back_button)

	_refresh_login_state()


# ---- button handlers ----

# Runs when Log in is clicked (or Enter in the password field).
#
# Step by step:
#   1. Refuse empty fields without bothering the server.
#   2. Disable the buttons and show "Please wait..." so a second click can't
#      send a second request while the first is still in flight.
#   3. Wait for the answer (0 = success, 1 = failure).
#   4. Success: back to the start screen. Failure: show a message and let the
#      player try again.
# The node can be freed during the wait (the player pressed Back or Escape),
# so it checks is_inside_tree() before touching anything afterwards.
func _on_login_pressed() -> void:
	var creds: Array = _get_credentials()
	if creds.is_empty():
		return

	_set_busy(true)
	_show_status("Please wait...", false)

	var code: int = await ApiClient.login(creds[0], creds[1])

	if not is_inside_tree():
		return
	_set_busy(false)
	if code == 0:
		GameState.return_to_menu()
	else:
		_show_status("Log in failed. Check your username and password.", true)


# Runs when Sign up is clicked. Creates the account, then logs in with the
# same details, because ApiClient.signup() doesn't log in by itself.
func _on_signup_pressed() -> void:
	var creds: Array = _get_credentials()
	if creds.is_empty():
		return

	_set_busy(true)
	_show_status("Please wait...", false)

	var signup_code: int = await ApiClient.signup(creds[0], creds[1])
	if not is_inside_tree():
		return
	if signup_code != 0:
		_set_busy(false)
		_show_status("Sign up failed. That username may already be taken.", true)
		return

	var login_code: int = await ApiClient.login(creds[0], creds[1])
	if not is_inside_tree():
		return
	_set_busy(false)
	if login_code == 0:
		GameState.return_to_menu()
	else:
		_show_status("Account created, but logging in failed. Try Log in.", true)


# Runs when Log out is clicked. ApiClient.logout() waits for the server to
# answer before it forgets the login, so this waits too, then switches the
# screen back to the login form.
func _on_logout_pressed() -> void:
	_logout_button.disabled = true
	await ApiClient.logout()

	if not is_inside_tree():
		return
	_logout_button.disabled = false
	_refresh_login_state()
	_show_status("Logged out.", false)


# ---- helpers ----

# Returns [username, password] from the fields, or [] (after showing a
# message) if either is empty.
func _get_credentials() -> Array:
	var username: String = _username_field.text.strip_edges()
	var password: String = _password_field.text
	if username.is_empty() or password.is_empty():
		_show_status("Enter a username and a password.", true)
		return []
	return [username, password]


# Shows the right half of the screen for the current login state.
# Logged in: "You are logged in" and the Log out button; the fields and the
# Log in / Sign up buttons are hidden, as they're not needed.
# Logged out: the fields and the Log in / Sign up buttons; no Log out button.
func _refresh_login_state() -> void:
	var logged_in: bool = ApiClient.loggedin()
	_who_label.visible = logged_in
	_logout_button.visible = logged_in
	_username_field.visible = not logged_in
	_password_field.visible = not logged_in
	_button_row.visible = not logged_in

	if logged_in:
		_logout_button.grab_focus()
	else:
		_password_field.clear()
		_username_field.grab_focus()


# Shows a message under the buttons, red if it's an error.
func _show_status(message: String, is_error: bool) -> void:
	_status_label.text = message
	_status_label.add_theme_color_override("font_color", ERROR_COLOR if is_error else STATUS_COLOR)


# Turns the buttons and fields off while a request is running.
func _set_busy(busy: bool) -> void:
	_login_button.disabled = busy
	_signup_button.disabled = busy
	_username_field.editable = not busy
	_password_field.editable = not busy


# Makes a text field; secret hides what's typed behind dots.
func _make_field(placeholder: String, secret: bool) -> LineEdit:
	var field: LineEdit = LineEdit.new()
	field.placeholder_text = placeholder
	field.secret = secret
	field.custom_minimum_size = Vector2(FIELD_WIDTH, 44.0)
	field.add_theme_font_size_override("font_size", 22)
	return field


# Makes a button of the standard size.
func _make_button(text: String) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(150.0, 44.0)
	return button


# Makes a centred Label with the given text and font size.
func _make_label(text: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
