extends "res://tests/Teaser.gd"
## Films the short trailer of Rotem and Aria. Works like the teaser of Oran:
##   --write-movie <file.avi> --fixed-fps 60 -- --visual-shots=<dir> --shot-list=tease --hero=rotem --mode=aram --film
## --take=lemon,hunt films only these takes.


func _takes() -> Array:
	return [["aria", _aria], ["friend", _friend], ["title", _title], ["lemon", _lemon], ["hunt", _hunt], ["roll", _roll],
			["also", _also], ["great", _great], ["player", _player], ["finale", _finale]]


## Nothing of the last take is left lying on the bridge: her balls of fur stay for six seconds.
func _set_up() -> void:
	Engine.time_scale = 8.0
	await _frames(1.2)
	await super()


## A very small rabbit hops along a very large bridge, sits down and looks at us.
func _aria() -> void:
	_game.game_time = 515.0
	for friend: Champion in [_hero] + _friends:  # Behind the camera, and out of reach of every tower.
		_put(friend, Vector3(12.0, 0.0, 2.0 * _friends.find(friend)), EAST)
	var rabbit := Aria.new(1.5)
	_game.local_fx_root().add_child(rabbit)
	rabbit.global_position = Vector3(-6.4, 0.0, -0.9)
	rabbit.follow(Vector3(-6.0, 0.0, -0.9), Vector3.ZERO, 0.016)
	await _frames(0.3)
	var last: Array = [Vector3(-5.4, 0.7, -0.8)]
	await _take("aria", 3.0, 32.0, func(t: float) -> Array:
		var goal := Vector3(-0.6, 0.0, 0.0)
		var step: Vector3 = (goal - rabbit.global_position) * Vector3(1.0, 0.0, 1.0)
		rabbit.follow(rabbit.global_position * Vector3(1.0, 0.0, 1.0) + step.limit_length(0.86), Vector3(4.0, 0.0, -2.6), 1.0 / 60.0)
		last[0] = (last[0] as Vector3).lerp(rabbit.global_position * Vector3(1.0, 0.4, 1.0) + Vector3(0.0, 0.62, 0.0), 0.14)
		return [Vector3(4.6 - 0.6 * t, 0.62, 0.7), last[0]])
	rabbit.queue_free()


## The same place, and somebody with a great many quills walks up behind her.
func _friend() -> void:
	_game.game_time = 515.0
	_put(_hero, Vector3(-9.0, 0.0, 0.0), EAST)
	await _frames(0.5)
	_hero.order_move(Vector3(16.0, 0.0, 0.0))
	await _frames(0.4)
	await _take("friend", 3.2, 34.0, func(t: float) -> Array:
		var at: Vector3 = _hero.visual.global_position
		return [at + Vector3(9.4 - 0.9 * t, 0.62 + 0.5 * t, 1.5), at + Vector3(0.0, 1.55 + 0.35 * _ease(t), 0.45)])


func _title() -> void:
	_game.game_time = 515.0
	_put(_hero, Vector3.ZERO, EAST)
	_rig.yaw_degrees = 270.0
	_rig._apply(Vector3.ZERO)
	await _frames(0.6)
	_at(0.72, func() -> void: _hero.try_cast(0, Vector3(9.0, 0.0, 1.0), -1))  # Into the camera, and out of it comes his name.
	_at(1.5, func() -> void: _hero.taunt())
	await _take("title", 4.6, 34.0, func(t: float) -> Array:
		return [Vector3(8.0 - 0.9 * _ease(t), 1.2, 1.2), Vector3(0.0, 2.12 - 0.05 * t, 1.55)])


## The camera flies beside the quill.
func _lemon() -> void:
	_game.game_time = 440.0
	_put(_hero, Vector3(-6.2, 0.0, 0.0), EAST)
	_place_foes([Vector3(2.8, 0.0, 0.0), Vector3(4.6, 0.0, 1.5), Vector3(5.0, 0.0, -1.4)])
	await _frames(0.5)
	_at(0.3, func() -> void: _hero.try_cast(0, Vector3(6.0, 0.0, 0.0), -1))
	_slow(0.42, 0.34)
	_slow(2.3, 0.8)
	await _take("lemon", 3.6, 46.0, func(t: float) -> Array:
		var go: float = _ease(clampf((t - 0.12) / 0.45, 0.0, 1.0))
		return [Vector3(-4.6, 1.5, 5.6).lerp(Vector3(1.0, 1.7, 5.9), go), Vector3(-5.2, 1.6, 0.0).lerp(Vector3(2.5, 1.75, 0.0), go)])


## She hunts alone, and bites whom he shoots at.
func _hunt() -> void:
	_game.game_time = 440.0
	_put(_hero, Vector3(-4.8, 0.0, 0.2), EAST)
	_place_foes([Vector3(-0.4, 0.0, -0.9), Vector3(2.2, 0.0, -0.2), Vector3(4.6, 0.0, -1.2)])
	await _frames(0.4)
	_hero.try_cast(1, Vector3(0.2, 0.0, -0.6), -1)
	_at(0.5, func() -> void: _hero.order_attack(_foes[0]))
	_at(2.1, func() -> void: _hero.order_attack(_foes[1]))
	await _take("hunt", 5.0, 54.0, func(t: float) -> Array:
		return [Vector3(-1.4 + 2.6 * t, 1.1 + 0.3 * t, 5.7 - 0.5 * t), Vector3(-1.2 + 2.2 * t, 1.5, -0.4)])


## Surrounded, he becomes a ball and leaves them his quills.
func _roll() -> void:
	_game.game_time = 440.0
	_put(_hero, Vector3(-1.6, 0.0, 0.0), EAST)
	_place_foes([Vector3(-3.5, 0.0, -0.7), Vector3(-1.9, 0.0, -2.0), Vector3(-3.3, 0.0, 1.3)])
	for foe: Champion in _foes.slice(0, 3):
		foe.visual.rotation.y = EAST
		foe.net_yaw = EAST
	await _frames(0.4)
	_at(0.35, func() -> void: _hero.try_cast(2, Vector3(3.6, 0.0, 0.0), -1))
	_slow(0.42, 0.34)
	_slow(1.9, 0.9)
	await _take("roll", 3.4, 55.0, func(t: float) -> Array:
		return [Vector3(1.6 + 1.6 * t, 0.9 + 0.2 * t, 5.8), Vector3(-0.9 + 1.6 * _ease(minf(t * 1.8, 1.0)), 1.6, 0.0)])


## He stands there quite alone, and somebody comes from behind him.
func _also() -> void:
	_game.game_time = 515.0
	_put(_hero, Vector3(-2.0, 0.0, 0.0), EAST)
	await _frames(0.5)
	_at(1.0, func() -> void: _hero.try_cast(3, Vector3(16.0, 0.0, 0.0), -1))
	_slow(1.15, 0.42)
	await _take("also", 5.0, 40.0, func(t: float) -> Array:
		var up: float = _ease(clampf((t - 0.18) / 0.3, 0.0, 1.0))
		return [Vector3(6.4 + 0.5 * t, 0.75, 1.9), Vector3(-2.0, 1.5 + 1.0 * up, 0.35)])


## The same from the side of those who are in her way.
func _great() -> void:
	_game.game_time = 440.0
	_put(_hero, Vector3(-9.0, 0.0, 0.0), EAST)
	_place_foes([Vector3(1.0, 0.0, -1.7), Vector3(3.6, 0.0, 0.2), Vector3(1.4, 0.0, 1.5), Vector3(4.6, 0.0, -1.7)])
	await _frames(0.4)
	_at(0.1, func() -> void: _hero.try_cast(3, Vector3(8.0, 0.0, 0.0), -1))
	_slow(0.85, 0.40)
	_slow(3.4, 0.8)
	await _take("great", 5.4, 50.0, func(t: float) -> Array:
		return [Vector3(9.4 - 0.5 * t, 1.25 + 0.8 * t, 4.4), Vector3(0.4 + 0.5 * t, 1.95, 0.0)])


## What the player sees: the real camera, the hotbar, everything he has, and three kills.
func _player() -> void:
	_game.game_time = 440.0
	_game.sight.on = true
	Settings.hero_line = 1
	ModelLib.apply_line()
	_hero.items = PackedStringArray(["storm_bow", "endless_tusk", "berserk_boots", "blade_of_ruin"])
	_hero.rebuild_perks()
	_hero.gold = 1240.0
	for i: int in range(6):
		for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
			var minion: Minion = _game.spawn_minion(Minion.MinionType.MELEE if i < 3 else Minion.MinionType.CASTER, team)
			_put(minion, Vector3(1.5 + Arena.team_sign(team) * (1.4 if i < 3 else 4.2), 0.0, -7.0 + 1.6 * float(i % 3)), EAST if team == GameConst.TEAM_BLUE else WEST)
			_herd.append(minion)
	_put(_hero, Vector3(-5.4, 0.0, 0.0), EAST)
	_put(_friends[0], Vector3(-2.8, 0.0, 2.6), EAST)
	_put(_friends[1], Vector3(-3.0, 0.0, -2.6), EAST)
	_place_foes([Vector3(1.6, 0.0, -1.1), Vector3(2.8, 0.0, 0.4), Vector3(1.2, 0.0, 1.6)])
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
		foe.health = 820.0
	for friend: Champion in _friends:
		friend.max_health = 2600.0
		friend.health = 1900.0
	_hero.max_health = 2100.0
	_hero.health = 1850.0
	_at(0.2, func() -> void: _hero.try_cast(1, Vector3(1.4, 0.0, 0.0), -1))
	_at(0.6, func() -> void: _hero.try_cast(0, Vector3(2.4, 0.0, -0.6), -1))
	_at(1.0, func() -> void: _hero.try_cast(3, Vector3(8.0, 0.0, 0.3), -1))
	_at(1.7, func() -> void: _hero.order_attack(_foes[0]))
	_at(2.4, func() -> void: _hero.order_attack(_foes[2]))
	_at(3.1, func() -> void: _hero.order_attack(_foes[1]))
	print("FILM %.3f player" % (Engine.get_process_frames() / 60.0))
	await _frames(7.0)
	print("FILM %.3f player end" % (Engine.get_process_frames() / 60.0))
	Settings.hero_line = 0
	ModelLib.apply_line()
	_hud.visible = false


## Both of them, and she is in the picture twice: she flies over him and over the camera.
func _finale() -> void:
	_game.game_time = 515.0
	_put(_hero, Vector3.ZERO, EAST)
	await _frames(0.6)
	_rig.yaw_degrees = 270.0
	_rig._apply(Vector3.ZERO)
	_hero.taunt()
	var great := Aria.new(1.0, true)
	_game.local_fx_root().add_child(great)
	great.visible = false
	var clock: Array = [0.0]
	await _take("finale", 7.0, 38.0, func(t: float) -> Array:
		clock[0] += 1.0 / 60.0
		var gone: float = clock[0] - 0.3
		great.fly(Vector3(-25.0 + 17.0 * maxf(gone, 0.0), 3.6, 0.0), Vector3(1.0, 0.0, 0.0), gone, 9.0, 1.0 / 60.0)
		great.visible = gone > -0.25 and gone < 3.0
		var back: float = _ease(minf(t * 1.9, 1.0))
		return [Vector3(7.4 + 5.6 * back + 0.8 * t, 1.1 + 0.6 * back, 0.3), Vector3(0.0, 1.9 + 1.75 * back, 0.3)])
	great.queue_free()