class_name Crowd
extends RefCounted
## Soft bodies. Units make room for each other instead of standing inside one another or getting stuck:
## a crowd of minions opens up in front of a walking hero, two heroes walk around each other, and whoever walks gives
## way to whoever stands. Dashes and leaps pass through, and the crowd opens up where they land.
##
## Runs on the server once per physics tick. It only fills in `Entity.push`; every unit then moves itself.

const STIFFNESS: float = 9.0   ## Speed of the push for every metre that two bodies overlap.
const TOP_SPEED: float = 6.5
const SLACK: float = 0.03      ## Touching is fine; without this a tight crowd would never come to rest.
const SIGHT: float = 2.0       ## How far ahead of a walking hero the way is cleared.
const WIDEST: float = 4.2


static func settle(units: Array[Entity]) -> void:
	var row := PackedVector3Array()
	var bodies := PackedFloat32Array()
	var heroes := PackedByteArray()
	for i: int in range(units.size()):
		var unit: Entity = units[i]
		unit.push = Vector3.ZERO
		var at: Vector3 = unit.global_position
		row.append(Vector3(at.x, at.z, float(i)))
		bodies.append(unit.body)
		heroes.append(1 if unit.get_kind() == Entity.Kind.CHAMPION else 0)
	row.sort()  # By x, so that every unit only meets its neighbours.
	var count: int = row.size()
	for i: int in range(count):
		var here: Vector3 = row[i]
		var m: int = int(here.z)
		for j: int in range(i + 1, count):
			var there: Vector3 = row[j]
			var dx: float = here.x - there.x
			if dx < -WIDEST:
				break
			var n: int = int(there.z)
			var dz: float = here.y - there.y
			var room: float = bodies[m] + bodies[n]
			var notice: float = room + (SIGHT if heroes[m] + heroes[n] > 0 else 0.0)
			var squared: float = dx * dx + dz * dz
			if squared < notice * notice:
				_part(units[m], units[n], heroes[m] == 1, heroes[n] == 1, Vector3(dx, 0.0, dz), sqrt(squared), room)
	for unit: Entity in units:
		unit.push = unit.push.limit_length(TOP_SPEED)


static func _part(a: Entity, b: Entity, a_hero: bool, b_hero: bool, offset: Vector3, distance: float, room: float) -> void:
	var away: Vector3 = offset / distance if distance > 0.02 else Vector3(0.0, 0.0, 1.0 if a.net_id < b.net_id else -1.0)
	var overlap: float = room - distance - SLACK
	if overlap > 0.0:
		# A hero is never moved by a minion.
		var share: float = 0.5
		if a_hero != b_hero:
			share = 0.0 if a_hero else 1.0
		else:
			share = _weight(b) / (_weight(a) + _weight(b))
		a.push += away * overlap * STIFFNESS * share * 2.0
		b.push -= away * overlap * STIFFNESS * (1.0 - share) * 2.0
	if a_hero and b_hero:
		a.push += _way_around(a, b, -offset, room)
		b.push += _way_around(b, a, offset, room)
	elif a_hero:
		b.push -= _way_around(a, b, -offset, room)
	elif b_hero:
		a.push -= _way_around(b, a, offset, room)


static func _weight(unit: Entity) -> float:
	return unit.body * unit.body * (1.0 if unit.velocity.length_squared() > 1.0 else 3.5)


## The step to the side that gets a walking hero past `other`, who is `offset` away. For a minion the caller turns it
## around: the hero keeps going straight and the minion moves over, to the side it already stands on.
static func _way_around(hero: Entity, other: Entity, offset: Vector3, room: float) -> Vector3:
	var stride: float = hero.velocity.length()
	if stride < 1.0 or (hero as Champion).is_after(other):
		return Vector3.ZERO
	var ahead: Vector3 = hero.velocity / stride
	var along: float = offset.dot(ahead)
	if along <= 0.0:
		return Vector3.ZERO
	var across := Vector3(-ahead.z, 0.0, ahead.x)
	var beside: float = offset.dot(across)
	var missing: float = room - absf(beside)
	if missing <= 0.0:
		return Vector3.ZERO
	# Straight ahead of each other: everybody keeps to the right, so both make room.
	var side: float = -signf(beside) if absf(beside) > 0.04 else 1.0
	var time: float = maxf((along - room * 0.5) / stride, 0.1)
	return across * side * minf(missing / time, stride)
