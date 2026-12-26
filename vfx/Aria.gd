class_name Aria
extends Node3D
## Aria, Rotem's black rabbit: beside him, hunting by herself (HuntLook), and as the Great Aria over the bridge (FlyoverLook).
## Only to be seen. The meshes come from fx.glb; hops, jumps and the flight are made here.

const SIT: String = "aria"
const LEAP: String = "aria_leap"
const FLY: String = "aria_great"
const WINGS: Array[String] = ["aria_wing_l", "aria_wing_r"]
const BALL: String = "furball"
const TUFT: String = "tuft"
const GREAT: float = 3.2
const BESIDE := Vector3(1.2, 0.0, 0.3)  ## Her place at the side of her hero, in his size.

var _size: float = 1.0
var _great: bool = false
var _sitting: MeshInstance3D
var _leaping: MeshInstance3D
var _hop: float = 0.0
var _moving: bool = false
var _jump: float = -1.0
var _jump_time: float = 0.24
var _jump_height: float = 1.0
var _from: Vector3
var _to: Vector3
var _yaw: float = 0.0
var _wings: Array[MeshInstance3D] = []
var _home: RiggedChampionModel  # Whom she belongs to, when she sits beside him.
var _settled: bool = false


func _init(size: float = 1.0, great: bool = false) -> void:
	_size = size
	_great = great
	top_level = true


func _ready() -> void:
	_leaping = AbilityFx.prop(self, FLY if _great else LEAP, Vector3.ZERO, _size * (GREAT if _great else 1.0))
	if _great:
		for i: int in range(2):  # Her ears are her wings.
			_wings.append(AbilityFx.prop(_leaping, WINGS[i], Vector3(-0.05 if i == 0 else 0.05, 0.66, -0.44)))
		return
	_sitting = AbilityFx.prop(self, SIT, Vector3.ZERO, _size)
	_pose(false)


## She lives at the side of `model`. As a part of him she is hidden, half seen and outlined together with him.
static func live_with(model: RiggedChampionModel) -> void:
	var aria := Aria.new(0.92)
	aria.name = "Aria"
	aria._home = model
	model.add_child(aria)
	for node: Node in aria.get_children():
		var body := node as MeshInstance3D
		for i: int in range(body.mesh.get_surface_count()):
			body.set_surface_override_material(i, body.mesh.surface_get_material(i))


func _process(delta: float) -> void:
	if _home == null:
		return
	_home.pet_away = maxf(0.0, _home.pet_away - delta)
	var size: float = _home.global_basis.get_scale().x
	var ahead: Vector3 = -_home.global_basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var goal: Vector3 = _home.global_position + (ahead.cross(Vector3.UP) * BESIDE.x - ahead * BESIDE.z) * size
	scale = Vector3.ONE * size
	if not _settled or _home.pet_away > 0.0:
		_settled = true
		global_position = goal
		_turn(ahead, 1.0)
	follow(goal, goal + ahead * 9.0, delta)
	visible = _home.pet_away <= 0.0


## She cannot be in two places: while she hunts or flies she is not beside her hero.
static func call_away(hero: Champion) -> void:
	var model: Node = hero.visual.get_node_or_null("Model") if hero.visual else null
	if model is RiggedChampionModel:
		(model as RiggedChampionModel).pet_away = 0.15


func _pose(in_the_air: bool) -> void:
	_sitting.visible = not in_the_air
	_leaping.visible = in_the_air


## One jump through the air, at the end of which she bites.
func jump(to: Vector3, seconds: float) -> void:
	_from = global_position
	_to = Vector3(to.x, 0.0, to.z)
	_jump = 0.0
	_jump_time = maxf(seconds, 0.05)
	_jump_height = clampf(_from.distance_to(_to) * 0.28, 0.7, 2.2)
	_pose(true)


## Hops after `goal`, and looks at `at` while she sits.
func follow(goal: Vector3, at: Vector3, delta: float) -> void:
	if _jump >= 0.0:
		_jump += delta / _jump_time
		var part: float = clampf(_jump, 0.0, 1.0)
		var place: Vector3 = _from.lerp(_to, part)
		place.y = lerpf(_from.y, _to.y, part) + _jump_height * 4.0 * part * (1.0 - part)
		_turn(_to - _from, 1.0)
		_leaping.rotation.x = lerpf(0.55, -0.55, part)
		global_position = place
		if _jump >= 1.0:
			_jump = -1.0
			_leaping.rotation.x = 0.0
			_pose(false)
		return
	var way := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)
	var far: float = way.length()
	if far > 7.0:
		global_position = goal
		return
	_moving = far > (0.08 if _moving else 0.45) * scale.x
	if _moving:
		var speed: float = clampf(far * 5.0, 2.2, 13.0)
		global_position += way.normalized() * minf(speed * delta, far)
		_hop = fmod(_hop + delta * clampf(speed * 0.55, 2.0, 4.2), 1.0)
		_turn(way, 1.0 - exp(-delta * 16.0))
	elif _hop > 0.0:
		_hop = minf(_hop + delta * 3.5, 1.0)
		if _hop >= 1.0:
			_hop = 0.0
	var up: float = 4.0 * _hop * (1.0 - _hop)
	global_position.y = goal.y + up * 0.42 * _size * scale.y
	_pose(up > 0.25)
	_leaping.rotation.x = lerpf(0.4, -0.4, _hop)
	if not _moving:
		_turn(at - global_position, 1.0 - exp(-delta * 8.0))
		var breath: float = 1.0 + 0.02 * sin(Time.get_ticks_msec() * 0.006)
		_sitting.scale = Vector3(1.0 / breath, breath, 1.0) * _size


## The Great Aria on her way: `gone` seconds since she set off, `left` until she is through.
func fly(at: Vector3, ahead: Vector3, gone: float, left: float, delta: float) -> void:
	var grown: float = smoothstep(-0.3, 0.12, gone) * smoothstep(-0.35, 0.05, left)
	var wave: float = sin(gone * 7.0)
	global_position = at + Vector3(0.0, 0.35 * wave + (1.0 - smoothstep(-0.3, 0.2, gone)) * 2.0 + (1.0 - smoothstep(-0.35, 0.1, left)) * 3.0, 0.0)
	_turn(ahead, 1.0 - exp(-delta * 9.0) if gone > 0.05 else 1.0)
	_leaping.rotation.x = 0.12 * cos(gone * 7.0)
	_leaping.scale = Vector3.ONE * _size * GREAT * maxf(grown, 0.01)
	var beat: float = 0.22 + 0.52 * sin(gone * 11.0)
	_wings[0].rotation.z = -beat
	_wings[1].rotation.z = beat


func _turn(way: Vector3, part: float) -> void:
	if Vector2(way.x, way.z).length_squared() > 0.0004:
		_yaw = lerp_angle(_yaw, atan2(-way.x, -way.z), part)
		rotation.y = _yaw
