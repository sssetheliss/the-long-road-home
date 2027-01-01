extends SceneTree

const GameStateScript = preload("res://scripts/autoload/game_state.gd")

var _failures: int = 0


func _init() -> void:
	print("=== test_regions_load.gd ===")
	_test_cc0_textures_and_library()
	_test_all_seven_regions()
	_test_echoes_and_persistence()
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

		var t_start_us: int = Time.get_ticks_usec()
		r.ensure_geometry_built()
		var build_ms: float = float(Time.get_ticks_usec() - t_start_us) / 1000.0
		print("  build_region_geometry(%s): %.1f ms" % [ids[i], build_ms])
		_assert_true(build_ms < 250.0, "build_region_geometry(%s) must complete in < 250 ms (got %.1f ms)" % [ids[i], build_ms])

		_assert_true(r.get_node_or_null("GeneratedGeometry/RoadMesh") is MeshInstance3D, "Built RoadMesh: %s" % ids[i])
		_assert_true(r.get_node_or_null("GeneratedGeometry/RoadCollider") is StaticBody3D, "Built RoadCollider: %s" % ids[i])

		# Issue #64: Verify chunked MultiMeshInstance3Ds have visibility_range_end, custom_aabb <= 260m, and instance span <= 260m
		var gen_root: Node = r.get_node_or_null("GeneratedGeometry")
		var mmi_count: int = 0
		if gen_root != null:
			for child in gen_root.get_children():
				if child is MultiMeshInstance3D:
					mmi_count += 1
					var mmi: MultiMeshInstance3D = child as MultiMeshInstance3D
					_assert_true(mmi.visibility_range_end >= 160.0 and mmi.visibility_range_end <= 240.0, "%s/%s visibility_range_end in [160,240] (got %.1f)" % [ids[i], mmi.name, mmi.visibility_range_end])
					_assert_true(mmi.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED, "%s/%s enables visibility_range_fade_mode" % [ids[i], mmi.name])
					var ca: AABB = mmi.custom_aabb
					_assert_true(ca.size.z > 0.0 and ca.size.z <= 260.0, "%s/%s custom_aabb z-span in (0,260] (got %.1f)" % [ids[i], mmi.name, ca.size.z])
					var mm: MultiMesh = mmi.multimesh
					if mm != null and mm.instance_count > 0:
						var z_min: float = INF
						var z_max: float = -INF
						for inst_i in range(mm.instance_count):
							var oz: float = mm.get_instance_transform(inst_i).origin.z
							z_min = minf(z_min, oz)
							z_max = maxf(z_max, oz)
						var span_z: float = z_max - z_min
						_assert_true(span_z <= 260.0, "%s/%s instance origin z-span <= 260m (got %.1f)" % [ids[i], mmi.name, span_z])
		_assert_true(mmi_count >= 2, "%s has chunked MultiMeshInstance3D nodes (got %d)" % [ids[i], mmi_count])

		# Issue #61: Verify EchoVignette placement & road clearance (>= 3.4m from centerline)
		var expected_echo_by_idx: Dictionary = {1: "echo_01", 2: "echo_02", 4: "echo_04", 5: "echo_05"}
		if expected_echo_by_idx.has(i):
			var want_id: String = String(expected_echo_by_idx[i])
			var found_echo: EchoVignette = null
			for ch in r.get_children():
				if ch is EchoVignette and (ch as EchoVignette).echo_id == want_id:
					found_echo = ch as EchoVignette
					break
			_assert_true(found_echo != null, "%s contains EchoVignette with echo_id=%s" % [ids[i], want_id])
			if found_echo != null:
				var near_e: Vector3 = r.get_road_path().curve.get_closest_point(found_echo.position)
				var e_off: float = Vector2(found_echo.position.x - near_e.x, found_echo.position.z - near_e.z).length()
				_assert_true(e_off >= 3.4, "%s %s clears 2.6m road edge (>=3.4m, got %.2fm)" % [ids[i], want_id, e_off])
				if i == 1 or i == 2 or i == 4:
					_assert_true(found_echo.play_wind_chime_sfx, "%s %s has bone wind-chime SFX enabled" % [ids[i], want_id])

		var sb_col: StaticBody3D = r.get_node_or_null("GeneratedGeometry/ShoulderBoulders_Colliders") as StaticBody3D
		_assert_true(sb_col != null, "Built ShoulderBoulders_Colliders: %s" % ids[i])
		if sb_col != null:
			for ch in sb_col.get_children():
				_assert_true((ch as CollisionShape3D).scale.is_equal_approx(Vector3.ONE), "ShoulderBoulder collider has unit scale: %s" % ids[i])
		var ho_col: StaticBody3D = r.get_node_or_null("GeneratedGeometry/HillsideRockOutcrops_Colliders") as StaticBody3D
		if ho_col != null:
			for ch in ho_col.get_children():
				_assert_true((ch as CollisionShape3D).scale.is_equal_approx(Vector3.ONE), "HillsideRockOutcrop collider has unit scale: %s" % ids[i])
		if i == 0:
			_assert_true(r.get_node_or_null("GeneratedGeometry/StartBackTerrain") is MeshInstance3D, "Region 1 has StartBackTerrain")
			_assert_true(r.get_node_or_null("GeneratedGeometry/AwakeningBarrowMound") is MeshInstance3D, "Region 1 has AwakeningBarrowMound")
			_assert_true(r.get_node_or_null("GeneratedGeometry/StartBackGuardrail") is StaticBody3D, "Region 1 has StartBackGuardrail")
		if i == 1:
			var p_sensor: Area3D = r.get_node_or_null("GeneratedGeometry/Puddle_0/PuddleSurfaceSensor") as Area3D
			_assert_true(p_sensor != null and p_sensor.collision_layer == 4, "Region 2 puddle uses non-blocking Area3D sensor on layer 4")
		if i == 2:
			var mono_col: StaticBody3D = r.get_node_or_null("GeneratedGeometry/StandingMonoliths_Colliders") as StaticBody3D
			_assert_true(mono_col != null and mono_col.get_child_count() > 0, "Region 3 has StandingMonoliths_Colliders")
			if mono_col != null:
				var curve3: Curve3D = r.get_road_path().curve
				var min_d: float = 999.0
				for ch in mono_col.get_children():
					var mp: Vector3 = (ch as CollisionShape3D).position
					var np: Vector3 = curve3.get_closest_point(mp)
					min_d = minf(min_d, Vector2(mp.x - np.x, mp.z - np.z).length())
				_assert_true(min_d >= 4.5, "No StandingMonoliths intrude onto Region 3 road (min=%.2fm)" % min_d)
			var circle: Node3D = r.get_node_or_null("GeneratedGeometry/StandingStoneCircle") as Node3D
			if circle != null:
				var curve3c: Curve3D = r.get_road_path().curve
				for ch in circle.get_children():
					if ch is MeshInstance3D:
						var wp: Vector3 = circle.position + (ch as MeshInstance3D).position
						var npc: Vector3 = curve3c.get_closest_point(wp)
						var dc: float = Vector2(wp.x - npc.x, wp.z - npc.z).length()
						_assert_true(dc >= 4.5, "StandingStoneCircle pillar clears Region 3 road (got %.2fm)" % dc)
		if i == 4:
			_assert_true(r.get_node_or_null("GeneratedGeometry/CausewayGuardrails") is StaticBody3D, "Region 5 has CausewayGuardrails")
		if i == 5:
			var bridge: Node3D = r.get_node_or_null("GeneratedGeometry/FallenBridge") as Node3D
			_assert_true(bridge != null, "Region 6 has FallenBridge landmark")
			var br_col: StaticBody3D = r.get_node_or_null("GeneratedGeometry/FallenBridge/SolidCollider") as StaticBody3D
			_assert_true(br_col != null and br_col.get_child_count() >= 2, "Region 6 FallenBridge has SolidCollider with >= 2 shapes")
			if bridge != null and br_col != null:
				var curve6: Curve3D = r.get_road_path().curve
				for ch in br_col.get_children():
					var cshape: CollisionShape3D = ch as CollisionShape3D
					_assert_true(cshape.scale.is_equal_approx(Vector3.ONE), "FallenBridge collider has unit scale")
					var world_c: Vector3 = bridge.position + bridge.transform.basis * cshape.position
					var np6: Vector3 = curve6.get_closest_point(world_c)
					var d6: float = Vector2(world_c.x - np6.x, world_c.z - np6.z).length()
					_assert_true(d6 >= 3.4, "FallenBridge collider clears road (>=3.4m, got %.2fm)" % d6)
		if i == 6:
			_assert_true(r.get_node_or_null("GeneratedGeometry/ThresholdCottage/SolidCollider") is StaticBody3D, "Region 7 ThresholdCottage has SolidCollider")
			_assert_true(r.get_node_or_null("GeneratedGeometry/EndBackTerrain") is MeshInstance3D, "Region 7 has EndBackTerrain")
		r.free()

	# Verify terrain elevation seam continuity (R5->R6 shore_scale==0 & R6->R7 ridge_weight==0)
	var w_r5_end: Vector2 = RegionBuilder._compute_region_terrain_weights("hamlet", 1300.0, 1300.0)
	var w_r6_start: Vector2 = RegionBuilder._compute_region_terrain_weights("ridge", 0.0, 1150.0)
	var w_r6_end: Vector2 = RegionBuilder._compute_region_terrain_weights("ridge", 1150.0, 1150.0)
	var w_r7_start: Vector2 = RegionBuilder._compute_region_terrain_weights("threshold", 0.0, 860.0)
	_assert_true(absf(w_r5_end.x) < 0.001, "R4->R5 shoreline tapers smoothly to 0.0")
	_assert_true(absf(w_r6_start.x) < 0.001, "R5->R6 shoreline starts smoothly at 0.0")
	_assert_true(absf(w_r6_end.y) < 0.001, "R6->R7 ridge_weight tapers back to 0.0")
	for lat in RegionBuilder.LATERAL_OFFSETS:
		for side in [-1.0, 1.0]:
			var h6: float = RegionBuilder._world_bank_height(0.0, -5600.0, lat, side, w_r6_end.y, w_r6_end.x)
			var h7: float = RegionBuilder._world_bank_height(0.0, -5600.0, lat, side, w_r7_start.y, w_r7_start.x)
			_assert_true(absf(h6 - h7) < 0.05, "Seamless R6->R7 bank elevation at lat=%.1f side=%.0f (diff=%.4f)" % [lat, side, absf(h6 - h7)])


func _test_echoes_and_persistence() -> void:
	var gs: Node = GameStateScript.new()
	_assert_true(gs.load_static_data(), "GameState loads static data for echo tests")

	var echo_scene: PackedScene = load("res://scenes/interactables/echo_vignette.tscn") as PackedScene
	_assert_true(echo_scene != null, "echo_vignette.tscn loads")
	for eid in ["echo_01", "echo_02", "echo_04", "echo_05"]:
		var ev: EchoVignette = echo_scene.instantiate() as EchoVignette
		ev.echo_id = eid
		_assert_true(ev.trigger_echo(null, gs), "EchoVignette triggers %s" % eid)
		_assert_true(gs.visited_echoes.has(eid), "GameState.visited_echoes records %s" % eid)
		ev.free()

	# Also confirm HamletBell still maps to echo_03 in data/waystone_lines.json
	var e3: Dictionary = gs.get_echo_line("echo_03")
	_assert_true(not String(e3.get("text", "")).is_empty(), "echo_03 line present for HamletBell")
	gs.mark_echo_visited("echo_03")

	# Verify save/load round-trip preserves all 5 visited echoes
	var tmp_save: String = "user://test_echo_persistence.json"
	_assert_true(gs.save_to_path(tmp_save) == OK, "Save echoes round-trip succeeded")
	var gs2: Node = GameStateScript.new()
	gs2.load_static_data()
	_assert_true(gs2.load_from_path(tmp_save), "Load echoes round-trip succeeded")
	for eid in ["echo_01", "echo_02", "echo_03", "echo_04", "echo_05"]:
		_assert_true(gs2.visited_echoes.has(eid), "Loaded GameState preserves %s" % eid)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	gs2.free()
	gs.free()

	# Verify quantized Shape3D bucket caching reuses shapes across similar scales
	var cache: Dictionary = {}
	var tpl_sp: SphereShape3D = SphereShape3D.new()
	tpl_sp.radius = 0.72
	var s1: Shape3D = RegionBuilder._make_scaled_shape(tpl_sp, 1.01, 1.0, 1.02, cache)
	var s2: Shape3D = RegionBuilder._make_scaled_shape(tpl_sp, 1.04, 1.0, 1.03, cache)
	_assert_true(s1 == s2, "Shape3D bucket cache reuses quantized SphereShape3D")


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
