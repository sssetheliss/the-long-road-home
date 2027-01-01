class_name DevOverlay
extends CanvasLayer

signal region_warp_requested(region_index: int)
signal speed_multiplier_changed(multiplier: float)

const SPEED_PRESETS: Array[float] = [1.0, 3.0, 6.0, 10.0]

var _panel: Control = null
var _status_label: Label = null
var _speed_badge: Label = null
var _tod_slider: HSlider = null
var _pause_clock_check: CheckButton = null
var _syncing: bool = false
var _speed_idx: int = 0
var _speed_mult: float = 1.0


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
	_update_speed_badge()
	_wire_controls()


func _ensure_nodes() -> void:
	if _panel == null:
		_panel = get_node_or_null("Panel") as Control
	var base: String = "Panel/Margin/VBox/"
	if _status_label == null:
		_status_label = get_node_or_null(base + "StatusLabel") as Label
	if _speed_badge == null:
		_speed_badge = get_node_or_null("SpeedBadge") as Label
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

	var speed_row: Node = get_node_or_null("Panel/Margin/VBox/SpeedButtons")
	if speed_row != null:
		for i in range(mini(speed_row.get_child_count(), SPEED_PRESETS.size())):
			var s_btn: Button = speed_row.get_child(i) as Button
			if s_btn != null:
				var val: float = SPEED_PRESETS[i]
				s_btn.pressed.connect(func() -> void: set_speed_multiplier(val))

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


func set_speed_multiplier(mult: float) -> void:
	if not is_allowed():
		return
	_speed_mult = clampf(mult, 1.0, 12.0)
	for i in range(SPEED_PRESETS.size()):
		if is_equal_approx(SPEED_PRESETS[i], _speed_mult):
			_speed_idx = i
			break
	_update_speed_badge()
	speed_multiplier_changed.emit(_speed_mult)


func _update_speed_badge() -> void:
	_ensure_nodes()
	if _speed_badge == null:
		return
	if _speed_mult > 1.01:
		_speed_badge.text = "[DEV] Speed: %dx  (F4 cycle | F3 menu)" % int(round(_speed_mult))
		_speed_badge.visible = true
	else:
		_speed_badge.text = ""
		_speed_badge.visible = false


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
	if event is InputEventKey and event.pressed and not event.echo:
		var kc: int = (event as InputEventKey).physical_keycode
		if kc == KEY_F3:
			_ensure_nodes()
			if _panel != null:
				_panel.visible = not _panel.visible
				if DisplayServer.get_name() != "headless":
					if _panel.visible:
						Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
					else:
						var parent_node: Node = get_parent()
						if parent_node != null and "_in_gameplay" in parent_node and "_is_paused" in parent_node:
							if bool(parent_node._in_gameplay) and not bool(parent_node._is_paused):
								Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif kc == KEY_F4:
			_speed_idx = (_speed_idx + 1) % SPEED_PRESETS.size()
			set_speed_multiplier(SPEED_PRESETS[_speed_idx])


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
		_status_label.text = "FPS:%d | R%d | Spd:%dx | ToD:%.3f | Gaze:%.2f | Mask:%d" % [
			Engine.get_frames_per_second(),
			region_idx + 1,
			int(round(_speed_mult)),
			t,
			stargaze,
			mask,
		]
	if _tod_slider != null:
		_syncing = true
		_tod_slider.value = t
		_syncing = false
