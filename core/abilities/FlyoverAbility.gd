class_name FlyoverAbility
extends AbilityData
## Something huge comes from behind the hero and flies low over the bridge. Whoever it touches is hit and gets the effects of the
## ability, once on every way. On its way it drops balls: they stay for a while and burst under the first enemy hero who steps
## on them. Minions do not set them off, but are hurt with everybody else who stands close.

@export_group("Flight")
## It sets off this far behind the hero.
@export var behind: float = 6.0
@export var speed: float = 16.0
@export var delay: float = 0.3
## Whoever is this close to its way is touched.
@export var body_radius: float = 2.2
## 2 = it turns around at the end and comes back.
@export var ways: int = 1

@export_group("Balls")
@export var balls: int = 12
## The balls lie in a strip of this width.
@export var strip_width: float = 8.0
@export var ball_radius: float = 0.8
@export var ball_reach: float = 1.5
@export var ball_lasts: float = 6.0
## A ball lies still for so long before it can burst.
@export var ball_arms: float = 0.55
@export var ball_damage: PackedFloat32Array = PackedFloat32Array([40.0, 60.0, 80.0])
@export var ball_ad_ratio: float = 0.2
@export var ball_effects: Array[StatusEffectData] = []


func _init() -> void:
	targeting = Targeting.DIRECTION


func aim_size() -> float:
	return body_radius * 2.0


func flight_length() -> float:
	return behind + cast_range


func ball_blow(caster: Champion, rank: int) -> float:
	return rank_value(ball_damage, rank) + (caster.attack_damage * ball_ad_ratio if caster else 0.0)


func execute(caster: Champion, rank: int, target_pos: Vector3, _target: Entity) -> void:
	var game := Game.current
	if game == null:
		return
	var dir: Vector3 = aim_direction(caster, target_pos)
	var start: Vector3 = caster.flat_position() - dir * behind
	var places := PackedVector3Array()
	var times := PackedFloat32Array()
	_scatter(game, start, dir, places, times)
	var damage: float = compute_damage(caster, rank)
	var blow: float = ball_blow(caster, rank)
	var team: int = caster.team
	var flight: FlyoverEffect = game.spawn_flyover({
		"style": style_id(),
		"pos": start,
		"dir": dir,
		"length": flight_length(),
		"speed": speed,
		"delay": delay,
		"body": body_radius,
		"ways": ways,
		"balls": places,
		"times": times,
		"ball": ball_radius,
		"lasts": ball_lasts,
		"arms": ball_arms,
		"who": caster.net_id,
		"team": team,
		"color": light(),
	})
	if flight:
		flight.on_touch = func(enemy: Entity) -> void:
			hit_target(caster, enemy, rank, damage)
		flight.on_burst = func(at: Vector3) -> Array[Entity]:
			var close: Array[Entity] = Game.current.find_enemies_in_radius(team, at, ball_reach)
			for enemy: Entity in close:
				hit_target(caster, enemy, rank, blow, 1.0, false)
				if not enemy.dead:
					enemy.apply_effects(ball_effects, rank, caster if is_instance_valid(caster) else null)
			return close
	apply_self_effects(caster, rank)


## Where the balls fall, left and right of the way in turns, and when. None falls off the bridge or into a tower.
func _scatter(game: Game, start: Vector3, dir: Vector3, places: PackedVector3Array, times: PackedFloat32Array) -> void:
	var side := Vector3(-dir.z, 0.0, dir.x)
	for way: int in range(maxi(1, ways)):
		for i: int in range(balls):
			var along: float = behind + 1.5 + (cast_range - 1.5) * (float(i) + randf_range(0.3, 0.7)) / float(balls)
			var out: float = randf_range(0.2, 1.0) * (strip_width * 0.5 - ball_radius) * (1.0 if (i + way) % 2 == 0 else -1.0)
			var at: Vector3 = start + dir * along + side * out
			if game.clamp_to_navmesh(at).distance_to(at) > 0.4:
				continue
			places.append(at)
			times.append(delay + (along if way % 2 == 0 else flight_length() - along) / speed + flight_length() * float(way) / speed)


func _tooltip_lines(caster: Champion, rank: int) -> PackedStringArray:
	return PackedStringArray(["%d balls stay for %.0fs: [b]%d[/b] damage to everybody close when a hero steps on one%s." % [balls * ways, ball_lasts,
			roundi(ball_blow(caster, rank)), "" if ball_effects.is_empty() else ", " + ball_effects[0].describe(rank)]])
