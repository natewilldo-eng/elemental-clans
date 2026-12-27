extends "res://tests/base_test.gd"

## S2-9: the elemental tools. Air (Breeze Fan) pushes a player or the cat and lets you glide; Light
## (Dawn Lens) makes the tower's carving glow for everyone nearby. The host checks every use, and
## the carving can still be read up close without the lens.

const SEED := 12345
const CARVING := "watchtower/carving"


class FakePlayer extends Node3D:
	var pushes: Array = []
	func push(impulse: Vector3) -> void:
		pushes.append(impulse)


func test_tools_are_crafted_at_the_workbench() -> void:
	var reg := ItemRegistry.load_file()
	assert_eq(reg.tool_kind("breeze_fan"), "air")
	assert_eq(reg.tool_kind("dawn_lens"), "light")
	assert_eq(reg.tool_kind("planks"), "")
	assert_eq(reg.block_id("breeze_fan"), -1, "tools are not placed")
	assert_eq(ItemRegistry.from_dict({"items": {"x": {"tool": "fire"}}}).tool_kind("x"), "", "only known kinds")
	var crafter := Crafter.load_file(reg)
	for id in ["breeze_fan", "dawn_lens"]:
		assert_eq(crafter.recipes[id].station, "workbench", id)


func test_gliding_needs_the_fan_space_and_a_real_fall() -> void:
	var g := func(on_floor: bool, vy: float, jump: bool, fan: bool, already := false) -> bool:
		return PlayerController.should_glide(on_floor, vy, jump, fan, already)
	assert_true(g.call(false, -6.0, true, true), "falling, holding Space and the fan")
	assert_false(g.call(false, -6.0, true, false), "no fan")
	assert_false(g.call(false, -6.0, false, true), "not holding Space")
	assert_false(g.call(true, -6.0, true, true), "on the ground")
	assert_false(g.call(false, -1.0, true, true), "an ordinary jump stays a jump")
	assert_true(g.call(false, -1.0, true, true, true), "but a glide carries on")
	assert_false(g.call(false, 2.0, true, true, true), "rising")
	# A long glide lands softly: no stagger at the glide's top speed.
	assert_eq(PlayerController.landing_strength(PlayerController.GLIDE_FALL_SPEED), 0.0)


func test_a_player_glides_and_is_pushed() -> void:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	assert_false(p.get_node("Sync").replication_config.get_properties().find(NodePath(".:gliding")) < 0, "gliding is synced")
	p.waiting_for_ground = true
	p.push(Vector3(9, 3.5, 0))
	assert_eq(p.push_velocity, Vector3(9, 0, 0))
	assert_eq(p.velocity.y, 3.5, "a little lift")
	assert_false(p.waiting_for_ground)
	p.gliding = true
	assert_true(p._kite.visible, "everyone sees the kite while the flag is set")
	p.respawn()
	assert_eq([p.gliding, p.push_velocity], [false, Vector3.ZERO])
	assert_false(p._kite.visible)
	p.free()
	var flat := ElementSync.push_impulse(Vector3(0, -0.5, -1).normalized())
	assert_near(Vector2(flat.x, flat.z).length(), ElementSync.PUSH_SPEED, 0.001, "along the ground")
	assert_near(flat.z, -ElementSync.PUSH_SPEED, 0.001)
	var dist := ElementSync.PUSH_SPEED * ElementSync.PUSH_SPEED / (2.0 * ElementSync.PUSH_DECAY)
	assert_true(dist > 2.5 and dist < 4.5, "a few blocks, not a launch (%.1f)" % dist)


func _host() -> Dictionary:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	host.add_child(c)
	c.inventories[1] = c.inventory
	c.inventories[2] = Inventory.new(reg)
	var me := FakePlayer.new()
	var guest := FakePlayer.new()
	host.add_child(me)
	host.add_child(guest)
	var structures := StructureSync.new()
	host.add_child(structures)
	structures.setup(SEED, c, 1)
	var e := ElementSync.new()
	e.player_for = func(id: int) -> Node3D: return {1: me, 2: guest}.get(id)
	e.local_player = func() -> Node3D: return me
	var sent: Array = []
	e.transport = func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	host.add_child(e)
	e.setup(c, structures, null, 1)
	var mm := host.get_node("/root/MultiplayerManager")
	mm.players[1] = {"name": "Host"}
	mm.players[2] = {"name": "Guest"}
	return {"c": c, "me": me, "guest": guest, "s": structures, "e": e, "sent": sent, "mm": mm}


func _free(h: Dictionary) -> void:
	h.mm.players.erase(1)
	h.mm.players.erase(2)
	for k in ["e", "s", "me", "guest", "c"]:
		h[k].free()


func test_the_host_checks_every_use() -> void:
	var h := _host()
	var e: ElementSync = h.e
	assert_eq(e.handle_use(2, "breeze_fan", Vector3.FORWARD, 0).error, "no_tool", "you need the fan")
	h.c.inventories[2].add("breeze_fan", 1)
	assert_eq(e.handle_use(2, "planks", Vector3.FORWARD, 0).error, "not_a_tool")
	assert_eq(e.handle_use(2, "breeze_fan", Vector3.ZERO, 0).error, "malformed")
	assert_eq(e.handle_use(2, "breeze_fan", "up", 0).error, "malformed")
	assert_eq(e.handle_use(2, 5, Vector3.FORWARD, 0).error, "malformed")
	assert_eq(e.handle_use(9, "breeze_fan", Vector3.FORWARD, 0).error, "no_tool")
	h.c.inventories[9] = Inventory.new(h.c.registry)
	h.c.inventories[9].add("breeze_fan", 1)
	assert_eq(e.handle_use(9, "breeze_fan", Vector3.FORWARD, 0).error, "no_player")
	assert_true(e.handle_use(2, "breeze_fan", Vector3.FORWARD, 0).ok)
	assert_eq(e.handle_use(2, "breeze_fan", Vector3.FORWARD, 300).error, "too_fast")
	assert_true(e.handle_use(2, "breeze_fan", Vector3.FORWARD, 1000).ok)
	_free(h)


func test_a_gust_pushes_whoever_is_in_front() -> void:
	var h := _host()
	var e: ElementSync = h.e
	h.c.inventories[2].add("breeze_fan", 1)
	h.c.inventory.add("breeze_fan", 1)
	h.me.global_position = Vector3(0, 40, 0)
	h.guest.global_position = Vector3(0, 40, 4)
	# The guest faces the host (-z) and fans: the host's own player is pushed, here on the host.
	var r: Dictionary = e.handle_use(2, "breeze_fan", Vector3.FORWARD, 0)
	assert_eq(r.target, 1)
	assert_eq(h.me.pushes, [ElementSync.push_impulse(Vector3.FORWARD)])
	assert_eq(h.sent, [[2, &"air_gust", [Vector3(0, 41.6, 4), Vector3.FORWARD]]], "every other peer sees the gust")
	h.sent.clear()
	# The host fans the guest: the guest's own peer moves them.
	r = e.handle_use(1, "breeze_fan", Vector3.BACK, 0)
	assert_eq(r.target, 2)
	assert_eq(h.sent[0], [2, &"air_push", [ElementSync.push_impulse(Vector3.BACK), "Host"]])
	h.sent.clear()
	# Looking away or too far: only the gust.
	assert_eq(e.handle_use(1, "breeze_fan", Vector3.RIGHT, 1000).target, "")
	h.guest.global_position = Vector3(0, 40, 9)
	assert_eq(e.handle_use(1, "breeze_fan", Vector3.BACK, 2000).target, "")
	# On the guest's peer the push lands on their own player and says who sent it.
	var told: Array = []
	e.pushed.connect(func(who: String) -> void: told.append(who))
	e.air_push(Vector3(0, 3.5, 9), "Host")
	e.air_push(Vector3(500, 0, 0), "Host")  # nonsense from a bad packet is ignored
	assert_eq(told, ["Host"])
	_free(h)


func test_a_gust_nudges_the_cat() -> void:
	var h := _host()
	var pet := PetSync.new()
	pet.player_for = h.e.player_for
	host.add_child(pet)
	pet.setup(h.c, Vector3(0, 40, 0), null, 1)
	h.e.pet = pet
	h.c.inventory.add("breeze_fan", 1)
	pet.cat.global_position = Vector3(3, 40, 0)
	h.me.global_position = Vector3(0, 39, 0)
	var r: Dictionary = h.e.handle_use(1, "breeze_fan", Vector3.RIGHT, 0)
	assert_eq(r.target, "pet:" + pet.first.id)
	assert_eq(pet.cat._push, Vector3(ElementSync.PUSH_SPEED, 0, 0))
	pet.free()
	_free(h)


func test_light_reveals_the_carving_for_everyone_nearby() -> void:
	var h := _host()
	var e: ElementSync = h.e
	var s: StructureSync = h.s
	assert_true(s.spots.has(CARVING), "the tower has its carving")
	var center: Vector3 = s.spots[CARVING].center
	h.c.inventory.add("dawn_lens", 1)
	h.me.global_position = center + Vector3(20, -1.6, 0)
	assert_true(e.handle_use(1, "dawn_lens", Vector3.FORWARD, 0).ok)
	assert_false(s.revealed.has(CARVING), "too far away")
	h.me.global_position = center + Vector3(3, -1.6, 0)
	var glowing: Array = []
	s.inscription_revealed.connect(func(k: String) -> void: glowing.append(k))
	h.sent.clear()
	assert_true(e.handle_use(1, "dawn_lens", Vector3.FORWARD, 5000).ok)
	assert_true(s.revealed.has(CARVING), "light makes it glow")
	assert_eq(glowing, [CARVING])
	assert_eq(h.sent, [[2, &"light_shone", [center + Vector3(3, 0, 0)]]], "and every other peer shows it")
	assert_eq(e.handle_use(1, "dawn_lens", Vector3.FORWARD, 5500).error, "too_fast")
	# It fades after a while, and can be lit again.
	s._process(StructureSync.REVEAL_SECONDS + 1.0)
	assert_false(s.revealed.has(CARVING))
	_free(h)


func test_the_carving_can_be_read_without_the_lens() -> void:
	var reg := ItemRegistry.load_file()
	var c := BuildingController.new()
	c.setup(SEED, reg, Inventory.new(reg))
	var s := StructureSync.new()
	host.add_child(s)
	s.setup(SEED, c, 0)
	var spot: Dictionary = s.spots[CARVING]
	var center: Vector3 = spot.center
	var look := func(from: Vector3) -> Dictionary: return s.spot_in_view(from, (center - from).normalized())
	assert_eq(look.call(center + Vector3(0, 0, 1.8)).get("key"), CARVING, "up close, careful looking finds it")
	assert_eq(look.call(center + Vector3(0, 0, 3.5)), {}, "from further it is too faint")
	assert_eq(InteractPrompt.prompt_text(spot, false), Strings.t("ui.interact.read_faint"))
	s.reveal_near(center, ElementSync.LIGHT_RANGE)
	assert_eq(look.call(center + Vector3(0, 0, 3.5)).get("key"), CARVING, "glowing, it is seen from across the lookout")
	assert_eq(InteractPrompt.prompt_text(spot, true), Strings.t("ui.interact.read_carving"))
	# It sits in the open lookout, on the hidden room's wall, and points the way.
	var tower := StructurePlacer.structure(StructurePlacer.WATCHTOWER)
	var m: Dictionary = spot.marker
	var cell := Vector3i(m.pos[0], m.pos[1], m.pos[2])
	assert_eq(tower.block_at(cell), TerrainGenerator.AIR)
	assert_true(tower.block_at(cell + Vector3i(0, 0, -1)) != TerrainGenerator.AIR, "carved on a wall")
	var forbidden: Array = load("res://tests/test_dialogue.gd").FORBIDDEN_IP_WORDS
	for k in ["title", "text"]:
		assert_true(Strings.has(str(m[k])))
		for w in forbidden:
			assert_false(Strings.t(str(m[k])).to_lower().contains(w))
	assert_true(Strings.t(str(m.text)).to_lower().contains("roof"), "it points to the way in")
	s.free()
	c.free()


func test_an_opened_chest_does_not_say_empty_while_its_contents_show() -> void:
	var chest := {"type": "chest", "key": "tower_chest"}
	assert_true(InteractPrompt.waits_for_message(chest, "tower_chest", true), "the found message first")
	assert_false(InteractPrompt.waits_for_message(chest, "tower_chest", false), "then the prompt")
	assert_false(InteractPrompt.waits_for_message(chest, "", true), "another message: the prompt shows")
	assert_false(InteractPrompt.waits_for_message({"type": "chest", "key": "other"}, "tower_chest", true))


## S14-1: the hand bell: everybody hears it, and the ringer's own pets that sat get up.
func test_a_hand_bell_calls_your_pets() -> void:
	var h := _host()
	var e: ElementSync = h.e
	var pet := PetSync.new()
	host.add_child(pet)
	pet.setup(h.c, Vector3(4, 30, 4), null, 1)
	e.pet = pet
	var heard: Array = []
	e.rang.connect(func(at: Vector3) -> void: heard.append(at))
	var p: PetSync.Pet = pet.first
	p.wild = false
	h.mm.players[1] = {"name": "Host", "id": "a".repeat(32)}
	p.owner_id = "a".repeat(32)
	p.brain.machine.state = PetStateMachine.State.FOLLOWING
	p.brain.sitting = true
	h.me.global_position = p.body.global_position + Vector3(90, 0, 0)
	assert_eq(e.handle_use(1, "hand_bell", Vector3.FORWARD, 0).error, "no_tool")
	h.c.inventory.add("hand_bell", 1)
	h.sent.clear()
	assert_true(e.handle_use(1, "hand_bell", Vector3.FORWARD, 0).ok)
	assert_true(p.brain.sitting, "too far away to hear it")
	assert_eq(h.sent, [[2, &"bell_rung", [h.me.global_position + ElementSync.EYE]]])
	h.me.global_position = p.body.global_position + Vector3(20, 0, 0)
	assert_true(e.handle_use(1, "hand_bell", Vector3.FORWARD, 5000).ok)
	assert_eq([p.brain.sitting, heard.size()], [false, 2])
	assert_true(pet.pets_of(1).has(p), "it is theirs")
	pet.free()
	_free(h)
