class_name MasteryCrest
extends Control
## How well a player masters a hero: a gem between two tusks, with a ring that fills on the way to the next level.

const TINTS: Array[Color] = [Color(0.45, 0.50, 0.58), Color(0.84, 0.54, 0.33), Color(0.78, 0.87, 0.97), Color(1.0, 0.78, 0.32), Color(0.92, 0.55, 1.0)]

var level: int = 0
var part: float = -1.0  ## Of the way to the next level. Below 0 there is no ring.


static func make(new_level: int, side: float, new_part: float = -1.0) -> MasteryCrest:
	var crest := MasteryCrest.new()
	crest.custom_minimum_size = Vector2(side, side)
	crest.size = Vector2(side, side)
	crest.show_level(new_level, new_part)
	return crest


func show_level(new_level: int, new_part: float = -1.0) -> void:
	level = new_level
	part = new_part
	queue_redraw()


func _draw() -> void:
	paint(self, size * 0.5, minf(size.x, size.y) * 0.5, level, part)


static func tint(of_level: int) -> Color:
	return TINTS[0 if of_level <= 0 else mini(1 + (of_level - 1) / 3, 4)]


static func paint(on: CanvasItem, at: Vector2, half: float, of_level: int, filled: float = -1.0) -> void:
	var color: Color = tint(of_level)
	var r: float = half * 0.56
	if of_level > 0:
		for side: float in [-1.0, 1.0]:
			var outer := PackedVector2Array()
			var inner := PackedVector2Array()
			for i: int in range(13):
				var t: float = float(i) / 12.0
				var way := Vector2.from_angle(lerpf(deg_to_rad(97.0), deg_to_rad(-58.0), t))
				var reach: float = half * lerpf(0.94, 1.02, t)
				outer.append(at + Vector2(way.x * side, way.y) * reach)
				inner.append(at + Vector2(way.x * side, way.y) * (reach - half * 0.21 * pow(1.0 - t, 0.6)))
			inner.reverse()
			var tusk: PackedVector2Array = outer + inner.slice(1)
			on.draw_colored_polygon(tusk, Color(0.98, 0.94, 0.84).lerp(color, 0.22))
			tusk.append(tusk[0])
			on.draw_polyline(tusk, Color(0.09, 0.05, 0.03, 0.85), maxf(half * 0.045, 1.0), true)
	if of_level >= 7:  # The best wear a small crown.
		for i: int in range(3):
			var x: float = (float(i) - 1.0) * r * 0.52
			var top: float = r * (1.36 if i == 1 else 1.18)
			on.draw_colored_polygon(PackedVector2Array([at + Vector2(x - r * 0.24, -r * 0.82), at + Vector2(x, -top), at + Vector2(x + r * 0.24, -r * 0.82)]), color)
	var gem := PackedVector2Array()
	var shades := PackedColorArray()
	for i: int in range(6):
		var way := Vector2.from_angle(TAU * float(i) / 6.0 - PI / 2.0)
		gem.append(at + way * r)
		shades.append(color.darkened(0.25 + 0.42 * (way.y * 0.5 + 0.5)))
	on.draw_polygon(gem, shades)
	on.draw_colored_polygon(PackedVector2Array([gem[5], gem[0], gem[1], at]), Color(1.0, 1.0, 1.0, 0.16))
	gem.append(gem[0])
	on.draw_polyline(gem, Color(0.05, 0.04, 0.07), maxf(half * 0.13, 2.0), true)
	on.draw_polyline(gem, color.lightened(0.25), maxf(half * 0.055, 1.0), true)
	if filled >= 0.0:
		on.draw_arc(at, half * 0.67, 0.0, TAU, 48, Color(0.02, 0.03, 0.06, 0.9), maxf(half * 0.11, 2.0), true)
		if filled > 0.004:
			on.draw_arc(at, half * 0.67, -PI / 2.0, -PI / 2.0 + TAU * minf(filled, 1.0), 48, color.lightened(0.3), maxf(half * 0.075, 1.5), true)
	var font: Font = UITheme.title_font()
	var px: int = maxi(roundi(r * (1.02 if of_level < 10 else 0.86)), 8)
	var width: float = font.get_string_size(str(of_level), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var from: Vector2 = at + Vector2(-width * 0.5, px * 0.36)
	on.draw_string_outline(font, from, str(of_level), HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(px / 4, 3), Color(0.04, 0.02, 0.03, 0.9))
	on.draw_string(font, from, str(of_level), HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(1.0, 0.97, 0.88))
