class_name RepairPassive
extends PassiveData
## Every few seconds the most damaged friend nearby is repaired, or the hero himself. Every basic attack makes the next repair
## come a second sooner. The seconds live on the champion: passive_stacks counts them, passive_timer holds the running one.

@export var reach: float = 9.0
@export var health: float = 30.0
@export var health_per_level: float = 6.0
@export var ap_ratio: float = 0.25
## Share of what the friend has lost.
@export var missing_ratio: float = 0.06


func on_tick(caster: Champion, delta: float) -> void:
	if caster.passive_stacks < max_stacks:
		caster.passive_timer += delta
		if caster.passive_timer >= 1.0:
			caster.passive_timer = 0.0
			caster.passive_stacks += 1
		return
	var friend: Champion = most_damaged(caster)
	if friend == null:
		return
	caster.passive_stacks = 0
	caster.passive_timer = 0.0
	var amount: float = health + health_per_level * float(caster.level) + caster.ability_power * ap_ratio + (friend.max_health - friend.health) * missing_ratio
	friend.heal(caster.mending(amount), caster)
	caster.aided(friend, caster.mending(amount))
	Game.current.play_fx("aid", friend.global_position, {"color": color, "from": caster.global_position})


func on_basic_attack(caster: Champion, _target: Entity) -> float:
	caster.passive_stacks = mini(max_stacks, caster.passive_stacks + 1)
	return 0.0


func most_damaged(caster: Champion) -> Champion:
	var found: Champion = null
	for friend: Champion in Game.current.champions:
		if friend.team == caster.team and not friend.dead and friend.health_fraction() < (found.health_fraction() if found else 0.96) \
				and caster.planar_distance_to_point(friend.global_position) <= reach:
			found = friend
	return found
