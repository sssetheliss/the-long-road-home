extends SceneTree

const GameStateScript = preload("res://scripts/autoload/game_state.gd")

var _failures: int = 0


func _init() -> void:
	print("=== test_path_pacing.gd ===")
	_test_path_lengths_and_duration()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All Phase 6 path-length & playtime pacing checks passed.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % message)


func _test_path_lengths_and_duration() -> void:
	var gs: Node = GameStateScript.new()
	_assert_true(gs.load_static_data(), "Loaded regions.json")

	var base_speed: float = float(gs.regions_meta.get("base_walk_speed_mps", 2.4))
	var brisk_speed: float = float(gs.regions_meta.get("brisk_walk_speed_mps", 3.4))
	var total_m: float = 0.0

	for rdata in gs.regions_data:
		var path: String = String(rdata["scene_path"])
		var expected: float = float(rdata["length_m"])
		var packed: PackedScene = load(path) as PackedScene
		_assert_true(packed != null, "Loads %s" % path)
		var inst: RegionRoot = packed.instantiate() as RegionRoot
		var actual: float = inst.get_baked_road_length()
		var err_ratio: float = absf(actual - expected) / maxf(expected, 1.0)
		print("  %s: actual=%.1fm (expected=%.1fm, err=%.2f%%)" % [rdata["id"], actual, expected, err_ratio * 100.0])
		_assert_true(err_ratio <= 0.03, "%s baked length within 3%% of %.1fm (got %.1fm)" % [rdata["id"], expected, actual])
		total_m += actual
		inst.free()

	var base_min: float = (total_m / base_speed) / 60.0
	var brisk_min: float = (total_m / brisk_speed) / 60.0
	print("Total path: %.1fm | Base (%.1fm/s): %.2f min | Brisk (%.1fm/s): %.2f min" % [total_m, base_speed, base_min, brisk_speed, brisk_min])

	_assert_true(brisk_min >= 35.0, "Brisk walk must be >= 35.0 min (got %.2f)" % brisk_min)
	_assert_true(base_min >= 45.0 and base_min <= 60.0, "Base walk must be 45.0..60.0 min (got %.2f)" % base_min)
	gs.free()
