class_name WorldStreamer
extends Node3D

signal active_region_changed(region_index: int, region_node: RegionRoot)
signal ending_triggered()

var active_region_index: int = 0
var _region_paths: Array[String] = []
var _region_transforms: Array[Transform3D] = []
var _loaded_regions: Dictionary = {}
var _pending_loads: Dictionary = {}
var _stitched: bool = false


func _ready() -> void:
	_load_region_paths()
	compute_stitch_transforms()


func _process(_delta: float) -> void:
	_poll_threaded_loads()
	var traveler: Node3D = get_parent().get_node_or_null("Traveler") as Node3D if get_parent() != null else null
	if traveler != null and _loaded_regions.has(active_region_index):
		_check_region_transition(traveler.global_position)
		var tod: Node = get_node_or_null("/root/TimeOfDayManager")
		if tod != null and tod.has_method("update_traveler_progress"):
			tod.update_traveler_progress(get_traveler_road_progress_m(traveler.global_position), active_region_index, false)


func _load_region_paths() -> void:
	_region_paths.clear()
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs != null and gs.regions_data is Array and not gs.regions_data.is_empty():
		for item in gs.regions_data:
			if item is Dictionary:
				_region_paths.append(String(item.get("scene_path", "")))
	if _region_paths.is_empty():
		_region_paths = [
			"res://scenes/regions/region_01_barrow.tscn",
			"res://scenes/regions/region_02_pines.tscn",
			"res://scenes/regions/region_03_stones.tscn",
			"res://scenes/regions/region_04_hamlet.tscn",
			"res://scenes/regions/region_05_causeway.tscn",
			"res://scenes/regions/region_06_ridge.tscn",
			"res://scenes/regions/region_07_threshold.tscn",
		]


func compute_stitch_transforms() -> Array[Transform3D]:
	if _region_paths.is_empty():
		_load_region_paths()
	_region_transforms.clear()
	var cursor: Vector3 = Vector3.ZERO
	for path in _region_paths:
		var packed: PackedScene = load(path) as PackedScene
		var entry_local: Vector3 = Vector3.ZERO
		var exit_local: Vector3 = Vector3.ZERO
		if packed != null:
			var temp: RegionRoot = packed.instantiate() as RegionRoot
			if temp != null:
				var e_in: Marker3D = temp.get_entry_seam()
				var e_out: Marker3D = temp.get_exit_seam()
				if e_in != null:
					entry_local = e_in.position
				if e_out != null:
					exit_local = e_out.position
				temp.free()
		var origin: Vector3 = cursor - entry_local
		_region_transforms.append(Transform3D(Basis.IDENTITY, origin))
		cursor = origin + exit_local
	_stitched = true
	return _region_transforms


func get_region_transform(index: int) -> Transform3D:
	if not _stitched:
		compute_stitch_transforms()
	if index < 0 or index >= _region_transforms.size():
		return Transform3D.IDENTITY
	return _region_transforms[index]


func get_loaded_region_indices() -> Array[int]:
	var keys: Array[int] = []
	for k in _loaded_regions.keys():
		keys.append(int(k))
	keys.sort()
	return keys


func stream_around(index: int) -> RegionRoot:
	if not _stitched:
		compute_stitch_transforms()
	var clamped: int = clampi(index, 0, _region_paths.size() - 1)
	active_region_index = clamped

	# Ensure active region is loaded synchronously if needed (zero void gap guarantee)
	var active_node: RegionRoot = _ensure_region_loaded(clamped, true)

	# Request neighbors asynchronously when inside tree
	for neighbor in [clamped - 1, clamped + 1]:
		if neighbor >= 0 and neighbor < _region_paths.size():
			if not _loaded_regions.has(neighbor):
				_request_region_threaded(neighbor)

	# Unload distant regions
	var to_unload: Array[int] = []
	for k in _loaded_regions.keys():
		var idx: int = int(k)
		if absi(idx - clamped) > 1:
			to_unload.append(idx)
	for idx in to_unload:
		var node: RegionRoot = _loaded_regions[idx] as RegionRoot
		_loaded_regions.erase(idx)
		if node != null:
			if node.get_parent() == self:
				remove_child(node)
			node.free()

	if active_node != null:
		active_region_changed.emit(clamped, active_node)
		_sync_subsystems_for_region(clamped, active_node)
	return active_node


func get_region_start_distance(index: int) -> float:
	var dist: float = 0.0
	var gs: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs != null and gs.regions_data is Array:
		for i in range(mini(index, gs.regions_data.size())):
			dist += float((gs.regions_data[i] as Dictionary).get("length_m", 0.0))
	return dist


func get_traveler_road_progress_m(traveler_world_pos: Vector3) -> float:
	var base: float = get_region_start_distance(active_region_index)
	var cur: RegionRoot = _loaded_regions.get(active_region_index, null) as RegionRoot
	if cur == null:
		return base
	var path: Path3D = cur.get_road_path()
	if path == null or path.curve == null:
		return base
	var local_pt: Vector3 = traveler_world_pos - cur.transform.origin
	return base + path.curve.get_closest_offset(local_pt)


func get_road_lateral_info(traveler_world_pos: Vector3) -> Dictionary:
	var cur: RegionRoot = _loaded_regions.get(active_region_index, null) as RegionRoot
	if cur == null:
		return {"valid": false, "dist": 0.0, "closest_world": traveler_world_pos, "is_causeway": false}
	var path: Path3D = cur.get_road_path()
	if path == null or path.curve == null:
		return {"valid": false, "dist": 0.0, "closest_world": traveler_world_pos, "is_causeway": false}
	var local_pt: Vector3 = traveler_world_pos - cur.transform.origin
	var closest_local: Vector3 = path.curve.get_closest_point(local_pt)
	var closest_world: Vector3 = cur.transform.origin + closest_local
	var dist: float = Vector2(traveler_world_pos.x - closest_world.x, traveler_world_pos.z - closest_world.z).length()
	return {
		"valid": true,
		"dist": dist,
		"closest_world": closest_world,
		"is_causeway": cur.biome_type == "causeway",
	}


func get_region_first_perch_world(index: int) -> Dictionary:
	if index < 0 or index >= _region_paths.size():
		return {"valid": false, "pos": Vector3.ZERO}
	if _loaded_regions.has(index):
		var loaded: RegionRoot = _loaded_regions[index] as RegionRoot
		var ps: Array[Vector3] = loaded.get_perch_world_positions()
		if not ps.is_empty():
			return {"valid": true, "pos": ps[0]}
	var packed: PackedScene = load(_region_paths[index]) as PackedScene
	if packed != null:
		var temp: RegionRoot = packed.instantiate() as RegionRoot
		if temp != null:
			var local_perches: Node = temp.get_node_or_null("Perches")
			var first_pos: Vector3 = Vector3.ZERO
			var ok: bool = false
			if local_perches != null and local_perches.get_child_count() > 0:
				var m: Marker3D = local_perches.get_child(0) as Marker3D
				if m != null:
					first_pos = get_region_transform(index).origin + m.position
					ok = true
			temp.free()
			return {"valid": ok, "pos": first_pos}
	return {"valid": false, "pos": Vector3.ZERO}


func warp_to_region(index: int, traveler: Node3D = null) -> Vector3:
	var node: RegionRoot = stream_around(index)
	var spawn_pos: Vector3 = Vector3(0.0, 1.05, 0.0)
	if node != null:
		node.ensure_geometry_built()
		var road_path: Path3D = node.get_road_path()
		if road_path != null and road_path.curve != null and road_path.curve.get_baked_length() > 8.0:
			var inset_pt: Vector3 = road_path.curve.sample_baked(4.0, true)
			spawn_pos = node.transform.origin + inset_pt + Vector3(0.0, 1.05, 0.0)
		else:
			var entry: Marker3D = node.get_entry_seam()
			var local_entry: Vector3 = entry.position if entry != null else Vector3.ZERO
			spawn_pos = node.transform.origin + local_entry + Vector3(0.0, 1.05, 0.0)
	if traveler != null:
		if traveler.is_inside_tree():
			traveler.global_position = spawn_pos
		else:
			traveler.position = spawn_pos
		if "velocity" in traveler:
			traveler.velocity = Vector3.ZERO
		var cam_pivot: CameraRig = traveler.get_node_or_null("CameraPivot") as CameraRig
		if cam_pivot != null:
			cam_pivot.yaw_rad = 0.0
	if is_inside_tree():
		var tod: Node = get_node_or_null("/root/TimeOfDayManager")
		if tod != null and tod.has_method("update_traveler_progress"):
			tod.update_traveler_progress(get_region_start_distance(index), index, true)
		var parent: Node = get_parent()
		if parent != null and node != null:
			var raven: RavenGuide = parent.get_node_or_null("RavenGuide") as RavenGuide
			if raven != null and not node.enable_circling_raven:
				var perches: Array[Vector3] = node.get_perch_world_positions()
				if not perches.is_empty():
					raven.set_perch_points(perches)
				_assign_next_perch(raven, index)
	return spawn_pos


func _assign_next_perch(raven: RavenGuide, index: int) -> void:
	var nxt: Dictionary = get_region_first_perch_world(index + 1)
	if bool(nxt["valid"]):
		raven.set_next_region_perch(nxt["pos"] as Vector3)
	else:
		raven.clear_next_region_perch()


func _request_region_threaded(index: int) -> void:
	if _pending_loads.has(index) or index < 0 or index >= _region_paths.size():
		return
	var path: String = _region_paths[index]
	var err: Error = ResourceLoader.load_threaded_request(path)
	if err == OK:
		_pending_loads[index] = path
	else:
		_ensure_region_loaded(index, true)


func _poll_threaded_loads() -> void:
	if _pending_loads.is_empty():
		return
	var done: Array[int] = []
	for k in _pending_loads.keys():
		var idx: int = int(k)
		var path: String = String(_pending_loads[idx])
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var packed: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
			done.append(idx)
			if packed != null and absi(idx - active_region_index) <= 1 and not _loaded_regions.has(idx):
				_instantiate_region(idx, packed)
		elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			done.append(idx)
	for idx in done:
		_pending_loads.erase(idx)


func _ensure_region_loaded(index: int, allow_sync_fallback: bool) -> RegionRoot:
	if _loaded_regions.has(index):
		return _loaded_regions[index] as RegionRoot
	var path: String = _region_paths[index]
	var packed: PackedScene = null
	if _pending_loads.has(index):
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			packed = ResourceLoader.load_threaded_get(path) as PackedScene
			_pending_loads.erase(index)
	if packed == null and allow_sync_fallback:
		packed = ResourceLoader.load(path) as PackedScene
		_pending_loads.erase(index)
	if packed == null:
		return null
	return _instantiate_region(index, packed)


func _instantiate_region(index: int, packed: PackedScene) -> RegionRoot:
	var inst: RegionRoot = packed.instantiate() as RegionRoot
	if inst == null:
		return null
	inst.transform = get_region_transform(index)
	_loaded_regions[index] = inst
	add_child(inst)
	var end_door: EndingThreshold = inst.get_ending_threshold()
	if end_door != null:
		end_door.journey_ended.connect(func() -> void: ending_triggered.emit())
	return inst


static func evaluate_seam_transition(traveler_z: float, entry_z: float, exit_z: float, current_idx: int, total_regions: int) -> int:
	# Clean 20m hysteresis deadband around seams (neighbors are already preloaded):
	# forward crosses at exit_z - 6.0; backward crosses at entry_z + 14.0 -> zero ping-pong!
	if current_idx + 1 < total_regions and traveler_z < exit_z - 6.0:
		return current_idx + 1
	if current_idx - 1 >= 0 and traveler_z > entry_z + 14.0:
		return current_idx - 1
	return current_idx


func _check_region_transition(traveler_pos: Vector3) -> void:
	var cur: RegionRoot = _loaded_regions.get(active_region_index, null) as RegionRoot
	if cur == null:
		return
	var exit_m: Marker3D = cur.get_exit_seam()
	var entry_m: Marker3D = cur.get_entry_seam()
	var exit_z: float = cur.transform.origin.z + exit_m.position.z if exit_m != null else -INF
	var entry_z: float = cur.transform.origin.z + entry_m.position.z if entry_m != null else INF
	var next_idx: int = evaluate_seam_transition(traveler_pos.z, entry_z, exit_z, active_region_index, _region_paths.size())
	if next_idx != active_region_index:
		stream_around(next_idx)


func _sync_subsystems_for_region(index: int, node: RegionRoot) -> void:
	if not is_inside_tree():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("set_current_region"):
		gs.set_current_region(index, true)
		var rdata: Dictionary = gs.get_region_data(index)
		var wind: float = float(rdata.get("wind_strength", 0.4))
		var traveler: Node = get_parent().get_node_or_null("Traveler") if get_parent() != null else null
		if traveler != null and "current_wind_strength" in traveler:
			traveler.current_wind_strength = wind
	var tod: Node = get_node_or_null("/root/TimeOfDayManager")
	if tod != null and tod.has_method("set_region_anchor"):
		tod.set_region_anchor(index)
	var parent: Node = get_parent()
	if parent != null:
		var raven: RavenGuide = parent.get_node_or_null("RavenGuide") as RavenGuide
		if raven != null:
			if node.enable_circling_raven:
				var exit_m: Marker3D = node.get_exit_seam()
				var c: Vector3 = node.transform.origin + (exit_m.position * 0.5 if exit_m != null else Vector3(0, 0, -200))
				raven.start_circling(c, 22.0, 14.0)
			else:
				var perches: Array[Vector3] = node.get_perch_world_positions()
				if not perches.is_empty():
					raven.accept_region_handoff(perches)
				_assign_next_perch(raven, index)
