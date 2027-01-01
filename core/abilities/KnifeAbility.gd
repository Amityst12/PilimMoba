class_name KnifeAbility
extends DashAbility
## A jump at an enemy with the knife. Whoever he stabs bleeds. Somebody within reach of his arm is stabbed harder, without a jump.

## Damage of a stab without a jump.
@export var close_part: float = 1.4
## He need not jump at anybody this close to him.
@export var close_reach: float = 1.6
@export var bleed: PackedFloat32Array = PackedFloat32Array()
@export var bleed_ad_ratio: float = 0.0
@export var bleed_time: float = 3.0
@export var jump_height: float = 1.1


func _init() -> void:
	super()
	mode = Mode.TARGET_DASH
	targeting = Targeting.UNIT


func bleeding(caster: Champion, rank: int) -> float:
	return rank_value(bleed, rank) + (caster.attack_damage * bleed_ad_ratio if caster else 0.0)


func execute(caster: Champion, rank: int, _target_pos: Vector3, target: Entity) -> void:
	if target == null or Game.current == null:
		return
	var damage: float = compute_damage(caster, rank)
	var wound: float = bleeding(caster, rank)
	if caster.edge_distance_to(target) <= close_reach:
		_stab(caster, target, rank, damage * close_part, wound, true)
		return
	var target_id: int = target.net_id
	caster.start_dash({
		"mode": "target", "target_id": target_id, "speed": travel_speed, "max_time": 1.0, "hop": jump_height,
		"on_arrive": func() -> void:
			var victim: Entity = Game.current.get_entity(target_id) if Game.current else null
			if victim and victim.is_targetable_by(caster.team):
				_stab(caster, victim, rank, damage, wound, false),
	})
	Game.current.play_fx("dash", caster.global_position, {"color": light(), "who_id": caster.net_id})


func _stab(caster: Champion, victim: Entity, rank: int, damage: float, wound: float, close: bool) -> void:
	Game.current.play_fx("stab", victim.global_position, {"color": light(), "who": caster.sound_name(), "close": close,
			"dir": aim_direction(caster, victim.global_position)})
	hit_target(caster, victim, rank, damage)
	if not victim.dead:
		victim.burn(caster, wound, bleed_time, damage_type, StringName(style_id()))
	apply_self_effects(caster, rank)
	if not caster.dead and not victim.dead:
		caster.order_attack(victim)


func _tooltip_lines(caster: Champion, rank: int) -> PackedStringArray:
	return PackedStringArray(["Within reach of his arm he stabs at once, for [b]%d%%[/b] of the damage." % roundi(close_part * 100.0),
			"Bleeding: [b]%d[/b] physical over %.0fs" % [roundi(bleeding(caster, maxi(rank, 1))), bleed_time]])
