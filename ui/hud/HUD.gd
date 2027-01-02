class_name HUD
extends CanvasLayer
## In-game HUD: hotbar, score plate, minimap, kill feed, announcements and the respawn timer.
## The shop, the score table and the end screen live in their own scripts.

const CARDS_WAIT: Texture2D = preload("res://assets/icons/ui/mayhem.png")  # An augment that has not been chosen yet.
const HealthRelic = preload("res://entities/relic/HealthRelic.gd")
const BANNER: Shader = preload("res://assets/shaders/ui_banner.gdshader")
## The map is turned like the camera, so that every direction is the same on the map and on the screen.
const MINIMAP := Vector2(196.0, 196.0)
const MAP_Z: float = Arena.BASE_HALF_Z + 1.5
## The arena from above (tools/make_map_art.py), and how many metres of it the picture shows.
const MAP_ART: Texture2D = preload("res://assets/ui/minimap.webp")
const MAP_ART_SPAN := Vector2(144.0, 81.0)
const HOTBAR := Vector2(808.0, 134.0)
const GEMS_Y: float = -19.0  ## Where the augments stand, over the numbers and the portrait.
const KEYS: Array[String] = ["ability_q", "ability_w", "ability_e", "ability_r"]
const SLOW_LINE: int = 220  ## Milliseconds from which on a player is told that the connection is slow.
const SPELL_KEYS: Array[String] = ["spell_1", "spell_2"]
## Picture, name, colour, place in Champion.stat_block, how it is written.
const STATS: Array = [
	["ad", "Attack Damage", Color(1.0, 0.62, 0.45), 0, "%d"], ["ap", "Ability Power", Color(0.66, 0.72, 1.0), 1, "%d"],
	["armor", "Armor", Color(1.0, 0.84, 0.45), 2, "%d"], ["mr", "Magic Resist", Color(0.50, 0.92, 0.90), 3, "%d"],
	["as", "Attack Speed", Color(0.96, 0.92, 0.52), 4, "%.2f"], ["ms", "Move Speed", Color(0.62, 0.92, 0.62), 5, "%d"],
	["haste", "Ability Haste: your abilities are ready sooner", Color(0.72, 0.80, 1.0), 11, "%d"],
	["heal_power", "Heal and Shield Power: your heals and shields are stronger, those for yourself too", Color(0.60, 0.96, 0.72), 12, "%d%%"],
]

static var _empty: ImageTexture

var announcer: Announcer
var _game: Game
var _champion: Champion
var _controller: PlayerController
var _radial: RadialMenu
var _vignette: ShaderMaterial
var _hurt: float = 0.0
var _hurt_seen: float = -1.0
var _grey: float = 0.0
var _saturation: float = -1.0

# Score plate
var _clock_label: Label
var _line_label: Label  ## Frames per second and the delay of the connection.
var _line_wait: float = 0.0
var _blue_score_label: Label
var _red_score_label: Label
var _kda_label: Label
var _cs_label: Label

# Hotbar
var _dock: Control
var _portrait: HeroBadge
var _plate: ForgedPanel
var _level_seen: int = 0
var _level_light: float = 0.0
var _hp_bar: VitalBar
var _mana_bar: VitalBar
var _stat_labels: Array[Label] = []
var _passive: AbilitySlot
var _slots: Array[AbilitySlot] = []
var _spell_slots: Array[AbilitySlot] = []
var _spells_seen: PackedStringArray = []
var _augment_slots: Array[AbilitySlot] = []
var _augments_seen: PackedStringArray = []
var _badges_seen: PackedInt32Array = []
var _augments: AugmentPanel
var _item_slots: Array[AbilitySlot] = []
var _items_seen: PackedStringArray = []
var _items_level: int = 0
var _gold_label: Label
var _gold_shown: float = 0.0
var _shop_button: Button
var _tip_wait: float = 0.0

# Above the hotbar
var _recall_container: Control
var _recall_bar: VitalBar
var _death_box: Control
var _death_count: Label
var _recap: DeathRecap
var _notice_label: Label
var _notice_tween: Tween

# Minimap
var _minimap_view: Control
var _active_pings: Array[Dictionary] = []
var _minimap_dragging: bool = false
var _minimap_drag_start_time: float = 0.0
var _circle: PackedVector2Array = []

# Windows and messages
var _shop_modal: ShopPanel
var _scoreboard_modal: ForgedPanel
var _score_held: bool = false  # The table stays as long as its key is held.
var _attack_cells: Array[Control] = []
var _score_table: ScoreTable
var _score_wait: float = 0.0
var _announcement_box: Control
var _announcement_label: Label
var _announcement_band: ShaderMaterial
var _announcement_tween: Tween
var _announcement_waiting: Array = []
var _kill_feed_box: VBoxContainer
var _chat: ChatBox
var _game_over_modal: EndScreen
var _effect_bar: EffectBar
var _moments: MomentBanner
var _news: Control  # Announcements and moments. They step back while the cards are open.
var _settings_modal: Control
var _chrome: Array[Control] = []     # Everything that leaves when the match ends.


func _ready() -> void:
	_game = Game.current
	if _game:
		_game.local_champion_changed.connect(_on_local_champion_changed)
		_game.announcement.connect(_on_announcement)
		_game.kill_feed.connect(_on_kill_feed)
		_game.fell.connect(func(killer: int, rows: Array) -> void: _recap.tell(killer, rows, _game))
		_game.replay.rolling.connect(func(on: bool) -> void: $OverheadOverlay.visible = on)
		_game.moment.connect(func(kind: String, champion: Champion) -> void:
			if _announcement_tween:
				_announcement_tween.kill()
			_announcement_box.modulate.a = 0.0
			_moments.play(kind, champion))
		_game.phase_changed.connect(_on_phase_changed)
		_game.command_failed.connect(_on_command_failed)
		_game.ping_received.connect(_on_ping_received)
		_controller = _game.get_node_or_null("PlayerController") as PlayerController
		announcer = Announcer.make(_game)
		add_child(announcer)
	for i: int in range(24):
		_circle.append(Vector2.from_angle(TAU * float(i) / 24.0))
	_build_ui()
	Settings.keys_changed.connect(_name_keys)
	Settings.hotbar_changed.connect(_fit_hotbar)
	_fit_hotbar()
	_radial.setup(_game, _controller)
	_build_damage_vignette()


## Writes the chosen keys on the skill bar.
func _name_keys() -> void:
	for i: int in range(_slots.size()):
		_slots[i].corner.text = Keys.label(KEYS[i])
	for i: int in range(_spell_slots.size()):
		_spell_slots[i].corner.text = Keys.label(SPELL_KEYS[i])
	_shop_button.text = "SHOP  " + Keys.label("shop")
	_items_seen = []


## The bar shrinks towards the edge of the screen, and what stands above it comes down with it.
func _fit_hotbar() -> void:
	var share: float = Settings.HOTBAR_SIZES[Settings.hotbar_size]
	_dock.pivot_offset = Vector2(HOTBAR.x * 0.5, HOTBAR.y)
	_dock.scale = Vector2.ONE * share
	for above: Array in [[_recall_container, -196.0, -172.0], [_notice_label, -228.0, -202.0]]:
		var lower: float = (HOTBAR.y + 34.0) * (1.0 - share)
		(above[0] as Control).offset_top = float(above[1]) + lower
		(above[0] as Control).offset_bottom = float(above[2]) + lower


## Dark square for slots without an item.
static func empty_slot() -> ImageTexture:
	if _empty == null:
		var image := Image.create(4, 4, false, Image.FORMAT_RGB8)
		image.fill(Color(0.055, 0.070, 0.115))
		_empty = ImageTexture.create_from_image(image)
	return _empty


## Red frame that flares when the local champion is hit and keeps pulsing at low health.
func _build_damage_vignette() -> void:
	var rect := ColorRect.new()
	rect.name = "DamageVignette"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette = ShaderMaterial.new()
	_vignette.shader = preload("res://assets/shaders/damage_vignette.gdshader")
	rect.material = _vignette
	add_child(rect)
	move_child(rect, 0)


func _update_damage_vignette(delta: float) -> void:
	_hurt = maxf(0.0, _hurt - delta * 1.8)
	var level: float = 0.0
	if is_instance_valid(_champion) and not _champion.dead:
		var ratio: float = _champion.health / maxf(_champion.max_health, 1.0)
		if _hurt_seen >= 0.0 and ratio < _hurt_seen - 0.004:
			_hurt = minf(1.0, _hurt + 0.12 + (_hurt_seen - ratio) * 3.5)
		_hurt_seen = ratio
		if ratio < 0.3:
			level = (0.3 - ratio) / 0.3 * (0.5 + 0.18 * sin(Time.get_ticks_msec() * 0.006))
	else:
		_hurt_seen = -1.0
	_vignette.set_shader_parameter("amount", clampf(maxf(_hurt * 0.8, level), 0.0, 0.9))


## Hints for the first match.
func _show_first_steps() -> void:
	var hints := FirstSteps.new()
	hints.setup(_game)
	_chat.get_parent().add_child(hints)
	_chat.get_parent().move_child(hints, _chat.get_index())
	_chrome.append(hints)


## The world loses its colour while the player is dead.
func _update_death(delta: float) -> void:
	var dead: bool = _champion.dead and _game != null and _game.phase == Game.Phase.PLAYING
	_augments.visible = not _shop_modal.visible
	_death_box.visible = dead and not (_augments.visible and _augments.is_open())
	_recap.visible = _death_box.visible and not _shop_modal.visible
	if dead:
		_death_count.text = str(ceili(_champion.respawn_time_left()))
	_grey = move_toward(_grey, 1.0 if dead else 0.0, delta * 1.6)
	if _game == null or _game.arena == null:
		return
	var env: Environment = (_game.arena.get_node("WorldEnvironment") as WorldEnvironment).environment
	if _saturation < 0.0:
		_saturation = env.adjustment_saturation
	env.adjustment_saturation = lerpf(_saturation, 0.16, _grey)


func _on_local_champion_changed(champ: Champion) -> void:
	_champion = champ
	_level_seen = champ.level
	_gold_shown = champ.gold
	_update_kit()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("chat"):
			_chat.open()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("shop") or event.keycode == KEY_B and Input.is_key_pressed(KEY_CTRL):
			_toggle_shop()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("scoreboard"):
			if _game != null and _game.phase == Game.Phase.PLAYING:
				_score_held = true
				_scoreboard_modal.visible = true
				_refresh_scoreboard()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			if _shop_modal.visible:
				_shop_modal.visible = false
			elif _scoreboard_modal.visible:
				_scoreboard_modal.visible = false
			elif is_instance_valid(_settings_modal):
				_settings_modal.queue_free()
			else:
				_open_settings()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_update_damage_vignette(delta)
	_news.modulate.a = move_toward(_news.modulate.a, 0.0 if _augments.is_open() else 1.0, delta * 8.0)
	_update_scores()
	if _champion != null and is_instance_valid(_champion) and _champion.is_inside_tree():  # He goes first when the host leaves.
		_update_hero(delta)
		_update_abilities(delta)
		_update_preview()
		_update_inventory(delta)
		_update_recall(delta)
		_update_death(delta)
	if _score_held and not Input.is_action_pressed("scoreboard"):
		_score_held = false
		_scoreboard_modal.visible = false
	if _scoreboard_modal.visible:
		_score_wait -= delta
		if _score_wait <= 0.0:
			_refresh_scoreboard()
	_update_pings(delta)
	_update_line(delta)
	_minimap_view.queue_redraw()
	if _minimap_dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_minimap_dragging = false
		var hold_duration: float = (Time.get_ticks_msec() / 1000.0) - _minimap_drag_start_time
		if _game and _game.camera_rig:
			_game.camera_rig.end_minimap_peek(hold_duration)


## Shown when the player wants it, and without being asked when the connection is bad.
func _update_line(delta: float) -> void:
	_line_wait -= delta
	if _line_wait > 0.0:
		return
	_line_wait = 0.5
	var delay: int = NetworkManager.delay(NetworkManager.local_id())
	var slow: bool = delay >= SLOW_LINE
	var words: PackedStringArray = []
	if slow:
		words.append("SLOW CONNECTION")
	if Settings.show_fps or slow:
		words.append(("%d FPS" % Engine.get_frames_per_second() if Settings.show_fps else "") + ("   %d ms" % delay if delay > 0 else ""))
	_line_label.text = "\n".join(words).strip_edges()
	_line_label.add_theme_color_override("font_color", UI.delay_tint(delay))


func _update_pings(delta: float) -> void:
	for i: int in range(_active_pings.size() - 1, -1, -1):
		_active_pings[i]["time_left"] -= delta
		if _active_pings[i]["time_left"] <= 0.0:
			_active_pings.remove_at(i)


# --- Construction ---------------------------------------------------------------------------

func _build_ui() -> void:
	# First, so that every panel covers the bars over the heads.
	var overhead := OverheadOverlay.new()
	overhead.name = "OverheadOverlay"
	add_child(overhead)
	var root := UI.full_rect(Control.new())
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.shared()
	add_child(root)
	_build_score_plate(root)
	_build_hotbar(root)
	_build_minimap(root)
	_news = UI.full_rect(Control.new())
	_news.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_news)
	_build_messages(root)
	_moments = MomentBanner.new()
	_news.add_child(_moments)
	_chrome.append(_moments)
	_moments.hidden.connect(func() -> void:
		if not _announcement_waiting.is_empty() and _game.is_playing():
			_on_announcement.callv(_announcement_waiting)
		_announcement_waiting = [])
	var speaker := SpeakerCard.new()
	root.add_child(speaker)
	_chrome.append(speaker)
	_chat = ChatBox.new()
	root.add_child(_chat)
	_chrome.append(_chat)
	if Settings.first_steps and not NetworkManager.is_test():
		_show_first_steps()
	_radial = RadialMenu.new()
	root.add_child(_radial)
	_augments = AugmentPanel.new()
	_augments.setup(_game)
	_augments.refused.connect(func() -> void:
		_on_command_failed(-1, "cards_wait")
		if _champion and _champion.augments.size() < _augment_slots.size():
			_augment_slots[_champion.augments.size()].refuse())
	root.add_child(_augments)
	_chrome.append(_augments)
	_shop_modal = ShopPanel.new()
	root.add_child(_shop_modal)
	_build_scoreboard(root)
	_game_over_modal = EndScreen.new()
	root.add_child(_game_over_modal)


func _place(parent: Control, child: Control, rect: Rect2) -> void:
	child.position = rect.position
	child.size = rect.size
	parent.add_child(child)


## Small on purpose: who plays, and who is down, stands in the table behind the Tab key.
func _build_score_plate(parent: Control) -> void:
	var plate := ForgedPanel.make(0, 12.0, 0.0, Color(0.25, 0.65, 1.0, 0.20))
	plate.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	plate.offset_left = -92.0
	plate.offset_right = 92.0
	plate.offset_top = -10.0
	plate.offset_bottom = 34.0
	parent.add_child(plate)
	var row := UI.hbox(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var inset := UI.margin(0)
	inset.add_theme_constant_override("margin_top", 10)
	inset.add_child(row)
	plate.add_child(inset)
	_blue_score_label = UI.title("0", 22, GameConst.team_color(GameConst.TEAM_BLUE).lightened(0.35))
	_red_score_label = UI.title("0", 22, GameConst.team_color(GameConst.TEAM_RED).lightened(0.30))
	for score: Label in [_blue_score_label, _red_score_label]:
		score.custom_minimum_size.x = 38
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock_label = UI.label("00:00", 14, UITheme.TEXT, true)
	_clock_label.custom_minimum_size.x = 46
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for part: Control in [_blue_score_label, _clock_label, _red_score_label]:
		row.add_child(part)

	var mine := ForgedPanel.make(0, 10.0, 0.0)
	mine.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	mine.offset_left = -232.0
	mine.offset_right = -10.0
	mine.offset_top = 6.0
	plate.set_meta(&"bleeds", true)  # Hangs from the top edge on purpose.
	mine.offset_bottom = 40.0
	parent.add_child(mine)
	var line := UI.hbox(7)
	var sides := UI.margin(0)
	sides.add_theme_constant_override("margin_left", 14)
	sides.add_theme_constant_override("margin_right", 8)
	sides.add_child(line)
	mine.add_child(sides)
	_line_label = UI.outlined(UI.label("", 11, UITheme.TEXT, true), 4)
	_line_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_line_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_line_label.offset_left = -346.0
	_line_label.offset_right = -240.0
	_line_label.offset_top = 6.0
	_line_label.offset_bottom = 40.0
	parent.add_child(_line_label)
	_chrome.append_array([plate, mine, _line_label])
	line.add_child(Glyph.make("swords", 17, UITheme.ACCENT))
	_kda_label = UI.label("0 / 0 / 0", 15, UITheme.TEXT, true)
	line.add_child(_kda_label)
	line.add_child(UI.spacer())
	line.add_child(Glyph.make("minion", 16, UITheme.TEXT_DIM))
	_cs_label = UI.label("0", 15, UITheme.TEXT, true)
	line.add_child(_cs_label)
	var settings := UI.button("", _open_settings, 34)
	settings.flat = true
	settings.tooltip_text = "Settings (Esc)"
	var middle := UI.full_rect(CenterContainer.new())
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(Glyph.make("gear", 20, UITheme.ACCENT))
	settings.add_child(middle)
	line.add_child(settings)
	for side: Control in [line.get_child(0), settings]:
		side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	settings.custom_minimum_size.y = 26


func _open_settings() -> void:
	if is_instance_valid(_settings_modal):
		_settings_modal.queue_free()
		return
	var overlay := UI.full_rect(Control.new())
	overlay.theme = UITheme.shared()
	var backdrop := UI.full_rect(ColorRect.new())
	backdrop.color = Color(0.0, 0.0, 0.0, 0.5)
	overlay.add_child(backdrop)
	var center := UI.full_rect(CenterContainer.new())
	overlay.add_child(center)
	var panel := SettingsPanel.new()
	center.add_child(panel)
	panel.closed.connect(overlay.queue_free)
	_settings_modal = overlay
	add_child(overlay)


func _build_hotbar(parent: Control) -> void:
	var dock := Control.new()
	dock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	dock.offset_left = HOTBAR.x * -0.5
	dock.offset_right = HOTBAR.x * 0.5
	dock.offset_top = -HOTBAR.y - 4.0
	dock.offset_bottom = -4.0
	dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock = dock
	parent.add_child(dock)
	_chrome.append(dock)

	var stats := ForgedPanel.make(0, 10.0, 0.0)
	_place(dock, stats, Rect2(0, 18, 134, 116))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 7)
	var inset := UI.margin(10)
	inset.add_theme_constant_override("margin_right", 34)
	inset.add_child(grid)
	stats.add_child(inset)
	for entry: Array in STATS:
		var cell := UI.hbox(3)
		cell.tooltip_text = entry[1]
		cell.custom_minimum_size.x = 43
		cell.add_child(UI.texture_rect(load("res://assets/icons/stats/%s.svg" % entry[0]) as Texture2D, Vector2(14, 14)))
		var value := UI.label("0", 12, entry[2], true)
		cell.add_child(value)
		_stat_labels.append(value)
		if entry[0] in ["ad", "as"]:
			_attack_cells.append(cell)
		grid.add_child(cell)

	for i: int in range(AugmentDB.LEVELS.size()):
		var gem := AbilitySlot.make(30.0)
		gem.visible = false
		gem.cost.add_theme_font_size_override("font_size", 11)
		gem.cost.position = Vector2(-4.0, 11.0)
		gem.cost.size = Vector2(34.0, 14.0)
		gem.cost.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72))
		_place(dock, gem, Rect2(3.0 + 33.0 * i, GEMS_Y, 30, 30))  # Above the round portrait: beside it the last one got under it.
		_augment_slots.append(gem)
	_effect_bar = EffectBar.new()
	_place(dock, _effect_bar, Rect2(6.0, GEMS_Y, 30, 30))

	var bag := ForgedPanel.make(0, 10.0, 0.5)
	_place(dock, bag, Rect2(658, 14, 150, 120))
	_plate = ForgedPanel.make(0, 18.0, 0.9, Color(0.25, 0.65, 1.0, 0.30))
	_place(dock, _plate, Rect2(140, 10, 522, 124))
	_portrait = HeroBadge.make(112.0, 6.0)
	_place(dock, _portrait, Rect2(98, 16, 112, 112))
	_portrait.mouse_filter = Control.MOUSE_FILTER_STOP

	_passive = AbilitySlot.make(40.0)
	_place(dock, _passive, Rect2(220, 40, 40, 40))
	var x: float = 271.0
	for i: int in range(4):
		var side: float = 66.0 if i == 3 else 56.0
		var slot := AbilitySlot.make(side, Keys.label(KEYS[i]), 3 if i == 3 else 5)
		_place(dock, slot, Rect2(x, 80.0 - side, side, side + 9.0))
		slot.learn_pressed.connect(func() -> void:
			if _game:
				_game.cmd_level_ability.rpc_id(1, i)
		)
		_slots.append(slot)
		x += side + 11.0
	for i: int in range(2):
		var spell_slot := AbilitySlot.make(44.0, Keys.label(SPELL_KEYS[i]))
		_place(dock, spell_slot, Rect2(554.0 + 50.0 * i, 36, 44, 44))
		_spell_slots.append(spell_slot)
	_hp_bar = VitalBar.make(20.0, 13, Color(0.02, 0.26, 0.09), Color(0.22, 0.86, 0.34))
	_place(dock, _hp_bar, Rect2(216, 92, 436, 20))
	_mana_bar = VitalBar.make(14.0, 11, Color(0.02, 0.10, 0.42), Color(0.18, 0.56, 1.0))
	_place(dock, _mana_bar, Rect2(216, 113, 436, 14))

	for i: int in range(6):
		var slot := AbilitySlot.make(36.0)
		slot.show_icon(empty_slot(), UITheme.ACCENT, "")
		slot.place = i
		slot.swapped.connect(func(from: int) -> void:
			if _game:
				_game.cmd_move_item.rpc_id(1, from, i))
		_place(dock, slot, Rect2(672.0 + float(i % 3) * 42.0, 23.0 + float(i / 3) * 41.0, 36, 36))
		_item_slots.append(slot)
	var purse := UI.hbox(4)
	_place(dock, purse, Rect2(670, 104, 66, 24))
	purse.add_child(UI.texture_rect(ItemDB.icon("gold"), Vector2(20, 20)))
	_gold_label = UI.label("0", 15, GameConst.COLOR_GOLD, true)
	purse.add_child(_gold_label)
	_shop_button = UI.button("SHOP  " + Keys.label("shop"), _toggle_shop)
	_shop_button.add_theme_font_size_override("font_size", 11)
	for look: String in ["normal", "hover", "pressed"]:
		var style := UITheme.shared().get_stylebox(look, "Button").duplicate() as StyleBoxFlat
		style.set_content_margin_all(2)
		_shop_button.add_theme_stylebox_override(look, style)
	_place(dock, _shop_button, Rect2(738, 104, 60, 23))
	_shop_button.size = Vector2(60, 23)  # Outside the tree it was measured with a wider font.

	_recall_container = Control.new()
	_recall_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_recall_container.offset_left = -170.0
	_recall_container.offset_right = 170.0
	_recall_container.offset_top = -196.0
	_recall_container.offset_bottom = -172.0
	_recall_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_recall_container.visible = false
	parent.add_child(_recall_container)
	_recall_bar = UI.full_rect(VitalBar.make(24.0, 13, Color(0.03, 0.18, 0.40), Color(0.35, 0.85, 1.0))) as VitalBar
	_recall_container.add_child(_recall_bar)


func _band(tint: Color) -> ColorRect:
	var band := UI.full_rect(ColorRect.new()) as ColorRect
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = BANNER
	look.set_shader_parameter("tint", tint)
	band.material = look
	return band


func _build_messages(parent: Control) -> void:
	_announcement_box = Control.new()
	_announcement_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_announcement_box.offset_left = 240.0
	_announcement_box.offset_right = -240.0
	_announcement_box.offset_top = 84.0
	_announcement_box.offset_bottom = 152.0
	_announcement_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_announcement_box.modulate.a = 0.0
	_news.add_child(_announcement_box)
	var band := _band(UITheme.ACCENT)
	_announcement_band = band.material as ShaderMaterial
	_announcement_box.add_child(band)
	_announcement_label = UI.title("", 30)
	UI.full_rect(_announcement_label)
	_announcement_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announcement_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_announcement_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_announcement_box.add_child(_announcement_label)

	_kill_feed_box = UI.vbox(4)
	_kill_feed_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_kill_feed_box.offset_left = -290.0
	_kill_feed_box.offset_right = -10.0
	_kill_feed_box.offset_top = 48.0
	_kill_feed_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_kill_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_kill_feed_box)
	_chrome.append_array([_kill_feed_box, _announcement_box])

	_notice_label = UI.outlined(UI.label("", 17, Color(1.0, 0.50, 0.42), true), 6)
	_notice_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_notice_label.offset_left = -200.0
	_notice_label.offset_right = 200.0
	_notice_label.offset_top = -228.0
	_notice_label.offset_bottom = -202.0
	_notice_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice_label.modulate.a = 0.0
	parent.add_child(_notice_label)

	_death_box = Control.new()
	_death_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_death_box.offset_left = -330.0
	_death_box.offset_right = 330.0
	_death_box.offset_top = -86.0
	_death_box.offset_bottom = 74.0
	_death_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_box.visible = false
	parent.add_child(_death_box)
	_death_box.add_child(_band(Color(1.0, 0.32, 0.26)))
	var column := UI.full_rect(UI.vbox(0)) as VBoxContainer
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_box.add_child(column)
	_death_count = UI.gild(UI.title("", 62, Color(1.0, 0.86, 0.74)), 82.0)
	for text: Label in [UI.title("RESPAWN IN", 20, Color(1.0, 0.52, 0.42)), _death_count, UI.label("Press P to open the shop", 14, UITheme.TEXT)]:
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(text)
	_recap = DeathRecap.new()
	_recap.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_recap.offset_left = -440.0
	_recap.offset_right = 440.0
	_recap.offset_top = 66.0
	_recap.offset_bottom = 206.0
	parent.add_child(_recap)


func _build_scoreboard(parent: Control) -> void:
	_scoreboard_modal = ForgedPanel.make(18, 18.0, 0.9)
	_scoreboard_modal.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_scoreboard_modal.offset_left = -420.0
	_scoreboard_modal.offset_right = 420.0
	# As tall as the two teams need.
	_scoreboard_modal.offset_top = -290.0
	_scoreboard_modal.offset_bottom = -290.0
	_scoreboard_modal.grow_vertical = Control.GROW_DIRECTION_END
	_scoreboard_modal.visible = false
	parent.add_child(_scoreboard_modal)
	_score_table = ScoreTable.new()
	_scoreboard_modal.add_child(_score_table)


# --- Minimap ----------------------------------------------------------------------------------

func _build_minimap(parent: Control) -> void:
	var frame := ForgedPanel.make(6, 6.0, 0.0)
	frame.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	frame.offset_left = -MINIMAP.x - 22.0
	frame.offset_top = -MINIMAP.y - 22.0
	frame.offset_right = -8.0
	frame.offset_bottom = -8.0
	parent.add_child(frame)
	_chrome.append(frame)
	var vote := VotePanel.new(_game.give_up)
	vote.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	vote.offset_right = -8.0
	vote.offset_left = -8.0 - VotePanel.SIZE.x
	vote.offset_bottom = -MINIMAP.y - 32.0
	vote.offset_top = vote.offset_bottom - VotePanel.SIZE.y
	parent.add_child(vote)
	_chrome.append(vote)
	_minimap_view = Control.new()
	_minimap_view.custom_minimum_size = MINIMAP
	_minimap_view.clip_contents = true
	_minimap_view.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_minimap_view.draw.connect(_draw_minimap)
	_minimap_view.gui_input.connect(_on_minimap_input)
	frame.add_child(_minimap_view)


## Pixels per metre, so that the turned lane fits from corner to corner.
func _map_scale() -> float:
	var right: Vector3 = _game.camera_rig.screen_right().abs()
	var up: Vector3 = _game.camera_rig.screen_up().abs()
	return minf(_minimap_view.size.x / (2.0 * (Arena.HALF_X * right.x + MAP_Z * right.z)),
			_minimap_view.size.y / (2.0 * (Arena.HALF_X * up.x + MAP_Z * up.z)))


func _to_map(pos: Vector3, inside: bool = true) -> Vector2:
	var rig: CameraRig = _game.camera_rig
	var at: Vector2 = Vector2(pos.dot(rig.screen_right()), -pos.dot(rig.screen_up())) * _map_scale() + _minimap_view.size * 0.5
	return at.clamp(Vector2.ZERO, _minimap_view.size) if inside else at


## A rectangle on the ground (x, z), as it lies on the turned map.
func _patch(ground: Rect2) -> PackedVector2Array:
	var corners := PackedVector2Array()
	for corner: Vector2 in [ground.position, Vector2(ground.end.x, ground.position.y), ground.end, Vector2(ground.position.x, ground.end.y)]:
		corners.append(_to_map(Vector3(corner.x, 0.0, corner.y), false))
	return corners


func _draw_minimap() -> void:
	if _game == null or _game.arena == null:
		return
	var view: Control = _minimap_view
	var span: Vector2 = view.size
	# The abyss: a glow in the corner of each team.
	view.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(span.x, 0.0), span, Vector2(0.0, span.y)]),
			PackedColorArray([Color(0.016, 0.034, 0.066), Color(0.115, 0.030, 0.058), Color(0.016, 0.034, 0.066), Color(0.020, 0.075, 0.165)]))
	var picture := PackedVector2Array()
	var corners := PackedVector2Array([Vector2.ZERO, Vector2(1.0, 0.0), Vector2.ONE, Vector2(0.0, 1.0)])
	for corner: Vector2 in corners:
		var spot: Vector2 = (corner - Vector2(0.5, 0.5)) * MAP_ART_SPAN
		picture.append(_to_map(Vector3(spot.x, 0.0, spot.y), false))
	view.draw_colored_polygon(picture, Color.WHITE, corners, MAP_ART)
	# The lane, tinted towards the side that owns it.
	for i: int in range(24):
		var t: float = (float(i) + 0.5) / 24.0
		var tint: Color = GameConst.team_color(GameConst.TEAM_BLUE).lerp(GameConst.team_color(GameConst.TEAM_RED), t)
		var from: float = lerpf(-0.8, 0.8, float(i) / 24.0) * Arena.HALF_X
		view.draw_line(_to_map(Vector3(from, 0.0, 0.0)), _to_map(Vector3(from + 3.2, 0.0, 0.0)), Color(tint, 0.30), 1.6, true)
	for brush: Dictionary in _game.arena.brushes:
		var at: Vector2 = brush["center"]
		var size := Vector2(brush["size"])
		view.draw_colored_polygon(_patch(Rect2(at - size * 0.5, size)), Color(0.16, 0.62, 0.45, 0.42))
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		view.draw_circle(_to_map(Arena.fountain_position(team)), 6.0, Color(GameConst.team_color(team), 0.35), true, -1.0, true)
	var dark: Texture2D = _game.sight.picture()
	if dark:
		var sheet := PackedVector2Array()
		for corner: Vector2 in corners:
			var spot: Vector2 = Sight.AREA.position + corner * Sight.AREA.size
			sheet.append(_to_map(Vector3(spot.x, 0.0, spot.y), false))
		view.draw_colored_polygon(sheet, Color(1.0, 1.0, 1.0, 0.62), corners, dark)
	for relic: HealthRelic in _game.relics:
		if is_instance_valid(relic) and relic.is_inside_tree():
			var at: Vector2 = _to_map(relic.global_position)
			var tint: Color = Color(0.35, 1.0, 0.55) if relic.is_active else Color(0.35, 0.42, 0.48, 0.5)
			view.draw_rect(Rect2(at - Vector2(3.0, 1.0), Vector2(6.0, 2.0)), tint)
			view.draw_rect(Rect2(at - Vector2(1.0, 3.0), Vector2(2.0, 6.0)), tint)
	if _game.rain.is_coming():
		var beat: float = fmod(_game.game_time * 1.2, 1.0)
		view.draw_arc(_to_map(_game.rain.center), 5.0 + 17.0 * beat, 0.0, TAU, 28, Color(PeanutRain.COLOR, 1.0 - beat), 2.0, true)
	for i: int in range(_game.rain.points.size()):
		if _game.rain.lies(i):
			view.draw_circle(_to_map(_game.rain.points[i]), 1.9, PeanutRain.COLOR)
	for building: Entity in _game.structures:
		var at: Vector2 = _to_map(building.global_position)
		var tint: Color = Color(0.30, 0.32, 0.36) if building.dead else GameConst.team_color(building.team).lightened(0.25)
		var r: float = 4.6 if building is Tower else 5.6
		var gem := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r * 0.8, 0), at + Vector2(0, r), at + Vector2(-r * 0.8, 0)])
		view.draw_colored_polygon(gem, tint)
		gem.append(gem[0])
		view.draw_polyline(gem, Color(0.01, 0.015, 0.03), 1.2, true)
	for minion: Minion in _game.minions:
		if not minion.dead and _game.sight.shows(minion):
			view.draw_circle(_to_map(minion.global_position), 1.7, GameConst.team_color(minion.team).lightened(0.15))
	for champion: Champion in _game.champions:
		if champion.dead or not _game.sight.shows(champion):
			continue
		_draw_face(champion, _to_map(champion.global_position), 9.0 if champion.is_local() else 8.0)
	if _game.camera_rig:
		# Actual ground footprint of the camera view (a trapezoid for a tilted camera).
		var outline := PackedVector2Array()
		for corner: Vector3 in _game.camera_rig.visible_ground_quad():
			outline.append(_to_map(corner, false))
		if outline.size() == 4:
			outline.append(outline[0])
			view.draw_polyline(outline, Color(1.0, 0.95, 0.80, 0.85), 1.2, true)
	for ping: Dictionary in _active_pings:
		var at: Vector2 = _to_map(ping["pos"])
		var left: float = float(ping["time_left"])
		var pulse: float = fmod((4.0 - left) * 2.0, 1.0)
		view.draw_arc(at, 3.0 + pulse * 14.0, 0.0, TAU, 24, Color(ping["color"], (1.0 - pulse) * clampf(left, 0.0, 1.0)), 2.0, true)
		view.draw_texture_rect(GameConst.ping_sign(int(ping["type"])), Rect2(at - Vector2(9.0, 9.0), Vector2(18.0, 18.0)), false, Color(ping["color"], clampf(left, 0.0, 1.0)))


func _draw_face(champion: Champion, at: Vector2, radius: float) -> void:
	var rim: Color = UITheme.ACCENT if champion.is_local() else GameConst.team_color(champion.team)
	_minimap_view.draw_circle(at, radius + 1.8, rim, true, -1.0, true)
	if champion.data == null or champion.data.portrait == null:
		return
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for way: Vector2 in _circle:
		points.append(at + way * radius)
		uvs.append(Vector2(0.5, 0.5) + way * 0.42)
	_minimap_view.draw_colored_polygon(points, Color.WHITE, uvs, champion.data.portrait)


func _minimap_to_world(mouse_pos: Vector2) -> Vector3:
	var rig: CameraRig = _game.camera_rig
	var at: Vector2 = (mouse_pos - _minimap_view.size * 0.5) / _map_scale()
	var ground: Vector3 = rig.screen_right() * at.x - rig.screen_up() * at.y
	return Vector3(clampf(ground.x, -Arena.HALF_X, Arena.HALF_X), 0.0, clampf(ground.z, -MAP_Z, MAP_Z))


func _on_minimap_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var world_pos := _minimap_to_world(mb.position)

		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if mb.alt_pressed or Input.is_key_pressed(KEY_ALT):
					if _game:
						_game.cmd_ping.rpc_id(1, GameConst.PingType.ALERT, world_pos)
					return
				if mb.ctrl_pressed or Input.is_key_pressed(KEY_CTRL):
					if _game:
						_game.cmd_ping.rpc_id(1, GameConst.PingType.ON_MY_WAY, world_pos)
					return

				_minimap_dragging = true
				_minimap_drag_start_time = Time.get_ticks_msec() / 1000.0
				if _game and _game.camera_rig:
					_game.camera_rig.start_minimap_peek(world_pos)
			else:
				if _minimap_dragging:
					_minimap_dragging = false
					var hold_duration: float = (Time.get_ticks_msec() / 1000.0) - _minimap_drag_start_time
					if _game and _game.camera_rig:
						_game.camera_rig.end_minimap_peek(hold_duration)

		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if mb.alt_pressed or Input.is_key_pressed(KEY_ALT):
				if _game:
					_game.cmd_ping.rpc_id(1, GameConst.PingType.DANGER, world_pos)
				return
			if _game:
				_game.cmd_move.rpc_id(1, world_pos)
				if _game.camera_rig:
					_game.camera_rig.cancel_minimap_peek()

	elif event is InputEventMouseMotion and _minimap_dragging:
		var mm := event as InputEventMouseMotion
		var world_pos := _minimap_to_world(mm.position)
		if _game and _game.camera_rig:
			_game.camera_rig.update_minimap_peek(world_pos)


# --- Updates ---------------------------------------------------------------------------------

func _update_kit() -> void:
	if _champion == null or _champion.data == null:
		return
	var data: ChampionData = _champion.data
	if data.passive:
		_passive.show_icon(data.passive.icon, UITheme.ICE, "[b][color=#9fe0ff]%s[/color][/b]  [color=#9aa4b2](passive)[/color]\n%s" % [data.passive.display_name, data.passive.description])
	for i: int in range(mini(data.abilities.size(), _slots.size())):
		var ability: AbilityData = _champion.get_ability(i)
		if ability:
			_slots[i].show_icon(ability.icon, ability.color, ability.build_tooltip(_champion, _champion.ability_ranks[i]))


func _update_scores() -> void:
	if _game == null:
		return
	var seconds: int = int(_game.game_time)
	_clock_label.text = "%02d:%02d" % [seconds / 60, seconds % 60]
	var kills: Dictionary = {GameConst.TEAM_BLUE: 0, GameConst.TEAM_RED: 0}
	for champion: Champion in _game.champions:
		kills[champion.team] = int(kills.get(champion.team, 0)) + champion.kills
	_blue_score_label.text = str(kills[GameConst.TEAM_BLUE])
	_red_score_label.text = str(kills[GameConst.TEAM_RED])


func _update_hero(delta: float) -> void:
	_portrait.show_champion(_champion)
	if _champion.level > _level_seen:
		_level_light = 1.0
	_level_seen = _champion.level
	_level_light = maxf(0.0, _level_light - delta * 0.6)
	_plate.dress("light", Color(0.25, 0.65, 1.0, 0.30).lerp(Color(1.0, 0.75, 0.25, 1.6), _level_light))
	_hp_bar.show_amount(_champion.health, _champion.max_health, delta, _champion.shield, OverheadOverlay.small_mark(_champion.max_health), 0.0, 1000.0)
	var ratio: float = _champion.health / maxf(_champion.max_health, 1.0)
	_hp_bar.set_low(clampf((0.35 - ratio) / 0.2, 0.0, 1.0) if not _champion.dead else 0.0)
	_mana_bar.show_amount(_champion.mana, _champion.max_mana, delta)
	_kda_label.text = "%d / %d / %d" % [_champion.kills, _champion.deaths, _champion.assists]
	_cs_label.text = str(_champion.creep_score)
	_gold_shown = move_toward(_gold_shown, _champion.gold, delta * maxf(120.0, absf(_champion.gold - _gold_shown) * 5.0))
	_gold_label.text = str(roundi(_gold_shown))
	_gold_label.modulate = Color(1.5, 1.4, 1.1) if absf(_champion.gold - _gold_shown) > 1.0 else Color.WHITE
	_shop_button.modulate = Color.WHITE.lerp(Color(1.7, 1.45, 0.9), (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.005)) if _champion.can_shop() else 0.0)
	var block: PackedFloat32Array = _champion.stat_block
	if block.size() >= 13:
		for i: int in range(_stat_labels.size()):
			var value: float = block[STATS[i][3]] * float({"ms": 10.0, "heal_power": 100.0}.get(STATS[i][0], 1.0))
			_stat_labels[i].text = String(STATS[i][4]) % (roundf(value) if STATS[i][0] == "heal_power" else value)


func _update_abilities(delta: float) -> void:
	_tip_wait -= delta
	var refresh_tips: bool = _tip_wait <= 0.0
	if refresh_tips:
		_tip_wait = 0.5
	_passive.clock.text = str(_champion.passive_stacks) if _champion.passive_stacks > 0 else ""
	_passive.show_state(0.0, true, true, false, false, delta)
	if _champion.passive_stacks > 0:
		_passive.clock.text = str(_champion.passive_stacks)
	for i: int in range(mini(_slots.size(), _champion.ability_ranks.size())):
		var slot: AbilitySlot = _slots[i]
		var ability: AbilityData = _champion.get_ability(i)
		if ability == null:
			continue
		var rank: int = _champion.ability_ranks[i]
		var price: float = _champion.mana_cost(i)
		slot.cost.text = str(roundi(price)) if price > 0.0 else ""
		slot.show_rank(rank)
		slot.show_state(_champion.get_cooldown_remaining(i), rank > 0, _champion.mana >= price,
				_controller != null and _controller.aiming_slot == i, _champion.can_level_ability(i), delta)
		if _shop_modal.visible:
			slot.plus.visible = false  # Half of it would look out below the shop.
		if refresh_tips:
			slot.tooltip_text = ability.build_tooltip(_champion, rank)
	var spells_changed: bool = _spells_seen != _champion.spells
	_spells_seen = _champion.spells.duplicate()
	for i: int in range(mini(_spell_slots.size(), _champion.spells.size())):
		var id: String = _champion.spells[i]
		if spells_changed or refresh_tips:
			_spell_slots[i].show_icon(SpellDB.icon(id), SpellDB.color(id), SpellDB.describe(id, _champion.level))
		var riding: bool = id == "snowball" and _champion.spell_mark >= 0
		_spell_slots[i].show_state(_champion.castable_wait(Champion.SPELL_SLOT + i), true, true,
				riding or (_controller != null and _controller.aiming_slot == Champion.SPELL_SLOT + i), false, delta)
	_effect_bar.refresh(_champion.effects, 0 if _champion.dead else _champion.status_flags, _game.game_time)
	_update_augments(delta)


## The augments of the hero. A quest shows how far it is and gets a tick when it is done; cards that wait to be chosen glow
## in the next place.
func _update_augments(delta: float) -> void:
	var waiting: bool = _augments.waiting() and not _augments.is_open()
	var changed: bool = _augments_seen != _champion.augments or _badges_seen != _champion.badges
	var covered: bool = _shop_modal.visible  # The shop reaches down to this row and would cut it in two.
	_effect_bar.visible = not covered
	_effect_bar.position.y = GEMS_Y - (35.0 if waiting or not _champion.augments.is_empty() else 0.0)
	_augments_seen = _champion.augments.duplicate()
	_badges_seen = _champion.badges.duplicate()
	for i: int in range(_augment_slots.size()):
		var gem: AbilitySlot = _augment_slots[i]
		gem.visible = not covered and (i < _champion.augments.size() or waiting and i == _champion.augments.size())
		if not gem.visible:
			gem.way = -1.0
			continue
		if i == _champion.augments.size():
			gem.way = -1.0
			gem.cost.text = ""
			gem.show_icon(CARDS_WAIT, UITheme.GOLD, "[b]An augment is waiting[/b]\nChoose it in your base or while you are down.")
			gem.show_state(0.0, true, true, false, true, delta)
			changed = true  # Once it is chosen, the place needs its own picture.
			continue
		var id: String = _champion.augments[i]
		var badge: int = _champion.badges[i] if i < _champion.badges.size() else 0
		var quest: bool = AugmentDB.is_quest(id)
		var enemies: int = _game.champions.filter(func(c: Champion) -> bool: return c.team != _champion.team).size()
		if changed or gem.icon.texture == CARDS_WAIT:
			gem.show_icon(AugmentDB.icon(id), AugmentDB.color(id), AugmentDB.describe(id) + (AugmentDB.quest_line(id, badge, enemies) if quest else ""))
		if quest and i < _champion.badges.size():
			gem.way = 1.0 if badge == Perk.DONE else minf(0.99, 1.0 - badge / AugmentDB.goal(id, enemies))
		elif not quest:
			gem.way = -1.0
		_show_badge(gem, 0 if badge == Perk.DONE else badge, delta)


## Tells the controller what the mouse rests on, so that the ground shows how far it reaches.
func _update_preview() -> void:
	if _controller == null:
		return
	_controller.preview = PlayerController.NOTHING
	for i: int in range(_slots.size()):
		if _slots[i].is_pointed_at():
			_controller.preview = i
	for i: int in range(_spell_slots.size()):
		if _spell_slots[i].is_pointed_at():
			_controller.preview = Champion.SPELL_SLOT + i
	for i: int in range(_item_slots.size()):
		if _item_slots[i].is_pointed_at():
			_controller.preview = Champion.ITEM_SLOT + i
	var under: Control = get_viewport().gui_get_hovered_control()
	for cell: Control in _attack_cells:
		if under and (under == cell or cell.is_ancestor_of(under)):
			_controller.preview = PlayerController.BASIC_ATTACK


## A number of stacks on the picture, or the seconds until it works again.
func _show_badge(slot: AbilitySlot, badge: int, delta: float) -> void:
	slot.show_state(float(maxi(0, -badge)), true, true, false, false, delta)
	slot.cost.text = "" if badge <= 0 else str(badge) if badge < 1000 else "%.1fk" % (badge / 1000.0)


func _update_inventory(delta: float) -> void:
	var moved: bool = _items_seen != _champion.items
	var changed: bool = moved or _items_level != _champion.level  # Many numbers grow with the hero.
	_items_level = _champion.level
	if moved:
		_hand_over_cooldowns()
	for i: int in range(_item_slots.size()):
		var slot: AbilitySlot = _item_slots[i]
		if changed:
			var id: String = _champion.items[i] if i < _champion.items.size() else ""
			slot.filled = not id.is_empty()
			slot.show_icon(empty_slot() if id.is_empty() else ItemDB.icon(id), UITheme.ACCENT, "" if id.is_empty() else ItemDB.stats_bbcode(id, _champion.level))
			slot.corner.text = Keys.label("item_%d" % (i + 1)) if ItemDB.is_active(id) else ""
		var at: int = _champion.augments.size() + i
		_show_badge(slot, _champion.badges[at] if at < _champion.badges.size() else 0, delta)
	_items_seen = _champion.items.duplicate()


## An item that was moved takes the state of its cooldown along, and the place it came from does not flash.
func _hand_over_cooldowns() -> void:
	var known: Dictionary = {}
	for i: int in range(_items_seen.size()):
		if _items_seen[i] != "" and not known.has(_items_seen[i]):
			known[_items_seen[i]] = _item_slots[i].memory()
	for i: int in range(_item_slots.size()):
		_item_slots[i].remember(known.get(_champion.items[i] if i < _champion.items.size() else "", [0.0, false]))


func _update_recall(delta: float) -> void:
	var left: float = _champion.recall_end - _game.game_time if _game != null and _champion.recall_end > 0.0 else 0.0
	_recall_container.visible = left > 0.0
	if left > 0.0:
		_recall_bar.show_amount(GameConst.RECALL_DURATION - left, GameConst.RECALL_DURATION, delta)
		_recall_bar.label.text = "RECALL  %.1f" % left


# --- Windows ----------------------------------------------------------------------------------

func _toggle_shop() -> void:
	if _shop_modal.visible:
		_shop_modal.visible = false
	elif _champion != null:
		_scoreboard_modal.visible = false
		_shop_modal.open(_champion)


func _select_shop_item(item_id: String) -> void:
	_shop_modal.select(item_id)


func _refresh_scoreboard() -> void:
	_score_wait = 0.5
	_score_table.refresh(_game)


# --- Events -----------------------------------------------------------------------------------

## Titles use the carved font only when every letter exists in it (player names may be in Hebrew).
func _title_font(text: String) -> Font:
	for i: int in range(text.length()):
		if text.unicode_at(i) > 0x24F:
			return UITheme.font(true)
	return UITheme.title_font()


func _on_announcement(text: String, color: Color, big: bool) -> void:
	if _moments.visible:  # A big moment has the stage; the news follows.
		_announcement_waiting = [text, color, big]
		return
	if _announcement_tween:
		_announcement_tween.kill()
	_announcement_label.text = text
	_announcement_label.add_theme_font_override("font", _title_font(text))
	_announcement_label.add_theme_color_override("font_color", color.lightened(0.25))
	var length: int = text.length()
	_announcement_label.add_theme_font_size_override("font_size", (32 if length < 30 else 24) if big else (22 if length < 40 else 18))
	_announcement_band.set_shader_parameter("tint", color)
	_announcement_box.pivot_offset = _announcement_box.size * 0.5
	_announcement_box.scale = Vector2.ONE * (1.35 if big else 1.0)
	_announcement_box.modulate.a = 0.0
	_announcement_tween = create_tween()
	_announcement_tween.set_parallel()
	_announcement_tween.tween_property(_announcement_box, "modulate:a", 1.0, 0.14)
	_announcement_tween.tween_property(_announcement_box, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_announcement_tween.tween_method(func(v: float) -> void: _announcement_band.set_shader_parameter("open", v), 0.1, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_announcement_tween.chain().tween_interval(2.4 if big else 1.8)
	_announcement_tween.chain().tween_property(_announcement_box, "modulate:a", 0.0, 0.5)


## Adds a click-through row to the feed; the oldest rows are dropped.
func _add_feed_row(row: ForgedPanel, lifetime: float, flash: Color) -> void:
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.clip_contents = true
	for label: Label in row.find_children("*", "Label", true, false):
		if label.text.length() <= 3:
			continue  # Assist counters keep their natural width.
		label.clip_text = true
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.custom_minimum_size.x = 16
	_kill_feed_box.add_child(row)
	while _kill_feed_box.get_child_count() > 6:
		var oldest: Node = _kill_feed_box.get_child(0)
		_kill_feed_box.remove_child(oldest)
		oldest.queue_free()
	row.modulate.a = 0.0
	var tween := row.create_tween()
	tween.tween_property(row, "modulate:a", 1.0, 0.18)
	tween.parallel().tween_method(func(v: float) -> void: row.dress("light", Color(flash, v)), 1.0, 0.25, 0.7)
	tween.tween_interval(lifetime)
	tween.tween_property(row, "modulate:a", 0.0, 0.5)
	tween.tween_callback(row.queue_free)


func _feed_row(tint: Color, mine: bool) -> ForgedPanel:
	var row := ForgedPanel.make(4, 8.0, 0.0, Color(tint, 0.25))
	row.dress("border", 1.2)
	row.dress("gold", UITheme.GOLD if mine else tint.darkened(0.15))
	var line := UI.hbox(6)
	line.name = "Line"
	var inset := UI.margin(0)
	inset.add_theme_constant_override("margin_left", 5)
	inset.add_theme_constant_override("margin_right", 5)
	inset.add_child(line)
	row.add_child(inset)
	return row


func _feed_face(champion_id: String, team: int) -> Control:
	var badge := HeroBadge.make(26.0, 0.0, GameConst.team_color(team).lightened(0.2), false)
	badge.face.texture = UI.champion_portrait(champion_id) if not champion_id.is_empty() else null
	badge.visible = badge.face.texture != null
	return badge


func _on_kill_feed(entry: Dictionary) -> void:
	var tint: Color = GameConst.team_color(int(entry["killer_team"]))
	var mine: bool = _champion != null and _champion.player_name in [String(entry["killer"]), String(entry["victim"])]
	var row := _feed_row(tint, mine)
	var line := row.find_child("Line", true, false) as HBoxContainer
	line.add_child(_feed_face(String(entry.get("killer_champion", "")), int(entry["killer_team"])))
	line.add_child(UI.label(String(entry["killer"]), 13, tint.lightened(0.35), true))
	if int(entry.get("assists", 0)) > 0:
		line.add_child(UI.label("+%d" % int(entry["assists"]), 11, UITheme.TEXT_DIM))
	var cause: String = entry.get("cause", "")
	if cause.is_empty():
		line.add_child(Glyph.make("swords", 16, UITheme.ACCENT if mine else UITheme.TEXT))
	else:
		line.add_child(UI.texture_rect(DeathRecap.picture_of(cause), Vector2(20, 20)))
	var victim := UI.label(String(entry["victim"]), 13, GameConst.team_color(int(entry["victim_team"])).lightened(0.35), true)
	victim.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(victim)
	line.add_child(_feed_face(String(entry.get("victim_champion", "")), int(entry["victim_team"])))
	_add_feed_row(row, 6.0, tint)


func _on_phase_changed(phase: int) -> void:
	if phase == Game.Phase.ENDED:
		_shop_modal.visible = false
		_scoreboard_modal.visible = false
		$OverheadOverlay.visible = false
		if _announcement_tween:
			_announcement_tween.kill()
		for part: Control in _chrome:
			create_tween().set_ignore_time_scale().tween_property(part, "modulate:a", 0.0, 0.6)
			part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_game_over_modal.open(_champion != null and _champion.team == _game.winner_team, _champion, _game)


func _on_command_failed(slot: int, reason: String) -> void:
	var text: String = reason
	match reason:
		"cooldown": text = "Not ready yet"
		"mana": text = "Not enough mana"
		"stunned": text = "You are stunned"
		"no_target": text = "Needs a target"
		"not_learned": text = "Not learned yet"
		"rooted": text = "You are rooted"
		"silenced": text = "You are silenced"
		"cards_wait": text = "Choose it in your base or while you are down"
		"not_in_base": text = "You can buy in your base or while you are down"
		"not_enough_gold": text = "Not enough gold"
		"inventory_full": text = "Your bag is full"
		"already_owned": text = "You already have one"
		"one_pair": text = "One pair of boots is enough"
		"nothing_to_undo": text = "There is nothing to take back"
		"invalid": return
	if slot >= Champion.ITEM_SLOT:
		_item_slots[clampi(slot - Champion.ITEM_SLOT, 0, 5)].refuse()
	elif slot >= Champion.SPELL_SLOT:
		_spell_slots[clampi(slot - Champion.SPELL_SLOT, 0, 1)].refuse()
	elif slot >= 0 and slot < _slots.size():
		_slots[slot].refuse()
	if _notice_tween:
		_notice_tween.kill()
	_notice_label.text = text
	_notice_label.modulate.a = 1.0
	_notice_tween = create_tween()
	_notice_tween.tween_interval(0.9)
	_notice_tween.tween_property(_notice_label, "modulate:a", 0.0, 0.35)


func _on_ping_received(sender_name: String, sender_team: int, ping_type: int, world_pos: Vector3) -> void:
	var tint: Color = GameConst.ping_color(ping_type)
	_active_pings.append({"pos": world_pos, "color": tint, "type": ping_type, "time_left": 4.0})
	var row := _feed_row(tint, false)
	var line := row.find_child("Line", true, false) as HBoxContainer
	line.add_child(UI.label(sender_name, 13, GameConst.team_color(sender_team).lightened(0.35), true))
	var sign := UI.texture_rect(GameConst.ping_sign(ping_type), Vector2(18, 18))
	sign.modulate = tint.lightened(0.2)
	line.add_child(sign)
	line.add_child(UI.label(GameConst.ping_label(ping_type), 13, tint.lightened(0.2), true))
	_add_feed_row(row, 4.5, tint)
