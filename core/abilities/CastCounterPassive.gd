class_name CastCounterPassive
extends PassiveData
## Every N ability casts, applies buffs to the champion (e.g. a burst of movement speed).

@export var casts_required: int = 3
@export var effects: Array[StatusEffectData] = []
## Friends this close get them too.
@export var friend_reach: float = 0.0


func get_max_stacks() -> int:
	return casts_required


func on_ability_cast(caster: Champion, _slot: int) -> void:
	caster.passive_stacks += 1
	if caster.passive_stacks >= casts_required:
		caster.passive_stacks = 0
		for friend: Champion in Game.current.champions:
			if friend == caster or friend.team == caster.team and not friend.dead and caster.planar_distance_to_point(friend.global_position) < friend_reach:
				friend.apply_effects(effects, 1, caster)
				Game.current.play_fx("buff", friend.global_position, {"color": color})
