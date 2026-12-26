class_name Sight
extends Node
## What each team sees: the surroundings of its heroes, its minions and its buildings. Enemies outside of it have no model,
## no health bar and no place on the map, their shots and effects stay unseen and unheard, and nobody can aim at them.
## Buildings never move, so they are always known. The host works this out for the rules and every screen for its picture,
## each from the places it has. The ground out there lies in the dark, on the screen and on the map.

const HERO: float = 17.0
const BUILDING: float = 15.0
const BASE: float = 14.0
const MINION: float = 12.0
const EDGE: float = 3.5        ## The light fades over the last metres.
const LINGER: float = 1.5      ## Whoever falls still shows the place for a moment.
const SCOUT_STAYS: float = 2.5
const STEP: float = 0.07
const MOST_EYES: int = 40
const AREA := Rect2(-66.0, -26.0, 132.0, 52.0)  ## x and z of the ground the picture shows.
const PICTURE := Vector2i(176, 70)
const COLOR := Color(0.012, 0.022, 0.05)
const DARKNESS: float = 0.72

## Off: everybody sees everything (option --no-fog, and most tests).
var on: bool = true

var _game: Game
var _wait: float = 0.0
var _eyes: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]  # x, z, reach
var _open: Dictionary = {}  # net_id -> how far the light around it has spread, 0 to 1
var _scouts: Array[Dictionary] = []  # Eyes in the air.
var _view: SubViewport
var _mask: ShaderMaterial
var _sheet: MeshInstance3D
var _strength: float = 0.0


func _init(game: Game) -> void:
	_game = game
	name = "Sight"
	var options: Dictionary = NetworkManager.launch_options
	on = options.has("fog") or not (options.has("no-fog") or options.has("visual-shots"))


func _ready() -> void:
	if not Fx.is_headless():
		_build_picture()


## Whether the dark hides anything right now. After the match, and in the film of it, everything is seen.
func is_dark() -> bool:
	return on and _game.phase == Game.Phase.PLAYING and not _game.replay.playing


## Whether this team sees the place. `more`: metres around it, for something bigger than a point.
func lights(team: int, place: Vector3, more: float = 0.0) -> bool:
	if team == GameConst.TEAM_NONE:
		return true
	for eye: Vector3 in _eyes[team]:
		var x: float = eye.x - place.x
		var z: float = eye.y - place.z
		var reach: float = eye.z + more
		if x * x + z * z < reach * reach:
			return true
	return false


## Whether the player at this screen must not notice what happens at this place.
func hides(place: Vector3, more: float = 0.0) -> bool:
	return is_dark() and not lights(_game.local_team(), place, more)


## The same for something long, such as a beam: it is noticed as soon as any part of it is seen.
func hides_line(from: Vector3, to: Vector3) -> bool:
	if not is_dark():
		return false
	var parts: int = maxi(1, ceili(from.distance_to(to) / 3.0))
	for i: int in range(parts + 1):
		if lights(_game.local_team(), from.lerp(to, float(i) / float(parts))):
			return false
	return true


## Whether the player at this screen sees a spell that lies on the ground or crosses it.
func shows_spell(spell: Node3D) -> bool:
	if int(spell.get("team")) == _game.local_team():
		return true
	if spell is BeamEffect:
		var beam := spell as BeamEffect
		return not hides_line(beam.global_position, beam.global_position + beam.direction * beam.length)
	if spell is FlyoverEffect:
		return true  # Long and full of small things: it hides every part of itself (FlyoverLook).
	if spell is HuntEffect:
		return not hides(spell.global_position, (spell as HuntEffect).radius)
	return not hides(spell.global_position, (spell as AreaEffect).radius if spell is AreaEffect else 0.0)


## Whether the player at this screen sees this unit: the one answer for its model, its bar, its stickers and the map.
func shows(entity: Entity) -> bool:
	var team: int = _game.local_team()
	if entity.team == team:
		return true
	if is_dark() and not entity.is_seen_by(team):
		return false
	var champion := entity as Champion
	return champion == null or not champion.is_concealed or _game.has_eyes_in_brush(team, champion.current_brush_idx)


func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = STEP
		look()


## A pair of eyes that flies from one place to another and stays there for a moment.
func scout(team: int, from: Vector3, to: Vector3, seconds: float, reach: float) -> void:
	_scouts.append({"team": team, "from": from, "to": to, "start": _game.game_time, "seconds": maxf(seconds, 0.05), "reach": reach})


func _scouts_of(team: int) -> PackedVector3Array:
	var eyes := PackedVector3Array()
	for one: Dictionary in _scouts.duplicate():
		var gone: float = _game.game_time - float(one["start"])
		var left: float = float(one["seconds"]) + SCOUT_STAYS - gone
		if left <= 0.0:
			_scouts.erase(one)
		elif int(one["team"]) == team:
			var at: Vector3 = (one["from"] as Vector3).lerp(one["to"], clampf(gone / float(one["seconds"]), 0.0, 1.0))
			eyes.append(_eye(at, float(one["reach"]) * smoothstep(0.0, 0.4, minf(gone + 0.1, left))))
	return eyes


## Who sees whom.
func look() -> void:
	if not on or _game.phase != Game.Phase.PLAYING:
		for entity: Entity in _game.entities.values():
			entity.seen_by = Entity.SEEN_BY_ALL
		_show()
		return
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var eyes := PackedVector3Array([_eye(Arena.fountain_position(team), BASE)])
		for entity: Entity in _game.entities.values():
			if entity.team == team and _is_awake(entity):
				eyes.append(_eye(entity.global_position, _reach(entity)))
		eyes.append_array(_scouts_of(team))
		_eyes[team] = eyes
	for entity: Entity in _game.entities.values():
		if entity.is_structure():
			continue
		entity.seen_by = _seen_by(entity)
	# Whoever is hit by a snowball cannot shake off the thrower in the dark.
	for champion: Champion in _game.champions:
		var marked: Entity = _game.get_entity(champion.spell_mark) if champion.spell_mark >= 0 else null
		if marked != null:
			marked.seen_by |= 1 << champion.team
	_show()


func _seen_by(entity: Entity) -> int:
	var seen: int = (1 << GameConst.TEAM_NONE) | (1 << entity.team)
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		if entity.team != team and lights(team, entity.global_position):
			seen |= 1 << team
	return seen


## Somebody new has come: in the dark from the first moment on, not only after the next look around.
func meet(entity: Entity) -> void:
	if entity.is_structure() or not on or _game.phase != Game.Phase.PLAYING or _eyes[GameConst.TEAM_BLUE].is_empty():
		return
	entity.seen_by = _seen_by(entity)
	entity.visible = entity.is_seen_by(_game.local_team())


static func _eye(place: Vector3, reach: float) -> Vector3:
	return Vector3(place.x, place.z, reach)


static func _reach(entity: Entity) -> float:
	if entity is Champion:
		return HERO
	return BUILDING if entity.is_structure() else MINION


func _is_awake(entity: Entity) -> bool:
	return not entity.dead or (entity.mobile and _game.game_time - entity.fell_at < LINGER)


# --- What this screen shows --------------------------------------------------------------------------------------------

## Units, shots and spells in the dark are not drawn. Shots of the film are not touched.
func _show() -> void:
	if _game.replay.playing:
		return
	var team: int = _game.local_team()
	for entity: Entity in _game.entities.values():
		if entity.mobile:
			entity.visible = entity.team == team or entity.is_seen_by(team)
	for shot: Node in _game.get_node("World/Projectiles").get_children():
		if shot is Projectile and not (shot as Projectile).ghost:
			(shot as Projectile).show_body((shot as Projectile).team == team or not hides((shot as Node3D).global_position))
	for spell: Node in _game.get_node("World/Effects").get_children():
		if spell is Node3D and int(spell.get("team")) != team:
			(spell as Node3D).visible = shows_spell(spell as Node3D)


func _process(delta: float) -> void:
	if _view == null:
		return
	var dark: bool = is_dark()
	_strength = move_toward(_strength, DARKNESS if dark else 0.0, delta * 1.5)
	_sheet.visible = _strength > 0.0
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if _strength > 0.0 else SubViewport.UPDATE_DISABLED
	if not dark:
		(_sheet.material_override as ShaderMaterial).set_shader_parameter("strength", _strength)
		return
	var team: int = _game.local_team()
	var eyes := PackedVector3Array([_eye(Arena.fountain_position(team), BASE)])
	eyes.append_array(_scouts_of(team))
	var open: Dictionary = {}
	for group: Array in [_game.champions, _game.structures, _game.minions]:
		for entity: Entity in group:
			if entity.team != team:
				continue
			# A new light spreads, and one that goes out closes in, instead of jumping.
			var wide: float = move_toward(_open.get(entity.net_id, 0.0), 1.0 if _is_awake(entity) else 0.0, delta * 2.2)
			open[entity.net_id] = wide
			if wide > 0.0 and eyes.size() < MOST_EYES:
				eyes.append(_eye(entity.display_position(), _reach(entity) * smoothstep(0.0, 1.0, wide)))
	_open = open
	var count: int = eyes.size()
	eyes.resize(MOST_EYES)
	_mask.set_shader_parameter("eyes", eyes)
	_mask.set_shader_parameter("count", count)
	(_sheet.material_override as ShaderMaterial).set_shader_parameter("strength", _strength)


## How dark it is everywhere, drawn small: the screen and the map both use it.
func picture() -> Texture2D:
	return _view.get_texture() if _view != null and is_dark() else null


func _build_picture() -> void:
	_view = SubViewport.new()
	_view.size = PICTURE
	_view.disable_3d = true
	_view.transparent_bg = true
	add_child(_view)
	_mask = ShaderMaterial.new()
	_mask.shader = load("res://assets/shaders/sight_mask.gdshader")
	_mask.set_shader_parameter("area", Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y))
	_mask.set_shader_parameter("edge", EDGE)
	var paper := ColorRect.new()
	paper.size = Vector2(PICTURE)
	paper.material = _mask
	_view.add_child(paper)
	# A sheet in front of the camera lays the dark over everything solid. Light and magic are drawn on top of it.
	_sheet = MeshInstance3D.new()
	_sheet.mesh = QuadMesh.new()
	_sheet.custom_aabb = AABB(Vector3(-200.0, -100.0, -200.0), Vector3(400.0, 200.0, 400.0))
	_sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sheet.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var veil := ShaderMaterial.new()
	veil.shader = load("res://assets/shaders/sight_veil.gdshader")
	veil.render_priority = -100
	veil.set_shader_parameter("area", Vector4(AREA.position.x, AREA.position.y, AREA.size.x, AREA.size.y))
	veil.set_shader_parameter("sight_tex", _view.get_texture())
	veil.set_shader_parameter("color", COLOR)
	_sheet.material_override = veil
	add_child(_sheet)
