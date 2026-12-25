extends Node
## One match, two screens: does a guest see and hear what the host does? Both look at the same place, take pictures at the
## same time of the match and count every sound and every effect that starts.
##   host:  --twin-probe=<folder> --host --port=N        guest: --twin-probe=<folder> --join=127.0.0.1 --port=N

const FROM: float = 24.0  ## Time of the match at which the counting starts.
const LONG: float = 75.0
const EVERY: float = 5.0

var _who: String = "guest"
var _counts: Dictionary = {}
var _counting: bool = false


func _ready() -> void:
	Profile._data = {"counts": {}, "heroes": {}, "cards": {}, "trophies": {}}
	var dir: String = NetworkManager.launch_options["twin-probe"]
	if NetworkManager.launch_options.has("host"):
		_who = "host"
		await _until(func() -> bool: return NetworkManager.players.size() >= 2, 40.0)
		NetworkManager.request_mode(String(NetworkManager.launch_options.get("mode", "mayhem")))
		for i: int in range(8):
			NetworkManager.request_add_bot(GameConst.TEAM_BLUE if i % 2 == 0 else GameConst.TEAM_RED)
		await _wait(1.0)
		NetworkManager.start_match()
	await _until(func() -> bool: return Game.current != null and Game.current.phase == Game.Phase.PLAYING and Game.current.local_champion != null, 60.0)
	var game := Game.current
	Sfx.played.connect(func(sound: String) -> void: _count("sound " + sound))
	get_tree().node_added.connect(_on_node)
	if _who == "host":
		for champion: Champion in game.champions:  # The bots play for both people.
			if champion.brain == null:
				champion.brain = BotBrain.new(champion)
	game.get_node("PlayerController").set_process_unhandled_input(false) if game.has_node("PlayerController") else null
	var watched: Champion = game.champions.filter(func(c: Champion) -> bool: return c.owner_peer_id > 1)[0]
	game.camera_rig.locked = true
	game.camera_rig.follow_target = watched
	game.camera_rig.target_distance = 34.0
	for part: Control in game.get_node("HUD")._chrome:
		part.modulate.a = 0.0
	await _until(func() -> bool: return game.game_time >= FROM, 60.0)
	_counting = true
	var shot: int = 0
	while game.game_time < FROM + LONG:
		await RenderingServer.frame_post_draw
		if game.game_time >= FROM + EVERY * shot:
			get_viewport().get_texture().get_image().save_png("%s/%02d_%s.png" % [dir, shot, _who])
			shot += 1
	_counting = false
	var file := FileAccess.open("%s/%s.json" % [dir, _who], FileAccess.WRITE)
	file.store_string(JSON.stringify(_counts))
	file.close()
	await _wait(3.0)
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _until(what: Callable, seconds: float) -> void:
	while seconds > 0.0 and not what.call():
		await _wait(0.05)
		seconds -= 0.05


func _count(what: String) -> void:
	if _counting:
		_counts[what] = int(_counts.get(what, 0)) + 1


## Everything new in the world of the match, by what it is and what it looks like.
func _on_node(node: Node) -> void:
	if not _counting or Game.current == null or not node is Node3D or not Game.current.is_ancestor_of(node):
		return
	var what: String = "node " + node.get_class()
	if node.get_script() != null:
		what = "node " + (node.get_script() as Script).resource_path.get_file()
	elif node is GeometryInstance3D and (node as GeometryInstance3D).material_override is ShaderMaterial:
		what += " " + ((node as GeometryInstance3D).material_override as ShaderMaterial).shader.resource_path.get_file()
	elif node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		what += " " + (node as MeshInstance3D).mesh.get_class()
	_count(what)
