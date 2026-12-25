class_name ReplayFilm
extends Control
## What lies over the play of the match: first a card with the star, then two black bars and who did what.

const BAR: float = 56.0
const DEAF: float = 0.9  # Whoever is still clicking from the match does not skip it by accident.

var _replay: Replay
var _bars: Array[Control] = []
var _card: Control
var _line: ColorRect
var _fallen: HBoxContainer
var _born: float = 0.0


static func over(replay: Replay) -> ReplayFilm:
	var film := ReplayFilm.new()
	film._replay = replay
	return film


func _ready() -> void:
	UI.full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_born = Time.get_ticks_msec() * 0.001
	var star: Champion = _replay.star()
	var tint: Color = GameConst.team_color(star.team).lightened(0.35)
	var words: String = String(_replay.clip["words"])
	for top: bool in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = 0.0 if top else -BAR
		bar.offset_bottom = BAR if top else 0.0
		add_child(bar)
		_bars.append(bar)
	_bars[0].add_child(_row([["REPLAY", 14, UITheme.GOLD]], [["CLICK TO SKIP", 12, UITheme.TEXT_DIM]]))
	_bars[1].add_child(_row([["PLAY OF THE MATCH", 14, UITheme.GOLD], [star.player_name, 22, Color.WHITE], [words, 14, tint]], []))
	_fallen = UI.hbox(8)
	_fallen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fallen.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bars[1].get_child(0).add_child(_fallen)
	_line = ColorRect.new()
	_line.color = UITheme.GOLD
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_bars[1].add_child(_line)
	_make_card(star, words, tint)
	_replay.struck.connect(_on_struck)
	_replay.finished.connect(_leave, CONNECT_ONE_SHOT)


## The faces of those who fall, one after the other.
func _on_struck(victim: Champion) -> void:
	var face := HeroBadge.make(42.0, 0.0, GameConst.team_color(victim.team).lightened(0.2), false)
	face.face.texture = UI.champion_portrait(victim.champion_id)
	face.pivot_offset = Vector2(21.0, 21.0)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fallen.add_child(face)
	var tween := face.create_tween().set_parallel().set_ignore_time_scale()
	tween.tween_property(face, "scale", Vector2.ONE, 0.28).from(Vector2.ONE * 2.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(face, "modulate", Color(1.0, 0.55, 0.5), 0.5).from(Color(2.4, 2.4, 2.4, 0.0))


func _row(left: Array, right: Array) -> HBoxContainer:
	var row := UI.hbox(20)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.full_rect(row)
	row.offset_left = 34.0
	row.offset_right = -34.0
	for part: Array in left:
		row.add_child(UI.label(part[0], part[1], part[2], true))
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	for part: Array in right:
		row.add_child(UI.label(part[0], part[1], part[2], true))
	for part: Node in row.get_children():
		(part as Control).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return row


## The picture of the star fills the screen, the film begins behind it, and it is pulled away like a curtain.
func _make_card(star: Champion, words: String, tint: Color) -> void:
	_card = UI.full_rect(Control.new())
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.clip_contents = true
	add_child(_card)
	var art := UI.full_rect(TextureRect.new()) as TextureRect
	art.texture = star.data.get_splash_art()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.pivot_offset = get_viewport_rect().size * 0.5
	_card.add_child(art)
	var shade := UI.full_rect(TextureRect.new()) as TextureRect
	var ramp := GradientTexture2D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.set_color(0, Color(0.01, 0.015, 0.035, 0.94))
	ramp.gradient.set_color(1, Color(0.01, 0.015, 0.035, 0.05))
	ramp.gradient.set_offset(1, 0.72)
	shade.texture = ramp
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(shade)
	var text := UI.vbox(4)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	text.offset_left = 74.0
	text.offset_top = -110.0
	text.add_child(UI.gild(UI.title("PLAY OF THE MATCH", 54), 72.0))
	var stroke := ColorRect.new()
	stroke.color = tint
	stroke.custom_minimum_size = Vector2(0.0, 3.0)
	stroke.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	text.add_child(stroke)
	text.add_child(UI.label(star.player_name, 38, Color.WHITE, true))
	text.add_child(UI.label(words, 20, tint, true))
	_card.add_child(text)
	var edge := ColorRect.new()
	edge.color = UITheme.GOLD
	edge.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	edge.offset_left = -4.0
	edge.modulate.a = 0.0
	_card.add_child(edge)
	_card.modulate.a = 0.0
	var tween := create_tween().set_parallel().set_ignore_time_scale()
	tween.tween_property(_card, "modulate:a", 1.0, 0.16)
	tween.tween_property(art, "scale", Vector2.ONE * 1.07, 2.0).from(Vector2.ONE)
	tween.tween_property(stroke, "custom_minimum_size:x", 560.0, 0.5).set_delay(0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(text, "offset_left", 74.0, 0.45).from(20.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(edge, "modulate:a", 1.0, 0.1).set_delay(Replay.CARD_TIME - 0.12)
	tween.tween_property(_card, "position:x", -get_viewport_rect().size.x - 8.0, 0.42).set_delay(Replay.CARD_TIME - 0.05) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	Sfx.play("announce", -4.0)


func _process(_delta: float) -> void:
	if _replay.playing:
		_line.size = Vector2(size.x * _replay.progress(), 2.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_skip()
	accept_event()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_SPACE, KEY_ESCAPE, KEY_ENTER]:
		get_viewport().set_input_as_handled()
		_skip()


func _skip() -> void:
	if Time.get_ticks_msec() * 0.001 - _born > DEAF:
		_replay.stop()


func _leave() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process_input(false)
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_property(self, "modulate:a", 0.0, 0.25)
	tween.tween_callback(queue_free)
