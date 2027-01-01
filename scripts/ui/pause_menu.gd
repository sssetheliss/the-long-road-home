class_name PauseMenu
extends CanvasLayer

signal resume_requested()
signal return_to_title_requested()

var _master_slider: HSlider = null
var _music_slider: HSlider = null
var _ambience_slider: HSlider = null
var _sensitivity_slider: HSlider = null
var _gamma_slider: HSlider = null
var _subtitles_check: CheckButton = null
var _resume_btn: Button = null
var _title_btn: Button = null
var _quit_btn: Button = null
var _bound_game_state: Node = null
var _syncing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_ensure_nodes()
	_wire_controls()
	sync_from_game_state()


func _ensure_nodes() -> void:
	var base: String = "Root/Center/Panel/Margin/VBox/"
	if _master_slider == null:
		_master_slider = get_node_or_null(base + "MasterSlider") as HSlider
	if _music_slider == null:
		_music_slider = get_node_or_null(base + "MusicSlider") as HSlider
	if _ambience_slider == null:
		_ambience_slider = get_node_or_null(base + "AmbienceSlider") as HSlider
	if _sensitivity_slider == null:
		_sensitivity_slider = get_node_or_null(base + "SensitivitySlider") as HSlider
	if _gamma_slider == null:
		_gamma_slider = get_node_or_null(base + "GammaSlider") as HSlider
	if _subtitles_check == null:
		_subtitles_check = get_node_or_null(base + "SubtitlesCheck") as CheckButton
	if _resume_btn == null:
		_resume_btn = get_node_or_null(base + "Buttons/ResumeButton") as Button
	if _title_btn == null:
		_title_btn = get_node_or_null(base + "Buttons/TitleButton") as Button
	if _quit_btn == null:
		_quit_btn = get_node_or_null(base + "Buttons/QuitButton") as Button


func _wire_controls() -> void:
	if _master_slider != null:
		_master_slider.value_changed.connect(func(v: float) -> void: _push_setting("master_vol", v))
	if _music_slider != null:
		_music_slider.value_changed.connect(func(v: float) -> void: _push_setting("music_vol", v))
	if _ambience_slider != null:
		_ambience_slider.value_changed.connect(func(v: float) -> void: _push_setting("ambience_vol", v))
	if _sensitivity_slider != null:
		_sensitivity_slider.value_changed.connect(func(v: float) -> void: _push_setting("mouse_sensitivity", v))
	if _gamma_slider != null:
		_gamma_slider.value_changed.connect(func(v: float) -> void: _push_setting("gamma_brightness", v))
	if _subtitles_check != null:
		_subtitles_check.toggled.connect(func(on: bool) -> void: _push_setting("subtitles_enabled", on))
	if _resume_btn != null:
		_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	if _title_btn != null:
		_title_btn.pressed.connect(func() -> void: return_to_title_requested.emit())
	if _quit_btn != null:
		_quit_btn.pressed.connect(func() -> void:
			if is_inside_tree():
				get_tree().quit()
		)


func _get_active_gs() -> Node:
	if _bound_game_state != null:
		return _bound_game_state
	if is_inside_tree():
		return get_node_or_null("/root/GameState")
	return null


func _push_setting(key: String, value: Variant) -> void:
	if _syncing:
		return
	var gs: Node = _get_active_gs()
	if gs != null and gs.has_method("update_setting"):
		gs.update_setting(key, value)


func sync_from_game_state(gs: Node = null) -> void:
	_ensure_nodes()
	if gs != null:
		_bound_game_state = gs
	var active: Node = _get_active_gs()
	if active == null or not (active.settings is Dictionary):
		return
	_syncing = true
	if _master_slider != null:
		_master_slider.value = float(active.settings.get("master_vol", 0.85))
	if _music_slider != null:
		_music_slider.value = float(active.settings.get("music_vol", 0.75))
	if _ambience_slider != null:
		_ambience_slider.value = float(active.settings.get("ambience_vol", 0.85))
	if _sensitivity_slider != null:
		_sensitivity_slider.value = float(active.settings.get("mouse_sensitivity", 0.5))
	if _gamma_slider != null:
		_gamma_slider.value = float(active.settings.get("gamma_brightness", 1.0))
	if _subtitles_check != null:
		_subtitles_check.button_pressed = bool(active.settings.get("subtitles_enabled", true))
	_syncing = false


func set_gamma_value(value: float) -> void:
	_ensure_nodes()
	if _gamma_slider != null:
		_gamma_slider.value = value
	_push_setting("gamma_brightness", value)


func open_menu() -> void:
	sync_from_game_state()
	visible = true


func close_menu() -> void:
	visible = false
	var gs: Node = _get_active_gs()
	if is_inside_tree() and _bound_game_state == null and gs != null and gs.has_method("save_to_path"):
		gs.save_to_path()
