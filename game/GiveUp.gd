class_name GiveUp
extends Node
## A team that sees no way out any more can vote to end the match. Bots have no say, and the other team only hears of a vote
## that passes. The server counts; everybody else knows no more than what _rpc_vote tells them.

signal changed

const LASTS: float = 40.0
const PAUSE: float = 120.0  # After a vote that failed.

## What my own team votes on right now: {"yes", "no", "people", "left"}. Empty without a vote.
var vote: Dictionary = {}
var has_voted: bool = false

var _game: Game
var _ballots: Dictionary = {}  # team -> {"yes": [net ids], "no": [net ids], "left": seconds, "people": how many}
var _again_at: Dictionary = {}  # team -> the game time from which the next vote may start


func _init(game: Game) -> void:
	name = "GiveUp"
	_game = game


## The first minutes always look worse than they are.
func opens_at() -> float:
	return GameConst.GIVE_UP_FROM_RUSH if _game.rush() > 1.0 else GameConst.GIVE_UP_FROM


## 1: it passes, -1: it cannot pass any more, 0: nothing is decided. More than half of the people in the team have to agree.
static func outcome(yes: int, no: int, people: int) -> int:
	var needed: int = people / 2 + 1
	if yes >= needed:
		return 1
	return -1 if people - no < needed else 0


func people_of(team: int) -> Array[Champion]:
	return _game.champions.filter(func(one: Champion) -> bool: return one.team == team and not one.is_bot and one.owner_peer_id != 0)


## The first yes of a team opens the vote.
@rpc("any_peer", "call_local", "reliable")
func cmd_vote(agrees: bool) -> void:
	var champion: Champion = _game._commanding_champion()
	if champion == null:
		return
	var team: int = champion.team
	if not _ballots.has(team):
		if not agrees:
			return
		var wait: float = maxf(opens_at(), float(_again_at.get(team, 0.0))) - _game.game_time
		if wait > 0.0:
			_game._notify_command_failed(champion.owner_peer_id, -1, "Your team can vote to give up in %d:%02d" % [int(wait) / 60, int(wait) % 60])
			return
		_ballots[team] = {"yes": [], "no": [], "left": LASTS, "people": 0}
	var ballot: Dictionary = _ballots[team]
	if ballot["yes"].has(champion.net_id) or ballot["no"].has(champion.net_id):
		return
	ballot["yes" if agrees else "no"].append(champion.net_id)
	_count(team)


func _count(team: int) -> void:
	var ballot: Dictionary = _ballots[team]
	var people: Array[Champion] = people_of(team)
	# Whoever has left takes the vote along: nobody decides for those who stay.
	var here: Array = people.map(func(one: Champion) -> int: return one.net_id)
	for side: String in ["yes", "no"]:
		ballot[side] = ballot[side].filter(func(id: int) -> bool: return here.has(id))
	ballot["people"] = people.size()
	var result: int = outcome(ballot["yes"].size(), ballot["no"].size(), people.size())
	if result == 0 and (float(ballot["left"]) <= 0.0 or ballot["yes"].is_empty()):
		result = -1
	for one: Champion in people:
		_tell(one.owner_peer_id, ballot["yes"].size(), ballot["no"].size(), people.size() if result == 0 else 0, float(ballot["left"]),
				ballot["yes"].has(one.net_id) or ballot["no"].has(one.net_id))
	if result == 0:
		return
	_ballots.erase(team)
	_again_at[team] = _game.game_time + PAUSE
	if result > 0:
		_game.announce("%s gives up" % ("Blue" if team == GameConst.TEAM_BLUE else "Red"), GameConst.team_flag(team), true)
		_game.end_match(GameConst.enemy_team(team), true)
		return
	for one: Champion in people:
		if one.owner_peer_id == multiplayer.get_unique_id() or multiplayer.get_peers().has(one.owner_peer_id):
			_game._notify_command_failed(one.owner_peer_id, -1, "The vote did not pass. Fight on!")


func _tell(peer: int, yes: int, no: int, people: int, left: float, voted: bool) -> void:
	if peer == multiplayer.get_unique_id():
		_rpc_vote(yes, no, people, left, voted)
	elif multiplayer.get_peers().has(peer):
		_rpc_vote.rpc_id(peer, yes, no, people, left, voted)


## Without any people the vote is over. `voted`: the server has counted my own voice.
@rpc("authority", "call_remote", "reliable")
func _rpc_vote(yes: int, no: int, people: int, left: float, voted: bool) -> void:
	has_voted = voted
	vote = {"yes": yes, "no": no, "people": people, "left": left} if people > 0 else {}
	changed.emit()


## My own voice. The first yes asks the others.
func say(agrees: bool) -> void:
	has_voted = true
	cmd_vote.rpc_id(1, agrees)
	changed.emit()


func _physics_process(delta: float) -> void:
	if not vote.is_empty():
		vote["left"] = maxf(0.0, float(vote["left"]) - delta)
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for team: int in _ballots.keys():
		if _game.phase != Game.Phase.PLAYING:
			_ballots.erase(team)
			continue
		var ballot: Dictionary = _ballots[team]
		ballot["left"] = float(ballot["left"]) - delta
		# Somebody who left does not count any more.
		if float(ballot["left"]) <= 0.0 or people_of(team).size() != int(ballot["people"]):
			_count(team)
