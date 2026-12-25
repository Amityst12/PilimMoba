class_name ModelLib
extends RefCounted
## Loads meshes from the Blender-made kits and swaps their named materials for shared shaders,
## so hundreds of props use a handful of materials.

const DETAIL: Texture2D = preload("res://assets/textures/rock_detail.png")
const NOISE: Texture2D = preload("res://assets/textures/noise_pack.png")
const PROP_SHADER: Shader = preload("res://assets/shaders/frost_prop.gdshader")
const CRYSTAL_SHADER: Shader = preload("res://assets/shaders/crystal.gdshader")
const FLAME_SHADER: Shader = preload("res://assets/shaders/flame.gdshader")
const CHAMPION_SHADER: Shader = preload("res://assets/shaders/champion.gdshader")
const HERO_SHADER: Shader = preload("res://assets/shaders/hero.gdshader")
const REED_SHADER: Shader = preload("res://assets/shaders/reed.gdshader")

## name -> [snow, metal, roughness, detail strength, rim]
const PROP_PARAMS: Dictionary = {
	"stone": [1.0, 0.0, 0.88, 0.75, 0.22],
	"metal": [0.35, 0.75, 0.38, 0.25, 0.35],
	"wood": [0.8, 0.0, 0.85, 0.5, 0.2],
	"snow": [1.0, 0.0, 0.7, 0.15, 0.2],
	"ice": [0.2, 0.0, 0.12, 0.2, 1.2],
	"team_cloth": [0.12, 0.0, 0.8, 0.3, 0.2],
	"team_metal": [0.2, 0.7, 0.35, 0.2, 0.4],
}

## Character surfaces: name -> [metal, roughness, rim, glow]
const CHAR_PARAMS: Dictionary = {
	"cloth": [0.0, 0.8, 0.55, 0.0],
	"armor": [0.55, 0.36, 0.7, 0.0],
	"mirror": [0.55, 0.14, 1.0, 0.04, 0.45],
	"char_glow": [0.0, 0.4, 0.0, 2.6],
	"team_char": [0.0, 0.7, 0.6, 0.0],
	"team_glow": [0.0, 0.4, 0.0, 2.2],
}

static var _kits: Dictionary = {}
static var _materials: Dictionary = {}


## Returns the mesh called `node_name` from assets/models/<kit>.glb with shared materials applied.
static func mesh(kit: String, node_name: String) -> Mesh:
	if not _kits.has(kit):
		var meshes: Dictionary = {}
		var scene: Node = (load("res://assets/models/%s.glb" % kit) as PackedScene).instantiate()
		for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (node as MeshInstance3D).mesh
			for i: int in range(m.get_surface_count()):
				var source: Material = m.surface_get_material(i)
				var key: String = source.resource_name if source else "stone"
				m.surface_set_material(i, material(key, 0))
				m.set_meta("mat_%d" % i, key)
			meshes[String(node.name)] = m
		scene.free()
		_kits[kit] = meshes
	assert(_kits[kit].has(node_name), "Missing model %s in kit %s" % [node_name, kit])
	return _kits[kit][node_name]


static func instance(kit: String, node_name: String, team: int = 0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = node_name
	node.mesh = mesh(kit, node_name)
	if team != 0:
		for i: int in range(node.mesh.get_surface_count()):
			var key: String = node.mesh.get_meta("mat_%d" % i, "stone")
			if key.begins_with("team_"):
				node.set_surface_override_material(i, material(key, team))
	return node


## Same as `instance`, with the character shader (rim light, hit-flash friendly) on every surface.
static func character_instance(kit: String, node_name: String, team: int = 0) -> MeshInstance3D:
	var node := instance(kit, node_name)
	for i: int in range(node.mesh.get_surface_count()):
		node.set_surface_override_material(i, character_material(node.mesh.get_meta("mat_%d" % i, "cloth"), team))
	return node


## Swaps the named materials of an imported character scene for the shared character shader.
static func apply_character_materials(root: Node, team: int = 0) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		for i: int in range(mesh_node.mesh.get_surface_count()):
			var source: Material = mesh_node.mesh.surface_get_material(i)
			var key: String = source.resource_name if source else "cloth"
			mesh_node.set_surface_override_material(i, character_material(key, team))


## A hero in other colours (SkinDB). Heroes with the same look share one material.
static func dyed_material(id: String, rules: Array) -> Material:
	id = "look_" + id
	if not _materials.has(id):
		var m := character_material("body").duplicate() as ShaderMaterial
		var from: PackedVector4Array = []
		var to: PackedVector4Array = []
		var most: PackedFloat32Array = []
		for i: int in range(SkinDB.MOST_RULES):
			var r: Array = rules[mini(i, rules.size() - 1)]
			from.append(Vector4(r[0], float(r[1]) / 360.0, float(r[2]) / 360.0, r[3]))
			most.append(r[4])
			to.append(Vector4(float(r[5]) / 360.0, r[6], r[7], r[8]))
		m.set_shader_parameter("dye_from", from)
		m.set_shader_parameter("dye_to", to)
		m.set_shader_parameter("dye_most", most)
		m.set_shader_parameter("dyes", rules.size())
		_materials[id] = m
	return _materials[id]


## The fine structure of living things follows the graphics preset.
static func apply_quality() -> void:
	var rich: bool = Settings.effective_quality() != Settings.Quality.LOW
	for id: String in _materials:
		var m := _materials[id] as ShaderMaterial
		if m and (m.shader == HERO_SHADER or m.shader == CHAMPION_SHADER and float(m.get_shader_parameter("glow")) == 0.0):
			m.set_shader_parameter("rich", rich)


## The teams have other colours from now on: whatever is built next asks for new materials.
static func repaint_teams() -> void:
	for id: String in _materials.keys():
		if id.contains("team_"):
			_materials.erase(id)


static func character_material(key: String, team: int = 0) -> Material:
	if key == "glow":
		key = "char_glow"
	var id: String = "char_%s_%d" % [key, team if key.begins_with("team_") else 0]
	if key == "body" and not _materials.has(id):
		var hero := ShaderMaterial.new()
		hero.shader = HERO_SHADER
		hero.set_shader_parameter("noise_tex", NOISE)
		hero.set_shader_parameter("rich", Settings.effective_quality() != Settings.Quality.LOW)
		_materials[id] = hero
	if not _materials.has(id):
		var p: Array = CHAR_PARAMS.get(key, CHAR_PARAMS["cloth"])
		var m := ShaderMaterial.new()
		m.shader = CHAMPION_SHADER
		m.set_shader_parameter("noise_tex", NOISE)
		m.set_shader_parameter("rich", Settings.effective_quality() != Settings.Quality.LOW and p[3] == 0.0 and p.size() < 5)
		m.set_shader_parameter("metal", p[0])
		m.set_shader_parameter("rough", p[1])
		m.set_shader_parameter("rim", p[2])
		m.set_shader_parameter("glow", p[3])
		if p.size() > 4:
			m.set_shader_parameter("sheen", p[4])
		if key.begins_with("team_") and team != 0:
			m.set_shader_parameter("tint", GameConst.team_color(team))
		_materials[id] = m
	return _materials[id]


static func material(key: String, team: int = 0) -> Material:
	var id: String = "%s_%d" % [key, team if key.begins_with("team_") else 0]
	if _materials.has(id):
		return _materials[id]
	var color: Color = GameConst.team_color(team) if team != 0 else Color(0.6, 0.85, 1.0)
	var result: Material
	match key:
		"crystal", "team_crystal":
			var m := ShaderMaterial.new()
			m.shader = CRYSTAL_SHADER
			m.set_shader_parameter("noise_tex", NOISE)
			m.set_shader_parameter("tint", color if team != 0 else Color(0.55, 0.88, 1.0))
			m.set_shader_parameter("energy", 1.7 if team != 0 else 0.9)
			result = m
		"heal_crystal":
			var m := ShaderMaterial.new()
			m.shader = CRYSTAL_SHADER
			m.set_shader_parameter("noise_tex", NOISE)
			m.set_shader_parameter("tint", Color(0.18, 1.0, 0.45))
			m.set_shader_parameter("energy", 1.5)
			result = m
		"flame":
			var m := ShaderMaterial.new()
			m.shader = FLAME_SHADER
			result = m
		"reed":
			var m := ShaderMaterial.new()
			m.shader = REED_SHADER
			result = m
		"glow", "team_glow":
			var m := StandardMaterial3D.new()
			m.albedo_color = color.darkened(0.4)
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = 2.4
			result = m
		_:
			var p: Array = PROP_PARAMS.get(key, PROP_PARAMS["stone"])
			var m := ShaderMaterial.new()
			m.shader = PROP_SHADER
			m.set_shader_parameter("detail_tex", DETAIL)
			m.set_shader_parameter("noise_tex", NOISE)
			m.set_shader_parameter("snow", p[0])
			m.set_shader_parameter("metal", p[1])
			m.set_shader_parameter("rough", p[2])
			m.set_shader_parameter("detail_strength", p[3])
			m.set_shader_parameter("rim", p[4])
			if team != 0:
				m.set_shader_parameter("tint", color.darkened(0.15))
			result = m
	_materials[id] = result
	return result
