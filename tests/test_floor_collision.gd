extends SceneTree

var _failures: int = 0


func _init() -> void:
	print("=== test_floor_collision.gd ===")
	_test_all_region_normals_and_spawn()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All 7 regions have upward-facing road/bank normals, backface colliders, and safe spawn clearance.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % message)


func _test_all_region_normals_and_spawn() -> void:
	var ids: Array[String] = [
		"region_01_barrow",
		"region_02_pines",
		"region_03_stones",
		"region_04_hamlet",
		"region_05_causeway",
		"region_06_ridge",
		"region_07_threshold",
	]
	var ws: WorldStreamer = WorldStreamer.new()
	ws.compute_stitch_transforms()

	for i in range(ids.size()):
		var r: RegionRoot = (load("res://scenes/regions/%s.tscn" % ids[i]) as PackedScene).instantiate() as RegionRoot
		r.ensure_geometry_built()

		var road_mi: MeshInstance3D = r.get_node_or_null("GeneratedGeometry/RoadMesh") as MeshInstance3D
		_assert_true(road_mi != null and road_mi.mesh is ArrayMesh, "%s has RoadMesh ArrayMesh" % ids[i])
		var arrays: Array = (road_mi.mesh as ArrayMesh).surface_get_arrays(0)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var min_ny: float = 1.0
		for n in normals:
			if n.y < min_ny:
				min_ny = n.y
		_assert_true(min_ny > 0.5, "%s RoadMesh normals must face UP (+Y), min normal.y=%.4f" % [ids[i], min_ny])

		var road_col: CollisionShape3D = r.get_node_or_null("GeneratedGeometry/RoadCollider/CollisionShape3D") as CollisionShape3D
		_assert_true(road_col != null and road_col.shape is ConcavePolygonShape3D, "%s RoadCollider has ConcavePolygonShape3D" % ids[i])
		if road_col != null and road_col.shape is ConcavePolygonShape3D:
			var tri: ConcavePolygonShape3D = road_col.shape as ConcavePolygonShape3D
			_assert_true(tri.backface_collision, "%s RoadCollider backface_collision enabled" % ids[i])
			_assert_true(tri.get_faces().size() > 0, "%s RoadCollider has collision faces" % ids[i])

		if r.biome_type != "causeway":
			var bank_mi: MeshInstance3D = r.get_node_or_null("GeneratedGeometry/ValleyBanks") as MeshInstance3D
			_assert_true(bank_mi != null and bank_mi.mesh is ArrayMesh, "%s has ValleyBanks" % ids[i])
			var b_arrays: Array = (bank_mi.mesh as ArrayMesh).surface_get_arrays(0)
			var b_normals: PackedVector3Array = b_arrays[Mesh.ARRAY_NORMAL]
			var min_bny: float = 1.0
			for bn in b_normals:
				if bn.y < min_bny:
					min_bny = bn.y
			_assert_true(min_bny > 0.0, "%s ValleyBanks normals must face UP, min normal.y=%.4f" % [ids[i], min_bny])

		var spawn: Vector3 = ws.warp_to_region(i, null)
		var road_pt: Vector3 = r.get_road_path().curve.sample_baked(4.0, true)
		var road_world_y: float = ws.get_region_transform(i).origin.y + road_pt.y
		var clearance: float = spawn.y - road_world_y
		_assert_true(clearance >= 0.5 and clearance <= 2.0, "%s spawn clearance=%.3fm must be in [0.5, 2.0]" % [ids[i], clearance])
		print("  %s: min_road_ny=%.3f | clearance=%.2fm" % [ids[i], min_ny, clearance])
		r.free()

	ws.free()
