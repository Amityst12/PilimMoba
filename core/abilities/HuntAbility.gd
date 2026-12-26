class_name HuntAbility
extends AbilityData
## A companion hunts by herself in a part of the bridge while the hero moves and shoots on. It is over when the time is up,
## when the hero leaves the place, or when he falls. A hero has one hunt at a time: the next one ends the last.

@export_group("Hunt")
@export var radius: float = 8.0
@export var lasts: float = 8.0
## Seconds between two bites.
@export var every: float = 0.9


func _init() -> void:
	targeting = Targeting.POINT


func aim_size() -> float:
	return radius


func execute(caster: Champion, rank: int, target_pos: Vector3, _target: Entity) -> void:
	var game := Game.current
	if game == null:
		return
	for other: Node in game.get_node("World/Effects").get_children():
		if other is HuntEffect and (other as HuntEffect).caster_id == caster.net_id:
			(other as HuntEffect).finish()
	var hunt: HuntEffect = game.spawn_hunt({
		"style": style_id(),
		"pos": game.clamp_to_map(clamp_point(caster, target_pos)),
		"radius": radius,
		"lasts": lasts,
		"every": every,
		"who": caster.net_id,
		"team": caster.team,
		"color": light(),
	})
	if hunt:
		hunt.on_bite = func(prey: Entity) -> void:
			hit_target(caster, prey, rank, compute_damage(caster, rank))
	apply_self_effects(caster, rank)


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	return PackedStringArray(["Lasts [b]%.0fs[/b], one bite every %.1fs. Ends if he leaves the circle." % [lasts, every]])
