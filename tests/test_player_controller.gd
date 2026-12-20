extends "res://tests/base_test.gd"

## A player who digs through the bottom of the world must come back, not fall forever.


func _spawn_player() -> CharacterBody3D:
	var p: CharacterBody3D = load("res://scenes/player/player.tscn").instantiate()
	host.add_child(p)
	p.spawn_point = Vector3(0.5, 30, 0.5)
	p.void_y = -80.0
	return p


func test_falling_out_of_the_world_respawns() -> void:
	var p := _spawn_player()
	p.waiting_for_ground = false
	p.global_position = Vector3(40, -81, -12)
	p.velocity = Vector3(1, -50, 0)
	assert_true(p.check_out_of_world())
	assert_eq(p.global_position, p.spawn_point)
	assert_eq(p.velocity, Vector3.ZERO)
	assert_true(p.waiting_for_ground, "waits for ground again so it cannot fall straight through")
	p.free()


func test_inside_the_world_nothing_happens() -> void:
	var p := _spawn_player()
	p.global_position = Vector3(3, -79, 3)
	assert_false(p.check_out_of_world())
	assert_eq(p.global_position, Vector3(3, -79, 3))
	p.free()
