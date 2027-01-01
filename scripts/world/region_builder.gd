class_name RegionBuilder
extends RefCounted

const SAMPLE_STEP_M: float = 8.0
const ROAD_HALF_WIDTH: float = 2.6
const SHOULDER_WIDTH: float = 6.5
const VALLEY_HALF_WIDTH: float = 24.0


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

	_build_road_and_banks(region, path.curve, root, rng)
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


static func _build_road_and_banks(region: RegionRoot, curve: Curve3D, root: Node3D, rng: RandomNumberGenerator) -> void:
	var total_len: float = curve.get_baked_length()
	var sample_count: int = maxi(int(ceil(total_len / SAMPLE_STEP_M)), 2)

	var road_st: SurfaceTool = SurfaceTool.new()
	road_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bank_st: SurfaceTool = SurfaceTool.new()
	bank_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var is_causeway: bool = region.biome_type == "causeway"
	var is_ridge: bool = region.biome_type == "ridge"

	var prev_road_l: Vector3 = Vector3.ZERO
	var prev_road_r: Vector3 = Vector3.ZERO
	var prev_bank_l0: Vector3 = Vector3.ZERO
	var prev_bank_l1: Vector3 = Vector3.ZERO
	var prev_bank_r0: Vector3 = Vector3.ZERO
	var prev_bank_r1: Vector3 = Vector3.ZERO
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

		var left_inner: Vector3 = road_l + Vector3(0.0, -0.18 if is_causeway else 0.0, 0.0)
		var right_inner: Vector3 = road_r + Vector3(0.0, -0.18 if is_causeway else 0.0, 0.0)
		var left_h: float = -1.6 if is_causeway else (4.2 + rng.randf_range(-0.6, 1.4) if not is_ridge else 7.5 + rng.randf_range(0.0, 2.2))
		var right_h: float = -1.6 if is_causeway else (4.2 + rng.randf_range(-0.6, 1.4) if not is_ridge else -3.8)
		var bank_l1: Vector3 = pos - right * VALLEY_HALF_WIDTH + Vector3(0.0, left_h, 0.0)
		var bank_r1: Vector3 = pos + right * VALLEY_HALF_WIDTH + Vector3(0.0, right_h, 0.0)

		if i > 0:
			_add_quad(road_st, prev_road_l, prev_road_r, road_r, road_l, Vector2(0, prev_v), Vector2(1, prev_v), Vector2(1, v_coord), Vector2(0, v_coord))
			if not is_causeway:
				_add_quad(bank_st, prev_bank_l1, prev_bank_l0, left_inner, bank_l1, Vector2(0, prev_v), Vector2(1, prev_v), Vector2(1, v_coord), Vector2(0, v_coord))
				_add_quad(bank_st, prev_bank_r0, prev_bank_r1, bank_r1, right_inner, Vector2(0, prev_v), Vector2(1, prev_v), Vector2(1, v_coord), Vector2(0, v_coord))

		prev_road_l = road_l
		prev_road_r = road_r
		prev_bank_l0 = left_inner
		prev_bank_l1 = bank_l1
		prev_bank_r0 = right_inner
		prev_bank_r1 = bank_r1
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


static func _build_biome_dressing(region: RegionRoot, curve: Curve3D, root: Node3D, rng: RandomNumberGenerator) -> void:
	var total_len: float = curve.get_baked_length()
	var rock_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("granite")
	var bark_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("pine_bark")
	var wood_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("timber_planks")
	var roof_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("roof_slate")

	# Common weathered boulders lining the road shoulders
	_scatter_multimesh(root, "ShoulderBoulders", curve, total_len, 42, 3.8, 13.5, rng, _make_rock_mesh(), rock_mat, Vector3(0.6, 0.5, 0.6), Vector3(2.4, 1.9, 2.4))

	match region.biome_type:
		"barrow":
			var start_fr: Dictionary = _sample_frame(curve, 12.0, total_len)
			_add_stone_lintel(root, start_fr["pos"], start_fr["fwd"], rock_mat)
		"pines":
			_scatter_multimesh(root, "DeadPines", curve, total_len, 160, 4.4, 21.0, rng, _make_trunk_mesh(11.0, 0.24), bark_mat, Vector3(0.75, 0.7, 0.75), Vector3(1.5, 1.65, 1.5))
			_scatter_multimesh(root, "Waymarkers", curve, total_len, 18, 3.2, 3.7, rng, _make_box_mesh(Vector3(0.18, 1.9, 0.18)), wood_mat, Vector3(1, 1, 1), Vector3(1, 1.25, 1))
			_add_puddles(root, curve, total_len, 6, rng)
		"stones":
			_scatter_multimesh(root, "StandingMonoliths", curve, total_len, 58, 5.2, 18.0, rng, _make_box_mesh(Vector3(1.3, 6.2, 0.85)), rock_mat, Vector3(0.7, 0.75, 0.7), Vector3(1.5, 1.8, 1.4))
			_add_stone_circle(root, curve, total_len * 0.65, rock_mat)
		"hamlet":
			_build_hamlet_cottages(root, curve, total_len, rng, wood_mat, roof_mat)
			_add_puddles(root, curve, total_len, 4, rng)
		"causeway":
			_build_mire_water_and_silhouettes(root, curve, total_len, rng, wood_mat)
		"ridge":
			_scatter_multimesh(root, "RidgeSpires", curve, total_len, 64, 5.5, 19.0, rng, _make_box_mesh(Vector3(2.2, 8.5, 2.0)), rock_mat, Vector3(0.8, 0.6, 0.8), Vector3(2.1, 2.2, 2.1))
			var mid_fr: Dictionary = _sample_frame(curve, total_len * 0.45, total_len)
			_add_stone_lintel(root, mid_fr["pos"], mid_fr["fwd"], rock_mat)
		"threshold":
			var end_fr: Dictionary = _sample_frame(curve, total_len - 2.0, total_len)
			_build_threshold_cottage(root, end_fr["pos"], end_fr["fwd"], wood_mat, roof_mat)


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
	max_scale: Vector3
) -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in range(count):
		var d: float = rng.randf_range(8.0, maxf(total_len - 8.0, 9.0))
		var fr: Dictionary = _sample_frame(curve, d, total_len)
		var side: float = -1.0 if rng.randf() < 0.5 else 1.0
		var off: float = rng.randf_range(min_off, max_off)
		var p: Vector3 = (fr["pos"] as Vector3) + (fr["right"] as Vector3) * (side * off)
		var sx: float = rng.randf_range(min_scale.x, max_scale.x)
		var sy: float = rng.randf_range(min_scale.y, max_scale.y)
		var sz: float = rng.randf_range(min_scale.z, max_scale.z)
		var basis: Basis = Basis().rotated(Vector3.UP, rng.randf_range(0.0, TAU)).rotated(Vector3.RIGHT, rng.randf_range(-0.08, 0.08)).scaled(Vector3(sx, sy, sz))
		var y_base: float = p.y + (0.0 if off < 4.0 else rng.randf_range(0.0, 0.8))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(p.x, y_base, p.z)))
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat
	root.add_child(mmi)


static func _make_rock_mesh() -> Mesh:
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.75
	sm.height = 1.25
	sm.radial_segments = 8
	sm.rings = 5
	return sm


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
		pillar.position = Vector3(sx, 2.6, 0.0)
		pillar.material_override = mat
		arch.add_child(pillar)
	var cap: MeshInstance3D = MeshInstance3D.new()
	cap.mesh = _make_box_mesh(Vector3(7.6, 1.0, 1.3))
	cap.position = Vector3(0.0, 5.4, 0.0)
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
	var water_mat: ShaderMaterial = PbrMaterialLibrary.get_water_material()
	for i in range(count):
		var d: float = total_len * (float(i + 1) / float(count + 1))
		var fr: Dictionary = _sample_frame(curve, d, total_len)
		var puddle: MeshInstance3D = MeshInstance3D.new()
		puddle.name = "Puddle_%d" % i
		var qm: PlaneMesh = PlaneMesh.new()
		qm.size = Vector2(rng.randf_range(2.6, 4.2), rng.randf_range(3.5, 6.2))
		puddle.mesh = qm
		puddle.position = (fr["pos"] as Vector3) + Vector3(rng.randf_range(-0.6, 0.6), 0.03, 0.0)
		puddle.material_override = water_mat
		root.add_child(puddle)

		var p_area: StaticBody3D = StaticBody3D.new()
		p_area.set_meta("surface_type", "puddle")
		p_area.add_to_group("surface_puddle")
		p_area.collision_layer = 1
		var cs: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(qm.size.x, 0.04, qm.size.y)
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


static func _build_mire_water_and_silhouettes(root: Node3D, curve: Curve3D, total_len: float, rng: RandomNumberGenerator, wood_mat: Material) -> void:
	# Vast black mirror water plane reflecting the entire starry sky beneath the Bone Causeway
	var mid_fr: Dictionary = _sample_frame(curve, total_len * 0.5, total_len)
	var water: MeshInstance3D = MeshInstance3D.new()
	water.name = "MireMirrorWater"
	var pm: PlaneMesh = PlaneMesh.new()
	pm.size = Vector2(360.0, total_len + 260.0)
	water.mesh = pm
	water.position = Vector3(mid_fr["pos"].x, mid_fr["pos"].y - 0.55, mid_fr["pos"].z)
	water.material_override = PbrMaterialLibrary.get_water_material()
	root.add_child(water)

	# Causeway wooden railing posts
	_scatter_multimesh(root, "CausewayPosts", curve, total_len, 140, 2.75, 2.95, rng, _make_box_mesh(Vector3(0.22, 1.5, 0.22)), wood_mat, Vector3(1, 0.8, 1), Vector3(1, 1.15, 1))

	# Silent hooded silhouettes standing motionless off the path in the reeds
	var ghost_mat: StandardMaterial3D = PbrMaterialLibrary.get_surface_material("ghost_silhouette")
	_scatter_multimesh(root, "SilentSilhouettes", curve, total_len, 14, 7.5, 18.0, rng, _make_trunk_mesh(1.9, 0.36), ghost_mat, Vector3(1, 1, 1), Vector3(1.1, 1.15, 1.1))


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
