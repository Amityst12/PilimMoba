class_name ProwlPassive
extends PassiveData
## Walking and shooting raises the quills. When they all stand, the next basic attack hits harder and heals the hero, more the
## more he is missing. Every basic attack takes a small share of the health its target has when healthy. The state lives on the champion: passive_stacks counts the quills, passive_timer the metres of the next one.

@export var metres_per_quill: float = 1.7
@export var quills_per_attack: int = 3
@export var bonus_damage: float = 20.0
@export var bonus_per_level: float = 3.0
## Share of what the target has when it is healthy, so that big ones feel it too: of every basic attack, and of the strong one.
@export var target_health_ratio: float = 0.01
@export var strong_health_ratio: float = 0.04
## The most a strong one takes that way from anybody but a hero, the others in proportion.
@export var share_limit: float = 120.0
@export var health: float = 34.0
@export var health_per_level: float = 5.0
## Share of what he has lost.
@export var missing_ratio: float = 0.12


func is_charged(caster: Champion) -> bool:
	return caster.passive_stacks >= max_stacks


func on_tick(caster: Champion, delta: float) -> void:
	if caster.passive_stacks >= max_stacks:
		return
	caster.passive_timer += Vector2(caster.velocity.x, caster.velocity.z).length() * delta
	while caster.passive_timer >= metres_per_quill:
		caster.passive_timer -= metres_per_quill
		_raise(caster, 1)


func on_basic_attack(caster: Champion, target: Entity) -> float:
	if caster.passive_stacks < max_stacks:
		_raise(caster, quills_per_attack)
		return _share_of(target, target_health_ratio)
	caster.passive_stacks = 0
	caster.passive_timer = 0.0
	var amount: float = health + health_per_level * float(caster.level) + (caster.max_health - caster.health) * missing_ratio
	caster.heal(amount * (1.0 + caster.heal_power), caster)
	if Game.current:
		Game.current.play_fx("aid", caster.global_position, {"color": color, "from": caster.global_position})
	return bonus_damage + bonus_per_level * float(caster.level) + _share_of(target, strong_health_ratio)


func _share_of(target: Entity, ratio: float) -> float:
	if target == null or target.is_structure():
		return 0.0
	var share: float = target.max_health * ratio
	return share if target is Champion else minf(share, share_limit * ratio / strong_health_ratio)


func _raise(caster: Champion, count: int) -> void:
	caster.passive_stacks = mini(max_stacks, caster.passive_stacks + count)
	if caster.passive_stacks >= max_stacks:
		caster.passive_timer = 0.0
