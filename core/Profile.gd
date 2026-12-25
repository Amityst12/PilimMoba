class_name Profile
## What a player keeps from match to match: how well every hero is mastered, the trophies, and the augments tried so
## far. Kept on this computer only, and never worth anything in a fight.

const PATH: String = "user://profile.json"
## Points at which a hero reaches mastery 1, 2, 3 ... A won match brings about 200.
const STEPS: Array[int] = [100, 350, 800, 1450, 2300, 3400, 4800, 6500, 8600, 11000]
const RANKS: Array[String] = ["Stranger", "Guest", "Friend", "Regular", "Skilled", "Veteran", "Expert", "Elder", "Hero of the Herd", "Master", "Legend"]

enum Trophy { NAME, TEXT, COUNT, GOAL, TIER, PICTURE }
## Goal 0 means: all of them.
const TROPHIES: Dictionary = {
	"first_match": ["First Steps", "Finish a match", "played", 1, 0, "elephant_on_ice"],
	"first_win": ["Sweet Victory", "Win a match", "won", 1, 0, "berry_lover"],
	"ten": ["One of the Herd", "Finish 10 matches", "played", 10, 0, "a_big_friend"],
	"triple": ["Three at Once", "Make a triple kill", "triples", 1, 0, "twin_tusks"],
	"together": ["Better Together", "Play 10 matches with a friend", "with_friends", 10, 0, "duck_parade"],
	"revenge": ["Sweet Revenge", "Get even with a nemesis 5 times", "revenges", 5, 0, "cruel_winter"],
	"mastery": ["Expert", "Reach mastery 5 with a hero", "mastery", 5, 0, "eagle_eye"],
	"cards": ["Curious", "Try 25 different augments", "cards", 25, 0, "dangerous_thoughts"],
	"everyone": ["I Know Them All", "Play every hero", "heroes", 0, 1, "never_stops_growing"],
	"modes": ["Three Ways to Win", "Win in every mode", "modes", 0, 1, "perpetual_motion"],
	"row": ["Rolling Snowball", "Win 3 matches in a row", "best_row", 3, 1, "snowball_professor"],
	"star": ["Star of the Show", "Be the star of the match 5 times", "stars", 5, 1, "falling_stars"],
	"peanuts": ["Everybody's Favourite", "Get 15 peanuts", "peanuts", 15, 1, "brave_heart"],
	"pilons": ["Pilon Parent", "Feed the baby mammoths 20 times", "fed", 20, 0, "small_but_mighty"],
	"burst": ["One Peanut Too Many", "Make a pilon burst", "burst", 1, 1, "bottomless_trunk"],
	"towers": ["Wrecking Ball", "Bring down 10 towers yourself", "towers", 10, 1, "wrecking_ball"],
	"twenty_wins": ["Used to Winning", "Win 20 matches", "won", 20, 1, "golden_trunk"],
	"comeback": ["Never Give Up", "Win after being 4,000 gold behind", "comebacks", 1, 1, "wounded_elephant"],
	"helper": ["Best Friend", "35 assists in one match", "most_assists", 35, 1, "war_drum"],
	"hitter": ["Heavy Hitter", "60,000 damage to heroes in one match", "most_damage", 60000, 1, "sharp_tusks"],
	"wall": ["Wall of Ice", "Take 60,000 damage in one match", "most_taken", 60000, 1, "thick_hide"],
	"healer": ["Good Shepherd", "Heal 15,000 in one match", "most_healed", 15000, 1, "honey_pot"],
	"penta": ["The Whole Team", "Make a pentakill", "pentas", 1, 2, "blood_moon"],
	"clean": ["Never Down", "Win without falling once", "clean", 1, 2, "phoenix_feather"],
	"fifty": ["Old Elephant", "Finish 50 matches", "played", 50, 2, "giant_tamer"],
	"all_win": ["Leader of the Herd", "Win with every hero", "heroes_won", 0, 2, "last_bell"],
	"deck": ["The Full Deck", "Try every augment", "cards", 0, 2, "jackpot"],
	"legend": ["Legend", "Reach mastery 10 with a hero", "mastery", 10, 2, "colossus"],
}

static var _data: Dictionary = {}
## What the last match brought (see note).
static var last: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		_data = {"counts": {}, "heroes": {}, "cards": {}, "trophies": {}}
		if NetworkManager.is_test():
			return _data
		var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
		if stored is Dictionary:
			for part: String in _data:
				if (stored as Dictionary).get(part) is Dictionary:
					_data[part] = stored[part]
		else:  # The first time: what was written down so far counts as well.
			for entry: Dictionary in MatchLog.all():
				_take_in(entry)
			_new_trophies()
	return _data


static func points(hero: String) -> int:
	return int((data()["heroes"].get(hero, [0, 0, 0]) as Array)[2])


static func level(hero: String) -> int:
	return level_of(points(hero))


static func level_of(sum: int) -> int:
	var reached: int = 0
	while reached < STEPS.size() and sum >= STEPS[reached]:
		reached += 1
	return reached


## How much of the way to the next level is done, 0 to 1.
static func way(sum: int) -> float:
	var at: int = level_of(sum)
	if at >= STEPS.size():
		return 1.0
	var from: int = STEPS[at - 1] if at > 0 else 0
	return float(sum - from) / float(STEPS[at] - from)


## What a match is worth: [words, points].
static func gains(entry: Dictionary) -> Array:
	var rows: Array = [["Match played", 60]]
	if bool(entry.get("won", false)):
		rows.append(["Victory", 60])
	if bool(entry.get("best", false)):
		rows.append(["Star of the match", 40])
	var fights: int = mini((int(entry.get("k", 0)) + int(entry.get("a", 0))) * 2, 60)
	if fights > 0:
		rows.append(["Takedowns", fights])
	return rows


## Writes a match into the profile and tells what it changed.
static func note(entry: Dictionary) -> Dictionary:
	var hero: String = str(entry["hero"])
	var fresh: Array = []
	for id: String in entry.get("cards", []):
		if not data()["cards"].has(id):
			fresh.append(id)
	last = {"hero": hero, "before": points(hero), "rows": gains(entry), "cards": fresh}
	_take_in(entry)
	last["after"] = points(hero)
	last["trophies"] = _new_trophies()
	_save()
	return last


## Peanuts from the others, handed out while the scores are on the screen.
static func add_peanuts(amount: int) -> void:
	if amount <= 0:
		return
	_add("peanuts", amount)
	for id: String in _new_trophies():
		(last.get_or_add("trophies", []) as Array).append(id)
	_save()


static func _take_in(entry: Dictionary) -> void:
	var won: bool = bool(entry.get("won", false))
	var hero: String = str(entry["hero"])
	var worth: int = 0
	for row: Array in gains(entry):
		worth += int(row[1])
	var known: Array = data()["heroes"].get(hero, [0, 0, 0])
	data()["heroes"][hero] = [int(known[0]) + 1, int(known[1]) + int(won), int(known[2]) + worth]
	for id: String in entry.get("cards", []):
		var card: Array = data()["cards"].get(id, [0, 0])
		data()["cards"][id] = [int(card[0]) + 1, int(card[1]) + int(won)]
	_add("played", 1)
	_add("won", int(won))
	data()["counts"]["row"] = int(data()["counts"].get("row", 0)) + 1 if won else 0
	_most("best_row", int(data()["counts"]["row"]))
	_add("stars", int(bool(entry.get("best", false))))
	_add("triples", int(int(entry.get("multi", 0)) >= 3))
	_add("pentas", int(int(entry.get("multi", 0)) >= 5))
	_add("clean", int(won and int(entry.get("d", 1)) == 0))
	_add("comebacks", int(won and int(entry.get("behind", 0)) >= 4000))
	_add("with_friends", int(int(entry.get("friends", 0)) > 0))
	for key: String in ["revenges", "towers", "peanuts", "fed", "burst"]:
		_add(key, int(entry.get(key, 0)))
	for pair: Array in [["most_damage", "damage"], ["most_taken", "taken"], ["most_healed", "healed"], ["most_assists", "a"]]:
		_most(pair[0], int(entry.get(pair[1], 0)))
	if won:
		_add("won_" + str(entry.get("mode", "aram")), 1)


static func _add(key: String, amount: int) -> void:
	data()["counts"][key] = int(data()["counts"].get(key, 0)) + amount


static func _most(key: String, value: int) -> void:
	data()["counts"][key] = maxi(int(data()["counts"].get(key, 0)), value)


static func count(key: String) -> int:
	match key:
		"heroes":
			return (data()["heroes"] as Dictionary).size()
		"heroes_won":
			return (data()["heroes"] as Dictionary).values().filter(func(known: Array) -> bool: return int(known[1]) > 0).size()
		"cards":
			return (data()["cards"] as Dictionary).keys().filter(func(id: String) -> bool: return AugmentDB.exists(id)).size()
		"modes":
			return GameConst.MODES.keys().filter(func(id: String) -> bool: return count("won_" + id) > 0).size()
		"mastery":
			var best: int = 0
			for hero: String in data()["heroes"]:
				best = maxi(best, level(hero))
			return best
	return int(data()["counts"].get(key, 0))


static func goal(id: String) -> int:
	var number: int = TROPHIES[id][Trophy.GOAL]
	if number > 0:
		return number
	match String(TROPHIES[id][Trophy.COUNT]):
		"cards": return AugmentDB.AUGMENTS.size()
		"modes": return GameConst.MODES.size()
	return ChampionDB.IDS.size()


static func has_trophy(id: String) -> bool:
	return data()["trophies"].has(id)


static func done(id: String) -> float:
	return 1.0 if has_trophy(id) else clampf(float(count(TROPHIES[id][Trophy.COUNT])) / float(goal(id)), 0.0, 1.0)


static func trophy_picture(id: String) -> Texture2D:
	return AugmentDB.icon(TROPHIES[id][Trophy.PICTURE])


static func _new_trophies() -> Array:
	var won: Array = []
	for id: String in TROPHIES:
		if not has_trophy(id) and count(TROPHIES[id][Trophy.COUNT]) >= goal(id):
			data()["trophies"][id] = int(Time.get_unix_time_from_system())
			won.append(id)
	return won


## The trophies that are closest, nearest first.
static func next_trophies(amount: int) -> Array:
	var open: Array = TROPHIES.keys().filter(func(id: String) -> bool: return not has_trophy(id))
	var order: Array = TROPHIES.keys()
	open.sort_custom(func(a: String, b: String) -> bool:
		return done(a) > done(b) if not is_equal_approx(done(a), done(b)) else order.find(a) < order.find(b))
	return open.slice(0, amount)


static func _save() -> void:
	if NetworkManager.is_test():
		return
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_data))
