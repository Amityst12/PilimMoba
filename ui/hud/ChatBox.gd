class_name ChatBox
extends Control
## Words between the players during the match: Enter opens the line, Enter sends it. Old lines fade away.

const STAY: float = 9.0
const LINES: int = 7
const WIDTH: float = 330.0

var _lines: VBoxContainer
var _entry: LineEdit


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 14.0
	offset_right = 14.0 + WIDTH
	offset_top = -400.0
	offset_bottom = -196.0
	_lines = UI.vbox(3)
	_lines.alignment = BoxContainer.ALIGNMENT_END
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lines.offset_bottom = -36.0
	add_child(_lines)
	_entry = LineEdit.new()
	_entry.max_length = 140
	_entry.placeholder_text = "Write to everyone"
	_entry.visible = false
	_entry.add_theme_font_size_override("font_size", 15)
	var style := UITheme.panel_style(Color(0.015, 0.025, 0.055, 0.88), UITheme.GOLD, 3)
	style.set_content_margin_all(5.0)
	style.content_margin_left = 10.0
	style.shadow_size = 0
	for state: String in ["normal", "focus"]:
		_entry.add_theme_stylebox_override(state, style)
	_entry.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_entry.offset_top = -30.0
	_entry.text_submitted.connect(func(text: String) -> void:
		NetworkManager.send_chat(text)
		close())
	add_child(_entry)


func _ready() -> void:
	NetworkManager.chat_received.connect(_on_words)


func open() -> void:
	_entry.visible = true
	_entry.clear()
	_entry.grab_focus.call_deferred()
	for line: Control in _lines.get_children():
		line.modulate.a = 1.0


func close() -> void:
	_entry.release_focus()
	_entry.visible = false


func _input(event: InputEvent) -> void:
	if _entry.visible and event is InputEventKey and event.pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _on_words(sender: String, team: int, text: String) -> void:
	if sender.is_empty():
		return  # The match tells who comes and goes in its own way.
	var line := UI.rich("", true)
	line.custom_minimum_size.x = WIDTH
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_font_size_override("normal_font_size", 15)
	line.add_theme_font_size_override("bold_font_size", 15)
	line.add_theme_constant_override("outline_size", 5)
	line.add_theme_color_override("font_outline_color", Color(0.0, 0.01, 0.03, 0.92))
	line.push_color(GameConst.team_color(team).lightened(0.35))
	line.push_bold()
	line.add_text(sender + ": ")
	line.pop()
	line.pop()
	line.add_text(text)
	_lines.add_child(line)
	while _lines.get_child_count() > LINES:
		var oldest: Node = _lines.get_child(0)
		_lines.remove_child(oldest)
		oldest.queue_free()
	Sfx.play("click", -10.0)


func _process(delta: float) -> void:
	for line: Control in _lines.get_children():
		var age: float = float(line.get_meta(&"age", 0.0)) + delta
		line.set_meta(&"age", age)
		if not _entry.visible:
			line.modulate.a = clampf((STAY - age) / 1.2, 0.0, 1.0)
