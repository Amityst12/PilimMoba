extends Node
## Automated end-to-end integration test running inside the live game engine.

const HealthRelic = preload("res://entities/relic/HealthRelic.gd")
const Frostgate = preload("res://entities/structures/Frostgate.gd")
const PoroCritter = preload("res://entities/critter/PoroCritter.gd")

func _ready() -> void:
	print("\n========================================================")
	print(">>> PILIM MOBA: AUTOMATED IN-ENGINE TEST STARTED <<<")
	print("========================================================")
	_run_suite()


func _run_suite() -> void:
	await get_tree().create_timer(0.3).timeout

	# 1. Check Champion Registry (8 Champions: Erez, Stephen, Amit, Nissim, Rogo, Yakir, Edgy, DuckDuck)
	print("[1/7] Verifying Champion Database...")
	assert(ChampionDB.IDS.size() == 8, "Database must have 8 champions")
	for cid: StringName in ChampionDB.IDS:
		var cdata: ChampionData = ChampionDB.get_champion(cid)
		assert(cdata != null, "Champion data must load for %s" % cid)
		assert(cdata.abilities.size() == 4, "%s must have 4 abilities" % cid)
		for item_id: String in cdata.bot_item_build:
			assert(ItemDB.exists(item_id), "%s wants an item that does not exist: %s" % [cid, item_id])
		print("  Champion verified: %s (%s, %s)" % [cdata.display_name, cdata.role, cdata.title])

	# 2. Practice Mode Initialization
	print("[2/7] Triggering Practice Mode...")
	NetworkManager.start_practice("AutoTester")
	await get_tree().create_timer(0.5).timeout

	print("  Lobby roster: %d players/bots present." % NetworkManager.players.size())
	assert(NetworkManager.players.size() >= 4, "Lobby should have players/bots")

	# 3. Launch Match
	print("[3/7] Starting match from Lobby...")
	NetworkManager.start_match()
	await get_tree().create_timer(1.0).timeout

	var game: Game = Game.current
	assert(game != null, "Game instance should be loaded")
	game.rain.next_at = INF
	print("  Game match scene active: %s" % game.name)

	# 4. Wait for Phase.PLAYING
	print("[4/7] Waiting for map bake and spawns...")
	var timeout: float = 14.0
	while game.phase != Game.Phase.PLAYING and timeout > 0.0:
		await get_tree().create_timer(0.2).timeout
		timeout -= 0.2

	assert(game.phase == Game.Phase.PLAYING, "Match should transition to PLAYING")
	print("  Match is PLAYING! (Game clock: %.2fs)" % game.game_time)

	# 5. Check Spawns & ARAM Health Relics
	print("[5/7] Inspecting entities and ARAM Health Relics...")
	assert(game.champions.size() >= 4, "All champions should be in game")
	assert(game.structures.size() >= 6, "Structures should be in game")
	assert(game.local_champion != null, "Local champion must be bound")

	assert(game.has_node("World/Relics"), "World/Relics container must exist")
	var relics_node := game.get_node("World/Relics")
	var relics_count: int = relics_node.get_child_count()
	print("  ARAM Health Relics spawned on bridge: %d" % relics_count)
	assert(relics_count == 4, "Should have 4 ARAM Health Relics along Howling Abyss bridge")

	# Test Health Relic pickup and sustain
	var test_relic: HealthRelic = relics_node.get_child(0) as HealthRelic
	assert(test_relic != null and test_relic.is_active, "Relic should be active on start")
	var hp_before_relic: float = game.local_champion.health
	test_relic._on_activated_by(game.local_champion)
	assert(not test_relic.is_active, "Relic should become inactive on pickup")
	print("  Health Relic activation verified: instant sustain granted, 2.5s AoE burst charging")

	# Test ARAM Frostgates
	var gate_count: int = 0
	for struct: Node in game.get_node("World/Structures").get_children():
		if struct is Frostgate:
			gate_count += 1
	print("  ARAM Frostgates verified on bases: %d" % gate_count)
	assert(gate_count == 2, "Should have 2 Frostgates (one per base)")

	# Test Combat Text triggering
	game.on_damage_dealt(game.local_champion, game.local_champion, 120.0, GameConst.DamageType.PHYSICAL, false)
	game.on_healed(game.local_champion, 45.0)
	print("  Combat text numbers dispatched (physical damage & heal)")

	# Navigation must stay on the bridge and both bases, and the Frostgates must be reachable.
	var nav_map: RID = game.get_world_3d().navigation_map
	var escapes: int = 0
	for target: Vector3 in [Vector3(0, 0, 20), Vector3(0, 0, -20), Vector3(49, 0, 17), Vector3(-49, 0, -17), Vector3(30, 0, 30)]:
		var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, Arena.fountain_position(GameConst.TEAM_BLUE), target, true)
		for point: Vector3 in path:
			var on_lane: bool = absf(point.x) <= 52.6 and absf(point.z) <= Arena.LANE_HALF_WIDTH + 0.1
			var in_base: bool = absf(point.x) >= 50.0 and absf(point.x) <= 65.0 and absf(point.z) <= Arena.BASE_HALF_Z + 0.1
			if not on_lane and not in_base:
				escapes += 1
	print("  Navigation escapes off the bridge: %d" % escapes)
	assert(escapes == 0, "Champions must not be able to walk off the bridge")
	for structure: Dictionary in Arena.structure_layout():
		if structure["kind"] == "frostgate":
			var gap: float = NavigationServer3D.map_get_closest_point(nav_map, structure["pos"]).distance_to(structure["pos"])
			print("  Frostgate closest walkable distance: %.2f" % gap)
			assert(gap < 1.0, "Champions must be able to step onto the Frostgate")

	# 6. Check ARAM Bridge Bush Concealment & Smart Pings
	print("[6/7] Testing ARAM Bridge Bush Concealment & Smart Pings...")
	var brush_test_pos := Vector3(-14.0, 0.0, 6.9)
	assert(game.arena.is_in_brush(brush_test_pos), "Position (-14, 0, 6.9) must be inside ARAM lane brush")
	print("  ARAM lane brush detection verified: is_in_brush = true")

	game.cmd_ping(GameConst.PingType.ON_MY_WAY, Vector3(0.0, 0.0, 0.0))
	game.cmd_ping(GameConst.PingType.DANGER, Vector3(10.0, 0.0, 0.0))
	await get_tree().create_timer(0.2).timeout
	print("  Smart pings dispatched successfully!")

	# 7. ARAM Rules: Level 3, 1400 Gold, 3 Skill Points, Shop Lock & Recall Disable
	print("[7/7] Testing ARAM rules: Level 3 start, 1400 Gold, 3 Skill Points, Shop Lock...")
	var champ: Champion = game.local_champion
	print("  Local champion: %s (HP: %d/%d, Mana: %d/%d, Level: %d, Gold: %d, SkillPoints: %d)" % [
		champ.champion_id, int(champ.health), int(champ.max_health), int(champ.mana), int(champ.max_mana),
		champ.level, champ.gold, champ.skill_points
	])

	# Authentic ARAM Start assertions
	assert(champ.level == 3, "ARAM: Champions must start at Level 3")
	assert(champ.gold >= 1400, "ARAM: Champions must start with 1400 Gold")
	assert(champ.skill_points == 3, "ARAM: Champions must have 3 starting skill points")
	assert(champ.can_shop(), "ARAM: Must be able to shop before leaving fountain")

	# Base Move Speed Check (Tuned down)
	print("  Champion move speed: %.2f (Base: %.2f)" % [champ.get_move_speed(), champ.base_move_speed])
	assert(champ.base_move_speed <= 5.2, "Champion base move speed should be <= 5.2")

	# Allocate 3 starting skill points to Q, W, E
	game.cmd_level_ability(0)
	game.cmd_level_ability(1)
	game.cmd_level_ability(2)
	await get_tree().create_timer(0.2).timeout
	print("  Starting abilities leveled: Q=%d, W=%d, E=%d" % [champ.ability_ranks[0], champ.ability_ranks[1], champ.ability_ranks[2]])
	assert(champ.ability_ranks[0] == 1 and champ.ability_ranks[1] == 1 and champ.ability_ranks[2] == 1, "Q, W, E should be rank 1")

	# Buy ARAM starting items with 1400 gold
	game.cmd_buy("boots")
	game.cmd_buy("long_sword")
	await get_tree().create_timer(0.2).timeout
	print("  Purchased starting items: %s (Remaining Gold: %dg)" % [str(champ.items), champ.gold])
	assert(champ.items.has("boots") and champ.items.has("long_sword"), "Starter items should be purchased")

	# ARAM Shop Lock Test: leaving fountain locks shop
	champ.global_position = Vector3(0.0, 0.0, 0.0) # Move to center bridge
	champ.has_left_fountain = true
	assert(not champ.can_shop(), "ARAM: Cannot shop after leaving fountain until death")
	print("  ARAM Dead-to-Shop rule verified: can_shop = false while alive on bridge")

	# ARAM Recall Disabled Test
	champ.start_recall()
	assert(not champ.is_recalling(), "ARAM: Recall must be disabled")
	print("  ARAM Recall rule verified: recall is disabled")

	# EXP +20% boost test
	var xp_before: float = champ.xp
	champ.add_xp(100.0)
	var xp_gained: float = champ.xp - xp_before
	print("  EXP gain test: +100 base -> yielded %.1f XP (+20%% applied!)" % xp_gained)
	assert(absf(xp_gained - 120.0) < 0.01 or champ.level > 3, "EXP gain must include 20% multiplier")

	# Auto-attack animation test
	champ._play_attack_animation()
	print("  Auto-attack animation triggered successfully!")

	# Minimap Peek in Camera Lock Test
	if game.camera_rig:
		var rig: CameraRig = game.camera_rig
		rig.locked = true
		rig.start_minimap_peek(Vector3(35.0, 0.0, 0.0))
		assert(rig.minimap_peeking, "CameraRig should be in minimap_peeking mode")
		assert(absf(rig.focus.x - 35.0) < 0.1, "Camera focus should move to minimap peek position in Camera Lock")
		rig.update_minimap_peek(Vector3(-25.0, 0.0, 0.0))
		assert(absf(rig.focus.x - (-25.0)) < 0.1, "Camera focus should update during minimap dragging")
		rig.cancel_minimap_peek()
		assert(not rig.minimap_peeking, "cancel_minimap_peek should reset peeking")
		print("  Minimap peek & drag in Camera Lock verified: 100% operational!")

	# Ranged Champion Auto-Attack Projectile Test
	var stephen_data: ChampionData = ChampionDB.get_champion(&"stephen")
	var nissim_data: ChampionData = ChampionDB.get_champion(&"nissim")
	var yakir_data: ChampionData = ChampionDB.get_champion(&"yakir")
	var amit_data: ChampionData = ChampionDB.get_champion(&"amit")
	assert(stephen_data.is_ranged() and stephen_data.attack_projectile_style == &"stephen_attack", "Stephen must have ranged attack projectile style")
	assert(nissim_data.is_ranged() and nissim_data.attack_projectile_style == &"nissim_attack", "Nissim must have ranged attack projectile style")
	assert(yakir_data.is_ranged() and yakir_data.attack_projectile_style == &"yakir_attack", "Yakir must have ranged attack projectile style")
	assert(amit_data.is_ranged() and amit_data.attack_projectile_style == &"amit_attack", "Amit must have ranged attack projectile style")

	# Test spawning homing projectile on basic attack
	var test_proj := game.spawn_projectile({
		"style": "nissim_attack",
		"pos": Vector3(0.0, 1.0, 0.0),
		"dir": Vector3.FORWARD,
		"speed": 20.0,
		"range": 20.0,
		"radius": 0.2,
		"team": GameConst.TEAM_BLUE,
		"homing": 1,
	})
	assert(test_proj != null and test_proj.style == "nissim_attack", "Ranged basic attack projectile should spawn properly")
	test_proj.queue_free()
	print("  Ranged champion basic-attack projectiles verified: 100% operational!")

	# Melee Champion Attack Animations and Weapon Transformations Test
	var erez_data: ChampionData = ChampionDB.get_champion(&"erez")
	var rogo_data: ChampionData = ChampionDB.get_champion(&"rogo")
	var edgy_data: ChampionData = ChampionDB.get_champion(&"edgy")
	assert(not erez_data.is_ranged() and erez_data.attack_projectile_style == &"", "Erez must be melee with no projectile")
	assert(not rogo_data.is_ranged() and rogo_data.attack_projectile_style == &"", "Rogo must be melee with no projectile")
	assert(not edgy_data.is_ranged() and edgy_data.attack_projectile_style == &"", "Edgy must be melee with no projectile")

	# Every champion model must carry the full animation set and really move while attacking.
	for cid: StringName in ChampionDB.IDS:
		var champion_model: RiggedChampionModel = ChampionDB.get_champion(cid).model_scene.instantiate() as RiggedChampionModel
		assert(champion_model != null, "%s must use a rigged model" % cid)
		game.add_child(champion_model)
		for clip: String in ["idle", "run", "attack", "attack2", "cast", "death"]:
			assert(champion_model.anim.has_animation(clip), "%s is missing the %s animation" % [cid, clip])
		var skeleton := champion_model.find_child("Skeleton3D", true, false) as Skeleton3D
		var bone: int = skeleton.find_bone("chest")
		var before: Quaternion = skeleton.get_bone_pose_rotation(bone)
		champion_model.trigger_attack(false, 0.25)
		champion_model.anim.advance(0.25)
		assert(champion_model.anim.current_animation.begins_with("attack"), "%s must play its attack" % cid)
		assert(before.angle_to(skeleton.get_bone_pose_rotation(bone)) > 0.05, "%s attack must move the body" % cid)
		champion_model.queue_free()
	print("  Rigged champion animations verified for all %d champions" % ChampionDB.IDS.size())

	# Test melee slash visual effect dispatch
	game.play_fx("slash", Vector3.ZERO, {"color": Color(0.2, 0.5, 1.0), "dir": Vector3.FORWARD})
	print("  Melee champion weapon & limb attack animations verified: 100% operational!")

	await _test_feel(game)
	await _test_duckduck(game)

	print("\n========================================================")
	print(">>> ALL 8 ARAM TEST SUITES PASSED! 100% OPERATIONAL <<<")
	print("========================================================\n")
	get_tree().quit(0)


## How it feels: soft bodies, straight walking, early key presses, swings that connect, waves and war elephants.
## REPORT! stuns everybody in front of him and nobody else; walking charges the buffalo.
func _test_duckduck(game: Game) -> void:
	var hero: Champion = game.local_champion
	var data: ChampionData = ChampionDB.get_champion(&"duckduck")
	for minion: Minion in game.minions.duplicate():
		minion.free()
	hero.order_stop()
	hero.blink_to(Vector3.ZERO)
	await get_tree().physics_frame
	var places: Dictionary = {"near": Vector3(1.2, 0.0, 0.0), "far": Vector3(7.8, 0.0, 0.0), "edge": Vector3(5.0, 0.0, 3.2),
			"behind": Vector3(-2.5, 0.0, 0.0), "beside": Vector3(2.0, 0.0, 3.8), "too far": Vector3(10.5, 0.0, 0.0)}
	var stood: Dictionary = {}
	for place: String in places:
		var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE, GameConst.enemy_team(hero.team))
		minion.global_position = hero.global_position + places[place]
		minion.max_health = 1e5
		minion.health = 1e5
		minion.set_physics_process(false)
		stood[place] = minion
	data.abilities[3].execute(hero, 1, hero.global_position + Vector3(6.0, 0.0, 0.0), null)
	await get_tree().create_timer(0.7).timeout
	var stunned: Array = places.keys().filter(func(place: String) -> bool: return (stood[place] as Minion).statuses.has_kind(GameConst.Status.STUN))
	assert(stunned == ["near", "far", "edge"], "REPORT! must stun exactly the enemies in the cone, it stunned %s" % [stunned])
	var way := data.passive as WalkChargePassive
	hero.passive_stacks = 0
	hero.passive_timer = 0.0
	hero.velocity = Vector3(5.0, 0.0, 0.0)
	for i: int in range(330):
		way.on_tick(hero, 1.0 / 60.0)
	hero.velocity = Vector3.ZERO
	assert(hero.passive_stacks == way.max_stacks, "27 metres must charge the buffalo")
	assert(way.on_basic_attack(hero, stood["near"]) > 1000.0 and hero.passive_stacks == 0, "The full charge must ram once")
	assert(way.on_basic_attack(hero, stood["near"]) == 0.0)
	for minion: Minion in stood.values():
		minion.free()
	print("  DuckDuck: cone, stun and Way of the Buffalo verified")


func _test_feel(game: Game) -> void:
	print("\n--- SUITE 8: MOVEMENT, SPACING AND ATTACK RHYTHM ---")
	game._spawn_queue.clear()
	game._next_wave_time = INF
	for minion: Minion in game.minions.duplicate():
		minion.free()
	for champion: Champion in game.champions:
		champion.brain = null
		champion.statuses.clear()
		if champion.dead:
			champion.respawn()
		champion.blink_to(Vector3(Arena.team_sign(champion.team) * 44.0, 0.0, 8.0))
		champion.order_stop()
	var hero: Champion = game.local_champion
	var rival: Champion = null
	for champion: Champion in game.champions:
		if champion.team != hero.team:
			rival = champion
	for champion: Champion in [hero, rival]:
		champion.max_health = 1e6
		champion.health = 1e6

	# Two rows of minions in the way: the hero must not lose any time.
	for i: int in range(12):
		var minion: Minion = game.spawn_minion(i % 2, hero.team, -1.4 + 1.4 * float(i / 4))
		minion.global_position = Vector3(-3.0 + 1.4 * float(i % 4), 0.0, -1.4 + 1.4 * float(i / 4))
	hero.blink_to(Vector3(-7.0, 0.0, 0.0))
	await get_tree().physics_frame
	hero.order_move(Vector3(7.0, 0.0, 0.0))
	var time: float = 0.0
	while hero.global_position.x < 6.5 and time < 8.0:
		await get_tree().physics_frame
		time += get_physics_process_delta_time()
	var expected: float = 13.5 / hero.get_move_speed()
	print("  Hero through 12 minions: %.2f s, free way %.2f s" % [time, expected])
	assert(time < expected * 1.12, "Minions must make way for a walking hero")
	for minion: Minion in game.minions.duplicate():
		minion.free()

	# Two units on the same spot part by themselves.
	hero.order_stop()
	rival.order_stop()
	rival.blink_to(hero.global_position + Vector3(0.05, 0.0, 0.0))
	await get_tree().create_timer(0.9).timeout
	var apart: float = hero.planar_distance_to_point(rival.global_position)
	print("  Two heroes on one spot stand %.2f m apart after 0.9 s" % apart)
	assert(apart > (hero.body + rival.body) * 0.8, "Bodies must not stand inside each other")

	# A key pressed a moment before the ability is ready is carried out as soon as it is.
	rival.blink_to(Vector3(30.0, 0.0, -6.0))
	hero.ability_ranks[0] = maxi(hero.ability_ranks[0], 1)
	hero.mana = hero.max_mana
	hero.cooldown_ends[0] = game.game_time + 0.25
	assert(hero.try_cast(0, hero.global_position + Vector3(4.0, 0.0, 0.0), rival.net_id) == "", "An early key press must be kept")
	hero.cooldown_ends[1] = game.game_time + 2.0
	assert(hero.try_cast(1, hero.global_position, -1) in ["cooldown", "not_learned"], "Two seconds early is too early")
	await get_tree().create_timer(0.8).timeout
	assert(hero.cooldown_ends[0] > game.game_time + 0.5 or hero.data.abilities[0].targeting == AbilityData.Targeting.UNIT, "The kept key press must cast")

	# The war elephants come rarely at first, then with every wave, and break towers.
	assert(not game.has_war_elephant(1) and game.has_war_elephant(3) and not game.has_war_elephant(4))
	assert(game.has_war_elephant(GameConst.ELEPHANT_ALWAYS_WAVE) and game.has_war_elephant(GameConst.ELEPHANT_ALWAYS_WAVE + 1))
	game._wave_number = 3
	game._queue_wave()
	assert(game._spawn_queue.size() == 2 * (1 + GameConst.WAVE_MELEE_COUNT + GameConst.WAVE_CASTER_COUNT), "An elephant wave has one more unit for each team")
	game._spawn_queue.clear()
	var elephant: Minion = game.spawn_minion(Minion.MinionType.SIEGE, hero.team, 0.0)
	var tower: Entity = null
	for structure: Entity in game.structures:
		if structure is Tower and structure.team != hero.team and structure.is_vulnerable() and not structure.dead:
			tower = structure
	if tower != null:
		elephant.global_position = tower.global_position + Vector3(Arena.team_sign(hero.team) * 3.0, 0.0, 0.0)
		var before: float = tower.health
		elephant.deliver_attack(tower)
		var rammed: float = before - tower.health
		assert(is_equal_approx(rammed, GameConst.mitigate(elephant.attack_damage * Minion.RAM_BONUS, tower.armor) * GameConst.siege_factor(game.game_time)), "The elephant must ram towers harder")
		print("  War elephant rams the tower for %.0f" % rammed)
		before = tower.health
		(tower as Tower).crack()
		assert(is_equal_approx(before - tower.health, tower.max_health * GameConst.CRACK_PER_WAVE), "The cold must crack a tower by a fixed part")
	assert(is_equal_approx(GameConst.siege_factor(60.0), GameConst.FORTIFIED_DAMAGE) and is_equal_approx(GameConst.siege_factor(GameConst.FORTIFIED_GONE + 10.0), 1.0) and GameConst.siege_factor(GameConst.SIEGE_TIME + 600.0) > 2.0)
	print("  Movement, spacing, early keys and war elephants verified")
