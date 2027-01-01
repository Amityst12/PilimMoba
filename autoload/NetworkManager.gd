extends Node
## Connection lifecycle, lobby state and scene flow (menu -> lobby -> match -> lobby).
##
## The host is authoritative over the lobby: clients send requests (team, champion, chat)
## and the host broadcasts the resulting lobby state. Practice mode runs the same code
## with an OfflineMultiplayerPeer, so single player and multiplayer share every code path.

signal lobby_changed
signal status_changed(text: String, is_error: bool)
signal chat_received(sender: String, team: int, text: String)
signal peer_left(peer_id: int, player_name: String)
## A player whose match scene came up while the match was already running.
signal peer_arrived(peer_id: int)

enum Mode { NONE, HOST, CLIENT, OFFLINE }

const MENU_SCENE: String = "res://ui/menu/MainMenu.tscn"
const LOBBY_SCENE: String = "res://ui/menu/Lobby.tscn"
const GAME_SCENE: String = "res://game/Game.tscn"
const CONNECT_TIMEOUT: float = 8.0
## After a broken connection the game tries this often to get back into the match, with a pause before each time.
const COMEBACK_TRIES: int = 5
const HOME: String = "In the same network"
const COMEBACK_PAUSE: float = 2.0
## Instead of the name of a hero: the host draws one when the match starts.
const RANDOM: String = "random"
const BOT_NAMES: Array[String] = ["Alma", "Bram", "Cora", "Dax", "Elin", "Finn", "Gwen", "Hugo", "Iris", "Juno"]

var mode: Mode = Mode.NONE
## peer id (bots use negative ids) -> {id, name, team, champion, bot}
var players: Dictionary = {}
var in_match: bool = false
## Peers whose match scene is ready. It lives here because a fast client can finish before the host does.
var loaded_peers: Dictionary = {}
## Words on the command line that start a test instead of a game.
const TOOLS: Array[String] = ["visual-shots", "autotest", "bot-match", "pair-probe", "return-probe", "guest-probe", "server-probe", "line-probe", "twin-probe", "ui-audit", "perk-test", "monkey", "mirror-probe"]

## A server of its own: nobody plays on this copy, it only keeps the lobby and the matches going.
var dedicated: bool = false
var beacon: Beacon
## Who starts the matches, chooses the mode and places the bots: the host. On a server of its own it is the player who
## has been there longest.
var leader: int = 1
var _empty_for: float = 0.0   # Server: seconds without a player.
var _over_for: float = 0.0    # Server: seconds since the match ended.
const EMPTY_MATCH: float = 60.0    ## So long a match waits for somebody to come back.
const EMPTY_SERVER: float = 7200.0 ## So long a server waits for players before it closes itself, unless it was started with --stay.
const OVER_TIME: float = 120.0     ## So long a server shows the scores.
var host_port: int = GameConst.DEFAULT_PORT
## Message the main menu shows after returning (e.g. why the connection closed).
var pending_message: String = ""
var launch_options: Dictionary = {}
var launch_consumed: bool = false

var _pending_name: String = ""
var _connect_elapsed: float = -1.0
var _comeback: int = 0
var _comeback_wait: float = 0.0
var _host_said_bye: bool = false
var _host_address: Array = ["", 0]
var _keys: Dictionary = {}  # Host only: peer id -> secret number of that player's copy.
var _away: Dictionary = {}  # Host only: secret number -> the entry of a player who left during this match.
var _wardrobes: Dictionary = {}  # Host only: peer id -> {hero: [look, mastery]} of somebody who takes a random hero.
var _next_bot_id: int = -1
var _quit_after: float = -1.0
var _screenshot_times: Array[float] = []
var _screenshot_dir: String = ""
var _run_time: float = 0.0
## One of GameConst.MODES.
var match_mode: String = "mayhem"
## Player id -> milliseconds to the host and back. The host itself and the bots are not in it.
var delays: Dictionary = {}
var _delay_wait: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	beacon = Beacon.new()
	beacon.name = "Beacon"
	add_child(beacon)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	_parse_launch_options()


# --- Public API -------------------------------------------------------------------------------------

func host(port: int, player_name: String, as_dedicated: bool = false) -> Error:
	_comeback = 0
	close_connection()
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_address())
	var error: Error = peer.create_server(port, GameConst.MAX_PLAYERS)
	if error != OK:
		status_changed.emit("Could not host on port %d (%s). Is a server already running on this port?" % [port, error_string(error)], true)
		return error
	multiplayer.multiplayer_peer = peer
	mode = Mode.HOST
	dedicated = as_dedicated
	leader = 0 if dedicated else 1
	_empty_for = 0.0
	if dedicated:
		Engine.max_fps = GameConst.SERVER_FPS
		print("The server is open on port %d. Addresses in this network: %s" % [port, ", ".join(local_ipv4_addresses())])
	host_port = port
	match_mode = Settings.last_mode
	players.clear()
	in_match = false
	if not dedicated:
		players[1] = _make_player(1, sanitize_name(player_name, 1), GameConst.TEAM_BLUE, Settings.last_champion, false)
	lobby_changed.emit()
	_change_scene(LOBBY_SCENE)
	return OK


func join(address: String, port: int, player_name: String, again: bool = false) -> Error:
	if not again:
		_comeback = 0
	_host_said_bye = false
	_host_address = [address, port]
	close_connection()
	address = address.strip_edges()
	if address.is_empty():
		address = "127.0.0.1"
	var peer := ENetMultiplayerPeer.new()
	var error: Error = peer.create_client(address, port)
	if error != OK:
		status_changed.emit("Could not connect to %s:%d (%s)." % [address, port, error_string(error)], true)
		return error
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	_pending_name = player_name
	_connect_elapsed = 0.0
	if not again:
		status_changed.emit("Connecting to %s:%d..." % [address, port], false)
	return OK


func start_practice(player_name: String) -> void:
	_comeback = 0
	close_connection()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.OFFLINE
	match_mode = Settings.last_mode
	players.clear()
	in_match = false
	players[1] = _make_player(1, sanitize_name(player_name, 1), GameConst.TEAM_BLUE, Settings.last_champion, false)
	_add_bot(GameConst.TEAM_BLUE)
	_add_bot(GameConst.TEAM_RED)
	_add_bot(GameConst.TEAM_RED)
	lobby_changed.emit()
	_change_scene(LOBBY_SCENE)


## Leaves the current session and returns to the main menu with an optional message.
func leave(message: String = "") -> void:
	close_connection()
	pending_message = message
	_change_scene(MENU_SCENE)


func close_connection() -> void:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if mode == Mode.HOST and peer is ENetMultiplayerPeer and not multiplayer.get_peers().is_empty():
		_rpc_farewell.rpc()  # Or the guests would try to come back.
		(peer as ENetMultiplayerPeer).host.flush()
		OS.delay_msec(40)
	mode = Mode.NONE
	_keys.clear()
	_wardrobes.clear()
	_away.clear()
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	in_match = false
	dedicated = false
	leader = 1
	_connect_elapsed = -1.0


## A run of one of the test tools, started from the command line.
func is_test() -> bool:
	for tool: String in TOOLS:
		if launch_options.has(tool):
			return true
	return false


## Under which of the addresses of this computer a game is open: all of them, but a test is nobody else's business.
func bind_address() -> String:
	return String(launch_options.get("bind", "127.0.0.1" if is_test() else "*"))


func is_host() -> bool:
	return mode == Mode.HOST or mode == Mode.OFFLINE


## Whether the player of this copy is the one who decides in the lobby.
func leads() -> bool:
	return mode != Mode.NONE and local_id() == leader


func leader_name() -> String:
	return String(players.get(leader, {}).get("name", ""))


func has_people() -> bool:
	return players.values().any(func(info: Dictionary) -> bool: return not bool(info["bot"]))


func is_online_host() -> bool:
	return mode == Mode.HOST


func is_offline() -> bool:
	return mode == Mode.OFFLINE


func local_id() -> int:
	return multiplayer.get_unique_id()


func local_player() -> Dictionary:
	return players.get(local_id(), {})


func local_team() -> int:
	return int(local_player().get("team", GameConst.TEAM_BLUE))


func team_count(team: int) -> int:
	var count: int = 0
	for info: Dictionary in players.values():
		if int(info["team"]) == team:
			count += 1
	return count


static func local_ipv4_addresses() -> PackedStringArray:
	return PackedStringArray(local_places().map(func(place: Array) -> String: return place[0]))


## Where others can reach this computer: [address, words]. The networks of virtual machines are left out.
static func local_places() -> Array:
	var result: Array = []
	for part: Dictionary in IP.get_local_interfaces():
		var title: String = String(part["friendly"])
		if ["virtualbox", "vmware", "vethernet", "wsl", "loopback", "docker"].any(func(word: String) -> bool: return title.to_lower().contains(word)):
			continue
		for address: String in part["addresses"]:
			# 192.168.56 is the network of VirtualBox, whatever Windows calls it.
			if address.count(".") == 3 and not ["127.", "169.254.", "192.168.56."].any(func(start: String) -> bool: return address.begins_with(start)):
				var far: bool = ["radmin", "hamachi", "tailscale", "zerotier"].any(func(word: String) -> bool: return title.to_lower().contains(word))
				result.append([address, title if far else HOME])
	return result


static func sanitize_text(text: String, max_length: int) -> String:
	var clean: String = text.strip_edges().replace("\n", " ").replace("\t", " ")
	clean = clean.replace("[", "(").replace("]", ")")
	return clean.substr(0, max_length)


func sanitize_name(player_name: String, id: int) -> String:
	var clean: String = sanitize_text(player_name, 16)
	if clean.is_empty():
		clean = "Player%d" % (absi(id) % 1000)
	var base: String = clean
	var suffix: int = 2
	while _name_taken(clean, id):
		clean = "%s%d" % [base.substr(0, 14), suffix]
		suffix += 1
	return clean


# --- Lobby requests (any peer -> host) ------------------------------------------------------------------

func request_team(team: int) -> void:
	_rpc_request_team.rpc_id(1, team)


func request_champion(champion_id: String) -> void:
	Settings.last_champion = champion_id
	Settings.save_settings()
	_send_champion()


func _send_champion() -> void:
	var wanted: String = Settings.last_champion
	if wanted == RANDOM:
		_rpc_request_champion.rpc_id(1, wanted, 0, 0, _wardrobe())
	else:
		_rpc_request_champion.rpc_id(1, wanted, Settings.look_of(StringName(wanted)), Profile.level(wanted))


## The look and the mastery of this player for every hero.
func _wardrobe() -> Dictionary:
	var all: Dictionary = {}
	for hero: StringName in ChampionDB.IDS:
		all[String(hero)] = [Settings.look_of(hero), Profile.level(String(hero))]
	return all


func say_ready(ready_now: bool) -> void:
	_rpc_say_ready.rpc_id(1, ready_now)


## Who keeps the match from starting: everybody but the bots and the one who starts it.
func not_ready() -> Array[String]:
	var names: Array[String] = []
	for id: int in players:
		if id != leader and not bool(players[id]["bot"]) and not bool(players[id].get("ready", false)):
			names.append(String(players[id]["name"]))
	return names


func request_spells(spells: PackedStringArray) -> void:
	Settings.last_spells = SpellDB.checked(spells)
	Settings.save_settings()
	_rpc_request_spells.rpc_id(1, Settings.last_spells)


func request_mode(new_mode: String) -> void:
	_rpc_request_mode.rpc_id(1, new_mode)


## New teams by lot.
func request_mix() -> void:
	_rpc_request_mix.rpc_id(1)


func request_add_bot(team: int) -> void:
	_rpc_request_add_bot.rpc_id(1, team)


func request_remove(player_id: int) -> void:
	_rpc_request_remove.rpc_id(1, player_id)


func request_bot_champion(bot_id: int, champion_id: String) -> void:
	_rpc_request_bot_champion.rpc_id(1, bot_id, champion_id)


## One more match: everybody goes back to the lobby.
func request_return() -> void:
	_rpc_request_return.rpc_id(1)


func request_start() -> void:
	_rpc_request_start.rpc_id(1)


func send_chat(text: String) -> void:
	if text.strip_edges().is_empty():
		return
	_rpc_chat_request.rpc_id(1, text)


func start_match() -> void:
	if not is_host() or in_match or players.is_empty():
		return
	loaded_peers.clear()
	_away.clear()
	in_match = true
	_draw_heroes()
	_broadcast_lobby()
	_rpc_load_game.rpc()


## Whoever wants a random hero gets one now, if possible one whom nobody else has.
func _draw_heroes() -> void:
	var taken: Array = players.values().map(func(info: Dictionary) -> String: return String(info["champion"]))
	for id: int in players:
		if String(players[id]["champion"]) != RANDOM:
			continue
		var all: Array = ChampionDB.IDS.map(func(hero: StringName) -> String: return String(hero))
		var free: Array = all.filter(func(hero: String) -> bool: return not taken.has(hero))
		var hero: String = (free if not free.is_empty() else all).pick_random()
		taken.append(hero)
		var clothes: Dictionary = _wardrobe() if id == 1 and not dedicated else _wardrobes.get(id, {})
		var own: Variant = clothes.get(hero)
		var fits: bool = own is Array and (own as Array).size() == 2 and own[0] is int and own[1] is int
		players[id]["champion"] = hero
		players[id]["look"] = SkinDB.checked(hero, own[0]) if fits else 0
		players[id]["mastery"] = clampi(own[1], 0, Profile.STEPS.size()) if fits else 0
		players[id]["random"] = true


## After a match everybody says again when they are ready, and a random hero is random again.
func _tidy_lobby() -> void:
	for info: Dictionary in players.values():
		info["ready"] = false
		if info.has("random"):
			info.erase("random")
			info["champion"] = RANDOM
			info["look"] = 0
			info["mastery"] = 0


func return_to_lobby() -> void:
	if not is_host() or not in_match:
		return
	if Game.current:
		Game.current.cleanup_networked_entities()
	await get_tree().create_timer(0.4).timeout
	in_match = false
	_tidy_lobby()
	_broadcast_lobby()
	_rpc_return_to_lobby.rpc()


# --- Connection events ------------------------------------------------------------------------------------

func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server() or not players.has(id):
		return
	var player_name: String = players[id]["name"]
	if in_match and _keys.has(id):
		_away[_keys[id]] = players[id]
	_keys.erase(id)
	_wardrobes.erase(id)
	players.erase(id)
	if in_match:
		peer_left.emit(id, player_name)
	_broadcast_lobby()
	_system_chat("%s left the game." % player_name)


func _on_connected_to_server() -> void:
	_connect_elapsed = -1.0
	status_changed.emit("Connected!", false)
	_rpc_register.rpc_id(1, _pending_name, GameConst.GAME_VERSION, String(launch_options.get("key", Settings.player_key)))


func _on_connection_failed() -> void:
	if mode == Mode.CLIENT:
		_give_up("Could not connect to the server. Check the address, port and firewall.")


func _on_server_disconnected() -> void:
	if mode != Mode.CLIENT:
		return
	if _host_said_bye or not in_match:
		_comeback = 0
		leave("The host closed the game.")
		return
	_comeback = COMEBACK_TRIES
	_comeback_wait = COMEBACK_PAUSE
	leave("The connection broke. Getting you back into the match...")


## The host cannot be reached: the next try, or back to the menu.
func _give_up(message: String) -> void:
	if _comeback <= 0:
		leave(message)
		return
	close_connection()
	_comeback_wait = COMEBACK_PAUSE


func _come_back(delta: float) -> void:
	_comeback_wait -= delta
	if _comeback_wait > 0.0:
		return
	status_changed.emit("The connection broke. Getting you back into the match (try %d of %d)..." % [COMEBACK_TRIES - _comeback + 1, COMEBACK_TRIES], false)
	_comeback -= 1
	join(_host_address[0], _host_address[1], _pending_name, true)


func _process(delta: float) -> void:
	_run_time += delta
	if _connect_elapsed >= 0.0:
		_connect_elapsed += delta
		if _connect_elapsed > CONNECT_TIMEOUT and mode == Mode.CLIENT:
			_give_up("Connection timed out. Make sure the host is running and the port is open.")
	elif _comeback > 0 and mode == Mode.NONE:
		_come_back(delta)
	if dedicated:
		_mind_the_server(delta)
	_measure_delays(delta)
	_process_dev_options()


## The host tells everybody every two seconds how good each connection is.
func _measure_delays(delta: float) -> void:
	_delay_wait -= delta
	if _delay_wait > 0.0:
		return
	_delay_wait = 2.0
	if mode == Mode.NONE:
		delays.clear()
	var line := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if mode != Mode.HOST or line == null:
		return
	delays.clear()
	for id: int in multiplayer.get_peers():
		delays[id] = int(line.get_peer(id).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
	if not delays.is_empty():
		_rpc_delays.rpc(delays)


@rpc("authority", "call_remote", "unreliable")
func _rpc_delays(all: Dictionary) -> void:
	delays = all


## In milliseconds, 0 where there is none to speak of.
func delay(id: int) -> int:
	return int(delays.get(id, 0))


## Nobody sits at a server of its own, so it cleans up by itself.
func _mind_the_server(delta: float) -> void:
	_empty_for = 0.0 if has_people() else _empty_for + delta
	var over: bool = in_match and Game.current != null and Game.current.phase == Game.Phase.ENDED
	_over_for = _over_for + delta if over else 0.0
	if in_match and (_empty_for > EMPTY_MATCH or _over_for > OVER_TIME):
		_empty_for = 0.0
		_over_for = 0.0
		return_to_lobby()
	elif not in_match and _empty_for > 0.0 and not players.is_empty():
		players.clear()  # Only bots are left.
		lobby_changed.emit()
	elif _empty_for > EMPTY_SERVER and not launch_options.has("stay"):
		print("Nobody has been here for two hours. The server closes.")
		get_tree().quit()


## The one who has been there longest. The players are kept in the order in which they came.
func _choose_leader() -> void:
	if not dedicated:
		leader = 1
	elif not players.has(leader) or bool(players[leader]["bot"]):
		leader = 0
		for id: int in players:
			if not bool(players[id]["bot"]):
				leader = id
				print("%s leads the lobby." % players[id]["name"])
				break


# --- RPC handlers ---------------------------------------------------------------------------------------------

func _sender() -> int:
	var sender: int = multiplayer.get_remote_sender_id()
	return sender if sender != 0 else multiplayer.get_unique_id()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_register(player_name: String, version: String, key: String) -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if version != GameConst.GAME_VERSION:
		_reject(id, "You have version %s, this game needs %s. Get it at github.com/Amityst12/PilimMoba" % [version.left(12), GameConst.GAME_VERSION])
		return
	key = key.left(64)
	if in_match:
		if not _seat_latecomer(id, player_name, key):
			_reject(id, "A match is running, and every hero is taken. Try again when it ends.")
			return
		_broadcast_lobby()
		_rpc_load_game.rpc_id(id)
		return
	var team: int = GameConst.TEAM_BLUE if team_count(GameConst.TEAM_BLUE) <= team_count(GameConst.TEAM_RED) else GameConst.TEAM_RED
	if team_count(team) >= GameConst.MAX_TEAM_SIZE:
		# Replace a bot if the lobby is full of bots.
		var bot_id: int = _find_bot(team)
		if bot_id == 0:
			bot_id = _find_bot(GameConst.enemy_team(team))
			team = GameConst.enemy_team(team)
		if bot_id == 0:
			_reject(id, "The lobby is full.")
			return
		players.erase(bot_id)
	_keys[id] = key
	players[id] = _make_player(id, sanitize_name(player_name, id), team, String(ChampionDB.default_id()), false)
	_broadcast_lobby()
	_system_chat("%s joined the lobby." % players[id]["name"])


## Somebody comes in while a match is running: back to the hero they left, or in the place of a bot.
func _seat_latecomer(id: int, player_name: String, key: String) -> bool:
	for other: int in _keys.keys():
		if other != id and _keys[other] == key and players.has(other):
			_on_peer_disconnected(other)  # The old connection is dead, this host has just not noticed yet.
			(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(other)
	var seat: Dictionary = {}
	if _away.has(key):
		seat = _away[key]
		_away.erase(key)
	else:
		var people := func(team: int) -> int:
			return players.values().filter(func(info: Dictionary) -> bool: return not bool(info["bot"]) and int(info["team"]) == team).size()
		var short: int = GameConst.TEAM_BLUE if people.call(GameConst.TEAM_BLUE) <= people.call(GameConst.TEAM_RED) else GameConst.TEAM_RED
		var bot_id: int = _find_bot(short)
		if bot_id == 0:
			bot_id = _find_bot(GameConst.enemy_team(short))
		if bot_id != 0:
			seat = players[bot_id]
			players.erase(bot_id)
		elif not _away.is_empty():
			var gone: String = _away.keys()[0]
			seat = _away[gone]
			seat.erase("random")  # That was the wish of the one who left.
			_away.erase(gone)
	if seat.is_empty():
		return false
	seat["id"] = id
	seat["bot"] = false
	seat["name"] = sanitize_name(player_name, id)
	players[id] = seat
	_keys[id] = key
	return true


func _reject(id: int, reason: String) -> void:
	_rpc_rejected.rpc_id(id, reason)
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		if multiplayer.multiplayer_peer != null and mode == Mode.HOST and multiplayer.get_peers().has(id):
			multiplayer.multiplayer_peer.disconnect_peer(id))


@rpc("authority", "call_remote", "reliable")
func _rpc_farewell() -> void:
	_host_said_bye = true


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	_comeback = 0
	leave(reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_lobby_state(state: Dictionary, match_running: bool, new_mode: String, new_leader: int) -> void:
	match_mode = new_mode
	leader = new_leader
	_comeback = 0
	var was_empty: bool = players.is_empty()
	players = state
	in_match = match_running
	if was_empty and not in_match:
		_change_scene(LOBBY_SCENE)
		_send_champion()
		_rpc_request_spells.rpc_id(1, Settings.last_spells)
	lobby_changed.emit()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_team(team: int) -> void:
	var id: int = _sender()
	if not multiplayer.is_server() or in_match or not players.has(id):
		return
	if team != GameConst.TEAM_BLUE and team != GameConst.TEAM_RED or int(players[id]["team"]) == team:
		return
	if team_count(team) >= GameConst.MAX_TEAM_SIZE:
		return
	players[id]["team"] = team
	_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_champion(champion_id: String, look: int = 0, mastery: int = 0, wardrobe: Dictionary = {}) -> void:
	var id: int = _sender()
	if not multiplayer.is_server() or in_match or not players.has(id):
		return
	if champion_id == RANDOM:
		if wardrobe.size() <= ChampionDB.IDS.size():
			_wardrobes[id] = wardrobe
	elif not ChampionDB.has_champion(StringName(champion_id)):
		return
	players[id]["champion"] = champion_id
	players[id]["look"] = SkinDB.checked(champion_id, look)
	players[id]["mastery"] = clampi(mastery, 0, Profile.STEPS.size())
	_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_spells(spells: PackedStringArray) -> void:
	var id: int = _sender()
	if not multiplayer.is_server() or in_match or not players.has(id):
		return
	players[id]["spells"] = SpellDB.checked(spells)
	_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_mode(new_mode: String) -> void:
	if multiplayer.is_server() and _sender() == leader and not in_match and GameConst.MODES.has(new_mode):
		match_mode = new_mode
		Settings.last_mode = new_mode
		Settings.save_settings()
		_broadcast_lobby()


## First the people, so that both teams get as many of them, then the bots.
@rpc("any_peer", "call_local", "reliable")
func _rpc_request_mix() -> void:
	if not multiplayer.is_server() or _sender() != leader or in_match:
		return
	var people: Array = players.keys().filter(func(id: int) -> bool: return not bool(players[id]["bot"]))
	var bots: Array = players.keys().filter(func(id: int) -> bool: return bool(players[id]["bot"]))
	people.shuffle()
	bots.shuffle()
	var blue: bool = randf() < 0.5
	for id: int in people + bots:
		players[id]["team"] = GameConst.TEAM_BLUE if blue else GameConst.TEAM_RED
		blue = not blue
	_system_chat("New teams were drawn.")
	_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_add_bot(team: int) -> void:
	if not multiplayer.is_server() or _sender() != leader or in_match:
		return
	_add_bot(team)
	_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_remove(player_id: int) -> void:
	if not multiplayer.is_server() or _sender() != leader or in_match or player_id == leader or not players.has(player_id):
		return
	var info: Dictionary = players[player_id]
	players.erase(player_id)
	if not bool(info["bot"]):
		_reject(player_id, "You were removed from the lobby by the host.")
		_system_chat("%s was removed by the host." % info["name"])
	_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_bot_champion(bot_id: int, champion_id: String) -> void:
	if not multiplayer.is_server() or _sender() != leader or in_match or not players.has(bot_id):
		return
	if bool(players[bot_id]["bot"]) and ChampionDB.has_champion(StringName(champion_id)):
		players[bot_id]["champion"] = champion_id
		_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_say_ready(ready_now: bool) -> void:
	var id: int = _sender()
	if multiplayer.is_server() and not in_match and players.has(id) and bool(players[id].get("ready", false)) != ready_now:
		players[id]["ready"] = ready_now
		_broadcast_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_start() -> void:
	if multiplayer.is_server() and _sender() == leader and not_ready().is_empty():
		start_match()


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_return() -> void:
	if multiplayer.is_server() and _sender() == leader and in_match and Game.current != null and Game.current.phase == Game.Phase.ENDED:
		return_to_lobby()


@rpc("any_peer", "call_local", "reliable")
func _rpc_chat_request(text: String) -> void:
	if not multiplayer.is_server():
		return
	var id: int = _sender()
	var clean: String = sanitize_text(text, 140)
	if clean.is_empty():
		return
	var info: Dictionary = players.get(id, {})
	var sender_name: String = String(info.get("name", "Spectator"))
	_rpc_chat.rpc(sender_name, int(info.get("team", 0)), clean)


@rpc("authority", "call_local", "reliable")
func _rpc_chat(sender_name: String, team: int, text: String) -> void:
	chat_received.emit(sender_name, team, text)


@rpc("authority", "call_local", "reliable")
func _rpc_load_game() -> void:
	in_match = true
	_paint_teams(true)
	if not Fx.is_headless():
		LoadingScreen.open(get_tree())
		# The cards slide in first; building the match then freezes a finished picture.
		await get_tree().create_timer(0.75).timeout
		if not in_match:
			return
	_change_scene(GAME_SCENE)


## Tells the host that this computer has the match scene open.
func report_loaded() -> void:
	if multiplayer.is_server():
		loaded_peers[multiplayer.get_unique_id()] = true
	else:
		_rpc_loaded.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_loaded() -> void:
	if multiplayer.is_server():
		var peer: int = multiplayer.get_remote_sender_id()
		loaded_peers[peer] = true
		peer_arrived.emit(peer)


@rpc("authority", "call_local", "reliable")
func _rpc_return_to_lobby() -> void:
	in_match = false
	_change_scene(LOBBY_SCENE)


# --- Internals -----------------------------------------------------------------------------------------------

func _broadcast_lobby() -> void:
	_choose_leader()
	lobby_changed.emit()
	if mode == Mode.HOST:
		_rpc_lobby_state.rpc(players, in_match, match_mode, leader)


func _system_chat(text: String) -> void:
	if multiplayer.is_server():
		_rpc_chat.rpc("", 0, text)


func _make_player(id: int, player_name: String, team: int, champion_id: String, is_bot: bool) -> Dictionary:
	if champion_id != RANDOM and not ChampionDB.has_champion(StringName(champion_id)):
		champion_id = String(ChampionDB.default_id())
	var spells: PackedStringArray = Settings.last_spells if id == 1 and not dedicated else SpellDB.DEFAULT
	if is_bot:
		spells = PackedStringArray(["flash", ["snowball", "heal", "barrier", "ignite", "exhaust", "ghost"].pick_random()])
	var look: int = randi() % SkinDB.PER_HERO if is_bot else Settings.look_of(StringName(champion_id)) if id == 1 and not dedicated else 0
	return {"id": id, "name": player_name, "team": team, "champion": champion_id, "bot": is_bot, "spells": spells, "look": look, "ready": false,
			"mastery": Profile.level(champion_id) if id == 1 and not dedicated else 0}


func _add_bot(team: int) -> void:
	if not team in [GameConst.TEAM_BLUE, GameConst.TEAM_RED] or team_count(team) >= GameConst.MAX_TEAM_SIZE or players.size() >= GameConst.MAX_PLAYERS:
		return
	var id: int = _next_bot_id
	_next_bot_id -= 1
	var used: Dictionary = {}
	for info: Dictionary in players.values():
		used[info["name"]] = true
	var bot_name: String = "Bot"
	for candidate: String in BOT_NAMES:
		if not used.has("Bot " + candidate):
			bot_name = "Bot " + candidate
			break
	var champion_ids: Array[StringName] = ChampionDB.IDS
	var champion_id: String = String(champion_ids[absi(id) % champion_ids.size()])
	players[id] = _make_player(id, bot_name, team, champion_id, true)


func _find_bot(team: int) -> int:
	for id: int in players:
		if bool(players[id]["bot"]) and int(players[id]["team"]) == team:
			return id
	return 0


func _name_taken(player_name: String, id: int) -> bool:
	for other_id: int in players:
		if other_id != id and String(players[other_id]["name"]).to_lower() == player_name.to_lower():
			return true
	return false


## Everybody sees the own team in blue and the enemies in red during a match. In the lobby the teams keep their names.
func _paint_teams(in_a_match: bool) -> void:
	var swap: bool = in_a_match and Settings.own_team_blue and local_team() == GameConst.TEAM_RED
	if swap != GameConst.swapped:
		GameConst.swapped = swap
		ModelLib.repaint_teams()


func _change_scene(path: String) -> void:
	if path != GAME_SCENE:
		_paint_teams(false)
	if get_tree().current_scene and get_tree().current_scene.scene_file_path == path and path != LOBBY_SCENE:
		return
	get_tree().call_deferred("change_scene_to_file", path)


# --- Command line options (testing & tooling) --------------------------------------------------------------------

func _parse_launch_options() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--"):
			continue
		var pair: PackedStringArray = arg.substr(2).split("=", true, 1)
		launch_options[pair[0]] = pair[1] if pair.size() > 1 else "true"
	if launch_options.has("timescale"):
		Engine.time_scale = clampf(float(launch_options["timescale"]), 0.1, 20.0)
	if launch_options.has("quit-after"):
		_quit_after = float(launch_options["quit-after"])
	if launch_options.has("screenshot-dir"):
		_screenshot_dir = String(launch_options["screenshot-dir"])
		for t: String in String(launch_options.get("shots", "5")).split(","):
			_screenshot_times.append(float(t))
	if launch_options.has("ui-audit"):
		var audit_script: GDScript = load("res://tests/UiLayoutAudit.gd") as GDScript
		if audit_script:
			var auditor: Node = audit_script.new()
			auditor.name = "UiLayoutAudit"
			add_child.call_deferred(auditor)
	if launch_options.has("visual-shots"):
		var shots_script: GDScript = load("res://tests/VisualShots.gd") as GDScript
		if shots_script:
			var shooter: Node = shots_script.new()
			shooter.name = "VisualShots"
			add_child.call_deferred(shooter)
	if launch_options.has("bot-match"):
		var match_script: GDScript = load("res://tests/BotMatch.gd") as GDScript
		if match_script:
			var referee: Node = match_script.new()
			referee.name = "BotMatch"
			add_child.call_deferred(referee)
	if launch_options.has("pair-probe"):
		var probe_script: GDScript = load("res://tests/PairProbe.gd") as GDScript
		if probe_script:
			var probe: Node = probe_script.new()
			probe.name = "PairProbe"
			add_child.call_deferred(probe)
	if launch_options.has("server-probe"):
		add_child.call_deferred((load("res://tests/ServerProbe.gd") as GDScript).new())
	if launch_options.has("twin-probe"):
		add_child.call_deferred((load("res://tests/TwinProbe.gd") as GDScript).new())
	if launch_options.has("mirror-probe"):
		add_child.call_deferred((load("res://tests/MirrorProbe.gd") as GDScript).new())
	if launch_options.has("line-probe"):
		add_child.call_deferred((load("res://tests/LineProbe.gd") as GDScript).new())
	if launch_options.has("guest-probe"):
		add_child.call_deferred((load("res://tests/GuestProbe.gd") as GDScript).new())
	if launch_options.has("voice-probe"):
		add_child.call_deferred((load("res://tests/VoiceProbe.gd") as GDScript).new())
	if launch_options.has("monkey"):
		add_child.call_deferred((load("res://tests/MonkeyProbe.gd") as GDScript).new())
	if launch_options.has("return-probe"):
		add_child.call_deferred((load("res://tests/ReturnProbe.gd") as GDScript).new())
	if launch_options.has("autotest"):
		var script: GDScript = load("res://tests/%s.gd" % ("PerkTest" if launch_options.has("perk-test") else "AutoTest")) as GDScript
		if script:
			var agent: Node = script.new()
			agent.name = "AutoTest"
			add_child.call_deferred(agent)


func _process_dev_options() -> void:
	if _quit_after > 0.0 and _run_time >= _quit_after:
		_quit_after = -1.0
		get_tree().quit()
	if not _screenshot_times.is_empty() and _run_time >= _screenshot_times[0]:
		var t: float = _screenshot_times.pop_front()
		var image: Image = get_viewport().get_texture().get_image()
		if image:
			DirAccess.make_dir_recursive_absolute(_screenshot_dir)
			var scene_name: String = get_tree().current_scene.name if get_tree().current_scene else "none"
			image.save_png("%s/shot_%05.1f_%s.png" % [_screenshot_dir, t, scene_name])
