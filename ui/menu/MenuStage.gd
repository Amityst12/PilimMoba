class_name MenuStage
extends Node3D
## The place behind the menu and the lobby: a painted frozen valley, drifting snow and mist, and
## the champions standing in the snow. The camera glides between views and follows the mouse a little.

const PAINTING: Texture2D = preload("res://assets/ui/backdrop.jpg")
const BACKDROP: Shader = preload("res://assets/shaders/menu_backdrop.gdshader")
const SNOW: Shader = preload("res://assets/shaders/menu_snow.gdshader")
const MIST: Shader = preload("res://assets/shaders/menu_mist.gdshader")
const FOV: float = 30.0
const BACKDROP_DISTANCE: float = 60.0
## Places in the team picture: position and how much each one turns towards the middle.
const PLACES: Array = [
	[Vector3(0.0, 0.0, 0.35), 0.10], [Vector3(-1.50, 0.0, -0.95), 0.34], [Vector3(1.55, 0.0, -0.85), -0.26],
	[Vector3(-2.55, 0.0, -2.35), 0.46], [Vector3(2.62, 0.0, -2.25), -0.40],
	[Vector3(-0.92, 0.0, -2.85), 0.16], [Vector3(1.02, 0.0, -2.95), -0.14],
	[Vector3(-1.22, 0.85, -5.20), 0.16], [Vector3(2.02, 1.05, -5.20), -0.22], [Vector3(0.05, 0.0, -4.35), 0.0],
]

var camera: Camera3D
var _eye := Vector3(0.0, 1.2, 7.6)
var _focus := Vector3(0.0, 1.2, 0.0)
var _eye_goal := _eye
var _focus_goal := _focus
var _glide: float = 1.4
var _room: float = 1.0          # The camera steps back for a tall hero, so that the title does not cover his face.
var _room_goal: float = 1.0
var _look: Vector2 = Vector2.ZERO
var _models: Dictionary = {}          # champion id -> RiggedChampionModel
var _next_gesture: float = 6.0
var _painting: MeshInstance3D
var _accent: DirectionalLight3D      # Takes the colour of the champion on show.
## Where the painting sits behind the camera view; moves the castle to a free place of the screen.
var painting_shift := Vector2(-3.6, 0.9)
var _low: bool = false
var _time: float = 0.0


func _ready() -> void:
	_low = Settings.effective_quality() == Settings.Quality.LOW
	get_viewport().scaling_3d_scale = 0.85 if _low else 1.0
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.1
	camera.far = 120.0
	add_child(camera)
	camera.make_current()
	_build_light()
	_build_scenery()
	_build_snowfall()
	_place_camera(1.0)


func _build_light() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.05, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.58, 0.95)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 5.0
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.03
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = not _low
	env.ssao_radius = 0.7
	env.ssao_intensity = 2.0
	env.ssao_light_affect = 0.25
	world.environment = env
	add_child(world)
	# A soft warm key from the front, moonlight from behind and the aurora from the other side.
	for spec: Array in [
		[Vector3(-34.0, 28.0, 0.0), Color(1.0, 0.90, 0.78), 1.25, true],
		[Vector3(-22.0, 154.0, 0.0), Color(0.45, 0.74, 1.0), 2.3, false],
		[Vector3(-16.0, -140.0, 0.0), Color(0.30, 1.0, 0.78), 1.15, false],
	]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		light.shadow_enabled = spec[3]
		light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		light.directional_shadow_max_distance = 18.0
		light.shadow_blur = 1.6 if _low else 1.0
		light.light_angular_distance = 0.0 if _low else 2.2
		light.shadow_normal_bias = 1.6
		add_child(light)
		_accent = light


func _shader(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("noise_tex", ModelLib.NOISE)
	return material


func _build_scenery() -> void:
	_painting = MeshInstance3D.new()
	var quad := QuadMesh.new()
	var tall: float = 2.0 * BACKDROP_DISTANCE * tan(deg_to_rad(FOV * 0.5)) * 1.22
	quad.size = Vector2(tall * float(PAINTING.get_width()) / float(PAINTING.get_height()), tall)
	_painting.mesh = quad
	var art := _shader(BACKDROP)
	art.set_shader_parameter("art", PAINTING)
	art.render_priority = -10
	_painting.material_override = art
	add_child(_painting)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(34.0, 20.0)
	plane.subdivide_width = 60 if _low else 130
	plane.subdivide_depth = 36 if _low else 80
	ground.mesh = plane
	var snow := _shader(SNOW)
	snow.set_shader_parameter("rich", not _low)
	ground.material_override = snow
	ground.position.z = -3.5
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)

	# Banks of mist between the champions and the valley, and a thin veil in front of their feet.
	for spec: Array in [
		[Vector3(0.0, 0.9, -8.5), Vector2(30.0, 4.6), 0.58, 0.010, 0.1],
		[Vector3(0.0, 0.45, -4.6), Vector2(20.0, 2.4), 0.55, 0.016, 0.5],
		[Vector3(0.0, 0.14, 1.7), Vector2(11.0, 0.95), 0.40, 0.024, 0.8],
	]:
		var bank := MeshInstance3D.new()
		var card := QuadMesh.new()
		card.size = spec[1]
		bank.mesh = card
		var look := _shader(MIST)
		look.set_shader_parameter("alpha", spec[2])
		look.set_shader_parameter("speed", spec[3])
		look.set_shader_parameter("seed", spec[4])
		bank.material_override = look
		bank.position = spec[0]
		add_child(bank)


func _build_snowfall() -> void:
	for spec: Array in [[110 if _low else 300, 0.028, Vector3(0.0, 3.0, -1.0), Vector3(7.0, 3.2, 5.5), 0.85], [10 if _low else 26, 0.10, Vector3(0.0, 2.2, 4.2), Vector3(3.2, 1.8, 1.0), 0.32]]:
		var snow := GPUParticles3D.new()
		snow.amount = spec[0]
		snow.lifetime = 7.0
		snow.preprocess = 7.0
		snow.position = spec[2]
		snow.visibility_aabb = AABB(Vector3(-14, -8, -10), Vector3(28, 16, 20))
		var motion := ParticleProcessMaterial.new()
		motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		motion.emission_box_extents = spec[3]
		motion.direction = Vector3(-1.0, -0.55, 0.12)
		motion.spread = 16.0
		motion.gravity = Vector3.ZERO
		motion.initial_velocity_min = 0.35
		motion.initial_velocity_max = 1.05
		motion.scale_min = 0.45
		motion.scale_max = 1.25
		if not _low:
			motion.turbulence_enabled = true
			motion.turbulence_noise_strength = 0.6
			motion.turbulence_noise_scale = 2.4
			motion.turbulence_influence_min = 0.03
			motion.turbulence_influence_max = 0.10
		snow.process_material = motion
		var flake := QuadMesh.new()
		flake.size = Vector2.ONE * float(spec[1])
		var look := StandardMaterial3D.new()
		look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		look.albedo_color = Color(0.92, 0.97, 1.0, spec[4])
		look.albedo_texture = UI.soft_dot()
		flake.material = look
		snow.draw_pass_1 = flake
		add_child(snow)


# --- Champions --------------------------------------------------------------------------------

func _spawn(id: StringName, at: Vector3, turn: float) -> RiggedChampionModel:
	var holder := Node3D.new()
	add_child(holder)
	holder.position = at
	holder.rotation.y = PI + turn
	var model := ChampionDB.get_champion(id).model_scene.instantiate() as RiggedChampionModel
	model.look = Settings.look_of(id)
	holder.add_child(model)
	# Soft shade where the feet press the snow.
	var press := MeshInstance3D.new()
	var spot := PlaneMesh.new()
	spot.size = Vector2.ONE * (3.1 if id == &"rogo" else 2.2)
	press.mesh = spot
	press.position.y = 0.015
	press.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_color = Color(0.02, 0.06, 0.20, 0.72)
	shade.albedo_texture = UI.soft_dot()
	press.material_override = shade
	holder.add_child(press)
	_models[id] = model
	return model


## The whole team, with `hero` in front. The biggest one stands at the back.
func show_team(hero: StringName) -> void:
	var others: Array = ChampionDB.IDS.filter(func(id: StringName) -> bool: return id != hero and id != &"rogo")
	if hero != &"rogo":
		others.append(&"rogo")
	others.push_front(hero)
	for i: int in range(mini(others.size(), PLACES.size())):
		_spawn(others[i], PLACES[i][0], PLACES[i][1])


## One champion alone in the middle; the one before leaves in a flash of snow.
func show_champion(id: StringName) -> void:
	if _models.has(id) and _models.size() == 1 and (_models[id] as RiggedChampionModel).look == Settings.look_of(id):
		return
	for other: Variant in _models.keys():
		(_models[other] as Node3D).get_parent().queue_free()
	_models.clear()
	if ChampionDB.get_champion(id) == null:
		return
	var model := _spawn(id, Vector3.ZERO, 0.22)
	_room_goal = clampf(UI.model_height(model) / 2.55, 1.0, 1.3)
	var holder := model.get_parent() as Node3D
	holder.scale = Vector3.ONE * 0.86
	var tween := holder.create_tween().set_parallel()
	tween.tween_property(holder, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(holder, "rotation:y", PI + 0.22, 0.6).from(PI + 0.9).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_accent, "light_color", ChampionDB.get_champion(id).color.lerp(Color.WHITE, 0.15), 0.6)
	_accent.light_energy = 2.2
	Fx.snow_puff(self, Vector3(0.0, 0.2, 0.0), 26, 2.6, 0.9)
	_next_gesture = 0.35


func hero_model(id: StringName) -> RiggedChampionModel:
	return _models.get(id)


## A champion shows one of its moves.
func gesture(id: StringName) -> void:
	var model := _models.get(id) as RiggedChampionModel
	if model == null or model.anim == null:
		return
	if randf() < 0.5:
		model.dance(4.6)
	else:
		model.trigger_ability(ChampionDB.get_champion(id).abilities[3])


## The champion under the mouse, or an empty name.
func champion_at(mouse: Vector2) -> StringName:
	var best: StringName = &""
	var closest: float = INF
	for id: Variant in _models:
		var at: Vector3 = (_models[id] as Node3D).global_position
		var feet: Vector2 = camera.unproject_position(at)
		var head: Vector2 = camera.unproject_position(at + Vector3(0.0, 2.2, 0.0))
		var tall: float = feet.y - head.y
		if mouse.y > head.y and mouse.y < feet.y + 8.0 and absf(mouse.x - feet.x) < tall * 0.30 and -at.z < closest:
			closest = -at.z
			best = id
	return best


# --- Camera -----------------------------------------------------------------------------------

## Moves the view. `seconds` 0 jumps there at once.
func view(eye: Vector3, focus: Vector3, seconds: float = 0.0) -> void:
	_eye_goal = eye
	_focus_goal = focus
	_glide = maxf(seconds, 0.001)
	if seconds <= 0.0:
		_eye = eye
		_focus = focus
		_place_camera(1.0)


func _place_camera(weight: float) -> void:
	_eye = _eye.lerp(_eye_goal, weight)
	_focus = _focus.lerp(_focus_goal, weight)
	_room = lerpf(_room, _room_goal, weight)
	var drift := Vector3(sin(_time * 0.21) * 0.07, sin(_time * 0.33) * 0.03, 0.0)
	camera.position = _eye * _room + drift + Vector3(_look.x * 0.22, -_look.y * 0.09, 0.0)
	camera.look_at(_focus * _room + Vector3(_look.x * 0.05, 0.0, 0.0))
	# The painting stays square to the camera and slides a little against it, like something far away.
	_painting.global_transform = camera.global_transform.translated_local(
			Vector3(painting_shift.x - _look.x * 0.75 - drift.x * 6.0, painting_shift.y + _look.y * 0.35, -BACKDROP_DISTANCE))


func _process(delta: float) -> void:
	_time += delta
	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var mouse: Vector2 = (get_viewport().get_mouse_position() / view_size * 2.0 - Vector2.ONE).clampf(-1.0, 1.0)
	_look = _look.lerp(mouse, 1.0 - exp(-delta * 2.6))
	_place_camera(1.0 - exp(-delta * 3.2 / _glide))
	_next_gesture -= delta
	if _next_gesture <= 0.0 and not _models.is_empty():
		_next_gesture = randf_range(4.0, 8.0)
		gesture(_models.keys().pick_random())
