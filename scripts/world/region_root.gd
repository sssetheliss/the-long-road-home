class_name RegionRoot
extends Node3D

@export var region_index: int = 0
@export var region_id: String = ""
@export var biome_type: String = "barrow"
@export var expected_length_m: float = 720.0
@export var road_surface_type: String = "earth"
@export var road_material_kind: String = "mud_road"
@export var enable_circling_raven: bool = false

var _geometry_built: bool = false


func _ready() -> void:
	ensure_geometry_built()


func ensure_geometry_built() -> void:
	if _geometry_built:
		return
	_geometry_built = true
	RegionBuilder.build_region_geometry(self)


func get_road_path() -> Path3D:
	return get_node_or_null("RoadPath") as Path3D


func get_entry_seam() -> Marker3D:
	return get_node_or_null("EntrySeam") as Marker3D


func get_exit_seam() -> Marker3D:
	return get_node_or_null("ExitSeam") as Marker3D


func get_baked_road_length() -> float:
	var path: Path3D = get_road_path()
	if path == null or path.curve == null:
		return 0.0
	return path.curve.get_baked_length()


func get_perch_world_positions() -> Array[Vector3]:
	var result: Array[Vector3] = []
	var container: Node = get_node_or_null("Perches")
	if container == null:
		return result
	for child in container.get_children():
		if child is Marker3D:
			var m: Marker3D = child as Marker3D
			result.append(m.global_position if is_inside_tree() else (position + m.position))
	return result


func get_waystone_cairn() -> WaystoneCairn:
	return get_node_or_null("WaystoneCairn") as WaystoneCairn


func get_ending_threshold() -> EndingThreshold:
	return get_node_or_null("EndingThreshold") as EndingThreshold


func get_all_cairns() -> Array[WaystoneCairn]:
	var list: Array[WaystoneCairn] = []
	for child in get_children():
		if child is WaystoneCairn:
			list.append(child as WaystoneCairn)
	return list
