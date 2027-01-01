class_name PauseMenu
extends CanvasLayer

signal resume_requested()
signal return_to_title_requested()

const FALLBACK_DEFAULTS: Dictionary = {
	"master_vol": 0.85,
	"music_vol": 0.78,
	"ambience_vol": 0.55,
	"sfx_vol": 0.85,
	"mouse_sensitivity": 0.5,
	"subtitles_enabled": true,
	"invert_y": false,
	"reduce_motion": false,
	"gamma_brightness": 1.0,
}

var _panel: Control = null
var _controls_panel: Control = null
var _master_slider: HSlider = null
var _music_slider: HSlider = null
var _ambience_slider: HSlider = null
var _sfx_slider: HSlider = null
var _sensitivity_slider: HSlider = null
var _gamma_slider: HSlider = null
var _subtitles_check: CheckButton = null
var _invert_y_check: CheckButton = null
var _reduce_motion_check: CheckButton = null
var _resume_btn: Button = null
var _controls_btn: Button = null
var _title_btn: Button = null
var _quit_btn: Button = null
var _close_controls_btn: Button = null
var _bound_game_state: Node = null
var _syncing: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_ensure_nodes()
	_wire_controls()
	_setup_focus_neighbors()
	sync_from_game_state()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause"):
		if _controls_panel != null and _controls_panel.visible:
			_set_controls_visible(false)
			_mark_input_handled()
			return
		_mark_input_handled()
		resume_requested.emit()


func _mark_input_handled() -> void:
	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _ensure_nodes() -> void:
	var base: String = "Root/Center/Panel/Margin/VBox/"
	if _panel == null:
		_panel = get_node_or_null("Root/Center/Panel") as Control
	if _controls_panel == null:
		_controls_panel = get_node_or_null("Root/Center/ControlsPanel") as Control
	if _master_slider == null:
		_master_slider = get_node_or_null(base + "MasterSlider") as HSlider
	if _music_slider == null:
		_music_slider = get_node_or_null(base + "MusicSlider") as HSlider
	if _ambience_slider == null:
		_ambience_slider = get_node_or_null(base + "AmbienceSlider") as HSlider
	if _sfx_slider == null:
		_sfx_slider = get_node_or_null(base + "SfxSlider") as HSlider
	if _sensitivity_slider == null:
		_sensitivity_slider = get_node_or_null(base + "SensitivitySlider") as HSlider
	if _gamma_slider == null:
		_gamma_slider = get_node_or_null(base + "GammaSlider") as HSlider
	if _subtitles_check == null:
		_subtitles_check = get_node_or_null(base + "SubtitlesCheck") as CheckButton
	if _invert_y_check == null:
		_invert_y_check = get_node_or_null(base + "InvertYCheck") as CheckButton
	if _reduce_motion_check == null:
		_reduce_motion_check = get_node_or_null(base + "ReduceMotionCheck") as CheckButton
	if _resume_btn == null:
		_resume_btn = get_node_or_null(base + "Buttons/ResumeButton") as Button
	if _controls_btn == null:
		_controls_btn = get_node_or_null(base + "Buttons/ControlsButton") as Button
	if _title_btn == null:
		_title_btn = get_node_or_null(base + "Buttons/TitleButton") as Button
	if _quit_btn == null:
		_quit_btn = get_node_or_null(base + "Buttons/QuitButton") as Button
	if _close_controls_btn == null:
		_close_controls_btn = get_node_or_null("Root/Center/ControlsPanel/Margin/VBox/CloseControlsButton") as Button


func _wire_controls() -> void:
	if _master_slider != null:
		_master_slider.value_changed.connect(func(v: float) -> void: _push_setting("master_vol", v))
	if _music_slider != null:
		_music_slider.value_changed.connect(func(v: float) -> void: _push_setting("music_vol", v))
	if _ambience_slider != null:
		_ambience_slider.value_changed.connect(func(v: float) -> void: _push_setting("ambience_vol", v))
	if _sfx_slider != null:
		_sfx_slider.value_changed.connect(func(v: float) -> void: _push_setting("sfx_vol", v))
	if _sensitivity_slider != null:
		_sensitivity_slider.value_changed.connect(func(v: float) -> void: _push_setting("mouse_sensitivity", v))
	if _gamma_slider != null:
		_gamma_slider.value_changed.connect(func(v: float) -> void: _push_setting("gamma_brightness", v))
	if _subtitles_check != null:
		_subtitles_check.toggled.connect(func(on: bool) -> void: _push_setting("subtitles_enabled", on))
	if _invert_y_check != null:
		_invert_y_check.toggled.connect(func(on: bool) -> void: _push_setting("invert_y", on))
	if _reduce_motion_check != null:
		_reduce_motion_check.toggled.connect(func(on: bool) -> void: _push_setting("reduce_motion", on))
	if _resume_btn != null:
		_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	if _controls_btn != null:
		_controls_btn.pressed.connect(func() -> void: _set_controls_visible(true))
	if _close_controls_btn != null:
		_close_controls_btn.pressed.connect(func() -> void: _set_controls_visible(false))
	if _title_btn != null:
		_title_btn.pressed.connect(func() -> void: return_to_title_requested.emit())
	if _quit_btn != null:
		_quit_btn.pressed.connect(func() -> void:
			if is_inside_tree():
				get_tree().quit()
		)


func _setup_focus_neighbors() -> void:
	_ensure_nodes()
	var chain: Array[Control] = []
	for ctrl in [
		_master_slider,
		_music_slider,
		_ambience_slider,
		_sfx_slider,
		_sensitivity_slider,
		_gamma_slider,
		_subtitles_check,
		_invert_y_check,
		_reduce_motion_check,
		_resume_btn,
		_controls_btn,
		_title_btn,
		_quit_btn,
	]:
		if ctrl != null:
			ctrl.focus_mode = Control.FOCUS_ALL
			chain.append(ctrl)
	var count: int = chain.size()
	for i in range(count):
		var cur: Control = chain[i]
		var prev_ctrl: Control = chain[(i - 1 + count) % count]
		var next_ctrl: Control = chain[(i + 1) % count]
		cur.focus_neighbor_top = cur.get_path_to(prev_ctrl)
		cur.focus_neighbor_bottom = cur.get_path_to(next_ctrl)
	if _close_controls_btn != null:
		_close_controls_btn.focus_mode = Control.FOCUS_ALL
		var self_path: NodePath = _close_controls_btn.get_path_to(_close_controls_btn)
		_close_controls_btn.focus_neighbor_top = self_path
		_close_controls_btn.focus_neighbor_bottom = self_path


func _set_controls_visible(show_controls: bool) -> void:
	_ensure_nodes()
	if _panel != null:
		_panel.visible = not show_controls
	if _controls_panel != null:
		_controls_panel.visible = show_controls
	if is_inside_tree():
		if show_controls and _close_controls_btn != null:
			_close_controls_btn.grab_focus()
		elif not show_controls and _controls_btn != null:
			_controls_btn.grab_focus()


func is_controls_visible() -> bool:
	_ensure_nodes()
	return _controls_panel != null and _controls_panel.visible


func _get_active_gs() -> Node:
	if _bound_game_state != null:
		return _bound_game_state
	if is_inside_tree():
		return get_node_or_null("/root/GameState")
	return null


func _default_for(gs: Node, key: String) -> Variant:
	if gs != null and "DEFAULT_SETTINGS" in gs and gs.DEFAULT_SETTINGS is Dictionary and gs.DEFAULT_SETTINGS.has(key):
		return gs.DEFAULT_SETTINGS[key]
	return FALLBACK_DEFAULTS.get(key)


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
		_master_slider.value = float(active.settings.get("master_vol", _default_for(active, "master_vol")))
	if _music_slider != null:
		_music_slider.value = float(active.settings.get("music_vol", _default_for(active, "music_vol")))
	if _ambience_slider != null:
		_ambience_slider.value = float(active.settings.get("ambience_vol", _default_for(active, "ambience_vol")))
	if _sfx_slider != null:
		_sfx_slider.value = float(active.settings.get("sfx_vol", _default_for(active, "sfx_vol")))
	if _sensitivity_slider != null:
		_sensitivity_slider.value = float(active.settings.get("mouse_sensitivity", _default_for(active, "mouse_sensitivity")))
	if _gamma_slider != null:
		_gamma_slider.value = float(active.settings.get("gamma_brightness", _default_for(active, "gamma_brightness")))
	if _subtitles_check != null:
		_subtitles_check.button_pressed = bool(active.settings.get("subtitles_enabled", _default_for(active, "subtitles_enabled")))
	if _invert_y_check != null:
		_invert_y_check.button_pressed = bool(active.settings.get("invert_y", _default_for(active, "invert_y")))
	if _reduce_motion_check != null:
		_reduce_motion_check.button_pressed = bool(active.settings.get("reduce_motion", _default_for(active, "reduce_motion")))
	_syncing = false


func set_gamma_value(value: float) -> void:
	_ensure_nodes()
	if _gamma_slider != null:
		_gamma_slider.value = value
	_push_setting("gamma_brightness", value)


func set_sfx_value(value: float) -> void:
	_ensure_nodes()
	if _sfx_slider != null:
		_sfx_slider.value = value
	_push_setting("sfx_vol", value)


func set_invert_y(enabled: bool) -> void:
	_ensure_nodes()
	if _invert_y_check != null:
		_invert_y_check.button_pressed = enabled
	_push_setting("invert_y", enabled)


func set_reduce_motion(enabled: bool) -> void:
	_ensure_nodes()
	if _reduce_motion_check != null:
		_reduce_motion_check.button_pressed = enabled
	_push_setting("reduce_motion", enabled)


func focus_primary_button() -> void:
	_ensure_nodes()
	if _resume_btn != null and is_inside_tree():
		_resume_btn.grab_focus()


func open_menu() -> void:
	_set_controls_visible(false)
	sync_from_game_state()
	visible = true
	_setup_focus_neighbors()
	focus_primary_button()


func close_menu() -> void:
	if _controls_panel != null:
		_controls_panel.visible = false
	if _panel != null:
		_panel.visible = true
	visible = false
	var gs: Node = _get_active_gs()
	if is_inside_tree() and _bound_game_state == null and gs != null and gs.has_method("save_to_path"):
		gs.save_to_path()
