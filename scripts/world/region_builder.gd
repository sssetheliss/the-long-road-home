class_name RegionBuilder
extends RefCounted

const SAMPLE_STEP_M: float = 6.0
const ROAD_HALF_WIDTH: float = 2.6
const LATERAL_OFFSETS: Array[float] = [2.5, 5.2, 11.5, 22.0, 38.0, 62.0]

const DEAD_PINE_PATH: String = "res://assets_cc0/meshes/dead_pine.obj"
const BOULDER_PATH: String = "res://assets_cc0/meshes/boulder_granite.obj"
const PERCH_POST_PATH: String = "res://assets_cc0/meshes/raven_perch_post.obj"
const RUIN_WALL_PATH: String = "res://assets_cc0/meshes/ruin_wall_broken.obj"
const RUIN_PILLAR_PATH: String = "res://assets_cc0/meshes/ruin_pillar_broken.obj"
const RUIN_ARCH_PATH: String = "res://assets_cc0/meshes/ruin_arch_collapsed.obj"
const ROCK_CLUSTER_PATH: String = "res://assets_cc0/meshes/rock_cluster.obj"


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


# Continuous deterministic world-space rolling valley height function.
# Because it depends purely on (world_x, world_z, lateral_dist, side), adjacent regions
# share identical seam elevations with ZERO sky slits or sawtooth jumps.
static func _world_bank_height(world_x: float, world_z: float, lat_dist: float, side: float, is_ridge: bool) -> float:
	var t: float = clampf((lat_dist - 2.5) / 59.5, 0.0, 1.0)
	if is_ridge and side > 0.0:
		# Dramatic cliff dropoff on right side of High Ridge
		return -pow(t, 1.4) * 14.0 + 0.6 * sin(world_z * 0.032 + world_x * 0.021)
	var macro_wave: float = (
		sin(world_z * 0.017 + side * 0.9) * 2.4
		+ cos(world_x * 0.024 - world_z * 0.011) * 1.8
		+ sin(world_z * 0.043 + world_x * 0.031) * 0.75
	)
	var ridge_boost: float = 1.65 if is_ridge else 1.0
	var base_rise: float = pow(t, 1.32) * (12.5 * ridge_boost)
	# Keep road verge gently flat near runestones & perch posts (lat_dist <= 5.5)
	var verge_blend: float = smoothstep(2.5, 11.5, lat_dist)
	return maxf(base_rise + macro_wave * verge_blend, -0.35 if not is_ridge else -14.0)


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

		var left_ring: Array[Vector3] = []
		var right_ring: Array[Vector3] = []
		if not is_causeway:
			for lat in LATERAL_OFFSETS:
				var lp: Vector3 = pos - right * lat
				var h_l: float = _world_bank_height(world_origin.x + lp.x, world_origin.z + lp.z, lat, -1.0, is_ridge)
				if lat <= 2.6:
					h_l = -0.02
				left_ring.append(Vector3(lp.x, pos.y + h_l, lp.z))

				var rp: Vector3 = pos + right * lat
				var h_r: float = _world_bank_height(world_origin.x + rp.x, world_origin.z + rp.z, lat, 1.0, is_ridge)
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
					# Left side: outer is k+1, inner is k (CW from above)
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
					# Right side: inner is k, outer is k+1 (CW from above)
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
	for child in perches.get_children():
		if child is Marker3D:
			var m: Marker3D = child as Marker3D
			var post: MeshInstance3D = MeshInstance3D.new()
			post.name = "PerchPost_%s" % m.name
			post.mesh = post_mesh
			post.material_override = wood_mat
			# Place post top right under the raven's feet (marker y is +2.05 above verge)
			post.position = Vector3(m.position.x, m.position.y - 2.05, m.position.z)
			post.rotation.y = float(m.get_index()) * 1.15
			root.add_child(post)


static func _load_mesh_or_fallback(path: String, fallback: Mesh) -> Mesh:
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Mesh:
			return res as Mesh
	return fallback


static func _build_biome_dressing(region: RegionRoot, curve: Curve3D, root: Node3D, rng: RandomNumberGenerator) -> void:
	var total_len: float = curve.get_baked_length()
	var rock_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("granite")
	var bark_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("pine_bark")
	var wood_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("timber_planks")
	var roof_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("roof_slate")

	var boulder_mesh: Mesh = _load_mesh_or_fallback(BOULDER_PATH, _make_box_mesh(Vector3(1.2, 0.9, 1.1)))
	var rock_cluster_mesh: Mesh = _load_mesh_or_fallback(ROCK_CLUSTER_PATH, boulder_mesh)
	var pine_mesh: Mesh = _load_mesh_or_fallback(DEAD_PINE_PATH, _make_trunk_mesh(11.0, 0.24))
	var ruin_wall_mesh: Mesh = _load_mesh_or_fallback(RUIN_WALL_PATH, _make_box_mesh(Vector3(4.2, 2.0, 0.7)))
	var ruin_pillar_mesh: Mesh = _load_mesh_or_fallback(RUIN_PILLAR_PATH, _make_box_mesh(Vector3(0.9, 3.2, 0.9)))
	var ruin_arch_mesh: Mesh = _load_mesh_or_fallback(RUIN_ARCH_PATH, _make_box_mesh(Vector3(3.8, 3.0, 1.0)))

	# Organic faceted granite boulders along the road shoulders
	_scatter_multimesh(root, "ShoulderBoulders", curve, total_len, 115, 3.8, 19.0, rng, boulder_mesh, rock_mat, Vector3(0.55, 0.5, 0.55), Vector3(1.9, 1.6, 1.9), region)

	if region.biome_type != "causeway":
		# Low half-buried weathered granite verge stones delineating the northern road edge
		_scatter_multimesh(root, "RoadsideVergeStones", curve, total_len, 75, 2.75, 3.6, rng, boulder_mesh, rock_mat, Vector3(0.45, 0.20, 0.45), Vector3(0.95, 0.42, 0.95), region)
		# Dense multi-boulder granite glacial outcrops across off-path hillsides
		_scatter_multimesh(root, "HillsideRockOutcrops", curve, total_len, 135, 11.0, 54.0, rng, rock_cluster_mesh, rock_mat, Vector3(0.75, 0.72, 0.75), Vector3(2.1, 1.95, 2.1), region)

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
		_scatter_multimesh(root, "OffPathRuinWalls", curve, total_len, wall_count, 10.0, 44.0, rng, ruin_wall_mesh, rock_mat, Vector3(0.85, 0.85, 0.85), Vector3(1.35, 1.25, 1.25), region)
		_scatter_multimesh(root, "OffPathRuinPillars", curve, total_len, pillar_count, 10.5, 46.0, rng, ruin_pillar_mesh, rock_mat, Vector3(0.85, 0.8, 0.85), Vector3(1.3, 1.35, 1.3), region)
		_scatter_multimesh(root, "OffPathRuinArches", curve, total_len, arch_count, 12.0, 42.0, rng, ruin_arch_mesh, rock_mat, Vector3(0.9, 0.9, 0.9), Vector3(1.25, 1.22, 1.22), region)

	match region.biome_type:
		"barrow":
			var start_fr: Dictionary = _sample_frame(curve, 14.0, total_len)
			_add_stone_lintel(root, start_fr["pos"], start_fr["fwd"], rock_mat)
			# Distant sparse dead pines framing the horizon silhouette
			_scatter_multimesh(root, "DistantBarrowPines", curve, total_len, 38, 12.0, 32.0, rng, pine_mesh, bark_mat, Vector3(0.8, 0.75, 0.8), Vector3(1.3, 1.4, 1.3), region)
		"pines":
			_scatter_multimesh(root, "DeadPines", curve, total_len, 190, 4.8, 28.0, rng, pine_mesh, bark_mat, Vector3(0.75, 0.72, 0.75), Vector3(1.45, 1.55, 1.45), region)
			_scatter_multimesh(root, "Waymarkers", curve, total_len, 18, 3.4, 3.9, rng, _make_box_mesh(Vector3(0.18, 1.9, 0.18)), wood_mat, Vector3(1, 1, 1), Vector3(1, 1.25, 1), region)
			_add_puddles(root, curve, total_len, 6, rng)
		"stones":
			_scatter_multimesh(root, "StandingMonoliths", curve, total_len, 58, 5.5, 22.0, rng, _make_box_mesh(Vector3(1.3, 6.2, 0.85)), rock_mat, Vector3(0.7, 0.75, 0.7), Vector3(1.5, 1.8, 1.4), region)
			_add_stone_circle(root, curve, total_len * 0.65, rock_mat)
		"hamlet":
			_build_hamlet_cottages(root, curve, total_len, rng, wood_mat, roof_mat)
			_add_puddles(root, curve, total_len, 4, rng)
		"causeway":
			_build_mire_water_and_silhouettes(root, curve, total_len, rng, wood_mat, region)
		"ridge":
			_scatter_multimesh(root, "RidgeSpires", curve, total_len, 64, 6.0, 22.0, rng, _make_box_mesh(Vector3(2.2, 8.5, 2.0)), rock_mat, Vector3(0.8, 0.6, 0.8), Vector3(2.1, 2.2, 2.1), region)
			var mid_fr: Dictionary = _sample_frame(curve, total_len * 0.45, total_len)
			_add_stone_lintel(root, mid_fr["pos"], mid_fr["fwd"], rock_mat)
		"threshold":
			var end_fr: Dictionary = _sample_frame(curve, total_len - 2.0, total_len)
			_build_threshold_cottage(root, end_fr["pos"], end_fr["fwd"], wood_mat, roof_mat)
			_scatter_multimesh(root, "ThresholdPines", curve, total_len, 45, 7.5, 24.0, rng, pine_mesh, bark_mat, Vector3(0.8, 0.78, 0.8), Vector3(1.35, 1.45, 1.35), region)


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
	region: RegionRoot
) -> void:
	var is_causeway: bool = region.biome_type == "causeway"
	var is_ridge: bool = region.biome_type == "ridge"
	var world_origin: Vector3 = region.transform.origin

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in range(count):
		var d: float = rng.randf_range(10.0, maxf(total_len - 10.0, 11.0))
		var fr: Dictionary = _sample_frame(curve, d, total_len)
		var side: float = -1.0 if rng.randf() < 0.5 else 1.0
		var off: float = rng.randf_range(min_off, max_off)
		var p: Vector3 = (fr["pos"] as Vector3) + (fr["right"] as Vector3) * (side * off)
		var sx: float = rng.randf_range(min_scale.x, max_scale.x)
		var sy: float = rng.randf_range(min_scale.y, max_scale.y)
		var sz: float = rng.randf_range(min_scale.z, max_scale.z)
		var basis: Basis = Basis().rotated(Vector3.UP, rng.randf_range(0.0, TAU)).rotated(Vector3.RIGHT, rng.randf_range(-0.07, 0.07)).scaled(Vector3(sx, sy, sz))
		var ground_y: float = p.y
		if not is_causeway:
			var sink_offset: float = 0.30 if off >= 10.0 else 0.15
			ground_y += _world_bank_height(world_origin.x + p.x, world_origin.z + p.z, off, side, is_ridge) - sink_offset
		mm.set_instance_transform(i, Transform3D(basis, Vector3(p.x, ground_y, p.z)))
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	root.add_child(mmi)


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
	for sx in [-3.1, 3.1]:
		var pillar: MeshInstance3D = MeshInstance3D.new()
		pillar.mesh = _make_box_mesh(Vector3(1.1, 5.2, 1.1))
		pillar.position = Vector3(sx, 2.5, 0.0)
		pillar.material_override = mat
		arch.add_child(pillar)
	var cap: MeshInstance3D = MeshInstance3D.new()
	cap.mesh = _make_box_mesh(Vector3(7.6, 1.0, 1.3))
	cap.position = Vector3(0.0, 5.3, 0.0)
	cap.material_override = mat
	arch.add_child(cap)
	root.add_child(arch)


static func _add_stone_circle(root: Node3D, curve: Curve3D, dist: float, mat: Material) -> void:
	var fr: Dictionary = _sample_frame(curve, dist, curve.get_baked_length())
	var center: Vector3 = fr["pos"]
	var circle: Node3D = Node3D.new()
	circle.name = "StandingStoneCircle"
	circle.position = center
	for i in range(9):
		var a: float = (float(i) / 9.0) * TAU
		var s: MeshInstance3D = MeshInstance3D.new()
		s.mesh = _make_box_mesh(Vector3(1.2, 4.8 + float(i % 3) * 1.1, 0.75))
		s.position = Vector3(cos(a) * 11.5, 2.4, sin(a) * 11.5)
		s.rotation.y = -a
		s.material_override = mat
		circle.add_child(s)
	root.add_child(circle)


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


static func _build_hamlet_cottages(root: Node3D, curve: Curve3D, total_len: float, rng: RandomNumberGenerator, wood_mat: Material, roof_mat: Material) -> void:
	var count: int = 12
	for i in range(count):
		var d: float = 95.0 + float(i) * ((total_len - 190.0) / float(count))
		var fr: Dictionary = _sample_frame(curve, d, total_len)
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var pos: Vector3 = (fr["pos"] as Vector3) + (fr["right"] as Vector3) * (side * rng.randf_range(7.2, 10.5))
		var cottage: Node3D = _make_cottage(wood_mat, roof_mat, false)
		cottage.name = "HamletCottage_%d" % i
		cottage.position = pos
		var look_dir: Vector3 = -(fr["right"] as Vector3) * side
		cottage.rotation.y = atan2(-look_dir.x, -look_dir.z)
		root.add_child(cottage)


static func _build_mire_water_and_silhouettes(root: Node3D, curve: Curve3D, total_len: float, rng: RandomNumberGenerator, wood_mat: Material, region: RegionRoot) -> void:
	var mid_fr: Dictionary = _sample_frame(curve, total_len * 0.5, total_len)
	var water: MeshInstance3D = MeshInstance3D.new()
	water.name = "MireMirrorWater"
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(360.0, total_len + 260.0)
	water.mesh = pm
	water.position = Vector3(mid_fr["pos"].x, mid_fr["pos"].y - 0.55, mid_fr["pos"].z)
	water.material_override = PbrMaterialLibrary.get_water_material()
	root.add_child(water)

	_scatter_multimesh(root, "CausewayPosts", curve, total_len, 140, 2.75, 2.95, rng, _make_box_mesh(Vector3(0.22, 1.5, 0.22)), wood_mat, Vector3(1, 0.8, 1), Vector3(1, 1.15, 1), region)

	var ghost_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("ghost_silhouette")
	var ghost_mesh: Mesh = _load_mesh_or_fallback("res://assets_cc0/meshes/traveler_cloaked.obj", _make_trunk_mesh(1.9, 0.36))
	_scatter_multimesh(root, "SilentSilhouettes", curve, total_len, 14, 7.5, 18.0, rng, ghost_mesh, ghost_mat, Vector3(1.0, 1.0, 1.0), Vector3(1.12, 1.18, 1.12), region)


static func _build_threshold_cottage(root: Node3D, pos: Vector3, fwd: Vector3, wood_mat: Material, roof_mat: Material) -> void:
	var cottage: Node3D = _make_cottage(wood_mat, roof_mat, true)
	cottage.name = "ThresholdCottage"
	cottage.position = pos + fwd * 4.5
	cottage.rotation.y = atan2(fwd.x, fwd.z)
	root.add_child(cottage)


static func _make_cottage(wood_mat: Material, roof_mat: Material, warm_window: bool) -> Node3D:
	var c: Node3D = Node3D.new()
	var walls: MeshInstance3D = MeshInstance3D.new()
	walls.mesh = _make_box_mesh(Vector3(6.2, 3.4, 5.2))
	walls.position = Vector3(0.0, 1.7, 0.0)
	walls.material_override = wood_mat
	c.add_child(walls)

	var roof: MeshInstance3D = MeshInstance3D.new()
	var pm: PrismMesh = PrismMesh.new()
	pm.size = Vector3(6.9, 2.4, 5.9)
	roof.mesh = pm
	roof.position = Vector3(0.0, 4.6, 0.0)
	roof.material_override = roof_mat
	c.add_child(roof)

	if warm_window:
		var win: MeshInstance3D = MeshInstance3D.new()
		var qm: QuadMesh = QuadMesh.new()
		qm.size = Vector2(1.05, 0.95)
		win.mesh = qm
		win.position = Vector3(1.65, 1.95, 2.63)
		win.material_override = PbrMaterialLibrary.get_surface_material("amber_window")
		c.add_child(win)
	return c
