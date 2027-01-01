class_name CreditsScreen
extends CanvasLayer

signal credits_finished()

var _stats_label: Label = null
var _return_btn: Button = null


func _ready() -> void:
	visible = false
	_ensure_nodes()
	if _return_btn != null:
		_return_btn.pressed.connect(func() -> void:
			visible = false
			credits_finished.emit()
		)


func _ensure_nodes() -> void:
	if _stats_label == null:
		_stats_label = get_node_or_null("Root/Center/VBox/StatsLabel") as Label
	if _return_btn == null:
		_return_btn = get_node_or_null("Root/Center/VBox/ReturnButton") as Button


func show_credits(constellations_unlocked: int, total_constellations: int = 7) -> void:
	_ensure_nodes()
	if _stats_label != null:
		_stats_label.text = "Constellations Awakened: %d / %d" % [constellations_unlocked, total_constellations]
	visible = true


func get_stats_text() -> String:
	_ensure_nodes()
	return _stats_label.text if _stats_label != null else ""
