extends SceneTree

const GameStateScript = preload("res://scripts/autoload/game_state.gd")

var _failures: int = 0


func _init() -> void:
	print("=== test_phase4_systems.gd ===")
	_test_raven_guide()
	_test_interactables()
	_test_minimal_ui()
	_test_dev_overlay_and_main()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All Phase 4 RavenGuide, Interactables, UI & DevOverlay checks passed.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % message)


func _assert_eq(actual: Variant, expected: Variant, message: String) -> void:
	if actual != expected:
		_failures += 1
		printerr("ASSERTION FAILED: %s (expected=%s, actual=%s)" % [message, str(expected), str(actual)])


func _test_raven_guide() -> void:
	var packed: PackedScene = load("res://scenes/guide/raven_guide.tscn") as PackedScene
	_assert_true(packed != null, "raven_guide.tscn loads")
	var raven: RavenGuide = packed.instantiate() as RavenGuide
	_assert_true(raven != null, "RavenGuide instantiates")

	var perches: Array[Vector3] = [
		Vector3(0, 2, 0),
		Vector3(0, 2, -20),
		Vector3(5, 3, -40),
	]
	raven.set_perch_points(perches)
	_assert_eq(raven.state, RavenGuide.State.PERCHED, "Initial raven state is PERCHED")
	_assert_true(raven.position.distance_to(perches[0]) < 0.01, "Raven snaps to perch 0")

	_assert_true(not raven.check_traveler_proximity(Vector3(0, 0, 50)), "Distant traveler does not trigger takeoff")
	_assert_true(raven.check_traveler_proximity(Vector3(0, 1, 3)), "Close traveler triggers takeoff")
	_assert_eq(raven.state, RavenGuide.State.FLYING, "Raven enters FLYING state")

	var landed_flag: Array[bool] = [false]
	raven.perched.connect(func(_idx: int) -> void: landed_flag[0] = true)
	for _i in range(60):
		raven.step_raven(0.05)

	_assert_eq(raven.state, RavenGuide.State.PERCHED, "Raven returns to PERCHED after flight")
	_assert_true(landed_flag[0], "perched signal emitted on landing")
	_assert_true(raven.position.distance_to(perches[1]) < 0.05, "Raven arrives at perch 1")

	# Final perch chains to next region physical post (never stalls in mid-air)
	raven.set_perch_points([Vector3(0, 2, 0)])
	raven.set_next_region_perch(Vector3(3, 2, -45))
	_assert_true(raven.check_traveler_proximity(Vector3(0, 1, 2)), "Final perch flies straight to next region perch")
	_assert_true(raven.is_flying_to_next_region(), "Raven marked as flying to next region post")

	# Without a next-region perch, final perch transitions smoothly to circling (never hovering perched)
	raven.clear_next_region_perch()
	raven.set_perch_points([Vector3(0, 2, 0)])
	_assert_true(raven.check_traveler_proximity(Vector3(0, 1, 2)), "End-of-game perch transitions smoothly")
	_assert_eq(raven.state, RavenGuide.State.CIRCLING, "Raven circles gracefully when no next perch exists")

	raven.start_circling(Vector3(10, 0, -60), 14.0, 11.0)
	_assert_eq(raven.state, RavenGuide.State.CIRCLING, "Raven enters CIRCLING state")
	var start_pos: Vector3 = raven.position
	for _i in range(15):
		raven.step_raven(0.05)
	_assert_true(raven.position.distance_to(start_pos) > 1.0, "Circling raven advances along orbit")
	raven.free()


func _test_interactables() -> void:
	var gs: Node = GameStateScript.new()
	gs.load_static_data()

	# WaystoneCairn
	var cairn: WaystoneCairn = (load("res://scenes/interactables/waystone_cairn.tscn") as PackedScene).instantiate() as WaystoneCairn
	_assert_true(cairn.is_in_group("interactable"), "WaystoneCairn in interactable group")
	cairn.cairn_id = "cairn_03"
	cairn.constellation_id = 3
	var awakened_text: Array[String] = [""]
	cairn.cairn_awakened.connect(func(_id: String, _cid: int, text: String) -> void: awakened_text[0] = text)

	_assert_true(not cairn.tick_stargaze_proximity(0.2, 0.05, null, gs), "Low stargaze does not awaken cairn")
	var fired: bool = false
	for _i in range(30):
		if cairn.tick_stargaze_proximity(0.95, 0.05, null, gs):
			fired = true
			break
	_assert_true(fired, "Sustained stargaze awakens WaystoneCairn")
	_assert_true(gs.is_constellation_unlocked(3), "WaystoneCairn unlocks constellation 3 in GameState")
	_assert_true(not awakened_text[0].is_empty(), "WaystoneCairn emits poetic line text")
	_assert_true(not cairn.can_interact(), "WaystoneCairn is one-shot")
	cairn.free()

	# Verify per-instance material isolation and EMISSION_OP_MULTIPLY across two cairns
	var cairn_a: WaystoneCairn = (load("res://scenes/interactables/waystone_cairn.tscn") as PackedScene).instantiate() as WaystoneCairn
	var cairn_b: WaystoneCairn = (load("res://scenes/interactables/waystone_cairn.tscn") as PackedScene).instantiate() as WaystoneCairn
	cairn_a.cairn_id = "cairn_01"; cairn_a.constellation_id = 1
	cairn_b.cairn_id = "cairn_02"; cairn_b.constellation_id = 2
	var mat_a: StandardMaterial3D = cairn_a._ensure_unique_material()
	var mat_b: StandardMaterial3D = cairn_b._ensure_unique_material()
	_assert_true(mat_a != mat_b, "Two WaystoneCairns have distinct material instances")
	_assert_eq(mat_a.emission_operator, BaseMaterial3D.EMISSION_OP_MULTIPLY, "Runestone uses EMISSION_OP_MULTIPLY")
	cairn_a.awaken(null, gs)
	_assert_true(mat_a.emission_energy_multiplier > 1.0, "Awakened cairn A glows on carved runes")
	_assert_true(mat_b.emission_energy_multiplier < 0.001, "Unawakened cairn B stays dormant (zero glow leak)")
	_assert_true(cairn_b.get_node_or_null("StarlightFireflies") is GPUParticles3D, "WaystoneCairn has StarlightFireflies")
	var b_light: OmniLight3D = cairn_b.get_node_or_null("AwakenLight") as OmniLight3D
	_assert_true(b_light != null and b_light.light_energy > 0.15, "Dormant WaystoneCairn has subtle beacon light")
	cairn_a.free()
	cairn_b.free()

	# HamletBell
	var bell: HamletBell = (load("res://scenes/interactables/hamlet_bell.tscn") as PackedScene).instantiate() as HamletBell
	_assert_true(bell.is_in_group("interactable"), "HamletBell in interactable group")
	var rung: Array[bool] = [false]
	bell.bell_rung.connect(func(_pos: Vector3) -> void: rung[0] = true)
	_assert_true(bell.interact(null), "HamletBell interacts cleanly")
	_assert_true(rung[0], "HamletBell emits bell_rung")
	_assert_true(not bell.can_interact(), "HamletBell respects cooldown")
	for _i in range(10):
		bell.step_bell(0.05)
	_assert_true(absf(bell.get_swing_angle()) > 0.05, "HamletBell swings on ring")
	bell.free()

	# Hearthstone + Traveler resting toggle
	var hearth: Hearthstone = (load("res://scenes/interactables/hearthstone.tscn") as PackedScene).instantiate() as Hearthstone
	var traveler: TravelerController = (load("res://scenes/player/traveler.tscn") as PackedScene).instantiate() as TravelerController
	_assert_true(hearth.is_in_group("interactable"), "Hearthstone in interactable group")
	_assert_true(hearth.get_node_or_null("StoneRingMesh") != null, "Hearthstone has StoneRingMesh")
	_assert_true(hearth.get_node_or_null("CharredLogsMesh") != null, "Hearthstone has CharredLogsMesh")
	_assert_true(hearth.get_node_or_null("EmberLight") is OmniLight3D, "Hearthstone has EmberLight")
	_assert_eq(hearth.get_prompt_text(), "Rest & Watch the Stars", "Hearthstone idle prompt")
	_assert_true(hearth.interact(traveler), "Hearthstone first interact sits traveler")
	_assert_true(traveler.is_resting, "Traveler is now resting")
	_assert_eq(hearth.get_prompt_text(), "Stand Up", "Hearthstone resting prompt switches to Stand Up")
	hearth.step_cooldown(0.1)
	for _i in range(10):
		hearth.step_cooldown(0.1)
	_assert_true(hearth.interact(traveler), "Hearthstone second interact stands traveler")
	_assert_true(not traveler.is_resting, "Traveler stood up from rest")
	_assert_eq(hearth.get_prompt_text(), "Rest & Watch the Stars", "Hearthstone prompt restores after standing")
	traveler.free()
	hearth.free()

	# Verify solid colliders on WaystoneCairn, Hearthstone & HamletBell + puddle raycast setup
	for sc_path in [
		"res://scenes/interactables/waystone_cairn.tscn",
		"res://scenes/interactables/hearthstone.tscn",
		"res://scenes/interactables/hamlet_bell.tscn",
	]:
		var inst: Node = (load(sc_path) as PackedScene).instantiate()
		var sc: StaticBody3D = inst.get_node_or_null("SolidCollider") as StaticBody3D
		_assert_true(sc != null and sc.collision_layer == 1, "%s has SolidCollider StaticBody3D on layer 1" % sc_path)
		inst.free()

	var tr_ray_inst: TravelerController = (load("res://scenes/player/traveler.tscn") as PackedScene).instantiate() as TravelerController
	var ray: RayCast3D = tr_ray_inst.get_node_or_null("SurfaceRayCast") as RayCast3D
	_assert_true(ray != null and ray.collide_with_areas and ray.collision_mask == 5, "Traveler SurfaceRayCast detects layer 1 terrain + layer 4 puddle Area3D sensors")
	tr_ray_inst.free()

	# EndingThreshold
	var end_door: EndingThreshold = (load("res://scenes/interactables/ending_threshold.tscn") as PackedScene).instantiate() as EndingThreshold
	_assert_true(end_door.is_in_group("interactable"), "EndingThreshold in interactable group")
	var ended: Array[bool] = [false]
	end_door.journey_ended.connect(func() -> void: ended[0] = true)
	_assert_true(end_door.interact(null), "EndingThreshold interacts cleanly")
	_assert_true(ended[0], "EndingThreshold emits journey_ended")
	_assert_true(not end_door.can_interact(), "EndingThreshold is one-shot")
	end_door.free()

	gs.free()


func _test_minimal_ui() -> void:
	var gs: Node = GameStateScript.new()

	var hud: HudOverlay = (load("res://scenes/ui/hud_overlay.tscn") as PackedScene).instantiate() as HudOverlay
	_assert_true(hud.is_in_group("hud_overlay"), "HudOverlay in hud_overlay group")
	hud.set_interact_prompt("[E] Ring Bell")
	_assert_eq(hud.get_interact_prompt(), "[E] Ring Bell", "HudOverlay stores prompt")
	hud.show_poetic_line("The frost remembers.")
	_assert_eq(hud.get_poetic_line(), "The frost remembers.", "HudOverlay stores poetic line")
	hud.free()

	var title: TitleScreen = (load("res://scenes/ui/title_screen.tscn") as PackedScene).instantiate() as TitleScreen
	title.refresh_continue_visibility(false)
	_assert_true(not title.is_continue_visible(), "Continue hidden without save")
	title.refresh_continue_visibility(true)
	_assert_true(title.is_continue_visible(), "Continue visible with save")
	title.free()

	var pause: PauseMenu = (load("res://scenes/ui/pause_menu.tscn") as PackedScene).instantiate() as PauseMenu
	pause.sync_from_game_state(gs)
	pause.set_gamma_value(1.42)
	_assert_true(absf(float(gs.settings["gamma_brightness"]) - 1.42) < 0.001, "PauseMenu updates gamma_brightness")
	pause.free()

	var credits: CreditsScreen = (load("res://scenes/ui/credits_screen.tscn") as PackedScene).instantiate() as CreditsScreen
	credits.show_credits(5, 7)
	_assert_eq(credits.get_stats_text(), "Constellations Awakened: 5 / 7", "CreditsScreen formats constellation count")
	var body_lbl: Label = credits.get_node_or_null("Root/Center/VBox/BodyLabel") as Label
	_assert_true(body_lbl != null and body_lbl.text.contains("Original Code: sssetheliss"), "CreditsScreen names sssetheliss")
	_assert_true(body_lbl != null and not body_lbl.text.contains("Balint Beke") and not body_lbl.text.contains("Mood Inspiration"), "CreditsScreen trims trailing lines")
	credits.free()

	gs.free()


func _test_dev_overlay_and_main() -> void:
	_assert_eq(DevOverlay.is_allowed(), OS.is_debug_build(), "DevOverlay.is_allowed matches OS.is_debug_build")

	var main_inst: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_assert_true(main_inst.get_node_or_null("RavenGuide") is RavenGuide, "Main has RavenGuide")
	_assert_true(main_inst.get_node_or_null("HudOverlay") is HudOverlay, "Main has HudOverlay")
	_assert_true(main_inst.get_node_or_null("TitleScreen") is TitleScreen, "Main has TitleScreen")
	_assert_true(main_inst.get_node_or_null("PauseMenu") is PauseMenu, "Main has PauseMenu")
	_assert_true(main_inst.get_node_or_null("CreditsScreen") is CreditsScreen, "Main has CreditsScreen")
	_assert_true(main_inst.get_node_or_null("DevOverlay") is DevOverlay, "Main has DevOverlay")
	main_inst.free()
