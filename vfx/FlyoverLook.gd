class_name FlyoverLook
extends Node3D
## What a screen shows of the Great Aria: the warning on the ground, herself, and her balls of fur.

const HEIGHT: float = 1.1

var _flight: FlyoverEffect
var _warning: MeshInstance3D
var _aria: Aria
var _balls: Dictionary = {}  # Index -> node
var _marks: Dictionary = {}  # Index -> the circle under it


func _init(flight: FlyoverEffect = null) -> void:
	_flight = flight
	name = "Look"


func _ready() -> void:
	var enemy_view: bool = Game.current.local_team() != _flight.team
	var color: Color = GameConst.COLOR_RED.lerp(_flight.tint, 0.3) if enemy_view else Fx.friendly(_flight.tint)
	var turned := Node3D.new()
	add_child(turned)
	turned.rotation.y = atan2(-_flight.direction.x, -_flight.direction.z)
	_warning = Fx.ground_rect(turned, _flight.body * 2.0, _flight.length, Color(color, 0.8))
	(_warning.material_override as ShaderMaterial).set_shader_parameter("fill_alpha", 0.10)
	(_warning.material_override as ShaderMaterial).set_shader_parameter("progress_alpha", 0.25)
	_aria = Aria.new(1.0, true)
	add_child(_aria)
	_aria.visible = false


func _seen(at: Vector3, more: float = 0.0) -> bool:
	return _flight.ghost or Game.current.local_team() == _flight.team or not Game.current.sight.hides(at, more)


func _process(delta: float) -> void:
	var time: float = _flight.elapsed()
	var hero: Champion = Game.current.get_entity(_flight.caster_id) as Champion
	if hero != null and time < _flight.flight_ends() + 0.4:
		Aria.call_away(hero)
	var here: Vector3 = _flight.place_at(time)
	(_warning.material_override as ShaderMaterial).set_shader_parameter("progress", clampf(_flight.global_position.distance_to(here) / _flight.length, 0.0, 1.0))
	_warning.visible = time < _flight.flight_ends() and (_seen(here, _flight.body) or time < _flight.delay)
	_aria.fly(here + Vector3(0.0, HEIGHT, 0.0), _flight.direction * (1.0 if _flight.way_at(time) % 2 == 0 else -1.0), time - _flight.delay, _flight.flight_ends() - time, delta)
	_aria.visible = time > 0.05 and time < _flight.flight_ends() + 0.35 and _seen(here, _flight.body)
	for i: int in range(_flight.balls.size()):
		var age: float = time - _flight.times[i]
		if _balls.has(i):
			_show_ball(i, age)
		elif age >= 0.0 and age < _flight.lasts and not _flight.has_burst(i):
			var ball := AbilityFx.prop(self, Aria.BALL, Vector3.ZERO, _flight.ball * 1.25)
			ball.top_level = true
			ball.rotation.y = randf() * TAU
			_balls[i] = ball
			var enemy_view: bool = Game.current.local_team() != _flight.team
			var mark: MeshInstance3D = Fx.ground_decal(self, _flight.ball + 0.35, Fx.SHAPE_DISC, Color(GameConst.COLOR_RED if enemy_view else Fx.friendly(_flight.tint), 0.75))
			(mark.material_override as ShaderMaterial).set_shader_parameter("fill_alpha", 0.16)
			(mark.material_override as ShaderMaterial).set_shader_parameter("progress_alpha", 0.0)
			mark.top_level = true
			mark.global_position = Vector3(_flight.balls[i].x, 0.05, _flight.balls[i].z)
			_marks[i] = mark
			_show_ball(i, age)


func _show_ball(i: int, age: float) -> void:
	var ball: MeshInstance3D = _balls[i]
	if ball == null:
		return
	var at: Vector3 = _flight.balls[i]
	var fall: float = clampf(age / 0.38, 0.0, 1.0)
	var bounce: float = absf(sin((age - 0.38) * 9.0)) * 0.5 * exp(-(age - 0.38) * 5.0) if age > 0.38 else 0.0
	ball.global_position = at + Vector3(0.0, 2.6 * (1.0 - fall * fall) + bounce, 0.0)
	var left: float = _flight.lasts - age
	var size: float = _flight.ball * 1.25 * clampf(left / 0.25, 0.0, 1.0)
	ball.scale = Vector3.ONE * maxf(size, 0.001) * (1.0 + 0.05 * sin(age * 6.0 + float(i)))
	ball.visible = left > 0.0 and _seen(at)
	(_marks[i] as Node3D).visible = ball.visible and fall >= 1.0
	if left < -0.1:
		_take_away(i)


func _take_away(i: int) -> void:
	if _balls.get(i) != null:
		(_balls[i] as Node).queue_free()
		(_marks[i] as Node).queue_free()
	_balls[i] = null


func burst(i: int) -> void:
	_take_away(i)
	var at: Vector3 = _flight.balls[i]
	if not _seen(at):
		return
	var root: Node3D = Game.current.local_fx_root()
	AbilityFx.wall(root, at, 1.5, 1.0, _flight.tint, 0.3)
	Fx.star(root, at + Vector3(0.0, 0.6, 0.0), _flight.tint.lightened(0.4), 2.8, 0.25)
	AbilityFx.fling(root, at + Vector3(0.0, 0.4, 0.0), Aria.TUFT, 12, 5.5, 1.3)
	Sfx.play_at("rotem_puff", at, -4.0)
