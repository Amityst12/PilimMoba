class_name AbilitySlot
extends Control
## One square of the hotbar: painted icon, radial cooldown, ready flash, aiming glow, rank gems and a "+" to learn.

signal learn_pressed
## Another slot of the same bag was dropped on this one.
signal swapped(from: int)

const SHADER: Shader = preload("res://assets/shaders/ui_slot.gdshader")
const PAD: float = 10.0

var icon: TextureRect
var clock: Label
var cost: Label
var corner: Label
var plus: Button
var max_rank: int = 0
var rank: int = -1
var _material := ShaderMaterial.new()
var _side: float
var _total: float = 0.0
var _was_waiting: bool = false
var _flash: float = 0.0
var _aim: float = 0.0
var _hover: float = 0.0
var _press: float = 0.0
var _shake: float = 0.0
var _inside: bool = false
var _mark: Control  # Lies over the picture.
var place: int = -1  ## In the bag. Slots with a place can be dragged onto each other.
var filled: bool = false
## A quest: how far it is, from 0 to 1 (done). Below 0 there is no quest.
var way: float = -1.0:
	set(value):
		if value == way:
			return
		if value >= 1.0 and way >= 0.0:
			_flash = 1.0
		way = value
		_mark.queue_redraw()


static func make(side: float, key: String = "", ranks: int = 0) -> AbilitySlot:
	var slot := AbilitySlot.new()
	slot._side = side
	slot.max_rank = ranks
	slot.custom_minimum_size = Vector2(side, side + (9.0 if ranks > 0 else 0.0))
	slot._material.shader = SHADER
	slot._material.set_shader_parameter("size", Vector2.ONE * (side + PAD * 2.0))
	slot._material.set_shader_parameter("pad", PAD)
	slot._material.set_shader_parameter("cut", side * 0.13)
	slot.icon = UI.texture_rect(null, Vector2.ZERO)
	slot.icon.stretch_mode = TextureRect.STRETCH_SCALE
	slot.icon.position = Vector2(-PAD, -PAD)
	slot.icon.size = Vector2.ONE * (side + PAD * 2.0)
	slot.icon.pivot_offset = slot.icon.size * 0.5
	slot.icon.material = slot._material
	slot.add_child(slot.icon)
	slot.clock = UI.outlined(UI.label("", int(side * 0.40), Color.WHITE, true), 6)
	slot.clock.position = Vector2.ZERO
	slot.clock.size = Vector2(side, side)
	slot.clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot.clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot.add_child(slot.clock)
	slot.corner = UI.outlined(UI.label(key, int(side * 0.23), Color(1.0, 0.90, 0.66), true), 5)
	slot.corner.position = Vector2(side * 0.10, side * 0.02)
	slot.add_child(slot.corner)
	slot.cost = UI.outlined(UI.label("", int(side * 0.19), Color(0.55, 0.80, 1.0), true), 5)
	slot.cost.position = Vector2(0.0, side * 0.72)
	slot.cost.size = Vector2(side * 0.90, side * 0.24)
	slot.cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slot.add_child(slot.cost)
	for text: Label in [slot.clock, slot.corner, slot.cost]:
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot._mark = Control.new()
	slot._mark.size = Vector2(side, side)
	slot._mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot._mark.draw.connect(slot._draw_mark)
	slot.add_child(slot._mark)
	if ranks > 0:
		slot.plus = UI.button("+", func() -> void: slot.learn_pressed.emit())
		slot.plus.add_theme_font_size_override("font_size", 20)
		slot.plus.add_theme_color_override("font_color", Color(1.0, 0.88, 0.5))
		var gold := UITheme.panel_style(Color(0.30, 0.20, 0.05, 0.97), Color(1.0, 0.80, 0.38), 5, 2)
		gold.set_content_margin_all(0)
		var hot := gold.duplicate() as StyleBoxFlat
		hot.bg_color = Color(0.55, 0.38, 0.10, 1.0)
		slot.plus.add_theme_stylebox_override("normal", gold)
		slot.plus.add_theme_stylebox_override("hover", hot)
		slot.plus.add_theme_stylebox_override("pressed", hot)
		slot.plus.position = Vector2(side * 0.5 - 15.0, -46.0)
		slot.plus.size = Vector2(30.0, 26.0)
		slot.plus.visible = false
		slot.add_child(slot.plus)
	slot.mouse_entered.connect(func() -> void: slot._inside = true)
	slot.mouse_exited.connect(func() -> void: slot._inside = false)
	return slot


func show_icon(texture: Texture2D, accent: Color, tip: String) -> void:
	icon.texture = texture
	tooltip_text = tip
	_material.set_shader_parameter("accent", accent.lightened(0.15))


## The mouse rests on it, also while its tooltip is open.
func is_pointed_at() -> bool:
	return is_visible_in_tree() and (_inside or get_global_rect().has_point(get_global_mouse_position()))


## Called every frame with the state of the ability.
func show_state(waiting: float, learned: bool, mana_ok: bool, aiming: bool, can_learn: bool, delta: float) -> void:
	if waiting > 0.04:
		if not _was_waiting or waiting > _total:
			_total = waiting
			_press = 1.0
		clock.text = "%.1f" % waiting if waiting < 3.0 else str(ceili(waiting))
	else:
		if _was_waiting and learned:
			_flash = 1.0
		clock.text = ""
	_was_waiting = waiting > 0.04
	_flash = maxf(0.0, _flash - delta * 1.7)
	_press = maxf(0.0, _press - delta * 5.0)
	_shake = maxf(0.0, _shake - delta * 3.5)
	_aim = move_toward(_aim, 1.0 if aiming else 0.0, delta * 9.0)
	_hover = move_toward(_hover, 1.0 if _inside else 0.0, delta * 8.0)
	icon.scale = Vector2.ONE * (1.0 + 0.05 * _aim + 0.09 * _flash * _flash - 0.07 * _press)
	icon.position.x = -PAD + sin(_shake * 40.0) * 4.0 * _shake
	_material.set_shader_parameter("cooldown", clampf(waiting / maxf(_total, 0.01), 0.0, 1.0) if _was_waiting else 0.0)
	_material.set_shader_parameter("flash", _flash)
	_material.set_shader_parameter("press", _press)
	_material.set_shader_parameter("aim", _aim)
	_material.set_shader_parameter("hover", _hover)
	_material.set_shader_parameter("locked", 0.0 if learned else 1.0)
	_material.set_shader_parameter("dry", 0.0 if mana_ok else 1.0)
	_material.set_shader_parameter("learn", 1.0 if can_learn else 0.0)
	if plus:
		plus.visible = can_learn
		plus.position.y = -46.0 + 3.0 * sin(Time.get_ticks_msec() * 0.006)


## How far the cooldown is, to hand it over when the item moves to another slot.
func memory() -> Array:
	return [_total, _was_waiting]


func remember(state: Array) -> void:
	_total = state[0]
	_was_waiting = state[1]


func _get_drag_data(_at: Vector2) -> Variant:
	if place < 0 or not filled:
		return null
	set_drag_preview(UI.drag_picture(icon.texture, _side))
	return {"bag_place": place}


func _can_drop_data(_at: Vector2, what: Variant) -> bool:
	return place >= 0 and what is Dictionary and int((what as Dictionary).get("bag_place", place)) != place


func _drop_data(_at: Vector2, what: Variant) -> void:
	swapped.emit(int(what["bag_place"]))


## Short shake when the cast was refused.
func refuse() -> void:
	_shake = 1.0


func show_rank(value: int) -> void:
	if value != rank:
		rank = value
		queue_redraw()


func _draw() -> void:
	var step: float = minf(11.0, _side / maxf(max_rank, 1))
	for i: int in range(max_rank):
		var at := Vector2(_side * 0.5 + (float(i) - (max_rank - 1) * 0.5) * step, _side + 6.0)
		var gem := PackedVector2Array([at + Vector2(0, -3.6), at + Vector2(4.2, 0), at + Vector2(0, 3.6), at + Vector2(-4.2, 0)])
		draw_colored_polygon(gem, Color(1.0, 0.78, 0.34) if i < rank else Color(0.10, 0.12, 0.17))
		if i < rank:
			draw_colored_polygon(PackedVector2Array([gem[0], gem[1], at]), Color(1.0, 0.95, 0.75))
		gem.append(gem[0])
		draw_polyline(gem, Color(0.62, 0.47, 0.22) if i < rank else Color(0.28, 0.31, 0.38), 1.0, true)


func _draw_mark() -> void:
	if way >= 1.0:
		_mark.draw_rect(Rect2(0.5, 0.5, _side - 1.0, _side - 1.0), Color(0.45, 0.95, 0.50), false, 2.0)
		paint_tick(_mark, Vector2(_side - 5.0, _side - 5.0), 7.5)
	elif way >= 0.0:
		_mark.draw_rect(Rect2(1.0, _side - 5.0, _side - 2.0, 5.0), Color(0.03, 0.04, 0.07, 0.95))
		_mark.draw_rect(Rect2(2.0, _side - 4.0, (_side - 4.0) * way, 3.0), Color(1.0, 0.80, 0.36))


## A white tick on green: done.
static func paint_tick(on: Control, at: Vector2, radius: float) -> void:
	on.draw_circle(at, radius + 1.5, Color(0.02, 0.05, 0.04), true, -1.0, true)
	on.draw_circle(at, radius, Color(0.16, 0.66, 0.30), true, -1.0, true)
	on.draw_polyline(PackedVector2Array([at + Vector2(-0.48, 0.02) * radius, at + Vector2(-0.12, 0.40) * radius, at + Vector2(0.52, -0.38) * radius]),
			Color.WHITE, radius * 0.30, true)


func _make_custom_tooltip(text: String) -> Object:
	return UI.tip(text)
