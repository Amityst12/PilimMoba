class_name MomentBanner
extends Control
## The big moments of a fight, from a triple kill to a whole team wiped out: a flash, rays of light, the art of the hero
## on a ribbon, gilded words and a shower of gold.

const WORDS: Dictionary = {"triple": "TRIPLE KILL", "quadra": "QUADRA KILL", "penta": "PENTAKILL", "ace": "ACE"}

var _dusk := TextureRect.new()
var _flash: ColorRect
var _rays: ColorRect
var _band: ColorRect
var _ribbon := Control.new()
var _art: TextureRect
var _word: Label
var _who: Label
var _flakes: CPUParticles2D
var _tween: Tween


func _init() -> void:
	UI.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	# The scene behind goes a little darker, so the gold shines instead of burning the snow white.
	var shade := Gradient.new()
	shade.offsets = PackedFloat32Array([0.0, 0.35, 0.62, 1.0])
	shade.colors = PackedColorArray([Color(0.0, 0.01, 0.05, 0.55), Color(0.0, 0.01, 0.05, 0.72), Color(0.0, 0.01, 0.05, 0.40), Color(0.0, 0.01, 0.05, 0.0)])
	var sky := GradientTexture2D.new()
	sky.gradient = shade
	sky.fill_to = Vector2(0.0, 1.0)
	_dusk.texture = sky
	_dusk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dusk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UI.full_rect(_dusk))
	_dusk.anchor_bottom = 0.85
	_flash = _sheet(self, null)
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_flash.material = add
	_rays = _sheet(self, preload("res://assets/shaders/ui_rays.gdshader"))
	var light := _rays.material as ShaderMaterial
	light.set_shader_parameter("noise_tex", ModelLib.NOISE)
	light.set_shader_parameter("centre", Vector2(0.5, 0.31))
	_ribbon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_ribbon.offset_left = -550.0
	_ribbon.offset_right = 550.0
	_ribbon.offset_top = 150.0
	_ribbon.offset_bottom = 300.0
	_ribbon.pivot_offset = Vector2(550.0, 75.0)
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ribbon)
	_band = _sheet(_ribbon, preload("res://assets/shaders/ui_banner.gdshader"))
	(_band.material as ShaderMaterial).set_shader_parameter("dark", 0.92)
	_flakes = shower(80, Vector2(440.0, 20.0))
	_flakes.position = Vector2(550.0, 75.0)
	_flakes.one_shot = true
	_flakes.explosiveness = 0.9
	_flakes.lifetime = 1.7
	_flakes.direction = Vector2(0.0, -1.0)
	_flakes.spread = 70.0
	_flakes.initial_velocity_min = 90.0
	_flakes.initial_velocity_max = 430.0
	_flakes.gravity = Vector2(0.0, 420.0)
	_ribbon.add_child(_flakes)
	_word = UI.gild(UI.title("", 80), 104.0)
	_word.set_meta(&"bleeds", true)  # Slams in from a larger size.
	_word.position = Vector2(440.0, 8.0)
	_word.size = Vector2(620.0, 98.0)
	_word.pivot_offset = _word.size * 0.5
	_who = UI.outlined(UI.label("", 23, UITheme.TEXT, true), 6)
	_who.position = Vector2(440.0, 100.0)
	_who.size = Vector2(620.0, 34.0)
	_who.clip_text = true
	for line: Label in [_word, _who]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_ribbon.add_child(line)


static func _sheet(parent: Control, shader: Shader) -> ColorRect:
	var sheet := UI.full_rect(ColorRect.new()) as ColorRect
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if shader:
		var look := ShaderMaterial.new()
		look.shader = shader
		sheet.material = look
	parent.add_child(sheet)
	return sheet


## Flakes of gold; the caller decides how they fly.
static func shower(amount: int, area: Vector2) -> CPUParticles2D:
	var flakes := CPUParticles2D.new()
	flakes.emitting = false
	flakes.amount = amount
	flakes.texture = UI.soft_dot()
	flakes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	flakes.emission_rect_extents = area
	flakes.scale_amount_min = 0.08
	flakes.scale_amount_max = 0.30
	flakes.color = Color(1.0, 0.80, 0.42)
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.12, 0.7, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	flakes.color_ramp = fade
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flakes.material = add
	return flakes


func play(kind: String, champion: Champion) -> void:
	var power: float = Game.MOMENTS.get(kind, 0.4)
	var tint: Color = GameConst.team_color(champion.team).lightened(0.25)
	var gold: Color = tint.lerp(UITheme.ACCENT, 0.25 + 0.6 * power)
	if _tween:
		_tween.kill()
	if _art:
		_art.queue_free()
	_art = UI.splash_strip(champion.data, Vector2(600.0, 126.0), 1.45, Vector2(0.42, 0.46), Vector3(0.35, 0.55, 0.0))
	_ribbon.add_child(_art)
	_ribbon.move_child(_art, 1)
	_art.position = Vector2(-30.0, 12.0)
	_word.text = WORDS.get(kind, "")
	_word.add_theme_font_size_override("font_size", 82 if _word.text.length() < 10 else 62)
	_who.text = champion.player_name
	_who.add_theme_color_override("font_color", tint)
	_flash.color = Color(gold, 0.06 + 0.16 * power)
	var band := _band.material as ShaderMaterial
	band.set_shader_parameter("tint", gold)
	var light := _rays.material as ShaderMaterial
	light.set_shader_parameter("tint", gold)
	light.set_shader_parameter("strength", 0.25 + 0.45 * power)
	light.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_ribbon.scale = Vector2.ONE * lerpf(0.74, 1.0, power)
	_word.scale = Vector2.ONE * 2.1
	modulate.a = 1.0
	for part: CanvasItem in [_dusk, _rays, _art, _word, _who]:
		part.modulate.a = 0.0
	visible = true
	_flakes.amount = int(24.0 + 90.0 * power)
	_flakes.restart()
	_tween = create_tween().set_parallel()
	_tween.tween_property(_flash, "color:a", 0.0, 0.55)
	_tween.tween_method(func(v: float) -> void: band.set_shader_parameter("open", v), 0.05, 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_art, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_art, "position:x", 40.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_word, "modulate:a", 1.0, 0.12).set_delay(0.06)
	_tween.tween_property(_word, "scale", Vector2.ONE, 0.42).set_delay(0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_who, "modulate:a", 1.0, 0.3).set_delay(0.32)
	_tween.tween_property(_dusk, "modulate:a", 0.45 + 0.55 * power, 0.10)
	_tween.tween_property(_dusk, "modulate:a", 0.0, 0.9).set_delay(1.3 + 1.1 * power)
	_tween.tween_property(_rays, "modulate:a", 1.0, 0.25)
	_tween.tween_property(_rays, "modulate:a", 0.0, 0.9).set_delay(1.3 + 1.1 * power)
	_tween.chain().tween_property(self, "modulate:a", 0.0, 0.4)
	_tween.chain().tween_callback(hide)
