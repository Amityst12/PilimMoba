class_name VoiceBooth
extends ForgedPanel
## Recording booth: choose a hero, press RECORD beside a moment and say the line. It is played back at once and reaches the
## others the next time you are in a lobby together.

signal closed


## The shape of a clip, or of what the microphone hears.
class Wave:
	extends Control

	const BARS: int = 48

	var bars := PackedFloat32Array()
	var played: float = 0.0
	var tint: Color = UITheme.GOLD

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.02, 0.06, 0.55))
		if bars.is_empty():
			draw_line(Vector2(8.0, size.y * 0.5), Vector2(size.x - 8.0, size.y * 0.5), Color(UITheme.TEXT, 0.16), 1.5)
		var step: float = (size.x - 12.0) / BARS
		for i: int in range(bars.size()):
			var tall: float = clampf(bars[i], 0.05, 1.0) * (size.y - 8.0)
			draw_rect(Rect2(6.0 + i * step, (size.y - tall) * 0.5, step - 1.6, tall), Color.WHITE if float(i) / BARS < played else tint)


var microphone := Microphone.new()

var _hero: String = ""
var _moment: String = ""  # What is being recorded.
var _breath: float = 0.0  # Time to stop clicking before the recording starts.
var _playing: String = ""
var _playing_for: float = 0.0
var _playing_time: float = 0.0
var _slots: Dictionary = {}
var _counts: Dictionary = {}
var _rows: Dictionary = {}
var _stage := HeroStage.new()
var _model: RiggedChampionModel
var _name: Label
var _status: Label


func _ready() -> void:
	custom_minimum_size = Vector2(1080.0, 640.0)
	forge(18, 18.0, 0.8, Color(0.25, 0.65, 1.0, 0.12))
	var box := UI.vbox(9)
	add_child(box)

	var top := UI.hbox(18)
	box.add_child(top)
	top.add_child(UI.gild(UI.title("VOICES", 26), 34.0))
	var hint := UI.label("Choose your hero and record his lines. Everybody you meet in a lobby gets them.", 14, Color(UITheme.TEXT, 0.8))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(hint)
	top.add_child(ForgedButton.make("CLOSE", close, Vector2(110.0, 36.0), 15))
	box.add_child(HSeparator.new())

	var heroes := UI.hbox(22)
	heroes.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(heroes)
	for data: ChampionData in ChampionDB.all():
		heroes.add_child(_build_card(data))

	var body := UI.hbox(20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(body)
	var left := UI.vbox(2)
	left.custom_minimum_size.x = 306.0
	body.add_child(left)
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(_stage)
	_name = UI.label("", 22, UITheme.TEXT, true)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_name)
	var lines := UI.vbox(5)
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(lines)
	for moment: String in Voices.MOMENTS:
		lines.add_child(_build_row(moment))

	_status = UI.label("Press RECORD, say your line, press STOP.", 14, UITheme.ICE, true)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_status)
	_choose(Settings.last_champion if StringName(Settings.last_champion) in ChampionDB.IDS else String(ChampionDB.default_id()))


func _exit_tree() -> void:
	if not _moment.is_empty() and _breath <= 0.0:
		microphone.stop()
	Music.silent = false
	Voices.hush()


func close() -> void:
	closed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		close()


func _build_card(data: ChampionData) -> Control:
	var card := Button.new()
	card.flat = true
	card.focus_mode = Control.FOCUS_NONE
	card.custom_minimum_size = Vector2(66.0, 88.0)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for look: String in ["normal", "hover", "pressed"]:
		card.add_theme_stylebox_override(look, StyleBoxEmpty.new())
	var slot := AbilitySlot.make(66.0)
	slot.show_icon(data.portrait, data.color, "")
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(slot)
	var count := UI.label("", 13, UITheme.TEXT, true)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count.position = Vector2(0.0, 68.0)
	count.size = Vector2(66.0, 18.0)
	card.add_child(count)
	card.pressed.connect(func() -> void:
		Sfx.play("click", -6.0)
		_choose(String(data.id)))
	_slots[String(data.id)] = card
	_counts[String(data.id)] = count
	return card


func _build_row(moment: String) -> Control:
	var row := UI.hbox(10)
	var text := UI.vbox(0)
	text.custom_minimum_size.x = 260.0
	text.alignment = BoxContainer.ALIGNMENT_CENTER
	text.add_child(UI.label(Voices.MOMENTS[moment][0], 16, UITheme.GOLD, true))
	text.add_child(UI.label(Voices.MOMENTS[moment][1], 12, Color(UITheme.TEXT, 0.72)))
	row.add_child(text)
	var wave := Wave.new()
	wave.custom_minimum_size = Vector2(150.0, 46.0)
	wave.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(wave)
	var play := ForgedButton.make("PLAY", _play.bind(moment), Vector2(76.0, 40.0), 13)
	var record := ForgedButton.make("RECORD", _on_record.bind(moment), Vector2(104.0, 40.0), 13, true)
	var erase := ForgedButton.make("X", _on_erase.bind(moment), Vector2(40.0, 40.0), 13)
	erase.tooltip_text = "Delete this line, for everybody"
	for button: ForgedButton in [play, record, erase]:
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(button)
	_rows[moment] = {"wave": wave, "play": play, "record": record, "erase": erase}
	return row


func _choose(hero: String) -> void:
	if not _moment.is_empty():
		return
	Voices.hush()
	_playing = ""
	_hero = hero
	var data: ChampionData = ChampionDB.get_champion(StringName(hero))
	_name.text = data.display_name
	_model = _stage.show_hero(data, data.color, Settings.look_of(data.id))
	for moment: String in _rows:
		_show_shape(moment)
	_refresh()


func _refresh() -> void:
	for hero: String in _counts:
		var ready: int = 0
		for moment: String in Voices.MOMENTS:
			ready += 1 if Voices.has("%s/%s" % [hero, moment]) else 0
		(_counts[hero] as Label).text = "%d / %d" % [ready, Voices.MOMENTS.size()]
		(_slots[hero] as Control).modulate = Color.WHITE if hero == _hero else Color(0.62, 0.66, 0.78)
	for moment: String in _rows:
		var row: Dictionary = _rows[moment]
		var recorded: bool = Voices.has("%s/%s" % [_hero, moment])
		var busy: bool = not _moment.is_empty()
		(row["play"] as Button).disabled = not recorded or busy
		(row["erase"] as Button).disabled = not recorded or busy
		(row["record"] as Button).disabled = busy and moment != _moment
		(row["record"] as Button).text = "STOP" if moment == _moment else "RECORD"


func _show_shape(moment: String) -> void:
	var wave := _rows[moment]["wave"] as Wave
	wave.bars = PackedFloat32Array()
	wave.played = 0.0
	wave.tint = UITheme.GOLD
	var stream: AudioStream = Voices.clip("%s/%s" % [_hero, moment])
	if stream:
		var playback: AudioStreamPlayback = stream.instantiate_playback()
		playback.start()
		var share: int = int(stream.get_length() * AudioServer.get_mix_rate() / Wave.BARS)
		for i: int in range(Wave.BARS):
			var frames: PackedVector2Array = playback.mix_audio(1.0, share)
			var peak: float = 0.0
			for j: int in range(0, frames.size(), 5):
				peak = maxf(peak, absf(frames[j].x))
			wave.bars.append(sqrt(peak))
	wave.queue_redraw()


func _play(moment: String) -> void:
	_playing = moment
	_playing_time = 0.0
	_playing_for = Voices.rehearse(_hero, moment)
	if _model == null or _playing_for <= 0.0:
		return
	var data: ChampionData = ChampionDB.get_champion(StringName(_hero))
	if moment in ["taunt", "victory"]:
		_model.dance(_playing_for + 0.6)
	elif moment in ["ult", "kill", "multi"]:
		_model.trigger_ability(data.abilities[3 if moment == "ult" else 0])


func _on_record(moment: String) -> void:
	if not _moment.is_empty():
		_finish()
		return
	Voices.hush()
	Music.silent = true  # Or the microphone hears the music.
	_moment = moment
	_breath = 0.35
	var wave := _rows[moment]["wave"] as Wave
	wave.bars = PackedFloat32Array()
	wave.played = 0.0
	wave.tint = Color(1.0, 0.36, 0.28)
	wave.queue_redraw()
	_tell("Say it now!  STOP when you are done.", UITheme.GOLD)
	_refresh()


func _on_erase(moment: String) -> void:
	Voices.hush()
	Voices.erase("%s/%s" % [_hero, moment])
	_show_shape(moment)
	_refresh()
	_tell("Deleted.", UITheme.ICE)


func _process(delta: float) -> void:
	if not _playing.is_empty():
		_playing_time += delta
		var wave := _rows[_playing]["wave"] as Wave
		wave.played = _playing_time / maxf(_playing_for, 0.01)
		if wave.played >= 1.0:
			wave.played = 0.0
			_playing = ""
		wave.queue_redraw()
	if _moment.is_empty():
		return
	if _breath > 0.0:
		_breath -= delta
		if _breath <= 0.0 and not microphone.start():
			_moment = ""
			Music.silent = false
			_tell("No microphone answers. Is one plugged in and chosen in the Windows sound settings?", Color(1.0, 0.45, 0.4))
			_refresh()
		return
	microphone.listen(delta)
	var live := _rows[_moment]["wave"] as Wave
	var reached: int = mini(Wave.BARS, 1 + int(microphone.seconds / Voices.LONGEST * Wave.BARS))
	while live.bars.size() < reached:
		live.bars.append(0.0)
	live.bars[-1] = maxf(live.bars[-1], sqrt(microphone.level))
	live.queue_redraw()
	if microphone.seconds >= Voices.LONGEST:
		_finish()


func _finish() -> void:
	var moment: String = _moment
	var sound: AudioStreamWAV = microphone.stop() if _breath <= 0.0 else null
	_moment = ""
	Music.silent = false
	if sound == null:
		_tell("Nothing was heard. Check that Windows lets apps use the microphone (Settings > Privacy > Microphone).", Color(1.0, 0.45, 0.4))
	elif Voices.record("%s/%s" % [_hero, moment], sound):
		_tell("Saved. Record it again if you can do better!", UITheme.ICE)
		_play(moment)
	else:
		_tell("The line could not be saved.", Color(1.0, 0.45, 0.4))
	_show_shape(moment)
	_refresh()


func _tell(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)
