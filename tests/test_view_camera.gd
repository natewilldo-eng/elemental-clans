extends "res://tests/base_test.gd"

## S8-15: F5: seeing yourself from behind or in front.

const PLAYER := preload("res://scenes/player/player.tscn")
const FILE := "user://test_view_camera.cfg"

var _view: SubViewport
var _p: PlayerController
var _path := ""
var _mouse := Input.MOUSE_MODE_VISIBLE


func _begin() -> void:
	_mouse = Input.mouse_mode
	_path = GameSettings.path
	GameSettings.path = FILE
	_view = SubViewport.new()
	_view.own_world_3d = true
	host.add_child(_view)
	_p = PLAYER.instantiate()
	_p.name = "1"
	_view.add_child(_p)
	_p.global_position = Vector3(0, 10, 0)
	_p.set_physics_process(false)


func _end() -> void:
	_view.free()
	GameSettings.path = _path
	Input.mouse_mode = _mouse
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))


func _press_f5() -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_F5
	e.pressed = true
	_p._unhandled_input(e)


func _wall(at: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = at
	_view.add_child(b)
	return b


func test_f5_goes_through_the_views() -> void:
	_begin()
	var eyes: Camera3D = _p.get_node("Head/Camera3D")
	var body := _p.get_node("Body") as Node3D
	assert_true(_view.get_camera_3d() == eyes and _p.sees_from_eyes() and not body.visible)
	_press_f5()
	assert_true(_view.get_camera_3d() == _p.view, "from outside")
	assert_true(body.visible, "you see yourself")
	assert_true(_p.view.global_position.z > 3.0, "behind (they face -Z)")
	assert_true((-_p.view.global_basis.z).dot(-eyes.global_basis.z) > 0.999, "looking the same way")
	assert_false(_p.sees_own_face())
	_press_f5()
	assert_true(_p.view.global_position.z < -3.0, "in front")
	assert_true((-_p.view.global_basis.z).dot(-eyes.global_basis.z) < -0.999, "looking back")
	assert_true(_p.sees_own_face())
	_press_f5()
	assert_true(_view.get_camera_3d() == eyes and not body.visible, "and back")
	_end()


func test_the_view_is_remembered_but_never_the_one_from_in_front() -> void:
	_begin()
	_press_f5()
	assert_eq(int(GameSettings.get_float(GameSettings.CAMERA_VIEW)), ViewCamera.BEHIND)
	_p.free()
	_p = PLAYER.instantiate()
	_p.name = "1"
	_view.add_child(_p)
	assert_eq(_p.view.mode, ViewCamera.BEHIND, "still so next time")
	_press_f5()
	assert_eq(int(GameSettings.get_float(GameSettings.CAMERA_VIEW)), ViewCamera.EYES)
	_end()


func test_walls_bring_the_camera_closer_and_people_and_jeeps_do_not() -> void:
	_begin()
	_press_f5()
	var jeep := _wall(Vector3(0, 11, 1.5), Vector3(6, 6, 0.2))
	jeep.collision_layer = JeepBody.LAYER
	var other: PlayerController = PLAYER.instantiate()
	other.name = "77"
	_view.add_child(other)
	other.global_position = Vector3(0.65, 10.2, 2.0)
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	_p.view.follow(10.0)
	assert_near(_p.view.global_position.z, ViewCamera.DISTANCE, 0.05, "nothing in the way")
	var wall := _wall(Vector3(0, 11, 2.0), Vector3(6, 6, 0.2))
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	_p.view.follow(0.01)
	assert_true(_p.view.global_position.z < 1.9 and _p.view.global_position.z > 1.5, "in front of the wall at once: %s" % _p.view.global_position)
	wall.position.z = 0.6
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	_p.view.follow(0.01)
	assert_true(_p.view.global_position.z < 0.5)
	wall.free()
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	var near := _p.view.global_position.z
	_p.view.follow(0.1)
	assert_near(_p.view.global_position.z, near + ViewCamera.EASE_OUT * 0.1, 0.02, "and out again gently")
	_end()


func test_squeezed_against_the_head_the_figure_is_hidden() -> void:
	_begin()
	_press_f5()
	_wall(Vector3(0, 11, 0.55), Vector3(6, 6, 0.2))
	_wall(Vector3(0.5, 11, 0), Vector3(0.2, 6, 6))
	await host.get_tree().physics_frame
	await host.get_tree().physics_frame
	_p.view.follow(0.01)
	assert_false((_p.get_node("Body") as Node3D).visible)
	_end()


func test_in_bed_it_looks_down_from_the_foot_and_riding_from_further_off() -> void:
	_begin()
	_press_f5()
	_p.lie_down(Vector3(0, 10, 0), Vector3(0, 0, -1))
	_p.view.follow(10.0)
	assert_true(_p.view.global_position.y > 11.5 and _p.view.global_position.z < -1.0, "above the foot: %s" % _p.view.global_position)
	assert_true((-_p.view.global_basis.z).dot((_p.global_position - _p.view.global_position).normalized()) > 0.9, "looking at them")
	_p.stand_up()
	_p.start_riding(0.0)
	_p.view.follow(10.0)
	assert_near(_p.view.global_position.z, ViewCamera.RIDE_DISTANCE, 0.05)
	_end()


func test_others_have_no_such_camera_and_your_own_name_is_not_over_you() -> void:
	_begin()
	var other: PlayerController = PLAYER.instantiate()
	other.name = "77"
	_view.add_child(other)
	assert_true(other.view == null and other.sees_from_eyes() and not other.sees_own_face())
	_press_f5()
	var mine := _p.get_node("Body") as PlayerBody
	var theirs := other.get_node("Body") as PlayerBody
	mine._process(0.05)
	theirs._process(0.05)
	assert_false(mine._tag.visible)
	assert_true(theirs._tag.visible)
	_end()


func test_aiming_goes_from_the_eyes_and_stops_in_the_view_from_in_front() -> void:
	_begin()
	var it := BlockInteractor.new()
	it.camera = _p.get_node("Head/Camera3D")
	it.body = _p
	var eye := it.camera.global_position
	assert_true(it.aim_point().is_equal_approx(eye + Vector3(0, 0, -BlockInteractor.REACH)), "as far as they reach")
	it.has_target = true
	it.target = Vector3i(0, 11, -4)
	assert_near(it.aim_point().z, -2.99, 0.02, "the near side of the block")
	_press_f5()
	assert_true(it.camera.global_position == eye, "the eyes stay where they are")
	assert_false(it._no_aim())
	assert_false(_p.view.is_position_behind(it.aim_point()))
	_press_f5()
	assert_true(it._no_aim())
	it.free()
	_end()
