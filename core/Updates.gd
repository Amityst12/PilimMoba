class_name Updates
extends Node
## Everybody in a match needs the same version, so the main menu asks GitHub once per start which one is the newest.
## Of the answer only the three numbers of the version are read, and whether the installer lies beside it; the addresses a
## player is sent to are written down here.

const PAGE: String = "https://github.com/Amityst12/PilimMoba/releases"
const SETUP: String = "PilimMoba-Setup.exe"  ## Installs the newest version, whichever that is.
const ASK: String = "https://api.github.com/repos/Amityst12/PilimMoba/releases/latest"

signal known

## The newest version on GitHub, "" as long as it is not known.
static var latest: String = ""
static var has_setup: bool = false
static var _asked: bool = false


func _ready() -> void:
	if _asked or not Settings.look_for_updates or Fx.is_headless() or NetworkManager.is_test():
		return
	_asked = true
	var request := HTTPRequest.new()
	request.timeout = 8.0
	request.body_size_limit = 262144
	add_child(request)
	request.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			var answer: String = body.get_string_from_utf8()
			latest = read(answer)
			has_setup = offers_setup(answer)
			known.emit()
		request.queue_free())
	if request.request(ASK, ["Accept: application/vnd.github+json", "User-Agent: PilimMoba"]) != OK:
		request.queue_free()


## The version in an answer of GitHub, "" if there is none.
static func read(answer: String) -> String:
	var said: Variant = JSON.parse_string(answer)
	if not said is Dictionary:
		return ""
	var pattern := RegEx.create_from_string("^v?(\\d{1,3}\\.\\d{1,3}\\.\\d{1,3})\\z")
	var found: RegExMatch = pattern.search(str((said as Dictionary).get("tag_name", "")))
	return found.get_string(1) if found != null else ""


static func offers_setup(answer: String) -> bool:
	var said: Variant = JSON.parse_string(answer)
	var files: Variant = (said as Dictionary).get("assets") if said is Dictionary else null
	return files is Array and (files as Array).any(func(file: Variant) -> bool: return file is Dictionary and str((file as Dictionary).get("name")) == SETUP)


## What installed this game and can bring it up to date, "" if it was unpacked by hand. See tools/installer.
static func launcher() -> String:
	var path: String = OS.get_executable_path().get_base_dir().get_base_dir().path_join("Pilim MOBA.exe")
	return path if not OS.has_feature("editor") and FileAccess.file_exists(path) else ""


static func is_newer(version: String, than: String) -> bool:
	var a: PackedStringArray = version.split(".")
	var b: PackedStringArray = than.split(".")
	if a.size() != 3 or b.size() != 3:
		return false
	for i: int in range(3):
		if a[i].to_int() != b[i].to_int():
			return a[i].to_int() > b[i].to_int()
	return false


## Something newer than this game is out.
static func is_old() -> bool:
	return is_newer(latest, GameConst.GAME_VERSION)


## Straight to the file, if this very version is the one on GitHub.
static func link() -> String:
	if latest != GameConst.GAME_VERSION:
		return ""
	return "%s/latest/download/%s" % [PAGE, SETUP] if has_setup else "%s/download/v%s/PilimMoba-%s.zip" % [PAGE, latest, latest]


# --- Bringing friends in --------------------------------------------------------------------------------------------

## Where friends reach this game: [address, name of the network]. The address outside comes first, then a virtual network.
static func meeting_place() -> Array:
	if not ServerPanel.outside.is_empty():
		return [ServerPanel.outside, ""]
	var joined: String = Settings.last_address
	if NetworkManager.mode == NetworkManager.Mode.CLIENT and not joined in ["", "localhost", "127.0.0.1"]:
		return [joined, network_of(joined)]
	var places: Array = NetworkManager.local_places()
	for place: Array in places:
		if place[1] != NetworkManager.HOME:
			return place
	return places[0] if not places.is_empty() else []


## The network that an address belongs to: a virtual one, the one at home, or "" for an address of the internet.
static func network_of(address: String) -> String:
	for place: Array in NetworkManager.local_places():
		if place[1] != NetworkManager.HOME and String(place[0]).get_slice(".", 0) == address.get_slice(".", 0):
			return place[1]
	return NetworkManager.HOME if address.count(".") == 3 and ServerPanel.is_shared(address) else ""


## A message for the friends, ready to paste: what to download, how to start it, where to join.
static func invitation(address: String, network: String, port: int) -> String:
	var lines: PackedStringArray = ["בואו לשחק פילים!"]
	var file: String = link()
	if file.is_empty():
		lines.append("1. צריך את גרסה %s של המשחק. לוחצים על ה-ZIP עם הכפתור הימני, בוחרים \"חלץ הכל\" ומפעילים את PilimMoba.exe" % GameConst.GAME_VERSION)
	else:
		lines.append(("1. מורידים ופותחים: " if has_setup else "1. מורידים: ") + file)
		lines.append("   לחיצה אחת על הכפתור, והמשחק מותקן ונפתח לבד" if has_setup
				else "   לוחצים על הקובץ עם הכפתור הימני, בוחרים \"חלץ הכל\" ומפעילים את PilimMoba.exe")
	lines.append("   אם Windows מזהיר: \"מידע נוסף\" ואז \"הפעל בכל זאת\"")
	var step: int = 2
	if network == NetworkManager.HOME:
		lines.append("   (הכתובת למטה עובדת רק למי שנמצא איתי באותו בית)")
	elif not network.is_empty():
		lines.append("%d. מתקינים %s ונכנסים לרשת שלי (תבקשו ממני שם וסיסמה)" % [step, network])
		step += 1
	lines.append("%d. במשחק כותבים את הכתובת הזאת בשורה שליד JOIN, ולוחצים JOIN:" % step)
	lines.append(address if port == GameConst.DEFAULT_PORT else "%s:%d" % [address, port])
	return "\n".join(lines)
