class_name OrderAbility
extends AbilityData
## Strengthens one friend: the hero closest to the pointer, else an elephant of the lane, else the caster.
## The shield and the healing are those of the friends' group, and friend_reach says how far from the pointer the friend may stand.

@export_group("Order")
## What the chosen hero gets besides.
@export var friend_effects: Array[StatusEffectData] = []
## An elephant of the lane grows by this part, in health and in damage, for the rest of its life. Empty = heroes only.
@export var promotion: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	targeting = Targeting.POINT


func execute(caster: Champion, rank: int, target_pos: Vector3, _target: Entity) -> void:
	var game := Game.current
	if game == null:
		return
	var chosen: Entity = choose(caster, clamp_point(caster, target_pos))
	apply_self_effects(caster, rank)
	if chosen is Minion:
		(chosen as Minion).promote(rank_value(promotion, rank))
		game.play_fx("promote", chosen.global_position, {"color": light(), "radius": chosen.radius})
		return
	var friend := chosen as Champion
	aid(caster, friend, rank)
	friend.apply_effects(friend_effects, rank, caster)
	game.play_fx("buff", friend.global_position, {"color": light()})


func choose(caster: Champion, at: Vector3) -> Entity:
	var chosen: Entity = null
	var closest: float = friend_reach
	for friend: Champion in Game.current.champions:
		var away: float = friend.planar_distance_to_point(at) - friend.radius
		if friend != caster and friend.team == caster.team and not friend.dead and away <= closest:
			closest = away
			chosen = friend
	if chosen == null and not promotion.is_empty() and caster.planar_distance_to_point(at) > caster.radius:
		for minion: Minion in Game.current.minions:
			var away: float = minion.planar_distance_to_point(at) - minion.radius
			if minion.team == caster.team and not minion.dead and not minion.promoted and away <= closest:
				closest = away
				chosen = minion
	return chosen if chosen else caster


func _tooltip_lines(_caster: Champion, rank: int) -> PackedStringArray:
	var lines: PackedStringArray = []
	for effect: StatusEffectData in friend_effects:
		if effect.kind == GameConst.Status.HASTE or effect.kind == GameConst.Status.ATTACK_SPEED:
			lines.append("%s: [b]+%d%%[/b] for %.1fs" % ["Speed" if effect.kind == GameConst.Status.HASTE else "Attack speed", roundi(effect.get_value(rank) * 100.0), effect.duration])
	if not promotion.is_empty():
		lines.append("A promoted elephant: [b]+%d%%[/b] health and damage" % roundi(rank_value(promotion, rank) * 100.0))
	return lines
