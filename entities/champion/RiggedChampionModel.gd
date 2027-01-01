class_name RiggedChampionModel
extends ChampionModel
## Skinned champion made in Blender (tools/blender/build_champions.py).
## Picks an animation from the replicated entity state, so it looks the same on every client.

## Attack clips land their hit at this fraction of the clip.
const CONTACT: float = 0.4
const RUN_REFERENCE_SPEED: float = 4.8

static var _paces: Dictionary[String, float] = {}  ## How fast the planted foot of a run moves back, by model (metres per second).

## File name (without extension) in assets/models.
@export var model_file: String = ""
@export var has_aria: bool = false  ## A black rabbit lives at its side.
@export var wears_looks_of: String = ""  ## The hero whose looks (SkinDB) it wears, if it is not one itself.

var pet_away: float = 0.0  ## For so long the animal that belongs to the hero is somewhere else (Aria).
var look: int = 0  ## Which colours it wears (SkinDB). Set it before the model enters the tree.

var anim: AnimationPlayer
var _entity: Entity
var _busy_left: float = 0.0
var _busy_locks_run: float = 0.0
var _second_swing: bool = false
var _contact_left: float = -1.0
var _freeze_left: float = 0.0
var _ease_left: float = -1.0   # Until an ultimate connects; its follow-through then plays at its own pace.
var _ease_scale: float = 1.0
var _step_left: float = 0.0
var _left_foot: bool = false
var _pace: float = 0.0        # Zero: a model whose feet have no joint of their own.
var _feet: Array[int] = []
var _skeleton: Skeleton3D
var _run_phase: float = 0.0
var _yaw: float = 0.0
var _speed: float = 0.0
var _lean: Vector2 = Vector2.ZERO
var _lean_speed: Vector2 = Vector2.ZERO
var _own_run: String = ""     # A run of its own while a buff lasts (circling arms).
var _own_run_left: float = 0.0
var _cloths: Array[SpringBoneSimulator3D] = []
var _settle_frames: int = 0
var _last_place: Vector3 = Vector3.INF


func _ready() -> void:
	var scene: Node3D = (load("res://assets/models/%s.glb" % model_file) as PackedScene).instantiate() as Node3D
	add_child(scene)
	ModelLib.apply_character_materials(scene)
	ModelLib.apply_own_painting(scene, model_file.trim_prefix("champ_"))
	SkinDB.dress(scene, wears_looks_of if wears_looks_of != "" else model_file.trim_prefix("champ_"), look)
	anim = scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	anim.playback_default_blend_time = 0.14
	var node: Node = get_parent()
	while node != null and not (node is Entity):
		node = node.get_parent()
	_entity = node as Entity
	_yaw = (get_parent() as Node3D).global_rotation.y if get_parent() is Node3D else 0.0
	_add_cloth(scene)
	_measure_pace(scene)
	if has_aria and not Fx.is_headless():
		Aria.live_with(self)
	anim.play("idle")
	anim.seek(randf() * 2.0)


## Capes and skirts swing by themselves on top of the animation.
func _add_cloth(scene: Node3D) -> void:
	if Fx.is_headless():
		return
	for node: Node in scene.find_children("*", "Skeleton3D", true, false):
		var skeleton := node as Skeleton3D
		if skeleton.find_bone("cape1") < 0 or skeleton.find_bone("cape2") < 0:
			continue
		var cloth := SpringBoneSimulator3D.new()
		skeleton.add_child(cloth)
		cloth.setting_count = 1
		cloth.set_root_bone_name(0, "cape1")
		cloth.set_end_bone_name(0, "cape4" if skeleton.find_bone("cape4") >= 0 else "cape2")
		cloth.set_extend_end_bone(0, true)
		cloth.set_end_bone_length(0, 0.5)
		cloth.set_stiffness(0, 2.6)
		cloth.set_drag(0, 0.5)
		cloth.set_gravity(0, 1.6)
		_cloths.append(cloth)


## The run is played just as fast as the ground passes under the planted foot, so that nobody skates.
func _measure_pace(scene: Node3D) -> void:
	_skeleton = scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_feet = [_skeleton.find_bone("foot_r"), _skeleton.find_bone("foot_l")]
	if _feet[0] < 0 or Fx.is_headless():
		return
	if not _paces.has(model_file):
		var run: Animation = anim.get_animation("run")
		var speeds: Array[float] = []
		var last: float = 0.0
		anim.play("run", 0.0)
		for i: int in range(9):  # The right foot carries the body from the start of the clip on.
			anim.seek(run.length * (0.05 + 0.025 * i), true)
			var ball: Vector3 = _skeleton.global_transform * (_skeleton.get_bone_global_pose(_feet[0]) * Vector3(0.0, _toe(), 0.0))
			var place: float = (global_transform.affine_inverse() * ball).z
			if i > 0:
				speeds.append(absf(place - last) / (run.length * 0.025))
			last = place
		speeds.sort()
		_paces[model_file] = speeds[speeds.size() / 2]
		anim.stop()
	_pace = _paces[model_file]


## From the ankle to the ball of the foot, along the bone.
func _toe() -> float:
	return 0.17


## Cloth forgets a fall or a teleport instead of wrapping itself around the front of the body.
func _settle_cloth() -> void:
	if _last_place != Vector3.INF and global_position.distance_to(_last_place) > 3.0:
		_settle_frames = 2
	_last_place = global_position
	if _settle_frames > 0:
		_settle_frames -= 1
		for cloth: SpringBoneSimulator3D in _cloths:
			cloth.reset()


## The body turns a moment after the feet, leans into turns and rocks when it starts or stops.
func _move_body(delta: float, speed: float) -> void:
	var step: float = minf(delta, 0.033)
	var facing: float = (get_parent() as Node3D).global_rotation.y
	# A dance is for the audience: turn to the camera.
	var dancing: bool = _busy_left > 0.0 and anim.current_animation == "dance"
	var audience: float = PI - (deg_to_rad(Game.current.camera_rig.yaw_degrees) if Game.current and Game.current.camera_rig else 0.0)
	var turn: float = wrapf((audience if dancing else facing) - _yaw, -PI, PI)
	_yaw = wrapf(_yaw + turn * (1.0 - exp(-step * 14.0)), -PI, PI)
	rotation.y = wrapf(_yaw - facing, -PI, PI)
	var push: float = clampf(speed - _speed, -6.0, 6.0)
	_speed = lerpf(_speed, speed, 1.0 - exp(-step * 9.0))
	var goal := Vector2(-0.06 * minf(speed / 5.0, 2.5) - push * 0.035, clampf(turn * 0.4, -0.3, 0.3) * minf(speed / 4.0, 1.0))
	_lean_speed += ((goal - _lean) * 170.0 - _lean_speed * 17.0) * step
	_lean += _lean_speed * step
	rotation.x = _lean.x
	rotation.z = _lean.y


func has_death_animation() -> bool:
	return true


## `duration` is the wind-up: the swing connects exactly when the damage lands.
func trigger_attack(ranged: bool = false, duration: float = 0.26) -> void:
	_second_swing = not _second_swing
	var champion := _entity as Champion
	if champion and (champion.is_charged() or champion.status_flags & GameConst.FLAG_EMPOWERED):
		_second_swing = false  # The ram, or the heavy blow.
	var windup: float = clampf(duration, 0.1, 0.6)
	_strike("attack" if _second_swing else "attack2", windup, windup)
	if not ranged:
		_contact_left = windup


## Each kind of ability has its own move: a lunging strike for dashes, the weapon swing or shot for
## projectiles and beams, a blow around the champion for physical bursts, raised arms for the rest.
func trigger_ability(ability: AbilityData) -> void:
	if ability is StrikeAbility:
		return  # The blow that follows at once is the move.
	var area := ability as AreaAbility
	var beam := ability as BeamAbility
	var own: String = String(ability.id)
	var has_own: bool = anim != null and anim.has_animation(own)
	if anim != null and anim.has_animation("run_" + own):
		_own_run = "run_" + own
		_own_run_left = 0.0
		for effect: StatusEffectData in ability.self_effects:
			_own_run_left = maxf(_own_run_left, effect.duration)
	if ability.is_ultimate and anim != null and anim.has_animation("ult"):
		var windup: float = clampf(ability.cast_time + (beam.charge_time if beam != null else 0.0), 0.18, 0.9)
		_strike("ult", windup, maxf(windup, 0.32))
		_ease_left = windup
		_ease_scale = 1.1 * windup / (CONTACT * anim.get_animation("ult").length)
	elif ability is DashAbility:
		_strike(own if has_own else "attack2", clampf(ability.cast_time, 0.2, 0.6), 0.5)
	elif ability is ProjectileAbility or beam != null:
		var windup: float = ability.cast_time + (beam.charge_time if beam != null else 0.0)
		_strike(own if has_own else "attack", clampf(windup, 0.12, 0.9), clampf(windup, 0.12, 0.9))
	elif area != null and area.center == AreaAbility.Center.SELF and area.damage_type == GameConst.DamageType.PHYSICAL:
		_strike("attack2", clampf(ability.cast_time, 0.16, 0.6), 0.3)
	else:
		_reset_swing()
		if anim:
			anim.stop(true)
			anim.play(own if has_own else "cast", 0.06, 1.35)
			_busy_left = 0.70 if has_own else 0.52
			_busy_locks_run = 0.0 if _own_run_left > 0.0 else maxf(0.24, ability.cast_time)


## Plays a weapon clip so that it connects after `windup`; running cannot interrupt it for `lock` seconds.
func _strike(clip: String, windup: float, lock: float) -> void:
	_reset_swing()
	if anim == null:
		return
	var length: float = anim.get_animation(clip).length
	var speed: float = CONTACT * length / windup
	anim.stop(true)
	anim.play(clip, 0.06, speed)
	_busy_left = 0.92 * length / speed
	_busy_locks_run = lock


## The champion's own victory dance, until it moves or acts again.
func dance(seconds: float = INF, firmly: bool = false) -> void:
	_reset_swing()
	if anim == null or not anim.has_animation("dance"):
		return
	anim.play("dance", 0.25)
	_busy_left = seconds
	_busy_locks_run = seconds if firmly else 0.0


## Forgets a swing in progress, so its pause on contact cannot leak into the next animation.
func _reset_swing() -> void:
	_contact_left = -1.0
	_freeze_left = 0.0
	_ease_left = -1.0
	if anim:
		anim.speed_scale = 1.0


func _process(delta: float) -> void:
	if anim == null:
		return
	_settle_cloth()
	if _entity != null and _entity.dead:
		if anim.current_animation != "death" and anim.assigned_animation != "death":
			_reset_swing()
			anim.play("death", 0.08, 1.1)
		return
	if anim.assigned_animation == "death":
		anim.stop()
		_busy_left = 0.0
		_settle_frames = 3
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
	if _ease_left > 0.0:
		_ease_left -= delta
		if _ease_left <= 0.0:
			anim.speed_scale = _ease_scale
			_busy_left = anim.current_animation_length * (0.94 - CONTACT)
	_busy_left -= delta
	_busy_locks_run -= delta
	_own_run_left -= delta
	var speed: float = 0.0
	if _entity != null:
		speed = Vector2(_entity.net_velocity.x, _entity.net_velocity.z).length()
	if _entity != null:
		_move_body(delta, speed)
	var running: bool = speed > 0.6
	_step_left -= delta * speed
	if running and _touches_ground() and Game.current:
		if is_visible_in_tree():  # An enemy who hides in the grass is not given away by footprints or by the sound of steps.
			var place: Vector3 = global_position + global_basis.x * (0.2 if _left_foot else -0.2)
			if _pace > 0.0:
				var foot: Vector3 = _skeleton.global_transform * _skeleton.get_bone_global_pose(_feet[1 if _left_foot else 0]).origin
				place = Vector3(foot.x, global_position.y, foot.z)
			Fx.snow_puff(Game.current.local_fx_root(), place + Vector3(0.0, 0.12, 0.0), 3, 0.7, 0.38)
			Fx.footprint(Game.current.local_fx_root(), place, _yaw)
			Sfx.play_at("step", global_position, -16.0 if _entity == Game.current.local_champion else -22.0)
	if _busy_left > 0.0 and not (running and _busy_locks_run <= 0.0):
		return
	_busy_left = 0.0
	if running:
		# Longer legs take longer steps.
		var pace: float = _pace * global_basis.get_scale().y if _pace > 0.0 else RUN_REFERENCE_SPEED * lerpf(1.0, _entity.build, 0.75)
		_loop(_own_run if _own_run_left > 0.0 else "run", clampf(speed / pace, 0.6, 2.2))
	else:
		_loop("idle", 1.0)


## Whether a foot comes down now. In the clip the right one lands at the start and the left one in the middle.
func _touches_ground() -> bool:
	if _pace <= 0.0 or anim.current_animation != "run":
		if _step_left > 0.0:
			return false
		_step_left = 1.7 * _entity.build
		_left_foot = not _left_foot
		return true
	var phase: float = anim.current_animation_position / anim.current_animation_length
	var left: bool = phase >= 0.5
	var landed: bool = left != (_run_phase >= 0.5)
	_run_phase = phase
	_left_foot = left
	_step_left = 0.5 * _pace * anim.current_animation_length * _entity.build
	return landed


func _loop(clip: String, speed: float) -> void:
	if anim.current_animation != clip:
		anim.play(clip)
	anim.speed_scale = speed if clip.begins_with("run") else 1.0
