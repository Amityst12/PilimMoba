class_name SpiritHerd
extends Node3D
## Stampede: small spirit elephants gallop beside the hero for as long as the spell lasts.

const SIZE: float = 0.74
const SPOTS: Array[Vector3] = [Vector3(-2.05, 0.0, 0.45), Vector3(2.05, 0.0, 0.95), Vector3(-0.45, 0.0, 2.75)]

var _hero: Champion
var _material: StandardMaterial3D
var _color: Color
var _left: float = 0.0
var _age: float = 0.0
var _run: float = 0.0
var _dust: float = 0.0
var _animals: Array[Node3D] = []


static func follow(champion: Champion, color: Color, time: float) -> void:
	if Fx.is_headless() or Game.current == null:
		return
	var herd := SpiritHerd.new()
	herd._hero = champion
	herd._left = time
	herd._color = color
	# See-through, but only the skin that faces the eye, so that the shape stays an elephant.
	herd._material = StandardMaterial3D.new()
	herd._material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	herd._material.albedo_color = Color(color, 0.0)
	herd._material.emission_enabled = true
	herd._material.emission = color
	herd._material.emission_energy_multiplier = 0.24
	herd._material.rim_enabled = true
	herd._material.rim = 1.0
	herd._material.rim_tint = 0.2
	herd._material.roughness = 0.35
	Game.current.local_fx_root().add_child(herd)
	for i: int in range(1 if Settings.effective_quality() == Settings.Quality.LOW else SPOTS.size()):
		herd._add(i)


func _add(index: int) -> void:
	var animal := Node3D.new()
	animal.scale = Vector3.ONE * SIZE * (1.0 - 0.10 * float(index))
	add_child(animal)
	animal.global_position = _spot(index)
	animal.rotation.y = _hero.visual.rotation.y
	_part(animal, "siege_body", Vector3.ZERO)
	_part(animal, "siege_head", Vector3(0.0, 1.30, -0.80))
	for i: int in range(4):
		_part(animal, "siege_leg", Vector3(0.31 if i % 2 == 0 else -0.31, 0.80, -0.50 if i < 2 else 0.50))
	_animals.append(animal)


func _part(animal: Node3D, mesh: String, at: Vector3) -> void:
	var part: MeshInstance3D = ModelLib.instance("units", mesh)
	part.material_override = _material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = at
	animal.add_child(part)


func _spot(index: int) -> Vector3:
	return _hero.global_position + SPOTS[index].rotated(Vector3.UP, _hero.visual.rotation.y)


func _process(delta: float) -> void:
	if not is_instance_valid(_hero):
		queue_free()
		return
	_age += delta
	_left -= delta
	if _hero.dead:
		_left = minf(_left, 0.3)
	if _left <= 0.0:
		queue_free()
		return
	visible = _hero.visual.is_visible_in_tree()  # Neither the reeds nor the dark are given away.
	var fast: bool = _hero.net_velocity.length_squared() > 1.0
	_run = move_toward(_run, 1.0 if fast else 0.0, delta * 5.0)
	_material.albedo_color = Color(_color, clampf(_left / 0.5, 0.0, 1.0) * clampf(_age / 0.2, 0.0, 1.0) * lerpf(0.30, 0.66, _run))
	for i: int in range(_animals.size()):
		var animal: Node3D = _animals[i]
		var beat: float = _age * 11.0 + 1.9 * float(i)
		var at: Vector3 = animal.global_position.lerp(_spot(i), 1.0 - exp(-10.0 * delta))
		at.y = _hero.global_position.y + absf(sin(beat)) * 0.20 * _run
		animal.global_position = at
		animal.rotation.y = lerp_angle(animal.rotation.y, _hero.visual.rotation.y, 1.0 - exp(-9.0 * delta))
		animal.rotation.x = sin(beat * 2.0) * 0.09 * _run
		for leg: int in range(4):
			(animal.get_child(2 + leg) as Node3D).rotation.x = sin(beat + (0.0 if leg < 2 else 2.4)) * 0.75 * _run
		(animal.get_child(1) as Node3D).rotation.x = sin(beat * 2.0 + 0.8) * 0.12 * _run
	_dust -= delta
	if fast and visible and _dust <= 0.0:
		_dust = 0.13
		Fx.snow_puff(get_parent(), _animals.pick_random().global_position + Vector3(0.0, 0.1, 0.0), AbilityFx.amount(4), 1.6, 0.4)
