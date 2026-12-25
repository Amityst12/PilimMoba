extends Node
## Films the gameplay teaser of Oran: short takes with a camera of their own, but with the real abilities and rules of the
## game. Every take prints where it begins and ends in the film (FILM <second> <name>); the cut is made afterwards.
##   --write-movie <file.avi> --fixed-fps 60 -- --visual-shots=<dir> --shot-list=tease --hero=oran --mode=aram --film
## --take=ride,land films only these takes.

const EAST: float = -PI * 0.5  ## Looks along the bridge, towards the red base.
const WEST: float = PI * 0.5

var _game: Game
var _hud: CanvasLayer
var _rig: CameraRig
var _hero: Champion
var _friends: Array[Champion] = []
var _foes: Array[Champion] = []
var _herd: Array[Minion] = []
var _lens := Camera3D.new()
var _glass := CameraAttributesPractical.new()
var _shot: Array = []


func run(game: Game, hud: CanvasLayer, rig: CameraRig) -> void:
	_game = game
	_hud = hud
	_rig = rig
	_hero = game.local_champion
	Music.silent = true  # The music is laid under the finished cut.
	Settings.hero_line = 0
	ModelLib.apply_line()
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	for minion: Minion in game.minions.duplicate():
		minion.queue_free()
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		if champion != _hero:
			(_friends if champion.team == _hero.team else _foes).append(champion)
	_glass.dof_blur_far_enabled = true
	_glass.dof_blur_amount = 0.045
	_lens.attributes = _glass
	game.add_child(_lens)
	var lamp := SpotLight3D.new()  # The friend with the reflector beside the camera.
	lamp.light_color = Color(1.0, 0.93, 0.84)
	lamp.light_energy = 3.2
	lamp.light_specular = 0.3
	lamp.spot_range = 26.0
	lamp.spot_angle = 40.0
	lamp.spot_attenuation = 0.6
	_lens.add_child(lamp)
	lamp.position = Vector3(-0.8, 1.2, 0.0)
	game.pilons.process_mode = Node.PROCESS_MODE_DISABLED
	for pet: Node in game.pilons.get_children():
		if pet is Node3D:
			(pet as Node3D).visible = false
	var wanted: String = String(NetworkManager.launch_options.get("take", ""))
	for take: Array in _takes():
		if wanted == "" or String(take[0]) in wanted.split(","):
			await _set_up()
			await (take[1] as Callable).call()
	Engine.time_scale = 1.0


func _takes() -> Array:
	return [["yard", _yard], ["title", _title], ["wrench", _wrench], ["grow", _grow], ["ram", _ram], ["ride", _ride],
			["land", _land], ["drone", _drone], ["strike", _strike], ["player", _player], ["finale", _finale]]


# --- The tools of the trade ---------------------------------------------------------------------------

func _frames(seconds: float) -> void:
	for i: int in range(roundi(seconds * 60.0)):
		await get_tree().process_frame


## In so many seconds of the film, whatever the clock of the game does.
func _at(seconds: float, action: Callable) -> void:
	await _frames(seconds)
	action.call()


func _slow(seconds: float, speed: float) -> void:
	_at(seconds, func() -> void: Engine.time_scale = speed)


## One take. `eye` gets the share of it that has passed and answers where the camera is and where it looks.
func _take(label: String, seconds: float, fov: float, eye: Callable, soft: float = 1.0) -> void:
	_lens.make_current()
	_lens.fov = fov
	_shot = eye.call(0.0)
	print("FILM %.3f %s" % [Engine.get_process_frames() / 60.0, label])
	var count: int = roundi(seconds * 60.0)
	for i: int in range(count):
		var wish: Array = eye.call(float(i) / float(count))
		for k: int in range(2):
			_shot[k] = (_shot[k] as Vector3).lerp(wish[k], soft)
		_lens.global_position = _shot[0]
		_lens.look_at(_shot[1])
		var away: float = (_shot[0] as Vector3).distance_to(_shot[1])
		_glass.dof_blur_far_distance = away * 1.5 + 1.0
		_glass.dof_blur_far_transition = away * 2.5
		await get_tree().process_frame
	print("FILM %.3f %s end" % [Engine.get_process_frames() / 60.0, label])


func _set_up() -> void:
	Engine.time_scale = 1.0
	_hud.visible = false
	_rig.set_process(false)
	_game.sight.on = false
	for minion: Minion in _herd:
		if is_instance_valid(minion):
			minion.queue_free()
	_herd.clear()
	await _frames(1.6)
	for champion: Champion in _game.champions:
		champion.level = 14
		champion.ability_ranks = PackedInt32Array([5, 3, 3, 3])
		champion.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		champion.skill_points = 0
		champion.player_name = champion.data.display_name
		champion.max_health = 9000.0
		champion.health = 9000.0
		champion.mana = champion.max_mana
		_put(champion, Vector3(-46.0 if champion.team == _hero.team else 46.0, 0.0, 2.0 * _game.champions.find(champion) - 6.0), EAST)
	await _frames(0.3)


func _put(who: Entity, place: Vector3, yaw: float) -> void:
	if who is Champion:
		(who as Champion).order_stop()
		(who as Champion).blink_to(place)
	who.global_position = place
	who.net_position = place
	who.visual.rotation.y = yaw
	who.net_yaw = yaw


func _elephant(place: Vector3, yaw: float, team: int = GameConst.TEAM_BLUE) -> Minion:
	var minion: Minion = _game.spawn_minion(Minion.MinionType.SIEGE, team, place.z, place)
	minion.set_physics_process(false)
	_put(minion, place, yaw)
	_herd.append(minion)
	return minion


func _march() -> void:
	for minion: Minion in _herd:
		minion._waypoint_index = 0
		while minion._waypoint_index < minion.lane_waypoints.size() - 1 and minion.lane_waypoints[minion._waypoint_index].x < minion.global_position.x + 2.0:
			minion._waypoint_index += 1
		minion.set_physics_process(true)


## Rows of elephants on both sides of the way.
func _rows(first: float, last: float, across: float, turned: float) -> void:
	var x: float = first
	while x <= last:
		_elephant(Vector3(x, 0.0, across), turned)
		_elephant(Vector3(x, 0.0, -across), PI - turned)
		x += 3.6


## An elephant that is an airplane crosses the picture.
func _plane(from: Vector3, to: Vector3, seconds: float, size: float = 1.7) -> void:
	var plane: MeshInstance3D = AbilityFx._jumbo(_game.local_fx_root(), from, size)
	plane.look_at(to)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.86, 0.70)
	lamp.light_energy = 5.0
	lamp.omni_range = 9.0
	plane.add_child(lamp)
	lamp.position = Vector3(0.6, -0.6, -2.6)
	var tween: Tween = plane.create_tween()
	tween.tween_property(plane, "position", to, seconds)
	tween.parallel().tween_property(plane, "rotation:z", 0.22, seconds * 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(plane.queue_free)


func _place_foes(places: Array) -> void:
	for i: int in range(mini(places.size(), _foes.size())):
		_put(_foes[i], places[i], WEST)


static func _ease(t: float) -> float:
	return smoothstep(0.0, 1.0, t)


# --- The takes --------------------------------------------------------------------------------------------

## He walks through his elephants, first seen from behind, then from in front.
func _yard() -> void:
	_game.game_time = 515.0
	_rows(-13.0, 16.0, 3.7, 0.35)
	_put(_hero, Vector3(-17.0, 0.0, 0.0), EAST)
	await _frames(0.5)
	_hero.order_move(Vector3(18.0, 0.0, 0.0))
	await _frames(0.4)
	await _take("yard back", 3.0, 36.0, func(t: float) -> Array:
		var at: Vector3 = _hero.visual.global_position
		return [at + Vector3(-6.8 + 0.9 * t, 0.7 + 0.8 * t, 1.6 - 0.7 * t), at + Vector3(4.0, 2.7, 0.0)])
	await _take("yard front", 3.4, 32.0, func(t: float) -> Array:
		var at: Vector3 = _hero.visual.global_position
		return [at + Vector3(8.8 - 1.0 * t, 1.0 + 0.3 * t, -1.1), at + Vector3(0.0, 2.15, 0.2)])


## He waves a plane in, it thunders over him, and the name appears.
func _title() -> void:
	_game.game_time = 515.0
	_rows(-15.0, -3.0, 3.9, -PI * 0.5)
	_put(_hero, Vector3.ZERO, EAST)
	await _frames(0.6)
	var model := _hero.visual.get_node("Model") as RiggedChampionModel
	_at(0.35, func() -> void: model._strike("cleared_for_takeoff", 1.5, 1.5))
	_at(0.25, func() -> void:
		Sfx.play("oran_e", -1.0)
		_plane(Vector3(-30.0, 7.4, 6.0), Vector3(13.0, 2.4, 4.6), 1.5, 2.3))
	await _take("title", 5.4, 34.0, func(t: float) -> Array:
		return [Vector3(8.2 - 0.9 * _ease(t), 1.25, 1.2), Vector3(0.0, 2.15 - 0.1 * t, 1.55)])


func _wrench() -> void:
	_game.game_time = 440.0
	var friend: Champion = _friends[1]
	_put(_hero, Vector3(-6.4, 0.0, 0.0), EAST)
	_put(friend, Vector3(-1.2, 0.0, 0.1), EAST)
	friend.health = friend.max_health * 0.3
	_place_foes([Vector3(2.6, 0.0, 0.1), Vector3(4.4, 0.0, -0.7), Vector3(4.6, 0.0, 1.2)])
	await _frames(0.5)
	_at(0.35, func() -> void: _hero.try_cast(0, Vector3(5.0, 0.0, 0.0), -1))
	_slow(0.5, 0.42)
	_slow(2.6, 1.0)
	await _take("wrench", 3.6, 50.0, func(t: float) -> Array:
		var go: float = _ease(clampf((t - 0.14) / 0.55, 0.0, 1.0))
		return [Vector3(-7.4, 1.5, 6.0).lerp(Vector3(2.4, 1.9, 6.1), go), Vector3(-4.9, 1.8, 0.0).lerp(Vector3(2.2, 1.75, 0.0), go)])


func _grow() -> void:
	_game.game_time = 440.0
	var chosen: Minion = _elephant(Vector3(0.0, 0.0, 0.0), EAST)
	_elephant(Vector3(-4.6, 0.0, -3.4), EAST)
	_elephant(Vector3(-6.4, 0.0, 4.4), EAST)
	_put(_hero, Vector3(-4.8, 0.0, 1.9), EAST)
	await _frames(0.5)
	_at(0.4, func() -> void: _hero.try_cast(1, chosen.global_position, chosen.net_id))
	_slow(0.75, 0.6)
	_at(1.5, func() -> void:
		Engine.time_scale = 1.0
		_march()
		Sfx.play_at("elephant", chosen.global_position))
	await _take("grow", 4.0, 40.0, func(t: float) -> Array:
		return [Vector3(6.6 - 0.4 * t, 0.7, 2.2), Vector3(0.0, 1.9 + 1.0 * _ease(minf(t * 1.6, 1.0)), 0.4)])


## The one he promoted breaks a tower.
func _ram() -> void:
	_game.game_time = 440.0
	var tower: Tower = null
	for structure: Entity in _game.structures:
		if structure is Tower and structure.team == GameConst.TEAM_RED and absf(structure.global_position.x) < 30.0:
			tower = structure
	if tower == null or tower.dead:
		return
	var from: float = tower.global_position.x - 9.5
	var chosen: Minion = _elephant(Vector3(from, 0.0, 0.0), EAST)
	_elephant(Vector3(from - 3.4, 0.0, -2.8), EAST)
	_elephant(Vector3(from - 3.2, 0.0, 3.0), EAST)
	_put(_hero, Vector3(from - 5.5, 0.0, 0.6), EAST)
	await _frames(0.3)
	_hero.try_cast(1, chosen.global_position, chosen.net_id)
	await _frames(0.8)
	tower.health = 260.0
	_march()
	_hero.order_move(Vector3(from + 1.0, 0.0, 2.6))
	var at: Vector3 = tower.global_position
	await _take("ram", 6.0, 44.0, func(t: float) -> Array:
		return [at + Vector3(-9.5, 1.3, -7.6 + 0.8 * t), at + Vector3(-1.8, 3.4, 0.0)])


func _three() -> void:
	_put(_hero, Vector3(-7.4, 0.0, 0.0), EAST)
	_place_foes([Vector3(0.0, 0.0, -1.9), Vector3(3.0, 0.0, -1.0), Vector3(3.3, 0.0, 1.0)])


func _ride() -> void:
	_game.game_time = 440.0
	_three()
	await _frames(0.5)
	_at(0.2, func() -> void: _hero.try_cast(2, Vector3(1.2, 0.0, 0.0), -1))
	_slow(0.3, 0.32)
	await _take("ride", 3.0, 36.0, func(t: float) -> Array:
		var at: Vector3 = _hero.visual.global_position
		return [at + Vector3(6.6, 0.5 + 0.3 * t, 4.4 - 1.2 * t), at + Vector3(0.5, 1.5, 0.0)], 0.5)


func _land() -> void:
	_game.game_time = 440.0
	_three()
	await _frames(0.5)
	_at(0.1, func() -> void: _hero.try_cast(2, Vector3(1.2, 0.0, 0.0), -1))
	_slow(0.92, 0.30)
	_slow(2.1, 0.75)
	await _take("land", 3.8, 54.0, func(t: float) -> Array:
		return [Vector3(0.0 + 0.8 * t, 1.3, 6.1 - 0.3 * t), Vector3(-1.0 + 2.3 * _ease(minf(t * 3.0, 1.0)), 2.3 + 0.3 * _ease(t), 0.0)])


func _night() -> void:
	_game.game_time = 760.0
	_put(_hero, Vector3(-12.0, 0.0, 0.0), EAST)
	_place_foes([Vector3(11.0, 0.0, -1.5), Vector3(12.7, 0.0, 0.5), Vector3(10.7, 0.0, 2.0), Vector3(13.6, 0.0, -1.0)])
	_game.sight.on = true
	await _frames(1.6)


func _drone_there() -> Node3D:
	var mesh: Mesh = AbilityFx.prop_mesh("drone")
	for child: Node in _game.local_fx_root().get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).mesh == mesh:
			return child
	return null


## The camera flies behind the drone, over a bridge that lies in the dark.
func _drone() -> void:
	await _night()
	_at(0.55, func() -> void: _hero.try_cast(3, Vector3(11.8, 0.0, 0.0), -1))
	_slow(0.75, 0.36)
	var last: Array = [_hero.global_position + Vector3(-5.6, 3.6, 2.4), _hero.global_position + Vector3(4.0, 2.4, 0.0)]
	await _take("drone", 4.4, 44.0, func(_t: float) -> Array:
		var drone: Node3D = _drone_there()
		if drone and drone.position.x < 9.5:
			last = [drone.position + Vector3(-7.4, 2.3, 2.6), drone.position + Vector3(4.0, -0.9, 0.0)]
		return last, 0.10)


## The same from the other side: they see it come.
func _strike() -> void:
	await _night()
	_at(0.1, func() -> void: _hero.try_cast(3, Vector3(11.8, 0.0, 0.0), -1))
	_slow(0.75, 0.5)
	_slow(1.95, 0.28)
	_slow(3.0, 0.6)
	await _take("strike", 5.2, 46.0, func(t: float) -> Array:
		return [Vector3(21.4 - 0.8 * t, 2.1 + 0.5 * t, 4.6), Vector3(10.8, 3.1 - 0.5 * _ease(t), 0.0)])


## What the player sees: the real camera, the hotbar, three drones and three kills.
func _player() -> void:
	_game.game_time = 440.0
	_game.sight.on = true
	Settings.hero_line = 1
	ModelLib.apply_line()
	_hero.gain_augment("whole_squadron")
	_hero.items = PackedStringArray(["mercy_lantern", "tea_censer", "archmage_staff", "clear_boots"])
	_hero.rebuild_perks()
	_hero.gold = 1240.0
	for i: int in range(6):
		for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
			var minion: Minion = _game.spawn_minion(Minion.MinionType.MELEE if i < 3 else Minion.MinionType.CASTER, team)
			_put(minion, Vector3(1.5 + Arena.team_sign(team) * (1.4 if i < 3 else 4.2), 0.0, -7.0 + 1.6 * float(i % 3)), EAST if team == GameConst.TEAM_BLUE else WEST)
			_herd.append(minion)
	_put(_hero, Vector3(-6.0, 0.0, 0.0), EAST)
	_put(_friends[0], Vector3(-3.2, 0.0, 2.4), EAST)
	_put(_friends[1], Vector3(-3.6, 0.0, -2.6), EAST)
	_place_foes([Vector3(2.4, 0.0, -1.3), Vector3(3.8, 0.0, 0.4), Vector3(2.2, 0.0, 1.8)])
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
		foe.health = 560.0
	for friend: Champion in _friends:
		friend.max_health = 2600.0
		friend.health = 1900.0
	_hero.max_health = 2300.0
	_hero.health = 2050.0
	_at(0.5, func() -> void: _hero.try_cast(3, Vector3(2.8, 0.0, 0.3), -1))
	_at(1.0, func() -> void: _hero.try_cast(2, Vector3(2.4, 0.0, 0.2), -1))
	print("FILM %.3f player" % (Engine.get_process_frames() / 60.0))
	await _frames(6.5)
	print("FILM %.3f player end" % (Engine.get_process_frames() / 60.0))
	Settings.hero_line = 0
	ModelLib.apply_line()
	_hud.visible = false


## Everybody is there, and three planes come in.
func _finale() -> void:
	_game.game_time = 515.0
	_rows(-15.0, -3.0, 4.6, -PI * 0.5)
	_put(_hero, Vector3.ZERO, EAST)
	_put(_friends[0], Vector3(-2.2, 0.0, 2.3), EAST)
	_put(_friends[1], Vector3(-2.2, 0.0, -2.3), EAST)
	await _frames(0.6)
	_rig.yaw_degrees = 270.0  # A dancer turns to the camera of the player.
	_rig._apply(Vector3.ZERO)
	for dancer: Champion in [_hero, _friends[0], _friends[1]]:
		dancer.taunt()
	_at(0.9, func() -> void:
		Sfx.play("oran_e", -2.0)
		_plane(Vector3(-36.0, 11.0, 0.0), Vector3(20.0, 7.0, 0.0), 1.5)
		_plane(Vector3(-41.0, 11.5, 5.0), Vector3(15.0, 7.5, 5.0), 1.5)
		_plane(Vector3(-41.0, 11.5, -5.0), Vector3(15.0, 7.5, -5.0), 1.5))
	await _take("finale", 6.5, 38.0, func(t: float) -> Array:
		var back: float = _ease(minf(t * 1.9, 1.0))  # The upper half of the picture is left free for the name of the game.
		return [Vector3(8.0 + 6.6 * back + 0.8 * t, 1.3 + 0.7 * back, 0.0), Vector3(0.0, 2.2 + 1.75 * back, 0.0)])
