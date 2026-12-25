class_name EndScreen
extends Control
## Victory or defeat: a carved title slams in while the base falls, then makes room for the best player of the match, who
## dances on a plinth beside the final scores. Runs on real time, because the match ends in slow motion.

const TITLE_LOW: float = 196.0
const TITLE_HIGH: float = 14.0

var _splash: TextureRect
var _shade: ColorRect
var _rays: ColorRect
var _title: Label
var _length: Label
var _table := ScoreTable.new()
var _graphs := MatchGraphs.new()
var _pages: Array[Button] = []
var _lower: VBoxContainer
var _star := Control.new()
var _stage := HeroStage.new()
var _star_name: Label
var _star_score: Label
var _flakes: CPUParticles2D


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
	_title.offset_top = TITLE_LOW
	_title.offset_bottom = TITLE_LOW + 140.0
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_title)
	_lower = UI.vbox(12)
	_lower.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lower.offset_left = 424.0
	_lower.offset_right = -30.0
	_lower.offset_top = 172.0
	_lower.offset_bottom = -30.0
	add_child(_lower)
	_build_star()
	_length = UI.label("", 16, UITheme.TEXT)
	var plate := ForgedPanel.make(16, 16.0, 0.8)
	plate.dress("plate", Color(0.02, 0.03, 0.06, 0.88))
	plate.add_child(_table)
	plate.add_child(_graphs)
	_lower.add_child(plate)
	var back := ForgedButton.make("RETURN TO LOBBY", func() -> void:
		if NetworkManager.is_host():
			NetworkManager.return_to_lobby()
		else:
			NetworkManager.leave()
	, Vector2(260.0, 48.0), 18, true)
	var foot := UI.hbox(18)
	for page: Array in [["SCORES", _table], ["GRAPHS", _graphs]]:
		var button := UI.button(page[0], func() -> void: _turn_to(page[1]))
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(108.0, 40.0)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		foot.add_child(button)
		_pages.append(button)
	foot.add_child(_length)
	foot.add_child(UI.spacer())
	foot.add_child(back)
	_lower.add_child(foot)


func _turn_to(page: Control) -> void:
	_table.visible = page == _table
	_graphs.visible = page == _graphs
	_pages[0].set_pressed_no_signal(_table.visible)
	_pages[1].set_pressed_no_signal(_graphs.visible)


## The best player of the match: the hero in 3D, then the name and the score.
func _build_star() -> void:
	_star.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	_star.offset_left = 24.0
	_star.offset_right = 414.0
	_star.offset_top = 120.0
	_star.offset_bottom = -20.0
	_star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_star)
	UI.full_rect(_stage)
	_stage.offset_top = 34.0
	_stage.offset_bottom = -72.0
	_star.add_child(_stage)
	var head := UI.gild(UI.title("MVP", 58), 74.0)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_bottom = 74.0
	_star_name = UI.outlined(UI.label("", 26, UITheme.TEXT, true), 6)
	_star_name.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_star_name.offset_top = -78.0
	_star_name.offset_bottom = -40.0
	_star_name.clip_text = true
	_star_score = UI.outlined(UI.label("", 20, UITheme.ACCENT, true), 5)
	_star_score.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_star_score.offset_top = -40.0
	_star_score.offset_bottom = -8.0
	for line: Label in [head, _star_name, _star_score]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_star.add_child(line)
	_flakes = MomentBanner.shower(70, Vector2(700.0, 4.0))
	_flakes.lifetime = 7.0
	_flakes.preprocess = 3.0
	_flakes.direction = Vector2(0.2, 1.0)
	_flakes.spread = 24.0
	_flakes.initial_velocity_min = 40.0
	_flakes.initial_velocity_max = 110.0
	_flakes.gravity = Vector2(0.0, 6.0)
	add_child(_flakes)


func _show_star(champion: Champion) -> void:
	_star.visible = champion != null and champion.data != null
	if not _star.visible:
		return
	var tint: Color = GameConst.team_color(champion.team).lightened(0.25)
	_star_name.text = champion.player_name
	_star_name.add_theme_color_override("font_color", tint)
	_star_score.text = "%d / %d / %d" % [champion.kills, champion.deaths, champion.assists]
	var model: RiggedChampionModel = _stage.show_hero(champion.data, GameConst.team_color(champion.team), champion.look)
	if model:
		model.dance()
	var hero: String = String(champion.data.id)
	get_tree().create_timer(3.2, true, false, true).timeout.connect(func() -> void: Voices.say(hero, "victory"))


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
	_graphs.refresh(game)
	_turn_to(_table)
	_show_star(game.mvp if game and is_instance_valid(game.mvp) else champion)
	visible = true
	_flakes.position = Vector2(size.x * 0.5, -20.0)
	_flakes.emitting = won
	_title.pivot_offset = Vector2(size.x * 0.5, 70.0)
	_title.scale = Vector2.ONE * 2.2
	_title.modulate.a = 0.0
	for part: CanvasItem in [_shade, _splash, _rays, _lower, _star, _flakes]:
		part.modulate.a = 0.0
	var light := _rays.material as ShaderMaterial
	var beside: float = 219.0 / maxf(size.x, 1.0) if _star.visible else 0.5
	# The title comes first, so the falling base stays visible behind it for a moment.
	var tween := create_tween().set_parallel().set_ignore_time_scale()
	tween.tween_property(_title, "modulate:a", 1.0, 0.3).set_delay(0.5)
	tween.tween_property(_title, "scale", Vector2.ONE, 0.55).set_delay(0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_rays, "modulate:a", 1.0, 0.8).set_delay(0.75)
	tween.tween_property(_shade, "modulate:a", 1.0, 1.0).set_delay(2.5)
	tween.tween_property(_splash, "modulate:a", 0.42, 1.4).set_delay(2.7)
	tween.tween_method(_place_title, 0.0, 1.0, 0.7).set_delay(2.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(func(v: float) -> void: light.set_shader_parameter("centre", Vector2(0.5, 0.37).lerp(Vector2(beside, 0.52), v)),
			0.0, 1.0, 0.9).set_delay(2.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_star, "modulate:a", 1.0, 0.6).set_delay(3.1)
	tween.tween_property(_flakes, "modulate:a", 1.0, 0.8).set_delay(3.1)
	tween.tween_property(_lower, "modulate:a", 1.0, 0.6).set_delay(3.4)
	tween.tween_method(func(v: float) -> void: art.set_shader_parameter("zoom", v), 1.0, 1.10, 26.0)


## From the middle of the screen (0) to the top (1).
func _place_title(v: float) -> void:
	var top: float = lerpf(TITLE_LOW, TITLE_HIGH, v)
	_title.offset_top = top
	_title.offset_bottom = top + 140.0
	_title.scale = Vector2.ONE * lerpf(1.0, 0.72, v)
