class_name LivingPainting
extends Control
## A painting that lives, behind the main menu and the lobby. It is a puppet: every head, arm, ear and wing is a flat part of
## its own that turns around its joint and never stretches, in front of a painting of the empty place. The parts are cut by
## tools/make_puppets.py; tools/puppets.py says how each one moves. A new painting fades in over the old one.

const BACK: Shader = preload("res://assets/shaders/ui_painting.gdshader")
const PART: Shader = preload("res://assets/shaders/ui_puppet.gdshader")
const FOLDER: String = "res://assets/SplashArts/%s_%s"
const WIDTH: float = 1344.0   ## All numbers of a puppet are pixels of a painting that wide.
const MARGIN: float = 1.065   ## The painting is a little larger than the screen, so that its edge never shows.
const SLIDE := Vector2(9.0, 5.0)  ## How far the hero slides against the mouse. The place behind him slides the other way.
const CHEER: float = 2.8      ## Seconds.

var _layer: Layer
var _look: Vector2 = Vector2.ZERO
var _time: float = randf() * 40.0


## One flat part. It only ever turns and slides.
class Part:
	extends Node2D

	var who: String
	var home: Vector2          # Where its joint is, seen from the joint of what it hangs on.
	var near: float
	var sway: float
	var shift: Vector2
	var pace: float
	var phase: float
	var rare: bool
	var cheer: float
	var waves: float
	var look: ShaderMaterial   # Only of parts with eyes.
	var _sheet: Texture2D
	var _to: Rect2
	var _from: Rect2

	func _init(facts: Dictionary, sheet: Texture2D, unit: float, tall: float, extras: Dictionary) -> void:
		name = facts["name"]
		who = facts["who"]
		_sheet = sheet
		var from: Array = facts["from"]
		var pivot := Vector2(facts["pivot"][0], facts["pivot"][1])
		_from = Rect2(from[0], from[1], from[2], from[3])
		_to = Rect2(Vector2(facts["at"][0], facts["at"][1]) - pivot, _from.size / unit)
		home = pivot
		near = facts.get("near", 0.0)
		sway = deg_to_rad(facts.get("sway", 0.0))
		var slide: Array = facts.get("shift", [0.0, 0.0])
		shift = Vector2(slide[0], slide[1])
		pace = TAU / float(facts.get("seconds", 5.0))
		phase = float(facts.get("phase", 0.0)) * TAU
		rare = facts.get("rare", false)
		cheer = deg_to_rad(facts.get("cheer", 0.0))
		waves = facts.get("waves", 0.0)
		show_behind_parent = facts.get("behind", false)
		var skin := ShaderMaterial.new()
		skin.shader = PART
		for extra: String in extras:
			skin.set_shader_parameter(extra, extras[extra])
		skin.set_shader_parameter("joint", pivot)
		skin.set_shader_parameter("extent", Vector2(WIDTH, tall))
		skin.set_shader_parameter("burns", 1.0 if facts.get("burns", false) else 0.0)
		material = skin
		if facts.get("blinks", false):
			look = skin

	func _draw() -> void:
		draw_texture_rect_region(_sheet, _to, _from)


## One painting with its puppet.
class Layer:
	extends CanvasGroup

	var painting: String
	var people: Array
	var sparks: Array
	var tall: float
	var extent: Vector2
	var pulse: float = 0.0
	var _back := Sprite2D.new()
	var _back_near: float
	var _parts: Array[Part] = []
	var _awake: float = 0.0        # A puppet starts in the pose of the painting.
	var _cheers: Dictionary = {}   # who -> seconds left
	var _blinks: Dictionary = {}   # who -> seconds until the next one, below zero while it lasts
	var _time: float = randf() * 20.0

	func _init(what: String, room: Vector2) -> void:
		painting = what
		var rig: Dictionary = (load(FOLDER % [what, "rig.json"]) as JSON).data
		people = rig["people"]
		sparks = rig["sparks"]
		tall = rig["size"][1]
		_back_near = rig["back"]
		var glow := load(FOLDER % [what, "glow.webp"]) as Texture2D
		_back.texture = load(FOLDER % [what, "back.webp"]) as Texture2D
		_back.centered = false
		_back.scale = Vector2(WIDTH, tall) / _back.texture.get_size()
		var view := ShaderMaterial.new()
		view.shader = BACK
		view.set_shader_parameter("map", glow)
		view.set_shader_parameter("noise_tex", ModelLib.NOISE)
		_back.material = view
		add_child(_back)
		var extras: Dictionary = {"map": glow, "lids": load(FOLDER % [what, "lids.webp"]), "noise_tex": ModelLib.NOISE}
		var sheet := load(FOLDER % [what, "parts.webp"]) as Texture2D
		var known: Dictionary = {}
		for facts: Dictionary in rig["parts"]:
			var part := Part.new(facts, sheet, rig["unit"], tall, extras)
			var on: Part = known.get(facts["on"])
			known[facts["name"]] = part
			_parts.append(part)
			if on:
				part.home -= Vector2(on.get_meta("pivot"))
				on.add_child(part)
			else:
				add_child(part)
			part.set_meta("pivot", Vector2(facts["pivot"][0], facts["pivot"][1]))
			if part.look:
				_blinks[part.who] = randf_range(1.0, 5.0)
		fit(room)
		alone()

	## Covers the room.
	func fit(room: Vector2) -> void:
		var size: float = maxf(room.x / WIDTH, room.y / tall) * MARGIN
		scale = Vector2.ONE * size
		extent = Vector2(WIDTH, tall) * size
		position = (room - extent) * 0.5

	## Fading as one picture costs a copy of the screen, so it is only on while that happens.
	func alone() -> void:
		RenderingServer.canvas_item_set_canvas_group_mode(get_canvas_item(), RenderingServer.CANVAS_GROUP_MODE_DISABLED)

	func together() -> void:
		fit_margin = fit_margin + 0.01

	func cheer(who: String) -> void:
		if _cheers.get(who, 0.0) > CHEER * 0.35:
			return
		_cheers[who] = CHEER
		if _blinks.has(who):
			_blinks[who] = 0.0

	func live(delta: float, look: Vector2) -> void:
		_time += delta
		_awake = move_toward(_awake, 1.0, delta * 0.7)
		pulse = maxf(0.0, pulse - delta * 1.6)
		for who: String in _cheers:
			_cheers[who] = maxf(0.0, _cheers[who] - delta)
		var ease: float = smoothstep(0.0, 1.0, _awake)
		_back.position = -look * SLIDE * _back_near * ease
		(_back.material as ShaderMaterial).set_shader_parameter("pulse", pulse)
		for i: int in range(_parts.size()):
			var part: Part = _parts[i]
			part.phase += delta * part.pace
			var swing: float = sin(part.phase + 0.35 * sin(part.phase)) * (0.85 + 0.15 * sin(part.phase * 0.37))
			if part.rare:
				swing *= smoothstep(0.35, 0.7, sin(_time * 0.55 + float(i)))
			swing *= ease
			var done: float = 1.0 - float(_cheers.get(part.who, 0.0)) / CHEER
			var joy: float = smoothstep(0.0, 0.3, done) * (1.0 - smoothstep(0.6, 1.0, done))
			var gesture: float = joy * (sin(done * TAU * part.waves) if part.waves > 0.0 else 1.0)
			part.rotation = part.sway * swing * (1.0 - 0.6 * joy) + part.cheer * gesture
			part.position = part.home + part.shift * swing - look * SLIDE * part.near * ease
			if part.look:
				part.look.set_shader_parameter("lid", _lid(part.who))
			(part.material as ShaderMaterial).set_shader_parameter("pulse", pulse)
		for who: String in _blinks:
			_blinks[who] -= delta
			if _blinks[who] < -0.24:
				_blinks[who] = 0.25 if randf() < 0.18 else randf_range(2.4, 6.5)  # Sometimes twice.

	## How far closed somebody's eyes are.
	func _lid(who: String) -> float:
		var since: float = -float(_blinks[who])
		return smoothstep(0.0, 0.07, since) * (1.0 - smoothstep(0.13, 0.24, since))


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	UI.full_rect(self)
	resized.connect(func() -> void:
		if _layer:
			_layer.fit(size)
	)
	_snow(70, 0.05, 0.13, 26.0, 0.55)
	_snow(16, 0.22, 0.55, 62.0, 0.30)


static func has(painting: String) -> bool:
	return ResourceLoader.exists(FOLDER % [painting, "rig.json"])


## Snow in front of the painting. It starts long ago, so the air is full at once.
func _snow(amount: int, small: float, large: float, speed: float, strength: float) -> void:
	var flakes := CPUParticles2D.new()
	flakes.amount = amount
	flakes.lifetime = 900.0 / speed
	flakes.preprocess = flakes.lifetime
	flakes.texture = UI.soft_dot()
	flakes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	flakes.emission_rect_extents = Vector2(900.0, 6.0)
	flakes.position = Vector2(740.0, -20.0)
	flakes.direction = Vector2(-0.35, 1.0)
	flakes.spread = 12.0
	flakes.gravity = Vector2.ZERO
	flakes.initial_velocity_min = speed * 0.75
	flakes.initial_velocity_max = speed * 1.35
	flakes.scale_amount_min = small
	flakes.scale_amount_max = large
	flakes.color = Color(0.93, 0.97, 1.0, strength)
	add_child(flakes)


func _sparks(layer: Layer) -> void:
	for spot: Array in layer.sparks:
		var sparks: CPUParticles2D = MomentBanner.shower(18, Vector2(float(spot[2]) * WIDTH, 5.0))
		sparks.position = Vector2(float(spot[0]) * WIDTH, float(spot[1]) * layer.tall)
		sparks.lifetime = 2.6
		sparks.preprocess = 2.6
		sparks.direction = Vector2(0.1, -1.0)
		sparks.spread = 22.0
		sparks.gravity = Vector2(4.0, -14.0)
		sparks.initial_velocity_min = 22.0
		sparks.initial_velocity_max = 62.0
		sparks.scale_amount_min = 0.06
		sparks.scale_amount_max = 0.17
		sparks.color = Color(1.0, 0.62, 0.22)
		sparks.emitting = true
		layer.add_child(sparks)


## Fades to another painting ("team" or a hero). The same one again changes nothing.
func show_painting(painting: String, seconds: float = 0.45) -> void:
	if (_layer and _layer.painting == painting) or not has(painting):
		return
	var old: Layer = _layer
	_layer = Layer.new(painting, size if size.x > 1.0 else get_viewport_rect().size)
	add_child(_layer)
	move_child(_layer, old.get_index() + 1 if old else 0)
	_sparks(_layer)
	_layer.live(0.0, _look)
	if old == null:
		return
	_layer.pulse = 1.0
	_layer.together()
	_layer.self_modulate.a = 0.0
	var tween := _layer.create_tween()
	tween.tween_property(_layer, "self_modulate:a", 1.0, seconds)
	tween.tween_callback(_layer.alone)
	tween.tween_callback(old.queue_free)


## Somebody in the painting is happy for a moment.
func cheer(who: StringName) -> void:
	if _layer:
		_layer.cheer(String(who))
		_layer.pulse = 0.7


## The hero of the team picture under the mouse, or an empty name.
func champion_at(mouse: Vector2) -> StringName:
	if _layer == null:
		return &""
	var spot: Vector2 = (mouse - _layer.position) / _layer.extent
	for person: Array in _layer.people:
		if ((spot - Vector2(person[1], person[2])) / Vector2(person[3], person[4])).length() < 1.0:
			return StringName(person[0])
	return &""


func _process(delta: float) -> void:
	_time += delta
	var mouse: Vector2 = (get_local_mouse_position() / size * 2.0 - Vector2.ONE).clampf(-1.0, 1.0)
	_look = _look.lerp(mouse * 0.8 + Vector2(sin(_time * 0.31), sin(_time * 0.43)) * 0.22, 1.0 - exp(-delta * 2.2))
	for child: Node in get_children():
		if child is Layer:
			(child as Layer).live(delta, _look)
