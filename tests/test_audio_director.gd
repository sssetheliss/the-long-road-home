extends SceneTree

const AudioDirectorScript = preload("res://scripts/autoload/audio_director.gd")

var _failures: int = 0


func _init() -> void:
	print("=== test_audio_director.gd ===")
	_test_bus_layout()
	_test_all_audio_assets_load()
	_test_volume_and_stargaze_math()
	_test_region_and_surface_routing()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All Phase 5 AudioDirector, bus layout & Nordic folk-noir audio checks passed.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % message)


func _assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures += 1
		printerr("ASSERTION FAILED: %s (expected=%s, actual=%s)" % [message, str(expected), str(actual)])


func _test_bus_layout() -> void:
	var layout: Resource = load("res://default_bus_layout.tres")
	_assert_true(layout is AudioBusLayout, "default_bus_layout.tres loads as AudioBusLayout")
	for bus_name in ["Master", "Music", "Ambience", "SFX"]:
		_assert_true(AudioServer.get_bus_index(bus_name) >= 0, "Audio bus '%s' exists" % bus_name)


func _test_all_audio_assets_load() -> void:
	var paths: Array[String] = [
		"res://audio/ambience/wind_moor.ogg",
		"res://audio/ambience/wind_pines.ogg",
		"res://audio/ambience/wind_hamlet.ogg",
		"res://audio/ambience/wind_mire.ogg",
		"res://audio/ambience/wind_ridge.ogg",
		"res://audio/ambience/wind_dawn.ogg",
		"res://audio/music/tagelharpa_drone_d.ogg",
		"res://audio/music/lyre_motif_wanderer.ogg",
		"res://audio/music/lyre_motif_starlight.ogg",
		"res://audio/music/ridge_frame_drum.ogg",
		"res://audio/music/threshold_dawn_chord.ogg",
		"res://audio/music/cairn_awakening_chime.ogg",
		"res://audio/sfx/step_earth_01.wav",
		"res://audio/sfx/step_earth_02.wav",
		"res://audio/sfx/step_stone_01.wav",
		"res://audio/sfx/step_stone_02.wav",
		"res://audio/sfx/step_wood_01.wav",
		"res://audio/sfx/step_wood_02.wav",
		"res://audio/sfx/step_puddle_01.wav",
		"res://audio/sfx/step_puddle_02.wav",
		"res://audio/sfx/raven_call_01.wav",
		"res://audio/sfx/raven_call_02.wav",
		"res://audio/sfx/hamlet_bell_toll.wav",
		"res://audio/sfx/wind_chime_bone.wav",
	]
	_assert_eq(paths.size(), 24, "Expected 24 generated audio assets (6 amb + 6 music + 12 sfx)")
	for p in paths:
		_assert_true(ResourceLoader.exists(p), "Audio asset exists: %s" % p)
		var res: Resource = load(p)
		_assert_true(res is AudioStream, "Loads as AudioStream: %s" % p)


func _test_volume_and_stargaze_math() -> void:
	_assert_eq(AudioDirectorScript.linear_volume_to_db(0.0), -80.0, "Zero volume maps to -80 dB")
	_assert_true(absf(AudioDirectorScript.linear_volume_to_db(1.0) - 0.0) < 0.01, "Full volume maps to 0 dB")
	_assert_true(AudioDirectorScript.linear_volume_to_db(0.5) < -5.0, "Half volume is attenuated")

	var mix_off: Dictionary = AudioDirectorScript.compute_stargaze_mix(0.0)
	var mix_on: Dictionary = AudioDirectorScript.compute_stargaze_mix(1.0)
	_assert_true(float(mix_off["wind_duck_db"]) <= -8.0, "Default wind mix is softened (<= -8.0 dB)")
	_assert_true(float(mix_on["wind_duck_db"]) < float(mix_off["wind_duck_db"]), "Stargaze ducks wind")
	_assert_true(float(mix_on["shimmer_db"]) > float(mix_off["shimmer_db"]), "Stargaze boosts shimmer")


func _test_region_and_surface_routing() -> void:
	var ad: Node = AudioDirectorScript.new()
	ad._create_players()
	for r_idx in range(7):
		ad.set_region(r_idx)
		_assert_eq(ad.current_region_index, r_idx, "AudioDirector sets region %d" % r_idx)

	# Verify same-track region transition (R0 -> R1) skips restart, while track change (R1 -> R2) swaps cleanly
	ad.set_region(0)
	var player_r0: AudioStreamPlayer = ad._motif_player
	var motif_before: AudioStream = ad._motif_player.stream
	_assert_true(motif_before != null, "Region 0 sets active motif stream")
	ad.set_region(1)
	_assert_eq(ad._motif_player, player_r0, "R0->R1 keeps exact same motif player (zero restart glitch)")
	ad.set_region(2)
	_assert_true(ad._motif_player != player_r0, "R1->R2 crossfades onto secondary motif player")
	ad.set_region(0)
	var motif_r0_again: AudioStream = ad._motif_player.stream
	_assert_true(ad.play_cairn_awakening(), "play_cairn_awakening succeeds")
	_assert_eq(ad._motif_player.stream, motif_r0_again, "Cairn chime does NOT overwrite regional motif player")

	for s_type in ["earth", "stone", "wood_plank", "puddle"]:
		_assert_eq(AudioDirectorScript.resolve_footstep_paths(s_type).size(), 2, "Surface %s has 2 footsteps" % s_type)
		_assert_true(ad.play_footstep(s_type), "play_footstep succeeds for %s" % s_type)

	_assert_eq(
		AudioDirectorScript.resolve_footstep_paths("unknown_moss"),
		AudioDirectorScript.FOOTSTEP_MAP["earth"],
		"Unknown surface falls back to earth"
	)
	_assert_true(ad.play_raven_call(), "play_raven_call succeeds")
	_assert_true(ad.play_hamlet_bell(), "play_hamlet_bell succeeds")
	_assert_true(ad.play_wind_chime(), "play_wind_chime succeeds")
	_assert_true(ad.play_dawn_resolution(), "play_dawn_resolution succeeds")
	_assert_true(not ad._play_sfx_path("res://audio/sfx/does_not_exist.wav", 0.0, 1.0), "Missing SFX degrades gracefully")
	ad.free()
