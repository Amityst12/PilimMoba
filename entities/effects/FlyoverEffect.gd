class_name FlyoverEffect
extends Node3D
## The Great Aria over the bridge (FlyoverAbility). Her way and the places and times of the balls come with the spawn data, so
## every screen moves her by itself. The host alone finds out whom she touches and which ball bursts, and tells the others.

const SPARED: float = 0.6  ## Whoever a ball has hurt does not set off the next one for so long.

var net_id: int = 0
var style: String = ""
var direction: Vector3 = Vector3.FORWARD
var length: float = 30.0
var speed: float = 16.0
var delay: float = 0.3
var body: float = 2.2
var ways: int = 1
var balls: PackedVector3Array = PackedVector3Array()
var times: PackedFloat32Array = PackedFloat32Array()
var ball: float = 0.8
var lasts: float = 6.0
var arms: float = 0.55
var caster_id: int = -1
var team: int = GameConst.TEAM_NONE
var tint: Color = Color.WHITE
var ghost: bool = false  ## Part of a replay: only to look at.

## Server: func(enemy: Entity) -> void
var on_touch: Callable
## Server: func(at: Vector3) -> Array[Entity]: hurts everybody close and says whom.
var on_burst: Callable

var _elapsed: float = 0.0
var _burst: Dictionary = {}    # Index of a ball that is gone.
var _touched: Dictionary = {}  # [way, net_id]
var _spared: Dictionary = {}   # net_id -> until when
var _done: bool = false
var _look: FlyoverLook


func setup(data: Dictionary) -> void:
	ghost = bool(data.get("ghost", false))
	net_id = int(data.get("id", 0))
	style = String(data.get("style", ""))
	position = data.get("pos", Vector3.ZERO)
	direction = (data.get("dir", Vector3.FORWARD) as Vector3).normalized()
	length = float(data.get("length", 30.0))
	speed = float(data.get("speed", 16.0))
	delay = float(data.get("delay", 0.3))
	body = float(data.get("body", 2.2))
	ways = maxi(1, int(data.get("ways", 1)))
	balls = data.get("balls", PackedVector3Array())
	times = data.get("times", PackedFloat32Array())
	ball = float(data.get("ball", 0.8))
	lasts = float(data.get("lasts", 6.0))
	arms = float(data.get("arms", 0.55))
	caster_id = int(data.get("who", -1))
	team = int(data.get("team", 0))
	tint = data.get("color", Color.WHITE)


func _ready() -> void:
	if not Fx.is_headless() and Game.current:
		_look = FlyoverLook.new(self)
		add_child(_look)


func elapsed() -> float:
	return _elapsed


func flight_ends() -> float:
	return delay + length * float(ways) / speed


func ends() -> float:
	return maxf(flight_ends(), (times[-1] + lasts) if not times.is_empty() else 0.0)


## Which way she is on: 0 there, 1 back, and so on.
func way_at(time: float) -> int:
	return clampi(int((time - delay) * speed / length), 0, ways - 1)


func place_at(time: float) -> Vector3:
	var gone: float = clampf((time - delay) * speed, 0.0, length * float(ways))
	var way: int = way_at(time)
	var along: float = gone - length * float(way)
	return position + direction * (along if way % 2 == 0 else length - along)


func has_burst(index: int) -> bool:
	return _burst.has(index)


func _physics_process(delta: float) -> void:
	var before: float = _elapsed
	_elapsed += delta
	if multiplayer.is_server() and not ghost and Game.current and Game.current.is_playing():
		if _elapsed >= delay and before <= flight_ends():
			_touch(before)
		_feel()
	if _elapsed >= ends() + 0.6 and not _done:
		_done = true
		if multiplayer.is_server() or ghost:
			queue_free()
		elif _look:
			_look.visible = false


func _touch(before: float) -> void:
	var way: int = way_at(_elapsed)
	for enemy: Entity in Game.current.find_enemies_on_segment(team, place_at(maxf(before, delay)), place_at(_elapsed), body):
		var key: Array = [way, enemy.net_id]
		if not _touched.has(key):
			_touched[key] = true
			_spared[enemy.net_id] = _elapsed + SPARED
			if on_touch.is_valid():
				on_touch.call(enemy)


## Has an enemy hero stepped on a ball?
func _feel() -> void:
	for i: int in range(balls.size()):
		if _burst.has(i) or _elapsed < times[i] + arms or _elapsed > times[i] + lasts:
			continue
		for champion: Champion in Game.current.champions:
			if champion.team != team and champion.can_be_hit_by(team) and _elapsed >= float(_spared.get(champion.net_id, 0.0)) \
					and champion.planar_distance_to_point(balls[i]) <= ball + champion.radius:
				Game.current.tell_effect(self, &"burst", i)
				if on_burst.is_valid():
					for enemy: Entity in on_burst.call(balls[i]):
						_spared[enemy.net_id] = _elapsed + SPARED
				break


## Every screen: what the host has decided.
func hear(what: StringName, value: int) -> void:
	if what == &"burst" and not _burst.has(value):
		_burst[value] = true
		if _look:
			_look.burst(value)
