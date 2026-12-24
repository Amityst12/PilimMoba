extends Node
## The friends' own voices. Every hero can speak a few lines, recorded in the game (menu > VOICES) or put by hand into the
## folder beside the game, as voices/<hero>/<moment>.wav (.ogg, .mp3). People who meet in a lobby swap recordings and the
## newest one wins, so everybody hears everybody. A line that nobody recorded stays silent.

signal changed
signal speaking(hero: String, moment: String, seconds: float)

## Title and hint in the recording booth, how much the line matters, and how long the hero waits before saying it again.
const MOMENTS: Dictionary = {
	"pick": ["Picked", "Somebody chooses you in the lobby", 1, 0.0],
	"kill": ["Kill", "You beat an enemy", 3, 8.0],
	"multi": ["Killing spree", "Three, four or five kills in a row", 5, 0.0],
	"ult": ["Ultimate", "You use your R", 4, 15.0],
	"death": ["Death", "You are beaten", 2, 10.0],
	"taunt": ["Taunt", "You press T and dance", 2, 4.0],
	"victory": ["Victory", "You are the best player of the winning team", 6, 0.0],
}
const LONGEST: float = 6.0
const BIGGEST: int = 90000  # Bytes of a compressed clip; six seconds take about 58000.

var _enabled: bool = true
var _player := AudioStreamPlayer.new()
var _shelf: Dictionary = {}  # "hero/moment" -> [time, file]. An empty file is a line that was deleted.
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
	_look_around()


func _process(delta: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Voice"), linear_to_db(maxf(Settings.voice_volume, 0.0001)))
	_outbox_wait -= delta
	if _outbox_wait <= 0.0 and not _outbox.is_empty():
		_outbox_wait = 0.08  # Little by little, the lobby has to stay quick.
		var parcel: Array = _outbox.pop_front()
		if int(parcel[0]) in multiplayer.get_peers():
			_rpc_clip.rpc_id(parcel[0], parcel[1], time_of(parcel[1]), _packed(parcel[1]))
	_arrived_wait -= delta
	if _arrived > 0 and _arrived_wait <= 0.0:
		NetworkManager.status_changed.emit("%d new voice lines from your friends." % _arrived, false)
		_arrived = 0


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


func record(key: String, sound: AudioStreamWAV) -> bool:
	return _keep(key, maxi(int(Time.get_unix_time_from_system()), time_of(key) + 1), _squeeze(sound))


func erase(key: String) -> void:
	_keep(key, maxi(int(Time.get_unix_time_from_system()), time_of(key) + 1), PackedByteArray())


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
	_shelf.clear()
	_loaded.clear()
	for root: String in folders():
		for hero: StringName in ChampionDB.IDS:
			var place: String = root.path_join(hero)
			if not DirAccess.dir_exists_absolute(place):
				continue
			for file: String in DirAccess.get_files_at(place):
				# "kill.wav" was put there by hand, "kill.1798140659.qoa" was recorded at that time.
				var parts: PackedStringArray = file.to_lower().split(".")
				var key: String = "%s/%s" % [hero, parts[0]]
				if not is_key(key) or not parts[-1] in ["qoa", "wav", "ogg", "mp3"]:
					continue
				var data: PackedByteArray = FileAccess.get_file_as_bytes(place.path_join(file)) if parts[-1] == "qoa" else PackedByteArray()
				if not data.is_empty() and not is_sound(data):
					continue  # Broken: a good one from a friend may take its place.
				var time: int = int(parts[1]) if parts.size() == 3 else int(FileAccess.get_modified_time(place.path_join(file)))
				if time > time_of(key):
					_shelf[key] = [time, place.path_join(file)]
	changed.emit()


func _keep(key: String, time: int, data: PackedByteArray) -> bool:
	for root: String in folders():
		var file: String = "%s/%s.%d.qoa" % [root, key, time]
		DirAccess.make_dir_recursive_absolute(file.get_base_dir())
		var out := FileAccess.open(file, FileAccess.WRITE)
		if out == null:
			continue
		out.store_buffer(data)
		out.close()
		var old: String = String(_shelf[key][1]) if _shelf.has(key) else ""
		if old.get_extension() == "qoa" and old != file:  # Files that were put there by hand stay.
			DirAccess.remove_absolute(old)
		_shelf[key] = [time, file]
		_loaded.erase(key)
		changed.emit()
		return true
	return false


func _load(file: String) -> AudioStream:
	match file.get_extension().to_lower():
		"wav":
			return AudioStreamWAV.load_from_file(file)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(file)
		"mp3":
			return AudioStreamMP3.load_from_file(file)
	var data: PackedByteArray = FileAccess.get_file_as_bytes(file)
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


# --- Lobby: who was picked, and swapping recordings ---------------------------------------------------------------------

func _on_lobby_changed() -> void:
	var picks: Dictionary = {}
	for id: int in NetworkManager.players:
		if not bool(NetworkManager.players[id].get("bot", false)):
			picks[id] = String(NetworkManager.players[id].get("champion", ""))
			if _picks.has(id) and _picks[id] != picks[id] and not NetworkManager.in_match:
				say(picks[id], "pick")
	_picks = picks
	if NetworkManager.mode == NetworkManager.Mode.CLIENT and not _offered and picks.has(NetworkManager.local_id()):
		_offered = true
		_rpc_offer.rpc_id(1, _catalogue())


func _catalogue() -> Dictionary:
	var times: Dictionary = {}
	for key: String in _shelf:
		times[key] = time_of(key)
	return times


## Guests only deal with the host, and the host only with guests who are in the lobby.
func _is_trusted(peer: int) -> bool:
	return NetworkManager.players.has(peer) if multiplayer.is_server() else peer == 1


@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_offer(theirs: Dictionary) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not _is_trusted(peer):
		return
	var wanted := PackedStringArray()
	var tomorrow: int = int(Time.get_unix_time_from_system()) + 86400
	for key: Variant in theirs:
		if key is String and is_key(key) and theirs[key] is int and theirs[key] > time_of(key) and theirs[key] < tomorrow:
			wanted.append(key)
	if not wanted.is_empty():
		_rpc_ask.rpc_id(peer, wanted)
	if multiplayer.is_server():
		_rpc_offer.rpc_id(peer, _catalogue())


@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_ask(keys: PackedStringArray) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not _is_trusted(peer) or _outbox.size() > 500:
		return
	for key: String in keys.slice(0, 100):
		if _shelf.has(key):
			_outbox.append([peer, key])


@rpc("any_peer", "call_remote", "reliable", 5)
func _rpc_clip(key: String, time: int, data: PackedByteArray) -> void:
	var peer: int = multiplayer.get_remote_sender_id()
	if not _is_trusted(peer) or not is_key(key) or time <= time_of(key) or not (data.is_empty() or is_sound(data)):
		return
	if not _keep(key, time, data):
		return
	_arrived += 1
	_arrived_wait = 1.0
	if multiplayer.is_server():
		for other: int in multiplayer.get_peers():
			if other != peer and _is_trusted(other):
				_outbox.append([other, key])
