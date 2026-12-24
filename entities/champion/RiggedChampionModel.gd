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
	_second_swing = not _second_swing
	var windup: float = clampf(duration, 0.1, 0.6)
	_strike("attack" if _second_swing else "attack2", windup, windup)
	if not ranged:
		_contact_left = windup


## Each kind of ability has its own move: a lunging strike for dashes, the weapon swing or shot for
## projectiles and beams, a blow around the champion for physical bursts, raised arms for the rest.
func trigger_ability(ability: AbilityData) -> void:
	var area := ability as AreaAbility
	var beam := ability as BeamAbility
	if ability is DashAbility:
		_strike("attack2", clampf(ability.cast_time, 0.2, 0.6), 0.5)
	elif ability is ProjectileAbility or beam != null:
		var windup: float = ability.cast_time + (beam.charge_time if beam != null else 0.0)
		_strike("attack", clampf(windup, 0.12, 0.9), clampf(windup, 0.12, 0.9))
	elif area != null and area.center == AreaAbility.Center.SELF and area.damage_type == GameConst.DamageType.PHYSICAL:
		_strike("attack2", clampf(ability.cast_time, 0.16, 0.6), 0.3)
	else:
		_reset_swing()
		if anim:
			anim.stop(true)
			anim.play("cast", 0.06, 1.35)
			_busy_left = 0.52
			_busy_locks_run = maxf(0.24, ability.cast_time)


## Plays a weapon clip so that it connects after `windup`; running cannot interrupt it for `lock` seconds.
func _strike(clip: String, windup: float, lock: float) -> void:
	_reset_swing()
	if anim == null:
		return
	var speed: float = CONTACT / windup
	anim.stop(true)
	anim.play(clip, 0.06, speed)
	_busy_left = 0.92 / speed
	_busy_locks_run = lock


## Forgets a swing in progress, so its pause on contact cannot leak into the next animation.
func _reset_swing() -> void:
	_contact_left = -1.0
	_freeze_left = 0.0
	if anim:
		anim.speed_scale = 1.0


func _process(delta: float) -> void:
	if anim == null:
		return
	if _entity != null and _entity.dead:
		if anim.current_animation != "death" and anim.assigned_animation != "death":
			_reset_swing()
			anim.play("death", 0.08, 1.1)
		return
	if anim.assigned_animation == "death":
		anim.stop()
		_busy_left = 0.0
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
