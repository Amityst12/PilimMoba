class_name LookPicker
extends Control
## The four looks of a hero as cut stones in two colours, with the name of the chosen one above them.

signal chosen(look: int)
signal pointed(look: int)  ## The mouse is on this look, or has left and this is the chosen one.

const STONE: float = 32.0
const GAP: float = 9.0

var _hero: String = ""
var _look: int = 0
var _hover: int = -1
var _name := UI.outlined(UI.label("", 13, UITheme.ACCENT, true), 5)


func _init() -> void:
	custom_minimum_size = Vector2(STONE * 4.0 + GAP * 3.0, STONE + 24.0)
	size = custom_minimum_size
	_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name)
	mouse_exited.connect(func() -> void:
		_point_at(-1)
		pointed.emit(_look)
	)


func show_hero(hero: String, look: int) -> void:
	_hero = hero
	_look = SkinDB.checked(hero, look)
	_point_at(-1)


func is_pointed() -> bool:
	return _hover >= 0


func _stone(index: int) -> Rect2:
	return Rect2(float(index) * (STONE + GAP), 22.0, STONE, STONE)


func _at(point: Vector2) -> int:
	for i: int in range(SkinDB.PER_HERO):
		if _stone(i).grow(GAP * 0.5).has_point(point):
			return i
	return -1


func _point_at(index: int) -> void:
	_hover = index
	_name.text = SkinDB.display_name(_hero, _look if index < 0 else index)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if index >= 0 else Control.CURSOR_ARROW
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var now: int = _at((event as InputEventMouseMotion).position)
		if now != _hover:
			_point_at(now)
			pointed.emit(_look if now < 0 else now)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var hit: int = _at((event as InputEventMouseButton).position)
		if hit >= 0 and hit != _look:
			_look = hit
			_point_at(hit)
			Sfx.play("click", -6.0)
			chosen.emit(hit)


func _draw() -> void:
	if _hero.is_empty():
		return
	for i: int in range(SkinDB.PER_HERO):
		var rect: Rect2 = _stone(i).grow(2.0 if i == _hover or i == _look else 0.0)
		var tones: Array[Color] = SkinDB.colors(_hero, i)
		var c: float = 7.0
		var a: Vector2 = rect.position
		var b: Vector2 = rect.end
		var outline := PackedVector2Array([Vector2(a.x + c, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - c), Vector2(b.x - c, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + c)])
		draw_colored_polygon(outline, tones[0])
		draw_colored_polygon(PackedVector2Array([outline[1], outline[2], outline[3], outline[4]]), tones[1])
		draw_line(outline[5], outline[0], tones[0].lightened(0.55), 1.5, true)
		draw_line(outline[0], outline[1], tones[0].lightened(0.45), 1.5, true)
		outline.append(outline[0])
		draw_polyline(outline, UITheme.ACCENT if i == _look else Color(0.02, 0.04, 0.09, 0.95), 3.0 if i == _look else 2.5, true)
