extends Node
## Players without any sense: they press every key, click anywhere, leave and come back, and send values no honest game would
## send. Nothing of it may raise an error or stop the match for the others.
##   godot --headless --path . -- --host --hidden --port=24990 --monkey=1 --seconds=240
##   godot --headless --path . -- --join=127.0.0.1 --port=24990 --name=Ape2 --monkey=2 --seconds=240
## Give every one of them an APPDATA of its own: they change the settings too. Outside of a match they only talk to the host,
## because the main menu has buttons for the router and the microphone.

const PAUSE: float = 0.07
const WORDS: PackedStringArray = ["", " ", "gg", "[b]loud[/b] [img]res://icon.png[/img]", "שלום לכולם", "%s %d %n", "[url=x]x", "😀🐘", "a\nb\tc", "'); drop"]

var _dice := RandomNumberGenerator.new()
var _done: int = 0
var _matches: int = 0
var _returns: int = 0
var _phase_time: float = 0.0
var _where: String = ""
var _is_host: bool = false


func _ready() -> void:
	_dice.seed = int(NetworkManager.launch_options["monkey"])
	_is_host = NetworkManager.launch_options.has("host")
	var left: float = float(NetworkManager.launch_options.get("seconds", 240.0))
	while left > 0.0:
		await get_tree().create_timer(PAUSE).timeout
		left -= PAUSE
		_phase_time += PAUSE
		var where: String = _place()
		if where != _where:
			if where == "match":
				_matches += 1
			_where = where
			_phase_time = 0.0
		match where:
			"lobby": _in_lobby()
			"match": _in_match()
			"end": _at_the_end()
			"menu": _in_menu()
	print("MONKEY %s: %d actions, %d matches, came back %d times, now in: %s" % [NetworkManager.launch_options.get("name", "?"), _done, _matches, _returns, _where])
	get_tree().quit()


func _place() -> String:
	if Game.current != null and is_instance_valid(Game.current):
		match Game.current.phase:
			Game.Phase.PLAYING: return "match"
			Game.Phase.ENDED: return "end"
		return "loading"
	if NetworkManager.mode == NetworkManager.Mode.NONE:
		return "menu"
	return "lobby" if NetworkManager.players.has(multiplayer.get_unique_id()) else "on the way"


func _one_of(list: Variant) -> Variant:
	return list[_dice.randi() % list.size()] if list.size() > 0 else null


func _number(low: int, high: int) -> int:
	return _dice.randi_range(low, high) if _dice.randf() < 0.95 else int(_one_of([-2147483648, 2147483647, 999999, -1]))


func _point() -> Vector3:
	if _dice.randf() < 0.04:
		return _one_of([Vector3(NAN, 0.0, 0.0), Vector3.INF, Vector3(1e30, 0.0, -1e30), Vector3(0.0, 500.0, 0.0)])
	return Vector3(_dice.randf_range(-60.0, 60.0), 0.0, _dice.randf_range(-18.0, 18.0))


# --- Lobby and menu ------------------------------------------------------------------------------------------------

func _in_menu() -> void:
	if _is_host or _phase_time < 1.5:
		return
	_returns += 1
	_phase_time = 0.0
	var options: Dictionary = NetworkManager.launch_options
	NetworkManager.join(String(options["join"]), int(options["port"]), String(options.get("name", "Ape")))


func _in_lobby() -> void:
	if _is_host and _phase_time > 7.0:
		_phase_time = 0.0
		while NetworkManager.players.size() < 6:
			NetworkManager.request_add_bot(GameConst.TEAM_BLUE if NetworkManager.players.size() % 2 == 0 else GameConst.TEAM_RED)
		NetworkManager.start_match()
		return
	if _dice.randf() > 0.4:
		return
	_done += 1
	var hero: String = String(_one_of(ChampionDB.IDS)) if _dice.randf() < 0.8 else String(_one_of(["nobody", NetworkManager.RANDOM]))
	match _dice.randi() % 10:
		0: NetworkManager.request_team(_number(-1, 3))
		1: NetworkManager.request_champion(hero)
		2: NetworkManager.request_spells(PackedStringArray([_one_of(["snowball", "flash", "heal", "x", ""]), _one_of(["snowball", "flash", "heal", "x", ""])]))
		3: NetworkManager.request_mode(_one_of(["mayhem", "aram", "stampede", "nothing"]))
		4: NetworkManager.request_mix()
		5: NetworkManager.request_add_bot(_number(0, 3))
		6: NetworkManager.request_remove(_number(-9, 9) if _dice.randf() < 0.5 else int(_one_of(NetworkManager.players.keys())))
		9: NetworkManager.say_ready(_dice.randf() < 0.5)
		7: NetworkManager.request_bot_champion(int(_one_of(NetworkManager.players.keys())), hero)
		8: NetworkManager.send_chat(_one_of(WORDS).repeat(1 if _dice.randf() < 0.9 else 300))


# --- In a match ------------------------------------------------------------------------------------------------------

func _in_match() -> void:
	_done += 1
	if _is_host and _phase_time > 70.0:
		Game.current.end_match(1 + _dice.randi() % 2)
		return
	if not _is_host and _dice.randf() < 0.0008:
		NetworkManager.leave("bored")
		return
	if _dice.randf() < 0.5:
		_command(Game.current)
	else:
		_hands()


func _command(game: Game) -> void:
	var id: int = _one_of(game.entities.keys()) if _dice.randf() < 0.8 and not game.entities.is_empty() else _number(-3, 50)
	match _dice.randi() % 22:
		0, 1: game.cmd_move.rpc_id(1, _point())
		2, 3: game.cmd_attack.rpc_id(1, id)
		4: game.cmd_attack_move.rpc_id(1, _point())
		5, 6, 7: game.cmd_cast.rpc_id(1, _number(-1, 7), _point(), id)
		8: game.cmd_level_ability.rpc_id(1, _number(-1, 5))
		9: game.cmd_augment.rpc_id(1, _number(-1, 4))
		10: game.cmd_reroll.rpc_id(1, _number(-1, 4))
		11: _one_of([game.cmd_recall, game.cmd_stop, game.cmd_taunt]).rpc_id(1)
		12: game.cmd_buy.rpc_id(1, String(_one_of(ItemDB.ITEMS.keys())) if _dice.randf() < 0.9 else String(_one_of(WORDS)))
		13: game.cmd_sell.rpc_id(1, _number(-1, 7))
		14: game.cmd_ping.rpc_id(1, _number(-1, 6), _point())
		15: game.cmd_sticker.rpc_id(1, _number(-1, 9))
		16: game.pilons.cmd_feed.rpc_id(1, _number(-1, 9))
		17: game.give_up.cmd_vote.rpc_id(1, _dice.randf() < 0.3)
		18: game.cmd_peanut.rpc_id(1, id)
		19: game.cmd_undo.rpc_id(1)
		20, 21: game.cmd_move_item.rpc_id(1, _number(-1, 7), _number(-1, 7))


## Keys and mouse, wherever they land: abilities, shop, cards, settings, chat, the wheels, leaving the match.
func _hands() -> void:
	var at := Vector2(_dice.randf() * 1280.0, _dice.randf() * 720.0)
	if _dice.randf() < 0.5:
		var move := InputEventMouseMotion.new()
		move.position = at
		move.global_position = at
		Input.parse_input_event(move)
		var click := InputEventMouseButton.new()
		click.button_index = _one_of([MOUSE_BUTTON_LEFT, MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_MIDDLE])
		click.position = at
		click.global_position = at
		_press(click)
		return
	var key := InputEventKey.new()
	key.physical_keycode = (Keys.code(_one_of(Keys.actions())) if _dice.randf() < 0.85 else int(_one_of([KEY_ESCAPE, KEY_ENTER, KEY_TAB, KEY_1, KEY_2, KEY_3, KEY_BACKSPACE, KEY_F1, KEY_A]))) as Key
	key.keycode = key.physical_keycode
	key.shift_pressed = _dice.randf() < 0.1
	key.ctrl_pressed = _dice.randf() < 0.1
	key.unicode = _dice.randi_range(32, 122)
	_press(key)


func _press(event: InputEvent) -> void:
	event.set("pressed", true)
	Input.parse_input_event(event)
	var up: InputEvent = event.duplicate()
	up.set("pressed", false)
	if _dice.randf() < 0.9:
		Input.parse_input_event(up)
	else:  # Some fingers stay on the key for a while.
		get_tree().create_timer(_dice.randf_range(0.2, 2.0)).timeout.connect(func() -> void: Input.parse_input_event(up))


func _at_the_end() -> void:
	_done += 1
	if _dice.randf() < 0.05:
		Game.current.cmd_again.rpc_id(1)
	elif _dice.randf() < 0.3:
		_command(Game.current)
	if _is_host and _phase_time > (16.0 if _matches % 2 == 0 else 5.0):
		_phase_time = -99.0
		NetworkManager.return_to_lobby()
