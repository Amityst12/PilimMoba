class_name ProgressPage
extends HBoxContainer
## What the match was worth: the mastery of the hero grows, trophies are won, and the next ones come closer.

var _crest: MasteryCrest
var _bar: ProgressBar
var _rank: Label
var _sum: Label
var _gain: Dictionary = {}
var _shown: float = 0.0


func _init() -> void:
	add_theme_constant_override("separation", 26)


func refresh() -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_gain = Profile.last
	if _gain.is_empty():
		add_child(UI.label("Finish a match to see what it was worth.", 15, UITheme.TEXT_DIM))
		return
	_shown = float(_gain["before"])
	add_child(_mastery())
	add_child(_trophies())
	_show_points(_shown)


## The points of the match flow in.
func play() -> void:
	if _gain.is_empty():
		return
	var tween := create_tween().set_ignore_time_scale()
	tween.tween_interval(0.35)
	tween.tween_method(_show_points, _shown, float(_gain["after"]), 1.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _show_points(value: float) -> void:
	var before: int = _crest.level
	var sum: int = roundi(value)
	_shown = value
	var at: int = Profile.level_of(sum)
	_crest.show_level(at, Profile.way(sum))
	_bar.value = Profile.way(sum)
	_rank.text = Profile.RANKS[at]
	_sum.text = "%d / %d" % [sum, Profile.STEPS[at]] if at < Profile.STEPS.size() else "%d points" % sum
	if at > before and is_visible_in_tree() and sum > int(_gain["before"]):
		Sfx.play("levelup", -4.0)
		_crest.pivot_offset = _crest.size * 0.5
		_crest.scale = Vector2.ONE * 1.5
		_crest.create_tween().set_ignore_time_scale().tween_property(_crest, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _mastery() -> Control:
	var hero: String = _gain["hero"]
	var box := UI.vbox(8)
	box.custom_minimum_size.x = 300.0
	box.add_child(UI.title("YOUR %s" % ChampionDB.get_champion(StringName(hero)).display_name.to_upper(), 16, UITheme.GOLD))
	var top := UI.hbox(18)
	_crest = MasteryCrest.make(Profile.level_of(int(_gain["before"])), 104.0, 0.0)
	var room := UI.margin(6)
	room.add_child(_crest)
	top.add_child(room)
	var beside := UI.vbox(4)
	beside.alignment = BoxContainer.ALIGNMENT_CENTER
	beside.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rank = UI.label("", 18, UITheme.TEXT, true)
	_sum = UI.label("", 13, UITheme.TEXT_DIM)
	_bar = TrophyRow.bar(0.0, UITheme.GOLD) as ProgressBar
	_bar.custom_minimum_size.y = 9.0
	_bar.size_flags_vertical = Control.SIZE_FILL
	for part: Control in [_rank, _bar, _sum]:
		beside.add_child(part)
	top.add_child(beside)
	box.add_child(top)
	for row: Array in _gain["rows"]:
		var line := UI.hbox(8)
		line.add_child(UI.label(row[0], 14, UITheme.TEXT_DIM))
		line.add_child(UI.spacer())
		line.add_child(UI.label("+%d" % row[1], 15, UITheme.GOLD, true))
		box.add_child(line)
	if not (_gain["cards"] as Array).is_empty():
		box.add_child(UI.title("NEW IN YOUR COLLECTION", 13, UITheme.GOLD))
		var cards := UI.hbox(6)
		for id: String in _gain["cards"]:
			var card := TrophyRow.frame(AugmentDB.icon(id), AugmentDB.color(id), 42.0, true)
			card.tooltip_text = AugmentDB.display_name(id)
			cards.add_child(card)
		box.add_child(cards)
	return box


func _trophies() -> Control:
	var box := UI.vbox(9)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var won: Array = _gain.get("trophies", [])
	if not won.is_empty():
		box.add_child(UI.title("NEW TROPHY" if won.size() == 1 else "NEW TROPHIES", 16, UITheme.GOLD))
		for id: String in won.slice(0, 5):
			box.add_child(TrophyRow.make(id, 380.0))
	var next: Array = Profile.next_trophies(maxi(5 - won.size(), 0))
	if not next.is_empty():
		box.add_child(UI.title("COMING UP", 16, UITheme.GOLD))
		for id: String in next:
			box.add_child(TrophyRow.make(id, 380.0))
	return box
