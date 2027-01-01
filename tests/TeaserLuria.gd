extends "res://tests/Teaser.gd"
## Films the short trailer of Luria and his chair. Works like the teaser of Oran:
##   --write-movie <file.avi> --fixed-fps 60 -- --visual-shots=<dir> --shot-list=tease --hero=luria --mode=aram --film
## --take=knife,faith films only these takes.

var _chairs: Array[Node3D] = []


func _takes() -> Array:
	return [["chair", _chair], ["walk", _walk], ["title", _title], ["lone", _lone], ["knife", _knife], ["faith", _faith],
			["stare", _stare], ["rounds", _rounds], ["player", _player], ["finale", _finale]]


func _set_up() -> void:
	for chair: Node3D in _chairs:
		if is_instance_valid(chair):
			chair.queue_free()
	_chairs.clear()
	_body()._chair_gone = 0.0
	Engine.time_scale = 8.0
	await _frames(1.2)
	await super()
	for champion: Champion in _game.champions:
		champion._acquire_timer = INF  # Nobody starts anything by himself.


## The heavy one comes last, he hides everybody else.
func _place_foes(places: Array, yaw: float = WEST) -> void:
	_foes.sort_custom(func(a: Champion, b: Champion) -> bool: return a.data.radius < b.data.radius if "radius" in a.data else a.radius < b.radius)
	for i: int in range(mini(places.size(), _foes.size())):
		_put(_foes[i], places[i], yaw)


func _body() -> LuriaModel:
	return _hero.visual.get_node("Model") as LuriaModel


## A real one, to sit on.
func _stand(at: Vector3, yaw: float, size: float = 1.55) -> Node3D:
	var chair: Node3D = AbilityFx.prop(_game.local_fx_root(), "chair", at)
	chair.scale = Vector3.ONE * size
	chair.rotation.y = yaw
	_chairs.append(chair)
	return chair


## A chair falls out of the sky and stays.
func _fall(at: Vector3, yaw: float, size: float) -> void:
	var chair: Node3D = _stand(at + Vector3(0.0, 11.0, 0.0), yaw, size)
	chair.rotation.x = 0.7
	var tween: Tween = chair.create_tween()
	tween.tween_property(chair, "position:y", 0.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(chair, "rotation:x", 0.0, 0.34)
	tween.tween_callback(func() -> void:
		Fx.snow_puff(_game.local_fx_root(), at + Vector3(0.0, 0.2, 0.0), 12, 3.6, 0.9))
	tween.tween_property(chair, "position:y", 0.28 * size, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(chair, "position:y", 0.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## One white garden chair on a very large bridge.
func _chair() -> void:
	_game.game_time = 515.0
	for friend: Champion in [_hero] + _friends:  # Behind the camera, and out of reach of every tower.
		_put(friend, Vector3(14.0, 0.0, 2.0 * _friends.find(friend)), EAST)
	_stand(Vector3.ZERO, EAST + 0.35)
	await _frames(0.3)
	await _take("chair", 3.0, 32.0, func(t: float) -> Array:
		return [Vector3(6.6 - 1.5 * t, 0.62 + 0.25 * t, 0.9), Vector3(0.0, 0.78, 0.05)])


## The same place. Somebody comes for it.
func _walk() -> void:
	_game.game_time = 515.0
	_body()._chair_gone = 1e6
	_stand(Vector3.ZERO, EAST + 0.35)
	_put(_hero, Vector3(-8.4, 0.0, -0.5), EAST)
	await _frames(0.5)
	_hero.order_move(Vector3(-1.35, 0.0, -0.35))
	await _take("walk", 3.2, 34.0, func(t: float) -> Array:
		return [Vector3(5.4 - 0.4 * t, 0.66 + 0.3 * t, 1.2), Vector3(-0.6, 1.0 + 0.55 * _ease(t), 0.0)])


## Down it comes, right in front of us, and behind it stands his name.
func _title() -> void:
	_game.game_time = 515.0
	_put(_hero, Vector3.ZERO, EAST)
	_rig.yaw_degrees = 270.0
	_rig._apply(Vector3.ZERO)
	await _frames(0.6)
	_at(0.75, func() -> void: _hero.try_cast(0, Vector3(9.0, 0.0, 0.0), -1))
	_at(2.1, func() -> void: _hero.taunt())
	await _take("title", 4.6, 34.0, func(t: float) -> Array:
		return [Vector3(8.6 - 0.9 * _ease(t), 1.2, 1.2), Vector3(0.0, 2.05 - 0.05 * t, 1.5)])


func _lone() -> void:
	_game.game_time = 440.0
	_put(_hero, Vector3(2.6, 0.0, 0.0), WEST)
	_place_foes([Vector3(-1.9, 0.0, 0.0)], EAST)
	await _frames(0.5)
	_at(0.65, func() -> void: _hero.try_cast(0, Vector3(-6.0, 0.0, 0.0), -1))
	_slow(1.00, 0.45)
	_slow(1.7, 0.8)
	await _take("lone", 3.6, 54.0, func(t: float) -> Array:
		return [Vector3(0.9 - 1.5 * t, 1.15 + 0.2 * t, 5.7 - 0.4 * t), Vector3(0.3 - 0.9 * _ease(t), 1.75, 0.0)])


func _knife() -> void:
	_game.game_time = 440.0
	_put(_hero, Vector3(3.6, 0.0, 0.2), WEST)
	_place_foes([Vector3(-1.5, 0.0, 0.0), Vector3(-4.8, 0.0, -1.6)], EAST)
	await _frames(0.5)
	_at(0.42, func() -> void: _hero.try_cast(1, _foes[0].global_position, _foes[0].net_id))
	_slow(0.50, 0.30)
	_slow(1.45, 0.75)
	_at(1.6, func() -> void: _hero.order_attack(_foes[0]))
	await _take("knife", 3.6, 50.0, func(t: float) -> Array:
		var go: float = _ease(clampf(t * 2.2, 0.0, 1.0))
		return [Vector3(1.8 - 2.6 * go, 1.15, 5.7 - 0.5 * t), Vector3(2.2 - 3.0 * go, 1.95, 0.0)])


## Three of them have him where they want him. Then he puts on his tefillin.
func _faith() -> void:
	_game.game_time = 440.0
	_put(_hero, Vector3.ZERO, EAST)
	_place_foes([Vector3(-1.9, 0.0, -1.6), Vector3(0.3, 0.0, -2.4), Vector3(-2.4, 0.0, 0.9)])
	for foe: Champion in _foes.slice(0, 3):
		var yaw: float = atan2(foe.global_position.x, foe.global_position.z)
		foe.visual.rotation.y = yaw
		foe.net_yaw = yaw
	await _frames(0.3)
	_hero.apply_status(GameConst.Status.STUN, 0.0, 6.0, _foes[0])
	_hero.take_damage(4200.0, GameConst.DamageType.TRUE, _foes[0])
	_at(0.95, func() -> void: _hero.try_cast(2, Vector3.ZERO, -1))
	_slow(2.1, 0.5)
	await _take("faith", 4.2, 40.0, func(t: float) -> Array:
		return [Vector3(6.4 - 2.2 * _ease(t), 1.25 + 0.55 * _ease(t), 2.3 - 1.0 * t), Vector3(0.0, 1.75 + 0.2 * _ease(t), 0.1)])


## He stands there and minds his own business. Somebody looks at him.
func _stare() -> void:
	_game.game_time = 515.0
	_put(_hero, Vector3(0.0, 0.0, 0.0), WEST)
	_place_foes([Vector3(5.6, 0.0, 1.75)])
	await _frames(0.5)
	_at(2.55, func() -> void:
		var turn: Tween = _hero.visual.create_tween()
		turn.tween_property(_hero.visual, "rotation:y", EAST, 0.16).set_trans(Tween.TRANS_QUAD)
		_hero.net_yaw = EAST)
	await _take("stare", 4.6, 34.0, func(t: float) -> Array:
		return [Vector3(8.6 - 3.0 * _ease(t), 1.7 + 0.15 * t, 0.2), Vector3(0.0, 1.55 + 0.55 * _ease(t), 0.0)])


func _rounds() -> void:
	_game.game_time = 440.0
	_put(_hero, Vector3(3.6, 0.0, 0.0), WEST)
	_place_foes([Vector3(0.6, 0.0, 0.5), Vector3(-2.0, 0.0, -1.5), Vector3(-4.4, 0.0, -0.3)], EAST)
	await _frames(0.4)
	_at(0.1, func() -> void: _hero.try_cast(3, _foes[0].global_position, _foes[0].net_id))
	_slow(0.2, 0.5)
	_slow(3.0, 0.8)
	await _take("rounds", 4.4, 50.0, func(t: float) -> Array:
		return [Vector3(-0.6 - 2.2 * _ease(minf(t * 1.9, 1.0)), 1.9 + 0.3 * t, 7.0), Vector3(-0.3 - 2.6 * _ease(minf(t * 1.9, 1.0)), 1.5, -0.3)])


## What the player sees: the real camera, the hotbar, everything he has, and the kills.
func _player() -> void:
	_game.game_time = 440.0
	_game.sight.on = true
	Settings.show_fps = false  # The movie writer is slower than the game.
	Settings.hero_line = 1
	ModelLib.apply_line()
	_hero.items = PackedStringArray(["endless_tusk", "night_runner", "black_axe", "blade_of_ruin"])
	_hero.rebuild_perks()
	_hero.gold = 1240.0
	for i: int in range(6):
		for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
			var minion: Minion = _game.spawn_minion(Minion.MinionType.MELEE if i < 3 else Minion.MinionType.CASTER, team)
			_put(minion, Vector3(1.5 + Arena.team_sign(team) * (1.4 if i < 3 else 4.2), 0.0, -7.0 + 1.6 * float(i % 3)), EAST if team == GameConst.TEAM_BLUE else WEST)
			_herd.append(minion)
	_put(_hero, Vector3(-4.2, 0.0, 0.0), EAST)
	_put(_friends[0], Vector3(-3.6, 0.0, 2.8), EAST)
	_put(_friends[1], Vector3(-4.0, 0.0, -2.8), EAST)
	_place_foes([Vector3(0.9, 0.0, 0.2), Vector3(3.6, 0.0, -1.3), Vector3(3.9, 0.0, 1.5)])
	_rig.set_process(true)
	_rig.locked = true
	_rig.edge_pan_enabled = false
	_rig.distance = 24.0
	_rig.target_distance = 24.0
	_rig.camera.make_current()
	_hud.visible = true
	await _frames(1.0)
	for foe: Champion in _foes:
		foe.max_health = 2400.0
		foe.health = 760.0
	for friend: Champion in _friends:
		friend.max_health = 2600.0
		friend.health = 1900.0
	_hero.max_health = 2300.0
	_hero.health = 2100.0
	_at(0.25, func() -> void: _hero.try_cast(1, _foes[0].global_position, _foes[0].net_id))
	_at(0.85, func() -> void: _hero.try_cast(0, _foes[0].global_position, -1))
	_at(1.75, func() -> void:  # They hold him, and he breaks free.
		_hero.take_damage(900.0, GameConst.DamageType.TRUE, _foes[1])
		_hero.apply_status(GameConst.Status.STUN, 0.0, 2.0, _foes[1]))
	_at(2.15, func() -> void: _hero.try_cast(2, Vector3.ZERO, -1))
	_at(2.65, func() -> void: _hero.try_cast(3, _foes[1].global_position, _foes[1].net_id))
	print("FILM %.3f player" % (Engine.get_process_frames() / 60.0))
	await _frames(7.0)
	print("FILM %.3f player end" % (Engine.get_process_frames() / 60.0))
	Settings.hero_line = 0
	ModelLib.apply_line()
	_hud.visible = false


## He dances, and it rains chairs.
func _finale() -> void:
	_game.game_time = 515.0
	_put(_hero, Vector3.ZERO, EAST)
	await _frames(0.6)
	_rig.yaw_degrees = 270.0
	_rig._apply(Vector3.ZERO)
	_hero.taunt()
	var spots: Array = [[0.30, -1.6, -2.5, 1.55], [0.60, -2.2, 2.4, 1.55], [0.90, -4.6, -1.3, 1.7], [1.05, -4.9, 1.6, 1.7], [1.20, 1.2, -3.5, 1.5],
			[1.35, 1.0, 3.6, 1.5], [1.50, -7.0, -3.6, 1.9], [1.60, -7.2, 3.4, 1.9], [1.70, -7.6, 0.0, 1.9]]
	for spot: Array in spots:
		_at(spot[0], _fall.bind(Vector3(spot[1], 0.0, spot[2]), EAST + sin(float(spot[1]) * 7.0) * 0.5, spot[3]))
	_at(2.06, _fall.bind(Vector3(-7.5, 0.0, 0.0), EAST, 7.5))  # The last one.
	await _take("finale", 7.0, 38.0, func(t: float) -> Array:
		var back: float = _ease(minf(t * 1.9, 1.0))
		return [Vector3(7.4 + 5.6 * back + 0.8 * t, 1.1 + 0.6 * back, 0.3), Vector3(0.0, 1.9 + 1.75 * back, 0.3)])
