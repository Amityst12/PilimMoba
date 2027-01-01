class_name StrikeAbility
extends AbilityData
## Charges the next basic attack: it comes at once, cannot miss whom it is meant for, and carries the damage and the effects of
## this ability on top of its own.

## The charge is lost after so many seconds without a blow.
@export var lasts: float = 5.0


func _init() -> void:
	targeting = Targeting.NONE


func execute(caster: Champion, rank: int, _target_pos: Vector3, _target: Entity) -> void:
	caster.charge_strike(self, rank)
	apply_self_effects(caster, rank)


## The charged blow lands.
func land(caster: Champion, target: Entity, rank: int, damage: float) -> void:
	if Game.current:
		Game.current.play_fx("heavy_blow", target.flat_position(), {"color": light(), "who": caster.sound_name()})
	hit_target(caster, target, rank, damage)


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	return PackedStringArray(["The charge waits for %.0fs." % lasts])
