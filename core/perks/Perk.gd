class_name Perk
extends RefCounted
## A rule that an item or an augment adds to one champion. Only the server keeps these objects and calls the hooks.
## Damage dealt by a perk is marked as a proc, and procs never set off other perks: nothing goes round in circles.

var id: StringName
## The numbers from the table of the item or augment.
var v: Dictionary = {}
## Plain numbers of an augment. (Those of items are added up by ItemDB, because two copies count twice.)
var stats: Dictionary = {}
var stacks: int = 0
var ready_at: float = 0.0


# --- Hooks ---------------------------------------------------------------------------

## Adds to the sums of Champion.recalc_stats. Keys ending in "_pct" multiply the result of all the others.
func add_stats(_c: Champion, total: Dictionary) -> void:
	for key: String in stats:
		plus(total, key, stats[key])


## The augment was chosen just now.
func on_gain(_c: Champion) -> void:
	pass


func on_tick(_c: Champion, _delta: float) -> void:
	pass


## A basic attack lands. Returns extra damage of the same blow.
func on_attack(_c: Champion, _target: Entity) -> float:
	return 0.0


## Changes the damage of the owner before armor.
func boost(_c: Champion, _target: Entity, amount: float, _damage_type: int, _is_ability: bool) -> float:
	return amount


## Changes the damage the owner takes, after armor.
func soften(_c: Champion, _source: Entity, amount: float, _damage_type: int) -> float:
	return amount


## The owner has dealt damage with an attack or an ability.
func on_dealt(_c: Champion, _target: Entity, _amount: float, _damage_type: int, _is_ability: bool) -> void:
	pass


func on_hurt(_c: Champion, _source: Entity, _amount: float, _is_ability: bool) -> void:
	pass


func on_cast(_c: Champion, _slot: int, _point: Vector3, _target: Entity) -> void:
	pass


## What is left of the cooldown of an ability, 1 = all of it.
func cooldown_factor(_c: Champion, _slot: int) -> float:
	return 1.0


func spell_cooldown_factor(_c: Champion, _spell: String) -> float:
	return 1.0


## The snowball of the owner hits. Returns extra damage.
func on_snowball(_c: Champion, _target: Entity) -> float:
	return 0.0


## The owner arrives at whoever it threw its snowball at.
func on_ride(_c: Champion, _target: Entity) -> void:
	pass


## The owner picked up a health relic. Returns what it adds to the healing (0.5 = half more).
func on_relic(_c: Champion) -> float:
	return 0.0


func on_spell(_c: Champion, _spell: StringName) -> void:
	pass


## The owner has slowed, rooted, stunned or silenced an enemy champion.
func on_control(_c: Champion, _target: Entity, _kind: int) -> void:
	pass


## An enemy champion died and the owner had a part in it.
func on_takedown(_c: Champion, _victim: Champion, _is_kill: bool) -> void:
	pass


## The team of the owner destroyed a tower.
func on_tower(_c: Champion) -> void:
	pass


## An enemy minion died near the owner.
func on_minion_death(_c: Champion, _minion: Minion, _own_kill: bool) -> void:
	pass


## What is left of the time until the owner is back.
func respawn_factor(_c: Champion) -> float:
	return 1.0


## The owner was healed; `over` is what went beyond full health.
func on_healed(_c: Champion, _amount: float, _over: float) -> void:
	pass


## The owner has healed or shielded a friend with an ability or a hero spell, never with another perk.
func on_aid(_c: Champion, _friend: Champion, _amount: float) -> void:
	pass


## Return true to keep the owner alive.
func before_death(_c: Champion, _killer: Entity) -> bool:
	return false


func on_respawn(_c: Champion) -> void:
	pass


## Used by its key, for items. Returns "" or an error code.
func use(_c: Champion, _point: Vector3) -> String:
	return "invalid"


# --- Tools ---------------------------------------------------------------------------

static func plus(total: Dictionary, key: String, value: float) -> void:
	total[key] = float(total.get(key, 0.0)) + value


## A number of the table.
func n(key: String) -> float:
	return float(v.get(key, 0.0))


## A number of the table that grows with the level: "damage" and "damage_grow".
func grown(c: Champion, key: String) -> float:
	return n(key) + n(key + "_grow") * float(c.level)


func enemies(c: Champion, reach: float) -> Array[Champion]:
	var list: Array[Champion] = []
	for other: Champion in Game.current.champions:
		if other.can_be_hit_by(c.team) and c.edge_distance_to(other) <= reach:
			list.append(other)
	return list


func later(seconds: float, action: Callable) -> void:
	Game.current.get_tree().create_timer(seconds, false).timeout.connect(func() -> void:
		if Game.current != null and Game.current.is_playing():
			action.call())


func now() -> float:
	return Game.current.game_time if Game.current else 0.0


func is_ready() -> bool:
	return now() >= ready_at


func rest(seconds: float) -> void:
	ready_at = now() + seconds


## Damage of the perk itself.
func hurt(c: Champion, target: Entity, amount: float, damage_type: int = GameConst.DamageType.MAGIC) -> float:
	if not is_instance_valid(target) or target.dead:
		return 0.0
	return target.take_damage(amount, damage_type, c, true, id, true)


## Whichever of the two the hero has more of decides the strength of a perk, so that every hero can use it.
static func power(c: Champion, ad: float, ap: float) -> float:
	return maxf(c.attack_damage * ad, c.ability_power * ap)


## On the icon of a quest whose goal is reached.
const DONE: int = 1000000


## Positive: a number on the icon. Negative: seconds until it is ready. 0: nothing.
func badge() -> int:
	var wait: float = ready_at - now()
	return -ceili(wait) if wait > 0.0 else stacks
