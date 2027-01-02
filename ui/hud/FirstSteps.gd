class_name FirstSteps
extends Control
## Hints for whoever plays for the first time. One after the other, and each goes away when the player has done it.

const BOX := Rect2(12.0, 176.0, 244.0, 142.0)  ## Beside the cards, not under them.
const PATIENCE: float = 45.0  ## A hint that nobody follows does not stay for ever.

var _game: Game
var _steps: Array = []        ## [title, text, what has to be true]
var _step: int = -1
var _shown_for: float = 0.0
var _rest: float = 2.0        ## Pause before the next hint.
var _walked: float = 0.0
var _casts: int = 0
var _last_place: Vector3 = Vector3.INF
var _last_ends: PackedFloat32Array = []
var _bag: int = 0

var _title: Label
var _text: RichTextLabel
var _count: Label
var _done: Label


func setup(game: Game) -> void:
	_game = game
	_steps = [
		["Choose a card", "[b]1  2  3[/b] or a click, in your base. The next ones come at levels 7, 11 and 15: choose them there or while you are down.",
			func() -> bool: return not _game.has_augments() or not _game.local_champion.augments.is_empty()],
		["Walk and fight", "[b]Right click[/b] on the ground walks there, on an enemy attacks.",
			func() -> bool: return _walked > 14.0],
		["Your abilities", "[b]%s  %s  %s[/b]: hold the key to aim, let go to cast. After a level up click the [b]+[/b] above one of them." % [_key("ability_q"), _key("ability_w"), _key("ability_e")],
			func() -> bool: return _casts >= 3],
		["Minions go first", "Towers shoot at whoever comes near without minions. The big [b]elephants[/b] break them: walk with those.",
			func() -> bool: return _shown_for > 14.0],
		["Spend your gold", "After a fall the shop is open: [b]%s[/b]. What it recommends suits your hero." % _key("shop"),
			func() -> bool: return ItemDB.count(_game.local_champion.items) > _bag],
		["Talk to friends", "Hold [b]%s[/b] for signals, [b]%s[/b] for stickers. [b]%s[/b] writes." % [_key("ping"), _key("taunt"), _key("chat")],
			func() -> bool: return _shown_for > 14.0],
	]
	if not game.has_augments():
		_steps.pop_front()


static func _key(action: String) -> String:
	return Keys.label(StringName(action))


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = BOX.position
	size = BOX.size
	modulate.a = 0.0
	var plate := UI.full_rect(ForgedPanel.make(0, 12.0, 0.0, Color(UITheme.GOLD, 0.25))) as ForgedPanel
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(plate)
	var picture := TextureRect.new()
	picture.texture = preload("res://assets/icons/ui/guide.png")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.position = Vector2(12.0, 12.0)
	picture.size = Vector2(44.0, 44.0)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picture)
	_title = UI.title("", 14, UITheme.GOLD)
	_title.position = Vector2(66.0, 10.0)
	add_child(_title)
	_count = UI.label("", 11, Color(0.62, 0.68, 0.78))
	_count.position = Vector2(66.0, 34.0)
	add_child(_count)
	_text = UI.rich("")
	_text.scroll_active = false
	_text.position = Vector2(14.0, 60.0)
	_text.size = Vector2(BOX.size.x - 28.0, 76.0)
	_text.add_theme_font_size_override("normal_font_size", 13)
	_text.add_theme_font_size_override("bold_font_size", 13)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_text)
	_done = UI.outlined(UI.label("Well done", 13, Color(0.55, 1.0, 0.6), true), 4)
	_done.position = Vector2(BOX.size.x - 92.0, 40.0)
	_done.visible = false
	add_child(_done)
	var close := UI.button("x", _finish, 24.0)
	close.tooltip_text = "No more hints"
	close.position = Vector2(BOX.size.x - 42.0, 8.0)
	close.size = Vector2(24.0, 24.0)
	close.focus_mode = Control.FOCUS_NONE
	add_child(close)


func _process(delta: float) -> void:
	var hero: Champion = _game.local_champion if _game else null
	if hero == null or _game.phase != Game.Phase.PLAYING:
		return
	_watch(hero)
	modulate.a = move_toward(modulate.a, 1.0 if _step >= 0 else 0.0, delta * 4.0)
	if _rest > 0.0:
		_rest -= delta
		if _rest <= 0.0:
			_next()
		return
	_shown_for += delta
	var followed: bool = (_steps[_step][2] as Callable).call() and _shown_for > 2.5
	if followed or _shown_for > PATIENCE:
		_done.visible = followed
		_rest = 1.6


func _watch(hero: Champion) -> void:
	var here: Vector3 = hero.global_position
	if _last_place != Vector3.INF and not hero.dead and _step >= 0:
		_walked += minf(here.distance_to(_last_place), 0.5)
	_last_place = here
	for i: int in range(mini(_last_ends.size(), hero.cooldown_ends.size())):
		if hero.cooldown_ends[i] > _last_ends[i] + 0.5:
			_casts += 1
	_last_ends = hero.cooldown_ends


func _next() -> void:
	_step += 1
	if _step >= _steps.size():
		_finish()
		return
	_shown_for = 0.0
	_bag = ItemDB.count(_game.local_champion.items)
	_title.text = String(_steps[_step][0])
	_text.text = String(_steps[_step][1])
	_count.text = "First steps  %d / %d" % [_step + 1, _steps.size()]
	_done.visible = false
	Sfx.play("hover")


func _finish() -> void:
	Settings.first_steps = false
	Settings.save_settings()
	set_process(false)
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(queue_free)
