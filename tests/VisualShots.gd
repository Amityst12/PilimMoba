extends Node
## Dev tool: renders fixed camera shots of a practice match and measures frame rate.
## Usage: godot --path . -- --visual-shots=<dir> [--shot-list=lineup,base,...] [--window-mode=0 --resolution=3]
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
	await _wait(0.4)
	NetworkManager.start_practice("Shots")
	while get_tree().current_scene == null or get_tree().current_scene.name != "Lobby":
		await _wait(0.1)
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
	for shot: String in String(NetworkManager.launch_options.get("shot-list", DEFAULT_SHOTS)).split(","):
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
	get_tree().quit()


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
