extends SceneTree
## Headless checks for the ball model. Run:
##   godot --headless -s tests/test_physics.gd
## Prints carry and total distance per club and fails on numbers far from real golf.

func _init() -> void:
	var course := Course.new()
	var flat := FlatCourse.new()
	var failures := 0
	# Rough real-world carry ranges (metres) for an average-to-good amateur.
	var expected := {
		"Driver": [210.0, 260.0], "3 Wood": [190.0, 235.0], "5 Iron": [160.0, 195.0],
		"7 Iron": [135.0, 170.0], "9 Iron": [110.0, 145.0], "Wedge": [95.0, 125.0], "Sand Wedge": [65.0, 95.0],
	}
	print("club        carry   total   apex   time")
	for i in Clubs.count():
		if Clubs.is_putter(i):
			continue
		var c := Clubs.get_club(i)
		var l := Clubs.launch(i, 1.0, 0.0, 0.0)
		var r := BallSim.simulate(flat, Vector3.ZERO, l.velocity, l.spin)
		var carry := Vector2(r.carry_point.x, r.carry_point.z).length()
		var total := Vector2(r.rest.x, r.rest.z).length()
		print("%-10s %6.1f  %6.1f  %5.1f  %5.1f" % [c.name, carry, total, r.apex, r.time])
		var e: Array = expected[c.name]
		if carry < e[0] or carry > e[1]:
			print("  FAIL: carry outside %s" % [e])
			failures += 1
		if total < carry - 5.0:
			print("  FAIL: ball rolled far backwards")
			failures += 1

	# Slice: sidespin should curve the ball right by a believable amount.
	var sl := Clubs.launch(0, 1.0, 0.0, -150.0)
	var rs := BallSim.simulate(flat, Vector3.ZERO, sl.velocity, sl.spin)
	print("driver with slice spin: lands %.1f m right" % rs.carry_point.x)
	if rs.carry_point.x < 10.0 or rs.carry_point.x > 60.0:
		print("  FAIL: slice curve out of range")
		failures += 1

	# Putting on a flat green: stimp-like roll distance.
	var pv := Vector3(0, 0, -1.83)
	var rp := BallSim.simulate(flat, Vector3.ZERO, pv, Vector3.ZERO)
	var putt_len := Vector2(rp.rest.x, rp.rest.z).length()
	print("1.83 m/s putt on flat green rolls %.2f m (stimp 10 = 3.05 m)" % putt_len)
	if putt_len < 2.3 or putt_len > 3.8:
		print("  FAIL: green speed off")
		failures += 1

	# The real hole: a drive from the tee should stay on the map and end at rest.
	var ld := Clubs.launch(0, 1.0, 0.0, 0.0)
	var rh := BallSim.simulate(course, course.tee, ld.velocity, ld.spin)
	print("drive on hole 1 ends on %s, %.0f m from tee, state %d" % [Course.surface_name(course.surface(rh.rest.x, rh.rest.z)), course.tee.distance_to(rh.rest), rh.state])
	if rh.state == BallSim.State.AIR or rh.state == BallSim.State.ROLL:
		print("  FAIL: ball never came to rest")
		failures += 1
	print("hole length to pin: %.0f m" % course.length_to_pin())

	# Terrain mesh builds in reasonable time.
	var t0 := Time.get_ticks_msec()
	var m := course.build_terrain_mesh()
	print("terrain mesh: %d verts in %d ms" % [m.surface_get_array_len(0), Time.get_ticks_msec() - t0])

	print("RESULT: %s" % ("PASS" if failures == 0 else "%d FAILURE(S)" % failures))
	quit(1 if failures > 0 else 0)


## A flat, all-green course for clean distance numbers.
class FlatCourse extends Course:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP

	func surface(_x: float, _z: float) -> Course.Surface:
		return Course.Surface.GREEN
