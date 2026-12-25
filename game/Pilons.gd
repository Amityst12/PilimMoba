class_name Pilons
extends Node3D
## The little mammoths of the bridge. They stroll about, run from trouble and love peanuts: whoever feeds one has a friend
## that trots along and hides behind them in a fight. One that gets far too many bursts, eight tiny ones run around, and
## after a while one of those has grown up. It is only for fun, nobody gets stronger by it. The server leads them and
## counts the peanuts, every screen shows them by itself.

const HOMES: Array[float] = [-30.0, -17.0, -5.0, 8.0, 19.0, 32.0]
const SNACKS: int = 2         ## Peanuts in every pocket at the start of the match. One more after every fall.
const POCKET: int = 4
const REACH: float = 8.0      ## How far a hero throws.
const FLIGHT: float = 0.5     ## Seconds a peanut is in the air.
const FULL: int = 6           ## The peanut that is one too many.
const BURST: int = 255        ## Instead of a number of meals: only its litter is left.
const LITTER: int = 8
const PAUSE: float = 1.4      ## Seconds before the same one eats again.
const GROWS_UP: float = 60.0  ## Seconds after a burst until one of the litter is big.
const POLITE: int = 3         ## Bots stop feeding here: the last ones belong to the players.
const CALM: float = 13.0      ## No enemy this close: time for the little ones.
const TELL: float = 0.1
const COLOR := Color(1.0, 0.62, 0.72)

var places := PackedVector3Array()
var meals := PackedByteArray()
## Peanuts in the pocket of the player at this screen.
var snacks: int = 0

var _game: Game
# Server
var _pockets: Dictionary = {}      # hero -> peanuts
var _friends: Array[Champion] = []  # Who fed it last, until this hero falls.
var _ways := PackedVector3Array()
var _strolls := PackedFloat32Array()  # Seconds until it turns, below zero: it stands about.
var _frights := PackedFloat32Array()
var _tell_wait: float = 0.0
var _idea_wait: float = 6.0
# Every screen
var _next_meals := PackedFloat32Array()
var _critters: Array[PoroCritter] = []
var _litters: Dictionary = {}      # index -> Array[PoroCritter]
var _offer: Node3D
var _offer_wait: float = 0.0


func _init(game: Game) -> void:
	_game = game
	name = "Pilons"  # The same path on every screen, for the calls over the network.
	for x: float in HOMES:
		places.append(Vector3(x, 0.0, randf_range(-7.0, 7.0)))
		meals.append(0)
		_friends.append(null)
		_ways.append(Vector3.RIGHT)
		_strolls.append(randf_range(-2.0, 2.0))
		_frights.append(0.0)
		_next_meals.append(0.0)


func _ready() -> void:
	if Fx.is_headless():
		return
	for i: int in range(places.size()):
		_critters.append(_new_critter(places[i], 1.0))
	_offer = _make_offer()
	add_child(_offer)


## The closest one that wants a peanut, or -1. With its mouth full it wants none.
func nearest(from: Vector3, reach: float = REACH, also_busy: bool = false) -> int:
	var best: int = -1
	for i: int in range(places.size()):
		var away: float = Vector2(places[i].x - from.x, places[i].z - from.z).length()
		if meals[i] != BURST and away < reach and (also_busy or _game.game_time >= _next_meals[i]):
			reach = away
			best = i
	return best


## No enemy hero close to this one.
func is_calm(champion: Champion) -> bool:
	for other: Champion in _game.champions:
		if other.team != champion.team and not other.dead and other.planar_distance_to_point(champion.global_position) < CALM:
			return false
	return true


# --- Server ------------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or _game.phase != Game.Phase.PLAYING:
		return
	for i: int in range(places.size()):
		_lead(i, delta)
	_tell_wait -= delta
	if _tell_wait <= 0.0:
		_tell_wait = TELL
		for peer: int in multiplayer.get_peers():
			if NetworkManager.loaded_peers.has(peer):
				_rpc_places.rpc_id(peer, places)
	_idea_wait -= delta
	if _idea_wait <= 0.0:
		_idea_wait = 1.0
		_feed_like_a_bot()


func _lead(i: int, delta: float) -> void:
	var at: Vector3 = places[i]
	var speed: float = 0.0
	if _friends[i] != null and (not is_instance_valid(_friends[i]) or _friends[i].dead):
		_friends[i] = null
	var friend: Champion = _friends[i]
	if meals[i] == BURST and _game.game_time > _next_meals[i] + GROWS_UP:
		_rpc_grown.rpc(i)
	_frights[i] = maxf(0.0, _frights[i] - delta)
	for champion: Champion in _game.champions:
		if champion != friend and not champion.dead and champion.planar_distance_to_point(at) < 2.4:
			_ways[i] = _flat(at - champion.global_position)
			_frights[i] = 0.7
	if _game.game_time < _next_meals[i] - 0.2:
		pass  # It eats.
	elif _frights[i] > 0.0:
		speed = 4.4
	elif friend != null:
		var aside: Vector3 = Vector3(cos(i * 2.4), 0.0, sin(i * 2.4)) * 2.4
		if not is_calm(friend):  # Behind the back of its big friend.
			aside += Vector3(Arena.team_sign(friend.team) * 6.0, 0.0, 0.0)
		var gap: Vector3 = friend.global_position + aside - at
		gap.y = 0.0
		if gap.length() > 0.8:
			_ways[i] = gap.normalized()
			speed = clampf(gap.length() * 2.0, 1.2, 10.0)
	else:
		_strolls[i] -= delta
		if _strolls[i] < -2.5:
			_strolls[i] = randf_range(1.5, 4.0)
			_ways[i] = _flat(Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-0.7, 0.7)))
		speed = 1.1 if _strolls[i] > 0.0 else 0.0
	at += _ways[i] * speed * delta
	for structure: Entity in _game.structures:
		var away: Vector3 = at - structure.global_position
		away.y = 0.0
		if not structure.dead and away.length() < 2.6:
			at = structure.global_position + _flat(away) * 2.6
	places[i] = Vector3(clampf(at.x, -50.0, 50.0), 0.0, clampf(at.z, 1.2 - Arena.LANE_HALF_WIDTH, Arena.LANE_HALF_WIDTH - 1.2))


static func _flat(way: Vector3) -> Vector3:
	way.y = 0.0
	return way.normalized() if way.length_squared() > 0.0001 else Vector3.RIGHT


## One more peanut in the pocket, or the first ones.
func hand_out(champion: Champion, count: int = 1) -> void:
	if not multiplayer.is_server():
		return
	_pockets[champion.net_id] = mini(POCKET, int(_pockets.get(champion.net_id, 0)) + count)
	_tell_pocket(champion)


func _tell_pocket(champion: Champion) -> void:
	var peer: int = champion.owner_peer_id
	if peer == multiplayer.get_unique_id():
		_rpc_pocket(int(_pockets.get(champion.net_id, 0)))
	elif peer > 0 and NetworkManager.loaded_peers.has(peer):
		_rpc_pocket.rpc_id(peer, int(_pockets.get(champion.net_id, 0)))


## For somebody who came into the running match.
func tell(peer: int, champion: Champion) -> void:
	_rpc_all.rpc_id(peer, places, meals)
	if champion != null:
		_rpc_pocket.rpc_id(peer, int(_pockets.get(champion.net_id, 0)))


@rpc("any_peer", "call_local", "reliable")
func cmd_feed(index: int) -> void:
	var champion: Champion = _game._commanding_champion()
	if champion != null:
		feed(champion, index)


func feed(champion: Champion, index: int) -> bool:
	if not multiplayer.is_server() or index < 0 or index >= places.size() or meals[index] == BURST or champion.dead or champion.carried:
		return false
	if int(_pockets.get(champion.net_id, 0)) <= 0 or _game.game_time < _next_meals[index] or champion.planar_distance_to_point(places[index]) > REACH + 1.5:
		return false
	_pockets[champion.net_id] = int(_pockets[champion.net_id]) - 1
	champion.did("fed")
	_friends[index] = champion
	var count: int = meals[index] + 1
	_rpc_fed.rpc(index, champion.net_id, BURST if count >= FULL else count)
	_tell_pocket(champion)
	if count >= FULL:
		_friends[index] = null
		champion.did("burst")
		_game.announce("%s gave a pilon one peanut too many!" % champion.player_name, COLOR, false)
	return true


## Bots like them too, when nothing else is going on.
func _feed_like_a_bot() -> void:
	for champion: Champion in _game.champions:
		if champion.is_bot and not champion.dead and randf() < 0.05 and is_calm(champion):
			var index: int = nearest(champion.global_position)
			if index >= 0 and meals[index] < POLITE:
				feed(champion, index)


# --- Every screen ------------------------------------------------------------------------------------------------------

@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_places(where: PackedVector3Array) -> void:
	if where.size() == places.size():
		places = where


@rpc("authority", "call_local", "reliable")
func _rpc_pocket(count: int) -> void:
	snacks = count


@rpc("authority", "call_remote", "reliable")
func _rpc_all(where: PackedVector3Array, eaten: PackedByteArray) -> void:
	places = where
	meals = eaten
	for i: int in range(_critters.size()):
		_critters[i].global_position = places[i]
		_critters[i].size = _size_of(meals[i])
		if meals[i] == BURST:
			_let_out(i)


@rpc("authority", "call_local", "reliable")
func _rpc_fed(index: int, champion_id: int, count: int) -> void:
	if index < 0 or index >= places.size():
		return
	meals[index] = count
	_next_meals[index] = _game.game_time + (PAUSE if count != BURST else 2.8)
	var champion := _game.get_entity(champion_id) as Champion
	if _critters.is_empty() or champion == null:
		return
	var critter: PoroCritter = _critters[index]
	critter.wait_for_it(FLIGHT + 0.7)
	Sfx.play_at("peanut_land", champion.global_position, -8.0)
	_throw(champion.global_position + Vector3(0.0, champion.bar_height * 0.6, 0.0), critter, _munch.bind(index, count))


func _munch(index: int, count: int) -> void:
	var critter: PoroCritter = _critters[index]
	critter.munch()
	Fx.burst(_game.local_fx, critter.mouth(), Color(0.86, 0.62, 0.33), 9, 2.6, 0.4, 0.07, -8.0)
	Sfx.play_at("pilon_munch", critter.global_position, -3.0)
	var tween: Tween = critter.create_tween()  # It ends with the match.
	tween.tween_interval(0.55)
	if count == BURST:
		tween.tween_callback(critter.swell)
		tween.tween_interval(1.0)
		tween.tween_callback(_burst.bind(index))
	else:
		tween.tween_callback(critter.grow.bind(_size_of(count)))
		tween.tween_callback(_love.bind(critter))


func _burst(index: int) -> void:
	_let_out(index)
	_pop(_critters[index].global_position)


## One of the litter has grown up, the others look for a bridge of their own.
@rpc("authority", "call_local", "reliable")
func _rpc_grown(index: int) -> void:
	if index < 0 or index >= places.size():
		return
	meals[index] = 0
	for tiny: PoroCritter in _litters.get(index, []):
		tiny.leave()
	_litters.erase(index)
	if not _critters.is_empty():
		_critters[index].calm_down()
		_critters[index].size = 0.46
		_critters[index].visible = true
		_critters[index].grow(1.0)


static func _size_of(count: int) -> float:
	return 1.0 + 0.13 * mini(count, FULL - 1)


func _process(delta: float) -> void:
	if _critters.is_empty():
		return
	for i: int in range(places.size()):
		_critters[i].goal = places[i]
		_critters[i].visible = not _litters.has(i) and not _game.sight.hides(_critters[i].global_position)
		for tiny: PoroCritter in _litters.get(i, []):
			tiny.goal = places[i]
			tiny.visible = not _game.sight.hides(tiny.global_position)
	_offer_wait -= delta
	if _offer_wait <= 0.0:
		_offer_wait = 0.15
		var me: Champion = _game.local_champion
		var index: int = nearest(me.global_position) if me != null and snacks > 0 and not me.dead and _game.is_playing() and is_calm(me) else -1
		_offer.visible = index >= 0
		if index >= 0:
			_offer.set_meta(&"index", index)
			(_offer.get_node("Key") as Label3D).text = Keys.label("feed")
			(_offer.get_node("Count") as Label3D).text = str(snacks)
	if _offer.visible:
		var critter: PoroCritter = _critters[_offer.get_meta(&"index")]
		_offer.global_position = critter.global_position + Vector3(0.0, 1.25 * critter.size + 0.55 + 0.05 * sin(Time.get_ticks_msec() * 0.004), 0.0)


## The key: the closest one gets a peanut.
func ask() -> void:
	var me: Champion = _game.local_champion
	if me == null or me.dead:
		return
	var index: int = nearest(me.global_position)
	if snacks <= 0:
		_game.command_failed.emit(-1, "No peanuts left. You get one every time you come back.")
	elif nearest(me.global_position, REACH, true) < 0:
		_game.command_failed.emit(-1, "No pilon close enough to feed")
	elif index >= 0:
		cmd_feed.rpc_id(1, index)


func _new_critter(at: Vector3, size: float) -> PoroCritter:
	var critter := (load("res://entities/critter/PoroCritter.tscn") as PackedScene).instantiate() as PoroCritter
	critter.size = size
	add_child(critter)
	critter.global_position = at
	critter.goal = at
	return critter


## Eight tiny ones where the fat one was.
func _let_out(index: int) -> void:
	_critters[index].visible = false
	if _litters.has(index):
		return
	var litter: Array[PoroCritter] = []
	for k: int in range(LITTER):
		var tiny: PoroCritter = _new_critter(_critters[index].global_position, 0.46)
		tiny.offset = Vector3(1.0 + 0.9 * (k % 3) * 0.5, 0.0, 0.0).rotated(Vector3.UP, TAU * k / LITTER)
		tiny.pace = randf_range(2.6, 5.5)
		tiny.leap()
		litter.append(tiny)
	_litters[index] = litter


func _pop(at: Vector3) -> void:
	Fx.burst(_game.local_fx, at + Vector3(0.0, 0.7, 0.0), PeanutRain.COLOR, 34, 8.0, 0.8, 0.13, -9.0)
	Fx.burst(_game.local_fx, at + Vector3(0.0, 0.7, 0.0), COLOR, 22, 6.0, 0.8, 0.12, -7.0)
	Fx.star(_game.local_fx, at + Vector3(0.0, 0.8, 0.0), Color(1.0, 0.92, 0.75), 3.4, 0.28)
	Fx.snow_puff(_game.local_fx, at, 12, 2.6, 0.6)
	Sfx.play_at("pilon_burst", at)


func _throw(from: Vector3, critter: PoroCritter, done: Callable) -> void:
	var nut := MeshInstance3D.new()
	nut.mesh = ModelLib.mesh("fx", "peanut")
	nut.material_override = ModelLib.character_material("armor")
	_game.local_fx.add_child(nut)
	nut.global_position = from
	var tween: Tween = nut.create_tween()
	tween.tween_method(func(part: float) -> void:
		if is_instance_valid(critter):
			nut.global_position = from.lerp(critter.mouth(), part) + Vector3(0.0, 7.0 * part * (1.0 - part), 0.0)
			nut.rotation = Vector3(part * 13.0, part * 8.0, 0.0), 0.0, 1.0, FLIGHT)
	tween.tween_callback(done)
	tween.tween_callback(nut.queue_free)


func _love(critter: PoroCritter) -> void:
	Sfx.play_at("pilon_happy", critter.global_position, -4.0)
	for k: int in range(3):
		var heart := Sprite3D.new()
		heart.texture = load("res://assets/ui/signs/heart.svg") as Texture2D
		heart.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		heart.pixel_size = 0.0052 - 0.0012 * k
		heart.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_game.local_fx.add_child(heart)
		var from: Vector3 = critter.global_position + Vector3(0.45 * (k - 1), 1.0 * critter.size, 0.0)
		heart.global_position = from
		var tween: Tween = heart.create_tween().set_parallel()
		tween.tween_property(heart, "global_position", from + Vector3(0.35 * (k - 1), 1.5, 0.0), 1.3).set_delay(0.12 * k).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(heart, "modulate:a", 1.0, 0.15).set_delay(0.12 * k)
		tween.tween_property(heart, "modulate:a", 0.0, 0.45).set_delay(0.12 * k + 0.9)
		tween.chain().tween_callback(heart.queue_free)


## A peanut and the key over the one that would get it.
func _make_offer() -> Node3D:
	var sign := Node3D.new()
	sign.visible = false
	var nut := Sprite3D.new()
	nut.texture = load("res://assets/ui/peanut.svg") as Texture2D
	nut.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nut.pixel_size = 0.0058
	nut.offset = Vector2(-52.0, 0.0)
	nut.no_depth_test = true
	nut.render_priority = 8
	sign.add_child(nut)
	var key := Label3D.new()
	key.name = "Key"
	key.font = UITheme.font(true)
	key.font_size = 72
	key.outline_size = 22
	key.pixel_size = 0.0075
	key.offset = Vector2(34.0, 0.0)
	key.modulate = Color(1.0, 0.95, 0.82)
	key.outline_modulate = Color(0.02, 0.03, 0.06, 0.92)
	key.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	key.no_depth_test = true
	key.render_priority = 9
	key.outline_render_priority = 8
	sign.add_child(key)
	var count := key.duplicate() as Label3D
	count.name = "Count"
	count.font_size = 40
	count.outline_size = 16
	count.offset = Vector2(-52.0, -40.0)
	count.render_priority = 11
	count.outline_render_priority = 10
	sign.add_child(count)
	return sign
