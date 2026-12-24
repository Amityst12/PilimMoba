class_name ForgedPanel
extends PanelContainer
## Panel drawn as a forged steel plate with a bevelled gold rim, cut corners and a little frost.

const SHADER: Shader = preload("res://assets/shaders/ui_panel.gdshader")

var _plate := ShaderMaterial.new()


static func make(margin: int = 12, cut: float = 12.0, frost: float = 0.6, light: Color = Color(0.25, 0.65, 1.0, 0.0)) -> ForgedPanel:
	var panel := ForgedPanel.new()
	panel.forge(margin, cut, frost, light)
	return panel


func forge(margin: int, cut: float, frost: float, light: Color = Color(0.25, 0.65, 1.0, 0.0)) -> void:
	var style := StyleBoxFlat.new()
	style.anti_aliasing = false
	style.set_content_margin_all(margin)
	add_theme_stylebox_override("panel", style)
	_plate.shader = SHADER
	_plate.set_shader_parameter("cut", cut)
	_plate.set_shader_parameter("frost", frost)
	_plate.set_shader_parameter("light", light)
	_plate.set_shader_parameter("noise_tex", ModelLib.NOISE)
	material = _plate


## Changes a look of the plate: plate, gold, light, cut, border or frost.
func dress(parameter: String, value: Variant) -> ForgedPanel:
	_plate.set_shader_parameter(parameter, value)
	return self


func _notification(what: int) -> void:
	# A size set before entering the tree sends no resize notification.
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_ENTER_TREE:
		_plate.set_shader_parameter("size", size)
