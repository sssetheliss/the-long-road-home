extends Node

signal time_updated(time_of_day: float, night_factor: float)
signal phase_changed(phase_name: String)

const DEFAULT_CYCLE_DURATION: float = 840.0
const MAX_DELTA: float = 0.1
const ANCHOR_PULL_RATE: float = 0.014

var cycle_duration_seconds: float = DEFAULT_CYCLE_DURATION
var time_of_day: float = 0.15
var time_scale: float = 1.0
var stargaze_focus: float = 0.0
var active_region_index: int = 0
var anchor_enabled: bool = true
var anchor_target_time: float = 0.16
var current_phase: String = "dawn"

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _star_light: DirectionalLight3D = null
var _star_rotation_rad: float = 0.0
var _last_emitted_phase: String = ""


func _ready() -> void:
	var gs: Node = _get_game_state()
	if gs != null:
		var cycle_raw: Variant = gs.regions_meta.get("cycle_duration_seconds", DEFAULT_CYCLE_DURATION)
		cycle_duration_seconds = maxf(float(cycle_raw), 60.0)
		active_region_index = int(gs.current_region_index)
		_sync_anchor_from_region(active_region_index)
		if gs.has_signal("constellation_unlocked"):
			gs.constellation_unlocked.connect(_on_constellation_unlocked)
		if gs.has_signal("region_changed"):
			gs.region_changed.connect(_on_region_changed)
		if gs.has_signal("settings_changed"):
			gs.settings_changed.connect(_on_settings_changed)
	current_phase = compute_phase_name(time_of_day)
	_last_emitted_phase = current_phase


func _process(delta: float) -> void:
	advance_time(delta)


static func wrap_time(t: float) -> float:
	var wrapped: float = fmod(t, 1.0)
	if wrapped < 0.0:
		wrapped += 1.0
	return wrapped


static func shortest_cycle_delta(from_t: float, to_t: float) -> float:
	var diff: float = wrap_time(to_t) - wrap_time(from_t)
	if diff > 0.5:
		diff -= 1.0
	elif diff < -0.5:
		diff += 1.0
	return diff


static func compute_night_factor(t: float) -> float:
	var ft: float = wrap_time(t)
	if ft <= 0.15 or ft >= 0.85:
		return 1.0
	if ft < 0.32:
		return 1.0 - smoothstep(0.15, 0.32, ft)
	if ft > 0.68:
		return smoothstep(0.68, 0.85, ft)
	return 0.0


static func compute_phase_name(t: float) -> String:
	var ft: float = wrap_time(t)
	if ft < 0.18 or ft >= 0.84:
		return "night"
	if ft < 0.32:
		return "dawn"
	if ft < 0.68:
		return "day"
	return "dusk"


func compute_lighting_state(t: float, region_dict: Dictionary) -> Dictionary:
	var ft: float = wrap_time(t)
	var night_factor: float = compute_night_factor(ft)
	var day_factor: float = 1.0 - night_factor
	var twilight_factor: float = clampf(1.0 - absf(night_factor * 2.0 - 1.0), 0.0, 1.0)

	var sun_angle: float = (ft - 0.25) * TAU
	var sun_elev_sin: float = sin(sun_angle)
	var sun_pitch_deg: float = lerpf(-8.0, -52.0, clampf(sun_elev_sin, 0.0, 1.0))

	var region_idx: int = int(region_dict.get("index", active_region_index))
	var horizon_warmth: float = 0.0
	if region_idx == 6:
		# Reserve warm dawn horizon strictly for Region 7 (The Threshold Home).
		var dawn_proximity: float = 1.0 - smoothstep(0.0, 0.16, absf(shortest_cycle_delta(ft, 0.24)))
		horizon_warmth = clampf(dawn_proximity, 0.0, 1.0)

	var base_fog_color: Color = Color(0.24, 0.28, 0.32)
	if region_dict.has("fog_color"):
		base_fog_color = Color.from_string(String(region_dict["fog_color"]), base_fog_color)
	var night_fog_color: Color = Color(0.035, 0.048, 0.075)
	var fog_color: Color = base_fog_color.lerp(night_fog_color, night_factor * 0.72)

	var base_fog_density: float = float(region_dict.get("fog_density", 0.015))
	var fog_density: float = lerpf(base_fog_density, base_fog_density * 1.18, night_factor)
	var volumetric_fog_density: float = clampf(fog_density * 0.85, 0.004, 0.045)

	var sun_color: Color = Color(0.76, 0.80, 0.86).lerp(Color(0.96, 0.72, 0.48), horizon_warmth * twilight_factor)
	var sun_energy: float = day_factor * (0.28 + 0.78 * maxf(sun_elev_sin, 0.0))

	var starlight_color: Color = Color(0.54, 0.66, 0.88)
	var starlight_energy: float = night_factor * (0.19 + 0.05 * stargaze_focus)

	var ambient_energy: float = lerpf(0.46, 0.18, night_factor)
	var star_rot: float = wrap_time(ft) * TAU

	return {
		"time_of_day": ft,
		"night_factor": night_factor,
		"twilight_factor": twilight_factor,
		"sun_pitch_deg": sun_pitch_deg,
		"sun_energy": sun_energy,
		"sun_color": sun_color,
		"starlight_energy": starlight_energy,
		"starlight_color": starlight_color,
		"ambient_energy": ambient_energy,
		"fog_color": fog_color,
		"fog_density": fog_density,
		"volumetric_fog_density": volumetric_fog_density,
		"horizon_warmth": horizon_warmth,
		"star_rotation_rad": star_rot,
	}


func advance_time(raw_delta: float) -> void:
	var dt: float = clampf(raw_delta, 0.0, MAX_DELTA)
	if dt <= 0.0:
		return

	var base_step: float = (dt * time_scale) / maxf(cycle_duration_seconds, 60.0)
	var next_t: float = time_of_day + base_step

	if anchor_enabled:
		var delta_to_anchor: float = shortest_cycle_delta(next_t, anchor_target_time)
		var max_pull: float = ANCHOR_PULL_RATE * dt
		var pull: float = clampf(delta_to_anchor, -max_pull, max_pull)
		next_t += pull

	time_of_day = wrap_time(next_t)
	_star_rotation_rad = time_of_day * TAU
	_emit_and_apply()


func set_time_of_day(t: float) -> void:
	time_of_day = wrap_time(t)
	_star_rotation_rad = time_of_day * TAU
	_emit_and_apply()


func set_region_anchor(region_index: int) -> void:
	active_region_index = clampi(region_index, 0, 6)
	_sync_anchor_from_region(active_region_index)
	_emit_and_apply()


func set_stargaze_focus(focus: float) -> void:
	stargaze_focus = clampf(focus, 0.0, 1.0)
	_apply_to_bound_environment()


func bind_environment(world_env: WorldEnvironment, sun_light: DirectionalLight3D, star_light: DirectionalLight3D) -> void:
	_world_env = world_env
	_sun_light = sun_light
	_star_light = star_light
	if _world_env != null and _world_env.environment != null:
		_world_env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_apply_to_bound_environment()


func _sync_anchor_from_region(region_index: int) -> void:
	var gs: Node = _get_game_state()
	if gs != null:
		var rdata: Dictionary = gs.get_region_data(region_index)
		if rdata.has("target_time_of_day"):
			anchor_target_time = wrap_time(float(rdata["target_time_of_day"]))
			return
	anchor_target_time = wrap_time(time_of_day)


func _emit_and_apply() -> void:
	var night_factor: float = compute_night_factor(time_of_day)
	current_phase = compute_phase_name(time_of_day)
	time_updated.emit(time_of_day, night_factor)
	if current_phase != _last_emitted_phase:
		_last_emitted_phase = current_phase
		phase_changed.emit(current_phase)
	_apply_to_bound_environment()


func _apply_to_bound_environment() -> void:
	if _world_env == null or _world_env.environment == null:
		return

	var gs: Node = _get_game_state()
	var region_dict: Dictionary = {"index": active_region_index}
	var constellation_mask: int = 0
	var gamma_brightness: float = 1.0
	if gs != null:
		var loaded: Dictionary = gs.get_region_data(active_region_index)
		if not loaded.is_empty():
			region_dict = loaded
		constellation_mask = int(gs.unlocked_constellations_mask)
		gamma_brightness = float(gs.settings.get("gamma_brightness", 1.0))

	var state: Dictionary = compute_lighting_state(time_of_day, region_dict)
	var env: Environment = _world_env.environment
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ambient_light_energy = float(state["ambient_energy"])
	env.fog_light_color = state["fog_color"]
	env.fog_density = float(state["fog_density"])
	env.fog_sky_affect = 0.0
	env.volumetric_fog_albedo = state["fog_color"]
	env.volumetric_fog_density = float(state["volumetric_fog_density"])
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_brightness = clampf(gamma_brightness, 0.6, 1.8)

	if env.sky != null and env.sky.sky_material is ShaderMaterial:
		var mat: ShaderMaterial = env.sky.sky_material
		mat.set_shader_parameter("u_time_of_day", float(state["time_of_day"]))
		mat.set_shader_parameter("u_constellation_mask", constellation_mask)
		mat.set_shader_parameter("u_stargaze_focus", stargaze_focus)
		mat.set_shader_parameter("u_star_rotation", float(state["star_rotation_rad"]))
		mat.set_shader_parameter("u_fog_tint", state["fog_color"])
		mat.set_shader_parameter("u_horizon_warmth", float(state["horizon_warmth"]))

	if _sun_light != null:
		_sun_light.light_energy = float(state["sun_energy"])
		_sun_light.light_color = state["sun_color"]
		_sun_light.visible = float(state["sun_energy"]) > 0.001
		_sun_light.rotation_degrees = Vector3(float(state["sun_pitch_deg"]), -35.0, 0.0)

	if _star_light != null:
		_star_light.light_energy = float(state["starlight_energy"])
		_star_light.light_color = state["starlight_color"]
		_star_light.visible = float(state["starlight_energy"]) > 0.001
		_star_light.rotation_degrees = Vector3(-76.0, 20.0, 0.0)


func _get_game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _on_constellation_unlocked(_id: int, _mask: int) -> void:
	_apply_to_bound_environment()


func _on_region_changed(region_index: int) -> void:
	set_region_anchor(region_index)


func _on_settings_changed() -> void:
	_apply_to_bound_environment()
