class_name VistaZone
extends Area3D

@export var zone_id: String = "vista_default"
@export var target_distance: float = 7.5
@export var target_height: float = 2.4
@export var target_fov: float = 72.0
@export var pitch_bias_deg: float = -6.0

var _traveler_inside: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _exit_tree() -> void:
	if _traveler_inside:
		_traveler_inside = false
		_set_audio_swell(0.0)


func _on_body_entered(body: Node3D) -> void:
	if body is TravelerController:
		_traveler_inside = true
		var rig: CameraRig = body.get_node_or_null("CameraPivot") as CameraRig
		if rig != null:
			rig.push_vista_zone(zone_id, target_distance, target_height, target_fov, pitch_bias_deg)
		_set_audio_swell(1.0)


func _on_body_exited(body: Node3D) -> void:
	if body is TravelerController:
		_traveler_inside = false
		var rig: CameraRig = body.get_node_or_null("CameraPivot") as CameraRig
		if rig != null:
			rig.pop_vista_zone(zone_id)
		_set_audio_swell(0.0)


func _set_audio_swell(strength: float) -> void:
	if not is_inside_tree():
		return
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and ad.has_method("set_landmark_swell"):
		ad.set_landmark_swell(strength, "vista_%s" % zone_id)
