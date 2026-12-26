class_name AugmentPerks
extends RefCounted
## The rules of the augments, one class each, named after the id in AugmentDB. An augment without a class here only
## has the plain numbers of the table.

const PHYSICAL: int = GameConst.DamageType.PHYSICAL
const MAGIC: int = GameConst.DamageType.MAGIC


# --- Silver ----------------------------------------------------------------------------------

class SnowballProfessor extends Perk:
	func spell_cooldown_factor(_c: Champion, spell: String) -> float:
		return 1.0 - n("faster") if spell == "snowball" else 1.0

	func on_snowball(_c: Champion, _target: Entity) -> float:
		return n("damage")

	func on_ride(c: Champion, _target: Entity) -> void:
		c.shield_look("augment", AugmentDB.color(id))
		c.apply_status(GameConst.Status.SHIELD, grown(c, "shield"), n("time"), c, id)


class BerryLover extends Perk:
	func add_stats(c: Champion, total: Dictionary) -> void:
		super.add_stats(c, total)
		plus(total, "hp", n("hp") * stacks)

	func on_relic(c: Champion) -> float:
		stacks += 1
		c.recalc_stats()
		c.apply_status(GameConst.Status.HASTE, n("haste"), n("time"), c, id)
		return n("more")


class GoldenTrunk extends Perk:
	func on_gain(c: Champion) -> void:
		c.add_gold(int(n("gold")))

	func on_takedown(c: Champion, _victim: Champion, _is_kill: bool) -> void:
		stacks += int(n("each"))
		c.add_gold(int(n("each")))


class CruelWinter extends Perk:
	func boost(_c: Champion, target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		return amount * (1.0 + n("more")) if target.health_fraction() < n("below") and not target.is_structure() else amount


class ColdTouch extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, is_ability: bool) -> void:
		if is_ability:
			target.apply_status(GameConst.Status.SLOW, n("slow"), n("time"), c, id)


class Porcupine extends Perk:
	func on_hurt(c: Champion, source: Entity, amount: float, is_ability: bool) -> void:
		if source != null and not is_ability and not source.is_structure():
			hurt(c, source, maxf(n("least"), amount * n("back")))


class LongTrunk extends Perk:
	func add_stats(c: Champion, total: Dictionary) -> void:
		plus(total, "range", n("ranged") if c.data.is_ranged() else n("melee"))


class SecondWind extends Perk:
	func on_tick(c: Champion, delta: float) -> void:
		if c.health_fraction() < n("below"):
			c.health = minf(c.max_health, c.health + c.max_health * n("regen") * delta)


class LightSleeper extends Perk:
	func respawn_factor(_c: Champion) -> float:
		return 1.0 - n("sooner")

	func on_respawn(c: Champion) -> void:
		c.apply_status(GameConst.Status.HASTE, n("haste"), n("time"), c, id)


# --- Gold ------------------------------------------------------------------------------------

class GiantTamer extends Perk:
	func boost(c: Champion, target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		if target.is_structure():
			return amount
		return amount * (1.0 + n("more") * clampf((target.max_health - c.max_health) / n("gap"), 0.0, 1.0))


class EmberTusks extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, _is_ability: bool) -> void:
		target.burn(c, n("damage") + target.max_health * n("share"), n("time"), MAGIC, id)


class StaticFur extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, _is_ability: bool) -> void:
		stacks += 1
		if stacks < int(n("hits")):
			return
		stacks = 0
		var damage: float = grown(c, "damage") + power(c, n("ad"), n("ap"))
		var from: Vector3 = target.global_position
		var struck: int = 0
		for other: Entity in Game.current.find_enemies_in_radius(c.team, from, n("reach")):
			if struck >= int(n("targets")):
				break
			struck += 1
			Game.current.play_fx("zap", c.global_position if other == target else from, {"to": other.global_position, "color": Color(0.55, 0.85, 1.0)})
			hurt(c, other, damage)


class WoundedElephant extends Perk:
	func boost(c: Champion, _target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		return amount * (1.0 + n("more") * clampf((1.0 - c.health_fraction()) / 0.75, 0.0, 1.0))

	func on_dealt(c: Champion, target: Entity, amount: float, _type: int, _is_ability: bool) -> void:
		if c.health_fraction() < n("below"):
			c.heal(amount * n("drink") * (1.0 if target is Champion else 0.4))


class NeverStopsGrowing extends Perk:
	func add_stats(_c: Champion, total: Dictionary) -> void:
		plus(total, "hp", stacks)
		plus(total, "size", minf(0.4, float(stacks) / n("hp") * n("size")))

	func on_takedown(c: Champion, _victim: Champion, _is_kill: bool) -> void:
		stacks += int(n("hp"))
		c.recalc_stats()

	func on_minion_death(c: Champion, _minion: Minion, _own_kill: bool) -> void:
		stacks += int(n("minion"))
		c.recalc_stats()


class DangerousThoughts extends Perk:
	func boost(c: Champion, target: Entity, amount: float, _type: int, is_ability: bool) -> float:
		if is_ability and not target.is_structure() and randf() < c.crit:
			c.critting = true
			return amount * n("hit")
		return amount


class LastBell extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, _is_ability: bool) -> void:
		if target is Champion and not target.dead and target.health_fraction() < n("below") and not target.statuses.stasis:
			Game.current.play_fx("bell", target.global_position, {"color": AugmentDB.color(id)})
			target.last_cause = id
			target.die(c)


class WreckingBall extends Perk:
	func boost(_c: Champion, target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		return amount * (1.0 + n("more")) if target.is_structure() else amount

	func on_tower(c: Champion) -> void:
		stacks += int(n("gold"))
		c.add_gold(int(n("gold")))


class ABigFriend extends Perk:
	func on_gain(_c: Champion) -> void:
		rest(4.0)

	func on_tick(c: Champion, _delta: float) -> void:
		if is_ready():
			rest(n("every"))
			Game.current.spawn_minion(Minion.MinionType.SIEGE, c.team)


class AgainAgain extends Perk:
	func on_takedown(c: Champion, _victim: Champion, _is_kill: bool) -> void:
		c.shorten_cooldowns(999.0, [0, 1, 2])
		Game.current.play_fx("levelup", c.global_position, {"color": AugmentDB.color(id), "quiet": true})


class KickThemDown extends Perk:
	func boost(_c: Champion, target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		return amount * (1.0 + n("more")) if target.is_controlled() else amount


class AngryBees extends Perk:
	func on_cast(c: Champion, _slot: int, _point: Vector3, _target: Entity) -> void:
		var prey: Array[Entity] = Game.current.find_enemies_in_radius(c.team, c.global_position, n("reach"))
		if prey.is_empty():
			return
		prey.sort_custom(func(a: Entity, b: Entity) -> bool:
			return c.edge_distance_to(a) - (4.0 if a is Champion else 0.0) < c.edge_distance_to(b) - (4.0 if b is Champion else 0.0))
		var damage: float = grown(c, "damage") + power(c, n("ad"), n("ap"))
		for i: int in range(int(n("bees"))):
			var target: Entity = prey[i % prey.size()]
			var side: Vector3 = Vector3(randf_range(-1.0, 1.0), 1.5 + 0.3 * i, randf_range(-1.0, 1.0))
			var bee: Projectile = Game.current.spawn_projectile({"style": "bee", "pos": c.global_position + side,
					"dir": (target.global_position - c.global_position).normalized(), "speed": 11.0 + 1.5 * i, "range": 60.0,
					"radius": 0.2, "team": c.team, "homing": target.net_id, "color": Color(1.0, 0.8, 0.2)})
			if bee:
				bee.on_hit = func(_bee: Projectile, hit: Entity) -> bool:
					if is_instance_valid(c):
						hurt(c, hit, damage)
					return true


class BraveHeart extends Perk:
	func on_control(c: Champion, _target: Entity, _kind: int) -> void:
		if is_ready():
			rest(n("every"))
			c.shield_look("augment", AugmentDB.color(id))
			c.apply_status(GameConst.Status.SHIELD, grown(c, "shield"), n("time"), c, id)


class HoneyPot extends Perk:
	func on_healed(c: Champion, _amount: float, over: float) -> void:
		if over > 1.0:
			stacks = int(minf(grown(c, "most"), (stacks if c.statuses.count_tag(id) > 0 else 0) + over))
			c.shield_look("augment", AugmentDB.color(id))
			c.apply_status(GameConst.Status.SHIELD, stacks, 8.0, c, id)


class EagleEye extends Perk:
	func boost(c: Champion, target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		var far: float = inverse_lerp(n("near"), n("far"), c.planar_distance_to_point(target.global_position))
		return amount * (1.0 + n("more") * clampf(far, 0.0, 1.0))


class WarDrum extends Perk:
	func on_tick(c: Champion, _delta: float) -> void:
		if not is_ready():
			return
		ready_at = now() + 0.5
		for friend: Champion in Game.current.champions:
			if friend.team == c.team and not friend.dead and c.planar_distance_to_point(friend.global_position) <= n("reach"):
				friend.apply_status(GameConst.Status.HASTE, n("haste"), 0.9, c, id)
				friend.apply_status(GameConst.Status.ATTACK_SPEED, n("speed"), 0.9, c, id)

	func badge() -> int:
		return 0


# --- Prismatic -------------------------------------------------------------------------------

class Colossus extends Perk:
	func on_attack(c: Champion, target: Entity) -> float:
		return 0.0 if target.is_structure() else c.max_health * n("share")


class GlassTusks extends Perk:
	func boost(_c: Champion, _target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		return amount * (1.0 + n("more"))


class PhoenixFeather extends Perk:
	func before_death(c: Champion, _killer: Entity) -> bool:
		if not is_ready():
			return false
		rest(n("every"))
		c.shake_off()
		c.health = c.max_health * n("part")
		c.freeze(n("time"))
		Game.current.play_fx("phoenix", c.global_position, {"color": Color(1.0, 0.62, 0.20), "time": n("time")})
		return true


class Echo extends Perk:
	var again: Dictionary = {}

	func on_cast(c: Champion, slot: int, point: Vector3, target: Entity) -> void:
		if slot == 3:
			again = {"at": now() + n("wait") + c.get_ability(3).cast_time, "point": point, "target": target.net_id if target else -1}

	func on_tick(c: Champion, _delta: float) -> void:
		if again.is_empty() or now() < float(again["at"]) or c.is_dashing() or c.is_casting() or c.carried or c.statuses.stunned:
			return
		var ability: AbilityData = c.get_ability(3)
		var target: Entity = Game.current.get_entity(int(again["target"]))
		var point: Vector3 = again["point"]
		again = {}
		if ability.targeting == AbilityData.Targeting.UNIT:
			if target == null or not target.can_be_hit_by(c.team):
				return
			point = target.flat_position()
		Game.current.on_ability_cast(c, 3)
		ability.execute(c, maxi(1, c.ability_ranks[3]), point, target)


class PerpetualMotion extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, is_ability: bool) -> void:
		if is_ability and target is Champion and is_ready():
			ready_at = now() + n("every")
			c.shorten_cooldowns(n("less"), [0, 1, 2, 3])

	func badge() -> int:
		return 0


class TwinTusks extends Perk:
	func on_attack(c: Champion, target: Entity) -> float:
		var damage: float = c.attack_damage * n("part")
		later(0.13, func() -> void:
			if is_instance_valid(c) and not c.dead and is_instance_valid(target) and not target.dead:
				hurt(c, target, damage, PHYSICAL)
				Game.current.play_fx("slash", target.global_position + Vector3(0.0, 1.1, 0.0), {"color": Color(1.0, 0.75, 0.95),
						"dir": (target.global_position - c.global_position).normalized(), "who": c.sound_name()}))
		return 0.0


class LivingBlizzard extends Perk:
	func on_tick(c: Champion, _delta: float) -> void:
		if not is_ready():
			return
		ready_at = now() + n("every")
		var damage: float = (grown(c, "damage") + c.max_health * n("share")) * n("every")
		for enemy: Entity in Game.current.find_enemies_in_radius(c.team, c.global_position, n("reach")):
			hurt(c, enemy, damage)
			if not enemy.dead:
				enemy.apply_status(GameConst.Status.SLOW, n("slow"), n("every") + 0.3, c, id)

	func badge() -> int:
		return 0


class SnowArmy extends Perk:
	func on_minion_death(c: Champion, minion: Minion, _own_kill: bool) -> void:
		if not is_ready() or c.dead or minion.minion_type == Minion.MinionType.SIEGE:
			return
		rest(n("every"))
		var pos: Vector3 = minion.flat_position()
		Game.current.raise_minion(minion.minion_type, c.team, pos)

	func badge() -> int:
		return 0


class EndlessHunger extends Perk:
	func add_stats(_c: Champion, total: Dictionary) -> void:
		plus(total, "force", stacks)

	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, _is_ability: bool) -> void:
		if target is Champion and is_ready():
			ready_at = now() + n("every")
			stacks += int(n("each"))
			c.recalc_stats()

	func on_takedown(c: Champion, _victim: Champion, _is_kill: bool) -> void:
		stacks += int(n("takedown"))
		c.recalc_stats()

	func badge() -> int:
		return stacks


class FallingStars extends Perk:
	func on_tick(c: Champion, _delta: float) -> void:
		if not is_ready() or now() - c.last_combat_time > 4.0:
			return
		var prey: Array[Champion] = enemies(c, n("reach"))
		if prey.is_empty():
			return
		rest(n("every"))
		var target: Champion = prey.pick_random()
		var damage: float = grown(c, "damage") + power(c, n("ad"), n("ap"))
		var star: AreaEffect = Game.current.spawn_area_effect({"style": "falling_star", "pos": target.flat_position() + target.velocity * 0.35,
				"radius": n("size"), "delay": 0.75, "team": c.team, "color": Color(1.0, 0.72, 0.95)})
		if star:
			star.on_tick = func(effect: AreaEffect, _index: int) -> void:
				if is_instance_valid(c):
					for enemy: Entity in Game.current.find_enemies_in_radius(c.team, effect.global_position, n("size")):
						hurt(c, enemy, damage)


class Unstoppable extends Perk:
	func on_cast(c: Champion, slot: int, _point: Vector3, _target: Entity) -> void:
		if slot == 3:
			ready_at = now() + n("time")
			c.shake_off()
			c.apply_status(GameConst.Status.STEADY, 0.0, n("time"), c, id)
			c.apply_status(GameConst.Status.HASTE, n("haste"), n("time"), c, id)

	func soften(_c: Champion, _source: Entity, amount: float, _type: int) -> float:
		return amount if is_ready() else amount * (1.0 - n("less"))


class Jackpot extends Perk:
	func on_gain(c: Champion) -> void:
		c.add_gold(int(n("gold")))
		Game.current.play_fx("levelup", c.global_position, {"color": GameConst.COLOR_GOLD, "quiet": true})


class DuckParade extends Perk:
	var _next: Dictionary = {}  # Entity id -> when the ducks can run it over again.

	func on_tick(c: Champion, _delta: float) -> void:
		var damage: float = -1.0
		for enemy: Entity in Game.current.find_enemies_in_radius(c.team, c.global_position, n("ring") + 0.5):
			if now() < float(_next.get(enemy.net_id, 0.0)) or c.planar_distance_to_point(enemy.global_position) < n("ring") - 1.2 - enemy.radius:
				continue
			if damage < 0.0:
				damage = grown(c, "damage") + power(c, n("ad"), n("ap"))
			_next[enemy.net_id] = now() + n("every")
			hurt(c, enemy, damage)
			Game.current.play_fx("quack", enemy.global_position + Vector3(0.0, 0.8, 0.0), {"color": Color(1.0, 0.86, 0.25)})


class BlackHole extends Perk:
	func on_cast(c: Champion, slot: int, point: Vector3, target: Entity) -> void:
		if slot != 3:
			return
		var ability: AbilityData = c.get_ability(3)
		var middle: Vector3 = target.flat_position() if target else point
		match ability.targeting:
			AbilityData.Targeting.NONE:
				middle = c.flat_position()
			AbilityData.Targeting.DIRECTION:
				middle = c.flat_position() + AbilityData.aim_direction(c, point) * minf(4.0, ability.cast_range * 0.5)
			AbilityData.Targeting.POINT:
				middle = ability.clamp_point(c, point)
		Game.current.play_fx("black_hole", middle, {"color": Color(0.62, 0.30, 1.0), "radius": n("reach")})
		for enemy: Champion in Game.current.champions:
			if enemy.can_be_hit_by(c.team) and enemy.planar_distance_to_point(middle) <= n("reach"):
				var out: Vector3 = (enemy.flat_position() - middle).limit_length(1.1)
				enemy.displace(middle + out, n("wait"), c)


class Revolution extends Perk:
	func cooldown_factor(_c: Champion, slot: int) -> float:
		return 1.0 - n("less") if slot == 3 else 1.0


class BloodMoon extends Perk:
	func boost(_c: Champion, _target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		return amount * (1.0 + n("more"))


# --- One hero, one ability ---------------------------------------------------------------------------

class TwoOfAPack extends Perk:
	## The time of the first blow while the second one is open, otherwise -1.
	var struck: float = -1.0

	func cooldown_factor(_c: Champion, slot: int) -> float:
		return 0.0 if slot == 0 and struck < 0.0 else 1.0

	func on_cast(_c: Champion, slot: int, _point: Vector3, _target: Entity) -> void:
		if slot == 0:
			struck = now() if struck < 0.0 else -1.0

	func on_tick(c: Champion, _delta: float) -> void:
		if struck >= 0.0 and now() - struck > n("time"):
			c.start_cooldown(0, now() - struck)
			struck = -1.0


class LeaderOfThePack extends Perk:
	var charged: float = -99.0

	func on_cast(_c: Champion, slot: int, _point: Vector3, _target: Entity) -> void:
		if slot == 3:
			charged = now()

	func on_takedown(c: Champion, _victim: Champion, _is_kill: bool) -> void:
		if now() - charged <= n("time"):
			charged = -99.0
			c.shorten_cooldowns(c.get_cooldown_remaining(3) * n("back"), [3])


class FeedbackLoop extends Perk:
	func on_attack(c: Champion, _target: Entity) -> float:
		c.shorten_cooldowns(n("less"), [0])
		return 0.0


class FullBelly extends Perk:
	var bursts_at: float = -1.0

	func on_cast(_c: Champion, slot: int, _point: Vector3, _target: Entity) -> void:
		if slot == 1:
			bursts_at = now() + n("wait")

	func on_tick(c: Champion, _delta: float) -> void:
		if bursts_at < 0.0 or now() < bursts_at:
			return
		bursts_at = -1.0
		if c.dead:
			return
		Game.current.play_fx("explosion", c.global_position, {"color": Color(1.0, 0.34, 0.16), "radius": n("reach")})
		for enemy: Entity in Game.current.find_enemies_in_radius(c.team, c.global_position, n("reach")):
			if not enemy.is_structure():
				enemy.take_damage(c.max_health * n("share"), MAGIC, c, true, id, true)

	func badge() -> int:
		return maxi(0, ceili(bursts_at - now())) if bursts_at >= 0.0 else 0


class MirrorMirror extends Perk:
	var until: float = -1.0

	func on_cast(_c: Champion, slot: int, _point: Vector3, _target: Entity) -> void:
		if slot == 1:
			until = now() + n("time")

	func on_hurt(c: Champion, source: Entity, amount: float, _is_ability: bool) -> void:
		# Only what a hero does by hand comes back: two mirrors, or a mirror and thorns, would go on for ever.
		if now() < until and not c.hit_by_proc and is_instance_valid(source) and source is Champion and not source.dead:
			hurt(c, source, amount * n("back"))
			Game.current.play_fx("mirror", source.global_position, {"color": Color(1.0, 0.62, 0.86)})


# --- Quests --------------------------------------------------------------------------------------------

## The card gives little until its goal is reached, then the prize for the rest of the match.
class Quest extends Perk:
	var way: float = 0.0
	var done: bool = false
	var done_at: float = 0.0

	func goal() -> float:
		return n("goal")

	func go_on(c: Champion, amount: float) -> void:
		if done:
			return
		way += amount
		if way >= goal():
			done = true
			done_at = now()
			c.recalc_stats()
			Game.current.on_quest_done(c, String(id))

	func add_stats(c: Champion, total: Dictionary) -> void:
		super.add_stats(c, total)
		if done:
			for key: String in v["prize"]:
				plus(total, key, v["prize"][key])

	## What is left to do.
	func badge() -> int:
		return DONE if done else ceili(goal() - way)


class LongMigration extends Quest:
	var from: Vector3 = Vector3.INF

	func on_tick(c: Champion, _delta: float) -> void:
		var here: Vector3 = c.flat_position()
		# Steps, not jumps: nobody walks a metre between two ticks.
		if from != Vector3.INF and not c.dead and from.distance_to(here) < 1.0:
			go_on(c, from.distance_to(here))
		from = here


class HuntingSeason extends Quest:
	func on_takedown(c: Champion, _victim: Champion, _is_kill: bool) -> void:
		go_on(c, 1.0)


class ShieldOfTheHerd extends Quest:
	func on_hurt(c: Champion, _source: Entity, amount: float, _is_ability: bool) -> void:
		go_on(c, amount)


class TheBigFive extends Quest:
	var fallen: Dictionary = {}

	func goal() -> float:
		var team: int = 0
		for c: Champion in Game.current.champions:
			if c.get_perk(id) == self:
				team = c.team
		return minf(n("goal"), Game.current.champions.filter(func(c: Champion) -> bool: return c.team != team).size())

	func on_takedown(c: Champion, victim: Champion, _is_kill: bool) -> void:
		if not fallen.has(victim.net_id):
			fallen[victim.net_id] = true
			go_on(c, 1.0)

	func boost(_c: Champion, _target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		return amount * (1.0 + n("more")) if done else amount
