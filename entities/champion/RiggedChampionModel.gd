class_name RiggedChampionModel
extends ChampionModel
## Skinned champion made in Blender (tools/blender/build_champions.py).
## Picks an animation from the replicated entity state, so it looks the same on every client.

## Attack clips land their hit at this fraction of the clip.
const CONTACT: float = 0.4
const RUN_REFERENCE_SPEED: float = 4.8

## File name (without extension) in assets/models.
@export var model_file: String = ""

var anim: AnimationPlayer
var _entity: Entity
var _was_casting: bool = false
var _busy_left: float = 0.0
var _busy_locks_run: float = 0.0
var _second_swing: bool = false
var _contact_left: float = -1.0
var _freeze_left: float = 0.0
var _step_left: float = 0.0


func _ready() -> void:
	var scene: Node3D = (load("res://assets/models/%s.glb" % model_file) as PackedScene).instantiate() as Node3D
	add_child(scene)
	ModelLib.apply_character_materials(scene)
	anim = scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	anim.playback_default_blend_time = 0.14
	var node: Node = get_parent()
	while node != null and not (node is Entity):
		node = node.get_parent()
	_entity = node as Entity
	anim.play("idle")
	anim.seek(randf() * 2.0)


func has_death_animation() -> bool:
	return true


## `duration` is the wind-up: the swing connects exactly when the damage lands.
func trigger_attack(ranged: bool = false, duration: float = 0.26) -> void:
	if anim == null:
		return
	var windup: float = clampf(duration, 0.1, 0.6)
	_second_swing = not _second_swing
	var speed: float = CONTACT / windup
	anim.stop(true)
	anim.play("attack" if _second_swing else "attack2", 0.06, speed)
	anim.speed_scale = 1.0
	_busy_left = 0.92 / speed
	_busy_locks_run = windup
	_contact_left = -1.0 if ranged else windup


func trigger_cast() -> void:
	if anim == null:
		return
	anim.stop(true)
	anim.play("cast", 0.06, 1.35)
	anim.speed_scale = 1.0
	_busy_left = 0.52
	_busy_locks_run = 0.24


func _process(delta: float) -> void:
	if anim == null:
		return
	if _entity != null and _entity.dead:
		if anim.current_animation != "death" and anim.assigned_animation != "death":
			anim.play("death", 0.08, 1.1)
		return
	if anim.assigned_animation == "death":
		anim.stop()
		_busy_left = 0.0
	var casting: bool = _entity != null and (_entity.status_flags & GameConst.FLAG_CASTING) != 0
	if casting and not _was_casting:
		trigger_cast()
	_was_casting = casting
	# A melee swing sticks for a few frames when it connects, which gives the blow its weight.
	if _contact_left > 0.0:
		_contact_left -= delta
		if _contact_left <= 0.0:
			_freeze_left = 0.055
			anim.speed_scale = 0.04
	elif _freeze_left > 0.0:
		_freeze_left -= delta
		_busy_left += delta
		if _freeze_left <= 0.0:
			anim.speed_scale = 1.0
	_busy_left -= delta
	_busy_locks_run -= delta
	var speed: float = 0.0
	if _entity != null:
		speed = Vector2(_entity.net_velocity.x, _entity.net_velocity.z).length()
	var running: bool = speed > 0.6
	_step_left -= delta * speed
	if running and _step_left <= 0.0 and Game.current:
		_step_left = 1.7
		Fx.snow_puff(Game.current.local_fx_root(), global_position + Vector3(0.0, 0.12, 0.0), 3, 0.7, 0.38)
	if _busy_left > 0.0 and not (running and _busy_locks_run <= 0.0):
		return
	_busy_left = 0.0
	if running:
		_loop("run", clampf(speed / RUN_REFERENCE_SPEED, 0.7, 1.9))
	else:
		_loop("idle", 1.0)


func _loop(clip: String, speed: float) -> void:
	if anim.current_animation != clip:
		anim.play(clip)
	anim.speed_scale = speed if clip == "run" else 1.0
