extends Node
## Persistent user preferences (stored in user://settings.cfg) and global UI theme setup.

signal quality_changed
signal keys_changed
signal hotbar_changed

## Graphics presets. AUTO picks HIGH on a dedicated graphics card and LOW on an integrated one.
enum Quality { AUTO, LOW, MEDIUM, HIGH }
const QUALITY_LABELS: Array[String] = ["Auto", "Low (integrated graphics)", "Medium", "High"]

const SETTINGS_PATH: String = "user://settings.cfg"

const RESOLUTIONS_16_9: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const RESOLUTION_LABELS_16_9: Array[String] = [
	"1280 x 720 (720p HD - 16:9)",
	"1366 x 768 (Laptop - 16:9)",
	"1600 x 900 (900p HD+ - 16:9)",
	"1920 x 1080 (1080p FHD - 16:9)",
	"2560 x 1440 (2K QHD - 16:9)",
]

const WINDOW_MODES: Array[String] = [
	"Windowed (16:9)",
	"Fullscreen (מסך מלא)",
	"Borderless (חלון מלא ללא מסגרת)",
]

const HOTBAR_SIZES: Array[float] = [1.0, 0.9, 0.8, 0.7]
const HOTBAR_LABELS: Array[String] = ["Usual size", "90 %", "80 %", "70 %"]

var player_name: String = ""
## A secret number of this copy of the game. The host remembers it, so a player whose connection broke gets the same hero back.
var player_key: String = ""
var last_address: String = "127.0.0.1"
var port: int = GameConst.DEFAULT_PORT
var last_champion: String = "erez"
var last_spells: PackedStringArray = SpellDB.DEFAULT
var last_mode: String = "mayhem"
var looks: Dictionary = {}  ## hero -> the look the player likes on it (SkinDB)
var master_volume: float = 0.8
var sfx_volume: float = 0.9
var music_volume: float = 0.6
var voice_volume: float = 0.9
var announcer_volume: float = 0.85
var resolution_idx: int = 0
var window_mode_idx: int = 0
var fullscreen: bool:
	get: return window_mode_idx == 1
	set(v): window_mode_idx = 1 if v else 0
var vsync: bool = true
var graphics_quality: int = Quality.AUTO
var show_fps: bool = false
var camera_locked: bool = true
var camera_speed: float = 0.5  ## Of the free camera, 0 = slow, 1 = fast.
var screen_shake: bool = true
## The hints of the first match. They go away for good when they are through or closed.
var first_steps: bool = true
var quick_cast: bool = false  ## Abilities go off when the key goes down, without aiming first.
var keep_mouse: bool = true  ## In a match on the full screen the mouse does not wander to a second screen.
var pointer_size: int = 1  ## Mouse pointer: usual, large, huge (UICursor.SIZES).
var hotbar_size: int = 0  ## Skill bar in a match: usual and smaller ones (HOTBAR_SIZES).
var hero_line: int = 1  ## The line around the heroes: none, thin, strong (ModelLib.LINE_WIDTHS).
var own_team_blue: bool = true  ## The own team is blue on this screen, whichever side it plays on.
var look_for_updates: bool = true  ## The main menu asks GitHub which version is the newest.
var keys: Dictionary = {}     ## action -> physical key, only what differs from the usual keys (Keys)
var _quality_override: int = -1


func _ready() -> void:
	TranslationServer.set_locale("en")  # Like all texts here. In a Hebrew Windows "679 / 824" came out as "824 / 679".
	DisplayServer.window_set_title.call_deferred(ProjectSettings.get_setting("application/config/name"))  # Without "(DEBUG)".
	load_settings()
	Keys.apply(keys)
	_apply_launch_overrides()
	if player_name.strip_edges().is_empty():
		var system_name: String = OS.get_environment("USERNAME")
		if system_name.is_empty():
			system_name = OS.get_environment("USER")
		player_name = system_name.substr(0, 16) if not system_name.is_empty() else "Player%d" % (randi() % 900 + 100)
	if player_key.length() < 16:
		player_key = Crypto.new().generate_random_bytes(12).hex_encode()
		save_settings()
	apply()
	get_tree().root.theme = UITheme.shared()
	UICursor.set_attack(false)


func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	player_name = config.get_value("player", "name", player_name)
	player_key = str(config.get_value("player", "key", player_key))
	last_address = config.get_value("network", "address", last_address)
	port = config.get_value("network", "port", port)
	last_champion = config.get_value("player", "champion", last_champion)
	if last_champion != NetworkManager.RANDOM and not ChampionDB.IDS.has(StringName(last_champion)):
		last_champion = String(ChampionDB.default_id())
	last_spells = SpellDB.checked(PackedStringArray(config.get_value("player", "spells", last_spells)))
	last_mode = config.get_value("game", "mode", last_mode)
	looks = config.get_value("player", "looks", looks)
	if not GameConst.MODES.has(last_mode):
		last_mode = "mayhem"
	master_volume = config.get_value("audio", "master", master_volume)
	sfx_volume = config.get_value("audio", "sfx", sfx_volume)
	announcer_volume = config.get_value("audio", "announcer", announcer_volume)
	music_volume = config.get_value("audio", "music", music_volume)
	voice_volume = config.get_value("audio", "voice", voice_volume)
	resolution_idx = config.get_value("video", "resolution_idx", resolution_idx)
	window_mode_idx = config.get_value("video", "window_mode_idx", 1 if config.get_value("video", "fullscreen", false) else 0)
	vsync = config.get_value("video", "vsync", vsync)
	graphics_quality = clampi(int(config.get_value("video", "quality", graphics_quality)), 0, Quality.HIGH)
	show_fps = config.get_value("video", "show_fps", show_fps)
	camera_locked = config.get_value("game", "camera_locked", camera_locked)
	camera_speed = clampf(float(config.get_value("game", "camera_speed", camera_speed)), 0.0, 1.0)
	screen_shake = config.get_value("game", "screen_shake", screen_shake)
	quick_cast = config.get_value("game", "quick_cast", quick_cast)
	pointer_size = config.get_value("game", "pointer_size", pointer_size)
	keep_mouse = config.get_value("game", "keep_mouse", keep_mouse)
	hero_line = config.get_value("video", "hero_line", hero_line)
	hotbar_size = clampi(int(config.get_value("game", "hotbar_size", hotbar_size)), 0, HOTBAR_SIZES.size() - 1)
	own_team_blue = config.get_value("game", "own_team_blue", own_team_blue)
	look_for_updates = config.get_value("game", "look_for_updates", look_for_updates)
	first_steps = config.get_value("game", "first_steps", first_steps)
	keys = config.get_value("game", "keys", keys)


## Asks the command line itself: at the start nobody else knows it yet.
static func _in_a_test() -> bool:
	for argument: String in OS.get_cmdline_user_args():
		if argument == "--dedicated":
			return true  # A server runs beside the game of the player and must not write over what is changed there.
		if argument.trim_prefix("--").get_slice("=", 0) in NetworkManager.TOOLS:
			return true
	return false


func save_settings() -> void:
	if _in_a_test():
		return  # The settings belong to the player.
	var config := ConfigFile.new()
	config.set_value("player", "name", player_name)
	config.set_value("player", "key", player_key)
	config.set_value("player", "champion", last_champion)
	config.set_value("player", "spells", last_spells)
	config.set_value("game", "mode", last_mode)
	config.set_value("player", "looks", looks)
	config.set_value("network", "address", last_address)
	config.set_value("network", "port", port)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.set_value("audio", "announcer", announcer_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "voice", voice_volume)
	config.set_value("video", "resolution_idx", resolution_idx)
	config.set_value("video", "window_mode_idx", window_mode_idx)
	config.set_value("video", "fullscreen", window_mode_idx == 1)
	config.set_value("video", "vsync", vsync)
	config.set_value("video", "show_fps", show_fps)
	if _quality_override < 0:
		config.set_value("video", "quality", graphics_quality)
	config.set_value("game", "camera_locked", camera_locked)
	config.set_value("game", "camera_speed", camera_speed)
	config.set_value("game", "screen_shake", screen_shake)
	config.set_value("game", "quick_cast", quick_cast)
	config.set_value("game", "pointer_size", pointer_size)
	config.set_value("game", "keep_mouse", keep_mouse)
	config.set_value("video", "hero_line", hero_line)
	config.set_value("game", "hotbar_size", hotbar_size)
	config.set_value("game", "own_team_blue", own_team_blue)
	config.set_value("game", "look_for_updates", look_for_updates)
	config.set_value("game", "first_steps", first_steps)
	config.set_value("game", "keys", keys)
	config.save(SETTINGS_PATH)


## Available client area for a window on the current monitor (usable rect minus title bar / borders).
func available_window_area() -> Vector2i:
	if DisplayServer.get_name() == "headless":
		return RESOLUTIONS_16_9[RESOLUTIONS_16_9.size() - 1]
	var screen_id: int = DisplayServer.window_get_current_screen()
	var decorations: Vector2i = (DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()).max(Vector2i(0, 32))
	return DisplayServer.screen_get_usable_rect(screen_id).size - decorations


func resolution_fits(idx: int) -> bool:
	var area: Vector2i = available_window_area()
	var res: Vector2i = RESOLUTIONS_16_9[clampi(idx, 0, RESOLUTIONS_16_9.size() - 1)]
	return res.x <= area.x and res.y <= area.y


## The chosen resolution, or the largest 16:9 size that fits in `area` if the choice is too big.
func effective_windowed_size(area: Vector2i) -> Vector2i:
	var res: Vector2i = RESOLUTIONS_16_9[clampi(resolution_idx, 0, RESOLUTIONS_16_9.size() - 1)]
	if res.x <= area.x and res.y <= area.y:
		return res
	for i: int in range(RESOLUTIONS_16_9.size() - 1, -1, -1):
		var candidate: Vector2i = RESOLUTIONS_16_9[i]
		if candidate.x <= area.x and candidate.y <= area.y:
			return candidate
	var height: int = mini(area.y, area.x * 9 / 16)
	return Vector2i(height * 16 / 9, height)


func effective_quality() -> int:
	if _quality_override >= 0:
		return _quality_override
	if graphics_quality != Quality.AUTO:
		return graphics_quality
	var discrete: bool = RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	return Quality.HIGH if discrete else Quality.LOW


func set_quality(value: int) -> void:
	_quality_override = -1
	graphics_quality = value
	quality_changed.emit()


func set_keys(chosen: Dictionary) -> void:
	keys = chosen
	Keys.apply(keys)
	save_settings()
	keys_changed.emit()


func look_of(hero: StringName) -> int:
	return SkinDB.checked(String(hero), int(looks.get(String(hero), 0)))


func _apply_launch_overrides() -> void:
	# Dev/testing overrides; not written to disk unless the player changes settings.
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--window-mode="):
			window_mode_idx = clampi(arg.get_slice("=", 1).to_int(), 0, WINDOW_MODES.size() - 1)
		elif arg.begins_with("--quality="):
			_quality_override = clampi(arg.get_slice("=", 1).to_int(), Quality.LOW, Quality.HIGH)
		elif arg.begins_with("--resolution="):
			resolution_idx = clampi(arg.get_slice("=", 1).to_int(), 0, RESOLUTIONS_16_9.size() - 1)


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	if DisplayServer.get_name() == "headless":
		return
	# Weak graphics chips switch to the lighter version of a model a little earlier.
	get_tree().root.mesh_lod_threshold = [1.0, 3.5, 2.0, 1.0][effective_quality()]

	var screen_id: int = DisplayServer.window_get_current_screen()
	match window_mode_idx:
		0: # Windowed 16:9 — never larger than the monitor's usable area (taskbar + title bar excluded).
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			var usable: Rect2i = DisplayServer.screen_get_usable_rect(screen_id)
			var decorations: Vector2i = DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()
			decorations = decorations.max(Vector2i(0, 32))
			var size: Vector2i = effective_windowed_size(usable.size - decorations)
			DisplayServer.window_set_size(size)
			# Positions are in virtual-desktop coordinates, so offset by the monitor's origin.
			var pos: Vector2i = usable.position + (usable.size - size - decorations) / 2
			pos += Vector2i(decorations.x / 2, decorations.y - decorations.x / 2)
			DisplayServer.window_set_position(pos)
		1: # Fullscreen
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2: # Borderless Fullscreen (on the monitor the window is currently on)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_size(DisplayServer.screen_get_size(screen_id))
			DisplayServer.window_set_position(DisplayServer.screen_get_position(screen_id))

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
