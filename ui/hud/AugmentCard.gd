class_name AugmentCard
extends Control
## One augment card: tier light, painted picture, name and rule, with a small button that deals another one.

signal chosen(index: int)
signal reroll(index: int)

var augment: String = ""
var _index: int = 0
var _tint: Color
var _plate: ForgedPanel
var _rays: ColorRect
var _picture: Control
var _reroll: Button
var _hover: float = 0.0
var _age: float = 0.0
var _busy: bool = true
var _gone: bool = false


static func make(id: String, index: int) -> AugmentCard:
	var card := AugmentCard.new()
	card.augment = id
	card._index = index
	card._tint = AugmentDB.color(id)
	card._build()
	return card


func _build() -> void:
	var tier: int = AugmentDB.tier(augment)
	size = AugmentPanel.CARD
	custom_minimum_size = size
	pivot_offset = size * 0.5
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_plate = UI.full_rect(ForgedPanel.make(0, 20.0, 0.25 if tier == 0 else 0.0, Color(_tint, 0.55))) as ForgedPanel
	_plate.dress("gold", _tint.lerp(Color(0.83, 0.64, 0.31), 0.25 if tier == 1 else 0.0)).dress("border", 3.0)
	_plate.dress("plate", Color(0.030, 0.045, 0.085, 0.97).lerp(Color(_tint, 0.97), 0.05))
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_plate)
	# Light behind the picture.
	_rays = ColorRect.new()
	_rays.position = Vector2(8.0, 6.0)
	_rays.size = Vector2(size.x - 16.0, 178.0)
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/shaders/ui_augment.gdshader")
	look.set_shader_parameter("tint", _tint)
	look.set_shader_parameter("prism", 1.0 if tier == AugmentDB.Tier.PRISMATIC else 0.0)
	look.set_shader_parameter("size", _rays.size)
	look.set_shader_parameter("seed", float(_index) * 3.7)
	_rays.material = look
	add_child(_rays)
	var slot := AbilitySlot.make(116.0)
	slot.show_icon(AugmentDB.icon(augment), _tint, "")
	slot.show_state(0.0, true, true, false, false, 0.0)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.position = Vector2(size.x * 0.5 - 58.0, 34.0)
	slot.size = Vector2.ONE * 116.0
	slot.pivot_offset = slot.size * 0.5
	_picture = slot
	add_child(slot)
	var number := UI.outlined(UI.label(str(_index + 1), 15, Color(_tint.lightened(0.4), 0.9), true), 4)
	number.position = Vector2(14.0, 9.0)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(number)
	if AugmentDB.is_own(augment) or AugmentDB.is_quest(augment):
		var kind: String = "QUEST" if AugmentDB.is_quest(augment) else "ONLY YOU  -  " + Keys.label(StringName("ability_" + "qwer"[int(AugmentDB.AUGMENTS[augment]["slot"])]))
		var mark := UI.outlined(UI.label(kind, 12, _tint.lightened(0.5), true), 4)
		mark.position = Vector2(size.x - 128.0, 11.0)
		mark.size = Vector2(114.0, 18.0)
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mark)
	var title := UI.title(AugmentDB.title(augment), 19, _tint.lightened(0.35))
	title.position = Vector2(8.0, 170.0)
	title.size = Vector2(size.x - 16.0, 28.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title)
	var px: int = 19  # Measured with the font itself: a label that is not on the screen yet does not know its width.
	while px > 11 and UITheme.title_font().get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > size.x - 30.0:
		px -= 1
	title.add_theme_font_size_override("font_size", px)
	var line := ColorRect.new()
	line.color = Color(_tint, 0.45)
	line.position = Vector2(size.x * 0.5 - 60.0, 201.0)
	line.size = Vector2(120.0, 1.0)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	var text := UI.rich(AugmentDB.text(augment).replace("[b]", "[b][color=#%s]" % _tint.lightened(0.45).to_html(false)).replace("[/b]", "[/color][/b]"), false)
	text.add_theme_font_size_override("normal_font_size", 14)
	text.add_theme_font_size_override("bold_font_size", 14)
	text.add_theme_color_override("default_color", Color(0.90, 0.92, 0.96))
	text.scroll_active = false
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.position = Vector2(18.0, 208.0)
	text.size = Vector2(size.x - 36.0, 112.0)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(text)
	_reroll = UI.button("New card", func() -> void: reroll.emit(_index), 116.0)
	_reroll.add_theme_font_size_override("font_size", 13)
	_reroll.icon = load("res://assets/icons/ui/dice_reroll.svg") as Texture2D
	_reroll.expand_icon = true
	_reroll.add_theme_constant_override("icon_max_width", 18)
	_reroll.position = Vector2(size.x * 0.5 - 58.0, size.y + 10.0)
	_reroll.size = Vector2(116.0, 30.0)
	add_child(_reroll)
	gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.pressed:
			accept_event()
			if click.button_index == MOUSE_BUTTON_LEFT and not _busy:
				chosen.emit(_index)
	)


func show_reroll(possible: bool) -> void:
	_reroll.visible = possible


## Turns up like a card from a deck.
func arrive(wait: float) -> void:
	modulate.a = 0.0
	scale = Vector2(0.02, 1.06)
	var up: float = position.y
	position.y = up + 40.0
	var tween: Tween = create_tween()
	tween.tween_interval(wait)
	tween.tween_property(self, "modulate:a", 1.0, 0.08)
	tween.parallel().tween_property(self, "position:y", up, 0.34).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(self, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_method(func(v: float) -> void: _flash(v), 1.0, 0.0, 0.5)
	tween.tween_callback(func() -> void: _busy = false)


func leave(taken: bool) -> void:
	_busy = true
	_gone = true
	_reroll.visible = false
	var tween: Tween = create_tween().set_parallel(true)
	if taken:
		z_index = 2
		tween.tween_method(func(v: float) -> void: _flash(v), 1.0, 0.0, 0.5)
		tween.tween_property(self, "scale", Vector2.ONE * 1.12, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.chain().tween_property(self, "scale", Vector2.ONE * 0.10, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(self, "position", Vector2(get_parent_area_size().x * 0.5 - 340.0 - size.x * 0.5, get_parent_area_size().y - 60.0 - size.y * 0.5), 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(self, "modulate:a", 0.0, 0.30).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
	else:
		tween.tween_property(self, "modulate:a", 0.0, 0.20)
		tween.tween_property(self, "scale", Vector2(0.9, 0.9), 0.20)


func _flash(value: float) -> void:
	(_rays.material as ShaderMaterial).set_shader_parameter("flash", value)
	_plate.dress("light", Color(_tint, 0.55 + 2.2 * value + 0.9 * _hover))


func _process(delta: float) -> void:
	_age += delta
	var inside: bool = not _busy and Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position())
	_hover = move_toward(_hover, 1.0 if inside else 0.0, delta * 7.0)
	if not _busy:
		scale = Vector2.ONE * (1.0 + 0.045 * _hover)
		_plate.dress("light", Color(_tint, 0.55 + 0.12 * sin(_age * 2.2 + _index) + 0.9 * _hover))
	(_rays.material as ShaderMaterial).set_shader_parameter("hover", _hover)
	_picture.position.y = 34.0 + sin(_age * 1.7 + _index * 1.3) * 2.5 - 3.0 * _hover
	_picture.scale = Vector2.ONE * (1.0 + 0.04 * _hover)
