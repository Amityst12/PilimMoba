class_name UI
extends RefCounted
## Small factory helpers for building UI in code.


## Green, yellow or red for the delay of a connection.
static func delay_tint(milliseconds: int) -> Color:
	return Color(0.55, 0.92, 0.66) if milliseconds < 80 else Color(1.0, 0.84, 0.42) if milliseconds < 160 else Color(1.0, 0.48, 0.42)


static func label(text: String, size: int = 15, color: Color = UITheme.TEXT, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", UITheme.font(true))
	return l


## Title in carved capitals (Latin letters only).
static func title(text: String, size: int = 24, color: Color = UITheme.ACCENT) -> Label:
	var l := outlined(label(text, size, color), maxi(4, size / 6))
	l.add_theme_font_override("font", UITheme.title_font())
	return l


## Polished metal on a title: light above, a dark horizon and a glint that passes now and then.
static func gild(l: Label, height: float) -> Label:
	var metal := ShaderMaterial.new()
	metal.shader = preload("res://assets/shaders/ui_title.gdshader")
	metal.set_shader_parameter("height", height)
	l.material = metal
	return l


## Content of a rich tooltip; the frame comes from the theme.
static func tip(bbcode: String) -> RichTextLabel:
	var r := rich(bbcode)
	r.custom_minimum_size = Vector2(300, 0)
	return r


## What hangs on the mouse while an item is dragged.
static func drag_picture(picture: Texture2D, side: float) -> Control:
	var holder := Control.new()
	holder.z_index = 100
	var image := texture_rect(picture, Vector2(side, side))
	image.size = Vector2(side, side)
	image.position = Vector2(side, side) * -0.5
	image.modulate.a = 0.85
	holder.add_child(image)
	return holder


static func outlined(l: Label, outline: int = 4) -> Label:
	l.add_theme_constant_override("outline_size", outline)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	return l


static func button(text: String, callback: Callable = Callable(), min_width: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.x = min_width
	b.focus_mode = Control.FOCUS_NONE
	if callback.is_valid():
		b.pressed.connect(callback)
	b.pressed.connect(func() -> void: Sfx.play("click", -6.0))
	b.mouse_entered.connect(func() -> void: Sfx.play("hover", -16.0, 0.02))
	return b


static func vbox(separation: int = 8) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box


static func hbox(separation: int = 8) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box


static func panel(style: StyleBox = null) -> PanelContainer:
	var p := PanelContainer.new()
	if style:
		p.add_theme_stylebox_override("panel", style)
	return p


static func margin(all: int) -> MarginContainer:
	var m := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, all)
	return m


static func spacer(horizontal: bool = true) -> Control:
	var c := Control.new()
	if horizontal:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func rich(bbcode: String = "", fit: bool = true) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = fit
	r.scroll_active = not fit
	r.text = bbcode
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func texture_rect(texture: Texture2D, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


static func full_rect(control: Control) -> Control:
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return control


static func champion_portrait(champion_id: String) -> Texture2D:
	var data: ChampionData = ChampionDB.get_champion(StringName(champion_id))
	return data.portrait if data else null


## Round spot with soft edges, for shadows and sparks.
static func soft_dot() -> GradientTexture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	var dot := GradientTexture2D.new()
	dot.gradient = ramp
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(0.5, 0.0)
	return dot


## Opens a screen out of black. The cover never catches the mouse.
static func fade_in(screen: Node, seconds: float = 0.6) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	var cover := full_rect(ColorRect.new()) as ColorRect
	cover.color = Color(0.005, 0.010, 0.025)
	cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(cover)
	screen.add_child(layer)
	var tween := cover.create_tween()
	tween.tween_interval(0.08)
	tween.tween_property(cover, "modulate:a", 0.0, seconds).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(layer.queue_free)


## Where the face is in each splash art (tools/make_ui_art.py uses the same places).
const FACES: Dictionary = {
	&"erez": Vector2(0.507, 0.225), &"stephen": Vector2(0.51, 0.25), &"amit": Vector2(0.484, 0.215), &"nissim": Vector2(0.516, 0.225),
	&"rogo": Vector2(0.511, 0.235), &"yakir": Vector2(0.531, 0.215), &"edgy": Vector2(0.49, 0.205),
	&"duckduck": Vector2(0.50, 0.23),
	&"oran": Vector2(0.505, 0.30), &"rotem": Vector2(0.515, 0.31), &"luria": Vector2(0.503, 0.285),
}


## A strip of a champion's splash art around his face. `face_at` is where the face lands inside the strip,
## `fades` how far the left, right and bottom edges melt away.
static func splash_strip(data: ChampionData, dimensions: Vector2, zoom: float, face_at: Vector2, fades: Vector3) -> TextureRect:
	var strip := texture_rect(data.get_splash_art(), dimensions)
	strip.stretch_mode = TextureRect.STRETCH_SCALE
	strip.size = dimensions
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/shaders/ui_splash.gdshader")
	var aspect: float = dimensions.x / dimensions.y
	var span := Vector2(1.0, 1.7917 / aspect) if aspect > 1.7917 else Vector2(aspect / 1.7917, 1.0)
	span /= zoom
	look.set_shader_parameter("aspect", aspect)
	look.set_shader_parameter("art_aspect", 1.7917)
	look.set_shader_parameter("zoom", zoom)
	look.set_shader_parameter("focus", (FACES.get(data.id, Vector2(0.5, 0.25)) as Vector2) - (face_at - Vector2(0.5, 0.5)) * span)
	look.set_shader_parameter("left_fade", fades.x)
	look.set_shader_parameter("right_fade", fades.y)
	look.set_shader_parameter("bottom_fade", fades.z)
	strip.material = look
	return strip


## From the ground to the highest feather or horn of a standing model.
static func model_height(model: Node3D) -> float:
	var top: float = 0.0
	for mesh: Node in model.find_children("*", "MeshInstance3D", true, false):
		top = maxf(top, (mesh as MeshInstance3D).get_aabb().end.y)
	return top
