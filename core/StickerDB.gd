class_name StickerDB
## The stickers a player can hold over the hero's head (hold T), and what bots answer to them.

const TIME: float = 2.8
const PAUSE: float = 1.2
const IDS: Array[StringName] = [&"laugh", &"well_played", &"love", &"cool", &"huh", &"sleepy", &"angry", &"cry"]
const NAMES: Dictionary = {
	&"laugh": "Ha ha ha!", &"well_played": "Well played", &"cry": "Boo hoo", &"angry": "Furious", &"love": "Love it", &"huh": "Huh?", &"sleepy": "Sleepy", &"cool": "Too cool",
}
const ANSWERS: Dictionary = {
	&"laugh": [&"laugh", &"cool"], &"well_played": [&"well_played", &"love", &"cool"], &"cry": [&"love", &"cry", &"laugh"], &"angry": [&"huh", &"angry", &"cry"],
	&"love": [&"love"], &"huh": [&"huh", &"sleepy", &"laugh"], &"sleepy": [&"sleepy", &"angry"], &"cool": [&"cool", &"well_played"],
}


static var _pictures: Array[Texture2D] = []


## Kept in memory: a picture that is only drawn, and that nobody holds, would be gone before the frame is on the screen.
static func picture(index: int) -> Texture2D:
	if _pictures.is_empty():
		for id: StringName in IDS:
			_pictures.append(load("res://assets/ui/stickers/%s.webp" % id) as Texture2D)
	return _pictures[index]


## A fitting answer of a friend.
static func answer(index: int) -> int:
	return IDS.find((ANSWERS[IDS[index]] as Array).pick_random())
