class_name EndScreen
extends Control
## Victory or defeat: the splash art of the player's champion, rays of light, a carved title and the final scores.

var _splash: TextureRect
var _shade: ColorRect
var _rays: ColorRect
var _title: Label
var _length: Label
var _table := ScoreTable.new()
var _lower: VBoxContainer


func _init() -> void:
	UI.full_rect(self)
	visible = false
	_shade = UI.full_rect(ColorRect.new()) as ColorRect
	_shade.color = Color(0.008, 0.012, 0.028, 0.86)
	add_child(_shade)
	_splash = UI.full_rect(UI.texture_rect(null, Vector2.ZERO)) as TextureRect
	_splash.stretch_mode = TextureRect.STRETCH_SCALE
	var art := ShaderMaterial.new()
	art.shader = preload("res://assets/shaders/ui_splash.gdshader")
	_splash.material = art
	add_child(_splash)
	_rays = UI.full_rect(ColorRect.new()) as ColorRect
	_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var light := ShaderMaterial.new()
	light.shader = preload("res://assets/shaders/ui_rays.gdshader")
	light.set_shader_parameter("noise_tex", ModelLib.NOISE)
	light.set_shader_parameter("centre", Vector2(0.5, 0.37))
	_rays.material = light
	add_child(_rays)
	_title = UI.gild(UI.title("VICTORY", 104), 140.0)
	_title.set_meta(&"bleeds", true)  # Slams in from a larger size.
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 196.0
	_title.offset_bottom = 336.0
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title)
	_lower = UI.vbox(12)
	_lower.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lower.offset_left = 230.0
	_lower.offset_right = -230.0
	_lower.offset_top = 330.0
	_lower.offset_bottom = -20.0
	add_child(_lower)
	_length = UI.label("", 16, UITheme.TEXT)
	var plate := ForgedPanel.make(16, 16.0, 0.8)
	plate.dress("plate", Color(0.02, 0.03, 0.06, 0.88))
	plate.add_child(_table)
	_lower.add_child(plate)
	var back := UI.button("RETURN TO LOBBY", func() -> void:
		if NetworkManager.is_host():
			NetworkManager.return_to_lobby()
		else:
			NetworkManager.leave()
	, 240)
	back.custom_minimum_size.y = 46
	back.add_theme_font_size_override("font_size", 18)
	var foot := UI.hbox(18)
	foot.add_child(_length)
	foot.add_child(UI.spacer())
	foot.add_child(back)
	_lower.add_child(foot)


func open(won: bool, champion: Champion, game: Game) -> void:
	var tint: Color = Color(1.0, 0.80, 0.42) if won else Color(1.0, 0.30, 0.26)
	_title.text = "VICTORY" if won else "DEFEAT"
	_title.add_theme_color_override("font_color", tint)
	(_rays.material as ShaderMaterial).set_shader_parameter("tint", tint)
	(_rays.material as ShaderMaterial).set_shader_parameter("strength", 0.75 if won else 0.35)
	(_rays.material as ShaderMaterial).set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	var art := _splash.material as ShaderMaterial
	art.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	art.set_shader_parameter("grey", 0.0 if won else 0.8)
	if champion != null and champion.data != null:
		_splash.texture = champion.data.get_splash_art()
	var seconds: int = int(game.game_time) if game else 0
	_length.text = "Match time  %02d:%02d" % [seconds / 60, seconds % 60]
	_table.refresh(game)
	visible = true
	_title.pivot_offset = Vector2(size.x * 0.5, 70.0)
	_title.scale = Vector2.ONE * 2.2
	_title.modulate.a = 0.0
	for part: CanvasItem in [_shade, _splash, _rays, _lower]:
		part.modulate.a = 0.0
	# The title comes first, so the falling base stays visible behind it for a moment.
	var tween := create_tween().set_parallel()
	tween.tween_property(_title, "modulate:a", 1.0, 0.35)
	tween.tween_property(_title, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_rays, "modulate:a", 1.0, 0.8).set_delay(0.25)
	tween.tween_property(_shade, "modulate:a", 1.0, 1.2).set_delay(1.4)
	tween.tween_property(_splash, "modulate:a", 0.75, 1.6).set_delay(1.6)
	tween.tween_property(_lower, "modulate:a", 1.0, 0.7).set_delay(2.0)
	tween.tween_method(func(v: float) -> void: art.set_shader_parameter("zoom", v), 1.0, 1.10, 26.0)
