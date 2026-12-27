class_name Minion
extends Entity
## Lane minion. Marches along its lane, fights enemy minions first, answers calls for help
## when an enemy champion attacks an allied champion, and sieges structures.

enum MinionType { MELEE, CASTER, SIEGE }

const ACQUIRE_RANGE: float = 7.0
const LEASH_RANGE: float = 11.0
const HELP_DURATION: float = 3.0
const GROWN: float = 1.45    ## So much bigger is a promoted elephant.
const RAM_BONUS: float = 2.6   ## The war elephant breaks towers.

# Replicated (spawn)
var minion_type: int = MinionType.MELEE
var _has_trumpeted: bool = false  ## A war elephant trumpets when it goes into its first fight.
var wave: int = 0

# Server
var gold_value: int = 20
var xp_value: float = 50.0
var lane_waypoints: PackedVector3Array = PackedVector3Array()
var death_time: float = -1.0

## Its place across the bridge, kept while marching.
var lane_offset: float = 0.0

var _waypoint_index: int = 0
var _target_id: int = -1
var _help_target_id: int = -1
var _help_until: float = 0.0
var _reevaluate_timer: float = 0.0
var _repath_timer: float = 0.0
var _desired_velocity: Vector3 = Vector3.ZERO
var promoted: bool = false  ## Known to the server; everybody else reads the flag.
var _model: MinionModel
var _has_ring: bool = false

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D


func _ready() -> void:
	_configure_stats()
	nav_agent.radius = radius + 0.1
	nav_agent.max_speed = base_move_speed + 1.0
	nav_agent.avoidance_enabled = false  # Crowd keeps the units apart.
	super._ready()
	_build_model()


func get_kind() -> Kind:
	return Kind.MINION


func get_display_name() -> String:
	return ["Melee Minion", "Caster Minion", "War Elephant"][minion_type]


func _configure_stats() -> void:
	var scale_steps: float = float(wave)
	if minion_type == MinionType.CASTER:
		max_health = 290.0 + 11.0 * scale_steps
		attack_damage = 24.0 + 1.2 * scale_steps
		base_attack_speed = 0.75
		attack_range = 5.8
		armor = 0.0
		magic_resist = 0.0
		radius = 0.46
		body = 0.62
		attack_projectile_style = &"caster_minion"
		attack_projectile_speed = 16.0
		attack_windup_ratio = 0.35
		gold_value = 16
		xp_value = 27.0
		bar_height = 1.7
	elif minion_type == MinionType.SIEGE:
		max_health = 1000.0 + 55.0 * scale_steps
		attack_damage = 42.0 + 2.2 * scale_steps
		base_attack_speed = 0.6
		attack_range = 1.6  # Far enough that two of them cross tusks and not heads.
		armor = 20.0
		magic_resist = 10.0
		radius = 0.95
		body = 1.1
		attack_projectile_style = &""
		attack_windup_ratio = 0.3
		gold_value = 60
		xp_value = 84.0
		bar_height = 2.9
	else:
		max_health = 450.0 + 20.0 * scale_steps
		attack_damage = 13.0 + 0.8 * scale_steps
		base_attack_speed = 1.1
		attack_range = 0.5
		armor = 12.0
		magic_resist = 0.0
		radius = 0.52
		body = 0.66
		attack_projectile_style = &""
		attack_windup_ratio = 0.3
		gold_value = 22
		xp_value = 50.0
		bar_height = 1.8
	base_move_speed = 4.0
	health = max_health


## An order from above: this elephant is bigger and stronger for the rest of its life.
func promote(part: float) -> void:
	if promoted or dead or not multiplayer.is_server():
		return
	promoted = true
	health += max_health * part
	max_health *= 1.0 + part
	attack_damage *= 1.0 + part


func _extra_status_flags() -> int:
	return super._extra_status_flags() | (GameConst.FLAG_PROMOTED if promoted else 0)


func _process(delta: float) -> void:
	super._process(delta)
	if _model and status_flags & GameConst.FLAG_PROMOTED:
		if not _has_ring:
			_has_ring = true
			bar_height *= 1.4
			Fx.ground_decal(visual, 1.05 if minion_type == MinionType.SIEGE else 0.8, Fx.SHAPE_RING, Color(1.0, 0.78, 0.30, 0.85))
			PerkFx.rising(visual, Color(1.0, 0.78, 0.30), 12, 0.13)
		_model.scale = _model.scale.move_toward(Vector3.ONE * GROWN, delta * 1.1)


func _build_model() -> void:
	if visual == null:
		return
	_model = MinionModel.build(minion_type, team)
	visual.add_child(_model)
	IceMirror.reflect(_model)


func sound_name() -> String:
	return "elephant" if minion_type == MinionType.SIEGE else "minion"


func _play_attack_animation() -> void:
	super._play_attack_animation()
	if minion_type == MinionType.SIEGE and not _has_trumpeted:
		_has_trumpeted = true
		Sfx.play_at("elephant_call", global_position, -5.0)
	if _model:
		_model.trigger_attack(get_windup())


## Called by an allied champion's attacker detection: enemy champion hit our champion nearby.
func call_for_help(attacker: Entity, now: float) -> void:
	if dead or attacker == null or attacker.team == team:
		return
	var current: Entity = Game.current.get_entity(_target_id)
	# Minions already fighting a champion keep their target.
	if current and current is Champion and current.is_targetable_by(team):
		return
	_help_target_id = attacker.net_id
	_help_until = now + HELP_DURATION
	_reevaluate_timer = 0.0


func deliver_attack(target: Entity) -> void:
	var usual: float = attack_damage
	if minion_type == MinionType.SIEGE and target.is_structure():
		attack_damage *= RAM_BONUS
	super.deliver_attack(target)
	attack_damage = usual


func _server_tick(delta: float, now: float) -> void:
	process_attack_windup(now)
	_reevaluate_timer -= delta
	var target: Entity = Game.current.get_entity(_target_id)
	if _reevaluate_timer <= 0.0 or target == null or not target.is_targetable_by(team):
		_reevaluate_timer = 0.25
		target = _pick_target(now)
		_target_id = target.net_id if target else -1

	_desired_velocity = Vector3.ZERO
	if statuses.stunned:
		_apply_desired_velocity()
		return
	if target:
		if in_attack_range(target):
			face_point(target.global_position)
			if can_start_attack(now):
				begin_attack(target, now)
		elif not is_winding_up():
			_repath_timer -= delta
			if _repath_timer <= 0.0:
				_repath_timer = 0.3
				head_for(_place_at(target))
			_steer_along_path()
	else:
		_follow_lane()
	_apply_desired_velocity()


## Where to stand to strike the target. Melee minions close in around it, each from its own side.
func _place_at(target: Entity) -> Vector3:
	var centre: Vector3 = target.flat_position()
	if minion_type == MinionType.CASTER:
		return centre
	var reach: float = radius + target.radius + attack_range * 0.5
	var from: Vector3 = flat_position() - centre
	var angle: float = atan2(from.z, from.x)
	var step: float = 2.0 * asin(clampf(body / maxf(reach, body + 0.01), 0.0, 1.0))
	for side: int in [0, 1, -1, 2, -2]:
		var turn: float = angle + step * float(side)
		var place: Vector3 = centre + Vector3(cos(turn), 0.0, sin(turn)) * reach
		if _is_free(place):
			return place
	return centre


func _is_free(place: Vector3) -> bool:
	var mine: float = planar_distance_to_point(place)
	for other: Minion in Game.current.minions:
		if other == self or other.dead or other.team != team or other.minion_type == MinionType.CASTER:
			continue
		var theirs: float = other.planar_distance_to_point(place)
		if theirs < body and theirs < mine:
			return false
	return true


## Friends who already strike this target up close.
func _crowd_at(target: Entity) -> int:
	var count: int = 0
	for other: Minion in Game.current.minions:
		if other != self and other.team == team and not other.dead and other.minion_type == minion_type and other._target_id == target.net_id:
			count += 1
	return count


func _pick_target(now: float) -> Entity:
	var game := Game.current
	if _help_target_id >= 0 and now < _help_until:
		var helper_target: Entity = game.get_entity(_help_target_id)
		if helper_target and helper_target.is_targetable_by(team) and edge_distance_to(helper_target) < LEASH_RANGE:
			return helper_target
	_help_target_id = -1
	var current: Entity = game.get_entity(_target_id)
	if current and current.is_targetable_by(team) and edge_distance_to(current) < ACQUIRE_RANGE + 1.5:
		# Keep attacking, but always switch from structures / champions to minions when they arrive.
		if current is Minion:
			# On the way there a better match may come into sight; once the blows fall, it stays.
			return current if in_attack_range(current) else _closest_enemy(ACQUIRE_RANGE + 1.5, Kind.MINION)
		var closest_minion: Entity = _closest_enemy(ACQUIRE_RANGE, Kind.MINION)
		return closest_minion if closest_minion else current
	var minion: Entity = _closest_enemy(ACQUIRE_RANGE, Kind.MINION)
	if minion:
		return minion
	var champion: Entity = _closest_enemy(ACQUIRE_RANGE, Kind.CHAMPION)
	if champion:
		return champion
	return _closest_structure(ACQUIRE_RANGE + 2.0)


func _closest_enemy(search_range: float, kind: Kind) -> Entity:
	var best: Entity = null
	var best_distance: float = INF
	var list: Array = Game.current.minions if kind == Kind.MINION else Game.current.champions
	for entity: Entity in list:
		if not entity.is_targetable_by(team):
			continue
		var d: float = edge_distance_to(entity)
		if d >= search_range:
			continue
		if kind == Kind.MINION:
			# Prefer the one straight ahead that nobody has taken yet, so the lines meet along their whole width.
			d += 0.8 * absf(entity.global_position.z - global_position.z) + 1.6 * float(_crowd_at(entity))
			if entity.net_id == _target_id:
				d -= 0.8  # Not back and forth between two that are equally good.
		if d < best_distance:
			best_distance = d
			best = entity
	return best


func _closest_structure(search_range: float) -> Entity:
	var best: Entity = null
	var best_distance: float = INF
	for entity: Entity in Game.current.structures:
		if not entity.is_targetable_by(team):
			continue
		var d: float = edge_distance_to(entity)
		if d < search_range and d < best_distance:
			best_distance = d
			best = entity
	return best


func _follow_lane() -> void:
	if lane_waypoints.is_empty():
		return
	_waypoint_index = clampi(_waypoint_index, 0, lane_waypoints.size() - 1)
	var beside := Vector3(0.0, 0.0, lane_offset)
	var waypoint: Vector3 = lane_waypoints[_waypoint_index] + beside
	if planar_distance_to_point(waypoint) < 2.5 and _waypoint_index < lane_waypoints.size() - 1:
		_waypoint_index += 1
		waypoint = lane_waypoints[_waypoint_index] + beside
	if _goal.distance_squared_to(waypoint) > 0.25:
		head_for(waypoint)
	_steer_along_path()


func _steer_along_path() -> void:
	if statuses.rooted:
		return
	var next: Vector3 = _next_step(get_physics_process_delta_time(), 0.1)
	if next == Vector3.INF:
		return
	var offset := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	if offset.length_squared() > 0.0001:
		_desired_velocity = offset.normalized() * get_move_speed()


func _apply_desired_velocity() -> void:
	if nav_agent.avoidance_enabled:
		nav_agent.velocity = _desired_velocity
	else:
		_on_velocity_computed(_desired_velocity)


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	if not multiplayer.is_server() or dead or Game.current == null or not Game.current.is_playing():
		return
	velocity = Vector3(safe_velocity.x, 0.0, safe_velocity.z)
	if velocity.length_squared() > 0.01:
		move_and_slide()
		global_position.y = 0.0
		if not is_winding_up():
			turn_towards_direction(velocity, get_physics_process_delta_time(), 10.0)
	net_position = global_position
	net_tick = Engine.get_physics_frames()
	net_velocity = velocity


func _on_death(_killer: Entity) -> void:
	collision_layer = 0
	nav_agent.avoidance_enabled = false
	death_time = Game.current.game_time if Game.current else 0.0
