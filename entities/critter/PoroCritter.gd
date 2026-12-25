class_name PoroCritter
extends Node3D
## Pilon: the baby mammoth of the bridge (our take on the ARAM poro). Trots to where it is led, with flapping ears, hops
## when it is happy and grows with every peanut. This is only how it looks; game/Pilons.gd decides where it goes.

## Where it is led. INF: it stays where it is.
var goal: Vector3 = Vector3.INF
## Its own place next to the goal, for one of a litter.
var offset: Vector3 = Vector3.ZERO
## How eagerly it follows.
var pace: float = 9.0
var size: float = 1.0

var _time: float = randf() * 10.0
var _gait: float = randf() * 5.0
var _speed: float = 0.0
var _munch: float = 0.0
var _hop: float = 0.0
var _swell: float = 0.0
var _wait: float = 0.0
var _head: Node3D
var _ears: Array[Node3D] = []
var _legs: Array[Node3D] = []

@onready var visual: Node3D = $Visual


func _ready() -> void:
	visual.rotation.y = randf() * TAU
	visual.add_child(ModelLib.character_instance("units", "pilon_body"))
	_head = ModelLib.character_instance("units", "pilon_head")
	_head.position = Vector3(0.0, 0.62, -0.30)
	visual.add_child(_head)
	for side: float in [-1.0, 1.0]:
		var ear: Node3D = ModelLib.character_instance("units", "pilon_ear")
		ear.position = Vector3(0.23 * side, 0.12, -0.08)
		ear.scale.x = side
		_head.add_child(ear)
		_ears.append(ear)
		for z: float in [-0.20, 0.28]:
			var leg: Node3D = ModelLib.character_instance("units", "pilon_leg")
			leg.position = Vector3(0.18 * side, 0.28, z)
			visual.add_child(leg)
			_legs.append(leg)


func _process(delta: float) -> void:
	_time += delta
	_wait = maxf(0.0, _wait - delta)
	var before: Vector3 = global_position
	if goal != Vector3.INF:
		var there: Vector3 = goal + offset.rotated(Vector3.UP, sin(_time * 0.35) * 0.8)
		global_position = there if before.distance_squared_to(there) > 200.0 else before.lerp(there, 1.0 - exp(-delta * pace))
	var way := Vector3(global_position.x - before.x, 0.0, global_position.z - before.z)
	_speed = lerpf(_speed, way.length() / maxf(delta, 0.0001), 1.0 - exp(-delta * 9.0))
	if _speed > 0.4 and way.length_squared() > 0.0000001:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-delta * 8.0))
	_gait += delta * minf(_speed, 6.5) * 4.6 / maxf(size, 0.5)
	var step: float = clampf(_speed, 0.0, 1.0)
	_hop = maxf(0.0, _hop - delta * 1.5)
	visual.position.y = absf(sin(_gait)) * (0.05 + 0.03 * minf(_speed, 4.0)) * step + absf(sin(_hop * TAU)) * 0.42
	for i: int in range(_legs.size()):
		_legs[i].rotation.x = sin(_gait + (PI if i % 3 == 0 else 0.0)) * 0.65 * step
	for i: int in range(_ears.size()):
		var flap: float = 0.25 + 0.3 * sin(_time * (3.0 + minf(_speed, 5.0) * 2.4) + 6.0 * _hop)
		_ears[i].rotation.y = flap * (1.0 if i == 0 else -1.0)
	_munch = maxf(0.0, _munch - delta)
	_head.rotation.x = 0.10 * sin(_time * 1.7) + (0.32 if _wait > 0.0 else 0.0) + 0.26 * sin(_time * 24.0) * minf(1.0, _munch * 3.0)
	_head.rotation.y = 0.35 * sin(_time * 0.9) * (0.0 if _wait > 0.0 or _munch > 0.0 else 1.0)
	var fat: float = 1.0 + _swell * (0.55 + 0.05 * sin(_time * 46.0))
	visual.scale = Vector3(fat, 1.0 + (fat - 1.0) * 0.7, fat) * size


## Where the peanuts go in.
func mouth() -> Vector3:
	return global_position - visual.global_basis.z.normalized() * 0.62 * size + Vector3(0.0, 0.62 * size, 0.0)


## A peanut is on its way: the head goes up.
func wait_for_it(seconds: float) -> void:
	_wait = seconds


func munch() -> void:
	_wait = 0.0
	_munch = 0.6


func leap() -> void:
	_hop = randf_range(0.9, 1.4)


func grow(to: float) -> void:
	_hop = 1.0
	create_tween().tween_property(self, "size", to, 0.7).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Rounder and rounder, for a second.
func swell() -> void:
	create_tween().tween_property(self, "_swell", 1.0, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func calm_down() -> void:
	_swell = 0.0


## Off it goes.
func leave() -> void:
	var tween: Tween = create_tween()
	tween.tween_property(self, "size", 0.02, randf_range(0.6, 1.4)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)
