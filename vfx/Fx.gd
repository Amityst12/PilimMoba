class_name Fx
extends RefCounted
## Client-side visual effect helpers (particles, decals, lights, floating text).
## All effects are cosmetic and self-freeing. Never used for gameplay logic.

const SHAPE_RING: int = 0
const SHAPE_DISC: int = 1
const SHAPE_RECT: int = 2
const SHAPE_SKILLSHOT: int = 3

## Markers that only the local player sees (assets/shaders/aim_marker.gdshader).
const MARK_RANGE: int = 0
const MARK_CIRCLE: int = 1
const MARK_LINE: int = 2
const MARK_SELF: int = 3
const MARK_UNIT: int = 4
const MARK_TOWER: int = 5
const MARK_CLICK: int = 6
const MARK_MARGIN: float = 0.5
const DECAL_HEIGHT: float = 0.04
const PRINT_COUNT: int = 160

static var _decal_shader: Shader
static var _materials: Dictionary = {}
static var _sphere_mesh: SphereMesh
static var _quad_mesh: QuadMesh
## Kept loaded for the whole match: reloading a shader between two effects would stall a frame.
const FX_SHADERS: Dictionary = {
	"fx_slash": preload("res://assets/shaders/fx_slash.gdshader"),
	"fx_flash": preload("res://assets/shaders/fx_flash.gdshader"),
	"fx_comet": preload("res://assets/shaders/fx_comet.gdshader"),
	"fx_pillar": preload("res://assets/shaders/fx_pillar.gdshader"),
}

static var _soft_texture: GradientTexture2D
static var _shrink: Curve
static var _slash_mesh: PlaneMesh
static var _slash_side: float = 1.0
static var _prints: MultiMeshInstance3D
static var _next_print: int = 0


## A test without a window wants the effects all the same, to count them.
static var pretend: bool = false


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless" and not pretend


static func decal_shader() -> Shader:
	if _decal_shader == null:
		_decal_shader = load("res://assets/shaders/ground_decal.gdshader") as Shader
	return _decal_shader


## Horizontal circular decal (ring or disc) centered on the parent.
static func ground_decal(parent: Node, radius: float, shape: int, color: Color) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 2.0)
	mesh_instance.mesh = plane
	mesh_instance.position.y = DECAL_HEIGHT
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = decal_shader()
	material.set_shader_parameter("color", color)
	material.set_shader_parameter("shape", shape)
	material.set_shader_parameter("edge_width", clampf(0.12 / maxf(radius, 0.1), 0.01, 0.4))
	material.set_shader_parameter("size", Vector2.ONE * radius)
	material.set_shader_parameter("noise_tex", ModelLib.NOISE)
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)
	return mesh_instance


## Fan-shaped decal that opens from the parent origin along local -Z.
static func ground_fan(parent: Node, radius: float, degrees: float, color: Color) -> MeshInstance3D:
	var node: MeshInstance3D = ground_decal(parent, radius, SHAPE_DISC, color)
	(node.material_override as ShaderMaterial).set_shader_parameter("cone", deg_to_rad(degrees) * 0.5)
	return node


## Rectangle decal starting at the parent origin and extending along local -Z.
static func ground_rect(parent: Node, width: float, length: float, color: Color, shape: int = SHAPE_RECT) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)
	mesh_instance.mesh = plane
	mesh_instance.position = Vector3(0.0, DECAL_HEIGHT, -length * 0.5)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = decal_shader()
	material.set_shader_parameter("color", color)
	material.set_shader_parameter("shape", shape)
	material.set_shader_parameter("edge_width", clampf(0.16 / maxf(width * 0.5, 0.1), 0.02, 0.5))
	material.set_shader_parameter("end_width", clampf(0.16 / maxf(length, 0.1), 0.002, 0.2))
	material.set_shader_parameter("size", Vector2(width, length))
	material.set_shader_parameter("noise_tex", ModelLib.NOISE)
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)
	return mesh_instance


## A marker for the local player. size_marker() gives it its real size.
static func marker(parent: Node, shape: int, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	node.mesh = plane
	node.position.y = DECAL_HEIGHT
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/aim_marker.gdshader")
	material.set_shader_parameter("noise_tex", ModelLib.NOISE)
	material.set_shader_parameter("shape", shape)
	material.set_shader_parameter("color", color)
	material.set_shader_parameter("margin", MARK_MARGIN)
	material.set_shader_parameter("progress", 0.0)
	material.set_shader_parameter("alarm", 0.0)
	node.material_override = material
	node.set_meta(&"shape", shape)
	parent.add_child(node)
	return node


## `size` in metres: the radius twice for circles, width and length for lines.
static func size_marker(node: MeshInstance3D, size: Vector2) -> void:
	if int(node.get_meta(&"shape")) == MARK_LINE:
		node.scale = Vector3(size.x + MARK_MARGIN * 2.0, 1.0, size.y + MARK_MARGIN)
		node.position.z = -(size.y + MARK_MARGIN) * 0.5
	else:
		node.scale = Vector3((size.x + MARK_MARGIN) * 2.0, 1.0, (size.x + MARK_MARGIN) * 2.0)
	(node.material_override as ShaderMaterial).set_shader_parameter("size", size)


static func glow_material(color: Color, additive: bool = true) -> StandardMaterial3D:
	var key: String = "%s_%s" % [color.to_html(true), additive]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		material.disable_fog = true  # Fog on something that adds light draws the outline of its square.
	material.albedo_color = color
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_materials[key] = material
	return material


static func emissive_material(color: Color, energy: float = 2.5) -> StandardMaterial3D:
	var key: String = "emissive_%s_%.2f" % [color.to_html(false), energy]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	_materials[key] = material
	return material


static func sphere_mesh() -> SphereMesh:
	if _sphere_mesh == null:
		_sphere_mesh = SphereMesh.new()
		_sphere_mesh.radius = 0.5
		_sphere_mesh.height = 1.0
		_sphere_mesh.radial_segments = 12
		_sphere_mesh.rings = 6
	return _sphere_mesh


static func _auto_free(node: Node, lifetime: float) -> void:
	if node.is_inside_tree():
		node.get_tree().create_timer(lifetime, false).timeout.connect(node.queue_free)


## Streak-shaped spark, soft round mote (upwards effects) or snow puff, shared by every burst.
static func _spark_mesh(color: Color, size: float, soft: bool) -> Mesh:
	var key: String = "spark_%s_%.2f_%s" % [color.to_html(false), size, soft]
	if _materials.has(key):
		return _materials[key]
	var mesh: PrimitiveMesh
	if soft:
		var quad := QuadMesh.new()
		quad.size = Vector2(size, size) * 3.0
		quad.material = soft_material(Color(color.r * 1.5, color.g * 1.5, color.b * 1.5, 0.9), true)
		mesh = quad
	else:
		var sphere := SphereMesh.new()
		sphere.radius = size * 0.28
		sphere.height = size * 3.6
		sphere.radial_segments = 4
		sphere.rings = 2
		sphere.material = glow_material(Color(color.r * 1.8 + 0.15, color.g * 1.8 + 0.15, color.b * 1.8 + 0.15, 1.0))
		mesh = sphere
	_materials[key] = mesh
	return mesh


## Camera-facing particle material with a soft round texture.
static func soft_material(color: Color, additive: bool) -> StandardMaterial3D:
	var key: String = "soft_%s_%s" % [color.to_html(true), additive]
	if _materials.has(key):
		return _materials[key]
	if _soft_texture == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
		_soft_texture = GradientTexture2D.new()
		_soft_texture.gradient = gradient
		_soft_texture.width = 48
		_soft_texture.height = 48
		_soft_texture.fill = GradientTexture2D.FILL_RADIAL
		_soft_texture.fill_from = Vector2(0.5, 0.5)
		_soft_texture.fill_to = Vector2(1.0, 0.5)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	material.disable_fog = additive
	material.albedo_color = color
	material.albedo_texture = _soft_texture
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.billboard_keep_scale = true
	_materials[key] = material
	return material


## One-shot particle burst: streaking sparks, or soft motes when they float upwards (gravity > 0).
static func burst(parent: Node, pos: Vector3, color: Color, amount: int = 16, speed: float = 4.0,
		lifetime: float = 0.45, size: float = 0.15, gravity: float = -4.0) -> void:
	if parent == null or is_headless():
		return
	var soft: bool = gravity > 0.0
	var particles := _particles(amount, speed, lifetime, gravity)
	particles.particle_flag_align_y = not soft
	particles.mesh = _spark_mesh(color, size, soft)
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	_auto_free(particles, lifetime + 0.2)


static func _particles(amount: int, speed: float, lifetime: float, gravity: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	# New particles start on their own as soon as they are in the tree, which is before they stand in their place: they
	# would all burst in the middle of the map. Whoever makes them starts them.
	particles.emitting = false
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.amount = maxi(1, amount)
	particles.lifetime = lifetime
	particles.direction = Vector3.UP
	particles.spread = 180.0
	particles.initial_velocity_min = speed * 0.4
	particles.initial_velocity_max = speed * 1.15
	particles.gravity = Vector3(0.0, gravity, 0.0)
	particles.damping_min = 2.0
	particles.damping_max = 4.0
	particles.scale_amount_min = 0.5
	particles.scale_amount_max = 1.0
	if _shrink == null:
		_shrink = Curve.new()
		_shrink.add_point(Vector2(0.0, 1.0))
		_shrink.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = _shrink
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles


## Powder snow kicked up from the bridge.
static func snow_puff(parent: Node, pos: Vector3, amount: int = 8, speed: float = 1.6, size: float = 0.5) -> void:
	if parent == null or is_headless():
		return
	var particles := _particles(amount, speed, 0.65, 0.5)
	particles.spread = 80.0
	var key: String = "puff_%.2f" % size
	if not _materials.has(key):
		var quad := QuadMesh.new()
		quad.size = Vector2(size, size)
		quad.material = soft_material(Color(0.72, 0.80, 0.94, 0.42), false)
		_materials[key] = quad
	particles.mesh = _materials[key]
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	_auto_free(particles, 0.9)


## Print pressed into the snow. The last ones are kept in one pool, so long walks cost nothing.
static func footprint(parent: Node, pos: Vector3, yaw: float) -> void:
	if parent == null or is_headless():
		return
	if _prints == null or not is_instance_valid(_prints) or _prints.get_parent() != parent:
		_prints = MultiMeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.24, 0.44)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_texture = soft_material(Color.WHITE, false).albedo_texture
		material.albedo_color = Color(0.05, 0.09, 0.17, 0.55)
		plane.material = material
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = plane
		multi.instance_count = PRINT_COUNT
		for i: int in range(PRINT_COUNT):
			multi.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0.0, -5.0, 0.0)))
		_prints.multimesh = multi
		_prints.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_prints.custom_aabb = AABB(Vector3(-90.0, -1.0, -40.0), Vector3(180.0, 2.0, 80.0))
		parent.add_child(_prints)
	_prints.multimesh.set_instance_transform(_next_print, Transform3D(Basis(Vector3.UP, yaw), Vector3(pos.x, DECAL_HEIGHT - 0.01, pos.z)))
	_next_print = (_next_print + 1) % PRINT_COUNT


## Tumbling chunks of ice or stone.
static func shards(parent: Node, pos: Vector3, color: Color, amount: int, speed: float, size: float = 0.16) -> void:
	if parent == null or is_headless():
		return
	var particles := _particles(amount, speed, 0.8, -14.0)
	particles.direction = Vector3.UP
	particles.spread = 62.0
	particles.angular_velocity_min = -400.0
	particles.angular_velocity_max = 400.0
	particles.angle_max = 360.0
	particles.particle_flag_rotate_y = true  # Without it solid pieces do not turn, and look like one block.
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = size * 2.0
	var key: String = "shard_%s_%.2f" % [color.to_html(false), size]
	if not _materials.has(key):
		var prism := PrismMesh.new()
		prism.size = Vector3(size, size * 1.7, size * 0.7)
		prism.material = emissive_material(color, 0.7)
		_materials[key] = prism
	particles.mesh = _materials[key]
	parent.add_child(particles)
	particles.global_position = pos
	particles.emitting = true
	_auto_free(particles, 1.0)


## Shows a quad or mesh with one of the fx_*.gdshader effects and animates its `progress` from 0 to 1.
static func _timed(parent: Node, mesh: Mesh, shader_name: String, color: Color, duration: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material: ShaderMaterial = fx_material(shader_name, color)
	node.material_override = material
	parent.add_child(node)
	var tween: Tween = node.create_tween()
	tween.tween_method(func(v: float) -> void: material.set_shader_parameter("progress", v), 0.0, 1.0, duration)
	tween.tween_callback(node.queue_free)
	return node


static func fx_material(shader_name: String, color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = FX_SHADERS[shader_name]
	material.set_shader_parameter("tint", color)
	if shader_name in ["fx_comet", "fx_pillar"]:
		material.set_shader_parameter("noise_tex", ModelLib.NOISE)
	return material


## Star-shaped pop at the point of a hit.
static func star(parent: Node, pos: Vector3, color: Color, size: float = 1.6, duration: float = 0.22) -> void:
	if parent == null or is_headless():
		return
	if _quad_mesh == null:
		_quad_mesh = QuadMesh.new()
		_quad_mesh.size = Vector2(1.0, 1.0)
	var node := _timed(parent, _quad_mesh, "fx_flash", color, duration)
	(node.material_override as ShaderMaterial).set_shader_parameter("spin", randf() * TAU)
	node.global_position = pos
	node.scale = Vector3.ONE * size


static func flash_light(parent: Node, pos: Vector3, color: Color, energy: float = 4.0, light_range: float = 6.0,
		duration: float = 0.35) -> void:
	if parent == null or is_headless() or Settings.effective_quality() == Settings.Quality.LOW:
		return  # Short-lived lights are the most expensive part of an effect on integrated graphics.
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	parent.add_child(light)
	light.global_position = pos + Vector3(0.0, 1.2, 0.0)
	var tween: Tween = light.create_tween()
	tween.tween_property(light, "light_energy", 0.0, duration)
	tween.tween_callback(light.queue_free)


## Red on the ground means an enemy. The zone of a friend with a red ability glows gold instead.
static func friendly(tint: Color) -> Color:
	return Color(1.0, 0.76, 0.30, tint.a) if tint.r > 0.75 and tint.g < 0.55 and tint.b < 0.5 else tint


## Expanding ground ring + particles + light flash.
static func shockwave(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	if parent == null or is_headless():
		return
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = Vector3(pos.x, 0.0, pos.z)
	var ring: MeshInstance3D = ground_decal(holder, radius, SHAPE_RING, Color(color.lightened(0.3), 1.0))
	var material: ShaderMaterial = ring.material_override
	material.set_shader_parameter("edge_width", 0.18 * minf(1.0, 3.4 / radius))
	ring.scale = Vector3(0.3, 1.0, 0.3)
	var filled: float = 0.6 * minf(1.0, 2.6 / radius) if radius < 8.0 else 0.0  # A wide one stays a wave and does not cover the fight.
	var disc: MeshInstance3D = ground_decal(holder, radius, SHAPE_DISC, Color(color, filled))
	var disc_material: ShaderMaterial = disc.material_override
	disc_material.set_shader_parameter("fill_alpha", 0.55)
	var tween: Tween = holder.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(1.05, 1.0, 1.05), 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(a: float) -> void: material.set_shader_parameter("color", Color(color.lightened(0.3), a)), 1.0, 0.0, 0.45)
	tween.tween_method(func(a: float) -> void: disc_material.set_shader_parameter("color", Color(color, a)), filled, 0.0, 0.35)
	tween.chain().tween_callback(holder.queue_free)
	var center := Vector3(pos.x, 0.3, pos.z)
	burst(parent, center, color, int(10 + radius * 6.0), 4.0 + radius * 1.8, 0.5, 0.14, -6.0)
	star(parent, center + Vector3(0.0, 0.4, 0.0), color, minf(1.4 + radius * 1.1, 4.6), 0.28)
	shards(parent, center, color.lerp(Color(0.75, 0.92, 1.0), 0.6), int(5 + radius * 3.0), 4.5 + radius * 0.9, 0.12 + radius * 0.02)
	snow_puff(parent, center, int(5 + radius * 3.0), 1.5 + radius, 0.5 + radius * 0.14)
	flash_light(parent, pos, color, 5.0, radius * 2.5, 0.35)


static func arrow_rain(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	if parent == null or is_headless():
		return
	for i: int in range(10):
		var streak := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.06, 1.4, 0.06)
		streak.mesh = box
		streak.material_override = glow_material(Color(color.r * 1.8, color.g * 1.8, color.b * 1.8, 0.9))
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(streak)
		var angle: float = randf() * TAU
		var dist: float = sqrt(randf()) * radius * 0.9
		var ground := Vector3(pos.x + cos(angle) * dist, 0.0, pos.z + sin(angle) * dist)
		streak.global_position = ground + Vector3(0.6, 7.0, 0.3)
		streak.rotation = Vector3(0.0, 0.0, -0.08)
		var delay: float = randf() * 0.2
		var tween: Tween = streak.create_tween()
		tween.tween_interval(delay)
		tween.tween_property(streak, "global_position", ground + Vector3(0.0, 0.5, 0.0), 0.16)
		tween.tween_callback(func() -> void: burst(parent, ground + Vector3(0.0, 0.2, 0.0), color, 5, 2.5, 0.3, 0.08, -8.0))
		tween.tween_callback(streak.queue_free)
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = Vector3(pos.x, 0.0, pos.z)
	var disc: MeshInstance3D = ground_decal(holder, radius, SHAPE_DISC, Color(color, 0.5))
	var disc_material: ShaderMaterial = disc.material_override
	disc_material.set_shader_parameter("fill_alpha", 0.35)
	var fade: Tween = holder.create_tween()
	fade.tween_method(func(a: float) -> void: disc_material.set_shader_parameter("color", Color(color, a)), 0.5, 0.0, 0.4)
	fade.tween_callback(holder.queue_free)


## Vertical light column (blink, respawn, recall arrival).
static func pillar(parent: Node, pos: Vector3, color: Color, height: float = 4.0, duration: float = 0.5) -> void:
	if parent == null or is_headless():
		return
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.75
	cylinder.bottom_radius = 0.95
	cylinder.height = height
	cylinder.radial_segments = 24
	cylinder.cap_top = false
	cylinder.cap_bottom = false
	var column := _timed(parent, cylinder, "fx_pillar", color, duration * 1.3)
	column.global_position = pos + Vector3(0.0, height * 0.5, 0.0)
	var tween: Tween = column.create_tween()
	tween.tween_property(column, "scale", Vector3(0.45, 1.25, 0.45), duration * 1.3).set_ease(Tween.EASE_IN)
	burst(parent, pos + Vector3(0.0, 0.8, 0.0), color, 18, 3.5, 0.7, 0.1, 3.0)


## Floating combat text (damage numbers, gold, level up).
static func floating_text(parent: Node, pos: Vector3, text: String, color: Color, font_size: int = 40,
		rise: float = 1.6, duration: float = 0.9) -> void:
	if parent == null or is_headless():
		return
	if is_instance_valid(OverheadOverlay.current):
		OverheadOverlay.current.spawn_combat_text(pos, text, color, font_size / 40.0)
		return
	var label := Label3D.new()
	label.text = text
	label.font_size = font_size
	label.outline_size = 10
	label.modulate = color
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = 0.0065
	label.render_priority = 10
	label.outline_render_priority = 9
	parent.add_child(label)
	var jitter := Vector3(randf_range(-0.35, 0.35), 0.0, randf_range(-0.2, 0.2))
	label.global_position = pos + jitter
	label.scale = Vector3.ONE * 0.6
	var tween: Tween = label.create_tween().set_parallel(true)
	tween.tween_property(label, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "global_position", label.global_position + Vector3(0.0, rise, 0.0), duration) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, duration * 0.4).set_delay(duration * 0.6)
	tween.tween_property(label, "outline_modulate:a", 0.0, duration * 0.4).set_delay(duration * 0.6)
	tween.chain().tween_callback(label.queue_free)


static func click_marker(parent: Node, pos: Vector3, color: Color) -> void:
	if parent == null or is_headless():
		return
	var node: MeshInstance3D = marker(parent, MARK_CLICK, color)
	size_marker(node, Vector2.ONE * 0.95)
	node.global_position = Vector3(pos.x, DECAL_HEIGHT, pos.z)
	var tween: Tween = node.create_tween()
	tween.tween_property(node.material_override, "shader_parameter/progress", 1.0, 0.5)
	tween.tween_callback(node.queue_free)
	burst(parent, Vector3(pos.x, 0.15, pos.z), color, 5, 2.4, 0.35, 0.06)


static func ping_marker(parent: Node, pos: Vector3, type: int, color: Color) -> void:
	if parent == null or is_headless():
		return
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.global_position = Vector3(pos.x, 0.0, pos.z)

	# Expanding ground ring
	var ring: MeshInstance3D = ground_decal(holder, 1.5, SHAPE_RING, color)
	var material: ShaderMaterial = ring.material_override
	material.set_shader_parameter("edge_width", 0.12)
	ring.scale = Vector3(0.2, 1.0, 0.2)

	# Vertical beacon pillar
	var column := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.08
	cylinder.bottom_radius = 0.35
	cylinder.height = 3.2
	column.mesh = cylinder
	var col_mat := glow_material(Color(color, 0.75))
	column.material_override = col_mat
	holder.add_child(column)
	column.position = Vector3(0.0, 1.6, 0.0)

	# Floating billboard text label
	var label := Label3D.new()
	label.text = GameConst.ping_label(type).to_upper()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color
	label.outline_modulate = Color(0.05, 0.05, 0.08, 0.95)
	label.outline_size = 12
	label.font_size = 34
	label.pixel_size = 0.009
	label.position = Vector3(0.0, 3.0, 0.0)
	holder.add_child(label)
	var sign := Sprite3D.new()
	sign.texture = GameConst.ping_sign(type)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.no_depth_test = true
	sign.pixel_size = 0.0105
	sign.modulate = color.lightened(0.15)
	sign.position = Vector3(0.0, 3.9, 0.0)
	sign.scale = Vector3.ONE * 0.2
	holder.add_child(sign)

	var tween: Tween = holder.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(1.3, 1.0, 1.3), 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(column, "scale", Vector3(0.25, 1.2, 0.25), 2.2).set_trans(Tween.TRANS_SINE)
	tween.tween_property(label, "position:y", 3.4, 2.2).set_trans(Tween.TRANS_SINE)
	tween.tween_property(sign, "position:y", 4.3, 2.2).set_trans(Tween.TRANS_SINE)
	tween.tween_property(sign, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(sign, "modulate:a", 0.0, 0.6).set_delay(1.6)
	tween.tween_method(func(a: float) -> void: material.set_shader_parameter("color", Color(color, a)), 1.0, 0.0, 0.6).set_delay(1.6)
	tween.tween_property(col_mat, "albedo_color:a", 0.0, 0.6).set_delay(1.6)
	tween.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(1.6)
	tween.chain().tween_callback(holder.queue_free)

	flash_light(parent, pos, color, 4.0, 6.0, 0.4)


## Melee slash: a bright crescent that sweeps in front of the attacker, alternating sides.
static func melee_slash(parent: Node, pos: Vector3, dir: Vector3, color: Color) -> void:
	if parent == null or is_headless():
		return
	if _slash_mesh == null:
		_slash_mesh = PlaneMesh.new()
		_slash_mesh.size = Vector2(3.8, 3.8)
	var node := _timed(parent, _slash_mesh, "fx_slash", color.lightened(0.15), 0.26)
	_slash_side = -_slash_side
	(node.material_override as ShaderMaterial).set_shader_parameter("side", _slash_side)
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() > 0.001:
		node.basis = Basis.looking_at(flat.normalized(), Vector3.UP) * Basis(Vector3.BACK, 0.30 * _slash_side)
		node.global_position = pos - flat.normalized() * 1.0
	else:
		node.global_position = pos


## Thin ring that opens on the ground.
static func _ring(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	var ring: MeshInstance3D = ground_decal(parent, radius, SHAPE_RING, color.lightened(0.2))
	ring.global_position = Vector3(pos.x, DECAL_HEIGHT, pos.z)
	ring.scale = Vector3(0.25, 1.0, 0.25)
	var material: ShaderMaterial = ring.material_override
	var tween: Tween = ring.create_tween().set_parallel(true)
	tween.tween_property(ring, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(a: float) -> void: material.set_shader_parameter("color", Color(color.lightened(0.2), a)), 1.0, 0.0, 0.55)
	tween.chain().tween_callback(ring.queue_free)


## Dispatches a named effect (used by Game._rpc_fx).
static func play(kind: String, parent: Node, pos: Vector3, params: Dictionary) -> void:
	if parent == null or is_headless():
		return
	var color: Color = params.get("color", Color.WHITE)
	match kind:
		"hit":
			star(parent, pos, color, 1.7)
			burst(parent, pos, color, 10, 6.0, 0.3, 0.12)
			flash_light(parent, pos, color, 2.5, 3.5, 0.2)
		"slash":
			melee_slash(parent, pos, params.get("dir", Vector3.FORWARD), color)
			star(parent, pos + (params.get("dir", Vector3.ZERO) as Vector3) * 0.4, color.lightened(0.3), 1.5, 0.18)
			burst(parent, pos, color, 9, 6.5, 0.25, 0.1)
			flash_light(parent, pos, color, 2.5, 3.5, 0.18)
		"impact":
			shockwave(parent, pos, float(params.get("radius", 1.5)), color)
		"blink":
			pillar(parent, pos, color, 3.5, 0.45)
			flash_light(parent, pos, color, 4.0, 5.0, 0.35)
		"dash":
			snow_puff(parent, pos + Vector3(0.0, 0.3, 0.0), 16, 3.0, 0.7)
			burst(parent, pos + Vector3(0.0, 0.5, 0.0), color, 10, 5.0, 0.35, 0.12)
		"buff":
			_ring(parent, pos, 1.5, color)
			burst(parent, pos + Vector3(0.0, 0.5, 0.0), color, 22, 3.0, 0.8, 0.1, 5.0)
			flash_light(parent, pos, color, 3.0, 4.0, 0.4)
		"levelup":
			pillar(parent, pos, GameConst.COLOR_GOLD, 5.0, 0.8)
			_ring(parent, pos, 2.4, GameConst.COLOR_GOLD)
			burst(parent, pos + Vector3(0.0, 1.0, 0.0), GameConst.COLOR_GOLD, 30, 4.0, 1.0, 0.1, 3.0)
		"explosion":
			shockwave(parent, pos, float(params.get("radius", 5.0)), color)
			star(parent, pos + Vector3(0.0, 2.5, 0.0), Color(1.0, 0.75, 0.4), 11.0, 0.45)
			burst(parent, pos + Vector3(0.0, 2.0, 0.0), Color(1.0, 0.6, 0.25), 60, 13.0, 1.0, 0.26, -9.0)
			shards(parent, pos + Vector3(0.0, 1.5, 0.0), Color(0.42, 0.47, 0.56), 34, 13.0, 0.42)
			snow_puff(parent, pos + Vector3(0.0, 0.8, 0.0), 26, 6.0, 2.4)
			flash_light(parent, pos, Color(1.0, 0.7, 0.3), 12.0, 18.0, 0.9)
		"collapse":
			# A base coming apart, made to be watched in slow motion: rubble, crystal and sparks, and nothing that burns white.
			var reach: float = float(params.get("radius", 5.0))
			_ring(parent, pos, reach, color)
			burst(parent, pos + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.55, 0.22), int(16.0 + reach * 5.0), 6.0 + reach, 1.0, 0.16, -9.0)
			shards(parent, pos + Vector3(0.0, 1.5, 0.0), Color(0.42, 0.47, 0.56), int(10.0 + reach * 4.0), 6.0 + reach, 0.30 + reach * 0.03)
			shards(parent, pos + Vector3(0.0, 2.6, 0.0), color.lightened(0.25), int(8.0 + reach * 4.0), 7.0 + reach, 0.24 + reach * 0.03)
			snow_puff(parent, pos + Vector3(0.0, 0.8, 0.0), int(8.0 + reach * 2.0), 3.0 + reach * 0.4, 1.2 + reach * 0.12)
			flash_light(parent, pos + Vector3(0.0, 2.0, 0.0), color.lerp(Color(1.0, 0.7, 0.3), 0.5), 3.0, 9.0 + reach, 0.5)
		"death":
			var big: bool = bool(params.get("champion", false))
			snow_puff(parent, pos + Vector3(0.0, 0.4, 0.0), 16 if big else 7, 2.2, 0.8 if big else 0.5)
			burst(parent, pos + Vector3(0.0, 0.8, 0.0), color, 26 if big else 9, 2.2, 1.2 if big else 0.8, 0.12, 2.6)
			if big:
				pillar(parent, pos, color, 6.0, 0.9)
				_ring(parent, pos, 2.6, color)
		"heal":
			_ring(parent, pos, 1.3, color)
			burst(parent, pos + Vector3(0.0, 0.4, 0.0), color, 18, 2.2, 0.9, 0.11, 3.5)
		"promote":  # An elephant of the lane is made something better.
			pillar(parent, pos, GameConst.COLOR_GOLD, 4.0, 0.6)
			_ring(parent, pos, 1.9, GameConst.COLOR_GOLD)
			star(parent, pos + Vector3(0.0, 1.5, 0.0), color.lightened(0.3), 4.2, 0.35)
			burst(parent, pos + Vector3(0.0, 0.8, 0.0), GameConst.COLOR_GOLD, 24, 4.0, 0.9, 0.12, 3.0)
			flash_light(parent, pos, color, 4.0, 5.0, 0.5)
		"sparkle":
			star(parent, pos, color, 1.0, 0.16)
		"heavy_blow":
			AbilityFx.heavy_blow(parent, pos, color)
		"stab":
			AbilityFx.stab(parent, pos, params.get("dir", Vector3.FORWARD), color, bool(params.get("close", false)))
		"round":
			var striker: Champion = Game.current.get_entity(int(params.get("who_id", 0))) as Champion if Game.current else null
			AbilityFx.round_blow(parent, pos, params.get("dir", Vector3.FORWARD), color, striker, bool(params.get("last", false)))
		"returned":
			AbilityFx.returned(parent, pos, color, bool(params.get("strong", false)))
		"ram":
			AbilityFx.ram(parent, pos, params.get("dir", Vector3.FORWARD), color)
		_:
			if not PerkFx.play(kind, parent, pos, params):
				burst(parent, pos, color)
