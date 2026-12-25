class_name ConeAbility
extends BeamAbility
## Takes a breath, then hits every enemy in a fan in front of the caster.

@export_group("Cone")
@export var cone_degrees: float = 70.0


## True if any part of `enemy` stands inside the fan.
static func covers(origin: Vector3, dir: Vector3, degrees: float, length: float, enemy: Entity) -> bool:
	var to := Vector3(enemy.global_position.x - origin.x, 0.0, enemy.global_position.z - origin.z)
	var distance: float = to.length()
	if distance > length + enemy.radius:
		return false
	if distance <= enemy.radius:
		return true
	return to.angle_to(dir) <= deg_to_rad(degrees) * 0.5 + asin(clampf(enemy.radius / distance, 0.0, 1.0))


func execute(caster: Champion, rank: int, target_pos: Vector3, _target: Entity) -> void:
	var game := Game.current
	if game == null:
		return
	var dir: Vector3 = aim_direction(caster, target_pos)
	var origin: Vector3 = caster.flat_position()
	var damage: float = compute_damage(caster, rank)
	var team: int = caster.team
	var shout: BeamEffect = game.spawn_beam({
		"style": style_id(),
		"pos": origin,
		"dir": dir,
		"length": beam_length,
		"width": beam_width,
		"cone": cone_degrees,
		"charge": charge_time,
		"team": team,
		"color": light(),
	})
	if root_caster:
		caster.apply_status(GameConst.Status.ROOT, 0.0, charge_time + 0.15, caster)
	if shout:
		shout.on_fire = func(_b: BeamEffect) -> void:
			for enemy: Entity in Game.current.find_enemies_in_radius(team, origin, beam_length):
				if covers(origin, dir, cone_degrees, beam_length, enemy):
					hit_target(caster, enemy, rank, damage)
	apply_self_effects(caster, rank)


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	return PackedStringArray(["Takes a %.1fs breath, then hits everybody in a %d° cone." % [charge_time, roundi(cone_degrees)]])
