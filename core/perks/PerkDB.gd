class_name PerkDB
extends RefCounted
## Makes the rule of an item or augment from its id. The rules are inner classes named after the id:
## "giant_tamer" is AugmentPerks.GiantTamer.

static var _rules: Dictionary = {}


static func rule(id: String) -> GDScript:
	if _rules.is_empty():
		for script: GDScript in [AugmentPerks, ItemPerks]:
			var classes: Dictionary = script.get_script_constant_map()
			for entry: StringName in classes:
				if classes[entry] is GDScript:
					_rules[String(entry).to_snake_case()] = classes[entry]
	return _rules.get(id)


## Null for an item that only has numbers.
static func make(id: String) -> Perk:
	var script: GDScript = rule(id)
	var is_augment: bool = AugmentDB.AUGMENTS.has(id)
	if script == null and not is_augment:
		return null
	var perk: Perk = script.new() if script else Perk.new()
	perk.id = StringName(id)
	perk.v = AugmentDB.AUGMENTS[id] if is_augment else ItemDB.get_item(id)
	if is_augment:
		perk.stats = AugmentDB.AUGMENTS[id].get("stats", {})
	return perk
