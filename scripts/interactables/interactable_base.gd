class_name InteractableBase
extends Area3D

signal interacted(traveler: Node)

@export var prompt_label: String = "Interact"
@export var one_shot: bool = false
@export var cooldown_seconds: float = 0.6

var has_been_used: bool = false
var _cooldown_remaining: float = 0.0


func _ready() -> void:
	add_to_group("interactable")


func _process(delta: float) -> void:
	step_cooldown(delta)


func step_cooldown(delta: float) -> void:
	if _cooldown_remaining > 0.0:
		_cooldown_remaining = maxf(0.0, _cooldown_remaining - clampf(delta, 0.0, 0.1))


func can_interact() -> bool:
	if one_shot and has_been_used:
		return false
	return _cooldown_remaining <= 0.0


func get_prompt_text() -> String:
	return prompt_label if can_interact() else ""


func interact(traveler: Node = null) -> bool:
	if not can_interact():
		return false
	has_been_used = true
	_cooldown_remaining = cooldown_seconds
	_on_interact(traveler)
	interacted.emit(traveler)
	return true


func _on_interact(_traveler: Node) -> void:
	pass
