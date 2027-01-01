extends Node3D

const TITLE_DIORAMA_OFFSET: Vector3 = Vector3(3.2, 2.15, 3.0)
const TITLE_DIORAMA_LOOK_OFFSET: Vector3 = Vector3(-0.2, 1.45, -20.0)
const TITLE_BLEND_DURATION: float = 1.15
const ENDING_GLIDE_DURATION: float = 2.7
const ENDING_FADE_DELAY: float = 1.2
const ENDING_FADE_DURATION: float = 1.5

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var star_light: DirectionalLight3D = $StarLight
@onready var world_root: WorldStreamer = $WorldRoot
@onready var distant_mountains: MeshInstance3D = $DistantMountains
@onready var traveler: TravelerController = $Traveler
@onready var raven_guide: RavenGuide = $RavenGuide
@onready var hud_overlay: HudOverlay = $HudOverlay
@onready var title_screen: TitleScreen = $TitleScreen
@onready var pause_menu: PauseMenu = $PauseMenu
@onready var credits_screen: CreditsScreen = $CreditsScreen
@onready var dev_overlay: DevOverlay = $DevOverlay

var _in_gameplay: bool = false
var _is_paused: bool = false
var _in_title_diorama: bool = false
var _ending_active: bool = false
var _title_diorama_time: float = 0.0
var _path_warn_cooldown: float = 0.0
var _camera_tween: Tween = null


func _ready() -> void:
	if world_env != null and world_env.environment != null:
		world_env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX

	var tod: Node = get_node_or_null("/root/TimeOfDayManager")
	if tod != null and tod.has_method("bind_environment"):
		tod.bind_environment(world_env, sun_light, star_light)
		if tod.has_signal("time_updated"):
			tod.time_updated.connect(func(_t: float, night: float) -> void:
				PbrMaterialLibrary.update_night_factor(night)
			)

	PbrMaterialLibrary.apply_wool_pbr_to_traveler(traveler)
	if world_root != null:
		if world_root.has_signal("ending_triggered"):
			world_root.ending_triggered.connect(trigger_ending)
		world_root.warp_to_region(0, traveler)
	if distant_mountains != null and traveler != null:
		distant_mountains.global_position = Vector3(traveler.global_position.x, traveler.global_position.y - 12.0, traveler.global_position.z)

	_wire_ui()
	_wire_audio()
	_enter_title_mode()


func _wire_audio() -> void:
	if traveler != null:
		traveler.footstep_triggered.connect(_on_traveler_footstep)
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad == null:
		return
	if traveler != null:
		var rig: CameraRig = traveler.get_node_or_null("CameraPivot") as CameraRig
		if rig != null:
			rig.stargaze_focus_changed.connect(ad.set_stargaze_focus)
	if raven_guide != null:
		raven_guide.takeoff_started.connect(func(_from_pos: Vector3, _to_pos: Vector3) -> void:
			ad.play_raven_call(_from_pos)
		)


func _on_traveler_footstep(surface_type: String, world_pos: Vector3, is_brisk: bool) -> void:
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null:
		ad.play_footstep(surface_type, world_pos, is_brisk)
	if surface_type == "puddle" or (world_root != null and world_root.active_region_index == 4):
		PbrMaterialLibrary.trigger_water_ripple(world_pos, surface_type)


func _wire_ui() -> void:
	if title_screen != null:
		title_screen.start_new_journey.connect(_on_start_new_journey)
		title_screen.continue_journey.connect(_on_continue_journey)
		title_screen.quit_requested.connect(func() -> void: get_tree().quit())

	if pause_menu != null:
		pause_menu.resume_requested.connect(_resume_gameplay)
		pause_menu.return_to_title_requested.connect(_enter_title_mode)

	if credits_screen != null:
		credits_screen.credits_finished.connect(_enter_title_mode)

	if dev_overlay != null:
		if dev_overlay.has_signal("region_warp_requested"):
			dev_overlay.region_warp_requested.connect(_on_dev_region_warp)
		if dev_overlay.has_signal("speed_multiplier_changed") and traveler != null:
			dev_overlay.speed_multiplier_changed.connect(traveler.set_debug_speed_multiplier)


func _unhandled_input(event: InputEvent) -> void:
	if not _in_gameplay or _ending_active:
		return
	if event.is_action_pressed("pause"):
		if _is_paused:
			_resume_gameplay()
		else:
			_open_pause()


func _process(_delta: float) -> void:
	if not _is_paused:
		PbrMaterialLibrary.step_water_ripples(_delta)
	if distant_mountains != null and traveler != null:
		distant_mountains.global_position = Vector3(traveler.global_position.x, traveler.global_position.y - 12.0, traveler.global_position.z)
	if _in_title_diorama:
		_update_title_diorama_camera(_delta)
		return
	if not _in_gameplay or _is_paused or _ending_active or traveler == null or hud_overlay == null:
		return
	if _path_warn_cooldown > 0.0:
		_path_warn_cooldown = maxf(0.0, _path_warn_cooldown - clampf(_delta, 0.0, 0.1))
	if raven_guide != null:
		raven_guide.check_traveler_proximity(traveler.global_position)

	# Keep Traveler from wandering behind the Awakening Barrow start enclosure
	if world_root != null and world_root.active_region_index == 0 and traveler.global_position.z > 3.5:
		traveler.global_position.z = 3.5
		if _path_warn_cooldown <= 0.0:
			hud_overlay.show_poetic_line("Nothing waits behind the barrow. The road runs ahead.", 4.5, true)
			_path_warn_cooldown = 10.0

	# Soft lateral path boundary + poetic whisper (prevents falling off causeway or map edges)
	if world_root != null and not traveler.is_resting:
		var info: Dictionary = world_root.get_road_lateral_info(traveler.global_position)
		if bool(info["valid"]):
			var is_cw: bool = bool(info["is_causeway"])
			var soft_limit: float = 2.40 if is_cw else 36.0
			var dist: float = float(info["dist"])
			if dist > soft_limit:
				var closest_w: Vector3 = info["closest_world"] as Vector3
				var dir_xz: Vector2 = Vector2(traveler.global_position.x - closest_w.x, traveler.global_position.z - closest_w.z).normalized()
				traveler.global_position.x = closest_w.x + dir_xz.x * soft_limit
				traveler.global_position.z = closest_w.z + dir_xz.y * soft_limit
				if _path_warn_cooldown <= 0.0:
					var msg: String = "The mire waits beneath the planks. I should stay on the path." if is_cw else "The road is all that leads home. I should not leave the path."
					hud_overlay.show_poetic_line(msg, 4.5, true)
					_path_warn_cooldown = 10.0

	var nearest: Node = traveler.get_nearest_interactable()
	if nearest is WaystoneCairn and traveler.get_node_or_null("CameraPivot") != null:
		var rig: CameraRig = traveler.get_node("CameraPivot") as CameraRig
		(nearest as WaystoneCairn).tick_stargaze_proximity(rig.stargaze_focus, _delta, traveler)
	if nearest != null and nearest.has_method("get_prompt_text"):
		var label: String = nearest.get_prompt_text()
		hud_overlay.set_interact_prompt("[E] %s" % label if not label.is_empty() else "")
	else:
		hud_overlay.set_interact_prompt("")


func _is_reduce_motion_enabled() -> bool:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.settings is Dictionary:
		return bool(gs.settings.get("reduce_motion", false))
	return false


func _get_camera_rig_and_cam() -> Array:
	if traveler == null:
		return [null, null]
	var rig: CameraRig = traveler.get_node_or_null("CameraPivot") as CameraRig
	var cam: Camera3D = rig.get_camera() if rig != null else null
	return [rig, cam]


static func _make_look_transform(cam_pos: Vector3, look_at_pos: Vector3) -> Transform3D:
	var dir: Vector3 = look_at_pos - cam_pos
	if dir.length_squared() < 0.0001:
		return Transform3D(Basis.IDENTITY, cam_pos)
	return Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), cam_pos)


func _kill_camera_tween() -> void:
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	_camera_tween = null


func _release_camera_override() -> void:
	_kill_camera_tween()
	var pair: Array = _get_camera_rig_and_cam()
	var rig: CameraRig = pair[0] as CameraRig
	var cam: Camera3D = pair[1] as Camera3D
	if cam != null:
		cam.top_level = false
		cam.transform = Transform3D.IDENTITY
	if rig != null:
		rig.external_camera_override = false


func _enter_title_diorama_camera() -> void:
	_in_title_diorama = true
	_title_diorama_time = 0.0
	_kill_camera_tween()
	var pair: Array = _get_camera_rig_and_cam()
	var rig: CameraRig = pair[0] as CameraRig
	var cam: Camera3D = pair[1] as Camera3D
	if rig != null:
		rig.external_camera_override = true
	if cam != null:
		cam.top_level = true
		cam.fov = 56.0
		_update_title_diorama_camera(0.0)


func _update_title_diorama_camera(delta: float) -> void:
	if traveler == null:
		return
	var pair: Array = _get_camera_rig_and_cam()
	var cam: Camera3D = pair[1] as Camera3D
	if cam == null:
		return
	_title_diorama_time += clampf(delta, 0.0, 0.1)
	var motion_scale: float = 0.0 if _is_reduce_motion_enabled() else 1.0
	var drift: Vector3 = Vector3(
		sin(_title_diorama_time * 0.23) * 0.42,
		sin(_title_diorama_time * 0.17) * 0.16,
		cos(_title_diorama_time * 0.13) * 0.28
	) * motion_scale
	var look_drift: Vector3 = Vector3(
		sin(_title_diorama_time * 0.19) * 0.65,
		cos(_title_diorama_time * 0.15) * 0.35,
		0.0
	) * motion_scale
	var anchor: Vector3 = traveler.global_position if traveler.is_inside_tree() else traveler.position
	var cam_pos: Vector3 = anchor + TITLE_DIORAMA_OFFSET + drift
	var look_target: Vector3 = anchor + TITLE_DIORAMA_LOOK_OFFSET + look_drift
	cam.global_transform = _make_look_transform(cam_pos, look_target)


func _blend_camera_to_gameplay(smooth: bool) -> void:
	_in_title_diorama = false
	_kill_camera_tween()
	var pair: Array = _get_camera_rig_and_cam()
	var rig: CameraRig = pair[0] as CameraRig
	var cam: Camera3D = pair[1] as Camera3D
	if rig == null or cam == null or not smooth or not is_inside_tree():
		_release_camera_override()
		return
	var from_xf: Transform3D = cam.global_transform
	var from_fov: float = cam.fov

	cam.top_level = false
	cam.transform = Transform3D.IDENTITY
	rig.external_camera_override = false
	rig._apply_transform_and_optics(1.0)
	var target_xf: Transform3D = cam.global_transform
	var target_fov: float = rig.base_fov

	cam.top_level = true
	cam.global_transform = from_xf
	cam.fov = from_fov
	rig.external_camera_override = true

	var duration: float = 0.45 if _is_reduce_motion_enabled() else TITLE_BLEND_DURATION
	_camera_tween = create_tween()
	_camera_tween.set_parallel(true)
	_camera_tween.set_trans(Tween.TRANS_CUBIC)
	_camera_tween.set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(cam, "global_transform", target_xf, duration)
	_camera_tween.tween_property(cam, "fov", target_fov, duration)
	_camera_tween.chain().tween_callback(_release_camera_override)


func _enter_title_mode() -> void:
	_in_gameplay = false
	_is_paused = false
	_ending_active = false
	get_tree().paused = false
	if traveler != null:
		traveler.set_gameplay_active(false)
	if world_root != null and world_root.active_region_index != 0:
		world_root.warp_to_region(0, traveler)
	if pause_menu != null:
		pause_menu.close_menu()
	if credits_screen != null:
		credits_screen.visible = false
	if hud_overlay != null:
		hud_overlay.set_interact_prompt("")
		hud_overlay.set_fade_color_alpha(Color.BLACK, 0.0)
	_enter_title_diorama_camera()
	if title_screen != null:
		var gs: Node = get_node_or_null("/root/GameState")
		var has_save: bool = gs != null and gs.has_method("has_save") and gs.has_save()
		var completed: bool = gs != null and "journey_completed" in gs and bool(gs.journey_completed)
		title_screen.refresh_continue_visibility(has_save, completed)
		title_screen.visible = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_start_new_journey() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null:
		gs.reset_journey(true)
		gs.save_to_path()
	var smooth_blend: bool = world_root == null or world_root.active_region_index == 0
	if world_root != null and world_root.active_region_index != 0:
		world_root.warp_to_region(0, traveler)
	_begin_gameplay(smooth_blend)


func _on_continue_journey() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	var target_idx: int = int(gs.current_region_index) if gs != null else 0
	var smooth_blend: bool = world_root != null and world_root.active_region_index == 0 and target_idx == 0
	if world_root != null and world_root.active_region_index != target_idx:
		world_root.warp_to_region(target_idx, traveler)
	_begin_gameplay(smooth_blend)


func _begin_gameplay(smooth_camera_blend: bool = false) -> void:
	_in_gameplay = true
	_is_paused = false
	_ending_active = false
	get_tree().paused = false
	if title_screen != null:
		title_screen.visible = false
	if pause_menu != null:
		pause_menu.close_menu()
	_blend_camera_to_gameplay(smooth_camera_blend)
	if traveler != null:
		traveler.set_gameplay_active(true)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _open_pause() -> void:
	_is_paused = true
	get_tree().paused = true
	if hud_overlay != null:
		hud_overlay.set_interact_prompt("")
	if pause_menu != null:
		pause_menu.open_menu()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _resume_gameplay() -> void:
	_is_paused = false
	get_tree().paused = false
	if pause_menu != null:
		pause_menu.close_menu()
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func trigger_ending() -> void:
	if _ending_active:
		return
	_ending_active = true
	_in_gameplay = false
	_in_title_diorama = false
	if traveler != null:
		traveler.set_gameplay_active(false)
	if hud_overlay != null:
		hud_overlay.set_interact_prompt("")
		hud_overlay.show_poetic_line("Home.", 3.6, true)

	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and ad.has_method("play_dawn_resolution"):
		ad.play_dawn_resolution()

	# Smooth 2.7s camera glide toward the warm glowing Threshold Cottage doorway
	var pair: Array = _get_camera_rig_and_cam()
	var rig: CameraRig = pair[0] as CameraRig
	var cam: Camera3D = pair[1] as Camera3D
	if rig != null and cam != null and is_inside_tree():
		_kill_camera_tween()
		var start_xf: Transform3D = cam.global_transform
		var door_pos: Vector3 = (traveler.global_position if traveler != null else Vector3.ZERO) + Vector3(0.0, 0.0, -4.0)
		if world_root != null:
			var region_node: RegionRoot = world_root._loaded_regions.get(world_root.active_region_index, null) as RegionRoot
			if region_node != null:
				var threshold: EndingThreshold = region_node.get_ending_threshold()
				if threshold != null:
					door_pos = threshold.global_position
		var goal_cam_pos: Vector3 = door_pos + Vector3(0.0, 1.55, 2.35)
		var goal_look_pos: Vector3 = door_pos + Vector3(0.0, 1.55, -2.0)
		var goal_xf: Transform3D = _make_look_transform(goal_cam_pos, goal_look_pos)
		cam.top_level = true
		cam.global_transform = start_xf
		rig.external_camera_override = true
		_camera_tween = create_tween()
		_camera_tween.set_parallel(true)
		_camera_tween.set_trans(Tween.TRANS_SINE)
		_camera_tween.set_ease(Tween.EASE_IN_OUT)
		_camera_tween.tween_property(cam, "global_transform", goal_xf, ENDING_GLIDE_DURATION)
		_camera_tween.tween_property(cam, "fov", 54.0, ENDING_GLIDE_DURATION)

	var gs: Node = get_node_or_null("/root/GameState")
	var unlocked: int = int(gs.get_unlocked_constellation_count()) if gs != null else 0
	await get_tree().create_timer(ENDING_FADE_DELAY).timeout
	if not _ending_active:
		return
	if hud_overlay != null:
		hud_overlay.fade_to(Color(1.0, 0.88, 0.72, 1.0), ENDING_FADE_DURATION)
	await get_tree().create_timer(ENDING_FADE_DURATION).timeout
	if not _ending_active:
		return
	_release_camera_override()
	if credits_screen != null:
		credits_screen.show_credits(unlocked, 7)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_dev_region_warp(region_index: int) -> void:
	_release_camera_override()
	if world_root != null:
		world_root.warp_to_region(region_index, traveler)
	else:
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null:
			gs.set_current_region(region_index, false)
	var tod: Node = get_node_or_null("/root/TimeOfDayManager")
	if tod != null and tod.has_method("set_region_anchor"):
		tod.anchor_enabled = true
		tod.set_region_anchor(region_index)
