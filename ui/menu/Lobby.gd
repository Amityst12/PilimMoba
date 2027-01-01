class_name Lobby
extends Node3D
## Champion select. The chosen champion stands in the snow in the middle; the teams are at the sides,
## the champions and the start button at the bottom. Everybody but the one who starts the match says when they are ready.

const SHADE: Shader = preload("res://assets/shaders/ui_shade.gdshader")
const SLOT := Vector2(244.0, 66.0)
const READY_TINT := Color(0.50, 0.95, 0.60)
const RANDOM := StringName(NetworkManager.RANDOM)
const DICE: Texture2D = preload("res://assets/icons/ui/reroll.png")

@onready var _ui: CanvasLayer = $UI

var _painting: LivingPainting
var _figure: HeroStage                 # The hero as he looks in the match, beside the stones for his looks.
var _figure_shows: String = ""
var _figure_tween: Tween
var _root: Control
var _rows: Dictionary = {}            # team -> VBoxContainer
var _counts: Dictionary = {}          # team -> Label
var _join_buttons: Dictionary = {}    # team -> ForgedButton
var _start_button: ForgedButton       # Starts the match, or says that this player is ready.
var _ready_label: Label
var _could_start: bool = true
var _status_label: Label
var _chat_log: RichTextLabel
var _chat_input: LineEdit
var _search_input: LineEdit
var _cards: Dictionary = {}           # champion id -> Button
var _frames: Dictionary = {}          # champion id -> AbilitySlot
var _chips: Dictionary = {}           # role -> Button
var _selected_preview_id: StringName = &""
var _current_role_filter: String = "ALL"
var _card_side: float = 74.0  ## A hero in the strip; the more heroes, the smaller.
var _name: Label
var _title: Label
var _kit_row: HBoxContainer
var _kit_slots: Array[AbilitySlot] = []
var _kit_title: Label
var _kit_text: Label
var _spell_slots: Array[AbilitySlot] = []
var _spell_book: ForgedPanel
var _spell_marks: Dictionary = {}     # spell id -> AbilitySlot in the book
var _spell_text: RichTextLabel
var _spell_index: int = 0
var _looks: LookPicker
var _mine_before: String = ""
var _crest: MasteryCrest
var _mode_chips: Dictionary = {}      # mode id -> ForgedButton
var _mix: ForgedButton
var _delay_labels: Dictionary = {}    # player id -> Label
var _delay_wait: float = 0.0


func _ready() -> void:
	get_tree().paused = false
	_build_ui()
	UI.fade_in(self, 0.6)
	NetworkManager.lobby_changed.connect(_refresh)
	NetworkManager.chat_received.connect(_on_chat)
	NetworkManager.status_changed.connect(_on_status)
	_refresh()
	if NetworkManager.launch_options.has("autostart"):
		get_tree().create_timer(0.4).timeout.connect(func() -> void:
			if NetworkManager.is_host():
				NetworkManager.start_match()
		)


func _process(delta: float) -> void:
	_delay_wait -= delta
	if _delay_wait <= 0.0:
		_delay_wait = 1.0
		_show_delays()
	var mine := StringName(NetworkManager.local_player().get("champion", ""))
	for id: StringName in _frames:
		(_frames[id] as AbilitySlot).show_state(0.0, true, true, id == mine, false, delta)
	for slot: AbilitySlot in _kit_slots:
		slot.show_state(0.0, true, true, false, false, delta)
	for i: int in range(_spell_slots.size()):
		_spell_slots[i].show_state(0.0, true, true, _spell_book.visible and _spell_index == i, false, delta)
	if _spell_book.visible:
		for id: String in _spell_marks:
			(_spell_marks[id] as AbilitySlot).show_state(0.0, true, true, Settings.last_spells.has(id), false, delta)


# --- Construction -----------------------------------------------------------------------------

func _place(control: Control, rect: Rect2, parent: Control = null) -> Control:
	control.position = rect.position
	control.size = rect.size
	(parent if parent else _root).add_child(control)
	return control


func _build_ui() -> void:
	_root = UI.full_rect(Control.new())
	_root.theme = UITheme.shared()
	_root.clip_contents = true
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_root)
	if not Fx.is_headless():
		_painting = LivingPainting.new()
		_root.add_child(_painting)
	var shade := UI.full_rect(ColorRect.new()) as ColorRect
	var look := ShaderMaterial.new()
	look.shader = SHADE
	look.set_shader_parameter("mirror", 1.0)
	look.set_shader_parameter("reach", 0.36)
	look.set_shader_parameter("vignette", 0.6)
	look.set_shader_parameter("below", 0.72)
	shade.material = look
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)

	_build_header()
	_build_team(GameConst.TEAM_BLUE, 16.0)
	_build_team(GameConst.TEAM_RED, 1280.0 - 16.0 - SLOT.x)
	_build_chat()
	_build_kit()
	_build_center()


func _build_header() -> void:
	_place(ForgedButton.make("LEAVE", _on_leave, Vector2(92.0, 32.0), 13), Rect2(16.0, 12.0, 92.0, 32.0))
	var heading := UI.outlined(UI.gild(UI.title("CHOOSE YOUR CHAMPION", 22), 34.0), 6)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(heading, Rect2(340.0, 10.0, 600.0, 34.0))
	_ready_label = UI.outlined(UI.label("", 15, UITheme.TEXT, true), 6)
	_ready_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ready_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_place(_ready_label, Rect2(290.0, 50.0, 700.0, 24.0))
	var mode: String = "PRACTICE"
	if NetworkManager.mode == NetworkManager.Mode.HOST:
		mode = "YOU HOST   PORT %d" % NetworkManager.host_port
	elif NetworkManager.mode == NetworkManager.Mode.CLIENT:
		mode = "CONNECTED"
	var info := UI.outlined(UI.title(mode, 14, UITheme.ICE), 5)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_place(info, Rect2(1074.0, 12.0, 190.0, 32.0))
	_mix = ForgedButton.make("MIX TEAMS", func() -> void: NetworkManager.request_mix(), Vector2(108.0, 32.0), 11)
	_mix.tooltip_text = "Draws new teams. Both get as many people."
	_place(_mix, Rect2(836.0, 12.0, 108.0, 32.0))
	if NetworkManager.mode != NetworkManager.Mode.OFFLINE:
		var invite := ForgedButton.make("INVITE", _on_invite, Vector2(108.0, 32.0), 11)
		invite.tooltip_text = "Copies a message for your friends: where to get the game, how to start it and where to join."
		_place(invite, Rect2(950.0, 12.0, 108.0, 32.0))


func _build_team(team: int, x: float) -> void:
	var tint: Color = GameConst.team_color(team)
	var heading := UI.outlined(UI.title("BLUE TEAM" if team == GameConst.TEAM_BLUE else "RED TEAM", 18, tint.lightened(0.35)), 5)
	_place(heading, Rect2(x + 2.0, 54.0, 170.0, 26.0))
	var count := UI.outlined(UI.label("0/5", 14, UITheme.TEXT, true), 4)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(count, Rect2(x + SLOT.x - 62.0, 58.0, 60.0, 20.0))
	_counts[team] = count
	var rows := UI.vbox(5)
	_place(rows, Rect2(x, 84.0, SLOT.x, SLOT.y * 5.0 + 20.0))
	_rows[team] = rows
	var join := ForgedButton.make("JOIN THIS TEAM", func() -> void: NetworkManager.request_team(team), Vector2(SLOT.x, 30.0), 13)
	_place(join, Rect2(x, 440.0, SLOT.x, 30.0))
	_join_buttons[team] = join


func _build_chat() -> void:
	var plate := ForgedPanel.make(10, 12.0, 0.4)
	_place(plate, Rect2(16.0, 486.0, SLOT.x, 220.0))
	var box := UI.vbox(5)
	plate.add_child(box)
	box.add_child(UI.title("CHAT", 13, UITheme.GOLD))
	_chat_log = RichTextLabel.new()
	_chat_log.bbcode_enabled = true
	_chat_log.scroll_following = true
	_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_chat_log.focus_mode = Control.FOCUS_NONE
	_chat_log.add_theme_font_size_override("normal_font_size", 13)
	_chat_log.add_theme_font_size_override("bold_font_size", 13)
	box.add_child(_chat_log)
	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = "Write to everyone"
	_chat_input.add_theme_font_size_override("font_size", 13)
	_chat_input.text_submitted.connect(_on_send_chat)
	_chat_input.keep_editing_on_text_submit = true  # The next line follows without the mouse.
	_chat_input.editing_toggled.connect(func(on: bool) -> void:
		if not on and _chat_input.has_focus():
			_chat_input.release_focus())  # Escape leads out of the line at the first press.
	box.add_child(_chat_input)


func _build_kit() -> void:
	var plate := ForgedPanel.make(12, 12.0, 0.4)
	_place(plate, Rect2(1280.0 - 16.0 - SLOT.x, 486.0, SLOT.x, 220.0))
	var box := UI.vbox(7)
	plate.add_child(box)
	_kit_row = UI.hbox(8)
	box.add_child(_kit_row)
	_kit_title = UI.label("", 15, UITheme.ACCENT, true)
	box.add_child(_kit_title)
	_kit_text = UI.label("", 13)
	_kit_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_kit_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_kit_text.clip_text = true
	box.add_child(_kit_text)


func _build_center() -> void:
	_name = UI.outlined(UI.gild(UI.title("", 50), 68.0), 10)
	_title = UI.outlined(UI.title("", 15, Color(0.88, 0.95, 1.0)), 6)
	for spec: Array in [[_name, Rect2(290.0, 438.0, 700.0, 68.0)], [_title, Rect2(290.0, 498.0, 700.0, 22.0)]]:
		(spec[0] as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(spec[0], spec[1])

	_looks = LookPicker.new()
	_looks.chosen.connect(_take_look)
	_looks.pointed.connect(_show_figure)
	_place(_looks, Rect2(Vector2(828.0, 446.0), _looks.size))
	if not Fx.is_headless():
		_figure = HeroStage.new()
		_figure.modulate.a = 0.0
		_place(_figure, Rect2(790.0, 206.0, 222.0, 242.0))
	_crest = MasteryCrest.make(0, 58.0, 0.0)
	_place(_crest, Rect2(402.0, 446.0, 58.0, 58.0))

	# Role filter and search.
	var tools := UI.hbox(4)
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	_place(tools, Rect2(290.0, 525.0, 700.0, 26.0))
	for role: String in ["ALL", "FIGHTER", "ASSASSIN", "TANK", "MAGE", "MARKSMAN", "SUPPORT"]:
		var chip := UI.button(role, func() -> void:
			_current_role_filter = role
			_filter_grid()
		)
		chip.flat = true
		chip.focus_mode = Control.FOCUS_NONE
		chip.add_theme_font_size_override("font_size", 13)
		chip.add_theme_color_override("font_outline_color", Color(0.0, 0.01, 0.03, 0.9))
		chip.add_theme_constant_override("outline_size", 5)
		tools.add_child(chip)
		_chips[role] = chip
	_search_input = LineEdit.new()
	_search_input.placeholder_text = "Search"
	_search_input.custom_minimum_size = Vector2(120.0, 24.0)
	_search_input.add_theme_font_size_override("font_size", 13)
	for state: String in ["normal", "focus"]:
		var style := UITheme.panel_style(Color(0.015, 0.025, 0.055, 0.75), UITheme.BORDER_DIM, 3)
		style.set_content_margin_all(3.0)
		style.content_margin_left = 9.0
		style.shadow_size = 0
		_search_input.add_theme_stylebox_override(state, style)
	_search_input.text_changed.connect(func(_text: String) -> void: _filter_grid())
	tools.add_child(_search_input)

	var heroes: int = ChampionDB.IDS.size() + 1  # And the dice.
	_card_side = minf(74.0, floorf((740.0 - 2.0 * (heroes - 1)) / heroes))
	var strip := UI.hbox(clampi(int((740.0 - _card_side * heroes) / (heroes - 1)), 2, 10))
	strip.alignment = BoxContainer.ALIGNMENT_CENTER
	_place(strip, Rect2(270.0, 556.0, 740.0, 92.0))
	strip.add_child(_build_champ_card(null))
	for id: StringName in ChampionDB.IDS:
		var data: ChampionData = ChampionDB.get_champion(id)
		if data:
			strip.add_child(_build_champ_card(data))

	_start_button = ForgedButton.make("READY", _on_start_pressed, Vector2(300.0, 52.0), 22, true)
	_place(_start_button, Rect2(490.0, 657.0, 300.0, 52.0))
	_build_spells()
	_build_modes()
	_status_label = UI.outlined(UI.label("", 13, UITheme.TEXT, true), 5)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_status_label, Rect2(290.0, 76.0, 700.0, 20.0))
	_filter_grid()


## The two hero spells beside the start button, and the book in which they are chosen.
func _build_spells() -> void:
	for i: int in range(2):
		var slot := AbilitySlot.make(44.0, Keys.label(HUD.SPELL_KEYS[i]))
		slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slot.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				Sfx.play("click", -6.0)
				_spell_book.visible = not (_spell_book.visible and _spell_index == i)
				_spell_index = i
				_show_spell(Settings.last_spells[i])
		)
		_place(slot, Rect2(921.0 + 49.0 * i, 661.0, 44.0, 44.0))
		_spell_slots.append(slot)
	_spell_book = ForgedPanel.make(12, 12.0, 0.4)
	_spell_book.visible = false
	_spell_book.z_index = 5
	_place(_spell_book, Rect2(560.0, 478.0, 452.0, 172.0))
	var page := UI.vbox(9)
	_spell_book.add_child(page)
	var shelf := UI.hbox(6)
	page.add_child(shelf)
	for id: String in SpellDB.SPELLS:
		var mark := AbilitySlot.make(47.0)
		mark.show_icon(SpellDB.icon(id), SpellDB.color(id), "")
		mark.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mark.mouse_entered.connect(func() -> void:
			_show_spell(id)
			Sfx.play("hover", -18.0)
		)
		mark.gui_input.connect(func(event: InputEvent) -> void:
			var click := event as InputEventMouseButton
			if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
				_take_spell(id)
		)
		shelf.add_child(mark)
		_spell_marks[id] = mark
	_spell_text = UI.rich("")
	_spell_text.add_theme_font_size_override("normal_font_size", 14)
	page.add_child(_spell_text)


func _show_spell(id: String) -> void:
	_spell_text.text = SpellDB.describe(id, 1)


## Taking the spell of the other key swaps the two.
func _take_spell(id: String) -> void:
	var spells: PackedStringArray = Settings.last_spells.duplicate()
	var other: int = 1 - _spell_index
	if spells[other] == id:
		spells[other] = spells[_spell_index]
	spells[_spell_index] = id
	NetworkManager.request_spells(spells)
	Sfx.play("buy", -8.0)
	_spell_book.visible = false
	_refresh_choices()


func _build_modes() -> void:
	var row := UI.hbox(6)
	_place(row, Rect2(118.0, 12.0, 342.0, 32.0))
	for id: String in GameConst.MODES:
		var chip := ForgedButton.make("    " + id.to_upper(), func() -> void: NetworkManager.request_mode(id), Vector2(110.0, 32.0), 10)
		chip.tooltip_text = GameConst.MODES[id]["text"]
		var picture := TextureRect.new()
		picture.texture = load("res://assets/icons/ui/%s.png" % id) as Texture2D
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.position = Vector2(6.0, 5.0)
		picture.size = Vector2(22.0, 22.0)
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.add_child(picture)
		row.add_child(chip)
		_mode_chips[id] = chip


func _on_invite() -> void:
	var port: int = NetworkManager.host_port if NetworkManager.mode == NetworkManager.Mode.HOST else Settings.port
	if ServerPanel.copy_invitation(port):
		_on_chat("", -1, "The invitation is copied. Paste it in your group.")


## How good the connection of each player is.
func _show_delays() -> void:
	for id: int in _delay_labels:
		var text: Variant = _delay_labels[id]
		var delay: int = NetworkManager.delay(id)
		if is_instance_valid(text):
			(text as Label).text = "%d ms" % delay if delay > 0 else ""
			(text as Label).add_theme_color_override("font_color", UI.delay_tint(delay))


func _refresh_choices() -> void:
	_mix.visible = NetworkManager.leads() and NetworkManager.players.size() > 2
	for i: int in range(_spell_slots.size()):
		var id: String = Settings.last_spells[i]
		_spell_slots[i].show_icon(SpellDB.icon(id), SpellDB.color(id), SpellDB.describe(id, 1))
	for id: String in _mode_chips:
		var chip := _mode_chips[id] as ForgedButton
		chip.set_strong(id == NetworkManager.match_mode)
		chip.visible = NetworkManager.leads() or id == NetworkManager.match_mode
		chip.disabled = not NetworkManager.leads() and id != NetworkManager.match_mode


## Without a hero it is the card with the dice.
func _build_champ_card(data: ChampionData) -> Button:
	var id: StringName = data.id if data else RANDOM
	var card := Button.new()
	card.flat = true
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = Vector2(_card_side, 92.0)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed"]:
		card.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var frame := AbilitySlot.make(_card_side)
	frame.show_icon(data.portrait if data else DICE, data.color if data else UITheme.GOLD, "")
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(frame)
	var caption := UI.outlined(UI.label(data.display_name if data else "Random", 13, UITheme.TEXT if data else UITheme.ACCENT, true), 5)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.position = Vector2(0.0, 75.0)
	caption.size = Vector2(_card_side, 18.0)
	card.add_child(caption)
	card.pivot_offset = Vector2(_card_side * 0.5, _card_side)
	card.mouse_entered.connect(func() -> void:
		Sfx.play("hover", -14.0, 0.02)
		card.create_tween().tween_property(card, "scale", Vector2.ONE * 1.10, 0.12).set_ease(Tween.EASE_OUT)
	)
	card.mouse_exited.connect(func() -> void:
		card.create_tween().tween_property(card, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT)
	)
	card.pressed.connect(func() -> void:
		NetworkManager.request_champion(String(id))
		_select_preview(id)
		Sfx.play("click", -6.0)
	)
	_cards[id] = card
	_frames[id] = frame
	return card


# --- The champion on show ---------------------------------------------------------------------

func _select_preview(champion_id: StringName) -> void:
	_selected_preview_id = champion_id
	var by_chance: bool = champion_id == RANDOM
	_looks.visible = not by_chance
	_crest.visible = not by_chance
	if by_chance:
		_show_chance()
		return
	var data: ChampionData = ChampionDB.get_champion(champion_id)
	if data == null:
		return
	if _painting:
		_painting.show_painting(String(champion_id))
	_looks.show_hero(String(champion_id), Settings.look_of(champion_id))
	_show_figure(Settings.look_of(champion_id))
	var known: int = Profile.points(String(champion_id))
	var rank: int = Profile.level_of(known)
	_crest.show_level(rank, Profile.way(known))
	_crest.tooltip_text = "%s: mastery %d, %s\n%s" % [data.display_name, rank, Profile.RANKS[rank],
			"%d of %d points to the next level" % [known, Profile.STEPS[rank]] if rank < Profile.STEPS.size() else "%d points, the highest level" % known]
	_show_name(data.display_name, "%s   -   %s   -   %s" % [data.title, data.role, ["Easy to play", "Medium", "Hard to play"][clampi(data.difficulty - 1, 0, 2)]])
	_clear_kit()
	if data.passive:
		_add_kit_slot("P", data.passive.icon, UITheme.ICE, data.passive.display_name, data.passive.description)
	for i: int in range(data.abilities.size()):
		var ability: AbilityData = data.abilities[i]
		if ability:
			_add_kit_slot(Keys.label("ability_" + "qwer"[i]), ability.icon, ability.color, ability.display_name, ability.description)
	if data.passive:
		_show_ability_desc("Passive   %s" % data.passive.display_name, data.passive.description, UITheme.ICE)


## No hero yet: the match brings one.
func _show_chance() -> void:
	if _figure_tween:
		_figure_tween.kill()
	if _figure:
		_figure.modulate.a = 0.0
	if _painting:
		_painting.show_painting("team")
	_show_name("Random", "You get your hero when the match starts")
	_clear_kit()
	_show_ability_desc("Random hero", "One of the heroes that nobody else has taken, in the look you like on him. Nobody knows who it is before the match starts.", UITheme.GOLD)


func _show_name(who: String, what: String) -> void:
	_name.text = who.to_upper()
	_title.text = what
	_name.pivot_offset = _name.size * 0.5
	_name.scale = Vector2.ONE * 1.18
	_name.modulate.a = 0.0
	var tween := _name.create_tween().set_parallel()
	tween.tween_property(_name, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(_name, "modulate:a", 1.0, 0.25)


func _clear_kit() -> void:
	for slot: AbilitySlot in _kit_slots:
		slot.queue_free()
	_kit_slots.clear()


func _add_kit_slot(key: String, texture: Texture2D, tint: Color, title: String, text: String) -> void:
	var slot := AbilitySlot.make(37.0, key)
	slot.show_icon(texture, tint, "")
	slot.mouse_entered.connect(func() -> void:
		_show_ability_desc("%s   %s" % ["Passive" if key == "P" else key, title], text, tint)
		Sfx.play("hover", -18.0)
	)
	_kit_row.add_child(slot)
	_kit_slots.append(slot)


func _show_ability_desc(title: String, text: String, tint: Color) -> void:
	_kit_title.text = title
	_kit_title.add_theme_color_override("font_color", tint.lightened(0.35))
	_kit_text.text = text


func _filter_grid() -> void:
	var query: String = _search_input.text.strip_edges().to_lower()
	for id: StringName in _cards:
		if id == RANDOM:
			(_cards[id] as Button).visible = query.is_empty() and _current_role_filter == "ALL"
			continue
		var data: ChampionData = ChampionDB.get_champion(id)
		(_cards[id] as Button).visible = (query.is_empty() or data.display_name.to_lower().contains(query)) \
				and (_current_role_filter == "ALL" or data.role.to_upper() == _current_role_filter)
	for role: String in _chips:
		(_chips[role] as Button).add_theme_color_override("font_color", UITheme.ACCENT if role == _current_role_filter else Color(0.80, 0.86, 0.95))


# --- Teams ------------------------------------------------------------------------------------

## The painting shows every hero in his own colours. In any other look, and while the mouse is on a stone, he stands beside it.
func _show_figure(look: int) -> void:
	if _figure == null or _selected_preview_id == RANDOM:
		return
	var shown: bool = look > 0 or _looks.is_pointed()
	var wanted: String = "%s %d" % [_selected_preview_id, look]
	if shown and wanted != _figure_shows:
		_figure_shows = wanted
		var data: ChampionData = ChampionDB.get_champion(_selected_preview_id)
		_figure.show_hero(data, data.color, look)
	if _figure_tween:
		_figure_tween.kill()
	_figure_tween = _figure.create_tween()
	_figure_tween.tween_property(_figure, "modulate:a", 1.0 if shown else 0.0, 0.15 if shown else 0.35)


func _take_look(look: int) -> void:
	Settings.looks[String(_selected_preview_id)] = look
	Settings.save_settings()
	_show_figure(look)
	if String(NetworkManager.local_player().get("champion", "")) == String(_selected_preview_id):
		NetworkManager.request_champion(String(_selected_preview_id))


func _refresh() -> void:
	_delay_labels.clear()
	for team: int in _rows:
		var rows := _rows[team] as VBoxContainer
		for child: Node in rows.get_children():
			child.queue_free()
		var members: int = 0
		for id: int in NetworkManager.players:
			var info: Dictionary = NetworkManager.players[id]
			if int(info.get("team", GameConst.TEAM_BLUE)) == team:
				rows.add_child(_build_player_row(info, team))
				members += 1
		for i: int in range(members, GameConst.MAX_TEAM_SIZE):
			rows.add_child(_build_empty_row(team))
		(_counts[team] as Label).text = "%d/%d" % [members, GameConst.MAX_TEAM_SIZE]
		(_join_buttons[team] as Control).visible = int(NetworkManager.local_player().get("team", team)) != team and members < GameConst.MAX_TEAM_SIZE

	var mine: String = String(NetworkManager.local_player().get("champion", ChampionDB.default_id()))
	if mine != NetworkManager.RANDOM and not ChampionDB.IDS.has(StringName(mine)):
		mine = String(ChampionDB.default_id())
		NetworkManager.request_champion(mine)
	if mine != _mine_before:  # On the server of somebody else the own choice arrives a moment later.
		_mine_before = mine
		_select_preview(StringName(mine))

	_refresh_choices()
	_show_delays()
	_refresh_ready()


func _is_ready() -> bool:
	return bool(NetworkManager.local_player().get("ready", false))


## The big button, and the line under the heading that says whom everybody waits for.
func _refresh_ready() -> void:
	var missing: Array[String] = NetworkManager.not_ready()
	var others: int = NetworkManager.players.values().filter(func(info: Dictionary) -> bool: return not bool(info["bot"]) and int(info["id"]) != NetworkManager.leader).size()
	if NetworkManager.leads():
		var can_start: bool = missing.is_empty()
		_start_button.text = "START THE MATCH" if can_start else "%d OF %d READY" % [others - missing.size(), others]
		_start_button.disabled = not can_start
		_start_button.set_strong(true)
		if can_start and not _could_start:
			Sfx.play("powerup", -8.0)  # The last one is ready.
		_could_start = can_start
	else:
		_start_button.text = "CANCEL READY" if _is_ready() else "READY"
		_start_button.disabled = false
		_start_button.set_strong(not _is_ready())
	_ready_label.visible = others > 0
	_ready_label.text = "Waiting for " + ", ".join(missing) if not missing.is_empty() \
			else "Everybody is ready" if NetworkManager.leads() else "Everybody is ready, %s starts the match" % NetworkManager.leader_name()
	_ready_label.add_theme_color_override("font_color", UITheme.TEXT if not missing.is_empty() else READY_TINT)


## A slot that nobody took yet. The one who leads the lobby fills it with a bot.
func _build_empty_row(team: int) -> Control:
	var row := Button.new()
	row.custom_minimum_size = SLOT
	row.focus_mode = Control.FOCUS_NONE
	row.disabled = not NetworkManager.leads()
	row.text = "+  ADD A BOT" if NetworkManager.leads() else "Waiting for a player"
	row.add_theme_font_size_override("font_size", 13)
	row.add_theme_color_override("font_color", Color(0.75, 0.83, 0.95, 0.75))
	row.add_theme_color_override("font_disabled_color", Color(0.75, 0.83, 0.95, 0.45))
	var tint: Color = GameConst.team_color(team)
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var style := UITheme.panel_style(Color(0.02, 0.035, 0.075, 0.70 if state == "hover" else 0.42), Color(tint, 0.75 if state == "hover" else 0.25), 4)
		style.shadow_size = 0
		row.add_theme_stylebox_override(state, style)
	row.pressed.connect(func() -> void:
		Sfx.play("click", -6.0)
		NetworkManager.request_add_bot(team)
	)
	return row


func _build_player_row(info: Dictionary, team: int) -> Control:
	var is_blue: bool = team == GameConst.TEAM_BLUE
	var is_local: bool = int(info["id"]) == NetworkManager.local_id()
	var is_bot: bool = bool(info.get("bot", false))
	var id := StringName(info.get("champion", ChampionDB.default_id()))
	var by_chance: bool = id == RANDOM
	var data: ChampionData = null if by_chance else ChampionDB.get_champion(id)
	var is_ready: bool = not is_bot and bool(info.get("ready", false)) and int(info["id"]) != NetworkManager.leader
	var row := ForgedPanel.make(0, 9.0, 0.0, Color(GameConst.team_color(team), 0.30))
	row.custom_minimum_size = SLOT
	row.dress("border", 1.6)
	row.dress("gold", UITheme.GOLD if is_local else GameConst.team_color(team).darkened(0.25))
	var inside := Control.new()
	inside.clip_contents = true
	inside.custom_minimum_size = SLOT
	row.add_child(inside)
	if data:
		var art := UI.splash_strip(data, Vector2(170.0, SLOT.y - 6.0), 1.75, Vector2(0.60 if is_blue else 0.40, 0.50), Vector3(0.55, 0.06, 0.0) if is_blue else Vector3(0.06, 0.55, 0.0))
		art.position = Vector2(SLOT.x - 173.0 if is_blue else 3.0, 3.0)
		inside.add_child(art)
	elif by_chance:
		var dice := UI.texture_rect(DICE, Vector2(SLOT.y - 6.0, SLOT.y - 6.0))
		dice.position = Vector2(SLOT.x - SLOT.y - 34.0 if is_blue else 40.0, 3.0)
		dice.size = Vector2(SLOT.y - 6.0, SLOT.y - 6.0)
		inside.add_child(dice)
	var align: int = HORIZONTAL_ALIGNMENT_LEFT if is_blue else HORIZONTAL_ALIGNMENT_RIGHT
	var who := UI.outlined(UI.label(String(info["name"]), 16, UITheme.ACCENT if is_local else Color.WHITE, true), 6)
	var what := UI.outlined(UI.label((data.display_name if data else "Random" if by_chance else String(id)) + ("   bot" if is_bot else ("   you" if is_local else "") + ("   leads" if int(info["id"]) == NetworkManager.leader and not NetworkManager.is_offline() else "")), 13, (data.color if data else UITheme.TEXT).lightened(0.45), true), 5)
	for spec: Array in [[who, 9.0, 24.0], [what, 34.0, 20.0]]:
		var text := spec[0] as Label
		text.horizontal_alignment = align
		text.clip_text = true
		text.position = Vector2(12.0, spec[1])
		text.size = Vector2(SLOT.x - 24.0, spec[2])
		inside.add_child(text)
	if is_ready:
		what.text += "   ready"
		what.add_theme_color_override("font_color", READY_TINT)
		row.dress("border", 2.4)
		row.dress("gold", READY_TINT)
	if not is_bot:
		var delay := UI.outlined(UI.label("", 11, UITheme.TEXT, true), 5)
		delay.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if is_blue else HORIZONTAL_ALIGNMENT_LEFT
		delay.position = Vector2(SLOT.x - 116.0 if is_blue else 38.0, 8.0)
		delay.size = Vector2(76.0, 18.0)
		inside.add_child(delay)
		_delay_labels[int(info["id"])] = delay
	if int(info.get("mastery", 0)) > 0:
		var crest := MasteryCrest.make(int(info["mastery"]), 27.0)
		crest.position = Vector2(SLOT.x - 36.0 if is_blue else 7.0, 4.0)
		crest.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inside.add_child(crest)
	if NetworkManager.leads() and not is_local:
		# Small tools on the far side: another champion for a bot, and out.
		var tools := UI.hbox(3)
		tools.position = Vector2(SLOT.x - 58.0 if is_blue else 6.0, SLOT.y - 29.0)
		inside.add_child(tools)
		if is_bot:
			tools.add_child(_tool("minion", "Another champion", func() -> void:
				var next: int = (ChampionDB.IDS.find(id) + 1) % ChampionDB.IDS.size()
				NetworkManager.request_bot_champion(int(info["id"]), String(ChampionDB.IDS[next]))
			))
		tools.add_child(_tool("close", "Remove", func() -> void: NetworkManager.request_remove(int(info["id"]))))
	return row


func _tool(glyph: String, hint: String, action: Callable) -> Button:
	var button := UI.button("", action)
	button.custom_minimum_size = Vector2(24.0, 24.0)
	button.tooltip_text = hint
	for state: String in ["normal", "hover", "pressed"]:
		var style := UITheme.panel_style(Color(0.02, 0.03, 0.06, 0.85), UITheme.GOLD if state == "hover" else Color(0.5, 0.55, 0.65, 0.6), 4)
		style.set_content_margin_all(0.0)
		style.shadow_size = 0
		button.add_theme_stylebox_override(state, style)
	var mark := Glyph.make(glyph, 14.0, UITheme.TEXT)
	mark.position = Vector2(5.0, 5.0)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(mark)
	return button


# --- Actions and messages ---------------------------------------------------------------------

func _on_start_pressed() -> void:
	if NetworkManager.leads():
		Sfx.play("announce", -2.0)
		NetworkManager.request_start()
		return
	var now_ready: bool = not _is_ready()
	Sfx.play("announce" if now_ready else "click", -4.0)
	NetworkManager.say_ready(now_ready)
	if now_ready and _painting and _selected_preview_id != RANDOM:
		_painting.cheer(_selected_preview_id)


func _on_chat(sender: String, team: int, text: String) -> void:
	var color_tag: String = "white"
	if team == GameConst.TEAM_BLUE:
		color_tag = "#64b5f6"
	elif team == GameConst.TEAM_RED:
		color_tag = "#e57373"
	elif sender.is_empty():
		color_tag = "#ffd54f"

	if sender.is_empty():
		_chat_log.append_text("[color=%s][i]%s[/i][/color]\n" % [color_tag, text])
	else:
		_chat_log.append_text("[color=%s][b]%s[/b]:[/color] %s\n" % [color_tag, sender, text])


## Enter leads to the chat from everywhere in the lobby, as in the match, and Escape leads out of it.
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("chat") and _chat_input.is_visible_in_tree() and get_viewport().gui_get_focus_owner() == null:
		_chat_input.grab_focus()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and _chat_input.has_focus():
		_chat_input.release_focus()
		get_viewport().set_input_as_handled()


func _on_send_chat(text: String) -> void:
	if text.strip_edges().is_empty():
		return
	NetworkManager.send_chat(text)
	_chat_input.clear()


func _on_status(text: String, is_error: bool) -> void:
	_status_label.text = text
	_status_label.modulate = Color(1.0, 0.45, 0.40) if is_error else Color(0.80, 0.92, 1.0)


func _on_leave() -> void:
	NetworkManager.leave()
