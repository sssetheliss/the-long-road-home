class_name TitleScreen
extends CanvasLayer

signal start_new_journey()
signal continue_journey()
signal quit_requested()

var _continue_btn: Button = null
var _new_btn: Button = null
var _quit_btn: Button = null
var _confirm_box: Control = null
var _confirm_label: Label = null
var _confirm_btn: Button = null
var _cancel_btn: Button = null
var _has_active_save: bool = false


func _ready() -> void:
	_ensure_nodes()
	if _continue_btn != null:
		_continue_btn.pressed.connect(func() -> void: continue_journey.emit())
	if _new_btn != null:
		_new_btn.pressed.connect(request_new_journey)
	if _quit_btn != null:
		_quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	if _confirm_btn != null:
		_confirm_btn.pressed.connect(confirm_overwrite)
	if _cancel_btn != null:
		_cancel_btn.pressed.connect(cancel_overwrite)
	visibility_changed.connect(_on_visibility_changed)

	var has_save: bool = false
	var completed: bool = false
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null:
		if gs.has_method("has_save"):
			has_save = gs.has_save()
		if "journey_completed" in gs:
			completed = bool(gs.journey_completed)
	refresh_continue_visibility(has_save, completed)
	if visible:
		focus_primary_button()


func _ensure_nodes() -> void:
	if _continue_btn == null:
		_continue_btn = get_node_or_null("Root/Center/VBox/ContinueButton") as Button
	if _new_btn == null:
		_new_btn = get_node_or_null("Root/Center/VBox/NewJourneyButton") as Button
	if _quit_btn == null:
		_quit_btn = get_node_or_null("Root/Center/VBox/QuitButton") as Button
	if _confirm_box == null:
		_confirm_box = get_node_or_null("Root/Center/VBox/OverwriteConfirm") as Control
	if _confirm_label == null:
		_confirm_label = get_node_or_null("Root/Center/VBox/OverwriteConfirm/ConfirmLabel") as Label
	if _confirm_btn == null:
		_confirm_btn = get_node_or_null("Root/Center/VBox/OverwriteConfirm/ConfirmButtons/ConfirmButton") as Button
	if _cancel_btn == null:
		_cancel_btn = get_node_or_null("Root/Center/VBox/OverwriteConfirm/ConfirmButtons/CancelButton") as Button


func _on_visibility_changed() -> void:
	if visible:
		_set_overwrite_confirm_visible(false)
		focus_primary_button()


func refresh_continue_visibility(has_save: bool, journey_completed: bool = false) -> void:
	_ensure_nodes()
	_has_active_save = has_save and not journey_completed
	if _continue_btn != null:
		_continue_btn.visible = has_save
		_continue_btn.disabled = not has_save
	_set_overwrite_confirm_visible(false)
	_setup_focus_neighbors()
	if visible and is_inside_tree():
		focus_primary_button()


func _setup_focus_neighbors() -> void:
	_ensure_nodes()
	var main_chain: Array[Control] = []
	if _continue_btn != null and _continue_btn.visible and not _continue_btn.disabled:
		main_chain.append(_continue_btn)
	if _new_btn != null:
		main_chain.append(_new_btn)
	if _quit_btn != null:
		main_chain.append(_quit_btn)
	var count: int = main_chain.size()
	for i in range(count):
		var cur: Control = main_chain[i]
		cur.focus_mode = Control.FOCUS_ALL
		cur.focus_neighbor_top = cur.get_path_to(main_chain[(i - 1 + count) % count])
		cur.focus_neighbor_bottom = cur.get_path_to(main_chain[(i + 1) % count])
	if _confirm_btn != null and _cancel_btn != null:
		_confirm_btn.focus_mode = Control.FOCUS_ALL
		_cancel_btn.focus_mode = Control.FOCUS_ALL
		_confirm_btn.focus_neighbor_right = _confirm_btn.get_path_to(_cancel_btn)
		_confirm_btn.focus_neighbor_left = _confirm_btn.get_path_to(_cancel_btn)
		_cancel_btn.focus_neighbor_left = _cancel_btn.get_path_to(_confirm_btn)
		_cancel_btn.focus_neighbor_right = _cancel_btn.get_path_to(_confirm_btn)


func _set_overwrite_confirm_visible(show_confirm: bool) -> void:
	_ensure_nodes()
	if _confirm_box != null:
		_confirm_box.visible = show_confirm
	if _continue_btn != null:
		_continue_btn.visible = (not show_confirm) and (not _continue_btn.disabled)
	if _new_btn != null:
		_new_btn.visible = not show_confirm
	if _quit_btn != null:
		_quit_btn.visible = not show_confirm
	if show_confirm:
		if is_inside_tree() and _cancel_btn != null:
			_cancel_btn.grab_focus()
	else:
		_setup_focus_neighbors()


func request_new_journey() -> void:
	_ensure_nodes()
	if _has_active_save:
		_set_overwrite_confirm_visible(true)
		return
	start_new_journey.emit()


func confirm_overwrite() -> void:
	_set_overwrite_confirm_visible(false)
	start_new_journey.emit()


func cancel_overwrite() -> void:
	_set_overwrite_confirm_visible(false)
	if is_inside_tree() and _new_btn != null:
		_new_btn.grab_focus()


func is_overwrite_confirm_visible() -> bool:
	_ensure_nodes()
	return _confirm_box != null and _confirm_box.visible


func focus_primary_button() -> void:
	_ensure_nodes()
	if not is_inside_tree():
		return
	if _continue_btn != null and _continue_btn.visible and not _continue_btn.disabled:
		_continue_btn.grab_focus()
	elif _new_btn != null and _new_btn.visible:
		_new_btn.grab_focus()


func is_continue_visible() -> bool:
	_ensure_nodes()
	return _continue_btn != null and _continue_btn.visible
