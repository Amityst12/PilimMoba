class_name LoadingScreen
extends CanvasLayer
## The two teams face each other while the match loads. It stays outside the scenes, so nothing blinks
## when they change. Behind it every ability effect plays once, which keeps the first fight smooth.

const CARD := Vector2(152.0, 236.0)
const GAP: float = 16.0
const SHORTEST: float = 2.6
const LONGEST: float = 40.0
const TIPS: Array[String] = [
	"The green crystals on the bridge heal you. Step on one when you are hurt.",
	"Tall reeds hide you until an enemy walks in.",
	"You can buy in your base and while you are down. Press P.",
	"Hold Ctrl and press an ability key to upgrade it.",
	"Towers hit hard. Let your minions go in first.",
	"Hold an ability key to aim, let go to cast.",
	"Press Tab to see what everyone has bought.",
	"You see what your heroes, minions and towers see. Everything else lies in the dark.",
	"Augments are chosen in the base or while you are down. Think about it before you fall.",
	"Never stand under a tower without minions. Every shot on you is stronger than the last one.",
	"Golden peanuts rain on the bridge every few minutes. Walk over them for gold, health and mana.",
	"The baby mammoths on the bridge are called pilons. Feed one with H and it follows you.",
	"The icons over your portrait show what works on you right now, and for how long.",
	"Missed the best moment? The end screen has a button to see it again.",
]

static var current: LoadingScreen

var _root: Control
var _time: float = 0.0
var _rehearsal: Array[Callable] = []
var _rehearsed: bool = false
var _stage: Node3D
var _hero: Champion
var _style: Array = []           # The looks of the hero before the rehearsal.
var _props: Dictionary = {}      # What the hero carried before the rehearsal.
var _closing: bool = false


static func open(tree: SceneTree) -> void:
	if is_instance_valid(current):
		return
	current = LoadingScreen.new()
	current.layer = 95
	tree.root.add_child(current)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = UI.full_rect(Control.new())
	_root.theme = UITheme.shared()
	add_child(_root)
	var painting := UI.full_rect(UI.texture_rect(preload("res://assets/ui/backdrop.jpg"), Vector2.ZERO)) as TextureRect
	painting.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	painting.self_modulate = Color(0.34, 0.40, 0.52)
	painting.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(painting)

	var teams: Dictionary = {GameConst.TEAM_BLUE: [], GameConst.TEAM_RED: []}
	for id: int in NetworkManager.players:
		var info: Dictionary = NetworkManager.players[id]
		if teams.has(int(info["team"])):
			teams[int(info["team"])].append(info)
	for team: int in teams:
		var blue: bool = team == GameConst.TEAM_BLUE
		var members: Array = teams[team]
		var left: float = 640.0 - (float(members.size()) * (CARD.x + GAP) - GAP) * 0.5
		for i: int in range(members.size()):
			var card := _build_card(members[i], team)
			var place := Vector2(left + float(i) * (CARD.x + GAP), 46.0 if blue else 438.0)
			card.position = place + Vector2(-520.0 if blue else 520.0, 0.0)
			card.modulate.a = 0.0
			_root.add_child(card)
			var tween := card.create_tween().set_parallel()
			var wait: float = 0.05 + 0.06 * float(i if blue else members.size() - 1 - i)
			tween.tween_property(card, "position", place, 0.5).set_delay(wait).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
			tween.tween_property(card, "modulate:a", 1.0, 0.25).set_delay(wait)

	var band := ColorRect.new()
	var ribbon := ShaderMaterial.new()
	ribbon.shader = preload("res://assets/shaders/ui_banner.gdshader")
	ribbon.set_shader_parameter("tint", UITheme.ACCENT)
	band.material = ribbon
	band.position = Vector2(120.0, 318.0)
	band.size = Vector2(1040.0, 84.0)
	_root.add_child(band)
	var versus := UI.outlined(UI.gild(UI.title("VS", 92), 124.0), 14)
	versus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus.position = Vector2(490.0, 296.0)
	versus.size = Vector2(300.0, 124.0)
	versus.pivot_offset = versus.size * 0.5
	versus.scale = Vector2.ONE * 2.6
	versus.modulate.a = 0.0
	_root.add_child(versus)
	var slam := versus.create_tween().set_parallel()
	slam.tween_property(versus, "scale", Vector2.ONE, 0.30).set_delay(0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	slam.tween_property(versus, "modulate:a", 1.0, 0.16).set_delay(0.32)
	for spec: Array in [[GameConst.TEAM_BLUE, 190.0, HORIZONTAL_ALIGNMENT_LEFT], [GameConst.TEAM_RED, 790.0, HORIZONTAL_ALIGNMENT_RIGHT]]:
		var side := UI.outlined(UI.title("YOUR TEAM" if spec[0] == NetworkManager.local_team() else "ENEMIES", 24, GameConst.team_color(spec[0]).lightened(0.35)), 6)
		side.position = Vector2(spec[1], 342.0)
		side.size = Vector2(300.0, 34.0)
		side.horizontal_alignment = spec[2]
		_root.add_child(side)
	var tip := UI.outlined(UI.label(TIPS.pick_random(), 15, Color(0.88, 0.94, 1.0), true), 5)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.position = Vector2(140.0, 687.0)
	tip.size = Vector2(1000.0, 22.0)
	_root.add_child(tip)
	Sfx.play("announce", -4.0)


func _build_card(info: Dictionary, team: int) -> Control:
	var data: ChampionData = ChampionDB.get_champion(StringName(info["champion"]))
	var mine: bool = int(info["id"]) == NetworkManager.local_id()
	var card := ForgedPanel.make(4, 1.0, 0.0, Color(GameConst.team_color(team), 0.45))
	card.custom_minimum_size = CARD
	card.size = CARD
	card.dress("gold", UITheme.GOLD if mine else GameConst.team_color(team).lightened(0.1))
	var inside := Control.new()
	inside.clip_contents = true
	card.add_child(inside)
	if data:
		var art := UI.full_rect(UI.texture_rect(data.get_loading_card(), Vector2.ZERO)) as TextureRect
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		inside.add_child(art)
	var dark := UI.full_rect(ColorRect.new()) as ColorRect
	var look := ShaderMaterial.new()
	look.shader = preload("res://assets/shaders/ui_shade.gdshader")
	look.set_shader_parameter("side", 0.0)
	look.set_shader_parameter("vignette", 0.25)
	look.set_shader_parameter("below", 0.92)
	dark.material = look
	inside.add_child(dark)
	var who := UI.outlined(UI.label(String(info["name"]), 16, UITheme.ACCENT if mine else Color.WHITE, true), 6)
	var what := UI.outlined(UI.title(data.display_name if data else "", 13, Color(0.86, 0.92, 1.0)), 5)
	for spec: Array in [[who, 182.0, 22.0], [what, 203.0, 18.0]]:
		var text := spec[0] as Label
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.clip_text = true
		text.position = Vector2(2.0, spec[1])
		text.size = Vector2(CARD.x - 12.0, spec[2])
		inside.add_child(text)
	if int(info.get("mastery", 0)) > 0:
		var crest := MasteryCrest.make(int(info["mastery"]), 34.0)
		crest.position = Vector2(6.0, 6.0)
		inside.add_child(crest)
	return card


## Every look a fight can need: loaded and compiled now instead of in the middle of the first fight.
## The local hero performs all of it in front of the camera, on a stage that is thrown away afterwards.
func _plan_rehearsal(game: Game) -> void:
	_stage = Node3D.new()
	game.add_child(_stage)
	var stage: Node3D = _stage
	var at := Vector3(game.camera_rig.focus.x, 0.0, game.camera_rig.focus.z)
	_hero = game.local_champion
	if _hero:
		_style = [_hero.dash_style, _hero.dash_color, _hero.shield_style, _hero.shield_color]
		for child: Node in _hero.visual.get_children():
			_props[child] = true
		for shell: int in [AbilityFx.Shell.BUBBLE, AbilityFx.Shell.FACETS]:
			_rehearsal.append(func() -> void: AbilityFx.bubble(_hero.visual, 1.35, Color(0.5, 0.8, 1.0), shell))
	var seen: Dictionary = {}
	for champion: Champion in game.champions:
		if champion.data == null or seen.has(champion.champion_id):
			continue
		seen[champion.champion_id] = true
		if champion.data.passive is WalkChargePassive:
			_rehearsal.append(func() -> void: Fx.play("ram", stage, at, {"color": champion.data.passive.color, "dir": Vector3.RIGHT}))
			if _hero:
				_rehearsal.append(func() -> void: AbilityFx.buffalo_ready(_hero, champion.data.passive.color))
		for ability: AbilityData in champion.data.abilities:
			if ability is ConeAbility:
				_rehearsal.append(func() -> void: AbilityFx.shout(stage, at, Vector3.RIGHT, 8.5, 70.0, ability.color))
			if ability is ChairAbility:
				_rehearsal.append(func() -> void:
					AbilityFx.swing_chair(stage, at, Vector3.RIGHT, 6.0, 2.0, 0.1)
					AbilityFx.chair_lands(stage, at, Vector3.RIGHT, 6.0, 2.0, ability.color))
			if ability is ReturnAbility:
				_rehearsal.append(func() -> void: Fx.play("returned", stage, at, {"color": ability.color, "strong": true}))
			if ability is KnifeAbility or ability is RoundsAbility:
				_rehearsal.append(func() -> void: Fx.play("stab" if ability is KnifeAbility else "round", stage, at,
						{"color": ability.color, "dir": Vector3.RIGHT, "last": true}))
			if ability is StrikeAbility:
				_rehearsal.append(func() -> void: Fx.play("heavy_blow", stage, at, {"color": ability.color}))
				if _hero:
					_rehearsal.append(func() -> void: AbilityFx.charged_fists(_hero, 0.3))
			if _hero:
				_rehearsal.append(func() -> void: AbilityFx.cast(_hero, ability))
				if ability.id == &"jumbo_jet":
					_rehearsal.append(func() -> void: AbilityFx.mount(_hero, 0.3))
				elif ability is SelfBuffAbility and (ability as SelfBuffAbility).companion != null:
					_rehearsal.append(func() -> void:
						var guest := Companion.call_for(_hero, ability as SelfBuffAbility, 0.3)
						if guest:
							guest.grace = 0.1)  # The broken glass as well.
				elif ability.id == &"eye_in_the_sky":
					_rehearsal.append(func() -> void: AbilityFx.send_drone(stage, at, at, 0.3))
			_rehearsal.append(func() -> void:
				var holder := Node3D.new()
				stage.add_child(holder)
				holder.position = at + Vector3(0.0, 1.0, 0.0)
				AbilityFx.build_projectile(holder, String(ability.id), ability.color)
				AbilityFx.area_hit(String(ability.id), stage, at, 2.5, ability.color)
				holder.create_tween().tween_callback(holder.queue_free).set_delay(0.3)
			)
	for kind: String in ["hit", "slash", "impact", "blink", "dash", "buff", "levelup", "explosion", "death", "heal", "sparkle", "promote"]:
		_rehearsal.append(func() -> void: Fx.play(kind, stage, at, {"champion": true, "dir": Vector3.RIGHT}))


## Plays the next looks. Meanwhile the game believes that the stage is its place for effects.
func _rehearse(game: Game, count: int) -> void:
	if _rehearsal.is_empty() or not is_instance_valid(_stage) or not (is_instance_valid(_hero) or _style.is_empty()):
		_rehearsal.clear()
		return
	var real: Node3D = game.local_fx
	game.local_fx = _stage
	for i: int in range(mini(count, _rehearsal.size())):
		(_rehearsal.pop_back() as Callable).call()
	game.local_fx = real


## The match opens on a clean battlefield. A hero who is already in the middle of it (somebody with a slow computer, or who
## comes back) keeps what he wears.
func _clear_stage() -> void:
	if is_instance_valid(_stage):
		_stage.queue_free()
	if is_instance_valid(_hero) and not _style.is_empty():
		for child: Node in _hero.visual.get_children():
			if not _props.has(child) and not _hero.wears(child):
				child.queue_free()
		_hero.renew_bubble()
		_hero.dash_style = _style[0]
		_hero.dash_color = _style[1]
		_hero.shield_style = _style[2]
		_hero.shield_color = _style[3]
	if Game.current:
		Game.current.camera_rig._trauma = 0.0


func _process(delta: float) -> void:
	_time += minf(delta, 0.1)
	if _closing:
		return
	var game: Game = Game.current
	if game == null:
		# Somebody left, or the match never came up.
		if _time > 1.5 and not NetworkManager.in_match or _time > LONGEST:
			close()
		return
	if game.phase == Game.Phase.LOADING and _time < LONGEST:
		return
	var here: bool = game.local_champion != null or not NetworkManager.players.has(NetworkManager.local_id())
	if here and not _rehearsed:
		_rehearsed = true
		_plan_rehearsal(game)
	_rehearse(game, 2)
	if (_rehearsed and _rehearsal.is_empty() and _time > SHORTEST) or _time > LONGEST:
		close()


func close() -> void:
	_closing = true
	current = null
	var tween := create_tween()
	tween.tween_interval(0.35)
	tween.tween_callback(_clear_stage)
	tween.tween_property(_root, "modulate:a", 0.0, 0.45)
	tween.tween_callback(queue_free)
