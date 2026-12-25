class_name ForgedButton
extends Button
## Large button for the menu and the lobby: a steel or gold plate, light under the mouse and a
## soft push when it is pressed. The caption is an optional second line.

const SHADER: Shader = preload("res://assets/shaders/ui_button.gdshader")

var _plate := ShaderMaterial.new()
var _hover: float = 0.0
var _press: float = 0.0
var _caption: Label


static func make(title: String, action: Callable, dimensions: Vector2, font_px: int = 17, strong: bool = false, caption: String = "") -> ForgedButton:
	var button := ForgedButton.new()
	button.text = title
	button.custom_minimum_size = dimensions
	button.size = dimensions
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for look: String in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_bottom = 15.0 if not caption.is_empty() else 0.0
		button.add_theme_stylebox_override(look, empty)
	button.add_theme_font_override("font", UITheme.title_font())
	button.add_theme_font_size_override("font_size", font_px)
	var ink := Color(0.13, 0.055, 0.015) if strong else Color(0.98, 0.90, 0.72)
	for look: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(look, ink)
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.57, 0.62))
	button._plate.shader = SHADER
	button._plate.set_shader_parameter("strong", 1.0 if strong else 0.0)
	button._plate.set_shader_parameter("cut", clampf(dimensions.y * 0.24, 7.0, 16.0))
	var plate := ColorRect.new()
	plate.material = button._plate
	plate.show_behind_parent = true
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(UI.full_rect(plate))
	if not caption.is_empty():
		button._caption = UI.label(caption, 12, Color(ink, 0.82), true)
		button._caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button._caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UI.full_rect(button._caption)
		button._caption.offset_top = dimensions.y * 0.60
		button.add_child(button._caption)
	if action.is_valid():
		button.pressed.connect(func() -> void:
			Sfx.play("click", -4.0)
			action.call()
		)
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			Sfx.play("hover", -14.0)
	)
	return button


## Gold when `on`, steel otherwise.
func set_strong(on: bool) -> void:
	_plate.set_shader_parameter("strong", 1.0 if on else 0.0)
	var ink := Color(0.13, 0.055, 0.015) if on else Color(0.98, 0.90, 0.72)
	for look: String in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		add_theme_color_override(look, ink)
	if _caption:
		_caption.add_theme_color_override("font_color", Color(ink, 0.82))


func set_caption(value: String) -> void:
	if _caption:
		_caption.text = value


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_hover = move_toward(_hover, 1.0 if is_hovered() and not disabled else 0.0, delta * 7.0)
	_press = move_toward(_press, 1.0 if button_pressed else 0.0, delta * 14.0)
	_plate.set_shader_parameter("size", size)
	_plate.set_shader_parameter("hover", _hover)
	_plate.set_shader_parameter("press", _press)
	_plate.set_shader_parameter("off", 1.0 if disabled else 0.0)
	if _caption:
		_caption.self_modulate = Color(3.2, 3.4, 3.8, 0.55) if disabled else Color.WHITE
	_plate.set_shader_parameter("mouse", get_local_mouse_position())
	pivot_offset = size * 0.5
	scale = Vector2.ONE * (1.0 + 0.018 * _hover - 0.028 * _press)
