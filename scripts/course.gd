class_name Course
extends RefCounted
## One golf hole: terrain heights, surfaces, and the meshes that draw it.
##
## The terrain is a height function rather than imported art, so the ball
## physics and the visuals always agree and a new hole is just new numbers.

enum Surface { FAIRWAY, ROUGH, GREEN, FRINGE, SAND, WATER, OUT, TEE }

## restitution: bounce height kept. bounce_friction: forward speed lost per bounce.
## rolling: rolling resistance coefficient. bite: how much backspin checks the ball.
## lie_speed / lie_spin: multipliers on the next shot played from here.
const SURFACE_PROPS := {
	Surface.FAIRWAY: {"restitution": 0.32, "bounce_friction": 0.3, "rolling": 0.2, "bite": 0.07, "lie_speed": 1.0, "lie_spin": 1.0},
	Surface.TEE: {"restitution": 0.32, "bounce_friction": 0.3, "rolling": 0.2, "bite": 0.07, "lie_speed": 1.0, "lie_spin": 1.0},
	Surface.ROUGH: {"restitution": 0.22, "bounce_friction": 0.45, "rolling": 0.38, "bite": 0.03, "lie_speed": 0.85, "lie_spin": 0.55},
	Surface.GREEN: {"restitution": 0.28, "bounce_friction": 0.18, "rolling": 0.058, "bite": 0.12, "lie_speed": 1.0, "lie_spin": 1.0},
	Surface.FRINGE: {"restitution": 0.3, "bounce_friction": 0.25, "rolling": 0.1, "bite": 0.09, "lie_speed": 1.0, "lie_spin": 0.9},
	Surface.SAND: {"restitution": 0.06, "bounce_friction": 0.85, "rolling": 0.9, "bite": 0.0, "lie_speed": 0.65, "lie_spin": 0.5},
	Surface.WATER: {"restitution": 0.0, "bounce_friction": 1.0, "rolling": 5.0, "bite": 0.0, "lie_speed": 0.0, "lie_spin": 0.0},
	Surface.OUT: {"restitution": 0.22, "bounce_friction": 0.45, "rolling": 0.38, "bite": 0.0, "lie_speed": 0.85, "lie_spin": 0.55},
}

const SURFACE_COLORS := {
	Surface.FAIRWAY: Color(0.33, 0.62, 0.24),
	Surface.TEE: Color(0.36, 0.66, 0.27),
	Surface.ROUGH: Color(0.3, 0.52, 0.22),
	Surface.GREEN: Color(0.42, 0.74, 0.3),
	Surface.FRINGE: Color(0.37, 0.67, 0.27),
	Surface.SAND: Color(0.89, 0.82, 0.62),
	Surface.WATER: Color(0.16, 0.36, 0.52),
	Surface.OUT: Color(0.24, 0.43, 0.18),
}

var name := "Cliffside 1"
var par := 4
var tee := Vector3.ZERO
var pin := Vector3.ZERO
## Fairway centre line, as (x, z) points from tee to green.
var centerline: PackedVector2Array = [Vector2(0, 0), Vector2(0, -120), Vector2(-14, -225), Vector2(4, -320), Vector2(8, -352)]
var fairway_half_width := 17.0
var rough_half_width := 58.0
var green_center := Vector2(8, -356)
var green_radius := 15.0
var fringe_width := 2.0
var bunkers: Array[Vector3] = [Vector3(22, -248, 8), Vector3(-7, -347, 5), Vector3(21, -362, 4.5)]  # x, z, radius
var ponds: Array[Vector3] = [Vector3(26, -158, 13)]
var bounds := Rect2(-80, -400, 160, 430)  # x, z, width, depth of the playable area
var trees_seed := 7


func _init() -> void:
	tee = Vector3(0, 0, 0)
	tee.y = height(tee.x, tee.z)
	var pin_xz := green_center + Vector2(-3.0, 2.5)
	pin = Vector3(pin_xz.x, height(pin_xz.x, pin_xz.y), pin_xz.y)


func length_to_pin() -> float:
	return Vector2(pin.x - tee.x, pin.z - tee.z).length()


# --- Shape -------------------------------------------------------------------

func _base_height(x: float, z: float) -> float:
	var h := 4.0 * sin(z * 0.017) + 1.8 * cos(x * 0.045 + z * 0.006) + 0.0016 * x * x
	h += 0.8 * sin(x * 0.11 + 1.3) * sin(z * 0.05)
	return h


func _green_plane(x: float, z: float) -> float:
	var c := _base_height(green_center.x, green_center.y)
	# A gentle two-way tilt, back-left high, so putts break.
	return c + 0.022 * (x - green_center.x) * -1.0 + 0.012 * (z - green_center.y) * -1.0


func height(x: float, z: float) -> float:
	var h := _base_height(x, z)
	var dg := Vector2(x, z).distance_to(green_center)
	if dg < green_radius + 8.0:
		var t := 1.0 - smoothstep(green_radius, green_radius + 8.0, dg)
		h = lerpf(h, _green_plane(x, z), t)
	for b in bunkers:
		var d := Vector2(x, z).distance_to(Vector2(b.x, b.y))
		if d < b.z + 1.0:
			h -= 0.7 * (1.0 - smoothstep(b.z * 0.4, b.z + 1.0, d))
	for p in ponds:
		var d := Vector2(x, z).distance_to(Vector2(p.x, p.y))
		if d < p.z + 4.0:
			h -= 1.8 * (1.0 - smoothstep(p.z * 0.6, p.z + 4.0, d))
	# Flat tee box.
	var dt := Vector2(x, z).distance_to(Vector2(tee.x, tee.z))
	if dt < 7.0:
		h = lerpf(h, _base_height(0, 0), 1.0 - smoothstep(4.0, 7.0, dt))
	return h


func normal(x: float, z: float) -> Vector3:
	var e := 0.25
	var hx := height(x + e, z) - height(x - e, z)
	var hz := height(x, z + e) - height(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


func water_level(p: Vector3) -> float:
	return _base_height(p.x, p.y) - 0.9


func distance_to_centerline(x: float, z: float) -> float:
	var q := Vector2(x, z)
	var best := INF
	for i in centerline.size() - 1:
		var a := centerline[i]
		var b := centerline[i + 1]
		var ab := b - a
		var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, q.distance_to(a + ab * t))
	return best


func surface(x: float, z: float) -> Surface:
	if not bounds.has_point(Vector2(x, z)):
		return Surface.OUT
	var q := Vector2(x, z)
	for p in ponds:
		if q.distance_to(Vector2(p.x, p.y)) < p.z:
			return Surface.WATER
	for b in bunkers:
		if q.distance_to(Vector2(b.x, b.y)) < b.z:
			return Surface.SAND
	var dg := q.distance_to(green_center)
	if dg < green_radius:
		return Surface.GREEN
	if dg < green_radius + fringe_width:
		return Surface.FRINGE
	if q.distance_to(Vector2(tee.x, tee.z)) < 5.0:
		return Surface.TEE
	var dc := distance_to_centerline(x, z)
	if dc < fairway_half_width:
		return Surface.FAIRWAY
	if dc < rough_half_width:
		return Surface.ROUGH
	return Surface.OUT


static func surface_name(s: Surface) -> String:
	match s:
		Surface.FAIRWAY: return "Fairway"
		Surface.ROUGH: return "Rough"
		Surface.GREEN: return "Green"
		Surface.FRINGE: return "Fringe"
		Surface.SAND: return "Bunker"
		Surface.WATER: return "Water"
		Surface.OUT: return "Out of bounds"
		Surface.TEE: return "Tee"
	return ""


# --- Meshes --------------------------------------------------------------------

## Terrain as one vertex-coloured indexed grid mesh. Built straight from
## arrays so it generates fast on a low-power CPU.
func build_terrain_mesh(step := 1.25) -> ArrayMesh:
	var x0 := bounds.position.x - 40.0
	var z0 := bounds.position.y - 40.0
	var nx := int((bounds.size.x + 80.0) / step) + 1
	var nz := int((bounds.size.y + 80.0) / step) + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var heights := PackedFloat32Array()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	cols.resize(nx * nz)
	heights.resize(nx * nz)
	for iz in nz:
		for ix in nx:
			heights[iz * nx + ix] = height(x0 + ix * step, z0 + iz * step)
	for iz in nz:
		for ix in nx:
			var i := iz * nx + ix
			var x := x0 + ix * step
			var z := z0 + iz * step
			var hl := heights[iz * nx + maxi(ix - 1, 0)]
			var hr := heights[iz * nx + mini(ix + 1, nx - 1)]
			var hd := heights[maxi(iz - 1, 0) * nx + ix]
			var hu := heights[mini(iz + 1, nz - 1) * nx + ix]
			verts[i] = Vector3(x, heights[i], z)
			norms[i] = Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			cols[i] = _color_at(x, z).srgb_to_linear()  # vertex colours are linear
	var idx := PackedInt32Array()
	idx.resize((nx - 1) * (nz - 1) * 6)
	var k := 0
	for iz in nz - 1:
		for ix in nx - 1:
			var a := iz * nx + ix
			var b := a + 1
			var c := a + nx
			var d := c + 1
			idx[k] = a; idx[k + 1] = b; idx[k + 2] = d
			idx[k + 3] = a; idx[k + 4] = d; idx[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _color_at(x: float, z: float) -> Color:
	var s := surface(x, z)
	var c: Color = SURFACE_COLORS[s]
	if s == Surface.FAIRWAY:
		# Mowing stripes.
		var stripe := int(floor(-z / 8.0)) % 2
		c = c.lightened(0.05) if stripe == 0 else c.darkened(0.04)
	return c


## Simple cone trees along the rough edges, as one MultiMesh (one draw call).
func build_trees() -> MultiMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = trees_seed
	var xforms: Array[Transform3D] = []
	var attempts := 0
	while xforms.size() < 220 and attempts < 5000:
		attempts += 1
		var x := rng.randf_range(bounds.position.x - 30.0, bounds.end.x + 30.0)
		var z := rng.randf_range(bounds.position.y - 20.0, 10.0)
		var dc := distance_to_centerline(x, z)
		if dc < fairway_half_width + 14.0:
			continue
		if Vector2(x, z).distance_to(green_center) < green_radius + 14.0:
			continue
		var sc := rng.randf_range(0.8, 1.5)
		var t := Transform3D(Basis().scaled(Vector3(sc, sc * rng.randf_range(0.9, 1.3), sc)), Vector3(x, height(x, z), z))
		xforms.append(t)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 2.6
	cone.height = 9.0
	cone.radial_segments = 7
	cone.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.27, 0.12)
	mat.roughness = 1.0
	cone.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	mm.instance_count = xforms.size()
	for i in xforms.size():
		var t := xforms[i]
		t.origin.y += 4.5 * t.basis.get_scale().y
		mm.set_instance_transform(i, t)
	return mm
