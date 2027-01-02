class_name GameConst
extends RefCounted
## Global constants, enums and tuning values shared by every system.
## Balance the game from here: most numbers that affect pacing live in this file.

const GAME_VERSION: String = "2.8.0"
const SERVER_FPS: int = 60  ## A server of its own draws nothing. More would only heat the computer.
const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 10
const MAX_TEAM_SIZE: int = 5

# --- Teams -------------------------------------------------------------------
const TEAM_NONE: int = 0
const TEAM_BLUE: int = 1
const TEAM_RED: int = 2

const COLOR_BLUE: Color = Color(0.25, 0.62, 1.0)
const COLOR_RED: Color = Color(1.0, 0.3, 0.34)
const COLOR_SELF: Color = Color(0.55, 0.9, 0.25)
const COLOR_GOLD: Color = Color(1.0, 0.8, 0.3)
const COLOR_MANA: Color = Color(0.3, 0.6, 1.0)
const COLOR_XP: Color = Color(0.72, 0.45, 1.0)

# --- Physics layers (bit values) ---------------------------------------------
const LAYER_WORLD: int = 1
const LAYER_UNITS: int = 2

# --- Damage ------------------------------------------------------------------
enum DamageType { PHYSICAL, MAGIC, TRUE }

# --- Status effects ----------------------------------------------------------
enum Status {
	SLOW,          ## value = fraction of move speed removed (0.3 = 30% slow)
	HASTE,         ## value = fraction of move speed added
	STUN,          ## cannot move, attack or cast
	ROOT,          ## cannot move (can still attack / cast non-movement abilities)
	SHIELD,        ## value = damage absorbed
	ATTACK_SPEED,  ## value = fraction of attack speed added
	EMPOWER,       ## value = bonus physical damage on the next basic attack
	UNTARGETABLE,  ## cannot be targeted or hit (leaps, blinks)
	SILENCE,       ## cannot cast abilities
	BLUE_BUFF,     ## +mana regen and +20% CDR
	RED_BUFF,      ## basic attacks burn & slow
	BOSS_BUFF,     ## +15% AD and +20% AP
	WEAKEN,        ## value = fraction of dealt damage removed
	WOUND,         ## value = fraction of healing removed
	STASIS,        ## frozen in time: cannot act and cannot be touched
	STEADY,        ## immune to slows, roots, stuns and silences
	SUNDER,        ## value = fraction of armor broken
	STRENGTH,      ## value = fraction of dealt damage added
}

# Replicated bitmask so clients can render status visuals.
const FLAG_STUNNED: int = 1
const FLAG_ROOTED: int = 2
const FLAG_SLOWED: int = 4
const FLAG_HASTED: int = 8
const FLAG_SHIELDED: int = 16
const FLAG_EMPOWERED: int = 32
const FLAG_UNTARGETABLE: int = 64
const FLAG_RECALLING: int = 128
const FLAG_CASTING: int = 256
const FLAG_SILENCED: int = 512
const FLAG_BLUE_BUFF: int = 1024
const FLAG_RED_BUFF: int = 2048
const FLAG_BOSS_BUFF: int = 4096
const FLAG_BURNING: int = 8192
const FLAG_WEAKENED: int = 16384
const FLAG_STASIS: int = 32768
const FLAG_STEADY: int = 65536
const FLAG_WOUNDED: int = 131072
const FLAG_PROMOTED: int = 262144  ## An elephant of the lane that has grown.
const FLAG_BLEEDING: int = 524288
const FLAG_STRONG: int = 1048576

# --- Smart Pings -------------------------------------------------------------
## The ways to play, chosen by the host in the lobby.
const MODES: Dictionary = {
	"mayhem": {"name": "Mayhem", "text": "ARAM with augments: at levels 3, 7, 11 and 15 everybody picks one of three cards."},
	"stampede": {"name": "Stampede", "text": "Mayhem at full speed: abilities cost no mana and come back twice as fast, gold and levels pour in, and it is all over in ten minutes."},
	"aram": {"name": "Classic ARAM", "text": "One bridge, no augments. Just you, your friends and the elephants."},
}

## A stampede: how much faster the clock of the match runs (waves, gold, levels), and what every hero gets.
const RUSH: float = 1.6
const RUSH_HASTE: float = 100.0
const RUSH_ATTACK_SPEED: float = 1.25
const RUSH_RESPAWN: float = 0.7
const RUSH_SPELLS: float = 0.55
const RUSH_SIEGE: float = 2.4    ## The clock of the walls runs even faster: abilities that come back so soon stop every wave.
const RUSH_WALLS: float = 0.85   ## Damage to towers and the Nexus, or the first good fight would decide everything.

enum PingType { ALERT, DANGER, ON_MY_WAY, ASSIST, ALL_IN, DEFEND, WAIT }

static func ping_color(type: int) -> Color:
	match type:
		PingType.ALERT: return Color(1.0, 0.85, 0.2)
		PingType.DANGER: return Color(1.0, 0.25, 0.2)
		PingType.ON_MY_WAY: return Color(0.2, 0.85, 1.0)
		PingType.ASSIST: return Color(0.3, 1.0, 0.4)
		PingType.ALL_IN: return Color(1.0, 0.52, 0.15)
		PingType.DEFEND: return Color(0.50, 0.66, 1.0)
		PingType.WAIT: return Color(0.86, 0.72, 1.0)
	return Color.WHITE

static func ping_label(type: int) -> String:
	match type:
		PingType.ALERT: return "Alert"
		PingType.DANGER: return "Danger!"
		PingType.ON_MY_WAY: return "On My Way"
		PingType.ASSIST: return "Help Me!"
		PingType.ALL_IN: return "All In!"
		PingType.DEFEND: return "Defend"
		PingType.WAIT: return "Wait"
	return "Ping"


static var _ping_signs: Array[Texture2D] = []


static func ping_sign(type: int) -> Texture2D:
	if _ping_signs.is_empty():
		for sign: String in ["alert", "danger", "on_my_way", "assist", "all_in", "defend", "wait"]:
			_ping_signs.append(load("res://assets/ui/signs/%s.svg" % sign) as Texture2D)
	return _ping_signs[clampi(type, 0, _ping_signs.size() - 1)]

# --- Economy & progression ---------------------------------------------------
const ARAM_MODE: bool = true
const STARTING_GOLD: int = 1400
const STARTING_LEVEL: int = 3
const STARTING_SKILL_POINTS: int = 3
const PASSIVE_GOLD_PER_SEC: float = 6.5
const PASSIVE_XP_PER_SEC: float = 8.75
## All XP is a fifth more than the numbers here say.
const ARAM_XP_FACTOR: float = 1.2
const MAX_LEVEL: int = 18
const XP_SHARE_RADIUS: float = 16.0
const KILL_GOLD: int = 300
## A hero on a streak is worth more with every kill, one who keeps falling is worth less.
const BOUNTY_FROM_STREAK: int = 3
const BOUNTY_PER_KILL: int = 80
const BOUNTY_MOST: int = 500
const WORTH_LESS_PER_FALL: int = 50
const WORTH_LEAST: int = 120
const FIRST_BLOOD_BONUS: int = 100
## So many falls in a row to the same hero make that hero a nemesis. Getting even is worth some gold.
const NEMESIS_FROM: int = 4
const REVENGE_GOLD: int = 150
const ASSIST_GOLD_POOL: int = 150
const ASSIST_WINDOW: float = 10.0
const CHAMPION_KILL_XP_BASE: float = 84.0
const CHAMPION_KILL_XP_PER_LEVEL: float = 15.0
## Who is behind learns more from bringing down somebody of a higher level.
const CATCH_UP_PER_LEVEL: float = 0.15
const TOWER_TEAM_GOLD: int = 150
const INVENTORY_SIZE: int = 6
const SELL_RATIO: float = 0.6

# --- Match pacing ------------------------------------------------------------
const FIRST_WAVE_TIME: float = 12.0
## In Mayhem everybody also picks a card before the first fight.
const FIRST_WAVE_TIME_MAYHEM: float = 22.0
const WAVE_INTERVAL: float = 30.0
const WAVE_MELEE_COUNT: int = 3
const WAVE_CASTER_COUNT: int = 3
const WAVE_ROW_DELAY: float = 0.9
## A war elephant leads every third wave, later every second and in the end every single one, so matches come to an end.
const ELEPHANT_FIRST_WAVE: int = 3
const ELEPHANT_OFTEN_WAVE: int = 20
const ELEPHANT_ALWAYS_WAVE: int = 30
const RESPAWN_BASE: float = 5.0
const RESPAWN_PER_LEVEL: float = 1.6
const RECALL_ENABLED: bool = false
const RECALL_DURATION: float = 4.0
const FOUNTAIN_RADIUS: float = 8.0
const FOUNTAIN_HEAL_FRACTION: float = 0.0  # In ARAM, fountain does not heal!
const FOUNTAIN_ENEMY_DPS: float = 700.0
const END_SCREEN_AUTO_RETURN: float = 42.0
const HEALTH_RELIC_COOLDOWN: float = 60.0
const HEALTH_RELIC_BURST_DELAY: float = 2.5
const HEALTH_RELIC_RADIUS: float = 3.5

# --- Structures --------------------------------------------------------------
const BACKDOOR_REDUCTION: float = 0.66
## Towers and Nexus are tougher at the beginning, so nobody loses in the first minutes. From SIEGE_TIME on they take more
## and more damage, and from CRACK_TIME on every wave cracks the foremost tower, so that no match goes on forever.
const FORTIFIED_UNTIL: float = 120.0
const FORTIFIED_GONE: float = 420.0
const FORTIFIED_DAMAGE: float = 0.6
const SIEGE_TIME: float = 600.0
const SIEGE_PER_MINUTE: float = 0.2
const CRACK_TIME: float = 780.0
const EARLY_SIEGE: float = 90.0  ## Without augments the fights are slower, so in classic ARAM the walls give in earlier.
const GIVE_UP_FROM: float = 300.0  ## From here on a team can vote to end the match.
const GIVE_UP_FROM_RUSH: float = 180.0
const CRACK_PER_WAVE: float = 0.25
const BACKDOOR_MINION_RADIUS: float = 12.0

# --- Skill ranks -------------------------------------------------------------
## Champion level required for each rank of the ultimate (R).
const ULT_RANK_LEVELS: Array[int] = [6, 11, 16]


static func enemy_team(team: int) -> int:
	if team == TEAM_BLUE:
		return TEAM_RED
	if team == TEAM_RED:
		return TEAM_BLUE
	return TEAM_NONE


const LINE_FRIEND := Color(0.36, 0.74, 1.0)
const LINE_FOE := Color(1.0, 0.24, 0.18)
const LINE_SELF := Color(0.62, 1.0, 0.55)

## Whether this screen shows the two teams with their colours exchanged. Then the player here belongs to the red team
## and still sees the own team in blue, like everybody does (see NetworkManager._paint_teams).
static var swapped: bool = false


## The colour of a team on this screen.
static func team_color(team: int) -> Color:
	return team_flag(enemy_team(team) if swapped else team)


## The line around a hero, for a player of the team `mine`. Like the health bars: friends blue and enemies red, whatever
## the colours of the flags are. Brighter than those, so that it stands out from dark stone and from snow.
static func team_line(team: int, mine: int) -> Color:
	return LINE_FRIEND if team == mine else LINE_FOE


## The colour of a team in a message to all the screens. Each of them turns it into its own with seen().
static func team_flag(team: int) -> Color:
	match team:
		TEAM_BLUE:
			return COLOR_BLUE
		TEAM_RED:
			return COLOR_RED
	return Color(0.7, 0.7, 0.7)


## A colour out of a message, the way this screen shows it.
static func seen(color: Color) -> Color:
	if swapped:
		for light: float in [0.0, 0.3]:
			if color.is_equal_approx(COLOR_BLUE.lightened(light)):
				return COLOR_RED.lightened(light)
			if color.is_equal_approx(COLOR_RED.lightened(light)):
				return COLOR_BLUE.lightened(light)
	return color


## Total XP needed to go from `level` to `level + 1`.
static func xp_to_next_level(level: int) -> float:
	return 180.0 + 90.0 * float(level - 1)


## How much XP a kill is worth to somebody of that level.
static func catch_up(level: int, victim_level: int) -> float:
	return clampf(1.0 + CATCH_UP_PER_LEVEL * float(victim_level - level), 0.5, 2.0)


static func siege_factor(time: float) -> float:
	if time < FORTIFIED_GONE:
		return lerpf(FORTIFIED_DAMAGE, 1.0, clampf(inverse_lerp(FORTIFIED_UNTIL, FORTIFIED_GONE, time), 0.0, 1.0))
	return 1.0 + SIEGE_PER_MINUTE * maxf(0.0, time - SIEGE_TIME) / 60.0


static func respawn_time(level: int) -> float:
	return RESPAWN_BASE + RESPAWN_PER_LEVEL * float(level)


static func damage_type_color(damage_type: int) -> Color:
	match damage_type:
		DamageType.PHYSICAL:
			return Color(1.0, 0.62, 0.25)
		DamageType.MAGIC:
			return Color(0.55, 0.65, 1.0)
	return Color(1.0, 1.0, 1.0)


## Armor / magic resist mitigation: 100 resist = 50% damage taken.
static func mitigate(amount: float, resist: float) -> float:
	if resist >= 0.0:
		return amount * 100.0 / (100.0 + resist)
	return amount * (2.0 - 100.0 / (100.0 - resist))


static func format_time(seconds: float) -> String:
	var s: int = maxi(0, int(seconds))
	return "%d:%02d" % [s / 60, s % 60]
