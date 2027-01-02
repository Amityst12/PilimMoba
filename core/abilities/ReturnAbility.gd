class_name ReturnAbility
extends AbilityData
## He shakes off whatever holds him and gets back a part of the health he has just lost. Only when something really held him he
## comes back stronger.

## He gets back this share of what he has lost in the last seconds.
@export var share: float = 0.5
@export var seconds: float = 3.0
## Share of damage on top while he is stronger, by rank.
@export var strength: PackedFloat32Array = PackedFloat32Array()
@export var strength_haste: float = 0.25
@export var strength_time: float = 5.0


func _init() -> void:
	targeting = Targeting.NONE
	frees = true


func execute(caster: Champion, rank: int, _target_pos: Vector3, _target: Entity) -> void:
	var was_held: bool = caster.is_held()
	caster.shake_off()
	caster.heal(caster.mending(caster.lost_within(seconds) * share), caster)
	if was_held:
		caster.apply_status(GameConst.Status.STRENGTH, rank_value(strength, rank), strength_time, caster, id)
		caster.apply_status(GameConst.Status.HASTE, strength_haste, strength_time, caster, id)
	Game.current.play_fx("returned", caster.global_position, {"color": light(), "who_id": caster.net_id, "strong": was_held})


func _tooltip_lines(_caster: Champion, rank: int) -> PackedStringArray:
	var lines: PackedStringArray = ["Works while stunned."]
	lines.append("Stronger: [b]%d%%[/b] more damage and %d%% faster for %.0fs." % [
			roundi(rank_value(strength, maxi(rank, 1)) * 100.0), roundi(strength_haste * 100.0), strength_time])
	return lines
