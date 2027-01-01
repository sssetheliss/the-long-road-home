class_name CameraRig
extends Node3D

signal stargaze_focus_changed(focus: float)

@export var base_distance: float = 4.2
@export var base_height: float = 1.55
@export var base_fov: float = 62.0
@export var stargaze_pitch_deg: float = 48.0
@export var stargaze_fov_bonus: float = 8.0
@export var min_pitch_deg: float = -52.0
@export var max_pitch_deg: float = 78.0
@export var blend_speed: float = 4.0
@export var gamepad_look_speed: float = 1.8
@export var gamepad_deadzone: float = 0.18
@export var mouse_capture_on_ready: bool = true

var yaw_rad: float = 0.0
var pitch_deg: float = -10.0
var stargaze_focus: float = 0.0
var is_resting: bool = false
var external_camera_override: bool = false

var _stargaze_override_active: bool = false
var _use_stargaze_override: bool = false
var _vista_stack: Array[Dictionary] = []
var _last_emitted_focus: float = -1.0
var _invert_y_override: Variant = null
var _reduce_motion_override: Variant = null

var _spring_arm: SpringArm3D = null
var _camera: Camera3D = null


func _ready() -> void:
	_ensure_nodes()
	if _spring_arm != null and get_parent() is CollisionObject3D:
		_spring_arm.add_excluded_object((get_parent() as CollisionObject3D).get_rid())
	_apply_transform_and_optics(1.0)
	if mouse_capture_on_ready and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if external_camera_override:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event
		apply_mouse_look(motion.relative)


func apply_mouse_look(relative: Vector2) -> void:
	var sens: float = _get_mouse_sensitivity()
	var y_sign: float = -1.0 if is_invert_y_enabled() else 1.0
	yaw_rad -= relative.x * 0.0032 * sens
	pitch_deg = clampf(pitch_deg - relative.y * 0.16 * sens * y_sign, min_pitch_deg, max_pitch_deg)


func apply_gamepad_look(rx: float, ry: float, dt: float) -> void:
	var sens: float = _get_mouse_sensitivity()
	var y_sign: float = -1.0 if is_invert_y_enabled() else 1.0
	if absf(rx) > gamepad_deadzone:
		yaw_rad -= rx * gamepad_look_speed * sens * dt
	if absf(ry) > gamepad_deadzone:
		pitch_deg = clampf(pitch_deg - ry * gamepad_look_speed * 55.0 * sens * dt * y_sign, min_pitch_deg, max_pitch_deg)


func poll_joypad_look_vector(device_ids: Array = []) -> Vector2:
	var ids: Array = device_ids
	if ids.is_empty():
		if not is_inside_tree():
			return Vector2.ZERO
		ids = Input.get_connected_joypads()
	for dev_id in ids:
		var id: int = int(dev_id)
		var rx: float = Input.get_joy_axis(id, JOY_AXIS_RIGHT_X)
		var ry: float = Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y)
		if absf(rx) > gamepad_deadzone or absf(ry) > gamepad_deadzone:
			return Vector2(rx, ry)
	return Vector2.ZERO


func _process(delta: float) -> void:
	step_camera(delta)


func _ensure_nodes() -> void:
	if _spring_arm == null:
		_spring_arm = get_node_or_null("SpringArm3D") as SpringArm3D
	if _camera == null and _spring_arm != null:
		_camera = _spring_arm.get_node_or_null("Camera3D") as Camera3D


func _get_setting(key: String, default_value: Variant) -> Variant:
	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.settings is Dictionary:
			return gs.settings.get(key, default_value)
	return default_value


func _get_mouse_sensitivity() -> float:
	return float(_get_setting("mouse_sensitivity", 0.5))


func set_invert_y_override(enabled: Variant) -> void:
	_invert_y_override = enabled


func is_invert_y_enabled() -> bool:
	if _invert_y_override != null:
		return bool(_invert_y_override)
	return bool(_get_setting("invert_y", false))


func set_reduce_motion_override(enabled: Variant) -> void:
	_reduce_motion_override = enabled


func is_reduce_motion_enabled() -> bool:
	if _reduce_motion_override != null:
		return bool(_reduce_motion_override)
	return bool(_get_setting("reduce_motion", false))


func get_camera() -> Camera3D:
	_ensure_nodes()
	return _camera


func push_vista_zone(zone_id: String, target_distance: float, target_height: float, target_fov: float, pitch_bias_deg: float) -> void:
	pop_vista_zone(zone_id)
	_vista_stack.append({
		"id": zone_id,
		"distance": maxf(target_distance, 1.5),
		"height": target_height,
		"fov": clampf(target_fov, 40.0, 95.0),
		"pitch_bias_deg": pitch_bias_deg,
	})


func pop_vista_zone(zone_id: String) -> void:
	for i in range(_vista_stack.size() - 1, -1, -1):
		if String(_vista_stack[i].get("id", "")) == zone_id:
			_vista_stack.remove_at(i)


func get_active_vista_count() -> int:
	return _vista_stack.size()


func set_resting_mode(resting: bool) -> void:
	is_resting = resting


func set_stargaze_override(active: bool) -> void:
	_use_stargaze_override = true
	_stargaze_override_active = active


func clear_stargaze_override() -> void:
	_use_stargaze_override = false
	_stargaze_override_active = false


func is_stargaze_active() -> bool:
	if _use_stargaze_override:
		return _stargaze_override_active
	if is_inside_tree():
		return Input.is_action_pressed("stargaze")
	return false


func step_camera(delta: float) -> void:
	_ensure_nodes()
	var dt: float = clampf(delta, 0.0, 0.1)
	if dt <= 0.0 or external_camera_override:
		return

	# Right-stick gamepad look across all connected joypads
	if is_inside_tree():
		var look_vec: Vector2 = poll_joypad_look_vector()
		if look_vec != Vector2.ZERO:
			apply_gamepad_look(look_vec.x, look_vec.y, dt)

	var reduce_motion: bool = is_reduce_motion_enabled()
	var effective_blend_speed: float = blend_speed * (0.68 if reduce_motion else 1.0)

	# Smoothly blend stargaze focus
	var target_focus: float = 1.0 if is_stargaze_active() else 0.0
	var focus_blend: float = 1.0 - exp(-effective_blend_speed * dt)
	stargaze_focus = clampf(lerpf(stargaze_focus, target_focus, focus_blend), 0.0, 1.0)
	if stargaze_focus < 0.001 and target_focus == 0.0:
		stargaze_focus = 0.0
	elif stargaze_focus > 0.999 and target_focus == 1.0:
		stargaze_focus = 1.0

	if absf(stargaze_focus - _last_emitted_focus) > 0.0005:
		_last_emitted_focus = stargaze_focus
		stargaze_focus_changed.emit(stargaze_focus)
		if is_inside_tree():
			var tod: Node = get_node_or_null("/root/TimeOfDayManager")
			if tod != null and tod.has_method("set_stargaze_focus"):
				tod.set_stargaze_focus(stargaze_focus)

	_apply_transform_and_optics(focus_blend)


func _apply_transform_and_optics(alpha: float) -> void:
	var target_distance: float = base_distance
	var target_height: float = base_height
	var target_fov: float = base_fov
	var pitch_bias: float = 0.0

	if not _vista_stack.is_empty():
		var top: Dictionary = _vista_stack[_vista_stack.size() - 1]
		target_distance = float(top["distance"])
		target_height = float(top["height"])
		target_fov = float(top["fov"])
		pitch_bias = float(top["pitch_bias_deg"])

	var stargaze_pitch: float = clampf(stargaze_pitch_deg + pitch_deg * 0.35, 22.0, 80.0)
	var desired_pitch: float = lerpf(clampf(pitch_deg + pitch_bias, min_pitch_deg, max_pitch_deg), stargaze_pitch, stargaze_focus)
	var fov_bonus: float = stargaze_fov_bonus * (0.5 if is_reduce_motion_enabled() else 1.0)
	var desired_fov: float = target_fov + fov_bonus * stargaze_focus

	# Base framing: cozy over-shoulder firelight view while resting, lifted clear of hood when stargazing
	var idle_height: float = 1.38 if is_resting else target_height
	var idle_x: float = 0.52 if is_resting else 0.0
	var idle_dist: float = 2.8 if is_resting else target_distance
	var star_height: float = 2.05 if is_resting else 2.10
	var star_x: float = 0.45 if is_resting else 0.42
	var star_dist: float = 0.42 if is_resting else 0.35

	var desired_height: float = lerpf(idle_height, star_height, stargaze_focus)
	var desired_x: float = lerpf(idle_x, star_x, stargaze_focus)
	var desired_distance: float = lerpf(idle_dist, star_dist, stargaze_focus)

	# Deterministic ground-clearance clamp: camera NEVER dips below +0.68m above feet when tilting skyward
	if desired_pitch > 2.0:
		var sin_up: float = sin(deg_to_rad(desired_pitch))
		var min_cam_y: float = 0.68
		if desired_height - desired_distance * sin_up < min_cam_y:
			var max_safe_dist: float = maxf((desired_height - min_cam_y) / maxf(sin_up, 0.001), 0.42)
			desired_distance = minf(desired_distance, max_safe_dist)

	position.x = lerpf(position.x, desired_x, alpha)
	position.y = lerpf(position.y, desired_height, alpha)
	rotation.y = yaw_rad
	rotation.x = lerpf(rotation.x, deg_to_rad(desired_pitch), alpha)

	if _spring_arm != null:
		_spring_arm.spring_length = lerpf(_spring_arm.spring_length, desired_distance, alpha)
	if _camera != null:
		_camera.fov = lerpf(_camera.fov, desired_fov, alpha)


func get_flat_forward() -> Vector3:
	return Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad)).normalized()


func get_flat_right() -> Vector3:
	return Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad)).normalized()
