class_name ClockIcon
extends Control
## Kleines Sonne/Mond-Symbol neben der Uhrzeit.

var sun_altitude := 30.0
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(52, 52)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.24
	var day := smoothstep(-4.0, 2.0, sun_altitude)
	if day > 0.5:
		var sun_col := Color(1.0, 0.82, 0.3).lerp(Color(1.0, 0.6, 0.3), 1.0 - smoothstep(2.0, 15.0, sun_altitude))
		for i in range(8):
			var a := TAU * i / 8.0 + _t * 0.3
			var dir := Vector2(cos(a), sin(a))
			draw_line(c + dir * r * 1.45, c + dir * r * 1.95, sun_col, 3.5, true)
		draw_circle(c, r * 1.12, sun_col)
		draw_circle(c + Vector2(-r * 0.3, -r * 0.3), r * 0.35, Color(1, 1, 1, 0.35))
	else:
		var moon_col := Color(0.92, 0.94, 1.0)
		draw_circle(c, r * 1.25, moon_col)
		draw_circle(c + Vector2(r * 0.6, -r * 0.35), r * 1.05, Color(0.13, 0.16, 0.27))
		for i in range(3):
			var a := float(i) * 2.1 + 0.4
			var p := c + Vector2(cos(a), sin(a)) * r * 2.0
			draw_circle(p, 1.6 + 0.6 * sin(_t * 2.0 + i), Color(1, 1, 1, 0.8))
