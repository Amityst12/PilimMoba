class_name HeroBadge
extends Control
## Round champion portrait with a rim in the team colour, an experience ring and a level plate.

const SHADER: Shader = preload("res://assets/shaders/ui_portrait.gdshader")

var face: TextureRect
var level_label: Label
var timer_label: Label
var _material := ShaderMaterial.new()


static func make(diameter: float, ring: float = 0.0, rim: Color = UITheme.GOLD, level: bool = true) -> HeroBadge:
	var badge := HeroBadge.new()
	badge.custom_minimum_size = Vector2(diameter, diameter)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER  # A box would pull the circle into an egg.
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge._material.shader = SHADER
	badge._material.set_shader_parameter("diameter", diameter)
	badge._material.set_shader_parameter("ring", ring)
	badge._material.set_shader_parameter("rim", rim)
	badge.face = UI.texture_rect(null, Vector2(diameter, diameter))
	badge.face.stretch_mode = TextureRect.STRETCH_SCALE
	badge.face.material = badge._material
	UI.full_rect(badge.face)
	badge.add_child(badge.face)
	badge.timer_label = UI.outlined(UI.label("", int(diameter * 0.42), Color.WHITE, true), 6)
	UI.full_rect(badge.timer_label)
	badge.timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(badge.timer_label)
	if level:
		var side: float = maxf(15.0, diameter * 0.30)
		var plate := ForgedPanel.make(0, side * 0.28, 0.0)
		plate.dress("border", 1.2)
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.custom_minimum_size = Vector2(side, side)
		plate.position = Vector2((diameter - side) * 0.5, diameter - side * 0.72)
		badge.level_label = UI.label("1", int(side * 0.62), UITheme.ACCENT, true)
		badge.level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plate.add_child(badge.level_label)
		badge.add_child(plate)
	return badge


func show_champion(champion: Champion) -> void:
	if champion.data:
		face.texture = champion.data.portrait
	_material.set_shader_parameter("xp", champion.xp_fraction())
	_material.set_shader_parameter("grey", 1.0 if champion.dead else 0.0)
	timer_label.text = str(ceili(champion.respawn_time_left())) if champion.dead else ""
	if level_label:
		level_label.text = str(champion.level)
