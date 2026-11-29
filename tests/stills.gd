extends SceneTree
## Renders a set of stills for review. Needs a display (xvfb-run is fine):
##   godot --path . --fixed-fps 60 --resolution 1280x720 -s tests/stills.gd -- /tmp/stills
## Also prints the average frame time of the scene for a rough cost check.

var main: Node
var frame := 0
var out_dir := "user://stills"
var step := 0
var wait := 0
var t_start := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if wait > 0:
		wait -= 1
		return false
	match step:
		0:
			wait = 40
		1:
			_save("1-tee")
			main.mode = main.Mode.OVERVIEW
			wait = 90
		2:
			_save("2-overview")
			main.mode = main.Mode.AIM
			main._hit(1.0, 0.0)
			wait = 0
		3:
			if main.ball.time_in_air < 2.2:
				return false
			_save("3-drive-in-flight")
		4:
			if main.ball.is_moving():
				return false
			wait = 10
		5:
			_save("4-drive-result")
			# Approach from 90 m out on the fairway.
			main.ball.place(Vector3(2.0, 0.0, -268.0))
			main._begin_aim()
			wait = 30
		6:
			_save("5-approach")
			main.ball.place(Vector3(main.course.pin.x + 5.0, 0.0, main.course.pin.z + 6.0))
			main._begin_aim()
			wait = 30
		7:
			_save("6-putt")
			var b: Vector3 = main.course.bunkers[0]
			main.ball.place(Vector3(b.x, 0.0, b.y))
			main._begin_aim()
			wait = 30
		8:
			_save("7-bunker")
			t_start = Time.get_ticks_usec()
			wait = 60
		9:
			var ms := (Time.get_ticks_usec() - t_start) / 60000.0
			print("average frame time (software renderer): %.1f ms" % ms)
			quit(0)
			return true
	step += 1
	return false


func _save(name: String) -> void:
	var img := root.get_texture().get_image()
	if img:
		img.save_png(out_dir.path_join(name + ".png"))
		print("saved ", name)
