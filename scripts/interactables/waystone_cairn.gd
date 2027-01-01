class_name WaystoneCairn
extends InteractableBase

signal cairn_awakened(cairn_id: String, constellation_id: int, poetic_text: String)

const DORMANT_LIGHT_ENERGY: float = 0.28
const AWAKENED_EMISSION_ENERGY: float = 1.45
const AWAKENED_LIGHT_ENERGY: float = 0.68
const AWAKENED_EMISSION_COLOR: Color = Color(0.78, 0.88, 1.0)

@export var cairn_id: String = "cairn_01"
@export var constellation_id: int = 1
@export var stargaze_auto_seconds: float = 1.2

var last_constellation_title: String = ""

var _stargaze_accum: float = 0.0
var _pulse_t: float = 0.0
var _rune_mesh: MeshInstance3D = null
var _awaken_light: OmniLight3D = null
var _fireflies: GPUParticles3D = null
var _unique_mat: StandardMaterial3D = null


func _init() -> void:
	prompt_label = "Awaken Runestone"
	one_shot = true
	cooldown_seconds = 1.0


func _ready() -> void:
	super._ready()
	_rune_mesh = get_node_or_null("RunestoneMesh") as MeshInstance3D
	_awaken_light = get_node_or_null("AwakenLight") as OmniLight3D
	_fireflies = get_node_or_null("StarlightFireflies") as GPUParticles3D
	_ensure_unique_material()

	var already_unlocked: bool = false
	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("is_constellation_unlocked"):
			already_unlocked = bool(gs.is_constellation_unlocked(constellation_id))

	if already_unlocked:
		has_been_used = true
		_apply_awakened_visuals(false)
	else:
		_apply_dormant_visuals()


func _process(delta: float) -> void:
	super._process(delta)
	_pulse_t += clampf(delta, 0.0, 0.1)
	if not has_been_used and _awaken_light != null:
		_awaken_light.light_energy = DORMANT_LIGHT_ENERGY * (0.85 + 0.15 * sin(_pulse_t * 1.9))


func _ensure_unique_material() -> StandardMaterial3D:
	if _rune_mesh == null:
		_rune_mesh = get_node_or_null("RunestoneMesh") as MeshInstance3D
	if _rune_mesh == null:
		return null
	if _unique_mat == null:
		var base_mat: Material = _rune_mesh.material_override
		if base_mat is StandardMaterial3D:
			_unique_mat = (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			_unique_mat.emission_enabled = true
			_unique_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			_unique_mat.emission = AWAKENED_EMISSION_COLOR
			_rune_mesh.material_override = _unique_mat
	return _unique_mat


func _apply_dormant_visuals() -> void:
	var mat: StandardMaterial3D = _ensure_unique_material()
	if mat != null:
		mat.emission_enabled = true
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission = AWAKENED_EMISSION_COLOR
		mat.emission_energy_multiplier = 0.0
	if _awaken_light == null:
		_awaken_light = get_node_or_null("AwakenLight") as OmniLight3D
	if _awaken_light != null:
		_awaken_light.light_energy = DORMANT_LIGHT_ENERGY
	if _fireflies == null:
		_fireflies = get_node_or_null("StarlightFireflies") as GPUParticles3D
	if _fireflies != null:
		_fireflies.speed_scale = 1.0
		_fireflies.amount_ratio = 1.0


func _apply_awakened_visuals(animate: bool) -> void:
	var mat: StandardMaterial3D = _ensure_unique_material()
	if _awaken_light == null:
		_awaken_light = get_node_or_null("AwakenLight") as OmniLight3D
	if _fireflies == null:
		_fireflies = get_node_or_null("StarlightFireflies") as GPUParticles3D
	if _fireflies != null:
		_fireflies.speed_scale = 0.55
		_fireflies.amount_ratio = 0.5

	if mat != null:
		mat.emission_enabled = true
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission = AWAKENED_EMISSION_COLOR
		if animate and is_inside_tree():
			var tw: Tween = create_tween()
			tw.set_parallel(true)
			tw.tween_property(mat, "emission_energy_multiplier", AWAKENED_EMISSION_ENERGY, 1.1)
			if _awaken_light != null:
				tw.tween_property(_awaken_light, "light_energy", AWAKENED_LIGHT_ENERGY, 1.1)
			return
		mat.emission_energy_multiplier = AWAKENED_EMISSION_ENERGY
	if _awaken_light != null:
		_awaken_light.light_energy = AWAKENED_LIGHT_ENERGY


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


static func _roman_numeral(value: int) -> String:
	const ROMAN: Array[String] = ["", "I", "II", "III", "IV", "V", "VI", "VII"]
	if value >= 1 and value < ROMAN.size():
		return ROMAN[value]
	return str(value)


static func format_constellation_title(cid: int, constellation_name: String) -> String:
	var trimmed: String = constellation_name.strip_edges()
	if trimmed.is_empty():
		return ""
	return "%s · %s — Awakened" % [_roman_numeral(cid), trimmed]


func _perform_awaken(_traveler: Node, game_state_override: Node) -> void:
	var gs: Node = game_state_override
	if gs == null and is_inside_tree():
		gs = get_node_or_null("/root/GameState")

	var poetic_text: String = ""
	var constellation_name: String = ""
	if gs != null:
		if gs.has_method("unlock_constellation"):
			gs.unlock_constellation(constellation_id)
		if gs.has_method("get_cairn_line"):
			var entry: Dictionary = gs.get_cairn_line(cairn_id)
			poetic_text = String(entry.get("text", ""))
			constellation_name = String(entry.get("constellation_name", ""))
		if is_inside_tree() and gs.has_method("save_to_path") and game_state_override == null:
			gs.save_to_path()

	last_constellation_title = format_constellation_title(constellation_id, constellation_name)
	_apply_awakened_visuals(true)

	if is_inside_tree():
		for hud in get_tree().get_nodes_in_group("hud_overlay"):
			if not last_constellation_title.is_empty() and hud.has_method("show_constellation_reveal"):
				hud.show_constellation_reveal(last_constellation_title, 7.0)
			if not poetic_text.is_empty() and hud.has_method("show_poetic_line"):
				hud.show_poetic_line(poetic_text, 7.0)
		for raven in get_tree().get_nodes_in_group("raven_guide"):
			if raven.has_method("advance_to_next_perch"):
				raven.advance_to_next_perch()

	cairn_awakened.emit(cairn_id, constellation_id, poetic_text)
