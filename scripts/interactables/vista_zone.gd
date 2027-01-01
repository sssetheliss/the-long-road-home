class_name VistaZone
extends Area3D

@export var zone_id: String = "vista_default"
@export var target_distance: float = 7.5
@export var target_height: float = 2.4
@export var target_fov: float = 72.0
@export var pitch_bias_deg: float = -6.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body is TravelerController:
		var rig: CameraRig = body.get_node_or_null("CameraPivot") as CameraRig
		if rig != null:
			rig.push_vista_zone(zone_id, target_distance, target_height, target_fov, pitch_bias_deg)


func _on_body_exited(body: Node3D) -> void:
	if body is TravelerController:
		var rig: CameraRig = body.get_node_or_null("CameraPivot") as CameraRig
		if rig != null:
			rig.pop_vista_zone(zone_id)
