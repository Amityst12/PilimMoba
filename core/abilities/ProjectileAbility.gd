class_name ProjectileAbility
extends AbilityData
## Skillshot that fires one or more projectiles towards the cursor.
## Supports multi-projectile fans (volleys) and piercing projectiles.

@export_group("Projectile")
@export var projectile_count: int = 1
@export var spread_degrees: float = 0.0
@export var projectile_speed: float = 22.0
@export var projectile_width: float = 1.0
## Piercing projectiles continue after hitting a unit.
@export var pierce: bool = false
## Damage multiplier lost per unit already hit by a piercing projectile (0.15 = -15% per hit).
@export var pierce_falloff: float = 0.0
@export var min_pierce_multiplier: float = 0.4
## Part of the damage the shot deals on its way back to the caster. 0 = it does not come back.
@export var way_back: float = 0.0


func _init() -> void:
	targeting = Targeting.DIRECTION


func aim_size() -> float:
	return projectile_width


func execute(caster: Champion, rank: int, target_pos: Vector3, _target: Entity) -> void:
	var game := Game.current
	if game == null:
		return
	var dir: Vector3 = aim_direction(caster, target_pos)
	var damage: float = compute_damage(caster, rank)
	# One shared registry: a volley hits each enemy at most once.
	var hit_registry: Dictionary = {}
	var count: int = maxi(1, projectile_count)
	for i: int in range(count):
		var angle: float = 0.0
		if count > 1:
			angle = deg_to_rad(lerpf(-spread_degrees * 0.5, spread_degrees * 0.5, float(i) / float(count - 1)))
		var shot_dir: Vector3 = dir.rotated(Vector3.UP, angle)
		var shot: Projectile = _shoot(caster, rank, caster.flat_position() + shot_dir * 0.6, shot_dir, cast_range, damage, hit_registry)
		if shot and way_back > 0.0:
			shot.on_end = func(at: Vector3) -> void:
				if is_instance_valid(caster) and Game.current:
					var home: Vector3 = caster.flat_position() - Vector3(at.x, 0.0, at.z)
					if home.length() > 0.5:
						_shoot(caster, rank, Vector3(at.x, 0.0, at.z), home.normalized(), home.length(), damage * way_back, {})
	apply_self_effects(caster, rank)


func _shoot(caster: Champion, rank: int, from: Vector3, dir: Vector3, reach: float, damage: float, registry: Dictionary) -> Projectile:
	var projectile: Projectile = Game.current.spawn_projectile({
		"style": style_id(),
		"pos": from + Vector3(0.0, 1.1, 0.0),
		"dir": dir,
		"speed": projectile_speed,
		"range": reach,
		"radius": projectile_width * 0.5,
		"team": caster.team,
		"color": light(),
	})
	if projectile == null:
		return null
	projectile.hit_ids = registry
	if friend_reach > 0.0:
		projectile.on_friend = func(friend: Champion) -> void:
			if friend != caster and is_instance_valid(caster):
				aid(caster, friend, rank)
	var hits: Array[int] = [0]
	projectile.on_hit = func(_p: Projectile, hit: Entity) -> bool:
		var multiplier: float = maxf(min_pierce_multiplier, 1.0 - pierce_falloff * float(hits[0]))
		hits[0] += 1
		hit_target(caster, hit, rank, damage, multiplier)
		if Game.current:
			Game.current.play_fx("hit", hit.global_position + Vector3(0.0, 1.0, 0.0), {"color": light()})
		return not pierce
	return projectile


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	var lines: PackedStringArray = []
	if projectile_count > 1:
		lines.append("Fires %d projectiles in a %d° cone. Each enemy is hit once." % [projectile_count, roundi(spread_degrees)])
	if pierce:
		lines.append("Pierces through all enemies" + (" (-%d%% per hit)." % roundi(pierce_falloff * 100.0) if pierce_falloff > 0.0 else "."))
	return lines
