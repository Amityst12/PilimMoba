class_name PerkFx
extends RefCounted
## The look of the hero spells and of the augments. Everything here runs on every client and changes nothing in the game.

const GOLD := Color(1.0, 0.82, 0.30)
const SNOW := Color(0.78, 0.92, 1.0)

static var _duck: ArrayMesh
static var _bolt_material: StandardMaterial3D


# --- Hero spells ---------------------------------------------------------------------------------

static func spell(champion: Champion, id: String, from: Vector3, to: Vector3) -> void:
	if Fx.is_headless() or Game.current == null:
		return
	var root: Node3D = Game.current.local_fx_root()
	match id:
		"flash":
			AbilityFx.afterimage(champion, GOLD, 0.45)
			for at: Vector3 in [from, to]:
				Fx.pillar(root, at, GOLD, 4.5 if at == to else 2.6, 0.35)
				Fx.star(root, at + Vector3(0.0, 1.1, 0.0), GOLD.lightened(0.3), 4.2 if at == to else 2.6, 0.26)
				Fx.burst(root, at + Vector3(0.0, 0.9, 0.0), GOLD, AbilityFx.amount(22), 7.5, 0.4, 0.13)
			AbilityFx.wall(root, to, 1.9, 1.1, GOLD, 0.35)
			AbilityFx.ground(root, to, 1.5, AbilityFx.Ground.RUNE, GOLD, 0.18, 0.12, 0.3, 8.0)
			bolt(root, from + Vector3(0.0, 0.9, 0.0), to + Vector3(0.0, 0.9, 0.0), GOLD, 0.24, 0.16, 0.25)
			Fx.flash_light(root, to, GOLD, 6.0, 7.0, 0.3)
		"snowball":
			Fx.snow_puff(root, from + Vector3(0.0, 1.0, 0.0), AbilityFx.amount(12), 3.0, 0.6)
			Fx.star(root, from + Vector3(0.0, 1.1, 0.0), SNOW, 1.8, 0.18)
		"ride":
			Fx.snow_puff(root, from + Vector3(0.0, 0.3, 0.0), AbilityFx.amount(18), 4.0, 0.9)
			AbilityFx.wall(root, from, 1.6, 0.9, SNOW, 0.3)
		"ghost":
			AbilityFx.wall(root, from, 2.2, 1.6, Color(0.35, 0.85, 1.0), 0.45)
			AbilityFx.ground(root, from, 2.6, AbilityFx.Ground.RUNE, Color(0.35, 0.85, 1.0), 0.16, 0.25, 0.45, 8.0)
			AbilityFx.motes(root, from, Color(0.45, 0.9, 1.0), 0.9, 20, 0.9, 2.4)
			Fx.snow_puff(root, from + Vector3(0.0, 0.2, 0.0), AbilityFx.amount(22), 4.5, 0.9)
			Fx.flash_light(root, from, Color(0.45, 0.9, 1.0), 5.0, 6.0, 0.4)
			SpiritHerd.follow(champion, Color(0.42, 0.88, 1.0), float(SpellDB.SPELLS["ghost"]["time"]))
		"heal":
			AbilityFx.ground(root, from, 2.4, AbilityFx.Ground.RUNE, Color(0.35, 1.0, 0.45), 0.3, 0.35, 0.5, 6.0)
			AbilityFx.motes(root, from, Color(0.45, 1.0, 0.55), 1.0, 26, 1.2, 2.2)
		"barrier":
			AbilityFx.wall(root, from, 1.7, 2.0, Color(1.0, 0.72, 0.35), 0.35)
			Fx.star(root, from + Vector3(0.0, 1.2, 0.0), Color(1.0, 0.8, 0.5), 3.0, 0.25)
		"ignite":
			AbilityFx.wall(root, to, 1.5, 1.8, Color(1.0, 0.38, 0.10), 0.4)
			Fx.burst(root, to + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.45, 0.12), AbilityFx.amount(28), 6.5, 0.55, 0.17)
			bolt(root, from + Vector3(0.0, 1.2, 0.0), to + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.5, 0.15), 0.22, 0.14, 0.2)
			Fx.flash_light(root, to, Color(1.0, 0.5, 0.2), 6.0, 6.0, 0.45)
		"exhaust":
			AbilityFx.ground(root, to, 1.9, AbilityFx.Ground.SOUND, Color(0.85, 0.60, 0.25), 0.5, 0.1, 0.4)
			AbilityFx.wall(root, to, 0.4, 2.2, Color(0.8, 0.58, 0.25), 0.55, 4.0)
			bolt(root, from + Vector3(0.0, 1.2, 0.0), to + Vector3(0.0, 1.0, 0.0), Color(0.95, 0.72, 0.3), 0.3, 0.12, 0.3)
		"cleanse":
			# Everything that held the hero bursts like a shell of ice.
			var ice := Color(0.80, 0.95, 1.0)
			AbilityFx.wall(root, from, 3.1, 2.2, ice, 0.4)
			AbilityFx._later(root, 0.09, func() -> void: AbilityFx.wall(root, from, 4.4, 0.7, ice, 0.4, 0.5))
			AbilityFx.ground(root, from, 2.7, AbilityFx.Ground.CRACKS, ice, 0.10, 0.35, 0.55)
			Fx.shards(root, from + Vector3(0.0, 1.1, 0.0), ice, AbilityFx.amount(30), 9.5, 0.24)
			Fx.pillar(root, from, ice, 5.0, 0.45)
			Fx.flash_light(root, from, ice, 8.0, 7.0, 0.4)
			Fx.star(root, from + Vector3(0.0, 1.2, 0.0), Color(0.9, 0.98, 1.0), 4.6, 0.3)
			Fx.burst(root, from + Vector3(0.0, 0.9, 0.0), Color(0.75, 0.93, 1.0), AbilityFx.amount(30), 8.0, 0.5, 0.13)


# --- One-time effects of augments and items (see Fx.play) ------------------------------------------

static func play(kind: String, root: Node, pos: Vector3, params: Dictionary) -> bool:
	var color: Color = params.get("color", Color.WHITE)
	var p := Vector3(pos.x, 0.0, pos.z)
	match kind:
		"zap":
			var to: Vector3 = params.get("to", pos)
			bolt(root, p + Vector3(0.0, 1.1, 0.0), Vector3(to.x, 0.9, to.z), color, 0.24, 0.17, 0.45)
			Fx.star(root, Vector3(to.x, 0.9, to.z), color.lightened(0.3), 2.0, 0.2)
			Fx.burst(root, Vector3(to.x, 0.9, to.z), color, AbilityFx.amount(8), 6.0, 0.28, 0.1)
		"snow_hit":
			Fx.snow_puff(root, pos, AbilityFx.amount(20), 4.5, 1.1)
			Fx.shards(root, pos, SNOW, AbilityFx.amount(14), 6.5, 0.15)
			Fx.star(root, pos, SNOW, 2.8, 0.24)
		"bell":
			bolt(root, p + Vector3(0.0, 12.0, 0.0), p + Vector3(0.0, 0.2, 0.0), GOLD, 0.45, 0.5, 0.5)
			AbilityFx.wall(root, p, 2.8, 3.0, GOLD, 0.55)
			AbilityFx.ground(root, p, 2.6, AbilityFx.Ground.CRACKS, GOLD, 0.15, 0.6, 0.6)
			Fx.star(root, p + Vector3(0.0, 1.4, 0.0), GOLD.lightened(0.3), 6.5, 0.4)
			Fx.flash_light(root, p, GOLD, 8.0, 9.0, 0.5)
		"phoenix":
			var time: float = float(params.get("time", 2.0))
			var fire := Color(1.0, 0.48, 0.12)
			AbilityFx.wall(root, p, 3.4, 2.4, fire, 0.6)
			AbilityFx.ground(root, p, 2.6, AbilityFx.Ground.RUNE, GOLD, 0.3, time - 0.3, 0.4, 7.0)
			AbilityFx.motes(root, p, fire, 1.2, 46, time, 2.6, 0.14)
			AbilityFx._later(root, time, func() -> void:
				AbilityFx.wall(root, p, 4.2, 3.2, fire, 0.55)
				Fx.pillar(root, p, GOLD, 8.0, 0.8)
				Fx.star(root, p + Vector3(0.0, 1.6, 0.0), GOLD, 7.0, 0.4)
				Fx.burst(root, p + Vector3(0.0, 1.0, 0.0), fire, AbilityFx.amount(46), 9.0, 0.8, 0.18))
		"quack":
			Fx.burst(root, pos, color, AbilityFx.amount(7), 4.5, 0.4, 0.13, -9.0)
			Fx.star(root, pos, color, 1.4, 0.16)
		"black_hole":
			_black_hole(root, p, float(params.get("radius", 6.0)), color)
		"used":
			var owner: Champion = Game.current.get_entity(int(params.get("who_id", -1))) as Champion if Game.current else null
			_show_item(root, owner.display_position() if owner else pos, String(params.get("item", "")))
			AbilityFx.wall(root, p, 2.0, 1.4, color, 0.45)
			AbilityFx.motes(root, p, color, 0.9, 18, 1.0, 2.4)
			Fx.star(root, p + Vector3(0.0, 1.2, 0.0), color.lightened(0.3), 3.4, 0.28)
			Fx.flash_light(root, p, color, 5.0, 6.0, 0.4)
		"tusk":
			Fx.star(root, p + Vector3(0.0, 1.0, 0.0), color.lightened(0.2), 3.2, 0.22)
			Fx.burst(root, p + Vector3(0.0, 1.0, 0.0), color, AbilityFx.amount(16), 8.0, 0.3, 0.13)
		"cleave":
			AbilityFx.wall(root, p, float(params.get("radius", 2.8)), 0.55, color, 0.26, 0.35)
			Fx.melee_slash(root, p + Vector3(0.0, 0.9, 0.0) + (params.get("dir", Vector3.ZERO) as Vector3) * 0.8, params.get("dir", Vector3.FORWARD), color)
		"heart":
			Fx.star(root, p + Vector3(0.0, 1.1, 0.0), color, 4.4, 0.3)
			AbilityFx.wall(root, p, 2.2, 1.2, color, 0.4)
			Fx.burst(root, p + Vector3(0.0, 1.0, 0.0), color, AbilityFx.amount(22), 7.0, 0.5, 0.16, -8.0)
			Fx.flash_light(root, p, color, 5.0, 6.0, 0.3)
		"frost_wave":
			var wide: float = float(params.get("radius", 5.0))
			AbilityFx.wall(root, p, wide, 1.5, color, 0.5)
			AbilityFx.ground(root, p, wide, AbilityFx.Ground.CRACKS, color, 0.14, 0.9, 0.7)
			Fx.shards(root, p + Vector3(0.0, 0.6, 0.0), color, AbilityFx.amount(36), 11.0, 0.24)
			Fx.snow_puff(root, p + Vector3(0.0, 0.3, 0.0), AbilityFx.amount(26), 7.0, 1.0)
			Fx.flash_light(root, p, color, 8.0, 9.0, 0.4)
		"drum":
			var far: float = float(params.get("radius", 8.0))
			AbilityFx.wall(root, p, far, 1.0, color, 0.6)
			AbilityFx.ground(root, p, far, AbilityFx.Ground.SOUND, Color(color, 0.7), 0.5, 0.15, 0.4)
			Fx.pillar(root, p, color, 4.0, 0.5)
		"lantern":
			var round: float = float(params.get("radius", 4.0))
			var wait: float = float(params.get("time", 1.5))
			AbilityFx.ground(root, p, round, AbilityFx.Ground.RUNE, color, 0.3, wait, 0.5, 8.0)
			AbilityFx.motes(root, p, color, round * 0.7, 30, wait, 1.6)
			AbilityFx._later(root, wait, func() -> void:
				Fx.pillar(root, p, color.lightened(0.3), 9.0, 0.7)
				AbilityFx.wall(root, p, round, 2.4, color, 0.55)
				AbilityFx.motes(root, p, color, round * 0.8, 46, 1.1, 3.0, 0.14)
				Fx.star(root, p + Vector3(0.0, 1.2, 0.0), color.lightened(0.4), 6.0, 0.35)
				Fx.flash_light(root, p, color, 9.0, 9.0, 0.5))
		"tea":
			var cook: Vector3 = params.get("from", pos)
			if cook.distance_to(pos) > 1.0:
				bolt(root, cook + Vector3(0.0, 1.1, 0.0), p + Vector3(0.0, 1.1, 0.0), color, 0.22, 0.10, 0.18)
			AbilityFx.motes(root, p, color, 0.7, 12, 0.9, 2.0)
		"aid":
			var giver: Vector3 = params.get("from", pos)
			if giver.distance_to(pos) > 1.0:
				bolt(root, giver + Vector3(0.0, 1.2, 0.0), p + Vector3(0.0, 1.1, 0.0), color, 0.26, 0.12, 0.2)
			AbilityFx.motes(root, p, color.lightened(0.2), 0.8, 14, 1.0, 2.2)
			AbilityFx.ground(root, p, 1.2, AbilityFx.Ground.RUNE, color, 0.2, 0.5, 0.4, 4.0)
		"mirror":
			var who := Game.current.get_entity(int(params.get("who_id", -1))) as Champion if Game.current else null
			var glass := AbilityFx.bubble(_holder(root, (who.display_position() if who else p) + Vector3(0.0, 1.0, 0.0), 0.3), 1.25, color, AbilityFx.Shell.FACETS)
			glass.create_tween().tween_property(glass, "scale", glass.scale * 1.18, 0.28)
		"raise":
			Fx.pillar(root, p, color, 2.6, 0.7)
			AbilityFx.ground(root, p, 1.0, AbilityFx.Ground.RUNE, color, 0.3, 0.4, 0.3, 5.0)
			Fx.snow_puff(root, p + Vector3(0.0, 0.2, 0.0), AbilityFx.amount(10), 2.2, 0.6)
		_:
			return false
	return true


## The picture of an item rises over the hero who used it.
static func _show_item(root: Node, at: Vector3, item: String) -> void:
	if not ItemDB.exists(item):
		return
	var picture := Sprite3D.new()
	picture.texture = ItemDB.icon(item)
	picture.pixel_size = 0.9 / float(picture.texture.get_width())
	picture.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	picture.no_depth_test = true
	picture.render_priority = 5
	root.add_child(picture)
	picture.global_position = at + Vector3(0.0, 2.9, 0.0)
	picture.scale = Vector3.ONE * 0.3
	var tween: Tween = picture.create_tween()
	tween.tween_property(picture, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(picture, "position:y", picture.position.y + 0.7, 0.9)
	tween.tween_property(picture, "modulate:a", 0.0, 0.25)
	tween.tween_callback(picture.queue_free)


static func augment_gained(champion: Champion, augment: String) -> void:
	if Fx.is_headless() or Game.current == null or champion.dead:
		return
	var root: Node3D = Game.current.local_fx_root()
	var color: Color = AugmentDB.color(augment)
	var tier: int = AugmentDB.tier(augment)
	var at: Vector3 = champion.display_position()
	Fx.pillar(root, at, color, 4.0 + 2.0 * tier, 0.8)
	AbilityFx.wall(root, at, 1.8 + 0.6 * tier, 1.6 + 0.5 * tier, color, 0.6)
	AbilityFx.ground(root, at, 1.8 + 0.4 * tier, AbilityFx.Ground.RUNE, color, 0.35, 0.8, 0.6, [6.0, 8.0, 5.0][tier])
	AbilityFx.motes(root, at, color, 1.0, 20 + 12 * tier, 1.3, 2.6)


## A jagged flash of light between two points, seen from above. `swing`: how far it leaves the straight line.
static func bolt(root: Node, from: Vector3, to: Vector3, color: Color, duration: float, width: float, swing: float) -> void:
	if Fx.is_headless() or from.distance_squared_to(to) < 0.05:
		return
	if _bolt_material == null:
		_bolt_material = StandardMaterial3D.new()
		_bolt_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_bolt_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_bolt_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_bolt_material.disable_fog = true
		_bolt_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_bolt_material.vertex_color_use_as_albedo = true
	var camera: Camera3D = root.get_viewport().get_camera_3d()
	var look: Vector3 = (camera.global_position - (from + to) * 0.5).normalized() if camera else Vector3.UP
	var along: Vector3 = to - from
	var side: Vector3 = along.cross(look).normalized()
	var steps: int = clampi(int(along.length() / 0.7), 4, 14)
	var mesh := ImmediateMesh.new()
	for strand: int in range(2):
		var thick: float = width if strand == 0 else width * 0.4
		var points: PackedVector3Array = []
		for i: int in range(steps + 1):
			var t: float = float(i) / float(steps)
			var off: float = 0.0 if i == 0 or i == steps else randf_range(-1.0, 1.0) * swing * (1.0 if strand == 0 else 1.7)
			points.append(from + along * t + side * off + look * 0.05)
		for halo: bool in [true, false]:
			mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, _bolt_material)
			for i: int in range(points.size()):
				var half: float = thick * (1.7 if halo else 0.5) * (0.35 + 0.65 * sin(PI * (0.12 + 0.76 * float(i) / float(steps))))
				mesh.surface_set_color(Color(color, 0.35) if halo else Color(color.lightened(0.7) * 1.7, 1.0))
				mesh.surface_add_vertex(points[i] - side * half)
				mesh.surface_set_color(Color(color, 0.35) if halo else Color(color.lightened(0.7) * 1.7, 1.0))
				mesh.surface_add_vertex(points[i] + side * half)
			mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(node)
	var tween: Tween = node.create_tween()
	tween.tween_interval(duration * 0.35)
	tween.tween_property(node, "transparency", 1.0, duration * 0.65)
	tween.tween_callback(node.queue_free)


static func _black_hole(root: Node, p: Vector3, radius: float, color: Color) -> void:
	AbilityFx.ground(root, p, radius, AbilityFx.Ground.LIQUID, color, 0.25, 0.35, 0.45, 6.0, Color(0.02, 0.0, 0.06))
	var core := AbilityFx.bubble(_holder(root, p, 1.4), 1.3, color, AbilityFx.Shell.SPIRIT)
	var heart := MeshInstance3D.new()
	heart.mesh = Fx.sphere_mesh()
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.01, 0.0, 0.02)
	heart.material_override = black
	core.add_child(heart)
	var size: Vector3 = core.scale
	core.scale = size * 0.05
	var tween: Tween = core.create_tween()
	tween.tween_property(core, "scale", size * 1.25, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(0.3)
	tween.tween_property(core, "scale", size * 0.02, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# Rings that fall inwards.
	for i: int in range(3):
		AbilityFx._later(root, 0.12 * i, func() -> void: AbilityFx.wall(root, p, 0.3, 1.2, color, 0.42, radius / 0.3))


static func _holder(root: Node, pos: Vector3, lifetime: float) -> Node3D:
	var node := Node3D.new()
	root.add_child(node)
	node.position = pos
	Fx._auto_free(node, lifetime)
	return node


# --- What stays on a hero --------------------------------------------------------------------------

## Augments and items that can be seen all the time: a storm, ducks, a drum, a ring of fire.
const AURAS: Dictionary = {"living_blizzard": true, "duck_parade": true, "war_drum": true, "phoenix_feather": true,
		"ember_cinder": true, "titan_plate": true}


static func aura(champion: Champion, augment: String) -> Node3D:
	match augment:
		"living_blizzard":
			return Blizzard.make(champion)
		"duck_parade":
			return Ducks.make(champion)
		"war_drum":
			return Pulse.make(champion, Color(1.0, 0.62, 0.25), float(AugmentDB.AUGMENTS[augment]["reach"]))
		"phoenix_feather":
			return Embers.make(champion)
		"ember_cinder", "titan_plate":
			return FireRing.make(champion, float(ItemDB.get_item(augment)["reach"]), augment == "titan_plate")
	return null


## Embers that burn on the ground around the hero.
class FireRing extends Node3D:
	var hero: Champion
	var _ring: MeshInstance3D
	var _sparks: CPUParticles3D

	static func make(champion: Champion, reach: float, strong: bool) -> FireRing:
		var fire := FireRing.new()
		fire.hero = champion
		champion.add_child(fire)
		fire._ring = Fx.ground_decal(fire, reach, Fx.SHAPE_RING, Color(1.0, 0.42, 0.12, 0.55 if strong else 0.32))
		(fire._ring.material_override as ShaderMaterial).set_shader_parameter("edge_width", 0.07 if strong else 0.04)
		fire._sparks = PerkFx.rising(fire, Color(1.0, 0.46, 0.12), 26 if strong else 11, 0.13 if strong else 0.09)
		fire._sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		fire._sparks.emission_ring_axis = Vector3.UP
		fire._sparks.emission_ring_height = 0.1
		fire._sparks.emission_ring_radius = reach
		fire._sparks.emission_ring_inner_radius = reach * 0.8
		fire._sparks.position.y = 0.15
		return fire

	func _process(_delta: float) -> void:
		position = hero.display_position() - hero.global_position
		visible = not hero.dead and hero.visual.visible
		_sparks.emitting = visible


## A snowstorm that follows the hero around.
class Blizzard extends Node3D:
	var hero: Champion

	static func make(champion: Champion) -> Blizzard:
		var storm := Blizzard.new()
		storm.hero = champion
		champion.add_child(storm)
		var reach: float = float(AugmentDB.AUGMENTS["living_blizzard"]["reach"])
		var ring: MeshInstance3D = Fx.ground_decal(storm, reach, Fx.SHAPE_RING, Color(0.62, 0.86, 1.0, 0.55))
		(ring.material_override as ShaderMaterial).set_shader_parameter("edge_width", 0.05)
		for layer: int in range(2):
			var flakes := CPUParticles3D.new()
			flakes.amount = AbilityFx.amount(46 if layer == 0 else 16)
			flakes.lifetime = 1.5
			flakes.local_coords = true
			flakes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			flakes.emission_ring_axis = Vector3.UP
			flakes.emission_ring_height = 0.4
			flakes.emission_ring_radius = reach
			flakes.emission_ring_inner_radius = reach * 0.35
			flakes.direction = Vector3.UP
			flakes.spread = 10.0
			flakes.gravity = Vector3.ZERO
			flakes.initial_velocity_min = 0.3
			flakes.initial_velocity_max = 1.3
			flakes.orbit_velocity_min = 0.32
			flakes.orbit_velocity_max = 0.52
			flakes.scale_amount_min = 0.5
			flakes.scale_amount_max = 1.2
			flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var quad := QuadMesh.new()
			quad.size = Vector2.ONE * (0.24 if layer == 0 else 1.7)
			quad.material = Fx.soft_material(Color(0.86, 0.95, 1.0, 0.9 if layer == 0 else 0.10), layer == 0)
			flakes.mesh = quad
			storm.add_child(flakes)
			flakes.position.y = 0.35
		return storm

	func _process(_delta: float) -> void:
		position = hero.display_position() - hero.global_position
		visible = not hero.dead and hero.visual.visible


## Rubber ducks that march around the hero.
class Ducks extends Node3D:
	var hero: Champion
	var _age: float = 0.0

	static func make(champion: Champion) -> Ducks:
		var parade := Ducks.new()
		parade.hero = champion
		champion.add_child(parade)
		var table: Dictionary = AugmentDB.AUGMENTS["duck_parade"]
		var count: int = int(table["ducks"])
		for i: int in range(count):
			var angle: float = TAU * float(i) / float(count)
			var duck := MeshInstance3D.new()
			duck.mesh = PerkFx.duck_mesh()
			parade.add_child(duck)
			duck.position = Vector3(cos(angle), 0.0, sin(angle)) * float(table["ring"])
			duck.rotation.y = -angle
			duck.scale = Vector3.ONE * 1.15
		return parade

	func _process(delta: float) -> void:
		_age += delta
		position = hero.display_position() - hero.global_position
		visible = not hero.dead and hero.visual.visible
		rotation.y = -_age * 2.6
		for i: int in range(get_child_count()):
			var duck: Node3D = get_child(i) as Node3D
			var step: float = _age * 9.0 + i * 1.9
			duck.position.y = 0.05 + absf(sin(step)) * 0.16
			duck.rotation.z = sin(step) * 0.22


## A ring that beats outwards from the hero.
class Pulse extends Node3D:
	var hero: Champion
	var tint: Color
	var reach: float
	var _left: float = 0.0

	static func make(champion: Champion, color: Color, radius: float) -> Pulse:
		var pulse := Pulse.new()
		pulse.hero = champion
		pulse.tint = color
		pulse.reach = radius
		champion.add_child(pulse)
		return pulse

	func _process(delta: float) -> void:
		_left -= delta
		if _left <= 0.0 and not hero.dead and hero.visual.is_visible_in_tree() and Game.current != null and Game.current.is_playing():
			_left = 1.6
			AbilityFx.ground(Game.current.local_fx_root(), hero.display_position(), reach * 0.55, AbilityFx.Ground.SOUND, Color(tint, 0.5), 0.9, 0.0, 0.35)


## Sparks that rise from a hero whose phoenix feather is ready.
class Embers extends Node3D:
	var hero: Champion
	var _sparks: CPUParticles3D

	static func make(champion: Champion) -> Embers:
		var embers := Embers.new()
		embers.hero = champion
		champion.add_child(embers)
		embers._sparks = PerkFx.rising(embers, Color(1.0, 0.5, 0.14), 9, 0.10)
		return embers

	func _process(_delta: float) -> void:
		position = hero.display_position() - hero.global_position
		var at: int = hero.augments.find("phoenix_feather")
		var ready: bool = at >= 0 and at < hero.badges.size() and hero.badges[at] >= 0
		_sparks.emitting = ready and not hero.dead and hero.visual.is_visible_in_tree()


static func rising(parent: Node3D, color: Color, count: int, size: float) -> CPUParticles3D:
	var sparks := CPUParticles3D.new()
	sparks.amount = AbilityFx.amount(count)
	sparks.lifetime = 0.9
	sparks.local_coords = false
	sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sparks.emission_sphere_radius = 0.5
	sparks.direction = Vector3.UP
	sparks.spread = 16.0
	sparks.gravity = Vector3(0.0, 1.6, 0.0)
	sparks.initial_velocity_min = 0.6
	sparks.initial_velocity_max = 1.7
	sparks.scale_amount_min = 0.5
	sparks.scale_amount_max = 1.1
	sparks.mesh = Fx._spark_mesh(color, size, true)
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sparks)
	sparks.position.y = 0.5
	return sparks


## Burning, weakened, frozen in time or impossible to hold (see Champion._update_status_fx).
static func status(champion: Champion, flag: int) -> Node3D:
	var node := Node3D.new()
	champion.visual.add_child(node)
	match flag:
		GameConst.FLAG_BURNING:
			rising(node, Color(1.0, 0.42, 0.10), 20, 0.17)
		GameConst.FLAG_WEAKENED:
			var ring: MeshInstance3D = Fx.ground_decal(node, 1.0, Fx.SHAPE_RING, Color(0.9, 0.6, 0.2, 0.8))
			(ring.material_override as ShaderMaterial).set_shader_parameter("edge_width", 0.16)
			var dust := rising(node, Color(0.75, 0.5, 0.2), 10, 0.13)
			dust.gravity = Vector3(0.0, -2.4, 0.0)
			dust.position.y = 1.9
		GameConst.FLAG_STASIS:
			AbilityFx.bubble(node, 1.45, Color(1.0, 0.74, 0.22), AbilityFx.Shell.FACETS)
		GameConst.FLAG_STEADY:
			var halo: MeshInstance3D = Fx.ground_decal(node, 1.15, Fx.SHAPE_RING, Color(0.95, 0.98, 1.0, 0.9))
			(halo.material_override as ShaderMaterial).set_shader_parameter("edge_width", 0.12)
			rising(node, Color(0.85, 0.95, 1.0), 8, 0.09)
		GameConst.FLAG_BLEEDING:
			var drops := rising(node, Color(0.86, 0.04, 0.07), 12, 0.11)
			drops.mesh = Fx._spark_mesh(Color(0.86, 0.04, 0.07), 0.11, false)
			drops.emission_sphere_radius = 0.34
			drops.initial_velocity_max = 0.8
			drops.gravity = Vector3(0.0, -9.0, 0.0)
			drops.lifetime = 0.55
			drops.position.y = 1.25
		GameConst.FLAG_STRONG:
			var light := Color(1.0, 0.90, 0.60)
			var crown: MeshInstance3D = Fx.ground_decal(node, 1.25, Fx.SHAPE_RING, Color(light, 0.9))
			(crown.material_override as ShaderMaterial).set_shader_parameter("edge_width", 0.14)
			rising(node, light, 16, 0.12)
	return node


# --- Projectiles -------------------------------------------------------------------------------------

static func build_projectile(parent: Node3D, style: String) -> bool:
	match style:
		"snowball":
			var ball := MeshInstance3D.new()
			ball.mesh = Fx.sphere_mesh()
			var snow := StandardMaterial3D.new()
			snow.albedo_color = Color(0.93, 0.97, 1.0)
			snow.emission_enabled = true
			snow.emission = Color(0.35, 0.55, 0.75)
			snow.emission_energy_multiplier = 0.5
			snow.roughness = 0.9
			ball.material_override = snow
			parent.add_child(ball)
			ball.scale = Vector3.ONE * (0.42 / maxf((ball.mesh as SphereMesh).radius, 0.01))
			ball.create_tween().set_loops().tween_property(ball, "rotation:x", -TAU, 0.35).as_relative()
			FxStyles._comet(parent, 1.3, 3.6, Color(0.70, 0.90, 1.0))
			FxStyles._trail(parent, Color(0.85, 0.95, 1.0), 0.16)
			return true
		"bee":
			var bee := Node3D.new()
			parent.add_child(bee)
			for part: Array in [[0.13, 0.0, Color(1.0, 0.78, 0.10)], [0.12, 0.13, Color(0.10, 0.07, 0.03)], [0.10, 0.25, Color(1.0, 0.78, 0.10)]]:
				var piece := MeshInstance3D.new()
				piece.mesh = Fx.sphere_mesh()
				var coat := StandardMaterial3D.new()
				coat.albedo_color = part[2]
				coat.emission_enabled = true
				coat.emission = (part[2] as Color) * 0.7
				piece.material_override = coat
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bee.add_child(piece)
				piece.position.z = part[1]
				piece.scale = Vector3.ONE * (float(part[0]) / maxf((piece.mesh as SphereMesh).radius, 0.01))
			var wobble: Tween = bee.create_tween().set_loops()
			wobble.tween_property(bee, "position:y", 0.22, 0.09).set_trans(Tween.TRANS_SINE)
			wobble.tween_property(bee, "position:y", -0.10, 0.09).set_trans(Tween.TRANS_SINE)
			FxStyles._comet(parent, 0.35, 1.3, Color(1.0, 0.75, 0.2) * 0.7)
			return true
	return false


## A rubber duck out of a few round shapes, 0.6 m tall, facing -Z.
static func duck_mesh() -> ArrayMesh:
	if _duck:
		return _duck
	_duck = ArrayMesh.new()
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(1.0, 0.80, 0.10)
	yellow.roughness = 0.25
	yellow.rim_enabled = true
	yellow.rim = 0.6
	yellow.emission_enabled = true
	yellow.emission = Color(0.55, 0.36, 0.02)
	yellow.emission_energy_multiplier = 0.55
	var orange := yellow.duplicate() as StandardMaterial3D
	orange.albedo_color = Color(1.0, 0.40, 0.05)
	orange.emission = Color(0.5, 0.15, 0.0)
	var dark := yellow.duplicate() as StandardMaterial3D
	dark.albedo_color = Color(0.03, 0.03, 0.05)
	dark.emission = Color.BLACK
	# Centre, size, material: body, chest, tail, head, two wings; beak; eyes.
	var parts: Array = [
		[yellow, [[Vector3(0.0, 0.17, 0.02), Vector3(0.21, 0.16, 0.27)], [Vector3(0.0, 0.24, 0.27), Vector3(0.07, 0.08, 0.10)],
				[Vector3(0.0, 0.43, -0.14), Vector3(0.15, 0.15, 0.15)], [Vector3(0.19, 0.20, 0.06), Vector3(0.05, 0.09, 0.15)],
				[Vector3(-0.19, 0.20, 0.06), Vector3(0.05, 0.09, 0.15)]]],
		[orange, [[Vector3(0.0, 0.40, -0.31), Vector3(0.09, 0.03, 0.09)]]],
		[dark, [[Vector3(0.08, 0.47, -0.25), Vector3(0.025, 0.03, 0.025)], [Vector3(-0.08, 0.47, -0.25), Vector3(0.025, 0.03, 0.025)]]],
	]
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 14
	ball.rings = 7
	for part: Array in parts:
		var tool := SurfaceTool.new()
		for shape: Array in part[1]:
			tool.append_from(ball, 0, Transform3D(Basis.from_scale(shape[1]), shape[0]))
		tool.set_material(part[0])
		tool.commit(_duck)
	return _duck
