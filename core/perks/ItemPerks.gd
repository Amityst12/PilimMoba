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


class ShadowFang extends Perk:
	var primed: bool = false

	func on_tick(c: Champion, _delta: float) -> void:
		if now() - c.last_combat_time > n("calm"):
			primed = true

	func on_attack(c: Champion, target: Entity) -> float:
		if not primed or not target is Champion:
			return 0.0
		primed = false
		target.apply_status(GameConst.Status.SLOW, n("slow"), n("time"), c, id)
		Game.current.play_fx("tusk", target.global_position, {"color": Color(0.66, 0.36, 1.0)})
		return grown(c, "damage") + c.attack_damage * n("part")


class FeastFang extends Perk:
	func on_takedown(c: Champion, _victim: Champion, _is_kill: bool) -> void:
		c.heal(c.max_health * n("share"))
		c.apply_status(GameConst.Status.HASTE, n("haste"), n("time"), c, id)
		Game.current.play_fx("used", c.global_position, {"item": id, "color": Color(1.0, 0.24, 0.22), "who_id": c.net_id})


class DuskCloak extends Perk:
	func soften(c: Champion, _source: Entity, amount: float, _type: int) -> float:
		if not c.hit_by_ability or c.hit_by_proc or amount < n("from_damage") or not is_ready():
			return amount
		rest(n("every"))
		Game.current.play_fx("mirror", c.global_position, {"color": Color(0.45, 0.55, 0.95), "who_id": c.net_id})
		return amount * (1.0 - n("less"))


class DawnSpear extends Perk:
	var _until: float = 0.0
	var _next: float = 0.0

	func on_dealt(_c: Champion, target: Entity, _amount: float, _type: int, is_ability: bool) -> void:
		if not is_ability or not target is Champion:
			return
		_until = now() + n("time")
		if now() >= _next:  # One ability that hits four heroes is one step.
			_next = now() + 0.4
			stacks = mini(stacks + 1, int(n("steps")))

	func on_tick(_c: Champion, _delta: float) -> void:
		if now() > _until:
			stacks = 0

	func boost(_c: Champion, _target: Entity, amount: float, _type: int, is_ability: bool) -> float:
		return amount * (1.0 + n("each") * stacks) if is_ability else amount


class StormCharm extends Perk:
	func on_attack(c: Champion, target: Entity) -> float:
		if not target.is_structure():
			hurt(c, target, grown(c, "damage"))
		return 0.0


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


class RavenQuill extends Perk:
	func boost(_c: Champion, target: Entity, amount: float, _type: int, is_ability: bool) -> float:
		return amount * (1.0 + n("more")) if is_ability and not target.is_structure() and target.health_fraction() < n("below") else amount


class DeepWell extends Perk:
	func on_dealt(c: Champion, target: Entity, _amount: float, _type: int, is_ability: bool) -> void:
		if is_ability and target is Champion and is_ready():
			rest(n("every"))
			c.mana += (c.max_mana - c.mana) * n("back")

	func boost(c: Champion, _target: Entity, amount: float, _type: int, is_ability: bool) -> float:
		return amount * (1.0 + n("more")) if is_ability and c.mana > c.max_mana * n("above") else amount

	func badge() -> int:
		return 0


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


class RiverShell extends Perk:
	func on_control(c: Champion, _target: Entity, _kind: int) -> void:
		if not is_ready():
			return
		rest(n("every"))
		c.shield_look("augment", Color(0.30, 0.85, 0.90))
		c.apply_status(GameConst.Status.SHIELD, c.mending(grown(c, "shield") + c.max_mana * n("part")), n("time"), c, id)


class OldOak extends Perk:
	var _next: float = 0.0

	func add_stats(_c: Champion, total: Dictionary) -> void:
		plus(total, "armor_pct", n("each") * stacks)
		plus(total, "mr_pct", n("each") * stacks)

	func on_tick(c: Champion, _delta: float) -> void:
		var before: int = stacks
		if now() - c.last_combat_time > 4.0:
			stacks = 0
			_next = now() + 1.0
		elif now() >= _next:
			_next = now() + 1.0
			stacks = mini(stacks + 1, int(n("steps")))
		if stacks != before:
			c.recalc_stats()


## Shoes made of iron.
class IronBoots extends Perk:
	func soften(c: Champion, _source: Entity, amount: float, _type: int) -> float:
		return amount if c.hit_by_ability else amount * (1.0 - n("less"))


# --- Friends -------------------------------------------------------------------------------------------

class VillageDrum extends Perk:
	func use(c: Champion, _point: Vector3) -> String:
		rest(n("every"))
		var strength: float = c.mending(grown(c, "shield"))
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
					friend.heal(c.mending(grown(c, "heal")), c)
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
		guest.heal(c.mending(grown(c, "heal")), c)
		guest.apply_status(GameConst.Status.ATTACK_SPEED, n("speed"), n("time"), c, id)
		Game.current.play_fx("tea", guest.global_position, {"color": Color(0.75, 1.0, 0.60), "from": c.global_position})

	func badge() -> int:
		return 0


class MoonHarp extends Perk:
	func on_aid(c: Champion, friend: Champion, _amount: float) -> void:
		for player: Champion in [c, friend]:
			player.apply_status(GameConst.Status.STRENGTH, n("strength"), n("time"), c, id)
		if is_ready():
			ready_at = now() + 1.0
			Game.current.play_fx("aid", friend.global_position, {"color": Color(0.66, 0.84, 1.0), "from": c.global_position})

	func badge() -> int:
		return 0


class EchoBell extends Perk:
	func on_aid(c: Champion, friend: Champion, amount: float) -> void:
		if not is_ready():
			return
		var other: Champion = null
		for player: Champion in Game.current.champions:
			if player.team == c.team and player != friend and not player.dead and player.health_fraction() < (other.health_fraction() if other else 0.98) \
					and friend.planar_distance_to_point(player.global_position) <= n("reach"):
				other = player
		if other == null:
			return
		ready_at = now() + n("every")
		other.heal(amount * n("part"), c)
		Game.current.play_fx("aid", other.global_position, {"color": Color(0.45, 1.0, 0.62), "from": friend.global_position})

	func badge() -> int:
		return 0


class HerdBanner extends Perk:
	func on_tick(c: Champion, _delta: float) -> void:
		if not is_ready():
			return
		for friend: Champion in Game.current.champions:
			if friend.team == c.team and not friend.dead and friend.health_fraction() < n("below") and now() - friend.last_damaged_time < 0.5 \
					and c.planar_distance_to_point(friend.global_position) <= n("reach"):
				rest(n("every"))
				friend.shield_look("augment", Color(1.0, 0.62, 0.28))
				friend.apply_status(GameConst.Status.SHIELD, c.mending(grown(c, "shield")), n("time"), c, id)
				Game.current.play_fx("aid", friend.global_position, {"color": Color(1.0, 0.62, 0.28), "from": c.global_position})
				return


class ClearSpring extends Perk:
	func use(c: Champion, point: Vector3) -> String:
		var lucky: Champion = c
		var nearest: float = n("near")
		for friend: Champion in Game.current.champions:
			var gap: float = friend.planar_distance_to_point(point)
			if friend.team == c.team and friend != c and not friend.dead and gap < nearest and c.planar_distance_to_point(friend.global_position) <= n("range") + 1.0:
				lucky = friend
				nearest = gap
		rest(n("every"))
		lucky.shake_off()
		lucky.heal(c.mending(grown(c, "heal")), c)
		Game.current.play_fx("heal", lucky.global_position, {"color": Color(0.45, 0.95, 0.95)})
		return ""


# --- Boots ---------------------------------------------------------------------------------------------

class ClearBoots extends Perk:
	func spell_cooldown_factor(_c: Champion, _spell: String) -> float:
		return 1.0 - n("sooner")
