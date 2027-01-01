extends Node
## Does a guest get the same match as the host? Both play the same hero in the same team. One after the other they do the
## same things with real keys and clicks, and each computer writes down what it saw, heard and worked out for itself. Then
## tools/mirror.py compares: the host at its own turn with the guest at its own turn, and what each saw of the other.
##   host:   --mirror-probe=<folder> --host --hidden --port=N --hero=erez --steps=hero
##   guest:  --mirror-probe=<folder> --join=127.0.0.1 --port=N --hero=erez
## Steps: hero (walking, attacks and abilities), spells, items, states, screens, augments, bags, arena, end, or single names.
## With --against the two are enemies, with --dark the night is on, with --longer=0.5 they look half a second later.
## Without a window the effects are made all the same, so that they can be counted. With a window and --pictures each
## computer also keeps a picture of every step and of the shop, the cards, the table and the end.

const PLACE := Vector3(-4.0, 0.0, 0.0)

var _who: String = "guest"
var _counting: bool = false
var _now: String = ""          # The step, and whose turn it is.
var _counts: Dictionary = {}
var _notes: Dictionary = {}
var _all: Dictionary = {}      # Step -> everything of it.
var _popups: Array = []
var _over: bool = false
var _flags: Dictionary = {}     # Of every hero, and when they changed.
var _changes: Array = []
var _ready_there: bool = false
var _counts_there: bool = false


func _init() -> void:
	name = "MirrorProbe"  # The host calls the same node of the guest.


func _ready() -> void:
	Fx.pretend = true
	Sfx.listen()
	Settings.quick_cast = false
	Profile._data = {"counts": {}, "heroes": {}, "cards": {}, "trophies": {}}
	seed(11)
	var hero: String = String(NetworkManager.launch_options.get("hero", "erez"))
	if NetworkManager.launch_options.has("host"):
		_who = "host"
		_check(await _until(func() -> bool: return NetworkManager.players.size() >= 2, 40.0), "no guest")
		NetworkManager.request_mode("mayhem")
		for id: int in NetworkManager.players.keys():
			if not bool(NetworkManager.players[id]["bot"]):
				NetworkManager.players[id]["team"] = GameConst.TEAM_RED if id != 1 and NetworkManager.launch_options.has("against") else GameConst.TEAM_BLUE
		for team: int in [GameConst.TEAM_RED, GameConst.TEAM_BLUE]:
			NetworkManager.request_add_bot(team)
			NetworkManager.request_add_bot(team)
		await _wait(0.8)
		for id: int in NetworkManager.players.keys():
			if not bool(NetworkManager.players[id]["bot"]):
				NetworkManager.players[id]["champion"] = hero
				NetworkManager.players[id]["look"] = 0
				NetworkManager.players[id]["mastery"] = 0
		NetworkManager._broadcast_lobby()
		NetworkManager.start_match()
	await _until(func() -> bool: return Game.current != null and Game.current.phase == Game.Phase.PLAYING and Game.current.local_champion != null, 60.0)
	_listen(Game.current)
	if _who == "guest":
		_here.rpc_id(1)
	if _who == "host":
		_check(await _until(func() -> bool: return _ready_there, 60.0), "the guest does not get into the match")
		await _curtain(Game.current)
		await _direct()
		_finish.rpc()
	await _until(func() -> bool: return _over, 400.0)
	var file := FileAccess.open("%s/%s.json" % [NetworkManager.launch_options["mirror-probe"], _who], FileAccess.WRITE)
	file.store_string(JSON.stringify(_all))
	file.close()
	print("MIRRORPROBE %s wrote %d steps" % [_who, _all.size()])
	await _wait(1.0)
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(what: Callable, seconds: float) -> bool:
	var end: float = Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		await _wait(0.05)
	return false


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("Assertion failed: ", what)


# --- What is seen and heard --------------------------------------------------------------------------

func _listen(game: Game) -> void:
	game.sight.on = NetworkManager.launch_options.has("dark")
	Sfx.played.connect(func(sound: String) -> void: _count("sound " + sound))
	get_tree().node_added.connect(_on_node)
	game.announcement.connect(func(text: String, _color: Color, big: bool) -> void: _count("words %s%s" % [text, " (big)" if big else ""]))
	game.kill_feed.connect(func(entry: Dictionary) -> void: _count("feed %s" % [entry.keys()]))
	game.command_failed.connect(func(slot: int, reason: String) -> void: _count("refused %d %s" % [slot, reason]))
	game.fell.connect(func(_killer: int, rows: Array) -> void: _count("recap with %d rows" % rows.size()))
	game.moment.connect(func(kind: String, _champion: Champion) -> void: _count("moment " + kind))
	game.spoken.connect(func(line: String) -> void: _count("spoken " + line))
	game.augment_chosen.connect(func(_champion: Champion, augment: String) -> void: _count("augment " + augment))
	game.ping_received.connect(func(_name: String, _team: int, kind: int, _at: Vector3) -> void: _count("ping %d" % kind))
	for champion: Champion in game.champions:
		champion.brain = null
	if game.camera_rig:
		game.camera_rig.edge_pan_enabled = false
		game.camera_rig.locked = true


func _count(what: String) -> void:
	if _counting:
		_counts[what] = int(_counts.get(what, 0)) + 1


func _on_node(node: Node) -> void:
	if not _counting or Game.current == null or not node is Node3D or not Game.current.is_ancestor_of(node):
		return
	var what: String = node.get_class()
	if node.get_script() != null:
		what = (node.get_script() as Script).resource_path.get_file()
	elif node is GeometryInstance3D and (node as GeometryInstance3D).material_override is ShaderMaterial and ((node as GeometryInstance3D).material_override as ShaderMaterial).shader:
		what += " " + ((node as GeometryInstance3D).material_override as ShaderMaterial).shader.resource_path.get_file()
	elif node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		what += " " + (node as MeshInstance3D).mesh.get_class()
	_count("node " + what)


func _process(_delta: float) -> void:
	if _counting and Game.current != null:  # Both run on one computer, so they share a clock.
		for c: Champion in Game.current.champions:
			if int(_flags.get(c.net_id, 0)) != c.status_flags:
				_flags[c.net_id] = c.status_flags
				_changes.append([c.net_id, c.status_flags, roundi(Time.get_unix_time_from_system() * 1000.0)])
	if not _counting or not is_instance_valid(OverheadOverlay.current):
		return
	for popup: Dictionary in OverheadOverlay.current._popups:
		if not _popups.has(popup["world_pos"]):
			_popups.append(popup["world_pos"])
			_count("number over a head")


# --- The host leads through the steps ----------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _here() -> void:
	_ready_there = true


@rpc("authority", "call_local", "reliable")
func _look_at(hero_id: int) -> void:
	var game := Game.current
	game.camera_rig.follow_target = game.get_entity(hero_id)
	game.camera_rig.snap_to(PLACE)
	game.camera_rig.cancel_minimap_peek()  # At once with the hero, as in the middle of a match.


@rpc("authority", "call_local", "reliable")
func _begin(step: String, actor: int) -> void:
	_now = "%s|%s" % [step, "own" if actor == multiplayer.get_unique_id() else "other"]
	_counts = {}
	_notes = {}
	_changes = []
	_popups = OverheadOverlay.current._popups.map(func(popup: Dictionary) -> Vector3: return popup["world_pos"])
	_counting = true
	if _who == "guest":
		_counting_too.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _counting_too() -> void:
	_counts_there = true


@rpc("authority", "call_local", "reliable")
func _go(step: String, actor: int) -> void:
	if actor == multiplayer.get_unique_id():
		_act(step)


@rpc("authority", "call_local", "reliable")
func _end(hero_id: int) -> void:
	for effect: Node in Game.current.get_node("World/Effects").get_children():
		if effect is HuntEffect:
			_count("hunt %s" % ["over" if (effect as HuntEffect).over else "goes on"])
		if effect is FlyoverEffect:
			_count("%d balls of fur burst" % (effect as FlyoverEffect)._burst.size())
			for i: int in (effect as FlyoverEffect)._look._balls:
				if (effect as FlyoverEffect)._look._balls[i] != null:
					_count("ball of fur lies there")
	_counting = false
	_all[_now] = {"counts": _counts, "notes": _notes, "units": _units(), "screen": _screen(), "hero": hero_id, "changes": _changes}
	_photo(_now)


func _photo(what: String) -> void:
	if not NetworkManager.launch_options.has("pictures") or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [NetworkManager.launch_options["mirror-probe"], what.replace("|", " "), _who], 0.9)


@rpc("authority", "call_local", "reliable")
func _finish() -> void:
	_over = true


func _direct() -> void:
	var game := Game.current
	var wanted: PackedStringArray = String(NetworkManager.launch_options.get("steps", "hero")).split(",")
	var steps: PackedStringArray = []
	for part: String in wanted:
		match part:
			"hero": steps.append_array(["walk", "attack", "a_click", "stop", "cast 0", "cast 1", "cast 2", "cast 3"])
			"aria": steps.append_array(["aria_leaves", "aria_sheds"])  # Rotem: what only the host finds out in the middle of an effect.
			"spells": steps.append_array(SpellDB.SPELLS.keys().map(func(id: String) -> String: return "spell " + id))
			"items": steps.append_array(ItemDB.ITEMS.keys().filter(func(id: String) -> bool: return ItemDB.get_item(id).has("active")).map(func(id: String) -> String: return "item " + id))
			"states": steps.append_array(GameConst.Status.values().map(func(kind: int) -> String: return "status %d" % kind))
			"screens": steps.append_array(["learn", "buy", "sell", "choose", "reroll", "too_early", "no_mana", "far_shop", "hurt", "healed", "level", "crit", "quest", "fall", "takedown", "ping", "taunt"])
			"augments": steps.append_array(AugmentDB.AUGMENTS.keys().map(func(id: String) -> String: return "augment " + id))
			"bags": steps.append_array(ItemDB.ITEMS.keys().map(func(id: String) -> String: return "bag " + id))
			"arena": steps.append_array(["wave", "promoted", "tower", "broken", "feed", "rain", "recall", "sticker", "tab"])
			_: steps.append(part)
	var part: PackedStringArray = String(NetworkManager.launch_options.get("part", "1/1")).split("/")
	steps = Array(steps).filter(func(step: String) -> bool: return steps.find(step) % int(part[1]) == int(part[0]) - 1)
	var people: Array = game.champions.filter(func(c: Champion) -> bool: return c.owner_peer_id > 0)
	people.sort_custom(func(a: Champion, b: Champion) -> bool: return a.owner_peer_id < b.owner_peer_id)
	_check(people.size() == 2 and (people[0].team != people[1].team) == NetworkManager.launch_options.has("against"), "two people in the wrong teams: %s" % [people])
	for step: String in steps:
		var quick: bool = step.get_slice(" ", 0) in ["status", "augment", "bag"]
		for me: Champion in people:
			_prepare(game, me, step)
			_look_at.rpc(me.net_id)
			await _wait(0.3 if quick else 0.45)
			_counts_there = false
			_begin.rpc(step, me.owner_peer_id)
			_check(await _until(func() -> bool: return _counts_there, 5.0), "the guest does not count")  # Nothing may overtake this on a bad line.
			_go.rpc(step, me.owner_peer_id)
			_happen(game, me, step)
			await _wait(0.45 if quick else 6.5 if step in ["rain", "end"] else 4.6 if step == "aria_sheds" else 1.7 + float(NetworkManager.launch_options.get("longer", 0.0)))
			_end.rpc(me.net_id)
			if step == "end":
				return
			await _wait(0.08 if quick else 0.35)  # A late guest looks at this step, not at the next one.


## Something that happens to a hero before the loading screen of his player is gone still shows afterwards.
func _curtain(game: Game) -> void:
	for c: Champion in game.champions:
		if c.owner_peer_id > 0:
			c.items = PackedStringArray(["titan_plate"])
			c.recalc_stats()
			c.apply_status(GameConst.Status.HASTE, 0.2, 30.0, c, &"probe")
			_begin.rpc("curtain", c.owner_peer_id)
			await _wait(1.8)
			_end.rpc(c.net_id)


## The same place, the same health, the same everything, for whoever has the turn.
func _prepare(game: Game, me: Champion, step: String) -> void:
	var foe: Champion = _foe(game, me)
	for effect: Node in game.get_node("World/Effects").get_children():
		effect.free()  # Whatever lies around from the step before.
	for minion: Minion in game.minions.duplicate():
		minion.free()
	game._next_wave_time = INF
	game._spawn_queue.clear()
	game.rain.next_at = INF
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
		c.ability_ranks = PackedInt32Array([3, 3, 3, 2])
		c.skill_points = 0
		c.level = 11
		c.xp = 0.0
		c.gold = 500
		c.passive_stacks = 0
		c.kill_streak = 0
		c.damage_log.clear()
		c._dash = {}
		c._pending_cast = {}
		c._early_cast = {}
		c._queued_cast = {}
		c._attack_ready_at = 0.0
		c.critting = false
		c.carried = false
		c.blink_to(Vector3(Arena.team_sign(c.team) * 40.0, 0.0, -7.0 + 2.0 * i))
		c.order_stop()
		c._acquire_timer = INF
	var kind: String = step.get_slice(" ", 0)
	var what: String = step.get_slice(" ", 1)
	match kind:
		"spell": me.spells = PackedStringArray([what, "ghost" if what != "ghost" else "flash"])
		"item", "bag": me.items = PackedStringArray([what])
		"augment": me.gain_augment(what)
		"quest": me.gain_augment("hunting_season")
		"sell": me.items = PackedStringArray(["long_sword"])
		"a_click": me._acquire_timer = 0.0  # On his way he looks for enemies.
		"learn":
			me.ability_ranks = PackedInt32Array([1, 0, 0, 0])
			me.skill_points = 2
		"buy": me.gold = 3000
		"feed":
			game.pilons.hand_out(me, 3)
			game.pilons.places[0] = PLACE + Vector3(3.1, 0.0, 0.0)
			game.pilons.meals[0] = 0
		"too_early": me.cooldown_ends = PackedFloat32Array([game.game_time + 9.0, 0.0, 0.0, 0.0])
	for c: Champion in game.champions:
		c.rebuild_perks()
		c.health = c.max_health * 0.7
		c.mana = c.max_mana
	if kind == "no_mana":
		me.mana = 1.0
	me.blink_to(PLACE)
	me.order_stop()
	foe.blink_to(PLACE + Vector3(2.8, 0.0, 0.0))
	foe.order_stop()
	if kind in ["tower", "broken", "feed", "rain"]:
		foe.blink_to(Vector3(Arena.team_sign(foe.team) * 40.0, 0.0, -7.0))
	if kind == "tower":
		me.blink_to(_tower(game, foe.team).flat_position() + Vector3(Arena.team_sign(me.team) * 5.0, 0.0, 0.0))
	if kind in ["choose", "reroll", "buy", "sell"]:
		me.blink_to(Arena.fountain_position(me.team))
	if kind in ["choose", "reroll"]:
		me.augment_offer = PackedStringArray(["echo", "meteor", "colossus"])
		me.augment_rerolls = PackedInt32Array([1, 1, 1])


## What comes from the host itself.
func _happen(game: Game, me: Champion, step: String) -> void:
	var foe: Champion = _foe(game, me)
	match step.get_slice(" ", 0):
		"status":
			var kind: int = int(step.get_slice(" ", 1))
			me.apply_status(kind, 80.0 if kind in [GameConst.Status.SHIELD, GameConst.Status.EMPOWER] else 0.3, 3.0, foe if kind in Entity.CONTROL else me, &"probe")
		"hurt": me.take_damage(me.max_health * 0.45, GameConst.DamageType.TRUE, foe)
		"healed": me.heal(200.0, me)
		"level":
			me.add_xp(GameConst.xp_to_next_level(me.level) + 1.0)
		"crit": foe.take_damage(10.0, GameConst.DamageType.PHYSICAL, me)
		"quest": (me.get_perk(&"hunting_season") as AugmentPerks.Quest).go_on(me, 99.0)
		"fall": me.take_damage(99999.0, GameConst.DamageType.TRUE, foe)
		"takedown": foe.take_damage(99999.0, GameConst.DamageType.TRUE, me)
		"wave":
			for team: int in [me.team, foe.team]:
				for kind: int in [Minion.MinionType.MELEE, Minion.MinionType.CASTER, Minion.MinionType.SIEGE]:
					game.spawn_minion(kind, team, 0.0, Vector3(-9.0 + Arena.team_sign(team) * 2.0, 0.0, -2.0 + 2.0 * kind))
		"promoted": game.spawn_minion(Minion.MinionType.SIEGE, me.team, 0.0, PLACE + Vector3(-2.0, 0.0, 2.0)).promote(1.2)
		"broken":
			var tower: Tower = _tower(game, foe.team)
			tower.take_damage(tower.max_health * 0.5, GameConst.DamageType.TRUE, me)
			tower.take_damage(tower.max_health * 20.0, GameConst.DamageType.TRUE, me)
		"rain": game.rain.begin(PLACE.x)
		"aria_leaves":
			await _wait(1.1)
			me.blink_to(PLACE + Vector3(-13.0, 0.0, 0.0))
		"aria_sheds":
			await _wait(3.1)
			for effect: Node in game.get_node("World/Effects").get_children():
				if effect is FlyoverEffect:
					foe.blink_to((effect as FlyoverEffect).balls[2])
					await _wait(0.8)
					foe.blink_to((effect as FlyoverEffect).balls[5])
		"end": game.end_match(me.team)


func _foe(game: Game, me: Champion) -> Champion:
	return game.champions.filter(func(c: Champion) -> bool: return c.team != me.team and c.owner_peer_id <= 0)[0]


## The one that stands in front.
func _tower(game: Game, team: int) -> Tower:
	return game.structures.filter(func(s: Entity) -> bool: return s is Tower and s.team == team and not s.dead and (s as Tower).is_vulnerable())[0]


# --- Whoever has the turn uses the keyboard and the mouse ---------------------------------------------

func _act(step: String) -> void:
	var game := Game.current
	var me: Champion = game.local_champion
	var foe: Champion = _foe(game, me)
	var hud := game.get_node("HUD") as HUD
	var hands := game.get_node("PlayerController") as PlayerController
	match step.get_slice(" ", 0):
		"walk":
			await _click(_on_screen(PLACE + Vector3(-3.0, 0.0, 2.0)), MOUSE_BUTTON_RIGHT)
		"attack":
			await _click(_on_screen(foe.global_position), MOUSE_BUTTON_RIGHT)
			_notes["hovered"] = hands.hovered == foe
		"a_click":
			await _point(_on_screen(foe.global_position))
			await _key("attack_move", true)
			await _key("attack_move", false)
			_notes["ring"] = [hands._range_ring.visible, snappedf(hands._range_ring.scale.x, 0.01)]
			await _click(_on_screen(foe.global_position + Vector3(0.0, 0.0, 1.5)), MOUSE_BUTTON_LEFT)
		"stop":
			await _click(_on_screen(PLACE + Vector3(-3.0, 0.0, 2.0)), MOUSE_BUTTON_RIGHT)
			await _wait(0.2)
			await _key("stop", true)
			await _key("stop", false)
		"aria_leaves": await _cast(hands, foe, "ability_w")
		"aria_sheds": await _cast(hands, foe, "ability_r")
		"cast":
			await _cast(hands, foe, ["ability_q", "ability_w", "ability_e", "ability_r"][int(step.get_slice(" ", 1))])
			if step == "cast 0" and Game.current.local_champion.get_ability(0) is StrikeAbility:
				await _click(_on_screen(foe.global_position), MOUSE_BUTTON_RIGHT)
		"spell":
			await _cast(hands, foe, "spell_1")
			if step == "spell snowball":  # It has hit: the same key jumps after it.
				await _until(func() -> bool: return me.spell_mark >= 0, 1.0)
				_notes["mark"] = me.spell_mark == foe.net_id
				await _cast(hands, foe, "spell_1")
		"item": await _cast(hands, foe, "item_1")
		"too_early", "no_mana": await _cast(hands, foe, "ability_q")
		"learn":
			await _key("level_up_modifier", true)
			await _key("ability_w", true)
			await _key("ability_w", false)
			await _key("level_up_modifier", false)
			await _wait(0.3)
			await _click(_middle(hud._slots[2].plus), MOUSE_BUTTON_LEFT)
		"buy":
			await _key("shop", true)
			await _key("shop", false)
			await _wait(0.3)
			_notes["open"] = hud._shop_modal.visible
			_notes["shop"] = _texts(hud._shop_modal)
			_photo("open shop")
			await _click(_middle(hud._shop_modal._quick), MOUSE_BUTTON_LEFT)
			await _wait(0.5)
			await _key("shop", true)
			await _key("shop", false)
		"sell":
			await _key("shop", true)
			await _key("shop", false)
			await _wait(0.3)
			await _click(_middle(hud._shop_modal._bag[0]), MOUSE_BUTTON_LEFT)
			await _wait(0.1)
			await _click(_middle(hud._shop_modal._sell), MOUSE_BUTTON_LEFT)
			await _wait(0.4)
			await _key("shop", true)
			await _key("shop", false)
		"far_shop":
			await _key("shop", true)
			await _key("shop", false)
			await _wait(0.3)
			_notes["shop"] = _texts(hud._shop_modal)
			await _key("shop", true)
			await _key("shop", false)
		"choose", "reroll":
			await _until(func() -> bool: return hud._augments.is_open(), 1.0)
			_notes["open"] = hud._augments.is_open()
			_notes["cards"] = _texts(hud._augments)
			if step == "choose":
				await _wait(0.4)
				_photo("open cards")
				await _press_key(KEY_1)
			else:
				await _wait(0.4)
				(hud._augments._cards[1] as AugmentCard).reroll.emit(1)
		"ping":
			await _point(_on_screen(PLACE + Vector3(2.0, 0.0, 2.0)))
			await _key("ping_danger", true)
			await _key("ping_danger", false)
		"taunt", "recall":
			await _key(step, true)
			await _key(step, false)
		"feed":
			await _until(func() -> bool: return game.pilons.nearest(me.global_position, 5.0) == 0, 1.0)
			_notes["pocket"] = game.pilons.snacks
			await _key("feed", true)
			await _key("feed", false)
			await _wait(0.6)
			_notes["left"] = game.pilons.snacks
		"sticker":
			await _point(_on_screen(PLACE))
			await _key("taunt", true)
			await _wait(0.4)
			await _point(_on_screen(PLACE) + Vector2(0.0, -90.0))
			await _wait(0.1)
			await _key("taunt", false)
			await _wait(0.3)
			_notes["sticker"] = me.sticker
		"tab":
			await _key("scoreboard", true)
			await _wait(0.8)
			_notes["table"] = _texts(hud._scoreboard_modal)
			_photo("open table")
			await _key("scoreboard", false)


## Holds the key, looks where the marks lie, and lets go.
func _cast(hands: PlayerController, foe: Entity, key: String) -> void:
	await _point(_on_screen(foe.global_position))
	await _key(key, true)
	await _wait(0.2)
	_notes["aim " + key + str(_notes.size())] = [hands.mode,
			[hands._range_ring.visible, snappedf(hands._range_ring.scale.x, 0.05)],
			[hands._aim_circle.visible, snappedf(hands._aim_circle.scale.x, 0.05)],
			[hands._aim_rect.visible, snappedf(hands._aim_rect.scale.x, 0.05), snappedf(hands._aim_rect.scale.z, 0.05)]]
	_notes["hovered"] = hands.hovered == foe
	# With a window the aim follows the real mouse of this computer, not the one of the test.
	var off: float = Game.current.camera_rig.mouse_ground_position().distance_to(foe.flat_position())
	_check(off < 6.0 or DisplayServer.get_name() != "headless", "the mouse is not where it should be: %.1f away from the enemy" % off)
	await _key(key, false)


func _on_screen(place: Vector3) -> Vector2:
	return Game.current.camera_rig.camera.unproject_position(place)


func _middle(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


func _key(action: String, down: bool) -> void:
	var key: InputEventKey = InputMap.action_get_events(action)[0].duplicate() as InputEventKey
	key.pressed = down
	Input.parse_input_event(key)
	await _wait(0.04)


func _press_key(code: Key) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		Input.parse_input_event(key)
		await _wait(0.04)


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = get_viewport().get_screen_transform() * at
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait(0.04)


func _click(at: Vector2, button: MouseButton) -> void:
	await _point(at)
	for down: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if down else 0
		click.pressed = down
		click.position = get_viewport().get_screen_transform() * at
		click.global_position = click.position
		Input.parse_input_event(click)
		await _wait(0.05)


# --- What each computer thinks of every unit ------------------------------------------------------------

func _units() -> Dictionary:
	var game := Game.current
	var all: Dictionary = {}
	for c: Champion in game.champions:
		var keys: Array = []
		for slot: int in range(4) + range(Champion.SPELL_SLOT, Champion.SPELL_SLOT + 2) + range(Champion.ITEM_SLOT, Champion.ITEM_SLOT + c.items.size()):
			var ability: AbilityData = c.get_castable(slot)
			if ability == null:
				keys.append([slot, "nothing"])
				continue
			var rank: int = c.ability_ranks[slot] if slot < 4 else 1
			keys.append([slot, String(ability.id), snappedf(ability.aim_reach(), 0.01), snappedf(ability.aim_size(), 0.01), snappedf(ability.around_caster(), 0.01),
					snappedf(ability.get_cooldown(rank), 0.01), ability.build_tooltip(c, rank), c.castable_wait(slot) > 0.0])
		all[str(c.net_id)] = {
			"hero": c.champion_id, "team": c.team, "name": c.player_name, "look": c.look, "mastery": c.mastery, "level": c.level, "xp": roundi(c.xp),
			"gold": c.gold, "score": [c.kills, c.deaths, c.assists, c.creep_score], "points": c.skill_points, "ranks": Array(c.ability_ranks),
			"ring": snappedf(PlayerController.attack_ring(c), 0.01), "radius": snappedf(c.radius, 0.01), "bar": snappedf(c.bar_height, 0.01), "build": c.body_size,
			"attack speed": snappedf(c.get_attack_speed(), 0.01), "windup": snappedf(c.get_windup(), 0.01), "walks": snappedf(c.stat_block[5], 0.01),
			"numbers": [c.attack_damage, c.ability_power, c.armor, c.magic_resist, c.cdr, c.crit, c.lifesteal, c.omnivamp].map(func(v: float) -> float: return snappedf(v, 0.01)),
			"health": [roundi(c.health), roundi(c.max_health), roundi(c.shield)], "mana": [roundi(c.mana), roundi(c.max_mana)],
			"dead": c.dead, "back in": roundi(c.respawn_time_left()) if c.dead else 0, "flags": c.status_flags, "effects": c.effects.size() / 4,
			"items": Array(c.items), "augments": Array(c.augments), "badges": Array(c.badges), "offer": Array(c.augment_offer), "spells": Array(c.spells),
			"may shop": c.can_shop(), "charged": c.is_charged(), "stacks": c.passive_stacks, "mark": c.spell_mark, "bot": c.is_bot,
			"can be hit": [c.is_targetable_by(GameConst.TEAM_BLUE), c.is_targetable_by(GameConst.TEAM_RED)],
			"costs": range(4).map(func(slot: int) -> int: return roundi(c.mana_cost(slot))), "keys": keys,
			"seen": c.visible and (c.visual == null or c.visual.visible), "bubble": c._bubble != null, "looks": _alive(c._status_fx), "auras": _alive(c._auras),
			"place": [snappedf(c.global_position.x, 0.1), snappedf(c.global_position.z, 0.1)],
			"sleepy": snappedf(c._transparency, 0.01),
		}
	for m: Minion in game.minions:
		all["minion %d" % m.net_id] = {"hero": "minion %d" % m.minion_type, "team": m.team, "health": roundi(m.health / 10.0), "of": roundi(m.max_health), "dead": m.dead, "flags": m.status_flags,
				"radius": snappedf(m.radius, 0.01), "bar": snappedf(m.bar_height, 0.01), "size": snappedf(m._model.scale.x, 0.05) if m._model else 0.0,
				"can be hit": [m.is_targetable_by(GameConst.TEAM_BLUE), m.is_targetable_by(GameConst.TEAM_RED)], "seen": m.visible,
				"place": [snappedf(m.global_position.x, 0.1), snappedf(m.global_position.z, 0.1)]}
	all["arena"] = {"pilons fed": Array(game.pilons.meals), "peanuts": game.rain.points.size(), "taken": Array(game.rain.taken), "clock": roundi(game.game_time),
			"phase": game.phase, "winner": game.winner_team, "score": [game.team_kills(GameConst.TEAM_BLUE), game.team_kills(GameConst.TEAM_RED)] if game.has_method("team_kills") else []}
	for structure: Entity in game.structures:
		all["building %d" % structure.net_id] = {"health": roundi(structure.health), "of": roundi(structure.max_health), "dead": structure.dead, "team": structure.team,
				"radius": snappedf(structure.radius, 0.01), "can be hit": [structure.is_targetable_by(GameConst.TEAM_BLUE), structure.is_targetable_by(GameConst.TEAM_RED)]}
	return all


func _alive(looks: Dictionary) -> Array:
	var all: Array = looks.keys().map(func(key: Variant) -> String: return "%s%s" % [key, "" if is_instance_valid(looks[key]) else " IS GONE"])
	all.sort()
	return all


## Everything that can be read on the screen, tooltips included.
func _screen() -> Array:
	return _texts(Game.current.get_node("HUD"))


func _texts(root: Node) -> Array:
	var found: Array = []
	for node: Node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		if control is Label or control is Button or control is RichTextLabel:
			var text: String = String(control.get("text")).strip_edges()
			if not text.is_empty():
				found.append(text)
		if not control.tooltip_text.is_empty():
			found.append("tip: " + control.tooltip_text)
	return found
