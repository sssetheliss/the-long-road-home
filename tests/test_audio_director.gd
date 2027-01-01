extends SceneTree

const AudioDirectorScript = preload("res://scripts/autoload/audio_director.gd")
const PbrMaterialLibraryScript = preload("res://scripts/world/pbr_material_library.gd")
const VistaZoneScript = preload("res://scripts/interactables/vista_zone.gd")
const HearthstoneScript = preload("res://scripts/interactables/hearthstone.gd")

var _failures: int = 0
var _ran_in_tree: bool = false


func _initialize() -> void:
	print("=== test_audio_director.gd ===")
	_test_bus_layout()
	_test_all_audio_assets_load()
	_test_volume_and_stargaze_math()
	_test_sfx_vol_setting()
	_test_region_and_surface_routing()
	_test_water_ripple_shader_and_library()
	_test_spatial_3d_sfx_off_tree()
	_test_breathing_pockets_and_landmark_swells()


func _process(_delta: float) -> bool:
	if _ran_in_tree:
		return false
	_ran_in_tree = true
	_test_spatial_3d_sfx_in_tree()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All AudioDirector, #62 water/3D SFX & #63 breathing/swell checks passed.")
		quit(0)
	return false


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


func _test_sfx_vol_setting() -> void:
	var ad: Node = AudioDirectorScript.new()
	ad._create_players()
	var sfx_idx: int = AudioServer.get_bus_index("SFX")
	var master_idx: int = AudioServer.get_bus_index("Master")
	_assert_true(sfx_idx >= 0 and master_idx >= 0, "SFX and Master buses exist for sfx_vol check")

	ad.sync_volumes_from_settings({"master_vol": 0.9, "music_vol": 0.8, "ambience_vol": 0.5, "sfx_vol": 0.25})
	var sfx_db_custom: float = AudioServer.get_bus_volume_db(sfx_idx)
	var master_db: float = AudioServer.get_bus_volume_db(master_idx)
	_assert_true(absf(sfx_db_custom - AudioDirectorScript.linear_volume_to_db(0.25)) < 0.05, "SFX bus honors explicit sfx_vol")
	_assert_true(sfx_db_custom < master_db - 6.0, "SFX bus differs independently from Master bus")

	ad.sync_volumes_from_settings({"master_vol": 0.85, "music_vol": 0.78, "ambience_vol": 0.55})
	var sfx_db_fallback: float = AudioServer.get_bus_volume_db(sfx_idx)
	_assert_true(absf(sfx_db_fallback - AudioDirectorScript.linear_volume_to_db(0.85)) < 0.05, "SFX bus falls back to master_vol when sfx_vol missing")
	ad.free()


func _test_water_ripple_shader_and_library() -> void:
	var shader_file: FileAccess = FileAccess.open("res://shaders/mirror_water.gdshader", FileAccess.READ)
	_assert_true(shader_file != null, "mirror_water.gdshader opens for inspection")
	if shader_file != null:
		var src: String = shader_file.get_as_text()
		shader_file.close()
		_assert_true(src.find("length(xz - u_ripple_origin.xz)") == -1, "mirror_water.gdshader does NOT compute ripple dist with scaled xz")
		_assert_true(src.find("ripple_height(v_world_pos.xz)") >= 0, "mirror_water.gdshader evaluates ripple_height in unscaled v_world_pos.xz")
		_assert_true(src.find("v_world_pos.xz * (u_uv_scale * 0.2)") >= 0, "mirror_water.gdshader preserves scaled UV/wave sampling")
		_assert_true(src.find("length(world_xz - u_ripple_origin.xz)") >= 0, "mirror_water.gdshader computes ripple distance in unscaled world_xz")

	var pmat: ShaderMaterial = PbrMaterialLibraryScript.get_puddle_material()
	var wmat: ShaderMaterial = PbrMaterialLibraryScript.get_water_material()
	_assert_true(pmat != null and wmat != null, "PbrMaterialLibrary creates puddle and water ShaderMaterials")

	var puddle_pos: Vector3 = Vector3(2.5, 0.0, -1450.0)
	var causeway_pos: Vector3 = Vector3(-1.2, 0.3, -4820.0)
	PbrMaterialLibraryScript.trigger_water_ripple(puddle_pos, "puddle")
	_assert_eq(pmat.get_shader_parameter("u_ripple_origin"), puddle_pos, "Puddle ripple origin updates")
	_assert_true(absf(float(pmat.get_shader_parameter("u_ripple_time"))) < 0.001, "Puddle ripple time resets to 0.0")

	PbrMaterialLibraryScript.trigger_water_ripple(causeway_pos, "causeway")
	_assert_eq(wmat.get_shader_parameter("u_ripple_origin"), causeway_pos, "Causeway water ripple origin updates")
	_assert_true(absf(float(wmat.get_shader_parameter("u_ripple_time"))) < 0.001, "Causeway water ripple time resets to 0.0")

	PbrMaterialLibraryScript.step_water_ripples(0.75)
	_assert_true(absf(float(pmat.get_shader_parameter("u_ripple_time")) - 0.75) < 0.01, "Puddle ripple time advances by delta")
	_assert_true(absf(float(wmat.get_shader_parameter("u_ripple_time")) - 0.75) < 0.01, "Causeway ripple time advances by delta")

	PbrMaterialLibraryScript.step_water_ripples(10.0)
	_assert_true(absf(float(pmat.get_shader_parameter("u_ripple_time")) - 4.5) < 0.01, "Puddle ripple time clamps at 4.5s")
	_assert_true(absf(float(wmat.get_shader_parameter("u_ripple_time")) - 4.5) < 0.01, "Causeway ripple time clamps at 4.5s")

	# Dry surface should not reset puddle or water ripples
	PbrMaterialLibraryScript.trigger_water_ripple(Vector3(10.0, 0.0, 10.0), "stone")
	_assert_true(absf(float(pmat.get_shader_parameter("u_ripple_time")) - 4.5) < 0.01, "Dry stone does not retrigger puddle ripple")
	_assert_true(absf(float(wmat.get_shader_parameter("u_ripple_time")) - 4.5) < 0.01, "Dry stone does not retrigger water ripple")


func _test_spatial_3d_sfx_off_tree() -> void:
	# Off-tree: must fall back to .position with zero !is_inside_tree() errors
	var ad_off: Node = AudioDirectorScript.new()
	ad_off._create_players()
	_assert_true(ad_off._sfx_3d_pool.size() >= 3, "AudioDirector creates AudioStreamPlayer3D pool")
	var raven_pos: Vector3 = Vector3(14.0, 6.0, -820.0)
	var bell_pos: Vector3 = Vector3(-9.0, 4.5, -2640.0)
	var chime_pos: Vector3 = Vector3(3.5, 2.2, -3910.0)
	_assert_true(ad_off.play_raven_call(raven_pos), "Off-tree play_raven_call(pos) succeeds")
	_assert_eq(ad_off._sfx_3d_pool[0].position, raven_pos, "Off-tree raven sets .position cleanly")
	_assert_true(ad_off.play_hamlet_bell(bell_pos), "Off-tree play_hamlet_bell(pos) succeeds")
	_assert_eq(ad_off._sfx_3d_pool[1].position, bell_pos, "Off-tree bell sets .position cleanly")
	_assert_true(ad_off._sfx_3d_pool[1].max_distance > ad_off._sfx_3d_pool[0].max_distance, "Hamlet bell carries farther than raven call")
	_assert_true(ad_off.play_wind_chime(chime_pos), "Off-tree play_wind_chime(pos) succeeds")
	_assert_eq(ad_off._sfx_3d_pool[2].position, chime_pos, "Off-tree chime sets .position cleanly")
	_assert_true(ad_off._sfx_3d_pool[2].max_distance < ad_off._sfx_3d_pool[0].max_distance, "Wind chime is more intimate than raven call")
	ad_off.free()


func _test_spatial_3d_sfx_in_tree() -> void:
	# In-tree: global_position is configured on AudioStreamPlayer3D nodes
	var raven_pos: Vector3 = Vector3(14.0, 6.0, -820.0)
	var bell_pos: Vector3 = Vector3(-9.0, 4.5, -2640.0)
	var chime_pos: Vector3 = Vector3(3.5, 2.2, -3910.0)
	var ad_in: Node = AudioDirectorScript.new()
	root.add_child(ad_in)
	_assert_true(ad_in.is_inside_tree(), "ad_in is inside SceneTree")
	_assert_true(ad_in._sfx_3d_pool.size() >= 3, "In-tree AudioDirector _ready() creates AudioStreamPlayer3D pool")
	var p_raven: AudioStreamPlayer3D = ad_in._sfx_3d_pool[ad_in._sfx_3d_cursor % ad_in._sfx_3d_pool.size()]
	_assert_true(ad_in.play_raven_call(raven_pos), "In-tree play_raven_call(pos) succeeds")
	_assert_true(p_raven.global_position.distance_to(raven_pos) < 0.01, "In-tree raven sets global_position accurately")
	var p_bell: AudioStreamPlayer3D = ad_in._sfx_3d_pool[ad_in._sfx_3d_cursor % ad_in._sfx_3d_pool.size()]
	_assert_true(ad_in.play_hamlet_bell(bell_pos), "In-tree play_hamlet_bell(pos) succeeds")
	_assert_true(p_bell.global_position.distance_to(bell_pos) < 0.01, "In-tree bell sets global_position accurately")
	var p_chime: AudioStreamPlayer3D = ad_in._sfx_3d_pool[ad_in._sfx_3d_cursor % ad_in._sfx_3d_pool.size()]
	_assert_true(ad_in.play_wind_chime(chime_pos), "In-tree play_wind_chime(pos) succeeds")
	_assert_true(p_chime.global_position.distance_to(chime_pos) < 0.01, "In-tree chime sets global_position accurately")
	root.remove_child(ad_in)
	ad_in.free()


func _test_breathing_pockets_and_landmark_swells() -> void:
	# Pure dB bounds check: strictly < 0 dB even at extreme swell/focus
	var lm_idle: Dictionary = AudioDirectorScript.compute_landmark_mix(0.0, 0.0)
	var lm_peak: Dictionary = AudioDirectorScript.compute_landmark_mix(1.0, 1.0)
	var lm_over: Dictionary = AudioDirectorScript.compute_landmark_mix(5.0, 2.0)
	_assert_true(float(lm_peak["motif_db"]) > float(lm_idle["motif_db"]), "Landmark swell lifts motif presence")
	_assert_true(float(lm_peak["shimmer_db"]) > float(AudioDirectorScript.compute_stargaze_mix(1.0)["shimmer_db"]), "Landmark swell lifts shimmer presence")
	for key in ["motif_db", "shimmer_db", "drone_db"]:
		_assert_true(float(lm_peak[key]) < 0.0, "Peak landmark mix %s stays strictly < 0 dB" % key)
		_assert_true(float(lm_over[key]) < 0.0, "Clamped landmark mix %s stays strictly < 0 dB" % key)
	_assert_true(float(lm_peak["motif_db"]) - float(lm_idle["motif_db"]) >= 2.0, "Motif swell lift >= +2 dB")
	_assert_true(float(lm_peak["motif_db"]) - float(lm_idle["motif_db"]) <= 3.0, "Motif swell lift <= +3 dB")

	var ad: Node = AudioDirectorScript.new()
	ad._create_players()
	ad._drone_player.volume_db = AudioDirectorScript.DRONE_BASE_DB
	ad.set_region(0)
	var music_idx: int = AudioServer.get_bus_index("Music")
	AudioServer.set_bus_volume_db(music_idx, -2.0)
	var drone_before: float = ad._drone_player.volume_db
	var active_motif: AudioStreamPlayer = ad._motif_player
	var motif_active_db: float = active_motif.volume_db

	# Step through full breathing cycle: ACTIVE -> DUCKING -> REST -> SWELLING -> ACTIVE
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.ACTIVE, "Starts in ACTIVE breath state")
	ad._breath_timer = 1.0
	ad.step_breathing_and_swell(1.5)
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.DUCKING, "Enters DUCKING after active phrase timer")
	ad.step_breathing_and_swell(5.0)
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.REST, "Enters REST pocket after duck fade")
	_assert_true(active_motif.volume_db < motif_active_db - 20.0, "Motif player ducks deeply during REST pocket")
	_assert_true(absf(AudioServer.get_bus_volume_db(music_idx) - (-2.0)) < 0.01, "Music bus volume is untouched during breathing pocket")
	_assert_true(absf(ad._drone_player.volume_db - drone_before) < 0.01, "tagelharpa drone stays audible and unducked during breathing pocket")
	_assert_true(ad._breath_timer >= 15.0 and ad._breath_timer <= 25.0, "REST pocket lasts 15-25s")

	ad.step_breathing_and_swell(26.0)
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.SWELLING, "Exits REST pocket into SWELLING")
	ad.step_breathing_and_swell(5.0)
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.ACTIVE, "Returns to ACTIVE after swell back")
	_assert_true(absf(active_motif.volume_db - AudioDirectorScript.MOTIF_BASE_DB) < 0.1, "Motif returns to base dB after swell")

	# Suppression by landmark swell (multi-source + easing)
	ad._breath_timer = 0.5
	ad.step_breathing_and_swell(1.0)
	ad.step_breathing_and_swell(5.0)
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.REST, "Re-enters REST before swell suppression check")
	ad.set_landmark_swell(1.0, "vista_test")
	ad.set_landmark_swell(0.7, "hearth_test")
	ad.step_breathing_and_swell(3.0)
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.ACTIVE, "Landmark swell suppresses silence back to ACTIVE")
	_assert_true(ad.landmark_swell > 0.9, "Landmark swell eases up toward target")
	_assert_true(active_motif.volume_db > AudioDirectorScript.MOTIF_BASE_DB + 1.5, "Landmark swell lifts active motif volume")
	_assert_true(active_motif.volume_db < 0.0, "Active motif volume stays strictly < 0 dB")
	ad.set_landmark_swell(0.0, "vista_test")
	ad.step_breathing_and_swell(3.0)
	_assert_true(absf(ad.landmark_swell - 0.7) < 0.05, "Exiting vista preserves active hearthstone swell")
	ad.set_landmark_swell(0.0, "hearth_test")
	ad.step_breathing_and_swell(4.0)
	_assert_true(ad.landmark_swell < 0.01, "Landmark swell eases back to 0 on exit")

	# Suppression during cairn awakening
	ad._breath_timer = 0.5
	ad.play_cairn_awakening()
	ad.step_breathing_and_swell(1.0)
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.ACTIVE, "Cairn awakening suppresses breathing silence")
	ad._cairn_suppress_timer = 0.0

	# Suppression in Region 6 (EndingThreshold)
	ad.set_region(6)
	ad._breath_timer = 0.5
	ad.step_breathing_and_swell(5.0)
	_assert_eq(ad._breath_state, AudioDirectorScript.BreathState.ACTIVE, "Region 6 EndingThreshold suppresses breathing silence")

	# VistaZone & Hearthstone off-tree swell helper guards execute cleanly
	var vz: Area3D = VistaZoneScript.new()
	vz._set_audio_swell(1.0)
	vz._set_audio_swell(0.0)
	vz.free()
	var hs: Node = HearthstoneScript.new()
	hs._set_audio_swell(0.85)
	hs._set_audio_swell(0.0)
	hs.free()
	ad.free()
