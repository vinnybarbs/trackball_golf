class_name Clubs
extends RefCounted
## Club set. ball_speed is metres/second at a full (100%) swing.

const SET := [
	{"name": "Driver", "short": "1W", "ball_speed": 71.0, "launch_deg": 11.0, "spin_rpm": 2600.0},
	{"name": "3 Wood", "short": "3W", "ball_speed": 66.0, "launch_deg": 12.5, "spin_rpm": 3500.0},
	{"name": "5 Iron", "short": "5I", "ball_speed": 58.0, "launch_deg": 15.0, "spin_rpm": 5200.0},
	{"name": "7 Iron", "short": "7I", "ball_speed": 52.0, "launch_deg": 18.5, "spin_rpm": 6600.0},
	{"name": "9 Iron", "short": "9I", "ball_speed": 46.0, "launch_deg": 23.0, "spin_rpm": 8000.0},
	{"name": "Wedge", "short": "PW", "ball_speed": 41.0, "launch_deg": 27.0, "spin_rpm": 9000.0},
	{"name": "Sand Wedge", "short": "SW", "ball_speed": 34.0, "launch_deg": 33.0, "spin_rpm": 9800.0},
	{"name": "Putter", "short": "PT", "ball_speed": 9.0, "launch_deg": 0.0, "spin_rpm": 0.0},
]

const PUTTER := 7


static func count() -> int:
	return SET.size()


static func get_club(i: int) -> Dictionary:
	return SET[clampi(i, 0, SET.size() - 1)]


static func is_putter(i: int) -> bool:
	return i == PUTTER


## Launch velocity and spin for a club at a given power (0..1.2), heading
## (radians, 0 = -Z) and sidespin (rad/s, + curves left).
static func launch(i: int, power: float, heading: float, sidespin: float, lie_speed := 1.0, lie_spin := 1.0) -> Dictionary:
	var c := get_club(i)
	var speed: float = c.ball_speed * power * lie_speed
	var launch_rad := deg_to_rad(c.launch_deg)
	var dir := Vector3(0, 0, -1).rotated(Vector3.UP, heading)
	var vel := dir * cos(launch_rad) * speed + Vector3.UP * sin(launch_rad) * speed
	# Backspin axis: spin x velocity must point up for lift.
	var back_axis := Vector3.UP.cross(dir).normalized() * -1.0
	var backspin_rad: float = c.spin_rpm * TAU / 60.0 * clampf(power, 0.3, 1.1) * lie_spin
	var spin := back_axis * backspin_rad + Vector3.UP * sidespin
	return {"velocity": vel, "spin": spin}
