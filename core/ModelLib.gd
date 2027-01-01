class_name ModelLib
extends RefCounted
## Loads meshes from the Blender-made kits and swaps their named materials for shared shaders,
## so hundreds of props use a handful of materials.

const DETAIL: Texture2D = preload("res://assets/textures/rock_detail.png")
const NOISE: Texture2D = preload("res://assets/textures/noise_pack.png")
const HERO_PAINT: Texture2D = preload("res://assets/textures/hero_paint.png")
const ROCK_PAINT: Texture2D = preload("res://assets/textures/rock_paint.png")
const HIDE_PAINT: Texture2D = preload("res://assets/textures/hide_paint.png")
const CLOTH_PAINT: Texture2D = preload("res://assets/textures/cloth_paint.png")
const LEATHER_PAINT: Texture2D = preload("res://assets/textures/leather_paint.png")
const PROP_SHADER: Shader = preload("res://assets/shaders/frost_prop.gdshader")
const CRYSTAL_SHADER: Shader = preload("res://assets/shaders/crystal.gdshader")
const FLAME_SHADER: Shader = preload("res://assets/shaders/flame.gdshader")
const CHAMPION_SHADER: Shader = preload("res://assets/shaders/champion.gdshader")
const HERO_SHADER: Shader = preload("res://assets/shaders/hero.gdshader")
const LINE_SHADER: Shader = preload("res://assets/shaders/hero_line.gdshader")
const SHAPE_SHADER: Shader = preload("res://assets/shaders/hero_shape.gdshader")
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
	"hide": [0.0, 0.8, 0.55, 0.0],
	"armor": [0.55, 0.36, 0.7, 0.0],
	"mirror": [0.55, 0.14, 1.0, 0.04, 0.45],
	"char_glow": [0.0, 0.4, 0.0, 2.6],
	"plastic": [0.0, 0.42, 0.8, 0.0, 0.0],
	"team_char": [0.0, 0.7, 0.6, 0.0],
	"team_glow": [0.0, 0.4, 0.0, 2.2],
}

## Buildings with a painting of their own (tools/paint_hero.py towers), as soon as there is one: model -> assets/textures/own_<name>.webp
const PAINTED_PROPS: Dictionary = {"tower": "towers", "nexus": "towers"}

static var _kits: Dictionary = {}
static var _materials: Dictionary = {}
static var _side_shaders: Dictionary = {}
static var _lines: Dictionary = {}  # team -> the line around its heroes

const LINE_WIDTHS: Array[float] = [0.0, 2.1, 3.2]  ## Pixels on a screen 1080 pixels high.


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
	var painting: String = PAINTED_PROPS.get(node_name, "")
	if painting != "" and not ResourceLoader.exists("res://assets/textures/own_%s.webp" % painting):
		painting = ""
	for i: int in range(node.mesh.get_surface_count()):
		var key: String = node.mesh.get_meta("mat_%d" % i, "stone")
		if key.begins_with("team_"):
			if team != 0:
				node.set_surface_override_material(i, material(key, team))
		elif painting != "" and PROP_PARAMS.has(key):
			node.set_surface_override_material(i, _painted_prop(key, painting))
	return node


static func _painted_prop(key: String, painting: String) -> Material:
	var id: String = "%s_own_%s" % [key, painting]
	if not _materials.has(id):
		var m := material(key).duplicate() as ShaderMaterial
		m.set_shader_parameter("own_tex", load("res://assets/textures/own_%s.webp" % painting))
		m.set_shader_parameter("own", 1.0)
		_materials[id] = m
	return _materials[id]


## Same as `instance`, with the character shader (rim light, hit-flash friendly) on every surface.
static func character_instance(kit: String, node_name: String, team: int = 0) -> MeshInstance3D:
	var node := instance(kit, node_name)
	for i: int in range(node.mesh.get_surface_count()):
		var key: String = node.mesh.get_meta("mat_%d" % i, "cloth")
		node.set_surface_override_material(i, character_material("hide" if kit == "units" and key == "cloth" else key, team, kit))
	return node


## Swaps the named materials of an imported character scene for the shared character shader.
static func apply_character_materials(root: Node, team: int = 0) -> void:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		for i: int in range(mesh_node.mesh.get_surface_count()):
			var source: Material = mesh_node.mesh.surface_get_material(i)
			var key: String = source.resource_name if source else "cloth"
			mesh_node.set_surface_override_material(i, character_material(key, team))


## A hero with a painting of its own (tools/paint_hero.py) wears it instead of the common brush strokes.
static func apply_own_painting(root: Node, hero: String) -> void:
	var file: String = "res://assets/textures/own_%s.webp" % hero
	if not ResourceLoader.exists(file):
		return
	var id: String = "own_" + hero
	if not _materials.has(id):
		var m := character_material("body").duplicate() as ShaderMaterial
		m.set_shader_parameter("own_tex", load(file))
		m.set_shader_parameter("own", 1.0)
		_materials[id] = m
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var body := node as MeshInstance3D
		for i: int in range(body.mesh.get_surface_count()):
			if body.get_surface_override_material(i) == character_material("body"):
				body.set_surface_override_material(i, _materials[id])


## A hero in other colours (SkinDB). Heroes with the same look share one material.
static func dyed_material(id: String, rules: Array, plain: ShaderMaterial) -> Material:
	id = "look_" + id
	if not _materials.has(id):
		var m := plain.duplicate() as ShaderMaterial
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


## The finest structure of the heroes follows the graphics preset. The painted strokes are always there.
static func apply_quality() -> void:
	var rich: bool = Settings.effective_quality() != Settings.Quality.LOW
	for id: String in _materials:
		var m := _materials[id] as ShaderMaterial
		if m and (m.shader == HERO_SHADER or id.begins_with("side")):
			m.set_shader_parameter("rich", rich)


## A hero goes into a match: what it wears now marks its place on the screen with the number of its side, and around that
## place runs a line (assets/shaders/hero_line.gdshader).
static func take_side(root: Node, team: int) -> void:
	IceMirror.reflect(root)
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var body := node as MeshInstance3D
		for i: int in range(body.mesh.get_surface_count()):
			var paint := body.get_surface_override_material(i) as ShaderMaterial
			if paint == null:
				continue
			var id: String = "side%d_%d" % [team, paint.get_instance_id()]
			if not _materials.has(id):
				var own := paint.duplicate() as ShaderMaterial
				own.shader = _side_shader(paint.shader, team)
				own.next_pass = _line(team)
				_materials[id] = own
			body.set_surface_override_material(i, _materials[id])


static func _side_shader(shader: Shader, team: int) -> Shader:
	var id: String = "%s_%d" % [shader.resource_path, team]
	if not _side_shaders.has(id):
		var own := Shader.new()
		own.code = shader.code.replace("shader_type spatial;", "shader_type spatial;\nstencil_mode write, compare_always, %d;" % team)
		_side_shaders[id] = own
	return _side_shaders[id]


## How strong the line is, and whether there is one at all, is up to the player (Settings.hero_line).
static func apply_line() -> void:
	for id: String in _materials:
		if id.begins_with("side"):
			(_materials[id] as Material).next_pass = _line(id.substr(4, 1).to_int())


static func _line(team: int) -> ShaderMaterial:
	var width: float = LINE_WIDTHS[clampi(Settings.hero_line, 0, LINE_WIDTHS.size() - 1)]
	if width <= 0.0:
		return null
	if not _lines.has(team):
		var line := ShaderMaterial.new()
		line.shader = Shader.new()
		line.shader.code = LINE_SHADER.code.replace("compare_not_equal, 1;", "compare_not_equal, %d;" % team)
		line.render_priority = 1  # Over the magic on the ground, under numbers and names.
		_lines[team] = line
	(_lines[team] as ShaderMaterial).set_shader_parameter("width", width)
	return _lines[team]


## Whoever hides in the grass is half see-through. The shape goes into the depth first, so that only the front is seen.
static func veil(body: MeshInstance3D, on: bool) -> void:
	for i: int in range(body.get_surface_override_material_count()):
		var paint: Material = body.get_surface_override_material(i)
		if paint == null or on == paint.has_meta("paint"):
			continue
		if not on:
			body.set_surface_override_material(i, paint.get_meta("paint"))
			continue
		var id: String = "shape_%d" % paint.get_instance_id()
		if not _materials.has(id):
			var shape := ShaderMaterial.new()
			shape.shader = SHAPE_SHADER
			shape.render_priority = -1
			shape.next_pass = paint
			shape.set_meta("paint", paint)
			_materials[id] = shape
		body.set_surface_override_material(i, _materials[id])


## The teams have other colours from now on: whatever is built next asks for new materials.
static func repaint_teams() -> void:
	for id: String in _materials.keys():
		if id.contains("team_"):
			_materials.erase(id)


## `kit`: a file of models that may have a painting of its own (tools/paint_hero.py).
static func character_material(key: String, team: int = 0, kit: String = "") -> Material:
	if key == "glow":
		key = "char_glow"
	var painting: String = "res://assets/textures/own_%s.webp" % kit
	var own: bool = kit != "" and not key.ends_with("glow") and ResourceLoader.exists(painting)
	var id: String = "char_%s_%d%s" % [key, team if key.begins_with("team_") else 0, "_" + kit if own else ""]
	if key == "body" and not _materials.has(id):
		var hero := ShaderMaterial.new()
		hero.shader = HERO_SHADER
		hero.set_shader_parameter("noise_tex", NOISE)
		hero.set_shader_parameter("paint_tex", HERO_PAINT)
		hero.set_shader_parameter("rich", Settings.effective_quality() != Settings.Quality.LOW)
		_materials[id] = hero
	if not _materials.has(id):
		var p: Array = CHAR_PARAMS.get(key, CHAR_PARAMS["cloth"])
		var m := ShaderMaterial.new()
		m.shader = CHAMPION_SHADER
		m.set_shader_parameter("paint_tex", HIDE_PAINT if key == "hide" else (CLOTH_PAINT if key == "team_char" else LEATHER_PAINT))
		m.set_shader_parameter("paint", 0.38 if key == "hide" else (1.0 if key == "team_char" else 0.6))  # Soft skin, not bark.
		m.set_shader_parameter("painted", p[3] == 0.0 and p.size() < 5)
		m.set_shader_parameter("metal", p[0])
		m.set_shader_parameter("rough", p[1])
		m.set_shader_parameter("rim", p[2])
		m.set_shader_parameter("glow", p[3])
		if p.size() > 4:
			m.set_shader_parameter("sheen", p[4])
		if key.begins_with("team_") and team != 0:
			m.set_shader_parameter("tint", GameConst.team_color(team))
		if own:
			m.set_shader_parameter("own_tex", load(painting))
			m.set_shader_parameter("own", 1.0)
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
			m.set_shader_parameter("detail_tex", ROCK_PAINT if key == "stone" else DETAIL)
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
