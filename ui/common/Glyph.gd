class_name Glyph
extends Control
## Small vector icons drawn in code, so they stay sharp at every size: gear, swords, skull, minion, close.

var kind: String = "gear"
var color: Color = UITheme.ACCENT


static func make(shape: String, side: float, tint: Color = UITheme.ACCENT) -> Glyph:
	var glyph := Glyph.new()
	glyph.kind = shape
	glyph.color = tint
	glyph.custom_minimum_size = Vector2(side, side)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return glyph


func _draw() -> void:
	var r: float = minf(size.x, size.y) * 0.5
	var c: Vector2 = size * 0.5
	match kind:
		"gear":
			var teeth := PackedVector2Array()
			for i: int in range(32):
				var out: bool = i % 4 < 2
				teeth.append(c + Vector2.from_angle(TAU * (float(i) + 0.5) / 32.0) * r * (0.96 if out else 0.70))
			teeth.append(teeth[0])
			draw_polyline(teeth, color, maxf(1.4, r * 0.16), true)
			draw_arc(c, r * 0.30, 0.0, TAU, 20, color, maxf(1.4, r * 0.16), true)
		"swords":
			for side: float in [-1.0, 1.0]:
				var way := Vector2(side, -1.0).normalized()
				var across := way.orthogonal()
				draw_line(c - way * r * 0.95, c + way * r * 0.75, color, maxf(1.6, r * 0.20), true)
				draw_colored_polygon(PackedVector2Array([c + way * r * 1.05, c + way * r * 0.68 + across * r * 0.16, c + way * r * 0.68 - across * r * 0.16]), color)
				draw_line(c - way * r * 0.45 + across * r * 0.34, c - way * r * 0.45 - across * r * 0.34, color, maxf(1.6, r * 0.18), true)
		"skull":
			draw_circle(c + Vector2(0.0, -r * 0.18), r * 0.70, color, true, -1.0, true)
			draw_rect(Rect2(c + Vector2(-r * 0.38, r * 0.30), Vector2(r * 0.76, r * 0.50)), color)
			for side: float in [-1.0, 1.0]:
				draw_circle(c + Vector2(side * r * 0.28, -r * 0.10), r * 0.19, Color(0.02, 0.03, 0.05), true, -1.0, true)
			for i: int in range(3):
				draw_line(c + Vector2((float(i) - 1.0) * r * 0.24, r * 0.52), c + Vector2((float(i) - 1.0) * r * 0.24, r * 0.80), Color(0.02, 0.03, 0.05), maxf(1.0, r * 0.08))
		"minion":
			draw_arc(c + Vector2(0.0, r * 0.15), r * 0.62, PI, TAU, 16, color, maxf(1.6, r * 0.22), true)
			draw_line(c + Vector2(-r * 0.82, r * 0.18), c + Vector2(r * 0.82, r * 0.18), color, maxf(1.6, r * 0.20), true)
			draw_line(c + Vector2(0.0, r * 0.18), c + Vector2(0.0, r * 0.80), color, maxf(1.6, r * 0.20), true)
			draw_line(c + Vector2(0.0, -r * 0.45), c + Vector2(0.0, -r * 0.95), color, maxf(1.6, r * 0.20), true)
		"tower":
			var wall := PackedVector2Array()
			for at: Vector2 in [Vector2(-0.62, 0.95), Vector2(-0.46, -0.30), Vector2(-0.70, -0.42), Vector2(-0.70, -0.92), Vector2(-0.38, -0.92), Vector2(-0.38, -0.66),
					Vector2(-0.16, -0.66), Vector2(-0.16, -0.92), Vector2(0.16, -0.92), Vector2(0.16, -0.66), Vector2(0.38, -0.66), Vector2(0.38, -0.92),
					Vector2(0.70, -0.92), Vector2(0.70, -0.42), Vector2(0.46, -0.30), Vector2(0.62, 0.95)]:
				wall.append(c + at * r)
			draw_colored_polygon(wall, color)
			draw_rect(Rect2(c + Vector2(-0.14, 0.40) * r, Vector2(0.28, 0.55) * r), Color(0.02, 0.03, 0.05))
		"close":
			draw_line(c - Vector2(r, r) * 0.55, c + Vector2(r, r) * 0.55, color, maxf(1.8, r * 0.20), true)
			draw_line(c + Vector2(-r, r) * 0.55, c + Vector2(r, -r) * 0.55, color, maxf(1.8, r * 0.20), true)
