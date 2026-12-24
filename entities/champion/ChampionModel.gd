class_name ChampionModel
extends Node3D
## Procedural animation for primitive champion models: idle breathing, walk bounce,
## orbiting accessories, and dynamic auto-attack strikes.

@export var bob_height: float = 0.07
@export var walk_frequency: float = 11.0
@export var orbit_speed: float = 2.2

var _time: float = randf() * 10.0
var _orbit: Node3D
var _attack_timer: float = 0.0
var _attack_duration: float = 0.25
var _is_ranged: bool = false
var _attack_flip: float = 1.0

# Cached weapon & limb parts for procedural melee animations
var _broadsword: Node3D
var _fist_l: Node3D
var _fist_r: Node3D
var _pauldron_l: Node3D
var _pauldron_r: Node3D
var _shield: Node3D
var _mace_handle: Node3D
var _mace_head: Node3D
var _blade_l: Node3D
var _blade_r: Node3D
var _glow_l: Node3D
var _glow_r: Node3D
var _pet_l: Node3D
var _pet_r: Node3D

var _base_transforms: Dictionary = {}


func _ready() -> void:
	_cache_nodes()


func _cache_nodes() -> void:
	_orbit = get_node_or_null("Orbit") as Node3D
	_broadsword = get_node_or_null("Broadsword") as Node3D
	_fist_l = get_node_or_null("FistL") as Node3D
	_fist_r = get_node_or_null("FistR") as Node3D
	_pauldron_l = get_node_or_null("PauldronL") as Node3D
	_pauldron_r = get_node_or_null("PauldronR") as Node3D
	_shield = get_node_or_null("MirrorShieldBorder") as Node3D
	if _shield == null:
		_shield = get_node_or_null("Shield") as Node3D
	_mace_handle = get_node_or_null("MaceHandle") as Node3D
	_mace_head = get_node_or_null("MaceHead") as Node3D
	_blade_l = get_node_or_null("BladeL") as Node3D
	_blade_r = get_node_or_null("BladeR") as Node3D
	_glow_l = get_node_or_null("GlowL") as Node3D
	_glow_r = get_node_or_null("GlowR") as Node3D
	_pet_l = get_node_or_null("PetCompanionLeft") as Node3D
	_pet_r = get_node_or_null("PetCompanionRight") as Node3D

	var tracked: Array[Node3D] = [
		_broadsword, _fist_l, _fist_r, _pauldron_l, _pauldron_r,
		_shield, _mace_handle, _mace_head, _blade_l, _blade_r,
		_glow_l, _glow_r, _pet_l, _pet_r
	]
	for n: Node3D in tracked:
		if n != null:
			_base_transforms[n] = n.transform


func trigger_attack(is_ranged: bool = false, duration: float = 0.26) -> void:
	if _base_transforms.is_empty():
		_cache_nodes()
	_is_ranged = is_ranged
	_attack_duration = clampf(duration, 0.15, 0.45)
	_attack_timer = _attack_duration
	_attack_flip = -_attack_flip


func _process(delta: float) -> void:
	var entity := get_parent().get_parent() as Entity
	var moving: bool = entity != null and entity.net_velocity.length_squared() > 0.6
	_time += delta

	# Base locomotion (bobbing & pitch)
	var base_y: float
	var base_rot_x: float
	if moving:
		base_y = absf(sin(_time * walk_frequency)) * bob_height
		base_rot_x = -0.06
	else:
		base_y = sin(_time * 2.0) * 0.015
		base_rot_x = 0.0

	# Auto-attack procedural strike animation
	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)
		var progress: float = 1.0 - (_attack_timer / _attack_duration)
		var strike: float = sin(progress * PI)

		if _is_ranged:
			# Ranged recoil and projectile release snap
			position.z = -strike * 0.22
			position.y = base_y + strike * 0.04
			rotation.x = base_rot_x - strike * 0.2
			rotation.y = lerpf(rotation.y, 0.0, delta * 12.0)
			scale = Vector3(1.0 + strike * 0.12, 1.0 - strike * 0.06, 1.0 + strike * 0.08)
		else:
			# Melee lunge, forward tilt, and alternating swing
			position.z = -strike * 0.42
			position.y = base_y + strike * 0.08
			rotation.x = base_rot_x - strike * 0.38
			rotation.y = strike * 0.28 * _attack_flip
			scale = Vector3(1.0 + strike * 0.14, 1.0 - strike * 0.08, 1.0 + strike * 0.25)
			_animate_melee_attack(progress, strike, delta)
	else:
		position.y = base_y
		position.z = lerpf(position.z, 0.0, delta * 12.0)
		rotation.x = lerpf(rotation.x, base_rot_x, delta * 8.0)
		rotation.y = lerpf(rotation.y, 0.0, delta * 12.0)
		scale = scale.lerp(Vector3.ONE, delta * 12.0)
		_reset_parts(delta)

	if _orbit:
		_orbit.rotation.y += orbit_speed * delta


func _animate_melee_attack(progress: float, strike: float, delta: float) -> void:
	# Calculate windup anticipation (0.0 -> 0.32) and explosive release snap (0.32 -> 0.72)
	var windup: float = 0.0
	var release: float = 0.0
	if progress < 0.32:
		windup = sin((progress / 0.32) * (PI * 0.5))
	elif progress < 0.72:
		var p: float = (progress - 0.32) / 0.4
		windup = 1.0 - p
		release = sin(p * PI)

	# 1. Erez (Greatsword & Pet Pack Cleave)
	if _broadsword and _base_transforms.has(_broadsword):
		var base_xf: Transform3D = _base_transforms[_broadsword]
		var sword_xf := base_xf
		var forward_lunge: float = release * 0.85
		var downward_cut: float = release * 0.55
		var back_pull: float = windup * 0.35

		sword_xf.origin.z = base_xf.origin.z + back_pull - forward_lunge
		sword_xf.origin.y = base_xf.origin.y + windup * 0.3 - downward_cut
		sword_xf.origin.x = base_xf.origin.x + windup * 0.15 - release * 0.65 * _attack_flip

		sword_xf.basis = sword_xf.basis.rotated(Vector3.RIGHT, -windup * 0.75 + release * 1.5)
		sword_xf.basis = sword_xf.basis.rotated(Vector3.UP, release * -0.9 * _attack_flip)
		sword_xf.basis = sword_xf.basis.rotated(Vector3.FORWARD, release * 0.5 * _attack_flip)
		_broadsword.transform = _broadsword.transform.interpolate_with(sword_xf, clampf(delta * 22.0, 0.0, 1.0))

	if _pet_l and _base_transforms.has(_pet_l):
		var base_l: Transform3D = _base_transforms[_pet_l]
		var pet_l_xf := base_l
		pet_l_xf.origin.z = base_l.origin.z - release * 0.5
		pet_l_xf.origin.y = base_l.origin.y + release * 0.22
		pet_l_xf.basis = pet_l_xf.basis.rotated(Vector3.RIGHT, -release * 0.4)
		_pet_l.transform = _pet_l.transform.interpolate_with(pet_l_xf, clampf(delta * 18.0, 0.0, 1.0))

	if _pet_r and _base_transforms.has(_pet_r):
		var base_r: Transform3D = _base_transforms[_pet_r]
		var pet_r_xf := base_r
		pet_r_xf.origin.z = base_r.origin.z - release * 0.45
		pet_r_xf.origin.y = base_r.origin.y + release * 0.18
		pet_r_xf.basis = pet_r_xf.basis.rotated(Vector3.RIGHT, -release * 0.35)
		_pet_r.transform = _pet_r.transform.interpolate_with(pet_r_xf, clampf(delta * 18.0, 0.0, 1.0))

	# 2. Rogo (Heavy Smasher 1-2 Piston Punches)
	if _fist_l and _fist_r and _base_transforms.has(_fist_l) and _base_transforms.has(_fist_r):
		var active_fist: Node3D = _fist_r if _attack_flip > 0.0 else _fist_l
		var guard_fist: Node3D = _fist_l if _attack_flip > 0.0 else _fist_r
		var base_act: Transform3D = _base_transforms[active_fist]
		var base_grd: Transform3D = _base_transforms[guard_fist]

		var act_xf := base_act
		act_xf.origin.z = base_act.origin.z + windup * 0.25 - release * 0.95
		act_xf.origin.y = base_act.origin.y + windup * 0.1 + release * 0.1
		act_xf.basis = act_xf.basis.scaled(Vector3(1.0 + release * 0.25, 1.0 + release * 0.2, 1.0 + release * 0.4))
		active_fist.transform = active_fist.transform.interpolate_with(act_xf, clampf(delta * 24.0, 0.0, 1.0))

		var grd_xf := base_grd
		grd_xf.origin.z = base_grd.origin.z + strike * 0.12
		grd_xf.origin.y = base_grd.origin.y + strike * 0.15
		guard_fist.transform = guard_fist.transform.interpolate_with(grd_xf, clampf(delta * 16.0, 0.0, 1.0))

		if _pauldron_l and _pauldron_r and _base_transforms.has(_pauldron_l) and _base_transforms.has(_pauldron_r):
			var base_pl: Transform3D = _base_transforms[_pauldron_l]
			var base_pr: Transform3D = _base_transforms[_pauldron_r]
			var pl_xf := base_pl
			var pr_xf := base_pr
			var torque: float = release * 0.45 * _attack_flip
			pl_xf.origin.z = base_pl.origin.z - torque * 0.25
			pr_xf.origin.z = base_pr.origin.z + torque * 0.25
			_pauldron_l.transform = _pauldron_l.transform.interpolate_with(pl_xf, clampf(delta * 16.0, 0.0, 1.0))
			_pauldron_r.transform = _pauldron_r.transform.interpolate_with(pr_xf, clampf(delta * 16.0, 0.0, 1.0))

	# 3. Edgy & Lior (Mirror Tower Shield Battering Ram Bash)
	if _shield and not _mace_handle and _base_transforms.has(_shield):
		var base_s: Transform3D = _base_transforms[_shield]
		var s_xf := base_s
		s_xf.origin.z = base_s.origin.z + windup * 0.22 - release * 0.92
		s_xf.origin.x = base_s.origin.x - windup * 0.15 - release * 0.35
		s_xf.origin.y = base_s.origin.y + release * 0.1
		s_xf.basis = s_xf.basis.rotated(Vector3.UP, -windup * 0.3 + release * 0.4)
		s_xf.basis = s_xf.basis.rotated(Vector3.RIGHT, -release * 0.25)
		s_xf.basis = s_xf.basis.scaled(Vector3(1.0 + release * 0.2, 1.0 + release * 0.15, 1.0 + release * 0.25))
		_shield.transform = _shield.transform.interpolate_with(s_xf, clampf(delta * 22.0, 0.0, 1.0))

	# 4. Warden (Overhead Mace Smite & Shield Brace)
	if _mace_handle and _base_transforms.has(_mace_handle):
		var base_mh: Transform3D = _base_transforms[_mace_handle]
		var mh_xf := base_mh
		mh_xf.origin.z = base_mh.origin.z + windup * 0.3 - release * 0.8
		mh_xf.origin.y = base_mh.origin.y + windup * 0.45 - release * 0.35
		mh_xf.origin.x = base_mh.origin.x - release * 0.25
		mh_xf.basis = mh_xf.basis.rotated(Vector3.RIGHT, -windup * 1.3 + release * 1.6)
		_mace_handle.transform = _mace_handle.transform.interpolate_with(mh_xf, clampf(delta * 22.0, 0.0, 1.0))

		if _mace_head and _base_transforms.has(_mace_head):
			var base_hd: Transform3D = _base_transforms[_mace_head]
			var hd_xf := base_hd
			hd_xf.origin.z = base_hd.origin.z + windup * 0.3 - release * 0.8
			hd_xf.origin.y = base_hd.origin.y + windup * 0.45 - release * 0.35
			hd_xf.origin.x = base_hd.origin.x - release * 0.25
			hd_xf.basis = hd_xf.basis.rotated(Vector3.RIGHT, -windup * 1.3 + release * 1.6)
			_mace_head.transform = _mace_head.transform.interpolate_with(hd_xf, clampf(delta * 22.0, 0.0, 1.0))

	if _shield and _mace_handle and _base_transforms.has(_shield):
		var base_s: Transform3D = _base_transforms[_shield]
		var s_xf := base_s
		s_xf.origin.z = base_s.origin.z - release * 0.35
		s_xf.origin.x = base_s.origin.x + release * 0.15
		s_xf.basis = s_xf.basis.rotated(Vector3.UP, release * 0.3)
		_shield.transform = _shield.transform.interpolate_with(s_xf, clampf(delta * 18.0, 0.0, 1.0))

	# 5. Wraith (Dual Blades Twin Cross-Slash)
	if _blade_l and _blade_r and _base_transforms.has(_blade_l) and _base_transforms.has(_blade_r):
		var base_bl: Transform3D = _base_transforms[_blade_l]
		var base_br: Transform3D = _base_transforms[_blade_r]
		var bl_xf := base_bl
		var br_xf := base_br

		bl_xf.origin.z = base_bl.origin.z + windup * 0.2 - release * 0.75
		bl_xf.origin.x = base_bl.origin.x - windup * 0.25 + release * 0.45
		bl_xf.basis = bl_xf.basis.rotated(Vector3.FORWARD, -windup * 0.4 + release * 0.9)
		bl_xf.basis = bl_xf.basis.rotated(Vector3.UP, release * 0.6)
		_blade_l.transform = _blade_l.transform.interpolate_with(bl_xf, clampf(delta * 24.0, 0.0, 1.0))

		br_xf.origin.z = base_br.origin.z + windup * 0.2 - release * 0.75
		br_xf.origin.x = base_br.origin.x + windup * 0.25 - release * 0.45
		br_xf.basis = br_xf.basis.rotated(Vector3.FORWARD, windup * 0.4 - release * 0.9)
		br_xf.basis = br_xf.basis.rotated(Vector3.UP, -release * 0.6)
		_blade_r.transform = _blade_r.transform.interpolate_with(br_xf, clampf(delta * 24.0, 0.0, 1.0))

		if _glow_l and _glow_r:
			_glow_l.transform = _blade_l.transform
			_glow_r.transform = _blade_r.transform


func _reset_parts(delta: float) -> void:
	var blend: float = clampf(delta * 14.0, 0.0, 1.0)
	for node: Node3D in _base_transforms:
		if is_instance_valid(node):
			var base_xf: Transform3D = _base_transforms[node]
			node.transform = node.transform.interpolate_with(base_xf, blend)
