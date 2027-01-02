extends Node
## A server of its own and three players, one after the other: who leads, what the leader may do, what happens when the
## leader goes, and who gets what after everybody has left in the middle of a match. Every copy needs a --key of its own.
##   godot --headless --path . -- --dedicated --port=24990 --server-probe
##   godot --headless --path . -- --join=127.0.0.1 --port=24990 --name=First --server-probe=first   (then second, late, and again with the key of late)

var _checks: int = 0
var _failed: PackedStringArray = []


func _ready() -> void:
	var part: String = String(NetworkManager.launch_options["server-probe"])
	Profile._data = {"counts": {}, "heroes": {}, "cards": {}, "trophies": {}}
	match part:
		"first":
			await _first()
		"second":
			await _second()
		"late":
			await _late()
		"again":
			await _again()
		_:
			part = "server"
			await _server()
	print("SERVERPROBE %s: %d checks, %d failed%s" % [part, _checks, _failed.size(), "" if _failed.is_empty() else ": " + "; ".join(_failed)])
	get_tree().quit()


func _until(what: Callable, seconds: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await get_tree().create_timer(0.1).timeout
	return false


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed.append(what)


func _playing() -> bool:
	return Game.current != null and Game.current.phase == Game.Phase.PLAYING and NetworkManager.in_match


func _in_lobby(how_many: int) -> bool:
	return not NetworkManager.in_match and NetworkManager.players.size() == how_many


func _server() -> void:
	_check(await _until(func() -> bool: return NetworkManager.dedicated, 10.0) and NetworkManager.players.is_empty(), "a server begins empty")
	_check(await _until(_playing, 60.0), "no first match")
	_check(Game.current.champions.size() == 6 and Game.current.local_champion == null, "%d heroes in the first match" % Game.current.champions.size())
	await get_tree().create_timer(8.0).timeout
	Game.current.end_match(GameConst.TEAM_BLUE)
	_check(await _until(func() -> bool: return not NetworkManager.in_match, 20.0), "the leader could not end the first match")
	_check(await _until(_playing, 60.0), "no second match")
	_check(await _until(func() -> bool: return not NetworkManager.has_people(), 40.0), "the second match is never empty")
	_check(NetworkManager.in_match, "an empty match does not wait for those who left")
	_check(await _until(func() -> bool: return NetworkManager.has_people(), 40.0), "nobody can come in afterwards")
	_check(_in_lobby(1), "somebody new does not get a fresh lobby")
	_check(await _until(_playing, 60.0), "no third match")
	_check(Game.current.champions.size() == 1, "%d heroes in the third match" % Game.current.champions.size())
	_check(await _until(func() -> bool: return not NetworkManager.has_people(), 40.0), "the third match is never empty")
	_check(await _until(func() -> bool: return NetworkManager.has_people(), 40.0) and _playing(), "the one who left cannot come back")
	_check(await _until(func() -> bool: return not NetworkManager.has_people(), 40.0), "the third match is never empty again")
	NetworkManager._empty_for = NetworkManager.EMPTY_MATCH - 2.0
	_check(await _until(func() -> bool: return _in_lobby(0), 10.0), "an empty match does not end")


## Leads, changes everything that a host can change, plays, and takes everybody back.
func _first() -> void:
	_check(await _until(func() -> bool: return NetworkManager.leads(), 20.0), "the first one does not lead")
	_check(await _until(func() -> bool: return _in_lobby(2), 30.0), "the second one does not come")
	_check(NetworkManager.leads() and NetworkManager.leader_name() == "First", "the leader changed")
	await get_tree().create_timer(3.0).timeout  # The second one tries to decide something.
	_check(_in_lobby(2), "somebody who does not lead has placed a bot")
	NetworkManager.request_mode("stampede")
	for i: int in range(5):
		NetworkManager.request_add_bot(GameConst.TEAM_BLUE if i % 2 == 0 else GameConst.TEAM_RED)
	_check(await _until(func() -> bool: return _in_lobby(7) and NetworkManager.match_mode == "stampede", 5.0), "bots or mode: %d %s" % [NetworkManager.players.size(), NetworkManager.match_mode])
	var bots: Array = NetworkManager.players.keys().filter(func(id: int) -> bool: return bool(NetworkManager.players[id]["bot"]))
	NetworkManager.request_bot_champion(bots[0], "duckduck")
	NetworkManager.request_remove(bots[1])
	_check(await _until(func() -> bool: return _in_lobby(6) and NetworkManager.players[bots[0]]["champion"] == "duckduck", 5.0), "the tools for bots")
	_check(NetworkManager.not_ready() == ["Second"], "who is not ready: %s" % [NetworkManager.not_ready()])
	NetworkManager.request_start()
	await get_tree().create_timer(1.0).timeout
	_check(not NetworkManager.in_match, "the match starts without the second one")
	NetworkManager.send_chat("ready?")
	_check(await _until(func() -> bool: return NetworkManager.not_ready().is_empty(), 10.0), "the second one is never ready")
	NetworkManager.request_start()
	_check(await _until(func() -> bool: return _playing() and Game.current.local_champion != null, 60.0), "the leader cannot start")
	_check(await _until(func() -> bool: return Game.current.phase == Game.Phase.ENDED, 30.0), "no end")
	await get_tree().create_timer(2.0).timeout
	NetworkManager.request_return()
	_check(await _until(func() -> bool: return _in_lobby(6), 20.0), "not back in the lobby")
	_check(NetworkManager.leads(), "the leader is somebody else after the match")
	await get_tree().create_timer(1.0).timeout


func _second() -> void:
	_check(await _until(func() -> bool: return _in_lobby(2), 30.0), "the second one is alone")
	_check(not NetworkManager.leads() and NetworkManager.leader_name() == "First", "the second one leads")
	NetworkManager.request_add_bot(GameConst.TEAM_RED)
	NetworkManager.request_mode("aram")
	NetworkManager.request_start()
	await get_tree().create_timer(0.4).timeout
	_check(not NetworkManager.in_match and NetworkManager.match_mode != "aram", "somebody who does not lead can decide")
	var asked: Array[bool] = [false]
	NetworkManager.chat_received.connect(func(_sender: String, _team: int, text: String) -> void: asked[0] = asked[0] or text == "ready?")
	_check(await _until(func() -> bool: return asked[0], 30.0), "nobody asks")
	NetworkManager.say_ready(true)
	_check(await _until(func() -> bool: return _playing() and Game.current.local_champion != null, 60.0), "the first match")
	_check(await _until(func() -> bool: return not NetworkManager.in_match, 60.0), "the first match does not end")
	_check(await _until(func() -> bool: return NetworkManager.leads(), 30.0), "nobody leads after the first one left")
	NetworkManager.request_start()
	_check(await _until(func() -> bool: return _playing() and Game.current.local_champion != null, 60.0), "the second match does not start")
	await get_tree().create_timer(4.0).timeout


## Comes after everybody has left in the middle of a match.
func _late() -> void:
	_check(await _until(func() -> bool: return NetworkManager.leads(), 20.0), "the late one does not lead")
	_check(_in_lobby(1), "%d in the lobby" % NetworkManager.players.size())
	_check(await _until(func() -> bool: return NetworkManager.local_player().get("champion") == "luria", 5.0), "the late one has the hero %s" % NetworkManager.local_player().get("champion"))
	NetworkManager.request_start()
	_check(await _until(func() -> bool: return _playing() and Game.current.local_champion != null, 60.0), "the late one cannot start")
	_check(Game.current.local_champion.champion_id == "luria" and Game.current.champions.size() == 1, "the late one plays %s" % Game.current.local_champion.champion_id)
	await get_tree().create_timer(3.0).timeout


## The late one once more: nobody is in that match, but it is theirs.
func _again() -> void:
	_check(await _until(func() -> bool: return _playing() and Game.current.local_champion != null, 30.0), "the late one is not back in the match")
	_check(Game.current.local_champion.champion_id == "luria" and Game.current.game_time > 3.0, "the late one is back as %s after %.0f s" % [Game.current.local_champion.champion_id, Game.current.game_time])
	await get_tree().create_timer(2.0).timeout
