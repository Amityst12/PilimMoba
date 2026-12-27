class_name StructureModel
extends Node3D
## Tower / nexus models from the Blender kit, with an intact and a destroyed state.

var crystal: Node3D
var intact: Node3D
var rubble: Node3D
var spin_speed: float = 0.8
var bob_amplitude: float = 0.12
var _time: float = randf() * 10.0
var _crystal_base_y: float = 0.0
var _light: OmniLight3D
var _light_energy: float = 1.6


static func build_tower(team: int) -> StructureModel:
	var model := _build("tower", team, 5.35)
	model._add_light(team, 2.2, 9.0, 5.4)
	return model


static func build_nexus(team: int) -> StructureModel:
	var model := _build("nexus", team, 3.3)
	model.spin_speed = 0.5
	model.bob_amplitude = 0.2
	model._add_light(team, 4.0, 14.0, 3.6)
	return model


static func _build(kind: String, team: int, crystal_height: float) -> StructureModel:
	var model := StructureModel.new()
	model.name = kind.capitalize() + "Model"
	model.intact = Node3D.new()
	model.add_child(model.intact)
	model.intact.add_child(ModelLib.instance("env", kind, team))
	model.crystal = ModelLib.instance("env", kind + "_crystal", team)
	model.crystal.position.y = crystal_height
	model._crystal_base_y = crystal_height
	model.intact.add_child(model.crystal)
	IceMirror.reflect(model.intact)
	model.rubble = ModelLib.instance("env", kind + "_rubble", team)
	model.rubble.visible = false
	model.add_child(model.rubble)
	return model


func _add_light(team: int, energy: float, reach: float, height: float) -> void:
	_light = OmniLight3D.new()
	_light.light_color = GameConst.team_color(team)
	_light.light_energy = energy
	_light.omni_range = reach
	_light.position.y = height
	_light_energy = energy
	intact.add_child(_light)


func set_destroyed(destroyed: bool) -> void:
	if intact:
		intact.visible = not destroyed
	if rubble:
		rubble.visible = destroyed


func _process(delta: float) -> void:
	if crystal == null or not intact.visible:
		return
	_time += delta
	crystal.rotation.y += spin_speed * delta
	crystal.position.y = _crystal_base_y + sin(_time * 1.8) * bob_amplitude
	if _light:
		_light.light_energy = _light_energy * (0.85 + 0.15 * sin(_time * 3.0))
