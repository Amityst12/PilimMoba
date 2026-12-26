extends Node3D
## Main menu: a living painting of all champions around their fire, the logo and the big buttons.

const LEFT: float = 58.0
const WIDE: float = 352.0
const SHADE: Shader = preload("res://assets/shaders/ui_shade.gdshader")

@onready var _ui: CanvasLayer = $UI

var _painting: LivingPainting
var _root: Control
var _name_edit: LineEdit
var _address_edit: LineEdit
var _port_edit: LineEdit
var _status: Label
var _near: VBoxContainer
var _modal: Control
var _hero: StringName = &""     # The one under the mouse, whose name is on the screen.
var _hero_name: Label
var _hero_title: Label
var _naming: Tween
var _stagger: float = 0.45


func _ready() -> void:
	get_tree().paused = false
	Engine.time_scale = float(NetworkManager.launch_options.get("timescale", 1.0))
	_build_ui()
	UI.fade_in(self, 0.9)
	NetworkManager.status_changed.connect(_on_status)
	if NetworkManager.pending_message != "":
		_on_status(NetworkManager.pending_message, true)
		NetworkManager.pending_message = ""
	_handle_launch_options.call_deferred()


## Puts a control at a fixed place and lets it glide in from the left, one after the other.
func _enter(control: Control, rect: Rect2) -> Control:
	control.position = rect.position - Vector2(46.0, 0.0)
	control.size = rect.size
	control.modulate.a = 0.0
	_root.add_child(control)
	control.size = rect.size  # Outside the tree it was measured with a wider font.
	var tween := control.create_tween().set_parallel()
	tween.tween_property(control, "position:x", rect.position.x, 0.55).set_delay(_stagger).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "modulate:a", 1.0, 0.4).set_delay(_stagger)
	_stagger += 0.07
	return control


func _build_ui() -> void:
	_root = UI.full_rect(Control.new())
	_root.theme = UITheme.shared()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_root)
	if not Fx.is_headless():
		_painting = LivingPainting.new()
		_root.add_child(_painting)
		_painting.show_painting("team")
	var shade := UI.full_rect(ColorRect.new()) as ColorRect
	var look := ShaderMaterial.new()
	look.shader = SHADE
	shade.material = look
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)

	var logo := UI.texture_rect(load("res://assets/ui/logo.png") as Texture2D, Vector2(WIDE, 181.0))
	_enter(logo, Rect2(LEFT, 18.0, WIDE, 181.0))
	logo.set_meta(&"bleeds", true)  # Drops in from a larger size.
	logo.pivot_offset = Vector2(WIDE, 181.0) * 0.5
	logo.scale = Vector2.ONE * 1.22
	logo.create_tween().tween_property(logo, "scale", Vector2.ONE, 0.9).set_delay(0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_name_edit = _field(Settings.player_name, "Your name", 16)
	_enter(_name_edit, Rect2(LEFT, 220.0, WIDE, 40.0))
	var hint := UI.outlined(UI.title("YOUR NAME", 11, UITheme.GOLD), 3)
	_enter(hint, Rect2(LEFT + 4.0, 203.0, WIDE, 16.0))

	_enter(ForgedButton.make("PLAY", _on_practice, Vector2(WIDE, 72.0), 28, true, "Practice against bots"), Rect2(LEFT, 274.0, WIDE, 72.0))

	_enter(ForgedButton.make("HOST A GAME", _on_host, Vector2(244.0, 48.0), 17), Rect2(LEFT, 362.0, 244.0, 48.0))
	_port_edit = _field(str(Settings.port), "Port", 5)
	_port_edit.tooltip_text = "Port. Everyone needs the same one."
	_port_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enter(_port_edit, Rect2(LEFT + 252.0, 362.0, 100.0, 48.0))

	_address_edit = _field(Settings.last_address, "Your friend's IP address", 64)
	_address_edit.text_submitted.connect(func(_t: String) -> void: _on_join())
	_enter(_address_edit, Rect2(LEFT, 418.0, 244.0, 48.0))
	_enter(ForgedButton.make("JOIN", _on_join, Vector2(100.0, 48.0), 17), Rect2(LEFT + 252.0, 418.0, 100.0, 48.0))

	var small: Array = [[["YOUR RECORD", _on_history], ["VOICES", _on_voices], ["SERVER", _on_server]],
		[["SETTINGS", _on_settings], ["CONTROLS", _on_controls], ["QUIT", func() -> void: get_tree().quit()]]]
	for row: int in range(small.size()):
		var part: float = (WIDE + 6.0) / float(small[row].size()) - 6.0
		for i: int in range(small[row].size()):
			_enter(ForgedButton.make(small[row][i][0], small[row][i][1], Vector2(part, 38.0), 12), Rect2(LEFT + float(i) * (part + 6.0), 482.0 + 44.0 * float(row), part, 38.0))

	_status = UI.outlined(UI.label("", 15, UITheme.TEXT, true), 5)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enter(_status, Rect2(LEFT, 646.0, WIDE, 42.0))
	_near = UI.vbox(4)
	_near.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_enter(_near, Rect2(LEFT, 570.0, WIDE, 74.0))
	NetworkManager.beacon.changed.connect(_show_near)
	NetworkManager.beacon.calling = not NetworkManager.is_test()

	var version := UI.outlined(UI.label("Version %s   -   everyone in a match needs the same version" % GameConst.GAME_VERSION, 12, Color(0.75, 0.82, 0.92, 0.8)), 3)
	_enter(version, Rect2(LEFT, 690.0, 420.0, 18.0))

	var updates := Updates.new()
	updates.known.connect(_show_update)
	add_child(updates)
	_show_update()  # Known since the last visit.

	_hero_name = UI.outlined(UI.gild(UI.title("", 40), 54.0), 8)
	_hero_title = UI.outlined(UI.title("", 15, Color(0.86, 0.94, 1.0)), 5)
	for spec: Array in [[_hero_name, 628.0, 54.0], [_hero_title, 680.0, 22.0]]:
		var text := spec[0] as Label
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		text.position = Vector2(700.0, spec[1])
		text.size = Vector2(536.0, spec[2])
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.modulate.a = 0.0
		_root.add_child(text)
	_stagger = 0.0  # Whatever comes later, comes at once.


## A golden button in the corner as soon as something newer is out.
func _show_update() -> void:
	if not Updates.is_old():
		return
	var launcher: String = Updates.launcher()
	var button := ForgedButton.make(("UPDATE TO %s" if not launcher.is_empty() else "VERSION %s IS OUT") % Updates.latest, func() -> void:
		if launcher.is_empty():
			OS.shell_open(Updates.PAGE + "/latest")
		elif OS.create_process(launcher, []) > 0:
			get_tree().quit()
	, Vector2(236.0, 44.0), 14, true)
	button.tooltip_text = "%s Everybody in a match needs the same version." % ("Closes the game, updates it and opens it again." if not launcher.is_empty() else "Opens the download page.")
	_enter(button, Rect2(1000.0, 24.0, 236.0, 44.0))


func _field(value: String, hint: String, longest: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = value
	edit.placeholder_text = hint
	edit.max_length = longest
	edit.add_theme_font_size_override("font_size", 16)
	for state: String in ["normal", "focus"]:
		var style := UITheme.panel_style(Color(0.015, 0.025, 0.055, 0.82), UITheme.GOLD if state == "focus" else Color(0.45, 0.55, 0.72, 0.55), 3)
		style.set_content_margin_all(8.0)
		style.content_margin_left = 14.0
		style.shadow_size = 0
		edit.add_theme_stylebox_override(state, style)
	return edit


## The name of the champion under the mouse, in the corner. An empty id takes it away.
func _present(id: StringName) -> void:
	if id == _hero:
		return
	_hero = id
	var data: ChampionData = ChampionDB.get_champion(id) if id != &"" else null
	if data:
		_hero_name.text = data.display_name.to_upper()
		_hero_title.text = data.title
	if _naming:
		_naming.kill()
	_naming = create_tween().set_parallel()
	for text: Label in [_hero_name, _hero_title]:
		_naming.tween_property(text, "modulate:a", 1.0 if data else 0.0, 0.18 if data else 0.5)


func _process(_delta: float) -> void:
	if _painting == null:
		return
	# Only where nothing of the menu lies over the painting.
	var free: bool = not is_instance_valid(_modal) and get_viewport().gui_get_hovered_control() == null
	_present(_painting.champion_at(_painting.get_local_mouse_position()) if free else &"")
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if _hero != &"" else Input.CURSOR_ARROW)


func _on_controls() -> void:
	_open(KeysPanel.new())


## A click on a champion makes him happy.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and is_instance_valid(_modal):
		Settings.save_settings()
		_modal.queue_free()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _painting != null:
		var id: StringName = _painting.champion_at(event.position)
		if id != &"":
			Sfx.play("cast", -6.0)
			_painting.cheer(id)
	elif event.is_action_pressed("ui_cancel"):
		_on_settings()


func _save_name() -> String:
	var player_name: String = NetworkManager.sanitize_text(_name_edit.text, 16)
	if player_name.is_empty():
		player_name = Settings.player_name
	Settings.player_name = player_name
	Settings.save_settings()
	return player_name


func _port() -> int:
	var port: int = _port_edit.text.to_int()
	if port < 1024 or port > 65535:
		port = GameConst.DEFAULT_PORT
	Settings.port = port
	return port


func _on_practice() -> void:
	NetworkManager.start_practice(_save_name())


func _on_host() -> void:
	var player_name: String = _save_name()
	NetworkManager.host(_port(), player_name)


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	NetworkManager.beacon.calling = false


func _on_server() -> void:
	var panel := ServerPanel.for_port(_port())
	panel.go_in.connect(func() -> void: NetworkManager.join("127.0.0.1", _port(), _save_name()))
	_open(panel)


## Games in the same network: one press and you are in.
func _show_near() -> void:
	for old: Node in _near.get_children():
		old.queue_free()
	for about: Dictionary in NetworkManager.beacon.found.values().slice(0, 2):
		var who: String = "%s'S GAME" % String(about["name"]).to_upper() if not String(about["name"]).is_empty() else \
				"YOUR SERVER" if about["address"] == "127.0.0.1" else "A SERVER"
		var what: String = "needs version %s" % about["version"] if about["version"] != GameConst.GAME_VERSION else \
				"%s, %s" % ["a match is on" if about["in_match"] else "%d in the lobby" % about["people"], GameConst.MODES[about["mode"]]["name"]]
		var row := ForgedButton.make("%s   -   %s" % [who, what], func() -> void:
			NetworkManager.join(about["address"], about["port"], _save_name()), Vector2(WIDE, 34.0), 12, true)
		row.disabled = about["version"] != GameConst.GAME_VERSION
		_near.add_child(row)


func _on_join() -> void:
	var player_name: String = _save_name()
	var address: String = _address_edit.text.strip_edges()
	if address.count(":") == 1 and address.get_slice(":", 1).is_valid_int():  # An address with the port behind it.
		_port_edit.text = address.get_slice(":", 1)
		_address_edit.text = address.get_slice(":", 0)
	Settings.last_address = _address_edit.text.strip_edges()
	Settings.save_settings()
	NetworkManager.join(Settings.last_address, _port(), player_name)


func _on_settings() -> void:
	_open(SettingsPanel.new())


func _on_history() -> void:
	_open(HistoryPanel.new())


func _on_voices() -> void:
	_open(VoiceBooth.new())


## Shows a window that says `closed` when it is done.
func _open(panel: Control) -> void:
	if is_instance_valid(_modal):
		panel.queue_free()
		return
	var overlay := UI.full_rect(Control.new())
	overlay.theme = UITheme.shared()
	var dark := UI.full_rect(ColorRect.new()) as ColorRect
	dark.color = Color(0.0, 0.01, 0.03, 0.55)
	overlay.add_child(dark)
	var center := UI.full_rect(CenterContainer.new())
	overlay.add_child(center)
	center.add_child(panel)
	panel.connect("closed", overlay.queue_free)
	_modal = overlay
	_ui.add_child(overlay)


func _on_status(text: String, is_error: bool) -> void:
	if _status:
		_status.text = text
		_status.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4) if is_error else Color(0.7, 0.9, 1.0))


func _handle_launch_options() -> void:
	if NetworkManager.launch_consumed:
		return
	var options: Dictionary = NetworkManager.launch_options
	var player_name: String = String(options.get("name", Settings.player_name))
	var port: int = int(options.get("port", GameConst.DEFAULT_PORT))
	if options.has("champion"):
		Settings.last_champion = String(options["champion"])
	if options.has("gen-data"):
		NetworkManager.launch_consumed = true
		var script = load("res://tools/gen_data.gd")
		var _inst = script.new()
		get_tree().quit()
		return
	if options.has("practice"):
		NetworkManager.launch_consumed = true
		NetworkManager.start_practice(player_name)
	elif options.has("settings"):
		_on_settings()
	elif options.has("host") or options.has("dedicated"):
		NetworkManager.launch_consumed = true
		NetworkManager.host(port, player_name, options.has("dedicated"))
	elif options.has("join"):
		NetworkManager.launch_consumed = true
		NetworkManager.join(String(options["join"]), port, player_name)
