class_name LuriaModel
extends RiggedChampionModel
## He has his hands full. Everything he carries or wears by turns hangs on a bone of its own: the chair, the knife, the cap and
## the tefillin. What is not in use is shrunk to nothing.

const ROUND_TIME: float = 0.11  ## From the flash to the blow of his ultimate.
const PRAYER_TIME: float = 1.3

var _bones: Dictionary[StringName, int] = {}
var _sizes: Dictionary[StringName, float] = {}
var _chair_gone: float = 0.0
var _knife_out: float = 0.0
var _prayer: float = 0.0
var _round: int = 0
var _round_left: float = 0.0


func _ready() -> void:
	super()
	for bone: StringName in [&"hand_chair", &"hand_knife", &"head_cap", &"head_tef", &"arm_tef", &"fore_tef"]:
		_bones[bone] = _skeleton.find_bone(bone)
		_sizes[bone] = -1.0
	_carry(1.0)


func trigger_ability(ability: AbilityData) -> void:
	super(ability)
	if ability is ChairAbility:
		_chair_gone = (ability as ChairAbility).charge_time + 0.45  # The big one is his (see AbilityFx.swing_chair).
	elif ability is KnifeAbility:
		_knife_out = 1.1
	elif ability is RoundsAbility:
		_knife_out = 2.0
		_round = 0
	elif ability is ReturnAbility:
		_prayer = PRAYER_TIME


## One blow of his ultimate lands now: the knife, the chair from the side, the chair from above.
func strike_round(last: bool) -> void:
	if _round_left <= 0.0:
		_round = 0
	_round = 3 if last else 1 + _round % 2
	_round_left = 0.8
	_knife_out = maxf(_knife_out, 0.6)
	_strike("round_%d" % _round, ROUND_TIME, 0.3)


func _process(delta: float) -> void:
	super(delta)
	_chair_gone -= delta
	_knife_out -= delta
	_prayer -= delta
	_round_left -= delta
	_carry(1.0 - exp(-minf(delta, 0.05) * 26.0))


func _carry(step: float) -> void:
	var champion := _entity as Champion
	var faithful: bool = _prayer > 0.0 or (champion != null and champion.status_flags & GameConst.FLAG_STRONG != 0)
	for bone: StringName in _bones:
		var there: bool = faithful
		match bone:
			&"hand_chair":
				there = _chair_gone <= 0.0 and _prayer <= 0.0
			&"hand_knife":
				there = _knife_out > 0.0 and _prayer <= 0.0
			&"head_cap":
				there = not faithful
		var size: float = lerpf(maxf(_sizes[bone], 0.0), 1.0 if there else 0.0, step)
		size = 1.0 if size > 0.985 else (0.0 if size < 0.015 else size)
		if size != _sizes[bone]:
			_sizes[bone] = size
			_skeleton.set_bone_pose_scale(_bones[bone], Vector3.ONE * maxf(size, 0.0001))
