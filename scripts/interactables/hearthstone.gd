class_name Hearthstone
extends InteractableBase

signal rest_toggled(traveler: Node, resting: bool)

var _is_traveler_resting: bool = false
var _flicker_t: float = 0.0
var _ember_light: OmniLight3D = null
var _bound_traveler: Node = null


func _init() -> void:
	prompt_label = "Rest & Watch the Stars"
	one_shot = false
	cooldown_seconds = 0.8


func _ready() -> void:
	super._ready()
	_ember_light = get_node_or_null("EmberLight") as OmniLight3D


func _exit_tree() -> void:
	if _is_traveler_resting:
		_is_traveler_resting = false
		_set_audio_swell(0.0)


func _process(delta: float) -> void:
	super._process(delta)
	_flicker_t += clampf(delta, 0.0, 0.1)
	if _bound_traveler != null and is_instance_valid(_bound_traveler) and "is_resting" in _bound_traveler:
		var was_resting: bool = _is_traveler_resting
		_is_traveler_resting = bool(_bound_traveler.is_resting)
		if was_resting and not _is_traveler_resting:
			_bound_traveler = null
			_set_audio_swell(0.0)
	if _ember_light != null:
		var base_e: float = 1.55 if _is_traveler_resting else 0.75
		var wobble: float = (
			sin(_flicker_t * 3.7) * 0.10
			+ sin(_flicker_t * 7.3 + 1.2) * 0.06
			+ cos(_flicker_t * 11.1 + 0.5) * 0.04
		)
		_ember_light.light_energy = maxf(0.25, base_e * (1.0 + wobble))


func get_prompt_text() -> String:
	if _bound_traveler != null and is_instance_valid(_bound_traveler) and "is_resting" in _bound_traveler:
		_is_traveler_resting = bool(_bound_traveler.is_resting)
	return "Stand Up" if _is_traveler_resting else "Rest & Watch the Stars"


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
	_bound_traveler = traveler if next_rest else null
	_is_traveler_resting = next_rest
	_set_audio_swell(0.85 if next_rest else 0.0)
	rest_toggled.emit(traveler, next_rest)


func _set_audio_swell(strength: float) -> void:
	if not is_inside_tree():
		return
	var ad: Node = get_node_or_null("/root/AudioDirector")
	if ad != null and ad.has_method("set_landmark_swell"):
		ad.set_landmark_swell(strength, "hearth_%d" % get_instance_id())
