class_name PetSpecies
extends RefCounted
## What kind of animal a pet is: its look, size, speeds, home biome and how it is tamed. Read from
## data/pets/<id>.json (see the _comment in data/pets/cat.json). Pure data: PetBody draws it,
## PetBrain moves at its speeds, PetSync takes its treats.
##
## Loading never fails: a missing or bad field gets the cat's value and is listed in `problems`
## (tests check every species file has none).

const DIR := "res://data/pets"
const EARS := ["pointed", "floppy", "round", "long", "horns", "antlers", "crest", "feelers", "pearls", "gills"]
const TAILS := ["long", "short", "bushy", "puff", "rudder", "fan", "fluke", "fin"]
const BUILDS := ["slim", "round", "compact", "sturdy", "sleek", "bird", "moth", "digger", "whale", "shaggy", "stilts", "newt"]
const RIDES := ["snow", "sand", "rock"]
const SNOUTS := ["short", "long", "narrow", "soft", "button", "whiskers", "beak", "fuzzy", "broad"]
const FEET := ["paws", "hooves", "big", "webbed", "claws"]
const GAITS := ["trot", "hop", "waddle", "fly", "flutter"]
const WINGS := ["", "feather", "moth", "flipper"]
const FOLLOW_STYLES := ["beside", "ahead"]
const BIOMES := ["meadow", "grove", "highlands", "coast", "ruinwood", "cave", "lightspire", "storm", "bellhaven", "hoarfell", "sandhallow", "underhaven"]
const TAMING := ["food", "patience", "return", "fetch"]
const NEEDS := {"food": 1.0, "patience": 20.0, "return": 3.0, "fetch": 3.0}
const TEMPERAMENTS := ["curious", "shy", "playful", "calm"]

## S27-4: how many it carries, and what it runs best on.
var seats := 1
var rides := "snow"
var id := "cat"
var name_key := "pet.species.cat"
var default_name_key := "pet.default_name"
var home_biome := "meadow"
## Scales the whole body (1 = a cat).
var size := 1.0
var walk_speed := PetBrain.WALK_SPEED
var run_speed := PetBrain.RUN_SPEED
var jump_velocity := 7.0
var fur := Color("#db8038")
var chest := Color("#f5e0bd")
var eyes := Color("#261f1a")
var nose := Color("#e68c8c")
## Coats: [{fur, chest, eyes}] (Color each). Coat 0 is the look's own fur, chest and eyes; look.coats
## adds more (a wild creature's coat is picked from the seed; a pet keeps its coat for good).
var coats: Array = []
var ears := "pointed"
var tail := "long"
var temperament := "curious"
## Body proportions (PetBody.BUILDS) and how it moves: "trot", "hop" (bounds along) or "waddle".
var build := "slim"
var gait := "trot"
## S5-7: the face and the feet (PetShape): a cat's "short" snout, a dog's "long", a goat's "narrow", a
## hopper's "soft" or a moss puff's "button"; "paws", "hooves" or "big" hind feet.
var snout := "short"
var feet := "paws"
## S5-8: "feather" or "moth" wings, "flipper" (S24-4), or none. With wings it drifts down from any height unhurt.
var wings := ""
## S25-4: how high its back is, in blocks, for its person to ride on it (RideSync); 0: it is not ridden.
var saddle := 0.0
## At home in the water: it follows its person across, quicker than others, and fetches from it.
var swims := false
## Wild: lives only on ground this many blocks or more above the sea (a sea bird on its cliffs).
var high_ground := 0
## Wild: lives only this many blocks above the sea or lower (a shore creature on its beach).
var low_ground := 999
## What it brings its thrower from the water after a good game of fetch, or "".
var gift := ""
## Glows softly at night, in glow_color.
var glows := false
var glow_color := Color("#a6e07a")
## S8-8: small crystals along its back, of this colour. With them it glows by day too.
var has_crystals := false
var crystals := Color("#8fe3ff")
## Horns (when ears is "horns") are this colour; a mane is a fluffy ruff of the chest colour (S4-7).
var horn_color := Color("#d9ccb0")
var mane := false
## Wild: how often it is picked for a home (relative to the other species in its biome), how many
## live together (a pack of dogs), and whether it wanders towards lanterns at night.
var wild_weight := 1.0
var pack := 1
var drawn_to_light := false
## S3-14: curls up in a free cat bed near by when it has nothing to do ("sleeps_in_beds": true).
var sleeps_in_beds := false
## Tamed: "beside" (stays near you) or "ahead" (trots on ahead and checks back).
var follow_style := "beside"
var taming_method := "food"
## How much a time-taking method needs: seconds for "patience", different days for "return", good
## games for "fetch" (taming.needs; NEEDS gives the default for each).
var taming_needs := 1.0
## Items this pet loves (held out with E: a treat).
var treats: Array[String] = ["catnip"]
## S6-5: the food it loves best, for a kind with no treats (won over by play).
var favourite := ""
## What was missing or wrong in the file (empty for a good file).
var problems: Array[String] = []


## The species in data/pets/<id>.json, or the cat's values (with a problem listed) if there is none.
static func load_id(species_id: String) -> PetSpecies:
	return from_dict(JsonUtil.read_file(DIR.path_join(species_id + ".json")), species_id)


## Every species in data/pets: id -> PetSpecies.
static func load_all(dir_path: String = DIR) -> Dictionary:
	var out := {}
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for file_name in dir.get_files():
		if file_name.ends_with(".json"):
			var s := from_dict(JsonUtil.read_file(dir_path.path_join(file_name)), file_name.get_basename())
			out[s.id] = s
	return out


## A species from a parsed file. `expected_id`: the file's name, which must match its "id".
static func from_dict(raw: Variant, expected_id: String = "") -> PetSpecies:
	var s := PetSpecies.new()
	if not raw is Dictionary:
		s.problems.append("not a JSON object")
		if expected_id != "":
			s.id = expected_id
		return s
	var d: Dictionary = raw
	if int(JsonUtil.int_or(d.get("format_version"), 0)) != 1:
		s.problems.append("format_version must be 1")
	s.id = s._text(d, "id", s.id)
	if expected_id != "" and s.id != expected_id:
		s.problems.append("id %s does not match its file name %s" % [s.id, expected_id])
	s.name_key = s._string_key(d, "name_key", s.name_key)
	s.default_name_key = s._string_key(d, "default_name_key", s.default_name_key)
	s.home_biome = s._choice(d, "home_biome", BIOMES, s.home_biome)
	s.size = s._number(d, "size", s.size, 0.3, 3.0)
	var speeds: Dictionary = d.get("speeds") if d.get("speeds") is Dictionary else {}
	if speeds.is_empty():
		s.problems.append("speeds missing")
	s.walk_speed = s._number(speeds, "walk", s.walk_speed, 1.0, 12.0)
	s.run_speed = s._number(speeds, "run", s.run_speed, s.walk_speed, 16.0)
	s.jump_velocity = s._number(d, "jump_velocity", s.jump_velocity, 4.0, 12.0)
	var look: Dictionary = d.get("look") if d.get("look") is Dictionary else {}
	if look.is_empty():
		s.problems.append("look missing")
	s.fur = s._color(look, "fur", s.fur)
	s.chest = s._color(look, "chest", s.chest)
	s.eyes = s._color(look, "eyes", s.eyes)
	s.nose = s._color(look, "nose", s.nose)
	s.coats = [{"fur": s.fur, "chest": s.chest, "eyes": s.eyes}]
	if look.get("coats") is Array:
		for c: Variant in (look.coats as Array).slice(0, 16):
			if c is Dictionary:
				s.coats.append({"fur": s._color(c, "fur", s.fur), "chest": s._color(c, "chest", s.chest),
					"eyes": s._color(c, "eyes", s.eyes) if c.has("eyes") else s.eyes})
	s.ears = s._choice(look, "ears", EARS, s.ears)
	s.tail = s._choice(look, "tail", TAILS, s.tail)
	s.temperament = s._choice(d, "temperament", TEMPERAMENTS, s.temperament)
	# Optional (S3-8): a file without them is a cat-like walker.
	if look.has("build"):
		s.build = s._choice(look, "build", BUILDS, s.build)
	if look.has("snout"):
		s.snout = s._choice(look, "snout", SNOUTS, s.snout)
	if look.has("feet"):
		s.feet = s._choice(look, "feet", FEET, s.feet)
	if look.has("wings"):
		s.wings = s._choice(look, "wings", WINGS, s.wings)
	s.swims = _yes(d, "swims")
	if d.has("saddle"):
		s.saddle = s._number(d, "saddle", 0.0, 0.3, 2.5)
	if d.has("seats"):
		s.seats = int(s._number(d, "seats", 1.0, 1.0, 2.0))
	if d.has("rides"):
		s.rides = s._choice(d, "rides", RIDES, s.rides)
	if d.has("gait"):
		s.gait = s._choice(d, "gait", GAITS, s.gait)
	if d.has("follow_style"):
		s.follow_style = s._choice(d, "follow_style", FOLLOW_STYLES, s.follow_style)
	if look.has("horn"):
		s.horn_color = s._color(look, "horn", s.horn_color)
	s.mane = _yes(look, "mane")
	if look.has("glow"):
		s.glows = true
		s.glow_color = s._color(look, "glow", s.glow_color)
	if look.has("crystals"):
		s.has_crystals = true
		s.crystals = s._color(look, "crystals", s.crystals)
	var wild: Dictionary = d.get("wild") if d.get("wild") is Dictionary else {}
	if wild.has("weight"):
		s.wild_weight = s._number(wild, "weight", 1.0, 0.1, 10.0)
	if wild.has("pack"):
		s.pack = int(s._number(wild, "pack", 1.0, 1.0, WildSpawner.PACK_MAX))
	if wild.has("high_ground"):
		s.high_ground = int(s._number(wild, "high_ground", 0.0, 0.0, 60.0))
	if wild.has("low_ground"):
		s.low_ground = int(s._number(wild, "low_ground", 999.0, 0.0, 999.0))
	s.drawn_to_light = _yes(wild, "drawn_to_light")
	s.sleeps_in_beds = _yes(d, "sleeps_in_beds")
	var taming: Dictionary = d.get("taming") if d.get("taming") is Dictionary else {}
	s.taming_method = s._choice(taming, "method", TAMING, s.taming_method)
	s.taming_needs = NEEDS[s.taming_method]
	if taming.has("needs"):
		s.taming_needs = s._number(taming, "needs", s.taming_needs, 1.0, 600.0)
	if taming.get("gift") is String:
		s.gift = taming.gift
	if d.get("favourite") is String:
		s.favourite = d.favourite
	var t: Variant = taming.get("treats")
	if t is Array:
		s.treats.clear()
		for item: Variant in t:
			if item is String and item != "":
				s.treats.append(item)
	else:
		s.problems.append("taming.treats missing")
	return s


## Coat `index` ({fur, chest, eyes}); out-of-range indexes give coat 0.
func coat(index: int) -> Dictionary:
	if coats.is_empty():
		return {"fur": fur, "chest": chest, "eyes": eyes}
	return coats[index] if index >= 0 and index < coats.size() else coats[0]


## Only a real `true` counts.
static func _yes(d: Dictionary, field: String) -> bool:
	var v: Variant = d.get(field)
	return v is bool and v


func _text(d: Dictionary, field: String, fallback: String) -> String:
	var v: Variant = d.get(field)
	if v is String and v != "":
		return v
	problems.append("%s missing" % field)
	return fallback


func _string_key(d: Dictionary, field: String, fallback: String) -> String:
	var key := _text(d, field, fallback)
	if not Strings.has(key):
		problems.append("%s %s is not in data/strings.json" % [field, key])
		return fallback
	return key


func _choice(d: Dictionary, field: String, allowed: Array, fallback: String) -> String:
	var v: Variant = d.get(field)
	if v is String and v in allowed:
		return v
	problems.append("%s must be one of %s" % [field, allowed])
	return fallback


func _number(d: Dictionary, field: String, fallback: float, lo: float, hi: float) -> float:
	var v: Variant = d.get(field)
	if (v is float or v is int) and float(v) >= lo and float(v) <= hi:
		return float(v)
	problems.append("%s must be a number from %s to %s" % [field, lo, hi])
	return fallback


func _color(d: Dictionary, field: String, fallback: Color) -> Color:
	var v: Variant = d.get(field)
	if v is String and v.begins_with("#") and Color.html_is_valid(v):
		return Color(v)
	problems.append("look.%s must be a #rrggbb colour" % field)
	return fallback
