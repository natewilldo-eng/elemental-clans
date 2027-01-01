extends "res://tests/base_test.gd"
## S26-1: faces that show what is felt, bodies that carry themselves, the spot under everybody, and what was made cheaper.

const LOOK := {"figure": "girl", "skin": Color(0.9, 0.75, 0.6), "hair": Color(0.3, 0.2, 0.1), "tunic": Color(0.6, 0.6, 0.7),
	"trousers": Color(0.3, 0.3, 0.3), "boots": Color(0.2, 0.15, 0.1), "style": "long"}


func _figure() -> PersonFigure:
	var f := PersonFigure.new()
	f.build(LOOK)
	host.add_child(f)
	return f


func _run(f: PersonFigure, seconds: float) -> void:
	for i in int(seconds / 0.05):
		f._process(0.05)


func test_every_emotion_of_the_dialogue_has_a_face() -> void:
	for e in DialogueValidator.EMOTIONS:
		assert_true(FaceFeelings.ALL.has(e), e)
		for part in FaceFeelings.PARTS:
			assert_true(FaceFeelings.of(e).has(part), "%s: %s" % [e, part])
	assert_eq(FaceFeelings.of("no such thing"), FaceFeelings.CALM)
	assert_true(FaceFeelings.seconds("Hello.") < FaceFeelings.seconds("Hello. There is a great deal to tell you about the old bridge."))


func test_a_face_shows_it_talks_and_calms_down_again() -> void:
	var f := _figure()
	_run(f, 1.0)
	assert_true(f._smile.visible and f._smile.scale.y > 0.0, "a small smile")
	var brow := f._brows[0].rotation.z
	f.speak("concerned", 2.0)
	_run(f, 1.0)
	assert_true(f._mouth.visible and not f._smile.visible, "the mouth moves")
	assert_true(f._brows[0].rotation.z > brow + 0.2 and f._brows[1].rotation.z < -0.2, "worried brows")
	_run(f, 2.0)
	assert_false(f._mouth.visible, "said")
	assert_true(f._smile.visible and f._smile.scale.y < 0.0, "but still concerned")
	_run(f, FaceFeelings.LINGERS + 2.0)
	assert_true(f._smile.scale.y > 0.9, "and then no more")
	assert_near(f._brows[0].rotation.z, 0.0, 0.02)
	f.free()


func test_walking_moves_the_whole_body_and_the_feet_stay_on_the_ground() -> void:
	var f := _figure()
	_run(f, 1.0)
	assert_near(f._upper.position.length(), 0.0, 0.03)
	f.walking = true
	var turned := 0.0
	var lowest := 1.0
	var hips := 1.0
	for i in 80:
		f._process(0.03)
		turned = maxf(turned, absf(f._upper.rotation.y))
		hips = minf(hips, f._legs[0].position.y)
		var feet := INF
		for k in f._knees:
			feet = minf(feet, f.to_local(k.to_global(Vector3(0, -0.8 - PersonFigure.KNEE, 0))).y)
		lowest = minf(lowest, feet)
	assert_true(turned > 0.05, "the shoulders turn against the hips")
	assert_true(hips < 0.79 and hips > 0.6, "it sinks a little at each step: %f" % hips)
	assert_true(lowest > -0.1, "no foot goes into the ground: %f" % lowest)
	f.walking = false
	_run(f, 2.0)
	assert_near(f._legs[0].position.y, 0.8, 0.005)
	f.free()


func test_the_spot_under_somebody_fades_in_the_air_and_in_bed() -> void:
	var f := _figure()
	_run(f, 0.2)
	assert_true(f._shadow.visible)
	f.grounded = 0.0
	_run(f, 0.1)
	assert_false(f._shadow.visible)
	f.grounded = 1.0
	f.asleep = true
	_run(f, 0.1)
	assert_false(f._shadow.visible)
	f.free()
	SoftShadow.beside_shadows(true)
	assert_eq(SoftShadow._strength, SoftShadow.WITH_SHADOWS)
	SoftShadow.beside_shadows(false)
	assert_eq(SoftShadow._strength, SoftShadow.ALONE)


func test_villagers_look_at_whoever_is_before_them_but_not_behind() -> void:
	var n := NpcBody.new()
	n.setup("x", "X")
	host.add_child(n)
	assert_near(n._at_eye(Vector3(0, PersonFigure.HEAD_Y, -2)).length(), 0.0, 0.01)
	assert_true(n._at_eye(Vector3(-2, PersonFigure.HEAD_Y, -2)).x > 0.5, "to their left")
	assert_true(n._at_eye(Vector3(0, PersonFigure.HEAD_Y + 1.0, -2)).y > 0.2, "up")
	assert_eq(n._at_eye(Vector3(0, PersonFigure.HEAD_Y, 3)), Vector2.ZERO)
	n.free()
