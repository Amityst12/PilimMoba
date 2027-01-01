extends Node
## Four copies of the game pass voice lines on: a host who only carries them, a friend who sends three, the one who approves
## them, and somebody who comes late. Each has a folder of its own, and the key is one for tests (tools/make_voice_key.gd).
##   godot --headless --path . -- --host --hidden --port=25600 --voices=<folder> --voice-key=<file> --no-voice-key --voice-probe=host
##   godot --headless --path . -- --join=127.0.0.1 ... --voice-probe=friend   (approver: without --no-voice-key; late)

var _checks: int = 0
var _failed: PackedStringArray = []


func _ready() -> void:
	var role: String = NetworkManager.launch_options["voice-probe"]
	await call("_" + role)
	print("VOICEPROBE %s %d checks, %d failed%s" % [role, _checks, _failed.size(), "" if _failed.is_empty() else ": " + "; ".join(_failed)])
	get_tree().quit()


func _until(what: Callable, seconds: float) -> bool:
	while seconds > 0.0:
		if what.call():
			return true
		await get_tree().create_timer(0.1).timeout
		seconds -= 0.1
	return false


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed.append(what)


func _tone(hertz: float) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 24000
	var data := PackedByteArray()
	data.resize(48000)
	for i: int in range(24000):
		data.encode_s16(i * 2, int(9000.0 * sin(TAU * hertz * i / 24000.0)))
	sound.data = data
	return sound


func _joined() -> bool:
	return await _until(func() -> bool: return NetworkManager.players.has(NetworkManager.local_id()) and Voices._offered, 20.0)


func _host() -> void:
	_check(not VoiceSeal.can_seal(), "the host has the key")
	_check(await _until(func() -> bool: return Voices.waiting_lines().size() == 3, 20.0), "the host carries %d lines, not 3" % Voices.waiting_lines().size())
	_check(not Voices.has("amit/kill"), "the host hears a line that nobody approved")
	_check(not Voices.decide(Voices.waiting_lines()[0]["id"], true) if not Voices.waiting_lines().is_empty() else false, "the host approves lines")
	_check(await _until(func() -> bool: return Voices.state_of("amit/kill") == "all", 20.0), "the approved line does not reach the host")
	_check(await _until(func() -> bool: return Voices.waiting_lines().is_empty(), 8.0), "decided lines are still carried: %d" % Voices.waiting_lines().size())
	await get_tree().create_timer(14.0).timeout
	_check(not Voices.has("amit/taunt") and not Voices.has("amit/victory"), "a forged line got in")
	_check(not Voices.has("amit/ult"), "the removed line is still there")
	_check(Voices._approvers.size() <= 1, "somebody else counts as the approver")


func _friend() -> void:
	for moment: Array in [["kill", 300.0], ["ult", 400.0], ["death", 500.0], ["pick", 600.0]]:
		_check(Voices.record("amit/" + moment[0], _tone(moment[1])), "no recording")
		_check(Voices.state_of("amit/" + moment[0]) == "own", "a new line is not the own one")
	for moment: String in ["kill", "ult", "death"]:
		_check(Voices.send("amit/" + moment) and Voices.state_of("amit/" + moment) == "sent", "%s was not sent" % moment)
	Voices._look_around()
	_check(Voices.waiting_lines().size() == 3 and Voices.state_of("amit/kill") == "sent", "the sent lines are lost after a restart")
	_check(await _joined(), "the friend is not in the lobby")
	# Who hears the line of a hero in the lobby: whoever takes him, and nobody else.
	var before: Dictionary = NetworkManager.players.duplicate(true)
	Voices._enabled = true  # Without a screen nothing speaks.
	for id: int in [1, NetworkManager.local_id()]:
		for hero: String in ["erez", "amit"]:
			NetworkManager.players[id]["champion"] = hero
			Voices._on_lobby_changed()
		_check(Voices._quiet_until.has("amit/pick") == (id != 1), "the pick of player %d" % id)
	Voices.hush()
	Voices._enabled = false
	NetworkManager.players = before
	Voices._on_lobby_changed()
	# Somebody with a changed game: a line with a made-up seal, one with the seal of another line, and a made-up answer.
	var data: PackedByteArray = Voices._packed("amit/pick")
	var fake: PackedByteArray = Crypto.new().generate_random_bytes(256)
	Voices._rpc_clip.rpc_id(1, "amit/taunt", int(Time.get_unix_time_from_system()), data, fake)
	Voices._rpc_answer.rpc_id(1, fake)
	Voices._rpc_settled.rpc_id(1, Voices._waiting_ids())
	_check(await _until(func() -> bool: return Voices.state_of("amit/kill") == "all", 25.0), "the approved line does not come back")
	Voices._rpc_clip.rpc_id(1, "amit/victory", int(Voices._global["amit/kill"][0]) if Voices._global.has("amit/kill") else 1, data, Voices._global["amit/kill"][2] if Voices._global.has("amit/kill") else fake)
	_check(await _until(func() -> bool: return Voices.state_of("amit/death") == "no", 8.0), "the declined line is '%s'" % Voices.state_of("amit/death"))
	_check(not Voices.send("amit/death"), "a declined line can be sent again")
	_check(Voices.state_of("amit/pick") == "own", "a line that was never sent is '%s'" % Voices.state_of("amit/pick"))
	_check(await _until(func() -> bool: return Voices._global.has("amit/ult") and Voices._global["amit/ult"][3], 12.0), "the removal does not reach the friend")
	Voices.erase("amit/pick")
	_check(not Voices.has("amit/pick"), "the own line was not deleted")
	Voices.erase("amit/kill")
	_check(Voices.has("amit/kill"), "a friend can delete the line of everybody")


func _approver() -> void:
	_check(VoiceSeal.can_seal(), "the approver has no key")
	_check(await _joined(), "the approver is not in the lobby")
	_check(await _until(func() -> bool: return Voices.waiting_lines().size() == 3, 15.0), "the approver sees %d lines, not 3" % Voices.waiting_lines().size())
	_check(Voices.waiting_lines().all(func(line: Dictionary) -> bool: return line["by"] == Settings.player_name.strip_edges().left(16)), "the name is wrong")
	for line: Dictionary in Voices.waiting_lines():
		_check(absf(Voices.listen(line["data"]) - 1.0) < 0.1, "a waiting line cannot be heard")
		_check(Voices.decide(line["id"], line["key"] != "amit/death"), "no decision")
	_check(Voices.waiting_lines().is_empty() and Voices.state_of("amit/kill") == "all" and not Voices.has("amit/death"), "the decisions do not count here")
	await get_tree().create_timer(4.0).timeout
	Voices.erase("amit/ult")
	_check(not Voices.has("amit/ult"), "the line of everybody was not removed")
	await get_tree().create_timer(3.0).timeout
	Voices._look_around()
	_check(Voices.state_of("amit/kill") == "all" and Voices.waiting_lines().is_empty(), "something is lost after a restart")


func _late() -> void:
	_check(await _joined(), "the late one is not in the lobby")
	_check(await _until(func() -> bool: return Voices.state_of("amit/kill") == "all", 8.0), "the late one does not get the line")
	await get_tree().create_timer(1.5).timeout
	_check(not Voices.has("amit/ult") and not Voices.has("amit/death") and not Voices.has("amit/taunt"), "the late one gets too much")
	_check(Voices._waiting.is_empty(), "the late one gets lines that wait")


# --- A server and the game of the approver on one computer, with one folder and one key ------------------------------

func _server() -> void:
	_check(await _until(func() -> bool: return Voices.waiting_lines().size() == 2, 20.0), "the server has %d lines, not 2" % Voices.waiting_lines().size())
	_check(VoiceSeal.can_seal() and NetworkManager.dedicated, "not a server with the key")
	_check(await _until(func() -> bool: return Voices.state_of("amit/kill") == "all" and Voices.waiting_lines().is_empty(), 30.0), "the server does not notice what was decided beside it")
	await get_tree().create_timer(6.0).timeout


func _stays() -> void:
	for moment: Array in [["kill", 300.0], ["death", 500.0]]:
		_check(Voices.record("amit/" + moment[0], _tone(moment[1])) and Voices.send("amit/" + moment[0]), "not sent")
	_check(await _joined(), "not in the lobby")
	_check(await _until(func() -> bool: return Voices.state_of("amit/kill") == "all", 40.0), "the line approved offline is '%s'" % Voices.state_of("amit/kill"))
	_check(await _until(func() -> bool: return Voices.state_of("amit/death") == "no", 5.0), "the line declined offline is '%s'" % Voices.state_of("amit/death"))
	_check(NetworkManager.players.has(NetworkManager.local_id()), "he was not here all the time")


## Comes in, leaves, decides in the menu and comes back.
func _boss() -> void:
	var port: int = int(NetworkManager.launch_options["port"])
	_check(await _joined() and await _until(func() -> bool: return Voices.waiting_lines().size() == 2, 10.0), "%d lines wait, not 2" % Voices.waiting_lines().size())
	NetworkManager.leave()
	_check(await _until(func() -> bool: return NetworkManager.mode == NetworkManager.Mode.NONE, 5.0), "still connected")
	await get_tree().create_timer(1.0).timeout
	for line: Dictionary in Voices.waiting_lines():
		_check(Voices.decide(line["id"], line["key"] == "amit/kill"), "no decision")
	await get_tree().create_timer(1.0).timeout
	NetworkManager.join("127.0.0.1", port, "Boss")
	_check(await _joined(), "did not come back")
	await get_tree().create_timer(3.0).timeout
	_check(Voices.waiting_lines().is_empty() and Voices.state_of("amit/kill") == "all", "decided lines come back")


## Whether the key of this computer fits the public half in the game: --voice-probe=key, without the other options.
func _key() -> void:
	var data := PackedByteArray([1, 2, 3])
	var seal: PackedByteArray = VoiceSeal.seal_line("amit/kill", 5, data)
	_check(VoiceSeal.can_seal(), "no fitting key here")
	_check(VoiceSeal.is_line("amit/kill", 5, data, seal), "the seal does not hold")
	_check(not VoiceSeal.is_line("amit/kill", 6, data, seal) and not VoiceSeal.is_line("amit/ult", 5, data, seal) and not VoiceSeal.is_line("amit/kill", 5, PackedByteArray([1, 2]), seal), "the seal fits something else")
