class_name OverheadOverlay
extends Control
## Renders floating screen-space overhead health bars, delayed damage chunks,
## shield segments, mana bars, level pips, and status effects above all alive units.

static var current: OverheadOverlay

const NEMESIS: Texture2D = preload("res://assets/ui/signs/nemesis.svg")
const CREST_TIME: float = 3.0

var _game: Game
var _delayed_health: Dictionary = {}  # net_id -> float (lagging health value)
var _delay_timers: Dictionary = {}   # net_id -> float (hold time before draining)
var _popups: Array[Dictionary] = []  # {world_pos, text, color, elapsed, duration, offset_x}

const MINION_SIZE: Vector2 = Vector2(44.0, 5.0)
const STRUCTURE_SIZE: Vector2 = Vector2(112.0, 9.0)
const CHAMPION_SIZE: Vector2 = Vector2(98.0, 11.0)
const MONSTER_SIZE: Vector2 = Vector2(60.0, 7.0)
## The tallest heroes reach over the common height of a bar: so many meters on top of it.
const LIFT: Dictionary = {"duckduck": 0.8, "rogo": 0.65, "oran": 0.4, "rotem": 0.35}


static func _bar_height(entity: Entity) -> float:
	return entity.bar_height + (float(LIFT.get((entity as Champion).champion_id, 0.0)) if entity is Champion else 0.0)


## `weight` scales the size: 1 for normal text, more for abilities and kills.
func spawn_combat_text(world_pos: Vector3, text: String, color: Color, weight: float = 1.0) -> void:
	# Numbers that appear together stack up instead of being printed over each other.
	var taken: Array[int] = []
	for p: Dictionary in _popups:
		if float(p["elapsed"]) < 0.45 and (p["world_pos"] as Vector3).distance_squared_to(world_pos) < 5.0:
			taken.append(int(p["row"]))
	var row: int = 0
	while row in taken and row < 5:
		row += 1
	_popups.append({
		"world_pos": world_pos,
		"text": text.trim_suffix("g") if text.begins_with("+") else text,
		"coin": text.begins_with("+") and text.ends_with("g"),
		"crit": text.ends_with("!"),
		"color": color,
		"elapsed": 0.0,
		"duration": 0.95,
		"offset_x": randf_range(8.0, 20.0) * (1.0 if row % 2 == 0 else -1.0),
		"row": row,
		# "+12" and "-250" both count by their number.
		"size": int(clampf(14.0 + sqrt(absf(text.to_float())) * 0.7, 15.0, 27.0) * clampf(weight, 0.8, 1.4)),
	})


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	current = self


func _process(delta: float) -> void:
	if _game == null:
		_game = Game.current
	if _game == null or not (_game.is_playing() or _game.replay.playing) or _game.camera_rig == null:
		return

	# Update popups
	if not _popups.is_empty():
		var active_popups: Array[Dictionary] = []
		for p: Dictionary in _popups:
			p["elapsed"] += delta
			if p["elapsed"] < p["duration"]:
				active_popups.append(p)
		_popups = active_popups

	# Update lagging damage chunk bars
	for id: int in _delay_timers.keys():
		var t: float = _delay_timers[id] - delta
		if t <= 0.0:
			_delay_timers.erase(id)
		else:
			_delay_timers[id] = t

	for id: int in _delayed_health.keys():
		var entity: Entity = _game.get_entity(id)
		if entity == null or entity.dead:
			_delayed_health.erase(id)
			_delay_timers.erase(id)
			continue
		if not _delay_timers.has(id):
			var current_hp: float = entity.health
			var delayed: float = _delayed_health[id]
			if delayed > current_hp:
				_delayed_health[id] = move_toward(delayed, current_hp, delta * entity.max_health * 1.5)
			else:
				_delayed_health[id] = current_hp

	queue_redraw()


func _draw() -> void:
	if _game == null or not (_game.is_playing() or _game.replay.playing) or _game.camera_rig == null:
		return
	var camera: Camera3D = _game.camera_rig.camera
	if camera == null:
		return

	var local_team: int = _game.local_team()
	var vp_size: Vector2 = get_viewport_rect().size

	# Heroes last: their bars lie on top of those of the lane.
	var bars: Array = _game.entities.values().filter(func(one: Variant) -> bool: return not one is Champion)
	bars.append_array(_game.champions)
	for entity: Entity in bars:
		if entity == null or entity.dead or not entity.is_inside_tree() or not entity.visible:
			continue

		# Enemies in the bushes and in the dark have no bar.
		if not _game.sight.shows(entity) or (entity.is_structure() and _game.sight.hides(entity.global_position)):
			continue

		var head_pos: Vector3 = entity.display_position() + Vector3(0.0, _bar_height(entity), 0.0)
		if camera.is_position_behind(head_pos):
			continue

		var screen_pos: Vector2 = camera.unproject_position(head_pos)
		# Offscreen check
		if screen_pos.x < -100 or screen_pos.x > vp_size.x + 100 or screen_pos.y < -100 or screen_pos.y > vp_size.y + 100:
			continue

		_draw_entity_bar(entity, screen_pos, local_team)

	_draw_popups(camera)
	_draw_crests(camera)
	_draw_stickers(camera)


## Whoever dances shows how well the hero is mastered.
func _draw_crests(camera: Camera3D) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for champion: Champion in _game.champions:
		var age: float = now - champion.crest_since
		if age > CREST_TIME or champion.dead or not _game.sight.shows(champion):
			continue
		var head: Vector3 = champion.display_position() + Vector3(0.0, _bar_height(champion), 0.0)
		if camera.is_position_behind(head):
			continue
		var p: float = clampf(age / 0.3, 0.0, 1.0) - 1.0
		var zoom: float = (1.0 + 2.7 * p * p * p + 1.7 * p * p) * smoothstep(0.0, 0.22, CREST_TIME - age)
		if zoom > 0.02:
			MasteryCrest.paint(self, camera.unproject_position(head) + Vector2(0.0, -74.0), 38.0 * zoom, champion.mastery)


## Stickers hop up over the head, wobble, and shrink away. A fallen hero may still show one.
func _draw_stickers(camera: Camera3D) -> void:
	var now: float = Time.get_ticks_msec() / 1000.0
	for champion: Champion in _game.champions:
		var age: float = now - champion.sticker_since
		if champion.sticker < 0 or age > StickerDB.TIME or not _game.sight.shows(champion):
			continue
		var head: Vector3 = champion.display_position() + Vector3(0.0, _bar_height(champion), 0.0)
		if camera.is_position_behind(head):
			continue
		var p: float = clampf(age / 0.24, 0.0, 1.0) - 1.0
		var zoom: float = (1.0 + 2.7 * p * p * p + 1.7 * p * p) * smoothstep(0.0, 0.18, StickerDB.TIME - age)
		draw_set_transform(camera.unproject_position(head) + Vector2(0.0, -24.0), sin(age * 11.0) * 0.16 * exp(-age * 2.2), Vector2(zoom, zoom))
		draw_texture_rect(StickerDB.picture(champion.sticker), Rect2(-54.0, -108.0, 108.0, 108.0), false)
	draw_set_transform(Vector2.ZERO)


## Damage and gold: jumps out big, settles, then drifts away to the side. Bigger hits are bigger.
func _draw_popups(camera: Camera3D) -> void:
	var font: Font = UITheme.font(true)
	for p: Dictionary in _popups:
		if camera.is_position_behind(p["world_pos"]):
			continue
		var t: float = p["elapsed"] / p["duration"]
		var side: float = p["offset_x"]
		var at: Vector2 = camera.unproject_position(p["world_pos"]) + Vector2(side * (1.0 + t * 1.8), -58.0 * t + 46.0 * t * t - 6.0 - 21.0 * float(p["row"]))
		var zoom: float = 1.0 + 0.9 * (1.0 - smoothstep(0.0, 0.16, t)) - 0.25 * smoothstep(0.6, 1.0, t)
		var fade: float = 1.0 - smoothstep(0.62, 1.0, t)
		var size_px: int = p["size"]
		var width: float = font.get_string_size(p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		var color: Color = p["color"]
		draw_set_transform(at, deg_to_rad(-7.0) if p["crit"] else 0.0, Vector2(zoom, zoom))
		if p["crit"]:
			_draw_burst(Vector2(0.0, -0.36 * size_px), Vector2(width * 0.5 + 15.0, size_px * 0.98), side, fade)
		draw_string_outline(font, Vector2(-width * 0.5, 0.0), p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 6, Color(0.02, 0.01, 0.03, fade * 0.9))
		draw_string(font, Vector2(-width * 0.5, 0.0), p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color(color.lightened(0.35 * (1.0 - smoothstep(0.0, 0.2, t))), color.a * fade))
		if p["coin"]:
			var coin: float = size_px * 0.95
			var middle := Vector2(width * 0.5 + 3.0 + coin * 0.42, -coin * 0.38)
			draw_circle(middle, coin * 0.46, Color(0.16, 0.08, 0.01, 0.9 * fade), true, -1.0, true)
			draw_circle(middle, coin * 0.39, Color(0.93, 0.62, 0.14, fade), true, -1.0, true)
			draw_circle(middle, coin * 0.28, Color(1.0, 0.84, 0.36, fade), true, -1.0, true)
			draw_circle(middle - Vector2(coin, coin) * 0.10, coin * 0.09, Color(1.0, 0.98, 0.82, fade), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)


## The jagged star behind the number of a critical strike.
func _draw_burst(center: Vector2, reach: Vector2, spin: float, fade: float) -> void:
	for layer: int in range(2):
		var star := PackedVector2Array()
		for i: int in range(18):
			var long: float = 1.0 if i % 2 == 0 else 0.60 + 0.10 * float(i % 3)
			star.append(center + Vector2.from_angle(TAU * float(i) / 18.0 + spin * 0.05) * reach * long * (1.0 - 0.17 * float(layer)))
		draw_colored_polygon(star, Color(0.16, 0.02, 0.01, 0.80 * fade) if layer == 0 else Color(0.74, 0.17, 0.04, 0.86 * fade))


func _draw_entity_bar(entity: Entity, center: Vector2, local_team: int) -> void:
	var is_champ: bool = entity is Champion
	var is_structure: bool = entity.is_structure()
	var is_monster: bool = entity.get_kind() == Entity.Kind.MINION and entity.team == GameConst.TEAM_NONE

	var bar_size: Vector2 = MINION_SIZE
	if is_champ:
		bar_size = CHAMPION_SIZE
	elif is_structure:
		bar_size = STRUCTURE_SIZE
	elif is_monster:
		bar_size = MONSTER_SIZE
	elif entity.get_kind() == Entity.Kind.MINION and (entity as Minion).minion_type == Minion.MinionType.SIEGE:
		bar_size = MINION_SIZE * Vector2(1.7, 1.3)

	var top_left := center - Vector2(bar_size.x * 0.5, bar_size.y * 0.5)

	# Health fraction and delayed health
	var hp_frac: float = clampf(entity.health_fraction(), 0.0, 1.0)
	var max_hp: float = maxf(entity.max_health, 1.0)

	if not _delayed_health.has(entity.net_id):
		_delayed_health[entity.net_id] = entity.health
	elif entity.health < _delayed_health[entity.net_id] and not _delay_timers.has(entity.net_id):
		_delay_timers[entity.net_id] = 0.35

	var delayed_hp: float = _delayed_health.get(entity.net_id, entity.health)
	var delay_frac: float = clampf(delayed_hp / max_hp, 0.0, 1.0)

	# Colors
	var bar_color: Color
	if entity is Champion and (entity as Champion).is_local():
		bar_color = Color(0.2, 0.85, 0.35)  # Vibrant green for local player
	elif entity.team == local_team:
		bar_color = Color(0.25, 0.6, 1.0)   # Friendly blue
	elif entity.team == GameConst.TEAM_NONE:
		bar_color = Color(0.95, 0.65, 0.2)  # Neutral monster gold
	else:
		bar_color = Color(0.95, 0.25, 0.25)  # Hostile enemy red

	var mine: bool = is_champ and (entity as Champion).is_local()
	var frame := Rect2(top_left, bar_size)
	# Steel frame with a dark channel; gold for the player's own champion.
	draw_rect(frame.grow(2.5), Color(0.0, 0.0, 0.0, 0.45))
	draw_rect(frame.grow(1.5), Color(0.86, 0.68, 0.34) if mine else (Color(0.34, 0.38, 0.46) if is_champ or is_structure else Color(0.02, 0.03, 0.05, 0.9)))
	draw_rect(frame.grow(0.5), Color(0.015, 0.02, 0.035))
	if delay_frac > hp_frac:
		draw_rect(Rect2(top_left, Vector2(bar_size.x * delay_frac, bar_size.y)), Color(1.0, 0.86, 0.62))
	var fill: float = bar_size.x * hp_frac
	if fill > 0.0:
		draw_rect(Rect2(top_left, Vector2(fill, bar_size.y)), bar_color.darkened(0.28))
		draw_rect(Rect2(top_left, Vector2(fill, bar_size.y * 0.5)), bar_color)
		draw_rect(Rect2(top_left + Vector2(0.0, bar_size.y * 0.12), Vector2(fill, maxf(1.0, bar_size.y * 0.16))), bar_color.lightened(0.45))
	if entity.shield > 0.0:
		var covered: float = bar_size.x * clampf(entity.shield / max_hp, 0.0, 1.0)
		var from: float = minf(fill, bar_size.x - covered)
		draw_rect(Rect2(top_left + Vector2(from, 0.0), Vector2(covered, bar_size.y)), Color(0.80, 0.90, 1.0, 0.95))
		draw_rect(Rect2(top_left + Vector2(from, bar_size.y * 0.5), Vector2(covered, bar_size.y * 0.5)), Color(0.55, 0.70, 0.90, 0.95))
	if is_champ:
		# Every big part of the bar is 1,000 health. Small marks in between, as many as there is room for.
		var small: float = small_mark(max_hp)
		for mark: int in range(1, int(max_hp / small) + 1):
			var x: float = top_left.x + float(mark) * small / max_hp * bar_size.x
			if x < top_left.x + bar_size.x - 1.5:
				if fmod(float(mark) * small, 1000.0) == 0.0:
					draw_rect(Rect2(x - 1.25, top_left.y, 2.5, bar_size.y), Color(0.0, 0.0, 0.02, 0.95))
				else:
					draw_rect(Rect2(x - 0.5, top_left.y, 1.0, bar_size.y * 0.42), Color(0.0, 0.0, 0.02, 0.42))
		_draw_champion_extras(entity as Champion, frame, mine, bar_color)

	var status: String = ""
	var tint := Color.WHITE
	if entity.status_flags & GameConst.FLAG_STUNNED:
		status = "STUNNED"
		tint = Color(1.0, 0.85, 0.3)
	elif entity.status_flags & GameConst.FLAG_ROOTED:
		status = "ROOTED"
		tint = Color(1.0, 0.6, 0.3)
	elif entity.status_flags & GameConst.FLAG_SILENCED:
		status = "SILENCED"
		tint = Color(0.85, 0.55, 1.0)
	if not status.is_empty():
		_centered(status, Vector2(center.x, top_left.y - (22.0 if is_champ else 6.0)), 13, tint)


## The amount of health between two small marks. Every big part is 1,000.
static func small_mark(max_hp: float) -> float:
	return 100.0 if max_hp < 1600.0 else (250.0 if max_hp < 5200.0 else 500.0)


func _draw_champion_extras(champion: Champion, frame: Rect2, mine: bool, tint: Color) -> void:
	var mana: float = clampf(champion.mana / maxf(champion.max_mana, 1.0), 0.0, 1.0)
	var strip := Rect2(frame.position.x, frame.end.y + 2.5, frame.size.x, 3.0)
	draw_rect(strip.grow(1.0), Color(0.015, 0.02, 0.035, 0.95))
	draw_rect(Rect2(strip.position, Vector2(strip.size.x * mana, strip.size.y)), Color(0.28, 0.62, 1.0))
	# Level on a cut gem at the left end.
	var at := Vector2(frame.position.x - 10.0, frame.get_center().y + 1.5)
	var gem := PackedVector2Array()
	for i: int in range(6):
		gem.append(at + Vector2.from_angle(TAU * float(i) / 6.0 + PI / 6.0) * 12.0)
	draw_colored_polygon(gem, Color(0.03, 0.04, 0.075))
	gem.append(gem[0])
	draw_polyline(gem, Color(0.95, 0.76, 0.38) if mine else tint.lerp(Color(0.75, 0.78, 0.85), 0.35), 1.8, true)
	_centered(str(champion.level), at + Vector2(0.0, 4.6), 13, Color(1.0, 0.95, 0.82))
	if _game.is_nemesis(champion):
		draw_texture_rect(NEMESIS, Rect2(frame.get_center().x - 11.0, frame.position.y - 43.0 + 1.5 * sin(Time.get_ticks_msec() * 0.006), 22.0, 22.0), false)
	_centered(champion.player_name, Vector2(frame.get_center().x, frame.position.y - 6.0), 13, Color(1.0, 0.92, 0.70) if mine else Color(0.94, 0.95, 0.98))


func _centered(text: String, at: Vector2, size_px: int, color: Color) -> void:
	var font: Font = UITheme.font(true)
	var from := Vector2(at.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x * 0.5, at.y)
	draw_string_outline(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 5, Color(0.0, 0.0, 0.02, 0.85))
	draw_string(font, from, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, color)
