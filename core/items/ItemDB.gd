class_name ItemDB
extends RefCounted
## Everything the shop sells. What an item does beyond its numbers is a rule in ItemPerks, named after its id; the
## numbers of the rule stand here and fill the holes of the text (see Wording).
##
##   from    the parts it is made of. Parts in the bag are used up and make it cheaper.
##   stats   plain numbers, see Champion.recalc_stats. Keys ending in "_pct" are fractions of the whole.
##   active  what the key of the item is called. "aim" and "range" say where it points, "frees" that it works while stunned,
##           "when" tells the bots what it is good for.

enum Tier { START, BASIC, EPIC, LEGENDARY, BOOTS }

const TIER_NAMES: Array[String] = ["TO START WITH", "BASIC", "EPIC", "LEGENDARY", "BOOTS"]
const KINDS: Array[String] = ["attack", "magic", "tank", "friends"]

const POINT: int = AbilityData.Targeting.POINT

const ITEMS: Dictionary = {
	# --- To start with: strong at once, but nothing is made of them ---
	"guardian_hammer": {"name": "Guardian's Hammer", "tier": Tier.START, "cost": 950, "for": "attack",
		"stats": {"ad": 20, "hp": 150, "omnivamp": 0.06}},
	"guardian_orb": {"name": "Guardian's Orb", "tier": Tier.START, "cost": 950, "for": "magic",
		"stats": {"ap": 38, "hp": 150, "mana_regen": 3.0}},
	"guardian_horn": {"name": "Guardian's Horn", "tier": Tier.START, "cost": 950, "for": "tank",
		"stats": {"hp": 300, "hp_regen": 4.0},
		"less": 11.0, "part": 0.4,
		"text": "Every blow you take is up to {less} weaker."},
	"guardian_bell": {"name": "Guardian's Bell", "tier": Tier.START, "cost": 950, "for": "friends",
		"stats": {"hp": 150, "haste": 10, "heal_power": 0.1, "mana_regen": 3.0}},

	# --- Basic ---
	"long_sword": {"name": "Long Sword", "tier": Tier.BASIC, "cost": 350, "for": "attack", "stats": {"ad": 11}},
	"dagger": {"name": "Dagger", "tier": Tier.BASIC, "cost": 300, "for": "attack", "stats": {"as": 0.13}},
	"lucky_claw": {"name": "Lucky Claw", "tier": Tier.BASIC, "cost": 500, "for": "attack", "stats": {"crit": 0.15}},
	"vampire_fang": {"name": "Vampire Fang", "tier": Tier.BASIC, "cost": 500, "for": "attack", "stats": {"ad": 8, "lifesteal": 0.07}},
	"amp_tome": {"name": "Amplifying Tome", "tier": Tier.BASIC, "cost": 400, "for": "magic", "stats": {"ap": 21}},
	"sapphire_crystal": {"name": "Sapphire Crystal", "tier": Tier.BASIC, "cost": 300, "for": "magic friends", "stats": {"mana": 250, "mana_regen": 1.0}},
	"ruby_crystal": {"name": "Ruby Crystal", "tier": Tier.BASIC, "cost": 400, "for": "tank", "stats": {"hp": 150}},
	"cloth_armor": {"name": "Cloth Armor", "tier": Tier.BASIC, "cost": 300, "for": "tank", "stats": {"armor": 16}},
	"null_mantle": {"name": "Null-Magic Mantle", "tier": Tier.BASIC, "cost": 400, "for": "tank", "stats": {"mr": 21}},

	# --- Epic ---
	"war_hammer": {"name": "War Hammer", "tier": Tier.EPIC, "cost": 950, "for": "attack", "from": ["long_sword", "long_sword"],
		"stats": {"ad": 24, "haste": 10}},
	"serrated_tooth": {"name": "Serrated Tooth", "tier": Tier.EPIC, "cost": 950, "for": "attack", "from": ["long_sword", "long_sword"],
		"stats": {"ad": 24, "lethality": 8}},
	"hunters_quiver": {"name": "Hunter's Quiver", "tier": Tier.EPIC, "cost": 1000, "for": "attack", "from": ["dagger", "lucky_claw"],
		"stats": {"as": 0.2, "crit": 0.15}},
	"blast_stone": {"name": "Blast Stone", "tier": Tier.EPIC, "cost": 950, "for": "magic", "from": ["amp_tome", "amp_tome"],
		"stats": {"ap": 50}},
	"frost_orb": {"name": "Frost Orb", "tier": Tier.EPIC, "cost": 1000, "for": "magic", "from": ["amp_tome", "sapphire_crystal"],
		"stats": {"ap": 35, "mana": 300, "haste": 10}},
	"giants_belt": {"name": "Giant's Belt", "tier": Tier.EPIC, "cost": 900, "for": "tank", "from": ["ruby_crystal"],
		"stats": {"hp": 350}},
	"chain_mail": {"name": "Chain Mail", "tier": Tier.EPIC, "cost": 800, "for": "tank", "from": ["cloth_armor", "cloth_armor"],
		"stats": {"armor": 40}},
	"spectral_shawl": {"name": "Spectral Shawl", "tier": Tier.EPIC, "cost": 1000, "for": "tank", "from": ["null_mantle", "ruby_crystal"],
		"stats": {"hp": 180, "mr": 32}},
	"ember_cinder": {"name": "Ember Cinder", "tier": Tier.EPIC, "cost": 950, "for": "tank", "from": ["ruby_crystal", "ruby_crystal"],
		"stats": {"hp": 280},
		"damage": 9.0, "damage_grow": 0.8, "share": 0.0, "reach": 3.0,
		"text": "Embers burn everybody around you a little."},
	"mercy_charm": {"name": "Mercy Charm", "tier": Tier.EPIC, "cost": 800, "for": "friends", "from": ["sapphire_crystal", "sapphire_crystal"],
		"stats": {"haste": 10, "mana_regen": 2.5, "heal_power": 0.08}},
	"herb_pouch": {"name": "Herb Pouch", "tier": Tier.EPIC, "cost": 900, "for": "friends magic", "from": ["amp_tome", "sapphire_crystal"],
		"stats": {"ap": 25, "heal_power": 0.08, "mana_regen": 2.0}},
	"river_stone": {"name": "River Stone", "tier": Tier.EPIC, "cost": 900, "for": "tank", "from": ["ruby_crystal", "sapphire_crystal"],
		"stats": {"hp": 200, "mana": 300, "haste": 10}},

	# --- Legendary: attack ---
	"blade_of_ruin": {"name": "Blade of Ruin", "tier": Tier.LEGENDARY, "cost": 2700, "for": "attack",
		"from": ["vampire_fang", "hunters_quiver", "long_sword"],
		"stats": {"ad": 35, "as": 0.25, "lifesteal": 0.1},
		"melee": 0.065, "ranged": 0.04, "most": 60.0,
		"text": "Every basic attack bites off {melee%} of the health your target has left ({ranged%} if you shoot). At most {most} on minions."},
	"storm_bow": {"name": "Storm Bow", "tier": Tier.LEGENDARY, "cost": 2600, "for": "attack", "from": ["hunters_quiver", "dagger", "dagger"],
		"stats": {"as": 0.45, "crit": 0.2, "ms": 0.3},
		"part": 0.35, "bolts": 2, "reach": 5.0,
		"text": "Basic attacks also send lightning to {bolts} enemies next to your target, each for {part%} of your attack damage."},
	"endless_tusk": {"name": "Endless Tusk", "tier": Tier.LEGENDARY, "cost": 3000, "for": "attack", "from": ["war_hammer", "lucky_claw", "long_sword"],
		"stats": {"ad": 55, "crit": 0.25, "crit_damage": 0.4}},
	"hunters_pike": {"name": "Hunter's Pike", "tier": Tier.LEGENDARY, "cost": 2700, "for": "attack", "from": ["serrated_tooth", "lucky_claw"],
		"stats": {"ad": 35, "crit": 0.2, "armor_pen": 0.3}},
	"blood_tusk": {"name": "Blood Tusk", "tier": Tier.LEGENDARY, "cost": 2800, "for": "attack", "from": ["war_hammer", "vampire_fang", "long_sword"],
		"stats": {"ad": 55, "lifesteal": 0.16},
		"most": 80.0, "most_grow": 14.0,
		"text": "What you drink above full health becomes a shield of up to {most}."},
	"night_runner": {"name": "Night Runner", "tier": Tier.LEGENDARY, "cost": 2500, "for": "attack", "from": ["serrated_tooth", "war_hammer"],
		"stats": {"ad": 50, "lethality": 16, "haste": 10},
		"active": "Sprint", "when": "fight", "haste": 0.25, "time": 5.0, "every": 45.0,
		"text": "Run {haste%} faster for {time} seconds."},
	"rusty_saw": {"name": "Rusty Saw", "tier": Tier.LEGENDARY, "cost": 2400, "for": "attack", "from": ["serrated_tooth", "ruby_crystal"],
		"stats": {"ad": 42, "hp": 200, "haste": 10},
		"wound": 0.4, "time": 3.0,
		"text": "Whoever you hurt gets {wound%} less healing for {time} seconds."},
	"triple_tusk": {"name": "Triple Tusk", "tier": Tier.LEGENDARY, "cost": 2900, "for": "attack tank", "from": ["war_hammer", "ruby_crystal", "dagger"],
		"stats": {"ad": 30, "hp": 280, "as": 0.25, "haste": 15},
		"part": 0.8, "every": 1.5,
		"text": "After an ability your next basic attack hits {part%} of your attack damage harder."},
	"black_axe": {"name": "Black Axe", "tier": Tier.LEGENDARY, "cost": 2700, "for": "attack tank", "from": ["war_hammer", "giants_belt"],
		"stats": {"ad": 40, "hp": 300, "haste": 15},
		"each": 0.05, "most": 0.25, "time": 6.0,
		"text": "Every physical hit breaks {each%} of the armor of your target, up to {most%}. Your friends profit from it too."},
	"elephant_cleaver": {"name": "Elephant Cleaver", "tier": Tier.LEGENDARY, "cost": 2700, "for": "attack tank", "from": ["war_hammer", "giants_belt"],
		"stats": {"ad": 40, "hp": 300},
		"part": 0.45, "ranged": 0.28, "reach": 2.8,
		"text": "Basic attacks also hit everybody around your target for {part%} of your attack damage ({ranged%} if you shoot)."},
	"last_stand": {"name": "Last Stand", "tier": Tier.LEGENDARY, "cost": 2700, "for": "attack tank", "from": ["war_hammer", "giants_belt"],
		"stats": {"ad": 38, "hp": 350},
		"below": 0.3, "shield": 120.0, "share": 0.2, "time": 4.0, "every": 60.0,
		"text": "Falling below {below%} health gives you a shield of {shield} and {share%} of your health. Once every {every} seconds."},
	"golden_egg": {"name": "Golden Egg", "tier": Tier.LEGENDARY, "cost": 2900, "for": "attack tank", "from": ["war_hammer", "chain_mail"],
		"stats": {"ad": 40, "armor": 40},
		"part": 0.4, "time": 3.0, "every": 240.0,
		"text": "When you would fall, you turn into an egg for {time} seconds and hatch with {part%} health. Once every {every} seconds."},
	"shadow_fang": {"name": "Shadow Fang", "tier": Tier.LEGENDARY, "cost": 2600, "for": "attack", "from": ["serrated_tooth", "war_hammer"],
		"stats": {"ad": 52, "lethality": 14},
		"calm": 4.0, "damage": 50.0, "damage_grow": 6.0, "part": 0.3, "slow": 0.35, "time": 1.0,
		"text": "Once you have kept out of fights for {calm} seconds, your next basic attack on a hero deals {damage} and {part%} of your attack damage more, and slows by {slow%}."},
	"feast_fang": {"name": "Feast Fang", "tier": Tier.LEGENDARY, "cost": 2600, "for": "attack", "from": ["serrated_tooth", "vampire_fang", "long_sword"],
		"stats": {"ad": 48, "lethality": 10, "omnivamp": 0.05},
		"share": 0.14, "haste": 0.3, "time": 3.0,
		"text": "Whenever a hero falls and you had a part in it, you get {share%} of your health back and run {haste%} faster for {time} seconds."},
	"dusk_cloak": {"name": "Dusk Cloak", "tier": Tier.LEGENDARY, "cost": 2600, "for": "attack", "from": ["serrated_tooth", "ruby_crystal", "long_sword"],
		"stats": {"ad": 44, "hp": 220, "lethality": 10},
		"less": 0.5, "from_damage": 40.0, "every": 18.0,
		"text": "The first ability that hits you hurts {less%} less. The cloak is whole again after {every} seconds."},
	"dawn_spear": {"name": "Dawn Spear", "tier": Tier.LEGENDARY, "cost": 2700, "for": "attack tank", "from": ["war_hammer", "ruby_crystal", "long_sword"],
		"stats": {"ad": 42, "hp": 250, "haste": 20},
		"each": 0.04, "steps": 4, "time": 6.0,
		"text": "Every ability that hits a hero makes your abilities {each%} stronger for {time} seconds, up to {steps} times."},
	"storm_charm": {"name": "Storm Charm", "tier": Tier.LEGENDARY, "cost": 2600, "for": "attack tank", "from": ["spectral_shawl", "dagger", "dagger"],
		"stats": {"as": 0.4, "hp": 200, "mr": 40, "tenacity": 0.15},
		"damage": 18.0, "damage_grow": 2.5,
		"text": "Basic attacks deal {damage} magic damage on top."},

	# --- Legendary: magic ---
	"archmage_staff": {"name": "Archmage Staff", "tier": Tier.LEGENDARY, "cost": 3100, "for": "magic", "from": ["blast_stone", "blast_stone"],
		"stats": {"ap": 100, "ap_pct": 0.22}},
	"thunder_echo": {"name": "Thunder Echo", "tier": Tier.LEGENDARY, "cost": 2700, "for": "magic", "from": ["frost_orb", "blast_stone"],
		"stats": {"ap": 75, "mana": 400, "haste": 15},
		"damage": 60.0, "damage_grow": 5.0, "ap": 0.12, "targets": 3, "reach": 5.5, "every": 8.0,
		"text": "An ability that hits calls lightning: {damage} and {ap%} of your ability power as magic damage to up to {targets} enemies. Once every {every} seconds."},
	"ember_mask": {"name": "Ember Mask", "tier": Tier.LEGENDARY, "cost": 2600, "for": "magic", "from": ["blast_stone", "ruby_crystal"],
		"stats": {"ap": 65, "hp": 250},
		"share": 0.03, "time": 3.0,
		"text": "Abilities set enemies on fire: {share%} of their health over {time} seconds."},
	"crystal_heart": {"name": "Crystal Heart", "tier": Tier.LEGENDARY, "cost": 2500, "for": "magic tank", "from": ["blast_stone", "giants_belt"],
		"stats": {"ap": 60, "hp": 320},
		"slow": 0.25, "time": 1.0,
		"text": "Abilities slow whoever they hit by {slow%} for {time} second."},
	"leech_staff": {"name": "Leech Staff", "tier": Tier.LEGENDARY, "cost": 2700, "for": "magic tank", "from": ["blast_stone", "giants_belt"],
		"stats": {"ap": 65, "hp": 300, "omnivamp": 0.08},
		"each": 0.02, "steps": 5,
		"text": "In a fight you grow stronger every second: {each%} more damage, up to {steps} times."},
	"void_scepter": {"name": "Void Scepter", "tier": Tier.LEGENDARY, "cost": 2700, "for": "magic", "from": ["blast_stone", "amp_tome", "amp_tome"],
		"stats": {"ap": 75, "magic_pen_pct": 0.35}},
	"plague_book": {"name": "Plague Book", "tier": Tier.LEGENDARY, "cost": 2300, "for": "magic", "from": ["blast_stone", "ruby_crystal"],
		"stats": {"ap": 65, "hp": 200, "haste": 10},
		"wound": 0.4, "time": 3.0,
		"text": "Whoever your abilities hurt gets {wound%} less healing for {time} seconds."},
	"frozen_hourglass": {"name": "Frozen Hourglass", "tier": Tier.LEGENDARY, "cost": 2900, "for": "magic", "from": ["blast_stone", "chain_mail"],
		"stats": {"ap": 75, "armor": 45},
		"active": "Stop time", "when": "danger", "time": 2.5, "every": 90.0,
		"text": "Nothing can touch you for {time} seconds, but you cannot do anything either."},
	"raven_quill": {"name": "Raven Quill", "tier": Tier.LEGENDARY, "cost": 2800, "for": "magic", "from": ["blast_stone", "amp_tome", "amp_tome"],
		"stats": {"ap": 85, "magic_pen": 12},
		"below": 0.4, "more": 0.15,
		"text": "Your abilities hurt enemies below {below%} health {more%} more."},
	"deep_well": {"name": "Deep Well", "tier": Tier.LEGENDARY, "cost": 2600, "for": "magic", "from": ["frost_orb", "amp_tome", "sapphire_crystal"],
		"stats": {"ap": 65, "mana": 600, "haste": 20, "mana_regen": 2.0},
		"back": 0.1, "every": 3.0, "more": 0.08, "above": 0.5,
		"text": "An ability that hits a hero gives back {back%} of the mana you lack, once every {every} seconds. Above {above%} mana your abilities hurt {more%} more."},

	# --- Legendary: tank ---
	"titan_plate": {"name": "Titan Plate", "tier": Tier.LEGENDARY, "cost": 2700, "for": "tank", "from": ["ember_cinder", "chain_mail"],
		"stats": {"hp": 380, "armor": 45},
		"damage": 12.0, "damage_grow": 1.0, "share": 0.005, "reach": 3.4,
		"text": "You are on fire: {damage} and {share%} of your health as magic damage every second to everybody around you."},
	"thorn_mail": {"name": "Thorn Mail", "tier": Tier.LEGENDARY, "cost": 2500, "for": "tank", "from": ["chain_mail", "giants_belt"],
		"stats": {"hp": 300, "armor": 60},
		"damage": 18.0, "armor": 0.12, "wound": 0.4, "time": 3.0,
		"text": "Whoever hits you with a basic attack gets {damage} and {armor%} of your armor as magic damage, and {wound%} less healing."},
	"frozen_giant": {"name": "Frozen Giant", "tier": Tier.LEGENDARY, "cost": 2600, "for": "tank", "from": ["chain_mail", "giants_belt"],
		"stats": {"hp": 280, "armor": 55, "haste": 15},
		"active": "Frost wave", "when": "crowd", "slow": 0.55, "time": 2.0, "reach": 5.5, "every": 60.0,
		"text": "Slows every enemy around you by {slow%} for {time} seconds."},
	"spirit_cloak": {"name": "Spirit Cloak", "tier": Tier.LEGENDARY, "cost": 2700, "for": "tank", "from": ["spectral_shawl", "giants_belt"],
		"stats": {"hp": 400, "mr": 45, "haste": 10, "hp_regen": 4.0, "heal_in": 0.25}},
	"mirror_shell": {"name": "Mirror Shell", "tier": Tier.LEGENDARY, "cost": 2700, "for": "tank", "from": ["spectral_shawl", "null_mantle", "ruby_crystal"],
		"stats": {"hp": 320, "mr": 60},
		"share": 0.15, "every": 12.0,
		"text": "A mirror swallows magic damage, up to {share%} of your health. It is whole again after {every} seconds without magic."},
	"mammoth_heart": {"name": "Mammoth Heart", "tier": Tier.LEGENDARY, "cost": 2900, "for": "tank", "from": ["giants_belt", "giants_belt"],
		"stats": {"hp": 750, "hp_regen": 4.0},
		"share": 0.045, "hp": 14, "every": 5.0,
		"text": "Every {every} seconds your basic attack on a hero hits {share%} of your health harder and gives you {hp} health for good."},
	"river_shell": {"name": "River Shell", "tier": Tier.LEGENDARY, "cost": 2500, "for": "tank", "from": ["river_stone", "chain_mail"],
		"stats": {"hp": 250, "armor": 40, "mana": 450, "haste": 15, "mana_regen": 1.5},
		"shield": 40.0, "shield_grow": 6.0, "part": 0.05, "time": 3.0, "every": 8.0,
		"text": "Slowing or holding an enemy hero gives you a shield of {shield} and {part%} of your largest mana. Once every {every} seconds."},
	"old_oak": {"name": "Old Oak", "tier": Tier.LEGENDARY, "cost": 2800, "for": "tank", "from": ["chain_mail", "spectral_shawl"],
		"stats": {"hp": 300, "armor": 35, "mr": 35},
		"each": 0.05, "steps": 5,
		"text": "In a fight the bark grows thicker every second: {each%} more armor and magic resist, up to {steps} times."},

	# --- Legendary: friends ---
	"village_drum": {"name": "Village Drum", "tier": Tier.LEGENDARY, "cost": 2300, "for": "friends tank", "from": ["mercy_charm", "spectral_shawl"],
		"stats": {"hp": 250, "armor": 25, "mr": 25, "haste": 15},
		"active": "Shelter", "when": "friends", "shield": 110.0, "shield_grow": 16.0, "time": 2.5, "reach": 8.0, "every": 75.0,
		"text": "You and every friend nearby get a shield of {shield} for {time} seconds."},
	"mercy_lantern": {"name": "Mercy Lantern", "tier": Tier.LEGENDARY, "cost": 2300, "for": "friends", "from": ["mercy_charm", "giants_belt"],
		"stats": {"hp": 250, "haste": 15, "heal_power": 0.16, "mana_regen": 3.0},
		"active": "Light", "aim": POINT, "when": "heal", "range": 10.0,
		"heal": 90.0, "heal_grow": 15.0, "damage": 50.0, "damage_grow": 9.0, "radius": 4.0, "wait": 1.5, "every": 75.0,
		"text": "After a moment light falls on a place: friends in it are healed by {heal}, enemies take {damage} magic damage."},
	"tea_censer": {"name": "Tea Censer", "tier": Tier.LEGENDARY, "cost": 2300, "for": "friends magic", "from": ["mercy_charm", "amp_tome", "amp_tome"],
		"stats": {"ap": 45, "haste": 10, "heal_power": 0.12, "mana_regen": 3.0},
		"heal": 25.0, "heal_grow": 5.0, "speed": 0.25, "time": 4.0, "reach": 8.0, "every": 3.0,
		"text": "Your abilities serve tea to the most wounded of you nearby: {heal} health, and {speed%} attack speed for {time} seconds. Once every {every} seconds."},
	"moon_harp": {"name": "Moon Harp", "tier": Tier.LEGENDARY, "cost": 2300, "for": "friends magic", "from": ["mercy_charm", "herb_pouch"],
		"stats": {"ap": 45, "haste": 15, "heal_power": 0.12, "mana_regen": 3.0},
		"strength": 0.1, "time": 4.0,
		"text": "Healing or shielding a friend with an ability lets the two of you deal {strength%} more damage for {time} seconds."},
	"echo_bell": {"name": "Echo Bell", "tier": Tier.LEGENDARY, "cost": 2400, "for": "friends", "from": ["mercy_charm", "herb_pouch"],
		"stats": {"ap": 30, "hp": 200, "haste": 10, "heal_power": 0.14, "mana_regen": 3.0},
		"part": 0.4, "reach": 9.0, "every": 2.0,
		"text": "When you heal or shield a friend, {part%} of it also heals the most wounded of the others nearby, or you. Once every {every} seconds."},
	"herd_banner": {"name": "Herd Banner", "tier": Tier.LEGENDARY, "cost": 2400, "for": "friends tank", "from": ["mercy_charm", "chain_mail"],
		"stats": {"hp": 300, "armor": 30, "mr": 20, "haste": 10, "heal_power": 0.08},
		"below": 0.35, "shield": 110.0, "shield_grow": 14.0, "time": 3.0, "reach": 9.0, "every": 35.0,
		"text": "When you or a friend nearby is beaten below {below%} health, a shield of {shield} takes the next blows for {time} seconds. Once every {every} seconds."},
	"clear_spring": {"name": "Clear Spring", "tier": Tier.LEGENDARY, "cost": 2300, "for": "friends", "from": ["mercy_charm", "null_mantle", "ruby_crystal"],
		"stats": {"hp": 200, "mr": 35, "haste": 10, "heal_power": 0.12, "mana_regen": 2.0},
		"active": "Clear water", "aim": POINT, "when": "heal", "range": 9.0,
		"heal": 90.0, "heal_grow": 12.0, "near": 3.5, "every": 60.0,
		"text": "The friend closest to the pointer, or you, shakes off everything that holds, slows or burns and is healed by {heal}."},

	# --- Boots ---
	"boots": {"name": "Boots of Speed", "tier": Tier.BOOTS, "cost": 350, "for": "attack magic tank friends", "stats": {"ms": 0.5}},
	"whirl_shoes": {"name": "Whirl Shoes", "tier": Tier.BOOTS, "cost": 1000, "for": "attack magic tank friends", "from": ["boots"],
		"stats": {"ms": 1.25}},
	"berserk_boots": {"name": "Berserk Boots", "tier": Tier.BOOTS, "cost": 1000, "for": "attack", "from": ["boots", "dagger"],
		"stats": {"ms": 0.8, "as": 0.28}},
	"mage_boots": {"name": "Mage Boots", "tier": Tier.BOOTS, "cost": 1000, "for": "magic", "from": ["boots", "amp_tome"],
		"stats": {"ms": 0.8, "magic_pen": 14}},
	"iron_boots": {"name": "Iron Boots", "tier": Tier.BOOTS, "cost": 1000, "for": "tank", "from": ["boots", "cloth_armor"],
		"stats": {"ms": 0.8, "armor": 22}, "less": 0.1,
		"text": "Basic attacks hurt you {less%} less."},
	"calm_boots": {"name": "Calm Boots", "tier": Tier.BOOTS, "cost": 1000, "for": "tank magic", "from": ["boots", "null_mantle"],
		"stats": {"ms": 0.8, "mr": 20, "tenacity": 0.25}},
	"clear_boots": {"name": "Boots of Clear Thought", "tier": Tier.BOOTS, "cost": 1000, "for": "magic friends", "from": ["boots"],
		"stats": {"ms": 0.8, "haste": 18}, "sooner": 0.12,
		"text": "Your two hero spells are ready {sooner%} sooner."},
}

const STAT_LABELS: Dictionary = {
	"ad": "Attack Damage", "ap": "Ability Power", "hp": "Health", "mana": "Mana", "armor": "Armor", "mr": "Magic Resist",
	"as": "Attack Speed", "ms": "Move Speed", "hp_regen": "Health per Second", "mana_regen": "Mana per Second",
	"haste": "Ability Haste", "crit": "Critical Chance", "crit_damage": "Critical Damage", "lifesteal": "Life Steal",
	"omnivamp": "Healing from all Damage", "lethality": "Lethality", "armor_pen": "Armor Penetration",
	"magic_pen": "Magic Penetration", "magic_pen_pct": "Magic Penetration", "tenacity": "Tenacity",
	"heal_power": "Heal and Shield Power", "heal_in": "Healing and Shields on you", "ap_pct": "Ability Power",
}
## Shown as a percentage.
const FRACTIONS: Array[String] = ["as", "crit", "crit_damage", "lifesteal", "omnivamp", "armor_pen", "magic_pen_pct", "tenacity",
		"heal_power", "heal_in", "ap_pct"]

static var _icon_cache: Dictionary = {}
static var _abilities: Dictionary = {}
static var _uses: Dictionary = {}


static func exists(item_id: String) -> bool:
	return ITEMS.has(item_id)


static func get_item(item_id: String) -> Dictionary:
	return ITEMS.get(item_id, {})


static func tier(item_id: String) -> Tier:
	return get_item(item_id).get("tier", Tier.BASIC)


static func is_for(item_id: String, kind: String) -> bool:
	return kind in String(get_item(item_id).get("for", "")).split(" ")


## The whole price, all parts included.
static func cost(item_id: String) -> int:
	return int(get_item(item_id).get("cost", 0))


## What the shop pays for it.
static func sale_price(item_id: String) -> int:
	return int(float(cost(item_id)) * GameConst.SELL_RATIO)


static func parts(item_id: String) -> Array:
	return get_item(item_id).get("from", [])


## What this item is a part of.
static func builds_into(item_id: String) -> Array:
	if _uses.is_empty():
		for id: String in ITEMS:
			for part: String in parts(id):
				var list: Array = _uses.get_or_add(part, [])
				if not list.has(id):
					list.append(id)
	return _uses.get(item_id, [])


## The places in the bag whose items go into the making of `item_id`. An owned part counts as a whole, otherwise its own
## parts are looked for.
static func used_from(item_id: String, bag: PackedStringArray) -> PackedInt32Array:
	var used := PackedInt32Array()
	_walk(item_id, bag, used, [])
	used.sort()
	return used


## The parts that are still to be bought, each followed by its own parts.
static func missing_parts(item_id: String, bag: PackedStringArray) -> Array:
	var missing: Array = []
	_walk(item_id, bag, PackedInt32Array(), missing)
	return missing


static func _walk(item_id: String, bag: PackedStringArray, used: PackedInt32Array, missing: Array) -> void:
	for part: String in parts(item_id):
		var found: int = -1
		for i: int in range(bag.size()):
			if bag[i] == part and not used.has(i):
				found = i
				break
		if found >= 0:
			used.append(found)
		else:
			missing.append(part)
			_walk(part, bag, used, missing)


## What is left to pay with the parts in the bag.
static func price(item_id: String, bag: PackedStringArray) -> int:
	var left: int = cost(item_id)
	for i: int in used_from(item_id, bag):
		left -= cost(bag[i])
	return left


## The bag after buying it. The new item takes the place of the first part, or else the first free one. Nothing else moves:
## every item keeps its key, and "" stands for a free place between others.
static func bag_after(item_id: String, bag: PackedStringArray) -> PackedStringArray:
	var used: PackedInt32Array = used_from(item_id, bag)
	var after: PackedStringArray = bag.duplicate()
	for i: int in used:
		after[i] = ""
	var place: int = used[0] if not used.is_empty() else after.find("")
	if place < 0:
		after.append(item_id)
	else:
		after[place] = item_id
	return tidy(after)


## The bag without the item at `index`.
static func bag_without(index: int, bag: PackedStringArray) -> PackedStringArray:
	var after: PackedStringArray = bag.duplicate()
	after[index] = ""
	return tidy(after)


## The bag after two places were swapped.
static func bag_swapped(from: int, to: int, bag: PackedStringArray) -> PackedStringArray:
	var after: PackedStringArray = bag.duplicate()
	while after.size() <= maxi(from, to):
		after.append("")
	var moved: String = after[from]
	after[from] = after[to]
	after[to] = moved
	return tidy(after)


## Free places at the end are not kept.
static func tidy(bag: PackedStringArray) -> PackedStringArray:
	while not bag.is_empty() and bag[-1] == "":
		bag.resize(bag.size() - 1)
	return bag


## How many items are in the bag.
static func count(bag: PackedStringArray) -> int:
	return bag.size() - bag.count("")


## The first item of a build that is not in the bag. What one starts with is not bought again later.
static func next_goal(build: PackedStringArray, bag: PackedStringArray) -> String:
	for item_id: String in build:
		if not bag.has(item_id) and (tier(item_id) != Tier.START or count(bag) == 0) and refusal(item_id, bag) != "one_pair":
			return item_id
	return ""


## What the gold is enough for on the way through a build: ids to buy, and places in the bag to sell first.
static func plan(build: PackedStringArray, bag: PackedStringArray, gold: int) -> Array:
	var steps: Array = []
	for i: int in range(24):
		var goal: String = next_goal(build, bag)
		if goal == "":
			break
		var step: String = ""
		for item_id: String in [goal] + missing_parts(goal, bag):
			if gold >= price(item_id, bag):
				step = item_id
				break
		if step == "":
			break
		var no: String = refusal(step, bag)
		if no == "inventory_full":
			var old: int = Array(bag).find_custom(func(id: String) -> bool: return exists(id) and tier(id) == Tier.START)
			if old >= 0:
				gold += sale_price(bag[old])
				bag = bag_without(old, bag)
				steps.append(old)
				continue
		if no != "":
			break
		gold -= price(step, bag)
		bag = bag_after(step, bag)
		steps.append(step)
	return steps


## Why the bag has no room for it: "" if it has.
static func refusal(item_id: String, bag: PackedStringArray) -> String:
	var used: PackedInt32Array = used_from(item_id, bag)
	var kind: Tier = tier(item_id)
	for i: int in range(bag.size()):
		if used.has(i) or bag[i] == "":
			continue
		if kind == Tier.BOOTS and tier(bag[i]) == Tier.BOOTS:
			return "one_pair"
		if bag[i] == item_id and kind in [Tier.START, Tier.LEGENDARY]:
			return "already_owned"
	return "inventory_full" if count(bag) - used.size() >= GameConst.INVENTORY_SIZE else ""


static func display_name(item_id: String) -> String:
	return String(get_item(item_id).get("name", item_id))


## Whether the item does something when its key is pressed.
static func is_active(item_id: String) -> bool:
	return get_item(item_id).has("active")


static func as_ability(item_id: String) -> AbilityData:
	if not is_active(item_id):
		return null
	if not _abilities.has(item_id):
		var ability := AbilityData.new()
		ability.id = StringName(item_id)
		ability.display_name = display_name(item_id)
		ability.targeting = get_item(item_id).get("aim", AbilityData.Targeting.NONE)
		ability.cast_range = get_item(item_id).get("range", 0.0)
		_abilities[item_id] = ability
	return _abilities[item_id]


static func icon(item_id: String) -> Texture2D:
	if _icon_cache.has(item_id):
		return _icon_cache[item_id]
	var path: String = "res://assets/icons/items/%s.png" % item_id
	var tex: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_icon_cache[item_id] = tex
	return tex


static func format_stat(key: String, value: float) -> String:
	var label: String = STAT_LABELS.get(key, key)
	if key in FRACTIONS:
		return "+%d%% %s" % [roundi(value * 100.0), label]
	if key in ["ms", "hp_regen", "mana_regen"]:
		return "+%s %s" % [String.num(value, 2), label]
	return "+%d %s" % [roundi(value), label]


## What the item does, with its numbers at `level` ("shield" and "shield_grow" become one number).
static func text(item_id: String, level: int = 1) -> String:
	var item: Dictionary = get_item(item_id)
	if not item.has("text"):
		return ""
	var grown: Dictionary = {}
	for key: String in item:
		if item.has(key + "_grow"):
			grown[key] = str(roundi(float(item[key]) + float(item[key + "_grow"]) * float(level)))
	return Wording.fill(String(item["text"]), item, grown)


## The whole card: numbers, and what it does.
static func stats_bbcode(item_id: String, level: int = 1, heading: bool = true) -> String:
	var item: Dictionary = get_item(item_id)
	var lines: PackedStringArray = []
	if heading:
		lines.append("[b]%s[/b]  [color=#ffd060]%dg[/color]" % [item.get("name", item_id), item.get("cost", 0)])
	var stats: Dictionary = item.get("stats", {})
	for key: String in stats:
		lines.append("[color=#b8e0a0]%s[/color]" % format_stat(key, float(stats[key])))
	var rule: String = text(item_id, level)
	if rule != "":
		var title: String = "[color=#ffd884]%s (%d s): [/color]" % [item["active"], int(item.get("every", 0))] if item.has("active") else ""
		lines.append("[color=#e6e2d6]%s%s[/color]" % [title, rule])
	return "\n".join(lines)


## Sums the stats of a list of item ids.
static func total_stats(item_ids: PackedStringArray) -> Dictionary:
	var total: Dictionary = {}
	for item_id: String in item_ids:
		var stats: Dictionary = get_item(item_id).get("stats", {})
		for key: String in stats:
			total[key] = float(total.get(key, 0.0)) + float(stats[key])
	return total
