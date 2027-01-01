class_name HamletBell
extends InteractableBase

signal bell_rung(world_pos: Vector3)

var _swing_angle: float = 0.0
var _swing_velocity: float = 0.0
var _echo_shown: bool = false
var _bell_pivot: Node3D = null


func _init() -> void:
	prompt_label = "Ring Bell"
	one_shot = false
	cooldown_seconds = 3.5


func _ready() -> void:
	super._ready()
	_bell_pivot = get_node_or_null("BellPivot") as Node3D


func _process(delta: float) -> void:
	super._process(delta)
	step_bell(delta)


func step_bell(delta: float) -> void:
	if _bell_pivot == null:
		_bell_pivot = get_node_or_null("BellPivot") as Node3D
	var dt: float = clampf(delta, 0.0, 0.1)
	if absf(_swing_angle) < 0.001 and absf(_swing_velocity) < 0.001:
		return
	var spring_acc: float = -12.0 * _swing_angle - 1.35 * _swing_velocity
	_swing_velocity += spring_acc * dt
	_swing_angle += _swing_velocity * dt
	if _bell_pivot != null:
		_bell_pivot.rotation.z = _swing_angle


func get_swing_angle() -> float:
	return _swing_angle


func _on_interact(_traveler: Node) -> void:
	_swing_velocity = 4.2
	var emit_pos: Vector3 = global_position if is_inside_tree() else position
	if is_inside_tree():
		var ad: Node = get_node_or_null("/root/AudioDirector")
		if ad != null and ad.has_method("play_hamlet_bell"):
			ad.play_hamlet_bell(emit_pos)
	bell_rung.emit(emit_pos)
	if not _echo_shown and is_inside_tree():
		_echo_shown = true
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.has_method("get_echo_line"):
			var entry: Dictionary = gs.get_echo_line("echo_03")
			var text: String = String(entry.get("text", ""))
			if not text.is_empty():
				gs.mark_echo_visited("echo_03")
				for hud in get_tree().get_nodes_in_group("hud_overlay"):
					if hud.has_method("show_poetic_line"):
						hud.show_poetic_line(text, 6.0)
