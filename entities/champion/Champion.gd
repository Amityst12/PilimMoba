class_name Champion
extends Entity
## A player- or bot-controlled champion.
##
## Server: executes orders (move / attack / attack-move / cast), validates every command,
## handles leveling, items, recall and respawn.
## Clients: render the model and read the replicated state for HUD / overhead bars.

enum Order { IDLE, MOVE, ATTACK, ATTACK_MOVE }

const ATTACK_MOVE_ACQUIRE_BONUS: float = 3.5
const IDLE_ACQUIRE_INTERVAL: float = 0.25
## An ability key that is pressed this many seconds too early is kept and carried out as soon as it can be.
const EARLY: float = 0.35
## What a key casts: 0-3 the abilities, from here on the two spells, and then the six items.
const SPELL_SLOT: int = 10
const ITEM_SLOT: int = 20
## Blows older than this do not belong to the fight any more (see note_blow).
const FIGHT_MEMORY: float = 10.0

# --- Replicated (spawn) ------------------------------------------------------------
var champion_id: String = "arcanist"
var player_name: String = "Champion"
var look: int = 0

# --- Replicated (on change) -------------------------------------------------------
var owner_peer_id: int = 0
var is_bot: bool = false
var max_mana: float = 300.0
var level: int = GameConst.STARTING_LEVEL
var xp: float = 0.0
var gold: int = GameConst.STARTING_GOLD
var kills: int = 0
var deaths: int = 0
var assists: int = 0
var creep_score: int = 0
var skill_points: int = GameConst.STARTING_SKILL_POINTS
var ability_ranks: PackedInt32Array = PackedInt32Array([0, 0, 0, 0])
var cooldown_ends: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var items: PackedStringArray = PackedStringArray()
var respawn_at: float = 0.0
var passive_stacks: int = 0
## [AD, AP, armor, MR, attack speed, move speed, range, cooldown fraction, crit, lifesteal, omnivamp, haste]
var stat_block: PackedFloat32Array = PackedFloat32Array():
	set(value):
		stat_block = value
		_learn_numbers()
## Hero spells (see SpellDB): their ids, when they are ready again, and the unit hit by the snowball that can be jumped to.
var spells: PackedStringArray = SpellDB.DEFAULT
var spell_ends: PackedFloat32Array = PackedFloat32Array([0.0, 0.0])
var spell_mark: int = -1
## Augments (see AugmentDB): the chosen ones, the cards on offer now, and how often each card can still be swapped.
var augments: PackedStringArray = PackedStringArray():
	set(value):
		augments = value
		_kit.clear()
## The abilities, changed by the augments of this hero (see Signatures). Made anew when it is empty.
var _kit: Array[AbilityData] = []
var augment_offer: PackedStringArray = PackedStringArray()
var augment_rerolls: PackedInt32Array = PackedInt32Array()
var _cards_seen: PackedStringArray = []     # Every card shown in this match; a card that was sent away does not return.
var _cards_of_round: PackedStringArray = []
## The numbers on the icons of the augments and then the items (see Perk.badge).
var badges: PackedInt32Array = PackedInt32Array()
## How many things that were bought or sold can still be taken back.
var undo_steps: int = 0
var effects: PackedFloat32Array = PackedFloat32Array()  ## See StatusController.summary().
var body_size: float = 1.0:
	set(value):
		if value != body_size:
			body_size = value
			if is_node_ready():
				_apply_size()
var cast_slot: int = -1
var cast_end: float = 0.0
var recall_end: float = 0.0
var is_concealed: bool = false
var current_brush_idx: int = -1
var reveal_timer: float = 0.0

# --- Replicated (always) ----------------------------------------------------------
var mana: float = 300.0

# --- Server-only ------------------------------------------------------------------
var data: ChampionData
var brain: BotBrain
var order: Order = Order.IDLE
var order_point: Vector3 = Vector3.ZERO
var order_target_id: int = -1
var passive_timer: float = 0.0
var mana_regen: float = 1.0
var cdr: float = 0.0
var haste: float = 0.0
var crit: float = 0.0
var crit_damage: float = 1.75
var lifesteal: float = 0.0
var omnivamp: float = 0.0
var lethality: float = 0.0
var armor_pen: float = 0.0
var magic_pen: float = 0.0
var magic_pen_pct: float = 0.0
var tenacity: float = 0.0
var heal_power: float = 0.0
var heal_in: float = 0.0
## The next number that is shown belongs to a critical strike.
var critting: bool = false
var perks: Array[Perk] = []
var augment_round: int = 0               # How many rounds of cards were offered.
var _mark_until: float = 0.0
var _trades: Array[Dictionary] = []      # What was bought and sold since the hero came to the base (see undo_trade).
var _perk_memory: Dictionary = {}        # Perk id -> Perk. Sold and bought again, an item keeps its stacks.
var damage_log: Dictionary = {}          # champion net_id -> game time of last damage
var kill_streak: int = 0
## Falls since the last kill or assist.
var fall_streak: int = 0
## What it was worth when it fell, and on what streak it was.
var fell_worth: int = GameConst.KILL_GOLD
var fell_streak: int = 0
var multi_kill_count: int = 0
var last_kill_time: float = -100.0
var last_combat_time: float = -100.0
var last_damaged_time: float = -100.0
var next_taunt_time: float = 0.0
var next_ping_time: float = 0.0
var next_sticker_time: float = 0.0  # Server.
var sticker: int = -1  # What is shown over the head on this computer, and since when.
var sticker_since: float = -100.0
var damage_dealt: float = 0.0            # To champions, over the whole match.
var damage_taken: float = 0.0
var gold_earned: int = GameConst.STARTING_GOLD
var deeds: Dictionary = {}               ## Everything else worth telling at the end (server, see AwardDB and MatchLog).
var mastery: int = 0                     ## How well the player masters this hero (see Profile).
var crest_since: float = -100.0          ## When the crest was last shown over the head.
## Damage to heroes by its cause (see Entity.last_cause), over the whole match. Known to the server only.
var dealt_by: Dictionary = {}
## The blows of this fight: {"by": net id, "cause": cause, "type": kind of damage, "amount": sum, "time": last one}.
var fight_log: Array[Dictionary] = []
var healing_done: float = 0.0

var _auto_acquired: bool = false
var _wanted_id: int = -1  # Whom the player means with an attack on the way.
var _pending_cast: Dictionary = {}
var _queued_cast: Dictionary = {}
var _early_cast: Dictionary = {}
var _dash: Dictionary = {}
var _repath_timer: float = 0.0
var _acquire_timer: float = 0.0
var _stat_timer: float = 0.0
const MEMORY: float = 4.0
var _losses: Array[Vector2] = []  # Server: when he lost health, and how much (see lost_within).
var _strike: Dictionary = {}  # Server: the ability in the next basic attack (StrikeAbility) and its rank.
var _gold_accumulator: float = 0.0

@onready var nav_agent: NavigationAgent3D = $NavigationAgent3D

# --- Presentation (every client) ---------------------------------------------------------------
const DASH_FX_SPEED: float = 12.0

var dash_style: String = ""
var dash_color: Color = Color(0.7, 0.85, 1.0)
var shield_style: String = ""
var shield_color: Color = Color(0.55, 0.8, 1.0)
var _dash_ribbon: Node3D
var _dash_heard_until: int = 0  # A guest may get the whole of a short dash between two updates; the message of it always comes.
var _dash_seen_at: int = -1000
var _charge_fx: Node3D
var _dash_linger: float = 0.0
var _ghost_left: float = 0.0
var _bubble: MeshInstance3D
var _seen_shield: float = 0.0
var _shield_hit: float = 0.0
var _seen_flags: int = 0
var _status_fx: Dictionary = {}
var _auras: Dictionary = {}
var _seen_augments: PackedStringArray = []
var _seen_items: PackedStringArray = []
var _transparency: float = 0.0
var _line_color := Color(0.0, 0.0, 0.0, 0.0)


## Heroes tower over the minions: how much larger they are than their models, how much wider the circle is in which
## they are hit, and how much more room they take up next to others.
const BUILD: float = 1.5
const GIRTH: float = 1.28
const ELBOWS: float = 1.8


func _ready() -> void:
	data = ChampionDB.get_champion(StringName(champion_id))
	if data == null:
		data = ChampionDB.get_champion(ChampionDB.default_id())
	build = BUILD
	if visual:
		visual.scale = Vector3.ONE * build
	radius = data.radius * GIRTH
	body = data.radius * ELBOWS
	attack_projectile_style = data.attack_projectile_style
	attack_projectile_speed = data.attack_projectile_speed
	attack_windup_ratio = data.attack_windup
	if data.attack_range > 2.5 and attack_projectile_style == &"":
		attack_projectile_style = &"basic_ranged"
	_plain_bar_height = bar_height * build * 0.98
	nav_agent.radius = radius
	nav_agent.avoidance_enabled = false
	if visual and data.model_scene:
		var model: Node3D = data.model_scene.instantiate() as Node3D
		model.name = "Model"
		if model is RiggedChampionModel:
			(model as RiggedChampionModel).look = look
		visual.add_child(model)
		ModelLib.take_side(model, team)
		_model_scale = model.scale
	_apply_size()
	super._ready()
	if multiplayer.is_server():
		_initialize_server_state()
	else:
		_learn_numbers()


func _initialize_server_state() -> void:
	rebuild_perks()
	health = max_health
	mana = max_mana
	if is_bot and brain == null:
		brain = BotBrain.new(self)


var _plain_bar_height: float = 2.4
var _model_scale: Vector3 = Vector3.ONE
var _size_tween: Tween


## Growing and shrinking heroes: model, hit circle and health bar.
func _apply_size() -> void:
	radius = data.radius * GIRTH * body_size
	body = data.radius * ELBOWS * body_size
	bar_height = _plain_bar_height * (0.25 + 0.75 * body_size)
	var model: Node3D = visual.get_node_or_null("Model") as Node3D if visual else null
	if model == null:
		return
	if _size_tween:
		_size_tween.kill()
	if not is_inside_tree() or Fx.is_headless():
		model.scale = _model_scale * body_size
	else:
		_size_tween = create_tween()
		_size_tween.tween_property(model, "scale", _model_scale * body_size, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func get_kind() -> Kind:
	return Kind.CHAMPION


func get_display_name() -> String:
	return player_name


func is_local() -> bool:
	return owner_peer_id != 0 and owner_peer_id == multiplayer.get_unique_id()


func get_ability(slot: int) -> AbilityData:
	if data == null or slot < 0 or slot >= data.abilities.size():
		return null
	if _kit.is_empty():
		_kit = Signatures.kit(self)
	return _kit[slot]


func get_cooldown_remaining(slot: int) -> float:
	if Game.current == null or slot < 0 or slot >= cooldown_ends.size():
		return 0.0
	return maxf(0.0, cooldown_ends[slot] - Game.current.game_time)


## The ability, spell or item behind a key, in the form of an ability.
func get_castable(slot: int) -> AbilityData:
	if slot >= ITEM_SLOT:
		return ItemDB.as_ability(items[slot - ITEM_SLOT]) if slot - ITEM_SLOT < items.size() else null
	if slot >= SPELL_SLOT:
		return SpellDB.as_ability(spells[slot - SPELL_SLOT]) if slot - SPELL_SLOT < spells.size() else null
	return get_ability(slot)


## Seconds until the key works again.
func castable_wait(slot: int) -> float:
	if slot >= ITEM_SLOT:
		var at: int = augments.size() + slot - ITEM_SLOT
		return float(maxi(0, -badges[at])) if at < badges.size() else 0.0
	if slot >= SPELL_SLOT:
		var index: int = slot - SPELL_SLOT
		if index >= spell_ends.size() or Game.current == null or (spell_mark >= 0 and spells[index] == "snowball"):
			return 0.0
		return maxf(0.0, spell_ends[index] - Game.current.game_time)
	return get_cooldown_remaining(slot)


func in_a_rush() -> bool:
	return Game.current != null and Game.current.rush() > 1.0


func mana_cost(slot: int) -> float:
	var ability: AbilityData = get_ability(slot)
	return 0.0 if ability == null or augments.has("bottomless_trunk") or in_a_rush() else ability.get_mana_cost(maxi(ability_ranks[slot], 1))


## Which stat makes the hero stronger, going by its abilities.
func likes_ability_power() -> bool:
	var ad: float = 0.0
	var ap: float = 0.0
	for ability: AbilityData in data.abilities:
		ad += ability.ad_ratio
		ap += ability.ap_ratio
	return ap > ad


## Lives from basic attacks.
func is_attacker() -> bool:
	return data.role in ["Marksman", "Fighter", "Assassin", "Duelist", "Skirmisher"]


func can_control() -> bool:
	return data.abilities.any(func(ability: AbilityData) -> bool:
		return ability.target_effects.any(func(effect: StatusEffectData) -> bool: return effect.kind in CONTROL))


func xp_fraction() -> float:
	if level >= GameConst.MAX_LEVEL:
		return 1.0
	return clampf(xp / GameConst.xp_to_next_level(level), 0.0, 1.0)


func mana_fraction() -> float:
	return mana / max_mana if max_mana > 0.0 else 0.0


func is_recalling() -> bool:
	return recall_end > 0.0


func is_dashing() -> bool:
	return not _dash.is_empty()


## Whether it is walking up to this unit on purpose. Then neither of them steps aside.
func is_after(other: Entity) -> bool:
	return (order_target_id == other.net_id and order in [Order.ATTACK, Order.ATTACK_MOVE]) \
			or (not _queued_cast.is_empty() and int(_queued_cast["target_id"]) == other.net_id)


func is_casting() -> bool:
	return not _pending_cast.is_empty()


func respawn_time_left() -> float:
	if not dead or Game.current == null:
		return 0.0
	return maxf(0.0, respawn_at - Game.current.game_time)


## Whether an ability rank-up is currently allowed (works on clients too, uses replicated state).
func can_level_ability(slot: int) -> bool:
	var ability: AbilityData = get_ability(slot)
	if ability == null or skill_points <= 0:
		return false
	var rank: int = ability_ranks[slot]
	if rank >= ability.max_rank:
		return false
	if ability.is_ultimate:
		return rank < GameConst.ULT_RANK_LEVELS.size() and level >= GameConst.ULT_RANK_LEVELS[rank]
	return rank < (level + 2) / 2


# --- Orders (server) ------------------------------------------------------------------

func order_move(point: Vector3) -> void:
	if dead:
		return
	_clear_actions()
	order = Order.MOVE
	order_point = Game.current.clamp_to_navmesh(point) if Game.current else point
	head_for(order_point)


func order_attack(target: Entity) -> void:
	if dead or target == null or not target.is_targetable_by(team):
		return
	if order == Order.ATTACK and order_target_id == target.net_id and _queued_cast.is_empty():
		return
	_clear_actions()
	order = Order.ATTACK
	order_target_id = target.net_id
	_auto_acquired = false
	_repath_timer = 0.0


## `wanted`: the enemy next to the click. He comes before the others as soon as he is close enough.
func order_attack_move(point: Vector3, wanted: int = -1) -> void:
	if dead:
		return
	_wanted_id = wanted
	var first: Entity = _next_on_the_way()
	var struck: Entity = Game.current.get_entity(_windup_target_id) if is_winding_up() else null
	if struck != null and struck.is_targetable_by(team) and (first == struck or first == null or first.net_id != wanted):
		first = struck  # Clicking once more does not take back a blow that has begun.
		cancel_recall()
		_queued_cast = {}
	else:
		_clear_actions()
	order = Order.ATTACK_MOVE
	order_point = Game.current.clamp_to_navmesh(point) if Game.current else point
	order_target_id = first.net_id if first else -1
	_acquire_timer = 0.15
	_repath_timer = 0.0
	head_for(order_point)


## Whom an attack on the way strikes next: the wanted one if he is close enough, else the closest.
func _next_on_the_way() -> Entity:
	var reach: float = attack_range + ATTACK_MOVE_ACQUIRE_BONUS
	var wanted: Entity = Game.current.get_entity(_wanted_id)
	if wanted != null and wanted.is_targetable_by(team) and edge_distance_to(wanted) <= reach:
		return wanted
	return _find_attack_target(reach)


func order_stop() -> void:
	_clear_actions()
	_early_cast = {}
	order = Order.IDLE
	order_target_id = -1
	velocity = Vector3.ZERO
	head_for(global_position)


func _clear_actions() -> void:
	cancel_recall()
	_queued_cast = {}
	if is_winding_up():
		cancel_attack_windup()


# --- Server simulation ---------------------------------------------------------------------

## The gold that comes by itself, also while the hero is down.
func _earn(delta: float) -> void:
	_gold_accumulator += GameConst.PASSIVE_GOLD_PER_SEC * Game.current.rush() * delta
	if _gold_accumulator >= 1.0:
		var whole: int = int(_gold_accumulator)
		gold += whole
		gold_earned += whole
		_gold_accumulator -= float(whole)


func _dead_tick(delta: float) -> void:
	_earn(delta)


func _server_tick(delta: float, now: float) -> void:
	health = minf(max_health, health + health_regen * delta)
	mana = minf(max_mana, mana + mana_regen * delta)
	_earn(delta)
	if undo_steps > 0 and not can_shop():
		settle_trades()
	if data.passive:
		data.passive.on_tick(self, delta)
	for perk: Perk in perks:
		perk.on_tick(self, delta)
	_stat_timer -= delta
	if _stat_timer <= 0.0:
		_stat_timer = 0.2
		_update_stat_block()

	if Game.current and Game.current.arena:
		var b_idx: int = Game.current.arena.get_brush_index(global_position)
		current_brush_idx = b_idx
		if reveal_timer > 0.0:
			reveal_timer -= delta
		is_concealed = b_idx != -1 and reveal_timer <= 0.0
	if spell_mark >= 0 and (now > _mark_until or Game.current.get_entity(spell_mark) == null or Game.current.get_entity(spell_mark).dead):
		spell_mark = -1
	if augment_offer.is_empty():
		_offer_augments()
	if brain:
		brain.think(delta, now)
	if recall_end > 0.0 and now >= recall_end:
		_complete_recall()
	if carried:
		velocity = Vector3.ZERO  # Orders given in the air are carried out after the landing.
		return
	if not _early_cast.is_empty():
		_try_early_cast(now)

	if not _dash.is_empty():
		_process_dash(delta)
		return
	if statuses.stunned:
		velocity = Vector3.ZERO
		return
	if not _pending_cast.is_empty():
		velocity = Vector3.ZERO
		_process_pending_cast(now)
		return
	process_attack_windup(now)
	if not _queued_cast.is_empty():
		_process_queued_cast(delta)
		return

	match order:
		Order.IDLE:
			velocity = Vector3.ZERO
			_acquire_timer -= delta
			if _acquire_timer <= 0.0 and recall_end <= 0.0:
				_acquire_timer = IDLE_ACQUIRE_INTERVAL
				var target: Entity = _find_attack_target(attack_range + 0.3)
				if target:
					order = Order.ATTACK
					order_target_id = target.net_id
					_auto_acquired = true
		Order.MOVE:
			if _move_along_path(delta):
				order = Order.IDLE
		Order.ATTACK:
			var target: Entity = Game.current.get_entity(order_target_id)
			if target == null or not target.is_targetable_by(team):
				order = Order.IDLE
				velocity = Vector3.ZERO
			elif _auto_acquired and edge_distance_to(target) > attack_range + 2.5:
				order = Order.IDLE
				velocity = Vector3.ZERO
			else:
				_attack_target_step(target, delta, now)
		Order.ATTACK_MOVE:
			var target: Entity = Game.current.get_entity(order_target_id)
			if target != null and not target.is_targetable_by(team):
				target = null
			# Whoever gets out of reach is let go for somebody closer, and nobody is followed for ever.
			if target == null or (not is_winding_up() and not in_attack_range(target)):
				_acquire_timer -= delta
				if _acquire_timer <= 0.0:
					_acquire_timer = 0.15
					target = _next_on_the_way()
					if target == null:
						head_for(order_point)
				order_target_id = target.net_id if target else -1
			if target:
				_attack_target_step(target, delta, now)
			elif _move_along_path(delta):
				order = Order.IDLE


func _attack_target_step(target: Entity, delta: float, now: float) -> void:
	# Up close, stay on the heels of someone who runs while the next swing gets ready, instead of stopping and starting.
	var on_heels: bool = attack_projectile_style == &"" and target.mobile and not is_winding_up() and not can_start_attack(now) \
			and target.net_velocity.length_squared() > 1.0 and edge_distance_to(target) > attack_range * 0.4
	if in_attack_range(target) and not on_heels:
		velocity = Vector3.ZERO
		face_point(target.global_position)
		if can_start_attack(now):
			begin_attack(target, now)
			last_combat_time = now
	elif is_winding_up():
		velocity = Vector3.ZERO
	else:
		_chase(target, delta)


func _chase(target: Entity, delta: float) -> void:
	_repath_timer -= delta
	var goal: Vector3 = target.flat_position()
	if _repath_timer <= 0.0 or _goal.distance_squared_to(goal) > 0.25:
		_repath_timer = 0.25
		head_for(goal)
	_move_along_path(delta)


## Moves along the navigation path. Returns true once the destination is reached.
func _move_along_path(delta: float) -> bool:
	if statuses.rooted:
		velocity = Vector3.ZERO
		return false
	var next: Vector3 = _next_step(delta)
	if next == Vector3.INF:
		velocity = Vector3.ZERO
		return true
	var offset := Vector3(next.x - global_position.x, 0.0, next.z - global_position.z)
	var distance: float = offset.length()
	if distance < 0.001:
		velocity = Vector3.ZERO
		return false
	var dir: Vector3 = offset / distance
	var speed: float = get_move_speed()
	velocity = dir * minf(speed, distance / maxf(delta, 0.0001))
	move_and_slide()
	global_position.y = 0.0
	turn_towards_direction(dir, delta, 20.0)
	return false


func _find_attack_target(search_range: float) -> Entity:
	var best: Entity = null
	var best_score: float = INF
	for entity: Entity in Game.current.find_enemies_in_radius(team, global_position, search_range + radius, true):
		if not entity.is_targetable_by(team):
			continue
		var score: float = edge_distance_to(entity)
		if entity.is_structure():
			score += 50.0  # Prefer units over structures.
		if score < best_score:
			best_score = score
			best = entity
	return best


# --- Casting (server) ---------------------------------------------------------------------

## Validates and starts casting an ability. Returns "" on success or an error code.
func try_cast(slot: int, target_pos: Vector3, target_id: int) -> String:
	if dead:
		return "dead"
	if slot >= ITEM_SLOT:
		return use_item(slot - ITEM_SLOT, target_pos)
	if slot >= SPELL_SLOT:
		return SpellDB.cast(self, slot - SPELL_SLOT, target_pos, target_id)
	var ability: AbilityData = get_ability(slot)
	if ability == null:
		return "invalid"
	var rank: int = ability_ranks[slot]
	if rank <= 0:
		return "not_learned"
	var now: float = Game.current.game_time
	var wait: float = cooldown_ends[slot] - now
	if wait > EARLY:
		return "cooldown"
	if _is_out(ability):
		_early_cast = {"slot": slot, "pos": target_pos, "target_id": target_id, "until": now + EARLY}
		return "stunned"
	if wait > 0.05 or carried or not _pending_cast.is_empty() or not _dash.is_empty():
		_early_cast = {"slot": slot, "pos": target_pos, "target_id": target_id, "until": maxf(now + EARLY, cast_end) + 0.1}
		return ""
	if mana < mana_cost(slot):
		return "mana"
	if ability.blocked_by_root and statuses.rooted:
		return "rooted"
	target_pos = Game.current.clamp_to_map(target_pos)
	var target: Entity = null
	if ability.targeting == AbilityData.Targeting.UNIT:
		target = Game.current.get_entity(target_id)
		if target == null or not target.is_targetable_by(team) or target.is_structure() or (ability.heroes_only and not target is Champion):
			return "invalid_target"
		if edge_distance_to(target) > ability.cast_range:
			# Walk into range, then cast automatically.
			cancel_recall()
			_queued_cast = {"slot": slot, "target_id": target_id}
			_repath_timer = 0.0
			return ""
		target_pos = target.flat_position()
	_commit_cast(slot, ability, rank, target_pos, target)
	return ""


## Stunned, and this ability does not help. In the air nothing helps: whoever throws him lets him land first.
func _is_out(ability: AbilityData) -> bool:
	return statuses.stunned and (ability == null or not ability.frees or statuses.stasis or not _dash.is_empty())


func _try_early_cast(now: float) -> void:
	if now > float(_early_cast["until"]):
		_early_cast = {}
	elif not _is_out(get_castable(int(_early_cast["slot"]))) and _pending_cast.is_empty() and _dash.is_empty() \
			and castable_wait(int(_early_cast["slot"])) <= 0.05:
		var kept: Dictionary = _early_cast
		_early_cast = {}
		try_cast(int(kept["slot"]), kept["pos"], int(kept["target_id"]))


## Carried out as soon as the hero is free again.
func cast_soon(slot: int, target_pos: Vector3, target_id: int) -> String:
	_early_cast = {"slot": slot, "pos": target_pos, "target_id": target_id, "until": Game.current.game_time + 0.8}
	return ""


## Walks up to the target first.
func walk_and_cast(slot: int, target_id: int) -> String:
	cancel_recall()
	_queued_cast = {"slot": slot, "target_id": target_id}
	_repath_timer = 0.0
	return ""


## The hero can jump after the snowball that hit this unit.
func mark(target: Entity, seconds: float) -> void:
	spell_mark = target.net_id
	_mark_until = Game.current.game_time + seconds
	if target is Champion:
		(target as Champion).reveal_timer = seconds


func spell_cooldown_factor(spell: String) -> float:
	var factor: float = GameConst.RUSH_SPELLS if in_a_rush() else 1.0
	for perk: Perk in perks:
		factor *= perk.spell_cooldown_factor(self, spell)
	return factor


func use_item(index: int, point: Vector3) -> String:
	if index < 0 or index >= items.size():
		return "invalid"
	var perk: Perk = _perk_memory.get(items[index])
	if perk == null or not ItemDB.is_active(items[index]):
		return "invalid"
	if not perk.is_ready():
		return "cooldown"
	if statuses.stasis or (statuses.stunned and not bool(ItemDB.get_item(items[index]).get("frees", false))):
		return "stunned"
	if is_dashing() or carried:
		return cast_soon(ITEM_SLOT + index, point, -1)
	var refusal: String = perk.use(self, point)
	if refusal == "":
		settle_trades()  # Otherwise it would have been free.
		_count_badges()
	return refusal


## Takes time off the cooldowns of the abilities in `slots`.
## The ability has been used `since` seconds ago and has to be waited for from then on.
func start_cooldown(slot: int, since: float = 0.0) -> void:
	var ends: PackedFloat32Array = cooldown_ends.duplicate()
	ends[slot] = Game.current.game_time - since + get_ability(slot).get_cooldown(ability_ranks[slot]) * (1.0 - cdr)
	cooldown_ends = ends


func shorten_cooldowns(seconds: float, slots: Array) -> void:
	var ends: PackedFloat32Array = cooldown_ends.duplicate()
	for slot: int in slots:
		ends[slot] = maxf(ends[slot] - seconds, minf(ends[slot], Game.current.game_time))
	cooldown_ends = ends


## Gets rid of everything that holds, slows or burns the hero.
func shake_off() -> void:
	for kind: int in CONTROL + [GameConst.Status.WEAKEN, GameConst.Status.WOUND]:
		statuses.remove_kind(kind)
	_burns.clear()


## Held or slowed by somebody else. What he does to himself while he aims does not count.
func is_held() -> bool:
	return statuses.held_by_others(net_id)


## Health he has really lost in the last `seconds`, at most MEMORY of them.
func lost_within(seconds: float) -> float:
	var sum: float = 0.0
	for loss: Vector2 in _losses:
		if Game.current.game_time - loss.x <= seconds:
			sum += loss.y
	return sum


## Frozen in time: nothing can touch the hero, and it cannot do anything.
func freeze(seconds: float) -> void:
	order_stop()
	_pending_cast = {}
	cast_slot = -1
	_dash = {}
	global_position.y = 0.0
	apply_status(GameConst.Status.STASIS, 0.0, seconds, self, &"stasis")


## Thrown or pulled by an enemy: it lands at `to` after `seconds` and cannot act on the way.
func displace(to: Vector3, seconds: float, by: Champion, arc: float = 0.0) -> void:
	if dead or carried or statuses.steady or statuses.stasis or statuses.untargetable:
		return
	start_dash({"mode": "leap", "to": Game.current.clamp_to_navmesh(to), "duration": seconds, "arc": arc})
	apply_status(GameConst.Status.STUN, 0.0, seconds, by, &"displaced")


# --- Augments (server) ----------------------------------------------------------------------

## The next cards, if the hero has reached the level for them. Whoever gains two rounds at once gets them one by one.
func _offer_augments() -> void:
	if not Game.current.has_augments() or augment_round >= AugmentDB.LEVELS.size() or level < AugmentDB.LEVELS[augment_round]:
		return
	augment_offer = AugmentDB.draw(self, Game.current.augment_tier(augment_round), AugmentDB.CARDS, _cards_seen)
	_cards_of_round = augment_offer.duplicate()
	_cards_seen.append_array(augment_offer)
	var rerolls := PackedInt32Array()
	rerolls.resize(augment_offer.size())
	rerolls.fill(AugmentDB.REROLLS)
	augment_rerolls = rerolls
	augment_round += 1


func choose_augment(index: int) -> bool:
	if index < 0 or index >= augment_offer.size():
		return false
	var id: String = augment_offer[index]
	augment_offer = PackedStringArray()
	gain_augment(id)
	return true


func gain_augment(id: String) -> void:
	var list: PackedStringArray = augments.duplicate()
	list.append(id)
	augments = list
	rebuild_perks()
	(_perk_memory[id] as Perk).on_gain(self)
	Game.current.on_augment_chosen(self, id)


## Swaps one card for another of the same tier.
func reroll_augment(index: int) -> bool:
	if index < 0 or index >= augment_offer.size() or augment_rerolls[index] <= 0:
		return false
	var other: PackedStringArray = AugmentDB.draw(self, AugmentDB.tier(augment_offer[index]), 1, _cards_seen, _cards_of_round)
	if other.is_empty():
		return false
	_cards_of_round.append(other[0])
	_cards_seen.append(other[0])
	var offer: PackedStringArray = augment_offer.duplicate()
	offer[index] = other[0]
	var rerolls: PackedInt32Array = augment_rerolls.duplicate()
	rerolls[index] -= 1
	augment_rerolls = rerolls
	augment_offer = offer
	return true


func _commit_cast(slot: int, ability: AbilityData, rank: int, target_pos: Vector3, target: Entity) -> void:
	var now: float = Game.current.game_time
	mana -= mana_cost(slot)
	var wait: float = ability.get_cooldown(rank) * (1.0 - cdr)
	for perk: Perk in perks:
		wait *= perk.cooldown_factor(self, slot)
	var ends: PackedFloat32Array = cooldown_ends.duplicate()
	ends[slot] = now + wait
	cooldown_ends = ends
	cancel_recall()
	if is_winding_up():
		cancel_attack_windup()
	_queued_cast = {}
	last_combat_time = now
	reveal_timer = 2.5
	is_concealed = false
	if ability.targeting != AbilityData.Targeting.NONE:
		face_point(target_pos)
	if data.passive:
		data.passive.on_ability_cast(self, slot)
	for perk: Perk in perks:
		perk.on_cast(self, slot, target_pos, target)
	Game.current.on_ability_cast(self, slot)
	if ability.cast_time > 0.0:
		_pending_cast = {
			"slot": slot, "rank": rank, "pos": target_pos,
			"target_id": target.net_id if target else -1, "fire_at": now + ability.cast_time,
		}
		cast_slot = slot
		cast_end = now + ability.cast_time
	else:
		ability.execute(self, rank, target_pos, target)


func _process_pending_cast(now: float) -> void:
	var pos: Vector3 = _pending_cast["pos"]
	face_point(pos)
	if now < float(_pending_cast["fire_at"]):
		return
	var cast: Dictionary = _pending_cast
	_pending_cast = {}
	cast_slot = -1
	var ability: AbilityData = get_ability(int(cast["slot"]))
	var target: Entity = Game.current.get_entity(int(cast["target_id"]))
	if ability.targeting == AbilityData.Targeting.UNIT:
		if target == null or not target.is_targetable_by(team):
			return
		pos = target.flat_position()
	ability.execute(self, int(cast["rank"]), pos, target)


func _process_queued_cast(delta: float) -> void:
	var slot: int = int(_queued_cast["slot"])
	var target: Entity = Game.current.get_entity(int(_queued_cast["target_id"]))
	var ability: AbilityData = get_castable(slot)
	if target == null or ability == null or not target.is_targetable_by(team):
		_queued_cast = {}
		velocity = Vector3.ZERO
		return
	if edge_distance_to(target) <= ability.cast_range:
		var target_id: int = target.net_id
		_queued_cast = {}
		velocity = Vector3.ZERO
		try_cast(slot, target.flat_position(), target_id)
	else:
		_chase(target, delta)


func level_ability(slot: int) -> bool:
	if not can_level_ability(slot):
		return false
	var ranks: PackedInt32Array = ability_ranks.duplicate()
	ranks[slot] += 1
	ability_ranks = ranks
	skill_points -= 1
	return true


# --- Movement abilities (server) ------------------------------------------------------------

## params: mode ("dash" | "leap" | "target"), to, speed, duration, arc, target_id, max_time,
##         untargetable, tag (of the status that makes him so), hop (height of a jump at a target), on_arrive (Callable)
## mode "own": on_step(delta) moves him and returns whether he is there.
func start_dash(params: Dictionary) -> void:
	_dash = params.duplicate()
	_dash["elapsed"] = 0.0
	_dash["from"] = flat_position()
	_pending_cast = {}
	cast_slot = -1
	_queued_cast = {}
	cancel_recall()
	if is_winding_up():
		cancel_attack_windup()
	velocity = Vector3.ZERO
	order = Order.IDLE
	if bool(_dash.get("untargetable", false)):
		apply_status(GameConst.Status.UNTARGETABLE, 0.0, float(_dash.get("duration", 0.5)) + 0.05, self, StringName(_dash.get("tag", &"")))
	head_for(global_position)


func _process_dash(delta: float) -> void:
	var elapsed: float = float(_dash["elapsed"]) + delta
	_dash["elapsed"] = elapsed
	match String(_dash["mode"]):
		"leap":
			var duration: float = maxf(0.05, float(_dash.get("duration", 0.5)))
			var t: float = clampf(elapsed / duration, 0.0, 1.0)
			var from: Vector3 = _dash["from"]
			var to: Vector3 = _dash["to"]
			var p: Vector3 = from.lerp(to, t)
			p.y = float(_dash.get("arc", 2.0)) * 4.0 * t * (1.0 - t)
			global_position = p
			face_point(to)
			if t >= 1.0:
				_finish_dash()
		"dash":
			var to: Vector3 = _dash["to"]
			var offset := Vector3(to.x - global_position.x, 0.0, to.z - global_position.z)
			var speed: float = float(_dash.get("speed", 20.0))
			var step: float = speed * delta
			face_point(to)
			if offset.length() <= step or elapsed > 1.5:
				velocity = offset / maxf(delta, 0.0001)
				move_and_slide()
				if _dash.has("on_pass"):
					(_dash["on_pass"] as Callable).call()
				_finish_dash()
			else:
				var before: Vector3 = global_position
				velocity = offset.normalized() * speed
				move_and_slide()
				var stopped: bool = global_position.distance_to(before) < step * 0.25
				if _dash.has("on_pass"):
					stopped = (_dash["on_pass"] as Callable).call() or stopped
				if stopped:
					_finish_dash()
		"target":
			var target: Entity = Game.current.get_entity(int(_dash.get("target_id", -1)))
			if target == null or not target.is_targetable_by(team) or elapsed > float(_dash.get("max_time", 1.0)):
				_dash = {}
				global_position.y = 0.0
				velocity = Vector3.ZERO
				return
			var step: float = float(_dash.get("speed", 20.0)) * delta
			face_point(target.global_position)
			if edge_distance_to(target) <= step + 0.15:
				_finish_dash()
			else:
				var offset := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
				global_position += offset.normalized() * step
				if _dash.has("hop"):
					var from: Vector3 = _dash["from"]
					var done: float = flat_position().distance_to(from)
					var part: float = done / maxf(0.1, done + edge_distance_to(target))
					global_position.y = float(_dash["hop"]) * 4.0 * part * (1.0 - part)
		"own":
			if (_dash["on_step"] as Callable).call(delta):
				_finish_dash()
		_:
			_dash = {}
	global_position.y = maxf(global_position.y, 0.0)


func _finish_dash() -> void:
	global_position.y = 0.0
	velocity = Vector3.ZERO
	var ended: Dictionary = _dash  # Keeps whatever moved him until he has been told.
	var callback: Callable = ended.get("on_arrive", Callable())
	_dash = {}
	# A click in the middle of the dash counts: carry on to that point.
	head_for(order_point if order in [Order.MOVE, Order.ATTACK_MOVE] else global_position)
	if callback.is_valid():
		callback.call()


func blink_to(point: Vector3) -> void:
	if is_winding_up():
		cancel_attack_windup()
	_queued_cast = {}
	global_position = Vector3(point.x, 0.0, point.z)
	net_position = global_position
	velocity = Vector3.ZERO
	order = Order.IDLE
	head_for(global_position)


# --- Recall (server) --------------------------------------------------------------------------

func start_recall() -> void:
	if not GameConst.RECALL_ENABLED:
		return
	if dead or recall_end > 0.0 or not _dash.is_empty() or not _pending_cast.is_empty() or statuses.stunned:
		return
	order_stop()
	recall_end = Game.current.game_time + GameConst.RECALL_DURATION
	Game.current.play_fx("recall", global_position, {"color": GameConst.team_flag(team), "duration": GameConst.RECALL_DURATION})


func cancel_recall() -> void:
	recall_end = 0.0


func _complete_recall() -> void:
	recall_end = 0.0
	blink_to(Game.current.fountain_position(team))
	Game.current.play_fx("blink", global_position, {"color": GameConst.team_flag(team)})


# --- Economy & progression (server) -------------------------------------------------------------

func add_gold(amount: int) -> void:
	gold += amount
	gold_earned += amount


func add_xp(amount: float) -> void:
	if level >= GameConst.MAX_LEVEL or amount <= 0.0:
		return
	xp += amount * GameConst.ARAM_XP_FACTOR
	while level < GameConst.MAX_LEVEL and xp >= GameConst.xp_to_next_level(level):
		xp -= GameConst.xp_to_next_level(level)
		_level_up()
	if level >= GameConst.MAX_LEVEL:
		xp = 0.0


func _level_up() -> void:
	level += 1
	skill_points += 1
	recalc_stats()
	if Game.current:
		Game.current.play_fx("levelup", global_position, {"color": GameConst.COLOR_GOLD})
	if brain:
		brain.on_level_up()


## Gold for bringing this hero down.
func worth() -> int:
	if kill_streak >= GameConst.BOUNTY_FROM_STREAK:
		return GameConst.KILL_GOLD + mini((kill_streak - GameConst.BOUNTY_FROM_STREAK + 1) * GameConst.BOUNTY_PER_KILL, GameConst.BOUNTY_MOST)
	return maxi(GameConst.KILL_GOLD - maxi(0, fall_streak - 1) * GameConst.WORTH_LESS_PER_FALL, GameConst.WORTH_LEAST)


## Items are bought and augment cards are chosen in the own base and whenever the hero is down.
func can_shop() -> bool:
	return dead or Arena.is_base(team, global_position)


func buy_item(item_id: String) -> String:
	if not ItemDB.exists(item_id):
		return "invalid"
	if not can_shop():
		return "not_in_base"
	var refusal: String = ItemDB.refusal(item_id, items)
	if refusal != "":
		return refusal
	var price: int = ItemDB.price(item_id, items)
	if gold < price:
		return "not_enough_gold"
	_trade(ItemDB.bag_after(item_id, items), -price)
	return ""


func sell_item(index: int) -> String:
	if index < 0 or index >= items.size() or items[index] == "":
		return "invalid"
	if not can_shop():
		return "not_in_base"
	_trade(ItemDB.bag_without(index, items), ItemDB.sale_price(items[index]))
	return ""


func _trade(bag: PackedStringArray, income: int) -> void:
	var before: Dictionary = {"bag": items, "income": income}
	var had := Vector2(health, mana)
	gold += income
	items = bag
	rebuild_perks()
	before["gained"] = Vector2(health, mana) - had
	_trades.append(before)
	undo_steps = _trades.size()


## Takes back the last thing that was bought or sold, for the whole price. That works until the hero leaves the base, uses an
## item or fights another hero.
func undo_trade() -> String:
	if _trades.is_empty():
		return "nothing_to_undo"
	if not can_shop():
		return "not_in_base"
	var last: Dictionary = _trades[-1]
	if gold < int(last["income"]):
		return "not_enough_gold"
	_trades.pop_back()
	undo_steps = _trades.size()
	gold -= int(last["income"])
	var was := Vector2(health, mana) - (last["gained"] as Vector2)
	items = last["bag"]
	rebuild_perks()
	if not dead:  # Nobody gets healthy by buying and giving back.
		health = clampf(was.x, 1.0, max_health)
		mana = clampf(was.y, 0.0, max_mana)
	return ""


## From now on nothing that was bought or sold can be taken back.
func settle_trades() -> void:
	if undo_steps > 0:
		_trades.clear()
		undo_steps = 0


## Puts an item into another place of the bag, and what lies there into its place.
func move_item(from: int, to: int) -> String:
	var places: int = GameConst.INVENTORY_SIZE
	if from < 0 or to < 0 or from >= places or to >= places or from == to or from >= items.size() or items[from] == "":
		return "invalid"
	items = ItemDB.bag_swapped(from, to, items)
	for trade: Dictionary in _trades:  # What is taken back later comes back to where the player wants it now.
		trade["bag"] = ItemDB.bag_swapped(from, to, trade["bag"])
	rebuild_perks()
	return ""


## The items and augments of the hero have changed. Two copies of an item give one passive.
func rebuild_perks() -> void:
	var list: Array[Perk] = []
	for perk_id: String in augments + items:
		if not _perk_memory.has(perk_id):
			_perk_memory[perk_id] = PerkDB.make(perk_id)
		var perk: Perk = _perk_memory[perk_id]
		if perk != null and not list.has(perk):
			list.append(perk)
	perks = list  # A new array: a loop over the old one goes on undisturbed.
	recalc_stats()
	if is_inside_tree() and multiplayer.is_server():
		_count_badges()  # They travel together with the bag, or a moved item would look ready for a moment.


func get_perk(perk_id: StringName) -> Perk:
	for perk: Perk in perks:
		if perk.id == perk_id:
			return perk
	return null


func recalc_stats() -> void:
	var sums: Dictionary = ItemDB.total_stats(items)
	for perk: Perk in perks:
		perk.add_stats(self, sums)
	# "force" is attack damage for some heroes and ability power for others.
	if likes_ability_power():
		Perk.plus(sums, "ap", float(sums.get("force", 0.0)))
	else:
		Perk.plus(sums, "ad", float(sums.get("force", 0.0)) * 0.6)
	var plus := func(key: String) -> float: return float(sums.get(key, 0.0))
	var more := func(key: String) -> float: return 1.0 + float(sums.get(key + "_pct", 0.0))
	var previous_max_health: float = max_health
	var previous_max_mana: float = max_mana
	max_health = (data.stat(data.max_health, data.health_per_level, level) + plus.call("hp")) * more.call("hp")
	max_mana = data.stat(data.max_mana, data.mana_per_level, level) + plus.call("mana")
	attack_damage = (data.stat(data.attack_damage, data.attack_damage_per_level, level) + plus.call("ad")) * more.call("ad")
	ability_power = plus.call("ap") * more.call("ap")
	base_attack_speed = data.attack_speed * (1.0 + data.attack_speed_per_level * float(level - 1) + plus.call("as"))
	armor = (data.stat(data.armor, data.armor_per_level, level) + plus.call("armor")) * more.call("armor")
	magic_resist = (data.stat(data.magic_resist, data.magic_resist_per_level, level) + plus.call("mr")) * more.call("mr")
	base_move_speed = (data.move_speed + plus.call("ms")) * more.call("ms")
	health_regen = data.stat(data.health_regen, data.health_regen_per_level, level) + plus.call("hp_regen")
	mana_regen = data.stat(data.mana_regen, data.mana_regen_per_level, level) + plus.call("mana_regen")
	haste = plus.call("haste")
	crit = minf(1.0, plus.call("crit"))
	crit_damage = 1.75 + plus.call("crit_damage")
	lifesteal = plus.call("lifesteal")
	omnivamp = plus.call("omnivamp")
	lethality = plus.call("lethality")
	armor_pen = plus.call("armor_pen")
	magic_pen = plus.call("magic_pen")
	magic_pen_pct = plus.call("magic_pen_pct")
	tenacity = minf(0.75, plus.call("tenacity"))
	heal_power = plus.call("heal_power")
	heal_in = plus.call("heal_in")
	body_size = 1.0 + plus.call("size")
	if statuses.has_blue_buff:
		haste += 25.0
		mana_regen += 10.0
	if statuses.has_boss_buff:
		attack_damage *= 1.15
		ability_power = (ability_power + 25.0) * 1.2
	if in_a_rush():
		haste += GameConst.RUSH_HASTE
		base_attack_speed *= GameConst.RUSH_ATTACK_SPEED
	cdr = haste / (100.0 + haste)
	attack_range = data.attack_range + plus.call("range")
	if max_health > previous_max_health:
		health += max_health - previous_max_health
	if max_mana > previous_max_mana:
		mana += max_mana - previous_max_mana
	health = minf(health, max_health)
	mana = minf(mana, max_mana)
	_update_stat_block()


func _on_effects_changed() -> void:
	effects = statuses.summary()


## Only the host works the numbers out. Everybody else learns them from the block: the ring of the attack range, the
## damage in the descriptions and the way a hero swings depend on them.
func _learn_numbers() -> void:
	if stat_block.size() < 13 or not is_inside_tree() or multiplayer.is_server():
		return
	attack_damage = stat_block[0]
	ability_power = stat_block[1]
	armor = stat_block[2]
	magic_resist = stat_block[3]
	base_attack_speed = stat_block[4]
	attack_range = stat_block[6]
	cdr = stat_block[7]
	crit = stat_block[8]
	lifesteal = stat_block[9]
	omnivamp = stat_block[10]
	haste = stat_block[11]
	heal_power = stat_block[12]


func _update_stat_block() -> void:
	var block := PackedFloat32Array([attack_damage, ability_power, armor, magic_resist,
			get_attack_speed(), get_move_speed(), attack_range, cdr, crit, lifesteal, omnivamp, haste, heal_power])
	if block != stat_block:
		stat_block = block
	_count_badges()


## The number on every augment and item, in the order of the bag.
func _count_badges() -> void:
	var numbers := PackedInt32Array()
	for perk_id: String in augments + items:
		var perk: Perk = _perk_memory.get(perk_id)
		numbers.append(perk.badge() if perk else 0)
	if numbers != badges:
		badges = numbers


# --- Combat hooks (server) --------------------------------------------------------------------

## The next basic attack carries this ability, and the hero may strike at once.
func charge_strike(ability: StrikeAbility, rank: int) -> void:
	_strike = {"ability": ability, "rank": rank}
	apply_status(GameConst.Status.EMPOWER, ability.compute_damage(self, rank), ability.lasts, self, ability.id)
	_attack_ready_at = minf(_attack_ready_at, Game.current.game_time)


func deliver_attack(target: Entity) -> void:
	reveal_timer = 2.5
	is_concealed = false
	if statuses.has_red_buff and target and not target.dead:
		target.take_damage(20.0, GameConst.DamageType.TRUE, self, false)
		target.apply_status(GameConst.Status.SLOW, 0.25, 2.0, self, &"red_burn")
	var bonus: float = 0.0
	if data.passive:
		bonus += data.passive.on_basic_attack(self, target)
	for perk: Perk in perks:
		bonus += perk.on_attack(self, target)
	var saved: bool = not _strike.is_empty() and target.is_structure()  # A tower is not worth the charge.
	var empower: float = 0.0 if saved else statuses.consume_empower()
	if not saved:
		if empower > 0.0 and not _strike.is_empty():
			(_strike["ability"] as StrikeAbility).land(self, target, int(_strike["rank"]), empower)
			empower = 0.0
		_strike = {}
	critting = crit > 0.0 and not target.is_structure() and randf() < crit
	if empower > 0.0 and Game.current:
		Game.current.play_fx("impact", target.global_position, {"color": data.color, "radius": 1.0})
	target.take_damage(attack_damage * (crit_damage if critting else 1.0) + bonus + empower, GameConst.DamageType.PHYSICAL, self, false)
	critting = false
	if Game.current:
		last_combat_time = Game.current.game_time
		if is_instance_valid(target) and attack_projectile_style == &"":
			var contact_pos: Vector3 = (global_position + target.global_position) * 0.5 + Vector3(0.0, bar_height * 0.45, 0.0)
			var attack_dir: Vector3 = (target.global_position - global_position).normalized()
			Game.current.play_fx("slash", contact_pos, {"color": data.color, "dir": attack_dir, "who": sound_name()})


## Damage this hero is about to deal, before armor.
func boost_damage(target: Entity, amount: float, damage_type: int, is_ability: bool, proc: bool) -> float:
	if not proc:
		for perk: Perk in perks:
			amount = perk.boost(self, target, amount, damage_type, is_ability)
	return amount


func pierce_armor(value: float) -> float:
	return maxf(0.0, value * (1.0 - armor_pen) - lethality) if value > 0.0 else value


func pierce_magic_resist(value: float) -> float:
	return maxf(0.0, value * (1.0 - magic_pen_pct) - magic_pen) if value > 0.0 else value


## Keeps the blows of the last seconds, for the picture of how one fell.
func note_blow(source: Entity, cause: StringName, damage_type: int, amount: float, now: float) -> void:
	# A hero by its number, everything else by its kind (see DeathRecap.KINDS).
	var by: int = 0
	if source is Champion:
		by = source.net_id
	elif source is Minion:
		by = -2 if (source as Minion).minion_type == Minion.MinionType.SIEGE else -1
	elif is_instance_valid(source) and source.is_structure():
		by = -3
	fight_log = fight_log.filter(func(blow: Dictionary) -> bool: return now - float(blow["time"]) < FIGHT_MEMORY)
	for blow: Dictionary in fight_log:
		if blow["by"] == by and blow["cause"] == cause and blow["type"] == damage_type:
			blow["amount"] += amount
			blow["time"] = now
			return
	fight_log.append({"by": by, "cause": cause, "type": damage_type, "amount": amount, "time": now})


## Damage this hero has dealt: it drinks from it, and its perks answer.
func dealt_damage(target: Entity, amount: float, damage_type: int, is_ability: bool, proc: bool) -> void:
	if dead or target.is_structure():
		return
	if target is Champion:
		settle_trades()
	var share: float = omnivamp * (1.0 if target is Champion else 0.4) + (0.0 if is_ability or proc else lifesteal)
	if share > 0.0 and health < max_health:
		heal(amount * share)
	if not proc:
		for perk: Perk in perks:
			perk.on_dealt(self, target, amount, damage_type, is_ability)


## This hero has slowed, rooted, stunned or silenced somebody.
func did(deed: String, amount: float = 1.0) -> void:
	deeds[deed] = float(deeds.get(deed, 0.0)) + amount


## Keeps the highest value.
func record(deed: String, value: float) -> void:
	deeds[deed] = maxf(float(deeds.get(deed, 0.0)), value)


func controlled(target: Entity, kind: int) -> void:
	if target is Champion:
		for perk: Perk in perks:
			perk.on_control(self, target, kind)


func control_factor() -> float:
	return 1.0 - tenacity


func healing_factor() -> float:
	return 1.0 + heal_in


## What becomes of a heal or a shield that this hero gives, to himself or to others.
func mending(amount: float) -> float:
	return amount * (1.0 + heal_power)


## This hero has healed or shielded a friend with an ability or a hero spell.
func aided(friend: Champion, amount: float) -> void:
	if friend != self and amount > 0.0:
		for perk: Perk in perks:
			perk.on_aid(self, friend, amount)


func _modify_incoming_damage(amount: float, source: Entity, damage_type: int) -> float:
	for perk: Perk in perks:
		amount = perk.soften(self, source, amount, damage_type)
	return amount


func _survives(killer: Entity) -> bool:
	for perk: Perk in perks:
		if perk.before_death(self, killer):
			return true
	return false


func _on_healed(amount: float, over: float, healer: Champion) -> void:
	if healer == null or healer == self:
		healing_done += amount - over
	for perk: Perk in perks:
		perk.on_healed(self, amount, over)


func _on_health_lost(fraction: float) -> void:
	var game := Game.current
	if game and game.local_champion == self and fraction > 0.02:
		game.shake_camera_at(global_position, clampf(fraction * 2.2, 0.08, 0.5))


func _has_death_animation() -> bool:
	return visual != null and visual.get_node_or_null("Model") is RiggedChampionModel


func sound_name() -> String:
	return String(data.id) if data else ""


func _play_attack_animation() -> void:
	super._play_attack_animation()
	if attack_projectile_style == &"":
		Sfx.play_own(sound_name(), "swing", "", global_position, -12.0)
	if visual:
		var model_node := visual.get_node_or_null("Model")
		if model_node and model_node.has_method("trigger_attack"):
			model_node.trigger_attack(attack_range > 3.0, get_windup())


## The match is over: stand still, and dance if it was won.
## What the replay needs to show the hero as they are right now.
func snapshot() -> Array:
	return [display_position(), visual.rotation.y, net_velocity, health, shield, dead, status_flags, attack_seq, passive_stacks, is_concealed]


## Somewhere between two snapshots. A jump of the hero stays a jump.
func pose(from: Array, to: Array, part: float) -> void:
	var here: Vector3 = from[0]
	var there: Vector3 = to[0]
	global_position = here.lerp(there, part) if here.distance_squared_to(there) < 9.0 else (there if part > 0.5 else here)
	net_position = global_position
	visual.rotation.y = lerp_angle(from[1], to[1], part)
	net_yaw = visual.rotation.y
	net_velocity = from[2]
	health = from[3]
	shield = from[4]
	dead = from[5]
	status_flags = from[6]
	attack_seq = from[7]
	passive_stacks = from[8]
	is_concealed = from[9] and not puppet


func is_own() -> bool:
	return is_local()


func be_puppet(on: bool) -> void:
	puppet = on
	_step_from = global_position
	_step_to = global_position
	var model_node := visual.get_node_or_null("Model") as RiggedChampionModel if visual else null
	if on and model_node:
		model_node.dance(0.0)  # The winners stop dancing.


func finish(won: bool) -> void:
	velocity = Vector3.ZERO
	net_velocity = Vector3.ZERO
	var model_node := visual.get_node_or_null("Model") as RiggedChampionModel if visual else null
	if model_node and won and not dead:
		model_node.dance(INF, true)


func taunt() -> void:
	var model_node := visual.get_node_or_null("Model") as RiggedChampionModel if visual else null
	if model_node:
		model_node.dance(4.5)


func play_ability_animation(ability: AbilityData) -> void:
	var model_node := visual.get_node_or_null("Model") as RiggedChampionModel if visual else null
	if model_node:
		model_node.trigger_ability(ability)


func _on_took_damage(_amount: float, source: Entity, _damage_type: int, _is_ability: bool) -> void:
	if Game.current == null:
		return
	var now: float = Game.current.game_time
	last_damaged_time = now
	_losses = _losses.filter(func(loss: Vector2) -> bool: return now - loss.x < MEMORY)
	_losses.append(Vector2(now, lost))
	if source != null:
		cancel_recall()
	if source is Champion:
		damage_log[source.net_id] = now
		last_combat_time = now
		settle_trades()
	for perk: Perk in perks:
		perk.on_hurt(self, source, _amount, _is_ability)


func _on_stunned() -> void:
	_pending_cast = {}
	cast_slot = -1
	_queued_cast = {}
	cancel_recall()


func _extra_status_flags() -> int:
	var flags: int = 0
	if recall_end > 0.0:
		flags |= GameConst.FLAG_RECALLING
	if not _pending_cast.is_empty():
		flags |= GameConst.FLAG_CASTING
	return flags


func _on_death(_killer: Entity) -> void:
	deaths += 1
	fell_worth = worth()
	fell_streak = kill_streak
	fall_streak += 1
	kill_streak = 0
	var wait: float = GameConst.respawn_time(level) * (GameConst.RUSH_RESPAWN if in_a_rush() else 1.0)
	for perk: Perk in perks:
		wait *= perk.respawn_factor(self)
	respawn_at = Game.current.game_time + wait if Game.current else 0.0
	spell_mark = -1
	_losses.clear()
	_pending_cast = {}
	_queued_cast = {}
	_dash = {}
	cast_slot = -1
	recall_end = 0.0
	order = Order.IDLE
	global_position.y = 0.0
	collision_layer = 0


func respawn() -> void:
	if not dead:
		return
	var spawn_point: Vector3 = Game.current.fountain_position(team)
	statuses.clear()
	health = max_health
	mana = max_mana
	damage_log.clear()
	global_position = spawn_point
	net_position = spawn_point
	velocity = Vector3.ZERO
	collision_layer = GameConst.LAYER_UNITS
	head_for(spawn_point)
	order = Order.IDLE
	dead = false
	for perk: Perk in perks:
		perk.on_respawn(self)
	Game.current.play_fx("blink", spawn_point, {"color": GameConst.team_flag(team)})
	Game.current.pilons.hand_out(self)


## Hands the champion over to AI control (used when its player disconnects).
func convert_to_bot() -> void:
	owner_peer_id = 0
	is_bot = true
	if multiplayer.is_server() and brain == null:
		brain = BotBrain.new(self)


## The other way round: a player takes over from a bot.
func hand_to(peer: int, who: String) -> void:
	brain = null
	is_bot = false
	owner_peer_id = peer
	player_name = who
	order = Order.IDLE
	head_for(global_position)



func is_targetable_by(other_team: int) -> bool:
	if not super.is_targetable_by(other_team):
		return false
	return not is_concealed or Game.current == null or Game.current.has_eyes_in_brush(other_team, current_brush_idx)


func _process(delta: float) -> void:
	super._process(delta)
	_update_stealth_visuals()
	if visual != null and not Fx.is_headless():
		_color_line()
	if visual and visible and Game.current and not Fx.is_headless():
		_update_dash_fx(delta)
		_update_shield_fx(delta)
		_update_status_fx()
		_update_charge_fx()


## The message of a dash. It holds the trail until the first fast update comes, or for a moment if none ever does. When
## it is the later of the two, the dash has been seen already.
func hear_of_dash() -> void:
	var now: int = Time.get_ticks_msec()
	if _dash_ribbon == null and now - _dash_seen_at > 600:
		_dash_heard_until = now + 180


## A dash leaves afterimages and a streak of light, and lands with its own effect.
func _update_dash_fx(delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	var fast: bool = Vector2(net_velocity.x, net_velocity.z).length() > DASH_FX_SPEED
	if fast:
		_dash_seen_at = now
		_dash_heard_until = 0
	if not dead and (fast or now < _dash_heard_until):
		if _dash_ribbon == null:
			_dash_ribbon = Node3D.new()
			visual.add_child(_dash_ribbon)
			_dash_ribbon.position = Vector3(0.0, 0.95, -0.2)
			FxStyles._comet(_dash_ribbon, 1.5, 3.8, dash_color * 0.55)
			_ghost_left = 0.0
		_dash_linger = 0.05
		_ghost_left -= delta
		if _ghost_left <= 0.0:
			_ghost_left = 0.09 if Settings.effective_quality() == Settings.Quality.LOW else 0.045
			AbilityFx.afterimage(self, dash_color)
			Fx.snow_puff(Game.current.local_fx_root(), display_position() + Vector3(0.0, 0.2, 0.0), 4, 1.6, 0.6)
	elif _dash_ribbon != null:
		_dash_linger -= delta
		if _dash_linger <= 0.0:
			_dash_ribbon.queue_free()
			_dash_ribbon = null
			if not dead:
				AbilityFx.dash_landing(self, dash_style, dash_color)


## The passive is full: the next basic attack is something special.
func is_charged() -> bool:
	return data != null and data.passive != null and data.passive.is_charged(self)


func _update_charge_fx() -> void:
	var charged: bool = not dead and is_charged()
	if charged and _charge_fx == null:
		_charge_fx = AbilityFx.charge_ready(self, data.passive)
	elif not charged and _charge_fx != null:
		AbilityFx.end_status(_charge_fx)
		_charge_fx = null


## Server: how the next shield of the hero looks to everybody.
func shield_look(style: String, color: Color) -> void:
	Game.current.on_shield_look(self, style, color)


## A new shield ability replaces the look of the previous one.
func renew_bubble() -> void:
	if _bubble != null:
		_bubble.queue_free()
		_bubble = null


func _update_shield_fx(delta: float) -> void:
	if shield > 0.0 and not dead:
		if _bubble == null:
			var pavilion: bool = shield_style == "yo_guard"
			_bubble = AbilityFx.bubble(visual, 2.6 if pavilion else 1.3, shield_color,
					AbilityFx.Shell.FACETS if pavilion else AbilityFx.Shell.BUBBLE)
			var full: Vector3 = _bubble.scale
			_bubble.scale = full * 0.3
			_bubble.create_tween().tween_property(_bubble, "scale", full, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_shield_hit = 1.0
		elif shield < _seen_shield - 1.0:
			_shield_hit = 1.0
		_shield_hit = maxf(0.0, _shield_hit - delta * 4.0)
		(_bubble.material_override as ShaderMaterial).set_shader_parameter("hit", _shield_hit)
	elif _bubble != null:
		var popped := _bubble
		_bubble = null
		var tween: Tween = popped.create_tween()
		tween.tween_property(popped, "scale", popped.scale * 1.35, 0.2).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(popped.material_override, "shader_parameter/fade", 0.0, 0.2).from(1.4)
		tween.tween_callback(popped.queue_free)
		if visual.is_visible_in_tree():  # A shield that ends in the dark gives nobody away.
			Fx.shards(Game.current.local_fx_root(), display_position() + Vector3(0.0, bar_height * 0.42, 0.0), shield_color.lightened(0.4), 9, 5.5, 0.17)
	_seen_shield = shield


## What hangs on the body because of something in the match, not because of the rehearsal behind the loading screen.
func wears(node: Node) -> bool:
	return node == _dash_ribbon or node == _charge_fx or node in _status_fx.values() or node in _auras.values()


func _update_status_fx() -> void:
	if items != _seen_items:
		_seen_items = items.duplicate()
		for id: String in _auras.keys():
			if ItemDB.exists(id) and not items.has(id):
				if is_instance_valid(_auras[id]):
					(_auras[id] as Node3D).queue_free()
				_auras.erase(id)
		for id: String in items:
			if PerkFx.AURAS.has(id) and not _auras.has(id):
				_auras[id] = PerkFx.aura(self, id)
	if augments != _seen_augments:
		_seen_augments = augments.duplicate()
		for id: String in augments:
			if PerkFx.AURAS.has(id) and not _auras.has(id):
				_auras[id] = PerkFx.aura(self, id)
	var flags: int = 0 if dead else status_flags
	if flags == _seen_flags:
		return
	for flag: int in AbilityFx.STATUS_LOOKS:
		if flags & flag and not _status_fx.has(flag):
			_status_fx[flag] = AbilityFx.status(self, flag)
		elif not (flags & flag) and _status_fx.has(flag):
			if is_instance_valid(_status_fx[flag]):  # The stars of a stun end by themselves when he falls, also in the dark.
				AbilityFx.end_status(_status_fx[flag])
			_status_fx.erase(flag)
	_seen_flags = flags


func _update_stealth_visuals() -> void:
	if visual == null or dead:
		return
	var local_team: int = Game.current.local_team() if Game.current else 0
	if is_concealed:
		if team == local_team:
			_set_model_transparency(0.45)
			visual.visible = true
		else:
			visual.visible = Game.current != null and Game.current.has_eyes_in_brush(local_team, current_brush_idx)
			_set_model_transparency(0.0)
	else:
		visual.visible = true
		_set_model_transparency(0.0)


## The line around the body: friends blue, enemies red, and the own hero green, like the bars above them.
func _color_line() -> void:
	if Game.current == null:
		return
	var mine: bool = Game.current.local_champion == self
	var color := Color(GameConst.LINE_SELF if mine else GameConst.team_line(team, Game.current.local_team()), 0.0 if dead else 1.0)
	if color != _line_color:
		_line_color = color
		for child: Node in visual.find_children("*", "MeshInstance3D", true, false):
			(child as MeshInstance3D).set_instance_shader_parameter(&"line", color)


func _set_model_transparency(t: float) -> void:
	if visual and t != _transparency:
		_transparency = t
		for child: Node in visual.find_children("*", "GeometryInstance3D", true, false):
			(child as GeometryInstance3D).transparency = t
			if child is MeshInstance3D:
				ModelLib.veil(child as MeshInstance3D, t > 0.0)
