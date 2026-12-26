class_name ScoreTable
extends HBoxContainer
## Both teams side by side: portrait, level, name, kills / deaths / assists, creeps, gold and items.

const NEMESIS: Texture2D = preload("res://assets/ui/signs/nemesis.svg")
const PEANUT: Texture2D = preload("res://assets/ui/peanut.svg")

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
		head.add_child(UI.title("YOUR TEAM" if team == game.local_team() else "ENEMIES", 18, tint))
		head.add_child(UI.spacer())
		head.add_child(UI.title(str(kills), 22, tint))
		column.add_child(head)
		for champion: Champion in game.champions:
			if champion.team == team:
				column.add_child(_row(champion, tint, game))


func _row(champion: Champion, tint: Color, game: Game) -> Control:
	var mine: bool = champion.is_local()
	var style := UITheme.panel_style(Color(tint, 0.20 if mine else 0.08), Color(UITheme.ACCENT, 0.9) if mine else Color(tint, 0.22), 3)
	style.shadow_size = 0
	style.set_content_margin_all(4)
	var row := UI.panel(style)
	var line := UI.hbox(8)
	row.add_child(line)
	var badge := HeroBadge.make(44.0, 0.0, tint)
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
	top.custom_minimum_size.y = 18.0  # The rows stay level, with or without augments.
	middle.add_child(top)
	if game.is_nemesis(champion):
		var sign := UI.texture_rect(NEMESIS, Vector2(17, 17))
		sign.tooltip_text = "Your nemesis: get even for %d gold" % GameConst.REVENGE_GOLD
		top.add_child(sign)
	top.add_child(player)
	var delay: int = NetworkManager.delay(champion.owner_peer_id)
	if delay > 0:
		var line_label := UI.label("%d ms" % delay, 10, UI.delay_tint(delay))
		line_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(line_label)
	for id: String in champion.augments:
		var gem := UI.panel(_cell_style(AugmentDB.color(id)))
		gem.custom_minimum_size = Vector2(18, 18)
		gem.tooltip_text = AugmentDB.title(id)
		gem.add_child(UI.texture_rect(AugmentDB.icon(id), Vector2(16, 16)))
		var place: int = champion.augments.find(id)
		if place < champion.badges.size() and champion.badges[place] == Perk.DONE:
			var tick := Control.new()
			tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tick.draw.connect(func() -> void: AbilitySlot.paint_tick(tick, Vector2(13.0, 13.0), 4.5))
			gem.add_child(tick)
			gem.tooltip_text += "  -  quest complete"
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
	numbers.custom_minimum_size.x = 80.0
	numbers.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(numbers)
	var kda := UI.label("%d / %d / %d" % [champion.kills, champion.deaths, champion.assists], 15, UITheme.TEXT, true)
	kda.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	numbers.add_child(kda)
	var wealth := UI.label("%d CS   %d g" % [champion.creep_score, champion.gold], 11, UITheme.TEXT_DIM)
	wealth.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	numbers.add_child(wealth)
	if game.phase == Game.Phase.ENDED:
		var award: Array = (game.report.get("awards", {}) as Dictionary).get(champion.net_id, [])
		if not award.is_empty():
			var title := UI.hbox(6)
			title.add_child(UI.label(AwardDB.title(award), 12, UITheme.GOLD, true))
			var words := UI.label(AwardDB.words(award), 11, UITheme.TEXT_DIM)
			words.clip_text = true
			words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			title.add_child(words)
			middle.add_child(title)
		numbers.add_child(_peanut(champion, mine, game))
	return row


## One peanut for whoever deserves it.
func _peanut(champion: Champion, mine: bool, game: Game) -> Button:
	var got: int = int(game.peanuts.get(champion.net_id, 0))
	var free: bool = not mine and game.my_peanut == 0 and game.local_champion != null
	var button := Button.new()
	button.icon = PEANUT
	button.text = str(got) if got > 0 else ""
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.add_theme_constant_override("icon_max_width", 17)
	button.add_theme_constant_override("h_separation", 3)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_disabled_color", UITheme.GOLD)
	button.add_theme_color_override("icon_disabled_color", Color.WHITE)
	for look: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(1.0, 0.78, 0.36, {"hover": 0.30, "pressed": 0.45}.get(look, 0.0))
		style.set_corner_radius_all(4)
		style.content_margin_left = 4.0
		style.content_margin_right = 4.0
		button.add_theme_stylebox_override(look, style)
	button.disabled = not free
	button.modulate.a = 1.0 if free or got > 0 else 0.25
	if free:
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.tooltip_text = "Give %s your peanut. You have one." % champion.player_name
		button.pressed.connect(func() -> void:
			game.my_peanut = champion.net_id
			game.cmd_peanut.rpc_id(1, champion.net_id))
	return button


func _cell_style(rim: Color = Color(0.45, 0.38, 0.25)) -> StyleBoxFlat:
	var style := UITheme.panel_style(Color(0.02, 0.03, 0.05, 0.9), Color(rim, 0.7), 2)
	style.set_content_margin_all(1)
	style.shadow_size = 0
	return style
