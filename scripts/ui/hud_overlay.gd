class_name HudOverlay
extends CanvasLayer

var _prompt_container: Control = null
var _prompt_label: Label = null
var _constellation_label: Label = null
var _poetic_label: Label = null
var _fade_rect: ColorRect = null
var _poetic_timer: float = 0.0
var _poetic_duration: float = 6.5
var _constellation_timer: float = 0.0
var _constellation_duration: float = 6.5
var _current_constellation_title: String = ""
var _current_poetic_text: String = ""
var _current_prompt_text: String = ""
var _last_poetic_critical: bool = false


func _ready() -> void:
	add_to_group("hud_overlay")
	_ensure_nodes()
	set_interact_prompt("")
	if _constellation_label != null:
		_constellation_label.modulate.a = 0.0
	if _poetic_label != null:
		_poetic_label.modulate.a = 0.0
	if _fade_rect != null:
		_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)


func _process(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.1)
	if _constellation_timer > 0.0:
		_constellation_timer = maxf(0.0, _constellation_timer - dt)
		_ensure_nodes()
		if _constellation_label != null:
			var c_elapsed: float = _constellation_duration - _constellation_timer
			var c_fade_in: float = clampf(c_elapsed / 0.7, 0.0, 1.0)
			var c_fade_out: float = clampf(_constellation_timer / 1.4, 0.0, 1.0)
			_constellation_label.modulate.a = minf(c_fade_in, c_fade_out)
	if _poetic_timer > 0.0:
		_poetic_timer = maxf(0.0, _poetic_timer - dt)
		_ensure_nodes()
		if _poetic_label != null:
			var elapsed: float = _poetic_duration - _poetic_timer
			var fade_in: float = clampf(elapsed / 0.8, 0.0, 1.0)
			var fade_out: float = clampf(_poetic_timer / 1.4, 0.0, 1.0)
			_poetic_label.modulate.a = minf(fade_in, fade_out)


func _ensure_nodes() -> void:
	if _prompt_container == null:
		_prompt_container = get_node_or_null("PromptContainer") as Control
	if _prompt_label == null:
		_prompt_label = get_node_or_null("PromptContainer/PromptLabel") as Label
	if _constellation_label == null:
		_constellation_label = get_node_or_null("ConstellationLabel") as Label
	if _poetic_label == null:
		_poetic_label = get_node_or_null("PoeticLabel") as Label
	if _fade_rect == null:
		_fade_rect = get_node_or_null("FadeRect") as ColorRect


func set_interact_prompt(text: String) -> void:
	_ensure_nodes()
	_current_prompt_text = text
	if _prompt_label != null:
		_prompt_label.text = text
	if _prompt_container != null:
		_prompt_container.visible = not text.is_empty()


func get_interact_prompt() -> String:
	return _current_prompt_text


func show_constellation_reveal(title: String, duration: float = 6.5) -> void:
	_ensure_nodes()
	_current_constellation_title = title
	_constellation_duration = maxf(duration, 1.5)
	_constellation_timer = _constellation_duration
	if _constellation_label != null:
		_constellation_label.text = title
		_constellation_label.modulate.a = 0.0 if is_inside_tree() else 1.0


func get_constellation_title() -> String:
	return _current_constellation_title


func show_poetic_line(text: String, duration: float = 6.5, critical: bool = false) -> void:
	_ensure_nodes()
	if not critical and is_inside_tree():
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null and gs.settings is Dictionary and not bool(gs.settings.get("subtitles_enabled", true)):
			return
	_last_poetic_critical = critical
	_current_poetic_text = text
	_poetic_duration = maxf(duration, 1.5)
	_poetic_timer = _poetic_duration
	if _poetic_label != null:
		_poetic_label.text = text
		_poetic_label.modulate.a = 0.0 if is_inside_tree() else 1.0


func was_last_poetic_critical() -> bool:
	return _last_poetic_critical


func get_poetic_line() -> String:
	return _current_poetic_text


func set_fade_color_alpha(color: Color, alpha: float) -> void:
	_ensure_nodes()
	if _fade_rect != null:
		_fade_rect.color = Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0))


func fade_to(color: Color, duration: float = 1.2) -> void:
	_ensure_nodes()
	if _fade_rect == null:
		return
	if not is_inside_tree():
		_fade_rect.color = color
		return
	var tw: Tween = create_tween()
	tw.tween_property(_fade_rect, "color", color, maxf(duration, 0.05))
