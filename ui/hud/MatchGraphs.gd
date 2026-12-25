class_name MatchGraphs
extends VBoxContainer
## The match in pictures: what every hero did, side by side, and which team was richer at what time.

## Title, and the place of the number in the report (see Game._report).
const MEASURES: Array = [["Damage to heroes", 0], ["Damage taken", 1], ["Healing", 2], ["Gold earned", 3]]

var _buttons: Array[Button] = []
var _columns: Array[VBoxContainer] = []
var _chart := LeadChart.new()
var _game: Game
var _measure: int = 0


func _init() -> void:
	add_theme_constant_override("separation", 8)
	var row := UI.hbox(6)
	add_child(row)
	for i: int in range(MEASURES.size()):
		var button := UI.button(MEASURES[i][0], func() -> void: _choose(i))
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 13)
		button.custom_minimum_size.y = 28.0
		row.add_child(button)
		_buttons.append(button)
	var sides := UI.hbox(22)
	add_child(sides)
	for i: int in range(2):
		var column := UI.vbox(4)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sides.add_child(column)
		_columns.append(column)
	add_child(UI.label("Gold lead", 13, UITheme.TEXT_DIM, true))
	_chart.custom_minimum_size.y = 138.0
	add_child(_chart)


func refresh(game: Game) -> void:
	_game = game
	if game == null:
		return
	_chart.lead = game.report.get("lead", PackedInt32Array()).duplicate()
	_chart.own = game.local_team()
	if _chart.own == GameConst.TEAM_RED:  # The server counts how far blue is ahead.
		for i: int in range(_chart.lead.size()):
			_chart.lead[i] = -_chart.lead[i]
	_chart.step = game.report.get("step", 5.0)
	_chart.towers = game.report.get("towers", [])
	_chart.queue_redraw()
	_choose(_measure)


func _choose(index: int) -> void:
	_measure = index
	for i: int in range(_buttons.size()):
		_buttons[i].set_pressed_no_signal(i == index)
	if _game == null:
		return
	var numbers: Dictionary = _game.report.get("heroes", {})
	var most: float = 1.0
	for id: int in numbers:
		most = maxf(most, float(numbers[id][MEASURES[index][1]]))
	for column: VBoxContainer in _columns:
		for old: Node in column.get_children():
			column.remove_child(old)
			old.queue_free()
	for champion: Champion in _game.champions:
		if numbers.has(champion.net_id):
			var bar := Bar.new()
			bar.setup(champion, float(numbers[champion.net_id][MEASURES[index][1]]), most)
			_columns[0 if champion.team == GameConst.TEAM_BLUE else 1].add_child(bar)


## 12400 -> "12.4k"
static func short(value: float) -> String:
	return "%.1fk" % (value / 1000.0) if absf(value) >= 1000.0 else str(roundi(value))


## One hero: portrait, name, bar and number.
class Bar extends Control:
	const FACE: float = 24.0
	const NAME: float = 104.0
	const NUMBER: float = 50.0
	var _who: Champion
	var _value: float
	var _most: float
	var _shown: float = 0.0

	func setup(champion: Champion, value: float, most: float) -> void:
		_who = champion
		_value = value
		_most = most
		custom_minimum_size = Vector2(0.0, FACE)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tooltip_text = "%s: %d" % [champion.player_name, roundi(value)]
		var player := UI.label(champion.player_name, 13, UITheme.ACCENT if champion.is_local() else UITheme.TEXT, true)
		player.position = Vector2(FACE + 7.0, 0.0)
		player.size = Vector2(NAME - 8.0, FACE)
		player.clip_text = true
		player.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		player.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(player)

	func _process(delta: float) -> void:
		if is_visible_in_tree() and _shown < 1.0:
			_shown = minf(1.0, _shown + delta / maxf(Engine.time_scale, 0.01) * 2.2)
			queue_redraw()

	func _draw() -> void:
		draw_texture_rect(UI.champion_portrait(_who.champion_id), Rect2(0.0, 0.0, FACE, FACE), false)
		var room: float = size.x - FACE - NAME - NUMBER
		var width: float = maxf(2.0, room * _value / _most * ease(_shown, 0.35))
		var look := StyleBoxFlat.new()
		look.bg_color = GameConst.team_color(_who.team)
		look.corner_radius_top_right = 4
		look.corner_radius_bottom_right = 4
		draw_style_box(look, Rect2(FACE + NAME, 6.0, width, FACE - 12.0))
		draw_string(UITheme.font(true), Vector2(FACE + NAME + width + 7.0, FACE * 0.5 + 5.0), MatchGraphs.short(_value), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.TEXT)


## The gold lead over the time: above the line blue is richer, below it red. Diamonds are fallen towers.
class LeadChart extends Control:
	var lead := PackedInt32Array()  ## Gold of the own team minus that of the enemies, every `step` seconds.
	var own: int = GameConst.TEAM_BLUE
	var step: float = 5.0
	var towers: Array = []

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		mouse_exited.connect(queue_redraw)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			queue_redraw()

	func _at(seconds: float) -> float:
		var at: float = clampf(seconds / step, 0.0, float(lead.size() - 1))
		var i: int = int(at)
		return lerpf(float(lead[i]), float(lead[mini(i + 1, lead.size() - 1)]), at - float(i))

	func _draw() -> void:
		var font: Font = UITheme.font()
		if lead.size() < 2:
			draw_string(font, Vector2(0.0, 20.0), "The match was too short", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.TEXT_DIM)
			return
		var box := Rect2(46.0, 6.0, size.x - 46.0 - 92.0, size.y - 26.0)
		var most: float = 500.0
		for value: int in lead:
			most = maxf(most, absf(float(value)))
		most = ceilf(most / 500.0) * 500.0
		var length: float = float(lead.size() - 1) * step
		var zero: float = box.get_center().y
		var high: float = box.size.y * 0.5
		var spot := func(seconds: float) -> Vector2: return Vector2(box.position.x + box.size.x * seconds / length, zero - high * _at(seconds) / most)
		for side: float in [-1.0, 1.0]:
			var y: float = zero - high * side
			draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color(1.0, 1.0, 1.0, 0.07), 1.0)
			draw_string(font, Vector2(0.0, y + 5.0), MatchGraphs.short(most), HORIZONTAL_ALIGNMENT_RIGHT, 40.0, 11, UITheme.TEXT_DIM)
		var every: int = 1 if length < 420.0 else (2 if length < 1000.0 else 5)
		for minute: int in range(0, int(length / 60.0) + 1, every):
			var x: float = box.position.x + box.size.x * float(minute) * 60.0 / length
			draw_line(Vector2(x, box.position.y), Vector2(x, box.end.y), Color(1.0, 1.0, 1.0, 0.05), 1.0)
			draw_string(font, Vector2(x - 20.0, size.y - 4.0), "%d min" % minute if minute == 0 else str(minute), HORIZONTAL_ALIGNMENT_CENTER, 40.0, 11, UITheme.TEXT_DIM)
		# A pixel at a time, so that the colour changes exactly where the lead does.
		var last: Vector2 = spot.call(0.0)
		for i: int in range(1, int(box.size.x) + 1):
			var here: Vector2 = spot.call(length * float(i) / box.size.x)
			var tint: Color = GameConst.team_color(own if here.y <= zero else GameConst.enemy_team(own))
			draw_rect(Rect2(here.x - 1.0, minf(zero, here.y), 1.0, absf(here.y - zero)), Color(tint, 0.16))
			draw_line(last, here, tint, 2.0, true)
			last = here
		draw_line(Vector2(box.position.x, zero), Vector2(box.end.x, zero), Color(1.0, 1.0, 1.0, 0.28), 1.0)
		for tower: Array in towers:
			var at: Vector2 = spot.call(clampf(float(tower[0]), 0.0, length))
			var stone := func(r: float) -> PackedVector2Array: return PackedVector2Array([at + Vector2(0.0, -r), at + Vector2(r, 0.0), at + Vector2(0.0, r), at + Vector2(-r, 0.0)])
			draw_colored_polygon(stone.call(8.0), Color(0.02, 0.03, 0.06))
			draw_colored_polygon(stone.call(5.5), GameConst.team_color(GameConst.enemy_team(int(tower[1]))).lightened(0.25))
		_say_lead(Vector2(box.end.x + 8.0, last.y), float(lead[-1]))
		var mouse: Vector2 = get_local_mouse_position()
		if Rect2(Vector2.ZERO, size).has_point(mouse) and mouse.x > box.position.x and mouse.x < box.end.x:
			var seconds: float = length * (mouse.x - box.position.x) / box.size.x
			var at: Vector2 = spot.call(seconds)
			draw_line(Vector2(at.x, box.position.y), Vector2(at.x, box.end.y), Color(1.0, 1.0, 1.0, 0.35), 1.0)
			draw_circle(at, 4.0, Color.WHITE, true, -1.0, true)
			draw_string(UITheme.font(true), Vector2(clampf(at.x - 60.0, 0.0, size.x - 120.0), box.position.y + 10.0), "%s   %s" % [GameConst.format_time(seconds), _words(_at(seconds))], HORIZONTAL_ALIGNMENT_CENTER, 120.0, 12, UITheme.TEXT)

	func _words(value: float) -> String:
		return "even" if absf(value) < 50.0 else "%s +%s" % ["You" if value > 0.0 else "They", MatchGraphs.short(absf(value))]

	func _say_lead(at: Vector2, value: float) -> void:
		draw_circle(at + Vector2(2.0, 0.0), 4.0, GameConst.team_color(own if value >= 0.0 else GameConst.enemy_team(own)), true, -1.0, true)
		draw_string(UITheme.font(true), Vector2(at.x + 11.0, clampf(at.y + 5.0, 14.0, size.y - 26.0)), _words(value), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.TEXT)
