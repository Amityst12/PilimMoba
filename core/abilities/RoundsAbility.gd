class_name RoundsAbility
extends AbilityData
## Several blows in a row: he flashes from one enemy hero to the next, and nobody can touch him meanwhile. Whoever he has not
## visited yet comes first. If there is only one, he takes all of them, the later ones for less.

@export var strikes: int = 3
## How far the next one may be away from him.
@export var reach: float = 6.0
## Damage of a blow to somebody who has already had one.
@export var repeat_part: float = 0.5
## From one blow to the next.
@export var pause: float = 0.3
@export var travel_speed: float = 30.0


func _init() -> void:
	targeting = Targeting.UNIT
	heroes_only = true
	blocked_by_root = true


func execute(caster: Champion, rank: int, _target_pos: Vector3, target: Entity) -> void:
	if target == null or Game.current == null:
		return
	var rounds := Rounds.new(self, caster, rank, target)
	caster.start_dash({"mode": "own", "rounds": rounds, "on_step": rounds.step, "on_arrive": rounds.finish, "untargetable": true,  # "rounds" keeps it alive.
			"duration": rounds.limit, "tag": id})


func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	return PackedStringArray(["[b]%d[/b] blows. Each further one to the same hero deals [b]%d%%[/b]." % [strikes, roundi(repeat_part * 100.0)],
			"Nobody can touch him until it is over."])


## One use of it, on the host.
class Rounds extends RefCounted:
	var ability: RoundsAbility
	var caster: Champion
	var rank: int
	var damage: float
	var target: Entity
	var left: int
	var limit: float
	var _visits: Dictionary = {}  # net_id -> blows
	var _clock: float = 0.0
	var _rest: float = 0.0
	var _goal := Vector3.INF  # Where he comes out behind the one he has struck.

	func _init(what: RoundsAbility, who: Champion, level: int, first: Entity) -> void:
		ability = what
		caster = who
		rank = level
		target = first
		damage = what.compute_damage(who, level)
		left = what.strikes
		limit = 0.5 + what.strikes * (what.pause + 0.25)

	## Returns whether it is over.
	func step(delta: float) -> bool:
		_clock += delta
		_rest -= delta
		if _clock > limit:
			return true
		if _goal != Vector3.INF:
			_go(_goal, delta)
			if _rest > 0.0:
				return false
			_goal = Vector3.INF
			target = _next() if left > 0 else null
			if target == null:
				return true
		if not _may_strike(target):
			target = _next()
			if target == null:
				return true
		caster.face_point(target.global_position)
		if _go(target.flat_position(), delta, caster.radius + target.radius + 0.1):
			_strike()
		return false

	func finish() -> void:
		caster.statuses.remove_tag(ability.id)
		var at: Vector3 = Game.current.clamp_to_navmesh(caster.flat_position())
		caster.global_position = at
		ability.apply_self_effects(caster, rank)
		if _may_strike(target):
			caster.order_attack(target)

	func _may_strike(who: Entity) -> bool:
		return is_instance_valid(who) and not who.dead and who.is_targetable_by(caster.team)

	## Moves him on. Returns whether he is there, `close` metres are near enough.
	func _go(to: Vector3, delta: float, close: float = 0.0) -> bool:
		var way: Vector3 = to - caster.flat_position()
		var gap: float = way.length() - close
		var far: float = ability.travel_speed * delta
		caster.velocity = way.normalized() * minf(ability.travel_speed, maxf(gap, 0.0) / delta)
		caster.global_position += caster.velocity * delta
		return gap <= far

	func _strike() -> void:
		var way: Vector3 = AbilityData.aim_direction(caster, target.global_position)
		var times: int = _visits.get(target.net_id, 0)
		_visits[target.net_id] = times + 1
		left -= 1
		_rest = ability.pause
		_goal = Game.current.clamp_to_navmesh(target.flat_position() + way * (caster.radius + target.radius + 0.7))
		Game.current.play_fx("round", target.global_position, {"color": ability.light(), "who": caster.sound_name(),
				"who_id": caster.net_id, "dir": way, "last": left == 0})
		ability.hit_target(caster, target, rank, damage, 1.0 if times == 0 else ability.repeat_part)

	func _next() -> Entity:
		var found: Champion = null
		for enemy: Champion in Game.current.champions:
			if enemy.team == caster.team or not _may_strike(enemy) or caster.edge_distance_to(enemy) > ability.reach:
				continue
			if found == null or _rank_of(enemy) < _rank_of(found):
				found = enemy
		return found

	func _rank_of(enemy: Champion) -> float:
		return float(_visits.get(enemy.net_id, 0)) * 1000.0 + caster.edge_distance_to(enemy)
