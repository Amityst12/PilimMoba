class_name PoroCritter
extends Node3D
## Pilon: the baby mammoth of the bridge (our take on the ARAM poro).
## Fluffy companion that trots along the lane with flapping ears,
## hops curiously, reacts to nearby champions, and grows with hearts when fed!

var _time: float = randf() * 10.0
var _hop_offset: float = randf() * 5.0
var _wander_dir: Vector3 = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-0.5, 0.5)).normalized()
var _scale_mult: float = 1.0
var _scared_timer: float = 0.0

@onready var visual: Node3D = $Visual
@onready var heart_light: OmniLight3D = $Visual/HeartLight


var _head: Node3D
var _ears: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _pause: float = 0.0


func _ready() -> void:
	_time += randf() * 5.0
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
	_scared_timer = maxf(0.0, _scared_timer - delta)
	_pause = maxf(0.0, _pause - delta)
	var speed: float = 3.4 if _scared_timer > 0.0 else (0.0 if _pause > 0.0 else 1.1)
	var gait: float = _time * (16.0 if _scared_timer > 0.0 else 8.0) + _hop_offset
	var step: float = clampf(speed, 0.0, 1.0)
	visual.position.y = absf(sin(gait)) * (0.16 if _scared_timer > 0.0 else 0.05) * step
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-_wander_dir.x, -_wander_dir.z), delta * 6.0)
	for i: int in range(_legs.size()):
		_legs[i].rotation.x = sin(gait + (PI if i % 3 == 0 else 0.0)) * 0.6 * step
	for i: int in range(_ears.size()):
		var flap: float = 0.25 + 0.3 * sin(_time * (14.0 if _scared_timer > 0.0 else 3.0))
		_ears[i].rotation.y = flap * (1.0 if i == 0 else -1.0)
	_head.rotation.x = 0.10 * sin(_time * 1.7) + (0.25 if _pause > 0.0 else 0.0) * sin(_time * 3.0)
	_head.rotation.y = 0.35 * sin(_time * 0.9)

	global_position += _wander_dir * (delta * speed)
	# Bridge boundaries clamp
	global_position.x = clampf(global_position.x, -45.0, 45.0)
	global_position.z = clampf(global_position.z, -8.5, 8.5)

	# Periodic turn
	if fmod(_time, 3.5) < delta:
		_wander_dir = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-0.8, 0.8)).normalized()
		_pause = randf_range(0.0, 2.6)

	# Champion proximity reaction
	var game := Game.current
	if game:
		for champ: Champion in game.champions:
			if champ.dead:
				continue
			var d := planar_distance_to(champ.global_position)
			if d < 3.2:
				var away := (global_position - champ.global_position).normalized()
				away.y = 0.0
				_wander_dir = away
				_scared_timer = 0.8
				break


func planar_distance_to(pos: Vector3) -> float:
	return Vector2(global_position.x - pos.x, global_position.z - pos.z).length()


func feed_snax() -> void:
	_scale_mult = minf(_scale_mult + 0.25, 2.2)
	scale = Vector3.ONE * _scale_mult
	if heart_light:
		heart_light.visible = true
	var game := Game.current
	if game:
		game.play_fx("sparkle", global_position + Vector3(0.0, 0.8, 0.0), {"color": Color(1.0, 0.4, 0.6)})
	Sfx.play("powerup", -4.0, 0.2)
