extends SceneTree

const TimeOfDayScript = preload("res://scripts/autoload/time_of_day_manager.gd")
const GameStateScript = preload("res://scripts/autoload/game_state.gd")

var _failures: int = 0


func _init() -> void:
	print("=== test_time_of_day.gd ===")
	_test_wrap_and_shortest_delta()
	_test_delta_clamp()
	_test_night_day_and_warmth()
	_test_smooth_anchor_convergence()
	_test_monotonic_progress_and_blended_fog()
	_test_main_scene_and_shaders()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All Phase 2 TimeOfDay, shader & Main scene checks passed.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % message)


func _assert_near(actual: float, expected: float, tol: float, message: String) -> void:
	if absf(actual - expected) > tol:
		_failures += 1
		printerr("ASSERTION FAILED: %s (expected=%.4f, actual=%.4f, tol=%.4f)" % [message, expected, actual, tol])


func _test_wrap_and_shortest_delta() -> void:
	_assert_near(TimeOfDayScript.wrap_time(1.25), 0.25, 0.0001, "wrap_time(1.25)")
	_assert_near(TimeOfDayScript.wrap_time(-0.15), 0.85, 0.0001, "wrap_time(-0.15)")
	_assert_near(TimeOfDayScript.shortest_cycle_delta(0.95, 0.05), 0.10, 0.0001, "shortest_cycle_delta 0.95->0.05")
	_assert_near(TimeOfDayScript.shortest_cycle_delta(0.05, 0.95), -0.10, 0.0001, "shortest_cycle_delta 0.05->0.95")


func _test_delta_clamp() -> void:
	var tod: Node = TimeOfDayScript.new()
	tod.anchor_enabled = false
	tod.set_time_of_day(0.50)
	tod.advance_time(50.0)
	var expected_step: float = TimeOfDayScript.MAX_DELTA / tod.cycle_duration_seconds
	_assert_near(tod.time_of_day, 0.50 + expected_step, 0.00001, "advance_time clamps spike to MAX_DELTA")
	tod.free()


func _test_night_day_and_warmth() -> void:
	var tod: Node = TimeOfDayScript.new()
	var region_night: Dictionary = {"index": 2, "fog_color": "#111824", "fog_density": 0.012}
	var region_r7: Dictionary = {"index": 6, "fog_color": "#4f463d", "fog_density": 0.013}

	for nt in [0.0, 0.98, 0.96]:
		var ns: Dictionary = tod.compute_lighting_state(nt, region_night)
		_assert_near(float(ns["night_factor"]), 1.0, 0.001, "night_factor == 1.0 at t=%.2f" % nt)
		_assert_near(float(ns["sun_energy"]), 0.0, 0.001, "sun_energy == 0.0 at t=%.2f" % nt)
		_assert_true(float(ns["starlight_energy"]) > 0.10, "starlight_energy > 0 at t=%.2f" % nt)
		_assert_near(float(ns["horizon_warmth"]), 0.0, 0.001, "horizon_warmth == 0 outside Region 7 at t=%.2f" % nt)

	var ds: Dictionary = tod.compute_lighting_state(0.50, region_night)
	_assert_near(float(ds["night_factor"]), 0.0, 0.001, "night_factor == 0.0 at noon")
	_assert_true(float(ds["sun_energy"]) > 0.5, "sun_energy > 0.5 at noon")
	_assert_near(float(ds["starlight_energy"]), 0.0, 0.001, "starlight_energy == 0.0 at noon")

	# Pre-dawn before actual sunrise MUST NOT leak a horizontal sun beam across the ground
	var predawn: Dictionary = tod.compute_lighting_state(0.20, region_night)
	_assert_near(float(predawn["sun_energy"]), 0.0, 0.001, "No phantom pre-dawn sun_energy before sunrise (t=0.20)")

	var r7_dawn: Dictionary = tod.compute_lighting_state(0.24, region_r7)
	_assert_true(float(r7_dawn["horizon_warmth"]) > 0.5, "Region 7 dawn enables horizon_warmth > 0.5")

	var other_dawn: Dictionary = tod.compute_lighting_state(0.24, region_night)
	_assert_near(float(other_dawn["horizon_warmth"]), 0.0, 0.001, "Non-R7 dawn keeps horizon_warmth == 0.0")
	tod.free()


func _test_smooth_anchor_convergence() -> void:
	var tod: Node = TimeOfDayScript.new()
	var targets: Array[float] = [0.98, 0.96, 0.24] # Regions 3, 5, 7

	for target in targets:
		tod.anchor_enabled = true
		tod.anchor_target_time = target
		tod.set_time_of_day(0.50)

		var max_step_jump: float = 0.0
		var prev_t: float = tod.time_of_day
		for _i in range(1200): # 60 seconds at 0.05 s/step
			tod.advance_time(0.05)
			var step_jump: float = absf(TimeOfDayScript.shortest_cycle_delta(prev_t, tod.time_of_day))
			if step_jump > max_step_jump:
				max_step_jump = step_jump
			prev_t = tod.time_of_day

		_assert_true(max_step_jump <= 0.01, "Smooth anchor step must stay <= 0.01 (target=%.2f, max=%.5f)" % [target, max_step_jump])
		var dist: float = absf(TimeOfDayScript.shortest_cycle_delta(tod.time_of_day, target))
		_assert_true(dist < 0.06, "Anchor should converge near target=%.2f within 60 s (dist=%.4f)" % [target, dist])

	tod.free()


func _test_monotonic_progress_and_blended_fog() -> void:
	var tod: Node = TimeOfDayScript.new()
	tod.update_traveler_progress(0.0, 0, true)
	var c_start: float = tod.monotonic_total_cycles
	tod.update_traveler_progress(950.0, 1, false)
	for _i in range(100):
		tod.advance_time(0.05)
	var c_fwd: float = tod.monotonic_total_cycles
	_assert_true(c_fwd > c_start + 0.10, "Walking forward advances cycle monotonically (%.3f -> %.3f)" % [c_start, c_fwd])

	# Walk backwards 950 -> 200m: MUST NEVER rewind time!
	tod.update_traveler_progress(200.0, 0, false)
	for _i in range(40):
		tod.advance_time(0.05)
	_assert_true(tod.monotonic_total_cycles >= c_fwd, "Walking backwards MUST NOT rewind sky time (%.3f < %.3f)" % [tod.monotonic_total_cycles, c_fwd])

	# Progressive fog blend across R1 (0.014) -> R2 (0.022) seam at 720m
	var gs: Node = GameStateScript.new()
	gs.load_static_data()
	var f_pre: float = float(tod.compute_blended_fog(600.0, gs.regions_data)["fog_density"])
	var f_mid: float = float(tod.compute_blended_fog(720.0, gs.regions_data)["fog_density"])
	var f_post: float = float(tod.compute_blended_fog(840.0, gs.regions_data)["fog_density"])
	_assert_near(f_pre, 0.014, 0.0005, "Fog density before blend zone matches R1")
	_assert_true(f_mid > f_pre and f_mid < f_post, "Fog density blends smoothly across seam (%.4f < %.4f < %.4f)" % [f_pre, f_mid, f_post])
	_assert_near(f_post, 0.022, 0.0005, "Fog density after blend zone matches R2")
	# Resting at a Hearthstone during overcast day smoothly rolls forward into starry night & eases fog
	var tod_rest: Node = TimeOfDayScript.new()
	tod_rest.update_traveler_progress(1350.0, 1, true)
	var day_fog: float = float(tod_rest.compute_lighting_state(tod_rest.time_of_day, {"index": 1, "fog_density": 0.022})["fog_density"])
	_assert_true(TimeOfDayScript.compute_night_factor(tod_rest.time_of_day) < 0.1, "Starts in overcast day at 1350m")
	tod_rest.set_resting_at_hearth(true)
	for _i in range(240): # 12 s
		tod_rest.advance_time(0.05)
	var rest_night: float = TimeOfDayScript.compute_night_factor(tod_rest.time_of_day)
	var rest_fog: float = float(tod_rest.compute_lighting_state(tod_rest.time_of_day, {"index": 1, "fog_density": 0.022})["fog_density"])
	_assert_true(rest_night >= 0.90, "Resting at Hearthstone rolls into starry night within 12s (got %.3f)" % rest_night)
	_assert_true(rest_fog < day_fog, "Resting eases fog density slightly for stargazing (%.4f < %.4f)" % [rest_fog, day_fog])
	tod_rest.free()

	gs.free()
	tod.free()


func _test_main_scene_and_shaders() -> void:
	var shader_paths: Array[String] = [
		"res://shaders/starry_sky.gdshader",
		"res://shaders/road_frost_sheen.gdshader",
		"res://shaders/mirror_water.gdshader",
	]
	for path in shader_paths:
		var sh: Resource = load(path)
		_assert_true(sh is Shader, "%s should load as Shader" % path)
		if sh is Shader:
			_assert_true(not (sh as Shader).code.is_empty(), "%s code must not be empty" % path)

	var packed: Resource = load("res://scenes/main.tscn")
	_assert_true(packed is PackedScene, "main.tscn should load as PackedScene")
	if packed is PackedScene:
		var main_inst: Node = (packed as PackedScene).instantiate()
		_assert_true(main_inst != null, "main.tscn should instantiate")
		if main_inst != null:
			var we: WorldEnvironment = main_inst.get_node_or_null("WorldEnvironment")
			var sun: DirectionalLight3D = main_inst.get_node_or_null("SunLight")
			var star: DirectionalLight3D = main_inst.get_node_or_null("StarLight")
			var wr: Node3D = main_inst.get_node_or_null("WorldRoot")
			var mtns: MeshInstance3D = main_inst.get_node_or_null("DistantMountains") as MeshInstance3D
			_assert_true(we != null and we.environment != null, "Main has WorldEnvironment with Environment")
			_assert_true(sun != null, "Main has SunLight")
			_assert_true(star != null, "Main has StarLight")
			_assert_true(wr != null, "Main has WorldRoot")
			_assert_true(mtns != null and mtns.mesh != null, "Main has DistantMountains mesh")

			var gs: Node = GameStateScript.new()
			gs.load_static_data()
			var tod: Node = TimeOfDayScript.new()
			tod.bind_environment(we, sun, star)
			_assert_true(we.environment.tonemap_mode == Environment.TONE_MAPPER_AGX, "Environment tonemap_mode is AgX")
			_assert_true(we.environment.adjustment_enabled, "AgX post-processing adjustment enabled")
			_assert_true(we.environment.adjustment_contrast >= 1.04 and we.environment.adjustment_contrast <= 1.10, "AgX adjustment_contrast in [1.04, 1.10] (got %.3f)" % we.environment.adjustment_contrast)
			_assert_true(we.environment.adjustment_saturation >= 1.04 and we.environment.adjustment_saturation <= 1.10, "AgX adjustment_saturation in [1.04, 1.10] (got %.3f)" % we.environment.adjustment_saturation)
			_assert_true(we.environment.volumetric_fog_enabled, "Volumetric fog enabled")
			_assert_true(we.environment.volumetric_fog_temporal_reprojection_enabled, "Volumetric fog temporal reprojection enabled")
			_assert_true(we.environment.volumetric_fog_temporal_reprojection_amount >= 0.5, "Volumetric fog temporal reprojection amount tuned (got %.2f)" % we.environment.volumetric_fog_temporal_reprojection_amount)
			_assert_true(sun.directional_shadow_max_distance > 100.0, "SunLight directional_shadow_max_distance > 100.0 (got %.1f)" % sun.directional_shadow_max_distance)
			_assert_true(star.directional_shadow_max_distance > 100.0, "StarLight directional_shadow_max_distance > 100.0 (got %.1f)" % star.directional_shadow_max_distance)
			_assert_true(sun.directional_shadow_blend_splits, "SunLight directional_shadow_blend_splits enabled")
			_assert_true(star.directional_shadow_blend_splits, "StarLight directional_shadow_blend_splits enabled")
			_assert_true(sun.directional_shadow_split_1 < 0.10, "SunLight split_1 tightened for near crispness (got %.2f)" % sun.directional_shadow_split_1)
			_assert_near(we.environment.fog_sky_affect, 0.0, 0.001, "fog_sky_affect == 0.0 so stars show through fog")
			_assert_near(we.environment.volumetric_fog_sky_affect, 0.0, 0.001, "volumetric_fog_sky_affect == 0.0")
			_assert_true(we.environment.ssao_enabled, "SSAO enabled")
			_assert_true(we.environment.ssil_enabled, "SSIL enabled")
			_assert_true(we.environment.ssr_enabled, "SSR enabled")
			tod.free()
			gs.free()
			main_inst.free()
