class_name CreditsScreen
extends CanvasLayer

signal credits_finished()

var _stats_label: Label = null
var _return_btn: Button = null


func _ready() -> void:
	visible = false
	_ensure_nodes()
	_setup_focus_neighbors()
	if _return_btn != null:
		_return_btn.pressed.connect(func() -> void:
			visible = false
			credits_finished.emit()
		)
	visibility_changed.connect(func() -> void:
		if visible:
			focus_primary_button()
	)


func _setup_focus_neighbors() -> void:
	_ensure_nodes()
	if _return_btn != null:
		_return_btn.focus_mode = Control.FOCUS_ALL
		var self_path: NodePath = _return_btn.get_path_to(_return_btn)
		_return_btn.focus_neighbor_top = self_path
		_return_btn.focus_neighbor_bottom = self_path


func _ensure_nodes() -> void:
	if _stats_label == null:
		_stats_label = get_node_or_null("Root/Center/VBox/StatsLabel") as Label
	if _return_btn == null:
		_return_btn = get_node_or_null("Root/Center/VBox/ReturnButton") as Button


func show_credits(constellations_unlocked: int, total_constellations: int = 7) -> void:
	_ensure_nodes()
	_setup_focus_neighbors()
	if _stats_label != null:
		_stats_label.text = "Constellations Awakened: %d / %d" % [constellations_unlocked, total_constellations]
	visible = true
	focus_primary_button()


func focus_primary_button() -> void:
	_ensure_nodes()
	if _return_btn != null and is_inside_tree():
		_return_btn.grab_focus()


func get_stats_text() -> String:
	_ensure_nodes()
	return _stats_label.text if _stats_label != null else ""
