class_name IceMirror
extends Node
## The frozen puddles of the bridge mirror the heroes, minions and towers. A second camera looks up from under the floor and
## sees only what was put on LAYER (`reflect`); the floor (arena_floor.gdshader) shows its picture where there is ice.
## Only with high graphics: it draws all of them a second time.

const LAYER: int = 2
const SHARE: float = 0.5  ## Of the resolution of the game.
const FILL: float = 3.0  ## From below one sees the shaded sides: so much more light comes from everywhere.

var floor_material: ShaderMaterial
var _view: SubViewport
var _eye: Camera3D


static func reflect(root: Node) -> void:
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		(node as VisualInstance3D).set_layer_mask_value(LAYER, true)


func _ready() -> void:
	process_priority = 100  # After the camera has moved.
	set_process(_view != null)


func set_active(on: bool) -> void:
	floor_material.set_shader_parameter("mirror", 1.0 if on else 0.0)
	set_process(on)
	if not on:
		if _view:
			_view.queue_free()
			_view = null
		return
	if _view:
		return
	_view = SubViewport.new()
	_view.transparent_bg = true
	_view.use_hdr_2d = true
	_view.msaa_3d = Viewport.MSAA_2X
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_eye = Camera3D.new()
	_eye.cull_mask = 1 << (LAYER - 1)
	_eye.environment = Environment.new()
	_eye.environment.background_mode = Environment.BG_CLEAR_COLOR
	_eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_view.add_child(_eye)
	floor_material.set_shader_parameter("mirror_tex", _view.get_texture())
	_process(0.0)


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var size := Vector2i(get_viewport().get_visible_rect().size * SHARE).max(Vector2i(16, 16))
	if _view.size != size:
		_view.size = size
	# Mirrored at the floor and once more from top to bottom, so that it stays a camera that can exist; the floor turns it back.
	var place: Transform3D = camera.global_transform
	place.origin.y = -place.origin.y
	place.basis = Basis.from_scale(Vector3(1.0, -1.0, 1.0)) * place.basis * Basis.from_scale(Vector3(1.0, -1.0, 1.0))
	_eye.global_transform = place
	_eye.fov = camera.fov
	_eye.near = camera.near
	_eye.far = camera.far
	var world: Environment = get_viewport().find_world_3d().environment
	if world:
		_eye.environment.ambient_light_color = world.ambient_light_color
		_eye.environment.ambient_light_energy = world.ambient_light_energy * FILL
