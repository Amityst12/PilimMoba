class_name EffectBar
extends Control
## What works on the hero right now. A golden rim helps, a red one hurts, and the shade runs round with the time.

const SIDE: float = 30.0
const GAP: float = 5.0
const COLUMNS: int = 7  # What does not fit stands in a second row above.
const HELPS := Color(0.98, 0.80, 0.40)
const HURTS := Color(1.0, 0.30, 0.26)
const BURNING: int = 100  # Not a status of its own: only the flag is known, not how long it lasts.
const BLEEDING: int = 101
## kind -> [picture, name, what it does, helps]
const LOOKS: Dictionary = {
	GameConst.Status.BOSS_BUFF: ["boss_buff", "Might of the Mammoth", "+15% attack damage and +20% ability power.", true],
	GameConst.Status.RED_BUFF: ["red_buff", "Crest of Cinders", "Your basic attacks burn and slow.", true],
	GameConst.Status.BLUE_BUFF: ["blue_buff", "Crest of Insight", "Your mana comes back faster and your abilities are ready sooner.", true],
	GameConst.Status.STASIS: ["stasis", "Out of Time", "Nothing can hurt you, and you cannot act.", true],
	GameConst.Status.UNTARGETABLE: ["untargetable", "Untouchable", "Nothing can hit you.", true],
	GameConst.Status.STEADY: ["steady", "Unstoppable", "Nothing can stop you or slow you down.", true],
	GameConst.Status.STRENGTH: ["strength", "Back in the Faith", "You deal %d%% more damage.", true],
	GameConst.Status.SHIELD: ["shield", "Shield", "It takes the next %d damage.", true],
	GameConst.Status.HASTE: ["haste", "Haste", "You move %d%% faster.", true],
	GameConst.Status.ATTACK_SPEED: ["attack_speed", "Frenzy", "You strike %d%% faster.", true],
	GameConst.Status.EMPOWER: ["empower", "Charged Strike", "Your next basic attack deals %d more damage.", true],
	GameConst.Status.STUN: ["stun", "Stunned", "You cannot move, attack or cast.", false],
	GameConst.Status.ROOT: ["root", "Rooted", "You cannot move, but you can fight.", false],
	GameConst.Status.SILENCE: ["silence", "Silenced", "You cannot cast abilities.", false],
	GameConst.Status.SLOW: ["slow", "Slowed", "You move %d%% slower.", false],
	GameConst.Status.WEAKEN: ["weaken", "Weakened", "You deal %d%% less damage.", false],
	GameConst.Status.WOUND: ["wound", "Wounded", "You are healed %d%% less.", false],
	GameConst.Status.SUNDER: ["sunder", "Cracked Armor", "Your armor is %d%% weaker.", false],
	BURNING: ["burn", "Burning", "You lose health for as long as it burns.", false],
	BLEEDING: ["bleed", "Bleeding", "You lose health until the wound closes.", false],
}
const PLAIN: Array = [GameConst.Status.SHIELD, GameConst.Status.EMPOWER]  # Their strength is no share.

static var _pictures: Dictionary = {}

var _rows: Array[Array] = []  # [kind, strength, seconds left, seconds in full]
var _since: Dictionary = {}  # kind -> when it was first seen


static func picture(kind: int) -> Texture2D:
	if not _pictures.has(kind):
		_pictures[kind] = load("res://assets/icons/effects/%s.png" % LOOKS[kind][0])
	return _pictures[kind]


func _init() -> void:
	custom_minimum_size = Vector2(0.0, SIDE)
	mouse_filter = Control.MOUSE_FILTER_PASS


## `numbers` as StatusController.summary() makes them.
func refresh(numbers: PackedFloat32Array, flags: int, now: float) -> void:
	var before: int = _rows.size()
	_rows.clear()
	for kind: int in LOOKS:
		for i: int in range(0, numbers.size(), 4):
			if int(numbers[i]) == kind and numbers[i + 2] > now:
				_rows.append([kind, numbers[i + 1], numbers[i + 2] - now, numbers[i + 3]])
	if flags & GameConst.FLAG_BURNING:
		_rows.append([BURNING, 0.0, 0.0, 0.0])
	if flags & GameConst.FLAG_BLEEDING:
		_rows.append([BLEEDING, 0.0, 0.0, 0.0])
	var time: float = Time.get_ticks_msec() * 0.001
	var seen: Dictionary = {}
	for row: Array in _rows:
		seen[row[0]] = _since.get(row[0], time)
	_since = seen
	if not _rows.is_empty() or before > 0:
		queue_redraw()


func _draw() -> void:
	var font: Font = get_theme_default_font()
	var time: float = Time.get_ticks_msec() * 0.001
	for i: int in range(_rows.size()):
		var row: Array = _rows[i]
		var fresh: float = clampf(1.0 - (time - float(_since[row[0]])) / 0.25, 0.0, 1.0)
		var box := Rect2(Vector2(i % COLUMNS, -(i / COLUMNS)) * (SIDE + GAP), Vector2(SIDE, SIDE)).grow(4.0 * fresh)
		var rim: Color = HELPS if LOOKS[row[0]][3] else HURTS
		draw_rect(box.grow(3.0), Color(0.01, 0.015, 0.03, 0.85))
		draw_texture_rect(picture(row[0]), box, false)
		var gone: float = 1.0 - float(row[2]) / maxf(float(row[3]), 0.01) if row[3] > 0.0 else 0.0
		if gone > 0.02:
			draw_colored_polygon(_shade(box, minf(gone, 0.99)), Color(0.0, 0.0, 0.02, 0.62))
		if fresh > 0.0:
			draw_rect(box, Color(1.0, 1.0, 1.0, 0.6 * fresh))
		draw_rect(box.grow(1.0), rim, false, 2.0)
		if row[2] >= 1.0:
			var text: String = str(ceili(row[2]))
			var at := Vector2(box.position.x, box.end.y - 3.0)
			draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 14, 5, Color(0.0, 0.0, 0.0, 0.9))
			draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 14, Color.WHITE)


## The part of a square that a hand has passed, from the top on and clockwise.
static func _shade(box: Rect2, part: float) -> PackedVector2Array:
	var middle: Vector2 = box.get_center()
	var half: Vector2 = box.size * 0.5
	var angle: float = part * TAU
	var points := PackedVector2Array([middle, middle - Vector2(0.0, half.y)])
	for corner: Array in [[0.25, Vector2(1, -1)], [0.75, Vector2(1, 1)], [1.25, Vector2(-1, 1)], [1.75, Vector2(-1, -1)]]:
		if angle > float(corner[0]) * PI + 0.02:
			points.append(middle + (corner[1] as Vector2) * half)
	var hand := Vector2(sin(angle), -cos(angle))
	points.append(middle + hand / maxf(absf(hand.x), absf(hand.y)) * half)
	return points


func _has_point(point: Vector2) -> bool:
	return _row_at(point) >= 0


func _row_at(point: Vector2) -> int:
	for i: int in range(_rows.size()):
		if Rect2(Vector2(i % COLUMNS, -(i / COLUMNS)) * (SIDE + GAP), Vector2(SIDE, SIDE)).has_point(point):
			return i
	return -1


func _get_tooltip(at_position: Vector2) -> String:
	var i: int = _row_at(at_position)
	return "" if i < 0 else describe(_rows[i][0], _rows[i][1])


static func describe(kind: int, strength: float) -> String:
	var look: Array = LOOKS[kind]
	var text: String = look[2]
	if text.contains("%d"):
		text = text % roundi(strength if kind in PLAIN else strength * 100.0)
	return "%s\n%s" % [look[1], text.replace("%%", "%")]


func _make_custom_tooltip(for_text: String) -> Object:
	var head: String = for_text.get_slice("\n", 0)
	return UI.tip("[b]%s[/b]\n%s" % [head, for_text.substr(head.length() + 1)])
