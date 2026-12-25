class_name SettingsPanel
extends ForgedPanel
## Settings window shared by the main menu and the in-game menu.

signal closed


func _ready() -> void:
	custom_minimum_size = Vector2(460, 0)
	forge(18, 18.0, 0.8, Color(0.25, 0.65, 1.0, 0.12))
	var box := UI.vbox(9)
	add_child(box)
	box.add_child(UI.gild(UI.title("SETTINGS", 26), 34.0))
	box.add_child(HSeparator.new())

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
	box.add_child(_toggle_row("V-Sync", Settings.vsync, func(v: bool) -> void:
		Settings.vsync = v
		Settings.apply()
		Settings.save_settings()))
	box.add_child(_toggle_row("Show FPS / Ping", Settings.show_fps, func(v: bool) -> void:
		Settings.show_fps = v
		Settings.save_settings()))

	box.add_child(HSeparator.new())

	# --- Audio ---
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

	box.add_child(HSeparator.new())

	# --- Gameplay ---
	box.add_child(UI.label("GAMEPLAY", 13, UITheme.ACCENT, true))
	box.add_child(_toggle_row("Quick cast (hold Shift to aim)", Settings.quick_cast, func(v: bool) -> void:
		Settings.quick_cast = v))
	box.add_child(_toggle_row("Camera locked to champion (%s)" % Keys.label("camera_lock"), Settings.camera_locked, func(v: bool) -> void:
		Settings.camera_locked = v
		if Game.current and Game.current.camera_rig:
			Game.current.camera_rig.locked = v))
	box.add_child(_toggle_row("Screen shake", Settings.screen_shake, func(v: bool) -> void:
		Settings.screen_shake = v))
	box.add_child(_toggle_row("My team is always blue (from the next match on)", Settings.own_team_blue, func(v: bool) -> void:
		Settings.own_team_blue = v))
	box.add_child(_toggle_row("Tell me when a new version is out", Settings.look_for_updates, func(v: bool) -> void:
		Settings.look_for_updates = v))

	box.add_child(HSeparator.new())

	# In-game exit button if inside a match
	if Game.current != null and is_instance_valid(Game.current):
		var leave_btn := ForgedButton.make("LEAVE THE MATCH", func() -> void:
			closed.emit()
			queue_free()
			NetworkManager.leave("Left match.")
		, Vector2(0.0, 32.0), 14)
		leave_btn.add_theme_color_override("font_color", Color(1.0, 0.52, 0.48))
		box.add_child(leave_btn)

	var close := ForgedButton.make("CLOSE", func() -> void:
		Settings.save_settings()
		closed.emit()
		queue_free()
	, Vector2(0.0, 36.0), 16, true)
	var controls := ForgedButton.make("CONTROLS", _on_controls, Vector2(150.0, 36.0), 14)
	var last := UI.hbox(8)
	close.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	last.add_child(controls)
	last.add_child(close)
	box.add_child(last)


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
	l.custom_minimum_size.x = 160
	row.add_child(l)
	var opt := OptionButton.new()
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
	l.custom_minimum_size.x = 160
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
	check.text = text
	check.button_pressed = value
	check.focus_mode = Control.FOCUS_NONE
	check.toggled.connect(on_change)
	return check
