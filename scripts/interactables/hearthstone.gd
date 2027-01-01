class_name Hearthstone
extends InteractableBase

signal rest_toggled(traveler: Node, resting: bool)


func _init() -> void:
	prompt_label = "Rest & Watch the Stars"
	one_shot = false
	cooldown_seconds = 0.8


func _on_interact(traveler: Node) -> void:
	if traveler == null:
		return
	var next_rest: bool = true
	if "is_resting" in traveler:
		next_rest = not bool(traveler.is_resting)
	var seat_pos: Vector3 = Vector3.ZERO
	var marker: Marker3D = get_node_or_null("SeatMarker") as Marker3D
	if marker != null and is_inside_tree():
		seat_pos = marker.global_position
	if traveler.has_method("set_resting"):
		traveler.set_resting(next_rest, seat_pos)
	rest_toggled.emit(traveler, next_rest)
