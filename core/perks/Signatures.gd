class_name Signatures
extends RefCounted
## The augments that belong to one hero and change one of its abilities. A champion with such an augment uses a changed
## copy of the ability in the file of the hero. Every computer makes the same copy from the augments of the hero, so
## aiming marks, tooltips and bots know the new numbers. What a number cannot say stands in AugmentPerks.


## The four abilities of the champion as they are now.
static func kit(champion: Champion) -> Array[AbilityData]:
	var abilities: Array[AbilityData] = champion.data.abilities.duplicate()
	for id: String in champion.augments:
		if not AugmentDB.is_own(id) or AugmentDB.AUGMENTS[id]["hero"] != champion.champion_id:
			continue
		var slot: int = AugmentDB.AUGMENTS[id]["slot"]
		var copy: AbilityData = abilities[slot].duplicate()
		_change(id, copy, AugmentDB.AUGMENTS[id])
		copy.description += "\n[color=#%s][b]%s:[/b] %s[/color]" % [AugmentDB.color(id).lightened(0.2).to_html(false), AugmentDB.display_name(id), AugmentDB.text(id)]
		copy.color = AugmentDB.color(id)
		copy.fx_color = abilities[slot].color
		abilities[slot] = copy
	return abilities


static func _change(id: String, ability: AbilityData, v: Dictionary) -> void:
	match id:
		"leader_of_the_pack":
			var charge := ability as DashAbility
			charge.dash_distance *= 1.0 + float(v["further"])
			charge.cast_range *= 1.0 + float(v["further"])
			charge.stops_at_hero = false
		"three_suns", "family_pack", "lemon_tree":
			var shot := ability as ProjectileAbility
			shot.projectile_count = int(v["count"])
			shot.spread_degrees = v["spread"]
			shot.pierce = id == "family_pack"
		"feedback_loop":
			(ability as ProjectileAbility).pierce = true
		"rolls_back", "comes_around":
			(ability as ProjectileAbility).way_back = v["part"]
		"long_day":
			var beam := ability as BeamAbility
			beam.beam_width *= 1.0 + float(v["wider"])
			beam.friend_reach *= 1.0 + float(v["wider"])
			beam.beam_length *= 1.0 + float(v["further"])
			beam.cast_range *= 1.0 + float(v["further"])
			beam.friend_heal = _times(beam.friend_heal, 1.0 + float(v["more"]))
		"checkmate", "garden_set":
			var beam := ability as BeamAbility
			beam.beam_count = int(v["count"])
			beam.beam_spread = v["spread"]
		"reply_all":
			(ability as ConeAbility).cone_degrees = 360.0
		"second_helping", "world_tour", "double_espresso", "whole_squadron":
			var area := ability as AreaAbility
			area.ticks = int(v["count"])
			area.tick_interval = v["every"]
			area.later_part = v["part"]
			area.effects_once = id != "double_espresso"
			area.friend_heal = _times(area.friend_heal, float(v.get("heal", 1.0)))
			area.radius *= 1.0 + float(v.get("wider", 0.0))
		"meteor":
			var area := ability as AreaAbility
			area.radius *= 1.0 + float(v["wider"])
			area.cast_range *= 1.0 + float(v["further"])
			area.pull = v["pull"]
		"moulting_season":
			(ability as FlyoverAbility).ways = int(v["ways"])
		"and_your_friends":
			var rounds := ability as RoundsAbility
			rounds.strikes = int(v["count"])
			rounds.repeat_part = v["part"]
			rounds.reach *= 1.0 + float(v["further"])
		"everybody_is_invited":
			var tent := ability as SelfBuffAbility
			tent.friend_reach = v["reach"]
			tent.friend_shield = _times(tent.shield_amount, float(v["part"]))
			tent.friend_shield_time = tent.shield_duration


## A new list: the old one belongs to the file of the hero.
static func _times(values: PackedFloat32Array, factor: float) -> PackedFloat32Array:
	var list := PackedFloat32Array()
	for value: float in values:
		list.append(value * factor)
	return list
