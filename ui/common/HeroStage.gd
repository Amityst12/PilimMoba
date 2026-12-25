class_name HeroStage
extends SubViewportContainer
## One hero in 3D on a stone plinth. The view is transparent, so the interface behind stays visible around it.

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _pivot := Node3D.new()
var _plinth := Node3D.new()
var _rims: Array[DirectionalLight3D] = []
var _ring: StandardMaterial3D
var _model: RiggedChampionModel


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.68, 0.95)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var world := WorldEnvironment.new()
	world.environment = env
	_view.add_child(world)
	_camera.fov = 26.0
	_view.add_child(_camera)
	_pivot.rotation.y = PI - 0.22
	_view.add_child(_pivot)
	_view.add_child(_plinth)
	# A warm key that throws the shadow, then light from behind on both sides in the colour of the team.
	for spec: Array in [[Vector3(-34.0, 30.0, 0.0), 1.25], [Vector3(-20.0, 152.0, 0.0), 1.6], [Vector3(-16.0, -142.0, 0.0), 1.0]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = Color(1.0, 0.91, 0.79)
		light.light_energy = spec[1]
		if _view.get_child_count() == 5:
			light.shadow_enabled = true
			light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			light.directional_shadow_max_distance = 24.0
		else:
			_rims.append(light)
		_view.add_child(light)
	_build_plinth()


func _build_plinth() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.13, 0.13, 0.15)
	stone.roughness = 0.75
	_ring = Fx.emissive_material(UITheme.ACCENT, 1.4)
	# Two steps with a line of light between them.
	for step: Array in [[0.98, 1.02, 0.12, -0.06], [1.12, 1.20, 0.16, -0.22]]:
		var drum := CylinderMesh.new()
		drum.top_radius = step[0]
		drum.bottom_radius = step[1]
		drum.height = step[2]
		drum.radial_segments = 56
		_plinth.add_child(_part(drum, stone, step[3]))
	var hoop := TorusMesh.new()
	hoop.inner_radius = 1.01
	hoop.outer_radius = 1.06
	hoop.rings = 56
	hoop.ring_segments = 8
	_plinth.add_child(_part(hoop, _ring, -0.14))


func _part(mesh: Mesh, material: Material, height: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position.y = height
	return part


## Puts a hero on the plinth and returns the model, ready to be posed. Call it from inside the tree.
func show_hero(data: ChampionData, tint: Color, look: int = 0) -> RiggedChampionModel:
	if _model:
		_model.queue_free()
	_model = data.model_scene.instantiate() as RiggedChampionModel
	if _model == null:
		return null
	_model.look = look
	_pivot.add_child(_model)
	for rim: DirectionalLight3D in _rims:
		rim.light_color = tint.lightened(0.5)
	_ring.albedo_color = tint
	_ring.emission = tint
	# Heroes differ in size: the head bone sets the frame.
	var head: float = 1.4
	for skeleton: Skeleton3D in _model.find_children("*", "Skeleton3D", true, false):
		head = (skeleton.global_transform * skeleton.get_bone_global_rest(skeleton.find_bone("head"))).origin.y
	_plinth.scale = Vector3.ONE * clampf(head / 1.4, 0.9, 1.6)
	var target := Vector3(0.0, head * 0.74, 0.0)
	var eye: Vector3 = target + Vector3(0.0, 0.13, 1.0).normalized() * head * 5.1
	_camera.transform = Transform3D(Basis.looking_at(target - eye), eye)
	return _model
