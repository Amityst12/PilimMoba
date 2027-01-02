class_name AugmentDB
extends RefCounted
## The augments of the Mayhem mode. At four levels every hero picks one of three cards. All players get cards of the
## same tier in the same round. The numbers stand here, the rules in AugmentPerks.
##
## needs: "attacker" (lives from basic attacks), "ranged", "snowball" (carries that spell), "control" (can slow, root
## or stun), "melee", "crowd" (three enemy heroes or more). Without it the card is of little use to the hero and is not
## offered.
## hero + slot: the card belongs to this hero alone and changes this ability of it (see Signatures).
## about: the abilities a common card is about (0 to 3 are Q, W, E and R).
## "{key}" in a text and the brackets behind a name show the keys the player uses for them.
## goal + prize: a quest. The prize is added to the numbers of the hero when the goal is reached.

enum Tier { SILVER, GOLD, PRISMATIC }

const TIER_NAMES: Array[String] = ["Silver", "Gold", "Prismatic"]
const TIER_COLORS: Array[Color] = [Color(0.78, 0.86, 0.95), Color(1.0, 0.78, 0.32), Color(0.92, 0.55, 1.0)]
## The levels at which the cards come, and the odds of the three tiers in each round.
const LEVELS: Array[int] = [3, 7, 11, 15]
const ODDS: Array = [[0.45, 0.40, 0.15], [0.30, 0.45, 0.25], [0.20, 0.45, 0.35], [0.10, 0.40, 0.50]]
const CARDS: int = 3
const REROLLS: int = 1
## How often a card of the hero itself lies among the three, when the tier has one that it does not own yet.
const OWN_CARD_ODDS: float = 0.5

const AUGMENTS: Dictionary = {
	# --- Silver -------------------------------------------------------------------------------
	"thick_hide": {"name": "Thick Hide", "tier": Tier.SILVER, "stats": {"hp": 240, "armor": 15, "mr": 15},
		"text": "+240 health, +15 armor and +15 magic resist."},
	"elephant_on_ice": {"name": "Elephant on Ice", "tier": Tier.SILVER, "stats": {"ms_pct": 0.10, "tenacity": 0.20},
		"text": "10% faster, and slows, roots and stuns are 20% shorter."},
	"sharp_tusks": {"name": "Sharp Tusks", "tier": Tier.SILVER, "stats": {"force": 45},
		"text": "+45 ability power or +27 attack damage, whichever your hero uses."},
	"quick_trunk": {"name": "Quick Trunk", "tier": Tier.SILVER, "needs": "attacker", "stats": {"as": 0.38},
		"text": "+38% attack speed."},
	"cold_blood": {"name": "Cold Blood", "tier": Tier.SILVER, "stats": {"haste": 22},
		"text": "+22 ability haste: your abilities come back much sooner."},
	"snowball_professor": {"name": "Snowball Professor", "tier": Tier.SILVER, "needs": "snowball", "damage": 110.0, "shield": 110.0,
		"shield_grow": 12.0, "faster": 0.5, "time": 3.0,
		"text": "Your snowball is ready {faster%} sooner and hits {damage} harder. Flying to the enemy gives you a shield."},
	"berry_lover": {"name": "Berry Lover", "tier": Tier.SILVER, "more": 0.5, "hp": 35.0, "haste": 0.3, "time": 3.0,
		"text": "Health relics heal you {more%} more, make you {haste%} faster and each one adds {hp} health for good."},
	"golden_trunk": {"name": "Golden Trunk", "tier": Tier.SILVER, "gold": 350.0, "each": 55.0,
		"text": "{gold} gold at once, and {each} more for every takedown."},
	"mosquito_bite": {"name": "Mosquito Bite", "tier": Tier.SILVER, "stats": {"omnivamp": 0.09},
		"text": "Your damage to heroes heals you for 9% of it, to minions for 4%."},
	"cruel_winter": {"name": "Cruel Winter", "tier": Tier.SILVER, "more": 0.15, "below": 0.4,
		"text": "{more%} more damage to enemies below {below%} health."},
	"cold_touch": {"name": "Cold Touch", "tier": Tier.SILVER, "slow": 0.22, "time": 1.3,
		"text": "Your abilities slow whoever they hit by {slow%} for {time} seconds."},
	"porcupine": {"name": "Porcupine", "tier": Tier.SILVER, "back": 0.18, "least": 12.0, "stats": {"armor": 22},
		"text": "+22 armor. Whoever hits you with a basic attack gets {back%} of it back, at least {least} magic damage."},
	"long_trunk": {"name": "Long Trunk", "tier": Tier.SILVER, "needs": "attacker", "ranged": 1.5, "melee": 0.8,
		"text": "Your basic attacks reach {ranged} m further if you shoot, {melee} m if you strike."},
	"second_wind": {"name": "Second Wind", "tier": Tier.SILVER, "below": 0.5, "regen": 0.016,
		"text": "Below half health you win back 1.6% of your health every second."},
	"light_sleeper": {"name": "Light Sleeper", "tier": Tier.SILVER, "sooner": 0.35, "haste": 0.35, "time": 7.0,
		"text": "You are back {sooner%} sooner after falling, and run {haste%} faster on the way."},

	# --- Gold ---------------------------------------------------------------------------------
	"bottomless_trunk": {"name": "Bottomless Trunk", "tier": Tier.GOLD, "stats": {"mana_pct": 1.0, "haste": 10},
		"text": "You have twice as much mana. +10 ability haste."},
	"giant_tamer": {"name": "Giant Tamer", "tier": Tier.GOLD, "more": 0.24, "gap": 1100.0,
		"text": "Up to {more%} more damage to enemies who have more health than you."},
	"ember_tusks": {"name": "Ember Tusks", "tier": Tier.GOLD, "share": 0.024, "time": 3.0, "damage": 12.0,
		"text": "Attacks and abilities set enemies on fire for {damage} and {share%} of their health over {time} seconds."},
	"static_fur": {"name": "Static Fur", "tier": Tier.GOLD, "damage": 34.0, "damage_grow": 5.5, "ad": 0.18, "ap": 0.17, "reach": 5.5,
		"hits": 5.0, "targets": 4.0,
		"text": "Every {hits}th hit lets lightning jump to {targets} enemies nearby."},
	"wounded_elephant": {"name": "Wounded Elephant", "tier": Tier.GOLD, "more": 0.32, "below": 0.4, "drink": 0.14,
		"text": "The less health you have, the harder you hit: up to {more%}. Below {below%} health your damage to heroes also heals you for {drink%}."},
	"never_stops_growing": {"name": "Never Stops Growing", "tier": Tier.GOLD, "hp": 40.0, "minion": 4.0, "size": 0.02,
		"text": "Every takedown gives {hp} health for good and makes you bigger. Every minion that falls near you gives {minion}."},
	"dangerous_thoughts": {"name": "Dangerous Thoughts", "tier": Tier.GOLD, "hit": 1.5, "stats": {"crit": 0.25},
		"text": "+25% critical chance, and your abilities can strike critically for {hit%} damage."},
	"last_bell": {"name": "Last Bell", "tier": Tier.GOLD, "below": 0.08,
		"text": "Enemy heroes whom you bring below {below%} health fall at once."},
	"wrecking_ball": {"name": "Wrecking Ball", "tier": Tier.GOLD, "more": 0.5, "gold": 200.0,
		"text": "{more%} more damage to towers and the nexus. Every tower that falls brings you {gold} gold."},
	"a_big_friend": {"name": "A Big Friend", "tier": Tier.GOLD, "every": 45.0,
		"text": "Every {every} seconds a war elephant of your own joins the fight."},
	"again_again": {"name": "Again! Again!", "tier": Tier.GOLD,
		"about": [0, 1, 2],
		"text": "A takedown makes {key} ready at once."},
	"kick_them_down": {"name": "Kick Them Down", "tier": Tier.GOLD, "more": 0.17,
		"text": "{more%} more damage to enemies who are slowed, rooted, stunned or silenced."},
	"angry_bees": {"name": "Angry Bees", "tier": Tier.GOLD, "damage": 18.0, "damage_grow": 3.2, "ad": 0.08, "ap": 0.09, "bees": 3.0, "reach": 10.0,
		"text": "Every ability lets {bees} bees loose on the enemies closest to you."},
	"brave_heart": {"name": "Brave Heart", "tier": Tier.GOLD, "needs": "control", "shield": 60.0, "shield_grow": 13.0, "time": 3.0, "every": 3.0,
		"text": "Slowing, rooting, stunning or silencing an enemy hero gives you a shield. Once every {every} seconds."},
	"small_but_mighty": {"name": "Small but Mighty", "tier": Tier.GOLD, "stats": {"size": -0.28, "ms_pct": 0.12, "haste": 25, "force": 25},
		"text": "You shrink: harder to hit, 12% faster, +25 ability power or +15 attack damage, and +25 ability haste."},
	"honey_pot": {"name": "Honey Pot", "tier": Tier.GOLD, "most": 120.0, "most_grow": 20.0, "stats": {"heal_power": 0.25, "omnivamp": 0.06},
		"text": "Your heals and shields are 25% stronger, damage to heroes heals you for 6%, and healing above full health becomes a shield."},
	"eagle_eye": {"name": "Eagle Eye", "tier": Tier.GOLD, "needs": "ranged", "more": 0.22, "near": 3.0, "far": 10.0,
		"text": "The further away the enemy, the harder you hit: up to {more%}."},
	"war_drum": {"name": "War Drum", "tier": Tier.GOLD, "haste": 0.10, "speed": 0.22, "reach": 9.0,
		"text": "You and every friend within {reach} m are {haste%} faster and attack {speed%} faster."},

	# --- Prismatic ----------------------------------------------------------------------------
	"colossus": {"name": "Colossus", "tier": Tier.PRISMATIC, "share": 0.022, "stats": {"hp_pct": 0.32, "size": 0.38},
		"text": "You grow into a giant: 32% more health, and your attacks add {share%} of it as damage."},
	"glass_tusks": {"name": "Glass Tusks", "tier": Tier.PRISMATIC, "more": 0.42, "stats": {"hp_pct": -0.22},
		"text": "You deal {more%} more damage, but have 22% less health."},
	"phoenix_feather": {"name": "Phoenix Feather", "tier": Tier.PRISMATIC, "part": 0.55, "time": 2.2, "every": 100.0,
		"text": "When you would fall, you freeze for {time} seconds and rise again with {part%} health. Once every {every} seconds."},
	"echo": {"name": "Echo", "tier": Tier.PRISMATIC, "wait": 1.1,
		"about": [3],
		"text": "Your ultimate ({key}) goes off a second time, for free."},
	"perpetual_motion": {"name": "Perpetual Motion", "tier": Tier.PRISMATIC, "less": 1.0, "every": 0.4,
		"text": "Every ability that hits a hero shortens all your cooldowns by {less} second."},
	"twin_tusks": {"name": "Twin Tusks", "tier": Tier.PRISMATIC, "needs": "attacker", "part": 0.5, "stats": {"as": 0.20},
		"text": "Every basic attack strikes twice, the second time with {part%} of the damage. +20% attack speed."},
	"living_blizzard": {"name": "Living Blizzard", "tier": Tier.PRISMATIC, "damage": 10.0, "damage_grow": 1.7, "share": 0.006, "reach": 4.6,
		"slow": 0.20, "every": 0.5,
		"text": "A snowstorm follows you. It slows everybody around you by {slow%} and hurts them, harder the more health you have."},
	"snow_army": {"name": "Snow Army", "tier": Tier.PRISMATIC, "every": 3.5, "reach": 11.0,
		"text": "An enemy minion that falls near you stands up again and fights for you, one every {every} seconds. War elephants stay down."},
	"endless_hunger": {"name": "Endless Hunger", "tier": Tier.PRISMATIC, "each": 1.0, "takedown": 12.0, "every": 0.8,
		"text": "Hitting a hero gives +1 ability power (or +0.6 attack damage) for good, a takedown +12 (or +7.2). There is no limit."},
	"falling_stars": {"name": "Falling Stars", "tier": Tier.PRISMATIC, "damage": 65.0, "damage_grow": 10.0, "ad": 0.40, "ap": 0.36, "every": 5.0,
		"reach": 11.0, "size": 2.4,
		"text": "In a fight a star falls on an enemy hero every {every} seconds."},
	"unstoppable": {"name": "Unstoppable", "tier": Tier.PRISMATIC, "time": 5.0, "haste": 0.30, "less": 0.30,
		"about": [3],
		"text": "After your ultimate ({key}) nothing can stop you for {time} seconds: no slow, no stun, {haste%} faster, {less%} less damage taken."},
	"jackpot": {"name": "Jackpot", "tier": Tier.PRISMATIC, "gold": 2700.0,
		"text": "{gold} gold. Now."},
	"duck_parade": {"name": "Duck Parade", "tier": Tier.PRISMATIC, "damage": 12.0, "damage_grow": 2.6, "ad": 0.07, "ap": 0.08, "ring": 2.5,
		"every": 0.9, "ducks": 5.0,
		"text": "{ducks} rubber ducks march around you and run over everybody they meet."},
	"black_hole": {"name": "Black Hole", "tier": Tier.PRISMATIC, "reach": 6.0, "wait": 0.35, "stats": {"haste": 15},
		"about": [3],
		"text": "Your ultimate ({key}) first pulls all enemy heroes around its target together. +15 ability haste."},
	"revolution": {"name": "Revolution", "tier": Tier.PRISMATIC, "less": 0.5,
		"about": [3],
		"text": "Your ultimate ({key}) is ready in half the time."},
	"blood_moon": {"name": "Blood Moon", "tier": Tier.PRISMATIC, "more": 0.12, "stats": {"omnivamp": 0.22},
		"text": "All your damage is {more%} higher. Damage to heroes heals you for 22% of it, to minions for 9%."},

	# --- One hero, one ability ------------------------------------------------------------------
	"two_of_a_pack": {"name": "Two of a Pack", "tier": Tier.GOLD, "hero": "erez", "slot": 0, "time": 3.5,
		"text": "Pack Strike ({key}) can be used a second time within {time} seconds."},
	"leader_of_the_pack": {"name": "Leader of the Pack", "tier": Tier.PRISMATIC, "hero": "erez", "slot": 3, "further": 0.5, "back": 0.6, "time": 5.0,
		"text": "Apex Predator Charge ({key}) goes {further%} further and runs over everybody in its way. A takedown soon after gives back {back%} of the wait."},
	"three_suns": {"name": "Three Suns", "tier": Tier.GOLD, "hero": "stephen", "slot": 0, "count": 3.0, "spread": 26.0,
		"text": "Solar Orb ({key}) becomes {count} orbs that fly in a fan."},
	"long_day": {"name": "The Long Day", "tier": Tier.PRISMATIC, "hero": "stephen", "slot": 3, "wider": 1.0, "further": 0.5, "more": 0.5,
		"text": "Radiant Blessing ({key}) is twice as wide, reaches {further%} further and heals {more%} more."},
	"family_pack": {"name": "Family Pack", "tier": Tier.GOLD, "hero": "yakir", "slot": 0, "count": 3.0, "spread": 30.0,
		"text": "Energy Drink Toss ({key}) throws {count} cans, and they fly through everybody."},
	"second_helping": {"name": "Second Helping", "tier": Tier.PRISMATIC, "hero": "yakir", "slot": 3, "count": 3.0, "every": 1.1, "part": 0.5, "heal": 0.6,
		"text": "The Grand Feast ({key}) is served {count} times in a row. The later servings deal {part%} of the damage, and every one heals your friends for {heal%}."},
	"feedback_loop": {"name": "Feedback Loop", "tier": Tier.GOLD, "hero": "amit", "slot": 0, "less": 0.7,
		"text": "Rock Powerchord ({key}) flies through everybody, and every basic attack brings it back {less} seconds sooner."},
	"world_tour": {"name": "World Tour", "tier": Tier.PRISMATIC, "hero": "amit", "slot": 3, "count": 5.0, "every": 0.8, "part": 0.3,
		"text": "Grand Concert ({key}) does not stop after the first song: it goes on for 3 more seconds and strikes 4 more times for {part%} of the damage."},
	"double_espresso": {"name": "Double Espresso", "tier": Tier.GOLD, "hero": "nissim", "slot": 2, "count": 2.0, "every": 0.9, "part": 0.8, "wider": 0.25,
		"text": "Coffee Break ({key}) is {wider%} larger and is poured a second time, for {part%} of the damage."},
	"checkmate": {"name": "Checkmate", "tier": Tier.PRISMATIC, "hero": "nissim", "slot": 3, "count": 3.0, "spread": 44.0,
		"text": "Master Plan ({key}) fires {count} beams at once. Whoever is hit by one of them has nowhere to go."},
	"full_belly": {"name": "Full Belly", "tier": Tier.GOLD, "hero": "rogo", "slot": 1, "share": 0.09, "reach": 3.6, "wait": 2.5,
		"text": "{wait} seconds after Iron Belly ({key}) it bursts and deals {share%} of your health as magic damage to everybody around you."},
	"meteor": {"name": "Meteor", "tier": Tier.PRISMATIC, "hero": "rogo", "slot": 3, "further": 0.6, "wider": 0.25, "pull": 0.35,
		"text": "Cataclysmic Crush ({key}) reaches {further%} further, is {wider%} larger and pulls all enemy heroes into its middle."},
	"mirror_mirror": {"name": "Mirror, Mirror", "tier": Tier.GOLD, "hero": "edgy", "slot": 1, "back": 0.3, "time": 3.5,
		"text": "For {time} seconds after Mirror Sheen ({key}), {back%} of the damage heroes do to you goes back to them."},
	"everybody_is_invited": {"name": "Everybody Is Invited", "tier": Tier.PRISMATIC, "hero": "edgy", "slot": 3, "part": 0.5, "reach": 7.0,
		"text": "Yogev ({key}) shelters your friends as well: everybody within {reach} m gets {part%} of the shield."},
	"rolls_back": {"name": "It Rolls Back", "tier": Tier.GOLD, "hero": "duckduck", "slot": 0, "part": 0.7,
		"text": "Jachnun Roll ({key}) turns around at its end, rolls back to you and hits a second time for {part%} of the damage."},
	"reply_all": {"name": "Reply All", "tier": Tier.PRISMATIC, "hero": "duckduck", "slot": 3,
		"text": "Report ({key}) is not only heard in front of you: it hits everybody around you."},
	"comes_around": {"name": "What Goes Around", "tier": Tier.GOLD, "hero": "oran", "slot": 0, "part": 0.7,
		"text": "Flying Wrench ({key}) turns around at its end and flies back to you: it repairs your friends again and hits a second time for {part%} of the damage."},
	"whole_squadron": {"name": "The Whole Squadron", "tier": Tier.PRISMATIC, "hero": "oran", "slot": 3, "count": 3.0, "every": 0.5, "part": 0.5, "wider": 0.2,
		"text": "Eye in the Sky ({key}) is {wider%} larger and sends {count} drones. The first one stuns, the other two follow close behind for {part%} of the damage each."},
	"lemon_tree": {"name": "Lemon Tree", "tier": Tier.GOLD, "hero": "rotem", "slot": 0, "count": 3.0, "spread": 26.0,
		"text": "Lemon Quill ({key}) throws {count} quills in a fan. Each enemy is hit once."},
	"moulting_season": {"name": "Moulting Season", "tier": Tier.PRISMATIC, "hero": "rotem", "slot": 3, "ways": 2.0,
		"text": "The Great Aria ({key}) turns around at the end and flies back: she hits and stuns once more, and sheds as many balls again."},
	"garden_set": {"name": "The Whole Garden Set", "tier": Tier.GOLD, "hero": "luria", "slot": 0, "count": 3.0, "spread": 56.0,
		"text": "Plastic Chair ({key}) brings {count} chairs down in a fan. Each enemy is hit once."},
	"and_your_friends": {"name": "And Your Friends Too", "tier": Tier.PRISMATIC, "hero": "luria", "slot": 3, "count": 6.0, "part": 0.4, "further": 0.3,
		"text": "What Are You Looking At? ({key}) strikes {count} times instead of 3 and reaches {further%} further from one hero to the next. Further blows to the same hero deal {part%}."},

	# --- Quests ---------------------------------------------------------------------------------
	"long_migration": {"name": "The Long Migration", "tier": Tier.SILVER, "goal": 600.0, "stats": {"hp": 60}, "prize": {"ms_pct": 0.15, "hp": 340},
		"text": "+60 health. Quest: walk {goal} metres. Then you are 15% faster and have 340 more health, for good."},
	"hunting_season": {"name": "Hunting Season", "tier": Tier.GOLD, "goal": 14.0, "stats": {"force": 15}, "prize": {"force": 65, "omnivamp": 0.10},
		"text": "+15 ability power or +9 attack damage. Quest: take part in {goal} takedowns. Then +65 or +39 more, and your damage to heroes heals you for 10% of it."},
	"shield_of_the_herd": {"name": "Shield of the Herd", "tier": Tier.GOLD, "goal": 15000.0, "stats": {"hp": 120}, "prize": {"hp": 520, "armor": 35, "mr": 35},
		"text": "+120 health. Quest: take {goal} damage. Then +520 health, +35 armor and +35 magic resist."},
	"the_big_five": {"name": "The Big Five", "tier": Tier.PRISMATIC, "needs": "crowd", "goal": 5.0, "more": 0.18, "stats": {"force": 25},
		"prize": {"hp": 450, "haste": 20, "size": 0.12},
		"text": "+25 ability power or +15 attack damage. Quest: take part in the fall of every enemy hero once. Then {more%} more damage, +450 health and +20 ability haste."},
}

static var _icons: Dictionary = {}


static func exists(id: String) -> bool:
	return AUGMENTS.has(id)


static func tier(id: String) -> int:
	return int(AUGMENTS.get(id, {}).get("tier", Tier.SILVER))


static func display_name(id: String) -> String:
	return String(AUGMENTS.get(id, {}).get("name", id))


## The keys of the abilities the card is about: "R", "Q, W and E", or nothing.
static func keys(id: String) -> String:
	var entry: Dictionary = AUGMENTS.get(id, {})
	var slots: Array = [entry["slot"]] if entry.has("slot") else entry.get("about", [])
	var names: Array = slots.map(func(slot: int) -> String: return Keys.label("ability_" + "qwer"[slot]))
	if names.size() < 2:
		return "".join(names)
	return ", ".join(names.slice(0, -1)) + " and " + String(names[-1])


## The name with the ability it is about: "Two of a Pack (Q)".
static func title(id: String) -> String:
	var about: String = keys(id)
	return display_name(id) if about.is_empty() else "%s (%s)" % [display_name(id), about.replace(" and ", ", ")]


static func color(id: String) -> Color:
	return TIER_COLORS[tier(id)]


static func text(id: String) -> String:
	return Wording.fill(String(AUGMENTS[id]["text"]), AUGMENTS[id], {"key": keys(id)})


static func describe(id: String) -> String:
	return "[b][color=#%s]%s[/color][/b]  [color=#9aa4b2](%s)[/color]\n%s" % [color(id).lightened(0.2).to_html(false),
			title(id), TIER_NAMES[tier(id)], text(id)]


static func icon(id: String) -> Texture2D:
	if not _icons.has(id):
		var path: String = "res://assets/icons/augments/%s.png" % id
		_icons[id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _icons[id]


static func draw_tier(round_index: int) -> int:
	var dice: float = randf()
	var odds: Array = ODDS[clampi(round_index, 0, ODDS.size() - 1)]
	for i: int in range(odds.size()):
		dice -= float(odds[i])
		if dice < 0.0:
			return i
	return Tier.GOLD


## Whether the card is worth something for this hero.
static func suits(id: String, champion: Champion) -> bool:
	if AUGMENTS[id].has("hero"):
		return AUGMENTS[id]["hero"] == champion.champion_id
	match String(AUGMENTS[id].get("needs", "")):
		"crowd": return Game.current.champions.filter(func(other: Champion) -> bool: return other.team != champion.team).size() >= 3
		"attacker": return champion.is_attacker()
		"ranged": return champion.data.is_ranged()
		"melee": return not champion.data.is_ranged()
		"snowball": return champion.spells.has("snowball")
		"control": return champion.can_control()
	return true


## New cards for a hero that it does not have. Cards it has `seen` come only when there are not enough others, `never` not at all.
static func draw(champion: Champion, wanted_tier: int, count: int, seen: PackedStringArray = [], never: PackedStringArray = []) -> PackedStringArray:
	var pool: Array[String] = []
	var old: Array[String] = []
	for id: String in AUGMENTS:
		if tier(id) == wanted_tier and not champion.augments.has(id) and not never.has(id) and suits(id, champion):
			(old if seen.has(id) else pool).append(id)
	pool.shuffle()
	old.shuffle()
	if pool.size() < count:
		pool.append_array(old.slice(0, count - pool.size()))
	var cards := PackedStringArray(pool.slice(0, count))
	# The card that only this hero can get is the one everybody hopes for.
	if randf() < OWN_CARD_ODDS and not cards.is_empty():
		for id: String in pool:
			if is_own(id) and not cards.has(id):
				cards[randi() % cards.size()] = id
				break
	return cards


## Belongs to one hero and changes one of its abilities.
static func is_own(id: String) -> bool:
	return AUGMENTS.get(id, {}).has("slot")


## What a quest asks for, for a hero with that many enemies.
static func goal(id: String, enemies: int) -> float:
	var all: float = float(AUGMENTS[id].get("goal", 1.0))
	return minf(all, maxf(1.0, enemies)) if id == "the_big_five" else all


## How far a quest is, by the number on its icon.
static func quest_line(id: String, badge: int, enemies: int) -> String:
	if badge == Perk.DONE:
		return "\n[color=#73f280][b]Quest complete. The prize is yours.[/b][/color]"
	var all: int = int(goal(id, enemies))
	return "\n[color=#ffcf5c][b]%d of %d[/b][/color]" % [all - clampi(badge, 0, all), all]


static func is_quest(id: String) -> bool:
	return AUGMENTS.get(id, {}).has("prize")
