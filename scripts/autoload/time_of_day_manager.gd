extends Node

signal time_updated(time_of_day: float, night_factor: float)
signal phase_changed(phase_name: String)

const DEFAULT_CYCLE_DURATION: float = 840.0
const MAX_DELTA: float = 0.1
const ANCHOR_PULL_RATE: float = 0.014
const FOG_BLEND_HALF_WIDTH_M: float = 95.0
const TOTAL_ROAD_LENGTH_M: float = 7630.0
const PASSIVE_DRIFT_CYCLES_PER_SEC: float = 1.0 / 2400.0
const AGX_CONTRAST: float = 1.07
const AGX_SATURATION: float = 1.06
const VOLUMETRIC_FOG_REPROJECTION_AMOUNT: float = 0.9
const SUN_SHADOW_MAX_DISTANCE: float = 160.0
const STAR_SHADOW_MAX_DISTANCE: float = 140.0

# Continuous monotonic journey timeline: (distance_m, total_cycles).
# Walking forward carries the sky smoothly through starlight, pale dawn, bleak day, dusk, and deep night.
const PROGRESS_KEYS: Array = [
	[0.0, 0.14],     # Barrow start: deep starlight pre-dawn
	[720.0, 0.22],   # Enter Sunken Pines: gradual pale dawn (no jump!)
	[1350.0, 0.44],  # Mid Sunken Pines: bleak overcast northern day
	[1870.0, 0.82],  # Enter Standing Stones: deepening dusk
	[2600.0, 0.98],  # Standing Stones: pitch starry night
	[3400.0, 1.27],  # Enter Silent Hamlet: ash-grey dawn
	[4320.0, 1.76],  # Hamlet exit / Mire approach: twilight
	[5150.0, 1.97],  # Bone Causeway: deep starry night over mirror water
	[6200.0, 2.12],  # High Ridge: starlit pre-dawn
	[7630.0, 2.24],  # Threshold Home: first warm dawn
]

var cycle_duration_seconds: float = DEFAULT_CYCLE_DURATION
var time_of_day: float = 0.14
var time_scale: float = 1.0
var stargaze_focus: float = 0.0
var is_resting_at_hearth: bool = false
var active_region_index: int = 0
var anchor_enabled: bool = true
var anchor_target_time: float = 0.14
var progress_driven: bool = false
var current_progress_m: float = 0.0
var max_progress_m: float = 0.0
var monotonic_total_cycles: float = 0.14
var current_phase: String = "night"

var _realtime_offset: float = 0.0
var _rest_fog_clear: float = 0.0
var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _star_light: DirectionalLight3D = null
var _star_rotation_rad: float = 0.0
var _last_emitted_phase: String = ""
var _smooth_fog_density: float = -1.0
var _smooth_vol_density: float = -1.0
var _smooth_fog_color: Color = Color(0.035, 0.048, 0.075)
var _fog_initialized: bool = false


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


static func progress_to_cycles(progress_m: float) -> float:
	var d: float = clampf(progress_m, 0.0, TOTAL_ROAD_LENGTH_M)
	for i in range(PROGRESS_KEYS.size() - 1):
		var p0: Array = PROGRESS_KEYS[i]
		var p1: Array = PROGRESS_KEYS[i + 1]
		var d0: float = float(p0[0])
		var d1: float = float(p1[0])
		if d <= d1:
			var t: float = clampf((d - d0) / maxf(d1 - d0, 0.001), 0.0, 1.0)
			return lerpf(float(p0[1]), float(p1[1]), t)
	return float(PROGRESS_KEYS[PROGRESS_KEYS.size() - 1][1])


func update_traveler_progress(progress_m: float, region_idx: int, snap: bool = false) -> void:
	progress_driven = true
	active_region_index = clampi(region_idx, 0, 6)
	current_progress_m = clampf(progress_m, 0.0, TOTAL_ROAD_LENGTH_M)
	if snap:
		max_progress_m = current_progress_m
		_realtime_offset = 0.0
		monotonic_total_cycles = progress_to_cycles(max_progress_m)
		time_of_day = wrap_time(monotonic_total_cycles)
		_star_rotation_rad = time_of_day * TAU
		_fog_initialized = false
	elif current_progress_m > max_progress_m:
		# Strictly monotonic high-water mark: walking backwards NEVER rewinds time!
		max_progress_m = current_progress_m
	_emit_and_apply(0.016)


func compute_blended_fog(progress_m: float, regions_override: Array = []) -> Dictionary:
	var regions: Array = regions_override
	if regions.is_empty():
		var gs: Node = _get_game_state()
		if gs != null and gs.regions_data is Array:
			regions = gs.regions_data
	if regions.is_empty():
		return {"fog_density": 0.014, "fog_color": Color(0.24, 0.28, 0.32)}

	var p: float = clampf(progress_m, 0.0, TOTAL_ROAD_LENGTH_M)
	var cursor: float = 0.0
	var cur_idx: int = regions.size() - 1
	var seam_start: float = 0.0
	var seam_end: float = 0.0
	for i in range(regions.size()):
		var len_m: float = float((regions[i] as Dictionary).get("length_m", 1000.0))
		if p < cursor + len_m or i == regions.size() - 1:
			cur_idx = i
			seam_start = cursor
			seam_end = cursor + len_m
			break
		cursor += len_m

	var cur_d: Dictionary = regions[cur_idx]
	var cur_dens: float = float(cur_d.get("fog_density", 0.014))
	var cur_col: Color = Color.from_string(String(cur_d.get("fog_color", "#3d4652")), Color(0.24, 0.28, 0.32))

	# Smoothstep across +/- FOG_BLEND_HALF_WIDTH_M around exit seam
	if cur_idx + 1 < regions.size() and p >= seam_end - FOG_BLEND_HALF_WIDTH_M:
		var next_d: Dictionary = regions[cur_idx + 1]
		var next_dens: float = float(next_d.get("fog_density", cur_dens))
		var next_col: Color = Color.from_string(String(next_d.get("fog_color", "#3d4652")), cur_col)
		var alpha: float = smoothstep(seam_end - FOG_BLEND_HALF_WIDTH_M, seam_end + FOG_BLEND_HALF_WIDTH_M, p)
		return {
			"fog_density": lerpf(cur_dens, next_dens, alpha),
			"fog_color": cur_col.lerp(next_col, alpha),
		}

	# Smoothstep across +/- FOG_BLEND_HALF_WIDTH_M around entry seam
	if cur_idx > 0 and p <= seam_start + FOG_BLEND_HALF_WIDTH_M:
		var prev_d: Dictionary = regions[cur_idx - 1]
		var prev_dens: float = float(prev_d.get("fog_density", cur_dens))
		var prev_col: Color = Color.from_string(String(prev_d.get("fog_color", "#3d4652")), cur_col)
		var alpha: float = smoothstep(seam_start - FOG_BLEND_HALF_WIDTH_M, seam_start + FOG_BLEND_HALF_WIDTH_M, p)
		return {
			"fog_density": lerpf(prev_dens, cur_dens, alpha),
			"fog_color": prev_col.lerp(cur_col, alpha),
		}

	return {"fog_density": cur_dens, "fog_color": cur_col}


func compute_lighting_state(t: float, region_dict: Dictionary) -> Dictionary:
	var ft: float = wrap_time(t)
	var night_factor: float = compute_night_factor(ft)
	var day_factor: float = 1.0 - night_factor
	var twilight_factor: float = clampf(1.0 - absf(night_factor * 2.0 - 1.0), 0.0, 1.0)

	var sun_angle: float = (ft - 0.25) * TAU
	var sun_elev_sin: float = sin(sun_angle)
	var sun_above: float = smoothstep(0.03, 0.24, sun_elev_sin)
	var sun_pitch_deg: float = lerpf(-16.0, -52.0, clampf(sun_elev_sin, 0.0, 1.0))

	var region_idx: int = int(region_dict.get("index", active_region_index))
	var horizon_warmth: float = 0.0
	if region_idx == 6:
		var dawn_proximity: float = 1.0 - smoothstep(0.0, 0.16, absf(shortest_cycle_delta(ft, 0.24)))
		horizon_warmth = clampf(dawn_proximity, 0.0, 1.0)

	var base_fog_color: Color = Color(0.24, 0.28, 0.32)
	if region_dict.has("fog_color"):
		base_fog_color = Color.from_string(String(region_dict["fog_color"]), base_fog_color)
	var base_fog_density: float = float(region_dict.get("fog_density", 0.015))
	if progress_driven:
		var bf: Dictionary = compute_blended_fog(current_progress_m)
		base_fog_density = float(bf["fog_density"])
		base_fog_color = bf["fog_color"]

	var night_fog_color: Color = Color(0.030, 0.042, 0.068)
	var fog_color: Color = base_fog_color.lerp(night_fog_color, night_factor * 0.72)

	var fog_density: float = lerpf(base_fog_density, base_fog_density * 1.15, night_factor)
	# Ease fog gently while resting at a campfire or stargazing so stars & pines frame cleanly
	fog_density *= lerpf(1.0, 0.62, _rest_fog_clear)
	var volumetric_fog_density: float = clampf(fog_density * 0.85, 0.004, 0.045)

	var sun_color: Color = Color(0.76, 0.80, 0.86).lerp(Color(0.96, 0.72, 0.48), horizon_warmth * twilight_factor)
	var sun_energy: float = day_factor * sun_above * (0.28 + 0.78 * clampf(sun_elev_sin, 0.0, 1.0))

	var starlight_color: Color = Color(0.54, 0.66, 0.88)
	var starlight_energy: float = night_factor * (0.21 + 0.05 * stargaze_focus)

	var ambient_energy: float = lerpf(0.46, 0.19, night_factor)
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

	var target_clear: float = 1.0 if (is_resting_at_hearth or stargaze_focus > 0.5) else 0.0
	_rest_fog_clear = lerpf(_rest_fog_clear, target_clear, 1.0 - exp(-1.2 * dt))

	if progress_driven:
		# When seated by a Hearthstone during overcast daylight, smoothly roll dusk into starry night
		if is_resting_at_hearth and compute_night_factor(time_of_day) < 0.94:
			_realtime_offset += 0.048 * dt
		elif is_resting_at_hearth:
			_realtime_offset += 0.002 * dt
		else:
			_realtime_offset += dt * time_scale * PASSIVE_DRIFT_CYCLES_PER_SEC
		var target_total: float = progress_to_cycles(max_progress_m) + _realtime_offset
		var ease_rate: float = 1.8 if is_resting_at_hearth else 0.35
		var eased: float = lerpf(monotonic_total_cycles, target_total, 1.0 - exp(-ease_rate * dt))
		# Guarantee strictly monotonic forward motion
		monotonic_total_cycles = maxf(monotonic_total_cycles, eased)
		time_of_day = wrap_time(monotonic_total_cycles)
		_star_rotation_rad = time_of_day * TAU
		_emit_and_apply(dt)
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
	_emit_and_apply(dt)


func set_time_of_day(t: float) -> void:
	progress_driven = false
	time_of_day = wrap_time(t)
	monotonic_total_cycles = floorf(monotonic_total_cycles) + time_of_day
	_star_rotation_rad = time_of_day * TAU
	_emit_and_apply(0.05)


func set_region_anchor(region_index: int) -> void:
	active_region_index = clampi(region_index, 0, 6)
	if not progress_driven:
		_sync_anchor_from_region(active_region_index)
	_emit_and_apply(0.05)


func set_stargaze_focus(focus: float) -> void:
	stargaze_focus = clampf(focus, 0.0, 1.0)
	_apply_to_bound_environment(0.05)


func set_resting_at_hearth(resting: bool) -> void:
	is_resting_at_hearth = resting
	_apply_to_bound_environment(0.05)


func bind_environment(world_env: WorldEnvironment, sun_light: DirectionalLight3D, star_light: DirectionalLight3D) -> void:
	_world_env = world_env
	_sun_light = sun_light
	_star_light = star_light
	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.adjustment_enabled = true
		env.adjustment_contrast = AGX_CONTRAST
		env.adjustment_saturation = AGX_SATURATION
		env.volumetric_fog_temporal_reprojection_enabled = true
		env.volumetric_fog_temporal_reprojection_amount = VOLUMETRIC_FOG_REPROJECTION_AMOUNT
	if _sun_light != null:
		_sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun_light.directional_shadow_split_1 = 0.07
		_sun_light.directional_shadow_split_2 = 0.18
		_sun_light.directional_shadow_split_3 = 0.45
		_sun_light.directional_shadow_blend_splits = true
		_sun_light.directional_shadow_max_distance = SUN_SHADOW_MAX_DISTANCE
	if _star_light != null:
		_star_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_star_light.directional_shadow_split_1 = 0.08
		_star_light.directional_shadow_split_2 = 0.20
		_star_light.directional_shadow_split_3 = 0.48
		_star_light.directional_shadow_blend_splits = true
		_star_light.directional_shadow_max_distance = STAR_SHADOW_MAX_DISTANCE
	_fog_initialized = false
	_apply_to_bound_environment(0.05)


func _sync_anchor_from_region(region_index: int) -> void:
	var gs: Node = _get_game_state()
	if gs != null:
		var rdata: Dictionary = gs.get_region_data(region_index)
		if rdata.has("target_time_of_day"):
			anchor_target_time = wrap_time(float(rdata["target_time_of_day"]))
			return
	anchor_target_time = wrap_time(time_of_day)


func _emit_and_apply(dt: float) -> void:
	var night_factor: float = compute_night_factor(time_of_day)
	current_phase = compute_phase_name(time_of_day)
	time_updated.emit(time_of_day, night_factor)
	if current_phase != _last_emitted_phase:
		_last_emitted_phase = current_phase
		phase_changed.emit(current_phase)
	_apply_to_bound_environment(dt)


func _apply_to_bound_environment(dt: float) -> void:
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
	var target_fog_d: float = float(state["fog_density"])
	var target_vol_d: float = float(state["volumetric_fog_density"])
	var target_fog_c: Color = state["fog_color"]

	if not _fog_initialized:
		_smooth_fog_density = target_fog_d
		_smooth_vol_density = target_vol_d
		_smooth_fog_color = target_fog_c
		_fog_initialized = true
	else:
		var f_blend: float = 1.0 - exp(-0.65 * maxf(dt, 0.001))
		_smooth_fog_density = lerpf(_smooth_fog_density, target_fog_d, f_blend)
		_smooth_vol_density = lerpf(_smooth_vol_density, target_vol_d, f_blend)
		_smooth_fog_color = _smooth_fog_color.lerp(target_fog_c, f_blend)

	var env: Environment = _world_env.environment
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ambient_light_energy = float(state["ambient_energy"])
	env.fog_light_color = _smooth_fog_color
	env.fog_density = _smooth_fog_density
	env.fog_sky_affect = 0.0
	env.volumetric_fog_albedo = _smooth_fog_color
	env.volumetric_fog_density = _smooth_vol_density
	env.volumetric_fog_sky_affect = 0.0
	env.volumetric_fog_temporal_reprojection_enabled = true
	env.volumetric_fog_temporal_reprojection_amount = VOLUMETRIC_FOG_REPROJECTION_AMOUNT
	env.adjustment_enabled = true
	env.adjustment_brightness = clampf(gamma_brightness, 0.6, 1.8)
	env.adjustment_contrast = AGX_CONTRAST
	env.adjustment_saturation = AGX_SATURATION

	if env.sky != null and env.sky.sky_material is ShaderMaterial:
		var mat: ShaderMaterial = env.sky.sky_material
		mat.set_shader_parameter("u_time_of_day", float(state["time_of_day"]))
		mat.set_shader_parameter("u_constellation_mask", constellation_mask)
		mat.set_shader_parameter("u_stargaze_focus", stargaze_focus)
		mat.set_shader_parameter("u_star_rotation", float(state["star_rotation_rad"]))
		mat.set_shader_parameter("u_fog_tint", _smooth_fog_color)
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
	_apply_to_bound_environment(0.05)


func _on_region_changed(region_index: int) -> void:
	set_region_anchor(region_index)


func _on_settings_changed() -> void:
	_apply_to_bound_environment(0.05)
