extends "res://tests/Teaser.gd"
## Films how the heroes walk, turn, stop and strike, from the height of the real camera but closer, one after the other, and
## measures how far a planted foot slides on the ground (SLIDE).
##   --write-movie <file.avi> --fixed-fps 60 -- --visual-shots=<dir> --shot-list=motion --hero=erez --friends=... --mode=aram
## --take=erez,rogo films only these heroes.

const LONG: float = 5.2


func _takes() -> Array:
	var list: Array = []
	for champion: Champion in [_hero] + _friends + _foes:
		list.append([String(champion.data.id), _walk.bind(champion)])
	return list


## East, back in a sharp turn, stop, two strikes at a victim, and a breath.
func _walk(who: Champion) -> void:
	_game.game_time = 440.0
	who.level = 6
	_put(who, Vector3(-4.0, 0.0, 0.0), EAST)
	var victim: Champion = _foes[0] if who != _foes[0] else _foes[1]
	_put(victim, Vector3(-1.4 - who.attack_range * 0.8, 0.0, 6.0), WEST)
	await _frames(0.4)
	_at(0.1, func() -> void: who.order_move(Vector3(1.6, 0.0, 0.0)))
	_at(1.35, func() -> void: who.order_move(Vector3(-1.4, 0.0, 0.0)))
	_at(2.9, func() -> void:
		_put(victim, who.global_position + Vector3(-minf(who.attack_range * 0.9, 3.0), 0.0, 0.3), EAST)
		who.order_attack(victim))
	_at(2.0, _slide.bind(who))
	_at(0.5, _slide.bind(who))
	var middle: Array = [who.global_position]
	await _take(String(who.data.id), LONG, 17.0, func(_t: float) -> Array:
		middle[0] = (middle[0] as Vector3).lerp(who.global_position, 0.12)
		var at: Vector3 = (middle[0] as Vector3) + Vector3(0.0, 1.1, 0.0)
		return [at + Vector3(0.0, 13.0, 11.0), at])
	who.order_stop()


## While one foot is the lower one it should stand still on the ground.
func _slide(who: Champion) -> void:
	var skeleton := who.visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var jointed: bool = skeleton.find_bone("foot_l") >= 0
	var feet: Array[int] = [skeleton.find_bone("foot_l" if jointed else "shin_l"), skeleton.find_bone("foot_r" if jointed else "shin_r")]
	var sole: Vector3 = Vector3(0.0, 0.17 if jointed else skeleton.get_bone_rest(feet[0]).origin.length(), 0.0)
	var last: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var slid: float = 0.0
	var way: float = 0.0
	var before: Vector3 = who.global_position
	for i: int in range(40):
		await get_tree().process_frame
		var now: Array[Vector3] = []
		for foot: int in feet:
			now.append(skeleton.global_transform * (skeleton.get_bone_global_pose(foot) * sole))
		if i > 0:
			var low: int = 0 if now[0].y < now[1].y else 1
			slid += ((now[low] - last[low]) * Vector3(1.0, 0.0, 1.0)).length()
			way += ((who.global_position - before) * Vector3(1.0, 0.0, 1.0)).length()
		last = now
		before = who.global_position
	print("SLIDE %s: the lower foot moved %.2f m while the hero went %.2f m" % [who.data.id, slid, way])
