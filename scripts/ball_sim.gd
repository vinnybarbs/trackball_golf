class_name BallSim
extends RefCounted
## Golf ball flight and roll model.
##
## Runs on its own fixed substep so shots play out the same on any frame rate.
## Units: metres, seconds, radians. Godot axes: +Y up, the hole runs along -Z.

enum State { AIR, ROLL, REST, HOLED, WATER, OUT }

const RADIUS := 0.02135
const MASS := 0.04593
const AREA := PI * RADIUS * RADIUS
const AIR_DENSITY := 1.225
const GRAVITY := Vector3(0.0, -9.81, 0.0)
const SUBSTEP := 1.0 / 240.0
const CUP_RADIUS := 0.054
const MAX_CUP_SPEED := 1.6     # faster than this and the ball lips out
const SPIN_DECAY_PER_S := 0.04
const BOUNCE_TO_ROLL_SPEED := 1.8  # normal speed below which a landing turns into a roll

var course: Course
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var spin := Vector3.ZERO   # angular velocity, rad/s
var wind := Vector3.ZERO
var state: State = State.REST
var time_in_air := 0.0
var carry_point := Vector3.ZERO  # first landing spot of the current shot
var landed := false
var max_height := 0.0

var _accum := 0.0


func _init(c: Course) -> void:
	course = c


func place(p: Vector3) -> void:
	pos = Vector3(p.x, course.height(p.x, p.z) + RADIUS, p.z)
	vel = Vector3.ZERO
	spin = Vector3.ZERO
	state = State.REST


func launch(velocity: Vector3, angular: Vector3) -> void:
	vel = velocity
	spin = angular
	time_in_air = 0.0
	landed = false
	max_height = pos.y
	carry_point = pos
	_accum = 0.0
	# A putt (or any launch with no lift) starts on the ground.
	state = State.ROLL if velocity.y <= 0.01 else State.AIR


func is_moving() -> bool:
	return state == State.AIR or state == State.ROLL


## Advance by a frame's delta, in fixed substeps.
func advance(delta: float) -> void:
	_accum += delta
	while _accum >= SUBSTEP and is_moving():
		_accum -= SUBSTEP
		step(SUBSTEP)


func step(dt: float) -> void:
	match state:
		State.AIR:
			_step_air(dt)
		State.ROLL:
			_step_roll(dt)


func _step_air(dt: float) -> void:
	time_in_air += dt
	var rel := vel - wind
	var speed := rel.length()
	var acc := GRAVITY
	if speed > 0.01:
		var s := RADIUS * spin.length() / speed  # spin parameter
		var cd := 0.21 + 0.25 * s
		var cl := clampf(0.04 + 1.35 * s, 0.0, 0.32)
		acc += -0.5 * AIR_DENSITY * cd * AREA * speed * rel / MASS
		var lift_dir := spin.cross(rel)
		if lift_dir.length_squared() > 1e-9:
			acc += 0.5 * AIR_DENSITY * cl * AREA * speed * speed / MASS * lift_dir.normalized()
	vel += acc * dt
	pos += vel * dt
	spin *= 1.0 - SPIN_DECAY_PER_S * dt
	max_height = maxf(max_height, pos.y)

	var ground := course.height(pos.x, pos.z) + RADIUS
	if pos.y <= ground:
		pos.y = ground
		_impact()


func _impact() -> void:
	var surf := course.surface(pos.x, pos.z)
	if not landed:
		landed = true
		carry_point = pos
	if surf == Course.Surface.WATER:
		state = State.WATER
		return
	if surf == Course.Surface.OUT:
		state = State.OUT
		return

	var n := course.normal(pos.x, pos.z)
	var vn := vel.dot(n)
	if vn >= 0.0:
		return
	var props: Dictionary = Course.SURFACE_PROPS[surf]
	var vt := vel - n * vn

	if -vn > BOUNCE_TO_ROLL_SPEED:
		# Backspin bites on landing and checks the ball (or spins it back on a green).
		if vt.length() > 0.01:
			var back_axis := vt.cross(n).normalized()
			var backspin := spin.dot(back_axis)
			var bite: float = props.bite * backspin * RADIUS
			var new_len := clampf(vt.length() * (1.0 - props.bounce_friction) - bite, -1.2, vt.length())
			vt = vt.normalized() * new_len
		vel = vt + n * (-vn * props.restitution)
		spin *= 0.35
	else:
		vel = vt
		spin = Vector3.ZERO
		state = State.ROLL
	_check_cup()


func _step_roll(dt: float) -> void:
	var surf := course.surface(pos.x, pos.z)
	if surf == Course.Surface.WATER:
		state = State.WATER
		return
	if surf == Course.Surface.OUT:
		state = State.OUT
		return
	var props: Dictionary = Course.SURFACE_PROPS[surf]
	var n := course.normal(pos.x, pos.z)
	vel -= n * vel.dot(n)
	var g_slope := GRAVITY - n * GRAVITY.dot(n)
	var slope_acc := g_slope * (5.0 / 7.0)  # rolling sphere
	var speed := vel.length()
	var friction_acc: float = props.rolling * 9.81 * n.y

	if speed < 0.04 and slope_acc.length() <= friction_acc * 1.15:
		vel = Vector3.ZERO
		state = State.REST
		return

	var acc := slope_acc
	if speed > 1e-4:
		acc -= vel / speed * friction_acc
	var new_vel := vel + acc * dt
	# Friction can stop the ball but never push it backwards on its own.
	if speed > 1e-4 and new_vel.dot(vel) < 0.0 and slope_acc.length() <= friction_acc:
		new_vel = Vector3.ZERO
	vel = new_vel
	pos += vel * dt
	pos.y = course.height(pos.x, pos.z) + RADIUS
	_check_cup()


func _check_cup() -> void:
	var d := Vector2(pos.x - course.pin.x, pos.z - course.pin.z).length()
	if d < CUP_RADIUS and vel.length() < MAX_CUP_SPEED:
		state = State.HOLED
		vel = Vector3.ZERO
		pos = Vector3(course.pin.x, course.pin.y - 0.05, course.pin.z)


## Simulate a shot from scratch and return where it ends up. Used for the
## aiming marker and for tests. Does not touch this ball's state.
static func simulate(c: Course, from: Vector3, velocity: Vector3, angular: Vector3, w := Vector3.ZERO, max_time := 30.0) -> Dictionary:
	var b := BallSim.new(c)
	b.place(from)
	b.wind = w
	b.launch(velocity, angular)
	var t := 0.0
	while b.is_moving() and t < max_time:
		b.step(SUBSTEP)
		t += SUBSTEP
	return {
		"carry_point": b.carry_point,
		"rest": b.pos,
		"state": b.state,
		"apex": b.max_height - from.y,
		"time": t,
	}
