class_name PbrMaterialLibrary
extends RefCounted

const ROAD_SHADER_PATH: String = "res://shaders/road_frost_sheen.gdshader"
const WATER_SHADER_PATH: String = "res://shaders/mirror_water.gdshader"
const PUDDLE_SHADER_PATH: String = "res://shaders/road_puddle.gdshader"

const TEX_BASE: String = "res://assets_cc0/textures/"

const RIPPLE_MAX_TIME: float = 4.5
const RIPPLE_IDLE_TIME: float = 99.0

static var use_stylized_fallback: bool = false
static var _road_cache: Dictionary = {}
static var _surface_cache: Dictionary = {}
static var _water_mat: ShaderMaterial = null
static var _puddle_mat: ShaderMaterial = null
static var _last_fallback_state: bool = false
static var _puddle_ripple_time: float = RIPPLE_IDLE_TIME
static var _water_ripple_time: float = RIPPLE_IDLE_TIME
static var _puddle_ripple_origin: Vector3 = Vector3.ZERO
static var _water_ripple_origin: Vector3 = Vector3.ZERO


static func _ensure_cache_mode() -> void:
	if _last_fallback_state != use_stylized_fallback:
		_road_cache.clear()
		_surface_cache.clear()
		_last_fallback_state = use_stylized_fallback


static func _load_tex(asset_id: String, map_name: String) -> Texture2D:
	var path: String = "%s%s/%s.jpg" % [TEX_BASE, asset_id, map_name]
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Texture2D:
			return res as Texture2D
	return null


static func get_road_material(kind: String) -> Material:
	_ensure_cache_mode()
	if _road_cache.has(kind):
		return _road_cache[kind]

	if use_stylized_fallback:
		var fb: StandardMaterial3D = StandardMaterial3D.new()
		match kind:
			"cobble_road":
				fb.albedo_color = Color(0.24, 0.25, 0.28)
				fb.roughness = 0.72
			"causeway_wood":
				fb.albedo_color = Color(0.16, 0.13, 0.10)
				fb.roughness = 0.85
			_:
				fb.albedo_color = Color(0.18, 0.16, 0.14)
				fb.roughness = 0.88
		_road_cache[kind] = fb
		return fb

	var sm: ShaderMaterial = ShaderMaterial.new()
	sm.shader = load(ROAD_SHADER_PATH) as Shader
	var asset_id: String = "brown_mud_rocks_01"
	var tint: Color = Color(0.62, 0.58, 0.52)
	var uv_scale: float = 2.0
	var frost: float = 0.24
	var wet: float = 0.22
	match kind:
		"cobble_road":
			asset_id = "mossy_cobblestone"
			tint = Color(0.56, 0.58, 0.62)
			uv_scale = 2.2
			frost = 0.40
			wet = 0.24
		"causeway_wood":
			asset_id = "dark_wooden_planks"
			tint = Color(0.46, 0.40, 0.34)
			uv_scale = 1.8
			frost = 0.22
			wet = 0.38

	var alb: Texture2D = _load_tex(asset_id, "albedo")
	var nor: Texture2D = _load_tex(asset_id, "normal")
	var rgh: Texture2D = _load_tex(asset_id, "roughness")
	var ao: Texture2D = _load_tex(asset_id, "ao")
	if alb != null:
		sm.set_shader_parameter("albedo_tex", alb)
	if nor != null:
		sm.set_shader_parameter("normal_tex", nor)
	if rgh != null:
		sm.set_shader_parameter("roughness_tex", rgh)
	if ao != null:
		sm.set_shader_parameter("ao_tex", ao)

	sm.set_shader_parameter("u_base_color", tint)
	sm.set_shader_parameter("u_uv_scale", uv_scale)
	sm.set_shader_parameter("u_frost_amount", frost)
	sm.set_shader_parameter("u_wetness", wet)
	sm.set_shader_parameter("u_normal_strength", 1.15)
	_road_cache[kind] = sm
	return sm


static func get_surface_material(kind: String) -> StandardMaterial3D:
	_ensure_cache_mode()
	if _surface_cache.has(kind):
		return _surface_cache[kind]

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	if kind == "ghost_silhouette":
		mat.albedo_color = Color(0.055, 0.068, 0.088, 0.62)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness = 0.92
		mat.rim_enabled = true
		mat.rim = 0.35
		mat.rim_tint = 0.65
		_surface_cache[kind] = mat
		return mat
	if kind == "amber_window":
		mat.albedo_color = Color(1.0, 0.72, 0.36)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.70, 0.32)
		mat.emission_energy_multiplier = 3.2
		_surface_cache[kind] = mat
		return mat

	if use_stylized_fallback:
		match kind:
			"granite":
				mat.albedo_color = Color(0.24, 0.25, 0.27)
				mat.roughness = 0.88
			"pine_bark":
				mat.albedo_color = Color(0.11, 0.095, 0.085)
				mat.roughness = 0.95
			"timber_planks":
				mat.albedo_color = Color(0.16, 0.13, 0.10)
				mat.roughness = 0.90
			"charred_wood":
				mat.albedo_color = Color(0.08, 0.075, 0.07)
				mat.roughness = 0.97
			"roof_slate":
				mat.albedo_color = Color(0.11, 0.12, 0.14)
				mat.roughness = 0.78
			_:
				mat.albedo_color = Color(0.13, 0.12, 0.11)
				mat.roughness = 0.94
		_surface_cache[kind] = mat
		return mat

	var asset_id: String = "brown_mud_rocks_01"
	var tint: Color = Color(0.22, 0.24, 0.21)
	var triplanar_scale: Vector3 = Vector3(0.14, 0.14, 0.14)
	var rough_val: float = 0.95
	match kind:
		"granite":
			asset_id = "aerial_rocks_04"
			tint = Color(0.56, 0.58, 0.62)
			triplanar_scale = Vector3(0.18, 0.18, 0.18)
			rough_val = 0.86
		"pine_bark":
			asset_id = "bark_brown_02"
			tint = Color(0.40, 0.36, 0.32)
			triplanar_scale = Vector3(0.55, 0.55, 0.55)
			rough_val = 0.96
		"timber_planks":
			asset_id = "dark_wooden_planks"
			tint = Color(0.52, 0.46, 0.40)
			triplanar_scale = Vector3(0.35, 0.35, 0.35)
			rough_val = 0.88
		"charred_wood":
			asset_id = "dark_wooden_planks"
			tint = Color(0.16, 0.14, 0.13)
			triplanar_scale = Vector3(0.42, 0.42, 0.42)
			rough_val = 0.96
		"roof_slate":
			asset_id = "aerial_rocks_04"
			tint = Color(0.30, 0.32, 0.36)
			triplanar_scale = Vector3(0.4, 0.4, 0.4)
			rough_val = 0.78

	mat.albedo_color = tint
	mat.albedo_texture = _load_tex(asset_id, "albedo")
	var nor: Texture2D = _load_tex(asset_id, "normal")
	if nor != null:
		mat.normal_enabled = true
		mat.normal_texture = nor
		mat.normal_scale = 1.15
	var rgh: Texture2D = _load_tex(asset_id, "roughness")
	if rgh != null:
		mat.roughness_texture = rgh
	mat.roughness = rough_val
	var ao: Texture2D = _load_tex(asset_id, "ao")
	if ao != null:
		mat.ao_enabled = true
		mat.ao_texture = ao
	mat.uv1_triplanar = true
	mat.uv1_scale = triplanar_scale
	_surface_cache[kind] = mat
	return mat


static func get_water_material() -> ShaderMaterial:
	if _water_mat == null:
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = load(WATER_SHADER_PATH) as Shader
	return _water_mat


static func get_puddle_material() -> ShaderMaterial:
	if _puddle_mat == null:
		_puddle_mat = ShaderMaterial.new()
		_puddle_mat.shader = load(PUDDLE_SHADER_PATH) as Shader
	return _puddle_mat


static func trigger_water_ripple(world_pos: Vector3, surface_type: String = "puddle") -> void:
	var st: String = surface_type.to_lower()
	if st == "puddle" or st == "both":
		_puddle_ripple_origin = world_pos
		_puddle_ripple_time = 0.0
		var pmat: ShaderMaterial = get_puddle_material()
		pmat.set_shader_parameter("u_ripple_origin", world_pos)
		pmat.set_shader_parameter("u_ripple_time", 0.0)
	if st == "causeway" or st == "water" or st == "mirror_water" or st == "lake" or st == "both":
		_water_ripple_origin = world_pos
		_water_ripple_time = 0.0
		var wmat: ShaderMaterial = get_water_material()
		wmat.set_shader_parameter("u_ripple_origin", world_pos)
		wmat.set_shader_parameter("u_ripple_time", 0.0)


static func step_water_ripples(delta: float) -> void:
	var dt: float = maxf(delta, 0.0)
	if dt <= 0.0:
		return
	if _puddle_ripple_time < RIPPLE_MAX_TIME:
		_puddle_ripple_time = minf(_puddle_ripple_time + dt, RIPPLE_MAX_TIME)
		if _puddle_mat != null:
			_puddle_mat.set_shader_parameter("u_ripple_time", _puddle_ripple_time)
	if _water_ripple_time < RIPPLE_MAX_TIME:
		_water_ripple_time = minf(_water_ripple_time + dt, RIPPLE_MAX_TIME)
		if _water_mat != null:
			_water_mat.set_shader_parameter("u_ripple_time", _water_ripple_time)


static func apply_wool_pbr_to_traveler(traveler: Node) -> void:
	if traveler == null:
		return
	var cloak: MeshInstance3D = traveler.get_node_or_null("BodyVisual/CloakMesh") as MeshInstance3D
	if cloak == null:
		return
	var sm: ShaderMaterial = cloak.material_override as ShaderMaterial
	if sm == null:
		return
	var alb: Texture2D = _load_tex("wool_boucle", "albedo")
	var nor: Texture2D = _load_tex("wool_boucle", "normal")
	var rgh: Texture2D = _load_tex("wool_boucle", "roughness")
	if alb != null:
		sm.set_shader_parameter("albedo_tex", alb)
	if nor != null:
		sm.set_shader_parameter("normal_tex", nor)
	if rgh != null:
		sm.set_shader_parameter("roughness_tex", rgh)


static func update_night_factor(night_factor: float) -> void:
	var nf: float = clampf(night_factor, 0.0, 1.0)
	for key in _road_cache.keys():
		var mat: Material = _road_cache[key]
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("u_night_factor", nf)
	if _puddle_mat != null:
		var day_sky: Color = Color(0.32, 0.37, 0.43)
		var night_sky: Color = Color(0.12, 0.18, 0.30)
		_puddle_mat.set_shader_parameter("u_sky_reflect_color", day_sky.lerp(night_sky, nf))
