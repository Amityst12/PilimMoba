extends Node
## How the match looks to a guest over a slow connection. The host writes down where two heroes are, the guest where
## it shows them; both use the clock of the same computer. tools/slow_line.py stands in between.
##   host:  --line-probe=<file> --host --port=N        guest: --line-probe=<file> --join=127.0.0.1 --port=M

const WALK: float = 16.0  ## Seconds of walking about.

var _lines: PackedStringArray = []
var _watched: Array[Champion] = []
var _orders: PackedStringArray = []


func _ready() -> void:
	Profile._data = {"counts": {}, "heroes": {}, "cards": {}, "trophies": {}}
	process_priority = 1000  # After every unit has moved.
	process_physics_priority = 1000
	set_process(false)
	set_physics_process(false)
	if NetworkManager.launch_options.has("host"):
		await _host()
	else:
		await _guest()
	var file := FileAccess.open(String(NetworkManager.launch_options["line-probe"]), FileAccess.WRITE)
	file.store_string("\n".join(_lines) + "\n" + "\n".join(_orders) + "\n")
	file.close()
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(what: Callable, seconds: float) -> void:
	while seconds > 0.0 and not what.call():
		await _wait(0.05)
		seconds -= 0.05


func _playing() -> bool:
	return Game.current != null and Game.current.phase == Game.Phase.PLAYING and Game.current.local_champion != null


## First the hero of the guest, then the bot in front of it.
func _watch() -> void:
	var game := Game.current
	_watched = [null, null]
	for champion: Champion in game.champions:
		if champion.owner_peer_id > 1:
			_watched[0] = champion
		elif champion.is_bot:
			_watched[1] = champion


func _note() -> void:
	var line: String = "P %.4f" % Time.get_unix_time_from_system()
	for champion: Champion in _watched:
		var at: Vector3 = champion.global_position
		line += " %.4f %.4f" % [at.x, at.z]
	_lines.append(line)


func _process(_delta: float) -> void:
	_note()


func _physics_process(_delta: float) -> void:
	_note()


func _host() -> void:
	await _until(func() -> bool: return NetworkManager.players.size() >= 2, 40.0)
	NetworkManager.request_add_bot(GameConst.TEAM_RED if NetworkManager.team_count(GameConst.TEAM_RED) == 0 else GameConst.TEAM_BLUE)
	await _wait(1.0)
	NetworkManager.start_match()
	await _until(_playing, 40.0)
	var game := Game.current
	game.rain.next_at = INF
	await _wait(4.0)
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
	_watch()
	_watched[0].blink_to(Vector3(0.0, 0.0, 4.0))
	_watched[1].blink_to(Vector3(0.0, 0.0, -4.0))
	await _wait(1.0)
	set_physics_process(true)
	var end: int = Time.get_ticks_msec() + int((WALK + 3.0) * 1000.0)
	var turn: int = 0
	while Time.get_ticks_msec() < end:
		turn += 1
		_watched[1].order_move(Vector3(6.0 if turn % 2 == 0 else -6.0, 0.0, -5.0 + float(turn % 3)))
		await _wait(0.45 if turn % 5 != 0 else 1.4)
	set_physics_process(false)
	await _wait(3.0)


func _guest() -> void:
	await _until(_playing, 60.0)
	Engine.max_fps = 144
	var game := Game.current
	await _wait(5.6)
	_watch()
	set_process(true)
	var end: int = Time.get_ticks_msec() + int(WALK * 1000.0)
	var turn: int = 0
	while Time.get_ticks_msec() < end:
		turn += 1
		var goal := Vector3(7.0 if turn % 2 == 0 else -7.0, 0.0, 5.0 - float(turn % 3))
		game.cmd_move.rpc_id(1, goal)
		_orders.append("O %.4f %.3f %.3f" % [Time.get_unix_time_from_system(), goal.x, goal.z])
		await _wait(0.4 if turn % 6 != 0 else 1.6)
	set_process(false)
