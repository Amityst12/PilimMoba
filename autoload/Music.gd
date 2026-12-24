extends Node
## Background music. This node looks at what is going on and plays the piece that belongs to it, so nobody has to start or
## stop music by hand. The battle has three layers that run in step: war drums join when an enemy hero is near and the choir
## when a base is about to fall. All pieces come from tools/gen_music.py.

const DIR: String = "res://assets/audio/music/"
const LAYERS: Array[String] = ["battle_calm", "battle_fight", "battle_peril"]
const FIGHT_RANGE: float = 15.0
const MUFFLED_HZ: float = 650.0

var playing: String = ""
var silent: bool = false  # While somebody records a voice.
var heat: Array[float] = [1.0, 0.0, 0.0]  # How present each layer of the battle is.

var _enabled: bool = true
var _bus: int = -1
var _muffler := AudioEffectLowPassFilter.new()
var _player: AudioStreamPlayer
var _battle: AudioStreamSynchronized
var _wanted_heat: Array[float] = [1.0, 0.0, 0.0]
var _look_left: float = 0.0
var _muffled: float = 0.0
var _duck_left: float = 0.0
var _duck: float = 0.0
var _open: float = 1.0


func _ready() -> void:
	_enabled = DisplayServer.get_name() != "headless"
	set_process(_enabled)
	if not _enabled:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var limiter := AudioEffectHardLimiter.new()  # Music, voices and a big fight together never crackle.
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limiter)
	AudioServer.add_bus()
	_bus = AudioServer.bus_count - 1
	AudioServer.set_bus_name(_bus, "Music")
	AudioServer.set_bus_send(_bus, "Master")
	AudioServer.add_bus_effect(_bus, _muffler)
	AudioServer.set_bus_effect_enabled(_bus, 0, false)


## Steps back for a moment, so a voice or a fanfare is heard.
func duck(seconds: float) -> void:
	_duck_left = maxf(_duck_left, seconds)


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.01)  # Music does not care about slow motion.
	var piece: String = _piece_for_now()
	if piece != playing:
		_change_to(piece)
	var game := Game.current
	_look_left -= delta
	if game and _look_left <= 0.0:
		_look_left = 0.2
		_wanted_heat = [1.0, _fight(game), _peril(game)]
	if _battle and playing == "battle":
		for i: int in range(1, LAYERS.size()):
			heat[i] = move_toward(heat[i], _wanted_heat[i], delta / (1.1 if _wanted_heat[i] > heat[i] else 5.0))
			_battle.set_sync_stream_volume(i, linear_to_db(maxf(heat[i], 0.0001)))
	var hero: Champion = game.local_champion if game else null
	var down: bool = hero != null and hero.dead and game.is_playing()
	_muffled = move_toward(_muffled, 1.0 if down else 0.0, delta / 0.6)
	AudioServer.set_bus_effect_enabled(_bus, 0, _muffled > 0.01)
	_muffler.cutoff_hz = exp(lerpf(log(18000.0), log(MUFFLED_HZ), _muffled))
	_duck_left -= delta
	_duck = move_toward(_duck, 1.0 if _duck_left > 0.0 else 0.0, delta / (0.12 if _duck_left > 0.0 else 0.9))
	_open = move_toward(_open, 0.0 if silent else 1.0, delta / 0.25)
	AudioServer.set_bus_volume_db(_bus, linear_to_db(maxf(Settings.music_volume * _open, 0.0001)) - 8.0 * _duck)


func _piece_for_now() -> String:
	var game := Game.current
	if LoadingScreen.current != null:
		return ""
	if game == null:
		return "menu"
	match game.phase:
		Game.Phase.PLAYING:
			return "battle"
		Game.Phase.ENDED:
			return "victory" if game.winner_team == game.local_team() else "defeat"
	return ""


func _change_to(piece: String) -> void:
	playing = piece
	if _player:
		var leaving := _player
		var out := create_tween().set_ignore_time_scale()
		out.tween_property(leaving, "volume_linear", 0.0, 0.35 if piece in ["victory", "defeat"] else 1.4)
		out.tween_callback(leaving.queue_free)
		_player = null
	if piece.is_empty():
		return
	_player = AudioStreamPlayer.new()
	_player.bus = "Music"
	_player.stream = _battle_stream() if piece == "battle" else _load(piece, piece == "menu")
	add_child(_player)
	_player.play()
	_player.volume_linear = 1.6  # Victory and defeat have the stage to themselves.
	if piece in ["menu", "battle"]:
		_player.volume_linear = 0.0
		create_tween().set_ignore_time_scale().tween_property(_player, "volume_linear", 1.0, 1.6)


func _battle_stream() -> AudioStreamSynchronized:
	heat = [1.0, 0.0, 0.0]
	if _battle == null:
		_battle = AudioStreamSynchronized.new()
		_battle.stream_count = LAYERS.size()
		for i: int in range(LAYERS.size()):
			_battle.set_sync_stream(i, _load(LAYERS[i], true))
	for i: int in range(LAYERS.size()):
		_battle.set_sync_stream_volume(i, 0.0 if i == 0 else -80.0)
	return _battle


func _load(piece: String, loop: bool) -> AudioStream:
	var stream := load(DIR + piece + ".ogg") as AudioStreamOggVorbis
	if stream:
		stream.loop = loop
	return stream


## 1 with an enemy hero around, a little for minions, 0 alone.
func _fight(game: Game) -> float:
	var hero: Champion = game.local_champion
	if hero == null or hero.dead:
		return 0.0
	for other: Champion in game.champions:
		if other.team != hero.team and not other.dead and hero.planar_distance_to_point(other.global_position) < FIGHT_RANGE:
			return 1.0
	for minion: Minion in game.minions:
		if is_instance_valid(minion) and minion.team != hero.team and not minion.dead and hero.planar_distance_to_point(minion.global_position) < 9.0:
			return 0.45
	return 0.0


func _peril(game: Game) -> float:
	for structure: Entity in game.structures:
		if structure is Nexus and not structure.dead and structure.health > 0.0 and structure.health < structure.max_health * 0.97:
			return 1.0
	return 0.0
