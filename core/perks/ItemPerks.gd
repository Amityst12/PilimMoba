class_name ItemPerks
extends RefCounted
## The passives and actives of the items, one class each, named after the id in ItemDB. An item without a class here
## only has the plain numbers of the table.

const PHYSICAL: int = GameConst.DamageType.PHYSICAL
const MAGIC: int = GameConst.DamageType.MAGIC


static func _is_close_fighter(c: Champion) -> bool:
	return not c.data.is_ranged()


# --- To start with -----------------------------------------------------------------------------

class GuardianHorn extends Perk:
	func soften(_c: Champion, _source: Entity, amount: float, _type: int) -> float:
		return amount - minf(n("less"), amount * n("part"))


# --- Attack --------------------------------------------------------------------------------------

class BladeOfRuin extends Perk:
	func on_attack(c: Champion, target: Entity) -> float:
		if target.is_structure():
			return 0.0
		var bite: float = target.health * (n("melee") if ItemPerks._is_close_fighter(c) else n("ranged"))
		return bite if target is Champion else minf(bite, n("most"))


class StormBow extends Perk:
	func on_attack(c: Champion, target: Entity) -> float:
		var from: Vector3 = target.global_position
		var struck: int = 0
		for other: Entity in Game.current.find_enemies_in_radius(c.team, from, n("reach")):
			if other == target:
				continue
			Game.current.play_fx("zap", from, {"to": other.global_position, "color": Color(0.45, 0.95, 1.0)})
			hurt(c, other, c.attack_damage * n("part"), PHYSICAL)
			struck += 1
			if struck >= int(n("bolts")):
				break
		return 0.0


class BloodTusk extends Perk:
	func on_healed(c: Champion, _amount: float, over: float) -> void:
		if over > 0.5 and now() - c.last_combat_time < 4.0:
			var had: float = c.statuses.value_of(id, GameConst.Status.SHIELD)
			c.shield_look("augment", Color(1.0, 0.22, 0.25))
			c.apply_status(GameConst.Status.SHIELD, minf(grown(c, "most"), had + over), 10.0, c, id)


class NightRunner extends Perk:
	func use(c: Champion, _point: Vector3) -> String:
		rest(n("every"))
		c.apply_status(GameConst.Status.HASTE, n("haste"), n("time"), c, id)
		Game.current.play_fx("used", c.global_position, {"item": id, "color": Color(0.62, 0.45, 1.0), "who_id": c.net_id})
		return ""


class RustySaw extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, _is_ability: bool) -> void:
		if target is Champion:
			target.apply_status(GameConst.Status.WOUND, n("wound"), n("time"), c, id)


class TripleTusk extends Perk:
	var primed: bool = false

	func on_cast(_c: Champion, _slot: int, _point: Vector3, _target: Entity) -> void:
		primed = is_ready()

	func on_attack(c: Champion, target: Entity) -> float:
		if not primed:
			return 0.0
		primed = false
		ready_at = now() + n("every")
		Game.current.play_fx("tusk", target.global_position, {"color": Color(1.0, 0.86, 0.42)})
		return c.attack_damage * n("part")

	func badge() -> int:
		return 0


class BlackAxe extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, type: int, _is_ability: bool) -> void:
		if type == PHYSICAL:
			var broken: float = target.statuses.value_of(id, GameConst.Status.SUNDER)
			target.apply_status(GameConst.Status.SUNDER, minf(n("most"), broken + n("each")), n("time"), c, id)


class ElephantCleaver extends Perk:
	func on_attack(c: Champion, target: Entity) -> float:
		var damage: float = c.attack_damage * (n("part") if ItemPerks._is_close_fighter(c) else n("ranged"))
		var hit: bool = false
		for other: Entity in Game.current.find_enemies_in_radius(c.team, target.global_position, n("reach")):
			if other != target:
				hurt(c, other, damage, PHYSICAL)
				hit = true
		if hit:
			Game.current.play_fx("cleave", target.global_position, {"color": Color(1.0, 0.55, 0.25), "radius": n("reach"),
					"dir": (target.global_position - c.global_position).normalized()})
		return 0.0


class LastStand extends Perk:
	func on_hurt(c: Champion, _source: Entity, _amount: float, _is_ability: bool) -> void:
		if is_ready() and c.health > 0.0 and c.health_fraction() < n("below"):
			rest(n("every"))
			c.shield_look("augment", Color(1.0, 0.45, 0.20))
			c.apply_status(GameConst.Status.SHIELD, n("shield") + c.max_health * n("share"), n("time"), c, id)
			Game.current.play_fx("used", c.global_position, {"item": id, "color": Color(1.0, 0.45, 0.20), "who_id": c.net_id})


class GoldenEgg extends Perk:
	func before_death(c: Champion, _killer: Entity) -> bool:
		if not is_ready():
			return false
		rest(n("every"))
		c.shake_off()
		c.health = c.max_health * n("part")
		c.freeze(n("time"))
		Game.current.play_fx("phoenix", c.global_position, {"color": Color(1.0, 0.84, 0.30), "time": n("time")})
		return true


# --- Magic -------------------------------------------------------------------------------------------

class ThunderEcho extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, is_ability: bool) -> void:
		if not is_ability or not is_ready():
			return
		rest(n("every"))
		var damage: float = grown(c, "damage") + c.ability_power * n("ap")
		var from: Vector3 = target.global_position
		var struck: int = 0
		for other: Entity in [target] + Game.current.find_enemies_in_radius(c.team, from, n("reach")):
			if other == target and struck > 0:
				continue
			Game.current.play_fx("zap", c.global_position if other == target else from, {"to": other.global_position, "color": Color(0.62, 0.55, 1.0)})
			hurt(c, other, damage)
			struck += 1
			if struck >= int(n("targets")):
				break


class EmberMask extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, is_ability: bool) -> void:
		if is_ability:
			target.burn(c, target.max_health * n("share"), n("time"), MAGIC, id)


class CrystalHeart extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, is_ability: bool) -> void:
		if is_ability:
			target.apply_status(GameConst.Status.SLOW, n("slow"), n("time"), c, id)


class LeechStaff extends Perk:
	func on_tick(c: Champion, _delta: float) -> void:
		if now() - c.last_combat_time > 4.0:
			stacks = 0
			ready_at = now() + 1.0
		elif stacks < int(n("steps")) and is_ready():
			stacks += 1
			ready_at = now() + 1.0

	func boost(_c: Champion, _target: Entity, amount: float, _type: int, _is_ability: bool) -> float:
		return amount * (1.0 + n("each") * stacks)

	func badge() -> int:
		return stacks


class PlagueBook extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, is_ability: bool) -> void:
		if is_ability and target is Champion:
			target.apply_status(GameConst.Status.WOUND, n("wound"), n("time"), c, id)


class FrozenHourglass extends Perk:
	func use(c: Champion, _point: Vector3) -> String:
		rest(n("every"))
		c.freeze(n("time"))
		Game.current.play_fx("used", c.global_position, {"item": id, "color": Color(1.0, 0.80, 0.35), "who_id": c.net_id})
		return ""


# --- Tank ----------------------------------------------------------------------------------------------

class EmberCinder extends Perk:
	func on_tick(c: Champion, _delta: float) -> void:
		if not is_ready():
			return
		ready_at = now() + 0.5
		var damage: float = (grown(c, "damage") + c.max_health * n("share")) * 0.5
		for enemy: Entity in Game.current.find_enemies_in_radius(c.team, c.global_position, n("reach")):
			hurt(c, enemy, damage)

	func badge() -> int:
		return 0


class TitanPlate extends EmberCinder:
	pass


class ThornMail extends Perk:
	func on_hurt(c: Champion, source: Entity, _amount: float, is_ability: bool) -> void:
		if source == null or is_ability or source.is_structure():
			return
		hurt(c, source, n("damage") + c.armor * n("armor"))
		if source is Champion:
			source.apply_status(GameConst.Status.WOUND, n("wound"), n("time"), c, id)


class FrozenGiant extends Perk:
	func use(c: Champion, _point: Vector3) -> String:
		rest(n("every"))
		for enemy: Entity in Game.current.find_enemies_in_radius(c.team, c.global_position, n("reach")):
			enemy.apply_status(GameConst.Status.SLOW, n("slow"), n("time"), c, id)
		Game.current.play_fx("frost_wave", c.global_position, {"color": Color(0.60, 0.90, 1.0), "radius": n("reach")})
		return ""


## `stacks` is what the mirror still swallows.
class MirrorShell extends Perk:
	var _struck_at: float = -100.0

	func on_tick(c: Champion, _delta: float) -> void:
		if now() - _struck_at > n("every"):
			stacks = roundi(c.max_health * n("share"))

	func soften(c: Champion, _source: Entity, amount: float, type: int) -> float:
		if type != MAGIC:
			return amount
		_struck_at = now()
		var swallowed: float = minf(amount, float(stacks))
		if swallowed > 0.0:
			stacks = int(float(stacks) - swallowed)
			if swallowed > 25.0:
				Game.current.play_fx("mirror", c.global_position, {"color": Color(0.70, 0.62, 1.0), "who_id": c.net_id})
		return amount - swallowed


class MammothHeart extends Perk:
	func add_stats(_c: Champion, total: Dictionary) -> void:
		plus(total, "hp", float(stacks))
		plus(total, "size", minf(0.15, float(stacks) * 0.0004))

	func on_attack(c: Champion, target: Entity) -> float:
		if not target is Champion or not is_ready():
			return 0.0
		ready_at = now() + n("every")
		stacks += int(n("hp"))
		c.recalc_stats()
		Game.current.play_fx("heart", target.global_position, {"color": Color(1.0, 0.36, 0.30)})
		return c.max_health * n("share")

	func badge() -> int:
		return stacks


## Shoes made of iron.
class IronBoots extends Perk:
	func soften(c: Champion, _source: Entity, amount: float, _type: int) -> float:
		return amount if c.hit_by_ability else amount * (1.0 - n("less"))


# --- Friends -------------------------------------------------------------------------------------------

class VillageDrum extends Perk:
	func use(c: Champion, _point: Vector3) -> String:
		rest(n("every"))
		var strength: float = grown(c, "shield") * (1.0 + c.heal_power)
		for friend: Champion in Game.current.champions:
			if friend.team == c.team and not friend.dead and c.planar_distance_to_point(friend.global_position) <= n("reach"):
				friend.shield_look("augment", Color(1.0, 0.78, 0.36))
				friend.apply_status(GameConst.Status.SHIELD, strength, n("time"), c, id)
		Game.current.play_fx("drum", c.global_position, {"color": Color(1.0, 0.78, 0.36), "radius": n("reach")})
		return ""


class MercyLantern extends Perk:
	func use(c: Champion, point: Vector3) -> String:
		rest(n("every"))
		var at: Vector3 = c.flat_position() + (Vector3(point.x, 0.0, point.z) - c.flat_position()).limit_length(n("range"))
		Game.current.play_fx("lantern", at, {"color": Color(0.70, 1.0, 0.62), "radius": n("radius"), "time": n("wait")})
		later(n("wait"), func() -> void:
			if not is_instance_valid(c):
				return
			for friend: Champion in Game.current.champions:
				if friend.team == c.team and not friend.dead and friend.planar_distance_to_point(at) <= n("radius") + friend.radius:
					friend.heal(grown(c, "heal") * (1.0 + c.heal_power), c)
			for enemy: Entity in Game.current.find_enemies_in_radius(c.team, at, n("radius")):
				hurt(c, enemy, grown(c, "damage")))
		return ""


class TeaCenser extends Perk:
	func on_cast(c: Champion, _slot: int, _point: Vector3, _target: Entity) -> void:
		if not is_ready():
			return
		ready_at = now() + n("every")
		var guest: Champion = c
		for friend: Champion in Game.current.champions:
			if friend.team == c.team and not friend.dead and c.planar_distance_to_point(friend.global_position) <= n("reach") \
					and friend.health_fraction() < guest.health_fraction():
				guest = friend
		guest.heal(grown(c, "heal") * (1.0 + c.heal_power), c)
		guest.apply_status(GameConst.Status.ATTACK_SPEED, n("speed"), n("time"), c, id)
		Game.current.play_fx("tea", guest.global_position, {"color": Color(0.75, 1.0, 0.60), "from": c.global_position})

	func badge() -> int:
		return 0


# --- Boots ---------------------------------------------------------------------------------------------

class ClearBoots extends Perk:
	func spell_cooldown_factor(_c: Champion, _spell: String) -> float:
		return 1.0 - n("sooner")
