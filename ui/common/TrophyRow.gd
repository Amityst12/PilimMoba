class_name TrophyRow
extends HBoxContainer
## One trophy: its picture, what it is for, and how far the player has come.

const TINTS: Array[Color] = [Color(0.84, 0.54, 0.33), Color(1.0, 0.78, 0.32), Color(0.92, 0.55, 1.0)]


static func make(id: String, width: float) -> TrophyRow:
	var row := TrophyRow.new()
	row.custom_minimum_size.x = width
	row.add_theme_constant_override("separation", 10)
	var has: bool = Profile.has_trophy(id)
	var tint: Color = TINTS[int(Profile.TROPHIES[id][Profile.Trophy.TIER])]
	row.add_child(frame(Profile.trophy_picture(id), tint if has else Color(0.36, 0.40, 0.48), 44.0, has))
	var beside := UI.vbox(1)
	beside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	beside.alignment = BoxContainer.ALIGNMENT_CENTER
	beside.add_child(UI.label(Profile.TROPHIES[id][Profile.Trophy.NAME], 14, tint.lightened(0.25) if has else UITheme.TEXT, true))
	var text := UI.label(Profile.TROPHIES[id][Profile.Trophy.TEXT], 11, UITheme.TEXT_DIM)
	text.clip_text = true
	beside.add_child(text)
	if not has:
		var goal: int = Profile.goal(id)
		var line := UI.hbox(7)
		line.add_child(bar(Profile.done(id), tint))
		line.add_child(UI.label("%s / %s" % [MatchGraphs.short(mini(Profile.count(Profile.TROPHIES[id][Profile.Trophy.COUNT]), goal)), MatchGraphs.short(goal)], 10, UITheme.TEXT_DIM))
		beside.add_child(line)
	row.add_child(beside)
	return row


## A picture in a rim, grey as long as it is not won.
static func frame(picture: Texture2D, tint: Color, side: float, has: bool) -> Control:
	var style := UITheme.panel_style(Color(0.02, 0.03, 0.06, 0.95), tint, 5)
	style.set_border_width_all(2)
	style.set_content_margin_all(3)
	style.shadow_size = 0
	var rim := UI.panel(style)
	rim.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var inside := UI.texture_rect(picture, Vector2(side - 6.0, side - 6.0))
	if not has:
		inside.modulate = Color(0.30, 0.33, 0.40, 0.85)
	rim.add_child(inside)
	return rim


static func bar(part: float, tint: Color) -> Control:
	var line := ProgressBar.new()
	line.show_percentage = false
	line.max_value = 1.0
	line.step = 0.001
	line.value = part
	line.custom_minimum_size = Vector2(0.0, 6.0)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for look: Array in [["background", Color(0.10, 0.13, 0.19)], ["fill", tint]]:
		var style := StyleBoxFlat.new()
		style.bg_color = look[1]
		style.set_corner_radius_all(3)
		line.add_theme_stylebox_override(look[0], style)
	return line
