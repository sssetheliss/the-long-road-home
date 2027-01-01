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

var _stargaze_override_active: bool = false
var _use_stargaze_override: bool = false
var _vista_stack: Array[Dictionary] = []
var _last_emitted_focus: float = -1.0

var _spring_arm: SpringArm3D = null
var _camera: Camera3D = null


func _ready() -> void:
	_ensure_nodes()
	_apply_transform_and_optics(1.0)
	if mouse_capture_on_ready and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens: float = _get_mouse_sensitivity()
		var motion: InputEventMouseMotion = event
		yaw_rad -= motion.relative.x * 0.0032 * sens
		pitch_deg = clampf(pitch_deg - motion.relative.y * 0.16 * sens, min_pitch_deg, max_pitch_deg)


func _process(delta: float) -> void:
	step_camera(delta)


func _ensure_nodes() -> void:
	if _spring_arm == null:
		_spring_arm = get_node_or_null("SpringArm3D") as SpringArm3D
	if _camera == null and _spring_arm != null:
		_camera = _spring_arm.get_node_or_null("Camera3D") as Camera3D


func _get_mouse_sensitivity() -> float:
	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.settings is Dictionary:
			return float(gs.settings.get("mouse_sensitivity", 0.5))
	return 0.5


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
	if dt <= 0.0:
		return

	# Right-stick gamepad look (only when inside scene tree)
	if is_inside_tree():
		var rx: float = Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
		var ry: float = Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
		var sens: float = _get_mouse_sensitivity()
		if absf(rx) > gamepad_deadzone:
			yaw_rad -= rx * gamepad_look_speed * sens * dt
		if absf(ry) > gamepad_deadzone:
			pitch_deg = clampf(pitch_deg - ry * gamepad_look_speed * 55.0 * sens * dt, min_pitch_deg, max_pitch_deg)

	# Smoothly blend stargaze focus
	var target_focus: float = 1.0 if is_stargaze_active() else 0.0
	var focus_blend: float = 1.0 - exp(-blend_speed * dt)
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
	var desired_fov: float = target_fov + stargaze_fov_bonus * stargaze_focus
	# Lift pivot cleanly above & slightly aside from Traveler's hood (~1.75m top) so cloak never occludes the sky
	var desired_height: float = lerpf(target_height, 2.10, stargaze_focus)
	var desired_x: float = lerpf(0.0, 0.42, stargaze_focus)
	var desired_distance: float = lerpf(target_distance, 0.35, stargaze_focus)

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
