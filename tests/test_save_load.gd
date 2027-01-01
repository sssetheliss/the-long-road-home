extends SceneTree

const GameStateScript = preload("res://scripts/autoload/game_state.gd")
const TEMP_SAVE_PATH: String = "user://test_phase1_save.json"

var _failures: int = 0


func _init() -> void:
	print("=== test_save_load.gd ===")
	_test_static_data()
	_test_constellation_bitmask()
	_test_save_load_roundtrip()
	_test_corrupt_and_missing_recovery()
	_cleanup_temp_file()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All Phase 1 GameState & data checks passed.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % message)


func _assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures += 1
		printerr("ASSERTION FAILED: %s (expected=%s, actual=%s)" % [message, str(expected), str(actual)])


func _cleanup_temp_file() -> void:
	var abs_save: String = ProjectSettings.globalize_path(TEMP_SAVE_PATH)
	if FileAccess.file_exists(TEMP_SAVE_PATH):
		DirAccess.remove_absolute(abs_save)
	var tmp_path: String = "%s.tmp" % TEMP_SAVE_PATH
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))


func _write_raw(path: String, content: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	_assert_true(file != null, "Should open %s for writing" % path)
	if file != null:
		file.store_string(content)
		file.close()


func _test_static_data() -> void:
	var gs: Node = GameStateScript.new()
	_assert_true(gs.load_static_data(), "load_static_data() should succeed")
	_assert_eq(gs.regions_data.size(), 7, "Should load exactly 7 regions")

	var total_length: float = 0.0
	for region in gs.regions_data:
		total_length += float(region.get("length_m", 0.0))
	_assert_true(absf(total_length - 7630.0) < 0.01, "Total region length should equal 7630.0 m (got %.2f)" % total_length)

	var cairns: Array = gs.waystone_lines.get("cairns", [])
	var echoes: Array = gs.waystone_lines.get("echoes", [])
	_assert_eq(cairns.size(), 7, "Should load 7 waystone cairn lines")
	_assert_eq(echoes.size(), 5, "Should load 5 echo lines")
	_assert_eq(cairns.size() + echoes.size(), 12, "Total poetic lines should equal 12")
	gs.free()


func _test_constellation_bitmask() -> void:
	var gs: Node = GameStateScript.new()
	_assert_true(not gs.unlock_constellation(0), "Constellation 0 should be rejected")
	_assert_true(not gs.unlock_constellation(8), "Constellation 8 should be rejected")
	_assert_true(not gs.unlock_constellation(-1), "Constellation -1 should be rejected")
	_assert_eq(gs.get_unlocked_constellation_count(), 0, "Initial unlocked count should be 0")

	for cid in range(1, 8):
		_assert_true(gs.unlock_constellation(cid), "Constellation %d should unlock" % cid)
		_assert_true(gs.is_constellation_unlocked(cid), "Constellation %d should report unlocked" % cid)
		_assert_true(not gs.unlock_constellation(cid), "Duplicate unlock of %d should return false" % cid)

	_assert_eq(gs.unlocked_constellations_mask, 127, "Full mask for 1..7 should be 127")
	_assert_eq(gs.get_unlocked_constellation_count(), 7, "Full unlocked count should be 7")
	gs.free()


func _test_save_load_roundtrip() -> void:
	_cleanup_temp_file()
	var gs_write: Node = GameStateScript.new()
	gs_write.set_current_region(4, false)
	gs_write.unlock_constellation(1)
	gs_write.unlock_constellation(3)
	gs_write.unlock_constellation(5)
	gs_write.mark_echo_visited("echo_02")
	gs_write.mark_echo_visited("echo_02")
	gs_write.journey_completed = true
	gs_write.update_setting("master_vol", 0.62)
	gs_write.update_setting("music_vol", 0.44)
	gs_write.update_setting("ambience_vol", 0.91)
	gs_write.update_setting("sfx_vol", 0.37)
	gs_write.update_setting("mouse_sensitivity", 1.35)
	gs_write.update_setting("subtitles_enabled", false)
	gs_write.update_setting("invert_y", true)
	gs_write.update_setting("reduce_motion", true)
	gs_write.update_setting("gamma_brightness", 1.28)

	var err: Error = gs_write.save_to_path(TEMP_SAVE_PATH)
	_assert_eq(err, OK, "save_to_path should return OK")
	_assert_true(gs_write.has_save(TEMP_SAVE_PATH), "has_save should be true after saving")
	gs_write.free()

	var gs_read: Node = GameStateScript.new()
	var loaded: bool = gs_read.load_from_path(TEMP_SAVE_PATH)
	_assert_true(loaded, "load_from_path should return true for valid save")
	_assert_eq(gs_read.current_region_index, 4, "current_region_index round-trip")
	_assert_eq(gs_read.unlocked_constellations_mask, 21, "constellation mask 1|4|16=21 round-trip")
	_assert_eq(gs_read.visited_echoes.size(), 1, "Duplicate echo should not persist twice")
	_assert_eq(gs_read.visited_echoes[0], "echo_02", "visited_echoes round-trip")
	_assert_eq(gs_read.journey_completed, true, "journey_completed round-trip")
	_assert_true(absf(float(gs_read.settings["master_vol"]) - 0.62) < 0.001, "master_vol round-trip")
	_assert_true(absf(float(gs_read.settings["music_vol"]) - 0.44) < 0.001, "music_vol round-trip")
	_assert_true(absf(float(gs_read.settings["ambience_vol"]) - 0.91) < 0.001, "ambience_vol round-trip")
	_assert_true(absf(float(gs_read.settings["sfx_vol"]) - 0.37) < 0.001, "sfx_vol round-trip")
	_assert_true(absf(float(gs_read.settings["mouse_sensitivity"]) - 1.35) < 0.001, "mouse_sensitivity round-trip")
	_assert_eq(bool(gs_read.settings["subtitles_enabled"]), false, "subtitles_enabled round-trip")
	_assert_eq(bool(gs_read.settings["invert_y"]), true, "invert_y round-trip")
	_assert_eq(bool(gs_read.settings["reduce_motion"]), true, "reduce_motion round-trip")
	_assert_true(absf(float(gs_read.settings["gamma_brightness"]) - 1.28) < 0.001, "gamma_brightness round-trip")
	gs_read.update_setting("sfx_vol", 1.8)
	_assert_true(absf(float(gs_read.settings["sfx_vol"]) - 1.0) < 0.001, "sfx_vol clamps upper bound")
	gs_read.update_setting("sfx_vol", -0.5)
	_assert_true(absf(float(gs_read.settings["sfx_vol"]) - 0.0) < 0.001, "sfx_vol clamps lower bound")
	gs_read.free()

	# Schema v1 backward-compatibility: older save missing sfx_vol/invert_y/reduce_motion
	_cleanup_temp_file()
	_write_raw(TEMP_SAVE_PATH, """{
		"schema_version": 1,
		"current_region_index": 2,
		"unlocked_constellations_mask": 3,
		"visited_echoes": ["echo_01"],
		"journey_completed": false,
		"settings": {
			"master_vol": 0.72,
			"music_vol": 0.65,
			"ambience_vol": 0.48,
			"mouse_sensitivity": 0.8,
			"subtitles_enabled": true,
			"gamma_brightness": 1.1
		}
	}""")
	var gs_legacy: Node = GameStateScript.new()
	_assert_true(gs_legacy.load_from_path(TEMP_SAVE_PATH), "Legacy v1 save without #65 keys loads cleanly")
	_assert_eq(gs_legacy.current_region_index, 2, "Legacy v1 region preserved")
	_assert_true(absf(float(gs_legacy.settings["master_vol"]) - 0.72) < 0.001, "Legacy v1 master_vol preserved")
	_assert_true(absf(float(gs_legacy.settings["sfx_vol"]) - 0.85) < 0.001, "Legacy v1 defaults sfx_vol to 0.85")
	_assert_eq(bool(gs_legacy.settings["invert_y"]), false, "Legacy v1 defaults invert_y to false")
	_assert_eq(bool(gs_legacy.settings["reduce_motion"]), false, "Legacy v1 defaults reduce_motion to false")
	gs_legacy.free()


func _test_corrupt_and_missing_recovery() -> void:
	var gs: Node = GameStateScript.new()

	# Missing file
	_cleanup_temp_file()
	gs.set_current_region(3, false)
	_assert_true(not gs.load_from_path(TEMP_SAVE_PATH), "Missing file should return false")
	_assert_eq(gs.current_region_index, 0, "Missing file should reset region index to 0")

	# Truncated JSON
	_write_raw(TEMP_SAVE_PATH, "{broken")
	gs.set_current_region(5, false)
	_assert_true(not gs.load_from_path(TEMP_SAVE_PATH), "Truncated JSON should return false")
	_assert_eq(gs.current_region_index, 0, "Truncated JSON should reset region index to 0")
	_assert_eq(gs.unlocked_constellations_mask, 0, "Truncated JSON should reset constellations")

	# Array root instead of Dictionary
	_write_raw(TEMP_SAVE_PATH, "[1,2,3]")
	gs.unlock_constellation(2)
	_assert_true(not gs.load_from_path(TEMP_SAVE_PATH), "Array JSON should return false")
	_assert_eq(gs.unlocked_constellations_mask, 0, "Array JSON should reset constellations")

	# Mismatched schema_version
	_write_raw(TEMP_SAVE_PATH, "{\"schema_version\": 999, \"current_region_index\": 6}")
	gs.set_current_region(2, false)
	_assert_true(not gs.load_from_path(TEMP_SAVE_PATH), "Mismatched schema_version should return false")
	_assert_eq(gs.current_region_index, 0, "Mismatched schema_version should reset region index")
	_assert_true(absf(float(gs.settings["gamma_brightness"]) - 1.0) < 0.001, "Corrupt recovery restores default gamma")

	gs.free()
