class_name Crafter
extends RefCounted
## Data-driven crafting (data/recipes.json). HOST-AUTHORITATIVE.
## craft() is atomic: either all inputs are consumed and all outputs added, or nothing changes.
##
## stations: Array of station names currently available to the player (e.g. ["workbench"]).
## The "hand" station is always available.

var registry: ItemRegistry
var recipes: Dictionary = {} # recipe id -> {id, station, inputs, outputs, season}
## S6-10: the season it is now ("christmas" or ""): a recipe with a "season" can be made only then.
var season := ""


static func load_file(p_registry: ItemRegistry, path: String = "res://data/recipes.json") -> Crafter:
	var c := Crafter.new()
	c.registry = p_registry
	var data: Variant = JsonUtil.read_file(path)
	if data is Dictionary and data.get("recipes") is Array:
		for r in data["recipes"]:
			if r is Dictionary and r.get("id") is String:
				c.recipes[r["id"]] = {
					"id": r["id"],
					"station": str(r.get("station", "hand")),
					"season": str(r.get("season", "")),
					"category": str(r.get("category", "")),
					"inputs": _counts(r.get("inputs")),
					"outputs": _counts(r.get("outputs")),
				}
	else:
		push_error("Crafter: cannot read %s" % path)
	return c


func recipe_ids() -> Array:
	return recipes.keys()


## False for a recipe of another season.
func in_season(recipe_id: String) -> bool:
	return recipes[recipe_id].season in ["", season]


## Empty string if craftable, else: unknown_recipe | out_of_season | bad_amount | missing_station | missing_items | no_space
func can_craft(inv: Inventory, recipe_id: String, stations: Array = [], times: int = 1) -> String:
	if not recipes.has(recipe_id):
		return "unknown_recipe"
	if not in_season(recipe_id):
		return "out_of_season"
	if times < 1 or times > 999:
		return "bad_amount"
	var r: Dictionary = recipes[recipe_id]
	if r["station"] != "hand" and not stations.has(r["station"]):
		return "missing_station"
	for item in r["inputs"]:
		if inv.count(item) < int(r["inputs"][item]) * times:
			return "missing_items"
	var sim := inv.duplicate_inventory()
	for item in r["inputs"]:
		sim.remove(item, int(r["inputs"][item]) * times)
	for item in r["outputs"]:
		if sim.add(item, int(r["outputs"][item]) * times) > 0:
			return "no_space"
	return ""


## Result: {ok, error, outputs: {item: count}}.
func craft(inv: Inventory, recipe_id: String, stations: Array = [], times: int = 1) -> Dictionary:
	var err := can_craft(inv, recipe_id, stations, times)
	if err != "":
		return {"ok": false, "error": err, "outputs": {}}
	var r: Dictionary = recipes[recipe_id]
	for item in r["inputs"]:
		inv.remove(item, int(r["inputs"][item]) * times)
	var outputs := {}
	for item in r["outputs"]:
		var n := int(r["outputs"][item]) * times
		inv.add(item, n)
		outputs[item] = n
	return {"ok": true, "error": "", "outputs": outputs}


## What `inv` still lacks to craft `recipe_id` once: {item: how many more}. Empty when it has it all.
func missing_items(inv: Inventory, recipe_id: String) -> Dictionary:
	var out := {}
	var r: Dictionary = recipes.get(recipe_id, {})
	for item: String in r.get("inputs", {}):
		var short := int(r.inputs[item]) - inv.count(item)
		if short > 0:
			out[item] = short
	return out


func craftable_recipes(inv: Inventory, stations: Array = []) -> Array:
	var out: Array = []
	for id in recipes:
		if can_craft(inv, id, stations) == "":
			out.append(id)
	out.sort()
	return out


## Data problems (unknown items, empty recipes...). Empty array = data is sound. Used by tests.
func validate() -> Array[String]:
	var problems: Array[String] = []
	for id in recipes:
		var r: Dictionary = recipes[id]
		if r["inputs"].is_empty() or r["outputs"].is_empty():
			problems.append("%s: needs at least one input and one output" % id)
		for side in ["inputs", "outputs"]:
			for item in r[side]:
				if not registry.has_item(item):
					problems.append("%s: unknown item '%s' in %s" % [id, item, side])
				if int(r[side][item]) < 1:
					problems.append("%s: non-positive amount for '%s'" % [id, item])
	return problems


static func _counts(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			if k is String:
				out[k] = JsonUtil.int_or(v[k], 0)
	return out
