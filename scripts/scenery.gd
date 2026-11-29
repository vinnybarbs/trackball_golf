class_name Scenery
extends RefCounted
## Procedural low-poly scenery: trees, shrubs, grass tufts and distant hills.
## Everything is generated at load (no art files) and drawn as a few
## instanced meshes so the SER3's GPU stays well under budget.

var course: Course
var rng := RandomNumberGenerator.new()
var foliage_material: ShaderMaterial
var tufts: MultiMeshInstance3D


func _init(c: Course) -> void:
	course = c
	rng.seed = c.trees_seed
	foliage_material = ShaderMaterial.new()
	foliage_material.shader = load("res://shaders/foliage.gdshader")


## Adds all scenery under parent.
func build(parent: Node3D, wind: Vector3) -> void:
	var wd := Vector2(wind.x, wind.z)
	foliage_material.set_shader_parameter("wind_dir", wd.normalized() if wd.length() > 0.1 else Vector2(1, 0))
	foliage_material.set_shader_parameter("sway", 0.02 + wd.length() * 0.008)

	var pine_spots: Array[Transform3D] = []
	var leafy_spots: Array[Transform3D] = []
	var shrub_spots: Array[Transform3D] = []
	var tuft_spots: Array[Transform3D] = []

	var attempts := 0
	while pine_spots.size() + leafy_spots.size() < 360 and attempts < 8000:
		attempts += 1
		var x := rng.randf_range(course.bounds.position.x - 35.0, course.bounds.end.x + 35.0)
		var z := rng.randf_range(course.bounds.position.y - 30.0, 25.0)
		if not _clear_of_play(x, z, 12.0):
			continue
		var sc := rng.randf_range(0.75, 1.35)
		var t := _ground_xform(x, z, sc, rng.randf_range(0.9, 1.25))
		# Pines further out, leafy trees closer to the fairway.
		if course.distance_to_centerline(x, z) > course.fairway_half_width + 30.0 or rng.randf() < 0.45:
			pine_spots.append(t)
		else:
			leafy_spots.append(t)

	attempts = 0
	while shrub_spots.size() < 220 and attempts < 6000:
		attempts += 1
		var x := rng.randf_range(course.bounds.position.x, course.bounds.end.x)
		var z := rng.randf_range(course.bounds.position.y, 15.0)
		if not _clear_of_play(x, z, 6.0):
			continue
		shrub_spots.append(_ground_xform(x, z, rng.randf_range(0.6, 1.4), rng.randf_range(0.7, 1.0)))

	attempts = 0
	while tuft_spots.size() < 2400 and attempts < 30000:
		attempts += 1
		var x := rng.randf_range(course.bounds.position.x + 10.0, course.bounds.end.x - 10.0)
		var z := rng.randf_range(course.bounds.position.y + 10.0, 15.0)
		var s := course.surface(x, z)
		if s != Course.Surface.ROUGH and s != Course.Surface.OUT:
			continue
		# Thicker near the fairway edge, where the camera usually looks.
		var dc := course.distance_to_centerline(x, z) - course.fairway_half_width
		if rng.randf() > 1.0 - smoothstep(1.0, 30.0, dc) * 0.85:
			continue
		var t := _ground_xform(x, z, rng.randf_range(0.7, 1.4), rng.randf_range(0.7, 1.3))
		tuft_spots.append(t)

	_add_multimesh(parent, _pine_mesh(), pine_spots, Color(0.27, 0.47, 0.27), 0.22, true)
	_add_multimesh(parent, _leafy_mesh(), leafy_spots, Color(0.38, 0.58, 0.27), 0.25, true)
	_add_multimesh(parent, _shrub_mesh(), shrub_spots, Color(0.36, 0.55, 0.25), 0.25, true)
	tufts = _add_multimesh(parent, _tuft_mesh(), tuft_spots, Color(0.36, 0.55, 0.22), 0.2, false)
	parent.add_child(_hills())


func _clear_of_play(x: float, z: float, margin: float) -> bool:
	if course.distance_to_centerline(x, z) < course.fairway_half_width + margin:
		return false
	if Vector2(x, z).distance_to(course.green_center) < course.green_radius + margin + 2.0:
		return false
	if Vector2(x, z).distance_to(Vector2(course.tee.x, course.tee.z)) < margin + 4.0:
		return false
	for b in course.bunkers:
		if Vector2(x, z).distance_to(Vector2(b.x, b.y)) < b.z + 2.0:
			return false
	for p in course.ponds:
		if Vector2(x, z).distance_to(Vector2(p.x, p.y)) < p.z + 4.0:
			return false
	return true


func _ground_xform(x: float, z: float, scale: float, stretch: float) -> Transform3D:
	var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(scale, scale * stretch, scale))
	return Transform3D(b, Vector3(x, course.height(x, z) - 0.1, z))


func _add_multimesh(parent: Node3D, mesh: Mesh, spots: Array[Transform3D], tint: Color, variation: float, shadows: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i])
		var v := 1.0 + rng.randf_range(-variation, variation)
		var c := Color(tint.r * v * rng.randf_range(0.9, 1.1), tint.g * v, tint.b * v * rng.randf_range(0.85, 1.15))
		mm.set_instance_color(i, c.srgb_to_linear())
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = foliage_material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


# --- Meshes -------------------------------------------------------------------
# Vertex colour = baked light/shade (white = full tint), multiplied by the
# per-instance tint in the shader. Trunks use a fixed brown via a dark colour.

func _add_cone(st: SurfaceTool, base_y: float, height: float, radius: float, sides: int, shade_bottom: float, shade_top: float, jitter: float) -> void:
	var tip := Vector3(rng.randf_range(-jitter, jitter), base_y + height, rng.randf_range(-jitter, jitter))
	var ring: Array[Vector3] = []
	for i in sides:
		var a := TAU * i / sides + rng.randf_range(-0.15, 0.15)
		var r := radius * rng.randf_range(0.85, 1.1)
		ring.append(Vector3(cos(a) * r, base_y + rng.randf_range(-0.2, 0.2) * height * 0.2, sin(a) * r))
	for i in sides:
		var a := ring[i]
		var b := ring[(i + 1) % sides]
		var n := (b - a).cross(tip - a).normalized()
		var outward := (a + b) * 0.5
		outward.y = 0.0
		if n.dot(outward) < 0.0:
			n = -n
		# Faces toward the sun side are lighter.
		var lit := 0.85 + 0.15 * n.dot(Vector3(0.5, 0.3, 0.8).normalized())
		st.set_normal(n)
		# Clockwise seen from outside (Godot's front face).
		st.set_color(Color.WHITE * shade_bottom * lit)
		st.add_vertex(a)
		st.add_vertex(b)
		st.set_color(Color.WHITE * shade_top * lit)
		st.add_vertex(tip)
	# Underside.
	for i in sides:
		st.set_normal(Vector3.DOWN)
		st.set_color(Color.WHITE * shade_bottom * 0.5)
		st.add_vertex(Vector3(0, base_y, 0))
		st.add_vertex(ring[i])
		st.add_vertex(ring[(i + 1) % sides])


func _add_trunk(st: SurfaceTool, height: float, radius: float) -> void:
	var sides := 5
	# Trunks are brown: tint (green) * colour must come out brown, so use a
	# colour that pulls green down. Close enough at game distances.
	var bark := Color(1.6, 0.75, 0.7)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var n := Vector3(cos((a0 + a1) * 0.5), 0, sin((a0 + a1) * 0.5))
		st.set_normal(n)
		st.set_color(bark * 0.55)
		st.add_vertex(p0)
		st.add_vertex(p1)
		st.add_vertex(p1 + Vector3.UP * height)
		st.add_vertex(p0)
		st.add_vertex(p1 + Vector3.UP * height)
		st.add_vertex(p0 + Vector3.UP * height)


func _pine_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_trunk(st, 2.5, 0.28)
	_add_cone(st, 1.6, 4.6, 3.0, 8, 0.7, 1.0, 0.15)
	_add_cone(st, 3.8, 4.0, 2.3, 8, 0.75, 1.05, 0.12)
	_add_cone(st, 5.9, 3.6, 1.5, 7, 0.8, 1.1, 0.1)
	return st.commit()


func _add_blob(st: SurfaceTool, center: Vector3, radius: float, lat: int, lon: int, roughness: float) -> void:
	var verts: Array = []
	for j in lat + 1:
		var row: Array[Vector3] = []
		var v := float(j) / lat
		var phi := PI * v
		for i in lon:
			var theta := TAU * i / lon
			var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			var r := radius * (1.0 + rng.randf_range(-roughness, roughness))
			if j == 0 or j == lat:
				r = radius * 0.9
			row.append(center + dir * Vector3(r, r * 0.85, r))
		verts.append(row)
	for j in lat:
		for i in lon:
			var a: Vector3 = verts[j][i]
			var b: Vector3 = verts[j][(i + 1) % lon]
			var c: Vector3 = verts[j + 1][i]
			var d: Vector3 = verts[j + 1][(i + 1) % lon]
			for tri in [[a, c, b], [b, c, d]]:
				var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				if n.dot((tri[0] - center)) < 0.0:
					n = -n
				var h := clampf((tri[0].y - center.y) / radius * 0.5 + 0.5, 0.0, 1.0)
				var lit := lerpf(0.6, 1.08, h) * (0.9 + 0.1 * n.dot(Vector3(0.5, 0.3, 0.8).normalized()))
				st.set_normal(n)
				st.set_color(Color.WHITE * lit)
				for p in tri:
					st.add_vertex(p)


func _leafy_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_trunk(st, 3.2, 0.3)
	_add_blob(st, Vector3(0, 4.6, 0), 2.6, 5, 8, 0.15)
	_add_blob(st, Vector3(1.3, 4.0, 0.5), 1.8, 4, 7, 0.15)
	_add_blob(st, Vector3(-1.1, 4.2, -0.7), 1.9, 4, 7, 0.15)
	_add_blob(st, Vector3(0.2, 5.9, 0.3), 1.6, 4, 7, 0.15)
	return st.commit()


func _shrub_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_blob(st, Vector3(0, 0.5, 0), 0.9, 4, 7, 0.2)
	_add_blob(st, Vector3(0.6, 0.35, 0.2), 0.6, 3, 6, 0.2)
	return st.commit()


## A clump of grass blades (thin triangles, light at the tips).
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var a := rng.randf_range(0.0, TAU)
		var off := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.18)
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.2)
		var h := rng.randf_range(0.25, 0.5)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.035
		st.set_normal(Vector3.UP)
		st.set_color(Color.WHITE * 0.55)
		st.add_vertex(off - side)
		st.set_color(Color.WHITE * 1.15)
		st.add_vertex(off + lean + Vector3.UP * h)
		st.set_color(Color.WHITE * 0.55)
		st.add_vertex(off + side)
	return st.commit()


## A ring of hills far beyond the course, so the horizon isn't empty.
func _hills() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var center := Vector3(0, 0, -180)
	var segs := 72
	var inner := 520.0
	var outer := 900.0
	var noise := FastNoiseLite.new()
	noise.seed = course.trees_seed
	noise.frequency = 0.9
	var rows: Array = []
	for r in 3:
		var row: Array[Vector3] = []
		var rad := lerpf(inner, outer, r / 2.0)
		for i in segs:
			var a := TAU * i / segs
			var h := 0.0
			if r == 1:
				h = 45.0 + 70.0 * (noise.get_noise_1d(a * 3.0) * 0.5 + 0.5)
			elif r == 2:
				h = 20.0
			else:
				h = -5.0
			row.append(center + Vector3(cos(a) * rad, h, sin(a) * rad))
		rows.append(row)
	var near_col := Color(0.2, 0.33, 0.18).srgb_to_linear()
	var far_col := Color(0.42, 0.52, 0.55).srgb_to_linear()
	for r in 2:
		for i in segs:
			var a: Vector3 = rows[r][i]
			var b: Vector3 = rows[r][(i + 1) % segs]
			var c: Vector3 = rows[r + 1][i]
			var d: Vector3 = rows[r + 1][(i + 1) % segs]
			for tri in [[a, b, c], [b, d, c]]:
				var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				if n.y < 0.0:
					n = -n
				st.set_normal(n)
				for p in tri:
					st.set_color(near_col.lerp(far_col, clampf(p.y / 110.0, 0.0, 1.0)))
					st.add_vertex(p)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
