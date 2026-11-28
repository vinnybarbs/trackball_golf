extends SceneTree
## Plays the hole with fake trackball swings and saves screenshots.
## Needs a display (use xvfb-run on a headless machine):
##   xvfb-run -s "-screen 0 1280x720x24" godot --path . -s tests/smoke_test.gd -- out_dir
## Exits 0 if the ball is holed or at least makes progress toward the pin.

var main: Node
var frame := 0
var out_dir := "user://smoke"
var shots := 0
var phase := "wait"
var swing_frames: Array[Vector2] = []
var start_dist := 0.0
var shot_log: PackedStringArray = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 1:
		start_dist = main._dist_to_pin()
	if frame == 30:
		_shot("01_tee")
	if main.mode == main.Mode.AIM and phase == "wait" and frame > 40:
		_queue_swing()
		phase = "swinging"
	if phase == "swinging":
		if swing_frames.is_empty():
			phase = "flying"
		else:
			var ev := InputEventMouseMotion.new()
			ev.relative = swing_frames.pop_front()
			Input.parse_input_event(ev)
	if phase == "flying":
		if main.mode == main.Mode.FLIGHT and main.ball.time_in_air > 1.5 and main.ball.time_in_air < 1.6:
			_shot("%02d_flight_shot%d" % [shots * 2 + 2, shots + 1])
		if main.mode == main.Mode.RESULT or main.mode == main.Mode.HOLED:
			shots += 1
			shot_log.append("shot %d: %s, %s, %.1f m to pin" % [shots, main.hud.message, main.hud.sub_message, main._dist_to_pin()])
			_shot("%02d_result_shot%d" % [shots * 2 + 1, shots])
			phase = "wait" if main.mode == main.Mode.RESULT else "done"
	if phase == "done" or shots >= 8 or frame > 60 * 120:
		for l in shot_log:
			print(l)
		var end_dist: float = main._dist_to_pin()
		var holed: bool = main.mode == main.Mode.HOLED
		print("start %.1f m, end %.1f m, holed: %s" % [start_dist, end_dist, holed])
		quit(0 if holed or end_dist < start_dist * 0.5 else 1)
	return false


## A swing scaled to the distance: back for 15 frames, then forward fast.
func _queue_swing() -> void:
	var d: float = main._dist_to_pin()
	var putting: bool = Clubs.is_putter(main.club)
	var power := 1.0
	if putting:
		power = clampf(sqrt(d * 2.0 * 0.058 * 9.81) / 9.0 * 1.1, 0.05, 1.0)
	elif d < main.club_carries[main.club]:
		power = clampf(d / main.club_carries[main.club], 0.3, 1.0)
	var full: float = main.swing.full_speed
	var per_frame := full * power / 60.0
	swing_frames.clear()
	for i in 15:
		swing_frames.append(Vector2(0, 60))
	for i in 10:
		swing_frames.append(Vector2(0, -per_frame))
	for i in 20:
		swing_frames.append(Vector2.ZERO)


func _shot(name: String) -> void:
	var img := root.get_texture().get_image()
	if img:
		img.save_png(out_dir.path_join(name + ".png"))
