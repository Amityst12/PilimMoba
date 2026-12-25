class_name UICursor
extends RefCounted
## Custom mouse cursors drawn procedurally (default gold arrow, red sword for attacks).

const SIZES: Array[float] = [1.0, 1.5, 2.1]  ## Settings.pointer_size: the usual one, a large one, a huge one.
const OUTLINE: Array[Vector2] = [Vector2(1, 1), Vector2(1, 24), Vector2(7, 18), Vector2(12, 28), Vector2(16, 26), Vector2(11, 16), Vector2(19, 16)]

static var _default_tex: ImageTexture
static var _attack_tex: ImageTexture
static var _current: int = -1


static func set_attack(attack: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var mode: int = 1 if attack else 0
	if mode == _current:
		return
	_current = mode
	if _default_tex == null:
		var zoom: float = SIZES[clampi(Settings.pointer_size, 0, SIZES.size() - 1)] * clampf(DisplayServer.screen_get_size().y / 1080.0, 1.0, 2.0)
		_default_tex = ImageTexture.create_from_image(_draw_arrow(Color(1.0, 0.85, 0.45), Color(0.13, 0.07, 0.02), zoom))
		_attack_tex = ImageTexture.create_from_image(_draw_arrow(Color(1.0, 0.36, 0.3), Color(0.22, 0.02, 0.02), zoom))
	Input.set_custom_mouse_cursor(_attack_tex if attack else _default_tex, Input.CURSOR_ARROW, Vector2.ONE * 2.0)


## Another size was chosen.
static func redraw() -> void:
	var attack: bool = _current == 1
	_current = -1
	_default_tex = null
	set_attack(attack)


## A bright arrow in a dark outline, with a thin light line around both: visible on snow and on dark stone.
static func _draw_arrow(fill: Color, outline: Color, zoom: float) -> Image:
	var poly := PackedVector2Array()
	for corner: Vector2 in OUTLINE:
		poly.append((corner + Vector2.ONE) * zoom)
	var image := Image.create(ceili(22.0 * zoom), ceili(31.0 * zoom), false, Image.FORMAT_RGBA8)
	for y: int in range(image.get_height()):
		for x: int in range(image.get_width()):
			var p := Vector2(x + 0.5, y + 0.5)
			var edge: float = INF
			for i: int in range(poly.size()):
				edge = minf(edge, Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()]).distance_to(p))
			if not Geometry2D.is_point_in_polygon(p, poly):
				edge = -edge
			var shade: float = 1.1 - 0.4 * float(y) / float(image.get_height())
			var color: Color = outline.lerp(Color(fill.r * shade, fill.g * shade, fill.b * shade).clamp(), clampf(edge - 1.3 * zoom + 0.5, 0.0, 1.0))
			color = Color(1.0, 0.97, 0.9).lerp(color, clampf(edge + 0.5, 0.0, 1.0))
			color.a = clampf(edge + 1.4, 0.0, 1.0) * (1.0 if edge > -0.5 else 0.75)
			image.set_pixel(x, y, color)
	return image
