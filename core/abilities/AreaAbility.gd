class_name AreaAbility
extends AbilityData
## Circular area of effect at the cursor or around the caster, with optional delay and ticks.

enum Center { POINT, SELF }

@export_group("Area")
@export var center: Center = Center.POINT
@export var radius: float = 3.0
## Telegraph time before the first hit.
@export var delay: float = 0.6
@export var ticks: int = 1
@export var tick_interval: float = 0.5
## Part of the damage that every blow after the first deals.
@export var later_part: float = 1.0
## Only the first blow slows or stuns.
@export var effects_once: bool = false
## Something flies from the caster to the place during the delay and shows the own team everything this far around it.
@export var scouts: float = 0.0
## Seconds in which enemy heroes are pulled into the middle. 0 = they stay where they are.
@export var pull: float = 0.0


func _init() -> void:
	targeting = Targeting.POINT


func aim_size() -> float:
	return radius


func around_caster() -> float:
	return radius if center == Center.SELF else 0.0


func execute(caster: Champion, rank: int, target_pos: Vector3, _target: Entity) -> void:
	var game := Game.current
	if game == null:
		return
	var position: Vector3 = caster.flat_position() if center == Center.SELF else clamp_point(caster, target_pos)
	var damage: float = compute_damage(caster, rank)
	var team: int = caster.team
	var data: Dictionary = {
		"style": style_id(),
		"pos": position,
		"radius": radius,
		"delay": delay,
		"ticks": maxi(1, ticks),
		"interval": tick_interval,
		"team": team,
		"color": light(),
	}
	if scouts > 0.0:
		data["from"] = caster.flat_position()
		data["sees"] = scouts
	var area: AreaEffect = game.spawn_area_effect(data)
	if area:
		area.on_tick = func(effect: AreaEffect, index: int) -> void:
			for enemy: Entity in Game.current.find_enemies_in_radius(team, effect.global_position, radius):
				if pull > 0.0 and enemy is Champion and is_instance_valid(caster):
					var out: Vector3 = (enemy.flat_position() - effect.global_position).limit_length(1.0)
					(enemy as Champion).displace(Vector3(effect.global_position.x, 0.0, effect.global_position.z) + Vector3(out.x, 0.0, out.z), pull, caster)
				hit_target(caster, enemy, rank, damage, 1.0 if index == 0 else later_part, index == 0 or not effects_once)
			aid_around(caster, rank, effect.global_position)
	apply_self_effects(caster, rank)


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	var lines: PackedStringArray = []
	if ticks > 1:
		lines.append("Hits %d times over %.1fs, after the first for %d%% of the damage." % [ticks, tick_interval * float(ticks - 1), roundi(later_part * 100.0)])
	if delay > 0.05:
		lines.append("Detonates after %.1fs." % delay)
	return lines
