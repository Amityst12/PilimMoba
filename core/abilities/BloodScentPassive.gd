class_name BloodScentPassive
extends PassiveData
## He runs faster as long as an enemy hero close by is bleeding or badly hurt, and his basic attacks hurt such a hero more.

@export var reach: float = 11.0
@export var low_health: float = 0.4
@export var haste: float = 0.18
@export var bonus_damage: float = 12.0
@export var bonus_per_level: float = 4.0

const LOOK_EVERY: float = 0.4


func on_tick(caster: Champion, delta: float) -> void:
	caster.passive_timer -= delta
	if caster.passive_timer > 0.0:
		return
	caster.passive_timer = LOOK_EVERY
	for enemy: Champion in Game.current.champions:
		if enemy.team != caster.team and smells(enemy) and enemy.is_targetable_by(caster.team) \
				and caster.planar_distance_to_point(enemy.global_position) <= reach:
			caster.apply_status(GameConst.Status.HASTE, haste, LOOK_EVERY + 0.15, caster, &"blood_scent")
			return


func on_basic_attack(caster: Champion, target: Entity) -> float:
	return bonus_damage + bonus_per_level * float(caster.level) if target is Champion and smells(target) else 0.0


func smells(target: Entity) -> bool:
	return not target.dead and (target.is_bleeding() or target.health_fraction() < low_health)
