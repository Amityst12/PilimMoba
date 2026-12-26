class_name Replay
extends Node
## The play of the match: its best moment, shown once more when it is over.
##
## Every screen keeps the last seconds of what it has seen: where the heroes stood, and the calls that made something
## visible or audible. When the server says that something great has just happened, these seconds are put aside. At the end
## the same heroes are moved along the same way, the same calls are made again, and the camera stays with the star.

signal finished
## Names and bars over the heroes are shown while the film runs.
signal rolling(on: bool)
## The star has just brought somebody down.
signal struck(victim: Champion)

const KEEP: float = 11.0
const STEP: float = 0.05
const BEFORE: float = 2.5  # What is shown before the first kill, and after the last one.
const AFTER: float = 1.2
const LONGEST_ROW: float = 6.0
const SLOW: float = 0.32
const CARD_TIME: float = 1.45  # The film stands still for so long, under the card with the star.

var clip: Dictionary = {}
var playing: bool = false
var recording: bool = false

var _game: Game
var _clock: float = 0.0
var _next: float = 0.0
var _frames: Array[Array] = []  # [time, {net_id: row of Champion.snapshot()}, the minions]
var _calls: Array[Array] = []  # [time, method, arguments]
var _mark: Dictionary = {}

var _at: float = 0.0
var _frame: int = 0
var _call: int = 0
var _hold: float = 0.0
var _speed: float = 1.0
var _kills: Array = []  # [time, net_id of the victim]
var _ghosts: Dictionary = {}
var _herd: Dictionary = {}  # net_id -> Extra
var _hidden: Array[Entity] = []
var _before: Dictionary = {}


## A minion of the film: only its body. The real one is long gone.
class Extra extends Node3D:
	var model: MinionModel
	var swings: int = -1

	func _init(kind: int, team: int) -> void:
		model = MinionModel.build(kind, team)
		add_child(model)

	func fall() -> void:
		model.walking = false
		var tween := create_tween().set_parallel()
		tween.tween_property(self, "position:y", -1.2, 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(self, "scale", Vector3.ONE * 0.4, 0.6)
		tween.chain().tween_callback(queue_free)


## How great a kill is, so that the best one can be told from the others.
static func worth(row: int, narrow: bool, ended_streak: bool, revenge: bool, ace: bool, alone: bool) -> float:
	return float([0, 10, 35, 70, 110, 160][clampi(row, 0, 5)]) + (15.0 if narrow else 0.0) + (10.0 if ended_streak else 0.0) \
			+ (10.0 if revenge else 0.0) + (20.0 if ace else 0.0) + (8.0 if alone else 0.0)


func _init(game: Game = null) -> void:
	_game = game
	name = "Replay"
	process_priority = 50  # After the heroes have moved.
	recording = not Fx.is_headless()


func _exit_tree() -> void:
	if playing:
		Engine.time_scale = _speed


func _process(delta: float) -> void:
	if playing and star() == null:
		stop()  # The host has left, and took everybody along.
	elif playing:
		_roll(delta)
	elif recording and _game.is_playing():
		_clock += delta
		if _clock >= _next:
			_next = _clock + STEP
			_frames.append([_clock, _picture(), _picture_of_minions()])
			while float(_frames[0][0]) < _clock - KEEP:
				_frames.pop_front()
			while not _calls.is_empty() and float(_calls[0][0]) < _clock - KEEP:
				_calls.pop_front()
		if not _mark.is_empty() and _clock >= float(_mark["to"]):
			_cut()


func _picture() -> Dictionary:
	var all: Dictionary = {}
	for champion: Champion in _game.champions:
		if is_instance_valid(champion) and champion.visual != null:
			all[champion.net_id] = champion.snapshot()
	return all


const MARKS: int = 7


## Seven numbers for each of them: who, x, z, where they look, how often they have struck, kind and team.
func _picture_of_minions() -> PackedFloat32Array:
	var all := PackedFloat32Array()
	for minion: Minion in _game.minions:
		if is_instance_valid(minion) and not minion.dead and minion.visual != null:
			var at: Vector3 = minion.display_position()
			all.append_array(PackedFloat32Array([minion.net_id, at.x, at.z, minion.visual.rotation.y, minion.attack_seq, minion.minion_type, minion.team]))
	return all


## Something has been shown or played: `method` of the game does it again.
func note(method: StringName, arguments: Array) -> void:
	if recording and not playing and _game.is_playing():
		_calls.append([_clock, method, arguments.duplicate(true)])


## The best moment so far has just happened. The row of kills began `reach` seconds ago.
func mark(star_id: int, words: String, reach: float) -> void:
	if recording:
		_mark = {"star": star_id, "words": words, "from": _clock - minf(reach, LONGEST_ROW) - BEFORE, "to": _clock + AFTER}


func _cut() -> void:
	var from: float = _mark["from"]
	var to: float = _mark["to"]
	var inside := func(entry: Array) -> bool: return float(entry[0]) >= from and float(entry[0]) <= to
	var shown: Array = _frames.filter(inside)
	if shown.size() >= 10:
		clip = _mark
		clip["frames"] = shown
		clip["calls"] = _calls.filter(inside)
	_mark = {}


## The match is over: nothing more is kept.
func wrap_up() -> void:
	if not _mark.is_empty():
		_cut()
	recording = false
	_frames.clear()
	_calls.clear()


func has_clip() -> bool:
	return not clip.is_empty() and star() != null


func star() -> Champion:
	return _game.get_entity(int(clip.get("star", 0))) as Champion


func progress() -> float:
	var shown: Array = clip["frames"]
	return clampf(inverse_lerp(float(shown[0][0]), float(shown[-1][0]), _at), 0.0, 1.0)


func play() -> void:
	if playing or not has_clip():
		return
	playing = true
	_at = float(clip["frames"][0][0])
	_frame = 0
	_call = 0
	_hold = CARD_TIME
	_speed = Engine.time_scale
	_kills.clear()
	for call: Array in clip["calls"]:
		if call[1] == &"kill" and int(call[2][0]) == int(clip["star"]):
			_kills.append([float(call[0]), int(call[2][1])])
	_before.clear()
	for champion: Champion in _game.champions:
		_before[champion] = champion.snapshot()
		champion.be_puppet(true)
	_hidden.clear()
	for entity: Entity in _game.entities.values():
		if is_instance_valid(entity) and entity.mobile and entity.visible and not entity is Champion:
			entity.visible = false
			_hidden.append(entity)
	_place()
	_aim(true)
	rolling.emit(true)


func _roll(delta: float) -> void:
	if _hold > 0.0:
		_hold -= delta / maxf(Engine.time_scale, 0.01)
		return
	var shown: Array = clip["frames"]
	var calls: Array = clip["calls"]
	_at += delta
	while _frame < shown.size() - 2 and float(shown[_frame + 1][0]) <= _at:
		_frame += 1
	_place()
	_aim(false)
	while _call < calls.size() and float(calls[_call][0]) <= _at:
		_again(calls[_call][1], calls[_call][2])
		_call += 1
	var slow: bool = _kills.any(func(kill: Array) -> bool: return _at > kill[0] - 0.12 and _at < kill[0] + 0.3)
	Engine.time_scale = _speed * (SLOW if slow else 1.0)
	if _at >= float(shown[-1][0]):
		stop()


## The picture holds the star and whoever falls next.
func _aim(at_once: bool) -> void:
	var middle: Vector3 = star().display_position()
	var gap := Vector3.ZERO
	for kill: Array in _kills:
		var victim: Entity = _game.get_entity(kill[1])
		if victim != null:
			gap = victim.display_position() - middle
			if _at < float(kill[0]) + 0.5:
				break
	gap = Vector3(gap.x, 0.0, gap.z).limit_length(15.0)
	_game.camera_rig.film(middle + gap * 0.48, clampf(15.0 + gap.length() * 0.85, 17.0, 27.0), at_once)


func _place() -> void:
	var a: Array = clip["frames"][_frame]
	var b: Array = clip["frames"][mini(_frame + 1, (clip["frames"] as Array).size() - 1)]
	var part: float = clampf((_at - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001), 0.0, 1.0)
	for champion: Champion in _game.champions:
		if (a[1] as Dictionary).has(champion.net_id):
			var from: Array = a[1][champion.net_id]
			champion.pose(from, b[1].get(champion.net_id, from), part)
	_place_minions(a[2], b[2], part)


func _place_minions(now: PackedFloat32Array, then: PackedFloat32Array, part: float) -> void:
	var next: Dictionary = {}
	for i: int in range(0, then.size(), MARKS):
		next[int(then[i])] = i
	var here: Dictionary = {}
	for i: int in range(0, now.size(), MARKS):
		var id: int = int(now[i])
		here[id] = true
		var extra: Extra = _herd.get(id)
		if extra == null:
			extra = Extra.new(int(now[i + 5]), int(now[i + 6]))
			_herd[id] = extra
			add_child(extra)
		var from := Vector3(now[i + 1], 0.0, now[i + 2])
		var to: Vector3 = from
		extra.rotation.y = now[i + 3]
		if next.has(id):
			var j: int = next[id]
			to = Vector3(then[j + 1], 0.0, then[j + 2])
			extra.rotation.y = lerp_angle(now[i + 3], then[j + 3], part)
		extra.position = from.lerp(to, part)
		extra.model.walking = from.distance_squared_to(to) > 0.0009
		if extra.swings >= 0 and extra.swings != int(now[i + 4]):
			extra.model.trigger_attack()
		extra.swings = int(now[i + 4])
	for id: int in _herd.keys():
		if not here.has(id):
			(_herd[id] as Extra).fall()
			_herd.erase(id)


## The copy of a shot or an effect that plays in the film now.
func ghost(id: int) -> Node:
	var found: Variant = _ghosts.get(id)
	return found as Node if is_instance_valid(found) else null


func _again(method: StringName, arguments: Array) -> void:
	match method:
		&"_spawn_projectile", &"_spawn_effect":
			var data: Dictionary = (arguments[0] as Dictionary).duplicate()
			var target: int = int(data.get("homing", -1))
			if _herd.has(target):
				data["aim"] = (_herd[target] as Extra).position + Vector3(0.0, 0.7, 0.0)
			elif target >= 0 and _game.get_entity(target) == null:
				return
			data["ghost"] = true
			var ghost: Node = _game.call(method, data)
			ghost.name = "Ghost%d" % int(data["id"])
			add_child(ghost)
			_ghosts[int(data["id"])] = ghost
		&"gone":
			var ghost: Variant = _ghosts.get(int(arguments[0]))
			if is_instance_valid(ghost):
				(ghost as Node).queue_free()
		&"say":
			_game.spoken.emit(arguments[0])
		&"kill":
			var victim := _game.get_entity(int(arguments[1])) as Champion
			if int(arguments[0]) == int(clip["star"]) and victim != null:
				_game.camera_rig.punch(0.07)
				struck.emit(victim)
		_:
			_game.callv(method, arguments)


## At its end, or because somebody has seen enough. Everything stands again where it stood.
func stop() -> void:
	if not playing:
		return
	Engine.time_scale = _speed
	for child: Node in get_children():
		child.queue_free()
	_ghosts.clear()
	_herd.clear()
	for entity: Variant in _hidden:
		if is_instance_valid(entity):
			(entity as Entity).visible = true
	for who: Variant in _before:
		if is_instance_valid(who):
			var champion := who as Champion
			champion.be_puppet(false)
			champion.pose(_before[who], _before[who], 0.0)
			champion.finish(champion.team == _game.winner_team)
	playing = false
	_game.camera_rig.end_film()
	_game.camera_rig.watch(Arena.nexus_position(GameConst.enemy_team(_game.winner_team)))
	rolling.emit(false)
	finished.emit()
