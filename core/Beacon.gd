class_name Beacon
extends Node
## Finds games in the same network. Whoever hosts answers a call, and the main menu calls every two seconds.
## What comes in was written by somebody else's computer, so nothing of it is used unchecked.

signal changed

const PORTS: Array[int] = [7791, 7792, 7793]  ## Three games on one computer can be found.
const WHO: String = "PILIM WHO"
const STOP: String = "PILIM STOP"
const EVERY: float = 2.0
const KEEP: float = 5.0

## The number of a game -> what its host says: name, address, port, people, mode, in_match, own (a server), version, seen.
var found: Dictionary = {}
var calling: bool = false:
	set(on):
		calling = on
		_wait = 0.0
		if not on:
			found.clear()
			_voice = null
var _ear: PacketPeerUDP
var _voice: PacketPeerUDP
var _wait: float = 0.0
var _number: String = str(randi())


func _process(delta: float) -> void:
	if NetworkManager.is_online_host() and not NetworkManager.launch_options.has("hidden"):
		_listen()
	elif _ear != null:
		_ear.close()
		_ear = null
	if calling:
		_wait -= delta
		if _wait <= 0.0:
			_wait = EVERY
			_call_out(WHO)
			_forget()
		_hear_answers()


# --- The host -----------------------------------------------------------------------------------

func _listen() -> void:
	if _ear == null:
		_ear = PacketPeerUDP.new()
		for port: int in PORTS:
			if _ear.bind(port, NetworkManager.bind_address()) == OK:
				break
	while _ear.is_bound() and _ear.get_available_packet_count() > 0:
		var word: String = _ear.get_packet().get_string_from_utf8()
		var from: String = _ear.get_packet_ip()
		if word == WHO:
			_ear.set_dest_address(from, _ear.get_packet_port())
			_ear.put_packet(JSON.stringify(_about()).to_utf8_buffer())
		elif word == STOP and from == "127.0.0.1" and NetworkManager.dedicated:  # Only from this computer.
			print("The server was stopped from the game.")
			NetworkManager.close_connection()
			get_tree().quit()
			return


func _about() -> Dictionary:
	var people: int = NetworkManager.players.values().filter(func(info: Dictionary) -> bool: return not bool(info["bot"])).size()
	return {"pilim": GameConst.GAME_VERSION, "id": _number, "name": "" if NetworkManager.dedicated else String(NetworkManager.local_player().get("name", "")),
			"port": NetworkManager.host_port, "people": people, "mode": NetworkManager.match_mode, "in_match": NetworkManager.in_match,
			"own": NetworkManager.dedicated}


# --- The one who looks for a game ---------------------------------------------------------------

## Asks a server on this computer to close.
func stop_own_server() -> void:
	_send(STOP, "127.0.0.1")


func own_server() -> Dictionary:
	for about: Dictionary in found.values():
		if about["own"] and about["address"] == "127.0.0.1":
			return about
	return {}


func _call_out(word: String) -> void:
	_send(word, "127.0.0.1")
	if NetworkManager.is_test():
		return
	_send(word, "255.255.255.255")
	for address: String in NetworkManager.local_ipv4_addresses():
		var part: PackedStringArray = address.split(".")
		# The virtual networks of Hamachi and Radmin are one large network, the one at home ends at the last dot.
		_send(word, "%s.255.255.255" % part[0] if part[0] in ["25", "26"] else "%s.%s.%s.255" % [part[0], part[1], part[2]])


func _send(word: String, address: String) -> void:
	if _voice == null:
		_voice = PacketPeerUDP.new()
		_voice.set_broadcast_enabled(true)
	for port: int in PORTS:
		if _voice.set_dest_address(address, port) == OK:
			_voice.put_packet(word.to_utf8_buffer())


func _hear_answers() -> void:
	var news: bool = false
	while _voice != null and _voice.get_available_packet_count() > 0:
		var said: Variant = JSON.parse_string(_voice.get_packet().get_string_from_utf8())
		if said is Dictionary:
			news = take_in(said, _voice.get_packet_ip()) or news
	if news:
		changed.emit()


## Returns whether something is different from before.
func take_in(said: Dictionary, address: String) -> bool:
	var id: String = String(str(said.get("id", ""))).left(24)
	var port: int = int(str(said.get("port", 0)).to_int())
	if id.is_empty() or id == _number or not said.has("pilim") or port < 1 or port > 65535:
		return false
	var before: Dictionary = found.get(id, {})
	var mode: String = str(said.get("mode", ""))
	var about: Dictionary = {"version": str(said["pilim"]).left(12), "name": NetworkManager.sanitize_text(str(said.get("name", "")), 16), "port": port,
			"address": "127.0.0.1" if String(before.get("address", "")) == "127.0.0.1" else address,
			"people": clampi(str(said.get("people", 0)).to_int(), 0, GameConst.MAX_PLAYERS), "mode": mode if GameConst.MODES.has(mode) else "mayhem",
			"in_match": str(said.get("in_match")) == "true", "own": str(said.get("own")) == "true"}
	var same: bool = before.hash() == about.merged({"seen": before.get("seen", 0)}).hash()
	about["seen"] = Time.get_ticks_msec()
	if found.size() < 12 or found.has(id):
		found[id] = about
	return not same


func _forget() -> void:
	var gone: bool = false
	for id: String in found.keys():
		if Time.get_ticks_msec() - int(found[id]["seen"]) > KEEP * 1000.0:
			found.erase(id)
			gone = true
	if gone:
		changed.emit()
