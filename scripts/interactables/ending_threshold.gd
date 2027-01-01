class_name EndingThreshold
extends InteractableBase

signal journey_ended()


func _init() -> void:
	prompt_label = "Step Inside"
	one_shot = true
	cooldown_seconds = 1.0


func _on_interact(_traveler: Node) -> void:
	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null:
			gs.journey_completed = true
			if gs.has_method("save_to_path"):
				gs.save_to_path()
	journey_ended.emit()
