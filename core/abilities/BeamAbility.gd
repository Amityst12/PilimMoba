class_name BeamAbility
extends AbilityData
## Charges then fires a long rectangular beam in the aimed direction, hitting every enemy in it.

@export_group("Beam")
@export var beam_length: float = 18.0
@export var beam_width: float = 3.0
@export var charge_time: float = 0.6
## Root the caster while charging (commits to the cast).
@export var root_caster: bool = true
## More than one beam at once, spread over so many degrees.
@export var beam_count: int = 1
@export var beam_spread: float = 0.0


func _init() -> void:
	targeting = Targeting.DIRECTION


func aim_size() -> float:
	return beam_width


func aim_reach() -> float:
	return beam_length


func execute(caster: Champion, rank: int, target_pos: Vector3, _target: Entity) -> void:
	var game := Game.current
	if game == null:
		return
	var dir: Vector3 = aim_direction(caster, target_pos)
	var origin: Vector3 = caster.flat_position()
	var damage: float = compute_damage(caster, rank)
	var team: int = caster.team
	if root_caster:
		caster.apply_status(GameConst.Status.ROOT, 0.0, charge_time + 0.15, caster)
	# Nobody is hit by two beams of the same shot.
	var struck: Dictionary = {}
	for i: int in range(maxi(1, beam_count)):
		var turn: float = 0.0 if beam_count < 2 else deg_to_rad(beam_spread) * (float(i) / float(beam_count - 1) - 0.5)
		var way: Vector3 = dir.rotated(Vector3.UP, turn)
		var beam: BeamEffect = game.spawn_beam({
			"style": style_id(),
			"pos": origin,
			"dir": way,
			"length": beam_length,
			"width": beam_width,
			"charge": charge_time,
			"team": team,
			"color": light(),
		})
		if beam:
			beam.on_fire = func(_b: BeamEffect) -> void: _fire(caster, rank, origin, way, team, damage, struck)
	apply_self_effects(caster, rank)


func _fire(caster: Champion, rank: int, origin: Vector3, way: Vector3, team: int, damage: float, struck: Dictionary) -> void:
	for enemy: Entity in Game.current.find_enemies_on_segment(team, origin, origin + way * beam_length, beam_width * 0.5):
		if not struck.has(enemy.net_id):
			struck[enemy.net_id] = true
			hit_target(caster, enemy, rank, damage)
	if friend_reach <= 0.0 or not is_instance_valid(caster):
		return
	for friend: Champion in Game.current.champions:
		var there: Vector3 = friend.flat_position() - origin
		var along: float = there.dot(way)
		if friend.team == team and friend != caster and not friend.dead and along > 0.0 and along < beam_length \
				and there.distance_to(way * along) < friend_reach + friend.radius:
			aid(caster, friend, rank)


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	return PackedStringArray(["Charges for %.1fs, then fires a %d-unit beam." % [charge_time, roundi(beam_length)]])
