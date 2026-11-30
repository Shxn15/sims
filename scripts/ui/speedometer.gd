class_name Speedometer
extends Control
## Runder Cartoon-Tacho (km/h) mit Drehzahl-Ring und Gang-Anzeige.

var speed_kmh := 0.0
var rpm := 0.0
var gear := "1"
var max_kmh := 180.0
var _shown := 0.0
var _shown_rpm := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(250, 250)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_shown = lerpf(_shown, speed_kmh, 1.0 - exp(-10.0 * delta))
	_shown_rpm = lerpf(_shown_rpm, rpm, 1.0 - exp(-12.0 * delta))
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.46
	var a0 := deg_to_rad(135.0)
	var a1 := deg_to_rad(405.0)
	draw_circle(c, r + 6.0, Color(0, 0, 0, 0.25))
	draw_circle(c, r, Color(0.08, 0.1, 0.16, 0.82))
	# Drehzahl-Ring
	var rpm_t := clampf(_shown_rpm / 7000.0, 0.0, 1.0)
	draw_arc(c, r - 10.0, a0, a1, 64, Color(1, 1, 1, 0.1), 8.0, true)
	var rpm_col := Color(0.45, 0.85, 0.6).lerp(Color(1.0, 0.45, 0.35), smoothstep(0.7, 0.95, rpm_t))
	draw_arc(c, r - 10.0, a0, lerpf(a0, a1, rpm_t), 48, rpm_col, 8.0, true)
	# Skala
	var font := Game.font_bold
	var step := 20 if max_kmh <= 200.0 else 40
	if max_kmh <= 100.0:
		step = 10
	for k in range(0, int(max_kmh) + 1, step):
		var t := k / max_kmh
		var a := lerpf(a0, a1, t)
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * (r - 26.0), c + dir * (r - 18.0), Color(1, 1, 1, 0.8), 3.0, true)
		var txt := str(k)
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		draw_string(font, c + dir * (r - 42.0) - Vector2(ts.x * 0.5, -5.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.75))
	for k in range(step / 2, int(max_kmh), step):
		var a := lerpf(a0, a1, k / max_kmh)
		var dir := Vector2(cos(a), sin(a))
		draw_line(c + dir * (r - 23.0), c + dir * (r - 18.0), Color(1, 1, 1, 0.4), 2.0, true)
	# Nadel
	var na := lerpf(a0, a1, clampf(_shown / max_kmh, 0.0, 1.05))
	var nd := Vector2(cos(na), sin(na))
	var perp := Vector2(-nd.y, nd.x)
	var pts := PackedVector2Array([c + nd * (r - 22.0), c + perp * 5.0 - nd * 12.0, c - perp * 5.0 - nd * 12.0])
	draw_colored_polygon(pts, Color(1.0, 0.42, 0.32))
	draw_circle(c, 9.0, Color(0.95, 0.95, 0.95))
	# Digitalanzeige
	var big := Game.font_black
	var sp := str(int(round(_shown)))
	var ss := big.get_string_size(sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 44)
	draw_string(big, c + Vector2(-ss.x * 0.5, r * 0.55), sp, HORIZONTAL_ALIGNMENT_LEFT, -1, 44, Color(1, 1, 1))
	var unit := "km/h"
	var us := font.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	draw_string(font, c + Vector2(-us.x * 0.5, r * 0.55 + 20.0), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.7))
	# Gang
	var gr := Rect2(c + Vector2(-19, -r * 0.5 - 18), Vector2(38, 34))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.12) if gear != "R" else Color(1.0, 0.5, 0.35, 0.5)
	sb.set_corner_radius_all(9)
	draw_style_box(sb, gr)
	var gs := big.get_string_size(gear, HORIZONTAL_ALIGNMENT_LEFT, -1, 26)
	draw_string(big, gr.position + Vector2((gr.size.x - gs.x) * 0.5, 26), gear, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1))
