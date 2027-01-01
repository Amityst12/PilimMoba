class_name StrikeAbility
extends AbilityData
## Charges the next basic attack: it comes at once, cannot miss whom it is meant for, and carries the damage and the effects of
## this ability on top of its own.

## The charge is lost after so many seconds without a blow.
@export var lasts: float = 5.0
## Everybody this close to whoever is struck takes a part of the damage, without the effects.
@export var splash_radius: float = 0.0
@export var splash_part: float = 0.0


func _init() -> void:
	targeting = Targeting.NONE


func execute(caster: Champion, rank: int, _target_pos: Vector3, _target: Entity) -> void:
	caster.charge_strike(self, rank)
	apply_self_effects(caster, rank)


## The charged blow lands.
func land(caster: Champion, target: Entity, rank: int, damage: float) -> void:
	var middle: Vector3 = target.flat_position()
	Game.current.play_fx("heavy_blow", middle, {"color": light(), "who": caster.sound_name()})
	hit_target(caster, target, rank, damage)
	if splash_radius > 0.0:
		for enemy: Entity in Game.current.find_enemies_in_radius(caster.team, middle, splash_radius):
			if enemy != target:
				hit_target(caster, enemy, rank, damage, splash_part, false)


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	var lines: PackedStringArray = ["The charge waits for %.0fs." % lasts]
	if splash_radius > 0.0:
		lines.append("Enemies close to the target take %d%% of the damage." % roundi(splash_part * 100.0))
	return lines
