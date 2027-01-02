extends Node
## A host and a guest on one computer go through everything a match has besides walking and hitting: lobby, looks, cards,
## spells, shop, stickers, signals, chat, a card of the own hero, a quest, a nemesis, the end, and one more match.
## The guest reports what has reached it.
##   godot --headless --path . -- --host --port=24990 --guest-probe
##   godot --headless --path . -- --join=127.0.0.1 --port=24990 --guest-probe

var _checks: int = 0
var _failed: PackedStringArray = []
var _heard: Array[String] = []
var _words: Array[String] = []
var _signals: Array[int] = []
var _falls: Array = []


func _ready() -> void:
	Profile._data = {"counts": {}, "heroes": {}, "cards": {}, "trophies": {}}
	if NetworkManager.launch_options.has("host"):
		await _host()
		print("GUESTPROBE HOST %d checks, %d failed%s" % [_checks, _failed.size(), "" if _failed.is_empty() else ": " + "; ".join(_failed)])
	else:
		await _guest()
		print("GUESTPROBE %d checks, %d failed%s" % [_checks, _failed.size(), "" if _failed.is_empty() else ": " + "; ".join(_failed)])
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Waits until something is true, but not for ever.
func _until(what: Callable, seconds: float) -> bool:
	var left: float = seconds
	while left > 0.0:
		if what.call():
			return true
		await _wait(0.1)
		left -= 0.1
	return false


func _press(key: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		get_viewport().push_input(event)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed.append(what)


func _playing() -> bool:
	return Game.current != null and Game.current.phase == Game.Phase.PLAYING and Game.current.local_champion != null


# --- The host: the other side of every step ---------------------------------------------------------

func _host() -> void:
	await _until(func() -> bool: return NetworkManager.players.size() >= 2, 40.0)
	for i: int in range(6):
		NetworkManager.request_add_bot(GameConst.TEAM_BLUE if i % 2 == 0 else GameConst.TEAM_RED)
	await _wait(3.0)
	for draw: int in range(6):  # Whoever sits where: both teams get as many people and as many heroes.
		NetworkManager.request_mix()
		var sides: Array = NetworkManager.players.values().filter(func(info: Dictionary) -> bool: return not bool(info["bot"])).map(func(info: Dictionary) -> int: return int(info["team"]))
		_check(sides.size() == 2 and sides[0] != sides[1], "both people in one team")
		_check(absi(NetworkManager.team_count(GameConst.TEAM_BLUE) - NetworkManager.team_count(GameConst.TEAM_RED)) <= 1, "uneven teams")
	NetworkManager.start_match()
	await _until(_playing, 40.0)
	var game := Game.current
	_check(GameConst.swapped == (game.local_champion.team == GameConst.TEAM_RED), "the host does not see its own team in blue")
	var guest: Champion = null
	for c: Champion in game.champions:
		if c.owner_peer_id > 1:
			guest = c
		c.brain = null if c.team == GameConst.TEAM_RED else c.brain
	await _wait(9.0)
	guest.gain_augment("rolls_back")
	guest.gain_augment("hunting_season")
	guest.gain_augment("long_trunk")
	guest.apply_status(GameConst.Status.HASTE, 0.3, 8.0, guest, &"probe")
	await _wait(1.0)
	(guest.get_perk(&"hunting_season") as AugmentPerks.Quest).go_on(guest, 99.0)
	guest.blink_to(Vector3(30.0 * Arena.team_sign(guest.team), 0.0, 3.0))
	game.pilons.places[0] = guest.global_position + Vector3(3.1, 0.0, 0.0)  # Closer, and it runs from a stranger.
	await _until(func() -> bool: return game.pilons.meals[0] == 1, 5.0)
	_check(game.pilons.meals[0] == 1, "the guest cannot feed a pilon: %s" % game.pilons.meals)
	var scare: Champion = game.champions.filter(func(c: Champion) -> bool: return c.team != guest.team)[0]
	scare.blink_to(guest.global_position + Vector3(5.0, 0.0, 0.0))
	game.play_sound_at("powerup", guest.global_position)
	await _wait(0.4)
	print("GUESTPROBE PILONS host ", Array(game.pilons.places).map(func(at: Vector3) -> String: return "%.1f/%.1f" % [at.x, at.z]))
	game.rain.next_at = INF
	game.rain.begin(0.0)
	await _until(func() -> bool: return game.rain.lies(0) or game.rain.taken[0] == 1, 12.0)
	guest.blink_to(game.rain.points[1])
	await _wait(1.0)
	var foe: Champion = game.champions.filter(func(c: Champion) -> bool: return c.team != guest.team)[0]
	for i: int in range(GameConst.NEMESIS_FROM):
		if guest.dead:
			guest.respawn()
		await _wait(0.4)
		guest.take_damage(99999.0, GameConst.DamageType.TRUE, foe, true)
		await _wait(0.4)
	await _wait(1.5)
	game.game_time = maxf(game.game_time, game.give_up.opens_at())
	game.give_up.say(true)  # Nobody else is in the host's team, so that is enough.
	_check(game.phase == Game.Phase.ENDED and game.winner_team == guest.team, "giving up does not end it")
	await _wait(9.0)
	var side: int = guest.team
	var guest_id: int = guest.owner_peer_id
	NetworkManager.return_to_lobby()
	await _wait(3.0)
	var other: Dictionary = NetworkManager.players[guest_id]
	_check(other["champion"] == NetworkManager.RANDOM and bool(other["ready"]) and NetworkManager.not_ready().is_empty(), "the guest wants a random hero and is ready: %s" % [other])
	NetworkManager.request_team(side)  # Both people in one team now: one asks, the other answers.
	NetworkManager.start_match()
	await _until(_playing, 40.0)
	await _wait(5.0)
	var second := Game.current
	var drawn: Champion = second.champions.filter(func(c: Champion) -> bool: return c.owner_peer_id == other["id"])[0]
	_check(second.champions.all(func(c: Champion) -> bool: return c == drawn or c.champion_id != drawn.champion_id), "a hero whom somebody else has: %s" % drawn.champion_id)
	_check(second.local_champion.team == side, "the host is not in the team of the guest")
	second.game_time = maxf(second.game_time, second.give_up.opens_at() + 1.0)
	_check(await _until(func() -> bool: return int(second.give_up.vote.get("yes", 0)) == 1, 14.0), "nobody asks the host to give up: %s" % second.give_up.vote)
	_check(int(second.give_up.vote.get("people", 0)) == 2 and not second.give_up.has_voted and second.phase == Game.Phase.PLAYING, "one of two decides: %s" % second.give_up.vote)
	await _wait(1.5)
	second.give_up.say(true)
	_check(second.phase == Game.Phase.ENDED and second.winner_team != side and bool(second.report.get("gave_up", false)), "two of two do not end it")
	await _wait(4.0)
	NetworkManager.return_to_lobby()
	await _wait(2.5)


# --- The guest --------------------------------------------------------------------------------------

func _guest() -> void:
	NetworkManager.chat_received.connect(func(_sender: String, _team: int, text: String) -> void: _words.append(text))
	_check(await _until(func() -> bool: return NetworkManager.players.has(multiplayer.get_unique_id()), 20.0), "no place in the lobby")
	Settings.looks["duckduck"] = 2
	Profile._data["heroes"]["duckduck"] = [3, 2, 2000]
	NetworkManager.request_champion("duckduck")
	NetworkManager.request_spells(PackedStringArray(["ghost", "barrier"]))
	NetworkManager.send_chat("שלום לכולם")
	# The keyboard: Enter leads to the chat, two lines in a row without the mouse, Escape leads out of it.
	await _until(func() -> bool: return get_tree().current_scene is Lobby, 2.0)
	var lobby := get_tree().current_scene as Lobby
	_check(lobby != null, "no lobby on the screen of a guest: %s" % get_tree().current_scene)
	if lobby != null:
		var line: LineEdit = lobby._chat_input
		_press(KEY_ENTER)
		await _wait(0.1)
		_check(line.has_focus(), "Enter does not lead to the chat of the lobby")
		for text: String in ["first line", "second line"]:
			line.text = text
			_press(KEY_ENTER)
			await _wait(0.1)
			_check(line.has_focus() and line.text.is_empty(), "after a line the chat is closed or still full: '%s'" % line.text)
		_press(KEY_ESCAPE)
		await _wait(0.1)
		_check(not line.has_focus() and get_tree().current_scene == lobby, "Escape does not lead out of the chat")
		_check(await _until(func() -> bool: return _words.has("first line") and _words.has("second line"), 2.0), "what is typed in the lobby does not come back: %s" % [_words])
	await _wait(1.2)
	_check(await _until(func() -> bool: return NetworkManager.delay(multiplayer.get_unique_id()) > 0, 4.0), "no delay told")
	var mine: Dictionary = NetworkManager.players[multiplayer.get_unique_id()]
	_check(mine["champion"] == "duckduck" and int(mine["look"]) == 2, "hero or look: %s" % [mine])
	_check(int(mine["mastery"]) == Profile.level("duckduck") and int(mine["mastery"]) > 0, "the mastery in the lobby")
	_check(_words.has("שלום לכולם"), "the chat of the lobby")
	_check(await _until(_playing, 60.0), "the match does not start")
	var game := Game.current
	var hero: Champion = game.local_champion
	game.replay.recording = true
	game.announcement.connect(func(text: String, _color: Color, _big: bool) -> void: _heard.append(text))
	game.ping_received.connect(func(_name: String, _team: int, kind: int, _at: Vector3) -> void: _signals.append(kind))
	game.fell.connect(func(_killer: int, rows: Array) -> void: _falls.append(rows))
	_check(hero.look == 2 and hero.mastery > 0, "the look of the hero in the match")
	_check(GameConst.swapped == (hero.team == GameConst.TEAM_RED) and GameConst.team_color(hero.team) == GameConst.COLOR_BLUE, "the own team is not blue")
	# Enemies in their base are in the dark, on the screen of a guest as well.
	var foes: Array = game.champions.filter(func(c: Champion) -> bool: return c.team != hero.team)
	_check(await _until(func() -> bool: return foes.all(func(c: Champion) -> bool: return not c.visible and not game.sight.shows(c)), 3.0), "an enemy in the enemy base is seen")
	_check(game.champions.all(func(c: Champion) -> bool: return c.team != hero.team or (c.visible and game.sight.shows(c))), "a friend is hidden")
	# The numbers behind the attack ring and the descriptions.
	_check(await _until(func() -> bool: return game.champions.all(func(c: Champion) -> bool:
		return absf(c.attack_range - c.data.attack_range) < 0.01 and c.attack_damage > 20.0), 4.0),
			"a wrong attack range: %s" % [game.champions.map(func(c: Champion) -> String: return "%s %.1f, not %.1f, damage %d" % [c.champion_id, c.attack_range, c.data.attack_range, c.attack_damage])])
	# Cards.
	_check(await _until(func() -> bool: return hero.augment_offer.size() == 3, 6.0), "no cards")
	var hand: PackedStringArray = hero.augment_offer.duplicate()
	game.cmd_reroll.rpc_id(1, 0)
	_check(await _until(func() -> bool: return hero.augment_offer.size() == 3 and hero.augment_offer[0] != hand[0], 3.0), "no new card")
	var pick: int = 0
	while hero.augment_offer[pick] in ["rolls_back", "hunting_season", "long_trunk"]:  # The host gives these later on.
		pick += 1
	var wanted: String = hero.augment_offer[pick]
	game.cmd_augment.rpc_id(1, pick)
	_check(await _until(func() -> bool: return hero.augments.has(wanted), 3.0), "the card does not arrive")
	# Shop, spells, abilities.
	var gold: int = hero.gold
	game.cmd_buy.rpc_id(1, "war_hammer")
	_check(await _until(func() -> bool: return not hero.items.is_empty() and hero.gold < gold, 3.0), "nothing bought with %d gold" % gold)
	# It moves to another place, goes back to the shop and is bought again.
	_check(await _until(func() -> bool: return hero.undo_steps == 1, 2.0), "a guest does not know that he can take it back: %d" % hero.undo_steps)
	game.cmd_move_item.rpc_id(1, 0, 4)
	_check(await _until(func() -> bool: return hero.items.size() == 5 and hero.items[4] == "war_hammer" and hero.items[0] == "", 3.0), "the item stays where it was: %s" % [hero.items])
	game.cmd_undo.rpc_id(1)
	_check(await _until(func() -> bool: return hero.items.is_empty() and hero.gold >= gold and hero.undo_steps == 0, 3.0), "undo: %s, %d gold" % [hero.items, hero.gold])
	gold = hero.gold
	game.cmd_buy.rpc_id(1, "war_hammer")
	_check(await _until(func() -> bool: return not hero.items.is_empty() and hero.gold < gold and hero.undo_steps == 1, 3.0), "not bought a second time")
	game.cmd_level_ability.rpc_id(1, 0)
	await _until(func() -> bool: return hero.ability_ranks[0] > 0, 3.0)
	game.cmd_cast.rpc_id(1, Champion.SPELL_SLOT, hero.global_position, -1)
	_check(await _until(func() -> bool: return hero.castable_wait(Champion.SPELL_SLOT) > 5.0, 3.0), "the hero spell")
	game.cmd_cast.rpc_id(1, 0, hero.global_position + Vector3(4.0, 0.0, 0.0), -1)
	_check(await _until(func() -> bool: return hero.get_cooldown_remaining(0) > 1.0, 3.0), "the ability")
	# The free camera: it leaves the hero, stays where it is while the hero walks, and comes back when it is locked.
	# (Not toggle_lock: that would change the settings of whoever plays on this computer.)
	var rig: CameraRig = game.camera_rig
	var was_locked: bool = rig.locked
	rig.locked = false
	rig.cancel_minimap_peek()  # As toggle_lock does: right after the start the camera still rests on the base.
	var before: Vector3 = rig.focus
	Input.action_press("cam_right")
	await _wait(0.5)
	Input.action_release("cam_right")
	await _wait(0.5)
	var there: Vector3 = rig.focus
	_check(there.distance_to(before) > 4.0, "the free camera of a guest does not move: %.1f, keys go to %s" % [there.distance_to(before), get_viewport().gui_get_focus_owner()])
	var stood: Vector3 = hero.global_position
	game.cmd_move.rpc_id(1, hero.global_position + Vector3(3.0, 0.0, 0.0))
	_check(await _until(func() -> bool: return hero.global_position.distance_to(stood) > 1.0, 3.0), "the hero of a guest does not walk")
	_check(rig.focus.distance_to(there) < 0.05, "the free camera drifts by %.2f while the hero walks" % rig.focus.distance_to(there))
	rig.locked = true
	_check(await _until(func() -> bool: return Vector2(rig.focus.x - hero.global_position.x, rig.focus.z - hero.global_position.z).length() < CameraRig.LEAD_RED + 0.5, 2.0), "the locked camera does not come back")
	rig.locked = was_locked
	# Talking.
	game.cmd_sticker.rpc_id(1, 3)
	_check(await _until(func() -> bool: return hero.sticker == 3, 3.0), "the sticker")
	game.cmd_ping.rpc_id(1, GameConst.PingType.ALL_IN, hero.global_position)
	_check(await _until(func() -> bool: return _signals.has(GameConst.PingType.ALL_IN), 3.0), "the signal")
	NetworkManager.send_chat("in the match")
	_check(await _until(func() -> bool: return _words.has("in the match"), 3.0), "the chat of the match")
	# What the host does.
	_check(await _until(func() -> bool: return hero.augments.has("rolls_back") and hero.augments.has("hunting_season"), 20.0), "the card of the own hero")
	var haste: Array = [0.0]  # When it ends. Cards and spells may have effects of their own.
	_check(await _until(func() -> bool:
		for i: int in range(0, hero.effects.size(), 4):
			haste[0] = hero.effects[i + 2] if int(hero.effects[i]) == GameConst.Status.HASTE else haste[0]
		return haste[0] > game.game_time + 3.0, 3.0), "no haste is told: %s" % hero.effects)
	var lasts: float = haste[0] - game.game_time
	_check(lasts > 3.0 and lasts < 8.6, "the effect lasts %.1f" % lasts)
	await _wait(0.3)
	_check((hero.get_ability(0) as ProjectileAbility).way_back > 0.0 and hero.get_ability(0).description.contains("It Rolls Back"), "the changed ability is not known here")
	_check(await _until(func() -> bool: return _heard.any(func(text: String) -> bool: return text.contains("Quest complete")), 6.0), "the quest: %s" % [_heard])
	_check(await _until(func() -> bool:
		var place: int = hero.augments.find("hunting_season")
		return place < hero.badges.size() and hero.badges[place] == Perk.DONE, 3.0), "a finished quest looks unfinished: %s" % hero.badges)
	_check(await _until(func() -> bool: return hero.augments.has("long_trunk") and hero.attack_range > hero.data.attack_range + 0.5, 3.0),
			"the ring of the attack does not grow: %.2f" % hero.attack_range)
	# A pilon stands beside the guest.
	_check(game.pilons.snacks == Pilons.SNACKS, "%d peanuts in the pocket" % game.pilons.snacks)
	var sounds: Array[String] = []
	Sfx.played.connect(func(sound: String) -> void: sounds.append(sound))
	_check(await _until(func() -> bool: return game.pilons.nearest(hero.global_position, 5.0) == 0, 6.0), "no pilon: %s" % game.pilons.places)
	_check(not hero.can_shop(), "the shop and the cards look open on the bridge")
	_check(hero.undo_steps == 0, "undo looks open on the bridge")
	var refused: Array = []
	game.command_failed.connect(func(_slot: int, reason: String) -> void: refused.append(reason))
	game.cmd_undo.rpc_id(1)
	_check(await _until(func() -> bool: return refused.has("nothing_to_undo"), 3.0) and hero.items.has("war_hammer"), "undo on the bridge: %s, %s" % [refused, hero.items])
	game.pilons.ask()
	_check(await _until(func() -> bool: return game.pilons.meals[0] >= 1 and game.pilons.snacks == Pilons.SNACKS - 1, 3.0), "it is not fed: %s, %d left" % [game.pilons.meals, game.pilons.snacks])
	print("GUESTPROBE PILONS guest ", Array(game.pilons.places).map(func(at: Vector3) -> String: return "%.1f/%.1f" % [at.x, at.z]))
	_check(await _until(func() -> bool: return foes.any(func(c: Champion) -> bool: return c.visible and game.sight.shows(c) and c.planar_distance_to_point(hero.global_position) < 9.0), 4.0), "an enemy close by stays hidden")
	_check(game.has_node("World/SnowParticles") or Fx.is_headless(), "no snow falls here")
	_check(await _until(func() -> bool: return game.rain.points.size() >= PeanutRain.FEWEST, 4.0) and game.rain.is_coming(), "no rain")
	var purse: int = hero.gold
	_check(await _until(func() -> bool: return game.rain.taken.has(1), 14.0), "nobody gets a peanut")
	_check(await _until(func() -> bool: return hero.gold >= purse + PeanutRain.GOLD, 2.0), "no gold from the peanut: %d, now %d" % [purse, hero.gold])
	_check(await _until(func() -> bool: return game.champions.any(func(c: Champion) -> bool: return game.is_nemesis(c)), 9.0), "no nemesis")
	_check(await _until(func() -> bool: return hero.dead, 3.0) and hero.can_shop(), "the shop looks closed while down")
	_check(_falls.size() >= GameConst.NEMESIS_FROM, "%d reports of a fall" % _falls.size())
	var said: Array = []
	game.command_failed.connect(func(_slot: int, reason: String) -> void: said.append(reason))
	if game.game_time < game.give_up.opens_at():
		game.give_up.say(true)
		_check(await _until(func() -> bool: return said.any(func(text: String) -> bool: return text.begins_with("Your team can vote")), 2.0), "a guest gets no answer to a vote: %s" % [said])
	# The end.
	_check(await _until(func() -> bool: return game.phase == Game.Phase.ENDED, 9.0), "no end")
	_check(await _until(func() -> bool: return game.champions.all(func(c: Champion) -> bool: return c.visible), 1.0), "still dark after the end")
	# The play of the match: seen by this guest, shown by this guest, and the server does not interfere.
	_check(game.replay.has_clip(), "no play of the match")
	_check(await _until(func() -> bool: return game.replay.playing, 8.0), "the replay does not begin")
	var pulled: int = 0
	for look: int in range(60):
		await _wait(0.03)
		for champion: Champion in game.champions:
			if game.replay.playing and champion.net_position.distance_to(champion.global_position) > 0.01:
				pulled += 1
	_check(pulled == 0, "the server pulls the heroes out of the replay: %d" % pulled)
	_check(game.report.has("awards") and (game.report["awards"] as Dictionary).has(hero.net_id), "no title: %s" % [game.report.keys()])
	_check(int(Profile.last.get("after", 0)) > int(Profile.last.get("before", 0)), "no mastery points: %s" % [Profile.last])
	var friend: Champion = game.champions.filter(func(c: Champion) -> bool: return c != hero)[0]
	game.cmd_peanut.rpc_id(1, friend.net_id)
	_check(await _until(func() -> bool: return int(game.peanuts.get(friend.net_id, 0)) > 0, 3.0), "the peanut")
	game.cmd_again.rpc_id(1)
	_check(await _until(func() -> bool: return game.again.has(String(mine["name"])), 3.0), "one more match")
	# Once more.
	_check(await _until(func() -> bool: return not NetworkManager.in_match, 15.0), "not back in the lobby")
	_check(NetworkManager.players.size() == 8, "%d in the lobby" % NetworkManager.players.size())
	_check(not GameConst.swapped, "the lobby shows the teams in the wrong colours")
	_check(not bool(NetworkManager.local_player()["ready"]) and NetworkManager.not_ready() == [String(mine["name"])], "ready before he says so")
	for id: StringName in ChampionDB.IDS:
		Settings.looks[String(id)] = 1
	NetworkManager.request_champion(NetworkManager.RANDOM)
	NetworkManager.say_ready(true)
	_check(await _until(func() -> bool: return Game.current != game and _playing(), 40.0), "the second match does not start")
	await _wait(3.0)
	var second := Game.current
	_check(second.champions.size() == 8 and second.local_champion.items.is_empty() and second.local_champion.kills == 0 and second.rivals.is_empty(), "the second match begins with leftovers")
	_check(second.local_champion.augment_offer.size() == 3, "no cards in the second match")
	_check(ChampionDB.IDS.has(StringName(second.local_champion.champion_id)) and second.local_champion.look == 1, "the random hero: %s in look %d" % [second.local_champion.champion_id, second.local_champion.look])
	# The host sits in the same team now.
	_check(await _until(func() -> bool: return second.game_time >= second.give_up.opens_at(), 9.0), "the clock of the match does not reach a guest: %.1f" % second.game_time)
	second.give_up.say(true)
	_check(await _until(func() -> bool: return int(second.give_up.vote.get("yes", 0)) == 1 and int(second.give_up.vote.get("people", 0)) == 2, 3.0), "the vote of a guest: %s" % second.give_up.vote)
	_check(second.give_up.has_voted, "whoever asks is asked again")
	second.give_up.say(false)  # Too late to change it.
	_check(await _until(func() -> bool: return second.phase == Game.Phase.ENDED, 9.0) and bool(second.report.get("gave_up", false)), "the match goes on: %s" % second.give_up.vote)
	_check(second.winner_team != second.local_champion.team, "whoever gives up wins")
	_check(await _until(func() -> bool: return not NetworkManager.in_match, 12.0), "not back in the lobby after the second match")
	var after: Dictionary = NetworkManager.local_player()
	_check(after["champion"] == NetworkManager.RANDOM and not bool(after["ready"]) and int(after["look"]) == 0, "after the match it is not random again: %s" % [after])
