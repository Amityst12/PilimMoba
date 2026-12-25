class_name PeanutRain
extends Node3D
## Every few minutes golden peanuts rain on the bridge, right between the two armies. Whoever walks over one gets gold,
## health and mana, so for half a minute there is something to fight for away from the towers. The server decides where
## they fall and who gets them; every screen lets them fall by itself, from the same list.

const FIRST: float = 150.0
const EVERY: float = 200.0   ## Also in a stampede: it is over too soon to stop for a feast every two minutes.
const WARNING: float = 8.0   ## Seconds between the announcement and the first peanut.
const SHOWER: float = 4.0    ## From the first one to the last one.
const LASTS: float = 24.0    ## They lie this long after the last one fell.
const PER_HERO: int = 3
const FEWEST: int = 8
const MOST: int = 24
const REACH: float = 1.8     ## From the middle of the hero.
const GAP: float = 2.6
const SPREAD: float = 12.0   ## Along the bridge, to both sides of the center.
const GOLD: int = 40
const MENDS: float = 0.04    ## Of all health and all mana.
const COLOR := Color(1.0, 0.79, 0.30)

const HEIGHT: float = 17.0
const FALL: float = 0.85     ## Seconds in the air.
const SIZE: float = 1.85

## Game time of the next announcement (server).
var next_at: float = FIRST
## The rain that is on its way or lies on the bridge. No points: there is none.
var center := Vector3.ZERO
var starts_at: float = 0.0
var ends_at: float = 0.0
var points := PackedVector3Array()
var lands := PackedFloat32Array()  ## When each one touches the ground, in game time.
var taken := PackedByteArray()

var _game: Game
var _landed := PackedByteArray()
var _nuts: MultiMeshInstance3D
var _pools: MultiMeshInstance3D
var _beams: MultiMeshInstance3D


func _init(game: Game) -> void:
	_game = game
	name = "PeanutRain"  # The same path on every screen, for the calls over the network.
	if NetworkManager.launch_options.has("no-rain"):
		next_at = INF


func is_coming() -> bool:
	return not points.is_empty() and _game.game_time < starts_at


## Whether this one lies on the ground and nobody has it yet.
func lies(index: int) -> bool:
	return taken[index] == 0 and _game.game_time >= lands[index] and _game.game_time < ends_at


## The closest one on the ground, or Vector3.INF.
func nearest(from: Vector3, reach: float) -> Vector3:
	var best := Vector3.INF
	for i: int in range(points.size()):
		if lies(i):
			var away: float = Vector2(points[i].x - from.x, points[i].z - from.z).length()
			if away < reach:
				reach = away
				best = points[i]
	return best


# --- Server ------------------------------------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server() or _game.phase != Game.Phase.PLAYING or not _game.has_augments():
		return
	if _game.game_time >= next_at / (_game.rush() if next_at == FIRST else 1.0):
		next_at = _game.game_time + EVERY
		begin(_between_the_armies())
	if points.is_empty() or _game.game_time < starts_at:
		return
	for i: int in range(points.size()):
		if lies(i):
			var lucky: Champion = _who_stands_at(points[i])
			if lucky != null:
				_give(lucky, i)


## Announces a rain around this place on the bridge.
func begin(middle: float) -> void:
	var count: int = clampi(_game.champions.size() * PER_HERO, FEWEST, MOST)
	var places: PackedVector3Array = _scatter(middle, count)
	var first: float = _game.game_time + WARNING
	var times := PackedFloat32Array()
	for i: int in range(places.size()):
		times.append(first + SHOWER * float(i / 2) / maxf(1.0, places.size() / 2 - 1.0))  # Both of a pair at once.
	var none := PackedByteArray()
	none.resize(places.size())
	_rpc_coming.rpc(Vector3(middle, 0.0, 0.0), first, first + SHOWER + LASTS, places, times, none)
	_game.announce("Golden peanuts are about to rain!", COLOR, true, "peanuts")
	_game.play_sound_for_all("peanut_rain")


## For somebody who came into the running match.
func tell(peer: int) -> void:
	if not points.is_empty():
		_rpc_coming.rpc_id(peer, center, starts_at, ends_at, points, lands, taken)


## Half way between the first minions of both teams, never inside a base.
func _between_the_armies() -> float:
	var front: Dictionary = {GameConst.TEAM_BLUE: -INF, GameConst.TEAM_RED: -INF}
	for minion: Minion in _game.minions:
		if not minion.dead:
			front[minion.team] = maxf(front[minion.team], -Arena.team_sign(minion.team) * minion.global_position.x)
	if front[GameConst.TEAM_BLUE] == -INF or front[GameConst.TEAM_RED] == -INF:
		return 0.0
	var blue: float = -Arena.team_sign(GameConst.TEAM_BLUE) * front[GameConst.TEAM_BLUE]
	var red: float = -Arena.team_sign(GameConst.TEAM_RED) * front[GameConst.TEAM_RED]
	return clampf((blue + red) * 0.5, -30.0, 30.0)


## Free places in pairs, one the mirror image of the other, so that neither team has the shorter way.
func _scatter(middle: float, count: int) -> PackedVector3Array:
	var found := PackedVector3Array()
	for attempt: int in range(600):
		if found.size() >= count:
			break
		var at := Vector3(middle + randf_range(-SPREAD, SPREAD), 0.0, randf_range(-1.0, 1.0) * (Arena.LANE_HALF_WIDTH - 1.4))
		var mirrored := Vector3(2.0 * middle - at.x, 0.0, -at.z)
		if at.distance_to(mirrored) > GAP and _is_free(at, found) and _is_free(mirrored, found):
			found.append(at)
			found.append(mirrored)
	return found


func _is_free(at: Vector3, others: PackedVector3Array) -> bool:
	for other: Vector3 in others:
		if other.distance_to(at) < GAP:
			return false
	for relic: Node3D in _game.relics:
		if is_instance_valid(relic) and relic.global_position.distance_to(at) < 2.6:
			return false
	var ground: Vector3 = _game.clamp_to_navmesh(at)
	return Vector2(ground.x - at.x, ground.z - at.z).length() < 0.1


func _who_stands_at(place: Vector3) -> Champion:
	var best: Champion = null
	var reach: float = REACH
	for champion: Champion in _game.champions:
		if champion.dead or champion.carried:
			continue
		var away: float = champion.planar_distance_to_point(place)
		if away < reach:
			reach = away
			best = champion
	return best


func _give(champion: Champion, index: int) -> void:
	var gift: int = roundi(GOLD * _game.rush())
	champion.add_gold(gift)
	champion.heal(champion.max_health * MENDS)
	champion.mana = minf(champion.max_mana, champion.mana + champion.max_mana * MENDS)
	champion.did("peanuts")
	_game.gold_text(champion, gift)
	_rpc_taken.rpc(index, champion.net_id)


# --- Every screen ------------------------------------------------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _rpc_coming(middle: Vector3, first: float, last: float, places: PackedVector3Array, times: PackedFloat32Array, gone: PackedByteArray) -> void:
	center = middle
	starts_at = first
	ends_at = last
	points = places
	lands = times
	taken = gone.duplicate()
	_landed = gone.duplicate()
	if Fx.is_headless():
		return
	_build()
	var wait: float = maxf(0.1, first - _game.game_time)
	AbilityFx.ground(_game.local_fx, center, Arena.LANE_HALF_WIDTH - 1.5, AbilityFx.Ground.RUNE, COLOR.darkened(0.62), minf(1.2, wait), wait - 0.6, 1.8, 8.0)


@rpc("authority", "call_local", "reliable")
func _rpc_taken(index: int, champion_id: int) -> void:
	if index >= taken.size():
		return
	taken[index] = 1
	if _nuts == null:
		return
	var at: Vector3 = points[index] + Vector3(0.0, 0.7, 0.0)
	var mine: bool = _game.local_champion != null and _game.local_champion.net_id == champion_id
	Fx.burst(_game.local_fx, at, COLOR, 14, 5.0, 0.5, 0.1, -7.0)
	Fx.star(_game.local_fx, at, COLOR, 1.7, 0.2)
	Sfx.play_at("peanut_take", at, 0.0 if mine else -7.0)


func _process(_delta: float) -> void:
	if points.is_empty():
		return
	var now: float = _game.game_time
	if now >= ends_at or _game.phase == Game.Phase.ENDED:
		_clear()
		return
	if _nuts == null:
		return
	for i: int in range(points.size()):
		var since: float = now - lands[i]  # Below zero: still in the air.
		var size: float = SIZE
		var glow: float = 0.0
		var up: float = 0.0
		var turn := Basis.IDENTITY
		if taken[i] == 1 or since < -FALL:
			size = 0.0
		elif since < 0.0:
			var way: float = 1.0 + since / FALL
			up = 0.4 + HEIGHT * (1.0 - way * way)
			turn = Basis.from_euler(Vector3(since * 11.0 + i, since * 7.0, 0.0))
			glow = way * way
		else:
			if _landed[i] == 0:
				_landed[i] = 1
				_knock(points[i])
			up = 0.4 + 1.1 * absf(sin(since * 6.5)) * exp(-since * 3.0) + 0.08 * sin(since * 2.4)
			turn = Basis(Vector3.UP, since * 1.3 + i * 2.1) * Basis(Vector3.RIGHT, 0.55)
			glow = 1.0
			if ends_at - now < 4.0:  # It is about to be gone.
				size *= 0.6 + 0.4 * absf(cos((ends_at - now) * 5.0))
		_nuts.multimesh.set_instance_transform(i, Transform3D(turn.scaled(Vector3.ONE * maxf(size, 0.0001)), points[i] + Vector3(0.0, up, 0.0)))
		var shine: float = maxf(glow * size / SIZE * (0.92 + 0.08 * sin(now * 3.0 + i)), 0.0001)
		_pools.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(shine, 1.0, shine)), points[i] + Vector3(0.0, 0.07, 0.0)))
		# A ray of light over the ones on the ground, a golden tail behind the ones in the air.
		var ray := Vector3(1.0, shine, 1.0) if since >= 0.0 else Vector3(0.8, 1.5, 0.8)
		_beams.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(ray if size > 0.0 else Vector3.ONE * 0.0001), points[i] + Vector3(0.0, up if since < 0.0 else 0.0, 0.0)))


func _knock(at: Vector3) -> void:
	Fx.burst(_game.local_fx, at + Vector3(0.0, 0.3, 0.0), COLOR, 7, 3.6, 0.35, 0.08, -6.0)
	Fx.snow_puff(_game.local_fx, at, 4, 1.3, 0.35)
	Sfx.play_at("peanut_land", at, -7.0)


func _clear() -> void:
	points = PackedVector3Array()
	lands = PackedFloat32Array()
	taken = PackedByteArray()
	for node: MultiMeshInstance3D in [_nuts, _pools, _beams]:
		if node != null:
			node.queue_free()
	_nuts = null
	_pools = null
	_beams = null


# --- Looks -------------------------------------------------------------------------------------------------------------

func _build() -> void:
	for node: MultiMeshInstance3D in [_nuts, _pools, _beams]:
		if node != null:
			node.queue_free()
	var gold := ModelLib.character_material("armor").duplicate() as ShaderMaterial
	gold.set_shader_parameter("glow", 0.22)  # Easy to find at night as well.
	gold.set_shader_parameter("rim", 1.0)
	gold.set_shader_parameter("rim_color", Color(1.0, 0.86, 0.5))
	_nuts = _many(ModelLib.mesh("fx", "peanut"), gold)
	_nuts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 3.4
	var soft := Fx.soft_material(Color(COLOR, 0.55), true).duplicate() as StandardMaterial3D
	soft.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	_pools = _many(plane, soft)
	_beams = _many(_beam_mesh(), _beam_material())


func _many(mesh: Mesh, material: Material) -> MultiMeshInstance3D:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = points.size()
	node.multimesh.custom_aabb = AABB(center + Vector3(-SPREAD - 3.0, -1.0, -14.0), Vector3(2.0 * SPREAD + 6.0, HEIGHT + 4.0, 28.0))
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i: int in range(points.size()):
		node.multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), points[i]))
	add_child(node)
	return node


## Two upright panes that cross each other: a ray of light over every peanut, from any side.
static func _beam_mesh() -> Mesh:
	var pane := QuadMesh.new()
	pane.size = Vector2(0.9, 4.2)
	pane.center_offset = Vector3(0.0, 2.1, 0.0)
	var tool := SurfaceTool.new()
	tool.append_from(pane, 0, Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO))
	tool.append_from(pane, 0, Transform3D(Basis(Vector3.UP, -PI * 0.25), Vector3.ZERO))
	return tool.commit()


static func _beam_material() -> StandardMaterial3D:
	var image := Image.create_empty(16, 32, false, Image.FORMAT_RGBA8)
	for x: int in range(16):
		for y: int in range(32):
			var side: float = absf((x + 0.5) / 8.0 - 1.0)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(1.0 - side, 1.6) * pow((y + 0.5) / 32.0, 1.2)))
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.disable_fog = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(COLOR, 0.95)
	material.albedo_texture = ImageTexture.create_from_image(image)
	return material
