class_name AugmentPanel
extends Control
## The three augment cards. They are chosen while the hero is down or before it leaves its base, like items: then they
## open by themselves. On the battlefield a small sign says that cards are waiting. C opens and closes, 1 to 3 choose.

const WELCOME: float = 2.8  # The first cards wait until the bridge has said hello.
const CARD := Vector2(236.0, 336.0)
const GAP: float = 22.0
const TOP: float = 122.0

var _champion: Champion
var _game: Game
var _button: ForgedButton
var _stage: Control
var _title: Label
var _hint: Label
var _cards: Array[AugmentCard] = []
var _shown: PackedStringArray = []
var _sign: ForgedPanel             # "Cards are waiting for you", while the hero is on the battlefield.
var _nudge: float = 0.0
var _asked: bool = false          # He closed the cards himself: they only come back when he calls them.
var _locked: float = 0.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button = ForgedButton.make("CHOOSE AN AUGMENT", func() -> void: toggle(), Vector2(262.0, 46.0), 15, true, "press C")
	_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_button.offset_left = -131.0
	_button.offset_right = 131.0
	_button.offset_top = -250.0
	_button.offset_bottom = -204.0
	_button.visible = false
	add_child(_button)
	_sign = ForgedPanel.make(8, 9.0, 0.0, Color(0.95, 0.76, 0.38, 0.35))
	_sign.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_sign.offset_left = -170.0
	_sign.offset_right = 170.0
	_sign.offset_top = -196.0
	_sign.offset_bottom = -162.0
	_sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign.visible = false
	var words := UI.label("Augment waiting: choose it when you are down", 13, UITheme.GOLD, true)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sign.add_child(words)
	add_child(_sign)
	_stage = UI.full_rect(Control.new())
	_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage.visible = false
	add_child(_stage)
	_title = UI.gild(UI.title("CHOOSE AN AUGMENT", 30), 40.0)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.offset_left = -400.0
	_title.offset_right = 400.0
	_title.offset_top = TOP - 58.0
	_title.offset_bottom = TOP - 16.0
	_stage.add_child(_title)
	_hint = UI.outlined(UI.label("", 14, UITheme.TEXT, true), 5)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hint.offset_left = -400.0
	_hint.offset_right = 400.0
	_hint.offset_top = TOP + CARD.y + 50.0
	_hint.offset_bottom = TOP + CARD.y + 72.0
	_stage.add_child(_hint)


func setup(game: Game) -> void:
	_game = game


func is_open() -> bool:
	return _stage.visible


func waiting() -> bool:
	return _champion != null and is_instance_valid(_champion) and not _champion.augment_offer.is_empty()


## Whether the hero may choose right now.
func allowed() -> bool:
	return waiting() and _champion.can_shop()


func toggle() -> void:
	if _stage.visible:
		_asked = true
		_close()
	elif allowed():
		_open()
	elif waiting():
		_nudge = 1.0
		Sfx.play("error", -10.0)


func _process(delta: float) -> void:
	_locked = maxf(0.0, _locked - delta)
	_champion = _game.local_champion if _game != null else null
	var ready: bool = waiting() and _game.is_playing() and _game.game_time > WELCOME
	var may: bool = ready and _champion.can_shop()
	_nudge = move_toward(_nudge, 0.0, delta * 2.5)
	_sign.visible = ready and not may
	_sign.modulate = Color(1.0, 1.0, 1.0, 0.82).lerp(Color(1.7, 1.5, 1.2), _nudge)
	_button.visible = may and not _stage.visible
	if _button.visible:
		_button.modulate = Color.WHITE.lerp(Color(1.45, 1.30, 1.05), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006))
	if not may:
		if _stage.visible and _locked <= 0.0:
			_close()  # Off to the fight without a choice: the cards wait until the hero is down.
		_asked = false
		if not waiting():
			_shown = []
		return
	if not _stage.visible:
		if not _asked:
			_open()
	elif _shown != _champion.augment_offer and _locked <= 0.0:
		_deal()


func _open() -> void:
	_shown = []
	_stage.visible = true
	_stage.modulate.a = 1.0
	_deal()


func _close() -> void:
	_stage.visible = false
	for card: AugmentCard in _cards:
		card.queue_free()
	_cards.clear()


## Lays out the offered cards. A card that stays the same after a reroll stays where it is.
func _deal() -> void:
	var offer: PackedStringArray = _champion.augment_offer
	var fresh: bool = _cards.size() != offer.size()
	if fresh:
		for card: AugmentCard in _cards:
			card.queue_free()
		_cards.clear()
	var tier: int = AugmentDB.tier(offer[0])
	_title.text = "%s AUGMENT" % AugmentDB.TIER_NAMES[tier].to_upper()
	_hint.text = "1, 2, 3 or a click chooses        C hides the cards"
	var width: float = CARD.x * offer.size() + GAP * (offer.size() - 1)
	for i: int in range(offer.size()):
		if not fresh and _cards[i].augment == offer[i]:
			_cards[i].show_reroll(_can_reroll(i))
			continue
		if not fresh:
			_cards[i].queue_free()
		var card := AugmentCard.make(offer[i], i)
		card.position = Vector2((size.x - width) * 0.5 + (CARD.x + GAP) * i, TOP)
		card.show_reroll(_can_reroll(i))
		card.chosen.connect(_choose)
		card.reroll.connect(func(index: int) -> void: _game.cmd_reroll.rpc_id(1, index))
		_stage.add_child(card)
		card.arrive(0.10 * i if fresh else 0.0)
		if fresh:
			_cards.append(card)
		else:
			_cards[i] = card
	if fresh:
		Sfx.play("announce" if tier == AugmentDB.Tier.PRISMATIC else "powerup", -7.0)
	_shown = offer.duplicate()


func _can_reroll(index: int) -> bool:
	return index < _champion.augment_rerolls.size() and _champion.augment_rerolls[index] > 0


func _choose(index: int) -> void:
	if _locked > 0.0 or index >= _cards.size():
		return
	_locked = 0.55
	_game.cmd_augment.rpc_id(1, index)
	Sfx.play("levelup", -4.0)
	for i: int in range(_cards.size()):
		_cards[i].leave(i == index)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not is_visible_in_tree() or key == null or not key.pressed or key.echo or _champion == null or get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if key.physical_keycode == KEY_C and not key.ctrl_pressed and (waiting() or is_open()):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open():
		var index: int = [KEY_1, KEY_2, KEY_3].find(key.physical_keycode)
		if key.physical_keycode == KEY_ESCAPE:
			toggle()
		elif index >= 0:
			_choose(index)
		else:
			return
		get_viewport().set_input_as_handled()
