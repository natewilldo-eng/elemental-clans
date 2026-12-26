extends "res://tests/base_test.gd"
## S9-3: waving, cheering, dancing and pointing: how the body stands, when it ends, who answers, and the card with the keys.


func _player() -> PlayerController:
	var p: PlayerController = load("res://scenes/player/player.tscn").instantiate()
	p.name = "7654"
	host.add_child(p)
	return p


func test_every_emote_eases_in_and_out_and_keeps_the_body_whole() -> void:
	for kind in Emotes.KINDS:
		assert_true(Strings.t("emote.%s" % kind) != "emote.%s" % kind)
		var long: float = Emotes.SECONDS[kind]
		assert_near(Emotes.weight(kind, 0.0), 0.0, 0.001)
		assert_near(Emotes.weight(kind, long / 2.0), 1.0, 0.001)
		assert_near(Emotes.weight(kind, long), 0.0, 0.001)
		var t := 0.0
		while t < long:
			var p := Emotes.pose(kind, t, 0.4)
			assert_true(p.up >= 0.0 and p.up < 0.4 and p.knees[0] <= 0.0 and p.knees[1] <= 0.0, "%s at %.1f" % [kind, t])
			assert_true((p.left as Vector3).z <= 0.11 and (p.right as Vector3).z >= -0.11, "%s: arms never through the body" % kind)
			t += 0.1
	assert_true(Emotes.pose("point", 1.0, 0.5).right.x > Emotes.pose("point", 1.0, -0.5).right.x, "points where they look")


func test_words() -> void:
	assert_eq([Emotes.kind_of("wave 3"), Emotes.kind_of("wave"), Emotes.kind_of("steal 1"), Emotes.kind_of("")], ["wave", "wave", "", ""])
	var once := Emotes.again("", "wave")
	assert_true(once != Emotes.again(once, "wave"), "waving twice is seen twice")


func test_it_ends_by_itself_and_when_they_get_on_with_things() -> void:
	var p := _player()
	assert_true(((p.get_node("Sync") as MultiplayerSynchronizer).replication_config).has_property(^".:emote"), "the others see it")
	p.start_emote("nonsense")
	assert_eq(p.emote, "")
	p.start_emote("wave")
	assert_eq(Emotes.kind_of(p.emote), "wave")
	p._go_on_with_emote(1.0)
	assert_true(p.emote != "")
	p._go_on_with_emote(2.0)
	assert_eq(p.emote, "", "over")
	for what: String in ["digging", "eating"]:
		p.start_emote("dance")
		p.set(what, true)
		p._go_on_with_emote(0.1)
		assert_eq(p.emote, "", what)
		p.set(what, false)
	p.start_emote("dance")
	p.velocity = Vector3(2, 0, 0)
	p._go_on_with_emote(0.1)
	assert_eq(p.emote, "", "walked off")
	p.velocity = Vector3.ZERO
	p.sleeping = true
	p.start_emote("wave")
	assert_eq(p.emote, "", "asleep")
	p.sleeping = false
	p.riding = true
	p.start_emote("dance")
	assert_eq(p.emote, "", "no dancing in a jeep")
	p.start_emote("wave")
	assert_true(p.emote != "", "but waving")
	p.free()


func test_the_body_shows_it_and_villagers_and_pets_answer() -> void:
	var p := _player()
	var body := p.get_node("Body") as PlayerBody
	body.visible = true
	var near := NpcBody.new()
	near.setup("x", "X")
	host.add_child(near)
	near.global_position = p.global_position + Vector3(3, 0, 0)
	var far := NpcBody.new()
	far.setup("y", "Y")
	host.add_child(far)
	far.global_position = p.global_position + Vector3(30, 0, 0)
	var pet := PetBody.new()
	pet.setup(false, null, PetSpecies.load_id("cat"))
	host.add_child(pet)
	pet.global_position = p.global_position + Vector3(0, 0, 2)
	p.emote = "wave 1"
	for i in 10:
		body._process(0.05)
		body.figure._process(0.05)
	assert_true(body.figure._arms[1].rotation.z > 2.0, "the hand is up")
	for i in 20:
		near._process(0.05)
		far._process(0.05)
	assert_eq([near.emote, far.emote], ["wave", ""], "whoever is near waves back")
	assert_true(near._arms[1].rotation.z > 1.0)
	assert_false(pet._visual.is_happy())
	p.emote = "cheer 2"
	body._process(0.05)
	assert_true(pet._visual.is_happy(), "a cheer pleases a pet")
	var high := 0.0
	for i in 20:
		body.figure._process(0.05)
		body._process(0.05)
		high = maxf(high, body.figure.position.y)
	assert_true(high > -PlayerBody.MIDDLE + 0.1, "off the ground")
	p.emote = ""
	for i in 20:
		body._process(0.05)
		body.figure._process(0.05)
	assert_near(body.figure.position.y, -PlayerBody.MIDDLE, 0.001)
	assert_near(body.figure.rotation.length(), 0.0, 0.001)
	assert_near(body.figure._arms[1].rotation.z, PersonFigure.SPLAY, 0.05)
	assert_near(body.figure._elbows[1].rotation.z, 0.0, 0.001)
	for n: Node in [near, far, pet, p]:
		n.free()


func test_the_card_takes_the_number_keys_while_it_is_up() -> void:
	var p := _player()
	var card := EmoteCard.new()
	card.player = func() -> Variant: return p
	host.add_child(card)
	card.show_card(true)
	var two := InputEventKey.new()
	two.physical_keycode = KEY_2
	two.keycode = KEY_2
	two.pressed = true
	card._input(two)
	assert_eq(Emotes.kind_of(p.emote), "cheer")
	assert_false(card.is_up())
	p.stop_emote()
	card._input(two)
	assert_eq(p.emote, "", "put away, the keys are the hotbar's again")
	card.show_card(true)
	card._process(EmoteCard.UP_SECONDS + 0.1)
	assert_false(card.is_up(), "goes away by itself")
	card.free()
	p.free()


func test_the_ring_shows_for_the_one_who_points_too() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(20, 1, 20)
	ground.add_child(shape)
	host.add_child(ground)
	ground.global_position = Vector3(500, 0, 500)
	var p := _player()
	p.global_position = ground.global_position + Vector3(0, 1.5, 0)
	p.head.rotation.x = -0.7
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	var body: PlayerBody = p.get_node("Body")
	body.visible = false  # looking out of their own eyes
	p.emote = "point 1"
	body._process(0.05)
	assert_true(body._pointer != null, "something is pointed at")
	if body._pointer != null:
		assert_true(body._pointer.is_visible_in_tree())
		assert_near(body._pointer.global_position.y, 0.56, 0.02)
	p.free()
	ground.free()
