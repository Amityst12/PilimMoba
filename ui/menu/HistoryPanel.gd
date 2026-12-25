class_name HistoryPanel
extends ForgedPanel
## What the player has done so far: the matches with their totals, the trophies, and the augments tried.

signal closed

const WON := Color(0.36, 0.86, 0.62)
const LOST := Color(0.95, 0.42, 0.40)

var _tabs: Array[Button] = []
var _page: Control
var _body: VBoxContainer


func _init() -> void:
	forge(20, 16.0, 0.7)
	custom_minimum_size = Vector2(940.0, 580.0)
	var page := UI.vbox(12)
	add_child(page)
	var head := UI.hbox(10)
	head.add_child(UI.gild(UI.title("YOUR RECORD", 26), 36.0))
	var gap := Control.new()
	gap.custom_minimum_size.x = 18.0
	head.add_child(gap)
	for i: int in range(3):
		var tab := UI.button(["MATCHES", "TROPHIES  %d / %d" % [(Profile.data()["trophies"] as Dictionary).size(), Profile.TROPHIES.size()],
				"AUGMENTS  %d / %d" % [Profile.count("cards"), AugmentDB.AUGMENTS.size()]][i], turn_to.bind(i), 132.0)
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(tab)
		_tabs.append(tab)
	head.add_child(UI.spacer())
	head.add_child(ForgedButton.make("CLOSE", func() -> void: closed.emit(), Vector2(110.0, 36.0), 13))
	page.add_child(head)
	_body = page
	turn_to(0)


func turn_to(tab: int) -> void:
	if _page != null:
		_body.remove_child(_page)
		_page.queue_free()
	_page = [_matches, _trophies, _augments][tab].call()
	_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(_page)
	for i: int in range(_tabs.size()):
		_tabs[i].set_pressed_no_signal(i == tab)


func _scroll(inside: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(inside)
	return scroll


func _matches() -> Control:
	var list: Array = MatchLog.all()
	if list.is_empty():
		var empty := UI.label("Nothing here yet. Play a match to the end, and it will be written down.", 16, UITheme.TEXT_DIM)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return empty
	var columns := UI.hbox(22)
	columns.add_child(_totals(MatchLog.sum(list)))
	var rows := UI.vbox(6)
	columns.add_child(_scroll(rows))
	for i: int in range(mini(list.size(), 60)):
		rows.add_child(_row(list[list.size() - 1 - i]))
	return columns


func _trophies() -> Control:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 20)
	grid.add_theme_constant_override("v_separation", 5)
	for id: String in Profile.TROPHIES:
		grid.add_child(TrophyRow.make(id, 282.0))
	return _scroll(grid)


## Every augment there is. The tried ones shine, a line underneath means that a match was won with it.
func _augments() -> Control:
	var box := UI.vbox(10)
	for tier: int in [AugmentDB.Tier.SILVER, AugmentDB.Tier.GOLD, AugmentDB.Tier.PRISMATIC]:
		box.add_child(UI.title(AugmentDB.TIER_NAMES[tier].to_upper(), 14, AugmentDB.TIER_COLORS[tier]))
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 10)
		row.add_theme_constant_override("v_separation", 8)
		box.add_child(row)
		for id: String in AugmentDB.AUGMENTS:
			if AugmentDB.tier(id) != tier:
				continue
			var known: Array = Profile.data()["cards"].get(id, [0, 0])
			var cell := UI.vbox(3)
			var card := TrophyRow.frame(AugmentDB.icon(id), AugmentDB.color(id) if int(known[0]) > 0 else Color(0.30, 0.34, 0.42), 53.0, int(known[0]) > 0)
			card.tooltip_text = "%s\n%s\n%s" % [AugmentDB.display_name(id), AugmentDB.text(id),
					"Taken %d times, won %d" % [int(known[0]), int(known[1])] if int(known[0]) > 0 else "Not tried yet"]
			cell.add_child(card)
			var mark := ColorRect.new()
			mark.color = UITheme.GOLD if int(known[1]) > 0 else Color(1.0, 1.0, 1.0, 0.0)
			mark.custom_minimum_size = Vector2(40.0, 3.0)
			mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(mark)
			row.add_child(cell)
	return _scroll(box)


func _totals(sum: Dictionary) -> Control:
	var box := UI.vbox(9)
	box.custom_minimum_size.x = 290.0
	var played: int = sum["played"]
	var share: int = roundi(100.0 * float(sum["won"]) / float(played))
	var top := UI.hbox(14)
	top.add_child(UI.outlined(UI.gild(UI.title("%d%%" % share, 46), 60.0), 8))
	var beside := UI.vbox(0)
	beside.alignment = BoxContainer.ALIGNMENT_CENTER
	beside.add_child(UI.label("%d won, %d lost" % [sum["won"], played - int(sum["won"])], 16, UITheme.TEXT, true))
	beside.add_child(UI.label("%d %s, %s" % [played, "match" if played == 1 else "matches", _hours(int(sum["time"]))], 13, UITheme.TEXT_DIM))
	top.add_child(beside)
	box.add_child(top)
	var best: Dictionary = sum["top"]
	for line: Array in [
		["Kills, deaths, assists", "%.1f / %.1f / %.1f" % [float(sum["k"]) / played, float(sum["d"]) / played, float(sum["a"]) / played]],
		["Star of the match", "%d times" % sum["stars"] if int(sum["stars"]) != 1 else "once"],
		["Longest run of wins", str(sum["streak"])],
		["Most kills", "%d with %s" % [int(best.get("k", 0)), ChampionDB.get_champion(StringName(str(best["hero"]))).display_name]],
	]:
		var row := UI.hbox(8)
		row.add_child(UI.label(line[0], 13, UITheme.TEXT_DIM))
		row.add_child(UI.spacer())
		row.add_child(UI.label(line[1], 14, UITheme.TEXT, true))
		box.add_child(row)
	box.add_child(UI.title("YOUR HEROES", 13, UITheme.GOLD))
	var ids: Array = (sum["heroes"] as Dictionary).keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return sum["heroes"][a][0] > sum["heroes"][b][0])
	for id: String in ids.slice(0, 6):
		var games: Array = sum["heroes"][id]
		var row := UI.hbox(9)
		row.add_child(MasteryCrest.make(Profile.level(id), 34.0))
		row.add_child(UI.texture_rect(UI.champion_portrait(id), Vector2(34, 34)))
		row.add_child(UI.label(ChampionDB.get_champion(StringName(id)).display_name, 14, UITheme.TEXT, true))
		row.add_child(UI.spacer())
		row.add_child(UI.label("%d %s   %d%%" % [games[0], "match" if games[0] == 1 else "matches", roundi(100.0 * games[1] / games[0])], 13, UITheme.TEXT_DIM))
		box.add_child(row)
	return box


func _row(entry: Dictionary) -> Control:
	var won: bool = bool(entry.get("won", false))
	var tint: Color = WON if won else LOST
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tint, 0.10)
	style.border_color = tint
	style.border_width_left = 4
	style.set_corner_radius_all(3)
	style.set_content_margin_all(7)
	style.content_margin_left = 12.0
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	var row := UI.hbox(12)
	panel.add_child(row)
	var hero: String = str(entry["hero"])
	row.add_child(UI.texture_rect(UI.champion_portrait(hero), Vector2(44, 44)))
	var names := _two(ChampionDB.get_champion(StringName(hero)).display_name, UITheme.TEXT, "Victory" if won else "Defeat", tint, 128.0)
	row.add_child(names)
	row.add_child(_two("%d / %d / %d" % [int(entry.get("k", 0)), int(entry.get("d", 0)), int(entry.get("a", 0))], UITheme.TEXT, "Star of the match" if bool(entry.get("best", false)) else "level %d" % int(entry.get("level", 1)), UITheme.ACCENT if bool(entry.get("best", false)) else UITheme.TEXT_DIM, 126.0))
	row.add_child(_two(MatchGraphs.short(float(entry.get("damage", 0))), UITheme.TEXT, "damage", UITheme.TEXT_DIM, 70.0))
	row.add_child(UI.spacer())
	var seconds: int = int(entry.get("time", 0))
	var last := _two(String(GameConst.MODES.get(str(entry.get("mode", "")), {"name": "ARAM"})["name"]), UITheme.TEXT, "%s   %02d:%02d" % [_day(int(entry.get("when", 0))), seconds / 60, seconds % 60], UITheme.TEXT_DIM, 0.0)
	for text: Label in last.get_children():
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(last)
	return panel


func _two(above: String, tint: Color, below: String, shade: Color, width: float) -> VBoxContainer:
	var box := UI.vbox(0)
	box.custom_minimum_size.x = width
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(UI.label(above, 16, tint, true))
	box.add_child(UI.label(below, 12, shade))
	return box


func _hours(seconds: int) -> String:
	return "%d minutes" % maxi(1, seconds / 60) if seconds < 7200 else "%d hours" % (seconds / 3600)


## "today 21:40", "yesterday", or the date.
func _day(when: int) -> String:
	var shift: int = int(Time.get_time_zone_from_system()["bias"]) * 60
	var ago: int = (int(Time.get_unix_time_from_system()) + shift) / 86400 - (when + shift) / 86400
	var then: Dictionary = Time.get_datetime_dict_from_unix_time(when + shift)
	if ago <= 0:
		return "today %02d:%02d" % [then["hour"], then["minute"]]
	return "yesterday" if ago == 1 else "%d.%d.%d" % [then["day"], then["month"], then["year"]]
