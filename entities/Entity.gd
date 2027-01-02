class_name Entity
extends CharacterBody3D
## Base class for every networked gameplay object (champions, minions, towers, nexus).
##
## Authority model: the server (peer 1) simulates everything in `_server_tick`.
## Clients only receive replicated state through the MultiplayerSynchronizer in the
## entity scene and smoothly interpolate towards it.

signal damaged(amount: float, source: Entity)
signal died(killer: Entity)

enum Kind { CHAMPION, MINION, TOWER, NEXUS }

## The kinds of status that take control away from a unit.
const CONTROL: Array[int] = [GameConst.Status.SLOW, GameConst.Status.STUN, GameConst.Status.ROOT, GameConst.Status.SILENCE]
const FLASH_TIME: float = 0.08
const FLASH_PAUSE: float = 0.14  ## A body under constant fire blinks instead of staying white.
const WALKS_ON: float = 8.0  ## Steps that a guest lets a unit walk on without having heard of it.

## Gameplay collision radius (all gameplay hit tests are 2D circles on the XZ plane).
@export var radius: float = 0.5
## How many times larger the figure stands in the match than its model was made.
var build: float = 1.0
## Height of the overhead health bar above the entity origin.
@export var bar_height: float = 2.4
@export var mobile: bool = true
## Style id of the basic-attack projectile. Empty = melee.
@export var attack_projectile_style: StringName = &""
@export var attack_projectile_speed: float = 20.0
## Fraction of the attack period spent winding up before the hit lands / projectile fires.
@export var attack_windup_ratio: float = 0.3

# --- Replicated state ----------------------------------------------------------
var net_id: int = 0
var team: int = GameConst.TEAM_NONE
var net_position: Vector3 = Vector3.ZERO
## The room this unit takes up among others, and where they push it (see Crowd). Server only.
var body: float = 0.6
var push: Vector3 = Vector3.ZERO
## Swings by heroes that were started and that hit nothing, for the measurements in tests/BotMatch.gd.
static var swings: int = 0
static var whiffs: int = 0
var net_velocity: Vector3 = Vector3.ZERO
var net_tick: int = 0  ## The step of the host in which the unit was there.
var net_yaw: float = 0.0
var health: float = 100.0
var max_health: float = 100.0
var shield: float = 0.0
var status_flags: int = 0
## Moved by the replay of the best moment: neither the simulation nor the server has a say.
var puppet: bool = false
var attack_seq: int = 0:
	set(value):
		if value != attack_seq:
			attack_seq = value
			if is_inside_tree() and (puppet or not multiplayer.is_server()):
				_play_attack_animation()
var dead: bool = false:
	set(value):
		if value != dead:
			dead = value
			if dead and Game.current:
				fell_at = Game.current.game_time
			if is_inside_tree():
				_on_dead_changed()

# --- Sight, worked out on every peer (see Sight.gd) --------------------------------
const SEEN_BY_ALL: int = 7
## One bit for each team that sees it.
var seen_by: int = SEEN_BY_ALL
var fell_at: float = 0.0


func is_seen_by(other_team: int) -> bool:
	return seen_by & (1 << other_team) != 0


# --- Server-side stats ---------------------------------------------------------
var armor: float = 0.0
var magic_resist: float = 0.0
var attack_damage: float = 0.0
var ability_power: float = 0.0
var base_attack_speed: float = 1.0
var attack_range: float = 1.5
var base_move_speed: float = 5.0
var health_regen: float = 0.0
var statuses: StatusController = StatusController.new()
## Damage over time: {source_id, cause, type, tick (damage per blow), every, next, left}. One per cause and source.
var _burns: Array[Dictionary] = []

# --- Server-side attack state --------------------------------------------------
var _attack_ready_at: float = 0.0
var _windup_end: float = -1.0
var _windup_target_id: int = -1

# --- Client-side presentation ---------------------------------------------------
## What a guest heard about the place of this unit: where it was, in which step of the host, and where it was going.
var _heard: PackedVector3Array = []
var _heard_at: PackedInt32Array = []
var _heard_speed: Vector3 = Vector3.ZERO
var _drift: Vector3 = Vector3.ZERO  ## How far the unit is still shown from there. Fades.
var _astray: bool = true            ## Something else moved the unit here, or nothing has been heard yet.
var _flash_left: float = -FLASH_PAUSE
var _seen_health: float = -1.0
var _squash: float = 0.0
var _lunge: float = 0.0
var _death_anim: float = 0.0
## The host moves units on physics steps. Between two steps the visual slides from one position to the
## next, so movement is as smooth as the monitor allows. Clients already interpolate the root itself.
var _step_from: Vector3 = Vector3.ZERO
var _step_to: Vector3 = Vector3.ZERO
var _smooth: Vector3 = Vector3.ZERO
## In the air on the way from the frost gate. Nothing else moves the unit then, on the host and on every guest.
var carried: bool = false

@onready var visual: Node3D = get_node_or_null("Visual") as Node3D
@onready var synchronizer: MultiplayerSynchronizer = get_node_or_null("Sync") as MultiplayerSynchronizer

static var _flash_material: ShaderMaterial


func _ready() -> void:
	collision_layer = GameConst.LAYER_UNITS if mobile else GameConst.LAYER_WORLD
	collision_mask = GameConst.LAYER_WORLD if mobile else 0
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	if multiplayer.is_server():
		net_position = global_position
	else:
		global_position = net_position
		if synchronizer:
			synchronizer.synchronized.connect(_on_synchronized)
	if visual:
		visual.rotation.y = net_yaw
	_step_from = global_position
	_step_to = global_position
	if Game.current:
		Game.current.register_entity(self)
	_on_dead_changed()


func _exit_tree() -> void:
	if Game.current:
		Game.current.unregister_entity(self)


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_simulate(delta)
	_step_from = _step_to
	_step_to = global_position
	if _step_from.distance_squared_to(_step_to) > 4.0:
		_step_from = _step_to  # Teleported.


func _simulate(delta: float) -> void:
	var game := Game.current
	if game == null or not game.is_playing():
		return
	statuses.tick(delta)
	if not dead and not _burns.is_empty():
		_tick_burns(delta)
	if not dead:
		_server_tick(delta, game.game_time)
		_give_way()
	else:
		_dead_tick(delta)
	shield = statuses.shield
	status_flags = statuses.flags() | _extra_status_flags() | _burn_flags()
	if statuses.dirty:
		statuses.dirty = false
		_on_effects_changed()
	net_position = global_position
	net_tick = Engine.get_physics_frames()
	net_velocity = velocity + push if push.length_squared() > 0.6 else velocity
	if visual:
		net_yaw = visual.rotation.y


## Walking. In the open a unit goes straight for its goal, at once and without detours. Only when a tower or an edge is
## in the way does it follow the navigation path, and it leaves that path as soon as the rest of the way is clear.
var _goal: Vector3 = Vector3.ZERO
var _straight: bool = true
var _look_again: float = 0.0


func head_for(point: Vector3) -> void:
	_goal = Vector3(point.x, 0.0, point.z)
	_look_again = 0.0
	_check_way()


func _check_way() -> void:
	var agent := get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	_straight = agent == null or Game.current == null or Game.current.is_way_clear(global_position, _goal)
	if not _straight and agent.target_position.distance_squared_to(_goal) > 0.01:
		agent.target_position = _goal


## The point to walk to now, or INF when the unit has arrived.
func _next_step(delta: float, near: float = 0.05) -> Vector3:
	_look_again += delta
	if _look_again > 0.2:
		_look_again = 0.0
		_check_way()
	if planar_distance_to_point(_goal) <= near:
		return Vector3.INF
	if _straight:
		return _goal
	var agent: NavigationAgent3D = get_node("NavigationAgent3D")
	return Vector3.INF if agent.is_navigation_finished() else agent.get_next_path_position()


## Moves over for the units around it. Walls and towers still stop it.
func _give_way() -> void:
	if push.length_squared() < 0.02:
		return
	var own: Vector3 = velocity
	velocity = push
	move_and_slide()
	velocity = own


## Whether others have to walk around it. Not in the middle of a leap or while it cannot be touched.
func is_solid() -> bool:
	return not dead and not carried and (status_flags & GameConst.FLAG_UNTARGETABLE) == 0


func _process(delta: float) -> void:
	if not multiplayer.is_server() and mobile:
		if carried or puppet:
			_astray = true
		else:
			_follow(delta)
	_update_presentation(delta)


## A guest shows a unit where it was a moment ago, between two places it has heard of. That way it walks as evenly as
## on the host, however unevenly the packets come. Only when one is lost does the unit simply walk on for a while.
func _follow(delta: float) -> void:
	var seen: Vector3 = _heard_place(Game.current.host_step - _behind()) if Game.current else net_position
	if _astray:
		_astray = false
		_drift = global_position - seen
	_drift = Vector3.ZERO if _drift.length_squared() > 16.0 else _drift * exp(-delta * 18.0)
	global_position = seen + _drift
	if visual:
		visual.rotation.y = lerp_angle(visual.rotation.y, net_yaw, 1.0 - exp(-delta * 14.0))


## In steps of the host. The own hero answers almost at once; the others are shown a little later, so that they are
## hardly ever in a wrong place. tests/LineProbe.gd measures both.
func _behind() -> float:
	return 0.5 if is_own() else 0.5 * synchronizer.replication_interval * 60.0 + Game.current.unrest * 2.0


func is_own() -> bool:
	return false


func _heard_place(step: float) -> Vector3:
	var last: int = _heard.size() - 1
	if last < 0:
		return net_position
	if step >= _heard_at[last]:
		return _heard[last] + _heard_speed * minf(step - _heard_at[last], WALKS_ON) / 60.0
	for i: int in range(last, 0, -1):
		if step >= _heard_at[i - 1]:
			var part: float = (step - _heard_at[i - 1]) / float(_heard_at[i] - _heard_at[i - 1])
			if _heard[i].distance_squared_to(_heard[i - 1]) > 16.0:  # A jump stays a jump.
				return _heard[i - 1] if part < 0.5 else _heard[i]
			return _heard[i - 1].lerp(_heard[i], part)
	return _heard[0]


## Where the unit is seen on screen. Camera, health bars and rings follow this position.
func display_position() -> Vector3:
	return (global_position if is_inside_tree() else position) + _smooth


func _on_synchronized() -> void:
	var game := Game.current
	# A unit that has just appeared has not lived through a step yet. Its 0 would throw back the clock of the guest.
	if not mobile or game == null or net_tick <= 0 or (not _heard_at.is_empty() and net_tick <= _heard_at[-1]):
		return
	game.hear_step(net_tick)
	var shown: float = game.host_step - _behind()
	var before: Vector3 = global_position if _heard.is_empty() else _heard_place(shown)
	_heard.append(net_position)
	_heard_at.append(net_tick)
	_heard_speed = net_velocity
	if _heard.size() > 5:
		_heard.remove_at(0)
		_heard_at.remove_at(0)
	_drift += before - _heard_place(shown)


# --- Virtual hooks ------------------------------------------------------------------

func get_kind() -> Kind:
	return Kind.MINION


func get_display_name() -> String:
	return name


## Server simulation step (only called while alive and the match is running).
## What goes on while the unit is down.
func _dead_tick(_delta: float) -> void:
	pass


func _server_tick(_delta: float, _now: float) -> void:
	pass


func _extra_status_flags() -> int:
	return 0


## Structures override this to implement tower protection.
func is_vulnerable() -> bool:
	return true


func _modify_incoming_damage(amount: float, _source: Entity, _damage_type: int) -> float:
	return amount


func _on_took_damage(_amount: float, _source: Entity, _damage_type: int, _is_ability: bool) -> void:
	pass


func _on_death(_killer: Entity) -> void:
	pass


func _on_stunned() -> void:
	pass


# --- Queries ----------------------------------------------------------------------

func is_alive() -> bool:
	return not dead and is_inside_tree()


func is_structure() -> bool:
	var k: Kind = get_kind()
	return k == Kind.TOWER or k == Kind.NEXUS


## Whether attacks and abilities of that team can touch it.
func can_be_hit_by(other_team: int) -> bool:
	return (not dead and team != other_team and (status_flags & GameConst.FLAG_UNTARGETABLE) == 0
			and is_vulnerable())


## Whether that team can also see it, and so attack it on purpose. A blind shot into the bushes hits all the same.
func is_targetable_by(other_team: int) -> bool:
	return can_be_hit_by(other_team) and is_seen_by(other_team)


func flat_position() -> Vector3:
	var p: Vector3 = global_position
	p.y = 0.0
	return p


func planar_distance_to_point(point: Vector3) -> float:
	return Vector2(global_position.x - point.x, global_position.z - point.z).length()


## Distance between the edges of the two gameplay circles.
func edge_distance_to(other: Entity) -> float:
	return planar_distance_to_point(other.global_position) - radius - other.radius


func get_attack_speed() -> float:
	return clampf(base_attack_speed * (1.0 + statuses.attack_speed_bonus), 0.2, 2.5)


func get_move_speed() -> float:
	return maxf(1.0, base_move_speed * statuses.move_multiplier)


func health_fraction() -> float:
	return health / max_health if max_health > 0.0 else 0.0


# --- Server combat API --------------------------------------------------------------

## What is left of a victim's armour for the blows of this one.
func pierce_armor(plate: float) -> float:
	return plate


## Deals damage (server only). Returns the mitigated damage dealt (including shield absorption).
## `cause`: the ability, spell, item or augment it comes from, empty for a basic attack. `proc`: damage of an item, augment
## or spell, which sets off no other perks.
func take_damage(amount: float, damage_type: int, source: Entity, is_ability: bool = false, cause: StringName = &"", proc: bool = false) -> float:
	if not multiplayer.is_server() or dead or amount <= 0.0 or statuses.stasis:
		return 0.0
	var hero: Champion = source as Champion if is_instance_valid(source) else null
	var dealt: float = hero.boost_damage(self, amount, damage_type, is_ability, proc) if hero else amount
	if is_instance_valid(source) and source.statuses.weaken > 0.0:
		dealt *= 1.0 - source.statuses.weaken
	if is_instance_valid(source) and source.statuses.strength > 0.0:
		dealt *= 1.0 + source.statuses.strength
	match damage_type:
		GameConst.DamageType.PHYSICAL:
			var plate: float = armor * (1.0 - statuses.sunder)
			dealt = GameConst.mitigate(dealt, source.pierce_armor(plate) if is_instance_valid(source) else plate)
		GameConst.DamageType.MAGIC:
			dealt = GameConst.mitigate(dealt, hero.pierce_magic_resist(magic_resist) if hero else magic_resist)
	hit_by_ability = is_ability
	hit_by_proc = proc
	dealt = _modify_incoming_damage(dealt, source, damage_type)
	if dealt <= 0.0:
		return 0.0
	last_cause = cause
	var through: float = statuses.absorb_damage(dealt)
	shield = statuses.shield
	overkill = maxf(0.0, through - health)
	lost = minf(health, through)
	health = maxf(0.0, health - through)
	_on_took_damage(dealt, source, damage_type, is_ability)
	damaged.emit(dealt, source)
	if Game.current:
		Game.current.on_damage_dealt(source, self, dealt, damage_type, is_ability)
	if hero:
		hero.critting = false
		hero.dealt_damage(self, dealt, damage_type, is_ability, proc)
	if health <= 0.0 and not dead:
		die(source)
	return dealt


## Burns, poisons and bleeds: `total` damage over `duration`, in blows `every` so many seconds. The same cause starts over.
func burn(source: Entity, total: float, duration: float, damage_type: int, cause: StringName, every: float = 0.5) -> void:
	if not multiplayer.is_server() or dead:
		return
	var source_id: int = source.net_id if source else 0
	var fire: Dictionary = {"source_id": source_id, "cause": cause, "type": damage_type, "tick": total * every / duration,
			"every": every, "next": every, "left": roundi(duration / every)}
	for i: int in range(_burns.size()):
		if _burns[i]["cause"] == cause and _burns[i]["source_id"] == source_id:
			fire["next"] = _burns[i]["next"]
			_burns[i] = fire
			return
	_burns.append(fire)


## A bleeding is a burn that does physical damage.
func is_bleeding() -> bool:
	return _burn_flags() & GameConst.FLAG_BLEEDING != 0


func _burn_flags() -> int:
	var flags: int = 0
	for fire: Dictionary in _burns:
		flags |= GameConst.FLAG_BLEEDING if int(fire["type"]) == GameConst.DamageType.PHYSICAL else GameConst.FLAG_BURNING
	return flags


func _tick_burns(delta: float) -> void:
	for fire: Dictionary in _burns.duplicate():
		fire["next"] -= delta
		if fire["next"] <= 0.0:
			fire["next"] += float(fire["every"])
			fire["left"] -= 1
			var source: Entity = Game.current.get_entity(int(fire["source_id"])) if Game.current else null
			take_damage(float(fire["tick"]), int(fire["type"]), source, true, fire["cause"], true)
			if dead:
				return
		if fire["left"] <= 0:
			_burns.erase(fire)


## Returns what was really healed.
## `healer`: the hero who gets the credit, if it is not the healed one.
func heal(amount: float, healer: Champion = null) -> float:
	if not multiplayer.is_server() or dead or amount <= 0.0:
		return 0.0
	amount *= (1.0 - statuses.wound) * healing_factor()
	var before: float = health
	health = minf(max_health, health + amount)
	if healer != null and healer != self:
		healer.healing_done += health - before
	_on_healed(amount, amount - (health - before), healer)
	if Game.current:
		Game.current.on_healed(self, amount)
	return health - before


## The cause of the last damage it took (see take_damage), and whether it came from an ability.
var last_cause: StringName = &""
var hit_by_ability: bool = false
var hit_by_proc: bool = false  ## The blow comes from an item or augment, not from the hand of a hero.
## The part of it that was more than the health left.
var overkill: float = 0.0
## The health it really cost, without what shields took.
var lost: float = 0.0


func _on_healed(_amount: float, _over: float, _healer: Champion) -> void:
	pass


func is_controlled() -> bool:
	return statuses.stunned or statuses.rooted or statuses.silenced or statuses.slow_amount > 0.0


## How well healing and shields work on this unit.
func healing_factor() -> float:
	return 1.0


## Part of a crowd control that gets through to this unit, from 0 to 1.
func control_factor() -> float:
	return 1.0


## Last chance to stay alive (see Perk.before_death).
func _survives(_killer: Entity) -> bool:
	return false


func apply_status(kind: int, value: float, duration: float, source: Entity = null, tag: StringName = &"") -> void:
	if not multiplayer.is_server() or dead:
		return
	if kind in CONTROL:
		if statuses.steady:
			return
		duration *= control_factor()
		if source is Champion and source != self:
			(source as Champion).controlled(self, kind)
			if self is Champion:
				(source as Champion).did("control", duration)
	if kind == GameConst.Status.SHIELD:
		value *= healing_factor()
	statuses.add(kind, value, duration, source.net_id if source else 0, tag)
	shield = statuses.shield
	status_flags = statuses.flags() | _extra_status_flags()
	if kind == GameConst.Status.STUN:
		cancel_attack_windup()
		_on_stunned()


func apply_effects(effects: Array[StatusEffectData], rank: int, source: Entity) -> void:
	for effect: StatusEffectData in effects:
		apply_status(effect.kind, effect.value_from(source as Champion, rank), effect.duration, source)


func die(killer: Entity) -> void:
	if dead or not multiplayer.is_server() or _survives(killer):
		return
	health = 0.0
	statuses.clear()
	_burns.clear()
	shield = 0.0
	velocity = Vector3.ZERO
	cancel_attack_windup()
	dead = true
	_on_death(killer)
	died.emit(killer)
	if Game.current:
		Game.current.on_entity_killed(self, killer)


# --- Basic attacks (server) ------------------------------------------------------------

## A swing that has started connects even if the target runs: only a dash or a blink gets it out of reach.
const SWING_LEEWAY: float = 3.0


## Seconds from the start of a swing to the blow.
func get_windup() -> float:
	return clampf(attack_windup_ratio / get_attack_speed(), 0.06, 0.45)


func in_attack_range(target: Entity, tolerance: float = 0.0) -> bool:
	return edge_distance_to(target) <= attack_range + tolerance


func is_winding_up() -> bool:
	return _windup_end >= 0.0


func can_start_attack(now: float) -> bool:
	return now >= _attack_ready_at and _windup_end < 0.0 and not statuses.stunned


func begin_attack(target: Entity, now: float) -> void:
	var period: float = 1.0 / get_attack_speed()
	_attack_ready_at = now + period
	_windup_end = now + get_windup()
	_windup_target_id = target.net_id
	attack_seq += 1
	if get_kind() == Kind.CHAMPION:
		swings += 1
	face_point(target.global_position)
	if is_inside_tree() and multiplayer.is_server():
		_play_attack_animation()


func cancel_attack_windup() -> void:
	if _windup_end >= 0.0:
		_windup_end = -1.0
		# Refund most of the attack timer so the cancelled attack can be retried quickly.
		_attack_ready_at = minf(_attack_ready_at, Game.current.game_time + 0.1 if Game.current else 0.0)


## Advances the attack windup; fires the attack when it completes. Call every server tick.
func process_attack_windup(now: float) -> void:
	if _windup_end < 0.0 or now < _windup_end:
		return
	_windup_end = -1.0
	var target: Entity = Game.current.get_entity(_windup_target_id) if Game.current else null
	if target == null or not target.is_targetable_by(team) or not in_attack_range(target, SWING_LEEWAY):
		if get_kind() == Kind.CHAMPION and target != null and not target.dead:
			whiffs += 1
		return
	if attack_projectile_style == &"":
		deliver_attack(target)
	else:
		var aim: Vector3 = target.flat_position() - flat_position()
		var origin: Vector3 = global_position + aim.limit_length(body * 0.9) + Vector3(0.0, bar_height * 0.45, 0.0)
		var projectile: Projectile = Game.current.spawn_projectile({
			"style": String(attack_projectile_style),
			"pos": origin,
			"dir": (target.global_position - global_position).normalized(),
			"speed": attack_projectile_speed,
			"range": 200.0,
			"radius": 0.2,
			"team": team,
			"homing": target.net_id,
		})
		if projectile:
			if Game.current:
				Game.current.play_fx("sparkle", origin, {"color": GameConst.team_flag(team), "who": sound_name()})
			# The lambda must not use `self`: the attacker may be freed while the projectile flies.
			var attacker: Entity = self
			var who: String = sound_name()
			var damage_snapshot: float = attack_damage
			projectile.on_hit = func(_p: Projectile, hit: Entity) -> bool:
				if is_instance_valid(attacker) and not attacker.dead:
					attacker.deliver_attack(hit)
				elif is_instance_valid(hit):
					hit.take_damage(damage_snapshot, GameConst.DamageType.PHYSICAL, null)
				if Game.current and is_instance_valid(hit):
					var hit_pos: Vector3 = hit.global_position + Vector3(0.0, hit.bar_height * 0.45, 0.0)
					Game.current.play_fx("hit", hit_pos, {"color": GameConst.team_flag(attacker.team if is_instance_valid(attacker) else team), "who": who})
				return true


## Applies basic attack damage to the target. Champions override to add on-hit effects.
func deliver_attack(target: Entity) -> void:
	target.take_damage(attack_damage, GameConst.DamageType.PHYSICAL, self, false)
	if Game.current and is_instance_valid(target) and attack_projectile_style == &"":
		var contact_pos: Vector3 = (global_position + target.global_position) * 0.5 + Vector3(0.0, bar_height * 0.45, 0.0)
		var attack_dir: Vector3 = (target.global_position - global_position).normalized()
		Game.current.play_fx("slash", contact_pos, {"color": GameConst.team_flag(team), "dir": attack_dir, "who": sound_name()})


func face_point(point: Vector3) -> void:
	if visual == null:
		return
	var dir := Vector2(point.x - global_position.x, point.z - global_position.z)
	if dir.length_squared() > 0.0001:
		visual.rotation.y = atan2(-dir.x, -dir.y)


func turn_towards_direction(dir: Vector3, delta: float, speed: float = 14.0) -> void:
	if visual == null or Vector2(dir.x, dir.z).length_squared() < 0.0001:
		return
	var target_yaw: float = atan2(-dir.x, -dir.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-delta * speed))


# --- Client presentation -----------------------------------------------------------------

func flash_hit(strength: float = 1.0) -> void:
	if _flash_left <= -FLASH_PAUSE and visual:
		_set_overlay(_get_flash_material())
		_flash_left = FLASH_TIME
	_squash = maxf(_squash, strength)


func _fade_flash(delta: float) -> void:
	if _flash_left <= -FLASH_PAUSE:
		return
	var lit: bool = _flash_left > 0.0
	_flash_left -= delta
	if lit and _flash_left <= 0.0:
		_set_overlay(null)


## Health is replicated, so every client notices hits by itself.
func _watch_health() -> void:
	if _seen_health >= 0.0 and health < _seen_health - 1.0 and not dead:
		var lost: float = (_seen_health - health) / maxf(max_health, 1.0)
		flash_hit(clampf(0.35 + lost * 5.0, 0.35, 1.0))
		_on_health_lost(lost)
	_seen_health = health


## Client-side hook: `fraction` of the maximum health was lost since the last frame.
func _on_effects_changed() -> void:
	pass


func _on_health_lost(_fraction: float) -> void:
	pass


func _update_presentation(delta: float) -> void:
	if visual == null:
		return
	_smooth = Vector3.ZERO
	if mobile and multiplayer.is_server() and not puppet:
		_smooth = _step_from.lerp(_step_to, Engine.get_physics_interpolation_fraction()) - global_position
	var offset: Vector3 = _smooth
	_watch_health()
	if _squash > 0.0 and not dead:
		_squash = maxf(0.0, _squash - delta * 6.0)
		var k: float = sin(_squash * PI) * 0.16
		visual.scale = Vector3(1.0 + k * 0.7, 1.0 - k, 1.0 + k * 0.7) * build
	_fade_flash(delta)
	if _lunge > 0.0:
		_lunge = maxf(0.0, _lunge - delta * 5.0)
		var s: float = sin(_lunge * PI)
		offset += Vector3(0.0, 0.0, -0.25 * s).rotated(Vector3.UP, visual.rotation.y)
	if dead and _death_anim < 1.0:
		if _has_death_animation():
			# The model plays its own fall; the body then sinks into the snow.
			_death_anim = minf(1.0, _death_anim + delta * 0.5)
			offset.y -= maxf(0.0, _death_anim - 0.75) * 3.2
		else:
			_death_anim = minf(1.0, _death_anim + delta * 1.6)
			offset.y -= _death_anim * 1.2
			visual.scale = Vector3.ONE * maxf(0.05, 1.0 - _death_anim * 0.6) * build
		if _death_anim >= 1.0:
			visual.visible = false
	if mobile or dead or _lunge > 0.0:
		visual.position = offset


## The first part of the names of its own sounds (see Sfx.play_own), empty for the common ones.
func sound_name() -> String:
	return ""


func _play_attack_animation() -> void:
	_lunge = 1.0


func _has_death_animation() -> bool:
	return false


func _on_dead_changed() -> void:
	if visual == null:
		return
	_squash = 0.0
	visual.scale = Vector3.ONE * build
	if dead:
		_death_anim = 0.0 if is_inside_tree() and Game.current and (puppet or Game.current.is_playing()) else 1.0
		if _death_anim >= 1.0:
			visual.visible = false
	else:
		_death_anim = 0.0
		visual.visible = true
		visual.position = Vector3.ZERO


func _set_overlay(material: Material) -> void:
	for child: Node in visual.find_children("*", "GeometryInstance3D", true, false):
		(child as GeometryInstance3D).material_overlay = material


static func _get_flash_material() -> ShaderMaterial:
	if _flash_material == null:
		_flash_material = ShaderMaterial.new()
		_flash_material.shader = preload("res://assets/shaders/hit_flash.gdshader")
	return _flash_material
