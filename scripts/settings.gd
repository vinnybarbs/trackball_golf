class_name GameSettings
extends RefCounted
## Per-cabinet settings, saved next to the user's Godot data
## (on Batocera: /userdata/saves/... via the launcher's XDG_DATA_HOME).

const PATH := "user://settings.cfg"

var full_speed := 9000.0    # trackball counts/s for a 100% swing
var invert_y := false
var invert_x := false
var show_debug := false
var low_quality := false   # no shadows or grass tufts, 75% render scale


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	full_speed = cfg.get_value("trackball", "full_speed", full_speed)
	invert_y = cfg.get_value("trackball", "invert_y", invert_y)
	invert_x = cfg.get_value("trackball", "invert_x", invert_x)
	show_debug = cfg.get_value("display", "show_debug", show_debug)
	low_quality = cfg.get_value("display", "low_quality", low_quality)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("trackball", "full_speed", full_speed)
	cfg.set_value("trackball", "invert_y", invert_y)
	cfg.set_value("trackball", "invert_x", invert_x)
	cfg.set_value("display", "show_debug", show_debug)
	cfg.set_value("display", "low_quality", low_quality)
	cfg.save(PATH)
