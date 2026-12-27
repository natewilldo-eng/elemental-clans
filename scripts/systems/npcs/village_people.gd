class_name VillagePeople
extends RefCounted
## S5-12: who lives in a village, from the templates in data/npcs/village/people.json and the seed: the same
## names, roles, looks and lines on every PC, so none of it is sent. Each is an NPC dictionary as in data/npcs
## (NPCLoader), with "look" (NpcBody) and "location" (what the dialogue is told) added. Main thread only.

const PATH := "res://data/npcs/village/people.json"
## S16-1: what people are like (deadpan, gloomy, a boaster, ...): how they talk, whatever their trade.
const MANNERS := "res://data/npcs/village/manners.json"
## How many of the lines everyone may say each person has: most of what somebody says is their own.
const SHARED := {"greet": 1, "chat": 2, "farewell": 1}
## How far away a place may be for people to speak of it (blocks), and how many they know.
const KNOWN_REACH := 700.0
const KNOWN := 4

const SKINS: Array[Color] = [Color(0.96, 0.82, 0.69), Color(0.88, 0.7, 0.54), Color(0.76, 0.56, 0.4), Color(0.58, 0.4, 0.28), Color(0.42, 0.28, 0.2)]
const HAIRS: Array[Color] = [Color(0.18, 0.12, 0.09), Color(0.36, 0.22, 0.12), Color(0.6, 0.4, 0.2), Color(0.82, 0.68, 0.42), Color(0.62, 0.28, 0.14), Color(0.78, 0.77, 0.74)]
const CLOTHS: Array[Color] = [Color(0.72, 0.36, 0.28), Color(0.3, 0.46, 0.58), Color(0.42, 0.54, 0.3), Color(0.8, 0.62, 0.28), Color(0.52, 0.36, 0.52), Color(0.82, 0.76, 0.64), Color(0.3, 0.52, 0.48)]
const GREY := Color(0.78, 0.77, 0.74)
const DARKS: Array[Color] = [Color(0.3, 0.25, 0.2), Color(0.24, 0.27, 0.34), Color(0.34, 0.3, 0.24), Color(0.26, 0.3, 0.24)]

static var _data: Dictionary = {}
static var _manners: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d: Variant = JsonUtil.read_file(PATH)
		if d is Dictionary:
			_data = d
		else:
			push_error("VillagePeople: cannot read %s" % PATH)
	return _data


## name -> {persona, wear, greet, chat, farewell, asks, thanks}.
static func manners() -> Dictionary:
	if _manners.is_empty():
		var d: Variant = JsonUtil.read_file(MANNERS)
		if d is Dictionary and d.get("manners") is Dictionary:
			_manners = d.manners
		else:
			push_error("VillagePeople: cannot read %s" % MANNERS)
	return _manners


static func _pick(list: Array, world_seed: int, c: Vector2i, k: int) -> Variant:
	return list[int(TerrainGenerator.roll(world_seed ^ (0x9e0b1e + k * 131), c.x, c.y) * list.size()) % list.size()]


## The name of the village at `center`, in `biome`.
static func village_name(world_seed: int, center: Vector2i, biome: String) -> String:
	var style := Villages.style_of(biome)
	if data().is_empty():
		return ""
	var first: String = _pick(data().village_first[style], world_seed, center, 1)
	return first + str(_pick(data().village_last[style], world_seed, center, 2))


## Everyone in the village `p` (a Regions place), in the order of its npc_spot markers.
static func people(world_seed: int, p: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := data()
	if d.is_empty():
		return out
	var known := places_known(world_seed, p)
	var taken: Array[String] = []  # names and roles already given
	for i in Villages.people_count(world_seed, p.center):
		out.append(person(world_seed, p, i, Villages.work_of(p.biome, i), taken, known))
	var names := first_names(out)
	for one in out:
		among(one, names)
	return out


static func first_names(people_here: Array[Dictionary]) -> Array[String]:
	var out: Array[String] = []
	for one in people_here:
		out.append(str(one.display_name).get_slice(" ", 0))
	return out


## Has `npc` (as person() gives them) tease their neighbours by name ({other} in their lines); `names`: the first names of who lives
## there. With nobody else about, they do not say those lines.
static func among(npc: Dictionary, names: Array[String]) -> void:
	var own := str(npc.display_name).get_slice(" ", 0)
	var others := names.filter(func(n: String) -> bool: return n != own)
	for situation: String in npc.fallback_lines:
		var said: Array = []
		for line: String in npc.fallback_lines[situation]:
			if not line.contains("{other}"):
				said.append(line)
			elif not others.is_empty():
				said.append(line.replace("{other}", others[absi(hash(own + line)) % others.size()]))
		npc.fallback_lines[situation] = said


## Person `i` of village `p`, who works at `work`: named and employed as nobody in `taken` is (which they join). A town (S15-1, TownFolk)
## has its own name, `called`, and `own` words: "everyone" and "persona" in place of the villages'.
static func person(world_seed: int, p: Dictionary, i: int, work: String, taken: Array[String], known: Array, called: String = "", own: Dictionary = {}) -> Dictionary:
	var d := data()
	var c: Vector2i = p.center
	var village := called if not own.is_empty() else village_name(world_seed, c, p.biome)
	if not d.is_empty():
		var k := (i + 1) * 40
		var given := _untaken(d.given, taken, world_seed, c, k)
		var full := "%s %s" % [given, _pick(d.family, world_seed, c, k + 1)]
		var fitting := (d.roles as Dictionary).keys().filter(func(r: String) -> bool: return d.roles[r].at == work)
		var role: Dictionary = d.roles[_untaken(fitting, taken, world_seed, c, k + 2)]
		var manner := _untaken(manners().keys(), taken, world_seed, c, k + 9)
		var like: Dictionary = manners()[manner]
		var words := {"name": full, "role": role.name, "village": village, "trait": _pick(d.traits, world_seed, c, k + 3)}
		var lines := {}
		for situation: String in ["greet", "chat", "farewell"]:
			var shared: Array = own.get("everyone", d.everyone)[situation]
			var some: Array = []
			for j: int in SHARED[situation]:
				some.append(shared[(i * int(SHARED[situation]) + j) % shared.size()])
			lines[situation] = ((like[situation] as Array) + (role[situation] as Array) + some).map(func(l: String) -> String: return l.format(words))
		var knowledge: Array = ["You live in %s and work as its %s." % [village if own.is_empty() else "this town", role.name], "The lanterns in the square keep the dark mist out of the village." if own.is_empty() else "The lights in the square keep the dark mist out of the town."]
		for j in known.size():
			var line: String = d.nearby[(i + j) % (d.nearby as Array).size()]
			line = line.format(known[j])
			if (i + j) % 2 == 0:
				(lines.chat as Array).append(line[0].to_upper() + line.substr(1))
			knowledge.append("About %s steps to the %s is %s." % [known[j].distance, known[j].direction, known[j].place])
		var look := with_figure({"skin": _pick(SKINS, world_seed, c, k + 4), "hair": _pick(HAIRS, world_seed, c, k + 5), "tunic": _pick(CLOTHS, world_seed, c, k + 6),
				"cloak": _pick(CLOTHS, world_seed, c, k + 7).darkened(0.3), "trousers": _pick(DARKS, world_seed, c, k + 8), "boots": Color(0.24, 0.17, 0.12)}, full.get_slice(" ", 0), world_seed, c, 5000 + i * 10)
		look["wear"] = (role.get("wear", []) as Array) + (like.wear as Array)
		return {
			"id": "%s_%d" % [p.id, i],
			"display_name": full,
			"role": role.name,
			"default_emotion": role.emotion,
			"persona_prompt": "%s %s Stay in that character: be witty and a little sarcastic, tease gently, and never be unkind." % [str(own.get("persona", d.persona)).format(words), like.persona],
			"manner": manner,
			"knowledge": knowledge,
			"fallback_lines": lines,
			"sleepy": d.sleepy,
			"location": "the village of %s" % village if own.is_empty() else "an old city that travelers have brought back to life",
			"look": look,
		}
	return {}


## `look` (the colours of the person called `given`) with what S5-40 added: a woman or a man, as the name says ("women" and
## "men" in people.json; either for the rest), eyes, a hair style, an outfit and now and then a beard. `k`: as in _pick.
static func with_figure(look: Dictionary, given: String, world_seed: int, c: Vector2i, k: int) -> Dictionary:
	var out := look.duplicate()
	var either: String = _pick(["boy", "girl"], world_seed, c, k)
	out["figure"] = "girl" if given in data().women else ("boy" if given in data().men else either)
	var suits: Dictionary = PlayerLook.SUITS[out.figure]
	out["style"] = PlayerLook.CHOICES.style[_pick(suits.style, world_seed, c, k + 1)]
	out["outfit"] = PlayerLook.CHOICES.outfit[_pick(suits.outfit, world_seed, c, k + 2)]
	out["eyes"] = _pick((PlayerLook.COLORS.eyes as Array).slice(0, 6), world_seed, c, k + 3)
	out["beard"] = out.figure == "boy" and _pick([true, false, false], world_seed, c, k + 4)
	# S16-1: most are grown up, some of them old, and no two of a height.
	var age := TerrainGenerator.roll(world_seed ^ (0x9e0b1e + (k + 5) * 131), c.x, c.y)
	if age > 0.3:
		out.figure = "woman" if out.figure == "girl" else "man"
		suits = PlayerLook.SUITS[out.figure]
		out.style = PlayerLook.CHOICES.style[_pick(suits.style, world_seed, c, k + 1)]
		out.outfit = PlayerLook.CHOICES.outfit[_pick((suits.outfit as Array).filter(func(o: int) -> bool: return o <= 4), world_seed, c, k + 2)]
		out.beard = PlayerLook.CHOICES.beard[_pick([0, 0, 1, 2, 3], world_seed, c, k + 4)] if out.figure == "man" else "none"
	if age > 0.92:
		out["hair"] = GREY
	out["tall"] = lerpf(0.9, 1.07, TerrainGenerator.roll(world_seed ^ (0x9e0b1e + (k + 6) * 131), c.x, c.y))
	return out


## One of `list` not yet in `taken` (which it joins); any of them once all are.
static func _untaken(list: Array, taken: Array[String], world_seed: int, c: Vector2i, k: int) -> String:
	var from := list.find(_pick(list, world_seed, c, k))
	for step in list.size():
		var one: String = list[(from + step) % list.size()]
		if not taken.has(one):
			taken.append(one)
			return one
	return list[from]


## The places the people of village `p` speak of, the nearest first: [{place, direction, distance}], ready to
## put into a line.
static func places_known(world_seed: int, p: Dictionary) -> Array:
	var c := Vector2(p.center)
	var near: Array = Regions.places_near(world_seed, c, KNOWN_REACH).filter(func(o: Dictionary) -> bool: return o.built and o.id != p.id)
	near.append_array(Ruins.hearts_near(world_seed, c, KNOWN_REACH))
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := c.distance_squared_to(a.center)
		var db := c.distance_squared_to(b.center)
		return da < db or (da == db and str(a.id) < str(b.id)))
	var out: Array = []
	var kinds := {}
	for o: Dictionary in near:
		if kinds.has(o.name_key) and o.get("kind", "") != Regions.VILLAGE:
			continue  # (one waterfall is enough to talk about)
		kinds[o.name_key] = true
		var to := Vector2(o.center) - c
		var place := Strings.t("village.known.village", {"name": village_name(world_seed, o.center, o.biome)}) if o.get("kind", "") == Regions.VILLAGE \
			else Strings.t("village.known.place", {"name": Strings.t(o.name_key)})
		out.append({"place": place, "direction": Strings.t(CompassMath.direction_key(Vector3(to.x, 0, to.y))), "distance": str(roundi(to.length() / 50.0) * 50)})
		if out.size() >= KNOWN:
			break
	return out
