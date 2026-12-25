class_name DeathRecap
extends VBoxContainer
## How the own hero fell: who hit it in the last seconds, with what, and how hard.

const MOST_CARDS: int = 4
const MOST_BLOWS: int = 5
const KINDS: Dictionary = {-1: ["Minions", "minion"], -2: ["War elephant", "minion"], -3: ["Tower", "tower"], 0: ["Fountain", "tower"]}
const TYPE_NAMES: Array[String] = ["physical", "magic", "true"]

static var _names: Dictionary = {}
static var _pictures: Dictionary = {}

var _title: Label
var _cards: HBoxContainer
var _bar: HBoxContainer


func _init() -> void:
	add_theme_constant_override("separation", 5)
	alignment = BoxContainer.ALIGNMENT_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_title = UI.outlined(UI.label("", 15, Color(1.0, 0.78, 0.66), true), 5)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_title)
	_cards = UI.hbox(8)
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cards)
	_bar = UI.hbox(2)
	_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)


## `rows`: [net id of a hero or a kind of unit, [[cause, damage type, amount], ...]], see Game._tell_fall.
func tell(killer: int, rows: Array, game: Game) -> void:
	for old: Node in _cards.get_children() + _bar.get_children():
		old.get_parent().remove_child(old)
		old.queue_free()
	var sums: Array = []
	var all: float = 0.0
	var by_type: Array[float] = [0.0, 0.0, 0.0]
	for row: Array in rows:
		var sum: float = 0.0
		for blow: Array in row[1]:
			sum += blow[2]
			by_type[clampi(blow[1], 0, 2)] += blow[2]
		sums.append([sum, row])
		all += sum
	if all <= 0.0:
		return
	sums.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	_title.text = "%s brought you down" % _name_of(killer, game)
	for entry: Array in sums.slice(0, MOST_CARDS):
		_cards.add_child(_card(entry[1], entry[0], entry[0] / all, entry[1][0] == killer, game))
	for i: int in range(3):
		if by_type[i] < all * 0.02:
			continue
		var part := ColorRect.new()
		part.color = Color(GameConst.damage_type_color(i), 0.85)
		part.custom_minimum_size = Vector2(maxf(4.0, 420.0 * by_type[i] / all), 14.0)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar.add_child(part)
		if by_type[i] > all * 0.2:
			var share := UI.label("%d%% %s" % [roundi(100.0 * by_type[i] / all), TYPE_NAMES[i]], 10, Color(0.05, 0.06, 0.09), true)
			UI.full_rect(share)
			share.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			share.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			part.add_child(share)
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.35).set_delay(0.5)


func _name_of(id: int, game: Game) -> String:
	var hero := game.get_entity(id) as Champion if id > 0 and game else null
	return hero.player_name if hero else String(KINDS.get(mini(id, 0), KINDS[-1])[0])


func _card(row: Array, sum: float, share: float, is_killer: bool, game: Game) -> Control:
	var card := ForgedPanel.make(7, 9.0, 0.0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_killer:
		card.dress("border", Color(1.0, 0.36, 0.28))
	var column := UI.vbox(4)
	card.add_child(column)
	var top := UI.hbox(7)
	column.add_child(top)
	var hero := game.get_entity(row[0]) as Champion if int(row[0]) > 0 and game else null
	if hero:
		top.add_child(UI.texture_rect(UI.champion_portrait(hero.champion_id), Vector2(34, 34)))
	else:
		top.add_child(Glyph.make(KINDS.get(mini(int(row[0]), 0), KINDS[-1])[1], 34.0, Color(0.86, 0.72, 0.56)))
	var texts := UI.vbox(-2)
	top.add_child(texts)
	texts.add_child(UI.label(_name_of(row[0], game), 13, UITheme.TEXT, true))
	texts.add_child(UI.label("%d  (%d%%)" % [roundi(sum), roundi(100.0 * share)], 13, Color(1.0, 0.62, 0.50), true))
	var line := UI.hbox(5)
	column.add_child(line)
	var blows: Array = (row[1] as Array).duplicate()
	blows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	for blow: Array in blows.slice(0, MOST_BLOWS):
		var one := UI.vbox(0)
		one.tooltip_text = title_of(blow[0])
		line.add_child(one)
		var picture := UI.texture_rect(picture_of(blow[0]), Vector2(28, 28))
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		one.add_child(picture)
		var number := UI.label(str(roundi(blow[2])), 11, GameConst.damage_type_color(blow[1]).lightened(0.25), true)
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		one.add_child(number)
	return card


## The picture of what a blow came from: an ability, a spell, an item, an augment or a basic attack.
static func picture_of(cause: String) -> Texture2D:
	_learn()
	if SpellDB.exists(cause):
		return SpellDB.icon(cause)
	if AugmentDB.exists(cause):
		return AugmentDB.icon(cause)
	if ItemDB.exists(cause):
		return ItemDB.icon(cause)
	return _pictures.get(cause, _pictures[""])


static func title_of(cause: String) -> String:
	_learn()
	if SpellDB.exists(cause):
		return SpellDB.display_name(cause)
	if AugmentDB.exists(cause):
		return AugmentDB.display_name(cause)
	if ItemDB.exists(cause):
		return ItemDB.display_name(cause)
	return _names.get(cause, "Basic attack")


## The abilities of all heroes by their names in the damage books.
static func _learn() -> void:
	if not _pictures.is_empty():
		return
	_pictures[""] = load("res://assets/icons/stats/ad.svg")
	for data: ChampionData in ChampionDB.all():
		for ability: AbilityData in data.abilities:
			_pictures[String(ability.style_id())] = ability.icon
			_names[String(ability.style_id())] = ability.display_name
		if data.passive:
			_pictures[String(data.passive.id)] = data.passive.icon
			_names[String(data.passive.id)] = data.passive.display_name
