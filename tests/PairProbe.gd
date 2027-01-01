extends Node
## Two copies of the game on one computer: a host and a player who joins. The one who joins walks through the waves,
## attacks and casts, and measures whether everything it sees moves smoothly.
##   godot --headless --path . -- --host --port=24990 --pair-probe
##   godot --headless --path . -- --join=127.0.0.1 --port=24990 --pair-probe

const DURATION: float = 32.0

var _last: Dictionary = {}
var _speed: Dictionary = {}
var _worst: Dictionary = {}
var _flips: Dictionary = {}
var _where: Dictionary = {}  # Hero and second -> jumps and turns, to find the moment in which something jerks.
var _seen: Dictionary = {"steps": 0, "jumps": 0, "flips": 0, "orders": 0, "walked": 0.0, "elephants": 0, "casts": 0, "swings": 0}


func _ready() -> void:
	set_process(false)
	var host: bool = NetworkManager.launch_options.has("host")
	if host:
		while NetworkManager.players.size() < 2:
			await get_tree().create_timer(0.2).timeout
		for i: int in range(6):
			NetworkManager.request_add_bot(GameConst.TEAM_BLUE if i % 2 == 0 else GameConst.TEAM_RED)
		await get_tree().create_timer(0.5).timeout
		NetworkManager.start_match()
	while Game.current == null or Game.current.phase != Game.Phase.PLAYING or Game.current.local_champion == null:
		await get_tree().create_timer(0.1).timeout
	if host:
		Game.current._wave_number = 2  # The first wave of this match is led by war elephants.
		await get_tree().create_timer(DURATION + 6.0).timeout
	else:
		set_process(true)
		await _play(Game.current)
		set_process(false)
		print("PAIRPROBE ", JSON.stringify(_seen))
		print("PAIRPROBE where ", JSON.stringify(_where))
		print("PAIRPROBE turns ", JSON.stringify(_flips), " jumps ", JSON.stringify(_worst))
	get_tree().quit()


func _play(game: Game) -> void:
	var hero: Champion = game.local_champion
	var home: float = Arena.team_sign(hero.team)
	for slot: int in range(3):
		game.cmd_level_ability.rpc_id(1, slot)
	var left: float = DURATION
	var there: bool = false
	while left > 0.0:
		_seen["orders"] += 1
		var enemy: Entity = null
		for minion: Minion in game.minions:
			if minion.team != hero.team and not minion.dead and hero.planar_distance_to_point(minion.global_position) < 9.0:
				enemy = minion
		if left > DURATION - 9.0:
			game.cmd_move.rpc_id(1, Vector3(home * 4.0, 0.0, 0.0))
		elif enemy != null and _seen["orders"] % 3 == 0:
			game.cmd_attack.rpc_id(1, enemy.net_id)
		elif enemy != null and _seen["orders"] % 3 == 1:
			game.cmd_cast.rpc_id(1, _seen["orders"] / 3 % 3, enemy.global_position, enemy.net_id)
			_seen["casts"] += 1
		else:
			there = not there
			game.cmd_move.rpc_id(1, Vector3(home * (6.0 if there else 0.5), 0.0, 2.0 if there else -2.0))
		await get_tree().create_timer(0.7).timeout
		left -= 0.7
	_seen["swings"] = hero.attack_seq


func _process(delta: float) -> void:
	var game := Game.current
	if game == null or delta <= 0.0 or delta > 0.05:
		_last.clear()
		return
	var elephants: int = 0
	for entity: Entity in game.entities.values():
		if entity.dead or entity.is_structure():
			_last.erase(entity.net_id)
			continue
		if entity is Minion and (entity as Minion).minion_type == Minion.MinionType.SIEGE:
			elephants += 1
		var at: Vector3 = entity.display_position()
		if _last.has(entity.net_id):
			var speed: Vector3 = (at - _last[entity.net_id]) / delta
			var before: Vector3 = _speed.get(entity.net_id, Vector3.ZERO)
			_seen["steps"] += 1
			var kind: String = "hero" if entity is Champion else "minion"
			if entity is Champion and (speed.length() > 22.0 or (speed.length() > 1.5 and before.length() > 1.5 and speed.dot(before) < 0.0)):
				var moment: String = "%s %.1f" % [(entity as Champion).champion_id, game.game_time]
				var sum: Array = _where.get(moment, [0, 0, 0.0, 0.0])
				_where[moment] = [int(sum[0]) + int(speed.length() > 22.0), int(sum[1]) + int(speed.dot(before) < 0.0), snappedf(maxf(sum[2], speed.length()), 0.1), snappedf(entity.net_velocity.length(), 0.1)]
			if speed.length() > 22.0:
				_seen["jumps"] += 1
				_seen["jump_" + kind] = int(_seen.get("jump_" + kind, 0)) + 1
				_worst["%s %d" % [kind, entity.net_id]] = int(_worst.get("%s %d" % [kind, entity.net_id], 0)) + 1
			if speed.length() > 1.5 and before.length() > 1.5 and speed.dot(before) < 0.0:
				_seen["flips"] += 1
				var why: String = kind + (" stops" if entity.net_velocity.length() < 0.5 else " walks")
				_flips[why] = int(_flips.get(why, 0)) + 1
				_flips[why + " m/s"] = snappedf(maxf(float(_flips.get(why + " m/s", 0.0)), minf(speed.length(), before.length())), 0.1)
			if entity == game.local_champion:
				_seen["walked"] = snappedf(float(_seen["walked"]) + (at - _last[entity.net_id]).length(), 0.01)
			_speed[entity.net_id] = speed
		_last[entity.net_id] = at
	_seen["elephants"] = maxi(_seen["elephants"], elephants)
