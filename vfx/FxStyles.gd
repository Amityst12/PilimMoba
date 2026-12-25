class_name FxStyles
extends RefCounted
## Visual presets for projectiles, keyed by style id (AbilityData.fx_style / attack styles).


static func build_projectile_visual(projectile: Node3D, style: String, tint: Color, team: int) -> void:
	if Fx.is_headless():
		return
	if PerkFx.build_projectile(projectile, style) or AbilityFx.build_projectile(projectile, style, tint):
		return
	var team_color: Color = GameConst.team_color(team)
	match style:
		"arcane_bolt":
			_orb(projectile, 0.34, tint, true, true)
		"piercing_arrow":
			_arrow(projectile, 1.5, tint, true, 0.09)
		"volley_arrow":
			_arrow(projectile, 0.9, tint, true, 0.06)
		"shield_throw":
			_disc(projectile, 0.55, tint)
		"caster_minion":
			_orb(projectile, 0.15, team_color.lightened(0.2), false, true)
		"tower_shot":
			_orb(projectile, 0.38, team_color.lightened(0.35), true, true)
		"arcanist_attack":
			_orb(projectile, 0.2, Color(0.7, 0.55, 1.0), false, true)
		"ranger_attack":
			_arrow(projectile, 0.8, Color(1.0, 0.9, 0.6), false, 0.05)
		"stephen_attack":
			_orb(projectile, 0.24, Color(1.0, 0.88, 0.35), true, true)
		"nissim_attack":
			_orb(projectile, 0.26, Color(0.35, 0.75, 1.0), true, true)
		"yakir_attack":
			_orb(projectile, 0.22, Color(0.25, 0.95, 0.45), true, true)
		"amit_attack":
			_spinning_blade(projectile, 0.28, Color(0.95, 0.35, 0.75))
		"basic_ranged":
			_orb(projectile, 0.22, team_color.lightened(0.3), true, true)
		_:
			_orb(projectile, 0.22, tint, false, true)


static func _orb(parent: Node3D, radius: float, color: Color, with_light: bool, _with_trail: bool) -> void:
	var core := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius * 0.72
	mesh.height = radius * 1.44
	mesh.radial_segments = 12
	mesh.rings = 6
	core.mesh = mesh
	core.material_override = Fx.emissive_material(color.lightened(0.45), 3.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(core)
	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * radius * 6.0
	halo.mesh = quad
	halo.material_override = Fx.soft_material(Color(color, 0.7), true)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(halo)
	_comet(parent, radius * 2.6, 1.0 + radius * 7.0, color)
	_trail(parent, color, radius * 0.45)
	if with_light and Settings.effective_quality() != Settings.Quality.LOW:
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 2.5
		light.omni_range = 4.5
		parent.add_child(light)


## Two crossed ribbons of light behind the projectile (it flies towards -Z). Their length is kept as "tail", so that a
## shot can start without one and grow it on the way.
static func _comet(parent: Node3D, width: float, length: float, color: Color) -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, length)
	plane.center_offset = Vector3(0.0, 0.0, length * 0.5 - width * 0.3)
	var material: ShaderMaterial = Fx.fx_material("fx_comet", color)
	for angle: float in [0.0, PI * 0.5]:
		var ribbon := MeshInstance3D.new()
		ribbon.mesh = plane
		ribbon.material_override = material
		ribbon.rotation.z = angle
		ribbon.set_meta(&"tail", length)
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(ribbon)


static func _arrow(parent: Node3D, length: float, color: Color, with_trail: bool, thickness: float) -> void:
	var shaft := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(thickness, thickness, length)
	shaft.mesh = box
	shaft.material_override = Fx.emissive_material(color, 3.0)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(shaft)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = thickness * 2.2
	head_mesh.height = thickness * 4.4
	head.mesh = head_mesh
	head.position = Vector3(0.0, 0.0, -length * 0.5)
	head.material_override = Fx.emissive_material(color.lightened(0.5), 6.0)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(head)
	_comet(parent, thickness * 5.0, length * (3.0 if with_trail else 1.8), color)
	if with_trail:
		_trail(parent, color, thickness)


static func _disc(parent: Node3D, radius: float, color: Color) -> void:
	var disc := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.12
	disc.mesh = mesh
	disc.material_override = Fx.emissive_material(color, 3.0)
	parent.add_child(disc)
	_comet(parent, radius * 1.8, 3.2, color)
	_trail(parent, color, 0.12)


static func _spinning_blade(parent: Node3D, radius: float, color: Color) -> void:
	var blade := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(radius * 2.2, 0.08, radius * 0.5)
	blade.mesh = mesh
	blade.material_override = Fx.emissive_material(color, 4.0)
	blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(blade)
	var tween := blade.create_tween().set_loops()
	tween.tween_property(blade, "rotation:y", TAU, 0.25).as_relative()
	_comet(parent, radius * 1.6, 2.2, color)
	_trail(parent, color, radius * 0.3)


static func _trail(parent: Node3D, color: Color, size: float) -> void:
	var particles := CPUParticles3D.new()
	particles.amount = 14
	particles.lifetime = 0.4
	particles.local_coords = false
	particles.gravity = Vector3(0.0, -1.0, 0.0)
	particles.direction = Vector3(0.0, 0.0, 1.0)
	particles.spread = 40.0
	particles.initial_velocity_min = 0.4
	particles.initial_velocity_max = 1.4
	particles.scale_amount_min = 0.4
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	particles.scale_amount_curve = curve
	particles.mesh = Fx._spark_mesh(color, maxf(size, 0.05), true)
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(particles)
