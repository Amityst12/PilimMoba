class_name Companion
extends Node3D
## Somebody who comes to help a hero for a few seconds (SelfBuffAbility.companion): Yogev with his great mirror.
## Only to be seen: what he brings, the shield and the speed, are the effects of the ability. While the shield holds there is
## glass in his frame; when it breaks, the glass bursts and he keeps running beside the hero until the time is over.

const PLACE := Vector3(2.15, 0.0, 0.6)  ## Beside the hero and a step behind, so nobody covers the hero.
const FALL: float = 0.22
const FALL_HEIGHT: float = 7.0

var hero: Champion
var left: float = 6.0
var color: Color = Color.WHITE
var grace: float = 0.5  ## Until then a missing shield means nothing: on the screen of a guest it may come a moment after him.

var _model: RiggedChampionModel
var _age: float = 0.0
var _landed: bool = false
var _leaving: bool = false
var _glass: bool = true
var _veil: float = 0.0
var _line := Color(0.0, 0.0, 0.0, 0.0)


## Comes to `champion`; whoever is still there from the last time makes room.
static func call_for(champion: Champion, ability: SelfBuffAbility, seconds: float = -1.0) -> Companion:
	if Fx.is_headless() or ability.companion == null or champion.visual == null:
		return null
	dismiss(champion)
	var guest := Companion.new()
	guest.name = "Companion"
	guest.hero = champion
	guest.left = seconds if seconds > 0.0 else ability.shield_duration
	guest.color = ability.color
	guest._model = ability.companion.instantiate() as RiggedChampionModel
	guest._model.look = champion.look
	guest.top_level = true
	guest.add_child(guest._model)
	champion.add_child(guest)
	ModelLib.take_side(guest._model, champion.team)
	guest._model.trigger_ability(ability)
	guest._stand(1.0)
	guest._follow_looks()
	return guest


static func dismiss(champion: Champion) -> void:
	var old: Node = champion.get_node_or_null("Companion")
	if old != null:
		old.name = "Leaving"
		old.queue_free()


func _process(delta: float) -> void:
	_age += delta
	left -= delta
	_stand(1.0 - exp(-delta * 11.0))
	_follow_looks()
	if not _landed and _age >= FALL:
		_landed = true
		_land()
	if _leaving:
		return
	if _glass and _age > grace and hero.shield <= 0.0:
		_break_glass()
	if left <= 0.0 or hero.dead:
		_leave()


## Stays at the hero's side: `part` of the way there in this frame.
func _stand(part: float) -> void:
	var size: float = hero.visual.scale.x * hero.body_size
	var facing: float = hero.visual.global_rotation.y
	var goal: Vector3 = hero.display_position() + Basis(Vector3.UP, facing) * (PLACE * size / Champion.BUILD)
	var at := Vector3(global_position.x, goal.y, global_position.z)
	if at.distance_to(goal) > 6.0:
		part = 1.0  # A blink or the way home: he does not slide across the bridge.
	at = at.lerp(goal, part)
	at.y = goal.y + FALL_HEIGHT * maxf(0.0, 1.0 - _age / FALL)
	global_position = at
	rotation.y = lerp_angle(rotation.y, facing, part)
	if not _leaving:
		scale = Vector3.ONE * size


## Hidden, half seen in the grass and with the same line around him as the hero.
func _follow_looks() -> void:
	visible = hero.visual.is_visible_in_tree()
	if hero._transparency != _veil or hero._line_color != _line:
		var veiled: bool = hero._transparency != _veil
		_veil = hero._transparency
		_line = hero._line_color
		for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
			var body := node as MeshInstance3D
			body.set_instance_shader_parameter(&"line", _line)
			if veiled:
				body.transparency = _veil
				ModelLib.veil(body, _veil > 0.0)


func _land() -> void:
	if not visible or Game.current == null:
		return
	var root: Node3D = Game.current.local_fx_root()
	AbilityFx.ground(root, global_position, 2.6, AbilityFx.Ground.CRACKS, color, 0.1, 0.5, 0.5)
	Fx.snow_puff(root, global_position + Vector3(0.0, 0.2, 0.0), 14, 3.4, 0.8)
	Fx.star(root, _heart(), color.lightened(0.4), 5.5, 0.35)
	Sfx.play_at("impact", global_position, -3.0)
	Game.current.shake_camera_at(global_position, 0.25)


func _heart() -> Vector3:
	return global_position + Vector3(0.0, 1.5 * scale.y, 0.0) - global_basis.z * 0.9


func _break_glass() -> void:
	_glass = false
	for node: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var body := node as MeshInstance3D
		for i: int in range(body.mesh.get_surface_count()):
			var made_of: Material = body.mesh.surface_get_material(i)
			if made_of != null and made_of.resource_name == "mirror":
				body.set_surface_override_material(i, _nothing())
	if visible and Game.current:
		Fx.shards(Game.current.local_fx_root(), _heart(), color.lightened(0.45), 16, 7.0, 0.24)


static var _empty: StandardMaterial3D

static func _nothing() -> StandardMaterial3D:
	if _empty == null:
		_empty = StandardMaterial3D.new()
		_empty.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_empty.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	return _empty


func _leave() -> void:
	_leaving = true
	if visible and Game.current:
		var root: Node3D = Game.current.local_fx_root()
		Fx.shards(root, _heart(), color.lightened(0.4), 14, 5.0, 0.2)
		AbilityFx.motes(root, global_position, color, 1.2, 18)
	var tween: Tween = create_tween()
	tween.tween_property(self, "scale", Vector3(0.05, scale.y * 1.5, 0.05), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)
