class_name TitleScreen
extends CanvasLayer

signal start_new_journey()
signal continue_journey()
signal quit_requested()

var _continue_btn: Button = null
var _new_btn: Button = null
var _quit_btn: Button = null


func _ready() -> void:
	_ensure_nodes()
	if _continue_btn != null:
		_continue_btn.pressed.connect(func() -> void: continue_journey.emit())
	if _new_btn != null:
		_new_btn.pressed.connect(func() -> void: start_new_journey.emit())
	if _quit_btn != null:
		_quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	var has_save: bool = false
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("has_save"):
		has_save = gs.has_save()
	refresh_continue_visibility(has_save)


func _ensure_nodes() -> void:
	if _continue_btn == null:
		_continue_btn = get_node_or_null("Root/Center/VBox/ContinueButton") as Button
	if _new_btn == null:
		_new_btn = get_node_or_null("Root/Center/VBox/NewJourneyButton") as Button
	if _quit_btn == null:
		_quit_btn = get_node_or_null("Root/Center/VBox/QuitButton") as Button


func refresh_continue_visibility(has_save: bool) -> void:
	_ensure_nodes()
	if _continue_btn != null:
		_continue_btn.visible = has_save
		_continue_btn.disabled = not has_save


func is_continue_visible() -> bool:
	_ensure_nodes()
	return _continue_btn != null and _continue_btn.visible
