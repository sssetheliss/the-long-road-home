extends SceneTree

var _failures: int = 0


func _init() -> void:
	print("=== test_traveler_camera.gd ===")
	_test_cloak_shader()
	_test_traveler_scene_and_speeds()
	_test_vista_zone_stack()
	_test_look_to_the_stars()
	_test_accessibility_look_and_motion()
	_test_main_scene_has_traveler()

	if _failures > 0:
		printerr("FAIL: %d assertion(s) failed." % _failures)
		quit(1)
	else:
		print("PASS: All Phase 3 Traveler, CameraRig, VistaZone & Look to the Stars checks passed.")
		quit(0)


func _assert_true(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("ASSERTION FAILED: %s" % message)


func _assert_near(actual: float, expected: float, tol: float, message: String) -> void:
	if absf(actual - expected) > tol:
		_failures += 1
		printerr("ASSERTION FAILED: %s (expected=%.4f, actual=%.4f, tol=%.4f)" % [message, expected, actual, tol])


func _test_cloak_shader() -> void:
	var sh: Resource = load("res://shaders/cloak_wind.gdshader")
	_assert_true(sh is Shader, "cloak_wind.gdshader should load as Shader")
	if sh is Shader:
		_assert_true(not (sh as Shader).code.is_empty(), "cloak_wind.gdshader code must not be empty")


func _test_traveler_scene_and_speeds() -> void:
	var packed: Resource = load("res://scenes/player/traveler.tscn")
	_assert_true(packed is PackedScene, "traveler.tscn should load as PackedScene")
	if not (packed is PackedScene):
		return

	var traveler: TravelerController = (packed as PackedScene).instantiate() as TravelerController
	_assert_true(traveler != null, "Traveler should instantiate as TravelerController")
	if traveler == null:
		return

	_assert_true(traveler.get_node_or_null("CollisionShape3D") != null, "Traveler has CollisionShape3D")
	_assert_true(traveler.get_node_or_null("BodyVisual/CloakMesh") != null, "Traveler has BodyVisual/CloakMesh")
	_assert_true(traveler.get_node_or_null("SurfaceRayCast") != null, "Traveler has SurfaceRayCast")
	_assert_true(traveler.get_node_or_null("InteractArea") != null, "Traveler has InteractArea")
	_assert_true(traveler.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") != null, "Traveler has CameraPivot rig")

	_assert_near(traveler.compute_target_speed(false, false), 2.4, 0.001, "Base walk speed == 2.4 m/s")
	_assert_near(traveler.compute_target_speed(true, false), 3.4, 0.001, "Brisk walk speed == 3.4 m/s")
	_assert_near(traveler.compute_target_speed(false, true), 0.0, 0.001, "Resting speed == 0.0 m/s")
	_assert_near(traveler.compute_target_speed(true, true), 0.0, 0.001, "Resting brisk speed == 0.0 m/s")

	traveler.set_debug_speed_multiplier(6.0)
	if OS.is_debug_build():
		_assert_near(traveler.compute_target_speed(false, false), 2.4 * 6.0, 0.001, "Debug speed boost 6x scales walk speed")
		_assert_near(traveler.compute_target_speed(false, true), 0.0, 0.001, "Debug speed boost stays 0.0 while resting")
	traveler.set_debug_speed_multiplier(1.0)

	traveler.set_resting(true)
	_assert_true(traveler.is_resting, "set_resting(true) sets is_resting")
	traveler.set_resting(false)
	_assert_true(not traveler.is_resting, "set_resting(false) clears is_resting")

	traveler.free()


func _test_vista_zone_stack() -> void:
	var vz_packed: Resource = load("res://scenes/interactables/vista_zone.tscn")
	_assert_true(vz_packed is PackedScene, "vista_zone.tscn should load as PackedScene")
	if vz_packed is PackedScene:
		var vz: Node = (vz_packed as PackedScene).instantiate()
		_assert_true(vz is VistaZone, "vista_zone.tscn root is VistaZone")
		vz.free()

	var tr_packed: PackedScene = load("res://scenes/player/traveler.tscn") as PackedScene
	var traveler: TravelerController = tr_packed.instantiate() as TravelerController
	var rig: CameraRig = traveler.get_node("CameraPivot") as CameraRig
	var arm: SpringArm3D = rig.get_node("SpringArm3D") as SpringArm3D
	var cam: Camera3D = arm.get_node("Camera3D") as Camera3D

	rig.push_vista_zone("causeway_vista", 8.2, 2.8, 74.0, -5.0)
	_assert_true(rig.get_active_vista_count() == 1, "Vista stack count == 1 after push")
	for _i in range(40):
		rig.step_camera(0.05)

	_assert_near(arm.spring_length, 8.2, 0.15, "VistaZone widens spring_length toward 8.2")
	_assert_near(cam.fov, 74.0, 0.5, "VistaZone widens camera FOV toward 74.0")

	rig.pop_vista_zone("causeway_vista")
	_assert_true(rig.get_active_vista_count() == 0, "Vista stack count == 0 after pop")
	for _i in range(45):
		rig.step_camera(0.05)

	_assert_near(arm.spring_length, rig.base_distance, 0.15, "Camera spring_length restores after pop")
	_assert_near(cam.fov, rig.base_fov, 0.5, "Camera FOV restores after pop")

	traveler.free()


func _test_look_to_the_stars() -> void:
	var tr_packed: PackedScene = load("res://scenes/player/traveler.tscn") as PackedScene
	var traveler: TravelerController = tr_packed.instantiate() as TravelerController
	var rig: CameraRig = traveler.get_node("CameraPivot") as CameraRig
	var arm: SpringArm3D = rig.get_node("SpringArm3D") as SpringArm3D
	var cam: Camera3D = arm.get_node("Camera3D") as Camera3D

	rig.set_stargaze_override(true)
	for _i in range(50):
		rig.step_camera(0.05)

	_assert_true(rig.stargaze_focus > 0.98, "Stargaze focus ramps near 1.0 (got %.3f)" % rig.stargaze_focus)
	_assert_true(rad_to_deg(rig.rotation.x) > 40.0, "Stargaze tilts camera pitch skyward (got %.2f deg)" % rad_to_deg(rig.rotation.x))
	_assert_true(rig.position.y > 1.95, "Stargaze lifts camera cleanly above Traveler hood (got y=%.2f)" % rig.position.y)
	_assert_true(arm.spring_length < 0.6, "Stargaze shortens spring arm past cloak (got %.2f)" % arm.spring_length)
	_assert_true(cam.fov > rig.base_fov + 5.0, "Stargaze widens FOV (got %.2f)" % cam.fov)

	rig.set_stargaze_override(false)
	for _i in range(60):
		rig.step_camera(0.05)

	_assert_true(rig.stargaze_focus < 0.02, "Stargaze focus relaxes back near 0.0 (got %.3f)" % rig.stargaze_focus)
	_assert_near(cam.fov, rig.base_fov, 0.6, "FOV relaxes back to base_fov after release")

	# Verify camera never dips below +0.60m when tilting skyward (standing & resting)
	rig.pitch_deg = 75.0
	rig.set_resting_mode(false)
	for _i in range(60):
		rig.step_camera(0.05)
	var cam_y_standing: float = rig.position.y - arm.spring_length * sin(rig.rotation.x)
	_assert_true(cam_y_standing >= 0.60, "Standing +75 deg camera stays above ground (y=%.2f)" % cam_y_standing)

	rig.set_resting_mode(true)
	for _i in range(60):
		rig.step_camera(0.05)
	var cam_y_resting: float = rig.position.y - arm.spring_length * sin(rig.rotation.x)
	_assert_true(cam_y_resting >= 0.60, "Resting +75 deg camera stays above ground (y=%.2f)" % cam_y_resting)

	traveler.free()


func _test_accessibility_look_and_motion() -> void:
	var tr_packed: PackedScene = load("res://scenes/player/traveler.tscn") as PackedScene
	var traveler: TravelerController = tr_packed.instantiate() as TravelerController
	var rig: CameraRig = traveler.get_node("CameraPivot") as CameraRig
	var arm: SpringArm3D = rig.get_node("SpringArm3D") as SpringArm3D
	var cam: Camera3D = arm.get_node("Camera3D") as Camera3D

	# Invert Y for mouse look
	rig.pitch_deg = 0.0
	rig.set_invert_y_override(false)
	rig.apply_mouse_look(Vector2(0.0, 20.0))
	var normal_mouse_pitch: float = rig.pitch_deg
	rig.pitch_deg = 0.0
	rig.set_invert_y_override(true)
	rig.apply_mouse_look(Vector2(0.0, 20.0))
	var inverted_mouse_pitch: float = rig.pitch_deg
	_assert_true(normal_mouse_pitch < 0.0, "Mouse down looks down when invert_y is false")
	_assert_true(inverted_mouse_pitch > 0.0, "Mouse down looks up when invert_y is true")
	_assert_near(inverted_mouse_pitch, -normal_mouse_pitch, 0.001, "invert_y mirrors mouse vertical look")

	# Invert Y for gamepad look
	rig.pitch_deg = 0.0
	rig.set_invert_y_override(false)
	rig.apply_gamepad_look(0.0, 0.8, 0.1)
	var normal_pad_pitch: float = rig.pitch_deg
	rig.pitch_deg = 0.0
	rig.set_invert_y_override(true)
	rig.apply_gamepad_look(0.0, 0.8, 0.1)
	var inverted_pad_pitch: float = rig.pitch_deg
	_assert_true(normal_pad_pitch < 0.0, "Stick down looks down when invert_y is false")
	_assert_true(inverted_pad_pitch > 0.0, "Stick down looks up when invert_y is true")
	_assert_near(inverted_pad_pitch, -normal_pad_pitch, 0.001, "invert_y mirrors gamepad vertical look")

	# Multi-device joypad polling helper handles non-zero device IDs cleanly
	var look_vec: Vector2 = rig.poll_joypad_look_vector([0, 1, 2])
	_assert_true(look_vec.length() <= 2.0, "poll_joypad_look_vector returns bounded Vector2 across devices")
	var rig_src: String = FileAccess.get_file_as_string("res://scripts/player/camera_rig.gd")
	_assert_true(rig_src.contains("Input.get_connected_joypads()"), "CameraRig polls Input.get_connected_joypads()")
	_assert_true(not rig_src.contains("Input.get_joy_axis(0,"), "CameraRig no longer hardcodes device 0")

	# Reduce Motion disables stride bob on TravelerController
	traveler._stride_phase = PI * 0.5
	traveler.set_reduce_motion_override(false)
	_assert_true(traveler.compute_stride_bob(2.4, false) > 0.02, "Normal mode applies walking stride bob")
	traveler.set_reduce_motion_override(true)
	_assert_near(traveler.compute_stride_bob(2.4, false), 0.0, 0.0001, "Reduce Motion disables walking stride bob")

	# Reduce Motion softens stargaze FOV zoom on CameraRig
	rig.set_reduce_motion_override(true)
	rig.set_stargaze_override(true)
	for _i in range(80):
		rig.step_camera(0.05)
	_assert_near(cam.fov, rig.base_fov + rig.stargaze_fov_bonus * 0.5, 0.5, "Reduce Motion softens stargaze FOV zoom")

	# External camera override pauses CameraRig updates (for Title diorama & Ending glide)
	rig.external_camera_override = true
	var frozen_fov: float = cam.fov
	rig.set_stargaze_override(false)
	for _i in range(20):
		rig.step_camera(0.05)
	_assert_near(cam.fov, frozen_fov, 0.001, "external_camera_override holds camera FOV steady")
	rig.external_camera_override = false

	traveler.free()


func _test_main_scene_has_traveler() -> void:
	var packed: Resource = load("res://scenes/main.tscn")
	_assert_true(packed is PackedScene, "main.tscn should load as PackedScene")
	if packed is PackedScene:
		var main_inst: Node = (packed as PackedScene).instantiate()
		var traveler: Node = main_inst.get_node_or_null("Traveler")
		_assert_true(traveler is TravelerController, "Main scene contains TravelerController")
		main_inst.free()
