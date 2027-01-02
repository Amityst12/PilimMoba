extends Node
## Tries every hero spell, every augment and every item once, alone, and checks that it does what its card says.
##   godot --headless --audio-driver Dummy --fixed-fps 60 --path . -- --autotest --perk-test [--only=echo,flash] [--part=2/6]
## --part=2/6 does the second of six shares, so that six copies of the game can do all of it at the same time.
## --only=duels measures how long it takes to bring a hero down, --only=towers the same with and for towers.

const PHYSICAL: int = GameConst.DamageType.PHYSICAL
const MAGIC: int = GameConst.DamageType.MAGIC
const TRUE: int = GameConst.DamageType.TRUE
const BLUE_CAST: Array[String] = ["erez", "amit", "nissim", "duckduck"]
const RED_CAST: Array[String] = ["rogo", "edgy", "stephen", "yakir"]

var game: Game
var hero: Champion  # Erez: strikes up close, attack damage.
var shooter: Champion
var mage: Champion
var rival: Champion
var second: Champion
var _by_name: Dictionary = {}
var _checks: int = 0
var _failed: int = 0
var _subject: String = ""
var _causes: Dictionary = {}  # Entity -> {cause: damage}


func _ready() -> void:
	seed(7)
	await _seconds(0.3)
	NetworkManager.start_practice("Tester")
	await _seconds(0.2)
	for id: int in NetworkManager.players.keys():
		if id != 1:
			NetworkManager.request_remove(id)
	NetworkManager.request_mode("mayhem")
	await _seconds(0.1)
	var own: int = NetworkManager.local_team()
	for i: int in range(BLUE_CAST.size() - 1):
		NetworkManager.request_add_bot(own)
	for i: int in range(RED_CAST.size()):
		NetworkManager.request_add_bot(GameConst.enemy_team(own))
	await _seconds(0.1)
	var casts: Dictionary = {own: BLUE_CAST.duplicate(), GameConst.enemy_team(own): RED_CAST.duplicate()}
	for id: int in NetworkManager.players:
		var pick: String = casts[int(NetworkManager.players[id]["team"])].pop_front()
		if id == 1:
			NetworkManager.request_champion(pick)
		else:
			NetworkManager.request_bot_champion(id, pick)
	await _seconds(0.1)
	await _lobby_talk()
	NetworkManager.start_match()
	while Game.current == null or Game.current.phase != Game.Phase.PLAYING:
		await _seconds(0.1)
	game = Game.current
	game.rain.next_at = INF  # Nobody gets lucky in the middle of a test.
	game.sight.on = false  # Only its own test plays in the dark.
	for champion: Champion in game.champions:
		_by_name[champion.champion_id] = champion
		champion.damaged.connect(_on_damaged.bind(champion))
	hero = game.local_champion
	shooter = _by_name["amit"]
	mage = _by_name["nissim"]
	rival = _by_name["rogo"]
	second = _by_name["edgy"]
	game._next_wave_time = INF
	game._spawn_queue.clear()
	await _seconds(0.2)
	var only: PackedStringArray = String(NetworkManager.launch_options.get("only", "")).split(",", false)
	var share: PackedStringArray = String(NetworkManager.launch_options.get("part", "1/1")).split("/")
	var part: int = int(share[0]) - 1
	var parts: int = int(share[1])
	var turn: Array[int] = [0]
	var mine := func(id: String) -> bool:
		turn[0] += 1
		return (turn[0] - 1) % parts == part if only.is_empty() else only.has(id)
	var chapters: Dictionary = {"cards": _cards, "gold": _gold, "rogo": _rogo, "abilities": _abilities, "rain": _rain, "pilons": _pilons, "oran": _oran, "rotem": _rotem, "luria": _luria, "vote": _vote,
			"effects": _effects_shown, "sight": _sight, "shop": _shop, "undo": _undo, "bag": _bag, "mending": _mending, "procs": _procs, "profile": _profile, "updates": _updates, "colours": _colours, "strikes": _strikes, "talk": _talk, "hunting": _hunting, "camera": _camera}
	for id: String in chapters:
		if mine.call(id):
			@warning_ignore("redundant_await")
			await (chapters[id] as Callable).call()
	if only.has("duels"):
		await _duels()
	if only.has("fights"):
		await _fights()
	if only.has("towers"):
		await _towers()
	var plan: Array = []
	for id: String in SpellDB.SPELLS:
		plan.append(["spell", id])
	for id: String in AugmentDB.AUGMENTS:
		plan.append(["augment", id])
	for id: String in ItemDB.ITEMS:
		plan.append(["item", id])
	var missing: PackedStringArray = []
	for entry: Array in plan:
		if not mine.call(entry[1]):
			continue
		await _reset("%s %s" % entry)
		if entry[0] != "spell":
			_look_over(entry[0], entry[1])
			await _reset(_subject)
		var method: String = "_%s_%s" % entry
		if has_method(method):
			await call(method)
		elif entry[0] == "spell" or PerkDB.rule(entry[1]) != null:
			missing.append(entry[1])
	if mine.call("replay"):
		await _film()  # Last: it ends the match.
	if not missing.is_empty():
		_subject = "tests"
		_check(false, "nobody tests " + ", ".join(missing))
	print("PERKTEST %d checks, %d failed" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


## One key goes down and up again, as from the keyboard.
func _type(code: Key, letter: String = "") -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.unicode = letter.unicode_at(0) if down and not letter.is_empty() else 0
		key.pressed = down
		Input.parse_input_event(key)
		await get_tree().process_frame
		await get_tree().process_frame


## Two lines in a row, sent with Enter, without touching the mouse in between.
func _lobby_talk() -> void:
	_subject = "chat of the lobby"
	var found: Array = get_tree().root.find_children("*", "Lobby", true, false)
	if found.is_empty():
		_check(false, "there is no lobby")
		return
	var heard: Array[String] = []
	var listen := func(_sender: String, _team: int, text: String) -> void: heard.append(text)
	NetworkManager.chat_received.connect(listen)
	var line: LineEdit = (found[0] as Lobby)._chat_input
	line.grab_focus()
	for word: String in ["a", "b"]:
		await _type(OS.find_keycode_from_string(word.to_upper()), word)
		await _type(KEY_ENTER)
	await _seconds(0.1)
	_check(heard == ["a", "b"], "two lines without the mouse became %s" % [heard])
	NetworkManager.chat_received.disconnect(listen)
	line.release_focus()


func _talk() -> void:
	await _reset("chat of the match")
	var chat: ChatBox = get_tree().root.find_children("*", "ChatBox", true, false)[0]
	var heard: Array[String] = []
	var listen := func(_sender: String, _team: int, text: String) -> void: heard.append(text)
	NetworkManager.chat_received.connect(listen)
	for word: String in ["a", "b", "c"]:
		await _type(KEY_ENTER)
		_check(chat._entry.visible and chat._entry.is_editing(), "Enter opens a line that cannot be written on, before %s" % word)
		await _type(OS.find_keycode_from_string(word.to_upper()), word)
		await _type(KEY_ENTER)
		_check(not chat._entry.visible and get_viewport().gui_get_focus_owner() == null, "the keys still belong to the chat after %s" % word)
	_check(heard == ["a", "b", "c"], "three lines without the mouse became %s" % [heard])
	NetworkManager.chat_received.disconnect(listen)


## Attack on the way (A): many clicks do not take back a blow, the enemy next to the click comes first, and whoever runs
## away is not followed for ever.
func _hunting() -> void:
	await _reset("attack on the way")
	for c: Champion in [hero, shooter]:  # Up close and from afar.
		await _reset("attack on the way of " + c.champion_id)
		_put(hero, Vector3(-20.0, 0.0, 6.0))
		_put(c, Vector3.ZERO)
		_put(rival, Vector3(c.attack_range + c.radius + rival.radius - 0.2, 0.0, 0.0))
		_put(second, Vector3(30.0, 0.0, 6.0))
		_causes.clear()
		for click: int in range(30):
			c.order_attack_move(Vector3(9.0, 0.0, 0.0))
			await _seconds(0.05)
		var blows: float = floorf(1.5 * c.get_attack_speed())
		_check(_by(rival, &"") >= GameConst.mitigate(c.attack_damage, rival.armor) * maxf(1.0, blows) * 0.95, "thirty clicks leave %.0f damage" % _by(rival, &""))
		c.order_stop()
	await _reset("attack on the way")
	var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(1.6, 0.0, 1.0))
	minion.set_physics_process(false)
	minion.max_health = 1e6
	minion.health = 1e6
	_put(hero, Vector3.ZERO)
	_put(rival, Vector3(4.6, 0.0, 0.0))
	_put(second, Vector3(30.0, 0.0, 6.0))
	await _seconds(0.05)
	hero.order_attack_move(Vector3(4.5, 0.0, 1.5))
	_check(hero.order_target_id == minion.net_id, "not the closest one at once")
	hero.order_attack_move(Vector3(4.5, 0.0, 1.5), rival.net_id)
	_check(hero.order_target_id == rival.net_id, "the one next to the click is not the first")
	# He gets away: the next one, and when there is nobody, on to the place.
	await _seconds(0.1)
	_put(rival, Vector3(26.0, 0.0, 7.0))
	await _seconds(0.7)
	_check(hero.order_target_id == minion.net_id, "after him instead of the next one")
	minion.free()
	await _seconds(0.3)
	_check(hero.order_target_id == -1 and hero.order == Champion.Order.ATTACK_MOVE or hero.order == Champion.Order.IDLE, "no way on without enemies")
	await _seconds(1.5)
	_check(hero.planar_distance_to_point(Vector3(4.5, 0.0, 1.5)) < 0.5, "he does not get there: %s" % hero.global_position)
	# An attack on somebody who has just fallen becomes an attack on the way.
	_put(hero, Vector3.ZERO)
	rival.dead = true
	game.cmd_attack(rival.net_id, Vector3(5.0, 0.0, 0.0))
	_check(hero.order == Champion.Order.ATTACK_MOVE, "the click on a fallen one is lost")
	hero.order_stop()
	game.cmd_attack(rival.net_id)
	_check(hero.order == Champion.Order.IDLE, "a right click on a fallen one leads there")
	rival.dead = false
	# What the mouse means: next to a hero it is the hero, though the minion is closer to the click.
	var hands := game.get_node("PlayerController") as PlayerController
	_put(rival, Vector3(4.0, 0.0, 0.0))
	_put(second, Vector3(30.0, 0.0, 6.0))
	minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(1.0, 0.0, 2.4))
	minion.set_physics_process(false)
	game.camera_rig.snap_to(Vector3.ZERO)
	for place: Array in [[Vector3(2.2, 0.0, 1.2), rival], [Vector3(-0.4, 0.0, 2.6), minion], [Vector3(-7.0, 0.0, -3.0), null]]:
		var motion := InputEventMouseMotion.new()
		motion.position = get_viewport().get_screen_transform() * game.camera_rig.camera.unproject_position(place[0])
		motion.global_position = motion.position
		Input.parse_input_event(motion)
		await get_tree().process_frame
		game.camera_rig.snap_to(Vector3.ZERO)
		var wanted: Entity = hands._enemy_next_to_click(hero.team)
		_check(wanted == place[1], "a click at %s means %s" % [place[0], wanted])
	minion.free()


func _camera() -> void:
	await _reset("camera")
	var takers: PackedStringArray = []
	for control: Control in get_tree().root.find_children("*", "Control", true, false):
		if control.focus_mode == Control.FOCUS_ALL and not control is LineEdit:
			takers.append("%s %s" % [control.get_class(), control.get_parent().name])
	_check(takers.is_empty(), "a click on these keeps the camera and the keys: %s" % ", ".join(takers))
	var size := Vector2(2560.0, 1440.0)
	for place: Array in [[Vector2(1280.0, 720.0), Vector2.ZERO], [Vector2(0.0, 700.0), Vector2.LEFT], [Vector2(2559.0, 700.0), Vector2.RIGHT], [Vector2(900.0, 0.0), Vector2.UP],
			[Vector2(900.0, 1439.0), Vector2.DOWN], [Vector2(2559.0, 0.0), Vector2(1.0, -1.0).normalized()], [Vector2(-300.0, 700.0), Vector2.LEFT], [Vector2(40.0, 700.0), Vector2.ZERO]]:
		_check(CameraRig.edge_push(place[0], size).is_equal_approx(place[1]), "the mouse at %s pushes to %s" % [place[0], CameraRig.edge_push(place[0], size)])
	var rig: CameraRig = game.camera_rig
	rig.edge_pan_enabled = false
	rig.locked = false
	rig.cancel_minimap_peek()  # The start of the match still holds it.
	_put(hero, Vector3(10.0, 0.0, 0.0))
	rig.focus = Vector3(-15.0, 0.0, 0.0)
	await _seconds(0.3)
	_check(absf(rig.focus.x + 15.0) < 0.1, "the free camera runs after the hero")
	rig.start_minimap_peek(Vector3(5.0, 0.0, 0.0))
	rig.end_minimap_peek(0.1)
	Input.action_press("cam_right")
	await _seconds(0.5)
	Input.action_release("cam_right")
	_check(rig.focus.x > 9.0 and rig.focus.z > 4.0, "a click on the map holds the free camera: %s" % rig.focus)
	hero.die(rival)
	await _seconds(0.2)
	hero.respawn()
	await _seconds(0.1)
	_check(Vector2(rig.focus.x - hero.global_position.x, rig.focus.z - hero.global_position.z).length() < 8.0, "the free camera is not at the base after a death: %s and %s" % [rig.focus, hero.global_position])
	rig.locked = true
	rig.edge_pan_enabled = true


func _on_damaged(amount: float, _source: Entity, target: Champion) -> void:
	var log: Dictionary = _causes.get_or_add(target, {})
	log[target.last_cause] = float(log.get(target.last_cause, 0.0)) + amount


## Versions on GitHub and the message for the friends. Nothing is asked over the network here.
func _updates() -> void:
	_subject = "updates"
	_check(Updates.read("{\"tag_name\":\"v2.10.3\",\"html_url\":\"https://bad.example\"}") == "2.10.3", "the version is not read")
	for junk: String in ["", "[]", "{}", "nothing", "{\"tag_name\":7}", "{\"tag_name\":\"v2.1\"}", "{\"tag_name\":\"v2.1.0; rm\"}", "{\"tag_name\":\"v2.1.0\\n\"}"]:
		_check(Updates.read(junk) == "", "read %s out of %s" % [Updates.read(junk), junk])
	_check(Updates.is_newer("2.10.0", "2.9.9") and Updates.is_newer("3.0.0", "2.9.9") and Updates.is_newer("2.1.1", "2.1.0"), "newer")
	_check(not Updates.is_newer("2.1.0", "2.1.0") and not Updates.is_newer("2.0.9", "2.1.0") and not Updates.is_newer("", "2.1.0"), "not newer")
	_check(Updates.offers_setup("{\"assets\":[{\"name\":\"a.zip\"},{\"name\":\"PilimMoba-Setup.exe\"}]}"), "the installer is overlooked")
	for junk: String in ["", "[]", "{}", "{\"assets\":7}", "{\"assets\":[7,{}]}", "{\"assets\":[{\"name\":\"a.zip\"}]}"]:
		_check(not Updates.offers_setup(junk), "an installer in %s" % junk)
	var before: String = Updates.latest
	var had_setup: bool = Updates.has_setup
	Updates.latest = GameConst.GAME_VERSION
	Updates.has_setup = true
	_check(Updates.invitation("26.10.20.30", "Radmin VPN", 7777).contains("/latest/download/PilimMoba-Setup.exe\n"), Updates.invitation("26.10.20.30", "Radmin VPN", 7777))
	Updates.has_setup = false
	var text: String = Updates.invitation("26.10.20.30", "Radmin VPN", GameConst.DEFAULT_PORT)
	_check(text.contains("/download/v%s/PilimMoba-%s.zip" % [GameConst.GAME_VERSION, GameConst.GAME_VERSION]) and text.contains("Radmin VPN") and text.ends_with("\n26.10.20.30"), text)
	Updates.latest = "0.0.1"
	text = Updates.invitation("192.168.1.7", NetworkManager.HOME, 7800)
	_check(not text.contains("http") and text.contains(GameConst.GAME_VERSION) and text.ends_with("\n192.168.1.7:7800"), text)
	Updates.latest = before
	Updates.has_setup = had_setup


## The ring of the attack range tells the truth: whoever touches it is struck at once, whoever stands outside is not.
func _strikes() -> void:
	for c: Champion in game.champions:
		for trunk: bool in [false, true]:
			await _reset("strikes of " + c.champion_id)
			var foe: Champion = game.champions.filter(func(other: Champion) -> bool: return other.team != c.team)[0]
			for other: Champion in game.champions:
				if other != c and other != foe:  # Nobody stands in between and pushes.
					_put(other, Vector3(Arena.team_sign(other.team) * 34.0, 0.0, -7.0 + 2.0 * game.champions.find(other)))
			if trunk:
				_gain(c, "long_trunk")
				_check(c.attack_range > c.data.attack_range + 0.5, "Long Trunk reaches no further: %.2f" % c.attack_range)
			var ring: float = PlayerController.attack_ring(c)
			for beyond: float in [-0.1, 0.4]:
				_put(c, Vector3(-4.0, 0.0, 0.0))
				_put(foe, Vector3(-4.0 + ring + foe.radius + beyond, 0.0, 0.0))
				foe.health = foe.max_health
				await _seconds(1.2)  # The last blow has to be over.
				var before: int = c.swings
				c.order_attack(foe)
				await _seconds(0.05)
				var walked: float = c.planar_distance_to_point(Vector3(-4.0, 0.0, 0.0))
				_check((c.swings > before) == (beyond < 0.0), "%s strikes with the enemy %.1f from the ring of %.2f: %s, walked %.2f" % [c.champion_id, beyond, ring, c.swings > before, walked])
				c.order_stop()


## Everybody sees the own team in blue: the same message, two screens.
func _colours() -> void:
	_subject = "colours"
	var before: bool = GameConst.swapped
	var flags: Array[Color] = [GameConst.team_flag(GameConst.TEAM_BLUE), GameConst.team_flag(GameConst.TEAM_RED)]
	GameConst.swapped = false
	_check(GameConst.team_color(GameConst.TEAM_BLUE) == flags[0] and GameConst.team_color(GameConst.TEAM_RED) == flags[1], "blue sees its own team in another colour")
	_check(GameConst.seen(flags[0]) == flags[0] and GameConst.seen(flags[1].lightened(0.3)) == flags[1].lightened(0.3), "blue changes the messages")
	GameConst.swapped = true
	_check(GameConst.team_color(GameConst.TEAM_RED) == flags[0] and GameConst.team_color(GameConst.TEAM_BLUE) == flags[1], "red does not see its own team in blue")
	_check(GameConst.team_flag(GameConst.TEAM_BLUE) == flags[0], "the flag changes")
	_check(GameConst.seen(flags[0]) == flags[1] and GameConst.seen(flags[1].lightened(0.3)).is_equal_approx(flags[0].lightened(0.3)), "red does not translate the messages")
	_check(GameConst.seen(GameConst.COLOR_GOLD) == GameConst.COLOR_GOLD and GameConst.team_color(0) == GameConst.team_flag(0), "other colours change as well")
	GameConst.swapped = before


## A team sees around its heroes, minions and buildings. Nobody aims at what is out there in the dark.
func _sight() -> void:
	await _reset("sight")
	var sight: Sight = game.sight
	var there: float = Arena.team_sign(rival.team)
	_put(hero, Vector3(0.0, 0.0, 0.0))
	_put(rival, Vector3(there * 45.0, 0.0, 0.0))
	_put(second, Vector3(there * (Sight.HERO - 1.0), 0.0, 0.0))
	var far: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(there * 50.0, 0.0, 3.0))
	sight.on = true
	await _seconds(0.2)
	_check(not rival.is_seen_by(hero.team) and not sight.shows(rival) and not rival.visible, "a hero in the enemy base is seen")
	_check(not sight.shows(far) and not far.visible and not far.is_targetable_by(hero.team), "a minion in the enemy base is seen")
	_check(sight.shows(second) and second.visible and second.is_targetable_by(hero.team), "a hero close by is hidden")
	_check(rival.is_seen_by(rival.team) and sight.shows(shooter) and shooter.visible, "the own team is hidden")
	_check(far.is_seen_by(GameConst.TEAM_NONE), "the neutral ones are blind")
	_check(sight.hides(rival.global_position) and not sight.hides(second.global_position) and not sight.hides(hero.global_position), "the ground")
	hero.order_attack(rival)
	_check(hero.order != Champion.Order.ATTACK, "an order to attack somebody in the dark")
	for structure: Entity in game.structures:
		_check(structure.is_targetable_by(GameConst.enemy_team(structure.team)) == structure.can_be_hit_by(GameConst.enemy_team(structure.team)) and structure.visible, "a building is hidden")
		if structure is Tower:
			_check(sight.lights(structure.team, structure.global_position + Vector3(Tower.TOWER_RANGE, 0.0, 0.0)), "a tower shoots further than it sees")
	# Shots hit what nobody sees.
	_check(rival.can_be_hit_by(hero.team), "nothing hits it in the dark")
	# A friendly minion is a pair of eyes, also for a moment after it has fallen.
	var scout: Minion = game.spawn_minion(Minion.MinionType.MELEE, hero.team, 0.0, Vector3(there * 45.0, 0.0, 2.0))
	await _seconds(0.2)
	_check(sight.shows(rival) and rival.visible and rival.is_targetable_by(hero.team), "a minion sees nothing")
	if is_instance_valid(scout) and not scout.dead:
		scout.take_damage(1e6, TRUE, rival)
	await _seconds(0.3)
	_check(sight.shows(rival), "the light goes out at once")
	await _seconds(Sight.LINGER + 0.2)
	_check(not sight.shows(rival), "a fallen minion still sees")
	# Spells: in the dark they are not seen, unless a part of them reaches the light.
	var home: float = there * 45.0
	var hidden: AreaEffect = game.spawn_area_effect({"pos": Vector3(home, 0.0, 0.0), "radius": 3.0, "delay": 2.0, "team": rival.team, "style": "none"})
	var close: AreaEffect = game.spawn_area_effect({"pos": Vector3(there * (Sight.HERO + 2.0), 0.0, 0.0), "radius": 3.0, "delay": 2.0, "team": rival.team, "style": "none"})
	var own: AreaEffect = game.spawn_area_effect({"pos": Vector3(home, 0.0, 4.0), "radius": 3.0, "delay": 2.0, "team": hero.team, "style": "none"})
	var beam: BeamEffect = game.spawn_beam({"pos": Vector3(there * 30.0, 0.0, 0.0), "dir": Vector3(-there, 0.0, 0.0), "length": 20.0, "charge": 2.0, "team": rival.team})
	var away: BeamEffect = game.spawn_beam({"pos": Vector3(there * 30.0, 0.0, 0.0), "dir": Vector3(there, 0.0, 0.0), "length": 20.0, "charge": 2.0, "team": rival.team})
	await _seconds(0.2)
	_check(not hidden.visible and close.visible and own.visible, "areas in the dark: %s %s %s" % [hidden.visible, close.visible, own.visible])
	_check(beam.visible and not away.visible, "beams in the dark: %s %s" % [beam.visible, away.visible])
	# In the bushes one stays hidden, even close by. Who is hit by a snowball stays in sight.
	hero.spell_mark = rival.net_id
	hero._mark_until = INF
	await _seconds(0.2)
	_check(sight.shows(rival) and rival.is_targetable_by(hero.team), "somebody marked gets away in the dark")
	hero.spell_mark = -1
	_put(rival, Vector3(3.0, 0.0, 0.0))
	await _seconds(0.2)
	_check(sight.shows(rival), "a hero close by is hidden after a jump")
	rival.is_concealed = true
	rival.current_brush_idx = 99
	_check(not sight.shows(rival) and sight.shows(second), "a hero in the bushes is seen")
	rival.is_concealed = false
	sight.on = false
	await _seconds(0.2)
	_check(sight.shows(far) and far.visible and rival.is_seen_by(hero.team), "still dark")


## Golden peanuts: fair places, a warning first, one taker each, and all gone in the end.
func _rain() -> void:
	await _reset("rain")
	_towers_rest(true)
	var rain: PeanutRain = game.rain
	_check(rain.points.is_empty(), "it rains already")
	hero.blink_to(Vector3(-40.0, 0.0, 0.0))
	rival.blink_to(Vector3(40.0, 0.0, 0.0))
	rain.begin(4.0)
	var count: int = rain.points.size()
	_check(count == clampi(game.champions.size() * PeanutRain.PER_HERO, PeanutRain.FEWEST, PeanutRain.MOST), "%d peanuts" % count)
	_check(rain.is_coming() and is_equal_approx(rain.starts_at - game.game_time, PeanutRain.WARNING), "no warning")
	var side: float = 0.0
	for i: int in range(count):
		side += rain.points[i].x - 4.0
		_check(absf(rain.points[i].z) < Arena.LANE_HALF_WIDTH and game.clamp_to_navmesh(rain.points[i]).distance_to(rain.points[i]) < 0.2, "peanut %d lies off the bridge" % i)
		for k: int in range(i):
			_check(rain.points[i].distance_to(rain.points[k]) >= PeanutRain.GAP - 0.01, "peanuts %d and %d touch" % [i, k])
	_check(absf(side) < 0.01, "one side has the shorter way: %.2f" % side)
	hero.blink_to(rain.points[0])
	await _seconds(1.0)
	_check(rain.taken[0] == 0 and rain.nearest(hero.global_position, 99.0) == Vector3.INF, "taken before it fell")
	hero.health = hero.max_health * 0.5
	var purse: int = hero.gold
	var had: float = float(hero.deeds.get("peanuts", 0.0))
	await _seconds(PeanutRain.WARNING - 0.8)
	_check(rain.taken[0] == 1 and not rain.lies(0), "nobody took it")
	_check(hero.gold - purse >= roundi(PeanutRain.GOLD * game.rush()), "gold %d" % (hero.gold - purse))
	_check(hero.health > hero.max_health * 0.53, "health %.2f, hurt by %s" % [hero.health_fraction(), hero.damage_log])
	_check(float(hero.deeds.get("peanuts", 0.0)) >= had + 1.0, "not counted")
	await _seconds(PeanutRain.SHOWER)
	var lying: int = 0
	for i: int in range(count):
		lying += int(rain.lies(i))
	_check(lying >= count - 3, "%d of %d lie on the bridge" % [lying, count])
	# Two at the same peanut: the closer one gets it. The dead get none.
	var last: int = -1
	for i: int in range(count):
		last = i if rain.lies(i) else last
	var place: Vector3 = rain.points[last]
	_check(rain._who_stands_at(place) == null, "somebody stands there")
	hero.blink_to(place + Vector3(1.5, 0.0, 0.0))
	rival.blink_to(place + Vector3(0.0, 0.0, 0.4))
	_check(rain._who_stands_at(place) == rival, "the farther one gets it")
	rival.dead = true
	_check(rain._who_stands_at(place) == hero, "the dead one gets it")
	rival.dead = false
	await _seconds(PeanutRain.LASTS + 0.5)
	_check(rain.points.is_empty(), "still there after %.0f s" % PeanutRain.LASTS)
	for minion: Minion in game.minions:
		minion.dead = true
	_check(rain._between_the_armies() == 0.0, "no armies, but the middle is at %.1f" % rain._between_the_armies())


## Feeding the little mammoths: who may, how often, and what one peanut too many does.
## Giving up: more than half of the people, not in the first minutes, and not again and again.
## Oran: his wrench repairs friends on its way, he chooses who gets stronger, the jet and the UAV suspend, and the UAV sees.
func _oran() -> void:
	await _reset("oran")
	_play_as("oran")
	var kit: ChampionData = ChampionDB.get_champion(&"oran")
	var friend: Champion = game.champions.filter(func(one: Champion) -> bool: return one.team == hero.team and one != hero)[0]
	for other: Champion in game.champions:
		_put(other, Vector3(0.0, 0.0, -14.0) if other != hero else Vector3.ZERO)
	_put(friend, Vector3(5.0, 0.0, 0.0))
	_put(rival, Vector3(8.0, 0.0, 0.2))
	friend.health = 200.0
	kit.abilities[0].execute(hero, 5, Vector3(9.0, 0.0, 0.0), null)
	await _until(func() -> bool: return rival.health < rival.max_health, 1.5)
	_check(rival.health < rival.max_health - 80.0 and rival.statuses.slow_amount > 0.2, "the wrench does not hurt and slow")
	_is(friend.health - 200.0, kit.abilities[0].friend_value(kit.abilities[0].friend_heal, hero, 5), "the wrench repairs a friend", 0.12)
	# The chief decides: the friend at the pointer, then an elephant, then himself.
	var order := kit.abilities[1] as OrderAbility
	order.execute(hero, 5, Vector3(6.0, 0.0, 1.0), null)
	_is(friend.statuses.shield, order.friend_value(order.friend_shield, hero, 5), "the shield of the chosen friend")
	_check(friend.statuses.haste_amount > 0.3 and hero.statuses.shield <= 0.0, "the wrong one is cleared for take-off")
	var elephant: Minion = game.spawn_minion(Minion.MinionType.SIEGE, hero.team)
	elephant.global_position = Vector3(0.0, 0.0, 7.0)
	elephant.set_physics_process(false)
	var strength: Array[float] = [elephant.max_health, elephant.attack_damage]
	order.execute(hero, 5, Vector3(0.0, 0.0, 6.5), null)
	_is(elephant.max_health, strength[0] * 2.2, "health of the promoted elephant")
	_is(elephant.attack_damage, strength[1] * 2.2, "damage of the promoted elephant")
	_check(elephant.health == elephant.max_health and (elephant._extra_status_flags() & GameConst.FLAG_PROMOTED) != 0, "nobody hears of the promotion")
	order.execute(hero, 5, Vector3(0.0, 0.0, 6.5), null)
	_check(hero.statuses.shield > 0.0 and is_equal_approx(elephant.max_health, strength[0] * 2.2), "one elephant is promoted twice")
	elephant.free()
	# Repairs come by themselves, sooner with every bolt.
	var care := kit.passive as RepairPassive
	friend.health = 300.0
	hero.passive_stacks = care.max_stacks - 1
	hero.passive_timer = 0.0
	care.on_tick(hero, 0.5)
	_check(friend.health < 310.0, "the repair comes too soon")
	care.on_basic_attack(hero, rival)
	care.on_tick(hero, 0.016)
	_check(friend.health > 380.0 and hero.passive_stacks == 0, "nothing is repaired: %d, %d" % [int(friend.health), hero.passive_stacks])
	# The jet lands on somebody.
	rival.statuses.clear()
	rival.health = rival.max_health
	_put(rival, Vector3(-7.0, 0.0, 1.0))
	kit.abilities[2].execute(hero, 5, Vector3(-7.0, 0.0, 0.0), null)
	await _until(func() -> bool: return rival.statuses.stunned, 1.5)
	_check(rival.statuses.stunned and rival.health < rival.max_health and hero.planar_distance_to_point(Vector3(-7.0, 0.0, 0.0)) < 1.6, "the jet misses")
	# The UAV finds somebody in the dark.
	var dark: bool = game.sight.on
	game.sight.on = true
	rival.statuses.clear()
	for other: Champion in game.champions:
		_put(other, Vector3(-24.0, 0.0, 2.0) if other.team == hero.team else Vector3(30.0, 0.0, 0.0))
	_put(rival, Vector3(0.0, 0.0, 1.0))
	var standing: Array = game.structures.filter(func(one: Entity) -> bool: return one.team == hero.team and not one.dead)
	for tower: Entity in standing:
		tower.dead = true
	await get_tree().create_timer(0.3).timeout
	_check(not rival.is_seen_by(hero.team), "the rival is seen before the UAV comes")
	kit.abilities[3].execute(hero, 3, Vector3(0.0, 0.0, 0.0), null)
	await _until(func() -> bool: return rival.is_seen_by(hero.team), 1.2)
	_check(rival.is_seen_by(hero.team) and not rival.statuses.stunned, "the UAV sees nobody")
	await _until(func() -> bool: return rival.statuses.stunned, 1.5)
	_check(rival.statuses.stunned, "the UAV suspends nobody")
	for tower: Entity in standing:
		tower.dead = false
	game.sight.on = dark


## Rotem: his quills rise and heal, a lemon breaks armor, Aria hunts for him until he leaves or falls, he rolls away and leaves
## quills behind, and the Great Aria stuns whom she touches and leaves balls for whoever is careless.
func _rotem() -> void:
	await _reset("rotem")
	_play_as("rotem")
	var kit: ChampionData = ChampionDB.get_champion(&"rotem")
	for other: Champion in game.champions:
		_put(other, Vector3(-30.0, 0.0, 8.0) if other != hero else Vector3.ZERO)
	# Quills.
	var prowl := kit.passive as ProwlPassive
	hero.passive_stacks = 0
	hero.passive_timer = 0.0
	hero.health = hero.max_health * 0.5
	hero.velocity = Vector3(5.0, 0.0, 0.0)
	prowl.on_tick(hero, 1.0)
	_check(hero.passive_stacks == int(5.0 / prowl.metres_per_quill), "%d quills after 5 m" % hero.passive_stacks)
	hero.velocity = Vector3.ZERO
	_is(prowl.on_basic_attack(hero, rival), rival.max_health * prowl.target_health_ratio, "a shot with lying quills")
	_check(not hero.is_charged(), "charged after one shot")
	hero.passive_stacks = prowl.max_stacks - 1
	prowl.on_basic_attack(hero, rival)
	_check(hero.is_charged() and hero.passive_stacks == prowl.max_stacks, "%d quills stand" % hero.passive_stacks)
	var before: float = hero.health
	_is(prowl.on_basic_attack(hero, rival), prowl.bonus_damage + prowl.bonus_per_level * hero.level + rival.max_health * prowl.strong_health_ratio, "the strong blow")
	_check(prowl._share_of(game.structures[0], 0.01) == 0.0, "a share of a building")
	for ratio: float in [prowl.target_health_ratio, prowl.strong_health_ratio]:
		_check((String.num(ratio * 100.0, 1).trim_suffix(".0") + "%") in prowl.description, "the text of the quills does not say %s" % ratio)
	_is(hero.health - before, prowl.health + prowl.health_per_level * hero.level + (hero.max_health - before) * prowl.missing_ratio, "the quills heal", 0.03)
	_check(hero.passive_stacks == 0 and not hero.is_charged(), "the quills still stand")
	# Lemon: only the first one, and the armor of that one.
	_put(rival, Vector3(4.0, 0.0, 0.0))
	_put(second, Vector3(6.5, 0.0, 0.0))
	_causes.clear()
	kit.abilities[0].execute(hero, 5, Vector3(9.0, 0.0, 0.0), null)
	await _seconds(0.6)
	_check(_all(rival) > 50.0 and _all(second) == 0.0, "the quill: %.0f and %.0f" % [_all(rival), _all(second)])
	_check(rival.statuses.slow_amount > 0.2 and is_equal_approx(rival.statuses.sunder, 0.2), "not sour: %.2f, %.2f" % [rival.statuses.slow_amount, rival.statuses.sunder])
	await _hunts(kit)
	# He rolls away; only who stood close to the old place is hurt, not who stands on his way.
	rival.statuses.clear()
	var roll := kit.abilities[2] as DashAbility
	_check(not roll.strikes() and roll.around_caster() == roll.burst_radius and roll.aim_reach() == roll.dash_distance, "the marks of the roll")
	_put(hero, Vector3.ZERO)
	_put(rival, Vector3(-2.0, 0.0, 0.0))
	_put(second, Vector3(4.3, 0.0, 0.0))
	await _seconds(0.05)
	_causes.clear()
	roll.execute(hero, 5, Vector3(9.0, 0.0, 0.0), null)
	await _seconds(0.7)
	_check(_by(rival, &"roll_up") > 50.0 and rival.statuses.slow_amount > 0.3 and _by(second, &"roll_up") == 0.0, "the roll: %.0f and %.0f" % [_by(rival, &"roll_up"), _by(second, &"roll_up")])
	_check(hero.planar_distance_to_point(Vector3.ZERO) > 3.0, "he stays: %.1f" % hero.planar_distance_to_point(Vector3.ZERO))
	await _flies(kit)


func _luria() -> void:
	await _reset("luria")
	_play_as("luria")
	hero.ability_ranks = PackedInt32Array([5, 5, 5, 3])
	for other: Champion in game.champions:
		_put(other, Vector3(-30.0, 0.0, 8.0) if other != hero else Vector3.ZERO)
	await _chair()
	await _knife()
	await _faith()
	await _rounds()
	await _scent()


func _again(at: Vector3, first: Vector3, other: Vector3) -> void:
	for c: Champion in [hero, rival, second]:
		if c.dead:
			c.respawn()
		c.statuses.clear()
		c._burns.clear()
		c._losses.clear()
		c.health = c.max_health
		c.mana = c.max_mana
	hero.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	_put(hero, at)
	_put(rival, first)
	_put(second, other)
	await _seconds(0.05)
	_causes.clear()


func _chair() -> void:
	var chair := hero.get_ability(0) as ChairAbility
	var away := Vector3(-25.0, 0.0, 6.0)
	await _again(Vector3.ZERO, Vector3(4.5, 0.0, 0.0), away)
	hero.try_cast(0, Vector3(9.0, 0.0, 0.0), -1)
	await _seconds(chair.charge_time - 0.1)
	_check(_all(rival) == 0.0, "the chair comes down too soon")
	await _seconds(0.25)
	_is(_by(rival, &"plastic_chair"), _blow(0, rival, 1.0 + chair.lone_bonus), "the chair on one", 0.03)
	await _again(Vector3.ZERO, Vector3(4.5, 0.0, 0.0), Vector3(2.5, 0.0, 0.4))
	hero.try_cast(0, Vector3(9.0, 0.0, 0.0), -1)
	await _seconds(0.7)
	_is(_by(rival, &"plastic_chair"), _blow(0, rival), "the chair on two", 0.03)
	_is(_by(second, &"plastic_chair"), _blow(0, second), "the chair on the other one", 0.03)
	await _again(Vector3.ZERO, Vector3(chair.beam_length + 1.2, 0.0, 0.0), Vector3(3.0, 0.0, 2.2))
	hero.try_cast(0, Vector3(9.0, 0.0, 0.0), -1)
	await _seconds(0.7)
	_check(_all(rival) == 0.0 and _all(second) == 0.0, "the chair reaches too far: %.0f, %.0f" % [_all(rival), _all(second)])


func _knife() -> void:
	var knife := hero.get_ability(1) as KnifeAbility
	var away := Vector3(-25.0, 0.0, 6.0)
	await _again(Vector3.ZERO, Vector3(5.0, 0.0, 0.0), away)
	var wound: float = GameConst.mitigate(knife.bleeding(hero, 5), rival.armor)
	_check(hero.try_cast(1, rival.global_position, rival.net_id) == "", "the knife does nothing")
	var highest: float = 0.0
	for i: int in range(30):
		await get_tree().physics_frame
		highest = maxf(highest, hero.global_position.y)
	hero.order_stop()
	_check(highest > 0.4 and hero.global_position.y == 0.0, "the jump: %.2f m high, ends at %.2f" % [highest, hero.global_position.y])
	_check(hero.edge_distance_to(rival) < 0.8, "he stands %.1f m away" % hero.edge_distance_to(rival))
	_check(rival.is_bleeding() and rival.status_flags & GameConst.FLAG_BLEEDING and not (rival.status_flags & GameConst.FLAG_BURNING), "no blood, or fire")
	_is(_by(rival, &"pocket_knife"), _blow(1, rival), "the stab after a jump", 0.1)
	await _seconds(3.3)
	_is(_by(rival, &"pocket_knife"), _blow(1, rival) + wound, "stab and blood", 0.03)
	_check(not rival.is_bleeding(), "it bleeds for ever")
	await _again(Vector3.ZERO, Vector3(1.9, 0.0, 0.0), away)
	hero.try_cast(1, rival.global_position, rival.net_id)
	_check(hero._dash.is_empty(), "he jumps at somebody in front of him")
	_is(_by(rival, &"pocket_knife"), _blow(1, rival, knife.close_part), "the stab without a jump", 0.03)
	hero.order_stop()
	# Whoever falls while he is in the air leaves him on the ground.
	await _again(Vector3.ZERO, Vector3(5.0, 0.0, 0.0), away)
	hero.try_cast(1, rival.global_position, rival.net_id)
	await _seconds(0.08)
	rival.die(null)
	await _seconds(0.1)
	_check(hero.global_position.y == 0.0 and hero._dash.is_empty(), "he hangs in the air")


func _faith() -> void:
	var faith := hero.get_ability(2) as ReturnAbility
	var away := Vector3(-25.0, 0.0, 6.0)
	var held: Dictionary = {"stun": GameConst.Status.STUN, "root": GameConst.Status.ROOT, "silence": GameConst.Status.SILENCE, "slow": GameConst.Status.SLOW}
	for kind: String in held:
		await _again(Vector3.ZERO, Vector3(3.0, 0.0, 0.0), away)
		hero.apply_status(held[kind], 0.4, 3.0, rival)
		_check(hero.is_held(), "%s does not hold him" % kind)
		_check(hero.try_cast(2, Vector3.ZERO, -1) == "", "cannot be used against a %s" % kind)
		_check(not hero.is_held() and not hero.is_controlled(), "the %s stays" % kind)
		_check(is_equal_approx(hero.statuses.strength, faith.strength[4]) and hero.statuses.haste_amount > 0.2, "no stronger after a %s" % kind)
		await get_tree().physics_frame
		_check(hero.status_flags & GameConst.FLAG_STRONG, "nobody sees it")
	# More damage while it lasts, and not for ever.
	_is(rival.take_damage(100.0, TRUE, hero), 100.0 * (1.0 + faith.strength[4]), "a stronger blow")
	await _seconds(faith.strength_time + 0.1)
	_is(rival.take_damage(100.0, TRUE, hero), 100.0, "a blow afterwards")
	# Nothing held him: no strength. What he does to himself does not count.
	await _again(Vector3.ZERO, Vector3(3.0, 0.0, 0.0), away)
	hero.try_cast(0, rival.global_position, -1)
	hero.try_cast(2, Vector3.ZERO, -1)
	_check(hero.cooldown_ends[2] > game.game_time and hero.statuses.strength == 0.0, "stronger without a reason")
	# Half of what he has really lost in three seconds.
	await _again(Vector3.ZERO, Vector3(3.0, 0.0, 0.0), away)
	hero.health_regen = 0.0
	hero.take_damage(150.0, TRUE, rival)
	await _seconds(2.0)
	hero.apply_status(GameConst.Status.SHIELD, 60.0, 5.0, hero)
	hero.take_damage(200.0, TRUE, rival)
	_is(hero.lost_within(3.0), 290.0, "the loss without the shield")
	await _seconds(1.2)
	_is(hero.lost_within(3.0), 140.0, "the loss of the last three seconds")
	var before: float = hero.health
	hero.try_cast(2, Vector3.ZERO, -1)
	_is(hero.health - before, 140.0 * faith.share, "he gets back", 0.03)
	# Out of time and in the air it has to wait. Another ability stays locked.
	await _again(Vector3.ZERO, Vector3(3.0, 0.0, 0.0), away)
	hero.apply_status(GameConst.Status.STUN, 0.0, 2.0, rival)
	_check(hero.try_cast(0, rival.global_position, -1) == "stunned", "the chair works while stunned")
	hero._early_cast = {}
	hero.freeze(0.3)
	_check(hero.try_cast(2, Vector3.ZERO, -1) == "stunned", "works out of time")
	hero._early_cast = {}
	await _again(Vector3.ZERO, Vector3(3.0, 0.0, 0.0), away)
	hero.displace(Vector3(-4.0, 0.0, 0.0), 0.6, rival, 1.0)
	_check(hero.try_cast(2, Vector3.ZERO, -1) == "stunned" and not hero._dash.is_empty(), "works in the air")
	hero._early_cast = {}
	await _seconds(0.7)
	hero.take_damage(100.0, TRUE, rival)
	hero.die(rival)
	_check(hero.lost_within(3.0) == 0.0, "remembers his last life")
	hero.respawn()
	hero.rebuild_perks()


func _rounds() -> void:
	var rounds := hero.get_ability(3) as RoundsAbility
	var away := Vector3(-25.0, 0.0, 6.0)
	# One enemy takes all three.
	await _again(Vector3.ZERO, Vector3(4.0, 0.0, 0.0), away)
	rival.max_health = 9000.0
	rival.health = 9000.0
	_check(hero.try_cast(3, rival.global_position, rival.net_id) == "", "does nothing")
	await _seconds(0.1)
	_check(not hero.is_targetable_by(rival.team) and hero.take_damage(0.0, TRUE, rival) == 0.0, "somebody can touch him")
	await _seconds(1.4)
	_is(_by(rival, rounds.id), _blow(3, rival, 1.0 + 2.0 * rounds.repeat_part), "three blows on one", 0.03)
	_check(hero.is_targetable_by(rival.team) and hero._dash.is_empty() and hero.global_position.y == 0.0, "it never ends")
	hero.order_stop()
	# Two enemies: both, and the first one again.
	await _again(Vector3.ZERO, Vector3(4.0, 0.0, 0.0), Vector3(6.0, 0.0, 2.0))
	rival.health = 9000.0
	second.max_health = 9000.0
	second.health = 9000.0
	hero.try_cast(3, rival.global_position, rival.net_id)
	await _seconds(1.5)
	hero.order_stop()
	var blows: float = _by(rival, rounds.id) / _blow(3, rival) + _by(second, rounds.id) / _blow(3, second)
	_is(blows, 2.0 + rounds.repeat_part, "blows on two", 0.03)
	_check(_by(second, rounds.id) > 0.0 and _by(rival, rounds.id) > 0.0, "one of two is left out")
	# The first one falls at once: the next one is next. Nobody left: it is over.
	await _again(Vector3.ZERO, Vector3(4.0, 0.0, 0.0), Vector3(6.0, 0.0, 2.0))
	rival.health = 1.0
	second.health = 9000.0
	hero.try_cast(3, rival.global_position, rival.net_id)
	await _seconds(1.5)
	hero.order_stop()
	_check(rival.dead, "the first one stands")
	_is(_by(second, rounds.id), _blow(3, second, 1.0 + rounds.repeat_part), "two blows on the next one", 0.03)
	await _again(Vector3.ZERO, Vector3(4.0, 0.0, 0.0), away)
	rival.health = 1.0
	hero.try_cast(3, rival.global_position, rival.net_id)
	await _seconds(0.6)
	_check(rival.dead and hero._dash.is_empty() and hero.is_targetable_by(rival.team), "he goes on alone")
	# At the edge of the bridge he stays on it, and nobody but a hero will do.
	await _again(Vector3(0.0, 0.0, 6.0), game.clamp_to_navmesh(Vector3(0.0, 0.0, 30.0)), away)
	rival.health = 9000.0
	hero.blink_to(rival.flat_position() + Vector3(0.0, 0.0, -3.0))
	hero.try_cast(3, rival.global_position, rival.net_id)
	await _seconds(1.5)
	_check(hero.flat_position().distance_to(game.clamp_to_navmesh(hero.flat_position())) < 0.3, "he ends beside the bridge")
	hero.order_stop()
	var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(2.0, 0.0, 0.0))
	hero.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	_check(hero.try_cast(3, minion.global_position, minion.net_id) == "invalid_target", "an elephant is no hero")
	minion.free()
	# He falls in the middle of it.
	await _again(Vector3.ZERO, Vector3(4.0, 0.0, 0.0), away)
	hero.try_cast(3, rival.global_position, rival.net_id)
	await _seconds(0.25)
	hero.die(rival)
	_causes.clear()
	await _seconds(1.0)
	_check(_all(rival) == 0.0, "a dead man strikes")
	hero.respawn()
	hero.rebuild_perks()
	rival.rebuild_perks()
	second.rebuild_perks()


func _scent() -> void:
	var scent := hero.data.passive as BloodScentPassive
	await _again(Vector3.ZERO, Vector3(6.0, 0.0, 0.0), Vector3(-25.0, 0.0, 6.0))
	await _seconds(0.6)
	_check(hero.statuses.haste_amount == 0.0 and scent.on_basic_attack(hero, rival) == 0.0, "smells somebody healthy")
	rival.health = rival.max_health * 0.3
	await _seconds(0.5)
	_is(hero.statuses.haste_amount, scent.haste, "the haste")
	_is(scent.on_basic_attack(hero, rival), scent.bonus_damage + scent.bonus_per_level * hero.level, "the blow")
	rival.health = rival.max_health
	rival.burn(hero, 50.0, 2.0, PHYSICAL, &"test")
	await _seconds(0.5)
	_check(hero.statuses.haste_amount > 0.0, "does not smell blood")
	_put(rival, Vector3(scent.reach + 4.0, 0.0, 0.0))
	await _seconds(1.0)
	_check(hero.statuses.haste_amount == 0.0, "smells across the whole bridge")
	for number: float in [scent.haste * 100.0, scent.low_health * 100.0, scent.bonus_damage, scent.bonus_per_level]:
		_check(str(roundi(number)) in scent.description, "the text does not say %s" % number)


func _hunts(kit: ChampionData) -> void:
	var ability := kit.abilities[1] as HuntAbility
	var hunts := func() -> Array:
		return game.get_node("World/Effects").get_children().filter(func(one: Node) -> bool: return one is HuntEffect and not (one as HuntEffect).over)
	_put(hero, Vector3.ZERO)
	_put(second, Vector3(3.0, 0.0, 1.0))
	_put(rival, Vector3(6.5, 0.0, 0.0))
	await _seconds(0.05)
	_causes.clear()
	ability.execute(hero, 5, Vector3(3.0, 0.0, 0.0), null)
	hero.order_target_id = rival.net_id
	hero.order = Champion.Order.ATTACK
	hero._attack_ready_at = INF
	await _seconds(0.8)
	_is(_by(rival, &"arias_hunt"), GameConst.mitigate(ability.compute_damage(hero, 5), rival.magic_resist), "she bites whom he shoots at", 0.03)
	_check(_by(second, &"arias_hunt") == 0.0, "and the closest one too")
	hero.order_stop()
	_put(rival, Vector3(20.0, 0.0, 0.0))
	await _seconds(1.0)
	_check(_by(second, &"arias_hunt") > 0.0, "nobody else is hunted")
	_put(hero, Vector3(3.0, 0.0, -7.0))
	await _seconds(0.1)
	_check(hunts.call().size() == 1, "it ends inside of the circle")
	ability.execute(hero, 5, Vector3(3.0, 0.0, 0.0), null)
	await _seconds(0.1)
	_check(hunts.call().size() == 1, "%d hunts at the same time" % hunts.call().size())
	_put(hero, Vector3(3.0, 0.0, -12.5))
	await _seconds(0.1)
	_check(hunts.call().is_empty(), "it goes on without him")
	_causes.clear()
	await _seconds(1.2)
	_check(_by(second, &"arias_hunt") == 0.0 and game.get_node("World/Effects").get_children().filter(func(one: Node) -> bool: return one is HuntEffect).is_empty(), "it bites after its end")
	_put(hero, Vector3.ZERO)
	ability.execute(hero, 5, Vector3.ZERO, null)
	await _seconds(0.1)
	hero.dead = true
	await _seconds(0.1)
	_check(hunts.call().is_empty(), "it goes on after his death")
	hero.dead = false
	await _seconds(0.1)
	_put(hero, Vector3.ZERO)  # He had gone home.
	var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(2.0, 0.0, -1.0))
	minion.set_physics_process(false)
	_put(second, Vector3(-30.0, 0.0, 8.0))
	await _seconds(0.1)
	ability.execute(hero, 5, Vector3.ZERO, null)
	await _seconds(0.8)
	_check(minion.health < minion.max_health, "she does not hunt minions: %.0f of %.0f at %s, %d hunts" % [minion.health, minion.max_health, minion.global_position, hunts.call().size()])
	minion.free()
	await _seconds(ability.lasts)
	_check(hunts.call().is_empty(), "it never ends")


func _flies(kit: ChampionData) -> void:
	var ability := kit.abilities[3] as FlyoverAbility
	_put(hero, Vector3.ZERO)
	_put(rival, Vector3(10.0, 0.0, 1.0))
	_put(second, Vector3(10.0, 0.0, 8.0))
	rival.statuses.clear()
	rival.health = rival.max_health
	second.health = second.max_health
	await _seconds(0.05)
	_causes.clear()
	ability.execute(hero, 3, Vector3(20.0, 0.0, 0.0), null)
	var flight: FlyoverEffect = game.get_node("World/Effects").get_children().filter(func(one: Node) -> bool: return one is FlyoverEffect)[0]
	_check(flight.balls.size() >= 9 and flight.balls.size() == flight.times.size(), "%d balls" % flight.balls.size())
	_check(Array(flight.balls).all(func(at: Vector3) -> bool: return absf(at.z) <= ability.strip_width * 0.5 and at.x > 0.0 and at.x < ability.cast_range + 1.0), "balls lie everywhere")
	await _until(func() -> bool: return rival.statuses.stunned, 2.0)
	_is(_by(rival, &"great_aria"), GameConst.mitigate(ability.compute_damage(hero, 3), rival.armor), "she touches him", 0.03)
	_check(rival.statuses.stunned and _by(second, &"great_aria") == 0.0, "she touches everybody")
	await _seconds(0.3)
	_is(_by(rival, &"great_aria"), GameConst.mitigate(ability.compute_damage(hero, 3), rival.armor), "once", 0.03)
	_put(rival, Vector3(-30.0, 0.0, 8.0))
	await _until(func() -> bool: return flight.elapsed() > flight.flight_ends() + ability.ball_arms + 0.1, 4.0)
	# A minion on a ball: nothing. A hero: it bursts under both, and only once.
	var ball: Vector3 = flight.balls[3]
	var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, ball)
	minion.set_physics_process(false)
	minion.global_position = ball
	await _seconds(0.2)
	_check(not flight.has_burst(3) and minion.health == minion.max_health, "a minion sets it off")
	rival.statuses.clear()
	_causes.clear()
	_put(rival, ball + Vector3(0.3, 0.0, 0.0))
	await _seconds(0.1)
	_check(flight.has_burst(3) and minion.health < minion.max_health and rival.statuses.slow_amount > 0.2 and not rival.statuses.stunned, "a ball under a hero")
	_is(_by(rival, &"great_aria"), GameConst.mitigate(ability.ball_blow(hero, 3), rival.armor), "what a ball does", 0.03)
	await _seconds(0.3)
	_is(_by(rival, &"great_aria"), GameConst.mitigate(ability.ball_blow(hero, 3), rival.armor), "one ball after the other", 0.03)
	if is_instance_valid(minion):
		minion.free()
	_put(rival, Vector3(-30.0, 0.0, 8.0))
	await _seconds(ability.ball_lasts + 0.8)
	_check(not is_instance_valid(flight), "the balls stay for ever")


func _vote() -> void:
	await _reset("vote")
	for case: Array in [[1, 0, 1, 1], [0, 1, 1, -1], [1, 0, 2, 0], [1, 1, 2, -1], [2, 0, 2, 1], [1, 1, 3, 0], [2, 1, 3, 1], [1, 2, 3, -1], [2, 1, 4, 0], [2, 2, 4, -1], [3, 1, 4, 1]]:
		_check(GiveUp.outcome(case[0], case[1], case[2]) == case[3], "%d yes and %d no of %d" % [case[0], case[1], case[2]])
	var give_up: GiveUp = game.give_up
	var friend: Champion = game.champions.filter(func(one: Champion) -> bool: return one.team == hero.team and one != hero)[0]
	var before: Array = [friend.is_bot, friend.owner_peer_id, game.game_time]
	_check(give_up.people_of(hero.team).size() == 1 and give_up.people_of(rival.team).is_empty(), "bots have a say")
	friend.is_bot = false
	friend.owner_peer_id = 99
	game.game_time = give_up.opens_at() - 10.0
	give_up.say(true)
	_check(give_up.vote.is_empty(), "a vote in the first minutes")
	game.game_time = give_up.opens_at() + 1.0
	give_up.say(false)
	_check(give_up.vote.is_empty(), "a no opens a vote")
	give_up.say(true)
	_check(give_up.has_voted, "whoever opens the vote is asked again")
	give_up.say(false)
	_check(int(give_up.vote.get("yes", 0)) == 1 and int(give_up.vote.get("people", 0)) == 2 and give_up.has_voted, "one voice of two: %s" % give_up.vote)
	give_up._ballots[hero.team]["left"] = 0.0
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(give_up.vote.is_empty() and game.phase == Game.Phase.PLAYING, "nobody answers: %s" % give_up.vote)
	give_up.say(true)
	_check(give_up.vote.is_empty(), "the next vote follows at once")
	# The other one wants to give up and leaves: the vote goes too.
	give_up._ballots[hero.team] = {"yes": [friend.net_id], "no": [], "left": GiveUp.LASTS, "people": 2}
	give_up._count(hero.team)
	_check(int(give_up.vote.get("yes", 0)) == 1 and not give_up.has_voted, "the vote of a friend: %s" % give_up.vote)
	friend.is_bot = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(give_up.vote.is_empty() and game.phase == Game.Phase.PLAYING, "somebody who has left decides: %s" % give_up.vote)
	friend.is_bot = before[0]
	friend.owner_peer_id = before[1]
	game.game_time = before[2]


func _pilons() -> void:
	await _reset("pilons")
	_towers_rest(true)
	var herd: Pilons = game.pilons
	_check(herd.places.size() == Pilons.HOMES.size() and herd._pockets.size() == game.champions.size(), "%d pilons, %d pockets" % [herd.places.size(), herd._pockets.size()])
	_check(herd.snacks == int(herd._pockets[hero.net_id]) and herd.snacks > 0, "%d peanuts on the screen, %s in the pocket" % [herd.snacks, herd._pockets[hero.net_id]])
	for i: int in range(herd.places.size()):  # The bots have fed some of them by now.
		herd.places[i] = Vector3(-45.0, 0.0, -9.0 + 3.0 * i)
		herd.meals[i] = 0
		herd._friends[i] = null
	hero.blink_to(Vector3(20.0, 0.0, 0.0))
	rival.blink_to(Vector3(40.0, 0.0, 0.0))
	herd._pockets[hero.net_id] = 1
	_check(herd.nearest(hero.global_position) == -1 and not herd.feed(hero, 0), "fed from far away")
	herd.places[0] = hero.global_position + Vector3(4.0, 0.0, 0.0)
	_check(herd.nearest(hero.global_position) == 0, "the closest one is %d" % herd.nearest(hero.global_position))
	var fed: float = float(hero.deeds.get("fed", 0.0))
	var strength: Array = [hero.gold, hero.health, hero.mana]
	_check(herd.feed(hero, 0) and herd.meals[0] == 1 and int(herd._pockets[hero.net_id]) == 0 and herd.snacks == 0, "the first peanut: %s, %s left" % [herd.meals, herd._pockets[hero.net_id]])
	_check(float(hero.deeds["fed"]) == fed + 1.0, "it is not counted")
	_check(is_equal_approx(hero.health, strength[1]) and is_equal_approx(hero.mana, strength[2]) and hero.gold - int(strength[0]) < 5, "it makes the hero stronger")
	herd._pockets[hero.net_id] = 9
	_check(not herd.feed(hero, 0) and herd.nearest(hero.global_position) == -1 and herd.nearest(hero.global_position, Pilons.REACH, true) == 0, "it eats with its mouth full")
	hero.blink_to(Vector3(28.0, 0.0, 4.0))
	await _seconds(3.0)
	_check(herd.places[0].distance_to(hero.global_position) < 4.0, "it does not follow its friend: %.1f away" % herd.places[0].distance_to(hero.global_position))
	rival.blink_to(hero.global_position + Vector3(6.0, 0.0, 0.0))
	await _seconds(1.5)
	_check(herd.places[0].x < hero.global_position.x - 3.0, "it does not hide behind its friend: %s, %s" % [herd.places[0], hero.global_position])
	rival.blink_to(Vector3(45.0, 0.0, 0.0))
	hero.dead = true
	_check(not herd.feed(hero, 0), "the dead one feeds it")
	herd._lead(0, 0.01)
	hero.dead = false
	_check(herd._friends[0] == null, "still the friend of somebody who fell")
	hero.order_stop()
	for meal: int in range(2, Pilons.FULL + 1):
		while game.game_time < herd._next_meals[0]:
			await _seconds(0.1)
		herd.places[0] = hero.global_position + Vector3(3.0, 0.0, 0.0)
		_check(herd.feed(hero, 0), "meal %d is refused" % meal)
		_check(herd.meals[0] == (meal if meal < Pilons.FULL else Pilons.BURST), "after meal %d: %d" % [meal, herd.meals[0]])
	_check(float(hero.deeds.get("burst", 0.0)) == 1.0 and herd._friends[0] == null, "the burst is not counted")
	await _seconds(3.0)
	_check(not herd.feed(hero, 0) and herd.nearest(hero.global_position, 99.0) != 0, "the litter is fed")
	herd._next_meals[0] = game.game_time - Pilons.GROWS_UP - 0.1
	await _seconds(0.1)
	_check(herd.meals[0] == 0, "nobody grew up: %s" % herd.meals)
	for turn: int in range(6):
		herd.hand_out(hero)
	_check(int(herd._pockets[hero.net_id]) == Pilons.POCKET, "%s peanuts in one pocket" % herd._pockets[hero.net_id])
	herd._pockets[hero.net_id] = 0
	hero.dead = true
	hero.respawn()
	_check(int(herd._pockets[hero.net_id]) == 1 and herd.snacks == 1, "no peanut for coming back")
	# Bots are polite: they leave the last ones to the players.
	herd.meals.fill(Pilons.POLITE)
	for champion: Champion in game.champions:
		herd._pockets[champion.net_id] = 3
		champion.is_bot = true
	for turn: int in range(400):
		herd._feed_like_a_bot()
	_check(herd.meals.count(Pilons.POLITE) == herd.meals.size(), "bots do not stop: %s" % herd.meals)
	hero.is_bot = false
	for place: Vector3 in herd.places:
		_check(absf(place.z) <= Arena.LANE_HALF_WIDTH and absf(place.x) <= 50.0, "one is off the bridge: %s" % place)


## What the bar over the portrait is told: every kind once, how strong it is and when it ends.
func _effects_shown() -> void:
	await _reset("effects")
	_check(hero.effects.is_empty(), "something is left over: %s" % hero.effects)
	hero.apply_status(GameConst.Status.HASTE, 0.3, 2.0, hero, &"one")
	hero.apply_status(GameConst.Status.HASTE, 0.2, 3.0, hero, &"two")
	hero.apply_status(GameConst.Status.SHIELD, 100.0, 4.0, hero, &"three")
	hero.apply_status(GameConst.Status.SHIELD, 60.0, 1.0, hero, &"four")
	await _seconds(0.1)
	var told: Dictionary = {}
	for i: int in range(0, hero.effects.size(), 4):
		told[int(hero.effects[i])] = [hero.effects[i + 1], hero.effects[i + 2] - game.game_time, hero.effects[i + 3]]
	_check(told.size() == 2, "%d kinds" % told.size())
	var haste: Array = told.get(GameConst.Status.HASTE, [0.0, 0.0, 0.0])
	_check(is_equal_approx(haste[0], 0.3) and haste[1] > 2.7 and haste[1] <= 3.0 and is_equal_approx(haste[2], 3.0), "haste %s" % [haste])
	var guard: Array = told.get(GameConst.Status.SHIELD, [0.0, 0.0, 0.0])
	_check(guard[0] > 150.0 and guard[1] > 3.7, "shield %s" % [guard])
	hero.take_damage(50.0, GameConst.DamageType.TRUE, rival)
	await _seconds(0.1)
	var left: float = 0.0
	for i: int in range(0, hero.effects.size(), 4):
		left = hero.effects[i + 1] if int(hero.effects[i]) == GameConst.Status.SHIELD else left
	_check(left < guard[0] - 20.0, "the shield is told as whole: %.0f" % left)
	await _seconds(4.2)
	_check(hero.effects.is_empty(), "they do not end: %s" % hero.effects)
	for kind: int in EffectBar.LOOKS:
		_check(EffectBar.picture(kind) != null, "no picture for %d" % kind)
		_check(not EffectBar.describe(kind, 0.25).contains("%d") and not EffectBar.describe(kind, 0.25).contains("%%"), EffectBar.describe(kind, 0.25))
	for name_of: String in GameConst.Status:
		_check(EffectBar.LOOKS.has(GameConst.Status[name_of]), "%s is not shown" % name_of)


## The play of the match: which moment is kept, that it is shown as it was, and that everything stands again where it stood.
func _film() -> void:
	await _reset("replay")
	_check(Replay.worth(3, false, false, false, false, false) > Replay.worth(2, true, true, false, false, false), "three beat two")
	_check(Replay.worth(1, true, false, false, false, true) > Replay.worth(1, false, false, false, false, true), "a narrow one is better")
	var film: Replay = game.replay
	film.recording = true
	game._best_worth = 0.0
	for champion: Champion in game.champions:
		champion.multi_kill_count = 0
		champion.last_kill_time = -INF
	var here := Vector3(-4.0, 0.0, 1.0)
	hero.global_position = here
	rival.global_position = Vector3(2.0, 0.0, 1.0)
	second.global_position = Vector3(3.0, 0.0, -2.0)
	await _seconds(2.6)
	# Something long goes on in the background, and ends before the film does.
	var aria: ChampionData = ChampionDB.get_champion(&"rotem")
	_put(shooter, Vector3(-4.0, 0.0, 9.0))
	aria.abilities[3].execute(shooter, 1, Vector3(20.0, 0.0, 9.0), null)
	aria.abilities[1].execute(shooter, 1, Vector3(-4.0, 0.0, 9.0), null)
	var hunt: HuntEffect = game.get_node("World/Effects").get_children().filter(func(one: Node) -> bool: return one is HuntEffect)[0]
	await _seconds(0.4)
	hunt.finish()
	hero.try_cast(0, rival.global_position, rival.net_id)
	await _seconds(0.3)
	rival.take_damage(90000.0, GameConst.DamageType.TRUE, hero)
	await _seconds(0.5)
	second.take_damage(90000.0, GameConst.DamageType.TRUE, hero)
	_check(not film.has_clip(), "cut before it is over")
	await _seconds(1.5)
	_check(film.has_clip() and film.star() == hero, "nothing was kept")
	_check(String(film.clip.get("words", "")).contains("DOUBLE KILL"), "words: %s" % film.clip.get("words", ""))
	var shown: Array = film.clip["frames"]
	var length: float = float(shown[-1][0]) - float(shown[0][0])
	_check(length > 3.6 and length < 4.8, "%.1f seconds" % length)
	# A lesser moment of somebody else changes nothing.
	await _reset("replay")
	hero.take_damage(90000.0, GameConst.DamageType.TRUE, rival)
	await _seconds(1.5)
	_check(film.star() == hero, "one kill took the place of two")
	await _reset("replay")
	var there := Vector3(-9.0, 0.0, 2.0)
	hero.global_position = there
	rival.take_damage(90000.0, GameConst.DamageType.TRUE, second)
	await _seconds(0.2)
	var fallen: bool = rival.dead
	var pace: float = Engine.time_scale
	for structure: Entity in game.structures:
		if structure is Nexus and structure.team == rival.team:
			structure.die(null)
	_check(await _until(func() -> bool: return film.playing, 8.0), "the end screen does not show it")
	_check(hero.global_position.distance_to(here) < 0.6 and not rival.dead, "it does not begin where it began: %s" % hero.global_position)
	var struck: Array = []
	film.struck.connect(func(victim: Champion) -> void: struck.append(victim))
	var casts: Array = film.clip["calls"].filter(func(call: Array) -> bool: return call[1] == &"_rpc_ability_cast")
	_check(not casts.is_empty(), "no ability was kept")
	var seen: Array = [false, false, false]
	await _until(func() -> bool:
		for ghost: Node in film.get_children():
			seen[0] = seen[0] or (ghost is HuntEffect and not (ghost as HuntEffect).over)
			seen[1] = seen[1] or (ghost is HuntEffect and (ghost as HuntEffect).over)
			seen[2] = seen[2] or ghost is FlyoverEffect
		return not film.playing or not seen.has(false), 20.0)
	_check(seen == [true, true, true], "the hunt, its end and the flight in the film: %s" % [seen])
	_check(await _until(func() -> bool: return not film.playing, 20.0), "it does not end")
	_check(struck == [rival, second], "who falls: %d" % struck.size())
	_check(hero.global_position.distance_to(there) < 0.6 and rival.dead == fallen and not hero.puppet, "not as before: %s" % hero.global_position)
	_check(is_equal_approx(Engine.time_scale, pace), "speed %.2f" % Engine.time_scale)
	await _seconds(0.1)
	_check(film.get_child_count() == 0, "%d ghosts are left" % film.get_child_count())
	film.play()
	_check(film.playing, "not a second time")
	film.stop()
	_check(not film.playing and hero.global_position.distance_to(there) < 0.6, "cannot be skipped")


# --- Tools ------------------------------------------------------------------------------------

func _seconds(time: float) -> void:
	await get_tree().create_timer(time, false).timeout


## Waits until something is so, at most so many seconds (60 frames each).
func _until(so: Callable, longest: float) -> bool:
	for frame: int in range(int(longest * 60.0)):
		if so.call():
			return true
		await get_tree().process_frame
	return so.call()


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		print("Assertion failed: %s: %s" % [_subject, what])


## `part` of the wanted value may be missing or too much.
func _is(value: float, wanted: float, what: String, part: float = 0.015) -> void:
	_check(absf(value - wanted) <= maxf(0.01, absf(wanted) * part), "%s is %.3f, not %.3f" % [what, value, wanted])


## Everybody healthy, naked and out of the way; two rivals four metres in front of the hero.
func _reset(subject: String) -> void:
	_subject = subject
	if hero.champion_id != BLUE_CAST[0]:
		_play_as(BLUE_CAST[0])
	for minion: Minion in game.minions.duplicate():
		minion.free()
	_towers_rest(false)
	for i: int in range(game.champions.size()):
		var c: Champion = game.champions[i]
		if c.dead:
			c.respawn()
		c.brain = null
		c.statuses.clear()
		c._burns.clear()
		c.augments = PackedStringArray()
		c.augment_offer = PackedStringArray()
		c.augment_round = 99
		c.items = PackedStringArray()
		c._perk_memory.clear()
		c.spells = SpellDB.DEFAULT
		c.spell_ends = PackedFloat32Array([0.0, 0.0])
		c.spell_mark = -1
		c.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		c.ability_ranks = PackedInt32Array([5, 5, 5, 3])
		c.level = 10
		c.xp = 0.0  # Nobody rises in the middle of a test.
		c.gold = 0
		c.passive_stacks = 0
		c.damage_log.clear()
		c._losses.clear()
		c._dash = {}
		c._pending_cast = {}
		c._early_cast = {}
		c._queued_cast = {}
		c._attack_ready_at = 0.0
		c.critting = false
		c.carried = false
		c.rebuild_perks()
		c.health = c.max_health
		c.mana = c.max_mana
		c.blink_to(Vector3(Arena.team_sign(c.team) * 34.0, 0.0, -7.0 + 2.0 * i))
		c.order_stop()
		c._acquire_timer = INF
	_put(hero, Vector3(-2.0, 0.0, 0.0))
	_put(rival, Vector3(2.0, 0.0, 0.0))
	_put(second, Vector3(2.5, 0.0, 2.5))
	await _seconds(0.05)
	_causes.clear()


## Their shots are too strong for a test that only passes by.
func _towers_rest(on: bool) -> void:
	for structure: Entity in game.structures:
		structure._attack_ready_at = INF if on else 0.0


func _put(c: Champion, at: Vector3) -> void:
	c.blink_to(at)
	c.order_stop()
	c._acquire_timer = INF


## The hero of the test turns into another one: the numbers and abilities, not the looks.
func _play_as(id: String) -> void:
	hero.champion_id = id
	hero.data = ChampionDB.get_champion(StringName(id))
	hero.augments = PackedStringArray()
	hero.rebuild_perks()
	hero.health = hero.max_health
	hero.mana = hero.max_mana


## Plays the hero of a card of its own and puts the rivals where they are wanted.
func _own(id: String, first: Vector3, other: Vector3) -> Perk:
	_play_as(AugmentDB.AUGMENTS[id]["hero"])
	_put(hero, Vector3.ZERO)
	_put(rival, first)
	_put(second, other)
	var perk: Perk = _gain(hero, id)
	hero.health = hero.max_health
	await _seconds(0.05)
	_causes.clear()
	return perk


func _all(target: Champion) -> float:
	var sum: float = 0.0
	for cause: StringName in _causes.get(target, {}):
		sum += _causes[target][cause]
	return sum


## What somebody has suffered from one thing alone.
func _by(target: Champion, cause: StringName) -> float:
	return float(_causes.get(target, {}).get(cause, 0.0))


## What one blow of an ability does to somebody, after armor.
func _blow(slot: int, target: Champion, part: float = 1.0) -> float:
	var ability: AbilityData = hero.get_ability(slot)
	var plate: float = target.armor if ability.damage_type == PHYSICAL else target.magic_resist
	return GameConst.mitigate(ability.compute_damage(hero, 5 if slot < 3 else 3) * part, plate)


func _gain(c: Champion, id: String) -> Perk:
	c.gain_augment(id)
	return c.get_perk(StringName(id))


## Puts an item into the bag of a hero, without paying.
func _give(c: Champion, id: String) -> Perk:
	c.items = PackedStringArray([id])
	c.rebuild_perks()
	c.health = c.max_health
	return c.get_perk(StringName(id))


func _press(c: Champion, at: Vector3 = Vector3.ZERO) -> String:
	return c.try_cast(Champion.ITEM_SLOT, at, -1)


## The damage of one blow after everything that changes it.
func _hit(from: Champion, target: Entity, amount: float = 100.0, is_ability: bool = true, type: int = TRUE) -> float:
	return target.take_damage(amount, type, from, is_ability)


func _kill(by: Champion, victim: Champion) -> void:
	victim.health = 1.0
	victim.take_damage(500.0, TRUE, by, true)


func _by_cause(target: Champion, cause: String) -> float:
	return float(_causes.get(target, {}).get(StringName(cause), 0.0))


func _tower() -> Tower:
	for structure: Entity in game.structures:
		if structure is Tower and structure.team != hero.team and structure.is_vulnerable() and not structure.dead:
			return structure as Tower
	return null


func _use(c: Champion, spell: String, at: Vector3, target: Entity = null) -> String:
	c.spells = PackedStringArray([spell, "flash" if spell != "flash" else "ghost"])
	return c.try_cast(Champion.SPELL_SLOT, at, target.net_id if target else -1)


# --- Everything that is true for all of them ----------------------------------------------------

func _look_over(kind: String, id: String) -> void:
	var text: String = AugmentDB.text(id) if kind == "augment" else ItemDB.stats_bbcode(id)
	_check(not text.contains("{") and not text.contains("}"), "text has a hole: " + text)
	_check((AugmentDB.icon(id) if kind == "augment" else ItemDB.icon(id)) != null, "has no picture")
	if kind == "augment":
		var subject: Champion = mage if AugmentDB.AUGMENTS[id].get("needs", "") == "ranged" else hero
		if AugmentDB.is_own(id):
			_play_as(AugmentDB.AUGMENTS[id]["hero"])
			var slot: int = AugmentDB.AUGMENTS[id]["slot"]
			var before: AbilityData = hero.get_ability(slot)
			_check(before == ChampionDB.get_champion(StringName(hero.champion_id)).abilities[slot], "the ability is the one of the file before the choice")
			_check(AugmentDB.suits(id, hero) and not AugmentDB.suits(id, rival if rival.champion_id != hero.champion_id else second), "belongs to one hero only")
			var cost: Array = [before.cast_range, before.color, before.description]
			hero.gain_augment(id)
			_check(hero.get_ability(slot) != before and hero.get_ability(slot).description.contains(AugmentDB.display_name(id)), "the tooltip tells about the change")
			_check(cost == [before.cast_range, before.color, before.description], "the file of the hero stays as it was")
			_play_as(AugmentDB.AUGMENTS[id]["hero"])
		_gain(subject, id)
		_check(subject.augments.has(id) and subject.get_perk(StringName(id)) != null, "is not owned after choosing it")
		_plain_numbers(subject, AugmentDB.AUGMENTS[id].get("stats", {}))
	else:
		hero.gold = 100000
		hero.blink_to(game.fountain_position(hero.team))
		_check(hero.buy_item(id) == "" and hero.items.has(id), "cannot be bought")
		_plain_numbers(hero, ItemDB.get_item(id).get("stats", {}))


## Every number of the table arrives at the hero.
func _plain_numbers(c: Champion, stats: Dictionary) -> void:
	var with: Dictionary = _sheet(c)
	var augments: PackedStringArray = c.augments
	var items: PackedStringArray = c.items
	c.augments = PackedStringArray()
	c.items = PackedStringArray()
	c.rebuild_perks()
	var without: Dictionary = _sheet(c)
	c.augments = augments
	c.items = items
	c.rebuild_perks()
	for key: String in stats:
		var wanted: float = float(stats[key])
		if key == "force":
			var ap: bool = c.likes_ability_power()
			_is(with["ap" if ap else "ad"] - without["ap" if ap else "ad"], wanted if ap else wanted * 0.6, key)
		elif key.ends_with("_pct") and not with.has(key):
			var plain: String = key.trim_suffix("_pct")
			_is(with[plain] / maxf(0.001, without[plain] + float(stats.get(plain, 0.0))), 1.0 + wanted, key)
		elif with.has(key):
			if not stats.has(key + "_pct"):
				_is(with[key] - without[key], wanted, key)
		else:
			_check(false, "nobody reads the number '%s'" % key)


func _sheet(c: Champion) -> Dictionary:
	return {"hp": c.max_health, "mana": c.max_mana, "ad": c.attack_damage, "ap": c.ability_power, "armor": c.armor, "mr": c.magic_resist,
			"as": c.base_attack_speed / c.data.attack_speed, "ms": c.base_move_speed, "haste": c.haste, "crit": c.crit, "crit_damage": c.crit_damage,
			"lifesteal": c.lifesteal, "omnivamp": c.omnivamp, "lethality": c.lethality, "armor_pen": c.armor_pen, "magic_pen": c.magic_pen,
			"magic_pen_pct": c.magic_pen_pct, "tenacity": c.tenacity, "heal_power": c.heal_power, "heal_in": c.heal_in, "size": c.body_size, "range": c.attack_range,
			"hp_regen": c.health_regen, "mana_regen": c.mana_regen}


# --- Drawing cards -------------------------------------------------------------------------------

func _cards() -> void:
	_subject = "cards"
	var tier: int = game.augment_tier(0)
	for c: Champion in game.champions:
		if c.brain == null or c.augments.is_empty():
			_check(c.augment_offer.size() == AugmentDB.CARDS, "%s has %d cards at the start" % [c.champion_id, c.augment_offer.size()])
		for i: int in range(c.augment_offer.size()):
			var id: String = c.augment_offer[i]
			_check(AugmentDB.tier(id) == tier, "everybody gets the same tier")
			_check(c.augment_offer.find(id) == i, "the same card twice")
			_check(AugmentDB.suits(id, c), "%s is of no use to %s" % [id, c.champion_id])
	var before: PackedStringArray = hero.augment_offer.duplicate()
	game.cmd_reroll(1)
	_check(hero.augment_offer[0] == before[0] and hero.augment_offer[1] != before[1] and hero.augment_offer[2] == before[2], "a new card replaces one card")
	_check(AugmentDB.tier(hero.augment_offer[1]) == tier and not before.has(hero.augment_offer[1]), "the new card is new and of the same tier")
	game.cmd_reroll(0)
	game.cmd_reroll(2)
	for id: String in hero.augment_offer:
		_check(not before.has(id), "a card that was sent away comes back: %s" % id)
	for wanted: int in range(3):
		for turn: int in range(60):
			var shown: PackedStringArray = AugmentDB.draw(hero, wanted, AugmentDB.CARDS)
			var sent: PackedStringArray = shown.duplicate()
			for place: int in range(AugmentDB.CARDS):
				var other: PackedStringArray = AugmentDB.draw(hero, wanted, 1, sent, sent)
				_check(other.size() == 1 and not sent.has(other[0]), "a new card is new in tier %d" % wanted)
				sent.append_array(other)
	var after: String = hero.augment_offer[1]
	game.cmd_reroll(1)
	_check(hero.augment_offer[1] == after, "one new card per place, not more")
	game.cmd_augment(5)
	_check(hero.augments.is_empty(), "there is no sixth card")
	game.cmd_augment(1)
	_check(hero.augments == PackedStringArray([after]) and hero.augment_offer.is_empty(), "the chosen card is the one owned")
	game.cmd_augment(0)
	_check(hero.augments.size() == 1, "one card per round")
	hero.add_xp(1e5)
	await _seconds(0.1)
	_check(hero.augment_offer.size() == 3 and hero.augment_round == 2, "the next round comes with level 7")
	game.cmd_augment(0)
	await _seconds(0.1)
	_check(hero.augment_offer.size() == 3 and hero.augment_round == 3, "rounds come one after the other")
	# On the battlefield the cards have to wait, until the hero is down.
	_check(hero.can_shop(), "the hero starts in its base")
	hero.global_position = Vector3(Arena.team_sign(hero.team) * (Arena.BASE_START_X - 1.0), 0.0, 0.0)
	var waiting: PackedStringArray = hero.augment_offer.duplicate()
	game.cmd_augment(0)
	game.cmd_reroll(0)
	_check(hero.augment_offer == waiting and hero.augments.size() == 2, "no choice on the battlefield")
	hero.dead = true
	game.cmd_augment(2)
	_check(hero.augments.size() == 3 and hero.augments[2] == waiting[2], "a choice while down")
	hero.dead = false
	hero.global_position = Vector3(-Arena.team_sign(hero.team) * Arena.FOUNTAIN_X, 0.0, 0.0)
	_check(not hero.can_shop(), "the base of the enemy is no shop")
	hero.global_position = Arena.fountain_position(hero.team)
	_check(int(ProjectSettings.get_setting("internationalization/rendering/root_node_layout_direction")) == Window.LAYOUT_DIRECTION_LTR - Window.LAYOUT_DIRECTION_APPLICATION_LOCALE
			and not get_tree().root.is_layout_rtl(), "a Hebrew Windows would mirror the screen")
	_check(PlayerController.holds_mouse(true, 1, true, true) and PlayerController.holds_mouse(true, 2, true, true), "the mouse leaves the full screen")
	_check(not PlayerController.holds_mouse(true, 0, true, true) and not PlayerController.holds_mouse(true, 1, false, true)
			and not PlayerController.holds_mouse(true, 1, true, false) and not PlayerController.holds_mouse(false, 1, true, true), "the mouse is caught")
	for id: String in AugmentDB.AUGMENTS:
		var about: bool = AugmentDB.AUGMENTS[id].has("slot") or AugmentDB.AUGMENTS[id].has("about")
		_check(about == AugmentDB.title(id).ends_with(")") and not AugmentDB.text(id).contains("{"), "%s names the key of its ability" % id)
		_check(about == (AugmentDB.keys(id) != "") and (not about or AugmentDB.text(id).contains(AugmentDB.keys(id))), "%s has the key in its text" % id)
	await _seconds(0.1)
	# Back home, alive, and not only at the fountain.
	hero.global_position = Vector3(Arena.team_sign(hero.team) * (Arena.BASE_START_X + 1.0), 0.0, 14.0)
	_check(hero.can_shop() and not game.is_in_fountain(hero), "the base is more than the fountain")
	game.cmd_augment(2)
	await _seconds(0.1)
	_check(hero.augments.size() == 4 and hero.augment_offer.is_empty(), "four augments, then no more")
	var bots: int = 0
	await _seconds(6.0)
	for c: Champion in game.champions:
		bots += 1 if c != hero and c.augments.size() == 1 else 0
	_check(bots == game.champions.size() - 1, "every bot picks a card, %d did" % bots)


## The gold that comes by itself does not wait for a fallen hero.
func _gold() -> void:
	await _reset("gold")
	var alive: int = hero.gold
	await _seconds(5.0)
	alive = hero.gold - alive
	hero.take_damage(99999.0, TRUE, null, true)
	hero.respawn_at = game.game_time + 30.0
	await _seconds(0.2)
	_check(hero.dead, "he does not fall")
	var down: int = hero.gold
	await _seconds(5.0)
	down = hero.gold - down
	_check(hero.dead, "he is up again too early")
	_is(float(alive), GameConst.PASSIVE_GOLD_PER_SEC * game.rush() * 5.0, "gold in five seconds", 0.06)
	_check(absi(down - alive) <= 1, "%d gold while he is down, %d while he stands" % [down, alive])
	hero.respawn()
	await _seconds(0.1)


## Q charges the next basic attack.
func _rogo() -> void:
	await _reset("rogo")
	_play_as("rogo")
	hero.ability_ranks = PackedInt32Array([5, 5, 5, 3])
	var ability := hero.get_ability(0) as StrikeAbility
	_put(hero, Vector3.ZERO)
	_put(second, Vector3(1.6, 0.0, 0.0))
	_put(rival, Vector3(1.6, 0.0, 1.6))
	var near: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(3.4, 0.0, 0.0))
	var away: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(7.5, 0.0, 0.0))
	for one: Minion in [near, away]:
		one.set_physics_process(false)
	await _seconds(0.05)
	var full: float = _blow(0, second)
	_causes.clear()
	hero.order_attack(second)
	await _until(func() -> bool: return _all(second) > 0.0, 3.0)
	_check(_by(second, &"heavy_slam") == 0.0, "a blow without the key is charged")
	var began: float = game.game_time
	_check(hero._attack_ready_at > began + 0.3, "he may strike again at once without the key")
	_check(hero.try_cast(0, Vector3(-5.0, 0.0, 0.0), -1) == "", "the key does nothing")
	_check(hero.order == Champion.Order.ATTACK and hero.status_flags & GameConst.FLAG_EMPOWERED, "he forgets whom he was fighting, or nobody sees the charge")
	await _until(func() -> bool: return _by(second, &"heavy_slam") > 0.0, 3.0)
	_check(game.game_time - began < 0.6, "the charged blow comes after %.2f s" % (game.game_time - began))
	_is(_by(second, &"heavy_slam"), full, "the charged blow", 0.03)
	_check(second.statuses.slow_amount > 0.3 and rival.statuses.slow_amount == 0.0, "no slow, or somebody else is slowed")
	_is(_all(rival), _blow(0, rival, 0.6), "the splash", 0.03)
	_check(near.health < near.max_health and away.health == away.max_health, "minions: %.0f close by, %.0f far away" % [near.health, away.health])
	near.free()
	away.free()
	_check(not (hero.status_flags & GameConst.FLAG_EMPOWERED), "the charge stays")
	await _seconds(2.0)
	_is(_by(second, &"heavy_slam"), full, "one charged blow", 0.03)
	hero.order_stop()
	hero.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	hero.try_cast(0, Vector3.ZERO, -1)
	await _seconds(ability.lasts + 0.2)
	_causes.clear()
	_check(not (hero.status_flags & GameConst.FLAG_EMPOWERED), "the charge never ends")
	hero.order_attack(second)
	await _until(func() -> bool: return _all(second) > 0.0, 3.0)
	_check(_by(second, &"heavy_slam") == 0.0, "a lost charge still strikes")
	hero.order_stop()
	# A tower takes the plain blow and leaves the charge. A minion may die of it.
	hero.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	hero.try_cast(0, Vector3.ZERO, -1)
	hero.deliver_attack(_tower())
	_check(not hero._strike.is_empty() and hero.status_flags & GameConst.FLAG_EMPOWERED, "a tower uses up the charge")
	var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(-1.5, 0.0, 0.0))
	minion.health = 5.0
	hero.deliver_attack(minion)
	_check(hero._strike.is_empty() and (not is_instance_valid(minion) or minion.dead), "the minion stands")
	await _seconds(0.2)


# --- Abilities --------------------------------------------------------------------------------------

## Every ability of every hero does to an enemy, or to its owner, what its numbers promise.
func _abilities() -> void:
	for c: Champion in game.champions:
		for slot: int in range(4):
			var ability: AbilityData = c.get_ability(slot)
			await _reset("%s %s (%s)" % [c.champion_id, "QWER"[slot], ability.display_name])
			var prey: Champion = rival if c.team == hero.team else hero
			var gap: float = 1.6 if ability.targeting == AbilityData.Targeting.NONE else minf(3.0, ability.cast_range * 0.7)
			_put(second if prey == rival else mage, Vector3(30.0, 0.0, 6.0))
			_put(c, Vector3(-2.0, 0.0, 0.0))
			_put(prey, Vector3(-2.0 + gap, 0.0, 0.0))
			var damage: float = ability.compute_damage(c, 5 if slot < 3 else 3)
			var expected: float = damage
			if ability.damage_type != TRUE:
				expected = GameConst.mitigate(damage, prey.armor if ability.damage_type == PHYSICAL else prey.magic_resist)
			var waiting: Array = ability.target_effects.map(func(effect: StatusEffectData) -> int: return effect.kind)
			var own: Array = ability.self_effects.map(func(effect: StatusEffectData) -> int: return effect.kind)
			var shield: float = 0.0
			await _seconds(0.05)
			_causes.clear()
			_check(c.try_cast(slot, prey.global_position, prey.net_id) == "", "cannot be cast")
			if ability is StrikeAbility:
				c.order_attack(prey)
			for i: int in range(120):
				await get_tree().physics_frame
				waiting = waiting.filter(func(kind: int) -> bool: return not prey.statuses.has_kind(kind))
				own = own.filter(func(kind: int) -> bool: return not c.statuses.has_kind(kind))
				shield = maxf(shield, c.statuses.shield)
			var dealt: float = 0.0
			for cause: StringName in _causes.get(prey, {}):
				dealt += _causes[prey][cause]
			_check(dealt >= expected * 0.98, "deals %.0f, promised %.0f" % [dealt, expected])
			_check(waiting.is_empty(), "the enemy never gets the effects %s" % [waiting])
			_check(own.is_empty(), "the hero never gets the effects %s" % [own])
			if ability is SelfBuffAbility and (ability as SelfBuffAbility).get_shield_value(c, 5 if slot < 3 else 3) > 0.0:
				_check(shield > 0.0, "gives no shield")
			if ability.friend_reach > 0.0:
				await _for_friends(c, slot, ability)


## What a hero of that level has bought by then (level and worth out of the bot matches).
const WORTH: Dictionary = {3: 1400, 5: 2300, 8: 3700, 11: 5600, 16: 9900}


func _grown(c: Champion, level: int) -> void:
	c.level = level
	c.items = PackedStringArray()
	c.ability_ranks = PackedInt32Array([0, 0, 0, 0])
	c.skill_points = level
	c.gold = WORTH[level]
	var stood: Vector3 = c.global_position
	c.global_position = Arena.fountain_position(c.team)  # Where the shop is.
	c.rebuild_perks()
	var brain := BotBrain.new(c)
	for i: int in range(3):
		brain._spend_skill_points()
	for i: int in range(12):
		brain._shop()
	c.global_position = stood
	c.gold = 0
	c.health = c.max_health
	c.mana = c.max_mana


const MEASURED: Array[int] = [3, 8, 16]


## How many seconds everybody needs to bring somebody down who does not defend itself.
## Nothing here can fail: it is there to be read when the numbers of the fights change.
func _duels() -> void:
	# --heroes=luria,rotem and --prey=erez measure a few of them only.
	for prey: String in String(NetworkManager.launch_options.get("prey", "duckduck,erez,stephen")).split(","):
		for id: String in String(NetworkManager.launch_options.get("heroes", ",".join(BLUE_CAST + RED_CAST))).split(","):
			var line: String = "DUEL %-8s -> %-8s" % [id, prey]
			for level: int in MEASURED:
				await _pair_up(id, prey, level)
				_put(rival, Vector3.ZERO)
				_put(hero, Vector3(-hero.attack_range - 1.0, 0.0, 0.0))
				await _seconds(0.05)
				var start: float = game.game_time
				var first: float = 0.0
				while not rival.dead and game.game_time - start < 25.0:
					for slot: int in [3, 2, 0, 1]:
						if hero.ability_ranks[slot] > 0:
							hero.try_cast(slot, rival.global_position, rival.net_id)
					if hero.order != Champion.Order.ATTACK and hero._pending_cast.is_empty():
						hero.order_attack(rival)
					await get_tree().physics_frame
					if game.game_time - start < 3.0:
						first = 1.0 - rival.health_fraction()
				line += "  | %2d: %4.1f s (3 s: %3.0f%%) of %4.0f" % [level, game.game_time - start, first * 100.0, rival.max_health]
			print(line)


## One against one, both with the items their gold is enough for, both with all they have. Above zero the first one wins, and the
## number is the share of health he has left: 30 means with 30 % of it. Every pair once; --part=1/8 takes every eighth of them,
## --heroes=amit only his. tools/fights.py adds the lines up.
## --tune=amit.max_health:720;amit.passive.stacks_per_cast:2 tries other numbers without touching a file.
func _fights() -> void:
	for change: String in String(NetworkManager.launch_options.get("tune", "")).split(";", false):
		var path: PackedStringArray = change.get_slice(":", 0).split(".")
		var at: Variant = ChampionDB.get_champion(StringName(path[0]))
		for step: String in path.slice(1, -1):
			at = at[int(step)] if at is Array else at.get(step)
		(at as Resource).set(path[-1], str_to_var(change.get_slice(":", 1)))
		print("TUNED ", change, " -> ", (at as Resource).get(path[-1]))
	var wanted: String = String(NetworkManager.launch_options.get("heroes", ""))
	var part: PackedStringArray = String(NetworkManager.launch_options.get("part", "1/1")).split("/")
	var index: int = 0
	for a: int in range(ChampionDB.IDS.size()):
		for b: int in range(a + 1, ChampionDB.IDS.size()):
			var id: String = ChampionDB.IDS[a]
			var prey: String = ChampionDB.IDS[b]
			if wanted != "" and not wanted.split(",").has(id) and not wanted.split(",").has(prey):
				continue
			for level: int in MEASURED:
				index += 1
				if index % int(part[1]) != int(part[0]) % int(part[1]):
					continue
				await _pair_up(id, prey, level)
				_put(hero, Vector3(-4.0, 0.0, 0.0))
				_put(rival, Vector3(4.0, 0.0, 0.0))
				await _seconds(0.05)
				var start: float = game.game_time
				while not rival.dead and not hero.dead and game.game_time - start < 30.0:
					_all_out(hero, rival)
					_all_out(rival, hero)
					await get_tree().physics_frame
				var score: float = (0.0 if hero.dead else hero.health_fraction()) * 100.0 - (0.0 if rival.dead else rival.health_fraction()) * 100.0
				print("FIGHT %s %s %d %.0f %.1f" % [id, prey, level, score, game.game_time - start])


func _all_out(c: Champion, foe: Champion) -> void:
	for slot: int in [3, 2, 0, 1]:
		if c.ability_ranks[slot] <= 0:
			continue
		var at: Vector3 = foe.global_position
		var dash := c.get_ability(slot) as DashAbility
		if dash and dash.mode == DashAbility.Mode.DASH and not dash.strikes() and c.planar_distance_to_point(at) <= c.attack_range + 1.0:
			at = c.global_position + Vector3(0.0, 0.0, 4.0 if c.global_position.z < 0.0 else -4.0)  # To the side: he is close enough.
		c.try_cast(slot, at, foe.net_id)
	if c.order != Champion.Order.ATTACK and c._pending_cast.is_empty():
		c.order_attack(foe)


## How many shots a tower needs, and how long it holds.
func _towers() -> void:
	var towers: Dictionary = {}
	for structure: Entity in game.structures:
		if structure is Tower and (structure as Tower).tier == 1:
			towers[structure.team] = structure
	var guard: Tower = towers[hero.team]
	for prey: String in ["duckduck", "erez", "stephen"]:
		var line: String = "TOWER on %-8s" % prey
		for level: int in MEASURED:
			await _pair_up("erez", prey, level)
			_put(hero, Vector3(Arena.team_sign(hero.team) * 44.0, 0.0, 0.0))
			await _seconds(1.6)
			var start: float = game.game_time
			var shots: int = guard.attack_seq
			_put(rival, guard.global_position + Vector3(Arena.team_sign(rival.team) * 5.0, 0.0, 0.0))
			while not rival.dead and game.game_time - start < 40.0:
				await get_tree().physics_frame
			line += "  | %2d: %4.1f s, %2d shots" % [level, game.game_time - start, guard.attack_seq - shots]
		print(line)
	var wall: Tower = towers[rival.team]
	var line: String = "SIEGE, seconds alone at minute 2 with level 5, 4 with 8, 7 with 11, 10 with 16:"
	for id: String in BLUE_CAST + RED_CAST:
		line += "\n    %-8s" % id
		for step: Vector2 in [Vector2(2.0, 5.0), Vector2(4.0, 8.0), Vector2(7.0, 11.0), Vector2(10.0, 16.0)]:
			await _pair_up(id, "rogo", int(step.y))
			_put(rival, Vector3(Arena.team_sign(rival.team) * 44.0, 0.0, 0.0))
			_put(hero, wall.global_position + Vector3(Arena.team_sign(hero.team) * (hero.attack_range + wall.radius + hero.radius - 0.2), 0.0, 0.0))
			game.spawn_minion(Minion.MinionType.SIEGE, hero.team, 0.0, wall.global_position + Vector3(Arena.team_sign(hero.team) * 9.0, 0.0, 4.0)).attack_damage = 0.0
			await _seconds(0.3)
			var left: float = wall.health
			var ends: float = game.game_time + 8.0
			while game.game_time < ends:
				hero.health = hero.max_health
				for minion: Minion in game.minions:
					minion.health = minion.max_health
				if hero.order != Champion.Order.ATTACK:
					hero.order_attack(wall)
				await get_tree().physics_frame
			var per_second: float = (left - wall.health) / 8.0 * GameConst.siege_factor(step.x * 60.0) / game.siege_factor()
			line += "  %4.0f" % (wall.max_health / maxf(0.01, per_second))
			wall.health = wall.max_health
	print(line)


func _pair_up(id: String, prey: String, level: int) -> void:
	await _reset("duels")
	_play_as(id)
	rival.champion_id = prey
	rival.data = ChampionDB.get_champion(StringName(prey))
	_grown(hero, level)
	_grown(rival, level)
	for other: Champion in game.champions:
		if other != hero and other != rival:
			_put(other, Vector3(Arena.team_sign(other.team) * 50.0, 0.0, 6.0))


## Shields and healing reach a friend beside the hero, and nobody far away.
func _for_friends(c: Champion, slot: int, ability: AbilityData) -> void:
	await _reset("%s %s for friends" % [c.champion_id, "QWER"[slot]])
	var friends: Array[Champion] = []
	for other: Champion in game.champions:
		if other.team == c.team and other != c:
			friends.append(other)
	_put(c, Vector3(-2.0, 0.0, 0.0))
	_put(friends[0], Vector3(1.0, 0.0, 0.6))
	_put(friends[1], Vector3(-24.0, 0.0, 0.0))
	for friend: Champion in friends:
		friend.health = friend.max_health * 0.4
	await _seconds(0.05)
	var before: Array = friends.map(func(friend: Champion) -> float: return friend.health)
	var rank: int = 5 if slot < 3 else 3
	c.try_cast(slot, Vector3(1.0, 0.0, 0.0), -1)
	var most: Array[float] = [0.0, 0.0]
	for i: int in range(90):
		await get_tree().physics_frame
		for k: int in range(2):
			most[k] = maxf(most[k], friends[k].statuses.shield)
	if not ability.friend_shield.is_empty():
		_is(most[0], ability.friend_value(ability.friend_shield, c, rank), "shield of the friend")
	if not ability.friend_heal.is_empty():
		_is(friends[0].health - before[0], ability.friend_value(ability.friend_heal, c, rank), "healing of the friend", 0.25)
		_check(c.healing_done > 0.0, "the healer gets the credit")
	_check(most[1] == 0.0 and friends[1].health - before[1] < 30.0, "a friend far away gets nothing")
	print("  friend of %s: shield %d, health +%d" % [_subject, roundi(most[0]), roundi(friends[0].health - before[0])])


# --- Hero spells ---------------------------------------------------------------------------------

## Mastery, trophies, titles, and the enemy one has to get even with.
func _profile() -> void:
	await _reset("profile")
	Profile._data = {}
	var win: Dictionary = {"hero": "rogo", "won": true, "k": 10, "d": 0, "a": 8, "best": true, "multi": 3, "mode": "mayhem", "cards": ["echo", "jackpot"], "behind": 5000, "friends": 1, "damage": 61000}
	var news: Dictionary = Profile.note(win)
	_check(Profile.points("rogo") == 196 and Profile.level("rogo") == 1, "a won match brings mastery 1, got %d points" % Profile.points("rogo"))
	for id: String in ["first_match", "first_win", "triple", "clean", "comeback", "hitter"]:
		_check((news["trophies"] as Array).has(id), "the trophy %s comes with the match" % id)
	_check(not Profile.has_trophy("row") and (news["cards"] as Array).size() == 2 and Profile.count("cards") == 2, "two new cards, no row of wins yet")
	Profile.note(win)
	_check((Profile.note(win)["trophies"] as Array).has("row") and (Profile.last["cards"] as Array).is_empty(), "three wins in a row, no new cards")
	Profile.note({"hero": "erez", "won": false, "k": 0, "d": 9, "a": 1, "mode": "aram"})
	_check(Profile.points("erez") == 62 and Profile.level("erez") == 0 and Profile.count("heroes") == 2 and Profile.count("heroes_won") == 1, "a lost match counts as well")
	_check(Profile.next_trophies(5).size() == 5 and Profile.done(Profile.next_trophies(5)[0]) >= Profile.done(Profile.next_trophies(5)[4]), "the closest trophies first")
	Profile.add_peanuts(15)
	_check(Profile.has_trophy("peanuts"), "fifteen peanuts")
	for id: String in Profile.TROPHIES:
		_check(Profile.trophy_picture(id) != null and Profile.goal(id) > 0, "the trophy %s has a picture and a goal" % id)
	Profile._data = {}
	Profile.last = {}
	var titles: Dictionary = AwardDB.hand_out({1: {"damage": 30000.0, "healed": 9000.0, "gold": 9000.0}, 2: {"damage": 20000.0, "healed": 2000.0, "taken": 9000.0, "gold": 8000.0}, 3: {"gold": 7000.0, "life": 200.0}, 4: {"gold": 6000.0}})
	_check(titles[1][0] == "damage" and titles[2][0] == "taken" and titles[3][0] == "life" and titles[4][0] == "gold", "everybody gets a title: %s" % titles)
	_check(AwardDB.words(["life", 200]) == "3:20 without falling" and AwardDB.words(["damage", 30000]) == "30.0k damage to heroes", "the words of the titles")
	game._grudges.clear()
	for i: int in range(GameConst.NEMESIS_FROM):
		_check(not game.is_nemesis(rival), "no nemesis after %d falls" % i)
		await _reset("profile")
		_kill(rival, hero)
	_check(game.is_nemesis(rival), "a nemesis after so many falls")
	await _reset("profile")
	var gold: int = hero.gold
	_kill(hero, rival)
	_check(not game.is_nemesis(rival) and hero.deeds.get("revenges", 0.0) == 1.0 and hero.gold >= gold + GameConst.REVENGE_GOLD, "revenge pays")


func _spell_flash() -> void:
	_check(_use(hero, "flash", Vector3(20.0, 0.0, 0.0)) == "", "works")
	_is(hero.global_position.x, 3.5, "place", 0.05)
	_check(hero.castable_wait(Champion.SPELL_SLOT) > 100.0, "has a cooldown")
	_check(hero.try_cast(Champion.SPELL_SLOT, Vector3.ZERO, -1) == "cooldown", "works only once")


func _spell_snowball() -> void:
	_put(hero, Vector3(-6.0, 0.0, 0.0))
	hero.spells = PackedStringArray(["snowball", "flash"])
	game.cmd_cast(Champion.SPELL_SLOT, Vector3(0.0, 0.0, 0.0), -1)
	await _seconds(0.6)
	_is(_by_cause(rival, "snowball"), SpellDB.amount("snowball", 10), "damage")
	_check(hero.spell_mark == rival.net_id, "sticks to the rival")
	_check(hero.try_cast(Champion.SPELL_SLOT, Vector3.ZERO, -1) == "", "second press")
	await _seconds(0.5)
	_check(hero.edge_distance_to(rival) < 1.5, "flies to the rival, ends %.1f m away" % hero.edge_distance_to(rival))
	_check(hero.spell_mark < 0 and hero.castable_wait(Champion.SPELL_SLOT) > 20.0, "is used up")
	await _reset(_subject)
	var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3(0.0, 0.0, 0.0))
	minion.set_physics_process(false)
	_use(hero, "snowball", Vector3(2.0, 0.0, 0.0))
	await _seconds(0.5)
	_check(_by_cause(rival, "snowball") == 0.0 and minion.health < minion.max_health, "the first enemy in the way stops it")


func _spell_ghost() -> void:
	var before: float = hero.get_move_speed()
	_use(hero, "ghost", Vector3.ZERO)
	_is(hero.get_move_speed() / before, 1.32, "speed")
	await _seconds(9.1)
	_is(hero.get_move_speed(), before, "speed afterwards")


func _spell_heal() -> void:
	_put(mage, Vector3(-4.0, 0.0, 2.0))
	hero.health = 300.0
	mage.health = 200.0
	_use(hero, "heal", Vector3.ZERO)
	_is(hero.health, 300.0 + SpellDB.amount("heal", 10), "own health")
	_is(mage.health, 200.0 + SpellDB.amount("heal", 10), "health of the friend")


func _spell_barrier() -> void:
	_use(hero, "barrier", Vector3.ZERO)
	_is(hero.statuses.shield, SpellDB.amount("barrier", 10), "shield")
	var before: float = hero.health
	_hit(rival, hero, 100.0)
	_is(hero.health, before, "health behind the shield")
	await _seconds(2.6)
	_is(hero.statuses.shield, 0.0, "shield afterwards")


func _spell_ignite() -> void:
	_check(_use(hero, "ignite", rival.global_position, rival) == "", "works")
	rival.health = 500.0
	rival.heal(100.0)
	_is(rival.health, 560.0, "healing while it burns")
	await _seconds(5.6)
	_is(_by_cause(rival, "ignite"), SpellDB.amount("ignite", 10), "damage", 0.03)


func _spell_exhaust() -> void:
	_use(hero, "exhaust", rival.global_position, rival)
	_is(_hit(rival, hero), 55.0, "damage of the exhausted")
	_check(rival.statuses.slow_amount > 0.34, "slows")
	await _seconds(3.6)
	_is(_hit(rival, hero), 100.0, "damage afterwards")


func _spell_cleanse() -> void:
	hero.apply_status(GameConst.Status.STUN, 0.0, 5.0, rival)
	hero.apply_status(GameConst.Status.SLOW, 0.5, 5.0, rival)
	hero.burn(rival, 500.0, 5.0, TRUE, &"test")
	_check(_use(hero, "cleanse", Vector3.ZERO) == "", "works while stunned")
	_check(not hero.statuses.stunned and hero.statuses.slow_amount == 0.0 and hero._burns.is_empty(), "shakes everything off")
	hero.apply_status(GameConst.Status.STUN, 0.0, 1.0, rival)
	_check(not hero.statuses.stunned, "nothing holds the hero")
	await _seconds(1.6)
	hero.apply_status(GameConst.Status.STUN, 0.0, 1.0, rival)
	_check(hero.statuses.stunned, "it ends")


# --- Silver ---------------------------------------------------------------------------------------

func _augment_snowball_professor() -> void:
	_gain(hero, "snowball_professor")
	_use(hero, "snowball", rival.global_position)
	_is(hero.castable_wait(Champion.SPELL_SLOT), 20.0, "cooldown", 0.03)
	await _seconds(0.5)
	_is(_by_cause(rival, "snowball"), SpellDB.amount("snowball", 10) + 110.0, "damage")
	hero.try_cast(Champion.SPELL_SLOT, Vector3.ZERO, -1)
	await _seconds(0.4)
	_is(hero.statuses.shield, 230.0, "shield")


func _augment_berry_lover() -> void:
	_gain(hero, "berry_lover")
	var most: float = hero.max_health
	hero.health = 200.0
	var relic: Node = game.get_node("World/Relics").get_child(0)
	relic.call("_on_activated_by", hero)
	_is(hero.max_health, most + 35.0, "health for good")
	_is(hero.health, 235.0 + hero.max_health * 0.12, "healing", 0.03)
	_check(hero.statuses.haste_amount > 0.29, "is faster")


func _augment_golden_trunk() -> void:
	_gain(hero, "golden_trunk")
	_check(absi(hero.gold - 350) <= 2, "gold at once: %d" % hero.gold)
	var before: int = hero.gold
	_kill(hero, rival)
	await _seconds(0.1)
	_check(hero.gold - before >= GameConst.KILL_GOLD + 55, "gold for a takedown: %d" % (hero.gold - before))


func _augment_cruel_winter() -> void:
	_gain(hero, "cruel_winter")
	_is(_hit(hero, rival), 100.0, "damage to the healthy")
	rival.health = rival.max_health * 0.39
	_is(_hit(hero, rival), 115.0, "damage to the wounded")


func _augment_cold_touch() -> void:
	_gain(hero, "cold_touch")
	_hit(hero, rival, 10.0, false)
	_check(rival.statuses.slow_amount == 0.0, "not with attacks")
	_hit(hero, rival, 10.0)
	_is(rival.statuses.slow_amount, 0.22, "slow")


func _augment_porcupine() -> void:
	_gain(hero, "porcupine")
	hero.take_damage(200.0, TRUE, rival, false)
	_is(_by_cause(rival, "porcupine"), GameConst.mitigate(36.0, rival.magic_resist), "damage back")


func _augment_bottomless_trunk() -> void:
	hero.items = PackedStringArray(["sapphire_crystal"])
	hero.rebuild_perks()
	var whole: float = hero.max_mana
	var price: float = hero.mana_cost(0)
	hero.mana = whole - 100.0
	_gain(hero, "bottomless_trunk")
	_is(hero.max_mana, whole * 2.0, "twice the mana, that of the items too")
	_is(hero.mana, whole * 2.0 - 100.0, "the new half is full")
	_check(price > 0.0 and hero.mana_cost(0) == price, "the price stays: %.0f, not %.0f" % [hero.mana_cost(0), price])
	hero.mana = price - 1.0
	_check(hero.try_cast(0, rival.global_position, rival.net_id) != "", "casts without mana")
	hero.mana = hero.max_mana
	_check(hero.try_cast(0, rival.global_position, rival.net_id) == "" and hero.mana < hero.max_mana - price * 0.9, "casts for nothing")


func _augment_long_trunk() -> void:
	var before: float = hero.attack_range
	_gain(hero, "long_trunk")
	_is(hero.attack_range - before, 0.8, "reach up close")
	before = shooter.attack_range
	_gain(shooter, "long_trunk")
	_is(shooter.attack_range - before, 1.5, "reach of a shooter")


func _augment_second_wind() -> void:
	_gain(hero, "second_wind")
	hero.health = hero.max_health * 0.3
	var before: float = hero.health
	await _seconds(1.0)
	_is(hero.health - before, hero.max_health * 0.016 + hero.health_regen, "healing in a second", 0.08)


func _augment_light_sleeper() -> void:
	_gain(hero, "light_sleeper")
	_kill(rival, hero)
	_is(hero.respawn_at - game.game_time, GameConst.respawn_time(10) * 0.65, "wait", 0.03)
	hero.respawn()
	_check(hero.statuses.haste_amount > 0.34, "runs back faster")


# --- Gold -------------------------------------------------------------------------------------------

func _augment_giant_tamer() -> void:
	_gain(hero, "giant_tamer")
	rival.max_health = hero.max_health + 550.0
	_is(_hit(hero, rival), 112.0, "damage to someone 550 bigger")
	rival.max_health = hero.max_health - 100.0
	_is(_hit(hero, rival), 100.0, "damage to someone smaller")


func _augment_ember_tusks() -> void:
	_gain(hero, "ember_tusks")
	_hit(hero, rival, 5.0)
	await _seconds(3.6)
	_is(_by_cause(rival, "ember_tusks"), GameConst.mitigate(12.0 + rival.max_health * 0.024, rival.magic_resist), "fire", 0.03)


func _augment_static_fur() -> void:
	_gain(hero, "static_fur")
	for i: int in range(4):
		_hit(hero, rival, 5.0)
	_check(_by_cause(rival, "static_fur") == 0.0, "not before the 5th hit")
	_hit(hero, rival, 5.0)
	_check(_by_cause(rival, "static_fur") > 50.0 and _by_cause(second, "static_fur") > 50.0, "jumps to both rivals")


func _augment_wounded_elephant() -> void:
	_gain(hero, "wounded_elephant")
	_is(_hit(hero, rival), 100.0, "damage with full health")
	hero.health = hero.max_health * 0.2
	var before: float = hero.health
	_is(_hit(hero, rival), 132.0, "damage when wounded")
	_is(hero.health - before, 132.0 * 0.14, "drinks", 0.03)


func _augment_never_stops_growing() -> void:
	hero.level = GameConst.MAX_LEVEL
	_gain(hero, "never_stops_growing")
	var before: float = hero.max_health
	_kill(hero, rival)
	await _seconds(0.05)
	_is(hero.max_health - before, 40.0, "health for a takedown")
	_is(hero.body_size, 1.02, "size")
	var minion: Minion = game.spawn_minion(Minion.MinionType.MELEE, rival.team, 0.0, Vector3.ZERO)
	minion.take_damage(1e5, TRUE, hero, true)
	await _seconds(0.05)
	_is(hero.max_health - before, 44.0, "health for a minion")


func _augment_dangerous_thoughts() -> void:
	_gain(hero, "dangerous_thoughts")
	hero.crit = 1.0
	_is(_hit(hero, rival), 150.0, "critical ability")
	_check(not hero.critting, "is over after the blow")
	hero.crit = 0.0
	_is(_hit(hero, rival), 100.0, "plain ability")


func _augment_last_bell() -> void:
	_gain(hero, "last_bell")
	rival.health = rival.max_health * 0.5
	_hit(hero, rival, 1.0)
	_check(not rival.dead, "leaves the healthy alone")
	rival.health = rival.max_health * 0.075
	_hit(hero, rival, 1.0)
	_check(rival.dead and hero.kills > 0, "rings for the weak")


func _augment_wrecking_ball() -> void:
	var tower: Tower = _tower()
	var plain: float = _hit(hero, tower, 100.0, false)
	var perk: Perk = _gain(hero, "wrecking_ball")
	_is(_hit(hero, tower, 100.0, false) / plain, 1.5, "damage to towers")
	_is(_hit(hero, rival), 100.0, "damage to heroes")
	tower.health = tower.max_health
	var before: int = hero.gold
	perk.on_tower(hero)
	_check(hero.gold - before == 200, "gold for a tower")


func _augment_a_big_friend() -> void:
	_gain(hero, "a_big_friend")
	await _seconds(4.3)
	_check(game.minions.any(func(m: Minion) -> bool: return m.team == hero.team and m.minion_type == Minion.MinionType.SIEGE), "an elephant comes")
	_check(game.minions.size() == 1, "only one: %d" % game.minions.size())


func _augment_again_again() -> void:
	_gain(hero, "again_again")
	var later: float = game.game_time + 20.0
	hero.cooldown_ends = PackedFloat32Array([later, later, later, later])
	_kill(hero, rival)
	await _seconds(0.05)
	_check(hero.get_cooldown_remaining(0) == 0.0 and hero.get_cooldown_remaining(1) == 0.0 and hero.get_cooldown_remaining(2) == 0.0, "Q, W and E are ready")
	_check(hero.get_cooldown_remaining(3) > 19.0, "R is not")


func _augment_kick_them_down() -> void:
	_gain(hero, "kick_them_down")
	_is(_hit(hero, rival), 100.0, "damage to the free")
	rival.apply_status(GameConst.Status.SLOW, 0.2, 1.0, hero)
	_is(_hit(hero, rival), 117.0, "damage to the slowed")


func _augment_angry_bees() -> void:
	_gain(mage, "angry_bees")
	_put(mage, Vector3(-3.0, 0.0, 0.0))
	mage.try_cast(0, rival.global_position, rival.net_id)
	await _seconds(1.8)
	var stung: float = _by_cause(rival, "angry_bees") + _by_cause(second, "angry_bees")
	_check(stung > 60.0, "three bees sting: %.0f" % stung)


func _augment_brave_heart() -> void:
	_gain(hero, "brave_heart")
	rival.apply_status(GameConst.Status.STUN, 0.0, 0.5, hero)
	_is(hero.statuses.shield, 190.0, "shield")


func _augment_honey_pot() -> void:
	_gain(hero, "honey_pot")
	hero.heal(150.0)
	_is(hero.statuses.shield, 150.0, "shield from too much healing")
	hero.heal(1000.0)
	_is(hero.statuses.shield, 320.0, "the pot is full")


func _augment_eagle_eye() -> void:
	_gain(mage, "eagle_eye")
	_put(mage, Vector3(-8.5, 0.0, 0.0))
	_is(_hit(mage, rival), 122.0, "damage from afar")
	_put(mage, Vector3(0.0, 0.0, 0.0))
	_is(_hit(mage, rival), 100.0, "damage from near")


func _augment_war_drum() -> void:
	_put(mage, Vector3(-5.0, 0.0, 2.0))
	_gain(hero, "war_drum")
	await _seconds(0.3)
	for c: Champion in [hero, mage]:
		_check(c.statuses.haste_amount > 0.09 and c.statuses.attack_speed_bonus > 0.21, "%s hears the drum" % c.champion_id)
	_check(rival.statuses.haste_amount == 0.0 and shooter.statuses.haste_amount == 0.0, "nobody else does")


# --- Prismatic --------------------------------------------------------------------------------------

func _augment_colossus() -> void:
	var perk: Perk = _gain(hero, "colossus")
	_is(perk.on_attack(hero, rival), hero.max_health * 0.022, "extra damage")


func _augment_glass_tusks() -> void:
	_gain(hero, "glass_tusks")
	_is(_hit(hero, rival), 142.0, "damage")


func _augment_phoenix_feather() -> void:
	_gain(hero, "phoenix_feather")
	hero.health = 1.0
	_hit(rival, hero, 500.0)
	_check(not hero.dead and hero.statuses.stasis, "freezes instead of falling")
	_is(_hit(rival, hero, 500.0), 0.0, "damage to the frozen")
	await _seconds(2.4)
	_check(not hero.statuses.stasis, "wakes up")
	_is(hero.health, hero.max_health * 0.55, "health", 0.04)
	_kill(rival, hero)
	_check(hero.dead, "only once")


## With every ultimate of the game: it must go off twice.
func _augment_echo() -> void:
	for c: Champion in game.champions:
		var sums: Array[float] = []
		for echo: bool in [false, true]:
			await _reset("augment echo")
			var prey: Champion = rival if c.team == hero.team else hero
			var next: Champion = second if c.team == hero.team else mage
			_put(c, Vector3(-2.0, 0.0, 0.0))
			_put(prey, Vector3(1.0, 0.0, 0.0))
			_put(next, Vector3(2.0, 0.0, 1.0))
			c.damage_dealt = 0.0
			var shield: float = 0.0
			if echo:
				_gain(c, "echo")
			_check(c.try_cast(3, prey.global_position, prey.net_id) == "", "%s cannot cast" % c.champion_id)
			for i: int in range(60):
				# Nobody runs out of health, and nobody is thrown out of the way.
				prey.health = prey.max_health
				next.health = next.max_health
				await _seconds(0.1)
				shield = maxf(shield, c.statuses.shield)
			sums.append(c.damage_dealt + shield)
		print("  echo %s: %.0f then %.0f" % [c.champion_id, sums[0], sums[1]])
		_check(sums[1] > sums[0] * 1.35, "%s: damage %.0f with echo, %.0f without" % [c.champion_id, sums[1], sums[0]])


func _augment_perpetual_motion() -> void:
	_gain(hero, "perpetual_motion")
	hero.cooldown_ends = PackedFloat32Array([game.game_time + 10.0, 0.0, 0.0, game.game_time + 50.0])
	_hit(hero, rival, 5.0)
	_is(hero.get_cooldown_remaining(0), 9.0, "cooldown of Q")
	_is(hero.get_cooldown_remaining(3), 49.0, "cooldown of R")


func _augment_twin_tusks() -> void:
	_gain(hero, "twin_tusks")
	hero.deliver_attack(rival)
	await _seconds(0.25)
	_is(_by_cause(rival, "twin_tusks"), GameConst.mitigate(hero.attack_damage * 0.5, rival.armor), "second blow")


func _augment_living_blizzard() -> void:
	_gain(hero, "living_blizzard")
	await _seconds(1.1)
	_check(_by_cause(rival, "living_blizzard") > 30.0 and rival.statuses.slow_amount > 0.19, "freezes the rival")
	_put(rival, Vector3(6.0, 0.0, 0.0))
	await _seconds(0.9)
	_check(rival.statuses.slow_amount == 0.0, "ends outside")


func _augment_snow_army() -> void:
	_gain(hero, "snow_army")
	var minion: Minion = game.spawn_minion(Minion.MinionType.CASTER, rival.team, 0.0, Vector3(1.0, 0.0, 0.0))
	minion.take_damage(1e5, TRUE, hero, true)
	await _seconds(1.0)
	_check(game.minions.any(func(m: Minion) -> bool: return m.team == hero.team and not m.dead), "the minion changes sides")


func _augment_endless_hunger() -> void:
	var before: float = hero.attack_damage
	_gain(hero, "endless_hunger")
	_hit(hero, rival, 5.0)
	_is(hero.attack_damage - before, 0.6, "attack damage after a hit")
	_kill(hero, rival)
	await _seconds(0.05)
	_is(hero.attack_damage - before, 7.8, "attack damage after a takedown", 0.1)


func _augment_falling_stars() -> void:
	_gain(hero, "falling_stars")
	hero.last_combat_time = game.game_time
	_put(second, Vector3(30.0, 0.0, 0.0))
	await _seconds(1.2)
	_check(_by_cause(rival, "falling_stars") > 100.0, "a star falls: %.0f" % _by_cause(rival, "falling_stars"))


func _augment_unstoppable() -> void:
	_gain(hero, "unstoppable")
	_check(hero.try_cast(3, rival.global_position, rival.net_id) == "", "casts")
	_check(hero.statuses.steady and hero.statuses.haste_amount > 0.29, "is steady and fast")
	hero.apply_status(GameConst.Status.STUN, 0.0, 1.0, rival)
	_check(not hero.statuses.stunned, "cannot be stunned")
	_is(_hit(rival, hero), 70.0, "damage taken")
	await _seconds(5.2)
	_is(_hit(rival, hero), 100.0, "damage taken afterwards")


func _augment_jackpot() -> void:
	_gain(hero, "jackpot")
	_check(hero.gold >= 2700 and hero.gold <= 2702, "gold: %d" % hero.gold)


func _augment_duck_parade() -> void:
	_gain(hero, "duck_parade")
	_put(rival, Vector3(0.6, 0.0, 0.0))
	await _seconds(1.3)
	_check(_by_cause(rival, "duck_parade") > 30.0, "runs the rival over: %.0f" % _by_cause(rival, "duck_parade"))
	_check(_by_cause(second, "duck_parade") == 0.0, "nobody further away")


## With every ultimate of the game: both rivals end up at the target.
func _augment_black_hole() -> void:
	for c: Champion in game.champions:
		await _reset("augment black_hole")
		var prey: Champion = rival if c.team == hero.team else hero
		var next: Champion = second if c.team == hero.team else mage
		_put(c, Vector3(-1.0, 0.0, 0.0))
		_put(prey, Vector3(2.0, 0.0, 0.0))
		_put(next, Vector3(3.0, 0.0, 4.0))
		_gain(c, "black_hole")
		_check(c.try_cast(3, prey.global_position, prey.net_id) == "", "%s cannot cast" % c.champion_id)
		await _seconds(0.42)
		var gap: float = prey.planar_distance_to_point(next.global_position)
		_check(gap < 3.2, "%s: the rivals stand %.1f m apart" % [c.champion_id, gap])
		await _seconds(1.0)  # The ultimate itself still comes down.


func _augment_revolution() -> void:
	_check(hero.try_cast(3, rival.global_position, rival.net_id) == "", "casts")
	var plain: float = hero.get_cooldown_remaining(3)
	await _reset(_subject)
	_gain(hero, "revolution")
	hero.try_cast(3, rival.global_position, rival.net_id)
	_is(hero.get_cooldown_remaining(3), plain * 0.5, "cooldown of R")


func _augment_blood_moon() -> void:
	_gain(hero, "blood_moon")
	hero.health = 300.0
	_is(_hit(hero, rival), 112.0, "damage")
	_is(hero.health, 300.0 + 112.0 * 0.22, "health")


func _augment_mosquito_bite() -> void:
	_gain(hero, "mosquito_bite")
	hero.health = 300.0
	_hit(hero, rival)
	_is(hero.health, 309.0, "health")


func _augment_elephant_on_ice() -> void:
	_gain(hero, "elephant_on_ice")
	hero.apply_status(GameConst.Status.STUN, 0.0, 1.0, rival)
	await _seconds(0.75)
	_check(hero.statuses.stunned, "still stunned after 0.75 s")
	await _seconds(0.12)
	_check(not hero.statuses.stunned, "free after 0.87 s")


# --- The shop -----------------------------------------------------------------------------------------

func _shop() -> void:
	await _reset("shop")
	for id: String in ItemDB.ITEMS:
		var sum: int = 0
		for part: String in ItemDB.parts(id):
			_check(ItemDB.exists(part), "%s is made of %s, which does not exist" % [id, part])
			sum += ItemDB.cost(part)
		_check(sum < ItemDB.cost(id) or sum == 0, "%s costs %d, its parts %d" % [id, ItemDB.cost(id), sum])
	hero.blink_to(game.fountain_position(hero.team))
	hero.gold = 1000
	_check(hero.buy_item("long_sword") == "" and hero.buy_item("ruby_crystal") == "" and hero.gold == 250, "two parts for 750, %d left" % hero.gold)
	_check(ItemDB.price("war_hammer", hero.items) == 600, "one of two swords is paid: %d" % ItemDB.price("war_hammer", hero.items))
	_check(hero.buy_item("war_hammer") == "not_enough_gold", "is not given away")
	hero.gold = 600
	_check(hero.buy_item("war_hammer") == "" and hero.items == PackedStringArray(["war_hammer", "ruby_crystal"]) and hero.gold == 0, "the hammer takes the place of the sword: %s" % [hero.items])
	hero.gold = 5000
	var left: int = 2900 - 950 - 400
	_check(ItemDB.price("triple_tusk", hero.items) == left, "both parts count: %d, not %d" % [ItemDB.price("triple_tusk", hero.items), left])
	_check(hero.buy_item("triple_tusk") == "" and hero.items == PackedStringArray(["triple_tusk"]) and hero.gold == 5000 - left, "parts are used up: %s" % [hero.items])
	_check(hero.buy_item("triple_tusk") == "already_owned", "no second one")
	hero.gold = 90000
	_check(hero.buy_item("boots") == "" and hero.buy_item("iron_boots") == "" and ItemDB.count(hero.items) == 2, "boots become better boots")
	_check(hero.buy_item("boots") == "one_pair" and hero.buy_item("mage_boots") == "one_pair", "one pair of boots")
	for id: String in ["long_sword", "long_sword", "vampire_fang", "dagger"]:
		_check(hero.buy_item(id) == "", "room for " + id)
	_check(hero.buy_item("ruby_crystal") == "inventory_full", "six places")
	_check(hero.buy_item("war_hammer") == "" and ItemDB.count(hero.items) == 5, "but room for what is made of the bag")
	_check(hero.buy_item("blood_tusk") == "" and ItemDB.count(hero.items) == 4, "a hammer and a fang go into the tusk: %s" % [hero.items])
	hero.gold = 0
	_check(hero.sell_item(hero.items.find("blood_tusk")) == "" and hero.gold == int(2800 * GameConst.SELL_RATIO), "sells for %d" % hero.gold)
	hero.blink_to(Vector3.ZERO)
	_check(hero.buy_item("dagger") == "not_in_base", "not on the bridge")
	# Every bot can finish its whole bag.
	for c: Champion in game.champions:
		await _reset("shop of " + c.champion_id)
		c.global_position = Arena.fountain_position(c.team)
		var brain := BotBrain.new(c)
		for i: int in range(40):
			c.gold += 700
			brain._shop()
			_check(c.gold < 7000 or ItemDB.count(c.items) == 6, "%s sits on %d gold with %s" % [c.champion_id, c.gold, c.items])
		var build: PackedStringArray = c.data.bot_item_build
		for id: String in build:
			_check(ItemDB.tier(id) == ItemDB.Tier.START or c.items.has(id), "%s never gets %s: %s" % [c.champion_id, id, c.items])


## What was bought or sold can be taken back until the hero leaves the base.
func _undo() -> void:
	await _reset("undo")
	hero.blink_to(game.fountain_position(hero.team))
	hero.gold = 2000
	_check(hero.undo_trade() == "nothing_to_undo", "nothing was bought yet")
	hero.buy_item("long_sword")
	hero.buy_item("ruby_crystal")
	_check(hero.undo_steps == 2 and hero.undo_trade() == "" and hero.items == PackedStringArray(["long_sword"]) and hero.gold == 2000 - ItemDB.cost("long_sword"), "the crystal goes back: %s, %d gold" % [hero.items, hero.gold])
	hero.buy_item("war_hammer")
	_check(hero.items == PackedStringArray(["war_hammer"]), "the sword goes into the hammer")
	_check(hero.undo_trade() == "" and hero.items == PackedStringArray(["long_sword"]), "the parts come back: %s" % [hero.items])
	_check(hero.undo_trade() == "" and hero.items.is_empty() and hero.gold == 2000 and hero.undo_steps == 0, "all the gold is back: %d" % hero.gold)
	# Something sold.
	hero.buy_item("long_sword")
	hero.sell_item(0)
	_check(hero.gold == 2000 - ItemDB.cost("long_sword") + ItemDB.sale_price("long_sword"), "sold for a part")
	_check(hero.undo_trade() == "" and hero.items == PackedStringArray(["long_sword"]) and hero.gold == 2000 - ItemDB.cost("long_sword"), "sold by mistake: %s, %d gold" % [hero.items, hero.gold])
	hero.sell_item(0)
	hero.gold = 0
	_check(hero.undo_trade() == "not_enough_gold" and hero.undo_steps == 2, "the money of the sale is spent")
	# Nobody gets healthy that way.
	hero.settle_trades()
	hero.gold = 5000
	hero.health = 300.0
	for i: int in range(3):
		hero.buy_item("ruby_crystal")
		hero.undo_trade()
	_is(hero.health, 300.0, "health after buying and giving back")
	# Until he leaves, fights or uses something.
	hero.buy_item("long_sword")
	hero.blink_to(Vector3.ZERO)
	_check(hero.undo_trade() == "not_in_base", "not on the bridge")
	await _seconds(0.1)
	hero.blink_to(game.fountain_position(hero.team))
	_check(hero.undo_steps == 0 and hero.undo_trade() == "nothing_to_undo" and hero.items == PackedStringArray(["long_sword"]), "it was carried out of the base")
	hero.buy_item("dagger")
	_hit(rival, hero, 10.0)
	_check(hero.undo_steps == 0, "a blow in the base")
	hero.buy_item("ruby_crystal")
	_hit(hero, rival, 10.0)
	_check(hero.undo_steps == 0, "a shot out of the base")
	hero.items = PackedStringArray()
	hero.buy_item("village_drum")
	_check(hero.undo_steps == 1 and _press(hero) == "" and hero.undo_steps == 0, "the drum was beaten")


## Items change their places, and places may be empty.
func _bag() -> void:
	await _reset("bag")
	hero.blink_to(game.fountain_position(hero.team))
	hero.gold = 90000
	for id: String in ["long_sword", "village_drum", "boots"]:
		hero.buy_item(id)
	_check(hero.move_item(0, 5) == "" and hero.items == PackedStringArray(["", "village_drum", "boots", "", "", "long_sword"]), "to an empty place: %s" % [hero.items])
	_check(hero.move_item(5, 1) == "" and hero.items == PackedStringArray(["", "long_sword", "boots", "", "", "village_drum"]), "two change places: %s" % [hero.items])
	for wrong: Array in [[-1, 2], [2, -1], [2, 6], [6, 2], [0, 3], [1, 1], [99, 99]]:
		_check(hero.move_item(wrong[0], wrong[1]) == "invalid", "%s is no move" % [wrong])
	_check(ItemDB.count(hero.items) == 3 and hero.get_castable(Champion.ITEM_SLOT) == null and hero.get_castable(Champion.ITEM_SLOT + 5) != null, "the drum lies under the last key")
	_check(hero.try_cast(Champion.ITEM_SLOT, Vector3.ZERO, -1) != "" and hero.try_cast(Champion.ITEM_SLOT + 5, Vector3.ZERO, -1) == "", "and is beaten there")
	var wait: float = hero.castable_wait(Champion.ITEM_SLOT + 5)
	_check(wait > 30.0, "it rests: %.1f" % wait)
	hero.move_item(5, 0)
	_is(hero.castable_wait(Champion.ITEM_SLOT), wait, "the cooldown moves along")
	hero.buy_item("dagger")
	_check(hero.items == PackedStringArray(["village_drum", "long_sword", "boots", "dagger"]), "the first empty place is taken: %s" % [hero.items])
	hero.move_item(1, 4)
	hero.buy_item("war_hammer")
	_check(hero.items == PackedStringArray(["village_drum", "", "boots", "dagger", "war_hammer"]), "a better item comes where its part was: %s" % [hero.items])
	hero.undo_trade()
	_check(hero.items == PackedStringArray(["village_drum", "", "boots", "dagger", "long_sword"]), "undo keeps the places: %s" % [hero.items])
	hero.move_item(3, 1)
	hero.undo_trade()
	_check(hero.items == PackedStringArray(["village_drum", "", "boots", "", "long_sword"]), "undo takes the right thing after moving: %s" % [hero.items])
	_check(hero.sell_item(1) == "invalid" and hero.sell_item(4) == "" and hero.items == PackedStringArray(["village_drum", "", "boots"]), "selling: %s" % [hero.items])
	for id: String in ["long_sword", "ruby_crystal", "dagger", "vampire_fang"]:
		_check(hero.buy_item(id) == "", "room for " + id)
	_check(hero.buy_item("amp_tome") == "inventory_full" and ItemDB.count(hero.items) == 6, "six places")


## Heal and shield power counts for everything a hero gives, himself too.
func _mending() -> void:
	var seen: PackedStringArray = []
	for id: StringName in ChampionDB.IDS:
		for slot: int in range(4):
			var given: Array[Vector2] = []
			for power: float in [0.0, 0.5]:
				await _reset("mending of %s %d" % [id, slot])
				_play_as(String(id))
				_put(rival, Vector3(60.0, 0.0, 0.0))  # Nobody disturbs.
				_put(second, Vector3(60.0, 0.0, 3.0))
				_put(mage, Vector3(0.0, 0.0, 1.0))
				hero.health = 200.0
				mage.health = 200.0
				hero.heal_power = power
				hero.try_cast(slot, Vector3(0.5, 0.0, 1.0), mage.net_id)
				var most := Vector2.ZERO
				for frame: int in range(50):
					await get_tree().process_frame
					hero.heal_power = power
					most = most.max(Vector2(hero.statuses.shield + hero.health - 200.0, mage.statuses.shield + mage.health - 200.0))
				given.append(most)
			for who: int in range(2):
				if given[0][who] > 25.0:
					seen.append("%s %s %s" % [id, "QWER"[slot], ["self", "friend"][who]])
					var more: float = given[1][who] / given[0][who]
					_check(more > 1.35 and more < 1.62, "%.0f grows to %.0f for %s, not by half" % [given[0][who], given[1][who], ["himself", "a friend"][who]])
	# Amit's beat heals him for every hero it hits.
	var won: Array[float] = []
	for power: float in [0.0, 0.5]:
		await _reset("mending of amit E")
		_play_as("amit")
		_put(rival, Vector3(3.0, 0.0, 0.0))
		_put(second, Vector3(3.5, 0.0, 0.5))
		hero.health = 200.0
		hero.health_regen = 0.0
		hero.heal_power = power
		var groove := hero.get_ability(2) as AreaAbility
		var each: float = groove.drink_value(hero, 1)
		groove.execute(hero, 1, rival.global_position, null)
		await _seconds(groove.delay + 0.2)
		won.append(hero.health - 200.0)
		_is(won[-1], each * 2.0, "health for both of them")
	_is(won[1], won[0] * 1.5, "with half as much power on top")
	# The passives, and the ability that gives back what was lost.
	var blow := func() -> void: hero.data.passive.on_basic_attack(hero, rival)
	var ways: Dictionary = {"duckduck": blow, "edgy": blow, "rogo": blow, "rotem": blow,
			"oran": func() -> void: hero.data.passive.on_tick(hero, 0.01),
			"luria": func() -> void: hero.get_ability(2).execute(hero, 5, Vector3.ZERO, null)}
	for id: String in ways:
		var given: Array[float] = []
		for power: float in [0.0, 0.5]:
			await _reset("mending of the passive of " + id)
			_play_as(id)
			_put(rival, Vector3(60.0, 0.0, 0.0))
			_put(second, Vector3(60.0, 0.0, 3.0))
			if id == "luria":
				_check(hero.get_ability(2) is ReturnAbility, "the ability that gives back is somewhere else")
				_hit(rival, hero, 300.0)
			else:
				hero.health = 300.0
				hero.passive_stacks = hero.data.passive.get_max_stacks() - (1 if hero.data.passive is AttackCounterPassive else 0)
			hero.heal_power = power
			var before: float = hero.health + hero.statuses.shield
			(ways[id] as Callable).call()
			given.append(hero.health + hero.statuses.shield - before)
		_check(given[0] > 10.0, "gives nothing: %.1f" % given[0])
		_is(given[1], given[0] * 1.5, "with half as much power on top")
	_subject = "mending"
	print("MENDING ", ", ".join(seen))
	_check(seen.size() >= 8, "only %d heals and shields were found" % seen.size())


# --- Items ----------------------------------------------------------------------------------------------

func _item_shadow_fang() -> void:
	var perk: Perk = _give(hero, "shadow_fang")
	hero.last_combat_time = game.game_time
	await _seconds(0.2)
	_is(perk.on_attack(hero, rival), 0.0, "bite in the middle of a fight")
	hero.last_combat_time = game.game_time - 5.0
	await _seconds(0.2)
	_is(perk.on_attack(hero, rival), 110.0 + hero.attack_damage * 0.3, "bite out of the calm")
	_is(rival.statuses.slow_amount, 0.35, "slow")
	_is(perk.on_attack(hero, rival), 0.0, "second bite")


func _item_feast_fang() -> void:
	_give(hero, "feast_fang")
	hero.health = 200.0
	_kill(hero, rival)
	_check(hero.health >= 200.0 + hero.max_health * 0.14 and hero.health < 260.0 + hero.max_health * 0.14, "health after the meal: %.0f of %.0f" % [hero.health, hero.max_health])
	_is(hero.statuses.haste_amount, 0.3, "speed")


func _item_dusk_cloak() -> void:
	_give(hero, "dusk_cloak")
	_is(_hit(rival, hero, 200.0, false), 200.0, "basic attack")
	_is(_hit(rival, hero, 30.0, true), 30.0, "small ability")
	_is(_hit(rival, hero, 200.0, true), 100.0, "first ability")
	_is(_hit(rival, hero, 200.0, true), 200.0, "second ability")


func _item_dawn_spear() -> void:
	_give(hero, "dawn_spear")
	_is(_hit(hero, rival), 100.0, "first ability")
	_is(_hit(hero, second), 104.0, "the same ability hits somebody else")
	for i: int in range(4):
		await _seconds(0.45)
		_hit(hero, rival, 10.0)
	_is(_hit(hero, rival), 116.0, "after many")
	_is(_hit(hero, rival, 100.0, false), 100.0, "basic attack")
	await _seconds(6.2)
	_is(_hit(hero, rival), 100.0, "after a break")


func _item_storm_charm() -> void:
	_give(hero, "storm_charm")
	hero.deliver_attack(rival)
	_is(_by_cause(rival, "storm_charm"), GameConst.mitigate(43.0, rival.magic_resist), "spark")


## What burns or strikes by itself is no ability: it must not feed the items that wait for one.
func _procs() -> void:
	await _reset("procs")
	hero.items = PackedStringArray(["titan_plate", "dawn_spear", "deep_well"])
	hero.rebuild_perks()
	hero.mana = 100.0
	rival.burn(hero, 200.0, 3.0, TRUE, &"somewhere")
	await _seconds(3.2)
	_check(_by_cause(rival, "titan_plate") > 20.0 and _by_cause(rival, "somewhere") > 100.0, "nothing burns: %s" % [_causes.get(rival, {})])
	_check(hero.get_perk(&"dawn_spear").stacks == 0, "the fire feeds the spear: %d" % hero.get_perk(&"dawn_spear").stacks)
	_check(hero.mana < 100.0 + 3.4 * hero.mana_regen + 1.0, "the fire feeds the well: %.0f mana" % hero.mana)
	_is(_by_cause(rival, "somewhere"), 200.0, "the burning itself", 0.05)


func _item_raven_quill() -> void:
	_give(hero, "raven_quill")
	_is(_hit(hero, rival), 100.0, "healthy")
	rival.health = rival.max_health * 0.39
	_is(_hit(hero, rival), 115.0, "wounded")
	_is(_hit(hero, rival, 50.0, false), 50.0, "basic attack")


func _item_deep_well() -> void:
	_give(hero, "deep_well")
	hero.mana = hero.max_mana * 0.2
	_is(_hit(hero, rival), 100.0, "with little mana")
	_is(hero.mana, hero.max_mana * 0.28, "mana that comes back", 0.03)
	_hit(hero, rival, 10.0)
	_is(hero.mana, hero.max_mana * 0.28, "not twice", 0.03)
	hero.mana = hero.max_mana
	_is(_hit(hero, rival), 108.0, "with much mana")


func _item_river_shell() -> void:
	_give(hero, "river_shell")
	rival.apply_status(GameConst.Status.SLOW, 0.3, 1.0, hero)
	_is(hero.statuses.shield, 100.0 + hero.max_mana * 0.05, "shield")
	hero.statuses.clear()
	rival.apply_status(GameConst.Status.STUN, 0.0, 1.0, hero)
	_is(hero.statuses.shield, 0.0, "not every time")


func _item_old_oak() -> void:
	_give(hero, "old_oak")
	hero.last_combat_time = -100.0
	await _seconds(0.3)
	var bare := Vector2(hero.armor, hero.magic_resist)
	for i: int in range(13):
		hero.last_combat_time = game.game_time
		await _seconds(0.5)
	_is(hero.armor, bare.x * 1.25, "armor after a long fight")
	_is(hero.magic_resist, bare.y * 1.25, "magic resist after a long fight")
	hero.last_combat_time = game.game_time - 5.0
	await _seconds(0.3)
	_is(hero.armor, bare.x, "armor after a rest")


func _item_moon_harp() -> void:
	_give(hero, "moon_harp")
	hero.aided(mage, 100.0)
	_is(hero.statuses.strength, 0.1, "own strength")
	_is(mage.statuses.strength, 0.1, "strength of the friend")
	_is(_hit(mage, rival), 110.0, "what the friend does")
	# With a real ability.
	await _reset(_subject)
	_play_as("stephen")
	_give(hero, "moon_harp")
	_put(mage, Vector3(-2.0, 0.0, 1.5))
	_check(hero.try_cast(1, mage.global_position, mage.net_id) == "", "casts")
	_check(await _until(func() -> bool: return mage.statuses.strength > 0.09, 1.0), "an ability for a friend does not reach the harp")


func _item_echo_bell() -> void:
	_give(hero, "echo_bell")
	_put(mage, Vector3(-3.0, 0.0, 2.0))
	_put(shooter, Vector3(-4.0, 0.0, -2.0))
	shooter.health = 200.0
	hero.aided(mage, 200.0)
	_is(shooter.health, 280.0, "the second friend", 0.03)
	hero.aided(mage, 200.0)
	_is(shooter.health, 280.0, "not again at once", 0.03)
	await _seconds(2.1)
	shooter.health = shooter.max_health
	hero.health = 300.0
	hero.aided(mage, 200.0)
	_is(hero.health, 380.0, "himself", 0.03)


func _item_herd_banner() -> void:
	_give(hero, "herd_banner")
	_put(mage, Vector3(-3.0, 0.0, 2.0))
	mage.health = mage.max_health * 0.3
	await _seconds(0.1)
	_is(mage.statuses.shield, 0.0, "without a blow")
	_hit(rival, mage, 10.0)
	await _seconds(0.1)
	_is(mage.statuses.shield, 250.0 * 1.08, "shield of the friend")
	mage.statuses.clear()
	_hit(rival, mage, 10.0)
	await _seconds(0.1)
	_is(mage.statuses.shield, 0.0, "only once")


func _item_clear_spring() -> void:
	_give(hero, "clear_spring")
	_put(mage, Vector3(2.0, 0.0, -2.0))
	mage.health = 200.0
	mage.apply_status(GameConst.Status.STUN, 0.0, 3.0, rival)
	_check(mage.statuses.stunned and _press(hero, Vector3(2.5, 0.0, -2.0)) == "", "works")
	await _seconds(0.1)
	_check(not mage.statuses.stunned, "the friend is free")
	_is(mage.health, 200.0 + 210.0 * 1.12, "health of the friend", 0.03)
	_is(hero.castable_wait(Champion.ITEM_SLOT), 60.0, "cooldown", 0.02)
	await _reset(_subject)
	_give(hero, "clear_spring")
	hero.health = 200.0
	_press(hero, Vector3(6.0, 0.0, 0.0))
	_is(hero.health, 200.0 + 210.0 * 1.12, "nobody there: himself", 0.03)


func _item_guardian_horn() -> void:
	_give(hero, "guardian_horn")
	_is(_hit(rival, hero, 100.0), 89.0, "big blow")
	_is(_hit(rival, hero, 10.0), 6.0, "small blow")


func _item_blade_of_ruin() -> void:
	var perk: Perk = _give(hero, "blade_of_ruin")
	rival.health = 1000.0
	_is(perk.on_attack(hero, rival), 65.0, "bite up close")
	_is(_give(shooter, "blade_of_ruin").on_attack(shooter, rival), 40.0, "bite of a shooter")


func _item_storm_bow() -> void:
	_give(hero, "storm_bow")
	hero.crit = 0.0
	hero.deliver_attack(rival)
	_is(_by_cause(second, "storm_bow"), GameConst.mitigate(hero.attack_damage * 0.35, second.armor), "bolt to the neighbour")
	_check(_by_cause(rival, "storm_bow") == 0.0, "not to the target itself")


func _item_blood_tusk() -> void:
	_give(hero, "blood_tusk")
	hero.last_combat_time = -100.0
	hero.heal(100.0)
	_is(hero.statuses.shield, 0.0, "shield without a fight")
	hero.last_combat_time = game.game_time
	hero.heal(100.0)
	_is(hero.statuses.shield, 100.0, "shield")
	hero.heal(1000.0)
	_is(hero.statuses.shield, 220.0, "largest shield")


func _item_night_runner() -> void:
	_give(hero, "night_runner")
	_check(_press(hero) == "" and _press(hero) == "cooldown", "works once")
	_is(hero.statuses.haste_amount, 0.25, "speed")
	await _seconds(0.3)
	_check(hero.castable_wait(Champion.ITEM_SLOT) > 40.0, "shows its cooldown: %.0f" % hero.castable_wait(Champion.ITEM_SLOT))


func _item_rusty_saw() -> void:
	_give(hero, "rusty_saw")
	_hit(hero, rival, 5.0, false)
	rival.health = 500.0
	rival.heal(100.0)
	_is(rival.health, 560.0, "healing of the wounded")


func _item_triple_tusk() -> void:
	var perk: Perk = _give(hero, "triple_tusk")
	_is(perk.on_attack(hero, rival), 0.0, "plain attack")
	hero.try_cast(0, rival.global_position, rival.net_id)
	_is(perk.on_attack(hero, rival), hero.attack_damage * 0.8, "attack after an ability")
	_is(perk.on_attack(hero, rival), 0.0, "the attack after that")


func _item_black_axe() -> void:
	_give(hero, "black_axe")
	for i: int in range(7):
		_hit(hero, rival, 1.0, false, PHYSICAL)
	_is(rival.statuses.sunder, 0.25, "broken armor")
	_is(_hit(second, hero, 100.0, false, PHYSICAL), GameConst.mitigate(100.0, hero.armor), "damage to others")
	_is(_hit(shooter, rival, 100.0, false, PHYSICAL), GameConst.mitigate(100.0, rival.armor * 0.75), "damage by a friend")
	await _seconds(6.2)
	_is(rival.statuses.sunder, 0.0, "broken armor later")


func _item_elephant_cleaver() -> void:
	_give(hero, "elephant_cleaver")
	hero.deliver_attack(rival)
	_is(_by_cause(second, "elephant_cleaver"), GameConst.mitigate(hero.attack_damage * 0.45, second.armor), "damage beside the target")
	_check(_by_cause(rival, "elephant_cleaver") == 0.0, "the target itself is hit once")


func _item_last_stand() -> void:
	_give(hero, "last_stand")
	hero.health = hero.max_health * 0.5
	_hit(rival, hero, hero.max_health * 0.1)
	_is(hero.statuses.shield, 0.0, "shield above 30 %")
	_hit(rival, hero, hero.max_health * 0.15)
	_is(hero.statuses.shield, 120.0 + hero.max_health * 0.2, "shield")
	hero.statuses.clear()
	_hit(rival, hero, 5.0)
	_is(hero.statuses.shield, 0.0, "second shield")


func _item_golden_egg() -> void:
	_give(hero, "golden_egg")
	hero.health = 1.0
	_hit(rival, hero, 500.0)
	_check(not hero.dead and hero.statuses.stasis, "becomes an egg")
	await _seconds(3.3)
	_check(not hero.statuses.stasis, "hatches")
	_is(hero.health, hero.max_health * 0.4, "health", 0.12)
	_kill(rival, hero)
	_check(hero.dead, "only once")


func _item_thunder_echo() -> void:
	_give(mage, "thunder_echo")
	_hit(mage, rival, 5.0, false)
	_check(_by_cause(rival, "thunder_echo") == 0.0, "not with attacks")
	_hit(mage, rival, 5.0)
	var damage: float = GameConst.mitigate(110.0 + mage.ability_power * 0.12, rival.magic_resist)
	_is(_by_cause(rival, "thunder_echo"), damage, "lightning")
	_check(_by_cause(second, "thunder_echo") > damage * 0.8, "jumps on")
	_hit(mage, rival, 5.0)
	_is(_by_cause(rival, "thunder_echo"), damage, "not twice at once")


func _item_ember_mask() -> void:
	_give(mage, "ember_mask")
	_hit(mage, rival, 5.0)
	await _seconds(3.2)
	_is(_by_cause(rival, "ember_mask"), GameConst.mitigate(rival.max_health * 0.03, rival.magic_resist), "fire", 0.03)


func _item_crystal_heart() -> void:
	_give(mage, "crystal_heart")
	_hit(mage, rival, 5.0, false)
	_is(rival.statuses.slow_amount, 0.0, "slow of an attack")
	_hit(mage, rival, 5.0)
	_is(rival.statuses.slow_amount, 0.25, "slow of an ability")


func _item_leech_staff() -> void:
	var perk: Perk = _give(mage, "leech_staff")
	mage.last_combat_time = -100.0
	await _seconds(0.1)
	_is(_hit(mage, rival, 100.0), 100.0, "first hit")
	mage.last_combat_time = game.game_time
	await _seconds(2.6)
	_check(perk.stacks == 2, "two steps after 2.6 seconds, not %d" % perk.stacks)
	for i: int in range(6):
		mage.last_combat_time = game.game_time
		await _seconds(1.0)
	_is(_hit(mage, rival, 100.0), 110.0, "damage in a long fight")
	await _seconds(4.5)
	_is(_hit(mage, rival, 100.0), 100.0, "damage after a rest")


func _item_plague_book() -> void:
	_give(mage, "plague_book")
	_hit(mage, rival, 5.0)
	rival.health = 500.0
	rival.heal(100.0)
	_is(rival.health, 560.0, "healing of the wounded")


func _item_frozen_hourglass() -> void:
	_give(mage, "frozen_hourglass")
	_check(_press(mage) == "" and mage.statuses.stasis, "time stops")
	_is(_hit(rival, mage, 500.0), 0.0, "damage to the frozen")
	await _seconds(2.6)
	_check(not mage.statuses.stasis and mage.can_control(), "goes on")


func _item_ember_cinder() -> void:
	_give(hero, "ember_cinder")
	_put(rival, Vector3(0.5, 0.0, 0.0))
	_causes.clear()
	await _seconds(2.05)
	_is(_by_cause(rival, "ember_cinder"), GameConst.mitigate(17.0 * 2.0, rival.magic_resist), "damage in 2 seconds", 0.30)


func _item_titan_plate() -> void:
	_give(hero, "titan_plate")
	_put(rival, Vector3(0.5, 0.0, 0.0))
	_causes.clear()
	await _seconds(2.05)
	_is(_by_cause(rival, "titan_plate"), GameConst.mitigate((12.0 + float(hero.level) + hero.max_health * 0.005) * 2.0, rival.magic_resist), "damage in 2 seconds", 0.30)
	_check(_by_cause(second, "titan_plate") == 0.0, "nobody further away")


func _item_thorn_mail() -> void:
	_give(hero, "thorn_mail")
	_hit(rival, hero, 50.0, true)
	_check(_by_cause(rival, "thorn_mail") == 0.0, "not for abilities")
	_hit(rival, hero, 50.0, false)
	_is(_by_cause(rival, "thorn_mail"), GameConst.mitigate(18.0 + hero.armor * 0.12, rival.magic_resist), "thorns")
	_is(rival.statuses.wound, 0.4, "wound")


func _item_frozen_giant() -> void:
	_give(hero, "frozen_giant")
	_check(_press(hero) == "", "works")
	_is(rival.statuses.slow_amount, 0.55, "slow")
	_check(mage.statuses.slow_amount == 0.0, "friends stay fast")


func _item_mirror_shell() -> void:
	_give(hero, "mirror_shell")
	await _seconds(0.1)
	var whole: float = roundf(hero.max_health * 0.15)
	_is(_hit(rival, hero, 100.0, true, TRUE), 100.0, "true damage")
	hero.magic_resist = 0.0
	_is(_hit(rival, hero, 100.0, true, MAGIC), 0.0, "magic damage")
	_is(_hit(rival, hero, whole, true, MAGIC), 100.0, "what the mirror lets through", 0.03)
	await _seconds(12.2)
	hero.magic_resist = 0.0
	_is(_hit(rival, hero, 100.0, true, MAGIC), 0.0, "magic damage after a while")


func _item_mammoth_heart() -> void:
	var perk: Perk = _give(hero, "mammoth_heart")
	var most: float = hero.max_health
	_is(perk.on_attack(hero, rival), (most + 14.0) * 0.045, "extra damage")
	_is(hero.max_health, most + 14.0, "health for good")
	_is(perk.on_attack(hero, rival), 0.0, "extra damage at once again")


func _item_iron_boots() -> void:
	_give(hero, "iron_boots")
	_is(_hit(rival, hero, 100.0, false), 90.0, "basic attack")
	_is(_hit(rival, hero, 100.0, true), 100.0, "ability")


func _item_village_drum() -> void:
	_give(hero, "village_drum")
	_put(mage, Vector3(-5.0, 0.0, 2.0))
	_check(_press(hero) == "", "works")
	_is(hero.statuses.shield, 270.0, "own shield")
	_is(mage.statuses.shield, 270.0, "shield of the friend")
	_check(shooter.statuses.shield == 0.0 and rival.statuses.shield == 0.0, "nobody else")


func _item_mercy_lantern() -> void:
	_give(hero, "mercy_lantern")
	_put(mage, Vector3(2.0, 0.0, 2.0))
	mage.health = 200.0
	_check(_press(hero, Vector3(2.0, 0.0, 1.0)) == "", "works")
	await _seconds(1.0)
	_check(mage.health < 230.0, "takes a moment")
	await _seconds(0.7)
	_is(mage.health, 200.0 + 240.0 * 1.16, "health of the friend", 0.06)
	_is(_by_cause(rival, "mercy_lantern"), GameConst.mitigate(140.0, rival.magic_resist), "damage to the rival")


func _item_tea_censer() -> void:
	_give(hero, "tea_censer")
	_put(mage, Vector3(-4.0, 0.0, 2.0))
	mage.health = 300.0
	_check(hero.try_cast(0, rival.global_position, rival.net_id) == "", "casts")
	_is(mage.health, 300.0 + 75.0 * 1.12, "health of the friend", 0.03)
	_is(mage.statuses.attack_speed_bonus, 0.25, "attack speed of the friend")


func _item_clear_boots() -> void:
	_give(hero, "clear_boots")
	hero.try_cast(Champion.SPELL_SLOT, Vector3(4.0, 0.0, 0.0), -1)
	_is(hero.castable_wait(Champion.SPELL_SLOT), 110.0 * 0.88, "cooldown of Flash", 0.02)


# --- One hero, one ability -------------------------------------------------------------------------

func _augment_two_of_a_pack() -> void:
	await _own("two_of_a_pack", Vector3(3.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	_check(hero.try_cast(0, rival.global_position, -1) == "", "the first blow")
	await _seconds(0.7)
	_check(hero.try_cast(0, rival.global_position, -1) == "", "the second blow")
	await _seconds(0.5)
	_check(hero.get_cooldown_remaining(0) > 3.0, "then it has to be waited for")
	await _own("two_of_a_pack", Vector3(3.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	hero.cooldown_ends = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	hero.try_cast(0, rival.global_position, -1)
	await _seconds(3.8)
	_is(hero.get_cooldown_remaining(0), hero.get_ability(0).get_cooldown(5) * (1.0 - hero.cdr) - 3.8, "wait after a lost second blow", 0.1)


func _augment_leader_of_the_pack() -> void:
	var perk: Perk = await _own("leader_of_the_pack", Vector3(3.5, 0.0, 0.0), Vector3(10.0, 0.0, 0.3))
	hero.try_cast(3, Vector3(9.0, 0.0, 0.0), -1)
	await _seconds(0.9)
	_check(_all(rival) > 0.0 and _all(second) > 0.0, "runs over both rivals: %.0f and %.0f" % [_all(rival), _all(second)])
	var wait: float = hero.get_cooldown_remaining(3)
	perk.on_takedown(hero, rival, true)
	_is(hero.get_cooldown_remaining(3), wait * 0.4, "wait after a takedown", 0.05)


func _augment_three_suns() -> void:
	await _own("three_suns", Vector3(6.0, 0.0, 0.0), Vector3(6.0, 0.0, 0.0).rotated(Vector3.UP, deg_to_rad(13.0)))
	hero.try_cast(0, Vector3(6.0, 0.0, 0.0), -1)
	await _seconds(0.7)
	_is(_all(rival), _blow(0, rival), "the middle orb", 0.05)
	_is(_all(second), _blow(0, second), "the outer orb", 0.05)


func _augment_long_day() -> void:
	await _own("long_day", Vector3(20.0, 0.0, 0.0), Vector3(8.0, 0.0, 2.2))
	_put(shooter, Vector3(6.0, 0.0, -1.5))
	shooter.health = shooter.max_health * 0.4
	var before: float = shooter.health
	hero.try_cast(3, Vector3(9.0, 0.0, 0.0), -1)
	await _seconds(1.2)
	_check(_all(rival) > 0.0 and _all(second) > 0.0, "is longer and wider: %.0f and %.0f" % [_all(rival), _all(second)])
	_check(shooter.health - before > 280.0 * 1.4, "heals more: %.0f" % (shooter.health - before))


func _augment_family_pack() -> void:
	await _own("family_pack", Vector3(4.0, 0.0, 0.0), Vector3(6.5, 0.0, 0.0))
	hero.try_cast(0, Vector3(6.0, 0.0, 0.0), -1)
	await _seconds(0.7)
	_is(_all(rival), _blow(0, rival), "the first in the way", 0.05)
	_check(_all(second) > 0.3 * _blow(0, second), "the one behind")


func _served(id: String, slot: int, seconds: float, blows: float) -> void:
	await _own(id, Vector3(3.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	hero.try_cast(slot, rival.global_position, -1)
	await _seconds(seconds)
	_is(_all(rival), _blow(slot, rival, blows), "all blows together", 0.03)


func _augment_second_helping() -> void:
	await _served("second_helping", 3, 3.4, 2.0)


func _augment_world_tour() -> void:
	await _served("world_tour", 3, 4.4, 2.2)


func _augment_double_espresso() -> void:
	await _served("double_espresso", 2, 1.8, 1.8)


func _augment_feedback_loop() -> void:
	var perk: Perk = await _own("feedback_loop", Vector3(3.0, 0.0, 0.0), Vector3(5.5, 0.0, 0.0))
	hero.try_cast(0, Vector3(6.0, 0.0, 0.0), -1)
	await _seconds(0.6)
	_check(_all(rival) > 0.0 and _all(second) > 0.0, "flies through everybody")
	var wait: float = hero.get_cooldown_remaining(0)
	perk.on_attack(hero, rival)
	_is(wait - hero.get_cooldown_remaining(0), 0.7, "seconds won by an attack", 0.05)


func _augment_checkmate() -> void:
	await _own("checkmate", Vector3(9.0, 0.0, 0.0), Vector3(9.0, 0.0, 0.0).rotated(Vector3.UP, deg_to_rad(22.0)))
	hero.try_cast(3, Vector3(9.0, 0.0, 0.0), -1)
	await _seconds(1.2)
	_is(_all(rival), _blow(3, rival), "the middle beam", 0.05)
	_is(_all(second), _blow(3, second), "the outer beam", 0.05)
	await _reset("augment checkmate")
	await _own("checkmate", Vector3(1.2, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	hero.try_cast(3, Vector3(9.0, 0.0, 0.0), -1)
	await _seconds(1.2)
	_is(_all(rival), _blow(3, rival), "one beam is enough for whoever stands close", 0.05)


func _augment_full_belly() -> void:
	await _own("full_belly", Vector3(2.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	hero.try_cast(1, Vector3.ZERO, -1)
	await _seconds(2.3)
	_check(_all(rival) == 0.0, "bursts too early")
	await _seconds(0.5)
	_is(_all(rival), GameConst.mitigate(hero.max_health * 0.09, rival.magic_resist), "the bang", 0.03)
	_check(_all(second) == 0.0, "reaches too far")


func _augment_meteor() -> void:
	await _own("meteor", Vector3(5.0, 0.0, 3.5), Vector3(5.0, 0.0, -3.5))
	hero.try_cast(3, Vector3(5.0, 0.0, 0.0), -1)
	await _seconds(1.3)
	_check(_all(rival) > 0.0 and rival.planar_distance_to_point(second.global_position) < 2.6, "pulls the rivals together: %.1f m" % rival.planar_distance_to_point(second.global_position))


func _augment_mirror_mirror() -> void:
	await _own("mirror_mirror", Vector3(3.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	hero.try_cast(1, Vector3.ZERO, -1)
	await _seconds(0.1)
	var taken: float = _hit(rival, hero, 200.0)
	_is(_all(rival), GameConst.mitigate(taken * 0.3, rival.magic_resist), "what comes back", 0.03)
	_give(rival, "thorn_mail")
	_give(hero, "thorn_mail")
	rival.gain_augment("mirror_mirror")
	(rival.get_perk(&"mirror_mirror") as AugmentPerks.MirrorMirror).until = INF
	_causes.clear()
	_hit(rival, hero, 100.0, false)
	_check(_causes[rival].size() == 2 and _all(rival) < 120.0, "mirrors and thorns stop at some point: %s" % [_causes[rival]])
	rival.items = PackedStringArray()
	hero.items = PackedStringArray()
	hero.rebuild_perks()
	rival.rebuild_perks()
	await _seconds(3.6)
	_causes.clear()
	_hit(rival, hero, 200.0)
	_check(_all(rival) == 0.0, "the mirror stays for ever")


func _augment_everybody_is_invited() -> void:
	await _own("everybody_is_invited", Vector3(20.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	_put(shooter, Vector3(4.0, 0.0, 0.0))
	_put(mage, Vector3(-16.0, 0.0, 0.0))
	hero.try_cast(3, Vector3.ZERO, -1)
	await _seconds(0.2)
	_is(shooter.statuses.shield, 375.0, "the shield of the friend", 0.05)
	var guard := hero.get_ability(3) as SelfBuffAbility
	_check(guard.id == &"yo_guard" and guard.companion != null and guard.companion.can_instantiate(), "nobody comes to help")
	var dust: CPUParticles3D = Fx._particles(1, 1.0, 1.0, 0.0)
	_check(not dust.emitting, "particles start before they stand in their place")
	dust.free()
	_check(guard.self_effects[0].duration == guard.shield_duration, "Yogev leaves before his speed ends")
	_check(mage.statuses.shield == 0.0, "nobody far away")


func _augment_rolls_back() -> void:
	await _own("rolls_back", Vector3(4.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	hero.try_cast(0, Vector3(6.0, 0.0, 0.0), -1)
	await _seconds(0.9)
	_is(_all(rival), _blow(0, rival), "on the way there", 0.03)
	await _seconds(1.2)
	_is(_all(rival), _blow(0, rival, 1.7), "there and back", 0.03)


func _augment_reply_all() -> void:
	await _own("reply_all", Vector3(4.0, 0.0, 0.0), Vector3(-4.0, 0.0, 1.0))
	hero.try_cast(3, Vector3(6.0, 0.0, 0.0), -1)
	await _seconds(0.8)
	_check(_all(rival) > 0.0 and _all(second) > 0.0, "is heard on all sides: %.0f and %.0f" % [_all(rival), _all(second)])


func _augment_comes_around() -> void:
	await _own("comes_around", Vector3(4.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	_put(shooter, Vector3(6.0, 0.0, 0.0))
	shooter.health = shooter.max_health * 0.4
	var before: float = shooter.health
	hero.try_cast(0, Vector3(6.0, 0.0, 0.0), -1)
	await _seconds(2.4)
	_is(_all(rival), _blow(0, rival, 1.7), "there and back", 0.03)
	_check(shooter.health - before > 100.0, "repaired on both ways: %.0f" % (shooter.health - before))


func _augment_whole_squadron() -> void:
	await _served("whole_squadron", 3, 3.4, 2.0)


func _augment_lemon_tree() -> void:
	await _own("lemon_tree", Vector3(6.0, 0.0, 0.0), Vector3(6.0, 0.0, 1.45))
	hero.try_cast(0, Vector3(8.0, 0.0, 0.0), -1)
	await _seconds(0.8)
	_is(_all(rival), _blow(0, rival), "the quill in the middle", 0.03)
	_is(_all(second), _blow(0, second), "the quill at the side", 0.03)


func _augment_moulting_season() -> void:
	await _own("moulting_season", Vector3(8.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	hero.try_cast(3, Vector3(12.0, 0.0, 0.0), -1)
	await _seconds(1.15)  # She has passed, and no ball beside him can burst yet.
	_is(float(_causes.get(rival, {}).get(&"great_aria", 0.0)), _blow(3, rival), "on the way there", 0.03)
	_put(rival, Vector3(8.0, 0.0, 9.0))
	await _seconds(1.35)
	_put(rival, Vector3(3.0, 0.0, 9.0))
	await _seconds(0.1)
	var flight: FlyoverEffect = game.get_node("World/Effects").get_children().filter(func(one: Node) -> bool: return one is FlyoverEffect)[0]
	_check(flight.ways == 2 and flight.balls.size() >= 18, "%d ways, %d balls" % [flight.ways, flight.balls.size()])
	_causes.clear()
	_put(rival, Vector3(hero.global_position.x - 3.0, 0.0, 0.0))
	await _seconds(1.8)
	_is(_all(rival), _blow(3, rival), "and back again", 0.03)


func _augment_garden_set() -> void:
	await _own("garden_set", Vector3(4.6, 0.0, 0.0), Vector3(4.06, 0.0, 2.16))
	hero.try_cast(0, Vector3(9.0, 0.0, 0.0), -1)
	await _seconds(0.7)
	_is(_all(rival), _blow(0, rival, 1.35), "the chair in the middle", 0.03)
	_is(_all(second), _blow(0, second, 1.35), "the chair at the side", 0.03)


func _augment_and_your_friends() -> void:
	await _own("and_your_friends", Vector3(3.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0))
	hero.try_cast(3, rival.global_position, rival.net_id)
	await _seconds(3.8)
	_is(_by(rival, &"what_are_you_looking_at"), _blow(3, rival, 1.0 + 5.0 * 0.4), "six blows to one", 0.03)


# --- Quests ------------------------------------------------------------------------------------------

func _augment_long_migration() -> void:
	var perk: AugmentPerks.Quest = _gain(hero, "long_migration")
	_put(hero, Vector3(-6.0, 0.0, 0.0))
	await _seconds(0.1)
	var before: float = perk.way
	_check(before < 0.5, "a jump is not a walk")
	hero.order_move(Vector3(6.0, 0.0, 0.0))
	await _seconds(1.0)
	_is(perk.way - before, hero.planar_distance_to_point(Vector3(-6.0, 0.0, 0.0)), "metres walked", 0.1)
	var sheet: Dictionary = _sheet(hero)
	perk.go_on(hero, 600.0)
	_is(_sheet(hero)["hp"] - sheet["hp"], 340.0, "health of the prize")
	_check(perk.done and perk.badge() == Perk.DONE and _sheet(hero)["ms"] > sheet["ms"] * 1.1, "faster in the end")


func _augment_hunting_season() -> void:
	var perk: AugmentPerks.Quest = _gain(hero, "hunting_season")
	_kill(hero, rival)
	_check(perk.way == 1.0 and perk.badge() == 13, "a takedown counts, %d left" % perk.badge())
	var sheet: Dictionary = _sheet(hero)
	perk.go_on(hero, 13.0)
	_check(perk.done and _sheet(hero)["omnivamp"] > sheet["omnivamp"] + 0.09 and _sheet(hero)["ad"] + _sheet(hero)["ap"] > sheet["ad"] + sheet["ap"] + 30.0, "the prize")


func _augment_shield_of_the_herd() -> void:
	var perk: AugmentPerks.Quest = _gain(hero, "shield_of_the_herd")
	var taken: float = _hit(rival, hero, 150.0)
	_is(perk.way, taken, "damage counted")
	var sheet: Dictionary = _sheet(hero)
	perk.go_on(hero, 15000.0)
	_is(_sheet(hero)["hp"] - sheet["hp"], 520.0, "health of the prize")
	_is(_sheet(hero)["armor"] - sheet["armor"], 35.0, "armor of the prize")


func _augment_the_big_five() -> void:
	var perk: AugmentPerks.Quest = _gain(hero, "the_big_five")
	var foes: Array = game.champions.filter(func(c: Champion) -> bool: return c.team != hero.team)
	_check(perk.goal() == float(mini(5, foes.size())), "as many as there are enemies")
	perk.on_takedown(hero, foes[0], true)
	perk.on_takedown(hero, foes[0], true)
	_check(perk.way == 1.0, "everybody counts once")
	for foe: Champion in foes:
		perk.on_takedown(hero, foe, false)
	_check(perk.done, "all of them")
	_is(_hit(hero, rival), 118.0, "damage after the quest")
