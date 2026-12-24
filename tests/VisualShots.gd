extends Node
## Dev tool: renders fixed camera shots of a practice match and measures frame rate.
## Usage: godot --path . -- --visual-shots=<dir> [--shot-list=lineup,base,...] [--window-mode=0 --resolution=3]
## Network check: run one copy with --wait-client and a second one with --join=127.0.0.1 (both with --visual-shots).
## Must run windowed: headless mode skips decorations and effects.

const DEFAULT_SHOTS: String = "lineup,mid,base,tower,edge,combat"

var _dir: String = ""
var _results: PackedStringArray = []


func _ready() -> void:
	_dir = String(NetworkManager.launch_options.get("visual-shots", "user://shots"))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _run() -> void:
	var shot_list: PackedStringArray = String(NetworkManager.launch_options.get("shot-list", DEFAULT_SHOTS)).split(",")
	await _wait(0.4)
	if "menu" in shot_list:
		await _wait(1.6)
		await _save("menu")
		await _measure("menu", 1.5)
	if NetworkManager.launch_options.has("join"):
		await _observe()
		return
	var with_client: bool = NetworkManager.launch_options.has("wait-client")
	if with_client:
		NetworkManager.host(GameConst.DEFAULT_PORT, "Shots")
	else:
		NetworkManager.start_practice("Shots")
	while get_tree().current_scene == null or get_tree().current_scene.name != "Lobby":
		await _wait(0.1)
	await _wait(0.3)
	if "lobby" in shot_list:
		await _wait(1.2)
		await _save("lobby")
		await _measure("lobby", 1.5)
	var patience: float = 20.0
	while with_client and NetworkManager.players.size() < 2 and patience > 0.0:
		await _wait(0.2)
		patience -= 0.2
	await _wait(0.3)
	NetworkManager.start_match()
	var left: float = 25.0
	while left > 0.0 and (Game.current == null or Game.current.phase != Game.Phase.PLAYING):
		await _wait(0.2)
		left -= 0.2
	var game: Game = Game.current
	if game == null:
		push_error("VisualShots: match did not start")
		get_tree().quit(1)
		return
	# Not saved to the player's settings file.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var rig: CameraRig = game.get_node("CameraRig")
	var hud: CanvasLayer = game.get_node("HUD") as CanvasLayer
	rig.edge_pan_enabled = false
	rig.locked = false
	await _wait(1.0)
	for shot: String in shot_list:
		if hud:
			hud.visible = shot == "combat"
		match shot:
			"lineup":
				var models: Array[Node3D] = _spawn_lineup(game)
				await _look(rig, Vector3(0.0, 0.6, -4.5), 10.5)
				await _save("lineup")
				rig.camera.global_position = Vector3(0.0, 2.6, 3.6)
				rig.camera.look_at(Vector3(0.0, 1.05, -4.5))
				await _wait(0.1)
				await _save("lineup_front")
				for m: Node3D in models:
					if m.has_method("trigger_attack"):
						m.trigger_attack(false, 0.35)
				await _wait(0.28)
				await _save("lineup_attack")
				for m: Node3D in models:
					m.queue_free()
			"units":
				var units: Array[Node3D] = []
				for i: int in range(4):
					units.append(MinionModel.build(Minion.MinionType.MELEE if i % 2 == 0 else Minion.MinionType.CASTER, GameConst.TEAM_BLUE if i < 2 else GameConst.TEAM_RED))
				for i: int in range(2):
					units.append((load("res://entities/critter/PoroCritter.tscn") as PackedScene).instantiate() as Node3D)
				for i: int in range(units.size()):
					var holder := Node3D.new()
					var pivot := Node3D.new()
					game.add_child(holder)
					holder.add_child(pivot)
					pivot.add_child(units[i])
					units[i].set_process(i < 4)
					holder.position = Vector3((float(i) - 2.5) * 1.5, 0.0, -3.0)
					holder.rotation.y = PI + (0.5 if i % 2 == 0 else -0.4)
				await _look(rig, Vector3(0.0, 0.5, -3.0), 9.0)
				await _save("units")
				rig.camera.global_position = Vector3(0.0, 1.9, 2.6)
				rig.camera.look_at(Vector3(0.0, 0.7, -3.0))
				await _wait(0.1)
				await _save("units_front")
				for u: Node3D in units:
					u.get_parent().get_parent().queue_free()
			"ui":
				hud.visible = true
				rig.set_process(true)
				await _wait(0.4)
				hud._toggle_shop()
				hud._select_shop_item("storm_bow")
				await _wait(0.4)
				await _save("ui_shop")
				hud._toggle_shop()
				hud._refresh_scoreboard()
				hud._scoreboard_modal.visible = true
				await _wait(0.4)
				await _save("ui_scoreboard")
				hud._scoreboard_modal.visible = false
				hud._open_settings()
				await _wait(0.4)
				await _save("ui_settings")
				hud._open_settings()
				game.winner_team = GameConst.TEAM_BLUE
				hud._on_phase_changed(Game.Phase.ENDED)
				await _wait(1.2)
				await _save("ui_victory")
				hud._game_over_modal.visible = false
			"story":
				hud.visible = true
				await _story(game, rig)
			"soak":
				# Two and a half minutes of a real bot match, to surface script errors in the log.
				hud.visible = true
				rig.set_process(true)
				rig.locked = true
				Engine.time_scale = 4.0
				await _wait(38.0)
				Engine.time_scale = 1.0
				await _wait(0.5)
				await _save("soak")
				await _measure("soak")
			"fx":
				await _look(rig, Vector3(0.0, 0.0, 0.0), 17.0)
				for delay: float in [0.05, 0.13, 0.3]:
					var root: Node3D = game.local_fx_root()
					Fx.play("slash", root, Vector3(-6.5, 1.0, -5.5), {"color": GameConst.COLOR_BLUE, "dir": Vector3.RIGHT})
					Fx.play("hit", root, Vector3(-2.5, 1.0, -5.5), {"color": GameConst.COLOR_RED})
					Fx.play("impact", root, Vector3(2.5, 0.0, -2.5), {"color": Color(0.5, 0.8, 1.0), "radius": 2.0})
					Fx.play("heal", root, Vector3(7.0, 0.0, -2.5), {"color": Color(0.25, 1.0, 0.5)})
					Fx.play("levelup", root, Vector3(-6.5, 0.0, 3.0), {})
					Fx.play("death", root, Vector3(-2.5, 0.0, 2.5), {"color": GameConst.COLOR_RED, "champion": true})
					Fx.play("dash", root, Vector3(1.0, 0.0, 2.5), {"color": GameConst.COLOR_BLUE})
					var shots: Array[Node3D] = []
					for style: String in ["arcane_bolt", "ranger_attack", "tower_shot"]:
						var bolt := Node3D.new()
						root.add_child(bolt)
						bolt.position = Vector3(5.0 + 2.2 * shots.size(), 1.2, 2.5)
						FxStyles.build_projectile_visual(bolt, style, Color(0.7, 0.45, 1.0), GameConst.TEAM_RED)
						shots.append(bolt)
					await _wait(delay)
					await _save("fx_%d" % int(delay * 100.0))
					for bolt: Node3D in shots:
						bolt.queue_free()
					await _wait(1.3)
			"mammoth":
				rig.set_process(false)
				rig.camera.global_position = Vector3(-32.0, 5.0, 1.0)
				rig.camera.look_at(Vector3(-32.5, 2.0, -12.0))
				await _wait(0.4)
				await _save("mammoth")
			"mid":
				await _look(rig, Vector3.ZERO, 27.0)
				await _save("mid")
				await _measure("mid")
			"base":
				await _look(rig, Vector3(-52.0, 0.0, 0.0), 32.0)
				await _save("base")
			"redbase":
				await _look(rig, Vector3(52.0, 0.0, 0.0), 32.0)
				await _save("redbase")
			"tower":
				await _look(rig, Vector3(-22.0, 0.0, 0.0), 20.0)
				await _save("tower")
			"edge":
				await _look(rig, Vector3(6.0, 0.0, 8.0), 27.0)
				await _save("edge")
			"combat":
				_setup_combat(game)
				await _look(rig, Vector3(0.0, 0.0, 0.5), 22.0)
				await _save("combat_a")
				await _measure("combat")
				await _save("combat_b")
	print("VISUAL_SHOTS gpu=%s renderer=%s size=%s" % [RenderingServer.get_video_adapter_name(),
			RenderingServer.get_current_rendering_method(), get_viewport().get_visible_rect().size])
	for line: String in _results:
		print(line)
	if with_client:
		await _wait(4.0)  # The observer prints its findings before the host disappears.
	get_tree().quit()


## Runs on a joined client: records which animations and reactions arrive over the network.
func _observe() -> void:
	var left: float = 40.0
	while left > 0.0 and (Game.current == null or Game.current.phase != Game.Phase.PLAYING):
		await _wait(0.1)
		left -= 0.1
	if Game.current == null:
		print("OBSERVE failed: no match")
		get_tree().quit(1)
		return
	var game: Game = Game.current
	var clips: Dictionary = {}
	var hurt: float = 0.0
	var squash: float = 0.0
	var shots: int = 0
	var end: int = Time.get_ticks_msec() + 9000
	var joined: bool = game.local_champion != null
	while Time.get_ticks_msec() < end and is_instance_valid(game):
		await get_tree().process_frame
		hurt = maxf(hurt, game.get_node("HUD")._hurt)
		for champion: Champion in game.champions:
			squash = maxf(squash, champion._squash)
			var model := champion.visual.get_node_or_null("Model") as RiggedChampionModel
			if model == null or model.anim == null:
				continue
			var seen: Dictionary = clips.get_or_add(champion.name, {})
			var clip: String = model.anim.assigned_animation
			if not seen.has(clip):
				seen[clip] = true
				if clip in ["cast", "death"] and shots < 4:
					shots += 1
					await _wait(0.15)
					await _save("client_%d_%s" % [shots, clip])
	for champion_name: String in clips:
		print("OBSERVE %s: %s" % [champion_name, ", ".join(clips[champion_name].keys())])
	print("OBSERVE local champion %s, max hurt %.2f, max squash %.2f" % [joined, hurt, squash])
	get_tree().quit()


## Walks the local champion through a whole fight and checks what a headless test cannot see.
func _story(game: Game, rig: CameraRig) -> void:
	var hero: Champion = game.local_champion
	var foe: Champion = null
	for champion: Champion in game.champions:
		if champion.team != hero.team:
			foe = champion
			break
	var model := hero.visual.get_node("Model") as RiggedChampionModel
	hero.global_position = Vector3(-1.2, 0.0, 0.0)
	foe.global_position = Vector3(1.2, 0.0, 0.0)
	hero.ability_ranks = PackedInt32Array([1, 1, 1, 1])
	await _look(rig, Vector3.ZERO, 14.0)
	for slot: int in range(4):
		foe.health = foe.max_health
		hero.health = hero.max_health
		hero.mana = hero.max_mana
		hero.global_position = Vector3(-1.2, 0.0, 0.0)
		foe.global_position = Vector3(1.2, 0.0, 0.0)
		hero.order_attack(foe)
		await _wait(0.12)
		var ability: AbilityData = hero.get_ability(slot)
		var answer: String = hero.try_cast(slot, foe.global_position, foe.net_id)
		await _wait(0.12)
		_results.append("STORY cast %d %s -> clip %s speed %.2f %s" % [slot, ability.get_script().get_global_name(),
				model.anim.current_animation, model.anim.speed_scale, answer])
		await _save("story_cast%d" % slot)
		hero.order_stop()
		await _wait(1.0)
	hero.global_position = Vector3(-1.2, 0.0, 0.0)
	hero.take_damage(hero.health - hero.max_health * 0.12, GameConst.DamageType.TRUE, foe)
	await _wait(0.12)
	await _save("story_low")
	model.trigger_attack(false, 0.1)
	await _wait(0.12)
	hero.die(foe)
	await _wait(0.9)
	_results.append("STORY death clip %s speed %.2f scale %s" % [model.anim.assigned_animation, model.anim.speed_scale, hero.visual.scale])
	await _save("story_death")
	hero.respawn()
	await _wait(0.8)
	_results.append("STORY respawn clip %s visible %s scale %s" % [model.anim.assigned_animation, hero.visual.visible, hero.visual.scale])
	for structure: Entity in game.structures:
		if structure is Tower and structure.team == GameConst.TEAM_RED:
			await _look(rig, structure.global_position, 20.0)
			structure.die(hero)
			await _wait(0.16)
			await _save("story_tower")
			await _wait(1.2)
			await _save("story_rubble")
			break
	var missing: PackedStringArray = []
	for sound: String in ["announce", "blink", "buff", "cast", "click", "dash", "death", "explosion", "heal", "hit", "horn",
			"hover", "impact", "levelup", "minion_death", "powerup", "shoot", "slash", "spell", "victory", "defeat", "gold", "buy", "level_ability"]:
		if Sfx._get_stream(sound) == null:
			missing.append(sound)
	_results.append("STORY missing sounds: %s" % [missing])


func _look(rig: CameraRig, point: Vector3, dist: float) -> void:
	rig.set_process(false)
	rig.focus = point
	rig.distance = dist
	rig.target_distance = dist
	rig._apply(Vector3.ZERO)
	await _wait(0.5)


func _save(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dir, shot_name])


func _measure(label: String, seconds: float = 3.0) -> void:
	var times: Array[float] = []
	var start: int = Time.get_ticks_usec()
	var last: int = start
	while last - start < int(seconds * 1000000.0):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
	times.sort()
	var total: float = 0.0
	for t: float in times:
		total += t
	_results.append("FPS %s: avg=%.0f p99_frame=%.1fms draws=%d prims=%d" % [label, 1000.0 * times.size() / total,
			times[int(times.size() * 0.99)],
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _spawn_lineup(game: Game) -> Array[Node3D]:
	var models: Array[Node3D] = []
	for i: int in range(ChampionDB.IDS.size()):
		var data: ChampionData = ChampionDB.get_champion(ChampionDB.IDS[i])
		var model: Node3D = data.model_scene.instantiate() as Node3D
		game.add_child(model)
		model.position = Vector3((float(i) - 3.0) * 2.1, 0.0, -4.5)
		model.rotation.y = PI
		models.append(model)
	return models


func _setup_combat(game: Game) -> void:
	var blue: int = 0
	var red: int = 0
	for champion: Champion in game.champions:
		var is_blue: bool = champion.team == GameConst.TEAM_BLUE
		var index: int = blue if is_blue else red
		var pos := Vector3(-3.0 if is_blue else 3.0, 0.0, -2.0 + 4.0 * float(index))
		if is_blue:
			blue += 1
		else:
			red += 1
		champion.global_position = pos
		champion.net_position = pos
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		for i: int in range(6):
			var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE if i < 3 else Minion.MinionType.CASTER, team)
			var side: float = Arena.team_sign(team)
			var pos := Vector3(side * (2.0 if i < 3 else 5.5), 0.0, -2.5 + 2.5 * float(i % 3))
			minion.global_position = pos
			minion.net_position = pos
