class_name EchoVignette
extends InteractableBase

signal echo_triggered(echo_id: String, poetic_text: String)

const DORMANT_GLINT_ENERGY: float = 0.24
const VISITED_GLINT_ENERGY: float = 0.08

@export var echo_id: String = "echo_01"
@export var variant: String = "cloak"
@export var play_wind_chime_sfx: bool = false
@export var wind_chime_cooldown_seconds: float = 12.0

var _visited_once: bool = false
var _pulse_t: float = 0.0
var _chime_cooldown_remaining: float = 0.0
var _glint_light: OmniLight3D = null
var _chime_node: Node3D = null


func _init() -> void:
	prompt_label = "Examine"
	one_shot = false
	cooldown_seconds = 3.0


func _ready() -> void:
	super._ready()
	_glint_light = get_node_or_null("GlintLight") as OmniLight3D
	_chime_node = get_node_or_null("WindChimeAssembly") as Node3D
	_apply_variant_visuals()
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

	if is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and "visited_echoes" in gs and gs.visited_echoes is Array:
			if (gs.visited_echoes as Array).has(echo_id):
				_visited_once = true
				_update_glint_energy()


func _process(delta: float) -> void:
	super._process(delta)
	var dt: float = clampf(delta, 0.0, 0.1)
	_pulse_t += dt
	if _chime_cooldown_remaining > 0.0:
		_chime_cooldown_remaining = maxf(0.0, _chime_cooldown_remaining - dt)
	if _chime_node != null and _chime_node.visible:
		_chime_node.rotation.z = sin(_pulse_t * 1.65) * 0.09
		_chime_node.rotation.x = cos(_pulse_t * 1.15) * 0.04
	if _glint_light != null and not _visited_once:
		_glint_light.light_energy = DORMANT_GLINT_ENERGY * (0.82 + 0.18 * sin(_pulse_t * 1.7))


func _apply_variant_visuals() -> void:
	var cloak_node: Node3D = get_node_or_null("CloakMarker") as Node3D
	var insc_node: Node3D = get_node_or_null("InscriptionMarker") as Node3D
	var lant_node: Node3D = get_node_or_null("LanternMarker") as Node3D
	var feat_node: Node3D = get_node_or_null("FeatherMarker") as Node3D
	if cloak_node != null:
		cloak_node.visible = (variant == "cloak")
	if insc_node != null:
		insc_node.visible = (variant == "inscription")
	if lant_node != null:
		lant_node.visible = (variant == "lantern")
	if feat_node != null:
		feat_node.visible = (variant == "feather")
	if _chime_node != null:
		_chime_node.visible = play_wind_chime_sfx
	_update_glint_energy()


func _update_glint_energy() -> void:
	if _glint_light == null:
		_glint_light = get_node_or_null("GlintLight") as OmniLight3D
	if _glint_light != null:
		_glint_light.light_energy = VISITED_GLINT_ENERGY if _visited_once else DORMANT_GLINT_ENERGY


func trigger_echo(traveler: Node = null, game_state_override: Node = null) -> bool:
	if not can_interact():
		return false
	has_been_used = true
	_cooldown_remaining = cooldown_seconds
	_perform_echo(traveler, game_state_override)
	interacted.emit(traveler)
	return true


func _on_interact(traveler: Node) -> void:
	_perform_echo(traveler, null)


func _perform_echo(_traveler: Node, game_state_override: Node) -> void:
	var gs: Node = game_state_override
	if gs == null and is_inside_tree():
		gs = get_node_or_null("/root/GameState")

	var poetic_text: String = ""
	if gs != null:
		if gs.has_method("get_echo_line"):
			var entry: Dictionary = gs.get_echo_line(echo_id)
			poetic_text = String(entry.get("text", ""))
		if gs.has_method("mark_echo_visited"):
			gs.mark_echo_visited(echo_id)
		if is_inside_tree() and gs.has_method("save_to_path") and game_state_override == null:
			gs.save_to_path()

	_visited_once = true
	_update_glint_energy()

	if play_wind_chime_sfx:
		trigger_wind_chime(true)

	if is_inside_tree() and not poetic_text.is_empty():
		for hud in get_tree().get_nodes_in_group("hud_overlay"):
			if hud.has_method("show_poetic_line"):
				hud.show_poetic_line(poetic_text, 6.5)

	echo_triggered.emit(echo_id, poetic_text)


func trigger_wind_chime(force_ignore_flag: bool = false) -> bool:
	if not force_ignore_flag and not play_wind_chime_sfx:
		return false
	if _chime_cooldown_remaining > 0.0:
		return false
	_chime_cooldown_remaining = maxf(wind_chime_cooldown_seconds, 0.5)
	if is_inside_tree():
		var ad: Node = get_node_or_null("/root/AudioDirector")
		if ad != null and ad.has_method("play_wind_chime"):
			ad.play_wind_chime(global_position)
			return true
	return false


func _on_body_entered(body: Node3D) -> void:
	if not play_wind_chime_sfx or body == null:
		return
	if body is CharacterBody3D or body.is_in_group("traveler") or body.name == "Traveler":
		trigger_wind_chime()
