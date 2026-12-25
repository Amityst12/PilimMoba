extends "res://tests/Teaser.gd"
## Films the trailer of the whole game: the bridge, the armies, every hero with his greatest ability, the cards, the golden
## peanuts, a fight as the player sees it, and all nine heroes together. Works like the teaser of Oran:
##   --write-movie <file.avi> --fixed-fps 60 -- --visual-shots=<dir> --shot-list=trailer --hero=erez --friends=stephen,amit --film
## --take=bridge,erez films only these takes.

## Who does what: slot, where he stands, where he aims, the camera from there to there, what it looks at, and when time slows down.
const STAGE: Dictionary = {
	"erez": [3, -7.0, 2.4, Vector3(-3.4, 1.5, 6.6), Vector3(2.6, 1.7, 6.6), Vector3(-5.0, 1.9, 0.0), Vector3(1.8, 1.9, 0.0), 0.35],
	"stephen": [3, -2.4, 5.0, Vector3(2.0, 1.4, 6.6), Vector3(2.8, 2.0, 7.4), Vector3(-1.4, 2.4, 0.0), Vector3(-1.0, 2.8, 0.0), 0.45],
	"amit": [3, -4.0, 1.6, Vector3(-1.4, 1.5, 6.6), Vector3(0.6, 2.3, 7.6), Vector3(-2.4, 2.0, 0.0), Vector3(-0.8, 2.2, 0.0), 0.45],
	"nissim": [3, -4.6, 1.6, Vector3(-2.2, 1.6, 6.4), Vector3(-0.6, 2.4, 7.4), Vector3(-2.8, 2.0, 0.0), Vector3(-1.6, 2.0, 0.0), 0.45],
	"rogo": [3, -4.4, 1.4, Vector3(1.0, 1.3, 7.0), Vector3(2.4, 1.7, 7.6), Vector3(-2.4, 2.3, 0.0), Vector3(0.4, 2.2, 0.0), 0.40],
	"yakir": [3, -4.4, 1.6, Vector3(-2.0, 1.6, 6.6), Vector3(0.0, 2.5, 7.6), Vector3(-2.6, 2.0, 0.0), Vector3(-1.0, 2.0, 0.0), 0.45],
	"edgy": [3, -1.6, 1.4, Vector3(1.6, 1.5, 7.8), Vector3(3.0, 2.5, 9.2), Vector3(-0.6, 2.3, 0.0), Vector3(-0.2, 2.6, 0.0), 0.45],
	"duckduck": [3, -4.6, 2.0, Vector3(-3.6, 1.6, 7.0), Vector3(-1.8, 2.4, 8.2), Vector3(-2.6, 2.4, 0.0), Vector3(-0.6, 2.7, 0.0), 0.35],
	"oran": [2, -7.4, 1.2, Vector3(1.4, 1.3, 7.4), Vector3(3.2, 1.7, 7.4), Vector3(-2.0, 2.4, 0.0), Vector3(1.3, 3.0, 0.0), 0.82],
}
const TALL: Dictionary = {"duckduck": 1.34, "oran": 1.26, "rogo": 1.22, "amit": 1.08}  ## Whose head would leave the picture.


func _takes() -> Array:
	var out: Array = [["bridge", _bridge], ["armies", _armies], ["cards", _cards], ["rain", _rain], ["fight", _fight], ["all", _all]]
	for id: String in STAGE:
		out.append([id, _greatest.bind(id)])
	return out


func _who(id: String) -> Champion:
	for champion: Champion in _friends + [_hero] + _foes:
		if champion.champion_id == id:
			return champion
	return null


## The whole bridge, from above the blue base down to the lane.
func _bridge() -> void:
	_game.game_time = 515.0
	_rows(-22.0, 22.0, 4.4, 0.35)
	_glass.dof_blur_far_enabled = false
	await _frames(0.6)
	await _take("bridge", 5.6, 48.0, func(t: float) -> Array:
		var go: float = _ease(t)
		return [Vector3(-56.0, 17.0, 13.0).lerp(Vector3(-37.0, 8.6, 3.0), go), Vector3(-14.0, 1.0, 0.0).lerp(Vector3(-2.0, 2.2, 0.0), go)])
	_glass.dof_blur_far_enabled = true


## Both armies walk into each other.
func _armies() -> void:
	_game.game_time = 440.0
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var side: float = Arena.team_sign(team)
		for i: int in range(9):
			var type: int = Minion.MinionType.MELEE if i < 5 else (Minion.MinionType.CASTER if i < 7 else Minion.MinionType.SIEGE)
			var place := Vector3(side * (4.6 + (0.0 if i < 5 else (3.0 if i < 7 else 5.6))), 0.0, -4.4 + 2.2 * float(i) if i < 5 else (-1.8 + 3.6 * float(i - 5) if i < 7 else -2.4 + 4.8 * float(i - 7)))
			var minion: Minion = _game.spawn_minion(type, team, place.z, place)
			_put(minion, place, EAST if team == GameConst.TEAM_BLUE else WEST)
			minion._waypoint_index = 0
			while minion._waypoint_index < minion.lane_waypoints.size() - 1 and minion.lane_waypoints[minion._waypoint_index].x * -side < place.x * -side + 2.0:
				minion._waypoint_index += 1
			_herd.append(minion)
	await _take("armies", 4.6, 46.0, func(t: float) -> Array:
		return [Vector3(-7.8 + 3.6 * t, 1.2 + 1.3 * t, 6.2 + 0.4 * t), Vector3(0.2 + 0.6 * t, 1.5, -0.6)])


## First his face, then the greatest thing he can do.
func _greatest(id: String) -> void:
	var hero: Champion = _who(id)
	if hero == null:
		return
	var plan: Array = STAGE[id]
	_game.game_time = 515.0
	_put(hero, Vector3.ZERO, EAST)
	_rig.yaw_degrees = 270.0
	_rig._apply(Vector3.ZERO)
	await _frames(0.5)
	if not id in ["stephen", "edgy"]:  # Their dances turn away from the camera.
		hero.taunt()
	await _frames(0.35)
	var tall: float = TALL.get(id, 1.0)
	await _take(id + " face", 1.9, 30.0, func(t: float) -> Array:
		return [Vector3(7.4 * tall - 0.7 * t, 1.5, 1.4 * tall), Vector3(0.0, 1.95 * tall, 1.2 * tall)])
	var friends: Array[Champion] = []
	var foes: Array[Champion] = []
	for other: Champion in _game.champions:
		if other != hero:
			(friends if other.team == hero.team else foes).append(other)
	_game.game_time = 440.0
	_put(hero, Vector3(plan[1], 0.0, 0.0), EAST)
	var from: float = plan[2]
	foes.sort_custom(func(a: Champion, b: Champion) -> bool: return TALL.get(a.champion_id, 1.0) > TALL.get(b.champion_id, 1.0))  # The big ones behind.
	var places: Array[Vector3] = [Vector3(from - 0.4, 0.0, -2.4), Vector3(from + 1.8, 0.0, -1.0), Vector3(from + 0.6, 0.0, 0.5), Vector3(from + 3.0, 0.0, 1.3)]
	if id == "oran":
		places = [Vector3(0.0, 0.0, -2.1), Vector3(3.2, 0.0, -1.2), Vector3(3.6, 0.0, 0.8), Vector3(5.0, 0.0, -0.4)]
	for i: int in range(mini(places.size(), foes.size())):
		_put(foes[i], places[i] * Vector3(1.0, 1.0, -1.0), WEST)
	if id == "stephen":
		_put(friends[0], Vector3(-0.6, 0.0, 2.5), EAST)
		_put(friends[1], Vector3(1.5, 0.0, 1.0), EAST)
	await _frames(0.6)
	_at(0.35, func() -> void: hero.try_cast(plan[0], Vector3(from + 0.4, 0.0, 0.0), -1))
	_slow(0.35 + float(plan[7]), 0.45)
	_slow(2.6, 0.9)
	await _take(id + " great", 3.8, 48.0, func(t: float) -> Array:
		var go: float = _ease(t)
		# From the side without grass; the plan is written for the other one.
		return [(plan[3] as Vector3).lerp(plan[4], go) * Vector3(1.0, 1.0, -1.0), (plan[5] as Vector3).lerp(plan[6], _ease(minf(t * 2.2, 1.0)))])
	Engine.time_scale = 1.0


func _player_view(distance: float = 24.0) -> void:
	Settings.hero_line = 1
	ModelLib.apply_line()
	_rig.set_process(true)
	_rig.locked = true
	_rig.edge_pan_enabled = false
	_rig.distance = distance
	_rig.target_distance = distance
	_rig.camera.make_current()
	_hud.visible = true


func _film(label: String, seconds: float) -> void:
	print("FILM %.3f %s" % [Engine.get_process_frames() / 60.0, label])
	await _frames(seconds)
	print("FILM %.3f %s end" % [Engine.get_process_frames() / 60.0, label])
	Settings.hero_line = 0
	ModelLib.apply_line()
	_hud.visible = false


## Three cards come up, and one is taken.
func _cards() -> void:
	_game.game_time = 440.0
	_player_view()
	_hero.blink_to(Arena.fountain_position(_hero.team))
	_hero.has_left_fountain = false
	await _frames(0.8)
	_at(0.15, func() -> void:
		_hero.augment_offer = PackedStringArray(["falling_stars", "report_again" if AugmentDB.AUGMENTS.has("report_again") else "colossus", "black_hole"])
		_hero.augment_rerolls = PackedInt32Array([1, 1, 0]))
	_at(2.4, func() -> void: (_hud as HUD)._augments._choose(1))
	await _film("cards", 3.8)
	_hero.augment_offer = PackedStringArray()


## It rains golden peanuts, and everybody runs.
func _rain() -> void:
	_game.game_time = 440.0
	_game.rain.begin(0.0)
	while _game.game_time < _game.rain.starts_at - 0.3:
		await get_tree().process_frame
	var runners: Array[Champion] = _friends.duplicate()
	runners.append(_hero)
	runners.append_array(_foes)
	for i: int in range(runners.size()):
		var side: float = Arena.team_sign(runners[i].team)
		_put(runners[i], Vector3(side * 9.0, 0.0, 6.0 - 2.2 * float(i % 5)), EAST if side < 0.0 else WEST)
	for i: int in range(runners.size()):
		var goal := Vector3(Arena.team_sign(runners[i].team) * 1.0, 0.0, -4.0 + 2.0 * float(i % 5))
		_at(0.9 + 0.12 * float(i), func() -> void: runners[i].order_move(goal))
	await _take("rain", 5.0, 50.0, func(t: float) -> Array:
		return [Vector3(-5.4 + 1.8 * t, 1.7 + 1.1 * t, -9.8 + 0.8 * t), Vector3(-0.8, 2.9 - 1.0 * t, 0.0)])


## What the player sees: five against five, and a very loud duck.
func _fight() -> void:
	_game.game_time = 440.0
	_game.sight.on = true
	_hero.items = PackedStringArray(["frozen_giant", "titan_plate", "thorn_mail", "clear_boots"])
	_hero.rebuild_perks()
	_hero.gold = 1240.0
	for i: int in range(6):
		for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
			var minion: Minion = _game.spawn_minion(Minion.MinionType.MELEE if i < 3 else Minion.MinionType.CASTER, team)
			_put(minion, Vector3(1.5 + Arena.team_sign(team) * (1.4 if i < 3 else 4.2), 0.0, -7.0 + 1.6 * float(i % 3)), EAST if team == GameConst.TEAM_BLUE else WEST)
			_herd.append(minion)
	_put(_hero, Vector3(-4.4, 0.0, 0.0), EAST)
	var beside: Array = [Vector3(-3.2, 0.0, 2.8), Vector3(-3.6, 0.0, -2.8), Vector3(-7.0, 0.0, 1.6), Vector3(-7.4, 0.0, -1.8)]
	for i: int in range(mini(beside.size(), _friends.size())):
		_put(_friends[i], beside[i], EAST)
	_place_foes([Vector3(1.6, 0.0, -1.5), Vector3(2.8, 0.0, 0.2), Vector3(1.4, 0.0, 1.8), Vector3(4.2, 0.0, -1.0), Vector3(4.0, 0.0, 1.9)])
	_player_view()
	await _frames(1.0)
	for foe: Champion in _foes:
		foe.max_health = 2600.0
		foe.health = 1250.0
	for friend: Champion in _friends:
		friend.max_health = 2900.0
		friend.health = 2300.0
	_hero.max_health = 3900.0
	_hero.health = 3500.0
	_at(0.4, func() -> void: _hero.try_cast(3, Vector3(3.0, 0.0, 0.2), -1))
	for i: int in range(_friends.size()):
		var friend: Champion = _friends[i]
		_at(1.0 + 0.65 * float(i), func() -> void: friend.try_cast(3 if friend.champion_id != "oran" else 2, Vector3(2.4, 0.0, 0.2), -1))
		_at(3.4 + 0.3 * float(i), func() -> void: friend.try_cast(0, Vector3(3.4, 0.0, 0.2), -1))
	for i: int in range(_foes.size()):
		var foe: Champion = _foes[i]
		_at(1.5 + 0.55 * float(i), func() -> void: foe.try_cast(3 if i % 2 else 0, Vector3(-3.4, 0.0, 0.2), -1))
		_at(3.2 + 0.4 * float(i), func() -> void: foe.try_cast(0 if i % 2 else 2, Vector3(-3.0, 0.0, 0.2), -1))
	_at(2.3, func() -> void: _hero.try_cast(0, Vector3(6.0, 0.0, 0.3), -1))
	_at(3.6, func() -> void: _hero.try_cast(2, Vector3(3.0, 0.0, 0.2), -1))
	_at(4.6, func() -> void: _hero.try_cast(0, Vector3(6.0, 0.0, 0.3), -1))
	await _film("fight", 7.4)


## All nine, and three planes over them.
func _all() -> void:
	_game.game_time = 515.0
	_rows(-16.0, -6.0, 6.4, -PI * 0.5)
	var order: Array[String] = ["duckduck", "erez", "oran", "rogo", "stephen", "amit", "nissim", "yakir", "edgy"]
	var spots: Array[Vector3] = [Vector3(0.0, 0.0, 0.0), Vector3(-0.7, 0.0, 2.1), Vector3(-0.7, 0.0, -2.2), Vector3(-1.4, 0.0, 4.2), Vector3(-1.4, 0.0, -4.2),
			Vector3(-2.2, 0.0, 5.9), Vector3(-2.2, 0.0, -5.9), Vector3(-3.0, 0.0, 7.5), Vector3(-3.0, 0.0, -7.5)]
	var posed: Array[Champion] = []
	for i: int in range(order.size()):
		var hero: Champion = _who(order[i])
		if hero:
			_put(hero, spots[i], EAST)
			posed.append(hero)
	await _frames(0.6)
	_rig.yaw_degrees = 270.0
	_rig._apply(Vector3.ZERO)
	for dancer: Champion in posed:
		dancer.set_physics_process(false)  # Otherwise the two teams would hit each other while they dance.
		dancer.taunt()
	_at(0.9, func() -> void:
		Sfx.play("oran_e", -2.0)
		_plane(Vector3(-36.0, 12.0, 0.0), Vector3(20.0, 8.0, 0.0), 1.5)
		_plane(Vector3(-41.0, 12.5, 6.0), Vector3(15.0, 8.5, 6.0), 1.5)
		_plane(Vector3(-41.0, 12.5, -6.0), Vector3(15.0, 8.5, -6.0), 1.5))
	await _take("all", 6.8, 40.0, func(t: float) -> Array:
		var back: float = _ease(minf(t * 1.9, 1.0))
		return [Vector3(8.6 + 7.4 * back + 0.8 * t, 1.5 + 1.1 * back, 0.0), Vector3(-1.0, 2.2 + 1.9 * back, 0.0)])
