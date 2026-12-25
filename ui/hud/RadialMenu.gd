class_name RadialMenu
extends Control
## Two wheels around the mouse. Hold G to signal something special to the team, hold T to show a sticker.
## A short press does the usual thing: an alert at the mouse, or a dance.

const HOLD: float = 0.18
const INNER: float = 48.0
const OUTER: float = 142.0
const PINGS: Array[int] = [GameConst.PingType.DANGER, GameConst.PingType.ALL_IN, GameConst.PingType.ON_MY_WAY,
		GameConst.PingType.ASSIST, GameConst.PingType.WAIT, GameConst.PingType.DEFEND]

var _game: Game
var _controller: PlayerController
var _wheel: StringName = &""  ## Whose key is held: "ping" or "taunt".
var _shown: StringName = &""  ## What is drawn, also while it fades out.
var _held: float = 0.0
var _open: float = 0.0
var _wide: bool = false
var _center := Vector2.ZERO
var _spot := Vector3.ZERO
var _pick: int = -1
var _grow: Array[float] = []


func setup(game: Game, controller: PlayerController) -> void:
	_game = game
	_controller = controller
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func is_open() -> bool:
	return _wide


func _unhandled_input(event: InputEvent) -> void:
	if _controller == null or _game.local_champion == null or not _game.is_playing():
		return
	for wheel: StringName in [&"ping", &"taunt"]:
		if event.is_action_pressed(wheel) and _wheel == &"" and not _controller.is_input_blocked():
			_wheel = wheel
			_held = 0.0
			_pick = -1
			_center = get_global_mouse_position()
			_spot = _game.camera_rig.mouse_ground_position()
			get_viewport().set_input_as_handled()
			return
		if event.is_action_released(wheel) and _wheel == wheel:
			_finish()
			get_viewport().set_input_as_handled()
			return


## An open wheel takes the clicks before the game does.
func _input(event: InputEvent) -> void:
	if not _wide:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_finish()
		else:
			_close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.01)
	_open = move_toward(_open, 1.0 if _wide else 0.0, delta * 8.0)
	visible = _open > 0.0
	if visible:
		queue_redraw()
	if _wheel == &"":
		return
	if _game == null or not _game.is_playing():
		_close()
		return
	_held += delta
	var way: Vector2 = get_global_mouse_position() - _center
	if not _wide:
		if _held < HOLD and way.length() < 26.0:
			return
		_spread()
		way = Vector2.ZERO
	var count: int = _grow.size()
	var now: int = -1 if way.length() < INNER * 0.55 else posmod(roundi((way.angle() + PI * 0.5) / TAU * float(count)), count)
	if now != _pick:
		_pick = now
		if now >= 0:
			Sfx.play("hover", -8.0)
	for i: int in range(count):
		_grow[i] = move_toward(_grow[i], 1.0 if i == _pick else 0.0, delta * 9.0)


func _spread() -> void:
	_wide = true
	_shown = _wheel
	_grow.clear()
	_grow.resize(PINGS.size() if _shown == &"ping" else StickerDB.IDS.size())
	_grow.fill(0.0)
	# At the edge of the screen the wheel moves inside, and takes the mouse along.
	var room := Vector2.ONE * (OUTER + 40.0)
	var inside: Vector2 = _center.clamp(room, size - room)
	if inside.distance_to(_center) > 1.0:
		_center = inside
		get_viewport().warp_mouse(inside)


func _close() -> void:
	_wheel = &""
	_wide = false


func _finish() -> void:
	var wheel: StringName = _wheel
	var pick: int = _pick
	var was_wide: bool = _wide
	_close()
	if wheel == &"ping":
		if not was_wide:
			_game.cmd_ping.rpc_id(1, GameConst.PingType.ALERT, _spot)
		elif pick >= 0:
			_game.cmd_ping.rpc_id(1, PINGS[pick], _spot)
	elif not was_wide:
		if not _game.local_champion.dead:
			_controller.cancel_aim()
			_game.cmd_taunt.rpc_id(1)
	elif pick >= 0:
		_game.cmd_sticker.rpc_id(1, pick)


func _draw() -> void:
	var count: int = _grow.size()
	if count == 0:
		return
	var t: float = 1.0 - pow(1.0 - _open, 3.0)
	draw_set_transform(_center, 0.0, Vector2.ONE * (0.80 + 0.20 * t))
	draw_circle(Vector2.ZERO, OUTER + 14.0, Color(0.0, 0.0, 0.0, 0.26 * t), true, -1.0, true)
	var half: float = PI / float(count) - 0.018
	for i: int in range(count):
		var grown: float = _grow[i]
		var middle: float = TAU * float(i) / float(count) - PI * 0.5
		var tint: Color = GameConst.ping_color(PINGS[i]) if _shown == &"ping" else UITheme.ACCENT
		var part := PackedVector2Array()
		for step: int in range(13):
			part.append(Vector2.from_angle(middle - half + 2.0 * half * float(step) / 12.0) * (OUTER + 9.0 * grown))
		for step: int in range(13):
			part.append(Vector2.from_angle(middle + half - 2.0 * half * float(step) / 12.0) * INNER)
		draw_colored_polygon(part, Color(Color(0.030, 0.045, 0.085).lerp(tint, 0.34 * grown), (0.88 + 0.08 * grown) * t))
		part.append(part[0])
		draw_polyline(part, Color(UITheme.GOLD.lerp(tint, grown), (0.50 + 0.50 * grown) * t), 1.4 + 1.2 * grown, true)
		var side: float = (42.0 if _shown == &"ping" else 74.0) * (1.0 + 0.22 * grown)
		var at: Vector2 = Vector2.from_angle(middle) * ((INNER + OUTER) * 0.5 + 4.0 * grown)
		var picture: Texture2D = GameConst.ping_sign(PINGS[i]) if _shown == &"ping" else StickerDB.picture(i)
		draw_texture_rect(picture, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false, Color(tint.lightened(0.2) if _shown == &"ping" else Color.WHITE, t))
	if _pick >= 0:
		var text: String = GameConst.ping_label(PINGS[_pick]) if _shown == &"ping" else String(StickerDB.NAMES[StickerDB.IDS[_pick]])
		var font: Font = UITheme.font(true)
		var from := Vector2(-font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x * 0.5, OUTER + 34.0)
		draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 7, Color(0.0, 0.0, 0.02, 0.9 * t))
		draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1.0, 0.95, 0.82, t))
	draw_set_transform(Vector2.ZERO)
