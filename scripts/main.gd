extends Node3D

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var sun_light: DirectionalLight3D = $SunLight
@onready var star_light: DirectionalLight3D = $StarLight
@onready var world_root: Node3D = $WorldRoot
@onready var traveler: TravelerController = $Traveler


func _ready() -> void:
	if world_env != null and world_env.environment != null:
		world_env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX

	var tod: Node = get_node_or_null("/root/TimeOfDayManager")
	if tod != null and tod.has_method("bind_environment"):
		tod.bind_environment(world_env, sun_light, star_light)
