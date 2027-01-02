class_name ShopCard
extends Control
## One item in the shop: its picture, the price with the parts already in the bag, and a tick when it is owned.

signal picked
signal bought
signal pointed(inside: bool)
## Another card of the bag was dropped on this one.
signal swapped(from: int)

const RIMS: Array[Color] = [Color(0.45, 0.85, 0.62), Color(0.46, 0.50, 0.60), Color(0.42, 0.62, 1.0), Color(1.0, 0.70, 0.28), Color(0.35, 0.86, 0.88)]

var item: String = ""
var place: int = -1  ## In the bag. Cards with a place can be dragged onto each other.
var chosen: bool = false
var owned: bool = false
## The parts are there or the gold is: it can be bought now.
var affordable: bool = false
## A part of what is chosen.
var related: bool = false
var _side: float
var _price: Label
var _picture: TextureRect
var _inside: bool = false
var _glow: float = 0.0


static func make(id: String, side: float, with_price: bool = true) -> ShopCard:
	var card := ShopCard.new()
	card._side = side
	card.custom_minimum_size = Vector2(side, side + (15.0 if with_price else 0.0))
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card._picture = UI.texture_rect(null, Vector2.ZERO)
	card._picture.position = Vector2(2.0, 2.0)
	card._picture.size = Vector2.ONE * (side - 4.0)
	card._picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card._picture.show_behind_parent = true
	card.add_child(card._picture)
	if with_price:
		card._price = UI.label("", 12, GameConst.COLOR_GOLD, true)
		card._price.position = Vector2(-8.0, side - 1.0)
		card._price.size = Vector2(side + 16.0, 15.0)
		card._price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card._price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(card._price)
	card.show_item(id)
	card.mouse_entered.connect(func() -> void: card._point(true))
	card.mouse_exited.connect(func() -> void: card._point(false))
	return card


func show_item(id: String) -> void:
	item = id
	_picture.texture = ItemDB.icon(id) if id != "" else null
	queue_redraw()


func show_state(price: int, can_buy: bool, is_owned: bool, is_chosen: bool, is_related: bool) -> void:
	affordable = can_buy
	owned = is_owned
	chosen = is_chosen
	related = is_related
	if _price:
		_price.text = str(price) if price > 0 else ""
		_price.add_theme_color_override("font_color", GameConst.COLOR_GOLD if can_buy else Color(0.60, 0.55, 0.50))
	_picture.modulate = Color.WHITE if can_buy or is_owned or not _price else Color(0.50, 0.53, 0.62)
	queue_redraw()


func _point(inside: bool) -> void:
	_inside = inside
	pointed.emit(inside)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or item == "":
		return
	if click.button_index == MOUSE_BUTTON_LEFT:
		picked.emit()
		if click.double_click:
			bought.emit()
		accept_event()
	elif click.button_index == MOUSE_BUTTON_RIGHT:
		picked.emit()
		bought.emit()
		accept_event()


func _get_drag_data(_at: Vector2) -> Variant:
	if place < 0 or item == "":
		return null
	set_drag_preview(UI.drag_picture(_picture.texture, _side))
	return {"bag_place": place}


func _can_drop_data(_at: Vector2, what: Variant) -> bool:
	return place >= 0 and what is Dictionary and int((what as Dictionary).get("bag_place", place)) != place


func _drop_data(_at: Vector2, what: Variant) -> void:
	swapped.emit(int(what["bag_place"]))


func _make_custom_tooltip(text: String) -> Object:
	return UI.tip(text)


func _process(delta: float) -> void:
	var wanted: float = 1.0 if _inside or chosen else 0.0
	if _glow != wanted:
		_glow = move_toward(_glow, wanted, delta * 7.0)
		queue_redraw()


func _draw() -> void:
	var plate := Rect2(Vector2.ZERO, Vector2.ONE * _side)
	if item == "":
		draw_rect(plate.grow(-1.0), Color(0.055, 0.070, 0.115, 0.9))
		draw_rect(plate.grow(-1.0), Color(0.28, 0.31, 0.38), false, 1.0)
		return
	var rim: Color = RIMS[ItemDB.tier(item)]
	if related:
		rim = Color(0.55, 0.92, 1.0)
	if _glow > 0.0:
		for i: int in range(3):
			draw_rect(plate.grow(1.0 + float(i)), Color(1.0, 0.85, 0.45, 0.30 * _glow / float(i + 1)), false, 1.0)
	draw_rect(plate.grow(-1.0), rim.lerp(Color(1.0, 0.92, 0.62), _glow) if affordable or owned or related or _glow > 0.0 else rim.darkened(0.45), false, 2.0 if affordable or chosen or related else 1.4)
	if owned:
		var c := Vector2(_side - 8.0, 8.0)
		draw_circle(c, 7.0, Color(0.05, 0.10, 0.05, 0.95), true, -1.0, true)
		draw_circle(c, 6.0, Color(0.30, 0.80, 0.38), true, -1.0, true)
		draw_polyline(PackedVector2Array([c + Vector2(-3.0, 0.2), c + Vector2(-0.8, 2.6), c + Vector2(3.2, -2.4)]), Color.WHITE, 1.8, true)
