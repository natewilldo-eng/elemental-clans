extends "res://tests/base_test.gd"
## S8-17: the soft shapes people are built from.


func test_a_shape_fills_its_size_and_faces_outwards() -> void:
	for kind: Vector2 in [SoftShape.BALL, SoftShape.PILL, SoftShape.CUSHION, SoftShape.BLOCK, SoftShape.DISC]:
		var size := Vector3(0.4, 0.6, 0.2)
		var at := Vector3(1, 2, 3)
		var m := SoftShape.mesh([SoftShape.shape(size, at, Color.RED, Vector3.ZERO, kind)])
		var box := m.get_aabb()
		assert_true(box.get_center().distance_to(at) < 0.01 and absf(box.size.y - size.y) < 0.001, str(kind))
		assert_true(box.size.x <= size.x + 0.001 and box.size.x > size.x * 0.97 and box.size.z <= size.z + 0.001 and box.size.z > size.z * 0.9, "%s %s" % [kind, box.size])
		var a := m.surface_get_arrays(0)
		var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for i in points.size():
			assert_true(normals[i].dot(points[i] - at) > 0.0 and absf(normals[i].length() - 1.0) < 0.01)
		for t in range(0, order.size(), 3):  # (Godot draws the side a triangle goes clockwise on)
			var p := points[order[t]]
			var n := (points[order[t + 2]] - p).cross(points[order[t + 1]] - p)
			assert_true(n.length() < 0.000001 or n.dot(p - at) > 0.0, "a triangle inside out")


func test_ends_can_be_narrower_and_bent() -> void:
	var widths := func(top: float, bottom: float) -> Array:
		var points: PackedVector3Array = SoftShape.mesh([SoftShape.shape(Vector3.ONE, Vector3.ZERO, Color.RED, Vector3.ZERO, SoftShape.PILL, top, bottom)]).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var up := 0.0
		var down := 0.0
		for p in points:
			if p.y > 0.05:
				up = maxf(up, p.x)
			elif p.y < -0.05:
				down = maxf(down, p.x)
		return [up, down]
	assert_near(widths.call(1.0, 1.0)[0], widths.call(1.0, 1.0)[1], 0.001)
	assert_true(widths.call(1.0, 0.3)[1] < widths.call(1.0, 0.3)[0] - 0.1)
	var smile: PackedVector3Array = SoftShape.mesh([SoftShape.curve(0.1, 0.01, 0.02, 0.03, Vector3.ZERO, Color.RED)]).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in smile:
		if absf(p.x) > 0.0499:
			assert_near(p.y, 0.03, 0.001, "its ends are up")
		if absf(p.x) < 0.001:
			assert_true(absf(p.y) < 0.006)


func test_the_face_is_where_front_says() -> void:
	assert_near(SoftShape.front(Vector3(2, 2, 2), SoftShape.BALL, 0.0, 0.0), 1.0, 0.0001)
	assert_near(SoftShape.front(Vector3(2, 2, 2), SoftShape.BALL, 0.6, 0.0), 0.8, 0.0001)
	assert_near(SoftShape.front(Vector3(2, 2, 2), SoftShape.BALL, 0.0, 0.6), 0.8, 0.0001)
	assert_eq(SoftShape.front(Vector3(2, 2, 2), SoftShape.BALL, 0.9, 0.9), 0.0)
