extends "res://tests/base_test.gd"
## S8-4: the hills beyond the loaded land (FarLand).

const SEED := 12345


func test_a_tile_is_the_land_of_the_seed() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var tint := BiomeTint.new(SEED)
	var t := Vector2i(2, 1)
	var made := FarLand.build(SEED, t, tint)
	var verts: PackedVector3Array = made[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = made[Mesh.ARRAY_INDEX]
	var side := FarLand.TILE / FarLand.CELL + 1
	assert_eq([(made[Mesh.ARRAY_NORMAL] as PackedVector3Array).size(), (made[Mesh.ARRAY_COLOR] as PackedColorArray).size()], [verts.size(), verts.size()])
	for i in side * side:
		var h := TerrainGenerator.height_at(SEED, t.x * FarLand.TILE + int(verts[i].x), t.y * FarLand.TILE + int(verts[i].z))
		assert_near(verts[i].y, maxi(h, TerrainGenerator.SEA_LEVEL) + 0.9, 0.001)
	assert_eq(index.size() % 3, 0)
	for i in index:
		if i >= verts.size():
			assert_true(false, "a corner that is not there")
			break
	assert_true(verts.size() > side * side, "with trees")
	assert_eq(FarLand.build(SEED, t, tint)[Mesh.ARRAY_VERTEX], verts, "the same again")
	# It meets the next tile without a gap.
	var next: PackedVector3Array = FarLand.build(SEED, t + Vector2i.RIGHT, tint)[Mesh.ARRAY_VERTEX]
	for j in side:
		assert_eq(next[j * side].y, verts[j * side + side - 1].y)


func test_tiles_come_nearest_first_and_go_again() -> void:
	TerrainGenerator.use_version(TerrainGenerator.VERSION)
	var cam := Camera3D.new()
	host.add_child(cam)
	cam.position = Vector3(40, 40, 40)
	var far := FarLand.new()
	far.setup(SEED)
	far.camera = func() -> Camera3D: return cam
	host.add_child(far)
	assert_eq(far._next(Vector2(40, 40)), Vector2i.ZERO)
	far._process(1.0)
	assert_eq(far._task, -1, "the land close by comes first")
	far._process(FarLand.FIRST_WAIT)
	assert_true(far._task >= 0)
	WorkerThreadPool.wait_for_task_completion(far._task)
	far._task = -1
	far._show(far._making, far._made)
	assert_eq(far._tiles.keys(), [Vector2i.ZERO])
	assert_true(far._next(Vector2(40, 40)) != Vector2i.ZERO)
	cam.position.x = 5000.0
	far._process(1.0)
	assert_false(far._tiles.has(Vector2i.ZERO), "far behind")
	far.free()  # (while one is being made)
	cam.free()


func test_nothing_of_it_in_thick_fog() -> void:
	var cam := Camera3D.new()
	host.add_child(cam)
	var far := FarLand.new()
	far.setup(SEED)
	far.camera = func() -> Camera3D: return cam
	far.environment = Environment.new()
	host.add_child(far)
	for one: Array in [[0.0013, true], [0.014, true], [0.045, false], [0.07, false]]:
		far.environment.fog_density = one[0]
		far._process(0.0)
		assert_eq(far.visible, one[1], str(one[0]))
	far.free()
	cam.free()
