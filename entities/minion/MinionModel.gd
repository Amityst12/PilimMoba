class_name MinionModel
extends Node3D
## Little elephant soldiers from the Blender kit (assets/models/units.glb), animated in code:
## stumpy legs swing while walking and the weapon arm strikes on every attack.

const LEG_X: float = 0.17
const CONTACT: float = 0.52   ## The part of the swing at which the weapon meets the target.
const LEG_Y: float = 0.32

var _time: float = randf() * TAU
var _body: Node3D
var _arm: Node3D
var _legs: Array[Node3D] = []
var _walk: float = 0.0
var _strike_speed: float = 2.6
var _strike: float = 0.0
var _caster: bool = false
var _siege: bool = false
var walking: bool = false  ## Said from outside, where there is no entity: in the replay.
var _entity: Entity


static func build(minion_type: int, team: int) -> MinionModel:
	var model := MinionModel.new()
	model.name = "MinionModel"
	model._caster = minion_type == Minion.MinionType.CASTER
	if minion_type == Minion.MinionType.SIEGE:
		model._build_war_elephant(team)
		return model
	var kind: String = "caster" if model._caster else "melee"
	model._body = ModelLib.character_instance("units", kind + "_body", team)
	model.add_child(model._body)
	model._arm = ModelLib.character_instance("units", kind + "_arm", team)
	model._arm.position = Vector3(0.27, 0.80, 0.0) if model._caster else Vector3(0.36, 0.80, 0.0)
	model._body.add_child(model._arm)
	if not model._caster:
		for side: float in [-1.0, 1.0]:
			var leg: Node3D = ModelLib.character_instance("units", "unit_leg", team)
			leg.position = Vector3(LEG_X * side, LEG_Y, 0.0)
			model.add_child(leg)
			model._legs.append(leg)
	model.scale = Vector3.ONE * 1.08
	return model


## Four legs, and a head on a neck that strikes instead of an arm.
func _build_war_elephant(team: int) -> void:
	_siege = true
	_body = ModelLib.character_instance("units", "siege_body", team)
	add_child(_body)
	_arm = ModelLib.character_instance("units", "siege_head", team)
	_arm.position = Vector3(0.0, 1.30, -0.80)
	_body.add_child(_arm)
	for i: int in range(4):
		var leg: Node3D = ModelLib.character_instance("units", "siege_leg", team)
		leg.position = Vector3(0.31 if i % 2 == 0 else -0.31, 0.80, -0.50 if i < 2 else 0.50)
		add_child(leg)
		_legs.append(leg)


## The arm comes down exactly when the blow lands, `windup` seconds from now.
func trigger_attack(windup: float = 0.27) -> void:
	_strike = 1.0
	_strike_speed = CONTACT / maxf(windup, 0.05)


func _process(delta: float) -> void:
	if _body == null:
		return
	if _entity == null:
		_entity = get_parent().get_parent() as Entity
	var moving: bool = walking or (_entity != null and not _entity.dead and _entity.net_velocity.length_squared() > 0.5)
	_walk = move_toward(_walk, 1.0 if moving else 0.0, delta * 6.0)
	_time += delta * (lerpf(1.6, 8.5, _walk) if _siege else lerpf(2.2, 11.0, _walk))
	var swing: float = sin(_time)
	for i: int in range(_legs.size()):
		_legs[i].rotation.x = swing * (0.46 if _siege else 0.75) * (1.0 if i in [0, 3] else -1.0) * _walk
	_strike = maxf(0.0, _strike - delta * (_strike_speed if _strike > 1.0 - CONTACT else 2.4))
	# Wind up behind the head for the first 40%, then swing through.
	var t: float = 1.0 - _strike
	var arm: float = 0.0
	if _strike > 0.0:
		arm = lerpf(0.0, 1.5, smoothstep(0.0, 0.4, t)) if t < 0.4 else lerpf(1.5, -1.0, smoothstep(0.4, 0.6, t)) * (1.0 - smoothstep(0.7, 1.0, t))
	if _siege:
		# Head down, then up with the tusks and the whole weight behind it.
		var ram: float = smoothstep(0.38, 0.54, t) * (1.0 - smoothstep(0.62, 1.0, t)) if _strike > 0.0 else 0.0
		_arm.rotation.x = -0.34 * arm + swing * 0.05 * _walk + sin(_time * 0.5) * 0.04
		_body.position = Vector3(0.0, absf(cos(_time)) * 0.05 * _walk, 0.10 * maxf(arm, 0.0) - 0.42 * ram)
		_body.rotation.z = swing * 0.035 * _walk
		_body.rotation.x = 0.05 * ram - 0.03 * _walk
		return
	_arm.rotation.x = arm * (0.55 if _caster else 1.0) + swing * 0.25 * _walk
	_body.position.y = absf(cos(_time)) * 0.07 * _walk + sin(_time) * 0.012 * (1.0 - _walk)
	_body.rotation.z = swing * 0.07 * _walk
	_body.rotation.x = -0.10 * _walk + arm * 0.12
