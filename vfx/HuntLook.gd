class_name HuntLook
extends Node3D
## What a screen shows of Aria's hunt: the circle, and herself jumping from one to the next.

var _hunt: HuntEffect
var _edge: MeshInstance3D
var _edge_material: ShaderMaterial
var _aria: Aria
var _prey_id: int = -1
var _shown: float = 0.0


func _init(hunt: HuntEffect = null) -> void:
	_hunt = hunt
	name = "Look"


func _ready() -> void:
	var enemy_view: bool = Game.current.local_team() != _hunt.team
	var color: Color = GameConst.COLOR_RED.lerp(_hunt.tint, 0.3) if enemy_view else Fx.friendly(_hunt.tint)
	_edge = Fx.ground_decal(self, _hunt.radius, Fx.SHAPE_DISC, Color(color, 0.8))
	_edge_material = _edge.material_override as ShaderMaterial
	_edge_material.set_shader_parameter("fill_alpha", 0.07)
	_edge_material.set_shader_parameter("progress_alpha", 0.0)
	_aria = Aria.new(1.75)
	add_child(_aria)
	var hero: Champion = _hunt.caster()
	_aria.global_position = hero.display_position() if hero else _hunt.global_position


func pounce(prey_id: int) -> void:
	_prey_id = prey_id
	var prey: Entity = Game.current.get_entity(prey_id)
	if prey == null:
		return
	var way: Vector3 = _aria.global_position - prey.display_position()
	way.y = 0.0
	if way.length() < 0.3:
		way = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	# She lands on the other side of whoever is close to her, so that every bite is a jump.
	var past: float = -1.0 if way.length() < 2.2 else 1.0
	_aria.jump(prey.display_position() + way.normalized() * (prey.radius + 0.55) * past, HuntEffect.POUNCE)
	if _seen(prey.display_position()):
		get_tree().create_timer(HuntEffect.POUNCE, false).timeout.connect(_bite.bind(prey_id))


func _bite(prey_id: int) -> void:
	var prey: Entity = Game.current.get_entity(prey_id) if Game.current else null
	if prey == null:
		return
	var root: Node3D = Game.current.local_fx_root()
	var at: Vector3 = prey.display_position() + Vector3(0.0, prey.bar_height * 0.45, 0.0)
	Fx.star(root, at, _hunt.tint.lightened(0.4), 2.0, 0.2)
	Fx.burst(root, at, _hunt.tint, AbilityFx.amount(8), 5.0, 0.3, 0.1)
	Sfx.play_at("rotem_bite", at, -8.0)


func fade() -> void:
	var tween: Tween = create_tween().set_parallel()
	var color: Color = _edge_material.get_shader_parameter("color")
	tween.tween_method(func(part: float) -> void: _edge_material.set_shader_parameter("color", Color(color, color.a * part)), 1.0, 0.0, 0.35)
	tween.tween_property(_edge, "scale", Vector3(0.9, 1.0, 0.9), 0.35)
	tween.chain().tween_callback(func() -> void: visible = false)
	if _seen(_aria.global_position):
		AbilityFx.motes(Game.current.local_fx_root(), _aria.global_position, _hunt.tint, 0.7, 12, 0.7)


func _seen(at: Vector3) -> bool:
	return _hunt.ghost or Game.current.local_team() == _hunt.team or not Game.current.sight.hides(at)


func _process(delta: float) -> void:
	_shown = minf(1.0, _shown + delta * 5.0)
	if not _hunt.over:
		_edge.scale = Vector3(1.0, 1.0, 1.0) * lerpf(0.4, 1.0, 1.0 - pow(1.0 - _shown, 3.0))
	var hero: Champion = _hunt.caster()
	if hero != null:
		Aria.call_away(hero)
	var prey: Entity = Game.current.get_entity(_prey_id) if _prey_id >= 0 else null
	var goal: Vector3 = _aria.global_position
	if prey != null and not prey.dead:
		goal = prey.display_position() + (goal - prey.display_position()).limit_length(prey.radius + 0.55)
	elif goal.distance_to(_hunt.global_position) > _hunt.radius * 0.5:
		goal = _hunt.global_position
	_aria.follow(goal, prey.display_position() if prey != null and not prey.dead else goal, delta)
	_aria.visible = _seen(_aria.global_position)
