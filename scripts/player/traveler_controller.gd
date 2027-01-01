class_name TravelerController
extends CharacterBody3D

signal footstep_triggered(surface_type: String, world_pos: Vector3, is_brisk: bool)
signal interact_requested(target: Node)
signal rest_state_changed(is_resting: bool)

@export var base_walk_speed: float = 2.4
@export var brisk_walk_speed: float = 3.4
@export var acceleration: float = 6.5
@export var deceleration: float = 8.0
@export var turn_speed: float = 7.5
@export var gravity: float = 18.0
@export var step_distance_base: float = 1.15
@export var step_distance_brisk: float = 1.35
@export var rest_time_scale: float = 6.0

var is_resting: bool = false
var gameplay_active: bool = false
var current_wind_strength: float = 0.40
var debug_speed_multiplier: float = 1.0

var _step_accum: float = 0.0
var _stride_phase: float = 0.0
var _base_visual_y: float = 0.0
var _reduce_motion_override: Variant = null

var _body_visual: Node3D = null
var _camera_rig: CameraRig = null
var _surface_ray: RayCast3D = null
var _interact_area: Area3D = null
var _cloak_mesh: MeshInstance3D = null


func _ready() -> void:
	max_slides = 6
	wall_min_slide_angle = 0.15
	_ensure_nodes()
	if _body_visual != null:
		_base_visual_y = _body_visual.position.y
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.regions_meta is Dictionary:
		base_walk_speed = float(gs.regions_meta.get("base_walk_speed_mps", base_walk_speed))
		brisk_walk_speed = float(gs.regions_meta.get("brisk_walk_speed_mps", brisk_walk_speed))


func _ensure_nodes() -> void:
	if _body_visual == null:
		_body_visual = get_node_or_null("BodyVisual") as Node3D
	if _camera_rig == null:
		_camera_rig = get_node_or_null("CameraPivot") as CameraRig
	if _surface_ray == null:
		_surface_ray = get_node_or_null("SurfaceRayCast") as RayCast3D
	if _interact_area == null:
		_interact_area = get_node_or_null("InteractArea") as Area3D
	if _cloak_mesh == null and _body_visual != null:
		_cloak_mesh = _body_visual.get_node_or_null("CloakMesh") as MeshInstance3D


func set_debug_speed_multiplier(mult: float) -> void:
	if not OS.is_debug_build():
		debug_speed_multiplier = 1.0
		return
	debug_speed_multiplier = clampf(mult, 1.0, 12.0)


func set_reduce_motion_override(enabled: Variant) -> void:
	_reduce_motion_override = enabled


func is_reduce_motion_enabled() -> bool:
	if _reduce_motion_override != null:
		return bool(_reduce_motion_override)
	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.settings is Dictionary:
			return bool(gs.settings.get("reduce_motion", false))
	return false


func compute_stride_bob(horiz_speed: float, resting: bool) -> float:
	if resting or is_reduce_motion_enabled() or horiz_speed <= 0.15:
		return 0.0
	return absf(sin(_stride_phase)) * 0.032


func compute_target_speed(is_brisk: bool, resting: bool) -> float:
	if resting:
		return 0.0
	var base: float = brisk_walk_speed if is_brisk else base_walk_speed
	return base * (debug_speed_multiplier if OS.is_debug_build() else 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		if is_resting:
			set_resting(false)
		else:
			try_interact()


func set_gameplay_active(active: bool) -> void:
	gameplay_active = active
	if not gameplay_active:
		velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	_ensure_nodes()
	if not gameplay_active:
		velocity = Vector3.ZERO
		return
	var dt: float = clampf(delta, 0.0, 0.1)

	if not is_on_floor():
		velocity.y -= gravity * dt
	else:
		velocity.y = 0.0

	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var is_brisk: bool = Input.is_action_pressed("brisk_walk")

	var wish_dir: Vector3 = Vector3.ZERO
	if not is_resting and input_vec.length_squared() > 0.001:
		var fwd: Vector3 = _camera_rig.get_flat_forward() if _camera_rig != null else Vector3.FORWARD
		var right: Vector3 = _camera_rig.get_flat_right() if _camera_rig != null else Vector3.RIGHT
		wish_dir = (fwd * (-input_vec.y) + right * input_vec.x).normalized()

	var target_speed: float = compute_target_speed(is_brisk, is_resting)
	var target_horiz: Vector3 = wish_dir * target_speed
	var rate: float = acceleration if wish_dir.length_squared() > 0.001 else deceleration
	if OS.is_debug_build() and debug_speed_multiplier > 1.0:
		rate *= clampf(debug_speed_multiplier * 0.65, 1.0, 4.0)
	var blend: float = 1.0 - exp(-rate * dt)

	velocity.x = lerpf(velocity.x, target_horiz.x, blend)
	velocity.z = lerpf(velocity.z, target_horiz.z, blend)

	move_and_slide()

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if _body_visual != null:
		if not is_resting and wish_dir.length_squared() > 0.001:
			var target_yaw: float = atan2(-wish_dir.x, -wish_dir.z)
			_body_visual.rotation.y = lerp_angle(_body_visual.rotation.y, target_yaw, 1.0 - exp(-turn_speed * dt))

		if not is_resting and horiz_speed > 0.15 and is_on_floor():
			_stride_phase += dt * (4.6 + (horiz_speed / maxf(brisk_walk_speed, 0.1)) * 2.2)
			var bob: float = compute_stride_bob(horiz_speed, is_resting)
			_body_visual.position.y = lerpf(_body_visual.position.y, _base_visual_y + bob, 1.0 - exp(-10.0 * dt))
		else:
			var seated_offset: float = -0.34 if is_resting else 0.0
			_body_visual.position.y = lerpf(_body_visual.position.y, _base_visual_y + seated_offset, 1.0 - exp(-6.0 * dt))

	_update_cloak_uniforms(horiz_speed)

	if not is_resting and is_on_floor() and horiz_speed > 0.2:
		_step_accum += horiz_speed * dt
		var threshold: float = step_distance_brisk if is_brisk else step_distance_base
		if OS.is_debug_build() and debug_speed_multiplier > 1.0:
			threshold *= sqrt(debug_speed_multiplier)
		if _step_accum >= threshold:
			_step_accum -= threshold
			footstep_triggered.emit(detect_surface_type(), global_position, is_brisk)


func _update_cloak_uniforms(horiz_speed: float) -> void:
	if _cloak_mesh == null:
		return
	var mat: Material = _cloak_mesh.get_surface_override_material(0)
	if mat == null:
		mat = _cloak_mesh.material_override
	if mat is ShaderMaterial:
		var sm: ShaderMaterial = mat
		sm.set_shader_parameter("u_move_speed", horiz_speed)
		sm.set_shader_parameter("u_wind_strength", current_wind_strength)


func detect_surface_type() -> String:
	if _surface_ray == null or not _surface_ray.is_colliding():
		return "earth"
	var collider: Object = _surface_ray.get_collider()
	if collider is Node:
		var node: Node = collider
		if node.has_meta("surface_type"):
			return String(node.get_meta("surface_type"))
		if node.is_in_group("surface_puddle"):
			return "puddle"
		if node.is_in_group("surface_wood"):
			return "wood_plank"
		if node.is_in_group("surface_stone"):
			return "stone"
	return "earth"


func set_resting(resting: bool, seat_pos: Vector3 = Vector3.ZERO) -> void:
	is_resting = resting
	if is_resting:
		velocity = Vector3.ZERO
		if seat_pos != Vector3.ZERO:
			global_position = seat_pos
	_ensure_nodes()
	if _camera_rig != null and _camera_rig.has_method("set_resting_mode"):
		_camera_rig.set_resting_mode(is_resting)
	if is_inside_tree():
		var tod: Node = get_node_or_null("/root/TimeOfDayManager")
		if tod != null:
			tod.time_scale = rest_time_scale if is_resting else 1.0
			if tod.has_method("set_resting_at_hearth"):
				tod.set_resting_at_hearth(is_resting)
	rest_state_changed.emit(is_resting)


func get_nearest_interactable() -> Node:
	_ensure_nodes()
	if _interact_area == null or not is_inside_tree():
		return null
	var nearest: Node = null
	var nearest_dist_sq: float = INF
	var candidates: Array[Node] = []
	for b in _interact_area.get_overlapping_bodies():
		candidates.append(b)
	for a in _interact_area.get_overlapping_areas():
		candidates.append(a)
	for node in candidates:
		if not node.is_in_group("interactable"):
			continue
		if node is Node3D:
			var d_sq: float = global_position.distance_squared_to((node as Node3D).global_position)
			if d_sq < nearest_dist_sq:
				nearest_dist_sq = d_sq
				nearest = node
	return nearest


func try_interact() -> bool:
	var target: Node = get_nearest_interactable()
	if target == null:
		return false
	interact_requested.emit(target)
	if target.has_method("interact"):
		target.interact(self)
	return true
