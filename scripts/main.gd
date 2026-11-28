extends Node3D
## Game loop for the swing prototype: one hole, aim, swing, fly, putt, hole out.

enum Mode { AIM, FLIGHT, RESULT, HOLED, OVERVIEW }

const BALL_VISUAL_SCALE := 2.5   # real ball size is too small to see from the camera
const AIM_STEP := 0.5            # degrees per frame while an aim button is held
const TRACKBALL_AIM_GAIN := 0.0006
const ENGLISH_WINDOW := 1.2      # seconds after launch when the trackball can add spin
const KEY_CHARGE_TIME := 1.0     # seconds to charge a 100% swing on a button

var course: Course
var ball: BallSim
var swing := Swing.new()
var settings := GameSettings.new()
var hud: Hud

var mode: Mode = Mode.AIM
var strokes := 0
var club := 0
var heading := 0.0
var wind := Vector3.ZERO
var last_lie := Vector3.ZERO
var result_timer := 0.0
var key_charge := -1.0
var club_carries: Array[float] = []

var camera: Camera3D
var ball_node: MeshInstance3D
var marker: MeshInstance3D
var tracer_mesh := ImmediateMesh.new()
var tracer_points: PackedVector3Array = []
var tracer_timer := 0.0
var _marker_dirty := true
var _marker_cooldown := 0.0

var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	settings.load_settings()
	_apply_settings()
	_setup_input()
	course = Course.new()
	ball = BallSim.new(course)
	_compute_club_carries()
	_build_world()
	swing.swung.connect(_on_swung)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_start_hole()


# --- Setup ---------------------------------------------------------------------

func _apply_settings() -> void:
	swing.full_speed = settings.full_speed
	swing.invert_y = settings.invert_y
	swing.invert_x = settings.invert_x


func _add_action(action: String, keys: Array, buttons: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in buttons:
		var j := InputEventJoypadButton.new()
		j.button_index = b
		InputMap.action_add_event(action, j)


## Default controls. Keys match common arcade encoder defaults (button 1 = Left
## Ctrl, button 2 = Left Alt, button 3 = Space, start = 1) plus a gamepad.
func _setup_input() -> void:
	_add_action("swing_button", [KEY_SPACE], [JOY_BUTTON_A])
	_add_action("confirm", [KEY_ENTER, KEY_KP_ENTER, KEY_1, KEY_CTRL], [JOY_BUTTON_START, JOY_BUTTON_B])
	_add_action("club_next", [KEY_ALT, KEY_E, KEY_UP], [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_DPAD_UP])
	_add_action("club_prev", [KEY_Q, KEY_DOWN], [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_DPAD_DOWN])
	_add_action("aim_left", [KEY_LEFT, KEY_A], [JOY_BUTTON_DPAD_LEFT])
	_add_action("aim_right", [KEY_RIGHT, KEY_D], [JOY_BUTTON_DPAD_RIGHT])
	_add_action("overview", [KEY_V, KEY_2], [JOY_BUTTON_Y])
	_add_action("quit", [KEY_ESCAPE], [])
	_add_action("debug", [KEY_F1], [])
	_add_action("sens_down", [KEY_F2], [])
	_add_action("sens_up", [KEY_F3], [])
	_add_action("invert_y", [KEY_F4], [])


func _compute_club_carries() -> void:
	var flat := FlatCourse.new()
	club_carries.clear()
	for i in Clubs.count():
		if Clubs.is_putter(i):
			club_carries.append(0.0)
			continue
		var l := Clubs.launch(i, 1.0, 0.0, 0.0)
		var r := BallSim.simulate(flat, Vector3.ZERO, l.velocity, l.spin, Vector3.ZERO, 12.0)
		club_carries.append(Vector2(r.carry_point.x, r.carry_point.z).length())


func _build_world() -> void:
	# Sky and light.
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.48, 0.82)
	sky_mat.sky_horizon_color = Color(0.72, 0.82, 0.92)
	# Below the horizon, match the far hills so the edge of the map doesn't show.
	sky_mat.ground_horizon_color = Color(0.2, 0.33, 0.17)
	sky_mat.ground_bottom_color = Color(0.13, 0.25, 0.11)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 0.95
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)

	# Terrain.
	var terrain := MeshInstance3D.new()
	terrain.mesh = course.build_terrain_mesh()
	var tmat := StandardMaterial3D.new()
	tmat.vertex_color_use_as_albedo = true
	tmat.roughness = 1.0
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	terrain.material_override = tmat
	add_child(terrain)

	# Water.
	for p in course.ponds:
		var water := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = p.z + 2.5
		disc.bottom_radius = p.z + 2.5
		disc.height = 0.05
		disc.radial_segments = 40
		var wmat := StandardMaterial3D.new()
		wmat.albedo_color = Course.SURFACE_COLORS[Course.Surface.WATER]
		wmat.metallic = 0.0
		wmat.roughness = 0.35
		disc.material = wmat
		water.mesh = disc
		water.position = Vector3(p.x, course.height(p.x, p.y) + 1.1, p.y)
		add_child(water)

	# Trees.
	var trees := MultiMeshInstance3D.new()
	trees.multimesh = course.build_trees()
	add_child(trees)

	# Pin: cup, pole and flag.
	var cup := MeshInstance3D.new()
	var cup_mesh := CylinderMesh.new()
	cup_mesh.top_radius = BallSim.CUP_RADIUS
	cup_mesh.bottom_radius = BallSim.CUP_RADIUS
	cup_mesh.height = 0.02
	var cup_mat := StandardMaterial3D.new()
	cup_mat.albedo_color = Color(0.05, 0.05, 0.05)
	cup_mesh.material = cup_mat
	cup.mesh = cup_mesh
	cup.position = course.pin + Vector3(0, 0.005, 0)
	add_child(cup)
	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.015
	pole_mesh.bottom_radius = 0.015
	pole_mesh.height = 2.4
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.95, 0.95, 0.95)
	pole_mesh.material = pole_mat
	pole.mesh = pole_mesh
	pole.position = course.pin + Vector3(0, 1.2, 0)
	add_child(pole)
	var flag := MeshInstance3D.new()
	var flag_mesh := BoxMesh.new()
	flag_mesh.size = Vector3(0.6, 0.4, 0.01)
	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = Color(0.95, 0.75, 0.1)
	flag_mesh.material = flag_mat
	flag.mesh = flag_mesh
	flag.position = course.pin + Vector3(0.3, 2.2, 0)
	add_child(flag)

	# Ball.
	ball_node = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = BallSim.RADIUS * BALL_VISUAL_SCALE
	sphere.height = BallSim.RADIUS * BALL_VISUAL_SCALE * 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var ball_mat := StandardMaterial3D.new()
	ball_mat.albedo_color = Color(0.98, 0.98, 0.98)
	ball_mat.emission_enabled = true
	ball_mat.emission = Color(0.3, 0.3, 0.3)
	sphere.material = ball_mat
	ball_node.mesh = sphere
	add_child(ball_node)

	# Aim marker: where a full swing with this club lands, ignoring wind.
	marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 2.2
	ring.outer_radius = 2.8
	ring.rings = 24
	ring.ring_segments = 4
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(1, 1, 1, 0.7)
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material = mmat
	marker.mesh = ring
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)

	# Shot tracer.
	var tracer := MeshInstance3D.new()
	tracer.mesh = tracer_mesh
	var trmat := StandardMaterial3D.new()
	trmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	trmat.albedo_color = Color(1.0, 0.95, 0.6)
	tracer.material_override = trmat
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracer)

	camera = Camera3D.new()
	camera.fov = 60.0
	camera.far = 1500.0
	add_child(camera)

	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	layer.add_child(hud)
	hud.hole_name = course.name
	hud.par = course.par


# --- Hole flow -------------------------------------------------------------------

func _start_hole() -> void:
	strokes = 0
	var ws := rng.randf_range(0.0, 7.0)
	var wa := rng.randf_range(0.0, TAU)
	wind = Vector3(sin(wa), 0, cos(wa)) * ws
	ball.wind = wind
	ball.place(course.tee)
	_clear_tracer()
	_begin_aim()


func _begin_aim() -> void:
	mode = Mode.AIM
	swing.reset()
	key_charge = -1.0
	last_lie = ball.pos
	heading = _heading_to(course.pin)
	club = _auto_club()
	_marker_dirty = true
	hud.message = ""
	hud.sub_message = ""
	hud.hint = "Roll back, then roll forward to swing    Aim: arrows    Club: button 2 / 3    View: V"
	_snap_camera()


func _heading_to(p: Vector3) -> float:
	var d := p - ball.pos
	return atan2(-d.x, -d.z)


func _dist_to_pin() -> float:
	return Vector2(course.pin.x - ball.pos.x, course.pin.z - ball.pos.z).length()


func _lie() -> Course.Surface:
	return course.surface(ball.pos.x, ball.pos.z)


func _auto_club() -> int:
	var lie := _lie()
	if lie == Course.Surface.GREEN or (lie == Course.Surface.FRINGE and _dist_to_pin() < 25.0):
		return Clubs.PUTTER
	var d := _dist_to_pin()
	var best := Clubs.PUTTER - 1
	for i in range(Clubs.PUTTER - 1, -1, -1):
		best = i
		if club_carries[i] >= d * 0.98:
			break
	# Never a driver off the deck in the rough or sand.
	if best == 0 and lie != Course.Surface.TEE:
		best = 1
	return best


func _on_swung(power: float, angle: float, _peak: float) -> void:
	if mode != Mode.AIM:
		return
	_hit(power, angle)


func _hit(power: float, angle: float) -> void:
	var props: Dictionary = Course.SURFACE_PROPS[_lie()]
	var lie_speed: float = props.lie_speed
	var lie_spin: float = props.lie_spin
	if Clubs.is_putter(club):
		lie_speed = 1.0
	# Sand wedge plays well out of bunkers.
	if club == 6 and _lie() == Course.Surface.SAND:
		lie_speed = 0.9
	# Overswinging past 100% exaggerates any error.
	var err := angle * (1.0 + maxf(power - 1.0, 0.0) * 6.0)
	var start_dir := heading + err * 0.25 * -1.0
	var sidespin := 0.0
	if not Clubs.is_putter(club):
		sidespin = clampf(-err * 220.0, -130.0, 130.0)
	else:
		start_dir = heading - err * 0.15
	var l := Clubs.launch(club, power, start_dir, sidespin, lie_speed, lie_spin)
	strokes += 1
	ball.launch(l.velocity, l.spin)
	hud.power = power
	hud.angle = angle
	hud.hint = ""
	mode = Mode.FLIGHT
	_clear_tracer()
	marker.visible = false


func _finish_shot() -> void:
	var s := ball.state
	match s:
		BallSim.State.HOLED:
			mode = Mode.HOLED
			hud.message = _score_name(strokes - course.par)
			hud.sub_message = "Holed in %d" % strokes
			hud.hint = "Press start or swing to play again"
			return
		BallSim.State.WATER:
			strokes += 1
			hud.message = "Water"
			hud.sub_message = "+1 penalty, replay from the last spot"
			ball.place(last_lie)
		BallSim.State.OUT:
			strokes += 1
			hud.message = "Out of bounds"
			hud.sub_message = "+1 penalty, replay from the last spot"
			ball.place(last_lie)
		_:
			var carry := Vector2(ball.carry_point.x - last_lie.x, ball.carry_point.z - last_lie.z).length()
			var total := Vector2(ball.pos.x - last_lie.x, ball.pos.z - last_lie.z).length()
			hud.message = Course.surface_name(_lie())
			if Clubs.is_putter(club):
				hud.sub_message = "%.1f m to the hole" % _dist_to_pin()
			else:
				hud.sub_message = "Carry %.0f m    Total %.0f m" % [carry, total]
	mode = Mode.RESULT
	result_timer = 1.6


func _score_name(diff: int) -> String:
	if strokes == 1:
		return "Hole in one!"
	match diff:
		-3: return "Albatross!"
		-2: return "Eagle!"
		-1: return "Birdie!"
		0: return "Par"
		1: return "Bogey"
		2: return "Double bogey"
	return "+%d" % diff


# --- Frame loop ------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var rel: Vector2 = event.relative
		if mode == Mode.AIM:
			swing.feed(rel)
		elif mode == Mode.FLIGHT:
			_apply_english(rel)
		elif mode == Mode.HOLED and rel.y < -80.0:
			_start_hole()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _apply_english(rel: Vector2) -> void:
	if ball.state != BallSim.State.AIR or ball.time_in_air > ENGLISH_WINDOW:
		return
	var r := rel
	if settings.invert_y:
		r.y = -r.y
	if settings.invert_x:
		r.x = -r.x
	var h_vel := Vector3(ball.vel.x, 0, ball.vel.z)
	if h_vel.length() < 1.0:
		return
	var dir := h_vel.normalized()
	var back_axis := Vector3.UP.cross(dir).normalized() * -1.0
	# Rolling right curves the ball right; rolling back adds backspin.
	ball.spin += Vector3.UP * (-r.x * 0.03)
	ball.spin += back_axis * (r.y * 0.08)
	var side := clampf(ball.spin.y, -150.0, 150.0)
	ball.spin.y = side


func _process(delta: float) -> void:
	_handle_global_keys()
	match mode:
		Mode.AIM:
			_process_aim(delta)
		Mode.OVERVIEW:
			if Input.is_action_just_pressed("overview") or Input.is_action_just_pressed("confirm"):
				mode = Mode.AIM
				_snap_camera()
		Mode.FLIGHT:
			ball.advance(delta)
			_update_tracer(delta)
			if not ball.is_moving():
				_finish_shot()
		Mode.RESULT:
			result_timer -= delta
			if result_timer <= 0.0:
				_begin_aim()
		Mode.HOLED:
			if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("swing_button"):
				_start_hole()
	ball_node.position = ball.pos + Vector3(0, BallSim.RADIUS * (BALL_VISUAL_SCALE - 1.0), 0)
	_update_camera(delta)
	_update_hud()


func _process_aim(delta: float) -> void:
	var moved := swing.update(delta)
	if swing.phase == Swing.Phase.READY and absf(moved.x) > absf(moved.y) * 2.0:
		heading -= moved.x * TRACKBALL_AIM_GAIN
		_marker_dirty = true
	if Input.is_action_pressed("aim_left"):
		heading += deg_to_rad(AIM_STEP)
		_marker_dirty = true
	if Input.is_action_pressed("aim_right"):
		heading -= deg_to_rad(AIM_STEP)
		_marker_dirty = true
	if Input.is_action_just_pressed("club_next"):
		club = (club + 1) % Clubs.count()
		_marker_dirty = true
	if Input.is_action_just_pressed("club_prev"):
		club = (club - 1 + Clubs.count()) % Clubs.count()
		_marker_dirty = true
	if Input.is_action_just_pressed("overview"):
		mode = Mode.OVERVIEW
		return

	# Button swing for testing without a trackball: hold to charge, release to hit.
	if Input.is_action_just_pressed("swing_button"):
		key_charge = 0.0
	if key_charge >= 0.0:
		if Input.is_action_pressed("swing_button"):
			key_charge = minf(key_charge + delta / KEY_CHARGE_TIME, 1.15)
		else:
			var p := maxf(key_charge, 0.05)
			key_charge = -1.0
			_hit(p, 0.0)
			return

	_marker_cooldown -= delta
	if _marker_dirty and _marker_cooldown <= 0.0:
		_marker_cooldown = 0.12  # the preview sim is not free on a low-power CPU
		_update_marker()


func _handle_global_keys() -> void:
	if Input.is_action_just_pressed("quit"):
		settings.save_settings()
		get_tree().quit()
	if Input.is_action_just_pressed("debug"):
		settings.show_debug = not settings.show_debug
		settings.save_settings()
	if Input.is_action_just_pressed("sens_down"):
		settings.full_speed *= 1.05   # needs a faster roll for full power
		_apply_settings()
		settings.save_settings()
	if Input.is_action_just_pressed("sens_up"):
		settings.full_speed /= 1.05
		_apply_settings()
		settings.save_settings()
	if Input.is_action_just_pressed("invert_y"):
		settings.invert_y = not settings.invert_y
		_apply_settings()
		settings.save_settings()


func _update_marker() -> void:
	_marker_dirty = false
	if Clubs.is_putter(club):
		marker.visible = false
		return
	var props: Dictionary = Course.SURFACE_PROPS[_lie()]
	var l := Clubs.launch(club, 1.0, heading, 0.0, props.lie_speed, props.lie_spin)
	var r := BallSim.simulate(course, ball.pos, l.velocity, l.spin, Vector3.ZERO, 12.0)
	var p: Vector3 = r.carry_point
	marker.position = Vector3(p.x, course.height(p.x, p.z) + 0.15, p.z)
	marker.visible = true


# --- Camera ------------------------------------------------------------------------

func _aim_camera_transform() -> Transform3D:
	var dir := Vector3(0, 0, -1).rotated(Vector3.UP, heading)
	var putting := Clubs.is_putter(club)
	var back := 3.2 if putting else 6.5
	var up := 1.3 if putting else 2.3
	var look_ahead := 5.0 if putting else 40.0
	var pos := ball.pos - dir * back + Vector3.UP * up
	pos.y = maxf(pos.y, course.height(pos.x, pos.z) + 1.0)
	var target := ball.pos + dir * look_ahead + Vector3.UP * (0.0 if putting else 2.0)
	return Transform3D(Basis(), pos).looking_at(target, Vector3.UP)


func _overview_transform() -> Transform3D:
	var mid := (ball.pos + course.pin) * 0.5
	var span := ball.pos.distance_to(course.pin)
	var dir := Vector3(0, 0, -1).rotated(Vector3.UP, _heading_to(course.pin))
	var pos := mid - dir * span * 0.25 + Vector3.UP * maxf(span * 0.75, 40.0)
	return Transform3D(Basis(), pos).looking_at(mid, Vector3.UP)


func _snap_camera() -> void:
	camera.global_transform = _aim_camera_transform()


func _update_camera(delta: float) -> void:
	var target: Transform3D
	var rate := 6.0
	match mode:
		Mode.AIM:
			target = _aim_camera_transform()
			rate = 12.0
		Mode.OVERVIEW:
			target = _overview_transform()
			rate = 4.0
		_:
			var h_vel := Vector3(ball.vel.x, 0, ball.vel.z)
			var dir := h_vel.normalized() if h_vel.length() > 0.5 else Vector3(0, 0, -1).rotated(Vector3.UP, heading)
			var back := 12.0 if ball.state == BallSim.State.AIR else 6.0
			var pos := ball.pos - dir * back + Vector3.UP * 3.5
			pos.y = maxf(pos.y, course.height(pos.x, pos.z) + 1.5)
			target = Transform3D(Basis(), pos).looking_at(ball.pos, Vector3.UP)
			rate = 4.0
	var t := 1.0 - exp(-rate * delta)
	camera.global_transform = camera.global_transform.interpolate_with(target, t)


# --- Tracer ------------------------------------------------------------------------

func _clear_tracer() -> void:
	tracer_points.clear()
	tracer_mesh.clear_surfaces()


func _update_tracer(delta: float) -> void:
	if ball.state != BallSim.State.AIR:
		return
	tracer_timer -= delta
	if tracer_timer > 0.0:
		return
	tracer_timer = 0.03
	tracer_points.append(ball.pos)
	if tracer_points.size() < 2:
		return
	tracer_mesh.clear_surfaces()
	tracer_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in tracer_points:
		tracer_mesh.surface_add_vertex(p)
	tracer_mesh.surface_end()


# --- HUD -----------------------------------------------------------------------------

func _update_hud() -> void:
	var c := Clubs.get_club(club)
	hud.strokes = strokes
	hud.club_name = c.name
	hud.club_carry = club_carries[club] if not Clubs.is_putter(club) else 0.0
	if Clubs.is_putter(club):
		hud.club_carry = 0.0
	hud.to_pin = _dist_to_pin()
	hud.lie = Course.surface_name(_lie())
	hud.wind_speed = wind.length()
	var wind_heading := atan2(-wind.x, -wind.z)
	hud.wind_rel_angle = -(wind_heading - heading)
	if mode == Mode.AIM:
		hud.backswing = swing.backswing_amount if key_charge < 0.0 else key_charge / 1.15
	else:
		hud.backswing = 0.0
	if settings.show_debug:
		hud.debug_lines = PackedStringArray([
			"FPS %d" % Engine.get_frames_per_second(),
			"Last swing peak: %.0f counts/s" % swing.last_speed,
			"Full power at: %.0f counts/s (F2/F3)" % settings.full_speed,
			"Invert Y: %s (F4)" % ("on" if settings.invert_y else "off"),
			"Swing phase: %s" % Swing.Phase.keys()[swing.phase],
		])
	else:
		hud.debug_lines = PackedStringArray()


## Flat ground for measuring club distances.
class FlatCourse extends Course:
	func height(_x: float, _z: float) -> float:
		return 0.0

	func normal(_x: float, _z: float) -> Vector3:
		return Vector3.UP

	func surface(_x: float, _z: float) -> Course.Surface:
		return Course.Surface.FAIRWAY
