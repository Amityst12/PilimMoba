class_name ShopPanel
extends Control
## The shop: item cards on the left, details and the bag of the champion on the right.

const CARD := Vector2(100.0, 96.0)

var selected: String = ""
var _champion: Champion
var _cards: Dictionary = {}
var _notice: Label
var _gold: Label
var _icon: TextureRect
var _name: Label
var _stats: RichTextLabel
var _action: Button
var _bag: Array[AbilitySlot] = []
var _bag_pick: int = -1
var _wait: float = 0.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	offset_left = -372.0
	offset_right = 372.0
	offset_top = -304.0
	offset_bottom = 176.0
	visible = false
	var plate := UI.full_rect(ForgedPanel.make(18, 18.0, 0.9)) as ForgedPanel
	add_child(plate)
	var page := UI.vbox(8)
	plate.add_child(page)
	var head := UI.hbox(10)
	page.add_child(head)
	head.add_child(UI.gild(UI.title("SHOP", 28), 38.0))
	_notice = UI.label("", 13, UITheme.TEXT_DIM)
	_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(_notice)
	head.add_child(UI.texture_rect(ItemDB.icon("gold"), Vector2(26, 26)))
	_gold = UI.label("0", 20, GameConst.COLOR_GOLD, true)
	head.add_child(_gold)
	var close := UI.button("", func() -> void: visible = false, 34)
	close.custom_minimum_size.y = 32
	close.add_child(UI.full_rect(Glyph.make("close", 16, UITheme.TEXT)))
	head.add_child(close)
	page.add_child(HSeparator.new())
	var body := UI.hbox(18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	var shelf := UI.vbox(6)
	body.add_child(shelf)
	for section: Array in [["COMPONENTS", 0, 1000], ["LEGENDARY", 1000, 100000]]:
		shelf.add_child(UI.title(section[0], 13, Color(0.72, 0.62, 0.42)))
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 6)
		grid.add_theme_constant_override("v_separation", 6)
		shelf.add_child(grid)
		for id: String in ItemDB.SHOP_ORDER:
			if ItemDB.cost(id) >= int(section[1]) and ItemDB.cost(id) < int(section[2]):
				grid.add_child(_card(id))
	body.add_child(VSeparator.new())
	body.add_child(_details())


func _card(id: String) -> Button:
	var card := UI.button("", func() -> void: select(id))
	card.custom_minimum_size = CARD
	card.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.pressed and click.double_click and click.button_index == MOUSE_BUTTON_LEFT:
			_buy(id)
	)
	var box := UI.full_rect(UI.vbox(0)) as VBoxContainer
	box.offset_top = 5.0
	box.offset_bottom = -4.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var picture := UI.texture_rect(ItemDB.icon(id), Vector2(46, 46))
	box.add_child(picture)
	var title := UI.label(ItemDB.display_name(id), 11, UITheme.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	box.add_child(title)
	var price := UI.label(str(ItemDB.cost(id)), 13, GameConst.COLOR_GOLD, true)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(price)
	_cards[id] = {"button": card, "price": price, "picture": picture}
	return card


func _details() -> Control:
	var side := UI.vbox(8)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := UI.hbox(12)
	side.add_child(top)
	_icon = UI.texture_rect(null, Vector2(72, 72))
	top.add_child(_icon)
	_name = UI.label("Choose an item", 18, UITheme.ACCENT, true)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_name)
	_stats = UI.rich("")
	_stats.add_theme_font_size_override("normal_font_size", 17)
	_stats.custom_minimum_size.y = 96
	_stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(_stats)
	_action = UI.button("BUY", _act, 0)
	_action.custom_minimum_size.y = 42
	_action.add_theme_font_size_override("font_size", 17)
	_action.disabled = true
	side.add_child(_action)
	side.add_child(UI.label("Your bag (choose an item to sell it)", 12, UITheme.TEXT_DIM))
	var row := UI.hbox(5)
	side.add_child(row)
	for i: int in range(6):
		var slot := AbilitySlot.make(38.0)
		slot.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				_pick_from_bag(i)
		)
		row.add_child(slot)
		_bag.append(slot)
	return side


func open(champion: Champion) -> void:
	_champion = champion
	_wait = 0.0
	visible = true
	if selected.is_empty():
		select("long_sword")
	refresh()


func select(id: String) -> void:
	selected = id
	_bag_pick = -1
	refresh()


func _pick_from_bag(index: int) -> void:
	if _champion != null and index < _champion.items.size() and not _champion.items[index].is_empty():
		selected = _champion.items[index]
		_bag_pick = index
		refresh()


func _act() -> void:
	if _bag_pick >= 0:
		if Game.current:
			Game.current.cmd_sell.rpc_id(1, _bag_pick)
		_bag_pick = -1
		_wait = 0.15
	else:
		_buy(selected)


func _buy(id: String) -> void:
	if Game.current and not id.is_empty():
		Game.current.cmd_buy.rpc_id(1, id)
		_wait = 0.15


func _process(delta: float) -> void:
	if not visible:
		return
	for slot: AbilitySlot in _bag:
		slot.show_state(0.0, true, true, false, false, delta)
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.25
		refresh()


func refresh() -> void:
	if _champion == null or not is_instance_valid(_champion):
		return
	var may_shop: bool = _champion.can_shop()
	_gold.text = str(_champion.gold)
	_notice.text = "" if may_shop else "You can buy while you are dead or before you leave the fountain"
	_notice.add_theme_color_override("font_color", Color(1.0, 0.50, 0.42))
	for id: String in _cards:
		var card: Dictionary = _cards[id]
		var rich_enough: bool = _champion.gold >= ItemDB.cost(id)
		(card["price"] as Label).add_theme_color_override("font_color", GameConst.COLOR_GOLD if rich_enough else Color(0.85, 0.36, 0.32))
		(card["picture"] as TextureRect).modulate = Color.WHITE if rich_enough else Color(0.55, 0.58, 0.66)
		var chosen: bool = id == selected and _bag_pick < 0
		(card["button"] as Button).self_modulate = Color(2.1, 1.75, 1.2) if chosen else Color.WHITE
	for i: int in range(_bag.size()):
		var id: String = _champion.items[i] if i < _champion.items.size() else ""
		if id.is_empty():
			_bag[i].show_icon(HUD.empty_slot(), UITheme.ICE, "")
		else:
			_bag[i].show_icon(ItemDB.icon(id), UITheme.ACCENT, ItemDB.stats_bbcode(id))
	if selected.is_empty():
		return
	_icon.texture = ItemDB.icon(selected)
	_name.text = ItemDB.display_name(selected)
	var lines: PackedStringArray = []
	var stats: Dictionary = ItemDB.get_item(selected).get("stats", {})
	for key: String in stats:
		lines.append("[color=#c4ecb0]%s[/color]" % ItemDB.format_stat(key, float(stats[key])))
	_stats.text = "\n".join(lines)
	if _bag_pick >= 0:
		_action.text = "SELL   +%d" % int(float(ItemDB.cost(selected)) * GameConst.SELL_RATIO)
		_action.disabled = not may_shop
	else:
		var full: bool = _champion.items.size() >= 6 and not _champion.items.has("")
		_action.text = "BAG IS FULL" if full else "BUY   %d" % ItemDB.cost(selected)
		_action.disabled = full or not may_shop or _champion.gold < ItemDB.cost(selected)
