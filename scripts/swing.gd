class_name Swing
extends RefCounted
## Turns raw trackball motion into a golf swing.
##
## Roll the ball toward you (backswing), then roll it forward hard (the shot).
## Forward roll speed sets power. The sideways drift of the forward roll sets
## the start line and the curve. Units are raw mouse counts.

signal swung(power: float, angle: float, peak_speed: float)

enum Phase { READY, BACKSWING, FORWARD }

## Counts per second that equal a 100% swing. Tuned per cabinet in settings.
var full_speed := 9000.0
var invert_y := false
var invert_x := false

const BACK_START_SPEED := 600.0    # counts/s toward the player to start a backswing
const MIN_BACK_DIST := 120.0       # counts of backswing before a forward roll counts
const FORWARD_START_SPEED := 800.0
const STROKE_LENGTH := 700.0       # counts of forward roll that make up the measured stroke
const IDLE_RESET := 1.2            # seconds of no motion before a half-started swing resets

var phase: Phase = Phase.READY
var back_dist := 0.0
var fwd_dist := 0.0
var fwd_side := 0.0
var _speeds: Array[float] = []
var _idle := 0.0
var _pending := Vector2.ZERO
var last_power := 0.0
var last_angle := 0.0
var last_speed := 0.0
## Live backswing fraction for the HUD, 0..1.
var backswing_amount := 0.0


func feed(relative: Vector2) -> void:
	var r := relative
	if invert_y:
		r.y = -r.y
	if invert_x:
		r.x = -r.x
	_pending += r


func reset() -> void:
	phase = Phase.READY
	back_dist = 0.0
	fwd_dist = 0.0
	fwd_side = 0.0
	_speeds.clear()
	_idle = 0.0
	_pending = Vector2.ZERO
	backswing_amount = 0.0


## Call once per frame with the frame delta. Returns the motion consumed this
## frame so the caller can use small sideways moves for aiming when READY.
func update(delta: float) -> Vector2:
	var m := _pending
	_pending = Vector2.ZERO
	if delta <= 0.0:
		return m
	# +y = ball rolled toward the player (cursor moves down).
	var vy := m.y / delta
	var moving := m.length() > 0.5
	_idle = 0.0 if moving else _idle + delta

	match phase:
		Phase.READY:
			if vy > BACK_START_SPEED:
				phase = Phase.BACKSWING
				back_dist = m.y
		Phase.BACKSWING:
			if m.y > 0.0:
				back_dist += m.y
			backswing_amount = clampf(back_dist / 1500.0, 0.0, 1.0)
			if -vy > FORWARD_START_SPEED and back_dist >= MIN_BACK_DIST:
				phase = Phase.FORWARD
				fwd_dist = 0.0
				fwd_side = 0.0
				_speeds.clear()
				_forward_sample(m, delta)
			elif _idle > IDLE_RESET:
				reset()
		Phase.FORWARD:
			if m.y < 0.0:
				_forward_sample(m, delta)
			# Ends at full stroke length, when the roll reverses, or after a short pause
			# (a missing frame of input alone does not end it).
			if fwd_dist >= STROKE_LENGTH or (m.y > 0.0 and _speeds.size() >= 2) or _idle > 0.1:
				_finish()
	return m


func _forward_sample(m: Vector2, delta: float) -> void:
	fwd_dist += -m.y
	fwd_side += m.x
	_speeds.append(m.length() / delta)


func _finish() -> void:
	if _speeds.is_empty():
		reset()
		return
	var sorted := _speeds.duplicate()
	sorted.sort()
	# Average of the fastest few frames: robust against one noisy frame.
	var n := mini(3, sorted.size())
	var peak := 0.0
	for i in n:
		peak += sorted[sorted.size() - 1 - i]
	peak /= n
	var power := clampf(peak / full_speed, 0.05, 1.15)
	var angle := clampf(atan2(fwd_side, maxf(fwd_dist, 1.0)), -0.6, 0.6)
	last_power = power
	last_angle = angle
	last_speed = peak
	reset()
	swung.emit(power, angle, peak)
