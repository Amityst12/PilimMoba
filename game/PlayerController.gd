class_name PlayerController
extends Node
## Local input for the player's champion: click-to-move / attack, attack-move, hold-to-aim
## ability casting with ground indicators, level-ups, recall and camera controls.
## Everything here is client-side; gameplay happens on the server through Game.cmd_* RPCs.

enum Mode { NORMAL, ATTACK_MOVE, AIMING }

## Key -> what it casts (see Champion.get_castable).
const CAST_ACTIONS: Dictionary = {
	&"ability_q": 0, &"ability_w": 1, &"ability_e": 2, &"ability_r": 3,
	&"spell_1": Champion.SPELL_SLOT, &"spell_2": Champion.SPELL_SLOT + 1,
	&"item_1": Champion.ITEM_SLOT, &"item_2": Champion.ITEM_SLOT + 1, &"item_3": Champion.ITEM_SLOT + 2,
	&"item_4": Champion.ITEM_SLOT + 3, &"item_5": Champion.ITEM_SLOT + 4, &"item_6": Champion.ITEM_SLOT + 5,
}
const MOVE_REPEAT_INTERVAL: float = 0.14
const NOTHING: int = -2
const BASIC_ATTACK: int = -1
const ATTACK_RING_STAYS: float = 0.7

var mode: Mode = Mode.NORMAL
var aiming_slot: int = -1
var hovered: Entity

var _game: Game
var _rig: CameraRig
var _right_held: bool = false
var _move_repeat: float = 0.0
var _indicator_root: Node3D
var _range_ring: MeshInstance3D
var _aim_pivot: Node3D
var _aim_rect: MeshInstance3D
var _aim_fan: MeshInstance3D
var _aim_circle: MeshInstance3D
var _hover_ring: MeshInstance3D
var _tower_ring: MeshInstance3D
var _self_ring: MeshInstance3D
var _attack_cursor: bool = false
var _marked: Entity
var _marked_time: float = 0.0
var _aim_time: float = 0.0
var _shown_slot: int = NOTHING
var _attack_ring: float = 0.0  # Seconds the attack range is still shown after the order was given.
## What the mouse rests on in the hotbar: a slot as in Champion.get_castable, or BASIC_ATTACK. NOTHING = nothing.
var preview: int = NOTHING


func _ready() -> void:
	_game = get_parent() as Game
	_rig = _game.get_node("CameraRig") as CameraRig
	if Fx.is_headless():
		set_process(false)
		set_process_unhandled_input(false)
		return
	_build_indicators()


func _build_indicators() -> void:
	_indicator_root = Node3D.new()
	_indicator_root.name = "Indicators"
	_game.get_node("LocalFx").add_child(_indicator_root)
	_range_ring = Fx.marker(_indicator_root, Fx.MARK_RANGE, Color.WHITE)
	_aim_pivot = Node3D.new()
	_indicator_root.add_child(_aim_pivot)
	_aim_rect = Fx.marker(_aim_pivot, Fx.MARK_LINE, Color.WHITE)
	_aim_fan = Fx.ground_fan(_aim_pivot, 1.0, 60.0, Color.WHITE)
	_aim_fan.visible = false
	_aim_circle = Fx.marker(_indicator_root, Fx.MARK_CIRCLE, Color.WHITE)
	_hover_ring = Fx.marker(_indicator_root, Fx.MARK_UNIT, GameConst.COLOR_RED)
	_tower_ring = Fx.marker(_indicator_root, Fx.MARK_TOWER, GameConst.COLOR_RED)
	Fx.size_marker(_tower_ring, Vector2.ONE * Tower.TOWER_RANGE)
	_self_ring = Fx.marker(_indicator_root, Fx.MARK_SELF, GameConst.COLOR_SELF)
	for node: MeshInstance3D in [_range_ring, _aim_rect, _aim_circle, _hover_ring, _tower_ring, _self_ring]:
		node.visible = false


func is_input_blocked() -> bool:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	return focus_owner is LineEdit or focus_owner is TextEdit


# --- Frame update -------------------------------------------------------------------------------

## On the full screen the mouse stays in the match instead of wandering to a second screen. It is free again as soon as the
## player turns to another window.
func _hold_mouse() -> void:
	var hold: bool = holds_mouse(Settings.keep_mouse, Settings.window_mode_idx, DisplayServer.window_is_focused(), _game.phase == Game.Phase.PLAYING)
	var wanted: Input.MouseMode = Input.MOUSE_MODE_CONFINED if hold else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != wanted:
		Input.mouse_mode = wanted


static func holds_mouse(keep: bool, window_mode: int, focused: bool, playing: bool) -> bool:
	return keep and window_mode != 0 and focused and playing


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	_hold_mouse()
	var champion: Champion = _game.local_champion
	var active: bool = champion != null and not champion.dead and _game.phase == Game.Phase.PLAYING
	hovered = _pick_entity() if _game.phase == Game.Phase.PLAYING else null
	if not active and mode != Mode.NORMAL:
		cancel_aim()
		mode = Mode.NORMAL

	if active and _right_held and mode != Mode.AIMING and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_move_repeat -= delta
		if _move_repeat <= 0.0:
			_move_repeat = MOVE_REPEAT_INTERVAL
			if hovered == null or not hovered.is_targetable_by(champion.team):
				_game.cmd_move.rpc_id(1, _rig.mouse_ground_position())
	elif not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_right_held = false

	_update_indicators(champion)
	_update_cursor(champion)


static func _on_ground(point: Vector3) -> Vector3:
	return Vector3(point.x, Fx.DECAL_HEIGHT, point.z)


static func _tint(node: MeshInstance3D, color: Color) -> void:
	(node.material_override as ShaderMaterial).set_shader_parameter("color", color)


func _update_indicators(champion: Champion) -> void:
	if _indicator_root == null:
		return
	var delta: float = get_process_delta_time()
	var has_champion: bool = champion != null and not champion.dead
	_self_ring.visible = has_champion
	if has_champion:
		_self_ring.global_position = _on_ground(champion.display_position())
		_self_ring.rotation.y = champion.visual.rotation.y if champion.visual else 0.0
		Fx.size_marker(_self_ring, Vector2.ONE * (champion.radius + 0.35))

	# The unit under the mouse. The brackets close in on it.
	if hovered != _marked:
		_marked = hovered
		_marked_time = 0.0
	_marked_time += delta
	_hover_ring.visible = hovered != null and has_champion
	if _hover_ring.visible:
		var close: float = pow(1.0 - clampf(_marked_time / 0.16, 0.0, 1.0), 2.0)
		_hover_ring.global_position = _on_ground(hovered.display_position())
		Fx.size_marker(_hover_ring, Vector2.ONE * (hovered.radius + 0.4 + close * 0.7))
		_tint(_hover_ring, Color(GameConst.COLOR_RED if hovered.team != champion.team else GameConst.COLOR_BLUE, 1.0 - close * 0.7))

	# Enemy tower range warning.
	_tower_ring.visible = false
	if has_champion:
		for structure: Entity in _game.structures:
			if structure is Tower and structure.team != champion.team and not structure.dead:
				var d: float = structure.planar_distance_to_point(champion.global_position)
				if d < Tower.TOWER_RANGE + 6.0:
					_tower_ring.visible = true
					_tower_ring.global_position = _on_ground(structure.global_position)
					var targeted: bool = (structure as Tower).target_id == champion.net_id
					var alpha: float = clampf(1.0 - (d - Tower.TOWER_RANGE) / 6.0, 0.25, 1.0)
					_tint(_tower_ring, Color(1.0, 0.15 if targeted else 0.38, 0.2, (1.0 if targeted else 0.75) * alpha))
					(_tower_ring.material_override as ShaderMaterial).set_shader_parameter("alarm", 1.0 if targeted else 0.0)
					break

	# Ability / attack range indicators.
	_range_ring.visible = false
	_aim_rect.visible = false
	_aim_fan.visible = false
	_aim_circle.visible = false
	_attack_ring = ATTACK_RING_STAYS if mode == Mode.ATTACK_MOVE else maxf(0.0, _attack_ring - delta)
	var shown: int = aiming_slot if mode == Mode.AIMING else BASIC_ATTACK if mode == Mode.ATTACK_MOVE else preview
	if shown == NOTHING and _attack_ring > 0.0:
		shown = BASIC_ATTACK
	if shown != _shown_slot:
		_shown_slot = shown
		_aim_time = 0.0
	if not has_champion or shown == NOTHING:
		return
	_aim_time += delta
	if shown == BASIC_ATTACK:
		_aim_time = 1.0  # At once: many players click right after the key.
		_show_range_ring(champion.display_position(), attack_ring(champion),
				Color(1.0, 0.38, 0.26, clampf(_attack_ring / 0.25, 0.0, 1.0) if mode == Mode.NORMAL and preview == NOTHING else 1.0), true)
		return
	if mode == Mode.NORMAL:
		_show_reach(champion, champion.get_castable(shown))
		return
	var ability: AbilityData = champion.get_castable(aiming_slot)
	if ability:
		_show_aim(champion, ability, _rig.mouse_ground_position())


## How far the basic attack reaches from the middle of the hero. Whoever stands on this ring or touches it is struck.
static func attack_ring(champion: Champion) -> float:
	return champion.attack_range + champion.radius


## The mouse rests on an ability: how far it goes, and how it lies on the ground in front of the hero.
func _show_reach(champion: Champion, ability: AbilityData) -> void:
	if ability == null:
		return
	var here: Vector3 = champion.display_position()
	var reach: float = ability.around_caster()
	if ability.targeting != AbilityData.Targeting.NONE:
		reach = ability.aim_reach() + (champion.radius if ability.targeting == AbilityData.Targeting.UNIT else 0.0)
		var ahead: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, champion.visual.rotation.y if champion.visual else 0.0)
		_show_aim(champion, ability, here + ahead * minf(reach, maxf(reach * 0.6, 3.0)))
	if reach > 0.0:
		_show_range_ring(here, reach, Color(ability.color.lightened(0.25), 1.0), true)


## Draws the area that the ability would cover if it were cast at `target` now.
func _show_aim(champion: Champion, ability: AbilityData, target: Vector3) -> void:
	var origin := Vector3(champion.display_position().x, 0.0, champion.display_position().z)
	var tint: Color = ability.color.lightened(0.25)
	var open: float = _opening()
	var offset := Vector3(target.x - origin.x, 0.0, target.z - origin.z)
	match ability.targeting:
		AbilityData.Targeting.DIRECTION:
			var length: float = ability.aim_reach()
			_show_range_ring(origin, length, Color(tint, 0.45))
			_aim_pivot.global_position = origin
			if offset.length_squared() > 0.01:
				_aim_pivot.rotation.y = atan2(-offset.x, -offset.z)
			if ability is ConeAbility:
				_aim_fan.visible = true
				_aim_fan.scale = Vector3(length, 1.0, length) * lerpf(0.55, 1.0, open)
				var fan := _aim_fan.material_override as ShaderMaterial
				fan.set_shader_parameter("size", Vector2.ONE * length)
				fan.set_shader_parameter("edge_width", 0.12 / length)
				fan.set_shader_parameter("cone", deg_to_rad((ability as ConeAbility).cone_degrees) * 0.5)
				_tint(_aim_fan, Color(tint, open))
				return
			_aim_rect.visible = true
			Fx.size_marker(_aim_rect, Vector2(ability.aim_size(), length * lerpf(0.55, 1.0, open)))
			_tint(_aim_rect, Color(tint, open))
		AbilityData.Targeting.POINT:
			_show_range_ring(origin, ability.cast_range, Color(tint, 0.55))
			_aim_circle.visible = true
			_aim_circle.global_position = _on_ground(origin + offset.limit_length(ability.cast_range))
			Fx.size_marker(_aim_circle, Vector2.ONE * maxf(ability.aim_size(), 0.6) * lerpf(1.35, 1.0, open))
			_tint(_aim_circle, Color(tint, open))
		AbilityData.Targeting.UNIT:
			_show_range_ring(origin, ability.cast_range + champion.radius, Color(tint, 0.85))


## Aim markers unfold in a moment instead of popping up.
func _opening() -> float:
	return 1.0 - pow(1.0 - clampf(_aim_time / 0.16, 0.0, 1.0), 3.0)


func _show_range_ring(origin: Vector3, ring_radius: float, color: Color, bold: bool = false) -> void:
	(_range_ring.material_override as ShaderMaterial).set_shader_parameter("bold", 1.0 if bold else 0.0)
	var open: float = _opening()
	_range_ring.visible = true
	_range_ring.global_position = _on_ground(origin)
	Fx.size_marker(_range_ring, Vector2.ONE * ring_radius * lerpf(0.82, 1.0, open))
	_tint(_range_ring, Color(color, color.a * open))


func _update_cursor(champion: Champion) -> void:
	var attack: bool = mode == Mode.ATTACK_MOVE or (champion != null and hovered != null and hovered.is_targetable_by(champion.team))
	if attack != _attack_cursor:
		_attack_cursor = attack
		UICursor.set_attack(attack)


# --- Picking ---------------------------------------------------------------------------------------

func _pick_entity() -> Entity:
	var camera: Camera3D = _rig.camera
	if camera == null or get_viewport().gui_get_hovered_control() != null:
		return null
	var mouse: Vector2 = get_viewport().get_mouse_position()
	var best: Entity = null
	var best_score: float = INF
	var own_team: int = _game.local_champion.team if _game.local_champion != null else GameConst.TEAM_NONE
	for entity: Entity in _game.entities.values():
		if entity.dead or (entity is Champion and (entity as Champion).is_local()):
			continue
		var center: Vector3 = entity.display_position() + Vector3(0.0, entity.bar_height * 0.4, 0.0)
		if camera.is_position_behind(center):
			continue
		var screen: Vector2 = camera.unproject_position(center)
		var half_width: float = camera.unproject_position(center + camera.global_basis.x * (entity.radius + 0.35)).distance_to(screen)
		var half_height: float = camera.unproject_position(center + Vector3.UP * (entity.bar_height * 0.55)).distance_to(screen)
		var offset: Vector2 = mouse - screen
		var normalized := Vector2(offset.x / maxf(half_width, 8.0), offset.y / maxf(half_height, 10.0))
		var score: float = normalized.length()
		# In a crowd the click means the enemy, and among enemies the hero; an enemy is also hit by a near miss.
		var enemy: bool = own_team != GameConst.TEAM_NONE and entity.is_targetable_by(own_team)
		if score > (1.3 if enemy else 1.0):
			continue
		if not enemy:
			score += 2.0
		elif entity is Champion:
			score *= 0.7
		if score < best_score:
			best_score = score
			best = entity
	return best


func _nearest_enemy_to_cursor(team: int, max_distance: float, heroes_only: bool = false) -> Entity:
	var ground: Vector3 = _rig.mouse_ground_position()
	var best: Entity = null
	var best_distance: float = max_distance
	for entity: Entity in _game.entities.values():
		if entity.is_structure() or not entity.is_targetable_by(team) or (heroes_only and not entity is Champion):
			continue
		var seen: Vector3 = entity.display_position()
		var d: float = Vector2(seen.x - ground.x, seen.z - ground.z).length() - entity.radius
		if d < best_distance:
			best_distance = d
			best = entity
	return best


## Whom an attack on the way is meant for when the click has missed him: a hero sooner than a minion.
func _enemy_next_to_click(team: int) -> Entity:
	var foe: Entity = _nearest_enemy_to_cursor(team, 2.5, true)
	return foe if foe else _nearest_enemy_to_cursor(team, 1.5)


# --- Input ------------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _game.phase != Game.Phase.PLAYING or is_input_blocked():
		return
	if event.is_action_pressed("zoom_in"):
		_rig.zoom(-1.0)
		return
	if event.is_action_pressed("zoom_out"):
		_rig.zoom(1.0)
		return
	if event.is_action_pressed("camera_lock"):
		_rig.toggle_lock()
		_game.announcement.emit("Camera locked" if _rig.locked else "Free camera: push the edge of the screen, %s goes back to your hero" % Keys.label("camera_center"),
				Color(0.8, 0.85, 0.9), false)
		return
	var champion: Champion = _game.local_champion
	if champion == null:
		return

	if event.is_action_pressed("ping_danger"):
		_game.cmd_ping.rpc_id(1, GameConst.PingType.DANGER, _rig.mouse_ground_position())
		get_viewport().set_input_as_handled()
		return

	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.pressed:
			if mouse_event.alt_pressed or Input.is_key_pressed(KEY_ALT):
				get_viewport().set_input_as_handled()
				var p_type: int = GameConst.PingType.DANGER if mouse_event.button_index == MOUSE_BUTTON_RIGHT else GameConst.PingType.ALERT
				_game.cmd_ping.rpc_id(1, p_type, _rig.mouse_ground_position())
				return
			if (mouse_event.ctrl_pressed or Input.is_key_pressed(KEY_CTRL)) and mouse_event.button_index == MOUSE_BUTTON_LEFT:
				get_viewport().set_input_as_handled()
				_game.cmd_ping.rpc_id(1, GameConst.PingType.ON_MY_WAY, _rig.mouse_ground_position())
				return

		if mouse_event.button_index == MOUSE_BUTTON_RIGHT and mouse_event.pressed:
			_rig.cancel_minimap_peek()
			get_viewport().set_input_as_handled()
			if mode == Mode.AIMING:
				cancel_aim()
				return
			mode = Mode.NORMAL
			if champion.dead:
				return
			# Holding the button leads the hero around, but not after a click on an enemy: that order stays.
			_right_held = not _issue_smart_click(champion)
			_move_repeat = MOVE_REPEAT_INTERVAL
		elif mouse_event.button_index == MOUSE_BUTTON_LEFT and mouse_event.pressed:
			if mode == Mode.AIMING:
				get_viewport().set_input_as_handled()
				_cast_aimed(champion)
			elif mode == Mode.ATTACK_MOVE:
				get_viewport().set_input_as_handled()
				mode = Mode.NORMAL
				_right_held = false  # A right button that is still down would lead him away again.
				hovered = _pick_entity()
				var point: Vector3 = _rig.mouse_ground_position()
				if hovered and hovered.is_targetable_by(champion.team):
					_game.cmd_attack.rpc_id(1, hovered.net_id, point)
					Fx.click_marker(_game.local_fx, hovered.display_position(), Color(1.0, 0.3, 0.25, 0.95))
				else:
					var wanted: Entity = _enemy_next_to_click(champion.team)
					_game.cmd_attack_move.rpc_id(1, point, wanted.net_id if wanted else -1)
					Fx.click_marker(_game.local_fx, point, Color(1.0, 0.35, 0.3, 0.9))
		return

	if champion.dead:
		return
	if event.is_action_pressed("feed"):
		_game.pilons.ask()
		return
	if event.is_action_pressed("stop"):
		cancel_aim()
		mode = Mode.NORMAL
		_game.cmd_stop.rpc_id(1)
		return
	if event.is_action_pressed("attack_move"):
		cancel_aim()
		mode = Mode.ATTACK_MOVE
		return
	if event.is_action_pressed("recall"):
		cancel_aim()
		_game.cmd_recall.rpc_id(1)
		return
	for action: StringName in CAST_ACTIONS:
		var slot: int = CAST_ACTIONS[action]
		if event.is_action_pressed(action):
			if slot < 4 and Input.is_action_pressed("level_up_modifier"):
				_game.cmd_level_ability.rpc_id(1, slot)
			elif slot < Champion.ITEM_SLOT or champion.get_castable(slot) != null:
				begin_aim(slot)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_released(action) and mode == Mode.AIMING and aiming_slot == slot:
			_cast_aimed(champion)
			get_viewport().set_input_as_handled()
			return


## Attacks the enemy under the mouse or walks there. Returns whether it was an attack.
func _issue_smart_click(champion: Champion) -> bool:
	hovered = _pick_entity()  # The mouse may have moved since the last frame.
	if hovered and hovered.is_targetable_by(champion.team):
		_game.cmd_attack.rpc_id(1, hovered.net_id)
		Fx.click_marker(_game.local_fx, hovered.display_position(), Color(1.0, 0.3, 0.25, 0.95))
		return true
	var point: Vector3 = _rig.mouse_ground_position()
	_game.cmd_move.rpc_id(1, point)
	Fx.click_marker(_game.local_fx, point, Color(0.4, 1.0, 0.5, 0.9))
	return false


## Client-side pre-check so the HUD can give instant feedback. The server re-validates everything.
func local_cast_error(champion: Champion, slot: int) -> String:
	var ability: AbilityData = champion.get_castable(slot)
	if ability == null:
		return "invalid"
	if slot < 4 and champion.ability_ranks[slot] <= 0:
		return "not_learned"
	if champion.castable_wait(slot) > (Champion.EARLY - 0.05 if slot < 4 else 0.0):
		return "cooldown"
	if slot < 4 and champion.mana < champion.mana_cost(slot):
		return "mana"
	if champion.status_flags & GameConst.FLAG_STUNNED and ability.id != &"cleanse" and slot < Champion.ITEM_SLOT:
		return "stunned"
	return ""


func begin_aim(slot: int) -> void:
	var champion: Champion = _game.local_champion
	if champion == null or champion.dead:
		return
	var error: String = local_cast_error(champion, slot)
	if error != "":
		_game.command_failed.emit(slot, error)
		return
	var ability: AbilityData = champion.get_castable(slot)
	if ability.targeting == AbilityData.Targeting.NONE:
		_game.cmd_cast.rpc_id(1, slot, champion.global_position, -1)
		return
	# A flash has to happen the moment the key goes down, and so does the jump after the snowball.
	if ability.id == &"flash" or (ability.id == &"snowball" and champion.spell_mark >= 0):
		cancel_aim()
		_game.cmd_cast.rpc_id(1, slot, _rig.mouse_ground_position(), -1)
		return
	mode = Mode.AIMING
	aiming_slot = slot
	if Settings.quick_cast and not Input.is_key_pressed(KEY_SHIFT):
		_cast_aimed(champion)


func cancel_aim() -> void:
	if mode == Mode.AIMING:
		mode = Mode.NORMAL
	aiming_slot = -1


func _cast_aimed(champion: Champion) -> void:
	var slot: int = aiming_slot
	var ability: AbilityData = champion.get_castable(slot)
	cancel_aim()
	if ability == null:
		return
	var point: Vector3 = _rig.mouse_ground_position()
	var target_id: int = -1
	if ability.targeting == AbilityData.Targeting.UNIT:
		var heroes_only: bool = slot >= Champion.SPELL_SLOT
		var target: Entity = hovered
		if target == null or target.is_structure() or not target.is_targetable_by(champion.team) or (heroes_only and not target is Champion):
			target = _nearest_enemy_to_cursor(champion.team, 4.0 if heroes_only else 2.5, heroes_only)
		if target == null:
			_game.command_failed.emit(slot, "no_target")
			return
		target_id = target.net_id
		point = target.global_position
	_game.cmd_cast.rpc_id(1, slot, point, target_id)
