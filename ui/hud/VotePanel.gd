class_name VotePanel
extends Control
## "Give up?" above the map, for as long as the own team votes on it. One stone for every person in the team.

const SIZE := Vector2(222.0, 116.0)
const YES := Color(0.42, 0.86, 0.46)
const NO := Color(1.0, 0.36, 0.30)

var _give_up: GiveUp
var _buttons: HBoxContainer
var _thanks: Label
var _ink: Control  # Above the panel, which covers what this node draws itself.


func _init(give_up: GiveUp) -> void:
	_give_up = give_up
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(UI.full_rect(ForgedPanel.make(8, 10.0, 0.0)))
	var heading: Label = UI.outlined(UI.title("GIVE UP?", 16), 4)
	heading.position = Vector2(16.0, 10.0)
	add_child(heading)
	_buttons = UI.hbox(8)
	_buttons.position = Vector2(14.0, 42.0)
	_buttons.add_child(ForgedButton.make("YES", func() -> void: _give_up.say(true), Vector2(93.0, 38.0), 14))
	_buttons.add_child(ForgedButton.make("FIGHT ON", func() -> void: _give_up.say(false), Vector2(93.0, 38.0), 14, true))
	add_child(_buttons)
	_thanks = UI.label("Your vote is counted.", 14, UITheme.TEXT)
	_thanks.position = Vector2(16.0, 50.0)
	add_child(_thanks)
	_ink = UI.full_rect(Control.new())
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink.draw.connect(_paint)
	add_child(_ink)
	_give_up.changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	visible = not _give_up.vote.is_empty()
	_buttons.visible = not _give_up.has_voted
	_thanks.visible = _give_up.has_voted


func _process(_delta: float) -> void:
	if visible:
		_ink.queue_redraw()


func _paint() -> void:
	var vote: Dictionary = _give_up.vote
	if vote.is_empty():
		return
	for i: int in range(int(vote["people"])):
		var at := Vector2(SIZE.x - 20.0 - 20.0 * (int(vote["people"]) - 1 - i), 23.0)
		var tint: Color = YES if i < int(vote["yes"]) else NO if i >= int(vote["people"]) - int(vote["no"]) else Color(0.10, 0.14, 0.22)
		_ink.draw_circle(at, 7.0, tint, true, -1.0, true)
		_ink.draw_arc(at, 7.0, 0.0, TAU, 24, UITheme.GOLD, 1.4, true)
	var track := Rect2(16.0, SIZE.y - 17.0, SIZE.x - 32.0, 4.0)
	_ink.draw_rect(track, Color(0.0, 0.0, 0.0, 0.55))
	track.size.x *= clampf(float(vote["left"]) / GiveUp.LASTS, 0.0, 1.0)
	_ink.draw_rect(track, UITheme.GOLD)
