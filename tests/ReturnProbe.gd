extends Node
## Players who come in while a match is running, tried out with several copies of the game on one computer:
##   godot --headless --path . -- --host --port=24991 --return-probe=host
##   godot --headless --path . -- --join=127.0.0.1 --port=24991 --key=<16 letters or more> --return-probe=<role>
## crash: plays for a while, then dies without a word.  back: the same key again, gets the same hero.
## late: a new player, has to stay outside and is told why.  torn: the host cuts the line, the game has to come back on its own.

var _role: String = ""


func _ready() -> void:
	_role = String(NetworkManager.launch_options["return-probe"])
	match _role:
		"host": await _host()
		"crash": await _crash()
		"back": await _look("first")
		"late": await _stay_outside()
		"torn": await _torn()
	get_tree().quit()


func _host() -> void:
	while NetworkManager.players.size() < 3:
		await _wait(0.2)
	for i: int in range(5):
		NetworkManager.request_add_bot(GameConst.TEAM_BLUE if i % 2 == 0 else GameConst.TEAM_RED)
	await _wait(0.5)
	NetworkManager.start_match()
	await _running()
	var game: Game = Game.current
	(game.structures[0] as Entity).die(null)  # Somebody who comes in later has to see the rubble.
	_fire(game)
	print("PROBE host: tower ", game.structures[0].net_id, " is gone")
	await _wait(17.0)
	for id: int in NetworkManager.players.keys():
		if String(NetworkManager.players[id]["name"]) == "Torn":
			print("PROBE host: cuts the line to Torn")
			(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)
	for i: int in range(5):
		await _wait(5.0)
		var rows: PackedStringArray = []
		for champion: Champion in game.champions:
			rows.append("%d %s%s L%d %dg" % [champion.net_id, champion.player_name, " bot" if champion.is_bot else "", champion.level, champion.gold])
		print("PROBE host %.0fs: " % game.game_time, " | ".join(rows))


## There is always something in the air and on the ground, also in the moment somebody comes in.
func _fire(game: Game) -> void:
	while is_instance_valid(game) and game.is_playing():
		game.spawn_projectile({"pos": Vector3(-10.0, 1.0, 0.0), "dir": Vector3.RIGHT, "speed": 10.0, "range": 20.0, "team": GameConst.TEAM_BLUE})
		game.spawn_area_effect({"pos": Vector3(0.0, 0.0, 5.0), "radius": 2.0, "duration": 1.0, "team": GameConst.TEAM_BLUE})
		await _wait(0.4)


func _crash() -> void:
	await _running()
	var hero: Champion = Game.current.local_champion
	await _wait(6.0)
	print("PROBE crash: %s %d %s, level %d, dies now" % [hero.player_name, hero.net_id, hero.champion_id, hero.level])
	OS.kill(OS.get_process_id())


func _torn() -> void:
	await _running()
	var hero: Champion = Game.current.local_champion
	print("PROBE torn: %s %d %s" % [hero.player_name, hero.net_id, hero.champion_id])
	while Game.current != null and NetworkManager.in_match:
		await _wait(0.1)
	print("PROBE torn: the line is cut")
	await _look("again")


## Somebody who was not in this match: no hero, not even the one of a bot, and the menu says why.
func _stay_outside() -> void:
	var told: String = ""
	for i: int in range(150):
		await _wait(0.1)
		var line := (get_tree().current_scene.get("_status") if get_tree().current_scene != null else null) as Label
		if line != null and line.text.begins_with("A match is on"):
			told = line.text
			break
	await _wait(2.0)
	var outside: bool = Game.current == null and NetworkManager.mode == NetworkManager.Mode.NONE and not NetworkManager.in_match
	print("PROBE late: outside %s, the menu says \"%s\"%s" % [outside, told, "" if outside and told != "" else "  <-- FAILED"])


## What somebody sees who comes in while the match is running, and whether the hero obeys.
func _look(when: String) -> void:
	await _running()
	var game: Game = Game.current
	var hero: Champion = game.local_champion
	await _wait(1.0)
	var rubble: int = 0
	for structure: Entity in game.structures:
		rubble += int(structure.dead)
	print("PROBE %s %s: %s %d %s, level %d, gold %d, time %.0f, sees %d heroes %d minions %d buildings (%d gone), names %s" % [_role, when, hero.player_name, hero.net_id,
			hero.champion_id, hero.level, hero.gold, game.game_time, game.champions.size(), game.minions.size(), game.structures.size(), rubble,
			",".join(game.champions.map(func(c: Champion) -> String: return c.player_name))])
	var seen: Array[int] = [0, 0]
	game.projectile_spawner.spawned.connect(func(_node: Node) -> void: seen[0] += 1)
	game.effect_spawner.spawned.connect(func(_node: Node) -> void: seen[1] += 1)
	var from: Vector3 = hero.global_position
	var walked: float = 0.0
	for i: int in range(8):
		game.cmd_move.rpc_id(1, Vector3(Arena.team_sign(hero.team) * (8.0 if i % 2 == 0 else 14.0), 0.0, 0.0))
		await _wait(0.8)
		if not is_instance_valid(hero):
			break
		walked += from.distance_to(hero.global_position)
		from = hero.global_position
	print("PROBE %s %s: walked %.1f m, minions now %d, saw %d shots fly and %d effects%s" % [_role, when, walked, game.minions.size(), seen[0], seen[1],
			"" if seen[0] > 5 and seen[1] > 5 else "  <-- FAILED"])


func _running() -> void:
	while Game.current == null or Game.current.phase != Game.Phase.PLAYING or Game.current.local_champion == null:
		await _wait(0.1)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
