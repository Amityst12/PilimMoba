class_name BotBrain
extends RefCounted
## Server-side AI for bot champions. Uses exactly the same order / cast API as human players,
## so bots follow every gameplay rule (cooldowns, mana, range, validation).
##
## Priorities each think tick: survive (retreat / recall) > shop & level up > fight champions
## when favourable > last-hit & push minions > siege structures with minion cover > hold lane.

const THINK_INTERVAL: float = 0.25
const SIGHT_RANGE: float = 13.0
const HealthRelic = preload("res://entities/relic/HealthRelic.gd")

var champion: Champion
var _think_timer: float = randf() * THINK_INTERVAL
var _retreating: bool = false
var _rest: float = 0.0
var _brave_until: float = 0.0
var _next_cast_time: float = 0.0
var _lane_offset: float = randf_range(-0.53, 0.53) * Arena.LANE_HALF_WIDTH
var _reaction_delay: float = randf_range(0.15, 0.4)
var _spell_time: float = 0.0
var _card_time: float = 0.0


func _init(owner: Champion) -> void:
	champion = owner


func on_level_up() -> void:
	_spend_skill_points()


func think(delta: float, now: float) -> void:
	_think_timer -= delta
	if _think_timer > 0.0:
		return
	_think_timer = THINK_INTERVAL + randf() * 0.08
	var game := Game.current
	if game == null or champion.dead:
		return
	_spend_skill_points()
	choose_card(now)
	if champion.can_shop():
		_shop()
	if _card_time > 0.0:
		return  # Out on the bridge it is too late for a card.

	var enemy_champions: Array[Champion] = _enemy_champions_near(SIGHT_RANGE)
	var enemy_tower: Tower = _nearest_enemy_tower(Tower.TOWER_RANGE + 6.0)
	var hp: float = champion.health_fraction()
	var tower_on_me: bool = enemy_tower != null and enemy_tower.target_id == champion.net_id

	# --- Survival & ARAM Health Relic seeking ----------------------------------------
	# The base does not heal on the bridge: catch a breath behind the tower and come back. Whoever can already pay
	# for the next item fights on, because falling is the way to the shop.
	if hp < 0.28 and now > _brave_until and champion.gold < _next_item_cost():
		_retreating = true
	elif hp > 0.7:
		_retreating = false
	if _retreating and enemy_champions.is_empty():
		_rest += THINK_INTERVAL
		if _rest > 4.0:
			_retreating = false
			_rest = 0.0
			_brave_until = now + 15.0
	var open: bool = hp > 0.45 and _is_way_open()
	if _retreating or (tower_on_me and not open):
		_retreat(enemy_champions, now)
		return

	_save_lives(enemy_champions, now)

	# ARAM Health Relic priority when sustain is needed
	if hp < 0.65:
		var relic: HealthRelic = game.get_nearest_active_relic(champion.global_position)
		if relic != null and champion.planar_distance_to_point(relic.global_position) < 24.0:
			if champion.order != Champion.Order.MOVE or champion.order_point.distance_to(relic.global_position) > 1.0:
				champion.order_move(relic.global_position)
			return

	# --- A won fight becomes a tower -----------------------------------------------------------
	if open and _enemy_champions_near(5.5).is_empty():
		var prize: Entity = _choose_structure_target(true)
		if prize:
			if champion.order != Champion.Order.ATTACK or champion.order_target_id != prize.net_id:
				champion.order_attack(prize)
			return

	# --- Golden peanuts that nobody guards ---------------------------------------------------
	if hp > 0.4:
		var nut: Vector3 = game.rain.nearest(champion.global_position, 13.0)
		if nut != Vector3.INF and not _is_under_enemy_tower(nut) and _enemy_champions_near(6.0).is_empty():
			if champion.order != Champion.Order.MOVE or champion.order_point.distance_to(nut) > 0.6:
				champion.order_move(nut)
			return

	# --- Champion fights --------------------------------------------------------------------
	var target: Champion = _choose_champion_target(enemy_champions)
	if target:
		var target_under_tower: bool = _is_under_enemy_tower(target.global_position)
		var allied_minions_tanking: bool = _allied_minions_near(target.global_position, 8.0) >= 2
		var safe_to_dive: bool = not target_under_tower or (target.health_fraction() < 0.25 and hp > 0.5) \
				or (allied_minions_tanking and hp > 0.6)
		if safe_to_dive and _should_fight(target, enemy_champions):
			_use_abilities(target, enemy_champions, now)
			_use_fight_spells(target, now)
			if champion.order != Champion.Order.ATTACK or champion.order_target_id != target.net_id:
				champion.order_attack(target)
			return
		# Poke from range without committing.
		_use_poke_abilities(target, now)
		_throw_snowball(target, now)

	# --- Minions ----------------------------------------------------------------------------
	var minion: Minion = _choose_minion_target(enemy_tower)
	if minion:
		if champion.order != Champion.Order.ATTACK or champion.order_target_id != minion.net_id:
			champion.order_attack(minion)
		_use_waveclear(minion, now)
		return

	# --- Structures ---------------------------------------------------------------------------
	var structure: Entity = _choose_structure_target()
	if structure:
		if champion.order != Champion.Order.ATTACK or champion.order_target_id != structure.net_id:
			champion.order_attack(structure)
		return

	# --- Hold the lane ----------------------------------------------------------------------------
	var hold: Vector3 = _lane_hold_position()
	if champion.planar_distance_to_point(hold) > 2.5:
		if champion.order != Champion.Order.MOVE or champion.order_point.distance_to(hold) > 3.0:
			champion.order_move(hold)
	elif champion.order == Champion.Order.MOVE:
		champion.order_stop()


# --- Decisions ---------------------------------------------------------------------------------------

func _should_fight(target: Champion, enemies: Array[Champion]) -> bool:
	var hp: float = champion.health_fraction()
	var allies: int = _allied_champions_near(champion.global_position, 12.0)
	var odds: float = float(allies + 1) - float(enemies.size())
	var power: float = hp * (1.0 + float(champion.level) * 0.08) - target.health_fraction() * (1.0 + float(target.level) * 0.08)
	return target.health_fraction() < 0.35 or power + odds * 0.25 > -0.05


func _choose_champion_target(enemies: Array[Champion]) -> Champion:
	var best: Champion = null
	var best_score: float = INF
	for enemy: Champion in enemies:
		var score: float = enemy.health + champion.planar_distance_to_point(enemy.global_position) * 40.0
		if score < best_score:
			best_score = score
			best = enemy
	return best


func _choose_minion_target(enemy_tower: Tower) -> Minion:
	var game := Game.current
	var best_last_hit: Minion = null
	var best_push: Minion = null
	var push_distance: float = INF
	var reach: float = champion.attack_range + 5.0
	for minion: Minion in game.minions:
		if not minion.is_targetable_by(champion.team):
			continue
		var d: float = champion.edge_distance_to(minion)
		if d > reach + 3.0:
			continue
		if enemy_tower and _is_under_enemy_tower(minion.global_position) and not _tower_busy_with_minions(enemy_tower):
			continue
		var expected: float = GameConst.mitigate(champion.attack_damage, minion.armor)
		if minion.health <= expected * 1.05 and d <= reach:
			if best_last_hit == null or minion.health < best_last_hit.health:
				best_last_hit = minion
		elif d < push_distance:
			push_distance = d
			best_push = minion
	if best_last_hit:
		return best_last_hit
	# Push only when no enemy champion is threatening, otherwise wait for last hits.
	if best_push and push_distance <= reach and _enemy_champions_near(10.0).is_empty():
		return best_push
	if best_push and push_distance <= champion.attack_range + 0.5:
		return best_push
	return null


## At least two more of us on their feet than of them.
func _is_way_open() -> bool:
	var ahead: int = 0
	for other: Champion in Game.current.champions:
		if not other.dead:
			ahead += 1 if other.team == champion.team else -1
	return ahead >= 2


func _choose_structure_target(open: bool = false) -> Entity:
	var game := Game.current
	for structure: Entity in game.structures:
		if not structure.is_targetable_by(champion.team):
			continue
		if champion.planar_distance_to_point(structure.global_position) > (24.0 if open else 14.0):
			continue
		if structure is Tower and not _tower_busy_with_minions(structure as Tower) and champion.health_fraction() < (0.6 if open else 0.9):
			continue
		if _allied_minions_near(structure.global_position, 11.0) == 0 and structure is Tower:
			continue
		return structure
	return null


func _lane_hold_position() -> Vector3:
	var game := Game.current
	var direction: float = 1.0 if champion.team == GameConst.TEAM_BLUE else -1.0
	var front: float = -INF
	for minion: Minion in game.minions:
		if minion.team == champion.team and not minion.dead:
			front = maxf(front, minion.global_position.x * direction)
	var fallback: float = -INF
	for structure: Entity in game.structures:
		if structure is Tower and structure.team == champion.team and not structure.dead:
			fallback = maxf(fallback, structure.global_position.x * direction)
	if fallback == -INF:
		fallback = -Arena.NEXUS_X + 6.0
	var hold_x: float = (front - 3.0) if front > -INF else fallback + 4.0
	# Never stand inside an enemy tower range without minion cover.
	for structure: Entity in game.structures:
		if structure is Tower and structure.team != champion.team and not structure.dead:
			var tower_x: float = structure.global_position.x * direction
			if not _tower_busy_with_minions(structure as Tower):
				hold_x = minf(hold_x, tower_x - Tower.TOWER_RANGE - 2.0)
	return Vector3(hold_x * direction, 0.0, _lane_offset)


# --- Abilities ----------------------------------------------------------------------------------------------

func _use_abilities(target: Champion, enemies: Array[Champion], now: float) -> void:
	if now < _next_cast_time:
		return
	if _help_friends(now):
		_next_cast_time = now + _reaction_delay
		return
	for slot: int in [3, 0, 2, 1]:
		if _try_ability(slot, target, enemies, now, true):
			_next_cast_time = now + _reaction_delay
			return


## A friend close by who is being hit and has little health left.
func _friend_in_need(reach: float, now: float) -> Champion:
	var found: Champion = null
	for friend: Champion in Game.current.champions:
		if friend != champion and friend.team == champion.team and not friend.dead and now - friend.last_damaged_time < 1.5 \
				and friend.health_fraction() < (found.health_fraction() if found else 0.65) \
				and champion.planar_distance_to_point(friend.global_position) <= reach:
			found = friend
	return found


## Shields and healing go to a friend in trouble first.
func _help_friends(now: float) -> bool:
	for slot: int in [1, 2]:
		var ability: AbilityData = champion.get_ability(slot)
		if ability == null or ability.friend_reach <= 0.0 or champion.ability_ranks[slot] <= 0 or champion.cooldown_ends[slot] > now:
			continue
		var aimed: bool = ability.targeting == AbilityData.Targeting.POINT
		var friend: Champion = _friend_in_need(ability.friend_reach + (ability.cast_range if aimed else 0.0), now)
		if friend == null:
			continue
		var at: Vector3 = friend.global_position
		if ability is DashAbility:  # Behind the friend, not in front of the enemy.
			at += (Arena.fountain_position(champion.team) - at).normalized() * 2.0
		if champion.try_cast(slot, at, -1) == "":
			return true
	return _promote(now)


## An order that no friend needs goes to an elephant of the lane, the big ones first.
func _promote(now: float) -> bool:
	var order := champion.get_ability(1) as OrderAbility
	if order == null or order.promotion.is_empty() or champion.ability_ranks[1] <= 0 or champion.cooldown_ends[1] > now or champion.mana_fraction() < 0.55:
		return false
	var chosen: Minion = null
	for minion: Minion in Game.current.minions:
		if minion.team == champion.team and not minion.dead and not minion.promoted and minion.health_fraction() > 0.6 \
				and champion.planar_distance_to_point(minion.global_position) <= order.cast_range \
				and (chosen == null or minion.minion_type == Minion.MinionType.SIEGE):
			chosen = minion
	return chosen != null and champion.try_cast(1, chosen.global_position, -1) == ""


func _use_poke_abilities(target: Champion, now: float) -> void:
	if now < _next_cast_time or champion.mana_fraction() < 0.35:
		return
	for slot: int in [0, 2]:
		var ability: AbilityData = champion.get_ability(slot)
		if ability and (ability is ProjectileAbility or ability is AreaAbility) and _try_ability(slot, target, [target], now, false):
			_next_cast_time = now + _reaction_delay + 0.6
			return


func _use_waveclear(minion: Minion, now: float) -> void:
	if now < _next_cast_time or champion.mana_fraction() < 0.7:
		return
	var nearby: int = Game.current.find_enemies_in_radius(champion.team, minion.global_position, 3.5).size()
	if nearby < 3:
		return
	for slot: int in [0, 2]:
		var ability: AbilityData = champion.get_ability(slot)
		if ability is AreaAbility or ability is StrikeAbility or (ability is ProjectileAbility and (ability as ProjectileAbility).pierce):
			if _try_ability(slot, minion, [], now, false):
				_next_cast_time = now + 1.5
				return


func _try_ability(slot: int, target: Entity, enemies: Array, now: float, committed: bool) -> bool:
	var ability: AbilityData = champion.get_ability(slot)
	if ability == null or champion.ability_ranks[slot] <= 0:
		return false
	if champion.cooldown_ends[slot] > now or champion.mana < ability.get_mana_cost(champion.ability_ranks[slot]):
		return false
	var distance: float = champion.planar_distance_to_point(target.global_position)
	var target_hp: float = target.health_fraction()
	if ability.is_ultimate and target_hp > 0.65 and enemies.size() < 2:
		return false
	var cast_point: Vector3 = target.global_position
	if ability is ProjectileAbility:
		var projectile := ability as ProjectileAbility
		if distance > ability.cast_range * 0.92:
			return false
		cast_point = _predict(target, distance / maxf(projectile.projectile_speed, 1.0))
	elif ability is BeamAbility:
		var beam := ability as BeamAbility
		if distance > beam.beam_length * 0.85:
			return false
		cast_point = _predict(target, beam.charge_time * 0.8)
	elif ability is AreaAbility:
		var area := ability as AreaAbility
		if area.center == AreaAbility.Center.SELF:
			if distance > area.radius + target.radius * 0.5:
				return false
		else:
			if distance > ability.cast_range + area.radius * 0.5:
				return false
			cast_point = _predict(target, area.delay)
	elif ability is HuntAbility:
		var hunt := ability as HuntAbility
		if not committed or distance > champion.attack_range + 1.5:
			return false
		# Around the bot itself, a little ahead: it is over as soon as the bot leaves the circle.
		cast_point = champion.global_position.move_toward(target.global_position, minf(hunt.cast_range, hunt.radius * 0.35))
	elif ability is FlyoverAbility:
		var flight := ability as FlyoverAbility
		if distance > flight.cast_range * 0.7:
			return false
		cast_point = _predict(target, flight.delay + (flight.behind + distance) / flight.speed)
	elif ability is DashAbility:
		var dash := ability as DashAbility
		match dash.mode:
			DashAbility.Mode.DASH when dash.burst_radius > 0.0 and target is Champion and distance <= dash.burst_radius + target.radius:
				# Too close for a shooter: away from the enemy, and rather home than into the wall.
				var out: Vector3 = (champion.flat_position() - target.flat_position()).normalized()
				var home: Vector3 = (Arena.fountain_position(champion.team) - champion.flat_position()).normalized()
				cast_point = champion.global_position + (out + home * 0.6).normalized() * dash.dash_distance
			DashAbility.Mode.TARGET_DASH:
				if distance > ability.cast_range + target.radius:
					return false
			DashAbility.Mode.LEAP:
				if not committed or distance > ability.cast_range:
					return false
			DashAbility.Mode.DASH when dash.strikes():
				if not committed or distance > dash.dash_distance + dash.strike_radius or _is_under_enemy_tower(target.global_position):
					return false
				cast_point = _predict(target, distance / dash.travel_speed)
			DashAbility.Mode.BLINK, DashAbility.Mode.DASH:
				# Gap close only when the target is just out of attack range and low.
				if not committed or target_hp > 0.5 or distance < champion.attack_range + 1.0 or distance > champion.attack_range + 6.0:
					return false
	elif ability is RoundsAbility:
		if distance > ability.cast_range + target.radius or not target is Champion:
			return false
	elif ability is ReturnAbility:
		return false  # Only for himself (see _return).
	elif ability is StrikeAbility:
		if champion.edge_distance_to(target) > champion.attack_range + 0.8:
			return false
	elif ability is SelfBuffAbility:
		if distance > 7.0 or champion.health_fraction() > 0.85:
			return false
	return champion.try_cast(slot, cast_point, target.net_id) == ""


# --- Hero spells ---------------------------------------------------------------------------------------------

## A bot does not do the right thing at once: `chance` per look, four looks a second.
func _hesitates(chance: float) -> bool:
	return randf() < chance


func _is_chased(enemies: Array[Champion], reach: float, now: float) -> bool:
	return now - champion.last_damaged_time < 1.5 and enemies.any(func(enemy: Champion) -> bool: return champion.edge_distance_to(enemy) < reach)


## Presses the keys of the items that are good for this moment (see "when" in ItemDB).
func _use_items(moment: String, point: Vector3) -> void:
	for i: int in range(champion.items.size()):
		if String(ItemDB.get_item(champion.items[i]).get("when", "")) == moment and champion.castable_wait(Champion.ITEM_SLOT + i) <= 0.0:
			champion.try_cast(Champion.ITEM_SLOT + i, point, -1)


func _cast_spell(id: String, now: float, point: Vector3, target_id: int = -1) -> bool:
	var index: int = champion.spells.find(id)
	if index < 0 or now < _spell_time or champion.spell_ends[index] > now:
		return false
	if champion.try_cast(Champion.SPELL_SLOT + index, point, target_id) != "":
		return false
	_spell_time = now + randf_range(1.0, 2.5)
	return true


## Shakes off what holds it, or gets back what it has just lost (ReturnAbility).
func _return(now: float) -> void:
	for slot: int in range(4):
		var ability := champion.get_ability(slot) as ReturnAbility
		if ability == null or champion.ability_ranks[slot] <= 0 or champion.cooldown_ends[slot] > now or champion.mana < champion.mana_cost(slot):
			continue
		var hit: bool = now - champion.last_damaged_time < 1.5
		if (hit and champion.is_held() and champion.health_fraction() < 0.9) or champion.lost_within(ability.seconds) > champion.max_health * 0.25:
			if _hesitates(0.4):
				champion.try_cast(slot, champion.global_position, -1)


## Shields, healing and everything else that keeps the bot or a friend on their feet.
func _save_lives(enemies: Array[Champion], now: float) -> void:
	_return(now)
	if enemies.is_empty() or now < _spell_time or not _hesitates(0.45):
		return
	var at: Vector3 = champion.global_position
	var hp: float = champion.health_fraction()
	var hit: bool = now - champion.last_damaged_time < 1.2
	if hit and hp < 0.75 and (champion.statuses.stunned or champion.statuses.rooted or champion.statuses.slow_amount > 0.4):
		_cast_spell("cleanse", now, at)
	if hit and hp < 0.45:
		_cast_spell("barrier", now, at)
	if hit and hp < 0.25 and _is_chased(enemies, 5.0, now):
		_use_items("danger", at)
	if hit and hp < 0.7 and _allied_champions_near(at, 8.0) > 0:
		_use_items("friends", at)
	if enemies.filter(func(enemy: Champion) -> bool: return champion.edge_distance_to(enemy) < 5.0).size() >= 2:
		_use_items("crowd", at)
	var friend: Champion = SpellDB._most_wounded(champion, 8.5)
	if friend != null and friend.health_fraction() < 0.55 and now - friend.last_damaged_time < 1.5:
		_use_items("heal", _predict(friend, 0.8))
	elif hit and hp < 0.5:
		_use_items("heal", at)
	if (hit and hp < 0.35) or (friend != null and friend.health_fraction() < 0.28 and now - friend.last_damaged_time < 1.2):
		_cast_spell("heal", now, at)
	if hit and hp < 0.5:
		var foe: Champion = _choose_champion_target(enemies)
		if champion.edge_distance_to(foe) < 6.0:
			_cast_spell("exhaust", now, foe.global_position, foe.net_id)


func _use_fight_spells(target: Champion, now: float) -> void:
	if champion.spell_mark >= 0:
		_ride_snowball()
		return
	if now < _spell_time or not _hesitates(0.5):
		return
	var gap: float = champion.edge_distance_to(target)
	var low: float = target.health_fraction()
	if gap > champion.attack_range and gap < champion.attack_range + 7.0:
		_use_items("fight", target.global_position)
	if low < 0.5 and low > 0.08 and gap < 5.8:
		_cast_spell("ignite", now, target.global_position, target.net_id)
	if low < 0.24 and gap > champion.attack_range + 0.8 and gap < champion.attack_range + 5.5 and not _is_under_enemy_tower(target.global_position):
		_cast_spell("flash", now, target.global_position)
	if low < 0.45 and gap > champion.attack_range + 1.5:
		_cast_spell("ghost", now, target.global_position)
	_throw_snowball(target, now)


func _throw_snowball(target: Champion, now: float) -> void:
	if champion.spell_mark >= 0 or not _hesitates(0.35):
		return
	var gap: float = champion.planar_distance_to_point(target.global_position)
	if gap > 3.0 and gap < 14.0 and _is_way_free(target):
		_cast_spell("snowball", now, _predict(target, gap / 26.0))


## Flies after the snowball if it stuck to a hero and the landing place is no trap.
func _ride_snowball() -> void:
	var prey := Game.current.get_entity(champion.spell_mark) as Champion
	if prey == null or _is_under_enemy_tower(prey.global_position):
		return
	var brawler: bool = champion.attack_range < 3.5 and champion.health_fraction() > 0.4
	if (brawler or prey.health_fraction() < 0.25) and _hesitates(0.5):
		champion.try_cast(Champion.SPELL_SLOT + champion.spells.find("snowball"), prey.global_position, prey.net_id)


## No minion stands between the bot and its target.
func _is_way_free(target: Entity) -> bool:
	var from := Vector2(champion.global_position.x, champion.global_position.z)
	var to := Vector2(target.global_position.x, target.global_position.z)
	for minion: Minion in Game.current.minions:
		if minion.team != champion.team and not minion.dead:
			var at := Vector2(minion.global_position.x, minion.global_position.z)
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, from, to)) < 0.65 + minion.radius:
				return false
	return true


## Called while it is down as well: that is the time to choose.
func choose_card(now: float) -> void:
	if champion.augment_offer.is_empty() or not champion.can_shop():
		_card_time = 0.0
	elif _card_time <= 0.0:
		_card_time = now + randf_range(0.2, 0.9)
	elif now >= _card_time:
		_card_time = 0.0
		champion.choose_augment(randi() % champion.augment_offer.size())


func _predict(target: Entity, lead_time: float) -> Vector3:
	var predicted: Vector3 = target.global_position + target.net_velocity * clampf(lead_time, 0.0, 1.2)
	predicted.y = 0.0
	return predicted


## A relic that nobody guards, or else the place behind the front tower.
func _shelter(enemies: Array[Champion]) -> Vector3:
	var relic: HealthRelic = Game.current.get_nearest_active_relic(champion.global_position)
	if relic != null and champion.planar_distance_to_point(relic.global_position) < 26.0:
		var guarded: bool = false
		for enemy: Champion in enemies:
			guarded = guarded or enemy.planar_distance_to_point(relic.global_position) < 6.5
		if not guarded:
			return relic.global_position
	var forward: float = -Arena.team_sign(champion.team)
	var x: float = -Arena.NEXUS_X + 5.0
	for structure: Entity in Game.current.structures:
		if structure is Tower and structure.team == champion.team and not structure.dead:
			x = maxf(x, structure.global_position.x * forward - 3.5)
	return Vector3(x * forward, 0.0, _lane_offset)


func _retreat(enemies: Array[Champion], now: float) -> void:
	var game := Game.current
	var home: Vector3 = _shelter(enemies)
	var threatened: bool = not enemies.is_empty() or _nearest_enemy_tower(Tower.TOWER_RANGE + 1.0) != null
	if GameConst.RECALL_ENABLED and not threatened and not champion.is_recalling() and not game.is_in_fountain(champion) \
			and champion.planar_distance_to_point(home) > 25.0:
		if champion.order != Champion.Order.IDLE:
			champion.order_stop()
		champion.start_recall()
		return
	_save_lives(enemies, now)
	if champion.health_fraction() < 0.3 and _is_chased(enemies, 5.0, now) and _hesitates(0.4):
		var away: Vector3 = champion.flat_position() + (home - champion.flat_position()).normalized() * 9.0
		if _cast_spell("flash", now, away) or _cast_spell("ghost", now, away):
			return
	# Escape with movement abilities when chased.
	if not enemies.is_empty() and now >= _next_cast_time:
		for slot: int in range(4):
			var ability: AbilityData = champion.get_ability(slot)
			if ability is DashAbility and (ability as DashAbility).mode in [DashAbility.Mode.BLINK, DashAbility.Mode.DASH]:
				var toward_home: Vector3 = champion.flat_position() + (home - champion.flat_position()).normalized() * 8.0
				if champion.cooldown_ends[slot] <= now and champion.try_cast(slot, toward_home, -1) == "":
					_next_cast_time = now + 0.5
					break
			elif ability is SelfBuffAbility and champion.cooldown_ends[slot] <= now:
				if champion.try_cast(slot, champion.global_position, -1) == "":
					_next_cast_time = now + 0.5
					break
	if champion.order != Champion.Order.MOVE or champion.order_point.distance_to(home) > 1.0:
		champion.order_move(home)


# --- Economy --------------------------------------------------------------------------------------------------

func _spend_skill_points() -> void:
	var guard: int = 0
	while champion.skill_points > 0 and guard < 8:
		guard += 1
		if champion.can_level_ability(3):
			champion.level_ability(3)
			continue
		var leveled: bool = false
		for slot: int in champion.data.bot_skill_priority:
			if champion.can_level_ability(slot):
				champion.level_ability(slot)
				leveled = true
				break
		if not leveled:
			for slot: int in range(3):
				if champion.can_level_ability(slot):
					champion.level_ability(slot)
					leveled = true
					break
		if not leveled:
			break


func _next_item_cost() -> int:
	var goal: String = ItemDB.next_goal(champion.data.bot_item_build, champion.items)
	return ItemDB.price(goal, champion.items) if goal != "" else 999999


## Buys the next items of its build, or as many of their parts as the gold is enough for.
func _shop() -> void:
	for step: Variant in ItemDB.plan(champion.data.bot_item_build, champion.items, champion.gold):
		if step is int:
			champion.sell_item(step)
		else:
			champion.buy_item(step)


# --- Helpers -------------------------------------------------------------------------------------------------

func _enemy_champions_near(search_range: float) -> Array[Champion]:
	var result: Array[Champion] = []
	for other: Champion in Game.current.champions:
		if other.is_targetable_by(champion.team) and champion.planar_distance_to_point(other.global_position) <= search_range:
			result.append(other)
	return result


func _allied_champions_near(point: Vector3, search_range: float) -> int:
	var count: int = 0
	for other: Champion in Game.current.champions:
		if other != champion and other.team == champion.team and not other.dead \
				and other.planar_distance_to_point(point) <= search_range:
			count += 1
	return count


func _allied_minions_near(point: Vector3, search_range: float) -> int:
	var count: int = 0
	for minion: Minion in Game.current.minions:
		if minion.team == champion.team and not minion.dead and minion.planar_distance_to_point(point) <= search_range:
			count += 1
	return count


func _nearest_enemy_tower(search_range: float) -> Tower:
	for structure: Entity in Game.current.structures:
		if structure is Tower and structure.team != champion.team and not structure.dead \
				and champion.planar_distance_to_point(structure.global_position) <= search_range:
			return structure as Tower
	return null


func _is_under_enemy_tower(point: Vector3) -> bool:
	for structure: Entity in Game.current.structures:
		if structure is Tower and structure.team != champion.team and not structure.dead \
				and structure.planar_distance_to_point(point) <= Tower.TOWER_RANGE + 0.5:
			return true
	return false


func _tower_busy_with_minions(tower: Tower) -> bool:
	var target: Entity = Game.current.get_entity(tower.target_id)
	return target is Minion or _allied_minions_near(tower.global_position, Tower.TOWER_RANGE) >= 2
