class_name CameraRig
extends Node3D
## MOBA camera: locked follow (default) or free edge-panning, zoom, and trauma-based shake.
## It looks like the camera of an ARAM bridge: steep, through a long lens, and turned so that the lane crosses the screen
## from the blue corner at the bottom left to the red corner at the top right, with the abyss on both sides.

## The hero stands a little off the middle, so that more of the way towards the enemy is seen. Red walks down the screen,
## where the view is shorter and the hotbar is in the way, so it gets more.
const LEAD_BLUE: float = 1.2
const LEAD_RED: float = 4.0

@export var pitch_degrees: float = 56.0
@export var yaw_degrees: float = 45.0
@export var min_distance: float = 18.0
@export var max_distance: float = 38.0
@export var edge_pan_speed: float = 34.0
## The strip along the edge of the window in which the mouse moves the free camera, as a part of its height.
const EDGE: float = 0.018
const EDGE_START: float = 14.0  ## How fast the camera gets going and comes to rest.

var distance: float = 28.0
var target_distance: float = 28.0
var focus: Vector3 = Vector3.ZERO
var locked: bool = true
var follow_target: Node3D
var edge_pan_enabled: bool = true

var minimap_peeking: bool = false
var minimap_peek_pos: Vector3 = Vector3.ZERO
var _minimap_linger_timer: float = 0.0

var _trauma: float = 0.0
var _punch: float = 0.0  # Share of the distance by which the camera is closer right now.
var _watching: bool = false
var _watch_point: Vector3 = Vector3.ZERO
var _filming: bool = false
var _noise_time: float = 0.0
var _gliding := Vector2.ZERO  # The way the free camera goes right now, in parts of its full speed.
var _dragged_from := Vector2.INF  # Where the mouse was when the middle button pulled the last time.
var _was_dead: bool = false

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	locked = Settings.camera_locked
	_apply(Vector3.ZERO)


func snap_to(point: Vector3) -> void:
	minimap_peek_pos = Vector3(point.x, 0.0, point.z)
	focus = minimap_peek_pos
	_minimap_linger_timer = 2.0 if locked else 0.0
	_apply(Vector3.ZERO)


func start_minimap_peek(point: Vector3) -> void:
	minimap_peeking = true
	_minimap_linger_timer = 0.0
	minimap_peek_pos = Vector3(point.x, 0.0, point.z)
	focus = minimap_peek_pos
	_apply(Vector3.ZERO)


func update_minimap_peek(point: Vector3) -> void:
	if minimap_peeking:
		minimap_peek_pos = Vector3(point.x, 0.0, point.z)
		focus = minimap_peek_pos
		_apply(Vector3.ZERO)


func end_minimap_peek(hold_duration: float) -> void:
	minimap_peeking = false
	if not locked:
		_minimap_linger_timer = 0.0  # A free camera stays there anyway and is not held.
	elif hold_duration < 0.25:
		# Quick tap: linger so player can view the clicked location
		_minimap_linger_timer = 2.0
	else:
		# Held/dragged to peek: return smoothly on release
		_minimap_linger_timer = 0.0


func cancel_minimap_peek() -> void:
	minimap_peeking = false
	_minimap_linger_timer = 0.0


func zoom(steps: float) -> void:
	target_distance = clampf(target_distance + steps * 2.2, min_distance, max_distance)


## Somebody else holds the camera: it glides to a point, or is there at once.
func film(point: Vector3, close: float, at_once: bool = false) -> void:
	_filming = true
	_watch_point = Vector3(point.x, 0.0, point.z)
	target_distance = close
	if at_once:
		focus = _watch_point
		distance = close


func end_film() -> void:
	_filming = false


## Leaves the hero and glides to a point, at normal speed even in slow motion.
func watch(point: Vector3) -> void:
	_watching = true
	_watch_point = Vector3(point.x, 0.0, point.z)
	target_distance = 27.0


func add_trauma(amount: float) -> void:
	if Settings.screen_shake:
		_trauma = minf(1.0, _trauma + amount)


## A short jolt towards the ground, for a hit that counts. 0.05 is five percent closer.
func punch(amount: float) -> void:
	if Settings.screen_shake:
		_punch = maxf(_punch, amount)


func toggle_lock() -> void:
	locked = not locked
	_gliding = Vector2.ZERO
	cancel_minimap_peek()
	Settings.camera_locked = locked
	Settings.save_settings()


func _process(delta: float) -> void:
	if Input.is_action_pressed("camera_center"):
		cancel_minimap_peek()
	var hero := follow_target as Champion if is_instance_valid(follow_target) else null
	if hero != null:
		if _was_dead and not hero.dead and not locked:  # Back to life in the base: the free camera goes there once.
			focus = Vector3(hero.global_position.x, 0.0, hero.global_position.z) + _lead()
		_was_dead = hero.dead

	if _filming:
		focus = focus.lerp(_watch_point, 1.0 - exp(-delta * 5.0))
	elif _watching:
		delta /= maxf(Engine.time_scale, 0.01)
		focus = focus.lerp(_watch_point, 1.0 - exp(-delta * 5.5))
	elif minimap_peeking:
		focus = focus.lerp(minimap_peek_pos, 1.0 - exp(-delta * 24.0))
	elif _minimap_linger_timer > 0.0:
		_minimap_linger_timer -= delta
		focus = focus.lerp(minimap_peek_pos, 1.0 - exp(-delta * 14.0))
	else:
		var following: bool = follow_target != null and is_instance_valid(follow_target) \
				and (locked or Input.is_action_pressed("camera_center"))
		if following:
			var shown: Vector3 = (follow_target as Entity).display_position() if follow_target is Entity else follow_target.global_position
			var target: Vector3 = Vector3(shown.x, 0.0, shown.z) + _lead()
			focus = focus.lerp(target, 1.0 - exp(-delta * 12.0))
		else:
			_roam(delta)
	focus.x = clampf(focus.x, -Arena.HALF_X, Arena.HALF_X)
	focus.z = clampf(focus.z, -Arena.HALF_Z + 4.0, Arena.HALF_Z + 2.0)
	distance = lerpf(distance, target_distance, 1.0 - exp(-delta * 10.0))

	var shake := Vector3.ZERO
	if _trauma > 0.0:
		_noise_time += delta * 40.0
		var amount: float = _trauma * _trauma
		shake = Vector3(sin(_noise_time * 1.3), 0.0, cos(_noise_time * 1.7)) * amount * 0.6
		_trauma = maxf(0.0, _trauma - delta * 1.8)
	_punch = move_toward(_punch * exp(-delta * 7.0), 0.0, delta * 0.01)
	_apply(shake)


## The free camera: the edge of the window, the arrow keys, or pulling the ground with the middle button.
func _roam(delta: float) -> void:
	var pan := Vector2.ZERO
	if _hears_keys():
		pan = Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if edge_pan_enabled and DisplayServer.window_is_focused():
		# The real window: next to a picture with black bars and outside of a small window the edge is still the edge.
		pan += edge_push(Vector2(DisplayServer.mouse_get_position() - DisplayServer.window_get_position()), Vector2(DisplayServer.window_get_size()))
		_pull()
	_gliding = _gliding.lerp(pan.limit_length(1.0), 1.0 - exp(-delta * EDGE_START))
	if _gliding.length_squared() > 0.0004:
		var speed: float = edge_pan_speed * lerpf(0.4, 1.6, Settings.camera_speed) * distance / 28.0
		focus += (screen_right() * _gliding.x - screen_up() * _gliding.y) * speed * delta


## Which way the mouse pushes the camera. In the corners it goes both ways, and beyond the edge it goes on.
static func edge_push(mouse: Vector2, size: Vector2) -> Vector2:
	var strip: float = maxf(12.0, size.y * EDGE)
	var push := Vector2.ZERO
	push.x = float(mouse.x >= size.x - strip) - float(mouse.x < strip)
	push.y = float(mouse.y >= size.y - strip) - float(mouse.y < strip)
	return push.normalized()


## The ground stays under the mouse while the middle button is down.
func _pull() -> void:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		_dragged_from = Vector2.INF
		return
	if _dragged_from != Vector2.INF:
		var way: Vector3 = screen_to_ground(_dragged_from) - screen_to_ground(mouse)
		focus += Vector3(way.x, 0.0, way.z)
	_dragged_from = mouse


## Whoever writes does not steer.
func _hears_keys() -> bool:
	var owner_of_keys: Control = get_viewport().gui_get_focus_owner()
	return not (owner_of_keys is LineEdit or owner_of_keys is TextEdit)


func _apply(shake: Vector3) -> void:
	if camera == null:
		return
	var pitch: float = deg_to_rad(pitch_degrees)
	var offset: Vector3 = (Vector3.UP * sin(pitch) - screen_up() * cos(pitch)) * distance * (1.0 - _punch)
	camera.global_position = focus + offset + shake
	camera.look_at(focus + shake, Vector3.UP)


func _lead() -> Vector3:
	var hero := follow_target as Entity
	if hero == null:
		return Vector3.ZERO
	return Vector3.RIGHT * LEAD_BLUE if hero.team == GameConst.TEAM_BLUE else Vector3.LEFT * LEAD_RED


## The ground directions that point to the right and to the top of the screen.
func screen_right() -> Vector3:
	return Vector3(cos(deg_to_rad(yaw_degrees)), 0.0, sin(deg_to_rad(yaw_degrees)))


func screen_up() -> Vector3:
	return Vector3(sin(deg_to_rad(yaw_degrees)), 0.0, -cos(deg_to_rad(yaw_degrees)))


## Projects a screen position onto the ground plane (y = 0).
func screen_to_ground(screen_position: Vector2) -> Vector3:
	if camera == null:
		return focus
	var origin: Vector3 = camera.project_ray_origin(screen_position)
	var direction: Vector3 = camera.project_ray_normal(screen_position)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)
	if hit == null:
		return focus
	return hit as Vector3


func mouse_ground_position() -> Vector3:
	return screen_to_ground(get_viewport().get_mouse_position())


## Ground-plane corners of the visible area (for the minimap view box).
func visible_ground_quad() -> PackedVector3Array:
	var size: Vector2 = get_viewport().get_visible_rect().size
	return PackedVector3Array([
		screen_to_ground(Vector2.ZERO), screen_to_ground(Vector2(size.x, 0.0)),
		screen_to_ground(size), screen_to_ground(Vector2(0.0, size.y)),
	])
