class_name RavenGuide
extends Node3D

signal takeoff_started(from_pos: Vector3, to_pos: Vector3)
signal perched(perch_index: int)

enum State { PERCHED, FLYING, CIRCLING }

@export var flight_speed: float = 10.5
@export var arc_height: float = 5.5
@export var approach_distance: float = 9.5
@export var wing_flap_speed: float = 11.0
@export var circle_speed_rad: float = 0.42

var state: State = State.PERCHED
var perch_points: Array[Vector3] = []
var current_perch_index: int = 0
var next_region_perch: Vector3 = Vector3.ZERO
var has_next_region_perch: bool = false
var _flying_to_next_region: bool = false

var _flight_from: Vector3 = Vector3.ZERO
var _flight_to: Vector3 = Vector3.ZERO
var _flight_t: float = 0.0
var _flight_duration: float = 1.0
var _flap_phase: float = 0.0

var _circle_center: Vector3 = Vector3.ZERO
var _circle_radius: float = 16.0
var _circle_altitude: float = 12.0
var _circle_angle: float = 0.0

var _left_wing: Node3D = null
var _right_wing: Node3D = null


func _ready() -> void:
	add_to_group("raven_guide")
	_ensure_nodes()


func _process(delta: float) -> void:
	step_raven(delta)


func _ensure_nodes() -> void:
	if _left_wing == null:
		_left_wing = get_node_or_null("LeftWingPivot") as Node3D
	if _right_wing == null:
		_right_wing = get_node_or_null("RightWingPivot") as Node3D


func set_perch_points(points: Array[Vector3]) -> void:
	perch_points = points.duplicate()
	current_perch_index = 0
	state = State.PERCHED
	_flying_to_next_region = false
	_flight_t = 0.0
	if not perch_points.is_empty():
		position = perch_points[0]
		_reset_wings()


func set_next_region_perch(pos: Vector3) -> void:
	next_region_perch = pos
	has_next_region_perch = true


func clear_next_region_perch() -> void:
	has_next_region_perch = false


func is_flying_to_next_region() -> bool:
	return state == State.FLYING and _flying_to_next_region


func accept_region_handoff(points: Array[Vector3]) -> void:
	# Smoothly swap perch list without snapping or freezing when already flying onto Perch_0
	perch_points = points.duplicate()
	current_perch_index = 0
	if _flying_to_next_region and not perch_points.is_empty():
		_flight_to = perch_points[0]
		_flying_to_next_region = false
	else:
		state = State.PERCHED
		_flying_to_next_region = false
		_flight_t = 0.0
		if not perch_points.is_empty():
			position = perch_points[0]
			_reset_wings()


func advance_to_next_perch() -> bool:
	if state == State.FLYING or state == State.CIRCLING:
		return false
	_flight_from = position
	if current_perch_index + 1 < perch_points.size():
		current_perch_index += 1
		_flight_to = perch_points[current_perch_index]
		_flying_to_next_region = false
	elif has_next_region_perch:
		# Fly straight onto Region i+1's physical Perch_0 post (never stops in mid-air!)
		_flight_to = next_region_perch
		_flying_to_next_region = true
	else:
		# End of final region: circle gracefully overhead instead of hovering perched in air
		start_circling(position + Vector3(0.0, 0.0, -18.0), 18.0, 12.0)
		return true
	var dist: float = _flight_from.distance_to(_flight_to)
	_flight_duration = maxf(dist / maxf(flight_speed, 0.5), 0.35)
	_flight_t = 0.0
	state = State.FLYING
	takeoff_started.emit(_flight_from, _flight_to)
	return true


func check_traveler_proximity(traveler_pos: Vector3) -> bool:
	if state != State.PERCHED:
		return false
	if position.distance_to(traveler_pos) <= approach_distance:
		return advance_to_next_perch()
	return false


func start_circling(center: Vector3, radius: float = 16.0, altitude: float = 12.0) -> void:
	_circle_center = center
	_circle_radius = maxf(radius, 3.0)
	_circle_altitude = maxf(altitude, 2.0)
	_circle_angle = 0.0
	state = State.CIRCLING
	position = _circle_center + Vector3(_circle_radius, _circle_altitude, 0.0)


func step_raven(delta: float) -> void:
	_ensure_nodes()
	var dt: float = clampf(delta, 0.0, 0.1)
	if dt <= 0.0:
		return

	match state:
		State.PERCHED:
			_reset_wings()
		State.FLYING:
			_flight_t = minf(_flight_t + dt / _flight_duration, 1.0)
			var base_pos: Vector3 = _flight_from.lerp(_flight_to, _flight_t)
			var arc_y: float = sin(_flight_t * PI) * arc_height
			var next_pos: Vector3 = base_pos + Vector3(0.0, arc_y, 0.0)
			_face_direction(next_pos - position)
			position = next_pos
			_animate_wings(dt, 0.62)

			if _flight_t >= 1.0:
				position = _flight_to
				state = State.PERCHED
				rotation.x = 0.0
				rotation.z = 0.0
				_reset_wings()
				perched.emit(current_perch_index)
		State.CIRCLING:
			_circle_angle = fmod(_circle_angle + circle_speed_rad * dt, TAU)
			var next_pos: Vector3 = _circle_center + Vector3(
				cos(_circle_angle) * _circle_radius,
				_circle_altitude + sin(_circle_angle * 2.0) * 1.1,
				sin(_circle_angle) * _circle_radius
			)
			_face_direction(next_pos - position)
			rotation.z = 0.24
			position = next_pos
			_animate_wings(dt, 0.28)


func _face_direction(dir: Vector3) -> void:
	if dir.length_squared() < 0.0001:
		return
	var flat_dir: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat_dir.length_squared() > 0.0001:
		rotation.y = atan2(-flat_dir.x, -flat_dir.z)
	rotation.x = clampf(dir.y * 0.25, -0.45, 0.45)


func _animate_wings(dt: float, amplitude: float) -> void:
	_flap_phase += dt * wing_flap_speed
	var flap: float = sin(_flap_phase) * amplitude
	if _left_wing != null:
		_left_wing.rotation = Vector3(0.0, 0.0, flap)
	if _right_wing != null:
		_right_wing.rotation = Vector3(0.0, 0.0, -flap)


func _reset_wings() -> void:
	# Fold wings neatly tucked along the body when perched (no mid-air V pose)
	if _left_wing != null:
		_left_wing.rotation = Vector3(-0.22, -1.25, 0.42)
	if _right_wing != null:
		_right_wing.rotation = Vector3(-0.22, 1.25, -0.42)
