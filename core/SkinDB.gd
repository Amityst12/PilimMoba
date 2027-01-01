class_name SkinDB
## Other colours for the heroes. Everything they wear is painted with vertex colours, so a look is a handful of rules:
## what is made of this and has that colour gets a new one, with all its shading (hero.gdshader does it).

const FLESH: int = 1
const CLOTH: int = 2
const LEATHER: int = 4
const HAIR: int = 8
const METAL: int = 16
const LIGHT: int = 32
const PER_HERO: int = 4
const MOST_RULES: int = 6

## hero -> looks after the original one: [name, rules]. A rule: [made of, hue, reach, least and most saturation,
## new hue, new saturation, gain and gamma of the brightness].
const LOOKS: Dictionary = {
	"erez": [
		["Crimson Guard", [[CLOTH, 224, 14, 0.2, 1.0, 354, 0.84, 1.15, 0.95]]],
		["Black Knight", [[CLOTH, 224, 14, 0.2, 1.0, 262, 0.42, 0.62, 1.0], [METAL, 0, 180, 0.0, 0.3, 230, 0.16, 0.42, 1.1], [METAL, 43, 14, 0.5, 1.0, 350, 0.82, 0.85, 1.0]]],
		["Golden Champion", [[CLOTH, 224, 14, 0.2, 1.0, 42, 0.10, 1.22, 0.55], [METAL, 0, 180, 0.0, 0.3, 38, 0.74, 1.35, 0.75]]],
	],
	"stephen": [
		["Moonlight", [[CLOTH | METAL | LEATHER, 172, 30, 0.15, 1.0, 246, 0.58, 0.95, 0.9], [CLOTH, 42, 34, 0.14, 1.0, 222, 0.14, 1.02, 0.9], [METAL, 47, 12, 0.4, 1.0, 216, 0.12, 1.0, 1.0], [LIGHT, 40, 20, 0.3, 1.0, 212, 0.50, 1.0, 1.0]]],
		["Sunset", [[CLOTH | METAL, 172, 30, 0.15, 1.0, 338, 0.68, 1.1, 0.9], [CLOTH, 42, 34, 0.14, 0.55, 22, 0.32, 1.05, 0.9]]],
		["Forest Spirit", [[CLOTH | METAL, 172, 30, 0.15, 1.0, 106, 0.54, 1.0, 0.95], [CLOTH, 42, 34, 0.14, 1.0, 30, 0.48, 0.8, 1.0], [LIGHT, 40, 20, 0.3, 1.0, 84, 0.60, 1.0, 1.0]]],
	],
	"amit": [
		["Electric Blue", [[HAIR | LIGHT | CLOTH | METAL, 326, 18, 0.15, 1.0, 192, 0.80, 1.05, 0.9], [METAL | CLOTH, 351, 6, 0.6, 1.0, 214, 0.86, 1.05, 0.95]]],
		["Toxic", [[HAIR | LIGHT | CLOTH | METAL, 326, 18, 0.15, 1.0, 88, 0.85, 1.0, 0.9], [METAL | CLOTH, 351, 6, 0.6, 1.0, 276, 0.72, 0.95, 1.0]]],
		["Stadium Star", [[CLOTH, 236, 20, 0.2, 1.0, 40, 0.07, 1.75, 0.62], [METAL | CLOTH, 351, 6, 0.6, 1.0, 39, 0.80, 1.15, 0.8], [HAIR | LIGHT | METAL, 326, 18, 0.15, 1.0, 48, 0.42, 1.1, 0.8]]],
	],
	"nissim": [
		["Father Winter", [[CLOTH | LEATHER, 156, 10, 0.5, 1.0, 357, 0.86, 1.25, 0.95]]],
		["Royal Advisor", [[CLOTH | LEATHER, 156, 20, 0.5, 1.0, 268, 0.62, 1.2, 0.95], [LIGHT, 160, 10, 0.5, 1.0, 288, 0.60, 1.0, 1.0]]],
		["Midnight Professor", [[CLOTH | LEATHER, 156, 20, 0.5, 1.0, 218, 0.66, 1.05, 0.95], [LIGHT, 160, 10, 0.5, 1.0, 198, 0.70, 1.0, 1.0]]],
	],
	"rogo": [
		["Frost Giant", [[METAL | CLOTH, 355, 8, 0.6, 1.0, 202, 0.68, 1.25, 0.8], [METAL, 43, 10, 0.5, 1.0, 210, 0.14, 1.0, 0.9], [HAIR, 12, 16, 0.2, 0.6, 205, 0.12, 2.2, 0.7]]],
		["Jungle Chief", [[METAL | CLOTH, 355, 8, 0.6, 1.0, 128, 0.58, 1.05, 0.9], [METAL, 223, 12, 0.1, 0.3, 28, 0.38, 0.95, 1.0]]],
		["Golden Titan", [[METAL, 223, 12, 0.1, 0.3, 38, 0.74, 1.75, 0.6], [METAL | CLOTH, 355, 8, 0.6, 1.0, 45, 0.06, 1.3, 0.55]]],
	],
	"yakir": [
		["Blue Shift", [[CLOTH, 155, 8, 0.6, 1.0, 214, 0.84, 1.1, 0.95], [METAL, 220, 10, 0.25, 1.0, 24, 0.78, 1.0, 0.95]]],
		["Fire Brigade", [[CLOTH, 155, 8, 0.6, 1.0, 2, 0.88, 1.1, 0.95], [METAL, 220, 10, 0.25, 1.0, 48, 0.82, 1.0, 0.9]]],
		["Night Shift", [[CLOTH, 155, 8, 0.6, 1.0, 250, 0.34, 0.6, 1.0], [CLOTH | LEATHER, 35, 9, 0.5, 1.0, 312, 0.78, 1.0, 1.0], [METAL, 220, 10, 0.25, 1.0, 285, 0.62, 0.95, 1.0]]],
	],
	"edgy": [
		["Ice Queen", [[CLOTH | LEATHER | LIGHT, 328, 28, 0.03, 1.0, 204, 0.42, 1.08, 0.92], [METAL, 17, 8, 0.2, 0.5, 212, 0.10, 1.05, 0.95], [HAIR, 350, 14, 0.2, 0.5, 200, 0.25, 1.05, 0.95]]],
		["Night Rose", [[CLOTH, 328, 28, 0.03, 0.17, 270, 0.30, 0.42, 1.1], [CLOTH, 330, 28, 0.17, 1.0, 348, 0.80, 0.85, 1.0], [METAL, 17, 8, 0.2, 0.5, 44, 0.60, 0.95, 1.0], [LEATHER, 10, 10, 0.2, 0.5, 340, 0.40, 0.45, 1.0]]],
		["Spring Meadow", [[CLOTH, 328, 28, 0.03, 0.17, 96, 0.20, 1.08, 0.9], [CLOTH, 330, 28, 0.17, 1.0, 118, 0.46, 1.0, 0.95], [HAIR, 350, 14, 0.2, 0.5, 46, 0.45, 1.05, 0.95]]],
	],
	"duckduck": [
		["Rubber Duck", [[HAIR | CLOTH | FLESH | LEATHER, 255, 16, 0.25, 1.0, 42, 0.95, 1.5, 0.30], [METAL, 43, 10, 0.5, 1.0, 204, 0.66, 1.0, 1.0]]],
		["Swan", [[HAIR | CLOTH | FLESH | LEATHER, 255, 16, 0.25, 1.0, 222, 0.06, 1.32, 0.24]]],
		["Mallard", [[HAIR, 255, 16, 0.25, 1.0, 152, 0.80, 1.0, 0.72], [CLOTH | FLESH | LEATHER, 255, 16, 0.25, 1.0, 30, 0.42, 1.0, 0.55]]],
	],
	"oran": [
		["Air Force", [[CLOTH, 27, 14, 0.5, 1.0, 84, 0.42, 0.62, 1.0], [CLOTH, 202, 16, 0.4, 1.0, 44, 0.62, 1.0, 1.0]]],
		["Golden Wings", [[CLOTH, 27, 14, 0.5, 1.0, 44, 0.07, 1.35, 0.6], [METAL, 215, 40, 0.0, 0.3, 42, 0.72, 1.2, 0.8]]],
		["Pink Elephant", [[FLESH, 222, 30, 0.05, 0.5, 334, 0.38, 1.45, 0.75], [CLOTH, 27, 14, 0.5, 1.0, 262, 0.55, 1.0, 0.95]]],
	],
	"rotem": [
		["Pink Grapefruit", [[CLOTH | LEATHER | LIGHT | HAIR, 49, 10, 0.55, 1.0, 354, 0.68, 1.05, 0.95], [HAIR, 32, 22, 0.0, 0.5, 22, 0.16, 1.05, 0.95]]],
		["Snow Quills", [[HAIR, 32, 22, 0.0, 0.5, 214, 0.12, 1.25, 0.70], [CLOTH | LEATHER | LIGHT | HAIR, 49, 10, 0.55, 1.0, 200, 0.62, 1.0, 1.0]]],
		["Midnight Lime", [[CLOTH | LEATHER | LIGHT | HAIR, 49, 10, 0.55, 1.0, 88, 0.80, 1.0, 1.0], [HAIR, 32, 22, 0.0, 0.5, 262, 0.34, 0.58, 1.1]]],
	],
	"luria": [
		["All Black", [[CLOTH, 217, 24, 0.07, 0.24, 230, 0.16, 0.34, 1.05], [CLOTH | LEATHER, 8, 12, 0.5, 1.0, 44, 0.78, 1.0, 1.0]]],
		["Sunday League", [[CLOTH, 217, 24, 0.07, 0.24, 354, 0.74, 0.92, 1.0], [CLOTH | LEATHER, 8, 12, 0.5, 1.0, 46, 0.85, 1.0, 0.95]]],
		["Mint Condition", [[CLOTH, 217, 24, 0.07, 0.24, 162, 0.42, 1.08, 0.9], [CLOTH | LEATHER, 8, 12, 0.5, 1.0, 326, 0.66, 1.0, 1.0]]],
	],
}


static func checked(hero: String, look: int) -> int:
	return look if LOOKS.has(hero) and look > 0 and look < PER_HERO else 0


static func display_name(hero: String, look: int) -> String:
	return "Original" if checked(hero, look) == 0 else String(LOOKS[hero][look - 1][0])


## Two colours that stand for a look on its button.
static func colors(hero: String, look: int) -> Array[Color]:
	if checked(hero, look) == 0:
		var own: Color = ChampionDB.get_champion(StringName(hero)).color
		return [own, own.darkened(0.55)]
	var rules: Array = LOOKS[hero][look - 1][1]
	var out: Array[Color] = []
	for rule: Array in [rules[0], rules[mini(1, rules.size() - 1)]]:
		out.append(Color.from_hsv(float(rule[5]) / 360.0, rule[6], clampf(0.92 * float(rule[7]), 0.30, 0.95)))
	if rules.size() == 1:
		out[1] = out[0].darkened(0.5)
	return out


## Puts the look on a model that ModelLib has already painted.
static func dress(root: Node, hero: String, look: int) -> void:
	if checked(hero, look) == 0:
		return
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for i: int in range(mesh.mesh.get_surface_count()):
			var paint := mesh.get_surface_override_material(i) as ShaderMaterial
			if paint and paint.shader == ModelLib.HERO_SHADER:
				mesh.set_surface_override_material(i, ModelLib.dyed_material("%s_%d" % [hero, look], LOOKS[hero][look - 1][1], paint))
