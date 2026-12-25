class_name VitalBar
extends Control
## Health or mana as glowing liquid, with a trail for fresh damage, shield and tick marks.

const SHADER: Shader = preload("res://assets/shaders/ui_bar.gdshader")

var label: Label
var _material := ShaderMaterial.new()
var _trail: float = 1.0
var _hold: float = 0.0
var _seen: float = -1.0
var _gain: float = 0.0


static func make(height: float, font_size: int, deep: Color, bright: Color) -> VitalBar:
	var bar := VitalBar.new()
	bar.custom_minimum_size = Vector2(0, height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar._material.shader = SHADER
	bar._material.set_shader_parameter("deep", deep)
	bar._material.set_shader_parameter("bright", bright)
	bar._material.set_shader_parameter("noise_tex", ModelLib.NOISE)
	var rect := UI.full_rect(ColorRect.new()) as ColorRect
	rect.material = bar._material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(rect)
	var fit := func() -> void: bar._material.set_shader_parameter("size", bar.size)
	bar.resized.connect(fit)
	bar.tree_entered.connect(fit)
	bar.label = UI.outlined(UI.label("", font_size, Color(0.97, 0.98, 1.0), true), 4)
	UI.full_rect(bar.label)
	bar.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bar.label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(bar.label)
	return bar


## `tick` is the amount between two thin marks, `part` the amount between two strong lines (0 = none).
func show_amount(value: float, maximum: float, delta: float, shield: float = 0.0, tick: float = 0.0, regen: float = 0.0, part: float = 0.0) -> void:
	maximum = maxf(maximum, 1.0)
	var full: float = maxf(maximum, value + shield)
	var ratio: float = value / full
	if _seen >= 0.0 and ratio < _seen - 0.001:
		_hold = 0.35
	elif _seen >= 0.0 and ratio > _seen + 0.03:
		_gain = 1.0
	_seen = ratio
	_hold = maxf(0.0, _hold - delta)
	_gain = maxf(0.0, _gain - delta * 2.5)
	if _trail < ratio:
		_trail = ratio
	elif _hold <= 0.0:
		_trail = move_toward(_trail, ratio, delta * (0.25 + (_trail - ratio) * 3.0))
	_material.set_shader_parameter("value", ratio)
	_material.set_shader_parameter("trail", _trail)
	_material.set_shader_parameter("shield", shield / full)
	_material.set_shader_parameter("ticks", full / tick if tick > 0.0 else 0.0)
	_material.set_shader_parameter("parts", full / part if part > 0.0 else 0.0)
	_material.set_shader_parameter("gain", _gain)
	label.text = "%d / %d" % [mini(ceili(value), roundi(maximum)), roundi(maximum)]
	if regen > 0.0 and value < maximum - 0.5:
		label.text += "   +%.1f" % regen


func set_low(amount: float) -> void:
	_material.set_shader_parameter("low", amount)
