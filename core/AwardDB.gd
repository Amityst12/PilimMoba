class_name AwardDB
## A title for everybody at the end of a match: what this hero did more of than the others.

## id: [name, words around the number, the least that is worth a title]. The most telling ones first.
const AWARDS: Dictionary = {
	"damage": ["Heavy Hitter", "%s damage to heroes", 2500.0],
	"healed": ["Good Shepherd", "%s healed", 1500.0],
	"taken": ["Wall of Ice", "%s damage taken", 4000.0],
	"siege": ["Tower Breaker", "%s damage to buildings", 1500.0],
	"control": ["Cold Hands", "%s of slows and stuns", 12.0],
	"assists": ["Best Friend", "%s assists", 4.0],
	"kills": ["Fierce Tusks", "%s kills", 3.0],
	"life": ["Hard to Catch", "%s without falling", 100.0],
	"creeps": ["Herd Hunter", "%s minions", 12.0],
	"revenges": ["Sweet Revenge", "got even %s times", 1.0],
	"relics": ["Berry Thief", "%s health relics", 3.0],
	"peanuts": ["First at the Feast", "%s golden peanuts", 6.0],
	"fed": ["Pilon Parent", "%s peanuts for the pilons", 2.0],
	"gold": ["Golden Nose", "%s gold", 1.0],
}


## rows: hero -> {award: number}. Gives hero -> [award, number]; everyone gets one, no title comes twice.
static func hand_out(rows: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var given: Dictionary = {}
	for id: String in AWARDS:
		var best: int = -1
		for hero: int in rows:
			if float(rows[hero].get(id, 0.0)) >= float(AWARDS[id][2]) and (best < 0 or float(rows[hero][id]) > float(rows[best].get(id, 0.0))):
				best = hero
		if best >= 0 and not out.has(best):
			out[best] = [id, roundi(rows[best][id])]
			given[id] = true
	# The others get the title they come closest to among those that are left.
	for hero: int in rows:
		if out.has(hero):
			continue
		var pick: String = ""
		var stands_out: float = 0.0
		for id: String in AWARDS:
			var value: float = float(rows[hero].get(id, 0.0))
			if given.has(id) or value < float(AWARDS[id][2]):
				continue
			var most: float = 0.0
			for other: int in rows:
				most = maxf(most, float(rows[other].get(id, 0.0)))
			if value / most > stands_out:
				stands_out = value / most
				pick = id
		if not pick.is_empty():
			out[hero] = [pick, roundi(rows[hero][pick])]
			given[pick] = true
	return out


static func title(award: Array) -> String:
	return AWARDS[award[0]][0] if AWARDS.has(award[0]) else ""


static func words(award: Array) -> String:
	if not AWARDS.has(award[0]):
		return ""
	var number: int = int(award[1])
	if award[0] == "revenges" and number == 1:
		return "got even once"
	return AWARDS[award[0]][1] % ("%d:%02d" % [number / 60, number % 60] if award[0] in ["life", "control"] else MatchGraphs.short(number))
