class_name Arena
extends Node3D
## The battlefield. The layout is defined as data in `_define_layout()` and used to build
## collision, the navigation mesh (baked at runtime), decorations and the minimap.
## The map is point-symmetric around the origin so both teams play on equal terms.

signal navigation_ready

const HALF_X: float = 66.0
const HALF_Z: float = 34.0
const LANE_HALF_WIDTH: float = 12.1
const FOUNTAIN_X: float = 58.5
const NEXUS_X: float = 50.0
const INNER_TOWER: Vector2 = Vector2(-38.0, 0.0)
const OUTER_TOWER: Vector2 = Vector2(-22.0, 0.0)
const DECK_HALF_WIDTH: float = LANE_HALF_WIDTH + 2.0
const BASE_START_X: float = 50.5
const BASE_HALF_Z: float = 17.1
const BAY: float = 13.0
const FLOOR_SHADER: Shader = preload("res://assets/shaders/arena_floor.gdshader")
const MIST_SHADER: Shader = preload("res://assets/shaders/mist.gdshader")

## Build decorations (trees, rocks, grass). Disabled automatically on headless servers.
@export var build_decorations: bool = true

## Obstacles: {"type": "box", "center": Vector2, "size": Vector2} or {"type": "circle", "center": Vector2, "radius": float}
var obstacles: Array[Dictionary] = []
## Visual-only tall grass patches: {"center": Vector2, "size": Vector2}
var brushes: Array[Dictionary] = []
var nav_ready: bool = false

@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var obstacles_root: Node3D = $Obstacles
@onready var decorations_root: Node3D = $Decorations
@onready var ground: MeshInstance3D = $Ground


func _ready() -> void:
	_define_layout()
	_build_collision()
	_setup_ground()
	if build_decorations and DisplayServer.get_name() != "headless":
		_build_decorations()
		_build_fountains()
		apply_quality()
		Settings.quality_changed.connect(apply_quality)
	bake_navigation()


# --- Layout -----------------------------------------------------------------------------

func _define_layout() -> void:
	obstacles.clear()
	brushes.clear()
	# One wide lane across the Mammoth Bridge; every edge follows LANE_HALF_WIDTH and BASE_HALF_Z.
	var rail: float = LANE_HALF_WIDTH + 1.0
	var wall: float = BASE_HALF_Z + 1.5
	# Continuous bridge railings/abyss walls along the single lane (North and South)
	_add_mirrored_box(Vector2(0.0, rail), Vector2(104.0, 2.0))
	# Base containment walls opening around the fountains/nexuses
	_add_mirrored_box(Vector2(-58.5, wall), Vector2(16.0, 3.0))
	_add_mirrored_box(Vector2(-58.5, -wall), Vector2(16.0, 3.0))
	_add_mirrored_box(Vector2(-HALF_X, 0.0), Vector2(3.0, BASE_HALF_Z * 2.0 + 5.0))
	# Base transition pillars
	_add_mirrored_circle(Vector2(-52.0, rail), 2.0)
	_add_mirrored_circle(Vector2(-52.0, -rail), 2.0)

	# Corner walls between the bridge railings and the base walls (closes the way off the bridge).
	var plug := Vector2(1.5, BASE_HALF_Z - LANE_HALF_WIDTH - 1.0)
	var plug_z: float = (BASE_HALF_Z + LANE_HALF_WIDTH + 2.0) * 0.5
	_add_mirrored_box(Vector2(-51.25, plug_z), plug)
	_add_mirrored_box(Vector2(-51.25, -plug_z), plug)

	# ARAM Lane Bushes (along North side of the bridge, opposite Health Relics)
	for bush: Vector2 in [Vector2(-14.0, 10.0), Vector2(0.0, 8.0), Vector2(14.0, 10.0)]:  # Where along the lane, and how long.
		brushes.append({"center": Vector2(bush.x, LANE_HALF_WIDTH - 4.0), "size": Vector2(bush.y, 3.6)})


static func relic_positions() -> Array[Vector3]:
	const Z: float = 3.8 - LANE_HALF_WIDTH
	return [Vector3(-24.0, 0.0, Z), Vector3(-8.0, 0.0, Z), Vector3(8.0, 0.0, Z), Vector3(24.0, 0.0, Z)]


func is_in_brush(pos: Vector3) -> bool:
	return get_brush_index(pos) != -1


func get_brush_index(pos: Vector3) -> int:
	var p := Vector2(pos.x, pos.z)
	for i: int in range(brushes.size()):
		var b: Dictionary = brushes[i]
		var center: Vector2 = b["center"]
		var size: Vector2 = b["size"]
		var half: Vector2 = size * 0.5
		if absf(p.x - center.x) <= half.x and absf(p.y - center.y) <= half.y:
			return i
	return -1


func _add_mirrored_box(center: Vector2, size: Vector2) -> void:
	obstacles.append({"type": "box", "center": center, "size": size})
	obstacles.append({"type": "box", "center": -center, "size": size})


func _add_mirrored_circle(center: Vector2, circle_radius: float) -> void:
	obstacles.append({"type": "circle", "center": center, "radius": circle_radius})
	obstacles.append({"type": "circle", "center": -center, "radius": circle_radius})


static func team_sign(team: int) -> float:
	return -1.0 if team == GameConst.TEAM_BLUE else 1.0


## The place behind the great crystal of a team, from edge to edge.
static func is_base(team: int, point: Vector3) -> bool:
	return point.x * team_sign(team) >= BASE_START_X


static func fountain_position(team: int) -> Vector3:
	return Vector3(FOUNTAIN_X * team_sign(team), 0.0, 0.0)


static func nexus_position(team: int) -> Vector3:
	return Vector3(NEXUS_X * team_sign(team), 0.0, 0.0)


static func minion_spawn_position(team: int) -> Vector3:
	return Vector3((NEXUS_X - 4.5) * team_sign(team), 0.0, 0.0)


## Positions of every structure: [{kind: "tower"|"nexus", team, tier, pos}]
static func structure_layout() -> Array[Dictionary]:
	var layout: Array[Dictionary] = []
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var mirror: float = 1.0 if team == GameConst.TEAM_BLUE else -1.0
		layout.append({"kind": "tower", "team": team, "tier": 1, "pos": Vector3(OUTER_TOWER.x * mirror, 0.0, OUTER_TOWER.y * mirror)})
		layout.append({"kind": "tower", "team": team, "tier": 2, "pos": Vector3(INNER_TOWER.x * mirror, 0.0, INNER_TOWER.y * mirror)})
		layout.append({"kind": "nexus", "team": team, "tier": 3, "pos": nexus_position(team)})
		layout.append({"kind": "frostgate", "team": team, "tier": 0, "pos": Vector3(-54.0 * mirror, 0.0, -2.5 * mirror)})
	return layout


## Lane path for minions of `team`, from their base to the enemy nexus.
static func lane_waypoints(team: int) -> PackedVector3Array:
	var direction: float = 1.0 if team == GameConst.TEAM_BLUE else -1.0
	var points := PackedVector3Array()
	for x: float in [-44.0, -30.0, -12.0, 0.0, 12.0, 30.0, 44.0, NEXUS_X]:
		points.append(Vector3(x * direction, 0.0, 0.0))
	return points


static func clamp_to_bounds(point: Vector3) -> Vector3:
	return Vector3(clampf(point.x, -HALF_X + 0.5, HALF_X - 0.5), 0.0, clampf(point.z, -HALF_Z + 0.5, HALF_Z - 0.5))


# --- Collision ------------------------------------------------------------------------------

func _build_collision() -> void:
	for obstacle: Dictionary in obstacles:
		var body := StaticBody3D.new()
		body.collision_layer = GameConst.LAYER_WORLD
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var center: Vector2 = obstacle["center"]
		if obstacle["type"] == "box":
			var box := BoxShape3D.new()
			var size: Vector2 = obstacle["size"]
			box.size = Vector3(size.x, 4.0, size.y)
			shape.shape = box
		else:
			var cylinder := CylinderShape3D.new()
			cylinder.radius = float(obstacle["radius"])
			cylinder.height = 4.0
			shape.shape = cylinder
		body.add_child(shape)
		body.position = Vector3(center.x, 2.0, center.y)
		obstacles_root.add_child(body)
	# Map boundary walls.
	var walls: Array = [
		[Vector3(0.0, 2.0, -HALF_Z - 1.0), Vector3(HALF_X * 2.0 + 4.0, 4.0, 2.0)],
		[Vector3(0.0, 2.0, HALF_Z + 1.0), Vector3(HALF_X * 2.0 + 4.0, 4.0, 2.0)],
		[Vector3(-HALF_X - 1.0, 2.0, 0.0), Vector3(2.0, 4.0, HALF_Z * 2.0 + 4.0)],
		[Vector3(HALF_X + 1.0, 2.0, 0.0), Vector3(2.0, 4.0, HALF_Z * 2.0 + 4.0)],
	]
	for wall: Array in walls:
		var body := StaticBody3D.new()
		body.collision_layer = GameConst.LAYER_WORLD
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = wall[1]
		shape.shape = box
		body.add_child(shape)
		body.position = wall[0]
		obstacles_root.add_child(body)


# --- Navigation ------------------------------------------------------------------------------

func bake_navigation() -> void:
	var nav_mesh := NavigationMesh.new()
	nav_mesh.agent_radius = 0.6
	nav_mesh.agent_height = 2.0
	nav_mesh.agent_max_climb = 0.4
	nav_mesh.cell_size = 0.25
	nav_mesh.cell_height = 0.25
	nav_mesh.edge_max_error = 1.0
	nav_mesh.region_min_size = 2.0
	var source := NavigationMeshSourceGeometryData3D.new()
	# Only the bridge deck and the two bases are walkable; everything else is the abyss.
	for rect: Rect2 in walkable_rects():
		var a := Vector3(rect.position.x, 0.0, rect.position.y)
		var b := Vector3(rect.end.x, 0.0, rect.position.y)
		var c := Vector3(rect.end.x, 0.0, rect.end.y)
		var d := Vector3(rect.position.x, 0.0, rect.end.y)
		# Both windings so the ground is walkable regardless of face orientation.
		source.add_faces(PackedVector3Array([a, b, c, a, c, d, a, c, b, a, d, c]), Transform3D.IDENTITY)
	for obstacle: Dictionary in obstacles:
		source.add_projected_obstruction(obstacle_outline(obstacle), -1.0, 5.0, false)
	for structure: Dictionary in structure_layout():
		if structure["kind"] == "frostgate":
			continue  # Champions step onto the gate, so it must stay walkable.
		var pos: Vector3 = structure["pos"]
		var r: float = 1.25 if structure["kind"] == "tower" else 2.4
		source.add_projected_obstruction(_circle_outline(Vector2(pos.x, pos.z), r, 12), -1.0, 5.0, false)
	NavigationServer3D.bake_from_source_geometry_data(nav_mesh, source)
	nav_region.navigation_mesh = nav_mesh
	# The navigation map synchronizes on the next physics frames.
	for i: int in range(2):
		if not is_inside_tree():
			return  # The match was left while the map was still loading.
		await get_tree().physics_frame
	nav_ready = true
	navigation_ready.emit()


static func walkable_rects() -> Array[Rect2]:
	var base_length: float = HALF_X - 1.5 - BASE_START_X
	return [
		Rect2(-BASE_START_X - 2.0, -LANE_HALF_WIDTH, (BASE_START_X + 2.0) * 2.0, LANE_HALF_WIDTH * 2.0),
		Rect2(-HALF_X + 1.5, -BASE_HALF_Z, base_length, BASE_HALF_Z * 2.0),
		Rect2(BASE_START_X, -BASE_HALF_Z, base_length, BASE_HALF_Z * 2.0),
	]


func obstacle_outline(obstacle: Dictionary) -> PackedVector3Array:
	var center: Vector2 = obstacle["center"]
	if obstacle["type"] == "box":
		var half: Vector2 = obstacle["size"] * 0.5
		return PackedVector3Array([
			Vector3(center.x - half.x, 0.0, center.y - half.y),
			Vector3(center.x + half.x, 0.0, center.y - half.y),
			Vector3(center.x + half.x, 0.0, center.y + half.y),
			Vector3(center.x - half.x, 0.0, center.y + half.y),
		])
	return _circle_outline(center, float(obstacle["radius"]), 14)


static func _circle_outline(center: Vector2, circle_radius: float, segments: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i: int in range(segments):
		var angle: float = TAU * float(i) / float(segments)
		points.append(Vector3(center.x + cos(angle) * circle_radius, 0.0, center.y + sin(angle) * circle_radius))
	return points


func navigation_polygon_count() -> int:
	return nav_region.navigation_mesh.get_polygon_count() if nav_region.navigation_mesh else 0


# --- Visuals ------------------------------------------------------------------------------------

var _placed: Dictionary = {}
var _floor: ShaderMaterial
var _mirror := IceMirror.new()
var _torches: Array[OmniLight3D] = []
var _mists: Array[MeshInstance3D] = []


func _setup_ground() -> void:
	ground.visible = false
	var material := ShaderMaterial.new()
	material.shader = FLOOR_SHADER
	_floor = material
	_mirror.floor_material = material
	add_child(_mirror)
	material.set_shader_parameter("albedo_tex", preload("res://assets/textures/paving_albedo.png"))
	material.set_shader_parameter("normal_tex", preload("res://assets/textures/paving_normal.png"))
	material.set_shader_parameter("noise_tex", ModelLib.NOISE)
	material.set_shader_parameter("blue_team", GameConst.team_color(GameConst.TEAM_BLUE))
	material.set_shader_parameter("red_team", GameConst.team_color(GameConst.TEAM_RED))
	material.set_shader_parameter("emblem_tex", preload("res://assets/textures/emblem.png"))
	material.set_shader_parameter("lane_half", LANE_HALF_WIDTH)
	material.set_shader_parameter("base_half", BASE_HALF_Z)
	var base_width: float = HALF_X + 3.0 - BASE_START_X
	for rect: Rect2 in [
		Rect2(-BASE_START_X, -DECK_HALF_WIDTH, BASE_START_X * 2.0, DECK_HALF_WIDTH * 2.0),
		Rect2(-HALF_X - 3.0, -BASE_HALF_Z - 3.5, base_width, BASE_HALF_Z * 2.0 + 7.0),
		Rect2(BASE_START_X, -BASE_HALF_Z - 3.5, base_width, BASE_HALF_Z * 2.0 + 7.0),
	]:
		var plane := PlaneMesh.new()
		plane.size = rect.size
		var deck := MeshInstance3D.new()
		deck.mesh = plane
		deck.material_override = material
		deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		deck.position = Vector3(rect.get_center().x, 0.0, rect.get_center().y)
		ground.get_parent().add_child(deck)


## Queues one prop; every prop kind becomes a single MultiMesh. `yaw` is in degrees.
func _place(prop: String, pos: Vector3, yaw: float = 0.0, size: Vector3 = Vector3.ONE) -> void:
	if not _placed.has(prop):
		_placed[prop] = [] as Array[Transform3D]
	_placed[prop].append(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)).scaled_local(size), pos))


func _torch(pos: Vector3, reach: float, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.56, 0.22)
	light.light_energy = energy
	light.set_meta("energy", energy)
	light.omni_range = reach
	light.omni_attenuation = 1.3
	light.light_specular = 0.6
	light.light_volumetric_fog_energy = 1.6
	light.position = pos
	decorations_root.add_child(light)
	_torches.append(light)


func _build_decorations() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	# Railings, torch posts and bridge flanks, one bay at a time. The camera looks from +z and -x, so those sides stay low.
	var rail: float = LANE_HALF_WIDTH + 1.0
	for bay: int in range(8):
		var x0: float = -52.0 + BAY * float(bay)
		for offset: float in [3.7, 9.3]:
			_place("rail_low", Vector3(x0 + offset, 0.0, rail))
			_place("rail_high", Vector3(x0 + offset, 0.0, -rail))
		_place("bridge_bay", Vector3(x0 + 6.5, 0.0, -rail - 0.5))
		_place("bridge_bay", Vector3(x0 + 6.5, 0.0, rail + 0.5), 180.0)
		if bay > 0:
			_place("post_low", Vector3(x0, 0.0, rail))
			_torch(Vector3(x0, 2.3, rail - 1.1), 10.0, 3.2)
			_place("post_high", Vector3(x0, 0.0, -rail - 0.1))
			_torch(Vector3(x0, 5.0, -rail + 1.5), 14.5, 6.5)
			if absf(x0) > 1.0:
				_place("banner_blue" if x0 < 0.0 else "banner_red", Vector3(x0, 4.15, -rail + 0.55))
		var center: float = x0 + 6.5
		if bay in [1, 3, 4, 6]:
			# Stone mammoths watch the lane, each turned slightly towards the middle.
			_place("mammoth", Vector3(center, -3.2, -rail - 3.4), -signf(center) * 9.0, Vector3.ONE * 1.12)
			_torch(Vector3(center, 4.6, -rail + 0.6), 9.0, 3.0)
		else:
			_place("rock_c", Vector3(center, -1.6, -rail - 2.7), rng.randf() * 360.0, Vector3(1.9, 2.0, 1.7))
			_place("crystals_a", Vector3(center, -0.3, -rail - 2.5), rng.randf() * 360.0, Vector3.ONE * 2.4)

	var wall: float = BASE_HALF_Z + 1.2
	var back: float = BASE_HALF_Z / 15.5  # The walls behind the bases were cut for this width.
	for side: float in [-1.0, 1.0]:
		# Fortress walls around each base.
		for x: float in [53.4, 58.8, 64.2]:
			_place("wall_high", Vector3(side * x, 0.0, -wall))
			_place("rail_low", Vector3(side * x, 0.0, wall - 0.4), 0.0, Vector3(0.97, 1.0, 1.0))
		if side < 0.0:
			# The camera stands behind this wall: a railing, and a gatehouse that rises out of the abyss behind it.
			for i: int in range(6):
				_place("rail_low", Vector3(-66.2, 0.0, (-14.0 + 5.6 * float(i)) * back), 90.0, Vector3(back, 1.0, 1.0))
			_place("gate_blue", Vector3(-71.6, -6.2, 0.0), 90.0)
		else:
			_place("gate_red", Vector3(66.4, 0.0, 0.0), -90.0)
			for z: float in [-14.0, -8.6, 8.6]:
				_place("wall_high", Vector3(66.2, 0.0, z * back), -90.0, Vector3(back, 1.0, 1.0))
			_place("rail_low", Vector3(66.2, 0.0, 14.0 * back), 90.0, Vector3(back, 1.0, 1.0))
		for z: float in [-BASE_HALF_Z - 3.1, BASE_HALF_Z + 3.1]:
			_place("bridge_bay", Vector3(side * 58.0, 0.0, z), 0.0 if z < 0.0 else 180.0, Vector3(1.25, 1.0, 1.0))
		_place("post_high", Vector3(side * 51.6, 0.0, -rail - 0.7), 0.0, Vector3.ONE * 1.35)
		_torch(Vector3(side * 51.6, 7.0, -rail + 0.5), 16.0, 6.5)
		_place("post_low", Vector3(side * 51.6, 0.0, rail + 0.7), 0.0, Vector3.ONE * 1.3)
		_torch(Vector3(side * 51.6, 2.7, rail - 0.1), 10.0, 3.4)
		# Two giant tusks mark the way from the bridge into each base.
		_place("tusk_arch", Vector3(side * 49.6, 0.0, -rail), 180.0)
		_place("tusk_arch", Vector3(side * 49.6, 0.0, rail), 0.0, Vector3(0.62, 0.55, 0.62))
		_place("wall_high", Vector3(side * 51.1, 0.0, -rail - 3.3), -90.0 * side, Vector3(0.6, 1.0, 0.8))
		_place("rail_low", Vector3(side * 51.1, 0.0, rail + 2.9), 90.0, Vector3(0.62, 1.0, 1.0))
		for corner: Vector3 in [Vector3(63.2, 0.0, -BASE_HALF_Z + 1.3), Vector3(53.8, 0.0, -BASE_HALF_Z + 1.1)]:
			_place("crystals_b", Vector3(side * corner.x, 0.0, corner.z), rng.randf() * 360.0, Vector3.ONE * 1.5)
			_place("rock_a", Vector3(side * corner.x + 0.8, 0.0, corner.z - 0.6), rng.randf() * 360.0, Vector3.ONE * 0.8)

	# Wind-blown snow and rubble hugging the railings, outside the walking area.
	for i: int in range(46):
		var z: float = (LANE_HALF_WIDTH - 0.1) * (1.0 if i % 2 == 0 else -1.0) + rng.randf_range(-0.15, 0.15)
		_place("drift", Vector3(rng.randf_range(-50.0, 50.0), 0.0, z), rng.randf_range(-12.0, 12.0) + (180.0 if i % 3 == 0 else 0.0),
				Vector3(rng.randf_range(0.7, 1.6), rng.randf_range(0.7, 1.2), rng.randf_range(0.6, 0.9)))
	for i: int in range(18):
		var z: float = (LANE_HALF_WIDTH + 0.1) * (-1.0 if i % 3 != 0 else 1.0)
		_place("rock_%s" % ["a", "b"][i % 2], Vector3(rng.randf_range(-49.0, 49.0), 0.0, z), rng.randf() * 360.0, Vector3.ONE * rng.randf_range(0.18, 0.42))

	# Ice spires rising out of the abyss. The near side stays below the deck so it never hides the lane.
	for i: int in range(64):
		var far: bool = i % 4 != 0
		var z: float = rng.randf_range(-81.0, -24.0) if far else rng.randf_range(20.0, 37.0)
		var top: float = rng.randf_range(-13.0, -3.0) + (clampf((-z - 28.0) * 0.35, 0.0, 13.0) if far else -5.0)
		var size: float = rng.randf_range(0.7, 1.25)
		_place("spire_%s" % ["a", "b", "c"][i % 3], Vector3(rng.randf_range(-100.0, 100.0), top - 40.0 * size, z), rng.randf() * 360.0, Vector3(size * 1.15, size, size * 1.15))
	for side: float in [-1.0, 1.0]:
		for i: int in range(7):
			_place("spire_%s" % ["a", "b", "c"][i % 3], Vector3(side * rng.randf_range(76.0, 96.0), rng.randf_range(-40.0, -30.0), rng.randf_range(-30.0, 14.0)), rng.randf() * 360.0, Vector3.ONE * rng.randf_range(1.0, 1.4))

	# Lane bushes.
	for brush: Dictionary in brushes:
		var center: Vector2 = brush["center"]
		var size: Vector2 = brush["size"]
		for i: int in range(int(size.x * size.y * 2.3)):
			var p := center + Vector2(rng.randf_range(-0.5, 0.5) * size.x, rng.randf_range(-0.5, 0.5) * size.y)
			_place("reeds", Vector3(p.x, 0.0, p.y), rng.randf() * 360.0, Vector3.ONE * rng.randf_range(0.7, 1.05))

	for prop: String in _placed:
		_flush(prop, _placed[prop])
	_placed.clear()

	for layer: Array in [[-7.0, 0.42, 0.021, Vector2(0.007, 0.002)], [-15.0, 0.75, 0.013, Vector2(-0.004, 0.003)], [-30.0, 1.0, 0.008, Vector2(0.002, -0.002)]]:
		var plane := PlaneMesh.new()
		plane.size = Vector2(320.0, 220.0)
		var material := ShaderMaterial.new()
		material.shader = MIST_SHADER
		material.set_shader_parameter("noise_tex", ModelLib.NOISE)
		material.set_shader_parameter("alpha", layer[1])
		material.set_shader_parameter("scale", layer[2])
		material.set_shader_parameter("drift", layer[3])
		var mist := MeshInstance3D.new()
		mist.mesh = plane
		mist.material_override = material
		mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist.position = Vector3(0.0, layer[0], -30.0)
		decorations_root.add_child(mist)
		_mists.append(mist)


## Wind-blown snow with an uneven outline that runs out softly on the stones. Keeps the material of `old`.
func _snow_heap(old: Mesh) -> ArrayMesh:
	const RINGS: int = 8
	const SPOKES: int = 30
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.55
	var old_colors: Variant = old.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var snow: Color = old_colors[0] if old_colors != null and old_colors.size() > 0 else Color(0.90, 0.94, 0.98)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring: int in range(RINGS + 1):
		var t: float = float(ring) / RINGS
		var shade: float = lerpf(0.88, 0.66, t)
		for spoke: int in range(SPOKES):
			var a: float = TAU * spoke / SPOKES
			var reach: float = (1.0 + 0.6 * noise.get_noise_2d(cos(a) * 2.4, sin(a) * 2.4)) * t
			var p := Vector3(cos(a) * 2.1 * reach, 0.0, sin(a) * 0.95 * reach)
			p.y = 0.40 * pow(1.0 - t * t, 1.7) * (1.0 + 0.9 * noise.get_noise_2d(p.x * 1.7 + 9.0, p.z * 1.7)) - 0.02
			tool.set_color(Color(snow.r * shade, snow.g * shade, snow.b * lerpf(shade, 1.0, 0.25), snow.a))
			tool.set_uv(Vector2(p.x, p.z) * 0.3)
			tool.add_vertex(p)
	for ring: int in range(RINGS):
		for spoke: int in range(SPOKES):
			var i: int = ring * SPOKES + spoke
			var j: int = ring * SPOKES + (spoke + 1) % SPOKES
			for index: int in [i, i + SPOKES, j, j, i + SPOKES, j + SPOKES]:
				tool.add_index(index)
	tool.generate_normals()
	tool.generate_tangents()
	var mesh: ArrayMesh = tool.commit()
	mesh.surface_set_material(0, old.surface_get_material(0))
	return mesh


func _flush(prop: String, transforms: Array[Transform3D]) -> void:
	var team: int = 0
	var mesh_name: String = prop
	if prop.ends_with("_blue") or prop.ends_with("_red"):
		team = GameConst.TEAM_BLUE if prop.ends_with("_blue") else GameConst.TEAM_RED
		mesh_name = prop.get_slice("_", 0)
	var mesh: Mesh = ModelLib.mesh("env", mesh_name)
	if mesh_name == "drift":
		mesh = _snow_heap(mesh)
	if team != 0:
		mesh = mesh.duplicate()
		for i: int in range(mesh.get_surface_count()):
			mesh.surface_set_material(i, ModelLib.material(ModelLib.mesh("env", mesh_name).get_meta("mat_%d" % i), team))
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i: int in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
	var instance := MultiMeshInstance3D.new()
	instance.name = prop
	instance.multimesh = multimesh
	var no_shadow: bool = mesh_name.begins_with("spire") or mesh_name in ["drift", "reeds"]
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if no_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	decorations_root.add_child(instance)


## The light tells how late it is in the match: seconds, sun colour, sun energy, shade colour, shade energy, torches, runes, haze.
const DAYLIGHT: Array[Array] = [
	[0.0, Color(1.0, 0.88, 0.72), 1.95, Color(0.40, 0.49, 0.74), 0.70, 1.0, 1.0, Color(0.07, 0.17, 0.27)],
	[330.0, Color(1.0, 0.86, 0.68), 1.95, Color(0.40, 0.48, 0.74), 0.70, 1.0, 1.0, Color(0.07, 0.17, 0.27)],
	[500.0, Color(1.0, 0.60, 0.40), 1.95, Color(0.42, 0.38, 0.76), 0.68, 1.3, 1.25, Color(0.20, 0.13, 0.26)],
	[700.0, Color(0.74, 0.84, 1.0), 1.45, Color(0.31, 0.39, 0.66), 0.66, 1.75, 1.6, Color(0.05, 0.12, 0.24)],
]
var _light_wait: float = 0.0


func _process(delta: float) -> void:
	_light_wait -= delta
	if _light_wait > 0.0 or Game.current == null or _torches.is_empty():
		return
	_light_wait = 0.15
	set_daylight(Game.current.game_time)


func set_daylight(seconds: float) -> void:
	var i: int = 0
	while i < DAYLIGHT.size() - 2 and seconds > float(DAYLIGHT[i + 1][0]):
		i += 1
	var a: Array = DAYLIGHT[i]
	var b: Array = DAYLIGHT[i + 1]
	var t: float = smoothstep(float(a[0]), float(b[0]), seconds)
	var sun: DirectionalLight3D = $Sun
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	sun.light_color = (a[1] as Color).lerp(b[1], t)
	sun.light_energy = lerpf(a[2], b[2], t)
	env.ambient_light_color = (a[3] as Color).lerp(b[3], t)
	env.ambient_light_energy = lerpf(a[4], b[4], t)
	env.fog_light_color = (a[7] as Color).lerp(b[7], t)
	for torch: OmniLight3D in _torches:
		torch.light_energy = float(torch.get_meta("energy")) * lerpf(a[5], b[5], t)
	_floor.set_shader_parameter("rune_energy", lerpf(a[6], b[6], t))


## Applies the player's graphics preset (see Settings.Quality).
func apply_quality() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var quality: int = Settings.effective_quality()
	var high: bool = quality == Settings.Quality.HIGH
	var low: bool = quality == Settings.Quality.LOW
	var env: Environment = ($WorldEnvironment as WorldEnvironment).environment
	env.ssao_enabled = not low
	env.ssil_enabled = high
	env.volumetric_fog_enabled = high
	env.glow_enabled = true
	var sun: DirectionalLight3D = $Sun
	# The camera always looks from about the same distance, so one tight cascade beats several stretched ones.
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 58.0
	sun.shadow_blur = 1.2 if low else 1.6 if not high else 1.0
	# The sun is a disc, not a point: shadows are sharp at the feet and melt away further out.
	sun.light_angular_distance = 1.6 if high else 0.0
	sun.shadow_normal_bias = 2.2
	sun.shadow_bias = 0.06
	sun.light_volumetric_fog_energy = 0.22
	RenderingServer.directional_shadow_atlas_set_size(2048 if low else 4096, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_LOW if low else RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	var viewport: Viewport = get_viewport()
	viewport.msaa_3d = Viewport.MSAA_4X if high else (Viewport.MSAA_DISABLED if low else Viewport.MSAA_2X)
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if low else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_scale = 0.67 if low else 1.0
	ModelLib.apply_quality()
	_floor.set_shader_parameter("rich", not low)
	_mirror.set_active(high)
	for child: Node in decorations_root.get_children():
		if String(child.name).begins_with("reeds"):
			(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if high else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i: int in range(_torches.size()):
		_torches[i].visible = not low or i % 2 == 1
	for i: int in range(_mists.size()):
		_mists[i].visible = not low or i == 1


func _build_fountains() -> void:
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var root := Node3D.new()
		root.name = "Fountain%d" % team
		decorations_root.add_child(root)
		root.position = fountain_position(team)
		var color: Color = GameConst.team_color(team)
		var ring := Fx.ground_decal(root, GameConst.FOUNTAIN_RADIUS, Fx.SHAPE_RING, Color(color, 0.55))
		(ring.material_override as ShaderMaterial).set_shader_parameter("pulse_speed", 2.0)
		(ring.material_override as ShaderMaterial).set_shader_parameter("edge_width", 0.03)
		var light := OmniLight3D.new()
		light.light_color = color
		light.light_energy = 2.5
		light.omni_range = 10.0
		light.position = Vector3(0.0, 2.5, 0.0)
		root.add_child(light)
		var particles := CPUParticles3D.new()
		particles.amount = 40
		particles.lifetime = 2.2
		particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		particles.emission_ring_radius = 3.0
		particles.emission_ring_inner_radius = 2.4
		particles.emission_ring_height = 0.1
		particles.emission_ring_axis = Vector3.UP
		particles.direction = Vector3.UP
		particles.spread = 8.0
		particles.gravity = Vector3(0.0, 1.2, 0.0)
		particles.initial_velocity_min = 0.6
		particles.initial_velocity_max = 1.4
		var spark := SphereMesh.new()
		spark.radius = 0.06
		spark.height = 0.12
		spark.material = Fx.glow_material(Color(color.r * 1.5, color.g * 1.5, color.b * 1.5, 0.9))
		particles.mesh = spark
		particles.position.y = 0.3
		root.add_child(particles)
