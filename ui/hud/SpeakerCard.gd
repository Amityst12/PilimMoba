class_name SpeakerCard
extends ForgedPanel
## Shows who is talking for as long as the line lasts: the face, the name and a moving wave.

var _face: TextureRect
var _name: Label
var _wave := Control.new()
var _left: float = 0.0
var _time: float = 0.0
var _tint: Color = UITheme.GOLD


func _ready() -> void:
	forge(7, 10.0, 0.4)
	position = Vector2(14.0, 14.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	var line := UI.hbox(10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	_face = UI.texture_rect(null, Vector2(38.0, 38.0))
	line.add_child(_face)
	var side := UI.vbox(3)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(side)
	_name = UI.label("", 14, UITheme.TEXT, true)
	side.add_child(_name)
	_wave.custom_minimum_size = Vector2(120.0, 14.0)
	_wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave.draw.connect(_draw_wave)
	side.add_child(_wave)
	Voices.speaking.connect(_on_speaking)


func _on_speaking(hero: String, _moment: String, seconds: float) -> void:
	var data: ChampionData = ChampionDB.get_champion(StringName(hero))
	if data == null or Game.current == null or not Game.current.is_playing():
		return
	_face.texture = data.portrait
	_name.text = data.display_name
	_tint = data.color.lightened(0.35)
	_left = seconds


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.01)
	_left -= delta
	_time += delta
	modulate.a = move_toward(modulate.a, 1.0 if _left > 0.0 else 0.0, delta * 6.0)
	if modulate.a > 0.0:
		_wave.queue_redraw()


func _draw_wave() -> void:
	for i: int in range(20):
		var tall: float = 3.0 + 11.0 * absf(sin(_time * 9.0 + i * 0.9) * sin(_time * 4.3 + i * 0.37))
		_wave.draw_rect(Rect2(i * 6.0, (14.0 - tall) * 0.5, 3.5, tall), _tint)
