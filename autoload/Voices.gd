extends Node
## The friends' own voices. Every hero can speak a few lines, recorded in the game (menu > VOICES) or put by hand into the
## folder beside the game, as voices/<hero>/<moment>.wav (.ogg, .mp3). At first only the own game speaks them. SEND asks for
## the approval, and an approved line reaches everybody (see "From one to everybody"). What nobody recorded stays silent.

signal changed
signal speaking(hero: String, moment: String, seconds: float)

## Title and hint in the recording booth, how much the line matters, and how long the hero waits before saying it again.
const MOMENTS: Dictionary = {
	"pick": ["Picked", "You choose this hero in the lobby", 1, 0.0],
	"kill": ["Kill", "You beat an enemy", 3, 8.0],
	"multi": ["Killing spree", "Three, four or five kills in a row", 5, 0.0],
	"ult": ["Ultimate", "You use your R", 4, 15.0],
	"death": ["Death", "You are beaten", 2, 10.0],
	"taunt": ["Taunt", "You press T and dance", 2, 4.0],
	"victory": ["Victory", "You are the best player of the winning team", 6, 0.0],
}
const LONGEST: float = 6.0
const BIGGEST: int = 90000  # Bytes of a compressed clip; six seconds take about 58000.
const MOST_WAITING: int = 150

var _enabled: bool = true
var _player := AudioStreamPlayer.new()
var _own: Dictionary = {}     # "hero/moment" -> [time, file, seal, whether it was deleted]
var _global: Dictionary = {}  # The same for the approved lines.
var _shelf: Dictionary = {}   # What is heard: the newest of both.
var _waiting: Dictionary = {}  # Fingerprint -> {key, time, by, data}: sent, but not decided yet.
var _settled: Dictionary = {}  # Fingerprints of lines that were decided.
var _questions: Dictionary = {}  # Guest -> what he has to seal to be believed that he approves the lines.
var _approvers: Dictionary = {}
var _to_hear: int = 0
var _loaded: Dictionary = {}
var _weight: int = 0
var _quiet_until: Dictionary = {}
var _last_word: Array = []
var _picks: Dictionary = {}
var _offered: bool = false
var _outbox: Array[Array] = []
var _outbox_wait: float = 0.0
var _arrived: int = 0
var _arrived_wait: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_enabled = DisplayServer.get_name() != "headless"
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, "Voice")
	AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	_player.bus = "Voice"
	_player.finished.connect(_on_finished)
	add_child(_player)
	NetworkManager.lobby_changed.connect(_on_lobby_changed)
	multiplayer.connected_to_server.connect(func() -> void: _offered = false)
	multiplayer.peer_disconnected.connect(func(peer: int) -> void:
		_questions.erase(peer)
		_approvers.erase(peer))
	_look_around()


func _process(delta: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voice"), linear_to_db(maxf(Settings.voice_volume, 0.0001)))
	_outbox_wait -= delta
	if _outbox_wait <= 0.0 and not _outbox.is_empty():
		_outbox_wait = 0.08  # Little by little, the lobby has to stay quick.
		var parcel: Array = _outbox.pop_front()
		if int(parcel[0]) in multiplayer.get_peers():
			_post(parcel[0], parcel[1])
	_arrived_wait -= delta
	if _arrived > 0 and _arrived_wait <= 0.0:
		NetworkManager.status_changed.emit("%d new voice lines from your friends." % _arrived, false)
		_arrived = 0
	if _to_hear > 0 and _arrived_wait <= 0.0:
		NetworkManager.status_changed.emit("%d voice lines wait for your approval: menu > VOICES." % _waiting.size(), false)
		_to_hear = 0


# --- Speaking -----------------------------------------------------------------------------------------------------

## One voice at a time: what matters more interrupts, anything else is dropped. `team` picks the hero whose distance counts.
## Returns whether the line is heard.
func say(hero: String, moment: String, team: int = -1) -> bool:
	var key: String = "%s/%s" % [hero, moment]
	var line: AudioStream = clip(key) if _enabled else null
	var now: float = Time.get_ticks_msec() / 1000.0
	if line == null or now < float(_quiet_until.get(key, 0.0)):
		return false
	var weight: int = MOMENTS[moment][2]
	if _player.playing and (weight < _weight or (weight == _weight and moment != "pick")):
		if moment == "death":  # Has the last word, right after the winner.
			_last_word = [hero, moment, team, now + 3.0]
		return false
	var far: float = _distance(hero, team)
	if moment == "ult" and far > 26.0:
		return false
	_quiet_until[key] = now + line.get_length() + float(MOMENTS[moment][3])
	_start(hero, moment, -clampf(far * 0.25 - 3.0, 0.0, 8.0))
	return true


## For the recording booth: always plays, right now.
func rehearse(hero: String, moment: String) -> float:
	var line: AudioStream = clip("%s/%s" % [hero, moment])
	if line == null:
		return 0.0
	_start(hero, moment, 0.0)
	return line.get_length()


func hush() -> void:
	_last_word.clear()
	_player.stop()


## A kill: the winner speaks and the beaten hero answers.
func on_kill(entry: Dictionary) -> void:
	say(String(entry.get("killer_champion", "")), "kill", int(entry.get("killer_team", -1)))
	say(String(entry.get("victim_champion", "")), "death", int(entry.get("victim_team", -1)))


func _start(hero: String, moment: String, volume_db: float) -> void:
	_weight = MOMENTS[moment][2]
	_player.stream = clip("%s/%s" % [hero, moment])
	_player.volume_db = volume_db
	_player.play()
	Music.duck(_player.stream.get_length())
	speaking.emit(hero, moment, _player.stream.get_length())


func _on_finished() -> void:
	if not _last_word.is_empty() and Time.get_ticks_msec() / 1000.0 < float(_last_word[3]):
		var word: Array = _last_word
		_last_word = []
		say(word[0], word[1], word[2])


func _distance(hero: String, team: int) -> float:
	var game := Game.current
	if game == null or game.local_champion == null:
		return 0.0
	var nearest: float = 60.0
	for champion: Champion in game.champions:
		if champion.data and String(champion.data.id) == hero and (team < 0 or champion.team == team):
			nearest = minf(nearest, game.local_champion.planar_distance_to_point(champion.global_position))
	return nearest


# --- The shelf of recordings ------------------------------------------------------------------------------------------

func has(key: String) -> bool:
	return clip(key) != null


func time_of(key: String) -> int:
	return int(_shelf[key][0]) if _shelf.has(key) else 0


func clip(key: String) -> AudioStream:
	if not _loaded.has(key):
		_loaded[key] = _load(String(_shelf[key][1])) if _shelf.has(key) else null
	return _loaded[key]


## "" = nobody recorded it, "own" = only this copy of the game has it, "sent" = it waits for its approval, "no" = it was not approved,
## "all" = everybody has it.
func state_of(key: String) -> String:
	if not has(key):
		return ""
	if _global.has(key) and _global[key][1] == _shelf[key][1]:
		return "all"
	var id: String = VoiceSeal.fingerprint(_packed(key))
	if _global.has(key) and VoiceSeal.fingerprint(FileAccess.get_file_as_bytes(_global[key][1])) == id:
		return "all"
	return "sent" if _waiting.has(id) else "no" if _settled.has(id) else "own"


func record(key: String, sound: AudioStreamWAV) -> bool:
	return _keep_own(key, _squeeze(sound))


## Takes away what only this copy of the game has. A line of everybody can be removed by the one who approves them.
func erase(key: String) -> void:
	if state_of(key) == "all":
		if VoiceSeal.can_seal():
			_make_global(key, PackedByteArray())
		return
	var file: String = String(_shelf[key][1]) if _shelf.has(key) else ""
	if file.get_extension() == "qoa":
		DirAccess.remove_absolute(file)
		_look_around()
	elif not file.is_empty():
		_keep_own(key, PackedByteArray())  # A file that was put there by hand stays, but is not heard any more.


## New lines go to the folder of the user, which outlives an update of the game. The one beside the game comes with it.
func folders() -> PackedStringArray:
	var chosen: String = String(NetworkManager.launch_options.get("voices", ""))
	if not chosen.is_empty():
		return [chosen]
	var beside: String = OS.get_executable_path().get_base_dir()
	if FileAccess.file_exists("res://project.godot"):
		beside = ProjectSettings.globalize_path("res://")
	return [ProjectSettings.globalize_path("user://voices"), beside.path_join("voices")]


func _look_around() -> void:
	_own.clear()
	_global.clear()
	_waiting.clear()
	for root: String in folders():
		for hero: StringName in ChampionDB.IDS:
			_look_into(root, hero, _own, false)
			_look_into(root.path_join("approved"), hero, _global, true)
	for file: String in DirAccess.get_files_at(_waiting_folder()) if DirAccess.dir_exists_absolute(_waiting_folder()) else PackedStringArray():
		var line: Dictionary = _read_line(_waiting_folder().path_join(file))
		if not line.is_empty():
			_waiting[file.get_basename()] = line
	_settled = _read_settled()
	_sort_out()


## "kill.wav" was put there by hand, "kill.1798140659.qoa" was recorded or approved at that time.
func _look_into(root: String, hero: String, shelf: Dictionary, sealed: bool) -> void:
	var place: String = root.path_join(hero)
	if not DirAccess.dir_exists_absolute(place):
		return
	for file: String in DirAccess.get_files_at(place):
		var parts: PackedStringArray = file.to_lower().split(".")
		var key: String = "%s/%s" % [hero, parts[0]]
		if not is_key(key) or not parts[-1] in (["qoa"] if sealed else ["qoa", "wav", "ogg", "mp3"]):
			continue
		var path: String = place.path_join(file)
		var time: int = int(parts[1]) if parts.size() == 3 else int(FileAccess.get_modified_time(path))
		if shelf.has(key) and time <= int(shelf[key][0]):
			continue
		var data: PackedByteArray = FileAccess.get_file_as_bytes(path) if parts[-1] == "qoa" else PackedByteArray()
		if not data.is_empty() and not is_sound(data):
			continue  # Broken: a good one may take its place.
		var seal := PackedByteArray()
		if sealed:
			seal = FileAccess.get_file_as_bytes(path.get_basename() + ".seal")
			if not VoiceSeal.is_line(key, time, data, seal):
				continue
		shelf[key] = [time, path, seal, parts[-1] == "qoa" and data.is_empty()]


## What is heard: the newest of the own line and the one of everybody.
func _sort_out() -> void:
	_shelf.clear()
	_loaded.clear()
	for shelf: Dictionary in [_global, _own]:
		for key: String in shelf:
			if not shelf[key][3] and int(shelf[key][0]) > time_of(key):
				_shelf[key] = shelf[key]
	changed.emit()


static func _now() -> int:
	return int(Time.get_unix_time_from_system())


func _keep_own(key: String, data: PackedByteArray) -> bool:
	var time: int = maxi(_now(), maxi(time_of(key), int(_own[key][0]) if _own.has(key) else 0) + 1)
	return _keep(_own, "", key, time, data, PackedByteArray())


func _keep(shelf: Dictionary, below: String, key: String, time: int, data: PackedByteArray, seal: PackedByteArray) -> bool:
	for root: String in folders():
		var file: String = "%s/%s.%d.qoa" % [root.path_join(below), key, time]
		if not _write(file, data) or (not seal.is_empty() and not _write(file.get_basename() + ".seal", seal)):
			continue
		var old: String = String(shelf[key][1]) if shelf.has(key) else ""
		if old.get_extension() == "qoa" and old != file:  # Files that were put there by hand stay.
			DirAccess.remove_absolute(old)
			if not seal.is_empty():
				DirAccess.remove_absolute(old.get_basename() + ".seal")
		shelf[key] = [time, file, seal, data.is_empty()]
		_sort_out()
		return true
	return false


static func _write(file: String, data: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(file.get_base_dir())
	var out := FileAccess.open(file, FileAccess.WRITE)
	if out == null:
		return false
	out.store_buffer(data)
	out.close()
	return true


func _load(file: String) -> AudioStream:
	match file.get_extension().to_lower():
		"wav":
			return AudioStreamWAV.load_from_file(file)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(file)
		"mp3":
			return AudioStreamMP3.load_from_file(file)
	return _stream(FileAccess.get_file_as_bytes(file))


static func _stream(data: PackedByteArray) -> AudioStreamWAV:
	if not is_sound(data):
		return null
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_QOA
	stream.mix_rate = _number(data, 9, 3)
	stream.data = data
	return stream


## The bytes of a clip for the others. Files of other kinds are cleaned up like a recording first.
func _packed(key: String) -> PackedByteArray:
	var file: String = _shelf[key][1]
	if file.get_extension() == "qoa":
		return FileAccess.get_file_as_bytes(file)
	var stream: AudioStream = clip(key)
	if stream == null:
		return PackedByteArray()
	var playback: AudioStreamPlayback = stream.instantiate_playback()
	playback.start()
	var raw := PackedFloat32Array()
	for frame: Vector2 in playback.mix_audio(1.0, int(minf(stream.get_length(), LONGEST) * AudioServer.get_mix_rate())):
		raw.append((frame.x + frame.y) * 0.5)
	var sound: AudioStreamWAV = Microphone.polish(raw, AudioServer.get_mix_rate())
	return _squeeze(sound) if sound else PackedByteArray()


static func _squeeze(sound: AudioStreamWAV) -> PackedByteArray:
	var file := StreamPeerBuffer.new()
	file.put_data("RIFF".to_ascii_buffer())
	file.put_u32(36 + sound.data.size())
	file.put_data("WAVEfmt ".to_ascii_buffer())
	for number: Array in [[16, 4], [1, 2], [1, 2], [sound.mix_rate, 4], [sound.mix_rate * 2, 4], [2, 2], [16, 2]]:
		if number[1] == 4:
			file.put_u32(number[0])
		else:
			file.put_u16(number[0])
	file.put_data("data".to_ascii_buffer())
	file.put_u32(sound.data.size())
	file.put_data(sound.data)
	return AudioStreamWAV.load_from_buffer(file.data_array, {"compress/mode": 2}).data


static func is_key(key: String) -> bool:
	return MOMENTS.has(key.get_slice("/", 1)) and StringName(key.get_slice("/", 0)) in ChampionDB.IDS and key.get_slice_count("/") == 2


## Recordings arrive from other computers, so only a whole, short QOA file with one channel is let in.
static func is_sound(data: PackedByteArray) -> bool:
	if data.size() < 40 or data.size() > BIGGEST or data.slice(0, 4) != "qoaf".to_ascii_buffer():
		return false
	var total: int = _number(data, 4, 4)
	var rate: int = _number(data, 9, 3)
	if rate < 8000 or rate > 48000 or total < 1 or total > int(rate * (LONGEST + 2.0)):
		return false
	var at: int = 8
	var heard: int = 0
	while heard < total:
		var samples: int = mini(5120, total - heard)
		var bytes: int = 24 + 8 * ceili(samples / 20.0)
		if at + bytes > data.size() or data[at] != 1 or _number(data, at + 1, 3) != rate or _number(data, at + 4, 2) != samples or _number(data, at + 6, 2) != bytes:
			return false
		heard += samples
		at += bytes
	return at == data.size()


static func _number(data: PackedByteArray, at: int, bytes: int) -> int:
	var number: int = 0
	for i: int in range(bytes):
		number = number << 8 | data[at + i]
	return number


# --- From one to everybody --------------------------------------------------------------------------------------------
# SEND puts a line among those that wait. They travel with the lobbies until they meet the one who approves them. An approved
# line carries a seal, and with it goes from game to game. Nothing without a seal is ever taken over from somebody else.

func _waiting_folder() -> String:
	return folders()[0].path_join("waiting")


func send(key: String) -> bool:
	var data: PackedByteArray = _packed(key) if has(key) else PackedByteArray()
	if not is_sound(data):
		return false
	if VoiceSeal.can_seal():
		return _make_global(key, data)
	if _settled.has(VoiceSeal.fingerprint(data)):
		return false
	var who: String = Settings.player_name.strip_edges().left(16)
	if not _put_waiting({"key": key, "time": _now(), "by": who if not who.is_empty() else "?", "data": data}):
		return false
	_share()
	return true


## For the one who approves: the lines that wait, the oldest first. [{id, key, time, by, data}]
func waiting_lines() -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	for id: String in _waiting:
		var line: Dictionary = _waiting[id].duplicate()
		line["id"] = id
		lines.append(line)
	lines.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])
	return lines


func decide(id: String, yes: bool) -> bool:
	if not VoiceSeal.can_seal() or not _waiting.has(id):
		return false
	var line: Dictionary = _waiting[id]
	if yes and not _make_global(line["key"], line["data"]):
		return false
	_settle([id])
	for peer: int in multiplayer.get_peers() if multiplayer.has_multiplayer_peer() else PackedInt32Array():
		if _is_trusted(peer):
			_rpc_settled.rpc_id(peer, PackedStringArray([id]))
	return true


## Plays a line that is not on the shelf.
func listen(data: PackedByteArray) -> float:
	var stream: AudioStream = _stream(data)
	if stream == null:
		return 0.0
	_weight = 9
	_player.stream = stream
	_player.volume_db = 0.0
	_player.play()
	Music.duck(stream.get_length())
	return stream.get_length()


func _make_global(key: String, data: PackedByteArray) -> bool:
	var time: int = maxi(_now(), maxi(time_of(key), int(_global[key][0]) if _global.has(key) else 0) + 1)
	if not _keep(_global, "approved", key, time, data, VoiceSeal.seal_line(key, time, data)):
		return false
	_share()
	return true


func _put_waiting(line: Dictionary) -> bool:
	var id: String = VoiceSeal.fingerprint(line["data"])
	if _waiting.has(id):
		return true
	if _waiting.size() >= MOST_WAITING or not _write(_waiting_folder().path_join(id + ".line"), var_to_bytes(line)):
		return false
	_waiting[id] = line
	changed.emit()
	return true


func _read_line(file: String) -> Dictionary:
	var data: PackedByteArray = FileAccess.get_file_as_bytes(file)
	var line: Variant = bytes_to_var(data) if file.get_extension() == "line" and data.size() > 8 and data.size() < BIGGEST + 1000 else null
	return line if line is Dictionary and _is_waiting_line(line.get("key"), line.get("time"), line.get("by"), line.get("data")) \
			and VoiceSeal.fingerprint(line["data"]) == file.get_file().get_basename() else {}


static func _is_waiting_line(key: Variant, time: Variant, by: Variant, data: Variant) -> bool:
	return key is String and is_key(key) and time is int and by is String and by.length() <= 16 and data is PackedByteArray and is_sound(data)


## These were decided: they need not be carried around any more.
func _settle(ids: Array) -> void:
	var fresh: bool = false
	_settled.merge(_read_settled())  # A server on the same computer may have added some.
	for id: Variant in ids:
		if not id is String or id.length() != 64 or not id.is_valid_hex_number():
			continue
		if not _settled.has(id):
			_settled[id] = true
			fresh = true
		if _waiting.erase(id):
			DirAccess.remove_absolute(_waiting_folder().path_join(id + ".line"))
	if fresh:
		while _settled.size() > 2000:
			_settled.erase(_settled.keys()[0])
		_write(_waiting_folder().path_join("settled.txt"), "\n".join(PackedStringArray(_settled.keys())).to_utf8_buffer())
		changed.emit()


func _read_settled() -> Dictionary:
	var known: Dictionary = {}
	for id: String in FileAccess.get_file_as_string(_waiting_folder().path_join("settled.txt")).split("\n", false) if FileAccess.file_exists(_waiting_folder().path_join("settled.txt")) else PackedStringArray():
		known[id] = true
	return known


# --- Lobby: who was picked, and passing the lines on --------------------------------------------------------------------

func _on_lobby_changed() -> void:
	var picks: Dictionary = {}
	for id: int in NetworkManager.players:
		if not bool(NetworkManager.players[id].get("bot", false)):
			picks[id] = String(NetworkManager.players[id].get("champion", ""))
			# Only whoever takes a hero hears him.
			if id == NetworkManager.local_id() and _picks.has(id) and _picks[id] != picks[id] and not NetworkManager.in_match \
					and picks[id] != NetworkManager.RANDOM:
				say(picks[id], "pick")
	_picks = picks
	if NetworkManager.mode == NetworkManager.Mode.CLIENT and not _offered and picks.has(NetworkManager.local_id()):
		_offered = true
		_share()


## The game on the same computer writes into the same folder: what was decided there goes to everybody who is here already.
func _catch_up() -> void:
	var before: Array = _waiting.keys()
	_look_around()
	var done := PackedStringArray(before.filter(func(id: String) -> bool: return _settled.has(id)))
	_share()
	for peer: int in multiplayer.get_peers():
		if not done.is_empty() and _is_trusted(peer):
			_rpc_settled.rpc_id(peer, done)


## Tells the others in the lobby what is here: a guest tells the host, the host tells all guests.
func _share() -> void:
	if NetworkManager.mode == NetworkManager.Mode.CLIENT and _offered:
		_rpc_offer.rpc_id(1, _catalogue(), _waiting_ids())
	elif multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		for peer: int in multiplayer.get_peers():
			if _is_trusted(peer):
				_rpc_offer.rpc_id(peer, _catalogue(), _waiting_ids() if _approvers.has(peer) else PackedStringArray())


func _catalogue() -> Dictionary:
	var times: Dictionary = {}
	for key: String in _global:
		times[key] = int(_global[key][0])
	return times


func _waiting_ids() -> PackedStringArray:
	return PackedStringArray(_waiting.keys())


## Guests only deal with the host, and the host only with guests who are in the lobby.
func _is_trusted(peer: int) -> bool:
	return NetworkManager.players.has(peer) if multiplayer.is_server() else peer == 1


@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_offer(theirs: Dictionary, lines: PackedStringArray) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not _is_trusted(peer):
		return
	if multiplayer.is_server() and not _questions.has(peer):
		if NetworkManager.dedicated:
			_catch_up()
		_questions[peer] = Crypto.new().generate_random_bytes(32)
		_rpc_question.rpc_id(peer, _questions[peer])
		_rpc_offer.rpc_id(peer, _catalogue(), PackedStringArray())
	var wanted := PackedStringArray()
	for key: Variant in theirs:
		if key is String and is_key(key) and theirs[key] is int and theirs[key] > (int(_global[key][0]) if _global.has(key) else 0) and theirs[key] < _now() + 86400:
			wanted.append(key)
	if not wanted.is_empty():
		_rpc_ask.rpc_id(peer, wanted)
	if not multiplayer.is_server() and not VoiceSeal.can_seal():
		return  # A guest carries only his own lines.
	var done := PackedStringArray()
	var unknown := PackedStringArray()
	for id: String in lines.slice(0, MOST_WAITING):
		if _settled.has(id):
			done.append(id)
		elif not _waiting.has(id):
			unknown.append(id)
	if not done.is_empty():
		_rpc_settled.rpc_id(peer, done)
	if not unknown.is_empty():
		_rpc_ask.rpc_id(peer, unknown)


@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_ask(names: PackedStringArray) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not _is_trusted(peer) or _outbox.size() > 500:
		return
	for wanted: String in names.slice(0, MOST_WAITING):
		# The lines that wait are nobody's business but the host's, who carries them, and the approver's.
		if _global.has(wanted) or (_waiting.has(wanted) and (not multiplayer.is_server() or _approvers.has(peer))):
			_outbox.append([peer, wanted])


## The next thing somebody asked for.
func _post(peer: int, wanted: String) -> void:
	if _global.has(wanted):
		_rpc_clip.rpc_id(peer, wanted, _global[wanted][0], FileAccess.get_file_as_bytes(_global[wanted][1]), _global[wanted][2])
	elif _waiting.has(wanted):
		var line: Dictionary = _waiting[wanted]
		_rpc_line.rpc_id(peer, line["key"], line["time"], line["by"], line["data"])


@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_clip(key: String, time: int, data: PackedByteArray, seal: PackedByteArray) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not _is_trusted(peer) or not is_key(key) or time <= (int(_global[key][0]) if _global.has(key) else 0) or not (data.is_empty() or is_sound(data)):
		return
	if not VoiceSeal.is_line(key, time, data, seal) or not _keep(_global, "approved", key, time, data, seal):
		return
	_settle([VoiceSeal.fingerprint(data)])
	_arrived += 1
	_arrived_wait = 1.0
	if multiplayer.is_server():
		for other: int in multiplayer.get_peers():
			if other != peer and _is_trusted(other):
				_outbox.append([other, key])


@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_line(key: String, time: int, by: String, data: PackedByteArray) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not _is_trusted(peer) or not (multiplayer.is_server() or VoiceSeal.can_seal()) or not _is_waiting_line(key, time, by, data):
		return
	var id: String = VoiceSeal.fingerprint(data)
	if _settled.has(id) or _waiting.has(id) or not _put_waiting({"key": key, "time": time, "by": by, "data": data}):
		return
	if VoiceSeal.can_seal():
		_to_hear += 1
		_arrived_wait = 1.0
	for approver: int in _approvers:
		_outbox.append([approver, id])


@rpc("authority", "call_remote", "reliable", 5)
func _rpc_question(question: PackedByteArray) -> void:
	if VoiceSeal.can_seal() and question.size() == 32:
		_rpc_answer.rpc_id(1, VoiceSeal.answer(question))


@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_answer(seal: PackedByteArray) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not _is_trusted(peer) or not VoiceSeal.is_answer(_questions.get(peer, PackedByteArray()), seal):
		return
	_approvers[peer] = true
	_rpc_offer.rpc_id(peer, _catalogue(), _waiting_ids())


## The host heard it from the approver, a guest hears it from the host.
@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_settled(ids: PackedStringArray) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not _is_trusted(peer) or (multiplayer.is_server() and not _approvers.has(peer)):
		return
	var mine: Array = Array(ids).filter(func(id: String) -> bool: return _waiting.has(id))
	_settle(mine)
	if multiplayer.is_server() and not mine.is_empty():
		for other: int in multiplayer.get_peers():
			if other != peer and _is_trusted(other):
				_rpc_settled.rpc_id(other, PackedStringArray(mine))
