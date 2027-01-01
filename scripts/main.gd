extends Node3D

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
var _path_warn_cooldown: float = 0.0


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
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad == null:
		return
	if traveler != null:
		traveler.footstep_triggered.connect(ad.play_footstep)
		var rig: CameraRig = traveler.get_node_or_null("CameraPivot") as CameraRig
		if rig != null:
			rig.stargaze_focus_changed.connect(ad.set_stargaze_focus)
	if raven_guide != null:
		raven_guide.takeoff_started.connect(func(_from_pos: Vector3, _to_pos: Vector3) -> void:
			ad.play_raven_call(_from_pos)
		)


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
	if not _in_gameplay:
		return
	if event.is_action_pressed("pause"):
		if _is_paused:
			_resume_gameplay()
		else:
			_open_pause()


func _process(_delta: float) -> void:
	if distant_mountains != null and traveler != null:
		distant_mountains.global_position = Vector3(traveler.global_position.x, traveler.global_position.y - 12.0, traveler.global_position.z)
	if not _in_gameplay or _is_paused or traveler == null or hud_overlay == null:
		return
	if _path_warn_cooldown > 0.0:
		_path_warn_cooldown = maxf(0.0, _path_warn_cooldown - clampf(_delta, 0.0, 0.1))
	if raven_guide != null:
		raven_guide.check_traveler_proximity(traveler.global_position)

	# Keep Traveler from wandering behind the Awakening Barrow start enclosure
	if world_root != null and world_root.active_region_index == 0 and traveler.global_position.z > 3.5:
		traveler.global_position.z = 3.5
		if _path_warn_cooldown <= 0.0:
			hud_overlay.show_poetic_line("Nothing waits behind the barrow. The road runs ahead.", 4.5)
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
					hud_overlay.show_poetic_line(msg, 4.5)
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


func _enter_title_mode() -> void:
	_in_gameplay = false
	_is_paused = false
	get_tree().paused = false
	if traveler != null:
		traveler.set_gameplay_active(false)
	if pause_menu != null:
		pause_menu.close_menu()
	if credits_screen != null:
		credits_screen.visible = false
	if hud_overlay != null:
		hud_overlay.set_interact_prompt("")
		hud_overlay.set_fade_color_alpha(Color.BLACK, 0.0)
	if title_screen != null:
		var gs: Node = get_node_or_null("/root/GameState")
		var has_save: bool = gs != null and gs.has_method("has_save") and gs.has_save()
		title_screen.refresh_continue_visibility(has_save)
		title_screen.visible = true
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_start_new_journey() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null:
		gs.reset_journey(true)
		gs.save_to_path()
	if world_root != null:
		world_root.warp_to_region(0, traveler)
	_begin_gameplay()


func _on_continue_journey() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	var target_idx: int = int(gs.current_region_index) if gs != null else 0
	if world_root != null:
		world_root.warp_to_region(target_idx, traveler)
	_begin_gameplay()


func _begin_gameplay() -> void:
	_in_gameplay = true
	_is_paused = false
	get_tree().paused = false
	if traveler != null:
		traveler.set_gameplay_active(true)
	if title_screen != null:
		title_screen.visible = false
	if pause_menu != null:
		pause_menu.close_menu()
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
	_in_gameplay = false
	if traveler != null:
		traveler.set_gameplay_active(false)
	if hud_overlay != null:
		hud_overlay.set_interact_prompt("")
		hud_overlay.fade_to(Color(1.0, 0.88, 0.72, 1.0), 1.6)
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and ad.has_method("play_dawn_resolution"):
		ad.play_dawn_resolution()
	var gs: Node = get_node_or_null("/root/GameState")
	var unlocked: int = int(gs.get_unlocked_constellation_count()) if gs != null else 0
	await get_tree().create_timer(1.6).timeout
	if credits_screen != null:
		credits_screen.show_credits(unlocked, 7)
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_dev_region_warp(region_index: int) -> void:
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
