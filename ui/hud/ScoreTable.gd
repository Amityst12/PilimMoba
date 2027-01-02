class_name ScoreTable
extends HBoxContainer
## Both teams side by side: portrait, level, name, kills / deaths / assists, creeps, gold and items. What the mouse rests on
## says what it does.

const NEMESIS: Texture2D = preload("res://assets/ui/signs/nemesis.svg")
const PEANUT: Texture2D = preload("res://assets/ui/peanut.svg")
const GEM: float = 21.0   ## Side of an augment.
const SIDE: float = 23.0  ## Side of an item or hero spell.

var _blue: VBoxContainer
var _red: VBoxContainer
var _shape: Array = []           # Who stands where. When it changes, the whole table is made anew.
var _rows: Dictionary = {}       # Champion -> its row, what it was made of, and the labels that change all the time.
var _sums: Dictionary = {}       # Team -> label with its kills.
var _tip: PanelContainer
var _tip_text: RichTextLabel
var _told: Control               # The cell the tip speaks of.
## Where the tests point, instead of the mouse.
var look_at := Vector2.INF


func _init() -> void:
	add_theme_constant_override("separation", 14)
	_blue = _column()
	_red = _column()
	_tip = PanelContainer.new()
	_tip.top_level = true
	_tip.z_index = 50
	_tip.visible = false
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip_text = UI.tip("")
	_tip.add_child(_tip_text)
	add_child(_tip)


func _column() -> VBoxContainer:
	var box := UI.vbox(4)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)
	return box


## Only what has changed is made anew: a picture under the mouse stays where it is.
func refresh(game: Game) -> void:
	var shape: Array = []
	if game != null:
		shape = [game.local_team(), game.phase]
		for champion: Champion in game.champions:
			shape.append([champion.get_instance_id(), champion.team])
	if shape != _shape:
		_shape = shape
		_lay_out(game)
	if game == null:
		return
	var kills: Dictionary = {GameConst.TEAM_BLUE: 0, GameConst.TEAM_RED: 0}
	for champion: Champion in game.champions:
		kills[champion.team] = int(kills.get(champion.team, 0)) + champion.kills
		var entry: Dictionary = _rows[champion]
		var made_of: Array = _made_of(champion, game)
		if entry.get("made_of") != made_of:
			var column: VBoxContainer = _blue if champion.team == GameConst.TEAM_BLUE else _red
			var place: int = -1
			if entry.has("row"):
				var old: Control = entry["row"]
				place = old.get_index()
				column.remove_child(old)
				old.queue_free()
			entry = _row(champion, GameConst.team_color(champion.team).lightened(0.25), game)
			entry["made_of"] = made_of
			_rows[champion] = entry
			column.add_child(entry["row"])
			if place >= 0:
				column.move_child(entry["row"], place)
		_update_row(champion, entry)
	for team: int in _sums:
		(_sums[team] as Label).text = str(kills[team])


func _lay_out(game: Game) -> void:
	_rows.clear()
	_sums.clear()
	for column: VBoxContainer in [_blue, _red]:
		for child: Node in column.get_children():
			column.remove_child(child)
			child.queue_free()
	if game == null:
		return
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var tint: Color = GameConst.team_color(team).lightened(0.25)
		var head := UI.hbox(8)
		head.add_child(UI.title("YOUR TEAM" if team == game.local_team() else "ENEMIES", 18, tint))
		head.add_child(UI.spacer())
		_sums[team] = UI.title("0", 22, tint)
		head.add_child(_sums[team])
		(_blue if team == GameConst.TEAM_BLUE else _red).add_child(head)
	for champion: Champion in game.champions:
		_rows[champion] = {}


## Everything a row has a picture or a button for.
func _made_of(champion: Champion, game: Game) -> Array:
	var done: Array = []
	for i: int in range(champion.augments.size()):
		done.append(i < champion.badges.size() and champion.badges[i] == Perk.DONE)
	return [champion.player_name, champion.champion_id, champion.augments.duplicate(), done, champion.items.duplicate(), champion.spells.duplicate(),
			champion.is_local(), game.is_nemesis(champion), NetworkManager.delay(champion.owner_peer_id) > 0, int(game.peanuts.get(champion.net_id, 0)), game.my_peanut,
			(game.report.get("awards", {}) as Dictionary).get(champion.net_id, [])]


func _update_row(champion: Champion, entry: Dictionary) -> void:
	(entry["badge"] as HeroBadge).show_champion(champion)
	(entry["kda"] as Label).text = "%d / %d / %d" % [champion.kills, champion.deaths, champion.assists]
	(entry["wealth"] as Label).text = "%d CS   %d g" % [champion.creep_score, champion.gold]
	var line: Label = entry["line"]
	if line:
		var delay: int = NetworkManager.delay(champion.owner_peer_id)
		line.text = "%d ms" % delay
		line.add_theme_color_override("font_color", UI.delay_tint(delay))


func _row(champion: Champion, tint: Color, game: Game) -> Dictionary:
	var mine: bool = champion.is_local()
	var style := UITheme.panel_style(Color(tint, 0.20 if mine else 0.08), Color(UITheme.ACCENT, 0.9) if mine else Color(tint, 0.22), 3)
	style.shadow_size = 0
	style.set_content_margin_all(4)
	var row := UI.panel(style)
	var line := UI.hbox(8)
	row.add_child(line)
	var badge := HeroBadge.make(44.0, 0.0, tint)
	line.add_child(badge)
	var middle := UI.vbox(3)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(middle)
	var player := UI.label(champion.player_name, 13, UITheme.ACCENT if mine else UITheme.TEXT, true)
	player.clip_text = true
	player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	player.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := UI.hbox(2)
	top.custom_minimum_size.y = GEM  # The rows stay level, with or without augments.
	middle.add_child(top)
	if game.is_nemesis(champion):
		var sign := UI.texture_rect(NEMESIS, Vector2(17, 17))
		_tell(sign, func() -> String: return "[b]Your nemesis[/b]\nGet even for %d gold." % GameConst.REVENGE_GOLD)
		top.add_child(sign)
	top.add_child(player)
	var line_label: Label = null
	if NetworkManager.delay(champion.owner_peer_id) > 0:
		line_label = UI.label("", 10)
		line_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(line_label)
	for i: int in range(champion.augments.size()):
		var id: String = champion.augments[i]
		var gem := _cell(AugmentDB.icon(id), GEM, AugmentDB.color(id))
		_tell(gem, _about_augment.bind(champion, i))
		if i < champion.badges.size() and champion.badges[i] == Perk.DONE:
			var tick := Control.new()
			tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tick.draw.connect(func() -> void: AbilitySlot.paint_tick(tick, Vector2(GEM - 5.0, GEM - 5.0), 4.5))
			gem.add_child(tick)
		top.add_child(gem)
	var bag := UI.hbox(2)
	middle.add_child(bag)
	for id: String in champion.spells:
		var charm := _cell(SpellDB.icon(id), SIDE, SpellDB.color(id))
		_tell(charm, func() -> String: return SpellDB.describe(id, champion.level))
		bag.add_child(charm)
	var gap := Control.new()
	gap.custom_minimum_size.x = 3.0
	bag.add_child(gap)
	for i: int in range(GameConst.INVENTORY_SIZE):
		var id: String = champion.items[i] if i < champion.items.size() else ""
		var cell := _cell(ItemDB.icon(id) if id != "" else null, SIDE)
		if id != "":
			_tell(cell, func() -> String: return ItemDB.stats_bbcode(id, champion.level))
		bag.add_child(cell)
	var numbers := UI.vbox(1)
	numbers.custom_minimum_size.x = 80.0
	numbers.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(numbers)
	var kda := UI.label("", 15, UITheme.TEXT, true)
	kda.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	numbers.add_child(kda)
	var wealth := UI.label("", 11, UITheme.TEXT_DIM)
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
	return {"row": row, "badge": badge, "kda": kda, "wealth": wealth, "line": line_label}


func _about_augment(champion: Champion, place: int) -> String:
	var id: String = champion.augments[place] if place < champion.augments.size() else ""
	if id == "":
		return ""
	var badge: int = champion.badges[place] if place < champion.badges.size() else 0
	var enemies: int = Game.current.champions.filter(func(c: Champion) -> bool: return c.team != champion.team).size() if Game.current else 0
	return AugmentDB.describe(id) + (AugmentDB.quest_line(id, badge, enemies) if AugmentDB.is_quest(id) else "")


func _cell(picture: Texture2D, side: float, rim: Color = Color(0.45, 0.38, 0.25)) -> PanelContainer:
	var cell := UI.panel(_cell_style(rim))
	cell.custom_minimum_size = Vector2(side, side)
	if picture:
		cell.add_child(UI.texture_rect(picture, Vector2(side - 2.0, side - 2.0)))
	return cell


# --- What the thing under the mouse does -----------------------------------------------------------------

## The table is only open while its key is held, so the text comes at once, without the wait of the usual tooltips.
func _tell(cell: Control, text: Callable) -> void:
	cell.set_meta(&"tip", text)
	cell.add_to_group(&"score_tips")


func _process(_delta: float) -> void:
	var at: Vector2 = look_at if look_at.is_finite() else get_global_mouse_position()
	var found: Control = null
	if is_visible_in_tree():
		for cell: Control in get_tree().get_nodes_in_group(&"score_tips"):
			if is_ancestor_of(cell) and cell.get_global_rect().grow(1.0).has_point(at):
				found = cell
				break
	if found != _told:
		if is_instance_valid(_told):
			_told.modulate = Color.WHITE
		_told = found
		if found:
			found.modulate = Color(1.35, 1.35, 1.35)
			_tip.add_theme_stylebox_override("panel", get_theme_stylebox("panel", "TooltipPanel"))
	_tip.visible = found != null
	if found == null:
		return
	var text: String = (found.get_meta(&"tip") as Callable).call()
	if _tip_text.text != text:
		_tip_text.text = text
	_tip.reset_size()
	var room: Vector2 = get_viewport_rect().size - _tip.size - Vector2(6.0, 6.0)
	var spot := Vector2(at.x + 16.0, found.get_global_rect().end.y + 8.0)
	if spot.y > room.y:
		spot.y = found.get_global_rect().position.y - 8.0 - _tip.size.y
	_tip.global_position = spot.clamp(Vector2(6.0, 6.0), room.max(Vector2(6.0, 6.0)))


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
