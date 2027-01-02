extends Node
## Dev tool: renders fixed camera shots of a practice match and measures frame rate.
## Usage: godot --path . -- --visual-shots=<dir> [--shot-list=lineup,base,...] [--window-mode=0 --resolution=3]
## Network check: run one copy with --wait-client and a second one with --join=127.0.0.1 (both with --visual-shots).
## Must run windowed: headless mode skips decorations and effects.

const DEFAULT_SHOTS: String = "lineup,mid,base,tower,edge,combat"

var _dir: String = ""
var _results: PackedStringArray = []
var _tape: AudioEffectRecord


func _ready() -> void:
	_dir = String(NetworkManager.launch_options.get("visual-shots", "user://shots"))
	DirAccess.make_dir_recursive_absolute(_dir)
	_run()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _run() -> void:
	var shot_list: PackedStringArray = String(NetworkManager.launch_options.get("shot-list", DEFAULT_SHOTS)).split(",")
	# Tests stay quiet. For a recording start the engine with `--audio-driver Dummy`: the recorder only hears the last pair
	# of speakers, so with a surround device it would hear nothing.
	# A film made with `--write-movie` keeps its sound with --film; nothing is heard while it is made.
	AudioServer.set_bus_mute(0, not (NetworkManager.launch_options.has("tape") or NetworkManager.launch_options.has("film")))
	if NetworkManager.launch_options.has("tape"):
		AudioServer.set_bus_volume_db(0, -80.0)
		_tape = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, _tape)
		_tape.set_recording_active(true)
		_watch_music()
	if NetworkManager.launch_options.has("voices"):
		Voices.speaking.connect(func(hero: String, moment: String, seconds: float) -> void:
			print("VOICE %5.1f s  %s: %s, %.1f s, %.1f dB" % [Time.get_ticks_msec() / 1000.0, hero, moment, seconds, Voices._player.volume_db]))
	await _wait(0.4)
	if NetworkManager.launch_options.has("lod"):
		get_tree().root.mesh_lod_threshold = float(NetworkManager.launch_options["lod"])
	print("LOD threshold ", get_tree().root.mesh_lod_threshold, " quality ", Settings.effective_quality())
	if NetworkManager.launch_options.has("newer"):  # As if a newer version were out.
		Updates.latest = "9.8.7"
		(get_tree().current_scene as Node).call("_show_update")
	if "server" in shot_list:
		await _wait(1.6)
		(get_tree().current_scene as Node).call("_on_server")
		await _wait(0.6)
		await _save("server")
		(get_tree().current_scene as Node)._modal.queue_free()
	if "menu" in shot_list:
		await _wait(3.4)
		await _save("menu")
		await _measure("menu", 1.5)
	if "living" in shot_list and "menu" in shot_list:  # The painting of the menu: over three seconds, then happy heroes and closed eyes.
		await _living("menu", get_tree().current_scene.get("_painting") as LivingPainting)
	if "keys" in shot_list:
		(get_tree().current_scene as Node).call("_on_controls")
		await _wait(0.4)
		await _save("keys")
		var page := get_tree().root.find_children("*", "KeysPanel", true, false)
		if not page.is_empty():
			page[0]._on_pick("ability_r")
			await _wait(0.2)
			await _save("keys_waiting")
			for key: Key in [KEY_W, KEY_X]:  # The second time R is pressed on, W already has it.
				var press := InputEventKey.new()
				press.physical_keycode = key
				press.pressed = true
				Input.parse_input_event(press)
				await _wait(0.1)
				print("KEYS w=%s r=%s changed %s" % [Keys.label("ability_w"), Keys.label("ability_r"), Settings.keys])
				page[0]._on_pick("ability_r")
			Settings.set_keys({})
			print("KEYS back w=%s r=%s" % [Keys.label("ability_w"), Keys.label("ability_r")])
			page[0].closed.emit()
		await _wait(0.3)
	if "history" in shot_list:
		await _history()
	if "booth" in shot_list:
		await _booth(String(NetworkManager.launch_options.get("say", "")))
	if "approvals" in shot_list:
		await _approvals()
		get_tree().quit()
		return
	if NetworkManager.launch_options.has("join") and "partner" in shot_list:
		await _partner_guest()
		return
	if NetworkManager.launch_options.has("join"):
		await _observe()
		return
	var with_client: bool = NetworkManager.launch_options.has("wait-client")
	var me: String = String(NetworkManager.launch_options.get("as", "Shots"))  # For example a name in Hebrew.
	if with_client:
		NetworkManager.host(int(NetworkManager.launch_options.get("port", GameConst.DEFAULT_PORT)), me)
	elif NetworkManager.launch_options.has("hosted"):  # With --bind=127.0.0.1 --hidden: a lobby others could join.
		NetworkManager.host(25390, me)
	else:
		NetworkManager.start_practice(me)
	while get_tree().current_scene == null or get_tree().current_scene.name != "Lobby":
		await _wait(0.1)
	await _wait(0.3)
	if "lobby" in shot_list:
		await _wait(1.2)
		if NetworkManager.launch_options.has("hero"):
			NetworkManager.request_champion(String(NetworkManager.launch_options["hero"]))
			(get_tree().current_scene as Lobby)._select_preview(StringName(NetworkManager.launch_options["hero"]))
			await _wait(1.6)
		await _save("lobby")
		await _measure("lobby", 1.5)
		var lobby := get_tree().current_scene as Lobby
		lobby._spell_book.visible = true
		lobby._show_spell("snowball")
		await _wait(0.3)
		await _save("lobby_spells")
		lobby._spell_book.visible = false
		if "ready" in shot_list:  # A friend is here, and then the friend leads. The wish for a random hero.
			var own: int = NetworkManager.local_id()
			for spec: Array in [[77, "Dana", "yakir", false], [78, "Noam", NetworkManager.RANDOM, true]]:
				NetworkManager.players[spec[0]] = NetworkManager._make_player(spec[0], spec[1], GameConst.TEAM_BLUE if spec[0] == 77 else GameConst.TEAM_RED, spec[2], false)
				NetworkManager.players[spec[0]]["ready"] = spec[3]
			var step := func(title: String) -> void:
				NetworkManager.lobby_changed.emit()
				await _wait(1.0)
				await _save("ready_" + title)
			await step.call("host_waits")
			NetworkManager.players[77]["ready"] = true
			await step.call("host_starts")
			NetworkManager.leader = 77
			NetworkManager.players[own]["champion"] = NetworkManager.RANDOM
			lobby._select_preview(StringName(NetworkManager.RANDOM))
			await step.call("guest_random")
			NetworkManager.players[own]["ready"] = true
			await step.call("guest_ready")
			NetworkManager.leader = own
			NetworkManager.players.erase(77)
			NetworkManager.players.erase(78)
		if "switch" in shot_list:  # Somebody runs through all heroes: what it costs, what lies on the screen, what is left.
			for turn: int in range(2):
				var costs: Array[String] = []
				for id: StringName in ChampionDB.IDS:
					var began: int = Time.get_ticks_usec()
					lobby._select_preview(id)
					var asked: float = (Time.get_ticks_usec() - began) / 1000.0
					await get_tree().process_frame
					await get_tree().process_frame
					costs.append("%s %.0f+%.0f" % [id, asked, (Time.get_ticks_usec() - began) / 1000.0 - asked])
					await _wait(0.14 if turn == 0 else 0.05)
					if turn == 0 and id in [&"amit", &"rogo", &"oran"]:
						await _save("switch_%s" % id)
				_results.append("SWITCH turn %d, ms: %s" % [turn, ", ".join(costs)])
			await _wait(0.8)
			_results.append("SWITCH layers left: %d" % lobby._painting.get_children().filter(func(c: Node) -> bool: return c is LivingPainting.Layer).size())
			await _save("switch_end")
		if "living" in shot_list:
			for id: StringName in ChampionDB.IDS:
				if not LivingPainting.has(String(id)) or (NetworkManager.launch_options.has("only") and String(NetworkManager.launch_options["only"]) != String(id)):
					continue
				lobby._select_preview(id)
				await _wait(0.7)
				await _living(String(id), lobby._painting, 3)
			lobby._looks.pointed.emit(2)
			lobby._show_figure(2)
			lobby._take_look(2)
			await _wait(0.5)
			await _save("living_look")
			lobby._take_look(0)
	var patience: float = 20.0
	while with_client and NetworkManager.players.size() < 2 and patience > 0.0:
		await _wait(0.2)
		patience -= 0.2
	if NetworkManager.launch_options.has("hero"):
		NetworkManager.request_champion(String(NetworkManager.launch_options["hero"]))
	await _wait(float(NetworkManager.launch_options.get("lobby-time", 0.3)))
	if "linepair" in shot_list or "companion" in shot_list or "kits" in shot_list or "own" in shot_list or "wheel" in shot_list or "feel" in shot_list or "reach" in shot_list or "siege" in shot_list or "charge" in shot_list or "light" in shot_list or "angles" in shot_list or "sides" in shot_list:
		await _fill_lobby()
	if "film" in shot_list:
		await _film_lobby()
	if "reel" in shot_list:
		await _reel_lobby()
	if "trailer" in shot_list or "brawl" in shot_list:
		await _trailer_lobby()
		NetworkManager.request_mode("aram")
		await _wait(0.3)
		for id: int in NetworkManager.players:
			NetworkManager.players[id]["look"] = 0
	if "tease" in shot_list:
		await _reel_lobby(["duckduck", "erez"] as Array[String])
		NetworkManager.request_mode("aram")
		await _wait(0.3)
		for id: int in NetworkManager.players:  # The same clothes in every take.
			NetworkManager.players[id]["look"] = 0
	if NetworkManager.launch_options.has("look"):  # --look=2: everybody wears the third look.
		for id: int in NetworkManager.players:
			NetworkManager.players[id]["look"] = int(NetworkManager.launch_options["look"])
	if "partner" in shot_list:  # The host is Edgy, the guest an enemy.
		for bot: int in range(4):
			NetworkManager.request_add_bot(GameConst.TEAM_BLUE if bot % 2 == 0 else GameConst.TEAM_RED)
		NetworkManager.request_mix()
		await _wait(1.0)
	NetworkManager.start_match()
	if "loading" in shot_list:
		await _wait(0.72)
		await _save("loading")
	var left: float = 25.0
	while left > 0.0 and (Game.current == null or Game.current.phase != Game.Phase.PLAYING):
		await _wait(0.2)
		left -= 0.2
	var game: Game = Game.current
	if game == null:
		push_error("VisualShots: match did not start")
		get_tree().quit(1)
		return
	game.rain.next_at = INF
	while LoadingScreen.current != null:
		await _wait(0.1)
	if "start" in shot_list:
		await _wait(0.62)
		await _save("start_fade")
		await _wait(0.3)
		await _save("start")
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
			"moves":
				# Every ultimate and victory dance, and two steps of the run, frozen at chosen moments.
				var movers: Array[Node3D] = _spawn_lineup(game)
				await _look(rig, Vector3(0.0, 0.6, -4.5), 10.5)
				rig.camera.global_position = Vector3(0.0, 2.3, 4.2)
				rig.camera.look_at(Vector3(0.0, 1.35, -4.5))
				for pose: Array in [["ult", 0.3], ["ult", 0.5], ["ult", 0.8], ["dance", 0.12], ["dance", 0.62], ["dance", 1.12], ["dance", 1.62], ["run", 0.08], ["run", 0.4]]:
					for m: Node3D in movers:
						var model := m as RiggedChampionModel
						model.set_process(false)
						model.anim.play(pose[0], 0.0)
						model.anim.seek(pose[1], true)
						model.anim.pause()
					await _wait(0.12)
					await _save("move_%s_%d" % [pose[0], int(float(pose[1]) * 100.0)])
				for m: Node3D in movers:
					m.queue_free()
			"aim":
				await _aim(game, rig)
			"ranges":
				await _ranges(game, hud, rig)
			"quests":
				await _quests(game, hud)
			"smooth":
				await _smoothness(game, "host")
			"again":
				# Back to the lobby and into a second match in the same session.
				NetworkManager.return_to_lobby()
				while Game.current != null:
					await _wait(0.1)
				await _wait(2.0)
				await _save("again_lobby")
				NetworkManager.start_match()
				await _match_open()
				await _save("again_match")
				print("AGAIN host: phase %d, champions %d" % [Game.current.phase, Game.current.champions.size()])
				await _wait(1.0)
				Game.current.end_match(GameConst.TEAM_RED, NetworkManager.launch_options.has("gave-up"))
				await _wait(0.6)
				NetworkManager.return_to_lobby()
				await _wait(2.0)
				print("AGAIN host: speed %.2f after leaving in slow motion" % Engine.time_scale)
				break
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
			"fall":
				hud.visible = true
				rig.set_process(true)
				var fallen: Champion = game.local_champion
				fallen.augment_offer = PackedStringArray()
				fallen.augments = PackedStringArray(["cold_blood"])
				var foes: Array = game.champions.filter(func(c: Champion) -> bool: return c.team != fallen.team)
				fallen.health = 700.0
				fallen.max_health = 1500.0
				fallen.take_damage(120.0, GameConst.DamageType.PHYSICAL, foes[0])
				for ability: AbilityData in (foes[0] as Champion).data.abilities:
					fallen.take_damage(60.0 + 40.0 * randf(), GameConst.DamageType.MAGIC, foes[0], true, StringName(ability.style_id()))
				fallen.take_damage(55.0, GameConst.DamageType.TRUE, foes[1], true, &"ignite")
				fallen.take_damage(90.0, GameConst.DamageType.MAGIC, foes[1], true, &"thunder_echo")
				fallen.take_damage(66.0, GameConst.DamageType.PHYSICAL, game.structures[0])
				fallen.take_damage(9000.0, GameConst.DamageType.PHYSICAL, foes[1])
				await _wait(1.6)
				await _save("fall")
			"shop":
				hud.visible = true
				rig.set_process(true)
				var buyer: Champion = game.local_champion
				buyer.blink_to(game.fountain_position(buyer.team))
				buyer.order_stop()
				buyer.level = 9
				buyer.gold = 1650
				buyer.items = PackedStringArray(["guardian_hammer", "iron_boots", "long_sword", "ruby_crystal"])
				await _wait(0.4)
				hud._toggle_shop()
				await _wait(0.4)
				await _save("shop_build")
				hud._shop_modal._show_tab("all")
				hud._select_shop_item("triple_tusk")
				await _wait(0.3)
				await _save("shop_all")
				hud._shop_modal._show_tab("tank")
				hud._select_shop_item("titan_plate")
				await _wait(0.3)
				await _save("shop_tank")
				hud._shop_modal._show_tab("all")
				hud._shop_modal._search.text = "heal"
				hud._select_shop_item("ruby_crystal")
				hud._shop_modal._pick_from_bag(1)
				await _wait(0.3)
				await _save("shop_search")
				hud._toggle_shop()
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
				var made_up: Dictionary = {}
				for c: Champion in game.champions:
					made_up[c.net_id] = [randi_range(6000, 42000), randi_range(9000, 38000), randi_range(300, 9000), randi_range(7000, 14000)]
				var lead := PackedInt32Array([0])
				for i: int in range(150):
					lead.append(lead[-1] + randi_range(-260, 270) + (60 if i > 90 else -20))
				game.report = {"gave_up": NetworkManager.launch_options.has("gave-up"), "heroes": made_up, "lead": lead, "step": 5.0, "towers": [[290, 1], [470, 2], [610, 2]]}
				hud._on_phase_changed(Game.Phase.ENDED)
				await _wait(0.9)
				await _save("ui_victory_start")
				await _wait(3.6)
				await _save("ui_victory")
				hud._game_over_modal._turn_to(hud._game_over_modal._graphs)
				await _wait(0.8)
				await _save("ui_graphs")
				hud._game_over_modal.visible = false
			"kits":
				await _kits(game, rig)
			"looks":
				await _all_looks()
			"portraits":
				await _portraits()
			"partner":
				await _partner_host(game)
			"companion":
				await _companion(game, rig)
			"poses":
				await _poses(StringName(NetworkManager.launch_options.get("hero", "erez")))
			"moments":
				hud.visible = true
				rig.set_process(true)
				rig.locked = true
				for kind: String in Game.MOMENTS:
					game._rpc_moment(kind, game.champions[randi() % game.champions.size()].net_id)
					for frame: int in range(2):
						await _wait(0.22 if frame == 0 else 0.7)
						await _save("moment_%s_%d" % [kind, frame])
					await _wait(3.0)
			"finale":
				await _finale(game, hud, rig)
			"music":
				await _music(game, hud, rig)
			"voices":
				await _voices(game, hud, rig)
			"map":
				await _map(game, hud)
			"feel":
				await _feel(game, hud, rig)
			"wheel":
				await _wheel(game, hud, rig)
			"announcer":
				await _announcer(game, hud)
			"film":
				await _film(game, hud, rig)
			"clash":
				await _clash(game, rig)
			"reach":
				await _reach(game, rig)
			"siege":
				await _siege(game, rig)
			"reel":
				await _reel(game, rig)
			"trailer":
				var trailer: Node = load("res://tests/Trailer.gd").new()
				add_child(trailer)
				await trailer.run(game, hud, rig)
			"tease":
				var film: Node = load({"rotem": "res://tests/TeaserRotem.gd", "luria": "res://tests/TeaserLuria.gd"}.get(String(NetworkManager.launch_options.get("hero", "")), "res://tests/Teaser.gd")).new()
				add_child(film)
				await film.run(game, hud, rig)
			"motion":
				var steps: Node = load("res://tests/Motion.gd").new()
				add_child(steps)
				await steps.run(game, hud, rig)
			"brawl":
				await _brawl(game, hud, rig)
			"charge":
				await _charge(game, rig)
			"angles":
				await _angles(game, rig)
			"strike":
				await _charged_blow(game, rig)
			"flight":
				await _flight(game, rig)
			"light":
				await _light(game, rig)
			"sides":
				hud.visible = true
				await _sides(game, rig)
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
			"line":
				await _stage_line(rig, hud)
			"linepair":
				# The same moment of a team fight without and with the line around the heroes.
				await _stage_line_pair(game, rig, hud)
			"linehide":
				# The line around heroes in the grass, behind a tower, falling down and in the light of a hit.
				await _stage_line_hide(game, rig, hud)
			"linecost":
				# What the line around the heroes costs, measured by turns.
				await _look(rig, Vector3(0.0, 0.0, 0.0), 28.0)
				for champion: Champion in game.champions:
					champion.brain = null
					champion.blink_to(Vector3(-6.0 + 4.0 * float(game.champions.find(champion)), 0.0, -2.0))
					champion.order_stop()
				await _wait(1.0)
				get_tree().paused = true
				for round: int in range(4):
					for width: int in [0, 1]:
						Settings.hero_line = width
						ModelLib.apply_line()
						await _wait(0.3)
						await _measure("line %d" % width, 2.5)
				get_tree().paused = false
			"dark":
				await _stage_dark(rig, hud)
			"scout":
				await _scout(rig, hud)
			"edge":
				await _look(rig, Vector3(6.0, 0.0, 8.0), 27.0)
				await _save("edge")
			"guide":
				hud.visible = true
				(hud as HUD)._show_first_steps()
				await _wait(3.2)
				await _save("guide_1")
				(game.local_champion as Champion).order_move(game.local_champion.global_position + Vector3(9.0, 0.0, 0.0))
				await _wait(9.0)
				await _save("guide_2")
			"pilons":
				await _pilons(game, rig)
			"rain":
				hud.visible = true
				await _rain(game, rig)
			"vote":
				hud.visible = true
				game.give_up.vote = {"yes": 1, "no": 1, "people": 4, "left": 27.0}
				game.give_up.changed.emit()
				await _save("vote_a")
				game.give_up.has_voted = true
				game.give_up.changed.emit()
				hud._open_settings()
				await _save("vote_b")
				hud._open_settings()
				game.give_up.vote = {}
				game.give_up.changed.emit()
			"effects":
				hud.visible = true
				var bearer: Champion = game.local_champion
				for kind: int in EffectBar.LOOKS:
					if kind != EffectBar.BURNING and not kind in [GameConst.Status.STASIS, GameConst.Status.UNTARGETABLE, GameConst.Status.STEADY]:
						bearer.apply_status(kind, 140.0 if kind in EffectBar.PLAIN else 0.25, 3.0 + 2.4 * kind, bearer, &"shown")
				await _wait(1.6)
				await _save("effects")
			"luria":
				await _luria(game, rig)
			"replay":
				await _film_again(game, hud, rig)
			"rival":
				await _rival(game, rig, hud)
			"own":
				await _own_cards(game, rig, hud)
			"augments":
				await _augments(game, hud)
			"bar":
				await _bar(game, hud)
			"spells":
				await _spells(game, rig, hud)
			"flash":
				# Heroes, minions and a tower, before and right after a hit.
				_setup_combat(game)
				for body: Entity in game.champions + game.minions:
					body.global_position.x -= 16.0
					body.net_position = body.global_position
				await _look(rig, Vector3(-18.0, 0.0, 0.0), 17.0)
				Engine.time_scale = 0.02
				await _save("flash_a")
				for body: Entity in game.entities.values():
					body.flash_hit(0.0)
				await _save("flash_b")
				Engine.time_scale = 1.0
			"combat":
				_setup_combat(game)
				await _look(rig, Vector3(0.0, 0.0, 0.5), 22.0)
				await _save("combat_a")
				await _measure("combat")
				await _save("combat_b")
	_print_shelf()
	if _tape:
		_tape.set_recording_active(false)
		_tape.get_recording().save_to_wav("%s/sound.wav" % _dir)
	print("VISUAL_SHOTS gpu=%s renderer=%s size=%s" % [RenderingServer.get_video_adapter_name(),
			RenderingServer.get_current_rendering_method(), get_viewport().get_visible_rect().size])
	for line: String in _results:
		print(line)
	if with_client:
		await _wait(4.0)  # The observer prints its findings before the host disappears.
	get_tree().quit()


## Runs on a joined client: records which animations and reactions arrive over the network.
## Waits until a match is running and its loading screen is gone.
func _match_open() -> void:
	var left: float = 30.0
	while left > 0.0 and (Game.current == null or Game.current.phase != Game.Phase.PLAYING or LoadingScreen.current != null):
		await _wait(0.1)
		left -= 0.1
	await _wait(1.0)


func _observe() -> void:
	if NetworkManager.launch_options.has("stay"):
		while get_tree().current_scene == null or get_tree().current_scene.name != "Lobby":
			await _wait(0.1)
		await _wait(1.6)
		await _save("client_lobby")
		(get_tree().current_scene as Lobby)._on_start_pressed()
		await _wait(0.5)
		await _save("client_locked")
		await _match_open()
		Settings.show_fps = true
		await _wait(0.8)
		await _save("client_first")
		var hud: Node = Game.current.get_node("HUD")
		hud._refresh_scoreboard()
		hud._scoreboard_modal.visible = true
		await _wait(0.4)
		await _save("client_scores")
		hud._scoreboard_modal.visible = false
		if NetworkManager.launch_options.has("first-only"):
			get_tree().quit()
			return
		while Game.current != null and Game.current.phase != Game.Phase.ENDED:
			await _wait(0.1)
		if Game.current != null:
			await _wait(0.9)
			var slow: float = Engine.time_scale
			await _save("client_finale")
			await _wait(4.4)
			await _save("client_mvp")
			print("FINALE client: speed %.2f then %.2f, mvp %s" % [slow, Engine.time_scale, Game.current.mvp.player_name if Game.current and Game.current.mvp else "nobody"])
		while Game.current != null:
			await _wait(0.1)
		await _wait(1.2)
		await _save("client_lobby_again")
		await _match_open()
		await _save("client_second")
		print("AGAIN client: phase %d, hero %s" % [Game.current.phase, Game.current.local_champion != null])
		while Game.current != null:
			await _wait(0.1)
		await _wait(0.5)
		print("AGAIN client: speed %.2f after leaving in slow motion" % Engine.time_scale)
		get_tree().quit()
		return
	var left: float = 40.0
	while left > 0.0 and (Game.current == null or Game.current.phase != Game.Phase.PLAYING):
		await _wait(0.1)
		left -= 0.1
	if Game.current == null:
		print("OBSERVE failed: no match")
		get_tree().quit(1)
		return
	var game: Game = Game.current
	if NetworkManager.launch_options.has("walk"):
		while LoadingScreen.current != null or game.local_champion == null:
			await _wait(0.1)
		await _wait(1.0)
		await _smoothness(game, "client")
		get_tree().quit()
		return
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
	_print_shelf()
	print("OBSERVE local champion %s, max hurt %.2f, max squash %.2f" % [joined, hurt, squash])
	get_tree().quit()


## Walks the local champion through a whole fight and checks what a headless test cannot see.
## Puts every champion of the roster into the match.
func _fill_lobby() -> void:
	while NetworkManager.players.size() < ChampionDB.IDS.size():
		NetworkManager.request_add_bot(GameConst.TEAM_RED if NetworkManager.players.size() % 2 else GameConst.TEAM_BLUE)
		await _wait(0.05)
	var index: int = 0
	for id: int in NetworkManager.players.keys():
		if id == 1:
			NetworkManager._rpc_request_champion(String(ChampionDB.IDS[index]))
		else:
			NetworkManager.request_bot_champion(id, String(ChampionDB.IDS[index]))
		index += 1
	await _wait(0.2)


## The three tiers of the augment cards, and the HUD of a hero who owns some.
## The crest over the head of a dancer, the sign of a nemesis over the head and in the score.
## The hero brings two foes down with everything there is.
func _win_a_fight(hero: Champion, foes: Array) -> void:
	for foe: Champion in foes:
		foe.health = foe.max_health * 0.4
	await _wait(2.4)
	hero.order_move(Vector3(-2.5, 0.0, 0.0))
	await _wait(0.6)
	for round_of: int in range(3):
		for slot: int in [0, 1, 2, 3]:
			var alive: Array = foes.filter(func(foe: Champion) -> bool: return not foe.dead)
			if alive.is_empty():
				break
			hero.cooldown_ends[slot] = 0.0
			hero.mana = hero.max_mana
			hero.try_cast(slot, alive[0].global_position, alive[0].net_id)
			await _wait(0.45)
			if slot == 3 or round_of > 0:
				(alive[0] as Champion).take_damage(9000.0, GameConst.DamageType.TRUE, hero)
	await _wait(1.6)


## A fight that the hero wins, the end of the match, and then the play of the match as every player sees it.
func _film_again(game: Game, hud: CanvasLayer, rig: CameraRig) -> void:
	hud.visible = true
	rig.set_process(true)
	game.replay.recording = true
	var hero: Champion = game.local_champion
	hero.augment_offer = PackedStringArray()
	hero.level = 12
	hero.ability_ranks = PackedInt32Array([4, 3, 3, 2])
	hero.mana = hero.max_mana
	while game.champions.any(func(other: Champion) -> bool: return other.carried):  # Still flying in from the gate.
		await _wait(0.1)
	var foes: Array = game.champions.filter(func(other: Champion) -> bool: return other.team != hero.team)
	var i: int = 0
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		champion.global_position = Vector3(-5.5, 0.0, 0.5) if champion == hero else Vector3(-9.0 if champion.team == hero.team else 1.0, 0.0, -2.5 + 2.4 * (i % 3))
		i += 1
	if NetworkManager.launch_options.has("brawl"):  # Everybody fights for real: what a film of a match looks like.
		for champion: Champion in game.champions:
			champion.level = 11
			champion.ability_ranks = PackedInt32Array([5, 3, 1, 2])
			champion.brain = BotBrain.new(champion)
		for second: int in range(70):
			await _wait(1.0)
			for champion: Champion in game.champions:
				if champion.dead and champion.respawn_at - game.game_time > 2.0:
					champion.respawn_at = game.game_time + 2.0
				if not champion.dead and absf(champion.global_position.x) > 22.0:
					champion.global_position = Vector3(8.0 * signf(champion.global_position.x), 0.0, randf_range(-3.0, 3.0))
	else:
		await _win_a_fight(hero, foes)
	print("[SHOTS] clip %s: %s, %d pictures, %d calls" % [game.replay.has_clip(), game.replay.clip.get("words", ""),
			(game.replay.clip.get("frames", []) as Array).size(), (game.replay.clip.get("calls", []) as Array).size()])
	for structure: Entity in game.structures:
		if structure is Nexus and structure.team != hero.team:
			structure.die(null)
	await _wait(1.4)
	await _save("replay_title")
	while not game.replay.playing:
		await get_tree().process_frame
	await _wait(0.8)
	await _save("replay_0")
	await _wait(0.9)
	var shot: int = 1
	while game.replay.playing and shot < 12:
		for champion: Champion in game.champions:
			print("[SHOTS] film %d: %s at %s dead %s seen %s %s bar %s" % [shot, champion.player_name, champion.global_position.snappedf(0.1), champion.dead,
					champion.visible, champion.visual.is_visible_in_tree(), champion.health > 0.0])
		await _save("replay_%d" % shot)
		shot += 1
		await _wait(0.8)
	await _wait(1.8)
	await _save("replay_after")
	print("[SHOTS] speed after the film %.2f" % Engine.time_scale)


func _rival(game: Game, rig: CameraRig, hud: CanvasLayer) -> void:
	hud.visible = true
	var hero: Champion = game.local_champion
	var foes: Array = game.champions.filter(func(other: Champion) -> bool: return other.team != hero.team)
	var places: Dictionary = {hero: Vector3(-2.6, 0.0, 0.6), foes[0]: Vector3(1.6, 0.0, -0.4), foes[1]: Vector3(3.4, 0.0, 1.8)}
	for body: Champion in places:
		body.brain = null
		body.order_stop()
		body.global_position = places[body]
	hero.augment_offer = PackedStringArray()
	game._rpc_rivals(foes[0].net_id, hero.net_id, true)
	hero.mastery = 7
	foes[1].mastery = 10
	for body: Champion in [hero, foes[1]]:
		body.crest_since = Time.get_ticks_msec() * 0.001
	await _look(rig, Vector3(0.0, 0.6, 0.4), 13.0)
	await _wait(0.7)
	await _save("rival_0")
	(hud as HUD)._scoreboard_modal.visible = true
	(hud as HUD)._refresh_scoreboard()
	await _wait(0.4)
	await _save("rival_1")


## Every ability that a card of its own hero has changed, and how such cards and quests look.
func _own_cards(game: Game, rig: CameraRig, hud: CanvasLayer) -> void:
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		champion.global_position = Vector3(-44.0 + 2.0 * champion.net_id, 0.0, 9.0)
		champion.max_health = 9000.0
	hud.visible = false
	await _look(rig, Vector3(0.6, 0.6, 0.0), 17.0)
	var moments: Dictionary = {"two_of_a_pack": [120, 760], "leader_of_the_pack": [140, 330], "world_tour": [620, 1500], "second_helping": [640, 1750], "double_espresso": [400, 1300],
			"meteor": [560, 900], "rolls_back": [650, 1250], "full_belly": [300, 2540], "mirror_mirror": [120, 700], "checkmate": [480, 760], "long_day": [480, 760], "reply_all": [300, 620]}
	for id: String in AugmentDB.AUGMENTS:
		if not AugmentDB.is_own(id) or NetworkManager.launch_options.has("cards-only"):
			continue
		var hero: Champion = null
		for champion: Champion in game.champions:
			if champion.champion_id == String(AugmentDB.AUGMENTS[id]["hero"]):
				hero = champion
		var foes: Array = game.champions.filter(func(other: Champion) -> bool: return other.team != hero.team)
		var friends: Array = game.champions.filter(func(other: Champion) -> bool: return other.team == hero.team and other != hero)
		hero.level = 11
		hero.ability_ranks = PackedInt32Array([3, 3, 3, 2])
		hero.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		hero.gain_augment(id)
		var places: Dictionary = {hero: Vector3(-3.4, 0.0, 0.0), foes[0]: Vector3(2.4, 0.0, 0.0), foes[1]: Vector3(3.4, 0.0, 2.6), foes[2]: Vector3(-5.6, 0.0, 1.8), friends[0]: Vector3(-3.0, 0.0, -2.6)}
		for body: Champion in places:
			body.global_position = places[body]
			body.health = body.max_health * 0.8
			body.statuses.clear()
			body.order_stop()
		hero.mana = hero.max_mana
		await _wait(0.9)
		var slot: int = AugmentDB.AUGMENTS[id]["slot"]
		var clock: int = Time.get_ticks_msec()
		hero.try_cast(slot, foes[0].global_position, foes[0].net_id)
		var again: bool = id == "two_of_a_pack"
		for k: int in range(2):
			while Time.get_ticks_msec() - clock < int((moments.get(id, [260, 480]) as Array)[k]):
				if again and Time.get_ticks_msec() - clock > 560:
					again = false
					hero.try_cast(0, foes[1].global_position, -1)
				if id == "mirror_mirror" and Engine.get_process_frames() % 12 == 0:
					hero.take_damage(60.0, GameConst.DamageType.TRUE, foes[0])
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var image: Image = get_viewport().get_texture().get_image()
			image.resize(640, 360, Image.INTERPOLATE_BILINEAR)
			image.save_jpg("%s/own_%s_%d.jpg" % [_dir, id, k], 0.88)
		await _wait(0.5)
		for body: Champion in places:
			body.global_position = Vector3(-44.0 + 2.0 * body.net_id, 0.0, 9.0)
	hud.visible = true
	var own: Champion = game.local_champion
	own.global_position = Vector3(-2.0, 0.0, 0.0)
	own.augments = PackedStringArray(["the_big_five", "hunting_season"])
	own.rebuild_perks()
	var mine: Array = AugmentDB.AUGMENTS.keys().filter(func(id: String) -> bool: return AugmentDB.AUGMENTS[id].get("hero", "") == own.champion_id)
	own.augment_offer = PackedStringArray([mine[0], "shield_of_the_herd", "again_again"])
	own.augment_rerolls = PackedInt32Array([1, 1, 1])
	await _wait(0.4)
	if not (hud as HUD)._augments.is_open():
		(hud as HUD)._augments.toggle()
	await _wait(1.3)
	await _save("own_cards")
	(hud as HUD)._augments._choose(0)
	await _wait(0.8)
	(own.get_perk(&"hunting_season") as AugmentPerks.Quest).go_on(own, 10.0)
	await _wait(0.7)
	await _save("own_quest")


func _augments(game: Game, hud: CanvasLayer) -> void:
	hud.visible = true
	var hero: Champion = game.local_champion
	var own: Array = AugmentDB.AUGMENTS.keys().filter(func(id: String) -> bool: return AugmentDB.AUGMENTS[id].get("hero", "") == hero.champion_id)
	var hands: Array = [["snowball_professor", "elephant_on_ice", "mosquito_bite"], ["wounded_elephant", "echo", "again_again"],
			["duck_parade", "unstoppable", "revolution"], ["falling_stars", own[0] if not own.is_empty() else "colossus", "black_hole"]]
	if NetworkManager.launch_options.has("hand"):  # --hand=echo,meteor,colossus shows exactly these.
		hands = [Array(String(NetworkManager.launch_options["hand"]).split(","))]
	hero.blink_to(Arena.fountain_position(hero.team))  # Cards are only taken there, or while down.
	await _wait(0.4)
	for i: int in range(hands.size()):
		hero.augment_offer = PackedStringArray(hands[i])
		hero.augment_rerolls = PackedInt32Array([1, 1, 0])
		await _wait(0.16)
		if i == 2:
			await _save("augments_arrive")
		await _wait(1.0)
		await _save("augments_%d" % i)
		(hud as HUD)._augments._choose(i % 3)
		await _wait(0.9)
	await _save("augments_owned")
	(hud as HUD)._scoreboard_modal.visible = true
	(hud as HUD)._refresh_scoreboard()
	await _wait(0.3)
	await _save("augments_scores")
	(hud as HUD)._scoreboard_modal.visible = false


## The skill bar with all its augments, in every size; items that are dragged; and the table that explains what lies under the mouse.
func _bar(game: Game, hud: HUD) -> void:
	hud.visible = true
	var hero: Champion = game.local_champion
	for other: Champion in game.champions:
		other.brain = null
		other.order_stop()
	game.champions[1].items = PackedStringArray(["guardian_bell", "moon_harp", "echo_bell", "clear_spring", "tea_censer", "mage_boots"])
	game.champions[1].augments = PackedStringArray(["duck_parade", "echo", "colossus"])
	game.champions[-1].items = PackedStringArray(["shadow_fang", "feast_fang", "dusk_cloak", "dawn_spear", "storm_charm", "raven_quill"])
	game.champions[-1].augments = PackedStringArray(["meteor", "echo", "glass_tusks", "war_drum"])
	for id: String in ["brave_heart", "honey_pot", "echo"]:
		hero.gain_augment(id)
	hero.augment_offer = PackedStringArray(["echo", "meteor", "colossus"])
	hero.items = PackedStringArray(["village_drum", "", "clear_spring", "iron_boots", "", "river_shell"])
	hero.rebuild_perks()
	hero.blink_to(Vector3(0.0, 0.0, 0.0))
	hero.apply_status(GameConst.Status.HASTE, 0.3, 30.0, hero)
	hero.apply_status(GameConst.Status.SHIELD, 100.0, 30.0, hero)
	await _wait(1.0)
	hud._augments.visible = false
	await _save("bar_three_and_waiting")
	hero.augment_offer = PackedStringArray()
	hero.gain_augment("war_drum")
	await _wait(0.4)
	get_viewport().notification(Node.NOTIFICATION_VP_MOUSE_ENTER)  # The real mouse is elsewhere.
	hero.try_cast(Champion.ITEM_SLOT, Vector3.ZERO, -1)
	await _wait(1.0)
	for i: int in range(Settings.HOTBAR_SIZES.size()):
		Settings.hotbar_size = i
		Settings.hotbar_changed.emit()
		await _wait(0.2)
		var from: int = 0 if i % 2 == 0 else 4
		var bag: PackedStringArray = hero.items
		await _drag(hud._item_slots[from], hud._item_slots[4 - from], "bar_drag_%d" % i)
		print("BAR %d: %s becomes %s, wait %s" % [i, bag, hero.items, hud._item_slots.map(func(slot: AbilitySlot) -> String: return "%.0f/%.0f" % [slot.memory()[0], hero.castable_wait(Champion.ITEM_SLOT + slot.place)])])
		await _save("bar_size_%d" % i)
	Settings.hotbar_size = 0
	Settings.hotbar_changed.emit()
	# The table, with the key held.
	await _press("scoreboard", true)
	await _wait(0.3)
	var table: ScoreTable = hud._score_table
	for what: Array in [[game.champions[-1], "items", 0], [game.champions[1], "items", 3], [game.champions[-1], "gems", 3], [hero, "gems", 1]]:
		var cells: Array = (table._rows[what[0]]["row"] as Control).find_children("*", "PanelContainer", true, false).filter(func(cell: Control) -> bool: return cell.has_meta(&"tip"))
		var items: Array = cells.filter(func(cell: Control) -> bool: return cell.custom_minimum_size.x > 22.0)
		var cell: Control = (items[2 + int(what[2])] if what[1] == "items" else cells.filter(func(c: Control) -> bool: return not items.has(c))[what[2]]) as Control
		table.look_at = cell.get_global_rect().get_center()  # The real mouse is elsewhere.
		for turn: int in range(4):  # Longer than the table takes to look at the numbers again.
			await _wait(0.35)
			print("BAR tip %s %s: %s %s" % [what[1], what[2], table._tip.visible, table._tip_text.get_parsed_text().left(40).replace("\n", " | ")])
		await _save("bar_tip_%s_%d_%d" % [what[1], what[2], game.champions.find(what[0])])
	table.look_at = Vector2(4.0, 4.0)
	await _wait(0.1)
	print("BAR tip over nothing: %s" % table._tip.visible)
	await _press("scoreboard", false)
	# The shop, with a bag that has holes.
	hero.blink_to(Arena.fountain_position(hero.team))
	hero.gold = 9000
	await _wait(0.3)
	hud._toggle_shop()
	await _wait(0.5)
	hero.buy_item("echo_bell")
	await _wait(0.5)
	await _save("bar_shop_build")
	await _drag(hud._shop_modal._bag[0], hud._shop_modal._bag[1], "bar_shop_drag")
	print("BAR shop: %s, undo %d, button %s" % [hero.items, hero.undo_steps, hud._shop_modal._undo.disabled])
	var key := InputEventKey.new()
	key.keycode = KEY_Z
	key.physical_keycode = KEY_Z
	key.ctrl_pressed = true
	key.pressed = true
	Input.parse_input_event(key)
	await _wait(0.4)
	print("BAR after Ctrl+Z: %s, undo %d, %d gold" % [hero.items, hero.undo_steps, hero.gold])
	# As a player does it: look for something, click it, buy it, change one's mind.
	await _click(hud._shop_modal._search)
	hud._shop_modal._search.text = "harp"
	print("BAR search has the keys: %s" % hud._shop_modal._search.has_focus())
	hud._shop_modal._show_tab("all")
	await _wait(0.4)
	await _click(hud._shop_modal._cards["moon_harp"])
	await _click(hud._shop_modal._action)
	await _wait(0.3)
	print("BAR bought with the button: %s, undo %d" % [hero.items, hero.undo_steps])
	Input.parse_input_event(key)
	await _wait(0.4)
	print("BAR after Ctrl+Z: %s, undo %d" % [hero.items, hero.undo_steps])
	await _click(hud._shop_modal._action)
	await _wait(0.3)
	await _click(hud._shop_modal._undo)
	await _wait(0.3)
	print("BAR bought again, then the button: %s, undo %d" % [hero.items, hero.undo_steps])
	hud._shop_modal._search.text = ""
	await _wait(0.4)
	await _save("bar_shop_all")


func _click(what: Control) -> void:
	var at: Vector2 = what.get_global_rect().get_center()
	await _rest_mouse(at)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = get_viewport().get_screen_transform() * at
		click.global_position = click.position
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0 as MouseButtonMask
		Input.parse_input_event(click)
		await _wait(0.06)


func _rest_mouse(at: Vector2, held: bool = false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = get_viewport().get_screen_transform() * at
	motion.global_position = motion.position
	motion.relative = Vector2(12.0, 0.0)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0 as MouseButtonMask
	Input.parse_input_event(motion)
	await _wait(0.06)


func _drag(from: Control, to: Control, shot: String) -> void:
	var start: Vector2 = from.get_global_rect().get_center()
	var goal: Vector2 = to.get_global_rect().get_center()
	await _rest_mouse(start)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = get_viewport().get_screen_transform() * (start if down else goal)
		click.global_position = click.position
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0 as MouseButtonMask
		Input.parse_input_event(click)
		await _wait(0.06)
		if down:
			for part: float in [0.2, 0.6, 1.0]:
				await _rest_mouse(start.lerp(goal, part), true)
			await _save(shot)
	await _wait(0.3)


## Every hero spell, shortly after the key.
func _spells(game: Game, rig: CameraRig, hud: CanvasLayer) -> void:
	hud.visible = false
	var hero: Champion = game.local_champion
	var foe: Champion = null
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		champion.max_health = 9000.0
		champion.global_position = Vector3(-44.0 + 2.0 * champion.net_id, 0.0, 9.0)
		if champion.team != hero.team:
			foe = champion
	hero.augments = PackedStringArray()
	hero.augment_offer = PackedStringArray()
	hero.rebuild_perks()
	for id: String in SpellDB.SPELLS:
		hero.global_position = Vector3(-3.0, 0.0, 0.5)
		foe.global_position = Vector3(2.6, 0.0, 0.5)
		for body: Champion in [hero, foe]:
			body.net_position = body.global_position
			body.order_stop()
			body.statuses.clear()
			body.health = 4000.0
		hero.spells = PackedStringArray([id, "flash"])
		hero.spell_ends = PackedFloat32Array([0.0, 0.0])
		await _look(rig, Vector3(0.0, 0.5, 0.5), 13.0)
		var error: String = hero.try_cast(Champion.SPELL_SLOT, foe.global_position, foe.net_id)
		if error != "":
			print("SPELL %s refused: %s" % [id, error])
		await _wait(0.10)
		await _save("spell_%s_a" % id)
		await _wait(0.28)
		await _save("spell_%s_b" % id)
		if id == "ghost":
			hero.order_move(Vector3(8.0, 0.0, -3.0))
			await _wait(0.55)
			await _save("spell_run")
		if id == "snowball":
			hero.try_cast(Champion.SPELL_SLOT, foe.global_position, foe.net_id)
			await _wait(0.2)
			await _save("spell_ride")
		await _wait(0.8)


## Every ability of every champion at three moments (640x360 each), for contact sheets.
func _kits(game: Game, rig: CameraRig) -> void:
	var only: String = String(NetworkManager.launch_options.get("kit", ""))
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		champion.global_position = Vector3(-40.0 + 2.0 * champion.net_id, 0.0, 9.0)
		champion.max_health = 9000.0
	await _look(rig, Vector3(0.0, 0.6, 0.0), 15.0)
	for hero: Champion in game.champions:
		var id: String = String(hero.data.id)
		if only != "" and not only.contains(id):
			continue
		var foe: Champion = null
		for other: Champion in game.champions:
			if other.team != hero.team:
				foe = other
				break
		hero.level = 11
		hero.ability_ranks = PackedInt32Array([1, 1, 1, 1])
		for slot: int in range(4):
			hero.health = hero.max_health
			foe.health = foe.max_health
			hero.mana = hero.max_mana
			hero.global_position = Vector3(-2.6, 0.0, 0.0)
			foe.global_position = Vector3(1.4, 0.0, 0.0)
			hero.visual.rotation.y = -PI * 0.5
			await _wait(0.15)
			var answer: String = hero.try_cast(slot, foe.global_position, foe.net_id)
			if answer != "":
				_results.append("KIT %s %d refused: %s" % [id, slot, answer])
			var clock: int = Time.get_ticks_msec()
			var moments: Array = [160, 480, 900] if slot < 3 else [220, 680, 1150]
			if id == "oran" and slot >= 2:  # Both arrive late.
				moments = [420, 760, 1180] if slot == 2 else [620, 1080, 1720]
			if id == "rotem" and slot in [1, 3]:  # Aria takes her time.
				moments = [430, 1450, 2350] if slot == 1 else [600, 1000, 1500]
			for k: int in range(3):
				while Time.get_ticks_msec() - clock < moments[k]:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var image: Image = get_viewport().get_texture().get_image()
				image.resize(960, 540, Image.INTERPOLATE_BILINEAR)
				image.save_jpg("%s/kit_%s_%d_%d.jpg" % [_dir, id, slot, k], 0.88)
			await _wait(0.55)
			hero.order_stop()
		if hero.data.passive is WalkChargePassive:
			# Fully charged, walking with warm shoulders, and the ram itself.
			for scene: int in range(3):
				hero.global_position = Vector3(-2.6 if scene < 2 else 0.1, 0.0, 0.0)
				hero.passive_stacks = hero.data.passive.max_stacks if scene != 1 else 0
				hero.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
				hero.mana = hero.max_mana
				if scene == 1:
					hero.order_move(Vector3(3.0, 0.0, -2.0))
					hero.try_cast(1, foe.global_position, foe.net_id)
				elif scene == 2:
					hero.order_attack(foe)
				await _wait([0.6, 0.45, 0.30][scene])
				for k: int in range(3):
					await RenderingServer.frame_post_draw
					var image: Image = get_viewport().get_texture().get_image()
					image.resize(640, 360, Image.INTERPOLATE_BILINEAR)
					image.save_jpg("%s/kit_%s_%d_%d.jpg" % [_dir, id, 4 + scene, k], 0.88)
					await _wait(0.10)
				hero.order_stop()
				await _wait(0.3)
		hero.global_position = Vector3(-40.0 + 2.0 * hero.net_id, 0.0, 9.0)
		foe.global_position = Vector3(-40.0 + 2.0 * foe.net_id, 0.0, 9.0)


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
	await _wait(0.25)
	hero.global_position = Vector3(-1.2, 0.0, 0.0)
	await _wait(0.12)
	await _save("story_respawn")
	await _wait(0.6)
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
		if not Sfx.has(sound):
			missing.append(sound)
	_results.append("STORY missing sounds: %s" % [missing])


## The markers on the ground: aiming, range, the marked enemy, the enemy tower and a click.
func _aim(game: Game, rig: CameraRig) -> void:
	var input: PlayerController = game.get_node("PlayerController") as PlayerController
	var hero: Champion = game.local_champion
	input.set_process(false)
	hero.global_position = Vector3(-4.0, 0.0, 0.0)
	hero.order_stop()
	await _look(rig, Vector3(-1.0, 0.0, 0.0), 21.0)
	input._aim_time = 1.0
	var shown: Dictionary = {}
	for id: StringName in ChampionDB.IDS:
		for ability: AbilityData in ChampionDB.get_champion(id).abilities:
			var shape: String = "cone" if ability is ConeAbility else str(ability.targeting)
			if shown.has(shape) or ability.targeting == AbilityData.Targeting.NONE:
				continue
			shown[shape] = true
			input._update_indicators(hero)
			input._aim_time = 1.0
			input._show_aim(hero, ability, hero.global_position + Vector3(6.0, 0.0, 1.5))
			await _wait(0.35)
			await _save("aim_" + shape)
	for other: Champion in game.champions:
		if other.team != hero.team:
			other.brain = null
			other.order_stop()
			other.global_position = Vector3(1.0, 0.0, 1.0)
			input.hovered = other
			break
	await _wait(0.2)
	input._update_indicators(hero)
	input._marked_time = 1.0
	input._update_indicators(hero)
	Fx.click_marker(game.local_fx, Vector3(-1.5, 0.0, -2.5), Color(0.4, 1.0, 0.5, 0.95))
	await _wait(0.12)
	await _save("aim_marked")
	input.hovered = null
	for structure: Entity in game.structures:
		if structure is Tower and structure.team != hero.team:
			hero.global_position = structure.global_position + Vector3(-9.0, 0.0, 1.0)
			await _look(rig, structure.global_position + Vector3(-6.0, 0.0, 0.0), 24.0)
			input._update_indicators(hero)
			await _save("aim_tower")
			break
	input.set_process(true)


## The real keys and a real pointer: A shows the range, a slot under the pointer shows its own, and the table stays while Tab is held.
## Two quests, one of them done, and an augment that waits on the battlefield.
func _quests(game: Game, hud: CanvasLayer) -> void:
	hud.visible = true
	var hero: Champion = game.local_champion
	for other: Champion in game.champions:
		other.brain = null
		other.order_stop()
	hero.augment_offer = PackedStringArray()
	hero.augment_round = 99
	hero.blink_to(Vector3(-6.0, 0.0, 0.0))
	hero.gain_augment("shield_of_the_herd")
	hero.gain_augment("hunting_season")
	(hero.get_perk(&"shield_of_the_herd") as AugmentPerks.Quest).go_on(hero, 6200.0)
	(hero.get_perk(&"hunting_season") as AugmentPerks.Quest).go_on(hero, 9.0)
	await _wait(1.0)
	await _save("quests_running")
	(hero.get_perk(&"hunting_season") as AugmentPerks.Quest).go_on(hero, 9.0)
	await _wait(0.5)
	await _save("quests_complete")
	hero.augment_offer = PackedStringArray(["echo", "meteor", "colossus"])
	await _wait(4.0)
	await _save("quests_waiting")
	(hud as HUD)._augments.toggle()
	await _wait(0.25)
	await _save("quests_refused")
	hero.blink_to(Arena.fountain_position(hero.team) + Vector3(0.0, 0.0, 14.0))
	await _wait(1.5)
	await _save("quests_base")


func _ranges(game: Game, hud: CanvasLayer, rig: CameraRig) -> void:
	var input: PlayerController = game.get_node("PlayerController") as PlayerController
	var hero: Champion = game.local_champion
	for other: Champion in game.champions:
		other.brain = null
		other.order_stop()
	hero.global_position = Vector3(-4.0, 0.0, 0.0)
	hero.order_stop()
	for slot: int in range(4):
		hero.ability_ranks[slot] = 1
	await _look(rig, Vector3(-4.0, 0.0, 0.0), 21.0)
	hud.visible = true
	get_viewport().notification(Node.NOTIFICATION_VP_MOUSE_ENTER)  # The real mouse is elsewhere.
	await _press("attack_move", true)
	await _press("attack_move", false)
	await _wait(0.4)
	print("REACH after A: mode %d, ring %s, radius %.2f" % [input.mode, input._range_ring.visible, input._range_ring.scale.x * 0.5])
	await _save("reach_attack")
	input.mode = PlayerController.Mode.NORMAL
	var slots: Array[AbilitySlot] = hud._slots
	for i: int in range(slots.size()):
		await _point(slots[i].get_global_rect().get_center())
		slots[i]._inside = true  # The tooltip asks where the real mouse is, and that one is elsewhere.
		await _wait(0.3)
		print("REACH slot %d: preview %d, ring %s, radius %.1f" % [i, input.preview, input._range_ring.visible, input._range_ring.scale.x * 0.5 - Fx.MARK_MARGIN])
		await _save("reach_slot_%d" % i)
		slots[i]._inside = false
	await _point((hud._attack_cells[0] as Control).get_global_rect().get_center())
	await _wait(0.4)
	print("REACH attack number: preview %d, ring %s" % [input.preview, input._range_ring.visible])
	await _point(Vector2(300, 200))
	await _wait(0.3)
	print("REACH nothing: preview %d, ring %s" % [input.preview, input._range_ring.visible])
	await _press("scoreboard", true)
	await _wait(0.5)
	var held: bool = hud._scoreboard_modal.visible
	await _press("scoreboard", false)
	await _wait(0.2)
	print("REACH table: held %s, after %s" % [held, hud._scoreboard_modal.visible])


func _press(action: String, down: bool) -> void:
	var key: InputEventKey = InputMap.action_get_events(action)[0].duplicate() as InputEventKey
	key.pressed = down
	Input.parse_input_event(key)
	await _wait(0.05)


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = get_viewport().get_screen_transform() * at
	motion.global_position = motion.position
	for turn: int in range(3):  # The first one only closes the last tooltip.
		get_viewport().push_input(motion, false)
		await _wait(0.03)
	await _wait(0.1)


## Walks the hero along the lane and checks how evenly he moves from one drawn frame to the next.
func _smoothness(game: Game, label: String) -> void:
	var hero: Champion = game.local_champion
	var rig: CameraRig = game.camera_rig
	rig.set_process(true)
	rig.locked = true
	Engine.max_fps = 144
	if multiplayer.is_server():
		hero.blink_to(Vector3(-22.0, 0.0, 2.0))  # Away from the gate, which throws heroes to the front.
	game.cmd_move.rpc_id(1, hero.global_position + Vector3(-signf(hero.global_position.x) * 26.0, 0.0, 0.0))
	await _wait(1.0)
	var speeds: Array[float] = []
	var jumps: Array[float] = []
	var last: Vector3 = hero.visual.global_position
	var last_screen: Vector2 = rig.camera.unproject_position(last)
	var end: int = Time.get_ticks_msec() + 2600
	while Time.get_ticks_msec() < end:
		await RenderingServer.frame_pre_draw
		var here: Vector3 = hero.visual.global_position
		var screen: Vector2 = rig.camera.unproject_position(here)
		speeds.append(Vector2(here.x - last.x, here.z - last.z).length() / maxf(get_process_delta_time(), 0.0001))
		jumps.append((screen - last_screen).length())
		last = here
		last_screen = screen
	Engine.max_fps = 0
	print("walk %s: move speed %.2f, velocity %.2f, first frames %s" % [label, hero.get_move_speed(), hero.net_velocity.length(), speeds.slice(100, 124)])
	speeds.sort()
	jumps.sort()
	var middle: float = speeds[speeds.size() / 2]
	print("FPS smooth_%s: frames=%d speed=%.2f slowest1%%=%.2f fastest1%%=%.2f largest_screen_step=%.2fpx p99_screen_step=%.2fpx" % [label, speeds.size(), middle,
			speeds[int(speeds.size() * 0.01)], speeds[int(speeds.size() * 0.99)], jumps[-1], jumps[int(jumps.size() * 0.99)]])


## Golden peanuts: the announcement, in the air, on the ground, and one that somebody takes.
## A hero feeds a little mammoth until it is one peanut too many.
func _pilons(game: Game, rig: CameraRig) -> void:
	while game.champions.any(func(c: Champion) -> bool: return c.carried):
		await _wait(0.2)
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		if champion != game.local_champion:
			champion.blink_to(Vector3(40.0 * Arena.team_sign(champion.team), 0.0, 0.0))
	var me: Champion = game.local_champion
	me.augment_offer = PackedStringArray()
	me.blink_to(Vector3(-4.0, 0.0, 1.0))
	await _wait(0.3)
	me.order_move(Vector3(-2.0, 0.0, 1.0))
	var herd: Pilons = game.pilons
	herd.places[2] = Vector3(1.0, 0.0, 2.2)
	herd.places[3] = Vector3(12.0, 0.0, -6.0)
	await _look(rig, Vector3(0.0, 0.0, 1.0), float(NetworkManager.launch_options.get("dist", 13.0)))
	await _wait(1.0)
	await _save("pilons_0")
	for k: int in range(1, Pilons.FULL + 1):
		herd.hand_out(me)
		while not herd.feed(me, 2):
			await _wait(0.05)
		await _wait(Pilons.FLIGHT * 0.5)
		if k == 1:
			await _save("pilons_1")
		await _wait(Pilons.FLIGHT * 0.5 + 0.2)
		if k == 1:
			await _save("pilons_2")
		await _wait(0.75)
		if k in [1, 5]:
			await _save("pilons_%d" % (3 if k == 1 else 4))
	await _wait(0.3)
	await _save("pilons_5")
	while herd.get_children().filter(func(node: Node) -> bool: return node is PoroCritter).size() < 10:
		await _wait(0.02)
	await _wait(0.12)
	await _save("pilons_6")
	await _wait(1.0)
	await _save("pilons_7")
	me.order_move(Vector3(6.0, 0.0, 4.0))
	await _look(rig, Vector3(3.0, 0.0, 2.0), 13.0)
	await _wait(1.2)
	await _save("pilons_8")


func _rain(game: Game, rig: CameraRig) -> void:
	while game.champions.any(func(c: Champion) -> bool: return c.carried):
		await _wait(0.2)
	var place: int = 0
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		var side: float = -1.0 if champion.team == GameConst.TEAM_BLUE else 1.0
		champion.blink_to(Vector3(side * (15.0 + 1.5 * (place % 3)), 0.0, -6.0 + 3.0 * (place / 2)))
		place += 1
	var me: Champion = game.local_champion
	me.augment_offer = PackedStringArray()
	me.blink_to(Vector3(-3.0, 0.0, 5.0))
	game.rain.begin(0.0)
	await _look(rig, Vector3(0.0, 0.0, 0.0), float(NetworkManager.launch_options.get("dist", 27.0)))
	await _wait(1.4)
	await _save("rain_0")
	while game.game_time < game.rain.starts_at + 0.9:
		await _wait(0.02)
	await _save("rain_1")
	while game.game_time < game.rain.starts_at + PeanutRain.SHOWER + 1.2:
		await _wait(0.02)
	await _save("rain_2")
	var goal: Vector3 = game.rain.nearest(me.global_position, 99.0)
	me.order_move(goal)
	while game.rain.nearest(goal, 0.1) != Vector3.INF:
		await _wait(0.01)
	await _wait(0.07)
	await _save("rain_3")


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
	var view: RID = get_viewport().get_viewport_rid()
	var gpu: float = 0.0  # What the graphics chip needs for one picture, also when the screen allows no more than 60.
	RenderingServer.viewport_set_measure_render_time(view, true)
	var glass: Node = Game.current.arena.get("_mirror") if Game.current else null
	var mirror: SubViewport = glass.get("_view") if glass else null
	if mirror:
		RenderingServer.viewport_set_measure_render_time(mirror.get_viewport_rid(), true)
	var start: int = Time.get_ticks_usec()
	var last: int = start
	while last - start < int(seconds * 1000000.0):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
		if mirror:
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(mirror.get_viewport_rid())
		last = now
	gpu /= float(times.size())
	times.sort()
	var total: float = 0.0
	for t: float in times:
		total += t
	_results.append("FPS %s: avg=%.0f p99_frame=%.1fms gpu=%.2fms draws=%d prims=%d" % [label, 1000.0 * times.size() / total,
			times[int(times.size() * 0.99)], gpu,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


## Renders every champion on a transparent background: a head shot and a full body picture.
## tools/make_ui_art.py turns them into the framed portraits used by the interface.
## A small photo studio with its own light and camera.
func _studio() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_8X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color(0, 0, 0, 0)
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color(0.62, 0.70, 0.95)
	world.environment.ambient_light_energy = 0.42
	world.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	viewport.add_child(world)
	var camera := Camera3D.new()
	viewport.add_child(camera)
	for spec: Array in [[Vector3(-38, 152, 0), Color(1.0, 0.93, 0.82), 1.35], [Vector3(-12, -28, 0), Color(0.5, 0.75, 1.0), 1.7], [Vector3(-10, 62, 0), Color(1.0, 0.72, 0.45), 0.9]]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = spec[0]
		light.light_color = spec[1]
		light.light_energy = spec[2]
		light.shadow_enabled = is_equal_approx(spec[2], 1.35)
		viewport.add_child(light)
	return viewport


## Every clip of one hero at a few moments, each from the front and from the camera of the game.
func _poses(id: StringName) -> void:
	var viewport: SubViewport = _studio()
	viewport.size = Vector2i(460, 460)
	var camera: Camera3D = viewport.find_children("*", "Camera3D", true, false)[0]
	camera.fov = 30.0
	var other: String = NetworkManager.launch_options.get("model", "")  # Somebody who is no hero, such as Yogev.
	var model := (ChampionDB.get_champion(id).model_scene if other == "" else load("res://entities/champion/models/%sModel.tscn" % other) as PackedScene).instantiate() as RiggedChampionModel
	viewport.add_child(model)
	await get_tree().process_frame
	model.set_process(false)
	for clip: String in model.anim.get_animation_list():
		model.anim.play(clip, 0.0)
		for part: float in [0.12, 0.4, 0.7]:
			model.anim.seek(part * model.anim.current_animation_length, true)
			model.anim.pause()
			await get_tree().process_frame
			for cloth: SpringBoneSimulator3D in model._cloths:  # The jump from one pose to the next is no wind.
				cloth.reset()
			for view: String in ["front", "back"]:
				camera.global_position = Vector3(-2.2, 2.1, -5.6) if view == "front" else Vector3(1.6, 5.4, 5.0)
				camera.look_at(Vector3(0.0, 1.15, 0.0))
				for i: int in range(3):
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				viewport.get_texture().get_image().save_png("%s/pose_%s_%d_%s.png" % [_dir, clip.validate_filename(), roundi(part * 100.0), view])
	viewport.queue_free()


## Two copies: --shot-list=partner --fog --wait-client --hero=edgy --port=N and --shot-list=partner --fog --join=127.0.0.1 --port=N.
## Edgy calls Yogev in the dark, then the guest comes near, then he calls him again before the eyes of the guest.
func _partner_spot(hero: Champion) -> Vector3:
	return Vector3(12.0 * Arena.team_sign(hero.team), 0.0, 0.0)


func _partner_host(game: Game) -> void:
	var hero: Champion = game.local_champion
	var guest: Champion = null
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		if champion.owner_peer_id > 1:
			guest = champion
	print("PARTNER host: hero %s team %d, guest team %d" % [hero.data.id, hero.team, guest.team])
	hero.level = 11
	hero.ability_ranks = PackedInt32Array([1, 1, 1, 1])
	await _wait(4.0)  # Everybody has landed.
	hero.global_position = _partner_spot(hero)
	await _wait(1.0)
	hero.mana = hero.max_mana
	print("PARTNER host: dark cast '%s' at %.1f" % [hero.try_cast(3, hero.global_position + Vector3.RIGHT, -1), game.game_time])
	await _wait(2.5)
	guest.blink_to(_partner_spot(hero) + Vector3(-7.0 * Arena.team_sign(hero.team), 0.0, 0.0))
	print("PARTNER host: guest comes at %.1f" % game.game_time)
	await _wait(6.0)
	hero.cooldown_ends[3] = 0.0
	hero.mana = hero.max_mana
	print("PARTNER host: bright cast '%s' at %.1f" % [hero.try_cast(3, hero.global_position + Vector3.RIGHT, -1), game.game_time])
	await _wait(1.0)
	hero.order_move(_partner_spot(hero) + Vector3(0.0, 0.0, 3.0))
	await _wait(1.5)
	hero.statuses.shield = 0.0
	hero.shield = 0.0
	print("PARTNER host: shield gone at %.1f" % game.game_time)
	await _wait(6.0)


func _partner_guest() -> void:
	while Game.current == null or Game.current.phase != Game.Phase.PLAYING or LoadingScreen.current != null or Game.current.local_champion == null:
		await _wait(0.1)
	var game: Game = Game.current
	var hero: Champion = game.champions.filter(func(c: Champion) -> bool: return c.data.id == &"edgy" and c.team != game.local_team())[0]
	var spot: Vector3 = _partner_spot(hero)
	(game.get_node("HUD") as CanvasLayer).visible = false
	await _look(game.camera_rig, spot + Vector3(0.0, 0.6, 0.0), 15.0)
	var before: String = ""
	var strange: Dictionary = {}
	var shots: int = 0
	var end: int = Time.get_ticks_msec() + 26000
	while Time.get_ticks_msec() < end and is_instance_valid(game) and Game.current == game:
		await get_tree().process_frame
		var friend := hero.get_node_or_null("Companion") as Companion
		var state: String = "hero %s, Yogev %s" % ["seen" if game.sight.shows(hero) and hero.visible else "dark",
				"nowhere" if friend == null else "%s, glass %s" % ["seen" if friend.visible else "hidden", friend._glass]]
		if not game.sight.shows(hero):
			for effect: Node in game.local_fx_root().get_children():
				if effect is Node3D and (effect as Node3D).global_position.distance_to(spot) < 6.0:
					strange[effect.get_class() + " " + effect.name.left(12)] = true
		if state != before:
			before = state
			print("PARTNER guest %.1f: %s, %.1f left" % [game.game_time, state, friend.left if friend else 0.0])
			await _wait(0.35)
			shots += 1
			await _save("guest_%d" % shots)
	print("PARTNER guest: effects seen in the dark: %s" % [strange.keys()])
	get_tree().quit()


## Yogev: lands, runs along, his glass breaks, he leaves.
func _companion(game: Game, rig: CameraRig) -> void:
	var hero: Champion = null
	for champion: Champion in game.champions:
		champion.brain = null
		champion.order_stop()
		champion.global_position = Vector3(-40.0 + 2.0 * champion.net_id, 0.0, 9.0)
		if champion.data.id == &"edgy":
			hero = champion
	hero.look = int(NetworkManager.launch_options.get("look", "0"))
	hero.level = 11
	hero.ability_ranks = PackedInt32Array([1, 1, 1, 1])
	hero.mana = hero.max_mana
	var middle := Vector3(float(NetworkManager.launch_options.get("at", "0")), 0.0, 0.0)  # Effects belong to him, not to the middle of the map.
	var start: Vector3 = middle + Vector3(-2.0, 0.0, 0.0)
	await _look(rig, Vector3(float(NetworkManager.launch_options.get("watch", str(middle.x))), 0.6, 0.0), 15.0)
	for attempt: int in range(40):  # He may still be on his flight to the bridge, which would carry him away again.
		hero.order_stop()
		hero.global_position = start
		await _wait(0.4)
		if hero.global_position.distance_to(start) < 0.2:
			break
	hero.visual.rotation.y = -PI * 0.5
	game.sight.set_physics_process(false)  # Nobody comes into sight or leaves it; with --dark he stays unseen all the time.
	hero.visible = not NetworkManager.launch_options.has("dark")
	if NetworkManager.launch_options.has("speed"):
		await _measure("alone", 2.0)
	_results.append("COMPANION cast '%s'" % hero.try_cast(3, Vector3(4.0, 0.0, 0.0), -1))
	if NetworkManager.launch_options.has("speed"):
		await _measure("with him, landing and broken glass", 1.6)
		hero.statuses.shield = 0.0
		hero.shield = 0.0
		await _measure("after the glass", 1.0)
		return
	var steps: Array = [[0.12, "falls"], [0.16, "lands"], [0.5, "stands"], [0.9, "runs"], [0.5, "turns"], [0.5, "broken"], [1.5, "still"], [-0.05, "leaves"], [0.5, "gone"]]
	for step: Array in steps:
		if step[0] < 0.0:  # The clock of the match runs slower than ours while pictures are saved.
			while hero.get_node_or_null("Companion") != null and (hero.get_node("Companion") as Companion).left > step[0]:
				await get_tree().process_frame
		else:
			await _wait(step[0])
		await _save("companion_" + step[1])
		var friend := hero.get_node_or_null("Companion") as Companion
		_results.append("COMPANION %s at %.1f, hero shown %s, friend shown %s, %.1f left" % [step[1], game.game_time, hero.visual.is_visible_in_tree(), friend != null and friend.visible, friend.left if friend else 0.0])
		match step[1]:
			"stands":
				hero.order_move(middle + Vector3(5.0, 0.0, 0.0))
			"runs":
				hero.order_move(middle + Vector3(-1.0, 0.0, 1.0))
			"turns":
				hero.statuses.shield = 0.0
				hero.shield = 0.0
	await _wait(1.0)
	_results.append("COMPANION left behind: %s" % [hero.get_node_or_null("Companion") != null])


## Every hero in every colour, on one sheet.
func _all_looks() -> void:
	var viewport: SubViewport = _studio()
	viewport.size = Vector2i(300, 400)
	var camera: Camera3D = viewport.find_children("*", "Camera3D", true, false)[0]
	camera.fov = 26.0
	var sheet := Image.create(300 * ChampionDB.IDS.size(), 400 * SkinDB.PER_HERO, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.36, 0.42, 0.55))
	for column: int in range(ChampionDB.IDS.size()):
		for look: int in range(SkinDB.PER_HERO):
			var model := ChampionDB.get_champion(ChampionDB.IDS[column]).model_scene.instantiate() as RiggedChampionModel
			model.look = look
			viewport.add_child(model)
			await get_tree().process_frame
			model.set_process(false)
			model.anim.play("idle")
			model.anim.seek(0.35, true)
			model.anim.pause()
			await get_tree().process_frame
			var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
			var head: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head"))).origin
			var target := Vector3(0.0, head.y * 0.70, 0.0)
			camera.global_position = target + Vector3(-0.42, 0.10, -0.90).normalized() * head.y * 4.5
			camera.look_at(target)
			for i: int in range(3):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var picture: Image = viewport.get_texture().get_image()
			picture.convert(Image.FORMAT_RGBA8)
			sheet.blend_rect(picture, Rect2i(0, 0, 300, 400), Vector2i(300 * column, 400 * look))
			model.queue_free()
			await get_tree().process_frame
	sheet.save_png(_dir + "/looks.png")
	viewport.queue_free()


func _portraits() -> void:
	var viewport: SubViewport = _studio()
	var camera: Camera3D = viewport.find_children("*", "Camera3D", true, false)[0]
	for id: StringName in ChampionDB.IDS:
		var model := ChampionDB.get_champion(id).model_scene.instantiate() as RiggedChampionModel
		viewport.add_child(model)
		await get_tree().process_frame
		model.set_process(false)
		model.anim.play("idle")
		model.anim.seek(0.35, true)
		model.anim.pause()
		await get_tree().process_frame
		var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		var head: Vector3 = (skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("head"))).origin
		for full: bool in [false, true]:
			viewport.size = Vector2i(900, 1200) if full else Vector2i(768, 768)
			camera.fov = 26.0
			var target: Vector3 = Vector3(0.0, head.y * 0.70, 0.0) if full else head + Vector3(0.0, 0.30, 0.0)
			var distance: float = head.y * 4.3 if full else head.y * 2.05
			camera.global_position = target + Vector3(-0.42, 0.10, -0.90).normalized() * distance
			camera.look_at(target)
			for i: int in range(4):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			viewport.get_texture().get_image().save_png("%s/%s_%s.png" % [_dir, id, "full" if full else "head"])
		model.queue_free()
		await get_tree().process_frame
	viewport.queue_free()


func _spawn_lineup(game: Game) -> Array[Node3D]:
	var models: Array[Node3D] = []
	for i: int in range(ChampionDB.IDS.size()):
		var data: ChampionData = ChampionDB.get_champion(ChampionDB.IDS[i])
		var model: Node3D = data.model_scene.instantiate() as Node3D
		game.add_child(model)
		model.position = Vector3((float(i) - 3.5) * 2.0, 0.0, -4.5)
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


## The real end of a match: the red base falls while the blue team stands around it.
func _finale(game: Game, hud: CanvasLayer, rig: CameraRig) -> void:
	_past_matches(String(game.local_champion.champion_id))
	for champion: Champion in game.champions:
		champion.deeds = {"siege": randf_range(800.0, 9000.0), "control": randf_range(6.0, 70.0), "life": randf_range(60.0, 280.0), "relics": randi_range(0, 5), "multi": 3.0, "towers": 1.0}
		champion.damage_dealt = randf_range(9000.0, 36000.0)
		champion.damage_taken = randf_range(9000.0, 41000.0)
		champion.healing_done = randf_range(300.0, 9000.0)
		champion.creep_score = randi_range(8, 60)
		champion.gold_earned = randi_range(8000, 14000)
	hud.visible = true
	rig.set_process(true)
	var place: int = 0
	for champion: Champion in game.champions:
		champion.kills = 2 + (champion.net_id * 7) % 9
		champion.deaths = 1 + (champion.net_id * 5) % 6
		champion.assists = (champion.net_id * 3) % 11
		if champion.team == GameConst.TEAM_BLUE:
			champion.global_position = Arena.nexus_position(GameConst.TEAM_RED) + Vector3(-4.8, 0.0, -4.0 + 2.1 * place)
			champion.net_position = champion.global_position
			place += 1
	await _wait(1.0)
	for structure: Entity in game.structures:
		if structure is Nexus and structure.team == GameConst.TEAM_RED:
			structure.die(null)
	if NetworkManager.launch_options.has("smooth"):  # No pictures, they cost time: only how evenly it runs.
		await _hitches("finale", 7.0)
		return
	var speeds: Array[float] = []
	for shot: int in range(8):
		await _wait([0.25, 0.5, 0.55, 0.6, 0.6, 0.9, 1.4, 1.4][shot])
		speeds.append(snappedf(Engine.time_scale, 0.01))
		await _save("finale_%d" % shot)
	await _wait(3.5)
	await _save("finale_scores")
	(hud as HUD)._game_over_modal._turn_to((hud as HUD)._game_over_modal._progress)
	await _wait(2.6)
	await _save("finale_progress")
	print("FINALE speeds ", speeds, " mvp ", game.mvp.player_name if game.mvp else "nobody")
	await _measure("finale", 1.5)


## Every sticker over a head, the two wheels and the signals on the ground.
func _wheel(game: Game, hud: HUD, rig: CameraRig) -> void:
	hud.visible = true
	var i: int = 0
	for c: Champion in game.champions:
		c.brain = null
		c.augment_offer = []
		c.blink_to(Vector3(-7.5 + 5.0 * float(i % 4), 0.0, 4.0 * float(i / 4) - 1.0))
		i += 1
	await _look(rig, Vector3(0.0, 0.0, 0.5), 21.0)
	for n: int in range(mini(StickerDB.IDS.size(), game.champions.size())):
		game.champions[n].next_sticker_time = 0.0
		game.show_sticker(game.champions[n], n)
	await _wait(0.6)
	await _save("wheel_heads")
	await _wait(2.6)
	for type: int in GameConst.PingType.values():
		game._rpc_ping("Shots", game.local_champion.team, type, Vector3(-9.0 + 3.0 * float(type), 0.0, -1.0 + 1.5 * float(type % 2)))
	await _wait(0.5)
	await _save("wheel_signals")
	var wheel: RadialMenu = hud._radial
	for key: StringName in [&"ping", &"taunt"]:
		wheel._wheel = key
		wheel._center = Vector2(640.0, 330.0)
		wheel._spread()
		await _wait(0.1)
		wheel.set_process(false)
		wheel._open = 1.0
		wheel._pick = 1
		wheel._grow[1] = 1.0
		wheel.visible = true
		wheel.queue_redraw()
		await _wait(0.05)
		await _save("wheel_%s" % key)
		wheel.set_process(true)
		wheel._close()
		await _wait(0.3)
	for words: Array in [["Yossi", GameConst.TEAM_BLUE, "all in at the next elephant?"], ["Dana", GameConst.TEAM_RED, "we can read this, you know"], ["Shots", GameConst.TEAM_BLUE, "\u05d9\u05d0\u05dc\u05dc\u05d4, \u05db\u05d5\u05dc\u05dd \u05d1\u05d9\u05d7\u05d3!"]]:
		NetworkManager.chat_received.emit(words[0], words[1], words[2])
	hud._chat.open()
	await _wait(0.4)
	await _save("wheel_chat")
	hud._chat.close()


## Numbers of a critical strike, of a kill and of a last hit.
func _feel(game: Game, hud: HUD, rig: CameraRig) -> void:
	hud.visible = true
	for c: Champion in game.champions:
		c.brain = null
	var hero: Champion = game.local_champion
	var foe: Champion = game.champions.filter(func(c: Champion) -> bool: return c.team != hero.team)[0]
	hero.blink_to(Vector3(-2.0, 0.0, 1.0))
	foe.blink_to(Vector3(1.2, 0.0, 0.4))
	await _look(rig, Vector3(0.0, 0.0, 0.0), 17.0)
	await _wait(0.8)
	hero.critting = true
	game.on_damage_dealt(hero, foe, 312.0, GameConst.DamageType.PHYSICAL, false)
	hero.critting = false
	await _wait(0.12)
	await _save("feel_crit")
	game.on_damage_dealt(hero, foe, 148.0, GameConst.DamageType.MAGIC, true)
	game._send_float_text(1, foe.global_position + Vector3(0.0, 3.0, 0.0), "+300g", GameConst.COLOR_GOLD, 48)
	game._send_float_text(1, foe.global_position + Vector3(3.0, 1.0, 1.0), "+21g", GameConst.COLOR_GOLD, 36)
	await _wait(0.2)
	await _save("feel_kill")


## The arena from straight above, 144 x 81 metres. tools/make_map_art.py makes the picture of the minimap out of it.
func _map(game: Game, hud: HUD) -> void:
	hud.visible = false
	for entity: Entity in game.entities.values():
		entity.visible = false  # Towers fall; the map shows them with signs.
	var env: Environment = (game.arena.get_node("WorldEnvironment") as WorldEnvironment).environment
	game.arena.set_process(false)
	game.arena.set_daylight(0.45)
	env.volumetric_fog_enabled = false
	env.fog_enabled = false
	env.glow_enabled = false
	var above := Camera3D.new()
	above.projection = Camera3D.PROJECTION_ORTHOGONAL
	above.size = 81.0
	above.far = 200.0
	add_child(above)
	above.look_at_from_position(Vector3(0.0, 70.0, 0.0), Vector3.ZERO, Vector3.FORWARD)
	above.make_current()
	await _wait(0.6)
	await _save("map")


## Makes things happen and writes down what the voice of the arena says about them.
func _announcer(game: Game, hud: HUD) -> void:
	hud.visible = true
	var heard: Array[String] = []
	hud.announcer.said.connect(func(line: String) -> void: heard.append(line))
	var me: Champion = game.local_champion
	var foes: Array[Champion] = []
	var friend: Champion = null
	for c: Champion in game.champions:
		c.brain = null
		if c.team != me.team:
			foes.append(c)
		elif c != me:
			friend = c
	var hear := func(what: String, act: Callable, time: float) -> void:
		heard.clear()
		act.call()
		await _wait(time)
		print("ANNOUNCER %s -> %s" % [what, ", ".join(heard)])
	var slay := func(who: Champion, by: Entity) -> void:
		if who.dead:
			who.respawn()
		who.statuses.clear()
		who.take_damage(99999.0, GameConst.DamageType.TRUE, by)
	await hear.call("start of the match", func() -> void: pass, 5.0)
	await hear.call("first kill of the match, by me", func() -> void: slay.call(foes[0], me), 3.0)
	await hear.call("second kill right after it, nobody of them stands", func() -> void: slay.call(foes[1], me), 5.0)
	await hear.call("a friend falls", func() -> void: slay.call(friend, foes[0]), 3.0)
	await hear.call("I fall after a streak", func() -> void: slay.call(me, foes[0]), 3.5)
	me.respawn()
	for structure: Entity in game.structures.duplicate():
		if structure is Tower and structure.is_vulnerable() and not structure.dead:
			await hear.call("tower of team %d falls (mine is %d)" % [structure.team, me.team], func() -> void: structure.die(null), 4.0)
			break
	await hear.call("elephants", func() -> void: game.announce("The war elephants join the battle!", Color.WHITE, true, "elephants"), 4.0)


## Lists the frames that took too long, with the moment they happened, and the frame rate of every second.
func _hitches(label: String, seconds: float) -> void:
	var start: int = Time.get_ticks_usec()
	var last: int = start
	var frames: Array[int] = []
	frames.resize(int(seconds) + 1)
	var late: PackedStringArray = []
	while last - start < int(seconds * 1000000.0):
		await get_tree().process_frame
		var now: int = Time.get_ticks_usec()
		if now - last > 34000:
			late.append("%.2fs:%dms" % [(now - start) / 1000000.0, (now - last) / 1000])
		frames[mini(int((now - start) / 1000000.0), frames.size() - 1)] += 1
		last = now
	print("HITCHES %s: %s   fps per second %s" % [label, " ".join(late), frames])


## Notes what the music does and when, to compare with the tape.
func _watch_music() -> void:
	var start: int = Time.get_ticks_msec()
	var last: String = "-"
	var bus: int = AudioServer.get_bus_index("Music")
	print("MUSIC driver %s, speaker mode %d, %d pairs" % [AudioServer.get_driver_name(), AudioServer.get_speaker_mode(), AudioServer.get_bus_channels(0)])
	while is_inside_tree():
		var now: String = Music.playing if Music.playing != "battle" else "battle fight %.1f peril %.1f" % [Music.heat[1], Music.heat[2]]
		now += " muffled" if Music._muffled > 0.5 else ""
		if now != last:
			print("MUSIC %5.1f s  %s  (level %.0f dB)" % [float(Time.get_ticks_msec() - start) / 1000.0, now, AudioServer.get_bus_peak_volume_left_db(bus, 0)])
			last = now
		await get_tree().create_timer(0.5, true, false, true).timeout


## Walks through everything the music reacts to.
func _music(game: Game, hud: CanvasLayer, rig: CameraRig) -> void:
	hud.visible = true
	rig.set_process(true)
	var hero: Champion = game.local_champion
	await _wait(4.0)
	for other: Champion in game.champions:
		if other.team != hero.team:
			hero.global_position = other.global_position + Vector3(-6.0, 0.0, 0.0)
			hero.net_position = hero.global_position
	await _wait(5.0)
	for structure: Entity in game.structures:
		if structure is Nexus and structure.team == hero.team:
			structure.health = structure.max_health * 0.5
	await _wait(5.0)
	hero.die(null)
	await _wait(3.0)
	game._rpc_moment("penta", hero.net_id)
	await _wait(5.0)


## Which recordings this copy of the game has, to compare two copies that met in a lobby.
func _print_shelf() -> void:
	if NetworkManager.launch_options.has("voices") or NetworkManager.launch_options.has("shelf"):
		var lines: PackedStringArray = []
		for key: String in Voices._shelf:
			lines.append("%s@%d%s" % [key, Voices.time_of(key), "" if Voices.has(key) else "(deleted)"])
		lines.sort()
		print("SHELF %d: %s" % [lines.size(), " ".join(lines)])


## The booth with a line in every state, and the list of whoever approves.
func _approvals() -> void:
	var probe: Node = (load("res://tests/VoiceProbe.gd") as GDScript).new()
	for moment: String in ["pick", "kill", "multi", "ult"]:
		Voices.record("yakir/" + moment, probe._tone(300.0 + moment.length() * 50.0))
	for key: String in ["yakir/kill", "yakir/multi", "yakir/ult"]:
		Voices.send(key)
	if VoiceSeal.can_seal():
		for line: Array in [["yakir/ult", "Dana", 520.0], ["oran/death", "עמית", 610.0], ["duckduck/victory", "Sixteen letters!", 700.0], ["nissim/taunt", "Noa", 730.0]]:
			Voices._put_waiting({"key": line[0], "time": 1000 + int(line[2]), "by": line[1], "data": Voices._squeeze(probe._tone(line[2]))})
	else:
		Voices._settle([VoiceSeal.fingerprint(Voices._packed("yakir/multi"))])
	probe.free()
	get_tree().current_scene.call("_on_voices")
	await _wait(0.4)
	var booth := get_tree().root.find_children("*", "VoiceBooth", true, false)[0] as VoiceBooth
	booth._choose("yakir")
	await _wait(0.5)
	await _save("approvals_booth")
	if VoiceSeal.can_seal():
		booth._open_inbox()
		await _wait(0.4)
		await _save("approvals_list")
		booth._decide(Voices.waiting_lines()[0], true)
		await _wait(0.4)
		await _save("approvals_after")
	booth.close()


## Records every line of a hero in the booth. The files 0.wav, 1.wav ... of `folder` stand in for the microphone.
func _booth(folder: String) -> void:
	get_tree().current_scene.call("_on_voices")
	await _wait(0.4)
	var booth := get_tree().root.find_children("*", "VoiceBooth", true, false)[0] as VoiceBooth
	booth._choose("amit")
	await _wait(0.3)
	await _save("booth_empty")
	for i: int in range(Voices.MOMENTS.size()):
		var moment: String = Voices.MOMENTS.keys()[i]
		var speech := AudioStreamWAV.load_from_file("%s/%d.wav" % [folder, i])
		booth.microphone.stand_in = speech.instantiate_playback()
		booth.microphone.stand_in.start()
		booth._on_record(moment)
		while booth._breath > 0.0 or booth.microphone.seconds < speech.get_length() + 0.4:
			await _wait(0.05)
			if i == 3 and booth.microphone.seconds > 1.0 and not FileAccess.file_exists(_dir + "/booth_recording.png"):
				await _save("booth_recording")
		var before: int = Time.get_ticks_msec()
		booth._on_record(moment)
		var clip: AudioStream = Voices.clip("amit/" + moment)
		print("BOOTH %s: spoken %.2f s, kept %.2f s, cleaned in %d ms" % [moment, speech.get_length(), clip.get_length() if clip else 0.0, Time.get_ticks_msec() - before])
		await _wait(0.9)
	await _save("booth")
	await _wait(1.5)
	booth._on_erase("pick")
	print("BOOTH pick after delete: ", Voices.has("amit/pick"))
	booth.close()
	await _wait(0.3)


## The page of past matches with made-up ones.
## Some matches a player has behind them, in memory only.
func _past_matches(hero: String) -> void:
	seed(9)
	var cards: Array = AugmentDB.AUGMENTS.keys()
	for i: int in range(14):
		cards.shuffle()
		Profile.note({"hero": hero if i % 3 > 0 else String(ChampionDB.IDS[i % 8]), "won": i % 5 < 3, "k": randi_range(2, 16), "d": randi_range(2, 12), "a": randi_range(5, 24), "best": i % 6 == 0,
				"mode": ["mayhem", "stampede"][i % 2], "cards": cards.slice(0, 4), "damage": randi_range(8000, 29000), "taken": randi_range(9000, 33000), "healed": randi_range(500, 5000), "multi": randi_range(1, 3),
				"towers": i % 2, "revenges": i % 3, "friends": i % 2, "peanuts": i % 2})


func _history() -> void:
	var menu: Variant = get_tree().current_scene
	menu._on_history()
	await _wait(0.4)
	await _save("history_empty")
	(menu._modal.get_child(1).get_child(0) as HistoryPanel).closed.emit()
	await _wait(0.2)
	seed(4)
	for i: int in range(17):
		MatchLog.sample.append({"when": int(Time.get_unix_time_from_system()) - (17 - i) * 21000, "mode": ["mayhem", "stampede", "aram"][i % 3 if i % 5 == 0 else 0], "hero": String(ChampionDB.IDS[[0, 7, 2, 7, 4][i % 5]]),
				"won": randf() < 0.6, "k": randi_range(2, 19), "d": randi_range(3, 14), "a": randi_range(8, 34), "level": randi_range(14, 18), "time": randi_range(540, 1400), "best": randf() < 0.25, "damage": randi_range(21000, 88000), "gold": 12000})
	_past_matches("duckduck")
	menu._on_history()
	await _wait(0.4)
	await _save("history")
	for tab: int in [1, 2]:
		(menu._modal.get_child(1).get_child(0) as HistoryPanel).turn_to(tab)
		await _wait(0.3)
		await _save("history_%d" % tab)
	MatchLog.sample.clear()
	(menu._modal.get_child(1).get_child(0) as HistoryPanel).closed.emit()
	await _wait(0.2)


## Everything that makes a hero speak.
func _voices(game: Game, hud: CanvasLayer, rig: CameraRig) -> void:
	hud.visible = true
	rig.set_process(true)
	rig.locked = true
	var me: Champion = game.local_champion
	var foe: Champion = null
	for other: Champion in game.champions:
		if other.team != me.team:
			foe = other
	print("VOICE    kill feed")
	game._rpc_kill_feed({"killer": me.player_name, "killer_team": me.team, "killer_champion": String(me.data.id), "victim": foe.player_name,
			"victim_team": foe.team, "victim_champion": String(foe.data.id), "assists": 0})
	await _wait(1.0)
	await _save("voice_card")
	await _wait(4.5)
	print("VOICE    T is pressed")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_T
	key.pressed = true
	Input.parse_input_event(key)
	await _wait(1.3)
	await _save("taunt")
	await _wait(2.5)
	print("VOICE    ultimate")
	game._rpc_ability_cast(me.net_id, 3, me.global_position)
	await _wait(0.5)
	print("VOICE    pentakill during the ultimate's line")
	game._rpc_moment("penta", me.net_id)
	await _wait(4.0)


func _mark(label: String) -> void:
	print("FILM %.2f %s" % [Engine.get_process_frames() / 60.0, label])


## Two friends against five, with every hero in the match.
func _film_lobby() -> void:
	_mark("lobby")
	for i: int in range(7):
		NetworkManager.request_add_bot(GameConst.TEAM_BLUE if i < 2 else GameConst.TEAM_RED)
		await _wait(0.12)
	var cast: Array[String] = ["erez", "duckduck", "stephen", "nissim", "rogo", "yakir", "edgy"]
	for id: int in NetworkManager.players.keys():
		if id != 1 and not cast.is_empty():
			NetworkManager.request_bot_champion(id, cast.pop_front())
	await _wait(2.2)
	_mark("lobby end")


## A real pentakill through the rules of the game, a dance, and the fall of the base.
func _film(game: Game, hud: CanvasLayer, rig: CameraRig) -> void:
	hud.visible = true
	rig.set_process(true)
	rig.locked = true
	var hero: Champion = game.local_champion
	hero.level = 11
	hero.ability_ranks = PackedInt32Array([3, 3, 3, 2])
	var foes: Array[Champion] = []
	for champion: Champion in game.champions:
		var red: bool = champion.team == GameConst.TEAM_RED
		if red:
			foes.append(champion)
		var place := Vector3(5.0 + 0.8 * (foes.size() % 2), 0.0, -4.5 + 1.8 * foes.size()) if red else Vector3(-6.0, 0.0, -2.0 + 2.0 * game.champions.find(champion))
		champion.global_position = place
		champion.net_position = place
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		for i: int in range(6):
			var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE if i < 3 else Minion.MinionType.CASTER, team)
			minion.global_position = Vector3(Arena.team_sign(team) * (2.0 if i < 3 else 4.5), 0.0, -2.5 + 2.5 * float(i % 3))
			minion.net_position = minion.global_position
	hero.order_move(Vector3(1.0, 0.0, 0.0))
	rig.target_distance = 17.0
	_mark("fight")
	await _wait(1.5)
	for i: int in range(5):
		var foe: Champion = null
		for other: Champion in foes:
			if not other.dead and (foe == null or hero.planar_distance_to_point(other.global_position) < hero.planar_distance_to_point(foe.global_position)):
				foe = other
		hero.health = hero.max_health
		hero.mana = hero.max_mana
		hero.order_attack(foe)
		await _wait(0.35)
		hero.try_cast([0, 2, 1, 0, 3][i], foe.global_position, foe.net_id)
		await _wait(0.45 if i < 4 else 0.7)
		hero.health = hero.max_health
		foe.take_damage(foe.max_health * 3.0, GameConst.DamageType.TRUE, hero)
		await _wait([0.6, 0.6, 1.3, 1.5, 2.6][i])
	_mark("dance")
	rig.target_distance = 9.0
	game.cmd_taunt()
	await _wait(3.6)
	rig.target_distance = 20.0
	_mark("dance end")
	for champion: Champion in game.champions:
		if champion.team == GameConst.TEAM_BLUE:
			champion.global_position = Arena.nexus_position(GameConst.TEAM_RED) + Vector3(-4.8, 0.0, -2.2 + 2.2 * game.champions.find(champion))
			champion.net_position = champion.global_position
	await _wait(1.2)
	_mark("finale")
	for structure: Entity in game.structures:
		if structure is Nexus and structure.team == GameConst.TEAM_RED:
			structure.take_damage(structure.max_health * 2.0, GameConst.DamageType.TRUE, hero)
			if not structure.dead:
				structure.die(hero)
	await _wait(12.0)
	_mark("end")


func _reel_lobby(friends: Array[String] = []) -> void:
	for id: int in NetworkManager.players.keys():
		if id != 1:
			NetworkManager.request_remove(id)
	await _wait(0.2)
	var cast: Array[String] = friends.duplicate()
	cast.append_array(["rogo", "amit", "nissim", "edgy"])
	for i: int in range(cast.size()):
		NetworkManager.request_add_bot(GameConst.TEAM_BLUE if i < friends.size() else GameConst.TEAM_RED)
		await _wait(0.1)
	for id: int in NetworkManager.players.keys():
		if id != 1:
			NetworkManager.request_bot_champion(id, cast.pop_front())
	await _wait(0.2)


func _living(called: String, painting: LivingPainting, pictures: int = 4) -> void:
	for i: int in range(pictures):
		await _wait(0.75)
		await _save("living_%s_%d" % [called, i])
	for id: StringName in ChampionDB.IDS:
		painting.cheer(id)
	await _wait(0.11)
	await _save("living_%s_blink" % called)


## All heroes, five in blue (--hero and --friends=a,b,c,d) and the others in red.
func _trailer_lobby() -> void:
	var blue: Array = Array(String(NetworkManager.launch_options.get("friends", "erez,yakir,edgy,oran")).split(","))
	var red: Array = ChampionDB.IDS.map(func(id: StringName) -> String: return String(id)).filter(func(id: String) -> bool:
		return not id in blue and id != String(NetworkManager.launch_options.get("hero", "")))
	for id: int in NetworkManager.players.keys():
		if id != 1:
			NetworkManager.request_remove(id)
	await _wait(0.2)
	for i: int in range(blue.size() + red.size()):
		NetworkManager.request_add_bot(GameConst.TEAM_BLUE if i < blue.size() else GameConst.TEAM_RED)
		await _wait(0.1)
	var cast: Array = blue + red
	for id: int in NetworkManager.players.keys():
		if id != 1:
			NetworkManager.request_bot_champion(id, cast.pop_front())
	await _wait(0.2)


## A short trailer of one hero (--hero=<id> --film): the walk, the first blow and all four abilities against a red team.
func _reel(game: Game, rig: CameraRig) -> void:
	var hero: Champion = game.local_champion
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	for minion: Minion in game.minions.duplicate():
		minion.queue_free()
	var places: Array[Vector3] = [Vector3(0.6, 0.0, 0.0), Vector3(3.4, 0.0, 2.6), Vector3(5.6, 0.0, -1.0), Vector3(3.0, 0.0, -2.8)]
	var foes: Array[Champion] = []
	for i: int in range(8):  # Away from the gate, which may still throw somebody to the front.
		for champion: Champion in game.champions:
			champion.brain = null
			champion.order_stop()
			champion.blink_to(Vector3(Arena.team_sign(champion.team) * 8.0, 0.0, champion.net_id % 5 - 2.0))
		await _wait(0.5)
	for champion: Champion in game.champions:
		champion.level = 11
		champion.ability_ranks = PackedInt32Array([3, 3, 3, 2])
		champion.order_stop()
		if champion.team != hero.team:
			champion.blink_to(places[foes.size()])
			foes.append(champion)
	for i: int in range(6):
		var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE if i < 3 else Minion.MinionType.CASTER, GameConst.TEAM_RED)
		minion.global_position = Vector3(8.0 + 2.6 * floorf(i / 3.0), 0.0, -2.4 + 2.4 * float(i % 3))
	hero.blink_to(Vector3(-15.0, 0.0, 0.0))
	hero.passive_stacks = 5
	rig.set_process(true)
	rig.locked = true
	rig.edge_pan_enabled = false
	rig.min_distance = 6.0
	rig.pitch_degrees = 24.0
	rig.yaw_degrees = 62.0
	rig.distance = 9.0
	rig.target_distance = 9.0
	hero.order_move(Vector3(0.0, 0.0, 0.0))
	await _wait(0.5)
	_mark("reel")
	await _wait(1.1)
	hero.try_cast(1, foes[0].global_position, foes[0].net_id)
	var turn: Tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	turn.tween_property(rig, "pitch_degrees", 42.0, 2.4)
	turn.tween_property(rig, "yaw_degrees", 45.0, 2.4)
	turn.tween_property(rig, "target_distance", 13.5, 2.4)
	hero.order_move(Vector3(0.0, 0.0, 0.0))
	await _wait(1.25)
	hero.order_attack(foes[0])
	await _wait(1.9)
	for foe: Champion in foes:
		foe.order_attack(hero)
	await _wait(0.9)
	hero.health = hero.max_health
	hero.try_cast(2, hero.global_position, hero.net_id)
	await _wait(1.5)
	hero.health = hero.max_health
	hero.order_move(Vector3(-7.0, 0.0, 0.0))
	await _wait(1.0)
	for foe: Champion in foes:
		foe.health = foe.max_health
	var answer: String = hero.try_cast(0, _middle(foes), foes[0].net_id)
	if answer != "":
		_results.append("REEL refused: " + answer)
	await _wait(1.7)
	hero.health = hero.max_health
	hero.mana = hero.max_mana
	for foe: Champion in foes:
		foe.health = minf(foe.health, foe.max_health * 0.06)
	create_tween().tween_property(rig, "target_distance", 17.0, 0.5)
	hero.try_cast(3, _middle(foes), foes[0].net_id)
	await _wait(0.5)
	Engine.time_scale = 0.45
	await _wait(0.5)
	Engine.time_scale = 1.0
	await _wait(1.6)
	hero.order_move(hero.global_position - rig.screen_up() * 2.0)
	create_tween().tween_property(rig, "target_distance", 9.8, 1.4)
	create_tween().tween_property(rig, "pitch_degrees", 20.0, 1.4)
	await _wait(0.7)
	game.cmd_taunt()
	await _wait(3.3)
	_mark("reel end")


func _middle(group: Array[Champion]) -> Vector3:
	var sum := Vector3.ZERO
	for champion: Champion in group:
		sum += champion.global_position
	return sum / float(group.size())


## Two real waves meet on the empty bridge: how they march, spread and strike.
## All ten heroes fight in the middle, seen exactly as the player sees it: the game's own camera and the whole HUD.
func _brawl(game: Game, hud: HUD, rig: CameraRig) -> void:
	hud.visible = true
	var places: Dictionary[int, int] = {GameConst.TEAM_BLUE: 0, GameConst.TEAM_RED: 0}
	for champion: Champion in game.champions:
		var row: int = places[champion.team]
		places[champion.team] += 1
		champion.blink_to(Vector3(Arena.team_sign(champion.team) * (3.2 + 1.6 * (row % 2)), 0.0, -4.4 + 2.2 * row))
	rig.locked = true
	rig.set_process(true)
	rig.snap_to(game.local_champion.global_position)
	for i: int in range(6):
		await _wait(0.7)
		await _save("brawl_%d" % i)


func _clash(game: Game, rig: CameraRig) -> void:
	for champion: Champion in game.champions:
		champion.brain = null
		champion.global_position = Vector3(Arena.team_sign(champion.team) * 30.0, 0.0, 9.0)
		champion.order_stop()
	for minion: Minion in game.minions.duplicate():
		minion.queue_free()
	await _look(rig, Vector3(0.0, 0.0, 0.0), 21.0)
	game._queue_wave()
	Engine.time_scale = 6.0
	var left: float = 60.0
	while left > 0.0:
		await _wait(0.1)
		left -= 0.1
		var front: Array = [INF, INF]
		for minion: Minion in game.minions:
			front[0 if minion.team == GameConst.TEAM_BLUE else 1] = minf(front[0 if minion.team == GameConst.TEAM_BLUE else 1], absf(minion.global_position.x))
		if front[0] < 9.0 and front[1] < 9.0:
			break
	Engine.time_scale = 1.0
	for i: int in range(8):
		await _save("clash_%d" % i)
		await _wait(1.1)


## Every hero strikes the same target from as far as it can: is the distance believable, does the blow land in time?
func _reach(game: Game, rig: CameraRig) -> void:
	var dummy: Champion = null
	for champion: Champion in game.champions:
		champion.brain = null
		champion.blink_to(Vector3(Arena.team_sign(champion.team) * 40.0, 0.0, 8.0))
		if champion.team == GameConst.TEAM_RED and dummy == null:
			dummy = champion
	dummy.max_health = 1e6
	dummy.health = 1e6
	await _look(rig, Vector3(-1.5, 0.0, 0.0), 15.0)
	var seen: Dictionary = {}
	for hero: Champion in game.champions:
		if hero == dummy or seen.has(hero.champion_id):
			continue
		seen[hero.champion_id] = true
		hero.team = GameConst.TEAM_BLUE
		hero.blink_to(Vector3(-11.0, 0.0, 0.0))
		dummy.blink_to(Vector3(1.0, 0.0, 0.0))
		dummy.order_move(Vector3(1.05, 0.0, 0.0))
		hero.order_attack(dummy)
		var left: float = 5.0
		while not hero.is_winding_up() and left > 0.0:
			await get_tree().process_frame
			left -= get_process_delta_time()
		await _wait(hero.get_windup() + 0.02)
		await _save("reach_%s" % hero.champion_id)
		_results.append("REACH %s windup %.2f period %.2f bodies %.2f m apart" % [hero.champion_id, hero.get_windup(), 1.0 / hero.get_attack_speed(),
				hero.planar_distance_to_point(dummy.global_position) - hero.body - dummy.body])
		hero.order_stop()
		hero.blink_to(Vector3(-40.0, 0.0, 8.0))
		await _wait(0.4)


## The war elephants: how they look up close, how they meet, and one at the enemy tower.
func _siege(game: Game, rig: CameraRig) -> void:
	for champion: Champion in game.champions:
		champion.brain = null
		champion.blink_to(Vector3(Arena.team_sign(champion.team) * 46.0, 0.0, 8.0))
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	game._wave_number = 6
	var waves: Array[Minion] = []
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var side: float = Arena.team_sign(team)
		for entry: Array in [[2, 0.0, 6.0], [0, -2.6, 8.4], [0, 0.0, 8.4], [0, 2.6, 8.4], [1, -3.3, 11.6], [1, 0.0, 11.6], [1, 3.3, 11.6]]:
			var minion: Minion = game.spawn_minion(int(entry[0]), team, float(entry[1]))
			minion.global_position = Vector3(side * float(entry[2]), 0.0, float(entry[1]))
			minion._waypoint_index = minion.lane_waypoints.size() - 1
			waves.append(minion)
	await _look(rig, Vector3(0.0, 0.0, 0.5), 11.0)
	await _wait(0.25)
	await _save("siege_0")
	for i: int in range(1, 4):
		await _wait(1.3)
		await _save("siege_%d" % i)
	var tower: Entity = null
	for structure: Entity in game.structures:
		if structure is Tower and structure.team == GameConst.TEAM_RED and (tower == null or absf(structure.global_position.x) < absf(tower.global_position.x)):
			tower = structure
	for minion: Minion in waves:
		if minion.team == GameConst.TEAM_RED:
			minion.take_damage(1e6, GameConst.DamageType.TRUE, null, false)
		else:
			minion.global_position += Vector3(tower.global_position.x - 8.0 - minion.global_position.x * 0.4, 0.0, 0.0)
	await _look(rig, tower.global_position + Vector3(-2.5, 0.0, 0.5), 13.0)
	for i: int in range(4, 6):
		await _wait(2.6)
		await _save("siege_%d" % i)
	_results.append("SIEGE tower health %.0f of %.0f" % [tower.health, tower.max_health])


## Two waves with war elephants meet and all heroes join in. Recorded with --write-movie.
func _charge(game: Game, rig: CameraRig) -> void:
	_stage_charge(game)
	await _look(rig, Vector3(0.0, 0.0, 0.5), 15.5)
	print("CHARGE from %.2f" % (float(Engine.get_process_frames()) / 60.0))
	await _wait(13.0)
	print("CHARGE to %.2f" % (float(Engine.get_process_frames()) / 60.0))


## The key that charges the next basic attack, and the blow (--hero=rogo).
func _charged_blow(game: Game, rig: CameraRig) -> void:
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	var hero: Champion = game.local_champion
	var foe: Champion = game.champions.filter(func(c: Champion) -> bool: return c.team != hero.team)[0]
	for c: Champion in game.champions:
		c.brain = null
		c.order_stop()
		c.blink_to(Vector3(40.0 * Arena.team_sign(c.team), 0.0, float(c.net_id % 5)))
	for c: Champion in [hero, foe]:
		if c.dead:
			c.respawn()
	hero.ability_ranks = PackedInt32Array([3, 1, 1, 1])
	hero.blink_to(Vector3(-0.9, 0.0, 0.0))
	foe.blink_to(Vector3(1.0, 0.0, 0.0))
	await _look(rig, Vector3.ZERO, 13.0)
	await _wait(0.2)
	hero._acquire_timer = INF
	hero.try_cast(0, Vector3.ZERO, -1)
	await _wait(0.5)
	await _save("strike_ready")
	hero.order_attack(foe)
	while hero.status_flags & GameConst.FLAG_EMPOWERED:
		await get_tree().process_frame
	for i: int in range(3):
		await _wait(0.05 if i == 0 else 0.12)
		await _save("strike_%d" % i)


## Luria: the chair on its way down, the knife, the tefillin while he is stunned, and three blows (--hero=luria).
func _luria(game: Game, rig: CameraRig) -> void:
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	var hero: Champion = game.local_champion
	var foes: Array = game.champions.filter(func(c: Champion) -> bool: return c.team != hero.team)
	for c: Champion in game.champions:
		c.brain = null
		c.order_stop()
		c.max_health = 9000.0
		c.health = 9000.0
		c.blink_to(Vector3(40.0 * Arena.team_sign(c.team), 0.0, float(c.net_id % 5)))
	hero.ability_ranks = PackedInt32Array([3, 3, 3, 3])
	hero._acquire_timer = INF
	var places: Array[Vector3] = [Vector3(1.9, 0.0, 0.2), Vector3(0.6, 0.0, -3.2), Vector3(3.6, 0.0, -2.4)]
	var times: Array = [[0.0, 0.16, 0.16, 0.10, 0.10, 0.22], [0.08, 0.10, 0.10, 0.25], [0.15, 0.25, 0.35, 0.9], [0.12, 0.16, 0.16, 0.16, 0.16, 0.16, 0.16]]
	await _look(rig, Vector3(0.4, 0.0, -0.6), 13.0)
	for slot: int in range(4):
		hero.mana = hero.max_mana
		hero.blink_to(Vector3(-2.2, 0.0, 0.0))
		for i: int in range(mini(3, foes.size())):
			(foes[i] as Champion).blink_to(places[i])
		hero.visual.rotation.y = -PI * 0.5
		await _wait(0.5)
		if slot == 2:
			hero.take_damage(2500.0, GameConst.DamageType.TRUE, foes[0])
			hero.apply_status(GameConst.Status.STUN, 0.0, 2.5, foes[0])
			await _wait(0.3)
			await _save("luria_2_held")
		_results.append("LURIA %d %s" % [slot, hero.try_cast(slot, (foes[0] as Champion).global_position, (foes[0] as Champion).net_id)])
		for i: int in range((times[slot] as Array).size()):
			await _wait(times[slot][i])
			await _save("luria_%d_%d" % [slot, i])
		hero.order_stop()
		await _wait(1.2)


## Rotem's ground for hunting and the flight of the great rabbit (--hero=rotem).
func _flight(game: Game, rig: CameraRig) -> void:
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	var hero: Champion = game.local_champion
	for c: Champion in game.champions:
		c.brain = null
		c.order_stop()
		c.blink_to(Vector3(40.0 * Arena.team_sign(c.team), 0.0, float(c.net_id % 5)))
	hero.ability_ranks = PackedInt32Array([1, 1, 1, 1])
	hero.blink_to(Vector3(-6.0, 0.0, 0.0))
	await _look(rig, Vector3(0.0, 0.0, 0.5), 24.0)
	hero.try_cast(1, Vector3(-4.0, 0.0, 0.0), -1)
	await _wait(0.8)
	await _save("flight_hunt")
	hero.try_cast(3, Vector3(20.0, 0.0, 0.0), -1)
	for i: int in range(6):
		await _wait(0.2)
		await _save("flight_%d" % i)


## One frozen moment of the same fight through several cameras: --cameras=yaw/pitch/fov/distance,...
func _angles(game: Game, rig: CameraRig) -> void:
	_stage_charge(game)
	await _look(rig, Vector3.ZERO, 27.0)
	await _wait(float(NetworkManager.launch_options.get("after", 4.6)))
	Engine.time_scale = 0.0
	var number: int = 0
	for setting: String in String(NetworkManager.launch_options.get("cameras", "0/57/48/27")).split(","):
		var part: PackedFloat64Array = setting.split_floats("/")
		rig.yaw_degrees = part[0]
		rig.pitch_degrees = part[1]
		rig.camera.fov = part[2]
		for spot: float in [0.0, -24.0, -52.0, 52.0]:
			await _look(rig, Vector3(spot, 0.0, 0.0), part[3])
			await _save("angle_%d_%d" % [number, [0.0, -24.0, -52.0, 52.0].find(spot)])
		number += 1
	Engine.time_scale = 1.0


## The same frozen fight under different light. --lights=<json> holds a list of {"name": …, "set": {"Sun:light_energy": 1.2,
## "Env:ssao_radius": 1, "Hero:<uniform>": …, "Floor:<uniform>": …, "Torch:light_energy": <factor>}, "ms": true}; settings pile up
## unless an entry says "fresh": true. Prints how bright the pictures are and, with "ms", what a frame costs.
func _light(game: Game, rig: CameraRig) -> void:
	_stage_charge(game)
	await _look(rig, Vector3(0.0, 0.0, 0.0), 27.0)
	await _wait(float(NetworkManager.launch_options.get("after", 4.6)))
	Engine.time_scale = 0.0
	var arena: Node = game.arena
	var env: Environment = (arena.get_node("WorldEnvironment") as WorldEnvironment).environment
	var floor_material: ShaderMaterial = game.arena._floor
	arena.set_process(false)
	var before: Dictionary = {}
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(String(NetworkManager.launch_options.get("lights", ""))))
	for entry: Dictionary in entries:
		if entry.has("time"):
			game.arena.set_daylight(float(entry["time"]))
		var changes: Dictionary = entry.get("set", {}).duplicate()
		if bool(entry.get("fresh", false)):
			for key: String in before:
				if not changes.has(key):
					changes[key] = before[key]
		for key: String in changes:
			var part: PackedStringArray = key.split(":")
			var value: Variant = changes[key]
			if value is Array:
				value = Color(value[0], value[1], value[2]) if value.size() == 3 else Vector2(value[0], value[1])
			match part[0]:
				"Sun", "Sky", "Env", "View":
					var thing: Object = env if part[0] == "Env" else env.sky.sky_material if part[0] == "Sky" else get_viewport() if part[0] == "View" else arena.get_node(part[0])
					if not before.has(key):
						before[key] = thing.get(part[1])
					if part[1] == "rotation_degrees" and value is Color:
						value = Vector3(value.r, value.g, value.b)
					thing.set(part[1], value)
				"Hero", "Floor":
					var material: ShaderMaterial = floor_material if part[0] == "Floor" else ModelLib.character_material("body") as ShaderMaterial
					if not before.has(key):
						before[key] = material.get_shader_parameter(part[1])
					material.set_shader_parameter(part[1], value)
				"Prop":
					for id: String in ModelLib._materials:
						var prop := ModelLib._materials[id] as ShaderMaterial
						if prop and prop.shader == ModelLib.PROP_SHADER:
							prop.set_shader_parameter(part[1], value)
				"Mirror":  # The camera under the ice, on or off.
					arena.get("_mirror").call("set_active", bool(value))
				"Quality":  # As if the player changed it during the match.
					Settings._quality_override = int(value)
					Settings.quality_changed.emit()
				"Torch":
					for torch: OmniLight3D in arena._torches:
						if not torch.has_meta("first"):
							torch.set_meta("first", torch.light_energy)
						torch.light_energy = float(torch.get_meta("first")) * float(value)
		if bool(entry.get("markers", false)):  # The ground signs of both sides, on ice, stone and snow.
			for i: int in range(4):
				var tint: Color = [Color(1.0, 0.25, 0.22), Color(0.30, 0.62, 1.0), Color(0.35, 0.95, 1.0), Color(0.35, 1.0, 0.45)][i]
				for z: float in [-5.0, 0.5, 6.0]:
					Fx.ground_decal(arena, 1.7, Fx.SHAPE_RING, tint).position = Vector3(12.0 + i * 4.2, 0.06, z)
		if bool(entry.get("spirits", false)):  # As if everybody dashed: the brightest thing the ice has to mirror.
			for champion: Champion in game.champions:
				AbilityFx.afterimage(champion, GameConst.team_color(champion.team), 0.6)
		var views: Array = entry.get("views", ["far", "near"])
		for view: String in views:
			match view:
				"far":
					await _look(rig, Vector3(0.0, 0.0, 0.0), 27.0)
				"near":
					await _look(rig, Vector3(-5.0, 0.0, -1.0), 13.0)
				"base":
					await _look(rig, Vector3(-46.0, 0.0, 0.0), 27.0)
				"signs":
					await _look(rig, Vector3(18.0, 0.0, 0.5), 27.0)
				"pan":  # The camera follows a hero that walks: do thin lines flicker?
					for i: int in range(24):
						rig.focus = Vector3(-31.0 + i * 0.09, 0.0, 1.0)
						rig.distance = 27.0
						rig._apply(Vector3.ZERO)
						await get_tree().process_frame
						await _save("%s_pan%02d" % [entry["name"], i])
				"face":
					var hero: Champion = game.local_champion
					rig.camera.global_position = hero.global_position + Vector3(2.4, 2.3, 2.6)
					rig.camera.look_at(hero.global_position + Vector3(0.0, 1.3, 0.0))
					await _wait(0.3)
			await _save("%s_%s" % [entry["name"], view])
			if bool(entry.get("ms", false)):
				await _measure("%s_%s" % [entry["name"], view], 2.0)
	Engine.time_scale = 1.0


## What a player of each side really sees: the camera follows the hero, with the hotbar and the map.
func _sides(game: Game, rig: CameraRig) -> void:
	_stage_charge(game)
	rig.set_process(true)
	rig.locked = true
	await _wait(4.0)
	await _save("side_mid")
	for champion: Champion in game.champions:
		if champion.team == GameConst.TEAM_RED:
			rig.follow_target = champion
			break
	await _wait(1.6)
	await _save("side_red")
	rig.follow_target = game.local_champion
	var number: int = 0
	for spot: Vector3 in [Vector3(-58.0, 0.0, 0.0), Vector3(-63.8, 0.0, 5.0), Vector3(-63.8, 0.0, -14.0), Vector3(-10.0, 0.0, 11.0),
			Vector3(62.0, 0.0, 14.5), Vector3(44.0, 0.0, 3.0)]:
		game.local_champion.blink_to(spot)
		await _wait(1.6)
		await _save("side_%d" % number)
		number += 1


## What the own team sees, from the middle to the enemy base, and the same places with the light on.
## Oran's drone lights its way through the dark, and three elephants of the lane have been promoted.
func _scout(rig: CameraRig, hud: CanvasLayer) -> void:
	var game: Game = Game.current
	var hero: Champion = game.local_champion
	var x: float = 0.0
	for champion: Champion in game.champions:
		champion.brain = null
		x += 2.0
		champion.blink_to(Vector3(-20.0 if champion == hero else -34.0 - x * 0.5, 0.0, 0.0 if champion == hero else -6.0 + x) if champion.team == hero.team else Vector3(4.0 + x, 0.0, -6.0 + x))
		champion.order_stop()
	var kinds: Array = [Minion.MinionType.MELEE, Minion.MinionType.CASTER, Minion.MinionType.SIEGE]
	for k: int in range(3):
		var minion: Minion = game.spawn_minion(kinds[k], hero.team, 0.0, Vector3(-15.0 + 3.0 * k, 0.0, -1.0))
		minion.promote(0.9)
		game.spawn_minion(kinds[k], hero.team, 0.0, Vector3(-15.0 + 3.0 * k, 0.0, 3.0))
	await _wait(0.15)
	for minion: Minion in game.minions:
		minion.set_physics_process(false)  # They stand still for the picture.
	hud.visible = true
	game.sight.on = true
	await _wait(1.2)
	await _look(rig, Vector3(-12.0, 0.0, 1.5), 17.0)
	await _save("scout_grown")
	await _look(rig, Vector3(-4.0, 0.0, 0.0), 27.0)
	await _save("scout_0")
	var kit: ChampionData = ChampionDB.get_champion("oran")
	kit.abilities[3].execute(hero, 3, Vector3(6.0, 0.0, 0.0), null)
	for k: int in range(4):
		await _wait([0.35, 0.45, 0.9, 2.2][k])
		await _save("scout_%d" % (k + 1))


func _stage_dark(rig: CameraRig, hud: CanvasLayer) -> void:
	var game: Game = Game.current
	var x: float = 0.0
	for champion: Champion in game.champions:
		champion.brain = null
		x += 2.0
		if champion.team == game.local_team():
			champion.blink_to(Vector3(-4.0 - x * 0.6, 0.0, -5.0 + x))
		else:
			champion.blink_to(Vector3(6.0 + x * 1.7, 0.0, -9.0 + x))
		champion.order_stop()
	for k: int in range(6):
		game.spawn_minion(Minion.MinionType.MELEE, GameConst.TEAM_RED, 0.0, Vector3(44.0 + k, 0.0, -4.0 + 1.6 * k))
		game.spawn_minion(Minion.MinionType.MELEE, GameConst.TEAM_BLUE, 0.0, Vector3(3.0 + k, 0.0, -4.0 + 1.6 * k))
	var hud_was: bool = hud.visible
	hud.visible = true
	await _wait(1.0)
	for on: bool in [true, false]:
		game.sight.on = on
		await _wait(0.8)
		for place: Array in [["mid", 2.0], ["front", 24.0], ["base", 48.0]]:
			await _look(rig, Vector3(place[1], 0.0, 0.0), 27.0)
			await _save("%s_%s" % ["dark" if on else "light", place[0]])
			if on and place[0] == "mid":
				await _measure("dark")
			elif place[0] == "mid":
				await _measure("light")
	hud.visible = hud_was


## The line around the heroes in the thick of it: none, dark, in the colour of the team, light.
func _stage_line(rig: CameraRig, hud: CanvasLayer) -> void:
	var game: Game = Game.current
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	var places: Array[Vector3] = [Vector3(-6.0, 0.0, -2.5), Vector3(-2.0, 0.0, -0.5), Vector3(2.2, 0.0, -3.0), Vector3(6.4, 0.0, -0.5)]
	for champion: Champion in game.champions:
		champion.brain = null
		var side: float = Arena.team_sign(champion.team)
		champion.blink_to(places[game.champions.find(champion) % places.size()])
		champion.face_point(champion.global_position + Vector3(0.3 * side, 0.0, 4.0))
		champion.order_stop()
	for k: int in range(6):
		for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
			var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE if k % 2 == 0 else Minion.MinionType.CASTER, team, 0.0,
					Vector3(-8.5 + 3.0 * float(k) + (0.7 if team == GameConst.TEAM_RED else 0.0), 0.0, 3.6 if team == GameConst.TEAM_RED else -3.2))
			minion.set_physics_process(false)
	hud.visible = true
	await _look(rig, Vector3(0.0, 0.0, 0.0), 28.0)
	await _wait(0.8)
	get_tree().paused = true
	for style: Array in [["none", Color(0, 0, 0, 0), 0.0], ["ink", Color(0.01, 0.01, 0.03), 1.9], ["team", Color.WHITE, ModelLib.LINE_WIDTHS[1]], ["light", Color(0.92, 0.95, 1.0), 1.9],
			["strong", Color.WHITE, ModelLib.LINE_WIDTHS[2]]]:
		for champion: Champion in game.champions:
			var color: Color = style[1]
			if color == Color.WHITE:
				color = GameConst.LINE_SELF if champion == game.local_champion else GameConst.team_line(champion.team, game.local_team())
			for child: Node in champion.visual.find_children("*", "MeshInstance3D", true, false):
				(child as MeshInstance3D).set_instance_shader_parameter(&"line", color)
		for line: ShaderMaterial in ModelLib._lines.values():
			line.set_shader_parameter("width", style[2])
		await _wait(0.3)
		await _save("line_%s" % style[0])
		if style[0] in ["none", "team"]:
			await _measure("line " + String(style[0]))
	await _look(rig, Vector3(-5.0, 0.8, 1.0), 13.0)
	await _save("line_close_a")
	await _look(rig, Vector3(5.0, 0.8, 0.5), 13.0)
	await _save("line_close_b")
	get_tree().paused = false


func _stage_line_pair(game: Game, rig: CameraRig, hud: CanvasLayer) -> void:
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	hud.visible = false
	var blue: Array[Vector3] = [Vector3(-3.4, 0.0, -1.2), Vector3(-6.0, 0.0, 1.4), Vector3(-8.0, 0.0, -2.2), Vector3(-2.6, 0.0, 3.4)]
	var red: Array[Vector3] = [Vector3(2.6, 0.0, 0.4), Vector3(5.6, 0.0, -2.0), Vector3(3.4, 0.0, -4.4), Vector3(6.4, 0.0, 2.2)]
	var used: Dictionary = {GameConst.TEAM_BLUE: 0, GameConst.TEAM_RED: 0}
	await _look(rig, Vector3(0.0, 0.0, 0.0), 26.0)
	for i: int in range(3):  # Away from the gate, which may still throw somebody to the front.
		used = {GameConst.TEAM_BLUE: 0, GameConst.TEAM_RED: 0}
		for champion: Champion in game.champions:
			champion.brain = null
			champion.order_stop()
			var spots: Array[Vector3] = blue if champion.team == GameConst.TEAM_BLUE else red
			champion.blink_to(spots[used[champion.team] % spots.size()])
			used[champion.team] += 1
			champion.face_point(Vector3(-0.35 * champion.global_position.x, 0.0, champion.global_position.z * 0.6))
		await _wait(0.5)
	for k: int in range(8):
		var team: int = GameConst.TEAM_BLUE if k % 2 == 0 else GameConst.TEAM_RED
		var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE if k < 5 else Minion.MinionType.CASTER, team, 0.0,
				Vector3((-1.2 if k % 2 == 0 else 0.6) + 1.1 * float(k / 4) * (1.0 if k % 2 else -1.0), 0.0, -3.6 + 2.3 * float(k / 2)))
		minion.set_physics_process(false)
	await _wait(1.0)
	get_tree().paused = true
	for width: int in [0, 1, 2]:
		Settings.hero_line = width
		ModelLib.apply_line()
		await _wait(0.3)
		await _save("pair_%d" % width)
	get_tree().paused = false


func _stage_line_hide(game: Game, rig: CameraRig, hud: CanvasLayer) -> void:
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	hud.visible = false
	var grass: Vector2 = game.arena.brushes[1]["center"]
	var next: int = 0
	var places: Array[Vector3] = [Vector3(grass.x - 2.0, 0.0, grass.y), Vector3(grass.x + 1.5, 0.0, grass.y), Vector3(grass.x - 1.0, 0.0, grass.y - 4.0), Vector3(grass.x + 3.5, 0.0, grass.y - 4.0)]
	await _look(rig, Vector3(grass.x, 0.0, grass.y - 2.5), 17.0)
	for i: int in range(3):
		next = 0
		for champion: Champion in game.champions:
			champion.brain = null
			champion.order_stop()
			champion.blink_to(places[next % places.size()])
			next += 1
		await _wait(0.5)
	await _wait(0.6)
	await _save("hide_grass")
	for champion: Champion in game.champions:
		champion.take_damage(60.0, GameConst.DamageType.TRUE, null)
	await _wait(0.05)
	await _save("hide_hit")
	await _wait(0.5)
	for champion: Champion in game.champions:
		champion.take_damage(99999.0, GameConst.DamageType.TRUE, null)
	for i: int in range(3):
		await _wait(0.25)
		await _save("hide_fall_%d" % i)


func _stage_charge(game: Game) -> void:
	game._spawn_queue.clear()
	game._next_wave_time = 1e9
	game._wave_number = 6
	var row: Dictionary = {GameConst.TEAM_BLUE: 0, GameConst.TEAM_RED: 0}
	for champion: Champion in game.champions:
		var side: float = Arena.team_sign(champion.team)
		champion.blink_to(Vector3(side * (17.0 + 1.5 * float(row[champion.team] % 2)), 0.0, -4.5 + 2.2 * float(row[champion.team])))
		row[champion.team] += 1
		if champion.brain == null:
			champion.order_attack_move(Vector3(-side * 3.0, 0.0, 0.0))
	for team: int in [GameConst.TEAM_BLUE, GameConst.TEAM_RED]:
		var side: float = Arena.team_sign(team)
		for entry: Array in [[2, 0.0, 9.0], [0, -2.6, 11.4], [0, 0.0, 11.4], [0, 2.6, 11.4], [1, -3.3, 14.6], [1, 0.0, 14.6], [1, 3.3, 14.6]]:
			var minion: Minion = game.spawn_minion(int(entry[0]), team, float(entry[1]))
			minion.global_position = Vector3(side * float(entry[2]), 0.0, float(entry[1]))
			minion._waypoint_index = minion.lane_waypoints.size() - 1
