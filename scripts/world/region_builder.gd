class_name RegionBuilder
extends RefCounted

const SAMPLE_STEP_M: float = 6.0
const ROAD_HALF_WIDTH: float = 2.6
const LATERAL_OFFSETS: Array[float] = [2.5, 5.2, 11.5, 22.0, 38.0, 62.0]
const CHUNK_LENGTH_M: float = 175.0
const SCATTER_VIS_RANGE_END: float = 210.0
const SCATTER_VIS_RANGE_MARGIN: float = 35.0

const DEAD_PINE_PATH: String = "res://assets_cc0/meshes/dead_pine.obj"
const BOULDER_PATH: String = "res://assets_cc0/meshes/boulder_granite.obj"
const PERCH_POST_PATH: String = "res://assets_cc0/meshes/raven_perch_post.obj"
const RUIN_WALL_PATH: String = "res://assets_cc0/meshes/ruin_wall_broken.obj"
const RUIN_PILLAR_PATH: String = "res://assets_cc0/meshes/ruin_pillar_broken.obj"
const RUIN_ARCH_PATH: String = "res://assets_cc0/meshes/ruin_arch_collapsed.obj"
const ROCK_CLUSTER_PATH: String = "res://assets_cc0/meshes/rock_cluster.obj"
const BURNT_COTTAGE_PATH: String = "res://assets_cc0/meshes/ruined_cottage_burnt.obj"
const BARROW_MOUND_PATH: String = "res://assets_cc0/meshes/awakening_barrow_mound.obj"
const FALLEN_BRIDGE_PIER_PATH: String = "res://assets_cc0/meshes/fallen_bridge_pier.obj"


static func build_region_geometry(region: RegionRoot) -> Node3D:
	var existing: Node3D = region.get_node_or_null("GeneratedGeometry") as Node3D
	if existing != null:
		return existing

	var root: Node3D = Node3D.new()
	root.name = "GeneratedGeometry"
	region.add_child(root)

	var path: Path3D = region.get_road_path()
	if path == null or path.curve == null or path.curve.get_baked_length() < 1.0:
		return root

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 1000 + region.region_index * 97

	_build_road_and_banks(region, path.curve, root)
	_build_perch_posts(region, root)
	_build_biome_dressing(region, path.curve, root, rng)
	return root


static func _sample_frame(curve: Curve3D, dist: float, total_len: float) -> Dictionary:
	var p: Vector3 = curve.sample_baked(clampf(dist, 0.0, total_len), true)
	var p_fwd: Vector3 = curve.sample_baked(clampf(dist + 1.5, 0.0, total_len), true)
	var p_back: Vector3 = curve.sample_baked(clampf(dist - 1.5, 0.0, total_len), true)
	var tangent: Vector3 = (p_fwd - p_back)
	tangent.y = 0.0
	if tangent.length_squared() < 0.0001:
		tangent = Vector3.FORWARD
	tangent = tangent.normalized()
	var right: Vector3 = tangent.cross(Vector3.UP).normalized()
	return {"pos": p, "fwd": tangent, "right": right}


# Smoothly tapers banks down to mire water level approaching/leaving Region 5 (causeway),
# and ramps Region 6's cliff dropoff back to standard rolling valley height before Region 7.
# Returns Vector2(shore_scale, ridge_weight).
static func _compute_region_terrain_weights(biome_type: String, dist: float, total_len: float) -> Vector2:
	var shore_scale: float = 1.0
	var ridge_weight: float = 0.0
	match biome_type:
		"hamlet":
			# Taper valley banks smoothly down to mire shoreline over last 140m (R4 -> R5)
			shore_scale = 1.0 - smoothstep(maxf(0.0, total_len - 140.0), total_len, dist)
		"causeway":
			shore_scale = 0.0
		"ridge":
			# Rise smoothly out of mire shoreline over first 140m (R5 -> R6)
			shore_scale = smoothstep(0.0, minf(140.0, total_len * 0.4), dist)
			# Blend right-side cliff in after entry and smoothly back to 0.0 before R7 seam!
			var enter_r: float = smoothstep(minf(60.0, total_len * 0.2), minf(220.0, total_len * 0.45), dist)
			var exit_r: float = 1.0 - smoothstep(maxf(0.0, total_len - 180.0), total_len, dist)
			ridge_weight = minf(enter_r, exit_r)
	return Vector2(shore_scale, ridge_weight)


# Continuous deterministic world-space rolling valley height function.
static func _world_bank_height(
	world_x: float,
	world_z: float,
	lat_dist: float,
	side: float,
	ridge_weight: float = 0.0,
	shore_scale: float = 1.0
) -> float:
	var t: float = clampf((lat_dist - 2.5) / 59.5, 0.0, 1.0)
	var macro_wave: float = (
		sin(world_z * 0.017 + side * 0.9) * 2.4
		+ cos(world_x * 0.024 - world_z * 0.011) * 1.8
		+ sin(world_z * 0.043 + world_x * 0.031) * 0.75
	)
	var verge_blend: float = smoothstep(2.5, 11.5, lat_dist)
	var valley_h: float = maxf(pow(t, 1.32) * 12.5 + macro_wave * verge_blend, -0.35)

	var ridge_h: float = valley_h
	if side > 0.0:
		ridge_h = -pow(t, 1.4) * 14.0 + 0.6 * sin(world_z * 0.032 + world_x * 0.021)
	else:
		ridge_h = maxf(pow(t, 1.32) * (12.5 * 1.65) + macro_wave * verge_blend, -0.35)

	var blended: float = lerpf(valley_h, ridge_h, clampf(ridge_weight, 0.0, 1.0))
	# Taper smoothly down toward mire water level (-0.65m) when shore_scale -> 0
	return lerpf(-0.65 * verge_blend, blended, clampf(shore_scale, 0.0, 1.0))


static func _build_road_and_banks(region: RegionRoot, curve: Curve3D, root: Node3D) -> void:
	var total_len: float = curve.get_baked_length()
	var sample_count: int = maxi(int(ceil(total_len / SAMPLE_STEP_M)), 2)

	var road_st: SurfaceTool = SurfaceTool.new()
	road_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bank_st: SurfaceTool = SurfaceTool.new()
	bank_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var is_causeway: bool = region.biome_type == "causeway"
	var is_ridge: bool = region.biome_type == "ridge"
	var world_origin: Vector3 = region.transform.origin

	var prev_road_l: Vector3 = Vector3.ZERO
	var prev_road_r: Vector3 = Vector3.ZERO
	var prev_left_ring: Array[Vector3] = []
	var prev_right_ring: Array[Vector3] = []
	var prev_v: float = 0.0

	for i in range(sample_count + 1):
		var d: float = total_len * (float(i) / float(sample_count))
		var fr: Dictionary = _sample_frame(curve, d, total_len)
		var pos: Vector3 = fr["pos"]
		var fwd: Vector3 = fr["fwd"]
		var right: Vector3 = fr["right"]
		if i == 0:
			pos -= fwd * 2.0
		elif i == sample_count:
			pos += fwd * 2.0
		var v_coord: float = d * 0.25

		var road_l: Vector3 = pos - right * ROAD_HALF_WIDTH
		var road_r: Vector3 = pos + right * ROAD_HALF_WIDTH

		var weights: Vector2 = _compute_region_terrain_weights(region.biome_type, d, total_len)
		var shore_scale: float = weights.x
		var ridge_w: float = weights.y

		var left_ring: Array[Vector3] = []
		var right_ring: Array[Vector3] = []
		if not is_causeway:
			for lat in LATERAL_OFFSETS:
				var lp: Vector3 = pos - right * lat
				var h_l: float = _world_bank_height(world_origin.x + lp.x, world_origin.z + lp.z, lat, -1.0, ridge_w, shore_scale)
				if lat <= 2.6:
					h_l = -0.02
				left_ring.append(Vector3(lp.x, pos.y + h_l, lp.z))

				var rp: Vector3 = pos + right * lat
				var h_r: float = _world_bank_height(world_origin.x + rp.x, world_origin.z + rp.z, lat, 1.0, ridge_w, shore_scale)
				if lat <= 2.6:
					h_r = -0.02
				right_ring.append(Vector3(rp.x, pos.y + h_r, rp.z))

		if i > 0:
			_add_quad(
				road_st,
				prev_road_l,
				prev_road_r,
				road_r,
				road_l,
				Vector2(0.0, prev_v),
				Vector2(1.0, prev_v),
				Vector2(1.0, v_coord),
				Vector2(0.0, v_coord)
			)
			if not is_causeway:
				for k in range(LATERAL_OFFSETS.size() - 1):
					var u0: float = LATERAL_OFFSETS[k] * 0.14
					var u1: float = LATERAL_OFFSETS[k + 1] * 0.14
					_add_quad(
						bank_st,
						prev_left_ring[k + 1],
						prev_left_ring[k],
						left_ring[k],
						left_ring[k + 1],
						Vector2(u1, prev_v),
						Vector2(u0, prev_v),
						Vector2(u0, v_coord),
						Vector2(u1, v_coord)
					)
					_add_quad(
						bank_st,
						prev_right_ring[k],
						prev_right_ring[k + 1],
						right_ring[k + 1],
						right_ring[k],
						Vector2(u0, prev_v),
						Vector2(u1, prev_v),
						Vector2(u1, v_coord),
						Vector2(u0, v_coord)
					)

		prev_road_l = road_l
		prev_road_r = road_r
		prev_left_ring = left_ring
		prev_right_ring = right_ring
		prev_v = v_coord

	road_st.generate_normals()
	var road_mesh: ArrayMesh = road_st.commit()
	var road_mi: MeshInstance3D = MeshInstance3D.new()
	road_mi.name = "RoadMesh"
	road_mi.mesh = road_mesh
	road_mi.material_override = PbrMaterialLibrary.get_road_material(region.road_material_kind)
	root.add_child(road_mi)

	var road_body: StaticBody3D = StaticBody3D.new()
	road_body.name = "RoadCollider"
	road_body.collision_layer = 1
	road_body.set_meta("surface_type", region.road_surface_type)
	var road_shape: CollisionShape3D = CollisionShape3D.new()
	road_shape.name = "CollisionShape3D"
	var road_trimesh: ConcavePolygonShape3D = road_mesh.create_trimesh_shape()
	road_trimesh.backface_collision = true
	road_shape.shape = road_trimesh
	road_body.add_child(road_shape)
	root.add_child(road_body)

	if not is_causeway:
		bank_st.generate_normals()
		var bank_mesh: ArrayMesh = bank_st.commit()
		var bank_mi: MeshInstance3D = MeshInstance3D.new()
		bank_mi.name = "ValleyBanks"
		bank_mi.mesh = bank_mesh
		bank_mi.material_override = PbrMaterialLibrary.get_surface_material("granite" if is_ridge else "earth_bank")
		root.add_child(bank_mi)

		var bank_body: StaticBody3D = StaticBody3D.new()
		bank_body.name = "BankCollider"
		bank_body.collision_layer = 1
		bank_body.set_meta("surface_type", "stone" if is_ridge else "earth")
		var bank_shape: CollisionShape3D = CollisionShape3D.new()
		bank_shape.name = "CollisionShape3D"
		var bank_trimesh: ConcavePolygonShape3D = bank_mesh.create_trimesh_shape()
		bank_trimesh.backface_collision = true
		bank_shape.shape = bank_trimesh
		bank_body.add_child(bank_shape)
		root.add_child(bank_body)


static func _add_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	ua: Vector2,
	ub: Vector2,
	uc: Vector2,
	ud: Vector2
) -> void:
	# Godot 4 uses CW front-face winding: (a, d, c) and (a, c, b) face +Y (upward)
	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(ud)
	st.add_vertex(d)
	st.set_uv(uc)
	st.add_vertex(c)

	st.set_uv(ua)
	st.add_vertex(a)
	st.set_uv(uc)
	st.add_vertex(c)
	st.set_uv(ub)
	st.add_vertex(b)


static func _build_perch_posts(region: RegionRoot, root: Node3D) -> void:
	var perches: Node = region.get_node_or_null("Perches")
	if perches == null:
		return
	var post_mesh: Mesh = _load_mesh_or_fallback(PERCH_POST_PATH, _make_box_mesh(Vector3(0.18, 2.6, 0.18)))
	var wood_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("timber_planks")
	var post_body: StaticBody3D = StaticBody3D.new()
	post_body.name = "PerchPost_Colliders"
	post_body.collision_layer = 1
	post_body.collision_mask = 0
	var post_shape: CylinderShape3D = CylinderShape3D.new()
	post_shape.radius = 0.16
	post_shape.height = 2.4

	for child in perches.get_children():
		if child is Marker3D:
			var m: Marker3D = child as Marker3D
			var post_pos: Vector3 = Vector3(m.position.x, m.position.y - 2.05, m.position.z)
			var post: MeshInstance3D = MeshInstance3D.new()
			post.name = "PerchPost_%s" % m.name
			post.mesh = post_mesh
			post.material_override = wood_mat
			post.position = post_pos
			post.rotation.y = float(m.get_index()) * 1.15
			root.add_child(post)

			var cs: CollisionShape3D = CollisionShape3D.new()
			cs.shape = post_shape
			cs.position = post_pos + Vector3(0.0, 1.0, 0.0)
			post_body.add_child(cs)
	root.add_child(post_body)


static func _load_mesh_or_fallback(path: String, fallback: Mesh) -> Mesh:
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Mesh:
			return res as Mesh
	return fallback


static func _build_biome_dressing(region: RegionRoot, curve: Curve3D, root: Node3D, rng: RandomNumberGenerator) -> void:
	var total_len: float = curve.get_baked_length()
	var rock_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("granite")
	var earth_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("earth_bank")
	var bark_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("pine_bark")
	var wood_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("timber_planks")
	var charred_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("charred_wood")
	var roof_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("roof_slate")

	var boulder_mesh: Mesh = _load_mesh_or_fallback(BOULDER_PATH, _make_box_mesh(Vector3(1.2, 0.9, 1.1)))
	var rock_cluster_mesh: Mesh = _load_mesh_or_fallback(ROCK_CLUSTER_PATH, boulder_mesh)
	var pine_mesh: Mesh = _load_mesh_or_fallback(DEAD_PINE_PATH, _make_trunk_mesh(11.0, 0.24))
	var ruin_wall_mesh: Mesh = _load_mesh_or_fallback(RUIN_WALL_PATH, _make_box_mesh(Vector3(4.2, 2.0, 0.7)))
	var ruin_pillar_mesh: Mesh = _load_mesh_or_fallback(RUIN_PILLAR_PATH, _make_box_mesh(Vector3(0.9, 3.2, 0.9)))
	var ruin_arch_mesh: Mesh = _load_mesh_or_fallback(RUIN_ARCH_PATH, _make_box_mesh(Vector3(3.8, 3.0, 1.0)))

	# Shared collider shapes & per-pass quantized Shape3D bucket cache
	var shape_cache: Dictionary = {}
	var boulder_col: SphereShape3D = SphereShape3D.new()
	boulder_col.radius = 0.72
	var cluster_col: CylinderShape3D = CylinderShape3D.new()
	cluster_col.radius = 1.35
	cluster_col.height = 1.6
	var trunk_col: CylinderShape3D = CylinderShape3D.new()
	trunk_col.radius = 0.34
	trunk_col.height = 4.5
	var wall_col: BoxShape3D = BoxShape3D.new()
	wall_col.size = Vector3(4.4, 2.4, 0.75)
	var pillar_col: BoxShape3D = BoxShape3D.new()
	pillar_col.size = Vector3(0.95, 3.2, 0.90)
	var arch_col: BoxShape3D = BoxShape3D.new()
	arch_col.size = Vector3(3.6, 3.2, 0.95)
	var post_col: BoxShape3D = BoxShape3D.new()
	post_col.size = Vector3(0.24, 1.9, 0.24)

	# Organic faceted granite boulders along the road shoulders
	_scatter_multimesh(root, "ShoulderBoulders", curve, total_len, 115, 3.8, 19.0, rng, boulder_mesh, rock_mat, Vector3(0.55, 0.5, 0.55), Vector3(1.9, 1.6, 1.9), region, 4.0, boulder_col, Vector3(0, 0.35, 0), true, shape_cache)

	if region.biome_type != "causeway":
		# Low half-buried weathered granite verge stones delineating the road edge (non-blocking ankle detail)
		_scatter_multimesh(root, "RoadsideVergeStones", curve, total_len, 75, 2.75, 3.6, rng, boulder_mesh, rock_mat, Vector3(0.45, 0.20, 0.45), Vector3(0.95, 0.42, 0.95), region, 2.95, null, Vector3.ZERO, false, shape_cache)
		# Dense multi-boulder granite glacial outcrops across off-path hillsides
		_scatter_multimesh(root, "HillsideRockOutcrops", curve, total_len, 135, 11.0, 54.0, rng, rock_cluster_mesh, rock_mat, Vector3(0.75, 0.72, 0.75), Vector3(2.1, 1.95, 2.1), region, 7.5, cluster_col, Vector3(0, 0.65, 0), true, shape_cache)

		var wall_count: int = 24
		var pillar_count: int = 18
		var arch_count: int = 7
		match region.biome_type:
			"barrow":
				wall_count = 20; pillar_count = 16; arch_count = 6
			"pines":
				wall_count = 22; pillar_count = 14; arch_count = 5
			"stones":
				wall_count = 34; pillar_count = 24; arch_count = 10
			"hamlet":
				wall_count = 28; pillar_count = 18; arch_count = 8
			"ridge":
				wall_count = 26; pillar_count = 20; arch_count = 7
			"threshold":
				wall_count = 18; pillar_count = 14; arch_count = 5
		_scatter_multimesh(root, "OffPathRuinWalls", curve, total_len, wall_count, 10.0, 44.0, rng, ruin_wall_mesh, rock_mat, Vector3(0.85, 0.85, 0.85), Vector3(1.35, 1.25, 1.25), region, 7.5, wall_col, Vector3(0, 0.95, 0), true, shape_cache)
		_scatter_multimesh(root, "OffPathRuinPillars", curve, total_len, pillar_count, 10.5, 46.0, rng, ruin_pillar_mesh, rock_mat, Vector3(0.85, 0.8, 0.85), Vector3(1.3, 1.35, 1.3), region, 6.5, pillar_col, Vector3(0, 1.3, 0), true, shape_cache)
		_scatter_multimesh(root, "OffPathRuinArches", curve, total_len, arch_count, 12.0, 42.0, rng, ruin_arch_mesh, rock_mat, Vector3(0.9, 0.9, 0.9), Vector3(1.25, 1.22, 1.22), region, 8.5, arch_col, Vector3(0, 1.3, 0), true, shape_cache)

	match region.biome_type:
		"barrow":
			var entry_fr: Dictionary = _sample_frame(curve, 0.0, total_len)
			_build_endcap_terrain(root, entry_fr["pos"], -(entry_fr["fwd"] as Vector3), entry_fr["right"], region.transform.origin, earth_mat, 155.0, "StartBackTerrain")
			_build_awakening_barrow_site(root, entry_fr["pos"], entry_fr["fwd"], entry_fr["right"], rock_mat, bark_mat, ruin_pillar_mesh, rock_cluster_mesh, pine_mesh)
			var start_fr: Dictionary = _sample_frame(curve, 14.0, total_len)
			_add_stone_lintel(root, start_fr["pos"], start_fr["fwd"], rock_mat)
			_scatter_multimesh(root, "DistantBarrowPines", curve, total_len, 38, 12.0, 32.0, rng, pine_mesh, bark_mat, Vector3(0.8, 0.75, 0.8), Vector3(1.3, 1.4, 1.3), region, 6.0, trunk_col, Vector3(0, 2.0, 0), false, shape_cache)
		"pines":
			_scatter_multimesh(root, "DeadPines", curve, total_len, 190, 4.8, 28.0, rng, pine_mesh, bark_mat, Vector3(0.75, 0.72, 0.75), Vector3(1.45, 1.55, 1.45), region, 4.5, trunk_col, Vector3(0, 2.0, 0), false, shape_cache)
			_scatter_multimesh(root, "Waymarkers", curve, total_len, 18, 3.4, 3.9, rng, _make_box_mesh(Vector3(0.18, 1.9, 0.18)), wood_mat, Vector3(1, 1, 1), Vector3(1, 1.25, 1), region, 3.3, post_col, Vector3(0, 0.9, 0), false, shape_cache)
			_add_puddles(root, curve, total_len, 6, rng)
		"stones":
			_scatter_multimesh(root, "StandingMonoliths", curve, total_len, 58, 6.2, 22.0, rng, ruin_pillar_mesh, rock_mat, Vector3(0.9, 1.25, 0.9), Vector3(1.5, 2.1, 1.4), region, 6.0, pillar_col, Vector3(0, 1.5, 0), true, shape_cache)
			_add_stone_circle(root, curve, total_len * 0.65, rock_mat, ruin_pillar_mesh, pillar_col, shape_cache)
		"hamlet":
			_build_hamlet_cottages(root, curve, total_len, rng, charred_mat, region)
			_add_puddles(root, curve, total_len, 4, rng)
		"causeway":
			_build_mire_water_and_silhouettes(root, curve, total_len, rng, wood_mat, region, shape_cache)
		"ridge":
			_scatter_multimesh(root, "RidgeSpires", curve, total_len, 64, 6.5, 22.0, rng, rock_cluster_mesh, rock_mat, Vector3(1.1, 1.3, 1.1), Vector3(2.2, 2.5, 2.2), region, 6.5, cluster_col, Vector3(0, 0.85, 0), true, shape_cache)
			_build_fallen_bridge(root, curve, total_len * 0.45, region, rock_mat, ruin_wall_mesh, rock_cluster_mesh, boulder_mesh, shape_cache)
		"threshold":
			var end_fr: Dictionary = _sample_frame(curve, total_len - 2.0, total_len)
			_build_threshold_cottage(root, end_fr["pos"], end_fr["fwd"], wood_mat, roof_mat, rock_mat)
			_build_endcap_terrain(root, end_fr["pos"], end_fr["fwd"], end_fr["right"], region.transform.origin, earth_mat, 155.0, "EndBackTerrain")
			_build_threshold_backdrop_forest(root, end_fr["pos"], end_fr["fwd"], end_fr["right"], rock_mat, bark_mat, rock_cluster_mesh, pine_mesh)
			_scatter_multimesh(root, "ThresholdPines", curve, total_len, 45, 7.5, 24.0, rng, pine_mesh, bark_mat, Vector3(0.8, 0.78, 0.8), Vector3(1.35, 1.45, 1.35), region, 6.0, trunk_col, Vector3(0, 2.0, 0), false, shape_cache)


static func _make_scaled_shape(template: Shape3D, sx: float, sy: float, sz: float, shape_cache: Dictionary = {}) -> Shape3D:
	# Always keep CollisionShape3D transform orthonormal (unit scale) so Godot 4 physics
	# never generates invalid penetration normals from non-uniformly scaled spheres/cylinders.
	# Quantize scale factors to 0.1 buckets and cache Shape3D instances per pass.
	var tpl_id: int = template.get_instance_id()
	if template is SphereShape3D:
		var q_r: int = maxi(1, int(round(clampf(minf(sx, sz), 0.65, 1.8) * 10.0)))
		var key: String = "%d:s:%d" % [tpl_id, q_r]
		if shape_cache.has(key):
			return shape_cache[key] as Shape3D
		var sp: SphereShape3D = SphereShape3D.new()
		sp.radius = (template as SphereShape3D).radius * (float(q_r) * 0.1)
		shape_cache[key] = sp
		return sp
	if template is CylinderShape3D:
		var q_r: int = maxi(1, int(round(clampf(minf(sx, sz), 0.65, 1.8) * 10.0)))
		var q_h: int = maxi(1, int(round(clampf(sy, 0.7, 2.0) * 10.0)))
		var key: String = "%d:c:%d:%d" % [tpl_id, q_r, q_h]
		if shape_cache.has(key):
			return shape_cache[key] as Shape3D
		var cy: CylinderShape3D = CylinderShape3D.new()
		cy.radius = (template as CylinderShape3D).radius * (float(q_r) * 0.1)
		cy.height = (template as CylinderShape3D).height * (float(q_h) * 0.1)
		shape_cache[key] = cy
		return cy
	if template is BoxShape3D:
		var q_x: int = maxi(1, int(round(clampf(sx, 0.3, 3.0) * 10.0)))
		var q_y: int = maxi(1, int(round(clampf(sy, 0.3, 3.0) * 10.0)))
		var q_z: int = maxi(1, int(round(clampf(sz, 0.3, 3.0) * 10.0)))
		var key: String = "%d:b:%d:%d:%d" % [tpl_id, q_x, q_y, q_z]
		if shape_cache.has(key):
			return shape_cache[key] as Shape3D
		var bx: BoxShape3D = BoxShape3D.new()
		var base_sz: Vector3 = (template as BoxShape3D).size
		bx.size = Vector3(base_sz.x * (float(q_x) * 0.1), base_sz.y * (float(q_y) * 0.1), base_sz.z * (float(q_z) * 0.1))
		shape_cache[key] = bx
		return bx
	return template


static func _compute_chunk_custom_aabb(transforms: Array[Transform3D], mesh: Mesh) -> AABB:
	var pad_xz: float = 4.0
	var pad_y_min: float = -2.0
	var pad_y_max: float = 6.0
	if mesh != null:
		var ma: AABB = mesh.get_aabb()
		if ma.size != Vector3.ZERO:
			var max_lat: float = maxf(absf(ma.position.x), absf(ma.end.x))
			max_lat = maxf(max_lat, maxf(absf(ma.position.z), absf(ma.end.z)))
			pad_xz = clampf(max_lat * 1.4, 3.0, 12.0)
			pad_y_min = clampf(ma.position.y * 1.5 - 1.0, -6.0, 0.0)
			pad_y_max = clampf(ma.end.y * 1.6 + 1.0, 3.0, 22.0)
	var first_o: Vector3 = transforms[0].origin
	var min_v: Vector3 = first_o
	var max_v: Vector3 = first_o
	for xf in transforms:
		var o: Vector3 = xf.origin
		min_v.x = minf(min_v.x, o.x)
		min_v.y = minf(min_v.y, o.y)
		min_v.z = minf(min_v.z, o.z)
		max_v.x = maxf(max_v.x, o.x)
		max_v.y = maxf(max_v.y, o.y)
		max_v.z = maxf(max_v.z, o.z)
	min_v += Vector3(-pad_xz, pad_y_min, -pad_xz)
	max_v += Vector3(pad_xz, pad_y_max, pad_xz)
	return AABB(min_v, max_v - min_v)


static func _scatter_multimesh(
	root: Node3D,
	node_name: String,
	curve: Curve3D,
	total_len: float,
	count: int,
	min_off: float,
	max_off: float,
	rng: RandomNumberGenerator,
	mesh: Mesh,
	mat: Material,
	min_scale: Vector3,
	max_scale: Vector3,
	region: RegionRoot,
	min_road_clearance: float = 4.2,
	collider_shape: Shape3D = null,
	collider_local_offset: Vector3 = Vector3.ZERO,
	scale_collider: bool = false,
	shape_cache: Dictionary = {}
) -> void:
	var is_causeway: bool = region.biome_type == "causeway"
	var world_origin: Vector3 = region.transform.origin

	var chunk_buckets: Dictionary = {}
	var col_body: StaticBody3D = null
	if collider_shape != null:
		col_body = StaticBody3D.new()
		col_body.name = "%s_Colliders" % node_name
		col_body.collision_layer = 1
		col_body.collision_mask = 0

	for _i in range(count):
		var d: float = 0.0
		var off: float = 0.0
		var side: float = 1.0
		var p: Vector3 = Vector3.ZERO
		var placed: bool = false
		for _attempt in range(12):
			d = rng.randf_range(10.0, maxf(total_len - 10.0, 11.0))
			var fr: Dictionary = _sample_frame(curve, d, total_len)
			side = -1.0 if rng.randf() < 0.5 else 1.0
			off = rng.randf_range(min_off, max_off)
			p = (fr["pos"] as Vector3) + (fr["right"] as Vector3) * (side * off)
			var nearest: Vector3 = curve.get_closest_point(p)
			var horiz_d: float = Vector2(p.x - nearest.x, p.z - nearest.z).length()
			if horiz_d >= min_road_clearance:
				placed = true
				break
		if not placed:
			var nearest_fb: Vector3 = curve.get_closest_point(p)
			var delta_xz: Vector2 = Vector2(p.x - nearest_fb.x, p.z - nearest_fb.z)
			var push_dir: Vector2 = delta_xz.normalized() if delta_xz.length_squared() > 0.001 else Vector2(1.0, 0.0)
			p.x = nearest_fb.x + push_dir.x * (min_road_clearance + 1.0)
			p.z = nearest_fb.z + push_dir.y * (min_road_clearance + 1.0)
			off = maxf(off, min_road_clearance + 1.0)

		var sx: float = rng.randf_range(min_scale.x, max_scale.x)
		var sy: float = rng.randf_range(min_scale.y, max_scale.y)
		var sz: float = rng.randf_range(min_scale.z, max_scale.z)
		var yaw: float = rng.randf_range(0.0, TAU)
		var basis: Basis = Basis().rotated(Vector3.UP, yaw).rotated(Vector3.RIGHT, rng.randf_range(-0.06, 0.06)).scaled(Vector3(sx, sy, sz))
		var ground_y: float = p.y
		if not is_causeway:
			var weights: Vector2 = _compute_region_terrain_weights(region.biome_type, d, total_len)
			var sink_offset: float = 0.30 if off >= 10.0 else 0.15
			ground_y += _world_bank_height(world_origin.x + p.x, world_origin.z + p.z, off, side, weights.y, weights.x) - sink_offset
		var xf: Transform3D = Transform3D(basis, Vector3(p.x, ground_y, p.z))

		var chunk_idx: int = int(floor(d / CHUNK_LENGTH_M))
		if not chunk_buckets.has(chunk_idx):
			var empty_list: Array[Transform3D] = []
			chunk_buckets[chunk_idx] = empty_list
		(chunk_buckets[chunk_idx] as Array[Transform3D]).append(xf)

		if col_body != null:
			var cs: CollisionShape3D = CollisionShape3D.new()
			cs.shape = _make_scaled_shape(collider_shape, sx, sy, sz, shape_cache) if scale_collider else collider_shape
			var rot_b: Basis = Basis().rotated(Vector3.UP, yaw)
			var y_off: float = collider_local_offset.y * (sy if scale_collider else 1.0)
			cs.transform = Transform3D(rot_b, Vector3(p.x, ground_y + y_off, p.z))
			col_body.add_child(cs)

	var sorted_keys: Array = chunk_buckets.keys()
	sorted_keys.sort()
	var single_chunk: bool = sorted_keys.size() == 1
	for k in sorted_keys:
		var chunk_idx: int = int(k)
		var xf_list: Array[Transform3D] = chunk_buckets[k]
		if xf_list.is_empty():
			continue
		var mm: MultiMesh = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = xf_list.size()
		for j in range(xf_list.size()):
			mm.set_instance_transform(j, xf_list[j])
		var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
		mmi.name = node_name if single_chunk else ("%s_Chunk_%d" % [node_name, chunk_idx])
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.custom_aabb = _compute_chunk_custom_aabb(xf_list, mesh)
		mmi.visibility_range_end = SCATTER_VIS_RANGE_END
		mmi.visibility_range_end_margin = SCATTER_VIS_RANGE_MARGIN
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(mmi)

	if col_body != null:
		root.add_child(col_body)


static func _make_trunk_mesh(height: float, radius: float) -> Mesh:
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = radius * 0.25
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 7
	return cm


static func _make_box_mesh(size: Vector3) -> Mesh:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	return bm


static func _add_stone_lintel(root: Node3D, pos: Vector3, fwd: Vector3, mat: Material) -> void:
	var arch: Node3D = Node3D.new()
	arch.name = "StoneLintel"
	arch.position = pos
	arch.rotation.y = atan2(-fwd.x, -fwd.z)
	var col_body: StaticBody3D = StaticBody3D.new()
	col_body.name = "SolidCollider"
	col_body.collision_layer = 1
	col_body.collision_mask = 0
	var p_shape: BoxShape3D = BoxShape3D.new()
	p_shape.size = Vector3(1.1, 5.2, 1.1)
	for sx in [-3.1, 3.1]:
		var pillar: MeshInstance3D = MeshInstance3D.new()
		pillar.mesh = _make_box_mesh(Vector3(1.1, 5.2, 1.1))
		pillar.position = Vector3(sx, 2.5, 0.0)
		pillar.material_override = mat
		arch.add_child(pillar)
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = p_shape
		cs.position = Vector3(sx, 2.5, 0.0)
		col_body.add_child(cs)
	var cap: MeshInstance3D = MeshInstance3D.new()
	cap.mesh = _make_box_mesh(Vector3(7.6, 1.0, 1.3))
	cap.position = Vector3(0.0, 5.3, 0.0)
	cap.material_override = mat
	arch.add_child(cap)
	arch.add_child(col_body)
	root.add_child(arch)


static func _add_stone_circle(root: Node3D, curve: Curve3D, dist: float, mat: Material, pillar_mesh: Mesh, pillar_col: Shape3D, shape_cache: Dictionary = {}) -> void:
	var fr: Dictionary = _sample_frame(curve, dist, curve.get_baked_length())
	var center: Vector3 = fr["pos"]
	var circle: Node3D = Node3D.new()
	circle.name = "StandingStoneCircle"
	circle.position = center
	var col_body: StaticBody3D = StaticBody3D.new()
	col_body.name = "SolidCollider"
	col_body.collision_layer = 1
	col_body.collision_mask = 0
	for i in range(9):
		var a: float = (float(i) / 9.0) * TAU
		var local_p: Vector3 = Vector3(cos(a) * 11.5, 0.0, sin(a) * 11.5)
		var world_cand: Vector3 = center + local_p
		var nearest: Vector3 = curve.get_closest_point(world_cand)
		if Vector2(world_cand.x - nearest.x, world_cand.z - nearest.z).length() < 6.0:
			continue
		var s: MeshInstance3D = MeshInstance3D.new()
		s.mesh = pillar_mesh
		var sy: float = 1.45 + float(i % 3) * 0.35
		s.position = local_p
		s.scale = Vector3(1.25, sy, 1.25)
		s.rotation.y = -a
		s.material_override = mat
		circle.add_child(s)

		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = _make_scaled_shape(pillar_col, 1.25, sy, 1.25, shape_cache)
		cs.position = local_p + Vector3(0.0, 1.5 * sy, 0.0)
		cs.rotation.y = -a
		col_body.add_child(cs)
	circle.add_child(col_body)
	root.add_child(circle)


static func _build_fallen_bridge(
	root: Node3D,
	curve: Curve3D,
	dist: float,
	region: RegionRoot,
	rock_mat: Material,
	wall_mesh: Mesh,
	cluster_mesh: Mesh,
	boulder_mesh: Mesh,
	shape_cache: Dictionary = {}
) -> void:
	var total_len: float = curve.get_baked_length()
	var fr: Dictionary = _sample_frame(curve, dist, total_len)
	var center: Vector3 = fr["pos"]
	var fwd: Vector3 = fr["fwd"]
	var right: Vector3 = fr["right"]
	var world_origin: Vector3 = region.transform.origin
	var weights: Vector2 = _compute_region_terrain_weights(region.biome_type, dist, total_len)

	var bridge: Node3D = Node3D.new()
	bridge.name = "FallenBridge"
	bridge.position = center
	var yaw: float = atan2(-fwd.x, -fwd.z)
	bridge.rotation.y = yaw

	var col_body: StaticBody3D = StaticBody3D.new()
	col_body.name = "SolidCollider"
	col_body.collision_layer = 1
	col_body.collision_mask = 0

	var pier_mesh: Mesh = _load_mesh_or_fallback(FALLEN_BRIDGE_PIER_PATH, _make_box_mesh(Vector3(3.4, 5.2, 4.6)))
	var pier_col: BoxShape3D = BoxShape3D.new()
	pier_col.size = Vector3(3.4, 5.2, 4.6)
	var slab_col: BoxShape3D = BoxShape3D.new()
	slab_col.size = Vector3(3.2, 0.95, 2.2)
	var wing_col: BoxShape3D = BoxShape3D.new()
	wing_col.size = Vector3(4.2, 2.1, 0.75)

	# Helper closure via local variables: convert local offset to region-space for road/terrain checks
	var basis_inv: Basis = Basis().rotated(Vector3.UP, yaw)

	# Twin primary weathered stone abutments flanking the road (inner faces >= 5.5m from centerline)
	for side_val in [-1.0, 1.0]:
		var lat: float = 7.4
		var local_p: Vector3 = Vector3(lat * side_val, 0.0, 0.0)
		var world_p: Vector3 = center + right * (lat * side_val)
		var bank_y: float = _world_bank_height(world_origin.x + world_p.x, world_origin.z + world_p.z, lat, side_val, weights.y, weights.x)
		local_p.y = bank_y - 0.35

		var pier: MeshInstance3D = MeshInstance3D.new()
		pier.name = "BridgeAbutment_%s" % ("L" if side_val < 0.0 else "R")
		pier.mesh = pier_mesh
		pier.material_override = rock_mat
		pier.position = local_p
		# Rotate right pier so both fractured arch springers face INWARD toward the gap
		pier.rotation.y = 0.0 if side_val < 0.0 else PI
		bridge.add_child(pier)

		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = _make_scaled_shape(pier_col, 1.0, 1.0, 1.0, shape_cache)
		cs.position = local_p + Vector3(0.0, 2.4, 0.0)
		col_body.add_child(cs)

		# Wing parapet walls running along the approach beside each abutment
		for z_off in [-6.8, 6.8]:
			var w_local: Vector3 = Vector3(6.6 * side_val, 0.0, z_off)
			var w_reg: Vector3 = center + basis_inv * w_local
			var nearest_w: Vector3 = curve.get_closest_point(w_reg)
			if Vector2(w_reg.x - nearest_w.x, w_reg.z - nearest_w.z).length() < 4.8:
				continue
			w_local.y = _world_bank_height(world_origin.x + w_reg.x, world_origin.z + w_reg.z, 6.6, side_val, weights.y, weights.x) - 0.25
			var wing: MeshInstance3D = MeshInstance3D.new()
			wing.mesh = wall_mesh
			wing.material_override = rock_mat
			wing.position = w_local
			wing.rotation = Vector3(0.0, PI * 0.5 + (0.06 * side_val), 0.04 * side_val)
			wing.scale = Vector3(1.15, 1.05, 1.05)
			bridge.add_child(wing)

			var w_cs: CollisionShape3D = CollisionShape3D.new()
			w_cs.shape = _make_scaled_shape(wing_col, 1.15, 1.05, 1.05, shape_cache)
			w_cs.transform = Transform3D(Basis().rotated(Vector3.UP, PI * 0.5), w_local + Vector3(0.0, 0.95, 0.0))
			col_body.add_child(w_cs)

	# Secondary collapsed span piers further down both slopes + tumbled masonry slabs
	var slab_specs: Array = [
		[-12.8, 1.2, 0.24, -0.18, 1.1],
		[13.4, -1.8, -0.31, 0.14, 1.15],
		[-9.6, 5.2, 0.18, 0.26, 0.95],
		[9.8, -5.4, -0.22, -0.20, 0.9],
	]
	for idx_s in range(slab_specs.size()):
		var spec: Array = slab_specs[idx_s]
		var sx_off: float = float(spec[0])
		var sz_off: float = float(spec[1])
		var s_side: float = -1.0 if sx_off < 0.0 else 1.0
		var s_local: Vector3 = Vector3(sx_off, 0.0, sz_off)
		var s_reg: Vector3 = center + basis_inv * s_local
		var nearest_s: Vector3 = curve.get_closest_point(s_reg)
		if Vector2(s_reg.x - nearest_s.x, s_reg.z - nearest_s.z).length() < 4.8:
			continue
		var s_lat: float = absf(sx_off)
		s_local.y = _world_bank_height(world_origin.x + s_reg.x, world_origin.z + s_reg.z, s_lat, s_side, weights.y, weights.x) - 0.18

		var sc: float = float(spec[4])
		var slab: MeshInstance3D = MeshInstance3D.new()
		slab.mesh = _make_box_mesh(Vector3(3.2, 0.95, 2.2))
		slab.material_override = rock_mat
		slab.position = s_local + Vector3(0.0, 0.35 * sc, 0.0)
		slab.rotation = Vector3(float(spec[2]), float(idx_s) * 0.65, float(spec[3]))
		slab.scale = Vector3(sc, sc, sc)
		bridge.add_child(slab)

		var s_cs: CollisionShape3D = CollisionShape3D.new()
		s_cs.shape = _make_scaled_shape(slab_col, sc, sc, sc, shape_cache)
		s_cs.transform = Transform3D(Basis().rotated(Vector3.UP, float(idx_s) * 0.65), s_local + Vector3(0.0, 0.35 * sc, 0.0))
		col_body.add_child(s_cs)

	# Scattered rubble clusters around the abutments
	var rubble_specs: Array = [[-6.2, 4.4, 0.85], [6.4, -4.6, 0.9], [-10.5, -3.2, 1.35], [10.8, 3.6, 1.25]]
	for ri in range(rubble_specs.size()):
		var rs: Array = rubble_specs[ri]
		var rx_off: float = float(rs[0])
		var rz_off: float = float(rs[1])
		var r_side: float = -1.0 if rx_off < 0.0 else 1.0
		var r_local: Vector3 = Vector3(rx_off, 0.0, rz_off)
		var r_reg: Vector3 = center + basis_inv * r_local
		var nearest_r: Vector3 = curve.get_closest_point(r_reg)
		if Vector2(r_reg.x - nearest_r.x, r_reg.z - nearest_r.z).length() < 4.2:
			continue
		r_local.y = _world_bank_height(world_origin.x + r_reg.x, world_origin.z + r_reg.z, absf(rx_off), r_side, weights.y, weights.x) - 0.25
		var r_mi: MeshInstance3D = MeshInstance3D.new()
		r_mi.mesh = cluster_mesh if ri >= 2 else boulder_mesh
		r_mi.material_override = rock_mat
		r_mi.position = r_local
		var rsc: float = float(rs[2])
		r_mi.scale = Vector3(rsc, rsc * 0.85, rsc)
		r_mi.rotation.y = float(ri) * 1.3
		bridge.add_child(r_mi)

	bridge.add_child(col_body)
	root.add_child(bridge)


static func _add_puddles(root: Node3D, curve: Curve3D, total_len: float, count: int, rng: RandomNumberGenerator) -> void:
	var puddle_mat: ShaderMaterial = PbrMaterialLibrary.get_puddle_material()
	for i in range(count):
		var d: float = total_len * (float(i + 1) / float(count + 1))
		var fr: Dictionary = _sample_frame(curve, d, total_len)
		var puddle: MeshInstance3D = MeshInstance3D.new()
		puddle.name = "Puddle_%d" % i
		var qm: PlaneMesh = PlaneMesh.new()
		var pw: float = rng.randf_range(2.2, 3.8)
		var pl: float = rng.randf_range(2.4, 4.0)
		qm.size = Vector2(pw, pl)
		puddle.mesh = qm
		puddle.position = (fr["pos"] as Vector3) + Vector3(rng.randf_range(-0.65, 0.65), 0.015, 0.0)
		puddle.rotation.y = rng.randf_range(0.0, TAU)
		puddle.material_override = puddle_mat
		root.add_child(puddle)

		var p_area: Area3D = Area3D.new()
		p_area.name = "PuddleSurfaceSensor"
		p_area.set_meta("surface_type", "puddle")
		p_area.add_to_group("surface_puddle")
		p_area.collision_layer = 4
		p_area.collision_mask = 0
		p_area.monitoring = false
		p_area.monitorable = true
		var cs: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(pw * 0.72, 0.08, pl * 0.72)
		cs.shape = box
		p_area.add_child(cs)
		puddle.add_child(p_area)


static func _build_hamlet_cottages(root: Node3D, curve: Curve3D, total_len: float, rng: RandomNumberGenerator, charred_mat: Material, region: RegionRoot) -> void:
	var burnt_mesh: Mesh = _load_mesh_or_fallback(BURNT_COTTAGE_PATH, _make_box_mesh(Vector3(6.2, 3.2, 5.2)))
	var world_origin: Vector3 = region.transform.origin
	var count: int = 12
	for i in range(count):
		var d: float = 95.0 + float(i) * ((total_len - 190.0) / float(count))
		var fr: Dictionary = _sample_frame(curve, d, total_len)
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var off: float = rng.randf_range(8.2, 11.5)
		var pos: Vector3 = (fr["pos"] as Vector3) + (fr["right"] as Vector3) * (side * off)
		var nearest: Vector3 = curve.get_closest_point(pos)
		if Vector2(pos.x - nearest.x, pos.z - nearest.z).length() < 6.8:
			continue
		var weights: Vector2 = _compute_region_terrain_weights(region.biome_type, d, total_len)
		var ground_y: float = pos.y + _world_bank_height(world_origin.x + pos.x, world_origin.z + pos.z, off, side, weights.y, weights.x) - 0.15

		var cottage: Node3D = Node3D.new()
		cottage.name = "HamletCottage_%d" % i
		cottage.position = Vector3(pos.x, ground_y, pos.z)
		var look_dir: Vector3 = -(fr["right"] as Vector3) * side
		# Local +Z open doorway faces the road
		cottage.rotation.y = atan2(look_dir.x, look_dir.z)

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = burnt_mesh
		mi.material_override = charred_mat
		cottage.add_child(mi)

		var col_body: StaticBody3D = StaticBody3D.new()
		col_body.name = "SolidCollider"
		col_body.collision_layer = 1
		col_body.collision_mask = 0
		var cs: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(6.0, 3.2, 5.0)
		cs.shape = box
		cs.position = Vector3(0.0, 1.5, 0.0)
		col_body.add_child(cs)
		cottage.add_child(col_body)
		root.add_child(cottage)


static func _build_mire_water_and_silhouettes(root: Node3D, curve: Curve3D, total_len: float, rng: RandomNumberGenerator, wood_mat: Material, region: RegionRoot, shape_cache: Dictionary = {}) -> void:
	var mid_fr: Dictionary = _sample_frame(curve, total_len * 0.5, total_len)
	var water: MeshInstance3D = MeshInstance3D.new()
	water.name = "MireMirrorWater"
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(360.0, total_len + 380.0)
	water.mesh = pm
	water.position = Vector3(mid_fr["pos"].x, mid_fr["pos"].y - 0.55, mid_fr["pos"].z)
	water.material_override = PbrMaterialLibrary.get_water_material()
	root.add_child(water)

	# Invisible guardrails hugging wooden causeway planks so Traveler can never fall into the void
	var guard_st: SurfaceTool = SurfaceTool.new()
	guard_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = maxi(int(ceil(total_len / 6.0)), 2)
	var rail_h: float = 2.4
	var rail_off: float = 2.55
	var prev_l: Vector3 = Vector3.ZERO
	var prev_r: Vector3 = Vector3.ZERO
	for i in range(segs + 1):
		var d: float = total_len * (float(i) / float(segs))
		var fr: Dictionary = _sample_frame(curve, d, total_len)
		var pos: Vector3 = fr["pos"]
		var right: Vector3 = fr["right"]
		var lp: Vector3 = pos - right * rail_off
		var rp: Vector3 = pos + right * rail_off
		if i > 0:
			_add_quad(guard_st, prev_l, prev_l + Vector3.UP * rail_h, lp + Vector3.UP * rail_h, lp, Vector2.ZERO, Vector2.UP, Vector2.ONE, Vector2.RIGHT)
			_add_quad(guard_st, prev_r, rp, rp + Vector3.UP * rail_h, prev_r + Vector3.UP * rail_h, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.UP)
		prev_l = lp
		prev_r = rp
	var guard_mesh: ArrayMesh = guard_st.commit()
	var guard_body: StaticBody3D = StaticBody3D.new()
	guard_body.name = "CausewayGuardrails"
	guard_body.collision_layer = 1
	guard_body.collision_mask = 0
	var guard_cs: CollisionShape3D = CollisionShape3D.new()
	var guard_trimesh: ConcavePolygonShape3D = guard_mesh.create_trimesh_shape()
	guard_trimesh.backface_collision = true
	guard_cs.shape = guard_trimesh
	guard_body.add_child(guard_cs)
	root.add_child(guard_body)

	_scatter_multimesh(root, "CausewayPosts", curve, total_len, 140, 2.75, 2.95, rng, _make_box_mesh(Vector3(0.22, 1.5, 0.22)), wood_mat, Vector3(1, 0.8, 1), Vector3(1, 1.15, 1), region, 2.65, null, Vector3.ZERO, false, shape_cache)

	var ghost_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("ghost_silhouette")
	var ghost_mesh: Mesh = _load_mesh_or_fallback("res://assets_cc0/meshes/traveler_cloaked.obj", _make_trunk_mesh(1.9, 0.36))
	_scatter_multimesh(root, "SilentSilhouettes", curve, total_len, 14, 7.5, 18.0, rng, ghost_mesh, ghost_mat, Vector3(1.0, 1.0, 1.0), Vector3(1.12, 1.18, 1.12), region, 6.5, null, Vector3.ZERO, false, shape_cache)


static func _build_threshold_cottage(root: Node3D, pos: Vector3, fwd: Vector3, wood_mat: Material, roof_mat: Material, rock_mat: Material) -> void:
	var cottage: Node3D = _make_threshold_home_mesh(wood_mat, roof_mat, rock_mat)
	cottage.name = "ThresholdCottage"
	cottage.position = pos + fwd * 4.2
	# Local +Z front door faces TOWARD approaching traveler (-fwd direction)
	cottage.rotation.y = atan2(-fwd.x, -fwd.z)

	var col_body: StaticBody3D = StaticBody3D.new()
	col_body.name = "SolidCollider"
	col_body.collision_layer = 1
	col_body.collision_mask = 0
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(6.2, 3.4, 5.2)
	cs.shape = box
	cs.position = Vector3(0.0, 1.7, 0.0)
	col_body.add_child(cs)
	cottage.add_child(col_body)
	root.add_child(cottage)


static func _build_endcap_terrain(
	root: Node3D,
	anchor_pos: Vector3,
	back_dir: Vector3,
	right_dir: Vector3,
	world_origin: Vector3,
	mat: Material,
	length_m: float,
	node_name: String
) -> void:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lat_stops: Array[float] = [-62.0, -38.0, -22.0, -11.5, -5.2, -2.5, 0.0, 2.5, 5.2, 11.5, 22.0, 38.0, 62.0]
	var rows: int = 10
	var prev_ring: Array[Vector3] = []
	var prev_v: float = 0.0
	# Keep CW upward winding regardless of whether back_dir is +Z or -Z
	var flip_winding: bool = right_dir.cross(back_dir).y < 0.0
	for ri in range(rows + 1):
		var rt: float = float(ri) / float(rows)
		var d_back: float = rt * length_m
		var v_coord: float = d_back * 0.25
		# Gently raise far ridge up to +18m so zero horizon void shows behind start or ending cottage
		var ridge_rise: float = smoothstep(0.08, 1.0, rt) * 18.0
		var ring: Array[Vector3] = []
		for lat in lat_stops:
			var p: Vector3 = anchor_pos + back_dir * d_back + right_dir * lat
			var abs_lat: float = absf(lat)
			var side_f: float = -1.0 if lat < 0.0 else 1.0
			var bank_h: float = 0.0
			if abs_lat >= 2.5:
				bank_h = _world_bank_height(world_origin.x + p.x, world_origin.z + p.z, abs_lat, side_f, 0.0, 1.0)
			var wave: float = (sin((world_origin.x + p.x) * 0.04) + cos((world_origin.z + p.z) * 0.032)) * 1.1 * smoothstep(0.0, 0.25, rt)
			ring.append(Vector3(p.x, anchor_pos.y + bank_h + ridge_rise + wave - 0.04, p.z))
		if ri > 0:
			for k in range(lat_stops.size() - 1):
				var u0: float = lat_stops[k] * 0.14
				var u1: float = lat_stops[k + 1] * 0.14
				if flip_winding:
					_add_quad(st, prev_ring[k + 1], prev_ring[k], ring[k], ring[k + 1], Vector2(u1, prev_v), Vector2(u0, prev_v), Vector2(u0, v_coord), Vector2(u1, v_coord))
				else:
					_add_quad(st, prev_ring[k], prev_ring[k + 1], ring[k + 1], ring[k], Vector2(u0, prev_v), Vector2(u1, prev_v), Vector2(u1, v_coord), Vector2(u0, v_coord))
		prev_ring = ring
		prev_v = v_coord
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	root.add_child(mi)

	var body: StaticBody3D = StaticBody3D.new()
	body.name = "%s_Collider" % node_name
	body.collision_layer = 1
	body.collision_mask = 0
	var cs: CollisionShape3D = CollisionShape3D.new()
	var trimesh: ConcavePolygonShape3D = mesh.create_trimesh_shape()
	trimesh.backface_collision = true
	cs.shape = trimesh
	body.add_child(cs)
	root.add_child(body)


static func _build_awakening_barrow_site(
	root: Node3D,
	entry_pos: Vector3,
	fwd: Vector3,
	right: Vector3,
	rock_mat: Material,
	bark_mat: Material,
	pillar_mesh: Mesh,
	cluster_mesh: Mesh,
	pine_mesh: Mesh
) -> void:
	# Ancient stone burial mound directly behind the spawn point
	var barrow_mesh: Mesh = _load_mesh_or_fallback(BARROW_MOUND_PATH, _make_box_mesh(Vector3(18.0, 6.5, 12.0)))
	var mound_pos: Vector3 = entry_pos - fwd * 14.5
	var mound_mi: MeshInstance3D = MeshInstance3D.new()
	mound_mi.name = "AwakeningBarrowMound"
	mound_mi.mesh = barrow_mesh
	mound_mi.material_override = rock_mat
	mound_mi.position = mound_pos
	# Local -Z doorway faces toward the road (fwd direction)
	mound_mi.rotation.y = atan2(-fwd.x, -fwd.z)
	root.add_child(mound_mi)

	var mound_col: StaticBody3D = StaticBody3D.new()
	mound_col.name = "AwakeningBarrowMound_Collider"
	mound_col.collision_layer = 1
	mound_col.collision_mask = 0
	var m_cs: CollisionShape3D = CollisionShape3D.new()
	var m_box: BoxShape3D = BoxShape3D.new()
	m_box.size = Vector3(18.0, 6.5, 12.0)
	m_cs.shape = m_box
	m_cs.position = mound_pos + Vector3(0.0, 2.5, 0.0)
	m_cs.rotation.y = atan2(-fwd.x, -fwd.z)
	mound_col.add_child(m_cs)
	root.add_child(mound_col)

	# 4 standing stones framing the barrow forecourt
	for idx_s in range(4):
		var lat: float = [-6.5, 6.5, -10.5, 10.5][idx_s]
		var back_d: float = [7.8, 7.8, 12.5, 12.5][idx_s]
		var sp: Vector3 = entry_pos - fwd * back_d + right * lat
		var s_mi: MeshInstance3D = MeshInstance3D.new()
		s_mi.mesh = pillar_mesh
		s_mi.material_override = rock_mat
		s_mi.position = sp
		s_mi.scale = Vector3(1.15, 1.35 + float(idx_s % 2) * 0.3, 1.15)
		s_mi.rotation.y = float(idx_s) * 0.9
		root.add_child(s_mi)

	# 5 granite outcrops & 12 dead pines cresting the hillside behind the barrow
	for ci in range(5):
		var c_lat: float = [-22.0, -12.0, 0.0, 14.0, 24.0][ci]
		var c_back: float = [26.0, 34.0, 42.0, 32.0, 28.0][ci]
		var cp: Vector3 = entry_pos - fwd * c_back + right * c_lat + Vector3(0.0, 3.2, 0.0)
		var c_mi: MeshInstance3D = MeshInstance3D.new()
		c_mi.mesh = cluster_mesh
		c_mi.material_override = rock_mat
		c_mi.position = cp
		c_mi.scale = Vector3(1.8, 1.6, 1.8)
		c_mi.rotation.y = float(ci) * 1.4
		root.add_child(c_mi)

	for pi in range(12):
		var p_lat: float = -34.0 + float(pi) * 6.2
		var p_back: float = 28.0 + float((pi * 7) % 5) * 9.0
		var pp: Vector3 = entry_pos - fwd * p_back + right * p_lat + Vector3(0.0, 2.5 + float(pi % 3) * 1.5, 0.0)
		var p_mi: MeshInstance3D = MeshInstance3D.new()
		p_mi.mesh = pine_mesh
		p_mi.material_override = bark_mat
		p_mi.position = pp
		p_mi.scale = Vector3(1.1, 1.15 + float(pi % 3) * 0.18, 1.1)
		p_mi.rotation.y = float(pi) * 1.7
		root.add_child(p_mi)

	# Invisible boundary barrier across the road at entry - fwd * 5.5
	var guard: StaticBody3D = StaticBody3D.new()
	guard.name = "StartBackGuardrail"
	guard.collision_layer = 1
	guard.collision_mask = 0
	var g_cs: CollisionShape3D = CollisionShape3D.new()
	var g_box: BoxShape3D = BoxShape3D.new()
	g_box.size = Vector3(18.0, 3.5, 0.8)
	g_cs.shape = g_box
	g_cs.position = entry_pos - fwd * 5.5 + Vector3(0.0, 1.5, 0.0)
	g_cs.rotation.y = atan2(-fwd.x, -fwd.z)
	guard.add_child(g_cs)
	root.add_child(guard)


static func _build_threshold_backdrop_forest(
	root: Node3D,
	end_pos: Vector3,
	fwd: Vector3,
	right: Vector3,
	rock_mat: Material,
	bark_mat: Material,
	cluster_mesh: Mesh,
	pine_mesh: Mesh
) -> void:
	for ci in range(6):
		var c_lat: float = -26.0 + float(ci) * 10.4
		var c_fwd: float = 22.0 + float((ci * 3) % 4) * 9.0
		var cp: Vector3 = end_pos + fwd * c_fwd + right * c_lat + Vector3(0.0, 2.2, 0.0)
		var c_mi: MeshInstance3D = MeshInstance3D.new()
		c_mi.mesh = cluster_mesh
		c_mi.material_override = rock_mat
		c_mi.position = cp
		c_mi.scale = Vector3(1.6, 1.5, 1.6)
		c_mi.rotation.y = float(ci) * 1.2
		root.add_child(c_mi)

	for pi in range(16):
		var p_lat: float = -38.0 + float(pi) * 5.0
		var p_fwd: float = 18.0 + float((pi * 5) % 6) * 8.5
		var pp: Vector3 = end_pos + fwd * p_fwd + right * p_lat + Vector3(0.0, 1.8 + float(pi % 4) * 1.4, 0.0)
		var p_mi: MeshInstance3D = MeshInstance3D.new()
		p_mi.mesh = pine_mesh
		p_mi.material_override = bark_mat
		p_mi.position = pp
		p_mi.scale = Vector3(1.05, 1.1 + float(pi % 3) * 0.2, 1.05)
		p_mi.rotation.y = float(pi) * 1.9
		root.add_child(p_mi)


static func _make_threshold_home_mesh(wood_mat: Material, roof_mat: Material, rock_mat: Material) -> Node3D:
	var c: Node3D = Node3D.new()
	var walls: MeshInstance3D = MeshInstance3D.new()
	walls.mesh = _make_box_mesh(Vector3(6.2, 3.4, 5.2))
	walls.position = Vector3(0.0, 1.7, 0.0)
	walls.material_override = wood_mat
	c.add_child(walls)

	var roof: MeshInstance3D = MeshInstance3D.new()
	var pm: PrismMesh = PrismMesh.new()
	pm.size = Vector3(7.0, 2.5, 6.0)
	roof.mesh = pm
	roof.position = Vector3(0.0, 4.65, 0.0)
	roof.material_override = roof_mat
	c.add_child(roof)

	# Granite chimney
	var chimney: MeshInstance3D = MeshInstance3D.new()
	chimney.mesh = _make_box_mesh(Vector3(0.82, 2.2, 0.82))
	chimney.position = Vector3(-1.85, 5.15, -0.85)
	chimney.material_override = rock_mat
	c.add_child(chimney)

	# Timber porch eave & flanking posts framing the front door (+Z face)
	var eave: MeshInstance3D = MeshInstance3D.new()
	eave.mesh = _make_box_mesh(Vector3(2.8, 0.18, 1.15))
	eave.position = Vector3(0.0, 2.68, 3.05)
	eave.material_override = wood_mat
	c.add_child(eave)
	for sx in [-1.15, 1.15]:
		var post: MeshInstance3D = MeshInstance3D.new()
		post.mesh = _make_box_mesh(Vector3(0.18, 2.7, 0.18))
		post.position = Vector3(sx, 1.35, 3.48)
		post.material_override = wood_mat
		c.add_child(post)

	# Warm glowing amber windows flanking the front door (+Z face)
	var win_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("amber_window")
	for wx in [-1.85, 1.85]:
		var win: MeshInstance3D = MeshInstance3D.new()
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2(1.05, 0.95)
		win.mesh = qm
		win.position = Vector3(wx, 1.85, 2.63)
		win.material_override = win_mat
		c.add_child(win)
	return c
