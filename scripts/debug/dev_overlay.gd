class_name DevOverlay
extends CanvasLayer

signal region_warp_requested(region_index: int)

var _panel: Control = null
var _status_label: Label = null
var _tod_slider: HSlider = null
var _pause_clock_check: CheckButton = null
var _syncing: bool = false


static func is_allowed() -> bool:
	return OS.is_debug_build()


func _ready() -> void:
	if not is_allowed():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_nodes()
	if _panel != null:
		_panel.visible = false
	_wire_controls()


func _ensure_nodes() -> void:
	if _panel == null:
		_panel = get_node_or_null("Panel") as Control
	var base: String = "Panel/Margin/VBox/"
	if _status_label == null:
		_status_label = get_node_or_null(base + "StatusLabel") as Label
	if _tod_slider == null:
		_tod_slider = get_node_or_null(base + "TodSlider") as HSlider
	if _pause_clock_check == null:
		_pause_clock_check = get_node_or_null(base + "PauseClockCheck") as CheckButton


func _wire_controls() -> void:
	var region_row: Node = get_node_or_null("Panel/Margin/VBox/RegionButtons")
	if region_row != null:
		for i in range(region_row.get_child_count()):
			var btn: Button = region_row.get_child(i) as Button
			if btn != null:
				var idx: int = i
				btn.pressed.connect(func() -> void: region_warp_requested.emit(idx))

	if _tod_slider != null:
		_tod_slider.value_changed.connect(func(v: float) -> void:
			if _syncing:
				return
			var tod: Node = get_node_or_null("/root/TimeOfDayManager")
			if tod != null and tod.has_method("set_time_of_day"):
				tod.set_time_of_day(v)
		)

	if _pause_clock_check != null:
		_pause_clock_check.toggled.connect(func(paused: bool) -> void:
			var tod: Node = get_node_or_null("/root/TimeOfDayManager")
			if tod != null:
				tod.time_scale = 0.0 if paused else 1.0
		)

	_connect_btn("Panel/Margin/VBox/QuickTime/NightBtn", func() -> void: _set_tod(0.98))
	_connect_btn("Panel/Margin/VBox/QuickTime/DawnBtn", func() -> void: _set_tod(0.24))
	_connect_btn("Panel/Margin/VBox/QuickTime/DayBtn", func() -> void: _set_tod(0.50))
	_connect_btn("Panel/Margin/VBox/ConstellationRow/UnlockAllBtn", func() -> void:
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null:
			for cid in range(1, 8):
				gs.unlock_constellation(cid)
	)
	_connect_btn("Panel/Margin/VBox/ConstellationRow/ResetMaskBtn", func() -> void:
		var gs: Node = get_node_or_null("/root/GameState")
		if gs != null:
			gs.unlocked_constellations_mask = 0
			var tod: Node = get_node_or_null("/root/TimeOfDayManager")
			if tod != null and tod.has_method("set_time_of_day"):
				tod.set_time_of_day(tod.time_of_day)
	)


func _connect_btn(path: String, cb: Callable) -> void:
	var btn: Button = get_node_or_null(path) as Button
	if btn != null:
		btn.pressed.connect(cb)


func _set_tod(val: float) -> void:
	var tod: Node = get_node_or_null("/root/TimeOfDayManager")
	if tod != null and tod.has_method("set_time_of_day"):
		tod.anchor_enabled = false
		tod.set_time_of_day(val)


func _unhandled_input(event: InputEvent) -> void:
	if not is_allowed():
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_F3:
		_ensure_nodes()
		if _panel != null:
			_panel.visible = not _panel.visible


func _process(_delta: float) -> void:
	if not is_allowed() or _panel == null or not _panel.visible:
		return
	var tod: Node = get_node_or_null("/root/TimeOfDayManager")
	var gs: Node = get_node_or_null("/root/GameState")
	var region_idx: int = int(gs.current_region_index) if gs != null else 0
	var t: float = float(tod.time_of_day) if tod != null else 0.0
	var stargaze: float = float(tod.stargaze_focus) if tod != null else 0.0
	var mask: int = int(gs.unlocked_constellations_mask) if gs != null else 0
	if _status_label != null:
		_status_label.text = "FPS:%d | R%d | ToD:%.3f | Gaze:%.2f | Mask:%d" % [
			Engine.get_frames_per_second(),
			region_idx + 1,
			t,
			stargaze,
			mask,
		]
	if _tod_slider != null:
		_syncing = true
		_tod_slider.value = t
		_syncing = false
