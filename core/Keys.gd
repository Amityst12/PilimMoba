class_name Keys
## The keys the player can choose. The input map of the project holds the usual ones, Settings.keys what was changed.

const GROUPS: Array = [
	["ABILITIES", [["ability_q", "First ability"], ["ability_w", "Second ability"], ["ability_e", "Third ability"], ["ability_r", "Ultimate"], ["spell_1", "First hero spell"], ["spell_2", "Second hero spell"]]],
	["ITEMS", [["item_1", "Item 1"], ["item_2", "Item 2"], ["item_3", "Item 3"], ["item_4", "Item 4"], ["item_5", "Item 5"], ["item_6", "Item 6"]]],
	["FIGHTING", [["attack_move", "Attack on the way"], ["stop", "Stop"], ["shop", "Shop"], ["scoreboard", "Score, while held"], ["camera_lock", "Lock the camera"], ["camera_center", "Centre the camera"]]],
	["TEAM", [["ping", "Signal, hold for more"], ["ping_danger", "Danger signal"], ["taunt", "Dance, hold for stickers"], ["feed", "Feed a pilon"], ["chat", "Write to the others"]]],
]

static var _usual: Dictionary = {}


static func actions() -> Array[String]:
	var out: Array[String] = []
	for group: Array in GROUPS:
		for entry: Array in group[1]:
			out.append(entry[0])
	return out


## The key of an action as it is printed on the keyboard, whatever language is switched on.
static func label(action: String) -> String:
	var key: int = code(action)
	if key == 0:
		return "-"
	var text: String = OS.get_keycode_string(key)
	return {"QuoteLeft": "`", "Space": "SPACE", "Tab": "TAB", "Enter": "ENTER", "Semicolon": ";", "Comma": ",", "Period": ".", "Slash": "/", "BracketLeft": "[", "BracketRight": "]", "Minus": "-", "Equal": "="}.get(text, text)


static func code(action: String) -> int:
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			return key.physical_keycode if key.physical_keycode != 0 else key.keycode
	return 0


static func apply(chosen: Dictionary) -> void:
	for action: String in actions():
		if not _usual.has(action):
			_usual[action] = code(action)
		var wanted: int = int(chosen.get(action, _usual[action]))
		if wanted != code(action):
			_put(action, wanted)


static func _put(action: String, key: int) -> void:
	InputMap.action_erase_events(action)
	if key != 0:
		var event := InputEventKey.new()
		event.physical_keycode = key as Key
		InputMap.action_add_event(action, event)


## Gives an action another key. Whoever had that key gets the old one in exchange.
static func rebind(action: String, key: int, chosen: Dictionary) -> void:
	var before: int = code(action)
	for other: String in actions():
		if other != action and code(other) == key:
			_put(other, before)
			chosen[other] = before
	_put(action, key)
	chosen[action] = key
	for each: String in actions():
		if chosen.has(each) and int(chosen[each]) == int(_usual[each]):
			chosen.erase(each)
