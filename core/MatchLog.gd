class_name MatchLog
## Every finished match of the player, kept on this computer only. The menu shows it under HISTORY.

const PATH: String = "user://matches.json"
const KEEP: int = 300

static var sample: Array = []  ## Shown instead of the file while pictures of the menu are taken.


## Oldest first.
static func all() -> Array:
	if not sample.is_empty():
		return sample
	if not FileAccess.file_exists(PATH):
		return []
	var stored: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not stored is Array:
		return []
	return (stored as Array).filter(func(entry: Variant) -> bool: return entry is Dictionary and ChampionDB.IDS.has(StringName(str((entry as Dictionary).get("hero", "")))))


static func add(game: Game) -> void:
	var me: Champion = game.local_champion
	if me == null:
		return
	var mine: Array = (game.report.get("heroes", {}) as Dictionary).get(me.net_id, [0, 0, 0, 0])
	var deeds: Dictionary = (game.report.get("deeds", {}) as Dictionary).get(me.net_id, {})
	var behind: float = 0.0
	for lead: float in game.report.get("lead", []):
		behind = maxf(behind, -lead if me.team == GameConst.TEAM_BLUE else lead)
	var entry: Dictionary = {
		"when": int(Time.get_unix_time_from_system()), "mode": NetworkManager.match_mode, "hero": String(me.champion_id), "won": game.winner_team == me.team,
		"k": me.kills, "d": me.deaths, "a": me.assists, "level": me.level, "time": int(game.game_time), "best": game.mvp == me,
		"damage": int(mine[0]), "taken": int(mine[1]), "healed": int(mine[2]), "gold": int(mine[3]), "behind": int(behind),
		"multi": int(deeds.get("multi", 0)), "revenges": int(deeds.get("revenges", 0)), "towers": int(deeds.get("towers", 0)), "fed": int(deeds.get("fed", 0)), "burst": int(deeds.get("burst", 0)), "cards": Array(me.augments),
		"friends": game.champions.filter(func(champion: Champion) -> bool: return not champion.is_bot).size() - 1,
	}
	Profile.data()  # Reads the older matches first, if it is new.
	if not NetworkManager.is_test():
		var list: Array = all()
		list.append(entry)
		_write(list)
	Profile.note(entry)


## A peanut for the match that was written last.
static func add_peanut() -> void:
	Profile.add_peanuts(1)
	if NetworkManager.is_test():
		return
	var list: Array = all()
	if not list.is_empty():
		list[-1]["peanuts"] = int(list[-1].get("peanuts", 0)) + 1
		_write(list)


static func _write(list: Array) -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(list.slice(maxi(0, list.size() - KEEP))))


## All numbers of the page in one go.
static func sum(list: Array) -> Dictionary:
	var out: Dictionary = {"played": list.size(), "won": 0, "k": 0, "d": 0, "a": 0, "stars": 0, "time": 0, "streak": 0, "top": {}, "heroes": {}}
	var row: int = 0
	for entry: Dictionary in list:
		var won: bool = bool(entry.get("won", false))
		out["won"] += int(won)
		out["stars"] += int(bool(entry.get("best", false)))
		out["time"] += int(entry.get("time", 0))
		for key: String in ["k", "d", "a"]:
			out[key] += int(entry.get(key, 0))
		row = row + 1 if won else 0
		out["streak"] = maxi(int(out["streak"]), row)
		if (out["top"] as Dictionary).is_empty() or int(entry.get("k", 0)) > int(out["top"].get("k", 0)):
			out["top"] = entry
		var hero: String = str(entry["hero"])
		if not (out["heroes"] as Dictionary).has(hero):
			out["heroes"][hero] = [0, 0]
		out["heroes"][hero][0] += 1
		out["heroes"][hero][1] += int(won)
	return out
