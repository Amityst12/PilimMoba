class_name ChairAbility
extends BeamAbility
## A plastic chair comes down on everybody in front of him. Whoever takes it alone takes more.

## Share of the damage on top for somebody who is hit alone.
@export var lone_bonus: float = 0.35


func _fire(caster: Champion, rank: int, origin: Vector3, way: Vector3, team: int, damage: float, struck: Dictionary) -> void:
	var hit: Array[Entity] = []
	for enemy: Entity in Game.current.find_enemies_on_segment(team, origin, origin + way * beam_length, beam_width * 0.5):
		# A chair has no round end: nobody behind the painted mark is hit.
		if not struck.has(enemy.net_id) and (enemy.flat_position() - origin).dot(way) <= beam_length + enemy.radius:
			struck[enemy.net_id] = true
			hit.append(enemy)
	for enemy: Entity in hit:
		hit_target(caster, enemy, rank, damage, 1.0 + (lone_bonus if hit.size() == 1 else 0.0))


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	return PackedStringArray(["Comes down after %.1fs. Somebody hit alone takes [b]%d%%[/b] more." % [charge_time, roundi(lone_bonus * 100.0)]])
