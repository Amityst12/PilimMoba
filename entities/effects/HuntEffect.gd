class_name HuntEffect
extends Node3D
## The part of the bridge in which Aria hunts by herself (HuntAbility). The host decides whom she jumps at and when it is over;
## every screen hears of it (Game.tell_effect) and shows her.

const POUNCE: float = 0.24  ## From her jump to her bite.

var net_id: int = 0
var style: String = ""
var radius: float = 8.0
var lasts: float = 8.0
var every: float = 0.9
var caster_id: int = -1
var team: int = GameConst.TEAM_NONE
var tint: Color = Color.WHITE
var ghost: bool = false  ## Part of a replay: only to look at.
var over: bool = false

## Server: func(prey: Entity) -> void
var on_bite: Callable

var _elapsed: float = 0.0
var _next: float = 0.35
var _bites_at: float = INF
var _prey_id: int = -1
var _spot: Vector3      # Where she is, for the rules.
var _look: HuntLook     # What this screen shows of it.


func setup(data: Dictionary) -> void:
	ghost = bool(data.get("ghost", false))
	net_id = int(data.get("id", 0))
	style = String(data.get("style", ""))
	position = data.get("pos", Vector3.ZERO)
	radius = float(data.get("radius", 8.0))
	lasts = float(data.get("lasts", 8.0))
	every = float(data.get("every", 0.9))
	caster_id = int(data.get("who", -1))
	team = int(data.get("team", 0))
	tint = data.get("color", Color.WHITE)
	_spot = position


func _ready() -> void:
	if not Fx.is_headless() and Game.current:
		_look = HuntLook.new(self)
		add_child(_look)


func caster() -> Champion:
	return Game.current.get_entity(caster_id) as Champion if Game.current else null


func elapsed() -> float:
	return _elapsed


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if over:
		return
	if ghost or not multiplayer.is_server():
		if _elapsed > lasts + 1.5:
			hear(&"over", 0)  # The host is gone, or the film was cut before the end.
		return
	var hero: Champion = caster()
	if hero == null or hero.dead or _elapsed >= lasts or not Game.current.is_playing() or not covers(hero):
		finish()
		return
	if _elapsed >= _bites_at:
		_bites_at = INF
		_bite()
	if _elapsed >= _next:
		var prey: Entity = _choose(hero)
		if prey == null:
			return
		_next = _elapsed + every
		_bites_at = _elapsed + POUNCE
		_prey_id = prey.net_id
		Game.current.tell_effect(self, &"pounce", prey.net_id)


func covers(entity: Entity) -> bool:
	return entity.planar_distance_to_point(global_position) <= radius + entity.radius


## Whom she jumps at: whoever her hero is shooting at, else the closest hero, else the closest minion.
func _choose(hero: Champion) -> Entity:
	var game: Game = Game.current
	var wanted: Entity = game.get_entity(hero.order_target_id) if hero.order_target_id >= 0 else null
	if wanted != null and not wanted.is_structure() and wanted.is_targetable_by(team) and covers(wanted):
		return wanted
	var chosen: Entity = null
	for enemy: Entity in game.find_enemies_in_radius(team, global_position, radius):
		if not enemy.is_targetable_by(team):
			continue
		if chosen == null or (enemy is Champion and not chosen is Champion) or ((enemy is Champion) == (chosen is Champion) \
				and enemy.planar_distance_to_point(_spot) < chosen.planar_distance_to_point(_spot)):
			chosen = enemy
	return chosen


func _bite() -> void:
	var prey: Entity = Game.current.get_entity(_prey_id)
	if prey == null or not prey.can_be_hit_by(team):
		return
	_spot = prey.flat_position()
	if on_bite.is_valid():
		on_bite.call(prey)


## Server: the hunt is over, whatever the reason.
func finish() -> void:
	if over:
		return
	over = true
	Game.current.tell_effect(self, &"over")
	get_tree().create_timer(0.8, false).timeout.connect(queue_free)


## Every screen: what the host has decided.
func hear(what: StringName, value: int) -> void:
	match what:
		&"pounce":
			if _look:
				_look.pounce(value)
		&"over":
			over = true
			if _look:
				_look.fade()
			if ghost:
				get_tree().create_timer(0.8).timeout.connect(queue_free)
