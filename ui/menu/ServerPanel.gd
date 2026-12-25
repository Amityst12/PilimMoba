class_name ServerPanel
extends ForgedPanel
## A server of its own: it goes on when the game is closed, and nobody has to stay behind as the host.

signal closed
signal go_in

const LEASE: int = 43200  ## Seconds for which the router is asked to let friends in.

## The address of this home on the internet, once the router has let the port in.
static var outside: String = ""

var _port: int = GameConst.DEFAULT_PORT
var _state: Label
var _rows: VBoxContainer
var _main: ForgedButton
var _enter: ForgedButton
var _router: Label
var _open: ForgedButton
var _thread: Thread
var _waiting_for: String = ""  # "start" or "stop", until the server has done it.
var _waited: float = 0.0


static func for_port(port: int) -> ServerPanel:
	var panel := ServerPanel.new()
	panel._port = port
	panel._build()
	return panel


func _build() -> void:
	forge(20, 18.0, 0.7)
	custom_minimum_size = Vector2(660.0, 0.0)
	var page := UI.vbox(12)
	add_child(page)
	page.add_child(UI.gild(UI.title("YOUR OWN SERVER", 26), 36.0))
	var text := UI.label("A server runs by itself, also after you close the game. Your friends press JOIN with one of the addresses below. "
			+ "Whoever comes in first leads the lobby: chooses the mode, adds bots and starts the match.", 14, UITheme.TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 620.0
	page.add_child(text)
	_state = UI.label("", 17, UITheme.TEXT, true)
	page.add_child(_state)
	_rows = UI.vbox(6)
	page.add_child(_rows)
	var places: Array = NetworkManager.local_places()
	for place: Array in places:
		_add_row(place[1], place[0])
	if places.is_empty():
		_add_row("No network was found", "")
	_router = _add_row("Over the internet", "", "OPEN", _ask)[0]
	_router.text = "closed. Your router has to let UDP port %d in." % _port
	var invite := ForgedButton.make("COPY AN INVITATION FOR YOUR FRIENDS", Callable(), Vector2(620.0, 38.0), 13)
	invite.tooltip_text = "Everything they need to know in one message: where to get the game, how to start it and where to join."
	invite.pressed.connect(func() -> void:
		if copy_invitation(_port):
			invite.text = "COPIED. PASTE IT IN YOUR GROUP")
	page.add_child(invite)
	var note := UI.label("If Windows asks about the firewall, allow it. Without a router that can be opened, a virtual network such as Radmin VPN or Hamachi works as well.", 12, UITheme.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 620.0
	page.add_child(note)
	var foot := UI.hbox(10)
	_main = ForgedButton.make("START THE SERVER", _start_or_stop, Vector2(250.0, 48.0), 16, true)
	_enter = ForgedButton.make("GO IN", func() -> void: go_in.emit(), Vector2(150.0, 48.0), 16)
	foot.add_child(_main)
	foot.add_child(_enter)
	foot.add_child(UI.spacer())
	foot.add_child(ForgedButton.make("CLOSE", func() -> void: closed.emit(), Vector2(120.0, 48.0), 14))
	page.add_child(foot)
	_refresh()


## One address with a button: copies it, or does what is given.
func _add_row(what: String, address: String, button: String = "COPY", action: Callable = Callable()) -> Array:
	var row := UI.hbox(10)
	var name_label := UI.label(what, 14, UITheme.TEXT_DIM)
	name_label.custom_minimum_size.x = 190.0
	name_label.clip_text = true
	row.add_child(name_label)
	var full: String = address if _port == GameConst.DEFAULT_PORT or address.is_empty() else "%s:%d" % [address, _port]
	var value := UI.label(full, 15, UITheme.ACCENT, true)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.clip_text = true
	row.add_child(value)
	if not address.is_empty() or action.is_valid():
		var press := ForgedButton.make(button, action if action.is_valid() else func() -> void: DisplayServer.clipboard_set(full), Vector2(92.0, 32.0), 12)
		row.add_child(press)
		if action.is_valid():
			_open = press
	_rows.add_child(row)
	return [value]


func _process(delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		_router_said(_thread.wait_to_finish())
		_thread = null
	if not _waiting_for.is_empty():
		_waited += delta
		if _waited > 15.0:
			_waiting_for = ""
	_refresh()


func _refresh() -> void:
	var server: Dictionary = NetworkManager.beacon.own_server()
	var runs: bool = not server.is_empty()
	if runs == (_waiting_for == "start"):
		_waiting_for = "" if not _waiting_for.is_empty() and runs == (_waiting_for == "start") else _waiting_for
	if runs:
		_state.text = "Running on port %d   -   %s" % [server["port"], "a match is on" if server["in_match"] else
				"nobody is in the lobby yet" if server["people"] == 0 else "%d in the lobby" % server["people"]]
	else:
		_state.text = "Starting..." if _waiting_for == "start" else "Not running"
	_state.add_theme_color_override("font_color", Color(0.45, 0.92, 0.62) if runs else UITheme.GOLD if _waiting_for == "start" else Color(0.62, 0.68, 0.78))
	_main.text = "STOP THE SERVER" if runs else "START THE SERVER"
	_main.disabled = not _waiting_for.is_empty()
	_enter.disabled = not runs


func _start_or_stop() -> void:
	_waited = 0.0
	if NetworkManager.beacon.own_server().is_empty():
		_waiting_for = "start"
		start(_port)
	else:
		_waiting_for = "stop"
		NetworkManager.beacon.stop_own_server()


## The same game once more, without a picture and without sound.
static func start(port: int) -> int:
	var program: String = OS.get_executable_path()
	var words: PackedStringArray = ["--headless", "--audio-driver", "Dummy"]
	if not FileAccess.file_exists(program.get_basename() + ".pck"):  # Not the finished game, but the project.
		words.append_array(["--path", ProjectSettings.globalize_path("res://")])
	words.append_array(["--", "--dedicated", "--port=%d" % port])
	if NetworkManager.launch_options.has("bind"):
		words.append("--bind=%s" % NetworkManager.launch_options["bind"])
	return OS.create_process(program, words)


# --- The router ---------------------------------------------------------------------------------

## Only when the player presses the button: asks the router to let this one port in for twelve hours.
func _ask() -> void:
	if _thread != null:
		return
	_open.disabled = true
	_router.text = "asking the router..."
	_thread = Thread.new()
	_thread.start(_ask_router.bind(_port))


## Returns the address under which this home is known outside, "" if the router does not do it.
static func _ask_router(port: int) -> String:
	var upnp := UPNP.new()
	if upnp.discover(2500, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS or upnp.get_gateway() == null or not upnp.get_gateway().is_valid_gateway():
		return ""
	if upnp.add_port_mapping(port, port, "PilimMoba", "UDP", LEASE) != UPNP.UPNP_RESULT_SUCCESS:
		return ""
	return upnp.query_external_address()


func _router_said(address: String) -> void:
	_open.disabled = false
	if address.is_empty():
		_router.text = "the router does not do it by itself. Open UDP port %d there." % _port
	elif is_shared(address):
		_router.text = "your provider shares its address, nobody can get in."
	else:
		outside = address
		_router.text = address if _port == GameConst.DEFAULT_PORT else "%s:%d" % [address, _port]
		DisplayServer.clipboard_set(_router.text)
		_open.text = "COPIED"


## Puts a message for the friends on the clipboard. False without any network.
static func copy_invitation(port: int) -> bool:
	var place: Array = Updates.meeting_place()
	if not place.is_empty():
		DisplayServer.clipboard_set(Updates.invitation(place[0], place[1], port))
	return not place.is_empty()


## Addresses that only exist inside a home or inside the network of a provider.
static func is_shared(address: String) -> bool:
	var part: PackedStringArray = address.split(".")
	if part.size() != 4:
		return true
	var first: int = part[0].to_int()
	var second: int = part[1].to_int()
	return first in [0, 10, 127] or (first == 192 and second == 168) or (first == 172 and second in range(16, 32)) or (first == 100 and second in range(64, 128))


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
