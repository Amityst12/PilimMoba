class_name Game
extends Node3D
## Match controller.
##
## Server: waits for every client to load, spawns structures and champions, runs the match
## rules (minion waves, respawns, fountain, rewards, win condition) and executes validated
## client commands. Clients: receive spawns / state and events, and send commands.

signal local_champion_changed(champion: Champion)
signal phase_changed(phase: int)
signal announcement(text: String, color: Color, big: bool)
signal kill_feed(entry: Dictionary)
## A line for the voice of the arena (see Announcer).
signal spoken(line: String)
## The own hero has fallen: by whom, and what hit it (see DeathRecap.tell).
signal fell(killer: int, rows: Array)
signal moment(kind: String, champion: Champion)
signal command_failed(slot: int, reason: String)
signal augment_chosen(champion: Champion, augment: String)
signal ping_received(sender_name: String, sender_team: int, ping_type: int, world_pos: Vector3)

enum Phase { LOADING, PLAYING, ENDED }

const CHAMPION_SCENE: PackedScene = preload("res://entities/champion/Champion.tscn")
const MINION_SCENE: PackedScene = preload("res://entities/minion/Minion.tscn")
const TOWER_SCENE: PackedScene = preload("res://entities/structures/Tower.tscn")
const NEXUS_SCENE: PackedScene = preload("res://entities/structures/Nexus.tscn")
const JUNGLE_SCENE: PackedScene = preload("res://entities/jungle/JungleMonster.tscn")
const HEALTH_RELIC_SCENE: PackedScene = preload("res://entities/relic/HealthRelic.tscn")
const HealthRelic = preload("res://entities/relic/HealthRelic.gd")
const FROSTGATE_SCENE: PackedScene = preload("res://entities/structures/Frostgate.tscn")
const Frostgate = preload("res://entities/structures/Frostgate.gd")
const SNOW_SCENE: PackedScene = preload("res://entities/environment/SnowParticles.tscn")
const LOAD_TIMEOUT: float = 15.0
const COMMAND_BURST: float = 30.0
const COMMANDS_PER_SECOND: float = 25.0

## The moments that deserve more than a line of text, and how big each one is.
const MOMENTS: Dictionary = {"triple": 0.35, "ace": 0.5, "quadra": 0.65, "penta": 1.0}
const FINALE_SPEED: float = 0.2

static var current: Game

var phase: Phase = Phase.LOADING
var game_time: float = 0.0
var winner_team: int = GameConst.TEAM_NONE
var mvp: Champion  # Best of the match; the server decides when it ends.
## What the graphs of the end screen show (see _make_report and MatchGraphs). Comes with the end of the match.
var report: Dictionary = {}
var rivals: Dictionary = {}          ## Hero -> the heroes who are its nemesis (everybody knows).
var _grudges: Dictionary = {}        ## Hero -> {enemy: how often in a row it fell to him} (server).
var peanuts: Dictionary = {}         ## Hero -> how many the others gave when the match was over.
var my_peanut: int = 0
var _gave: Array[int] = []
var again: PackedStringArray = []    ## Who wants one more match.

signal peanuts_changed
signal again_changed
var _want_more: Dictionary = {}
const LEAD_STEP: float = 5.0
var _lead_log: PackedInt32Array = [0]
var _tower_log: Array = []
var entities: Dictionary = {}
var champions: Array[Champion] = []
var minions: Array[Minion] = []
var structures: Array[Entity] = []
var relics: Array[HealthRelic] = []
var local_champion: Champion

var _next_net_id: int = 1
var _load_elapsed: float = 0.0
var _next_wave_time: float = GameConst.FIRST_WAVE_TIME
var _augment_tiers: Array[int] = []
var _wave_number: int = 0
var _is_cracking: bool = false
var _spawn_queue: Array[Dictionary] = []
var _clock_timer: float = 0.0
var _fountain_timer: float = 0.0
var _ambient_xp_timer: float = 1.0
var _first_blood_taken: bool = false
var _end_elapsed: float = 0.0
var _speed_before: float = 0.0  # Engine speed to return to while the finale runs in slow motion.
var _command_budget: Dictionary = {}

@onready var arena: Arena = $Arena
@onready var champion_spawner: MultiplayerSpawner = $ChampionSpawner
@onready var minion_spawner: MultiplayerSpawner = $MinionSpawner
@onready var structure_spawner: MultiplayerSpawner = $StructureSpawner
var replay: Replay
var rain: PeanutRain
var pilons: Pilons
var sight: Sight
var give_up: GiveUp
var _best_worth: float = 0.0
var _row_from: Dictionary = {}  # net_id -> when the current row of kills began

var _silence := SceneReplicationConfig.new()
@onready var projectile_spawner: MultiplayerSpawner = $ProjectileSpawner
@onready var effect_spawner: MultiplayerSpawner = $EffectSpawner
@onready var monster_spawner: MultiplayerSpawner = $MonsterSpawner
@onready var relic_spawner: MultiplayerSpawner = $RelicSpawner
@onready var local_fx: Node3D = $LocalFx
@onready var camera_rig: CameraRig = $CameraRig


func _enter_tree() -> void:
	replay = Replay.new(self)  # Before the HUD is ready: it listens to it.
	add_child(replay)
	rain = PeanutRain.new(self)
	add_child(rain)
	pilons = Pilons.new(self)
	add_child(pilons)
	sight = Sight.new(self)
	add_child(sight)
	give_up = GiveUp.new(self)
	add_child(give_up)
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null
	if _speed_before > 0.0:
		Engine.time_scale = _speed_before


func _ready() -> void:
	champion_spawner.spawn_function = _spawn_champion
	minion_spawner.spawn_function = _spawn_minion
	structure_spawner.spawn_function = _spawn_structure
	projectile_spawner.spawn_function = _spawn_projectile
	effect_spawner.spawn_function = _spawn_effect
	monster_spawner.spawn_function = _spawn_monster
	relic_spawner.spawn_function = _spawn_relic
	_let_it_snow()
	NetworkManager.peer_left.connect(_on_peer_left)
	NetworkManager.peer_arrived.connect(_on_peer_arrived)
	NetworkManager.report_loaded.call_deferred()


func is_playing() -> bool:
	return phase == Phase.PLAYING


func local_fx_root() -> Node3D:
	return local_fx


func local_team() -> int:
	if local_champion:
		return local_champion.team
	return NetworkManager.local_team()


func all_entities() -> Array:
	return entities.values()


func get_entity(id: int) -> Entity:
	var entity: Entity = entities.get(id)
	if entity != null and is_instance_valid(entity):
		return entity
	return null


# --- Registry ---------------------------------------------------------------------------------

func register_entity(entity: Entity) -> void:
	entities[entity.net_id] = entity
	if entity is Champion:
		champions.append(entity)
	elif entity is Minion:
		minions.append(entity)
	else:
		structures.append(entity)
	sight.meet(entity)


func unregister_entity(entity: Entity) -> void:
	if entities.get(entity.net_id) == entity:
		entities.erase(entity.net_id)
	if entity is Champion:
		champions.erase(entity)
		if entity == local_champion:
			local_champion = null
	elif entity is Minion:
		minions.erase(entity)
	else:
		structures.erase(entity)


# --- Spawn functions (run on every peer) --------------------------------------------------------

## The world is only sent to players whose match scene is there to receive it. Somebody who comes in later gets all of it then.
func _guarded(node: Node) -> Node:
	var sync := node.get_node_or_null("Sync") as MultiplayerSynchronizer
	if sync and multiplayer.is_server():
		sync.visibility_update_mode = MultiplayerSynchronizer.VISIBILITY_PROCESS_NONE
		sync.add_visibility_filter(_can_see)
		sync.add_to_group(&"guarded")
	return node


## Shots and effects tell nothing after their birth, but they wait for a player's match scene like everything else: a spawner
## that was not there when it was first named stays unknown to that player, who then never sees a shot fly.
func _fleeting(node: Node, data: Dictionary) -> Node:
	if not data.has("ghost"):
		var sync := MultiplayerSynchronizer.new()
		sync.name = "Sync"
		sync.replication_config = _silence
		sync.replication_interval = 3600.0
		sync.delta_interval = 3600.0
		node.add_child(sync)
	return _guarded(node)


func _can_see(peer: int) -> bool:
	return NetworkManager.loaded_peers.has(peer)


func _spawn_champion(data: Dictionary) -> Node:
	var champion := CHAMPION_SCENE.instantiate() as Champion
	champion.name = "C%d" % int(data["id"])
	champion.net_id = int(data["id"])
	champion.team = int(data["team"])
	champion.champion_id = String(data["champion"])
	champion.player_name = String(data["name"])
	champion.owner_peer_id = int(data["owner"])
	champion.is_bot = bool(data["bot"])
	champion.spells = data.get("spells", SpellDB.DEFAULT)
	champion.look = int(data.get("look", 0))
	champion.mastery = int(data.get("mastery", 0))
	champion.position = data["pos"]
	champion.net_position = data["pos"]
	return _guarded(champion)


func _spawn_minion(data: Dictionary) -> Node:
	var minion := MINION_SCENE.instantiate() as Minion
	minion.name = "M%d" % int(data["id"])
	minion.net_id = int(data["id"])
	minion.team = int(data["team"])
	minion.minion_type = int(data["type"])
	minion.wave = int(data["wave"])
	minion.position = data["pos"]
	minion.net_position = data["pos"]
	return _guarded(minion)


func _spawn_structure(data: Dictionary) -> Node:
	if String(data.get("kind", "")) == "frostgate":
		var gate := FROSTGATE_SCENE.instantiate() as Frostgate
		gate.name = "S%d" % int(data["id"])
		gate.net_id = int(data["id"])
		gate.team = int(data["team"])
		gate.position = data["pos"]
		return _guarded(gate)
	var structure: Entity
	if String(data["kind"]) == "tower":
		var tower := TOWER_SCENE.instantiate() as Tower
		tower.tier = int(data["tier"])
		structure = tower
	else:
		structure = NEXUS_SCENE.instantiate() as Nexus
	structure.name = "S%d" % int(data["id"])
	structure.net_id = int(data["id"])
	structure.team = int(data["team"])
	structure.position = data["pos"]
	structure.net_position = data["pos"]
	return _guarded(structure)


func _spawn_projectile(data: Dictionary) -> Node:
	replay.note(&"_spawn_projectile", [data])
	var projectile := Projectile.new()
	projectile.setup(data)
	projectile.name = "P%d" % projectile.net_id
	return _fleeting(projectile, data)


func _spawn_effect(data: Dictionary) -> Node:
	replay.note(&"_spawn_effect", [data])
	var node: Node3D
	if String(data.get("effect", "area")) == "beam":
		var beam := BeamEffect.new()
		beam.setup(data)
		node = beam
	elif String(data["effect"]) == "hunt":
		var hunt := HuntEffect.new()
		hunt.setup(data)
		node = hunt
	elif String(data["effect"]) == "flyover":
		var flight := FlyoverEffect.new()
		flight.setup(data)
		node = flight
	else:
		var area := AreaEffect.new()
		area.setup(data)
		node = area
	node.name = "E%d" % int(data["id"])
	return _fleeting(node, data)


func _spawn_monster(data: Dictionary) -> Node:
	var monster := JUNGLE_SCENE.instantiate() as JungleMonster
	monster.name = "J%d" % int(data["id"])
	monster.net_id = int(data["id"])
	monster.monster_type = int(data["type"]) as JungleMonster.MonsterType
	monster.position = data["pos"]
	monster.net_position = data["pos"]
	return _guarded(monster)


func _spawn_relic(data: Dictionary) -> Node:
	var relic := HEALTH_RELIC_SCENE.instantiate() as HealthRelic
	relic.name = "R%d" % int(data["id"])
	relic.net_id = int(data["id"])
	relic.position = data["pos"]
	relics.append(relic)
	return _guarded(relic)


# --- Server spawning API ---------------------------------------------------------------------------

func _alloc_id() -> int:
	_next_net_id += 1
	return _next_net_id


func spawn_projectile(params: Dictionary) -> Projectile:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return null
	var data: Dictionary = params.duplicate()
	data["id"] = _alloc_id()
	return projectile_spawner.spawn(data) as Projectile


func spawn_area_effect(params: Dictionary) -> AreaEffect:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return null
	var data: Dictionary = params.duplicate()
	data["id"] = _alloc_id()
	data["effect"] = "area"
	return effect_spawner.spawn(data) as AreaEffect


func spawn_beam(params: Dictionary) -> BeamEffect:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return null
	var data: Dictionary = params.duplicate()
	data["id"] = _alloc_id()
	data["effect"] = "beam"
	return effect_spawner.spawn(data) as BeamEffect


func spawn_hunt(params: Dictionary) -> HuntEffect:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return null
	var data: Dictionary = params.duplicate()
	data["id"] = _alloc_id()
	data["effect"] = "hunt"
	return effect_spawner.spawn(data) as HuntEffect


func spawn_flyover(params: Dictionary) -> FlyoverEffect:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return null
	var data: Dictionary = params.duplicate()
	data["id"] = _alloc_id()
	data["effect"] = "flyover"
	return effect_spawner.spawn(data) as FlyoverEffect


## Something only the host could find out has happened to an effect that lives longer than a moment.
func tell_effect(effect: Node3D, what: StringName, value: int = 0) -> void:
	if multiplayer.is_server():
		_rpc_effect.rpc(int(effect.get("net_id")), what, value)


func spawn_minion(minion_type: int, team: int, lane: float = randf_range(-3.0, 3.0), at: Vector3 = Vector3.INF) -> Minion:
	if at == Vector3.INF:
		at = Arena.minion_spawn_position(team) + Vector3(randf_range(-0.3, 0.3), 0.0, lane)
	var minion := minion_spawner.spawn({"id": _alloc_id(), "type": minion_type, "team": team, "wave": _wave_number, "pos": at}) as Minion
	if minion:
		minion.lane_offset = lane
		minion.lane_waypoints = Arena.lane_waypoints(team)
	return minion


## A fallen minion stands up again on the other side. Not in the middle of the physics step in which it fell.
func raise_minion(minion_type: int, team: int, at: Vector3) -> void:
	play_fx("raise", at, {"color": GameConst.team_flag(team)})
	get_tree().create_timer(0.7, false).timeout.connect(func() -> void:
		if phase == Phase.PLAYING:
			spawn_minion(minion_type, team, clampf(at.z, -3.0, 3.0), at))


# --- Match flow (server) ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server():
		if phase == Phase.PLAYING:
			game_time += delta
		return
	match phase:
		Phase.LOADING:
			_load_elapsed += delta
			if arena.nav_ready and (_all_peers_loaded() or _load_elapsed > LOAD_TIMEOUT):
				_begin_match()
		Phase.PLAYING:
			game_time += delta
			_run_rules(delta)
		Phase.ENDED:
			_end_elapsed += delta
			if _end_elapsed > GameConst.END_SCREEN_AUTO_RETURN and NetworkManager.is_online_host():
				_end_elapsed = -INF
				NetworkManager.return_to_lobby()


func _all_peers_loaded() -> bool:
	for id: int in NetworkManager.players:
		var info: Dictionary = NetworkManager.players[id]
		if not bool(info["bot"]) and not NetworkManager.loaded_peers.has(id):
			return false
	return true


func _begin_match() -> void:
	for id: int in NetworkManager.players.keys():
		var info: Dictionary = NetworkManager.players[id]
		if not bool(info["bot"]) and not NetworkManager.loaded_peers.has(id):
			push_warning("Peer %d did not load in time, converting to bot." % id)
			info["bot"] = true
	for structure: Dictionary in Arena.structure_layout():
		structure_spawner.spawn({
			"id": _alloc_id(), "kind": structure["kind"], "team": structure["team"],
			"tier": structure["tier"], "pos": structure["pos"],
		})
	var team_slots: Dictionary = {GameConst.TEAM_BLUE: 0, GameConst.TEAM_RED: 0}
	for id: int in NetworkManager.players:
		var info: Dictionary = NetworkManager.players[id]
		var team: int = int(info["team"])
		var slot: int = team_slots.get(team, 0)
		team_slots[team] = slot + 1
		var angle: float = TAU * float(slot) / 5.0
		var offset := Vector3(cos(angle), 0.0, sin(angle)) * (2.2 if slot > 0 else 0.0)
		info["hero"] = _alloc_id()
		champion_spawner.spawn({
			"id": info["hero"], "team": team, "champion": String(info["champion"]), "name": String(info["name"]),
			"owner": 0 if bool(info["bot"]) else id, "bot": bool(info["bot"]),
			"spells": SpellDB.checked(info.get("spells", SpellDB.DEFAULT)), "look": SkinDB.checked(String(info["champion"]), int(info.get("look", 0))),
			"mastery": int(info.get("mastery", 0)),
			"pos": Arena.fountain_position(team) + offset,
		})

	# Spawn ARAM Health Relics along the bridge
	for r_pos: Vector3 in Arena.relic_positions():
		relic_spawner.spawn({
			"id": _alloc_id(), "pos": r_pos,
		})

	for champion: Champion in champions:
		pilons.hand_out(champion, Pilons.SNACKS)

	_augment_tiers.clear()
	_next_wave_time = GameConst.FIRST_WAVE_TIME_MAYHEM if has_augments() else GameConst.FIRST_WAVE_TIME
	phase = Phase.PLAYING
	game_time = 0.0
	_rpc_phase.rpc(Phase.PLAYING, 0.0)
	announce("Welcome to the Mammoth Bridge", Color(1.0, 0.9, 0.6), true)
	_rpc_sound.rpc("horn", Vector3.INF)


## How fast the match runs: 1, or more in a stampede.
func rush() -> float:
	return GameConst.RUSH if NetworkManager.match_mode == "stampede" else 1.0


## The clock by which the walls give in. The first minutes stay protected in every mode.
func siege_clock() -> float:
	var time: float = game_time * (GameConst.RUSH_SIEGE if rush() > 1.0 else 1.0)
	return time + GameConst.EARLY_SIEGE * smoothstep(300.0, 600.0, time) if NetworkManager.match_mode == "aram" else time


## What is left of the damage that a tower or the Nexus takes at this time of the match.
func siege_factor() -> float:
	return GameConst.siege_factor(siege_clock()) * (GameConst.RUSH_WALLS if rush() > 1.0 else 1.0)


func has_augments() -> bool:
	return NetworkManager.match_mode != "aram"


## Everybody gets cards of the same tier in the same round.
func augment_tier(round_index: int) -> int:
	while _augment_tiers.size() <= round_index:
		_augment_tiers.append(AugmentDB.draw_tier(_augment_tiers.size()))
	return _augment_tiers[round_index]


## On every screen, also on those of the guests.
func _let_it_snow() -> void:
	if not Fx.is_headless():
		$World.add_child(SNOW_SCENE.instantiate())


func _settle_crowd() -> void:
	var units: Array[Entity] = []
	for champion: Champion in champions:
		if champion.is_solid() and not champion.is_dashing():
			units.append(champion)
		else:
			champion.push = Vector3.ZERO
	for minion: Minion in minions:
		if not minion.dead:
			units.append(minion)
	Crowd.settle(units)


func _run_rules(delta: float) -> void:
	_settle_crowd()
	if game_time >= _next_wave_time:
		_wave_number += 1
		_next_wave_time += GameConst.WAVE_INTERVAL / rush()
		_queue_wave()
		if siege_clock() >= GameConst.CRACK_TIME:
			_crack_towers()
		if _wave_number == 1:
			announce("Minions have spawned!", Color(0.85, 0.9, 1.0), false, "minions")
	_process_spawn_queue()
	for champion: Champion in champions:
		if champion.dead and champion.brain:
			champion.brain.choose_card(game_time)
		if champion.dead and game_time >= champion.respawn_at:
			champion.respawn()
	for minion: Minion in minions:
		if minion.dead and game_time - minion.death_time > 1.4 and not minion.is_queued_for_deletion():
			minion.queue_free()
	_fountain_timer -= delta
	if _fountain_timer <= 0.0:
		_fountain_timer = 0.25
		_process_fountains(0.25)
	# ARAM Ambient XP aura
	_ambient_xp_timer -= delta
	if _ambient_xp_timer <= 0.0:
		_ambient_xp_timer = 1.0
		for champion: Champion in champions:
			if not champion.dead:
				champion.add_xp(GameConst.PASSIVE_XP_PER_SEC * rush())
	if game_time >= float(_lead_log.size()) * LEAD_STEP:
		_lead_log.append(_gold_lead())
	_clock_timer -= delta
	if _clock_timer <= 0.0:
		_clock_timer = 0.5
		_rpc_clock.rpc(game_time)


func _crack_towers() -> void:
	if not _is_cracking:
		_is_cracking = true
		announce("The cold is cracking the towers!", Color(0.65, 0.9, 1.0), true, "cold")
	for structure: Entity in structures.duplicate():
		if structure is Tower and not structure.dead and structure.is_vulnerable():
			play_fx("impact", structure.global_position + Vector3(0.0, 1.5, 0.0), {"color": Color(0.6, 0.9, 1.0), "radius": 3.5})
			(structure as Tower).crack()


static func has_war_elephant(wave: int) -> bool:
	if wave >= GameConst.ELEPHANT_ALWAYS_WAVE:
		return true
	if wave >= GameConst.ELEPHANT_OFTEN_WAVE:
		return wave % 2 == 1
	return wave >= GameConst.ELEPHANT_FIRST_WAVE and wave % 3 == 0


func _queue_wave() -> void:
	var led: bool = has_war_elephant(_wave_number)
	if led and _wave_number == GameConst.ELEPHANT_FIRST_WAVE:
		announce("The war elephants join the battle!", Color(1.0, 0.85, 0.55), true, "elephants")
		_rpc_sound.rpc("elephant_call", Vector3.INF)
	elif _wave_number == GameConst.ELEPHANT_ALWAYS_WAVE:
		announce("Every wave is led by a war elephant now!", Color(1.0, 0.7, 0.4), true)
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var t: float = game_time
		if led:
			_spawn_queue.append({"time": t, "type": Minion.MinionType.SIEGE, "team": team, "lane": 0.0})
			t += 0.65
		# The melee row walks in front and the casters behind it, side by side across the bridge.
		for i: int in range(GameConst.WAVE_MELEE_COUNT):
			_spawn_queue.append({"time": t, "type": Minion.MinionType.MELEE, "team": team, "lane": _lane_of(i, GameConst.WAVE_MELEE_COUNT, 2.6)})
		for i: int in range(GameConst.WAVE_CASTER_COUNT):
			_spawn_queue.append({"time": t + GameConst.WAVE_ROW_DELAY, "type": Minion.MinionType.CASTER, "team": team,
					"lane": _lane_of(i, GameConst.WAVE_CASTER_COUNT, 3.3)})
	_spawn_queue.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["time"] < y["time"])


static func _lane_of(index: int, count: int, step: float) -> float:
	return (float(index) - float(count - 1) * 0.5) * step + randf_range(-0.35, 0.35)


func _process_spawn_queue() -> void:
	while not _spawn_queue.is_empty() and float(_spawn_queue[0]["time"]) <= game_time:
		var entry: Dictionary = _spawn_queue.pop_front()
		spawn_minion(int(entry["type"]), int(entry["team"]), float(entry["lane"]))


func _process_fountains(step: float) -> void:
	for champion: Champion in champions:
		if champion.dead:
			continue
		if is_in_fountain(champion) and GameConst.FOUNTAIN_HEAL_FRACTION > 0.0:
			champion.heal(champion.max_health * GameConst.FOUNTAIN_HEAL_FRACTION * step)
			champion.mana = minf(champion.max_mana, champion.mana + champion.max_mana * GameConst.FOUNTAIN_HEAL_FRACTION * step)
		var enemy_fountain: Vector3 = Arena.fountain_position(GameConst.enemy_team(champion.team))
		if champion.planar_distance_to_point(enemy_fountain) <= GameConst.FOUNTAIN_RADIUS + 1.0:
			champion.take_damage(GameConst.FOUNTAIN_ENEMY_DPS * step, GameConst.DamageType.TRUE, null)
			play_fx("hit", champion.global_position + Vector3(0.0, champion.bar_height * 0.5, 0.0), {"color": GameConst.team_flag(GameConst.enemy_team(champion.team))})


func is_in_fountain(champion: Champion) -> bool:
	return champion.planar_distance_to_point(Arena.fountain_position(champion.team)) <= GameConst.FOUNTAIN_RADIUS


func fountain_position(team: int) -> Vector3:
	return Arena.fountain_position(team)


func get_nearest_active_relic(pos: Vector3) -> HealthRelic:
	var best: HealthRelic = null
	var best_d: float = INF
	for r: HealthRelic in relics:
		if is_instance_valid(r) and r.is_active:
			var d: float = Vector2(pos.x - r.global_position.x, pos.z - r.global_position.z).length()
			if d < best_d:
				best_d = d
				best = r
	return best


func is_structure_vulnerable(structure: Entity) -> bool:
	if structure is Tower:
		var tier: int = (structure as Tower).tier
		return tier <= 1 or _tower_destroyed(structure.team, tier - 1)
	if structure is Nexus:
		return _tower_destroyed(structure.team, 2)
	return true


func _tower_destroyed(team: int, tier: int) -> bool:
	for structure: Entity in structures:
		if structure is Tower and structure.team == team and (structure as Tower).tier == tier:
			return structure.dead
	return true


# --- Combat events (server) ---------------------------------------------------------------------------

func on_damage_dealt(source: Entity, target: Entity, amount: float, damage_type: int, is_ability: bool) -> void:
	if amount >= 1.0:
		var pos: Vector3 = target.global_position + Vector3(0.0, target.bar_height + 0.2, 0.0)
		var text: String = str(roundi(amount))
		var source_owner: int = (source as Champion).owner_peer_id if source is Champion else 0
		if source_owner != 0:
			if (source as Champion).critting:
				_send_float_text(source_owner, pos, text + "!", Color(1.0, 0.66, 0.16), 60)
			else:
				_send_float_text(source_owner, pos, text, GameConst.damage_type_color(damage_type), 46 if is_ability else 38)
		if target is Champion and (target as Champion).owner_peer_id != 0 and (target as Champion).owner_peer_id != source_owner:
			_send_float_text((target as Champion).owner_peer_id, pos, "-" + text, Color(1.0, 0.32, 0.3), 40)
	if target is Champion:
		(target as Champion).damage_taken += amount
		(target as Champion).note_blow(source, target.last_cause, damage_type, amount - target.overkill, game_time)
	if source is Champion and target.is_structure():
		(source as Champion).did("siege", amount)
	if source is Champion and target is Champion:
		var hero := source as Champion
		hero.damage_dealt += amount
		hero.dealt_by[target.last_cause] = float(hero.dealt_by.get(target.last_cause, 0.0)) + amount
		for structure: Entity in structures:
			if structure is Tower and structure.team == target.team:
				(structure as Tower).notify_champion_attacked(source, target, game_time)
		for minion: Minion in minions:
			if minion.team == target.team and not minion.dead and minion.planar_distance_to_point(target.global_position) < 9.0:
				minion.call_for_help(source, game_time)


func on_healed(target: Entity, amount: float) -> void:
	if amount >= 1.0 and target is Champion:
		var peer_id: int = (target as Champion).owner_peer_id
		if peer_id != 0:
			var pos: Vector3 = target.global_position + Vector3(0.0, target.bar_height + 0.2, 0.0)
			_send_float_text(peer_id, pos, "+%d" % roundi(amount), Color(0.25, 1.0, 0.45), 36)


func on_ability_cast(champion: Champion, slot: int) -> void:
	var ability: AbilityData = champion.get_ability(slot)
	if ability:
		_rpc_ability_cast.rpc(champion.net_id, slot, champion.global_position)


func on_entity_killed(victim: Entity, killer: Entity) -> void:
	play_fx("death", victim.global_position, {"color": GameConst.team_flag(victim.team), "champion": victim is Champion,
			"who": victim.sound_name()})
	if victim is Minion:
		_on_minion_killed(victim as Minion, killer)
	elif victim is Champion:
		_on_champion_killed(victim as Champion, killer)
	elif victim is Tower:
		_on_tower_destroyed(victim as Tower, killer)
	elif victim is Nexus:
		_on_nexus_destroyed(victim as Nexus)


func _on_minion_killed(minion: Minion, killer: Entity) -> void:
	var killer_champion := killer as Champion
	if killer_champion:
		killer_champion.add_gold(minion.gold_value)
		killer_champion.creep_score += 1
		if killer_champion.owner_peer_id != 0:
			_send_float_text(killer_champion.owner_peer_id, minion.global_position + Vector3(0.0, 2.2, 0.0),
					"+%dg" % minion.gold_value, GameConst.COLOR_GOLD, 36)
			_send_sound(killer_champion.owner_peer_id, "gold", minion.global_position)
	for champion: Champion in champions:
		if champion.team != minion.team and not champion.dead and champion.planar_distance_to_point(minion.global_position) <= GameConst.XP_SHARE_RADIUS:
			for perk: Perk in champion.perks:
				perk.on_minion_death(champion, minion, champion == killer_champion)
	_grant_shared_xp(minion.team, minion.global_position, minion.xp_value)


func _grant_shared_xp(victim_team: int, pos: Vector3, amount: float) -> void:
	var receivers: Array[Champion] = []
	for champion: Champion in champions:
		if champion.team != victim_team and not champion.dead \
				and champion.planar_distance_to_point(pos) <= GameConst.XP_SHARE_RADIUS:
			receivers.append(champion)
	if receivers.is_empty():
		return
	var share: float = amount if receivers.size() == 1 else amount * 1.3 / float(receivers.size())
	for champion: Champion in receivers:
		champion.add_xp(share)


func _on_champion_killed(victim: Champion, killer: Entity) -> void:
	var killer_champion := killer as Champion
	if killer_champion == null or killer_champion.team == victim.team:
		killer_champion = _most_recent_damager(victim)
	var assisters: Array[Champion] = []
	for id: int in victim.damage_log:
		if game_time - float(victim.damage_log[id]) > GameConst.ASSIST_WINDOW:
			continue
		var champion := get_entity(id) as Champion
		if champion and champion != killer_champion and champion.team != victim.team:
			assisters.append(champion)
	victim.damage_log.clear()
	victim.record("life", game_time - float(victim.deeds.get("fell_at", 0.0)))
	victim.deeds["fell_at"] = game_time
	_tell_fall(victim, killer_champion)

	var kill_xp: float = GameConst.CHAMPION_KILL_XP_BASE + GameConst.CHAMPION_KILL_XP_PER_LEVEL * float(victim.level)
	if killer_champion:
		killer_champion.kills += 1
		var gold: int = victim.fell_worth
		killer_champion.fall_streak = 0
		if not _first_blood_taken:
			_first_blood_taken = true
			gold += GameConst.FIRST_BLOOD_BONUS
			announce("First Blood!", Color(1.0, 0.35, 0.3), true, "first_blood")
		killer_champion.add_gold(gold)
		killer_champion.add_xp(kill_xp * GameConst.catch_up(killer_champion.level, victim.level))
		if killer_champion.owner_peer_id != 0:
			_send_float_text(killer_champion.owner_peer_id, victim.global_position + Vector3(0.0, victim.bar_height + 0.3, 0.0),
					"+%dg" % gold, GameConst.COLOR_GOLD, 48)
		if not _announce_streak(killer_champion):
			if _is_wiped_out(victim.team):
				_rpc_moment.rpc("ace", killer_champion.net_id)
			elif victim.fell_streak >= GameConst.BOUNTY_FROM_STREAK:
				announce("%s ended the streak of %s:  +%d gold" % [killer_champion.player_name, victim.player_name, gold], GameConst.COLOR_GOLD, true, "shutdown")
		_judge(killer_champion, victim, assisters.is_empty())
		_settle_score(killer_champion, victim)
	if not assisters.is_empty():
		var assist_gold: int = int(float(GameConst.ASSIST_GOLD_POOL) / float(assisters.size()))
		for champion: Champion in assisters:
			champion.assists += 1
			champion.add_gold(assist_gold)
			champion.add_xp(kill_xp * 0.4 * GameConst.catch_up(champion.level, victim.level))
			champion.fall_streak = maxi(0, champion.fall_streak - 1)
	if killer_champion and killer_champion.is_bot and randf() < 0.3:
		show_sticker(killer_champion, StickerDB.IDS.find([&"laugh", &"cool", &"well_played"].pick_random()))
	for champion: Champion in (assisters if killer_champion == null else assisters + ([killer_champion] as Array[Champion])):
		for perk: Perk in champion.perks:
			perk.on_takedown(champion, victim, champion == killer_champion)
	var killer_name: String = killer_champion.player_name if killer_champion else (killer.get_display_name() if killer else "Fountain")
	var entry: Dictionary = {
		"killer": killer_name,
		"killer_team": killer_champion.team if killer_champion else (killer.team if killer else GameConst.enemy_team(victim.team)),
		"killer_champion": killer_champion.champion_id if killer_champion else "",
		"victim": victim.player_name,
		"victim_team": victim.team,
		"victim_champion": victim.champion_id,
		"assists": assisters.size(),
		"cause": String(victim.last_cause),
		"killer_id": killer_champion.net_id if killer_champion else 0,
		"victim_id": victim.net_id,
	}
	_rpc_kill_feed.rpc(entry)


## Server: was this kill the best moment of the match so far?
func _judge(star: Champion, victim: Champion, alone: bool) -> void:
	if star.multi_kill_count <= 1:
		_row_from[star.net_id] = game_time
	var row: int = clampi(star.multi_kill_count, 1, 5)
	var narrow: bool = not star.dead and star.health < star.max_health * 0.2
	var ended: bool = victim.fell_streak >= GameConst.BOUNTY_FROM_STREAK
	var revenge: bool = int((_grudges.get(star.net_id, {}) as Dictionary).get(victim.net_id, 0)) >= GameConst.NEMESIS_FROM
	var ace: bool = _is_wiped_out(victim.team)
	var worth: float = Replay.worth(row, narrow, ended, revenge, ace, alone)
	if worth < _best_worth:
		return
	_best_worth = worth
	var words := PackedStringArray()
	if row > 1:
		words.append(["DOUBLE KILL", "TRIPLE KILL", "QUADRA KILL", "PENTA KILL"][row - 2])
	if ace:
		words.append("ACE")
	if narrow:
		words.append("%d%% HEALTH LEFT" % maxi(1, roundi(100.0 * star.health / star.max_health)))
	if revenge:
		words.append("REVENGE")
	if ended:
		words.append("STREAK ENDED")
	if words.is_empty():
		words.append("SOLO KILL" if alone else "KILL")
	_rpc_highlight.rpc(star.net_id, "  +  ".join(words.slice(0, 3)), game_time - float(_row_from.get(star.net_id, game_time)))


## Whoever falls to the same hero again and again without an answer has a nemesis. Getting even is worth gold.
func _settle_score(killer: Champion, victim: Champion) -> void:
	var owed: Dictionary = _grudges.get_or_add(killer.net_id, {})
	if int(owed.get(victim.net_id, 0)) >= GameConst.NEMESIS_FROM:
		killer.did("revenges")
		killer.add_gold(GameConst.REVENGE_GOLD)
		announce("REVENGE!  %s gets even with %s:  +%d gold" % [killer.player_name, victim.player_name, GameConst.REVENGE_GOLD], GameConst.COLOR_GOLD, true, "revenge")
		_rpc_rivals.rpc(victim.net_id, killer.net_id, false)
	owed.erase(victim.net_id)
	var row: Dictionary = _grudges.get_or_add(victim.net_id, {})
	row[killer.net_id] = int(row.get(killer.net_id, 0)) + 1
	if int(row[killer.net_id]) == GameConst.NEMESIS_FROM:
		killer.did("nemesis")
		announce("%s is now the nemesis of %s" % [killer.player_name, victim.player_name], Color(1.0, 0.30, 0.26), true, "nemesis")
		_rpc_rivals.rpc(killer.net_id, victim.net_id, true)


@rpc("authority", "call_local", "reliable")
func _rpc_rivals(hunter: int, prey: int, on: bool) -> void:
	var list: Array = rivals.get_or_add(prey, [])
	list.erase(hunter)
	if on:
		list.append(hunter)


## Whether this hero is the nemesis of the player at this computer.
func is_nemesis(champion: Champion) -> bool:
	return local_champion != null and (rivals.get(local_champion.net_id, []) as Array).has(champion.net_id)


## Tells a player what brought the hero down.
func _tell_fall(victim: Champion, killer: Champion) -> void:
	var rows: Dictionary = {}
	for blow: Dictionary in victim.fight_log:
		var by: int = blow["by"]
		if not rows.has(by):
			rows[by] = []
		(rows[by] as Array).append([String(blow["cause"]), int(blow["type"]), snappedf(blow["amount"], 0.1)])
	victim.fight_log.clear()
	if victim.owner_peer_id == 0:
		return
	var list: Array = []
	for by: int in rows:
		list.append([by, rows[by]])
	var killer_id: int = killer.net_id if killer else (int(list[-1][0]) if not list.is_empty() else 0)
	if victim.owner_peer_id == multiplayer.get_unique_id():
		_rpc_fell(killer_id, list)
	else:
		_rpc_fell.rpc_id(victim.owner_peer_id, killer_id, list)


@rpc("authority", "call_remote", "reliable")
func _rpc_fell(killer: int, rows: Array) -> void:
	fell.emit(killer, rows)


func _most_recent_damager(victim: Champion) -> Champion:
	var best: Champion = null
	var best_time: float = -INF
	for id: int in victim.damage_log:
		var t: float = float(victim.damage_log[id])
		if game_time - t <= GameConst.ASSIST_WINDOW and t > best_time:
			var champion := get_entity(id) as Champion
			if champion and champion.team != victim.team:
				best = champion
				best_time = t
	return best


func _is_wiped_out(team: int) -> bool:
	var fallen: int = 0
	for champion: Champion in champions:
		if champion.team == team:
			if not champion.dead:
				return false
			fallen += 1
	return fallen > 1


## Returns true when the kill was one of the big moments.
func _announce_streak(champion: Champion) -> bool:
	champion.kill_streak += 1
	if game_time - champion.last_kill_time <= 10.0:
		champion.multi_kill_count += 1
	else:
		champion.multi_kill_count = 1
	champion.last_kill_time = game_time
	champion.record("multi", champion.multi_kill_count)
	champion.record("run", champion.kill_streak)
	var color: Color = GameConst.team_flag(champion.team).lightened(0.3)
	match champion.multi_kill_count:
		2:
			announce("%s: Double Kill!" % champion.player_name, color, true, "double")
			return false
		3, 4, 5:
			_rpc_moment.rpc(["triple", "quadra", "penta"][champion.multi_kill_count - 3], champion.net_id)
			return true
	match champion.kill_streak:
		3:
			announce("%s is on a killing spree!" % champion.player_name, color, false, "spree")
		5:
			announce("%s is unstoppable!" % champion.player_name, color, false, "unstoppable")
		7:
			announce("%s is legendary!" % champion.player_name, color, true, "legendary")
	return false


func _on_tower_destroyed(tower: Tower, killer: Entity) -> void:
	_tower_log.append([roundi(game_time), tower.team])
	for champion: Champion in champions:
		if champion.team != tower.team:
			champion.add_gold(GameConst.TOWER_TEAM_GOLD)
			for perk: Perk in champion.perks:
				perk.on_tower(champion)
	play_fx("explosion", tower.global_position, {"color": GameConst.team_flag(tower.team), "radius": 5.0, "who": "tower"})
	_rpc_structure_destroyed.rpc(tower.team, "tower")
	if killer is Champion:
		(killer as Champion).did("towers")
	var killer_champion := killer as Champion
	_rpc_kill_feed.rpc({
		"killer": killer_champion.player_name if killer_champion else "Minions",
		"killer_team": GameConst.enemy_team(tower.team),
		"killer_champion": killer_champion.champion_id if killer_champion else "",
		"victim": tower.get_display_name(),
		"victim_team": tower.team,
		"victim_champion": "",
		"assists": 0,
	})


func _on_nexus_destroyed(nexus: Nexus) -> void:
	play_fx("collapse", nexus.global_position, {"color": GameConst.team_flag(nexus.team), "radius": 9.0})
	end_match(GameConst.enemy_team(nexus.team))


func end_match(winner: int, gave_up: bool = false) -> void:
	if phase == Phase.ENDED or not multiplayer.is_server():
		return
	phase = Phase.ENDED
	winner_team = winner
	_end_elapsed = 0.0
	_spawn_queue.clear()
	var best: Champion = _pick_mvp(winner)
	_rpc_match_over.rpc(winner, game_time, best.net_id if best else 0, _make_report().merged({"gave_up": gave_up}))


## How much more gold blue has earned than red.
func _gold_lead() -> int:
	var lead: int = 0
	for champion: Champion in champions:
		lead += champion.gold_earned if champion.team == GameConst.TEAM_BLUE else -champion.gold_earned
	return lead


func _make_report() -> Dictionary:
	_lead_log.append(_gold_lead())
	var heroes: Dictionary = {}
	for champion: Champion in champions:
		heroes[champion.net_id] = [roundi(champion.damage_dealt), roundi(champion.damage_taken), roundi(champion.healing_done), champion.gold_earned]
	var rows: Dictionary = {}
	var deeds: Dictionary = {}
	for champion: Champion in champions:
		champion.record("life", game_time - float(champion.deeds.get("fell_at", 0.0)))
		rows[champion.net_id] = champion.deeds.merged({"damage": champion.damage_dealt, "taken": champion.damage_taken, "healed": champion.healing_done,
				"assists": champion.assists, "kills": champion.kills, "creeps": champion.creep_score, "gold": champion.gold_earned})
		deeds[champion.net_id] = champion.deeds
	return {"heroes": heroes, "lead": _lead_log, "step": LEAD_STEP, "towers": _tower_log, "deeds": deeds, "awards": AwardDB.hand_out(rows)}


## Who did the most. Winners get a small head start, and the first one in the list wins a tie.
func _pick_mvp(winner: int) -> Champion:
	var best: Champion = null
	var best_score: float = -INF
	for champion: Champion in champions:
		var score: float = champion.kills * 3.0 + champion.assists * 1.5 - champion.deaths * 1.2
		score += 2.0 if champion.team == winner else 0.0
		if score > best_score:
			best = champion
			best_score = score
	return best


## Frees every networked entity so despawns replicate before the scene changes.
func cleanup_networked_entities() -> void:
	if not multiplayer.is_server():
		return
	for container: Node in [$World/Projectiles, $World/Effects, $World/Minions, $World/Champions, $World/Structures, $World/Monsters, $World/Relics]:
		for child: Node in container.get_children():
			child.queue_free()


# --- Queries ----------------------------------------------------------------------------------------

func find_enemies_in_radius(team: int, point: Vector3, search_radius: float, include_structures: bool = false) -> Array[Entity]:
	var result: Array[Entity] = []
	for entity: Entity in entities.values():
		if entity.team == team or not entity.can_be_hit_by(team):
			continue
		if entity.is_structure() and not include_structures:
			continue
		if entity.planar_distance_to_point(point) <= search_radius + entity.radius:
			result.append(entity)
	return result


func find_enemies_on_segment(team: int, from: Vector3, to: Vector3, half_width: float) -> Array[Entity]:
	var result: Array[Entity] = []
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for entity: Entity in entities.values():
		if entity.team == team or entity.is_structure() or not entity.can_be_hit_by(team):
			continue
		var p := Vector2(entity.global_position.x, entity.global_position.z)
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(p, a, b)
		if closest.distance_to(p) <= half_width + entity.radius:
			result.append(entity)
	return result


## A hero in the bushes is seen by the enemy team as long as one of its heroes stands in the same bushes.
func has_eyes_in_brush(team: int, brush: int) -> bool:
	return champions.any(func(champion: Champion) -> bool:
		return champion.team == team and not champion.dead and champion.current_brush_idx == brush)


func clamp_to_map(point: Vector3) -> Vector3:
	if not point.is_finite():
		return Vector3.ZERO
	return Arena.clamp_to_bounds(point)


## Whether one can walk from here to there in a straight line, without a tower or an edge in between.
func is_way_clear(from: Vector3, to: Vector3) -> bool:
	var map: RID = get_world_3d().navigation_map
	var steps: int = ceili(from.distance_to(to) / 0.7)
	for i: int in range(1, steps + 1):
		var point: Vector3 = from.lerp(to, float(i) / float(steps))
		var ground: Vector3 = NavigationServer3D.map_get_closest_point(map, point)
		if Vector2(ground.x - point.x, ground.z - point.z).length_squared() > 0.01:
			return false
	return true


func clamp_to_navmesh(point: Vector3) -> Vector3:
	var map: RID = get_world_3d().navigation_map
	var closest: Vector3 = NavigationServer3D.map_get_closest_point(map, clamp_to_map(point))
	closest.y = 0.0
	return closest


# --- Commands (client -> server) ----------------------------------------------------------------------

func _commanding_champion() -> Champion:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return null
	var sender: int = multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = multiplayer.get_unique_id()
	# Token bucket rate limiting against command spam.
	var now: float = Time.get_ticks_msec() / 1000.0
	var bucket: Array = _command_budget.get(sender, [COMMAND_BURST, now])
	var tokens: float = minf(COMMAND_BURST, float(bucket[0]) + (now - float(bucket[1])) * COMMANDS_PER_SECOND)
	if tokens < 1.0:
		_command_budget[sender] = [tokens, now]
		return null
	_command_budget[sender] = [tokens - 1.0, now]
	for champion: Champion in champions:
		if champion.owner_peer_id == sender and not champion.is_bot:
			return champion
	return null


@rpc("any_peer", "call_local", "reliable")
func cmd_move(point: Vector3) -> void:
	var champion: Champion = _commanding_champion()
	if champion and point.is_finite():
		champion.order_move(point)


@rpc("any_peer", "call_local", "reliable")
func cmd_attack(target_id: int, at: Vector3 = Vector3.INF) -> void:
	var champion: Champion = _commanding_champion()
	if champion == null:
		return
	var target: Entity = get_entity(target_id)
	if at.is_finite() and (target == null or not target.is_targetable_by(champion.team)):
		champion.order_attack_move(at)  # He has fallen or hidden while the order was on its way.
	else:
		champion.order_attack(target)


@rpc("any_peer", "call_local", "reliable")
func cmd_attack_move(point: Vector3, wanted: int = -1) -> void:
	var champion: Champion = _commanding_champion()
	if champion and point.is_finite():
		champion.order_attack_move(point, wanted)


@rpc("any_peer", "call_local", "reliable")
func cmd_stop() -> void:
	var champion: Champion = _commanding_champion()
	if champion:
		champion.order_stop()


@rpc("any_peer", "call_local", "reliable")
func cmd_taunt() -> void:
	var champion: Champion = _commanding_champion()
	if champion and not champion.dead and game_time > champion.next_taunt_time:
		champion.next_taunt_time = game_time + 3.0
		champion.order_stop()
		_rpc_taunt.rpc(champion.net_id)


@rpc("authority", "call_local", "reliable")
func _rpc_taunt(champion_id: int) -> void:
	var champion := get_entity(champion_id) as Champion
	if champion:
		champion.taunt()
		if champion.mastery > 0:
			champion.crest_since = Time.get_ticks_msec() / 1000.0
		Voices.say(String(champion.data.id), "taunt", champion.team)


@rpc("any_peer", "call_local", "reliable")
func cmd_sticker(index: int) -> void:
	var champion: Champion = _commanding_champion()
	if champion:
		show_sticker(champion, index)
		_answer_sticker(champion, index)


## Server: a sticker over the head of a hero, for everybody who sees the hero.
func show_sticker(champion: Champion, index: int) -> void:
	if index < 0 or index >= StickerDB.IDS.size() or game_time < champion.next_sticker_time:
		return
	champion.next_sticker_time = game_time + StickerDB.PAUSE
	_rpc_sticker.rpc(champion.net_id, index)


## A bot nearby likes to answer.
func _answer_sticker(champion: Champion, index: int) -> void:
	if index < 0 or index >= StickerDB.IDS.size():
		return
	for friend: Champion in champions:
		if friend.is_bot and friend.team == champion.team and not friend.dead and friend.planar_distance_to_point(champion.global_position) < 16.0 and randf() < 0.5:
			await get_tree().create_timer(randf_range(0.6, 1.4)).timeout
			if is_instance_valid(friend) and is_playing():
				show_sticker(friend, StickerDB.answer(index))
			return


@rpc("authority", "call_local", "reliable")
func _rpc_sticker(champion_id: int, index: int) -> void:
	var champion := get_entity(champion_id) as Champion
	if champion == null or index < 0 or index >= StickerDB.IDS.size():
		return
	champion.sticker = index
	champion.sticker_since = Time.get_ticks_msec() / 1000.0
	if sight.shows(champion):
		Sfx.play_at("sticker_%s" % StickerDB.IDS[index], champion.display_position(), -6.0)


@rpc("any_peer", "call_local", "reliable")
func cmd_cast(slot: int, point: Vector3, target_id: int) -> void:
	var champion: Champion = _commanding_champion()
	if champion == null or not point.is_finite():
		return
	var error: String = champion.try_cast(slot, point, target_id)
	if error != "":
		_notify_command_failed(champion.owner_peer_id, slot, error)


@rpc("any_peer", "call_local", "reliable")
func cmd_level_ability(slot: int) -> void:
	var champion: Champion = _commanding_champion()
	if champion and champion.level_ability(slot):
		_send_sound(champion.owner_peer_id, "level_ability", champion.global_position)


## Takes the augment card number `index` that lies in front of the player.
@rpc("any_peer", "call_local", "reliable")
func cmd_augment(index: int) -> void:
	var champion: Champion = _commanding_champion()
	if champion == null:
		return
	if champion.can_shop():
		champion.choose_augment(index)
	else:
		_notify_command_failed(champion.owner_peer_id, -1, "cards_wait")


@rpc("any_peer", "call_local", "reliable")
func cmd_reroll(index: int) -> void:
	var champion: Champion = _commanding_champion()
	if champion and champion.can_shop():
		champion.reroll_augment(index)


@rpc("any_peer", "call_local", "reliable")
func cmd_recall() -> void:
	var champion: Champion = _commanding_champion()
	if champion:
		champion.start_recall()


@rpc("any_peer", "call_local", "reliable")
func cmd_buy(item_id: String) -> void:
	var champion: Champion = _commanding_champion()
	if champion:
		_answer_trade(champion, champion.buy_item(item_id))


@rpc("any_peer", "call_local", "reliable")
func cmd_sell(index: int) -> void:
	var champion: Champion = _commanding_champion()
	if champion:
		_answer_trade(champion, champion.sell_item(index))


@rpc("any_peer", "call_local", "reliable")
func cmd_undo() -> void:
	var champion: Champion = _commanding_champion()
	if champion:
		_answer_trade(champion, champion.undo_trade())


@rpc("any_peer", "call_local", "reliable")
func cmd_move_item(from: int, to: int) -> void:
	var champion: Champion = _commanding_champion()
	if champion:
		champion.move_item(from, to)


func _answer_trade(champion: Champion, error: String) -> void:
	if error != "":
		_notify_command_failed(champion.owner_peer_id, -1, error)
	else:
		_send_sound(champion.owner_peer_id, "buy", champion.global_position)


@rpc("any_peer", "call_local", "reliable")
func cmd_ping(ping_type: int, point: Vector3) -> void:
	var champion: Champion = _commanding_champion()
	if champion and point.is_finite() and ping_type in GameConst.PingType.values() and game_time >= champion.next_ping_time:
		champion.next_ping_time = game_time + 0.35
		_rpc_ping.rpc(champion.player_name, champion.team, ping_type, point)


@rpc("authority", "call_local", "reliable")
func _rpc_ping(sender_name: String, sender_team: int, ping_type: int, point: Vector3) -> void:
	var my_champ: Champion = local_champion
	if my_champ and my_champ.team != sender_team:
		return
	var col: Color = GameConst.ping_color(ping_type)
	if local_fx:
		Fx.ping_marker(local_fx, point, ping_type, col)
	Sfx.play("blink")
	ping_received.emit(sender_name, sender_team, ping_type, point)


func _notify_command_failed(peer_id: int, slot: int, reason: String) -> void:
	if peer_id == multiplayer.get_unique_id():
		_rpc_command_failed(slot, reason)
	elif peer_id != 0:
		_rpc_command_failed.rpc_id(peer_id, slot, reason)


# --- Events (server -> clients) -------------------------------------------------------------------------

## What every blow makes, many times a second. A guest with a bad connection may miss one; anything else has to arrive.
const SMALL_FX: Array[String] = ["hit", "slash", "sparkle", "zap", "tusk", "cleave", "tea"]


func play_fx(kind: String, pos: Vector3, params: Dictionary = {}) -> void:
	if not multiplayer.is_server():
		return
	if kind in SMALL_FX or kind == "death" and not bool(params.get("champion", false)):
		_rpc_fx.rpc(kind, pos, params)
	else:
		_rpc_big_fx.rpc(kind, pos, params)


## Something everybody hears who looks at this place.
func play_sound_at(sound: String, pos: Vector3) -> void:
	if multiplayer.is_server():
		_rpc_sound.rpc(sound, pos)


## Something everybody hears, wherever they look.
func play_sound_for_all(sound: String) -> void:
	if multiplayer.is_server():
		_rpc_sound.rpc(sound, Vector3.INF)


## Gold that did not come from a kill, over the head of whoever got it.
func gold_text(champion: Champion, amount: int) -> void:
	_send_float_text(champion.owner_peer_id, champion.global_position + Vector3(0.0, champion.bar_height, 0.0), "+%dg" % amount, GameConst.COLOR_GOLD, 34)


func announce(text: String, color: Color, big: bool, line: String = "") -> void:
	if multiplayer.is_server():
		_rpc_announce.rpc(text, color, big, line)


func shake_camera_at(pos: Vector3, strength: float) -> void:
	if camera_rig:
		var distance: float = Vector2(camera_rig.focus.x - pos.x, camera_rig.focus.z - pos.z).length()
		camera_rig.add_trauma(strength * clampf(1.0 - distance / 28.0, 0.0, 1.0))


func _send_float_text(peer_id: int, pos: Vector3, text: String, color: Color, size: int) -> void:
	if peer_id == multiplayer.get_unique_id():
		_rpc_float_text(pos, text, color, size)
	elif peer_id > 0 and (text.ends_with("!") or text.ends_with("g")):  # A critical strike or gold.
		_rpc_big_text.rpc_id(peer_id, pos, text, color, size)
	elif peer_id > 0:
		_rpc_float_text.rpc_id(peer_id, pos, text, color, size)


func _send_sound(peer_id: int, sound: String, pos: Vector3) -> void:
	if peer_id == multiplayer.get_unique_id():
		_rpc_sound(sound, pos)
	elif peer_id > 0:
		_rpc_sound.rpc_id(peer_id, sound, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_phase(new_phase: int, time: float) -> void:
	phase = new_phase as Phase
	game_time = time
	phase_changed.emit(phase)


@rpc("authority", "call_remote", "unreliable")
func _rpc_clock(time: float) -> void:
	if absf(time - game_time) > 0.35:
		game_time = time
	else:
		game_time = lerpf(game_time, time, 0.2)


## On the channel on which the effects themselves come, so that nobody hears of one that is not there yet.
@rpc("authority", "call_local", "reliable")
func _rpc_effect(id: int, what: StringName, value: int) -> void:
	replay.note(&"_rpc_effect", [id, what, value])
	var effect: Node = replay.ghost(id) if replay.playing else get_node_or_null("World/Effects/E%d" % id)
	if effect != null and effect.has_method(&"hear"):
		effect.call(&"hear", what, value)


## On a channel of its own: a lost one that is sent again does not hold up the orders and the abilities.
@rpc("authority", "call_local", "reliable", 2)
func _rpc_big_fx(kind: String, pos: Vector3, params: Dictionary) -> void:
	_rpc_fx(kind, pos, params)


@rpc("authority", "call_remote", "reliable", 2)
func _rpc_big_text(pos: Vector3, text: String, color: Color, size: int) -> void:
	_rpc_float_text(pos, text, color, size)


@rpc("authority", "call_local", "unreliable")
func _rpc_fx(kind: String, pos: Vector3, params: Dictionary) -> void:
	replay.note(&"_rpc_fx", [kind, pos, params])
	if sight.hides(pos) and not kind in ["explosion", "collapse"]:
		return
	if GameConst.swapped and params.has("color"):
		params = params.merged({"color": GameConst.seen(params["color"])}, true)
	Fx.play(kind, local_fx, pos, params)
	var who: String = String(params.get("who", ""))
	match kind:
		"explosion", "collapse":
			shake_camera_at(pos, 0.8)
			Sfx.play_at("collapse" if kind == "collapse" or who == "tower" else "explosion", pos)
		"blink":
			Sfx.play_at("blink", pos)
		"levelup":
			if not bool(params.get("quiet", false)) and local_champion and local_champion.planar_distance_to_point(pos) < 1.0:
				Sfx.play("levelup")
		"death":
			if bool(params.get("champion", false)):
				Sfx.play_at("death", pos, -2.0)
				shake_camera_at(pos, 0.35)
			else:
				Sfx.play_own(who, "death", "minion_death", pos, -4.0 if who == "elephant" else -10.0)
		"hit":
			Sfx.play_own(who, "hit", "hit", pos, -12.0 if who == "minion" else -6.0)
		"slash":
			Sfx.play_own(who, "hit", "slash", pos, -12.0 if who == "minion" else -5.0)
		"impact":
			Sfx.play_at("impact", pos, -5.0)
		"heavy_blow":
			shake_camera_at(pos, 0.25)
			Sfx.play_own(who, "q", "impact", pos)
		"stab":
			Sfx.play_own(who, "stab", "slash", pos, 1.0 if bool(params.get("close", false)) else -1.0)
		"round":
			var last: bool = bool(params.get("last", false))
			shake_camera_at(pos, 0.35 if last else 0.18)
			Sfx.play_own(who, "last" if last else "stab", "slash", pos)
		"ram":
			shake_camera_at(pos, 0.3)
			Sfx.play_own(who, "ram", "impact", pos)
		"dash":
			Sfx.play_at("dash", pos, -4.0)
			var runner := get_entity(int(params.get("who_id", 0))) as Champion
			if runner:
				runner.hear_of_dash()
		"zap", "bell", "phoenix", "quack", "black_hole", "snow_hit", "raise", "tusk", "cleave", "heart", "frost_wave":
			Sfx.play_own("perk", kind, "impact", pos, -9.0 if kind in ["zap", "quack", "tusk", "cleave"] else -3.0)
		"used", "drum", "lantern", "tea", "mirror":
			Sfx.play_own("perk", kind, "buff", pos, -10.0 if kind in ["tea", "mirror"] else -4.0)
		"heal":
			Sfx.play_at("heal", pos, -6.0)
		"aid":
			Sfx.play_at("perk_aid", pos, -8.0)
		"buff":
			Sfx.play_at("buff", pos, -6.0)
		"sparkle":
			Sfx.play_own(who, "swing", "shoot", pos, -15.0 if who == "minion" else -10.0)


func on_spell_cast(champion: Champion, spell: String, from: Vector3, to: Vector3) -> void:
	_rpc_spell.rpc(champion.net_id, spell, from, to)


@rpc("authority", "call_local", "reliable")
func _rpc_spell(champion_id: int, spell: String, from: Vector3, to: Vector3) -> void:
	replay.note(&"_rpc_spell", [champion_id, spell, from, to])
	var champion := get_entity(champion_id) as Champion
	if champion and (sight.shows(champion) or not sight.hides(from) or not sight.hides(to)):
		PerkFx.spell(champion, spell, from, to)
		Sfx.play_own("spell", spell, "blink" if spell == "flash" else "buff", from, -2.0)


func on_shield_look(champion: Champion, style: String, color: Color) -> void:
	_rpc_shield_look.rpc(champion.net_id, style, color)


@rpc("authority", "call_local", "reliable")
func _rpc_shield_look(champion_id: int, style: String, color: Color) -> void:
	replay.note(&"_rpc_shield_look", [champion_id, style, color])
	var champion := get_entity(champion_id) as Champion
	if champion:
		champion.shield_style = style
		champion.shield_color = color
		champion.renew_bubble()


func on_augment_chosen(champion: Champion, augment: String) -> void:
	_rpc_augment_chosen.rpc(champion.net_id, augment)


@rpc("authority", "call_local", "reliable")
func _rpc_augment_chosen(champion_id: int, augment: String) -> void:
	var champion := get_entity(champion_id) as Champion
	if champion and AugmentDB.exists(augment):
		PerkFx.augment_gained(champion, augment)
		augment_chosen.emit(champion, augment)


## The goal of a quest card is reached.
func on_quest_done(champion: Champion, augment: String) -> void:
	_rpc_quest_done.rpc(champion.net_id, augment)


@rpc("authority", "call_local", "reliable")
func _rpc_quest_done(champion_id: int, augment: String) -> void:
	var champion := get_entity(champion_id) as Champion
	if champion == null or not AugmentDB.exists(augment):
		return
	PerkFx.augment_gained(champion, augment)
	Sfx.play_at("powerup", champion.global_position)
	var own: bool = champion.is_local()
	announcement.emit(("Quest complete: %s" if own else champion.player_name + " has completed %s") % AugmentDB.display_name(augment),
			AugmentDB.color(augment).lightened(0.2), own)


## Plays the sound and the matching animation of an ability on every client.
@rpc("authority", "call_local", "reliable")
func _rpc_ability_cast(champion_id: int, slot: int, pos: Vector3) -> void:
	replay.note(&"_rpc_ability_cast", [champion_id, slot, pos])
	var champion := get_entity(champion_id) as Champion
	var ability: AbilityData = champion.get_ability(slot) if champion else null
	if ability == null:
		return
	if ability is StrikeAbility:
		Sfx.play_at("buff", pos, -4.0)  # Its own sound belongs to the blow (see "heavy_blow").
	else:
		Sfx.play_own(String(champion.data.id), ["q", "w", "e", "r"][clampi(slot, 0, 3)],
				"spell" if ability.is_ultimate else String(ability.cast_sound), pos)
	champion.play_ability_animation(ability)
	if ability is SelfBuffAbility:
		Companion.call_for(champion, ability as SelfBuffAbility)  # Also in the dark: he may run into the light later.
	if sight.shows(champion):
		AbilityFx.cast(champion, ability)
	elif ability is SelfBuffAbility:
		AbilityFx.take_shield(champion, ability)
	if ability.is_ultimate and not Voices.say(String(champion.data.id), "ult", champion.team):
		# The hero's own battle cry, if he has one and no friend has recorded a better one.
		Sfx.cry(String(champion.data.id) + "_shout", pos, 1.6, 2.5)


@rpc("authority", "call_local", "reliable", 2)
func _rpc_sound(sound: String, pos: Vector3) -> void:
	replay.note(&"_rpc_sound", [sound, pos])
	if pos == Vector3.INF:
		Sfx.play(sound, -5.0, 0.02)  # Heard by everyone, wherever they look.
	else:
		Sfx.play_at(sound, pos)


@rpc("authority", "call_remote", "unreliable")
func _rpc_float_text(pos: Vector3, text: String, color: Color, size: int) -> void:
	Fx.floating_text(local_fx, pos, text, color, size)
	if text.ends_with("!"):  # A critical strike of this player.
		Sfx.play_at("perk_crit", pos, -5.0)
		Fx.star(local_fx, pos + Vector3(0.0, -0.9, 0.0), color, 2.4, 0.2)
		Fx.burst(local_fx, pos + Vector3(0.0, -0.9, 0.0), color, 9, 6.5, 0.35, 0.07)
		shake_camera_at(pos, 0.28)
	elif size >= 48 and text.ends_with("g"):  # This player brought down a hero.
		Sfx.play("perk_coins", -6.0)
		Fx.burst(local_fx, pos + Vector3(0.0, -1.6, 0.0), GameConst.COLOR_GOLD, 22, 6.0, 0.9, 0.11, -11.0)
		if camera_rig:
			camera_rig.punch(0.05)


@rpc("authority", "call_local", "reliable")
func _rpc_announce(text: String, color: Color, big: bool, line: String) -> void:
	if not line.is_empty():
		spoken.emit(line)
		replay.note(&"say", [line])
	announcement.emit(text, GameConst.seen(color), big)
	if big:
		Sfx.play("announce")


@rpc("authority", "call_local", "reliable")
func _rpc_moment(kind: String, champion_id: int) -> void:
	var champion := get_entity(champion_id) as Champion
	if champion == null:
		return
	moment.emit(kind, champion)
	replay.note(&"say", [kind])
	var power: float = MOMENTS.get(kind, 0.4)
	replay.note(&"_glory", [champion_id, power])
	_glory(champion_id, power)
	Music.duck(1.2 + 1.6 * power)
	Voices.say(String(champion.data.id), "multi", champion.team)


## Golden light over a hero who has done something great.
func _glory(champion_id: int, power: float) -> void:
	var at: Vector3 = get_entity(champion_id).display_position()
	Fx.pillar(local_fx, at, GameConst.COLOR_GOLD.darkened(0.45), 5.0 + 9.0 * power, 0.7 + 0.5 * power)
	Fx.shockwave(local_fx, at, 2.0 + 4.5 * power, GameConst.COLOR_GOLD)
	Fx.burst(local_fx, at + Vector3(0.0, 1.2, 0.0), GameConst.COLOR_GOLD, int(24.0 + 60.0 * power), 7.0, 1.2, 0.13, -3.0)
	shake_camera_at(at, 0.35 + 0.4 * power)
	Sfx.play("triumph", -5.0 + 5.0 * power, 0.0)


@rpc("authority", "call_local", "reliable")
func _rpc_kill_feed(entry: Dictionary) -> void:
	replay.note(&"kill", [int(entry.get("killer_id", 0)), int(entry.get("victim_id", 0))])
	kill_feed.emit(entry)
	Voices.on_kill(entry)


@rpc("authority", "call_local", "reliable")
func _rpc_structure_destroyed(team: int, _kind: String) -> void:
	spoken.emit("tower_lost" if team == local_team() else "tower_won")
	if team == local_team():
		announcement.emit("Your turret has been destroyed!", GameConst.COLOR_RED, false)
	else:
		announcement.emit("Enemy turret destroyed!", GameConst.COLOR_BLUE.lightened(0.3), false)


@rpc("authority", "call_local", "reliable")
func _rpc_match_over(winner: int, time: float, best_id: int, numbers: Dictionary) -> void:
	report = numbers
	phase = Phase.ENDED
	winner_team = winner
	mvp = get_entity(best_id) as Champion
	game_time = time
	replay.wrap_up()
	MatchLog.add(self)  # First: the end screen shows what it brought.
	phase_changed.emit(phase)
	if multiplayer.is_server():
		get_tree().create_timer(0.6, true, false, true).timeout.connect(_hold_still)
		for champion: Champion in champions:
			if champion.is_bot:
				get_tree().create_timer(randf_range(5.0, 12.0), true, false, true).timeout.connect(_bot_peanut.bind(champion))
	if Settings.music_volume < 0.02:  # Otherwise the music says it.
		Sfx.play("victory" if winner == local_team() else "defeat")
	_play_finale(winner)


## Server: after the match nobody hears any more where the heroes are, so that every screen can show its replay.
func _hold_still() -> void:
	for champion: Champion in champions:
		if champion.synchronizer != null:
			champion.synchronizer.replication_interval = 3600.0
			champion.synchronizer.delta_interval = 3600.0


## The best moment so far: every screen puts aside what it has just seen.
@rpc("authority", "call_local", "reliable")
func _rpc_highlight(champion_id: int, words: String, reach: float) -> void:
	replay.mark(champion_id, words, reach)


## When it is over everybody has one peanut to give to somebody else.
@rpc("any_peer", "call_local", "reliable")
func cmd_peanut(target_id: int) -> void:
	if not multiplayer.is_server() or phase != Phase.ENDED:
		return
	var peer: int = multiplayer.get_remote_sender_id()
	for champion: Champion in champions:
		if champion.owner_peer_id == (peer if peer != 0 else multiplayer.get_unique_id()):
			_give_peanut(champion, get_entity(target_id) as Champion)
			return


func _give_peanut(from: Champion, to: Champion) -> void:
	if to == null or to == from or _gave.has(from.net_id):
		return
	_gave.append(from.net_id)
	peanuts[to.net_id] = int(peanuts.get(to.net_id, 0)) + 1
	_rpc_peanuts.rpc(peanuts, to.net_id)


## Bots like the star of the match, and the people they played with. (Untyped: until then the bot may have left.)
func _bot_peanut(giver: Variant) -> void:
	if not is_instance_valid(giver):
		return
	var bot: Champion = giver
	var people: Array[Champion] = champions.filter(func(c: Champion) -> bool: return not c.is_bot and (c.team == bot.team or randf() < 0.3))
	_give_peanut(bot, mvp if people.is_empty() or randf() < 0.45 else people.pick_random())


@rpc("authority", "call_local", "reliable")
func _rpc_peanuts(all: Dictionary, to_id: int) -> void:
	peanuts = all
	if local_champion != null and local_champion.net_id == to_id:
		MatchLog.add_peanut()
	peanuts_changed.emit()


## "One more!": everybody sees who wants another match. The host takes all of them back to the lobby.
@rpc("any_peer", "call_local", "reliable")
func cmd_again() -> void:
	if not multiplayer.is_server() or phase != Phase.ENDED:
		return
	var peer: int = multiplayer.get_remote_sender_id()
	var who: String = String(NetworkManager.players.get(peer if peer != 0 else multiplayer.get_unique_id(), {}).get("name", ""))
	if not who.is_empty() and not again.has(who):
		again.append(who)
		_rpc_again.rpc(again)
	# A server without a player has nobody who could press the button for all.
	if NetworkManager.dedicated:
		_want_more[peer] = true
		var people: Array = NetworkManager.players.keys().filter(func(id: int) -> bool: return not bool(NetworkManager.players[id]["bot"]))
		if people.all(func(id: int) -> bool: return _want_more.has(id)):
			NetworkManager.return_to_lobby()


@rpc("authority", "call_local", "reliable")
func _rpc_again(names: PackedStringArray) -> void:
	again = names
	again_changed.emit()


## The base falls in slow motion on every screen while the winners dance. Runs on real time, whatever the engine speed.
func _play_finale(winner: int) -> void:
	for champion: Champion in champions:
		champion.finish(champion.team == winner)
	if Fx.is_headless():
		return
	var loser: int = GameConst.enemy_team(winner)
	var base: Vector3 = Arena.nexus_position(loser)
	camera_rig.watch(base)
	_speed_before = Engine.time_scale
	Engine.time_scale = _speed_before * FINALE_SPEED
	var tween := create_tween().set_ignore_time_scale()
	for i: int in range(5):
		var last: bool = i == 4
		var spot: Vector3 = base if last else base + Vector3(3.4, 0.0, 0.0).rotated(Vector3.UP, 0.7 + 2.4 * i)
		tween.tween_interval(0.34)
		tween.tween_callback(_blast.bind(spot, 12.0 if last else 3.6, GameConst.team_color(loser)))
	tween.tween_method(func(v: float) -> void: Engine.time_scale = v, Engine.time_scale, _speed_before, 0.6)
	tween.tween_callback(func() -> void: _speed_before = 0.0)


func _blast(at: Vector3, radius: float, tint: Color) -> void:
	var last: bool = radius > 6.0
	Fx.play("explosion" if last else "collapse", local_fx, at, {"color": tint, "radius": radius})
	if last:
		Fx.pillar(local_fx, at, tint.lightened(0.2), 24.0, 1.0)
	Sfx.play("explosion", -3.0 if last else -10.0)
	camera_rig.add_trauma(0.9 if last else 0.45)


@rpc("authority", "call_remote", "reliable")
func _rpc_command_failed(slot: int, reason: String) -> void:
	command_failed.emit(slot, reason)


# --- The clock of a guest --------------------------------------------------------------------------------------

## In which step the host is, as far as a guest can tell: it runs evenly and follows what the packets say only slowly.
var host_step: float = -1000.0
## How unevenly the packets come, in steps.
var unrest: float = 0.5
var _steps_heard: float = 0.0
var _packets: int = 0


func hear_step(step: int) -> void:
	if host_step < 0.0:
		host_step = float(step)
	_steps_heard += float(step)
	_packets += 1


func _keep_clock(delta: float) -> void:
	host_step += delta * float(Engine.physics_ticks_per_second)
	if _packets == 0:
		return
	var off: float = _steps_heard / float(_packets) - host_step
	_steps_heard = 0.0
	_packets = 0
	if absf(off) > 30.0:  # After a silence, or a connection that has become much slower.
		host_step += off
	else:
		host_step += off * 0.05
		unrest = lerpf(unrest, minf(absf(off), 4.0), 0.03)


# --- Local player binding ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not multiplayer.is_server():
		_keep_clock(delta)
	if local_champion == null:
		for champion: Champion in champions:
			if champion.is_local():
				local_champion = champion
				local_champion_changed.emit(champion)
				if camera_rig:
					camera_rig.follow_target = champion
					camera_rig.snap_to(champion.global_position)
				break


func _on_peer_left(peer_id: int, player_name: String) -> void:
	if not multiplayer.is_server():
		return
	NetworkManager.loaded_peers.erase(peer_id)
	for champion: Champion in champions:
		if champion.owner_peer_id == peer_id:
			champion.convert_to_bot()
			announce("%s disconnected - a bot took over." % player_name, Color(0.8, 0.8, 0.8), false)


## A player whose scene came up while the match is running: sees the world from now on, and takes over a hero.
func _on_peer_arrived(peer: int) -> void:
	if not multiplayer.is_server() or phase == Phase.LOADING or not NetworkManager.players.has(peer):
		return
	for sync: MultiplayerSynchronizer in get_tree().get_nodes_in_group(&"guarded"):
		sync.update_visibility(peer)
	_rpc_phase.rpc_id(peer, phase, game_time)
	rain.tell(peer)
	var info: Dictionary = NetworkManager.players[peer]
	var hero := get_entity(int(info.get("hero", 0))) as Champion
	if hero == null or not hero.is_bot:
		return
	info["bot"] = false
	var player: String = String(info["name"])
	announce("%s is back!" % player, Color(0.7, 1.0, 0.8), false)
	hero.hand_to(peer, player)
	pilons.tell(peer, hero)
