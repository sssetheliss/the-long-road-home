extends SceneTree

var _failures: int = 0


func _init() -> void:
	print("=== test_regions_load.gd ===")
	_test_cc0_textures_and_library()
	_test_all_seven_regions()
	_test_world_streamer_stitching()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All Phase 6 CC0 PBR, 7-region & WorldStreamer checks passed.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % message)


func _assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures += 1
		printerr("ASSERTION FAILED: %s (expected=%s, actual=%s)" % [message, str(expected), str(actual)])


func _test_cc0_textures_and_library() -> void:
	var assets: Array[String] = [
		"brown_mud_rocks_01",
		"aerial_rocks_04",
		"bark_brown_02",
		"dark_wooden_planks",
		"mossy_cobblestone",
		"wool_boucle",
	]
	for aid in assets:
		for m in ["albedo", "normal", "roughness", "ao"]:
			var p: String = "res://assets_cc0/textures/%s/%s.jpg" % [aid, m]
			_assert_true(ResourceLoader.exists(p), "CC0 texture exists: %s" % p)
			var tex: Resource = load(p)
			_assert_true(tex is Texture2D, "CC0 texture loads as Texture2D: %s" % p)

	# Realistic PBR mode
	PbrMaterialLibrary.use_stylized_fallback = false
	_assert_true(PbrMaterialLibrary.get_road_material("mud_road") is ShaderMaterial, "Realistic mud road uses ShaderMaterial")
	_assert_true(PbrMaterialLibrary.get_surface_material("granite").albedo_texture != null, "Realistic granite has CC0 albedo texture")

	# Stylized Dark-Folk fallback mode
	PbrMaterialLibrary.use_stylized_fallback = true
	_assert_true(PbrMaterialLibrary.get_road_material("mud_road") is StandardMaterial3D, "Fallback mud road uses StandardMaterial3D")
	_assert_true(PbrMaterialLibrary.get_surface_material("granite").albedo_texture == null, "Fallback granite omits texture")
	PbrMaterialLibrary.use_stylized_fallback = false


func _test_all_seven_regions() -> void:
	var ids: Array[String] = [
		"region_01_barrow",
		"region_02_pines",
		"region_03_stones",
		"region_04_hamlet",
		"region_05_causeway",
		"region_06_ridge",
		"region_07_threshold",
	]
	for i in range(ids.size()):
		var p: String = "res://scenes/regions/%s.tscn" % ids[i]
		var packed: PackedScene = load(p) as PackedScene
		_assert_true(packed != null, "Region scene loads: %s" % p)
		var r: RegionRoot = packed.instantiate() as RegionRoot
		_assert_true(r != null, "Region root is RegionRoot: %s" % ids[i])
		_assert_eq(r.region_index, i, "region_index matches for %s" % ids[i])
		_assert_true(r.get_entry_seam() != null, "Has EntrySeam: %s" % ids[i])
		_assert_true(r.get_exit_seam() != null, "Has ExitSeam: %s" % ids[i])
		_assert_true(r.get_road_path() != null and r.get_road_path().curve != null, "Has RoadPath curve: %s" % ids[i])

		var cairn: WaystoneCairn = r.get_waystone_cairn()
		_assert_true(cairn != null, "Has WaystoneCairn: %s" % ids[i])
		if cairn != null:
			_assert_eq(cairn.constellation_id, i + 1, "Cairn constellation_id matches for %s" % ids[i])
			var closest_road_pt: Vector3 = r.get_road_path().curve.get_closest_point(cairn.position)
			var road_offset: float = Vector2(cairn.position.x - closest_road_pt.x, cairn.position.z - closest_road_pt.z).length()
			_assert_true(road_offset >= 4.0, "Runestone %s must clear 2.6m road edge (>=4.0m, got %.2fm)" % [ids[i], road_offset])
		_assert_true(r.get_perch_world_positions().size() >= 5, "Has >= 5 Raven perches: %s" % ids[i])

		if i == 3:
			_assert_true(r.get_node_or_null("HamletBell") is HamletBell, "Region 4 has HamletBell")
		if i == 4 or i == 5:
			_assert_true(r.get_node_or_null("VistaZone") is VistaZone, "Region %d has VistaZone" % (i + 1))
		if i == 6:
			_assert_true(r.get_ending_threshold() is EndingThreshold, "Region 7 has EndingThreshold")

		r.ensure_geometry_built()
		_assert_true(r.get_node_or_null("GeneratedGeometry/RoadMesh") is MeshInstance3D, "Built RoadMesh: %s" % ids[i])
		_assert_true(r.get_node_or_null("GeneratedGeometry/RoadCollider") is StaticBody3D, "Built RoadCollider: %s" % ids[i])
		if i == 1:
			var p_sensor: Area3D = r.get_node_or_null("GeneratedGeometry/Puddle_0/PuddleSurfaceSensor") as Area3D
			_assert_true(p_sensor != null and p_sensor.collision_layer == 4, "Region 2 puddle uses non-blocking Area3D sensor on layer 4")
		r.free()


func _test_world_streamer_stitching() -> void:
	var ws: WorldStreamer = WorldStreamer.new()
	var transforms: Array[Transform3D] = ws.compute_stitch_transforms()
	_assert_eq(transforms.size(), 7, "WorldStreamer computed 7 stitch transforms")

	# Verify Region i ExitSeam matches Region i+1 EntrySeam seamlessly
	var ids: Array[String] = [
		"region_01_barrow",
		"region_02_pines",
		"region_03_stones",
		"region_04_hamlet",
		"region_05_causeway",
		"region_06_ridge",
		"region_07_threshold",
	]
	for i in range(6):
		var ra: RegionRoot = (load("res://scenes/regions/%s.tscn" % ids[i]) as PackedScene).instantiate() as RegionRoot
		var rb: RegionRoot = (load("res://scenes/regions/%s.tscn" % ids[i + 1]) as PackedScene).instantiate() as RegionRoot
		var exit_w: Vector3 = transforms[i].origin + ra.get_exit_seam().position
		var entry_w: Vector3 = transforms[i + 1].origin + rb.get_entry_seam().position
		_assert_true(exit_w.distance_to(entry_w) < 0.01, "Seamless stitch between R%d and R%d (dist=%.4f)" % [i + 1, i + 2, exit_w.distance_to(entry_w)])
		ra.free()
		rb.free()

	# Verify neighbor window streaming & unloading
	ws.stream_around(0)
	_assert_true(ws.get_loaded_region_indices().has(0), "Active region 0 loaded")
	ws.stream_around(4)
	_assert_true(ws.get_loaded_region_indices().has(4), "Active region 4 loaded")
	_assert_true(not ws.get_loaded_region_indices().has(0), "Distant region 0 unloaded after warp to 4")

	# Verify seam hysteresis deadband prevents ping-ponging (seam at z = -720.0)
	_assert_eq(WorldStreamer.evaluate_seam_transition(-719.0, 0.0, -720.0, 0, 7), 0, "No premature forward flip at -719")
	_assert_eq(WorldStreamer.evaluate_seam_transition(-727.0, 0.0, -720.0, 0, 7), 1, "Forward flip after crossing seam by 6m (-727)")
	_assert_eq(WorldStreamer.evaluate_seam_transition(-727.0, -720.0, -1870.0, 1, 7), 1, "No backward ping-pong right after entering R1 (-727)")
	_assert_eq(WorldStreamer.evaluate_seam_transition(-705.0, -720.0, -1870.0, 1, 7), 0, "Backward flip after retreating 14m past seam (-705)")
	ws.free()
