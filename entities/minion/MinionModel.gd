class_name MinionModel
extends Node3D
## Little elephant soldiers from the Blender kit (assets/models/units.glb), animated in code:
## stumpy legs swing while walking and the weapon arm strikes on every attack.

const LEG_X: float = 0.17
const LEG_Y: float = 0.32

var _time: float = randf() * TAU
var _body: Node3D
var _arm: Node3D
var _legs: Array[Node3D] = []
var _walk: float = 0.0
var _strike: float = 0.0
var _caster: bool = false
var _entity: Entity


static func build(minion_type: int, team: int) -> MinionModel:
	var model := MinionModel.new()
	model.name = "MinionModel"
	model._caster = minion_type == Minion.MinionType.CASTER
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


func trigger_attack() -> void:
	_strike = 1.0


func _process(delta: float) -> void:
	if _body == null:
		return
	if _entity == null:
		_entity = get_parent().get_parent() as Entity
	var moving: bool = _entity != null and not _entity.dead and _entity.net_velocity.length_squared() > 0.5
	_walk = move_toward(_walk, 1.0 if moving else 0.0, delta * 6.0)
	_time += delta * lerpf(2.2, 11.0, _walk)
	var swing: float = sin(_time)
	for i: int in range(_legs.size()):
		_legs[i].rotation.x = swing * (0.75 if i == 0 else -0.75) * _walk
	_strike = maxf(0.0, _strike - delta * 2.6)
	# Wind up behind the head for the first 40%, then swing through.
	var t: float = 1.0 - _strike
	var arm: float = 0.0
	if _strike > 0.0:
		arm = lerpf(0.0, 1.5, smoothstep(0.0, 0.4, t)) if t < 0.4 else lerpf(1.5, -1.0, smoothstep(0.4, 0.6, t)) * (1.0 - smoothstep(0.7, 1.0, t))
	_arm.rotation.x = arm * (0.55 if _caster else 1.0) + swing * 0.25 * _walk
	_body.position.y = absf(cos(_time)) * 0.07 * _walk + sin(_time) * 0.012 * (1.0 - _walk)
	_body.rotation.z = swing * 0.07 * _walk
	_body.rotation.x = -0.10 * _walk + arm * 0.12
