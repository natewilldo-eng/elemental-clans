extends "res://tests/base_test.gd"

## First LAN test with three players: when one more joined, another player's view could jump into somebody else's
## head and stay there. Whoever comes and goes, each peer sees through its own player.

const PLAYER := preload("res://scenes/player/player.tscn")


func _add(view: SubViewport, id: int) -> Node3D:
	var p: Node3D = PLAYER.instantiate()
	p.name = str(id)
	view.add_child(p)
	return p


func test_everyone_keeps_their_own_view_as_others_come_and_go() -> void:
	var before := Input.mouse_mode
	for own_place in 4:  # our own player is the first, second... to be there
		for round in 6:  # (which camera the engine would pick is chance)
			var view := SubViewport.new()
			host.add_child(view)
			var own: Node3D = null
			var others: Array[Node3D] = []
			for i in 5:
				if i == own_place:
					own = _add(view, 1)
				else:
					others.append(_add(view, 100 + i))
				if own != null:
					assert_true(view.get_camera_3d() == own.get_node("Head/Camera3D"), "place %d: ours after %d joined" % [own_place, i + 1])
			while not others.is_empty():
				(others.pop_at(round % others.size()) as Node3D).free()
				assert_true(view.get_camera_3d() == own.get_node("Head/Camera3D"), "ours after one left")
			view.free()
	Input.mouse_mode = before


func test_a_host_who_does_not_play_sees_through_nobody() -> void:
	var view := SubViewport.new()
	host.add_child(view)
	for id in [7, 8, 9]:
		_add(view, id)
		assert_true(view.get_camera_3d() == null, "nobody's eyes")
	view.free()
