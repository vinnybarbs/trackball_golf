class_name Hud
extends Control
## Everything on screen that isn't the 3D world, drawn in one pass.

var hole_name := ""
var par := 4
var strokes := 0
var club_name := ""
var club_carry := 0.0
var to_pin := 0.0
var lie := ""
var wind_speed := 0.0
var wind_rel_angle := 0.0   # radians, 0 = blowing straight at the target
var power := 0.0            # last swing power, 0..1.15
var angle := 0.0            # last swing angle, radians
var backswing := 0.0        # live backswing, 0..1
var message := ""
var sub_message := ""
var hint := ""
var debug_lines: PackedStringArray = []

var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	queue_redraw()


var _box: StyleBoxFlat


func _panel(r: Rect2) -> void:
	if _box == null:
		_box = StyleBoxFlat.new()
		_box.bg_color = Color(0.04, 0.08, 0.06, 0.55)
		_box.set_corner_radius_all(10)
		_box.border_color = Color(1, 1, 1, 0.12)
		_box.set_border_width_all(1)
		_box.anti_aliasing = true
	draw_style_box(_box, r)


func _text(p: Vector2, s: String, font_size: int, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(_font, p, s, align, width, font_size, 4, Color(0, 0, 0, 0.7))
	draw_string(_font, p, s, align, width, font_size, col)


func _draw() -> void:
	var vs := get_viewport_rect().size
	var w := vs.x
	var h := vs.y

	# Top-left: hole and score.
	_panel(Rect2(16, 16, 250, 78))
	_text(Vector2(28, 44), hole_name, 22)
	_text(Vector2(28, 76), "Par %d    Stroke %d" % [par, strokes + 1], 20, Color(0.85, 0.95, 0.85))

	# Top-right: wind.
	_panel(Rect2(w - 166, 16, 150, 110))
	_text(Vector2(w - 154, 40), "WIND", 16, Color(0.8, 0.8, 0.8))
	_text(Vector2(w - 154, 112), "%.0f m/s" % wind_speed, 20)
	var c := Vector2(w - 60, 70)
	var dir := Vector2(0, -1).rotated(wind_rel_angle)
	var tip := c + dir * 28.0
	draw_line(c - dir * 28.0, tip, Color.WHITE, 4.0)
	draw_line(tip, tip - dir.rotated(0.5) * 12.0, Color.WHITE, 4.0)
	draw_line(tip, tip - dir.rotated(-0.5) * 12.0, Color.WHITE, 4.0)

	# Bottom-left: club and distances.
	_panel(Rect2(16, h - 112, 300, 96))
	_text(Vector2(28, h - 80), club_name, 26)
	if club_carry > 0.0:
		_text(Vector2(28, h - 50), "Full swing: %.0f m" % club_carry, 18, Color(0.85, 0.85, 0.85))
	else:
		_text(Vector2(28, h - 50), "Roll gently to putt", 18, Color(0.85, 0.85, 0.85))
	_text(Vector2(28, h - 26), "Pin: %.0f m    %s" % [to_pin, lie], 18, Color(0.85, 0.95, 0.85))

	# Bottom-right: power meter (last swing) with live backswing fill.
	var mx := w - 70.0
	var my := h - 260.0
	var mh := 230.0
	_panel(Rect2(mx - 14, my - 14, 52, mh + 28))
	draw_rect(Rect2(mx, my, 24, mh), Color(0.15, 0.15, 0.15, 0.9))
	var full_y := my + mh * (1.0 - 1.0 / 1.15)
	draw_line(Vector2(mx - 6, full_y), Vector2(mx + 30, full_y), Color(1, 1, 1, 0.8), 2.0)
	if backswing > 0.0:
		var bh := mh * backswing
		draw_rect(Rect2(mx, my + mh - bh, 24, bh), Color(0.4, 0.7, 1.0, 0.8))
	elif power > 0.0:
		var ph := mh * clampf(power / 1.15, 0.0, 1.0)
		var col := Color(0.35, 0.85, 0.35) if power <= 1.0 else Color(1.0, 0.45, 0.2)
		draw_rect(Rect2(mx, my + mh - ph, 24, ph), col)
		_text(Vector2(mx - 70, my + mh + 2), "%d%%" % roundi(power * 100.0), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 60)
		var curve := ""
		if angle > 0.04:
			curve = "Fade" if angle < 0.18 else "Slice"
		elif angle < -0.04:
			curve = "Draw" if angle > -0.18 else "Hook"
		if curve != "":
			_text(Vector2(mx - 120, my + mh - 24), curve, 18, Color(1, 0.9, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, 110)

	# Centre messages.
	if message != "":
		_text(Vector2(0, h * 0.36), message, 48, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, w)
	if sub_message != "":
		_text(Vector2(0, h * 0.36 + 44), sub_message, 24, Color(0.9, 0.9, 0.9), HORIZONTAL_ALIGNMENT_CENTER, w)
	if hint != "":
		_text(Vector2(0, 40), hint, 17, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, w)

	if not debug_lines.is_empty():
		_panel(Rect2(16, 110, 380, 24 * debug_lines.size() + 12))
		for i in debug_lines.size():
			_text(Vector2(26, 134 + 24 * i), debug_lines[i], 16, Color(1, 1, 0.7))
