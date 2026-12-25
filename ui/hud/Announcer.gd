class_name Announcer
extends Node
## The voice of the arena. It calls out kills, streaks and towers, one line at a time, the important ones first.
## Spoken by the built-in voice of a speech model and finished by tools/pack_announcer.py (see assets/audio/CREDITS.md).

const DIR: String = "res://assets/audio/announcer/"
## How much a line matters. Of everything that happens at once only the most important line is said.
const WEIGHT: Dictionary = {
	"victory": 100, "defeat": 100, "penta": 95, "quadra": 90, "ace": 85, "triple": 80, "first_blood": 75, "revenge": 72, "legendary": 70, "shutdown": 65,
	"double": 60, "nemesis": 62, "unstoppable": 58, "tower_lost": 55, "tower_won": 55, "spree": 50, "elephants": 48, "peanuts": 49, "cold": 48, "welcome": 45, "augment": 40,
	"minions": 35, "you_slain": 30, "you_slew": 30, "ally_slain": 10, "enemy_slain": 10,
}
## A line that waited longer than this is old news.
const STALE: float = 2.4
## Lines that come within this time belong to the same event.
const SAME_EVENT: float = 0.6

## A line has begun.
signal said(line: String)

var _game: Game
var _player := AudioStreamPlayer.new()
var _waiting: Array[Dictionary] = []
var _gather: float = 0.0
var _greeted: bool = false
var _asked_to_choose: bool = false


static func make(game: Game) -> Announcer:
	var announcer := Announcer.new()
	announcer._game = game
	return announcer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)
	if _game == null or DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_game.spoken.connect(say)
	_game.kill_feed.connect(_on_kill)
	_game.moment.connect(func(kind: String, _champion: Champion) -> void: say(kind))
	_game.phase_changed.connect(func(phase: int) -> void:
		if phase == Game.Phase.ENDED:
			_waiting.clear()
			say("victory" if _game.winner_team == _game.local_team() else "defeat"))


func say(line: String) -> void:
	if not WEIGHT.has(line) or not is_processing():
		return
	if _waiting.is_empty():
		_gather = 0.12
	_waiting.append({"line": line, "weight": WEIGHT[line], "time": Time.get_ticks_msec() * 0.001})


func _on_kill(entry: Dictionary) -> void:
	var me: Champion = _game.local_champion
	if me == null or String(entry.get("victim_champion", "")).is_empty():
		return
	if int(entry.get("victim_id", 0)) == me.net_id:
		say("you_slain")
	elif int(entry.get("killer_id", 0)) == me.net_id:
		say("you_slew")
	else:
		say("ally_slain" if int(entry["victim_team"]) == me.team else "enemy_slain")


func _process(delta: float) -> void:
	_greet()
	_gather -= delta / maxf(Engine.time_scale, 0.01)
	if _waiting.is_empty() or _gather > 0.0:
		return
	var now: float = Time.get_ticks_msec() * 0.001
	_waiting = _waiting.filter(func(entry: Dictionary) -> bool: return now - entry["time"] < STALE or entry["weight"] >= 45)
	if _waiting.is_empty() or _player.playing:
		return
	_waiting.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["weight"] > b["weight"])
	var best: Dictionary = _waiting.pop_front()
	_waiting = _waiting.filter(func(entry: Dictionary) -> bool: return entry["weight"] >= 35 and absf(entry["time"] - best["time"]) > SAME_EVENT)
	var path: String = DIR + best["line"] + ".ogg"
	if not ResourceLoader.exists(path) or Settings.announcer_volume <= 0.01:
		return
	_player.stream = load(path)
	_player.volume_db = linear_to_db(Settings.announcer_volume)
	_player.play()
	said.emit(best["line"])
	Music.duck(minf(_player.stream.get_length(), 1.6))


## Says hello, and asks for the first augment.
func _greet() -> void:
	if not _greeted and _game.phase == Game.Phase.PLAYING:
		_greeted = true
		if _game.game_time < 15.0:
			say("welcome")
	if not _asked_to_choose and _greeted and not _player.playing and _waiting.is_empty() and _game.local_champion and not _game.local_champion.augment_offer.is_empty():
		_asked_to_choose = true
		say("augment")
