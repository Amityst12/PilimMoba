extends Node
## Plays a whole match between bots without a picture, as fast as the computer can, and prints one line of numbers.
## The balance and the pace of the game are tuned with it:
##   godot --headless --fixed-fps 60 --path . -- --bot-match --seed=1 [--minutes=30] [--teams=erez,amit,...] [--without=rogo] [--mirror] [--mode=stampede]

const SAMPLE: float = 0.5

var _limit: float = 30.0 * 60.0
var _towers: Array = []
var _lead_at: Dictionary = {}
var _watch: Dictionary = {}
var _cards: Array = []
var _bags: Array = []
var _levels: Dictionary = {}
var _crowd: Dictionary = {"seen": 0, "inside": 0, "reach": 0.0, "reach_n": 0, "side": 0.0, "side_n": 0}


func _ready() -> void:
	var options: Dictionary = NetworkManager.launch_options
	seed(int(options.get("seed", "1")))
	_limit = float(options.get("minutes", "30")) * 60.0
	await get_tree().create_timer(0.3).timeout
	NetworkManager.start_practice("One")
	await get_tree().create_timer(0.3).timeout
	for id: int in NetworkManager.players.keys():
		if id != 1:
			NetworkManager.request_remove(id)
	await get_tree().create_timer(0.1).timeout
	if options.has("mode"):
		NetworkManager.request_mode(String(options["mode"]))
	var cast: Array = Array(String(options["teams"]).split(",")) if options.has("teams") else _draw()
	for i: int in range(cast.size() - 1):
		NetworkManager.request_add_bot(GameConst.TEAM_BLUE if (i + 1) % 2 == 0 else GameConst.TEAM_RED)
	await get_tree().create_timer(0.1).timeout
	var my_team: int = NetworkManager.local_team()
	var next: Dictionary = {GameConst.TEAM_BLUE: 0, GameConst.TEAM_RED: 1}
	for id: int in NetworkManager.players:
		var team: int = int(NetworkManager.players[id]["team"])
		var pick: String = cast[mini(next[team], cast.size() - 1)]
		next[team] += 2
		if id == 1:
			NetworkManager.request_champion(pick)
		else:
			NetworkManager.request_bot_champion(id, pick)
	await get_tree().create_timer(0.1).timeout
	NetworkManager.start_match()
	while Game.current == null or Game.current.phase != Game.Phase.PLAYING:
		await get_tree().create_timer(0.1).timeout
	if options.has("walk"):
		await _walk(Game.current)
	else:
		await _follow(Game.current, my_team)
	get_tree().quit()


## Two teams of five; a hero appears once in a team.
func _draw() -> Array:
	var sides: Array = [[], []]
	for i: int in range(2):
		sides[i] = ChampionDB.IDS.duplicate()
		sides[i].erase(StringName(NetworkManager.launch_options.get("without", "")))
		sides[i].shuffle()
	if NetworkManager.launch_options.has("mirror"):  # The same heroes on both sides: shows whether one side is better off.
		sides[1] = sides[0]
	var cast: Array = []
	for i: int in range(5):
		cast.append(String(sides[0][i]))
		cast.append(String(sides[1][i]))
	return cast


func _follow(game: Game, _my_team: int) -> void:
	game.local_champion.convert_to_bot()
	game.augment_chosen.connect(func(champion: Champion, augment: String) -> void:
		_cards.append([augment, champion.augments.size(), roundi(game.game_time), champion.team, champion.champion_id]))
	var standing: Dictionary = {}
	for structure: Entity in game.structures:
		standing[structure] = true
	for champion: Champion in game.champions:
		_watch[champion] = {"alive": 0.0, "fight": 0.0, "home": 0.0, "low": 0.0, "still": 0.0, "last": champion.global_position}
	while game.phase == Game.Phase.PLAYING and game.game_time < _limit:
		await get_tree().create_timer(SAMPLE).timeout
		for structure: Entity in standing.keys():
			if is_instance_valid(structure) and structure.dead and standing[structure]:
				standing[structure] = false
				_towers.append([roundi(game.game_time), structure.team])
		for minute: int in [3, 5, 8]:
			if game.game_time >= minute * 60.0 and not _lead_at.has(str(minute)):
				_lead_at[str(minute)] = _kills(game, GameConst.TEAM_BLUE) - _kills(game, GameConst.TEAM_RED)
		for minute: int in [2, 4, 6, 8, 10, 12, 14, 16]:
			if game.game_time >= minute * 60.0 and not _levels.has(str(minute)):
				var level: float = 0.0
				var worth: float = 0.0
				for champion: Champion in game.champions:
					level += champion.level
					worth += champion.gold
					for id: String in champion.items:
						worth += ItemDB.cost(id)
				_levels[str(minute)] = [snappedf(level / game.champions.size(), 0.1), roundi(worth / game.champions.size())]
		_look_at_minions(game)
		for champion: Champion in game.champions:
			if champion.dead:
				continue
			var seen: Dictionary = _watch[champion]
			seen["alive"] += SAMPLE
			for other: Champion in game.champions:
				if other.team != champion.team and not other.dead and champion.planar_distance_to_point(other.global_position) < 13.0:
					seen["fight"] += SAMPLE
					break
			if champion.planar_distance_to_point(Arena.fountain_position(champion.team)) < 14.0 and game.game_time > 25.0:
				seen["home"] += SAMPLE
			if champion.health_fraction() < 0.28:
				seen["low"] += SAMPLE
			if champion.global_position.distance_to(seen["last"]) < 0.05 and game.game_time > 25.0:
				seen["still"] += SAMPLE
			seen["last"] = champion.global_position
	var heroes: Array = []
	for champion: Champion in game.champions:
		var seen: Dictionary = _watch[champion]
		heroes.append({"hero": champion.champion_id, "team": champion.team, "k": champion.kills, "d": champion.deaths, "a": champion.assists,
				"cs": champion.creep_score, "level": champion.level, "items": champion.items.size(), "bag": Array(champion.items), "spells": Array(champion.spells), "gold": champion.gold,
				"dealt": roundi(champion.damage_dealt), "taken": roundi(champion.damage_taken), "healed": roundi(champion.healing_done),
				"deeds": champion.deeds, "quests": _quests_of(champion), "by": _rounded(champion.dealt_by), "augments": Array(champion.augments), "alive": seen["alive"], "fight": seen["fight"], "home": seen["home"], "low": seen["low"], "still": seen["still"]})
	print("BOTMATCH " + JSON.stringify({"seed": int(NetworkManager.launch_options.get("seed", "1")), "winner": game.winner_team, "time": roundi(game.game_time),
			"blue": _kills(game, GameConst.TEAM_BLUE), "red": _kills(game, GameConst.TEAM_RED), "towers": _towers, "lead": _lead_at, "cards": _cards, "levels": _levels, "swings": Entity.swings, "whiffs": Entity.whiffs,
			"inside": _share("inside", "seen"), "reach": _share("reach", "reach_n"), "side": _share("side", "side_n"), "heroes": heroes}))


## id -> the second in which the goal was reached, or minus the part of the way that was done.
static func _quests_of(champion: Champion) -> Dictionary:
	var list: Dictionary = {}
	for perk: Perk in champion.perks:
		if perk is AugmentPerks.Quest:
			var quest := perk as AugmentPerks.Quest
			list[String(perk.id)] = roundi(quest.done_at) if quest.done else -snappedf(quest.way / quest.goal(), 0.01)
	return list


static func _rounded(by: Dictionary) -> Dictionary:
	var sums: Dictionary = {}
	for cause: StringName in by:
		sums["attack" if cause == &"" else String(cause)] = roundi(by[cause])
	return sums


static func _kills(game: Game, team: int) -> int:
	var sum: int = 0
	for champion: Champion in game.champions:
		if champion.team == team:
			sum += champion.kills
	return sum


## How a crowd of minions looks: how many stand inside a friend, from how far they strike, how wide they spread.
func _look_at_minions(game: Game) -> void:
	for minion: Minion in game.minions:
		if minion.dead:
			continue
		_crowd["seen"] += 1
		for other: Minion in game.minions:
			if other != minion and not other.dead and other.team == minion.team \
					and minion.planar_distance_to_point(other.global_position) < 1.15:
				_crowd["inside"] += 1
				break
		if minion.is_winding_up() and minion.minion_type == Minion.MinionType.MELEE:
			var target: Entity = game.get_entity(minion._windup_target_id)
			if target is Minion:
				_crowd["reach"] += minion.planar_distance_to_point(target.global_position)
				_crowd["reach_n"] += 1
		if absf(minion.global_position.x) < 20.0:
			_crowd["side"] += absf(minion.global_position.z)
			_crowd["side_n"] += 1


func _share(what: String, of: String) -> float:
	return snappedf(float(_crowd[what]) / maxf(1.0, float(_crowd[of])), 0.01)


## Does a hero ever get stuck? Walks through two waves, past another hero, and lands a dash in the middle of a crowd.
func _walk(game: Game) -> void:
	for champion: Champion in game.champions:
		champion.brain = null
		champion.blink_to(Vector3(champion.global_position.x, 0.0, 6.0 + champion.net_id % 5))
	var hero: Champion = game.local_champion
	var other: Champion = null
	for champion: Champion in game.champions:
		if champion.team != hero.team:
			other = champion
	print("WALK free: ", await _cross(hero, []))
	var crowd: Array[Entity] = []
	for i: int in range(24):
		var minion: Minion = game.spawn_minion(i % 2, GameConst.TEAM_BLUE if i < 12 else GameConst.TEAM_RED)
		minion.global_position = Vector3(-5.0 + 1.35 * float(i % 8), 0.0, -1.4 + 1.4 * float(i / 8))
		minion.max_health = 1e6
		minion.health = 1e6
		crowd.append(minion)
	await get_tree().create_timer(1.0).timeout
	print("WALK through 24 minions: ", await _cross(hero, crowd))
	for minion: Entity in crowd:
		minion.queue_free()
	await get_tree().create_timer(0.3).timeout
	other.blink_to(Vector3(0.0, 0.0, 0.0))
	print("WALK past a standing hero: ", await _cross(hero, [other]))
	other.blink_to(Vector3(10.0, 0.0, 0.0))
	other.order_move(Vector3(-12.0, 0.0, 0.0))
	print("WALK head on into a walking hero: ", await _cross(hero, [other]))


	other.blink_to(Vector3(30.0, 0.0, 8.0))
	hero.blink_to(Vector3(-31.0, 0.0, 0.0))
	await get_tree().physics_frame
	hero.order_move(Vector3(-13.0, 0.0, 0.0))
	var time: float = 0.0
	while hero.global_position.x < -13.3 and time < 12.0:
		await get_tree().physics_frame
		time += 1.0 / 60.0
	print("WALK around a tower: %.2f s for 18 m" % time)


func _cross(hero: Champion, others: Array) -> String:
	hero.statuses.clear()
	hero.max_health = 1e6
	hero.health = 1e6
	hero.blink_to(Vector3(-10.0, 0.0, 0.0))
	await get_tree().physics_frame
	hero.order_move(Vector3(10.0, 0.0, 0.0))
	var time: float = 0.0
	var closest: float = INF
	while hero.global_position.x < 9.5 and time < 15.0:
		await get_tree().physics_frame
		time += 1.0 / 60.0
		for other: Entity in others:
			closest = minf(closest, hero.planar_distance_to_point(other.global_position) - hero.body - other.body)
	return "%.2f s for 20 m, closest bodies %.2f m, ends beside the line by %.2f m" % [time, closest, absf(hero.global_position.z)]
