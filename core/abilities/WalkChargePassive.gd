class_name WalkChargePassive
extends PassiveData
## Walking builds up a charge. With a full charge the next basic attack rams the target.
## The charge lives on the champion: passive_stacks counts the steps, passive_timer the metres of the current step.

@export var metres_for_full_charge: float = 26.0
@export var bonus_damage: float = 20.0
## Share of the target's maximum health. It opens gates too: towers and the nexus take it like everybody else.
@export var target_health_ratio: float = 0.04
@export var slow: float = 0.4
@export var slow_duration: float = 1.0
@export var shield_max_health_ratio: float = 0.08
@export var shield_duration: float = 2.5


func is_charged(caster: Champion) -> bool:
	return caster.passive_stacks >= max_stacks


func on_tick(caster: Champion, delta: float) -> void:
	if caster.passive_stacks >= max_stacks:
		return
	caster.passive_timer += Vector2(caster.velocity.x, caster.velocity.z).length() * delta
	if caster.passive_timer < metres_for_full_charge / float(max_stacks):
		return
	caster.passive_timer = 0.0
	caster.passive_stacks += 1
	if caster.passive_stacks >= max_stacks and Game.current:
		Game.current.play_fx("buff", caster.global_position, {"color": color})


func on_basic_attack(caster: Champion, target: Entity) -> float:
	if caster.passive_stacks < max_stacks:
		return 0.0
	caster.passive_stacks = 0
	caster.passive_timer = 0.0
	caster.apply_status(GameConst.Status.SHIELD, caster.mending(caster.max_health * shield_max_health_ratio), shield_duration, caster, id)
	if Game.current:
		Game.current.play_fx("ram", target.global_position, {"color": color, "dir": AbilityData.aim_direction(caster, target.global_position), "who": caster.sound_name()})
	if not target.is_structure():
		target.apply_status(GameConst.Status.SLOW, slow, slow_duration, caster, id)
	return bonus_damage + target.max_health * target_health_ratio
