class_name WaystoneCairn
extends InteractableBase

signal cairn_awakened(cairn_id: String, constellation_id: int, poetic_text: String)

@export var cairn_id: String = "cairn_01"
@export var constellation_id: int = 1
@export var stargaze_auto_seconds: float = 1.2

var _stargaze_accum: float = 0.0
var _rune_mesh: MeshInstance3D = null


func _init() -> void:
	prompt_label = "Awaken Runestone"
	one_shot = true
	cooldown_seconds = 1.0


func _ready() -> void:
	super._ready()
	_rune_mesh = get_node_or_null("RunestoneMesh") as MeshInstance3D


func tick_stargaze_proximity(focus: float, delta: float, traveler: Node = null, game_state_override: Node = null) -> bool:
	if not can_interact():
		return false
	if focus >= 0.75:
		_stargaze_accum += clampf(delta, 0.0, 0.1)
		if _stargaze_accum >= stargaze_auto_seconds:
			return awaken(traveler, game_state_override)
	else:
		_stargaze_accum = maxf(0.0, _stargaze_accum - clampf(delta, 0.0, 0.1))
	return false


func awaken(traveler: Node = null, game_state_override: Node = null) -> bool:
	if not can_interact():
		return false
	has_been_used = true
	_cooldown_remaining = cooldown_seconds
	_perform_awaken(traveler, game_state_override)
	interacted.emit(traveler)
	return true


func _on_interact(traveler: Node) -> void:
	_perform_awaken(traveler, null)


func _perform_awaken(_traveler: Node, game_state_override: Node) -> void:
	var gs: Node = game_state_override
	if gs == null and is_inside_tree():
		gs = get_node_or_null("/root/GameState")

	var poetic_text: String = ""
	if gs != null:
		if gs.has_method("unlock_constellation"):
			gs.unlock_constellation(constellation_id)
		if gs.has_method("get_cairn_line"):
			var entry: Dictionary = gs.get_cairn_line(cairn_id)
			poetic_text = String(entry.get("text", ""))
		if is_inside_tree() and gs.has_method("save_to_path") and game_state_override == null:
			gs.save_to_path()

	if _rune_mesh == null:
		_rune_mesh = get_node_or_null("RunestoneMesh") as MeshInstance3D
	if _rune_mesh != null and _rune_mesh.material_override is StandardMaterial3D:
		var mat: StandardMaterial3D = _rune_mesh.material_override as StandardMaterial3D
		mat.emission_enabled = true
		mat.emission = Color(0.72, 0.82, 0.96)
		mat.emission_energy_multiplier = 0.42

	if is_inside_tree():
		if not poetic_text.is_empty():
			for hud in get_tree().get_nodes_in_group("hud_overlay"):
				if hud.has_method("show_poetic_line"):
					hud.show_poetic_line(poetic_text, 7.0)
		for raven in get_tree().get_nodes_in_group("raven_guide"):
			if raven.has_method("advance_to_next_perch"):
				raven.advance_to_next_perch()

	cairn_awakened.emit(cairn_id, constellation_id, poetic_text)
