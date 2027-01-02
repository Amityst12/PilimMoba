class_name SettingsPanel
extends ForgedPanel
## Settings window shared by the main menu and the in-game menu.

signal closed


func _ready() -> void:
	custom_minimum_size = Vector2(900, 0)
	forge(18, 18.0, 0.8, Color(0.25, 0.65, 1.0, 0.12))
	var page := UI.vbox(10)
	add_child(page)
	page.add_child(UI.gild(UI.title("SETTINGS", 26), 34.0))
	page.add_child(HSeparator.new())
	# Side by side: one long column would not fit on the screen.
	var columns := UI.hbox(30)
	page.add_child(columns)
	var box := _column(columns)

	# --- Video / Display (Strict 16:9) ---
	box.add_child(UI.label("DISPLAY (16:9)", 13, UITheme.ACCENT, true))
	box.add_child(_dropdown_row("Display Mode", Settings.WINDOW_MODES, Settings.window_mode_idx, func(idx: int) -> void:
		Settings.window_mode_idx = idx
		Settings.apply()
		Settings.save_settings()))

	var resolution_row := _dropdown_row("Resolution", Settings.RESOLUTION_LABELS_16_9, Settings.resolution_idx, func(idx: int) -> void:
		Settings.resolution_idx = idx
		Settings.apply()
		Settings.save_settings())
	var resolution_option: OptionButton = resolution_row.get_child(1) as OptionButton
	for i: int in range(resolution_option.item_count):
		if not Settings.resolution_fits(i):
			resolution_option.set_item_text(i, Settings.RESOLUTION_LABELS_16_9[i] + " (too large)")
			resolution_option.set_item_disabled(i, Settings.window_mode_idx == 0 and i != Settings.resolution_idx)
	box.add_child(resolution_row)

	box.add_child(_dropdown_row("Graphics", Settings.QUALITY_LABELS, Settings.graphics_quality, func(idx: int) -> void:
		Settings.set_quality(idx)
		Settings.save_settings()))
	box.add_child(_toggle_row("Keep Mouse in Full Screen", Settings.keep_mouse, func(v: bool) -> void:
		Settings.keep_mouse = v
		Settings.save_settings()))
	box.add_child(_toggle_row("V-Sync", Settings.vsync, func(v: bool) -> void:
		Settings.vsync = v
		Settings.apply()
		Settings.save_settings()))
	box.add_child(_toggle_row("Show FPS / Ping", Settings.show_fps, func(v: bool) -> void:
		Settings.show_fps = v
		Settings.save_settings()))
	box.add_child(_dropdown_row("Mouse Pointer", ["Usual size", "Large", "Huge"] as Array[String], Settings.pointer_size, func(idx: int) -> void:
		Settings.pointer_size = idx
		UICursor.redraw()
		Settings.save_settings()))

	box.add_child(_dropdown_row("Hero Outline", ["Off", "Thin", "Strong"] as Array[String], Settings.hero_line, func(idx: int) -> void:
		Settings.hero_line = idx
		ModelLib.apply_line()
		Settings.save_settings()))

	# --- Audio ---
	box = _column(columns)
	box.add_child(UI.label("AUDIO", 13, UITheme.ACCENT, true))
	box.add_child(_slider_row("Master Volume", Settings.master_volume, func(v: float) -> void:
		Settings.master_volume = v
		Settings.apply()))
	box.add_child(_slider_row("Music Volume", Settings.music_volume, func(v: float) -> void:
		Settings.music_volume = v))
	box.add_child(_slider_row("Effects Volume", Settings.sfx_volume, func(v: float) -> void:
		Settings.sfx_volume = v))
	box.add_child(_slider_row("Announcer Volume", Settings.announcer_volume, func(v: float) -> void:
		Settings.announcer_volume = v))
	box.add_child(_slider_row("Friends' Voices", Settings.voice_volume, func(v: float) -> void:
		Settings.voice_volume = v))
	var gap := Control.new()
	gap.custom_minimum_size.y = 6.0
	box.add_child(gap)
	box.add_child(UI.label("IN THE MATCH", 13, UITheme.ACCENT, true))
	box.add_child(_dropdown_row("Skill Bar", Settings.HOTBAR_LABELS, Settings.hotbar_size, func(idx: int) -> void:
		Settings.hotbar_size = idx
		Settings.hotbar_changed.emit()
		Settings.save_settings()))

	# --- Gameplay ---
	page.add_child(HSeparator.new())
	page.add_child(UI.label("GAMEPLAY", 13, UITheme.ACCENT, true))
	box = GridContainer.new()
	(box as GridContainer).columns = 2
	box.add_theme_constant_override("h_separation", 30)
	box.add_theme_constant_override("v_separation", 6)
	page.add_child(box)
	box.add_child(_toggle_row("Quick cast (hold Shift to aim)", Settings.quick_cast, func(v: bool) -> void:
		Settings.quick_cast = v))
	box.add_child(_toggle_row("Camera locked to champion (%s)" % Keys.label("camera_lock"), Settings.camera_locked, func(v: bool) -> void:
		Settings.camera_locked = v
		if Game.current and Game.current.camera_rig:
			Game.current.camera_rig.locked = v))
	box.add_child(_slider_row("Speed of the free camera", Settings.camera_speed, func(v: float) -> void:
		Settings.camera_speed = v))
	box.add_child(_toggle_row("Screen shake", Settings.screen_shake, func(v: bool) -> void:
		Settings.screen_shake = v))
	box.add_child(_toggle_row("My team is always blue (next match)", Settings.own_team_blue, func(v: bool) -> void:
		Settings.own_team_blue = v))
	box.add_child(_toggle_row("Tell me when a new version is out", Settings.look_for_updates, func(v: bool) -> void:
		Settings.look_for_updates = v))

	page.add_child(HSeparator.new())
	var last := UI.hbox(10)
	page.add_child(last)
	last.add_child(ForgedButton.make("CONTROLS", _on_controls, Vector2(150.0, 36.0), 14))
	# In-game exit button if inside a match
	if Game.current != null and is_instance_valid(Game.current):
		var leave_btn := ForgedButton.make("LEAVE THE MATCH", func() -> void:
			closed.emit()
			queue_free()
			NetworkManager.leave("Left match.")
		, Vector2(190.0, 36.0), 14)
		leave_btn.add_theme_color_override("font_color", Color(1.0, 0.52, 0.48))
		last.add_child(leave_btn)
		if Game.current.phase == Game.Phase.PLAYING and Game.current.local_champion != null:
			var give_up := ForgedButton.make("GIVE UP", func() -> void:
				closed.emit()
				queue_free()
				Game.current.give_up.say(true)
			, Vector2(120.0, 36.0), 14)
			give_up.tooltip_text = "Asks your team to end the match. More than half of its players have to agree."
			last.add_child(give_up)

	var close := ForgedButton.make("CLOSE", func() -> void:
		Settings.save_settings()
		closed.emit()
		queue_free()
	, Vector2(0.0, 36.0), 16, true)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	last.add_child(close)


func _column(columns: Control) -> Control:
	var box := UI.vbox(8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(box)
	return box


## The page of keys takes the place of this one until it is closed.
func _on_controls() -> void:
	var page := KeysPanel.new()
	get_parent().add_child(page)
	visible = false
	page.closed.connect(func() -> void:
		page.queue_free()
		visible = true)


func _dropdown_row(text: String, items: Array[String], selected_idx: int, on_select: Callable) -> Control:
	var row := UI.hbox(12)
	var l := UI.label(text)
	l.custom_minimum_size.x = 140
	row.add_child(l)
	var opt := OptionButton.new()
	opt.fit_to_longest_item = false
	for i in range(items.size()):
		opt.add_item(items[i], i)
	opt.selected = clampi(selected_idx, 0, items.size() - 1)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.focus_mode = Control.FOCUS_NONE
	opt.item_selected.connect(on_select)
	row.add_child(opt)
	return row


func _slider_row(text: String, value: float, on_change: Callable) -> Control:
	var row := UI.hbox(12)
	var l := UI.label(text)
	l.custom_minimum_size.x = 140
	row.add_child(l)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(on_change)
	row.add_child(slider)
	return row


func _toggle_row(text: String, value: bool, on_change: Callable) -> Control:
	var check := CheckButton.new()
	check.add_theme_color_override("button_unchecked_color", Color(3.2, 3.2, 3.8))  # The track of a switch that is off was hardly visible.
	check.text = text
	check.button_pressed = value
	check.focus_mode = Control.FOCUS_NONE
	check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	check.toggled.connect(on_change)
	return check
