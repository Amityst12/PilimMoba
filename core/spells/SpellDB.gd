class_name SpellDB
extends RefCounted
## The two spells every player takes into the match besides the abilities of the hero (keys D and F).

const DEFAULT: PackedStringArray = ["flash", "snowball"]
## Seconds in which the hero can still jump after its snowball.
const MARK_TIME: float = 3.5
const RIDE_SPEED: float = 30.0

## power: at level 0, grow: more per level. "aim" is one of AbilityData.Targeting.
const SPELLS: Dictionary = {
	"flash": {"name": "Flash", "aim": AbilityData.Targeting.POINT, "range": 5.5, "cooldown": 110.0, "color": Color(1.0, 0.85, 0.30),
		"text": "Blink {range} m towards the cursor. Out of trouble, or right into it."},
	"snowball": {"name": "Snowball", "aim": AbilityData.Targeting.DIRECTION, "range": 17.0, "cooldown": 40.0, "color": Color(0.75, 0.92, 1.0),
		"power": 20.0, "grow": 8.0,
		"text": "Throw a snowball that deals {amount} true damage to the first enemy it meets. Press again to fly to that enemy."},
	"ghost": {"name": "Stampede", "aim": AbilityData.Targeting.NONE, "range": 0.0, "cooldown": 95.0, "color": Color(0.45, 0.85, 1.0),
		"haste": 0.32, "time": 9.0,
		"text": "Run {haste%} faster for {time} seconds."},
	"heal": {"name": "Warm Tea", "aim": AbilityData.Targeting.NONE, "range": 9.0, "cooldown": 110.0, "color": Color(0.40, 1.0, 0.50),
		"power": 80.0, "grow": 15.0, "haste": 0.3, "time": 1.5,
		"text": "Heals you and your most wounded friend nearby by {amount} and makes both {haste%} faster for a moment."},
	"barrier": {"name": "Barrier", "aim": AbilityData.Targeting.NONE, "range": 0.0, "cooldown": 95.0, "color": Color(1.0, 0.72, 0.35),
		"power": 110.0, "grow": 22.0, "time": 2.5,
		"text": "A shield that swallows {amount} damage for {time} seconds."},
	"ignite": {"name": "Ignite", "aim": AbilityData.Targeting.UNIT, "range": 6.0, "cooldown": 95.0, "color": Color(1.0, 0.42, 0.15),
		"power": 60.0, "grow": 22.0, "wound": 0.4, "time": 5.0,
		"text": "Sets an enemy hero on fire: {amount} true damage over {time} seconds, and healing works {wound%} worse on it."},
	"exhaust": {"name": "Exhaust", "aim": AbilityData.Targeting.UNIT, "range": 6.5, "cooldown": 110.0, "color": Color(0.85, 0.65, 0.30),
		"slow": 0.38, "weaken": 0.45, "time": 3.5,
		"text": "An enemy hero gets {slow%} slower and deals {weaken%} less damage for {time} seconds."},
	"cleanse": {"name": "Shake It Off", "aim": AbilityData.Targeting.NONE, "range": 0.0, "cooldown": 100.0, "color": Color(0.80, 0.95, 1.0),
		"time": 1.5,
		"text": "Shakes off every slow, root, stun, silence and burn, even while stunned. For {time} seconds nothing can hold you."},
}

static var _abilities: Dictionary = {}


static func exists(id: String) -> bool:
	return SPELLS.has(id)


## Two different spells that exist, or the usual pair.
static func checked(ids: PackedStringArray) -> PackedStringArray:
	return ids if ids.size() == 2 and ids[0] != ids[1] and exists(ids[0]) and exists(ids[1]) else DEFAULT


static func amount(id: String, level: int) -> float:
	return float(SPELLS[id].get("power", 0.0)) + float(SPELLS[id].get("grow", 0.0)) * float(level)


static func display_name(id: String) -> String:
	return String(SPELLS.get(id, {}).get("name", id))


static func color(id: String) -> Color:
	return SPELLS.get(id, {}).get("color", Color.WHITE)


static func icon(id: String) -> Texture2D:
	var path: String = "res://assets/icons/spells/%s.png" % id
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func describe(id: String, level: int) -> String:
	var spell: Dictionary = SPELLS[id]
	return "[b][color=#%s]%s[/color][/b]\n[color=#c8c8c8]%d s cooldown[/color]\n%s" % [(spell["color"] as Color).lightened(0.3).to_html(false),
			spell["name"], roundi(spell["cooldown"]), Wording.fill(spell["text"], spell, {"amount": roundi(amount(id, level))})]


## The spell in the form of an ability, so that aiming works the same way.
static func as_ability(id: String) -> AbilityData:
	if not SPELLS.has(id):
		return null
	if not _abilities.has(id):
		var ability := AbilityData.new()
		ability.id = StringName(id)
		ability.display_name = SPELLS[id]["name"]
		ability.targeting = SPELLS[id]["aim"]
		ability.cast_range = SPELLS[id]["range"]
		ability.indicator_size = 1.3 if id == "snowball" else 1.0
		ability.color = SPELLS[id]["color"]
		_abilities[id] = ability
	return _abilities[id]


# --- Casting (server) -----------------------------------------------------------------------

static func cast(c: Champion, index: int, point: Vector3, target_id: int) -> String:
	if index < 0 or index >= c.spells.size():
		return "invalid"
	var id: String = c.spells[index]
	var game := Game.current
	if id == "snowball" and c.spell_mark >= 0:
		return _ride(c, index)
	if c.spell_ends[index] > game.game_time:
		return "cooldown"
	if c.statuses.stasis or (c.statuses.stunned and id != "cleanse"):
		return "stunned"
	if c.is_dashing() or c.carried:
		return c.cast_soon(Champion.SPELL_SLOT + index, point, target_id)
	var spell: Dictionary = SPELLS[id]
	var strength: float = amount(id, c.level)
	var time: float = float(spell.get("time", 0.0))
	var from: Vector3 = c.flat_position()
	var to: Vector3 = from
	var target: Champion = null
	if int(spell["aim"]) == AbilityData.Targeting.UNIT:
		target = game.get_entity(target_id) as Champion
		if target == null or not target.is_targetable_by(c.team):
			return "no_target"
		if c.edge_distance_to(target) > float(spell["range"]):
			return c.walk_and_cast(Champion.SPELL_SLOT + index, target_id)
		to = target.flat_position()
	match id:
		"flash":
			to = game.clamp_to_navmesh(from + (Vector3(point.x, 0.0, point.z) - from).limit_length(float(spell["range"])))
			c.blink_to(to)
			c.face_point(to + (to - from))
		"snowball":
			var dir: Vector3 = AbilityData.aim_direction(c, point)
			to = from + dir * float(spell["range"])
			c.face_point(to)
			_throw(c, dir, float(spell["range"]), strength)
		"ghost":
			c.apply_status(GameConst.Status.HASTE, float(spell["haste"]), time, c, &"ghost")
		"heal":
			var friend: Champion = _most_wounded(c, float(spell["range"]))
			for lucky: Champion in [c, friend]:
				if lucky:
					lucky.heal(c.mending(strength), c)
					c.aided(lucky, c.mending(strength))
					lucky.apply_status(GameConst.Status.HASTE, float(spell["haste"]), time, c, &"heal")
					game.play_fx("heal", lucky.global_position, {"color": spell["color"]})
		"barrier":
			c.shield_look("barrier", spell["color"])
			c.apply_status(GameConst.Status.SHIELD, c.mending(strength), time, c, &"barrier")
		"ignite":
			target.burn(c, strength, time, GameConst.DamageType.TRUE, &"ignite")
			target.apply_status(GameConst.Status.WOUND, float(spell["wound"]), time, c, &"ignite")
		"exhaust":
			target.apply_status(GameConst.Status.SLOW, float(spell["slow"]), time, c, &"exhaust")
			target.apply_status(GameConst.Status.WEAKEN, float(spell["weaken"]), time, c, &"exhaust")
		"cleanse":
			c.shake_off()
			c.apply_status(GameConst.Status.STEADY, 0.0, time, c, &"cleanse")
	var ends: PackedFloat32Array = c.spell_ends.duplicate()
	ends[index] = game.game_time + float(spell["cooldown"]) * c.spell_cooldown_factor(id)
	c.spell_ends = ends
	c.cancel_recall()
	game.on_spell_cast(c, id, from, to)
	for perk: Perk in c.perks:
		perk.on_spell(c, StringName(id))
	return ""


static func _most_wounded(c: Champion, reach: float) -> Champion:
	var best: Champion = null
	for ally: Champion in Game.current.champions:
		if ally != c and ally.team == c.team and not ally.dead and ally.health < ally.max_health \
				and c.planar_distance_to_point(ally.global_position) <= reach \
				and (best == null or ally.health_fraction() < best.health_fraction()):
			best = ally
	return best


static func _throw(c: Champion, dir: Vector3, reach: float, damage: float) -> void:
	var ball: Projectile = Game.current.spawn_projectile({
		"style": "snowball", "pos": c.flat_position() + dir * 0.7 + Vector3(0.0, 0.9, 0.0), "dir": dir, "speed": 26.0,
		"range": reach, "radius": 0.65, "team": c.team, "color": Color(0.85, 0.95, 1.0),
	})
	if ball == null:
		return
	ball.on_hit = func(_ball: Projectile, hit: Entity) -> bool:
		if not is_instance_valid(c) or Game.current == null:
			return true
		var bonus: float = 0.0
		for perk: Perk in c.perks:
			bonus += perk.on_snowball(c, hit)
		hit.take_damage(damage + bonus, GameConst.DamageType.TRUE, c, true, &"snowball", true)
		if not hit.dead:
			c.mark(hit, MARK_TIME)
		Game.current.play_fx("snow_hit", hit.global_position + Vector3(0.0, 0.9, 0.0), {"color": Color(0.85, 0.95, 1.0)})
		return true


## Second press: the hero flies to whoever wears its snowball.
static func _ride(c: Champion, index: int) -> String:
	var target: Entity = Game.current.get_entity(c.spell_mark)
	if target == null or target.dead:
		c.spell_mark = -1
		return "no_target"
	if c.statuses.stunned:
		return "stunned"
	if c.statuses.rooted:
		return "rooted"
	if c.is_dashing() or c.carried:
		return c.cast_soon(Champion.SPELL_SLOT + index, target.global_position, target.net_id)
	c.spell_mark = -1
	var from: Vector3 = c.flat_position()
	c.start_dash({"mode": "target", "target_id": target.net_id, "speed": RIDE_SPEED, "max_time": 1.4, "on_arrive": func() -> void:
		if is_instance_valid(c) and is_instance_valid(target) and not c.dead and not target.dead:
			Game.current.play_fx("impact", target.global_position, {"color": Color(0.8, 0.94, 1.0), "radius": 1.8})
			for perk: Perk in c.perks:
				perk.on_ride(c, target)
			c.order_attack(target)})
	Game.current.on_spell_cast(c, "ride", from, target.flat_position())
	return ""
