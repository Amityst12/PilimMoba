class_name AbilityFx
extends RefCounted
## The look of every ability, keyed by ability id. Purely cosmetic: each client plays it from replicated
## events (a cast, a ground area, a beam, a projectile). Props come from tools/blender/build_fx.py.
## Sizes follow the real hit areas, and enemies still see the red telegraph drawn by AreaEffect.

enum Ground { RUNE, CRACKS, LIQUID, SOUND }
enum Shell { BUBBLE, SPIRIT, WALL, FACETS }

const GROUND_SHADER: Shader = preload("res://assets/shaders/fx_ground.gdshader")
const SHELL_SHADER: Shader = preload("res://assets/shaders/fx_shell.gdshader")
const STATUS_LOOKS: Array[int] = [GameConst.FLAG_STUNNED, GameConst.FLAG_EMPOWERED, GameConst.FLAG_ROOTED, GameConst.FLAG_SLOWED, GameConst.FLAG_HASTED,
		GameConst.FLAG_BURNING, GameConst.FLAG_WEAKENED, GameConst.FLAG_STASIS, GameConst.FLAG_STEADY, GameConst.FLAG_BLEEDING, GameConst.FLAG_STRONG]
const STONE := Color(0.55, 0.62, 0.74)
const PRISM := Color(1.0, 0.62, 0.86)

static var _meshes: Dictionary = {}
static var _tinted: Dictionary = {}
static var _wall_mesh: CylinderMesh
static var _dome_mesh: SphereMesh


# --- Building blocks ------------------------------------------------------------------------------

## Particle counts are halved on integrated graphics.
static func amount(count: int) -> int:
	return maxi(1, count / 2) if Settings.effective_quality() == Settings.Quality.LOW else count


static func prop_mesh(prop_name: String) -> Mesh:
	if not _meshes.has(prop_name):
		var source: Mesh = ModelLib.mesh("fx", prop_name)
		var mesh: Mesh = source.duplicate() as Mesh
		for i: int in range(mesh.get_surface_count()):
			mesh.surface_set_material(i, ModelLib.character_material(source.get_meta("mat_%d" % i, "cloth")))
		_meshes[prop_name] = mesh
	return _meshes[prop_name]


static func shell_material(mode: Shell, color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHELL_SHADER
	material.set_shader_parameter("mode", mode)
	material.set_shader_parameter("tint", color)
	material.set_shader_parameter("fade", 1.0)  # Tweens only find parameters that were set.
	material.set_shader_parameter("hit", 0.0)
	material.set_shader_parameter("noise_tex", ModelLib.NOISE)
	return material


## Polished, faintly glowing solid in one colour (crystals, magic stone).
static func tinted_material(color: Color) -> ShaderMaterial:
	var key: String = color.to_html(false)
	if not _tinted.has(key):
		var material := ShaderMaterial.new()
		material.shader = ModelLib.CHAMPION_SHADER
		for entry: Array in [["tint", color], ["metal", 0.15], ["rough", 0.18], ["rim", 1.7], ["glow", 0.66], ["painted", false]]:
			material.set_shader_parameter(entry[0], entry[1])
		_tinted[key] = material
	return _tinted[key]


static func prop(parent: Node, prop_name: String, pos: Vector3, size: float = 1.0, material: Material = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = prop_mesh(prop_name)
	node.material_override = material
	if material != null:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.position = pos
	node.scale = Vector3.ONE * size
	return node


static func spirit(parent: Node, prop_name: String, pos: Vector3, size: float, color: Color) -> MeshInstance3D:
	return prop(parent, prop_name, pos, size, shell_material(Shell.SPIRIT, color))


static func fade_out(node: MeshInstance3D, tween: Tween, duration: float) -> void:
	tween.tween_property(node.material_override, "shader_parameter/fade", 0.0, duration).from(1.0)


## Opens a magic circle, cracks, a puddle or sound rings on the ground, then fades it away.
static func ground(parent: Node, pos: Vector3, radius: float, mode: Ground, color: Color, open: float, hold: float,
		close: float = 0.4, sides: float = 6.0, deep: Color = Color(0.05, 0.05, 0.08)) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	node.mesh = plane
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	material.shader = GROUND_SHADER
	material.render_priority = 1
	for entry: Array in [["mode", mode], ["tint", color], ["deep", deep], ["sides", sides], ["seed", randf() * 20.0],
			["progress", 0.0], ["fade", 1.0], ["noise_tex", ModelLib.NOISE]]:
		material.set_shader_parameter(entry[0], entry[1])
	node.material_override = material
	parent.add_child(node)
	node.position = Vector3(pos.x, Fx.DECAL_HEIGHT + 0.012, pos.z)
	node.rotation.y = randf() * TAU
	var tween: Tween = node.create_tween()
	tween.tween_property(material, "shader_parameter/progress", 1.0, open).from(0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if hold > 0.0:
		tween.tween_interval(hold)
	tween.tween_property(material, "shader_parameter/fade", 0.0, close).from(1.0)
	tween.tween_callback(node.queue_free)
	return node


## Ring of light or fire that races outwards and sinks into the ground.
static func wall(parent: Node, pos: Vector3, radius: float, height: float, color: Color, duration: float = 0.5, start: float = 0.2) -> MeshInstance3D:
	if _wall_mesh == null:
		_wall_mesh = CylinderMesh.new()
		_wall_mesh.top_radius = 1.0
		_wall_mesh.bottom_radius = 1.0
		_wall_mesh.height = 1.0
		_wall_mesh.radial_segments = 40
		_wall_mesh.rings = 0
		_wall_mesh.cap_top = false
		_wall_mesh.cap_bottom = false
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.position = pos
	holder.scale = Vector3(radius * start, height, radius * start)
	var node := MeshInstance3D.new()
	node.mesh = _wall_mesh
	node.position.y = 0.5
	node.material_override = shell_material(Shell.WALL, color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(node)
	var tween: Tween = holder.create_tween().set_parallel(true)
	tween.tween_property(holder, "scale", Vector3(radius, height * 0.25, radius), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(node.material_override, "shader_parameter/fade", 0.0, duration).from(1.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(holder.queue_free)
	return node


## Cuts a ground effect or a wall down to a fan of `degrees` around `dir`.
static func fan(node: MeshInstance3D, dir: Vector3, degrees: float) -> void:
	node.rotation.y = atan2(-dir.x, -dir.z)
	(node.material_override as ShaderMaterial).set_shader_parameter("cone", deg_to_rad(degrees) * 0.5)


## Crystals or rocks that burst out of the ground around a point and sink back.
static func erupt(parent: Node, pos: Vector3, prop_name: String, count: int, radius: float, size: float, hold: float = 0.45,
		material: Material = null, inner: float = 0.45) -> void:
	for i: int in range(count):
		var angle: float = TAU * (float(i) + randf() * 0.6) / float(count)
		var dist: float = radius * lerpf(inner, 0.95, randf())
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var node := prop(parent, prop_name, Vector3(pos.x, -0.08, pos.z) + out * dist, size, material)
		node.basis = Basis(out.cross(Vector3.DOWN).normalized(), randf_range(0.15, 0.5)) * Basis(Vector3.UP, randf() * TAU)
		var full: float = size * randf_range(0.65, 1.15)
		node.scale = Vector3(full * 0.4, 0.01, full * 0.4)
		var tween: Tween = node.create_tween()
		tween.tween_interval(dist / maxf(radius, 0.1) * 0.10)
		tween.tween_property(node, "scale", Vector3.ONE * full, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_interval(hold + randf() * 0.15)
		tween.tween_property(node, "scale", Vector3(full * 0.6, 0.01, full * 0.6), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(node.queue_free)


## Soft lights drifting up from an area.
static func motes(parent: Node, pos: Vector3, color: Color, radius: float, count: int, lifetime: float = 1.1, rise: float = 1.8, size: float = 0.11) -> void:
	var particles := Fx._particles(amount(count), rise, lifetime, 1.4)
	particles.explosiveness = 0.4
	particles.spread = 24.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = radius
	particles.mesh = Fx._spark_mesh(color, size, true)
	parent.add_child(particles)
	particles.position = pos + Vector3(0.0, 0.3, 0.0)
	particles.emitting = true
	Fx._auto_free(particles, lifetime * 2.0)


## Throws small props into the air (notes, pastries, pieces of ice).
static func fling(parent: Node, pos: Vector3, prop_name: String, count: int, speed: float, size: float, tint: Color = Color.WHITE,
		lifetime: float = 0.95, gravity: float = -13.0) -> void:
	var particles := Fx._particles(amount(count), speed, lifetime, gravity)
	particles.spread = 48.0
	particles.particle_flag_rotate_y = true
	particles.angle_max = 360.0
	particles.angular_velocity_min = -420.0
	particles.angular_velocity_max = 420.0
	particles.scale_amount_min = size * 0.7
	particles.scale_amount_max = size * 1.1
	particles.color = tint
	particles.mesh = prop_mesh(prop_name)
	parent.add_child(particles)
	particles.position = pos + Vector3(0.0, 0.4, 0.0)
	particles.emitting = true
	Fx._auto_free(particles, lifetime + 0.3)


## A heavy prop that lands exactly when the area detonates, then sinks away.
static func drop(parent: Node, pos: Vector3, prop_name: String, size: float, height: float, delay: float, hold: float,
		yaw: float = 0.0, material: Material = null) -> MeshInstance3D:
	var node := prop(parent, prop_name, Vector3(pos.x, height, pos.z), size, material)
	node.rotation.y = yaw
	var tween: Tween = node.create_tween()
	tween.tween_property(node, "position:y", 0.0, maxf(delay, 0.05)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(node, "scale", Vector3(1.18, 0.78, 1.18) * size, 0.05)
	tween.tween_property(node, "scale", Vector3.ONE * size, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(hold, 0.01))
	tween.tween_property(node, "position:y", -2.2 * size, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(node.queue_free)
	return node


## A symbol that pops up over the champion's head and spins.
static func overhead(champion: Champion, prop_name: String, size: float, duration: float, height: float = 2.9, material: Material = null) -> void:
	var node := prop(champion.visual, prop_name, Vector3(0.0, height, 0.0), 0.01, material)
	var spin: Tween = node.create_tween()
	spin.tween_property(node, "rotation:y", duration * 5.0, duration + 0.45)
	var tween: Tween = node.create_tween()
	tween.tween_property(node, "scale", Vector3.ONE * size, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(duration)
	tween.tween_property(node, "scale", Vector3.ONE * 0.01, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(node.queue_free)


## Spirit wolves that gallop next to the champion and leap ahead at the end.
static func pack(champion: Champion, count: int, color: Color, size: float, duration: float) -> void:
	for i: int in range(count):
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var row: float = float(i / 2)
		var base := Vector3(side * (0.95 + 0.55 * row) * size, 0.0, (0.1 + row * 1.15) * size)
		var wolf := spirit(champion.visual, "wolf", base + Vector3(0.0, 0.0, 1.2), size, color)
		var run: Tween = wolf.create_tween().set_loops(maxi(1, int(duration / 0.24)) + 2)
		run.tween_property(wolf, "position:y", 0.30 * size, 0.12).set_trans(Tween.TRANS_SINE)
		run.tween_property(wolf, "position:y", 0.0, 0.12).set_trans(Tween.TRANS_SINE)
		var tween: Tween = wolf.create_tween()
		tween.tween_property(wolf, "position:z", base.z, 0.12)
		tween.tween_interval(duration)
		tween.tween_property(wolf, "position:z", base.z - 3.2, 0.32).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(wolf.material_override, "shader_parameter/fade", 0.0, 0.32).from(1.0)
		tween.tween_callback(wolf.queue_free)


## Things circling a champion while a buff lasts.
class Orbit extends Node3D:
	var champion: Champion
	var left: float = 3.0
	var spin: float = 2.5
	var shield_bound: bool = false
	var _age: float = 0.0
	var _ending: bool = false

	func _process(delta: float) -> void:
		_age += delta
		left -= delta
		rotation.y = _age * spin - champion.visual.rotation.y  # Turns on its own, however the hero turns.
		if not _ending and (left <= 0.0 or champion.dead or (shield_bound and _age > 0.5 and champion.shield <= 0.0)):
			finish()

	func finish() -> void:
		_ending = true
		var tween: Tween = create_tween()
		tween.tween_property(self, "scale", Vector3(1.7, 0.05, 1.7), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(queue_free)


static func orbit(champion: Champion, prop_name: String, count: int, radius: float, height: float, size: float, duration: float,
		spin: float, material: Material = null, facing: float = 0.0, shield_bound: bool = true) -> Orbit:
	var node := Orbit.new()
	node.champion = champion
	node.left = duration
	node.spin = spin
	node.shield_bound = shield_bound
	champion.visual.add_child(node)
	for i: int in range(count):
		var angle: float = TAU * float(i) / float(count)
		var item := prop(node, prop_name, Vector3(cos(angle) * radius, height, sin(angle) * radius), size, material)
		item.rotation.y = -angle + facing
		item.scale = Vector3.ONE * 0.01
		var tween: Tween = item.create_tween()
		tween.tween_interval(float(i) * 0.05)
		tween.tween_property(item, "scale", Vector3.ONE * size, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return node


## Shield around a unit. Lives as a child of the visual; `Entity` shows it while the shield holds.
static func bubble(parent: Node3D, radius: float, color: Color, mode: Shell = Shell.BUBBLE) -> MeshInstance3D:
	if _dome_mesh == null:
		_dome_mesh = SphereMesh.new()
		_dome_mesh.radius = 1.0
		_dome_mesh.height = 2.0
		_dome_mesh.radial_segments = 28
		_dome_mesh.rings = 14
	var node := MeshInstance3D.new()
	if mode == Shell.FACETS:
		var gem := SphereMesh.new()
		gem.radial_segments = 10
		gem.rings = 5
		gem.radius = 1.0
		gem.height = 2.0
		node.mesh = gem
	else:
		node.mesh = _dome_mesh
	node.material_override = shell_material(mode, color)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	node.position.y = radius * 0.72
	node.scale = Vector3.ONE * radius
	return node


## Leaves a fading copy of the champion in its current pose.
static func afterimage(champion: Champion, color: Color, duration: float = 0.32) -> void:
	var model := champion.visual.get_node_or_null("Model") as RiggedChampionModel
	if model == null or model.get_child_count() == 0:
		return
	var source := model.get_child(0) as Node3D
	var ghost := source.duplicate(0) as Node3D
	for node: Node in ghost.find_children("*", "AnimationPlayer", true, false) + ghost.find_children("*", "SkeletonModifier3D", true, false):
		node.free()
	var material: ShaderMaterial = shell_material(Shell.SPIRIT, color)
	for node: Node in ghost.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		mesh_node.material_override = material
		mesh_node.material_overlay = null
		mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Game.current.local_fx_root().add_child(ghost)
	ghost.global_transform = source.global_transform
	var tween: Tween = ghost.create_tween()
	tween.tween_property(material, "shader_parameter/fade", 0.0, duration).from(0.8)
	tween.tween_callback(ghost.queue_free)


## Looping effect of a status on a champion: stars when stunned, ice when rooted, frost or wind at the feet.
static func status(champion: Champion, flag: int) -> Node3D:
	if flag >= GameConst.FLAG_BURNING:
		return PerkFx.status(champion, flag)
	if flag == GameConst.FLAG_STUNNED:
		return orbit(champion, "sun", 4, 0.55, champion.bar_height / champion.build - 0.25, 0.20, INF, 5.0, null, 0.0, false)
	if flag == GameConst.FLAG_EMPOWERED:
		return charged_fists(champion)
	var node := Node3D.new()
	champion.visual.add_child(node)
	if flag == GameConst.FLAG_ROOTED:
		for i: int in range(6):
			var angle: float = TAU * float(i) / 6.0
			var ice := prop(node, "crystal", Vector3(cos(angle) * 0.62, -0.05, sin(angle) * 0.62), 0.62, tinted_material(Color(0.55, 0.85, 1.0)))
			ice.rotation = Vector3(-sin(angle) * 0.35, angle, cos(angle) * 0.35)
		node.scale = Vector3(1.0, 0.05, 1.0)
		node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif flag == GameConst.FLAG_HASTED:
		for side: float in [-0.42, 0.42]:
			var streak := Node3D.new()
			node.add_child(streak)
			streak.position = Vector3(side, 0.45, 0.1)
			FxStyles._comet(streak, 0.34, 2.3, champion.data.color.lightened(0.35) if champion.data else Color(0.8, 0.95, 1.0))
	else:
		var frost := CPUParticles3D.new()
		frost.amount = amount(14)
		frost.lifetime = 0.8
		frost.local_coords = false
		frost.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		frost.emission_sphere_radius = 0.6
		frost.gravity = Vector3(0.0, 0.6, 0.0)
		frost.initial_velocity_max = 0.5
		frost.mesh = Fx._spark_mesh(Color(0.45, 0.75, 1.0), 0.13, true)
		frost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(frost)
		frost.position.y = 0.25
	return node


static func end_status(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	if node is Orbit:
		(node as Orbit).finish()
		return
	var tween: Tween = node.create_tween()
	tween.tween_property(node, "scale", Vector3(1.0, 0.03, 1.0), 0.2)
	tween.tween_callback(node.queue_free)


## The passive of a hero is full: how one sees that the next basic attack is something special.
static func charge_ready(champion: Champion, passive: PassiveData) -> Node3D:
	if passive is ProwlPassive:
		return quills_ready(champion, passive.color)
	return buffalo_ready(champion, passive.color)


# --- Rotem ------------------------------------------------------------------------------------------

## His quills stand and shine: the next one hits harder and heals him.
static func quills_ready(champion: Champion, color: Color) -> Node3D:
	var node := Node3D.new()
	champion.visual.add_child(node)
	var embers := CPUParticles3D.new()
	embers.amount = amount(22)
	embers.lifetime = 0.6
	embers.local_coords = false
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = 0.7
	embers.gravity = Vector3(0.0, 2.0, 0.0)
	embers.initial_velocity_max = 0.5
	embers.mesh = Fx._spark_mesh(color.lightened(0.25), 0.05, true)
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(embers)
	embers.position.y = 0.9
	return node


## Quills fly out of the middle to all sides and stick in the ground.
static func quills_out(root: Node, p: Vector3, r: float, wanted: int) -> void:
	var count: int = amount(wanted)
	for i: int in range(count):
		var angle: float = TAU * (float(i) + randf() * 0.6) / float(count)
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var quill := prop(root, "quill", p + out * 0.4 + Vector3(0.0, 0.9, 0.0), randf_range(1.0, 1.35))
		quill.rotation = Vector3(0.1, atan2(-out.x, -out.z), 0.0)
		var fly: Tween = quill.create_tween()
		fly.tween_property(quill, "position", p + out * r * randf_range(0.72, 0.98) + Vector3(0.0, 0.32, 0.0), 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fly.parallel().tween_property(quill, "rotation:x", -0.85, 0.15).set_ease(Tween.EASE_IN)
		fly.tween_interval(0.5 + randf() * 0.3)
		fly.tween_property(quill, "scale", Vector3.ONE * 0.02, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		fly.tween_callback(quill.queue_free)


# --- DuckDuck -------------------------------------------------------------------------------------

## Horns of light on his head and embers at his feet: the next blow is a charge.
static func buffalo_ready(champion: Champion, color: Color) -> Node3D:
	var node := Node3D.new()
	champion.visual.add_child(node)
	var horns := spirit(node, "horns", Vector3(0.0, champion.bar_height / champion.build - 0.38, -0.05), 0.01, color.lightened(0.35))
	horns.create_tween().tween_property(horns, "scale", Vector3.ONE * 1.4, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var embers := CPUParticles3D.new()
	embers.amount = amount(30)
	embers.lifetime = 0.7
	embers.local_coords = false
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = 0.8
	embers.gravity = Vector3(0.0, 2.6, 0.0)
	embers.initial_velocity_max = 0.6
	embers.mesh = Fx._spark_mesh(color.lightened(0.2), 0.055, true)
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(embers)
	embers.position.y = 0.3
	return node


## The buffalo in him runs straight through the target.
static func ram(root: Node, pos: Vector3, dir: Vector3, color: Color) -> void:
	var p := Vector3(pos.x, 0.0, pos.z)
	var bull := spirit(root, "buffalo", p - dir * 1.5, 1.45, color.lightened(0.1))
	(bull.material_override as ShaderMaterial).set_shader_parameter("fade", 1.7)
	bull.rotation.y = atan2(-dir.x, -dir.z)
	var tween: Tween = bull.create_tween()
	tween.tween_property(bull, "position", p + dir * 1.9, 0.20)
	tween.tween_property(bull, "position", p + dir * 3.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(bull.material_override, "shader_parameter/fade", 0.0, 0.22).from(1.7)
	tween.tween_callback(bull.queue_free)
	ground(root, p, 2.0, Ground.CRACKS, color, 0.12, 0.5, 0.6)
	wall(root, p, 1.9, 1.3, color, 0.35)
	Fx.star(root, p + Vector3(0.0, 1.1, 0.0), color.lightened(0.4), 3.8, 0.28)
	Fx.shards(root, p + Vector3(0.0, 0.4, 0.0), STONE, amount(10), 7.0, 0.2)
	Fx.snow_puff(root, p + Vector3(0.0, 0.3, 0.0), amount(14), 4.0, 0.9)


## Hot shoulders: they crack and steam, and the air whirls around the circling arms as long as the clip shows them.
static func _warm_up(champion: Champion, seconds: float) -> void:
	var model := champion.visual.get_node_or_null("Model") as RiggedChampionModel
	for side: float in [-1.0, 1.0]:
		var shoulder := Vector3(0.62 * side, 1.62, 0.0)
		Fx.star(champion.visual, shoulder, Color(1.0, 0.72, 0.4), 2.2, 0.24)
		var whirl := MeshInstance3D.new()
		var disc := PlaneMesh.new()
		disc.size = Vector2.ONE * 2.1
		whirl.mesh = disc
		var arc: ShaderMaterial = Fx.fx_material("fx_slash", Color(1.0, 0.45, 0.16))
		arc.set_shader_parameter("progress", 0.45)
		whirl.material_override = arc
		whirl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		champion.visual.add_child(whirl)
		whirl.position = shoulder + Vector3(0.22 * side, 0.0, 0.0)
		# The disc stands beside him, leaning outwards so that it can be seen from above.
		var stand := Basis(Vector3.BACK, (-PI * 0.5 + 0.62) * side)
		var spin: Tween = whirl.create_tween()
		spin.tween_method(func(t: float) -> void:
			whirl.basis = stand * Basis(Vector3.UP, -t * 10.2 * side)
			whirl.visible = model == null or String(model.anim.current_animation).contains("shoulder_warm_up"), 0.0, seconds, seconds)
		spin.tween_callback(whirl.queue_free)
		var steam := CPUParticles3D.new()
		steam.amount = amount(14)
		steam.lifetime = 0.8
		steam.local_coords = false
		steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		steam.emission_sphere_radius = 0.22
		steam.direction = Vector3(side, 1.0, 0.0)
		steam.spread = 40.0
		steam.gravity = Vector3(0.0, 1.4, 0.0)
		steam.initial_velocity_min = 0.7
		steam.initial_velocity_max = 1.7
		steam.scale_amount_min = 0.5
		steam.scale_amount_max = 1.0
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)])
		steam.color_ramp = ramp
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 0.55
		quad.material = Fx.soft_material(Color(0.95, 0.90, 1.0, 0.30), false)
		steam.mesh = quad
		steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		champion.visual.add_child(steam)
		steam.position = shoulder + Vector3(0.0, 0.15, 0.0)
		var tween: Tween = steam.create_tween()
		tween.tween_callback(steam.set_emitting.bind(false)).set_delay(seconds)
		tween.tween_callback(steam.queue_free).set_delay(1.0)


static var _letters: Dictionary = {}


## One solid letter with a dark edge. Meshes are kept, since cutting them out of the font takes a moment.
static func _letter(parent: Node, sign: String, color: Color) -> Node3D:
	if not _letters.has(sign):
		var text := TextMesh.new()
		text.text = sign
		text.font = load("res://assets/fonts/Cinzel-Bold.woff2")
		text.font_size = 96
		text.pixel_size = 0.0125
		text.depth = 0.24
		text.curve_step = 1.5
		_letters[sign] = text
	var node := Node3D.new()
	parent.add_child(node)
	for edge: bool in [true, false]:
		var part := MeshInstance3D.new()
		part.mesh = _letters[sign]
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if edge:
			var dark := StandardMaterial3D.new()
			dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dark.albedo_color = Color(0.07, 0.01, 0.14)
			dark.cull_mode = BaseMaterial3D.CULL_FRONT
			dark.grow = true
			dark.grow_amount = 0.05
			part.material_override = dark
		else:
			part.material_override = Fx.emissive_material(color, 1.5)
		node.add_child(part)
	return node


## A word shouted into the world: the letters shoot out of the mouth, tremble in the air and fly on.
static func shout_word(root: Node, word: String, from: Vector3, to: Vector3, color: Color, size: float = 1.0) -> void:
	var camera: Camera3D = root.get_viewport().get_camera_3d()
	if camera == null:
		return
	var view: Basis = camera.global_basis
	var font: Font = load("res://assets/fonts/Cinzel-Bold.woff2")
	var width: float = font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * 0.0125 * size
	var x: float = -width * 0.5
	for i: int in range(word.length()):
		var advance: float = font.get_string_size(word[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x * 0.0125 * size
		var letter := _letter(root, word[i], color)
		var bow: float = sin(PI * (float(i) + 0.5) / float(word.length())) * 0.28 * size
		var place: Vector3 = to + view.x * (x + advance * 0.5) + view.y * bow
		x += advance
		letter.global_basis = view.scaled(Vector3.ONE * 0.05)
		letter.global_position = from
		var turned: Basis = view * Basis(Vector3.BACK, randf_range(-0.10, 0.10))
		var tween: Tween = letter.create_tween()
		tween.tween_interval(0.014 * float(i))
		tween.tween_property(letter, "global_position", place, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_method(func(k: float) -> void: letter.global_basis = turned.scaled(Vector3.ONE * size * k), 0.05, 1.0, 0.15) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		for shake: int in range(9):
			var fade: float = 0.13 * size * (1.0 - float(shake) / 10.0)
			tween.tween_property(letter, "global_position", place + view.x * randf_range(-fade, fade) + view.y * randf_range(-fade, fade), 0.042)
		var away: Vector3 = (to - from) * Vector3(0.75, 0.0, 0.75)
		tween.tween_property(letter, "global_position", place + away, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(letter, "scale", Vector3.ONE * 0.02, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_callback(letter.queue_free)


## REPORT!: sound races through the fan, tears the ground open and blows the snow away.
static func shout(root: Node, from: Vector3, dir: Vector3, reach: float, degrees: float, color: Color) -> void:
	var mouth: Vector3 = from + (dir * 1.0 + Vector3(0.0, 1.9, 0.0)) * Champion.BUILD
	fan(ground(root, from, reach, Ground.CRACKS, color, 0.14, 0.9, 0.8), dir, degrees)
	for i: int in range(4):
		_later(root, i * 0.10, func() -> void:
			var tone: Color = color.lightened(0.12 * float(i))
			fan(ground(root, from, reach, Ground.SOUND, tone, 0.30, 0.0, 0.16), dir, degrees)
			fan(wall(root, from, reach, 2.6 - 0.35 * float(i), tone, 0.42, 0.10), dir, degrees))
	for kind: int in range(2):
		var blast := Fx._particles(amount(46 if kind == 0 else 30), 17.0 if kind == 0 else 21.0, 0.55, 0.0)
		blast.direction = dir
		blast.spread = degrees * 0.5
		blast.flatness = 0.85
		blast.initial_velocity_min = 9.0
		blast.damping_min = 14.0
		blast.damping_max = 24.0
		if kind == 0:
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE * 0.9
			quad.material = Fx.soft_material(Color(0.93, 0.90, 1.0, 0.42), false)
			blast.mesh = quad
		else:
			blast.mesh = Fx._spark_mesh(color.lightened(0.3), 0.20, true)
		root.add_child(blast)
		blast.position = from + (dir * 0.9 + Vector3(0.0, 0.5 if kind == 0 else 1.5, 0.0)) * Champion.BUILD
		blast.emitting = true
		Fx._auto_free(blast, 1.0)
	Fx.star(root, mouth, color.lightened(0.5), 6.0, 0.35)
	Fx.flash_light(root, from + dir * reach * 0.45 + Vector3(0.0, 1.0, 0.0), color, 11.0, reach * 1.5, 0.6)
	shout_word(root, "REPORT!", mouth, from + dir * reach * 0.52 + Vector3(0.0, 3.3, 0.0), Color(0.95, 0.80, 1.0), 1.3)


## The next shield of this hero looks like this ability, also for somebody who sees him only later.
static func take_shield(champion: Champion, ability: AbilityData) -> void:
	champion.shield_style = String(ability.id)
	champion.shield_color = ability.color
	champion.renew_bubble()


# --- Casts ----------------------------------------------------------------------------------------

## Played on every client the moment a champion starts casting.
static func cast(champion: Champion, ability: AbilityData) -> void:
	if Fx.is_headless() or champion.visual == null or Game.current == null:
		return
	var root: Node3D = Game.current.local_fx_root()
	var pos: Vector3 = champion.display_position()
	pos.y = 0.0
	var color: Color = ability.color
	if ability is DashAbility:
		champion.dash_style = String(ability.id)
		champion.dash_color = color
	elif ability is SelfBuffAbility or ability.id == &"midnight_feathers":
		take_shield(champion, ability)
	if ability.is_ultimate:
		ground(root, pos, 3.4, Ground.RUNE, color, 0.25, 0.55, 0.5, 5.0)
		wall(root, pos, 3.3, 3.6, color, 0.6)
		motes(root, pos, color, 2.2, 22, 1.1, 2.4)
		Fx.star(root, pos + Vector3(0.0, 2.1, 0.0), color.lightened(0.3), 6.5, 0.4)
		Fx.flash_light(root, pos, color, 6.0, 9.0, 0.6)
		Game.current.shake_camera_at(pos, 0.3)
	elif not (ability is SelfBuffAbility):
		ground(root, pos, 1.8, Ground.RUNE, color, 0.12, 0.10, 0.3, 4.0)
	match String(ability.id):
		"pack_strike":
			pack(champion, 2, Color(0.35, 0.62, 1.0), 0.95, 0.28)
		"apex_predator_charge":
			pack(champion, 4, Color(1.0, 0.25, 0.22), 1.45, 0.48)
		"beast_ward":
			orbit(champion, "wolf", 3, 1.45, 0.25, 0.62, 3.0, -3.4, shell_material(Shell.SPIRIT, Color(0.3, 0.9, 1.0)))
			wall(root, pos, 3.3, 2.1, color, 0.45)
		"time_out":
			ground(root, pos, 2.6, Ground.RUNE, Color(0.35, 0.8, 1.0), 0.2, 1.5, 0.5, 12.0)
			overhead(champion, "hourglass", 0.95, 1.5)
		"iron_belly":
			orbit(champion, "ironplate", 6, 1.25, 0.55, 0.95, 3.0, 2.2, null, -PI * 0.5)
			Fx.star(root, pos + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.5, 0.4), 4.6, 0.3)
			wall(root, pos, 3.0, 1.7, Color(1.0, 0.3, 0.2), 0.4)
		"hot_snack_drop":
			orbit(champion, "pastry", 5, 1.25, 1.0, 0.95, 3.0, 2.8)
			motes(root, pos, Color(1.0, 0.72, 0.35), 0.9, 16)
		"mirror_sheen":
			orbit(champion, "mirror", 5, 1.35, 0.35, 0.62, 3.0, 2.4, null, -PI * 0.5)
			Fx.star(root, pos + Vector3(0.0, 2.2, 0.0), Color(1.0, 0.9, 1.0), 5.2, 0.35)
		"yo_guard":
			shout_word(root, "YO-GUARD!", pos + Vector3(0.0, 2.6, 0.0), pos + Vector3(0.0, 5.2, 0.0), Color(1.0, 0.80, 0.92), 0.75)
			erupt(root, pos, "crystal", 10, 3.6, 1.2, 0.6, tinted_material(PRISM), 0.85)
			ground(root, pos, 3.6, Ground.RUNE, PRISM, 0.3, 2.2, 0.6, 8.0)
		"radiant_blessing":
			overhead(champion, "sun", 1.3, (ability as BeamAbility).charge_time + 0.2, 3.2)
		"master_plan":
			overhead(champion, "king", 0.85, (ability as BeamAbility).charge_time + 0.2, 2.7)
		"bayanihan_shield":
			afterimage(champion, color, 0.6)
			motes(root, pos, Color(0.5, 1.0, 0.8), 0.8, 14)
		"shoulder_warm_up":
			_warm_up(champion, 3.0)
			wall(root, pos, 2.6, 1.8, color, 0.4)
			Fx.snow_puff(root, pos + Vector3(0.0, 0.2, 0.0), amount(10), 2.6, 0.7)
		"midnight_feathers":
			orbit(champion, "feather", 9, 1.25, 1.0, 1.15, 3.0, -3.4, null, 0.4)
		"report":
			# Everybody hears him breathe in: the air rushes to his bill.
			var air := Fx._particles(amount(40), 0.1, 0.42, 0.0)
			air.explosiveness = 0.1
			air.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			air.emission_sphere_radius = 3.4
			air.radial_accel_min = -34.0
			air.radial_accel_max = -22.0
			air.mesh = Fx._spark_mesh(color.lightened(0.45), 0.13, true)
			root.add_child(air)
			air.position = pos - champion.visual.global_basis.z * 1.1 + Vector3(0.0, 1.9 * champion.build, 0.0)
			air.emitting = true
			Fx._auto_free(air, 1.2)
		"pop_slide":
			fling(root, pos, "note", 7, 6.0, 0.8, Color(1.0, 0.35, 0.8))
			ground(root, pos, 1.9, Ground.SOUND, color, 0.4, 0.0, 0.2)
		"cleared_for_takeoff":
			# The lights of a runway go on in front of him, one pair after the other.
			var ahead: Vector3 = -champion.visual.global_basis.z.normalized()
			for i: int in range(5):
				for side: float in [-1.0, 1.0]:
					var lamp: Vector3 = pos + ahead * (1.6 + 1.5 * float(i)) + ahead.cross(Vector3.UP) * side + Vector3(0.0, 0.25, 0.0)
					_later(root, 0.05 * float(i), func() -> void: Fx.star(root, lamp, Color(1.0, 0.62, 0.2), 2.0, 0.35))
		"solar_orb", "rock_powerchord", "tactical_decree", "energy_drink_toss", "jachnun_roll", "flying_wrench", "lemon_quill":
			var forward: Vector3 = -champion.visual.global_basis.z
			Fx.star(root, pos + forward * 0.9 + Vector3(0.0, 1.1 * champion.build, 0.0), color.lightened(0.2), 3.4, 0.25)


## Called when a dash comes to a stop.
static func dash_landing(champion: Champion, style: String, color: Color) -> void:
	var root: Node3D = Game.current.local_fx_root()
	var pos: Vector3 = champion.display_position()
	pos.y = 0.0
	Fx.snow_puff(root, pos + Vector3(0.0, 0.2, 0.0), amount(12), 2.4, 0.8)
	match style:
		"belly_flop":
			ground(root, pos, 2.6, Ground.CRACKS, Color(1.0, 0.25, 0.3), 0.18, 0.5, 0.7)
			wall(root, pos, 2.4, 1.1, color, 0.4)
			erupt(root, pos, "spike", amount(6), 2.0, 0.7, 0.3, null, 0.7)
			Game.current.shake_camera_at(pos, 0.45)
		"apex_predator_charge":
			ground(root, pos, 3.2, Ground.CRACKS, Color(1.0, 0.2, 0.15), 0.2, 0.7, 0.8)
			wall(root, pos, 3.0, 1.8, color, 0.5)
			Fx.star(root, pos + Vector3(0.0, 1.0, 0.0), color, 5.5, 0.35)
			Game.current.shake_camera_at(pos, 0.5)
		"graceful_lunge":
			erupt(root, pos, "crystal", amount(6), 1.5, 0.7, 0.35, tinted_material(PRISM), 0.6)
		"pop_slide":
			fling(root, pos, "note", 5, 5.0, 0.7, Color(1.0, 0.5, 0.85))
		"jumbo_jet":
			_fly_on(root, pos, -champion.visual.global_basis.z)


# --- Luria ----------------------------------------------------------------------------------------

## The chair of every garden, as long as the whole way it hits: it grows in his hand, goes up behind him and comes down in front.
static func swing_chair(root: Node, from: Vector3, dir: Vector3, length: float, width: float, seconds: float) -> void:
	var arm := Node3D.new()
	root.add_child(arm)
	arm.position = Vector3(from.x, 0.55, from.z)
	arm.rotation.y = atan2(-dir.x, -dir.z)
	var grip := Node3D.new()
	arm.add_child(grip)
	var near: float = length * 0.16
	var chair := prop(grip, "chair", Vector3(0.0, 0.0, -length))  # Its feet are at the far end, its back is the handle.
	chair.rotation.x = PI * 0.5
	var full := Vector3(width / 0.60, (length - near) / 0.89, width / 0.66)
	chair.scale = full
	grip.scale = Vector3.ONE * 0.25
	grip.rotation.x = deg_to_rad(40.0)
	var lift: float = maxf(seconds * 0.55, 0.05)
	var fall: float = maxf(seconds - lift, 0.05)
	var tween: Tween = arm.create_tween()
	tween.tween_property(grip, "rotation:x", deg_to_rad(118.0), lift).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(grip, "scale", Vector3.ONE, lift).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(grip, "rotation:x", 0.0, fall).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(grip, "rotation:x", deg_to_rad(7.0), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(grip, "rotation:x", 0.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_interval(0.16)
	tween.tween_property(grip, "scale", Vector3.ONE * 0.02, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_callback(arm.queue_free)


static func chair_lands(root: Node, from: Vector3, dir: Vector3, length: float, width: float, color: Color) -> void:
	for i: int in range(4):
		var p: Vector3 = from + dir * length * (0.28 + 0.21 * float(i))
		ground(root, p, width * 0.72, Ground.CRACKS, color, 0.10, 0.45, 0.6)
		Fx.snow_puff(root, p + Vector3(0.0, 0.2, 0.0), amount(7), 3.4, 0.9)
	var heavy: Vector3 = from + dir * length * 0.72
	wall(root, heavy, width * 0.95, 1.3, color, 0.34)
	Fx.shards(root, heavy + Vector3(0.0, 0.4, 0.0), Color(0.95, 0.97, 1.0), amount(16), 8.0, 0.22)
	Fx.star(root, heavy + Vector3(0.0, 0.9, 0.0), Color(0.75, 0.85, 1.0), 2.6, 0.16)
	Fx.flash_light(root, heavy, color, 1.4, 5.0, 0.2)


## Drops of blood fly the way the knife went.
static func stab(root: Node, pos: Vector3, dir: Vector3, color: Color, strong: bool) -> void:
	var at: Vector3 = pos + Vector3(0.0, 1.25, 0.0)
	Fx.melee_slash(root, at, dir, Color(0.95, 0.97, 1.0))
	Fx.star(root, at, color.lightened(0.35), 3.4 if strong else 2.4, 0.2)
	blood(root, at, dir, 20 if strong else 13)
	Fx.flash_light(root, pos, color, 3.0, 4.0, 0.2)


static func blood(root: Node, at: Vector3, dir: Vector3, count: int) -> void:
	var drops := Fx._particles(amount(count), 5.5, 0.55, -16.0)
	drops.direction = (dir + Vector3(0.0, 0.7, 0.0)).normalized()
	drops.spread = 32.0
	drops.mesh = Fx._spark_mesh(Color(0.86, 0.04, 0.07), 0.13, false)
	root.add_child(drops)
	drops.position = at
	drops.emitting = true
	Fx._auto_free(drops, 1.2)


## One blow of his ultimate. `count` tells them apart: the last one is the heaviest.
static func round_blow(root: Node, pos: Vector3, dir: Vector3, color: Color, who: Champion, last: bool) -> void:
	var at: Vector3 = pos + Vector3(0.0, 1.25, 0.0)
	if who and who.visual:
		var model := who.visual.get_node_or_null("Model") as LuriaModel
		if model:
			model.strike_round(last)
		afterimage(who, color, 0.38)
	Fx.melee_slash(root, at, dir, color.lightened(0.45))
	Fx.melee_slash(root, at, dir.rotated(Vector3.UP, 0.9), color)
	Fx.star(root, at, color.lightened(0.5), 5.6 if last else 3.8, 0.26)
	blood(root, at, dir, 12)
	Fx.flash_light(root, pos, color, 5.0, 6.0, 0.25)
	if last:
		ground(root, pos, 2.6, Ground.CRACKS, color, 0.1, 0.6, 0.7)
		wall(root, pos, 2.4, 1.6, color, 0.4)
		Fx.shards(root, at, Color(0.95, 0.97, 1.0), amount(18), 9.0, 0.24)
		Fx.snow_puff(root, pos + Vector3(0.0, 0.3, 0.0), amount(12), 4.0, 1.0)


## A strap of light winds around him seven times and goes up; what held him falls off in pieces.
static func returned(root: Node, pos: Vector3, color: Color, strong: bool) -> void:
	var p := Vector3(pos.x, 0.0, pos.z)
	var light := Color(1.0, 0.94, 0.74)
	var strap := Node3D.new()
	root.add_child(strap)
	strap.position = p
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in range(7 * 20 + 1):
		var t: float = float(i) / 140.0
		var out := Vector3(cos(t * 7.0 * TAU), 0.0, sin(t * 7.0 * TAU)) * (1.05 - 0.25 * t)
		for edge: float in [0.0, 0.075]:
			mesh.surface_set_normal(out.normalized())
			mesh.surface_add_vertex(out + Vector3(0.0, 0.25 + 2.5 * t + edge, 0.0))
	mesh.surface_end()
	var band := MeshInstance3D.new()
	band.mesh = mesh
	var paint := Fx.emissive_material(light, 2.2).duplicate() as StandardMaterial3D
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	band.material_override = paint
	band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	strap.add_child(band)
	band.scale = Vector3(1.5, 0.15, 1.5)
	var tween: Tween = band.create_tween().set_parallel(true)
	tween.tween_property(band, "rotation:y", -TAU * 1.2, 0.95)
	tween.tween_property(band, "scale", Vector3.ONE, 0.38).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(band, "scale", Vector3(0.02, 1.5, 0.02), 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN).set_delay(0.62)
	tween.chain().tween_callback(strap.queue_free)
	ground(root, p, 2.2, Ground.RUNE, light, 0.25, 0.5, 0.5, 12.0)
	motes(root, p, light, 1.0, 26, 1.2, 2.4)
	Fx.flash_light(root, p, light, 4.0, 6.0, 0.6)
	if strong:
		Fx.pillar(root, p, light, 7.0, 0.9)
		Fx.shards(root, p + Vector3(0.0, 1.1, 0.0), Color(0.55, 0.60, 0.72), amount(20), 7.5, 0.24)
		wall(root, p, 2.6, 2.2, light, 0.5)
		Fx.star(root, p + Vector3(0.0, 2.3, 0.0), light, 5.0, 0.4)


# --- Ground areas ---------------------------------------------------------------------------------

## They circle around him for as long as his next basic attack is charged.
static func charged_fists(champion: Champion, seconds: float = INF) -> Orbit:
	return orbit(champion, "fist", 2, 1.45, 1.35, 0.5, seconds, 5.0, shell_material(Shell.SPIRIT, Color(1.0, 0.32, 0.16)), 0.0, false)


## Rogo's charged blow: a fist of iron comes down on whoever he strikes, and the ground cracks under it.
static func heavy_blow(root: Node, pos: Vector3, color: Color) -> void:
	var p := Vector3(pos.x, 0.0, pos.z)
	var ember := Color(1.0, 0.32, 0.16)
	var fist := drop(root, p, "fist", 1.9, 5.0, 0.09, 0.14, 0.25, shell_material(Shell.SPIRIT, ember))
	Fx._auto_free(fist, 1.2)
	ground(root, p, 2.9, Ground.CRACKS, Color(1.0, 0.25, 0.12), 0.1, 0.8, 0.9)
	wall(root, p, 2.5, 1.7, color, 0.38)
	Fx.star(root, p + Vector3(0.0, 1.7, 0.0), ember.lightened(0.35), 4.2, 0.24)
	Fx.flash_light(root, p, ember, 4.0, 6.0, 0.3)
	Fx.shards(root, p + Vector3(0.0, 0.4, 0.0), STONE, amount(18), 10.0, 0.30)
	Fx.snow_puff(root, p + Vector3(0.0, 0.3, 0.0), amount(14), 4.5, 1.2)


## The wind-up of an area ability: `effect.delay` seconds until it hits.
static func area_begin(effect: AreaEffect) -> void:
	if Fx.is_headless() or Game.current == null:
		return
	var root: Node3D = Game.current.local_fx_root()
	var p := Vector3(effect.global_position.x, 0.0, effect.global_position.z)
	var r: float = effect.radius
	var d: float = effect.delay
	match effect.style:
		"cataclysmic_crush":
			var giant := drop(root, p, "fist", 2.9, 17.0, d, 0.55, 0.3)
			var fire := Node3D.new()
			giant.add_child(fire)
			fire.rotation.x = -PI * 0.5
			FxStyles._comet(fire, 1.5, 4.2, Color(1.0, 0.35, 0.08))
			Fx._auto_free(fire, d + 0.05)
		"spirit_ward":
			var lotus := prop(root, "lotus", p, 0.05)
			var grow: Tween = lotus.create_tween().set_parallel(true)
			grow.tween_property(lotus, "scale", Vector3.ONE * r * 0.62, d).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			grow.tween_property(lotus, "rotation:y", 2.0, d + 1.0)
			grow.chain().tween_property(lotus, "scale", Vector3(1.2, 0.02, 1.2) * r * 0.6, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			grow.chain().tween_callback(lotus.queue_free)
			ground(root, p, r, Ground.RUNE, effect.tint, d, 0.6, 0.6, 8.0)
		"mizrahit_groove":
			drop(root, p, "drum", 1.35, 5.0, d, 0.75, randf() * TAU)
		"grand_concert":
			for i: int in range(4):
				var angle: float = TAU * (float(i) + 0.5) / 4.0
				var out := Vector3(cos(angle), 0.0, sin(angle))
				var speaker := prop(root, "speaker", p + out * r * 0.80 + Vector3(0.0, -2.0, 0.0), 1.0)
				speaker.rotation.y = atan2(out.x, out.z)
				var rise: Tween = speaker.create_tween()
				rise.tween_property(speaker, "position:y", 0.0, d * 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				for beat: int in range(4):
					rise.tween_property(speaker, "scale", Vector3(1.14, 0.92, 1.14), 0.07)
					rise.tween_property(speaker, "scale", Vector3.ONE, 0.14)
				rise.tween_property(speaker, "position:y", -2.2, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				rise.tween_callback(speaker.queue_free)
		"coffee_break":
			var mug := prop(root, "mug", p + Vector3(-r * 0.35, 3.0, 0.0), 0.05)
			var pour: Tween = mug.create_tween()
			pour.tween_property(mug, "scale", Vector3.ONE * 1.9, d * 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			pour.tween_property(mug, "rotation:z", -2.1, d * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			pour.tween_interval(0.45)
			pour.tween_property(mug, "scale", Vector3.ONE * 0.02, 0.2)
			pour.tween_callback(mug.queue_free)
		"sugar_surge":
			drop(root, p, "can", 3.4, 7.0, d, 0.12, 0.5)
		"the_grand_feast":
			drop(root, p, "table", minf(1.25, r * 0.31), 13.0, d, 1.0, 0.25)
			ground(root, p, r, Ground.RUNE, effect.tint, d, 0.8, 0.5, 6.0)
		"charming_step":
			for i: int in range(6):
				var angle: float = TAU * float(i) / 6.0
				var shard := prop(root, "crystal", p + Vector3(cos(angle) * r * 0.3, 1.1, sin(angle) * r * 0.3), 0.5, tinted_material(PRISM))
				var fly: Tween = shard.create_tween()
				fly.tween_property(shard, "position", p + Vector3(cos(angle + 1.4) * r * 0.85, 0.2, sin(angle + 1.4) * r * 0.85), d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				fly.parallel().tween_property(shard, "rotation", Vector3(6.0, 9.0, 0.0), d)
				fly.tween_callback(shard.queue_free)
		"rallying_quake":
			ground(root, p, r * 0.8, Ground.CRACKS, effect.tint, d, 0.05, 0.1)
		"midnight_feathers":
			ground(root, p, r, Ground.LIQUID, Color(0.42, 0.18, 0.85), d, 0.35, 0.5, 6.0, Color(0.03, 0.01, 0.07))
		"jumbo_jet":
			var pilot := Game.current.get_entity(effect.rider) as Champion
			if pilot and pilot.visual and not effect.ghost:
				mount(pilot, d)
			ground(root, p, r, Ground.RUNE, effect.tint, d, 0.05, 0.2, 6.0)
		"eye_in_the_sky":
			ground(root, p, r, Ground.RUNE, Color(0.4, 0.85, 1.0), d, 0.05, 0.25, 8.0)
			for i: int in range(effect.ticks):
				_later(root, effect.interval * float(i), send_drone.bind(root, effect.from if effect.from.is_finite() else p, p, d))
		"falling_star":
			var star := prop(root, "sun", p + Vector3(7.0, 16.0, -4.0), 1.5)
			var tail := Node3D.new()
			star.add_child(tail)
			tail.look_at_from_position(Vector3.ZERO, Vector3(-7.0, -16.0, 4.0), Vector3.UP)
			FxStyles._comet(tail, 1.6, 6.0, effect.tint)
			var fall: Tween = star.create_tween()
			fall.tween_property(star, "position", p + Vector3(0.0, 0.5, 0.0), d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fall.tween_callback(star.queue_free)


## The hit itself. Returns false when the style has no look of its own.
static func area_hit(style: String, root: Node, pos: Vector3, r: float, color: Color) -> bool:
	var p := Vector3(pos.x, 0.0, pos.z)
	match style:
		"jumbo_jet":
			ground(root, p, r * 1.08, Ground.CRACKS, Color(1.0, 0.55, 0.15), 0.14, 0.7, 0.8)
			wall(root, p, r, 1.6, color, 0.45)
			Fx.star(root, p + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.72, 0.35), 5.5, 0.32)
			Fx.shards(root, p + Vector3(0.0, 0.3, 0.0), STONE, amount(16), 8.5, 0.24)
			fling(root, p, "nut", 6, 8.0, 1.0, Color.WHITE, 0.9)
			Fx.snow_puff(root, p + Vector3(0.0, 0.3, 0.0), amount(18), 4.6, 1.2)
			_suspended(root, p, r)
		"eye_in_the_sky":
			ground(root, p, r * 1.1, Ground.CRACKS, Color(1.0, 0.5, 0.12), 0.16, 1.3, 1.0)
			ground(root, p, r, Ground.RUNE, Color(0.4, 0.85, 1.0), 0.12, 0.8, 0.6, 10.0)
			wall(root, p, r, 2.6, Color(1.0, 0.55, 0.18), 0.55)
			wall(root, p, r * 0.68, 3.8, Color(0.45, 0.85, 1.0), 0.45)
			Fx.star(root, p + Vector3(0.0, 1.4, 0.0), Color(1.0, 0.72, 0.35), 11.0, 0.4)
			Fx.burst(root, p + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.6, 0.2), amount(46), 12.0, 0.8, 0.22, -10.0)
			Fx.shards(root, p + Vector3(0.0, 0.5, 0.0), Color(0.34, 0.37, 0.45), amount(22), 11.0, 0.32)
			fling(root, p, "nut", 9, 11.0, 1.3, Color.WHITE, 1.1)
			Fx.snow_puff(root, p + Vector3(0.0, 0.5, 0.0), amount(20), 6.0, 1.7)
			Fx.flash_light(root, p, Color(1.0, 0.6, 0.25), 12.0, 14.0, 0.7)
			Game.current.shake_camera_at(p, 0.55)
			_suspended(root, p, r)
		"rallying_quake":
			ground(root, p, r * 1.08, Ground.CRACKS, color, 0.16, 0.8, 0.9)
			wall(root, p, r, 1.3, color, 0.45)
			erupt(root, p, "spike", amount(10), r, 0.95, 0.4)
			Fx.shards(root, p + Vector3(0.0, 0.3, 0.0), STONE, amount(16), 8.0, 0.22)
			Fx.snow_puff(root, p + Vector3(0.0, 0.3, 0.0), amount(16), 4.0, 1.1)
		"cataclysmic_crush":
			ground(root, p, r * 1.12, Ground.CRACKS, Color(1.0, 0.32, 0.06), 0.2, 1.7, 1.2)
			wall(root, p, r * 1.02, 3.2, Color(1.0, 0.38, 0.08), 0.65)
			wall(root, p, r * 0.7, 5.0, Color(1.0, 0.6, 0.15), 0.5)
			erupt(root, p, "spike", amount(14), r, 1.35, 0.8, null, 0.72)
			Fx.star(root, p + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.6, 0.25), 13.0, 0.45)
			Fx.burst(root, p + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.5, 0.15), amount(60), 14.0, 0.9, 0.24, -10.0)
			Fx.shards(root, p + Vector3(0.0, 0.5, 0.0), STONE, amount(34), 13.0, 0.4)
			Fx.snow_puff(root, p + Vector3(0.0, 0.5, 0.0), amount(24), 7.0, 2.0)
			Fx.flash_light(root, p, Color(1.0, 0.5, 0.2), 14.0, 16.0, 0.8)
			Game.current.shake_camera_at(p, 0.7)
		"spirit_ward":
			wall(root, p, r, 2.2, color, 0.7)
			motes(root, p, color.lightened(0.2), r * 0.8, 34, 1.3, 2.4, 0.13)
			Fx.star(root, p + Vector3(0.0, 0.9, 0.0), color.lightened(0.4), r * 2.0, 0.4)
			Fx.flash_light(root, p, color, 5.0, r * 2.5, 0.6)
		"mizrahit_groove":
			for i: int in range(2):
				_later(root, i * 0.22, func() -> void: ground(root, p, r, Ground.SOUND, color, 0.42, 0.0, 0.18))
			wall(root, p, r, 1.5, Color(1.0, 0.75, 0.25), 0.5)
			fling(root, p, "note", 14, 8.5, 0.95, Color(1.0, 0.78, 0.25))
			Fx.star(root, p + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.85, 0.4), 4.5, 0.3)
		"grand_concert":
			for i: int in range(4):
				var hue: Color = [Color(0.85, 0.25, 1.0), Color(1.0, 0.3, 0.7), Color(0.4, 0.5, 1.0), Color(1.0, 0.8, 0.3)][i]
				_later(root, i * 0.2, func() -> void:
					ground(root, p, r, Ground.SOUND, hue, 0.45, 0.0, 0.2)
					wall(root, p, r, 2.4, hue, 0.5)
					fling(root, p, "note", 9, 10.0, 1.1, hue))
				var angle: float = TAU * float(i) / 4.0
				Fx.pillar(root, p + Vector3(cos(angle), 0.0, sin(angle)) * r * 0.6, hue, 9.0, 0.9)
			ground(root, p, r, Ground.RUNE, color, 0.2, 0.7, 0.5, 5.0)
			Fx.star(root, p + Vector3(0.0, 1.5, 0.0), color.lightened(0.3), 11.0, 0.45)
			Fx.flash_light(root, p, color, 10.0, 14.0, 0.8)
			Game.current.shake_camera_at(p, 0.45)
		"coffee_break":
			ground(root, p, r * 1.06, Ground.LIQUID, Color(0.72, 0.42, 0.17), 0.3, 1.5, 0.8, 6.0, Color(0.17, 0.07, 0.02))
			Fx.burst(root, p + Vector3(0.0, 0.4, 0.0), Color(0.55, 0.30, 0.12), amount(26), 7.0, 0.6, 0.18, -13.0)
			_steam(root, p, r, Color(0.95, 0.90, 0.84, 0.30))
			wall(root, p, r, 0.8, Color(0.95, 0.6, 0.25), 0.4)
		"sugar_surge":
			ground(root, p, r * 1.06, Ground.LIQUID, Color(0.50, 0.58, 1.0), 0.28, 1.4, 0.7, 6.0, Color(0.20, 0.10, 0.62))
			wall(root, p, r, 1.8, Color(0.5, 0.6, 1.0), 0.5)
			Fx.burst(root, p + Vector3(0.0, 0.6, 0.0), Color(0.55, 0.7, 1.0), amount(34), 9.0, 0.7, 0.17, -12.0)
			motes(root, p, Color(0.7, 0.8, 1.0), r * 0.8, 30, 1.2, 2.6, 0.10)
			Fx.star(root, p + Vector3(0.0, 1.0, 0.0), Color(0.7, 0.8, 1.0), 4.5, 0.3)
		"the_grand_feast":
			wall(root, p, r, 2.4, color, 0.6)
			ground(root, p, r * 1.05, Ground.CRACKS, color, 0.18, 0.6, 0.7)
			fling(root, p + Vector3(0.0, 1.2, 0.0), "pastry", 16, 9.5, 1.25)
			fling(root, p + Vector3(0.0, 1.2, 0.0), "can", 9, 8.5, 0.85)
			motes(root, p, color.lightened(0.2), r * 0.8, 36, 1.4, 2.8, 0.14)
			Fx.star(root, p + Vector3(0.0, 1.8, 0.0), color.lightened(0.3), 9.0, 0.4)
			Fx.snow_puff(root, p + Vector3(0.0, 0.4, 0.0), amount(20), 6.0, 1.6)
			Fx.flash_light(root, p, color, 9.0, 13.0, 0.7)
			Game.current.shake_camera_at(p, 0.55)
		"charming_step":
			erupt(root, p, "crystal", amount(14), r, 1.15, 0.5, tinted_material(PRISM), 0.7)
			wall(root, p, r, 1.7, PRISM, 0.5)
			Fx.shards(root, p + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.72, 0.92), amount(20), 8.0, 0.18)
			Fx.star(root, p + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.8, 1.0), 6.0, 0.35)
			Fx.flash_light(root, p, PRISM, 6.0, r * 2.5, 0.5)
		"roll_up":
			quills_out(root, p, r, 20)
			wall(root, p, r, 1.4, color, 0.35)
			ground(root, p, r * 1.03, Ground.CRACKS, Color(1.0, 0.86, 0.30), 0.12, 0.45, 0.5)
			Fx.star(root, p + Vector3(0.0, 0.9, 0.0), color.lightened(0.3), 4.2, 0.28)
			Fx.snow_puff(root, p + Vector3(0.0, 0.2, 0.0), amount(12), 3.2, 0.9)
		"midnight_feathers":
			var count: int = amount(22)
			for i: int in range(count):
				var angle: float = TAU * (float(i) + randf() * 0.5) / float(count)
				var out := Vector3(cos(angle), 0.0, sin(angle))
				var quill := prop(root, "feather", p + out * 0.5 + Vector3(0.0, 1.0, 0.0), 1.5)
				quill.rotation = Vector3(-0.12, atan2(-out.x, -out.z), randf_range(-0.6, 0.6))
				var fly: Tween = quill.create_tween()
				fly.tween_property(quill, "position", p + out * r * randf_range(0.84, 1.0) + Vector3(0.0, 0.28, 0.0), 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				fly.parallel().tween_property(quill, "rotation:x", -0.75, 0.17).set_ease(Tween.EASE_IN)
				fly.tween_interval(0.35 + randf() * 0.25)
				fly.tween_property(quill, "scale", Vector3.ONE * 0.02, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
				fly.tween_callback(quill.queue_free)
			wall(root, p, r, 1.9, color, 0.45)
			wall(root, p, r * 0.75, 2.8, Color(0.30, 0.10, 0.75), 0.5)
			ground(root, p, r * 1.05, Ground.CRACKS, color, 0.14, 0.45, 0.6)
			fling(root, p + Vector3(0.0, 0.8, 0.0), "feather", 14, 7.5, 1.0, Color.WHITE, 1.3, -5.0)
			Fx.star(root, p + Vector3(0.0, 1.2, 0.0), color.lightened(0.25), 5.5, 0.32)
			Fx.flash_light(root, p, color, 5.0, r * 2.5, 0.45)
			Game.current.shake_camera_at(p, 0.22)
		_:
			return false
	return true


## A propeller at full speed: lying like that of a drone, or standing like that of an airplane.
static func _spin(parent: Node3D, pos: Vector3, size: float, lying: bool) -> void:
	var hub := Node3D.new()
	parent.add_child(hub)
	hub.position = pos
	hub.rotation.x = PI * 0.5 if lying else 0.0
	var blades := prop(hub, "propeller", Vector3.ZERO, size)
	blades.create_tween().set_loops().tween_property(blades, "rotation:z", TAU, 0.13).as_relative()


static func _jumbo(parent: Node, pos: Vector3, size: float) -> MeshInstance3D:
	var plane := prop(parent, "jumbo", pos, size)
	for side: float in [-1.0, 1.0]:
		_spin(plane, Vector3(side, 0.74, -0.66), 0.62, false)
		var smoke := Node3D.new()
		plane.add_child(smoke)
		smoke.position = Vector3(side, 0.74, 0.2)
		FxStyles._trail(smoke, Color(1.0, 0.80, 0.55), 0.13)
	return plane


## Oran sits on his elephant plane as long as he is in the air.
static func mount(champion: Champion, seconds: float) -> void:
	var plane := _jumbo(champion.visual, Vector3(0.0, -0.30, 0.0), 0.2)
	var tween: Tween = plane.create_tween()
	tween.tween_property(plane, "scale", Vector3.ONE * 1.05, minf(0.14, seconds * 0.3)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(0.01, seconds - 0.14))
	tween.tween_callback(plane.queue_free)


## The pilot has jumped off, and the elephant flies on, up and away.
static func _fly_on(root: Node, pos: Vector3, forward: Vector3) -> void:
	var ahead := Vector3(forward.x, 0.0, forward.z).normalized()
	var plane := _jumbo(root, pos + Vector3(0.0, 0.5, 0.0), 1.05 * Champion.BUILD)
	plane.rotation = Vector3(0.12, atan2(-ahead.x, -ahead.z), 0.0)
	var tween: Tween = plane.create_tween()
	tween.tween_property(plane, "position", pos + ahead * 17.0 + Vector3(0.0, 12.0, 0.0), 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(plane, "rotation:x", 0.62, 0.5).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(plane, "rotation:z", 0.5, 0.9).set_trans(Tween.TRANS_SINE)
	tween.parallel().tween_property(plane, "scale", Vector3.ONE * 0.25, 0.35).set_delay(0.65)
	tween.tween_callback(plane.queue_free)


## A drone sets off where the order was given, lights up the ground on its way and dives at the end of `seconds`.
static func send_drone(root: Node, from: Vector3, to: Vector3, seconds: float) -> void:
	var way := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var ahead: Vector3 = way.normalized() if way.length() > 0.5 else Vector3.FORWARD
	var drone := prop(root, "drone", Vector3(from.x, 3.2, from.z) + ahead, 0.3)
	drone.rotation = Vector3(-0.22, atan2(-ahead.x, -ahead.z), 0.0)
	for corner: Vector2 in [Vector2(0.66, -0.56), Vector2(-0.66, -0.56), Vector2(0.66, 0.56), Vector2(-0.66, 0.56)]:
		_spin(drone, Vector3(corner.x, 0.62, corner.y), 0.62, true)
	var beam := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.10
	cone.bottom_radius = 1.5
	cone.height = 3.6
	cone.radial_segments = 24
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	beam.mesh = cone
	beam.material_override = shell_material(Shell.WALL, Color(0.45, 0.88, 1.0))
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drone.add_child(beam)
	beam.position.y = -1.7
	if Settings.effective_quality() != Settings.Quality.LOW:
		var lamp := SpotLight3D.new()
		lamp.light_color = Color(0.55, 0.9, 1.0)
		lamp.light_energy = 9.0
		lamp.spot_range = 12.0
		lamp.spot_angle = 24.0
		drone.add_child(lamp)
		lamp.rotation.x = -PI * 0.5 + 0.22
	FxStyles._trail(drone, Color(0.55, 0.9, 1.0), 0.14)
	var cruise: float = maxf(0.05, seconds * 0.80)
	var fly: Tween = drone.create_tween()
	fly.tween_property(drone, "position", to + Vector3(0.0, 6.2, 0.0), cruise).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fly.parallel().tween_property(drone, "scale", Vector3.ONE * 1.7, minf(0.25, cruise)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	fly.tween_callback(beam.hide)
	fly.tween_property(drone, "position", to + Vector3(0.0, 0.3, 0.0), maxf(0.05, seconds * 0.20)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fly.parallel().tween_property(drone, "rotation:x", -1.25, maxf(0.04, seconds * 0.14))
	fly.tween_callback(drone.queue_free)


## What he says about elephants goes for everybody: over the first hero stunned by him stands what has happened.
static func _suspended(root: Node, p: Vector3, r: float) -> void:
	_later(root, 0.14, func() -> void:
		for champion: Champion in Game.current.champions:
			if champion.status_flags & GameConst.FLAG_STUNNED and champion.planar_distance_to_point(p) <= r + 1.0 and Game.current.sight.shows(champion):
				var at: Vector3 = champion.display_position()
				shout_word(root, "SUSPENDED", at + Vector3(0.0, 2.0, 0.0), at + Vector3(0.0, 5.6, 0.0), Color(1.0, 0.45, 0.12), 0.62)
				return)


static func _later(node: Node, delay: float, action: Callable) -> void:
	if delay <= 0.0:
		action.call()
		return
	node.get_tree().create_timer(delay, false).timeout.connect(func() -> void:
		if is_instance_valid(node) and Game.current != null:
			action.call())


static func _steam(parent: Node, pos: Vector3, radius: float, color: Color) -> void:
	var particles := Fx._particles(amount(18), 1.3, 1.6, 0.9)
	particles.explosiveness = 0.2
	particles.spread = 15.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	particles.emission_sphere_radius = radius * 0.7
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 1.3
	quad.material = Fx.soft_material(color, false)
	particles.mesh = quad
	parent.add_child(particles)
	particles.position = pos + Vector3(0.0, 0.4, 0.0)
	particles.emitting = true
	Fx._auto_free(particles, 3.4)


# --- Projectiles and beams ------------------------------------------------------------------------

## Builds the flying part of an ability. Returns false for styles handled by FxStyles.
static func build_projectile(parent: Node3D, style: String, color: Color) -> bool:
	match style:
		"solar_orb":
			var sun := prop(parent, "sun", Vector3.ZERO, 0.95)
			sun.create_tween().set_loops().tween_property(sun, "rotation:y", TAU, 0.8).as_relative()
			FxStyles._orb(parent, 0.42, Color(1.0, 0.72, 0.2), true, true)
		"rock_powerchord":
			for i: int in range(3):
				var arc := MeshInstance3D.new()
				var plane := PlaneMesh.new()
				plane.size = Vector2.ONE * (2.6 - 0.55 * float(i))
				arc.mesh = plane
				var material: ShaderMaterial = Fx.fx_material("fx_slash", Color(1.0, 0.22 + 0.12 * i, 0.25 + 0.2 * i))
				material.set_shader_parameter("progress", 0.42)
				arc.material_override = material
				arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				arc.position = Vector3(0.0, 0.05 * i, 0.55 + 0.55 * i)
				parent.add_child(arc)
			var note := prop(parent, "note", Vector3(0.0, -0.1, 0.0), 1.0, Fx.emissive_material(Color(1.0, 0.35, 0.45), 3.0))
			note.create_tween().set_loops().tween_property(note, "rotation:y", TAU, 0.5).as_relative()
			FxStyles._orb(parent, 0.24, color, true, true)
		"tactical_decree":
			FxStyles._arrow(parent, 1.7, Color(0.3, 1.0, 0.62), true, 0.13)
			for i: int in range(3):
				var ring := MeshInstance3D.new()
				var torus := TorusMesh.new()
				torus.inner_radius = 0.30 + 0.10 * i
				torus.outer_radius = torus.inner_radius + 0.05
				torus.rings = 20
				torus.ring_segments = 5
				ring.mesh = torus
				ring.material_override = Fx.emissive_material(Color(0.35, 1.0, 0.7), 3.0)
				ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ring.rotation.x = PI * 0.5
				ring.position.z = -0.35 + 0.45 * i
				parent.add_child(ring)
		"energy_drink_toss":
			var can := prop(parent, "can", Vector3.ZERO, 1.7)
			can.create_tween().set_loops().tween_property(can, "rotation:x", TAU, 0.32).as_relative()
			FxStyles._comet(parent, 0.9, 2.6, color)
			FxStyles._trail(parent, Color(0.6, 1.0, 0.7), 0.12)
		"flying_wrench":
			var wrench := prop(parent, "wrench", Vector3.ZERO, 1.25)
			wrench.create_tween().set_loops().tween_property(wrench, "rotation:y", -TAU, 0.26).as_relative()
			for turn: float in [0.0, PI]:  # The circle its two ends draw into the air.
				var arc := MeshInstance3D.new()
				var disc := PlaneMesh.new()
				disc.size = Vector2.ONE * 2.7
				arc.mesh = disc
				var streak: ShaderMaterial = Fx.fx_material("fx_slash", Color(1.0, 0.58, 0.20))
				streak.set_shader_parameter("progress", 0.45)
				arc.material_override = streak
				arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				arc.rotation.y = turn
				wrench.add_child(arc)
			FxStyles._trail(parent, Color(1.0, 0.70, 0.30), 0.13)
		"oran_attack":
			var nut := prop(parent, "nut", Vector3.ZERO, 1.15)
			nut.create_tween().set_loops().tween_property(nut, "rotation", Vector3(TAU, 0.0, TAU), 0.32).as_relative()
			FxStyles._orb(parent, 0.13, Color(1.0, 0.62, 0.22), false, true)
			FxStyles._trail(parent, Color(1.0, 0.70, 0.32), 0.09)
		"rotem_attack":
			prop(parent, "quill", Vector3.ZERO, 1.35)
			FxStyles._trail(parent, Color(1.0, 0.90, 0.45), 0.09)
		"lemon_quill":
			var shot := prop(parent, "lemon_quill", Vector3.ZERO, 1.45)
			shot.create_tween().set_loops().tween_property(shot, "rotation:z", TAU, 0.35).as_relative()
			FxStyles._comet(parent, 0.95, 3.0, Color(1.0, 0.86, 0.20))
			FxStyles._trail(parent, Color(1.0, 0.93, 0.45), 0.14)
			var juice := CPUParticles3D.new()  # It drips.
			juice.amount = amount(24)
			juice.lifetime = 0.5
			juice.local_coords = false
			juice.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			juice.emission_sphere_radius = 0.3
			juice.gravity = Vector3(0.0, -9.0, 0.0)
			juice.initial_velocity_max = 1.6
			juice.mesh = Fx._spark_mesh(Color(1.0, 0.92, 0.35), 0.10, true)
			juice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(juice)
		"jachnun_roll":
			# It rolls on the ground, although the shot itself flies at chest height.
			var roll := prop(parent, "jachnun", Vector3(0.0, -0.45, 0.0), 1.0)
			roll.create_tween().set_loops().tween_property(roll, "rotation:x", -TAU, 0.30).as_relative()
			for hot: bool in [true, false]:
				var cloud := CPUParticles3D.new()
				cloud.amount = amount(26 if hot else 18)
				cloud.lifetime = 0.7 if hot else 0.45
				cloud.local_coords = false
				cloud.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
				cloud.emission_box_extents = Vector3(0.9, 0.1, 0.1)
				cloud.direction = Vector3.UP
				cloud.spread = 30.0
				cloud.gravity = Vector3(0.0, 1.8 if hot else -3.0, 0.0)
				cloud.initial_velocity_min = 0.4
				cloud.initial_velocity_max = 1.4 if hot else 2.6
				cloud.scale_amount_min = 0.5
				cloud.scale_amount_max = 1.1
				var puff := QuadMesh.new()
				puff.size = Vector2.ONE * (0.95 if hot else 0.6)
				puff.material = Fx.soft_material(Color(1.0, 0.93, 0.80, 0.30) if hot else Color(0.92, 0.95, 1.0, 0.45), false)
				cloud.mesh = puff
				cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(cloud)
				cloud.position = Vector3(0.0, 0.15 if hot else -0.95, 0.35)
		_:
			return false
	return true


static func projectile_end(style: String, pos: Vector3, color: Color) -> void:
	var root: Node3D = Game.current.local_fx_root()
	var p := Vector3(pos.x, 0.0, pos.z)
	match style:
		"solar_orb":
			wall(root, p, 1.7, 1.5, Color(1.0, 0.62, 0.15), 0.4)
			Fx.star(root, pos, Color(1.0, 0.85, 0.4), 4.6, 0.32)
			Fx.burst(root, pos, Color(1.0, 0.7, 0.2), amount(26), 8.0, 0.5, 0.17)
			Fx.flash_light(root, pos, Color(1.0, 0.7, 0.3), 6.0, 7.0, 0.4)
		"rock_powerchord":
			ground(root, p, 1.8, Ground.SOUND, Color(1.0, 0.3, 0.35), 0.35, 0.0, 0.15)
			fling(root, pos, "note", 5, 6.0, 0.7, Color(1.0, 0.4, 0.5))
			Fx.star(root, pos, Color(1.0, 0.45, 0.5), 3.6, 0.28)
		"flying_wrench":
			Fx.star(root, pos, Color(1.0, 0.75, 0.4), 3.4, 0.28)
			Fx.burst(root, pos, Color(1.0, 0.72, 0.3), amount(22), 9.0, 0.45, 0.13, -12.0)
			fling(root, p + Vector3(0.0, 0.5, 0.0), "nut", 4, 6.0, 0.9)
		"lemon_quill":
			ground(root, p, 1.7, Ground.LIQUID, Color(1.0, 0.90, 0.25), 0.16, 0.8, 0.5, 6.0, Color(0.75, 0.52, 0.02))
			Fx.star(root, pos, Color(1.0, 0.92, 0.45), 4.0, 0.3)
			Fx.burst(root, pos, Color(1.0, 0.90, 0.30), amount(30), 8.5, 0.6, 0.15, -12.0)
			fling(root, p + Vector3(0.0, 0.5, 0.0), "lemon_slice", 6, 6.5, 0.85)
		"jachnun_roll":
			# Grated tomato, and flakes everywhere.
			ground(root, p, 1.8, Ground.LIQUID, Color(1.0, 0.24, 0.10), 0.18, 0.9, 0.5, 6.0, Color(0.45, 0.03, 0.01))
			Fx.burst(root, p + Vector3(0.0, 0.7, 0.0), Color(1.0, 0.70, 0.25), amount(30), 8.0, 0.6, 0.17, -12.0)
			fling(root, p + Vector3(0.0, 0.3, 0.0), "jachnun", 6, 7.0, 0.26)
			Fx.star(root, p + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.75, 0.4), 3.4, 0.28)
			Fx.snow_puff(root, p + Vector3(0.0, 0.3, 0.0), amount(10), 3.0, 0.8)
		"tactical_decree":
			Fx.star(root, pos, color.lightened(0.3), 3.2, 0.28)
			Fx.burst(root, pos, color, amount(16), 7.0, 0.4, 0.14)
		"energy_drink_toss":
			ground(root, p, 1.7, Ground.LIQUID, Color(0.4, 1.0, 0.45), 0.2, 0.8, 0.5, 6.0, Color(0.05, 0.45, 0.16))
			Fx.burst(root, pos, Color(0.4, 1.0, 0.5), amount(30), 8.0, 0.6, 0.16, -12.0)
			motes(root, p, Color(0.6, 1.0, 0.7), 0.9, 14, 0.9)
			Fx.star(root, pos, Color(0.6, 1.0, 0.6), 3.6, 0.28)


static func beam_charge(beam: BeamEffect) -> void:
	var root: Node3D = Game.current.local_fx_root()
	var pos := Vector3(beam.global_position.x, 0.0, beam.global_position.z)
	if beam.style == "plastic_chair":
		swing_chair(root, pos, beam.direction, beam.length, beam.width, beam.charge)
		return
	var gather := Fx._particles(amount(26), 0.1, beam.charge * 0.7, 0.0)
	gather.explosiveness = 0.0
	gather.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	gather.emission_sphere_radius = 2.4
	gather.radial_accel_min = -16.0
	gather.radial_accel_max = -9.0
	gather.damping_min = 0.0
	gather.damping_max = 0.0
	gather.mesh = Fx._spark_mesh(beam.tint, 0.12, true)
	root.add_child(gather)
	gather.position = pos + (beam.direction * 0.8 + Vector3(0.0, 1.1, 0.0)) * Champion.BUILD
	gather.emitting = true
	Fx._auto_free(gather, beam.charge + 0.6)


static func beam_fire(beam: BeamEffect) -> void:
	var root: Node3D = Game.current.local_fx_root()
	var from := Vector3(beam.global_position.x, 0.0, beam.global_position.z)
	if beam.cone > 0.0:
		shout(root, from, beam.direction, beam.length, beam.cone, beam.tint)
		return
	if beam.style == "plastic_chair":
		chair_lands(root, from, beam.direction, beam.length, beam.width, beam.tint)
		return
	var steps: int = 5
	for i: int in range(steps):
		var p: Vector3 = from + beam.direction * beam.length * (float(i) + 0.6) / float(steps)
		_later(root, i * 0.035, func() -> void:
			ground(root, p, beam.width * 0.95, Ground.CRACKS, beam.tint, 0.12, 0.6, 0.7)
			wall(root, p, beam.width * 0.9, 1.6, beam.tint, 0.4)
			motes(root, p, beam.tint.lightened(0.2), beam.width * 0.7, 10, 0.9, 2.2, 0.12))
	var end: Vector3 = from + beam.direction * beam.length + Vector3(0.0, 1.0, 0.0)
	Fx.star(root, from + (beam.direction * 0.9 + Vector3(0.0, 1.1, 0.0)) * Champion.BUILD, beam.tint.lightened(0.4), 6.5, 0.4)
	Fx.star(root, end, beam.tint.lightened(0.3), 6.0, 0.4)
	Fx.burst(root, end, beam.tint, amount(30), 11.0, 0.6, 0.2)
	Fx.flash_light(root, from + beam.direction * beam.length * 0.5, beam.tint, 10.0, beam.length * 0.8, 0.5)
