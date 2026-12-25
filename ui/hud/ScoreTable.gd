class_name ScoreTable
extends HBoxContainer
## Both teams side by side: portrait, level, name, kills / deaths / assists, creeps, gold and items.

var _blue: VBoxContainer
var _red: VBoxContainer


func _init() -> void:
	add_theme_constant_override("separation", 14)
	_blue = _column()
	_red = _column()


func _column() -> VBoxContainer:
	var box := UI.vbox(4)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	return box


func refresh(game: Game) -> void:
	for column: VBoxContainer in [_blue, _red]:
		for child: Node in column.get_children():
			column.remove_child(child)
			child.queue_free()
	if game == null:
		return
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var column: VBoxContainer = _blue if team == GameConst.TEAM_BLUE else _red
		var tint: Color = GameConst.team_color(team).lightened(0.25)
		var kills: int = 0
		for champion: Champion in game.champions:
			kills += champion.kills if champion.team == team else 0
		var head := UI.hbox(8)
		head.add_child(UI.title("BLUE" if team == GameConst.TEAM_BLUE else "RED", 18, tint))
		head.add_child(UI.spacer())
		head.add_child(UI.title(str(kills), 22, tint))
		column.add_child(head)
		for champion: Champion in game.champions:
			if champion.team == team:
				column.add_child(_row(champion, tint))


func _row(champion: Champion, tint: Color) -> Control:
	var mine: bool = champion.is_local()
	var style := UITheme.panel_style(Color(tint, 0.20 if mine else 0.08), Color(UITheme.ACCENT, 0.9) if mine else Color(tint, 0.22), 3)
	style.shadow_size = 0
	style.set_content_margin_all(4)
	var row := UI.panel(style)
	var line := UI.hbox(8)
	row.add_child(line)
	var badge := HeroBadge.make(36.0, 0.0, tint)
	badge.show_champion(champion)
	line.add_child(badge)
	var middle := UI.vbox(3)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(middle)
	var player := UI.label(champion.player_name, 13, UITheme.ACCENT if mine else UITheme.TEXT, true)
	player.clip_text = true
	player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := UI.hbox(2)
	middle.add_child(top)
	top.add_child(player)
	for id: String in champion.augments:
		var gem := UI.panel(_cell_style(AugmentDB.color(id)))
		gem.custom_minimum_size = Vector2(18, 18)
		gem.tooltip_text = AugmentDB.display_name(id)
		gem.add_child(UI.texture_rect(AugmentDB.icon(id), Vector2(16, 16)))
		top.add_child(gem)
	var bag := UI.hbox(2)
	middle.add_child(bag)
	for id: String in champion.spells:
		var charm := UI.panel(_cell_style(SpellDB.color(id)))
		charm.custom_minimum_size = Vector2(20, 20)
		charm.tooltip_text = SpellDB.display_name(id)
		charm.add_child(UI.texture_rect(SpellDB.icon(id), Vector2(18, 18)))
		bag.add_child(charm)
	var gap := Control.new()
	gap.custom_minimum_size.x = 3.0
	bag.add_child(gap)
	for i: int in range(6):
		var has: bool = i < champion.items.size() and not champion.items[i].is_empty()
		var cell := UI.panel(_cell_style())
		cell.custom_minimum_size = Vector2(20, 20)
		if has:
			cell.add_child(UI.texture_rect(ItemDB.icon(champion.items[i]), Vector2(18, 18)))
		bag.add_child(cell)
	var numbers := UI.vbox(1)
	numbers.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(numbers)
	var kda := UI.label("%d / %d / %d" % [champion.kills, champion.deaths, champion.assists], 15, UITheme.TEXT, true)
	kda.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	numbers.add_child(kda)
	var wealth := UI.label("%d CS   %d g" % [champion.creep_score, champion.gold], 11, UITheme.TEXT_DIM)
	wealth.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	numbers.add_child(wealth)
	return row


func _cell_style(rim: Color = Color(0.45, 0.38, 0.25)) -> StyleBoxFlat:
	var style := UITheme.panel_style(Color(0.02, 0.03, 0.05, 0.9), Color(rim, 0.7), 2)
	style.set_content_margin_all(1)
	style.shadow_size = 0
	return style
