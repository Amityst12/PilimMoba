class_name ShopPanel
extends Control
## The shop. Left: the build for the own hero, or all items by kind. Right: what an item does, what it is made of and
## what it becomes. Below: the bag, and a button that buys the next things of the build.

const COLUMNS: int = 14
const TABS: Array = [["build", "For you"], ["all", "Everything"], ["attack", "Attack"], ["magic", "Magic"], ["tank", "Tank"], ["friends", "Friends"]]

var selected: String = ""
var _champion: Champion
var _tab: String = "build"
var _pointed: String = ""
var _bag_pick: int = -1
var _wait: float = 0.0
var _cards: Dictionary = {}      # Item id -> ShopCard on the shelf.
var _rows: Array[Dictionary] = []
var _others: Array[ShopCard] = []  # What is worth buying besides the build.
var _build_of: String = ""

var _tab_buttons: Dictionary = {}
var _search: LineEdit
var _notice: Label
var _gold: Label
var _shelf: VBoxContainer
var _build: VBoxContainer
var _bag: Array[ShopCard] = []
var _sell: Button
var _undo: Button
var _quick: ForgedButton
var _icon: ShopCard
var _name: Label
var _kind: Label
var _stats: RichTextLabel
var _parts: HBoxContainer
var _parts_title: Label
var _uses: HBoxContainer
var _uses_title: Label
var _action: ForgedButton
var _shown: String = "?"
var _shown_level: int = 0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -510.0
	offset_right = 510.0
	offset_top = -314.0
	offset_bottom = 226.0
	visible = false
	var plate := UI.full_rect(ForgedPanel.make(16, 18.0, 0.9)) as ForgedPanel
	add_child(plate)
	var page := UI.vbox(8)
	plate.add_child(page)
	page.add_child(_head())
	page.add_child(HSeparator.new())
	var body := UI.hbox(16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	var left := UI.vbox(8)
	left.custom_minimum_size.x = 640.0
	body.add_child(left)
	_shelf = UI.vbox(7)
	_shelf.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_shelf)
	_fill_shelf()
	_build = UI.vbox(5)
	_build.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_build)
	left.add_child(_bag_row())
	body.add_child(VSeparator.new())
	body.add_child(_details())
	_show_tab("build")


func _head() -> Control:
	var head := UI.hbox(8)
	head.add_child(UI.gild(UI.title("SHOP", 26), 34.0))
	for tab: Array in TABS:
		var button := UI.button(tab[1], func() -> void: _show_tab(tab[0]))
		button.add_theme_font_size_override("font_size", 14)
		button.custom_minimum_size.y = 32.0
		button.toggle_mode = true
		head.add_child(button)
		_tab_buttons[tab[0]] = button
	_search = LineEdit.new()
	_search.placeholder_text = "Search"
	_search.custom_minimum_size = Vector2(120.0, 32.0)
	_search.add_theme_font_size_override("font_size", 14)
	_search.text_changed.connect(func(_text: String) -> void:
		if _tab == "build":
			_show_tab("all")
		refresh())
	head.add_child(_search)
	var gap := UI.spacer()
	head.add_child(gap)
	head.add_child(UI.texture_rect(ItemDB.icon("gold"), Vector2(26, 26)))
	_gold = UI.label("0", 20, GameConst.COLOR_GOLD, true)
	head.add_child(_gold)
	var close := UI.button("", func() -> void: visible = false, 34)
	close.custom_minimum_size.y = 32
	close.add_child(UI.full_rect(Glyph.make("close", 16, UITheme.TEXT)))
	head.add_child(close)
	return head


## Every item once, in rows of the same kind.
func _fill_shelf() -> void:
	for tiers: Array in [[ItemDB.Tier.START, ItemDB.Tier.BASIC], [ItemDB.Tier.EPIC], [ItemDB.Tier.LEGENDARY], [ItemDB.Tier.BOOTS]]:
		var line := UI.hbox(8)
		_shelf.add_child(line)
		var heading := UI.label(ItemDB.TIER_NAMES[tiers[-1]], 9, Color(0.72, 0.62, 0.42), true)
		heading.custom_minimum_size.x = 56.0
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		heading.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		line.add_child(heading)
		var grid := GridContainer.new()
		grid.columns = COLUMNS
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 3)
		line.add_child(grid)
		for tier: int in tiers:
			for id: String in ItemDB.ITEMS:
				if ItemDB.tier(id) == tier:
					grid.add_child(_card(id, 38.0))


func _card(id: String, side: float) -> ShopCard:
	var card := ShopCard.make(id, side)
	card.picked.connect(func() -> void: select(id))
	card.bought.connect(func() -> void: _buy(id))
	card.pointed.connect(func(inside: bool) -> void:
		_pointed = id if inside else ""
		_show_details())
	_cards[id] = card
	return card


## The build of the own hero, with a line on what each item does.
func _fill_build() -> void:
	_build_of = _champion.champion_id
	_rows.clear()
	for child: Node in _build.get_children():
		child.queue_free()
	for id: String in _champion.data.bot_item_build:
		var row := PanelContainer.new()
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.add_theme_stylebox_override("panel", _row_style(false))
		_build.add_child(row)
		var line := UI.hbox(10)
		row.add_child(line)
		var card := ShopCard.make(id, 38.0, false)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(card)
		var texts := UI.vbox(0)
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		texts.alignment = BoxContainer.ALIGNMENT_CENTER
		texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(texts)
		texts.add_child(UI.label(ItemDB.display_name(id), 15, UITheme.TEXT, true))
		var about := UI.label(_in_short(id, _champion.level), 12, UITheme.TEXT_DIM)
		about.clip_text = true
		about.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		texts.add_child(about)
		var price := UI.label("", 15, GameConst.COLOR_GOLD, true)
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(price)
		row.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if click and click.pressed:
				select(id)
				if click.double_click or click.button_index == MOUSE_BUTTON_RIGHT:
					_buy(id))
		_rows.append({"id": id, "row": row, "card": card, "price": price, "about": about, "level": _champion.level})
	_others.clear()
	var also := UI.hbox(5)
	_build.add_child(also)
	var heading := UI.label("ALSO GOOD", 9, Color(0.72, 0.62, 0.42), true)
	heading.custom_minimum_size.x = 56.0
	heading.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	also.add_child(heading)
	for id: String in _champion.data.more_items:
		var card := ShopCard.make(id, 38.0)
		card.picked.connect(func() -> void: select(id))
		card.bought.connect(func() -> void: _buy(id))
		card.pointed.connect(func(inside: bool) -> void:
			_pointed = id if inside else ""
			_show_details())
		also.add_child(card)
		_others.append(card)


static func _in_short(id: String, level: int) -> String:
	var rule: String = Wording.plain(ItemDB.text(id, level))
	if rule != "":
		return rule
	var numbers: PackedStringArray = []
	var stats: Dictionary = ItemDB.get_item(id).get("stats", {})
	for key: String in stats:
		numbers.append(ItemDB.format_stat(key, float(stats[key])))
	return ", ".join(numbers)


static func _row_style(chosen: bool) -> StyleBoxFlat:
	var style := UITheme.panel_style(Color(0.16, 0.14, 0.09, 0.9) if chosen else Color(0.05, 0.065, 0.10, 0.75), Color(0.95, 0.78, 0.4, 0.9) if chosen else Color(0.24, 0.27, 0.34, 0.8), 5)
	style.set_content_margin_all(3)
	style.content_margin_right = 12
	style.shadow_size = 0
	return style


func _bag_row() -> Control:
	var row := UI.hbox(5)
	for i: int in range(GameConst.INVENTORY_SIZE):
		var slot := ShopCard.make("", 42.0, false)
		slot.place = i
		slot.swapped.connect(func(from: int) -> void:
			_bag_pick = -1
			if Game.current:
				Game.current.cmd_move_item.rpc_id(1, from, i)
				_wait = 0.12)
		slot.picked.connect(func() -> void: _pick_from_bag(i))
		slot.pointed.connect(func(inside: bool) -> void:
			_pointed = slot.item if inside else ""
			_show_details())
		row.add_child(slot)
		_bag.append(slot)
	_sell = UI.button("Sell", _sell_picked, 92.0)
	_sell.add_theme_font_size_override("font_size", 14)
	_sell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_sell)
	_undo = UI.button("Undo", undo, 74.0)
	_undo.tooltip_text = "Takes back the last thing you bought or sold, for the whole price (Ctrl+Z).\nUntil you leave the base, use an item or fight."
	_undo.add_theme_font_size_override("font_size", 14)
	_undo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_undo)
	row.add_child(UI.spacer())
	_quick = ForgedButton.make("BUY FOR ME", _buy_for_me, Vector2(206.0, 44.0), 15, true, "the next things of your build")
	row.add_child(_quick)
	return row


func _details() -> Control:
	var side := UI.vbox(6)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := UI.hbox(12)
	side.add_child(top)
	_icon = ShopCard.make("", 60.0, false)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_icon)
	var names := UI.vbox(0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(names)
	_name = UI.label("", 18, UITheme.ACCENT, true)
	names.add_child(_name)
	_kind = UI.label("", 12, UITheme.TEXT_DIM)
	names.add_child(_kind)
	_stats = UI.rich("", false)
	_stats.add_theme_font_size_override("normal_font_size", 14)
	_stats.add_theme_font_size_override("bold_font_size", 14)
	_stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_stats)
	_parts_title = UI.label("Made of", 11, Color(0.72, 0.62, 0.42), true)
	side.add_child(_parts_title)
	_parts = UI.hbox(12)
	_parts.custom_minimum_size.y = 68.0
	side.add_child(_parts)
	_uses_title = UI.label("Becomes", 11, Color(0.72, 0.62, 0.42), true)
	side.add_child(_uses_title)
	_uses = UI.hbox(4)
	_uses.custom_minimum_size.y = 30.0
	side.add_child(_uses)
	_notice = UI.label("", 12, Color(1.0, 0.50, 0.42))
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_notice)
	_action = ForgedButton.make("BUY", func() -> void: _buy(selected), Vector2(0.0, 44.0), 18, true)
	side.add_child(_action)
	return side


# --- What the player does ---------------------------------------------------------------------------

func open(champion: Champion) -> void:
	_champion = champion
	_wait = 0.0
	_shown = "?"
	visible = true
	if _build_of != champion.champion_id:
		_fill_build()
		selected = ""
	var goal: String = ItemDB.next_goal(champion.data.bot_item_build, champion.items)
	if selected.is_empty() or champion.items.has(selected):
		select(goal if goal != "" else "long_sword")
	refresh()


func select(id: String) -> void:
	_search.release_focus()  # From here on the keys belong to the shop again, Ctrl+Z too.
	selected = id
	_bag_pick = -1
	refresh()


func _show_tab(tab: String) -> void:
	_tab = tab
	for key: String in _tab_buttons:
		(_tab_buttons[key] as Button).set_pressed_no_signal(key == tab)
	_build.visible = tab == "build"
	_shelf.visible = tab != "build"
	if tab == "build" and _search:
		_search.text = ""
	refresh()


func _pick_from_bag(index: int) -> void:
	_search.release_focus()
	if _champion != null and index < _champion.items.size() and _champion.items[index] != "":
		selected = _champion.items[index]
		_bag_pick = index
		refresh()


func _sell_picked() -> void:
	if Game.current and _bag_pick >= 0:
		Game.current.cmd_sell.rpc_id(1, _bag_pick)
		_bag_pick = -1
		_wait = 0.12


func undo() -> void:
	if Game.current:
		Game.current.cmd_undo.rpc_id(1)
		_bag_pick = -1
		_wait = 0.12


func _buy(id: String) -> void:
	_search.release_focus()
	if Game.current and not id.is_empty():
		Game.current.cmd_buy.rpc_id(1, id)
		_wait = 0.12


func _buy_for_me() -> void:
	if Game.current == null or _champion == null:
		return
	for step: Variant in ItemDB.plan(_champion.data.bot_item_build, _champion.items, _champion.gold):
		if step is int:
			Game.current.cmd_sell.rpc_id(1, step)
		else:
			Game.current.cmd_buy.rpc_id(1, step)
	_wait = 0.12


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or not is_visible_in_tree():
		return
	if key.keycode == KEY_ESCAPE and _search.has_focus():
		_search.release_focus()
		get_viewport().set_input_as_handled()
	elif key.physical_keycode == KEY_Z and key.ctrl_pressed and not key.echo and get_viewport().gui_get_focus_owner() == null:
		undo()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		return
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.25
		refresh()


# --- What the player sees -----------------------------------------------------------------------------

func refresh() -> void:
	if _champion == null or not is_instance_valid(_champion):
		return
	var bag: PackedStringArray = _champion.items
	var gold: int = _champion.gold
	var may_shop: bool = _champion.can_shop()
	_gold.text = str(gold)
	var needed: Array = ItemDB.missing_parts(selected, bag) if selected != "" else []
	var words: String = _search.text.strip_edges().to_lower()
	for id: String in _cards:
		var card: ShopCard = _cards[id]
		var price: int = ItemDB.price(id, bag)
		var fits: bool = (_tab in ["all", "build"] or ItemDB.is_for(id, _tab)) and (words == "" or _matches(id, words))
		card.modulate.a = 1.0 if fits else 0.13
		card.show_state(price, gold >= price and ItemDB.refusal(id, bag) == "", bag.has(id), id == selected, needed.has(id))
	for row: Dictionary in _rows:
		var id: String = row["id"]
		var price: int = ItemDB.price(id, bag)
		var has: bool = bag.has(id)
		(row["card"] as ShopCard).show_state(price, gold >= price, has, false, false)
		if row["level"] != _champion.level:  # Many numbers grow with the hero.
			row["level"] = _champion.level
			(row["about"] as Label).text = _in_short(id, _champion.level)
		(row["price"] as Label).text = "" if has else str(price)
		(row["price"] as Label).add_theme_color_override("font_color", GameConst.COLOR_GOLD if gold >= price else Color(0.66, 0.58, 0.48))
		(row["row"] as PanelContainer).add_theme_stylebox_override("panel", _row_style(id == selected and _bag_pick < 0))
		(row["row"] as PanelContainer).modulate.a = 0.62 if has else 1.0
	for card: ShopCard in _others:
		var price: int = ItemDB.price(card.item, bag)
		card.show_state(price, gold >= price and ItemDB.refusal(card.item, bag) == "", bag.has(card.item), card.item == selected and _bag_pick < 0, false)
	for i: int in range(_bag.size()):
		var id: String = bag[i] if i < bag.size() else ""
		if _bag[i].item != id:
			_bag[i].show_item(id)
		_bag[i].show_state(0, false, false, i == _bag_pick, false)
	_undo.disabled = _champion.undo_steps == 0 or not may_shop
	_sell.text = "Sell  +%d" % ItemDB.sale_price(selected) if _bag_pick >= 0 else "Sell"
	_sell.disabled = _bag_pick < 0 or not may_shop
	_quick.disabled = not may_shop or ItemDB.plan(_champion.data.bot_item_build, bag, gold).is_empty()
	var reason: String = ItemDB.refusal(selected, bag) if selected != "" else ""
	_notice.text = "You can buy in your base or while you are down" if not may_shop else \
			String({"inventory_full": "Your bag is full", "already_owned": "You already have one", "one_pair": "One pair of boots is enough"}.get(reason, ""))
	_action.text = "BUY   %d" % ItemDB.price(selected, bag)
	_action.disabled = selected == "" or not may_shop or reason != "" or gold < ItemDB.price(selected, bag)
	_show_details()


static func _matches(id: String, words: String) -> bool:
	if ItemDB.display_name(id).to_lower().contains(words) or Wording.plain(ItemDB.text(id)).to_lower().contains(words):
		return true
	for key: String in ItemDB.get_item(id).get("stats", {}):
		if String(ItemDB.STAT_LABELS.get(key, key)).to_lower().contains(words):
			return true
	return false


## The item under the mouse, or else the chosen one.
func _show_details() -> void:
	var id: String = _pointed if _pointed != "" else selected
	if id == "" or _champion == null:
		return
	var bag: PackedStringArray = _champion.items
	if id != _shown or _shown_level != _champion.level:
		_shown = id
		_shown_level = _champion.level
		_icon.show_item(id)
		_name.text = ItemDB.display_name(id)
		_kind.text = "%s   %d gold" % [String(ItemDB.TIER_NAMES[ItemDB.tier(id)]).capitalize(), ItemDB.cost(id)]
		_stats.text = ItemDB.stats_bbcode(id, _champion.level, false)
		_fill_parts(id)
		_fill_uses(id)
	var left: Array = ItemDB.missing_parts(id, bag)
	for card: ShopCard in _parts.find_children("*", "ShopCard", true, false) + _uses.find_children("*", "ShopCard", true, false):
		card.show_state(0, _champion.gold >= ItemDB.price(card.item, bag), bag.has(card.item) and not left.has(card.item), false, false)


func _fill_parts(id: String) -> void:
	for child: Node in _parts.get_children():
		_parts.remove_child(child)
		child.queue_free()
	var parts: Array = ItemDB.parts(id)
	_parts_title.visible = not parts.is_empty()
	_parts.visible = not parts.is_empty()
	var sum: int = 0
	for part: String in parts:
		sum += ItemDB.cost(part)
		var column := UI.vbox(3)
		_parts.add_child(column)
		column.add_child(_small(part, 38.0))
		var below := UI.hbox(3)
		column.add_child(below)
		for piece: String in ItemDB.parts(part):
			below.add_child(_small(piece, 24.0))
	if not parts.is_empty():
		var fee := UI.label("+ %d" % (ItemDB.cost(id) - sum), 14, GameConst.COLOR_GOLD, true)
		fee.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		fee.custom_minimum_size.y = 38.0
		fee.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_parts.add_child(fee)


func _fill_uses(id: String) -> void:
	for child: Node in _uses.get_children():
		_uses.remove_child(child)
		child.queue_free()
	var uses: Array = ItemDB.builds_into(id)
	_uses_title.visible = not uses.is_empty()
	_uses.visible = not uses.is_empty()
	for i: int in range(mini(uses.size(), 9)):
		_uses.add_child(_small(uses[i], 30.0))


func _small(id: String, side: float) -> ShopCard:
	var card := ShopCard.make(id, side, false)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.tooltip_text = ItemDB.stats_bbcode(id, _champion.level)
	card.picked.connect(func() -> void: select(id))
	card.bought.connect(func() -> void: _buy(id))
	return card
