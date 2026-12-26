extends Node
## Sound effects from res://assets/audio. `<name>.wav` is one sound; `<name>_1.wav`, `<name>_2.wav`, ... are takes of the same
## sound, and another take is heard every time. World sounds get quieter with distance and come from their side of the screen.
## Made by tools/gen_sfx.py, tools/mix_sfx.py and tools/pack_sfx.py (recordings: assets/audio/CREDITS.md).

signal played(sound: String)

const AUDIO_DIR: String = "res://assets/audio/"
const POOL_SIZE: int = 28
const HEARING_RANGE: float = 38.0
const MAX_TAKES: int = 8
const SIDES: Array[float] = [-0.55, -0.28, 0.0, 0.28, 0.55]  ## From the left edge of the screen to the right one.
const CENTER: int = 2
const CRY: int = 5              ## The bus of battle cries, which stays loud while the others step back.
const CRY_RANGE: float = 110.0  ## A battle cry carries down the whole lane.
const HUSH_DB: float = 11.0

var _takes: Dictionary = {}
var _last_take: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _enabled: bool = true
var _last_played: Dictionary = {}
var _hush: float = 0.0
var _hush_depth: float = 0.0
var _hush_left: float = 0.0


func _ready() -> void:
	_enabled = false
	set_process(false)
	if DisplayServer.get_name() != "headless":
		listen()


## Opens the ears. Without a window nobody listens, except a test that counts the sounds.
func listen() -> void:
	if _enabled:
		return
	_enabled = true
	set_process(true)
	for i: int in range(SIDES.size() + 1):
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, "Sfx%d" % i)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
		if i < SIDES.size():
			var panner := AudioEffectPanner.new()
			panner.pan = SIDES[i]
			AudioServer.add_bus_effect(AudioServer.bus_count - 1, panner)
	for i: int in range(POOL_SIZE):
		var player := AudioStreamPlayer.new()
		add_child(player)
		_pool.append(player)


func _process(delta: float) -> void:
	if _hush_left <= 0.0 and _hush <= 0.0:
		return
	delta /= maxf(Engine.time_scale, 0.01)  # Sounds do not care about slow motion.
	_hush_left -= delta
	_hush = move_toward(_hush, _hush_depth if _hush_left > 0.0 else 0.0, delta * (8.0 if _hush_left > 0.0 else 2.5))
	for i: int in range(SIDES.size()):
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Sfx%d" % i), -HUSH_DB * _hush)


func _get_takes(sound: String) -> Array:
	if _takes.has(sound):
		return _takes[sound]
	var found: Array[AudioStream] = []
	for i: int in range(1, MAX_TAKES + 1):
		var path: String = "%s%s_%d.wav" % [AUDIO_DIR, sound, i]
		if not ResourceLoader.exists(path):
			break
		found.append(load(path) as AudioStream)
	for ending: String in [".wav", ".ogg"]:
		if found.is_empty() and ResourceLoader.exists(AUDIO_DIR + sound + ending):
			found.append(load(AUDIO_DIR + sound + ending) as AudioStream)
	_takes[sound] = found
	return found


func has(sound: String) -> bool:
	return _enabled and not _get_takes(sound).is_empty()


func play(sound: String, volume_db: float = 0.0, pitch_variation: float = 0.05, side: int = CENTER) -> void:
	if not _enabled or sound.is_empty():
		return
	var takes: Array = _get_takes(sound)
	if takes.is_empty():
		return
	# Avoid stacking the exact same sound many times in one frame (e.g. volley hits).
	var now: int = Time.get_ticks_msec()
	if now - int(_last_played.get(sound, -1000)) < 35:
		return
	_last_played[sound] = now
	var take: int = 0
	if takes.size() > 1:  # Any take but the last one.
		take = (int(_last_take.get(sound, 0)) + randi_range(1, takes.size() - 1)) % takes.size()
		_last_take[sound] = take
	var player: AudioStreamPlayer = _pick_player()
	player.stream = takes[take]
	player.bus = "Sfx%d" % side
	player.volume_db = volume_db + linear_to_db(maxf(Settings.sfx_volume, 0.0001))
	player.pitch_scale = 1.0 + randf_range(-pitch_variation, pitch_variation)
	player.play()
	played.emit(sound)


## A free player, or the one whose sound is nearly over: a long ultimate is never cut off by footsteps.
func _pick_player() -> AudioStreamPlayer:
	var best: AudioStreamPlayer = null
	var least: float = INF
	for player: AudioStreamPlayer in _pool:
		if not player.playing:
			return player
		var left: float = player.stream.get_length() - player.get_playback_position()
		if left < least:
			least = left
			best = player
	return best


## Plays a world sound, quieter the further it is from the camera.
func play_at(sound: String, world_position: Vector3, volume_db: float = 0.0) -> void:
	if not _enabled or (Game.current != null and Game.current.sight.hides(world_position)):
		return  # What happens in the dark is not heard either.
	var near: float = _nearness(world_position, HEARING_RANGE)
	if near > 0.0:
		play(sound, volume_db + linear_to_db(near), 0.05, _side_of(world_position))


## Plays a battle cry. Everything else holds its breath until the words are out.
func cry(sound: String, world_position: Vector3, seconds: float, volume_db: float = 0.0) -> void:
	var near: float = _nearness(world_position, CRY_RANGE) if has(sound) else 0.0
	if near <= 0.0:
		return
	play(sound, volume_db + linear_to_db(near), 0.0, CRY)
	_hush_depth = near
	_hush_left = seconds
	Music.duck(seconds)


## 1 where the camera looks, 0 out of earshot.
func _nearness(world_position: Vector3, reach: float) -> float:
	var game := Game.current
	if game == null or game.camera_rig == null:
		return 1.0
	var focus: Vector3 = game.camera_rig.focus
	var distance: float = Vector2(focus.x - world_position.x, focus.z - world_position.z).length()
	return clampf(1.0 - distance / reach, 0.05, 1.0) if distance <= reach else 0.0


## The sound of one hero or minion, e.g. "rogo_hit"; the common sound if it has none of its own.
func play_own(who: String, what: String, common: String, world_position: Vector3, volume_db: float = 0.0) -> void:
	var own: String = who + "_" + what
	play_at(own if not who.is_empty() and has(own) else common, world_position, volume_db)


func _side_of(world_position: Vector3) -> int:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null or camera.is_position_behind(world_position):
		return CENTER
	var x: float = camera.unproject_position(world_position).x / maxf(get_viewport().get_visible_rect().size.x, 1.0) * 2.0 - 1.0
	return clampi(CENTER + roundi(x * 1.6), 0, SIDES.size() - 1)
