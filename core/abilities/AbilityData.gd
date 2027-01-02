class_name AbilityData
extends Resource
## Base class for an active ability (Q / W / E / R).
##
## An AbilityData is a *stateless definition* shared by every champion using it.
## Per-champion runtime state (rank, cooldown, stacks) lives on the Champion.
## Subclasses implement `execute()` which always runs on the server.

enum Targeting {
	NONE,       ## Cast instantly on self (no aiming).
	DIRECTION,  ## Skillshot towards the cursor.
	POINT,      ## Ground target (clamped to cast range).
	UNIT,       ## Point-and-click on an enemy unit (walks into range).
}

@export var id: StringName = &""
@export var display_name: String = "Ability"
@export_multiline var description: String = ""
@export var icon: Texture2D
@export var color: Color = Color(0.4, 0.7, 1.0)
## Colour of the effects when the key wears another one (see Signatures). Black = the colour above.
var fx_color: Color = Color.BLACK

@export_group("Casting")
@export var targeting: Targeting = Targeting.DIRECTION
@export var cast_range: float = 10.0
## Wind-up before the ability fires. The champion stops and faces the target.
@export var cast_time: float = 0.0
@export var max_rank: int = 5
@export var is_ultimate: bool = false
@export var cooldown: PackedFloat32Array = PackedFloat32Array([8.0])
@export var mana_cost: PackedFloat32Array = PackedFloat32Array([50.0])
## Movement abilities cannot be used while rooted.
@export var blocked_by_root: bool = false
## Can be used while stunned.
@export var frees: bool = false
## UNIT: only an enemy hero will do.
@export var heroes_only: bool = false
## Width of the skillshot indicator (DIRECTION) or radius of the area indicator (POINT / NONE).
@export var indicator_size: float = 1.0

@export_group("Damage")
@export var base_damage: PackedFloat32Array = PackedFloat32Array()
@export var ad_ratio: float = 0.0
@export var ap_ratio: float = 0.0
@export var damage_type: GameConst.DamageType = GameConst.DamageType.MAGIC
## Status effects applied to every enemy hit.
@export var target_effects: Array[StatusEffectData] = []
## Status effects applied to the caster when the ability resolves.
@export var self_effects: Array[StatusEffectData] = []

@export_group("Friends")
## Friends this close to the place (or to the caster) get the shield and the healing below. 0 = nothing for friends.
@export var friend_reach: float = 0.0
@export var friend_shield: PackedFloat32Array = PackedFloat32Array()
@export var friend_shield_time: float = 3.0
@export var friend_heal: PackedFloat32Array = PackedFloat32Array()
@export var friend_ap_ratio: float = 0.0

@export_group("Presentation")
## Visual preset used by spawned projectiles / areas (see FxStyles).
@export var fx_style: StringName = &""
@export var cast_sound: StringName = &"cast"


static func rank_value(values: PackedFloat32Array, rank: int) -> float:
	if values.is_empty():
		return 0.0
	return values[clampi(rank - 1, 0, values.size() - 1)]


## What the aim marks show, taken from the rule itself: width of a line or radius of a circle, and how far it goes.
func aim_size() -> float:
	return indicator_size


func aim_reach() -> float:
	return cast_range


## Radius of what happens around the caster without aiming. 0 = nothing does.
func around_caster() -> float:
	return friend_reach


func get_cooldown(rank: int) -> float:
	return rank_value(cooldown, rank)


func get_mana_cost(rank: int) -> float:
	return rank_value(mana_cost, rank)


func compute_damage(caster: Champion, rank: int) -> float:
	if base_damage.is_empty() and ad_ratio == 0.0 and ap_ratio == 0.0:
		return 0.0
	return rank_value(base_damage, rank) + caster.attack_damage * ad_ratio + caster.ability_power * ap_ratio


## The colour of whatever the ability throws, paints or calls up.
func light() -> Color:
	return color if fx_color == Color.BLACK else fx_color


## Key of the ability's look in AbilityFx / FxStyles.
func style_id() -> String:
	return String(fx_style if fx_style != &"" else id)


## Deals this ability's damage and target effects to one enemy (server only).
func hit_target(caster: Champion, target: Entity, rank: int, damage: float, multiplier: float = 1.0, with_effects: bool = true) -> void:
	if not is_instance_valid(target) or target.dead:
		return
	if damage > 0.0:
		target.take_damage(damage * multiplier, damage_type, caster if is_instance_valid(caster) else null, true, StringName(style_id()))
	if with_effects and not target.dead and not target.is_structure():
		target.apply_effects(target_effects, rank, caster if is_instance_valid(caster) else null)


func friend_value(values: PackedFloat32Array, caster: Champion, rank: int) -> float:
	var value: float = rank_value(values, rank)
	return caster.mending(value + caster.ability_power * friend_ap_ratio) if caster else value


## Shield and healing for one hero of the own team, who may be the caster.
func aid(caster: Champion, friend: Champion, rank: int) -> void:
	var given: float = 0.0
	if not friend_shield.is_empty():
		if friend != caster:
			friend.shield_look("aid", light())
		given += friend_value(friend_shield, caster, rank)
		friend.apply_status(GameConst.Status.SHIELD, given, friend_shield_time, caster)
	if not friend_heal.is_empty():
		var mended: float = friend_value(friend_heal, caster, rank)
		given += mended
		friend.heal(mended, caster)
	caster.aided(friend, given)
	Game.current.play_fx("aid", friend.global_position, {"color": light(), "from": caster.global_position})


func aid_around(caster: Champion, rank: int, at: Vector3, with_caster: bool = true) -> void:
	if friend_reach <= 0.0 or not is_instance_valid(caster):
		return
	for friend: Champion in Game.current.champions:
		if friend.team == caster.team and not friend.dead and (with_caster or friend != caster) \
				and friend.planar_distance_to_point(at) <= friend_reach + friend.radius:
			aid(caster, friend, rank)


func apply_self_effects(caster: Champion, rank: int) -> void:
	if is_instance_valid(caster) and not caster.dead:
		caster.apply_effects(self_effects, rank, caster)


## Direction on the ground plane from the caster towards `target_pos` (falls back to facing).
static func aim_direction(caster: Entity, target_pos: Vector3) -> Vector3:
	var dir := Vector3(target_pos.x - caster.global_position.x, 0.0, target_pos.z - caster.global_position.z)
	if dir.length_squared() < 0.01:
		var yaw: float = caster.visual.rotation.y if caster.visual else 0.0
		dir = Vector3(-sin(yaw), 0.0, -cos(yaw))
	return dir.normalized()


## Clamps a ground point to the ability range around the caster.
func clamp_point(caster: Entity, target_pos: Vector3) -> Vector3:
	var origin: Vector3 = caster.flat_position()
	var offset := Vector3(target_pos.x, 0.0, target_pos.z) - origin
	if offset.length() > cast_range:
		offset = offset.normalized() * cast_range
	return origin + offset


## Server-side effect of the ability. Override in subclasses.
func execute(_caster: Champion, _rank: int, _target_pos: Vector3, _target: Entity) -> void:
	push_warning("Ability %s has no execute() implementation" % id)


## Extra tooltip lines specific to the ability type.
func _tooltip_lines(_caster: Champion, _rank: int) -> PackedStringArray:
	return PackedStringArray()


## BBCode tooltip used by the HUD. `caster` may be null (e.g. in the lobby).
func build_tooltip(caster: Champion, rank: int) -> String:
	var shown_rank: int = maxi(rank, 1)
	var lines: PackedStringArray = []
	var header: String = "[b][color=#%s]%s[/color][/b]" % [color.lightened(0.3).to_html(false), display_name]
	if rank > 0:
		header += "  [color=#9aa4b2](rank %d/%d)[/color]" % [rank, max_rank]
	lines.append(header)
	var cost: float = get_mana_cost(shown_rank)
	var meta: String = "[color=#8fb8ff]%d mana[/color]   [color=#c8c8c8]%.1fs cooldown[/color]" % [roundi(cost), get_cooldown(shown_rank)]
	if targeting != Targeting.NONE:
		meta += "   [color=#c8c8c8]range %.0f[/color]" % aim_reach()
	lines.append(meta)
	lines.append(description)
	if not base_damage.is_empty():
		var dmg_text: String = "Damage: [b]%d[/b]" % roundi(rank_value(base_damage, shown_rank))
		if caster:
			dmg_text = "Damage: [b]%d[/b]" % roundi(compute_damage(caster, shown_rank))
		var ratios: PackedStringArray = []
		if ad_ratio > 0.0:
			ratios.append("[color=#ffb060]+%d%% AD[/color]" % roundi(ad_ratio * 100.0))
		if ap_ratio > 0.0:
			ratios.append("[color=#a0a8ff]+%d%% AP[/color]" % roundi(ap_ratio * 100.0))
		if not ratios.is_empty():
			dmg_text += " (" + ", ".join(ratios) + ")"
		dmg_text += " %s" % ["physical", "magic", "true"][damage_type]
		lines.append(dmg_text)
	for effect: StatusEffectData in target_effects:
		lines.append("On hit: " + effect.describe(shown_rank))
	for effect: StatusEffectData in self_effects:
		lines.append("Self: " + effect.describe(shown_rank, caster))
	if friend_reach > 0.0:
		var gifts: PackedStringArray = []
		if not friend_shield.is_empty():
			gifts.append("a shield of [b]%d[/b] for %.1fs" % [roundi(friend_value(friend_shield, caster, shown_rank)), friend_shield_time])
		if not friend_heal.is_empty():
			gifts.append("[b]%d[/b] health" % roundi(friend_value(friend_heal, caster, shown_rank)))
		lines.append("Friends: " + " and ".join(gifts) + (" ([color=#a0a8ff]+%d%% AP[/color])" % roundi(friend_ap_ratio * 100.0) if friend_ap_ratio > 0.0 else ""))
	lines.append_array(_tooltip_lines(caster, shown_rank))
	if is_ultimate:
		lines.append("[color=#9aa4b2]Ranks unlock at levels %s[/color]" % ", ".join(GameConst.ULT_RANK_LEVELS.map(func(l: int) -> String: return str(l))))
	return "\n".join(lines)
