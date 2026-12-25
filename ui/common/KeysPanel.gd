class_name KeysPanel
extends ForgedPanel
## Which key does what. A click on a key, then the new one; two actions never share a key.

signal closed

var _keys: Dictionary = {}     # action -> Button
var _waiting: String = ""
var _hint: Label


func _init() -> void:
	forge(20, 16.0, 0.7)
	custom_minimum_size = Vector2(860.0, 0.0)
	var page := UI.vbox(10)
	add_child(page)
	var head := UI.hbox(10)
	head.add_child(UI.gild(UI.title("CONTROLS", 26), 36.0))
	head.add_child(UI.spacer())
	head.add_child(ForgedButton.make("USUAL KEYS", _on_reset, Vector2(128.0, 36.0), 12))
	head.add_child(ForgedButton.make("CLOSE", func() -> void: closed.emit(), Vector2(110.0, 36.0), 13))
	page.add_child(head)
	_hint = UI.label("", 14, UITheme.TEXT_DIM)
	page.add_child(_hint)
	var columns := UI.hbox(26)
	page.add_child(columns)
	for side: Array in [[0, 3], [1, 2]]:
		var column := UI.vbox(6)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		columns.add_child(column)
		for index: int in side:
			column.add_child(UI.title(Keys.GROUPS[index][0], 13, UITheme.GOLD))
			for entry: Array in Keys.GROUPS[index][1]:
				column.add_child(_row(entry[0], entry[1]))
	var fixed := UI.label("Right click: move or attack     Ctrl + ability: upgrade it     Alt + click: signal     Wheel: closer or farther", 13, UITheme.TEXT_DIM)
	fixed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(fixed)
	_refresh()


func _row(action: String, text: String) -> Control:
	var row := UI.hbox(8)
	var what := UI.label(text, 15)
	what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(what)
	var key := UI.button("", _on_pick.bind(action), 96.0)
	key.custom_minimum_size.y = 28.0
	key.focus_mode = Control.FOCUS_NONE
	row.add_child(key)
	_keys[action] = key
	return row


func _refresh() -> void:
	_hint.text = "Press the new key. Escape keeps the old one." if _waiting != "" else "Click on a key to change it."
	for action: String in _keys:
		var key := _keys[action] as Button
		key.text = "..." if action == _waiting else Keys.label(action)
		key.modulate = Color(1.0, 0.85, 0.45) if action == _waiting else Color.WHITE


func _on_pick(action: String) -> void:
	_waiting = "" if _waiting == action else action
	_refresh()


func _on_reset() -> void:
	_waiting = ""
	Settings.set_keys({})
	_refresh()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if _waiting.is_empty() or key == null or not key.pressed or key.echo or not is_visible_in_tree():
		return
	get_viewport().set_input_as_handled()
	if key.physical_keycode in [KEY_CTRL, KEY_ALT, KEY_META]:
		return  # They already mean something together with other keys.
	if key.physical_keycode != KEY_ESCAPE:
		var chosen: Dictionary = Settings.keys.duplicate()
		Keys.rebind(_waiting, key.physical_keycode, chosen)
		Settings.set_keys(chosen)
	_waiting = ""
	_refresh()
