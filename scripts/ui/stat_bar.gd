class_name StatBar
extends Control
## Animierter Statusbalken mit Icon (Herz = Leben, Blitz = Ausdauer).
## Zeigt beim Verlust eine helle "Spur", die verzögert nachzieht.

enum Icon { HEART, BOLT }

var icon: int = Icon.HEART
var color_full := Color(0.36, 0.84, 0.46)
var color_low := Color(0.95, 0.35, 0.3)
var value := 1.0
var warning := false
var text := ""

var _shown := 1.0
var _trail := 1.0
var _trail_delay := 0.0
var _t := 0.0
var _pulse := 0.0
var _sb := StyleBoxFlat.new()


func _init() -> void:
	custom_minimum_size = Vector2(330, 38)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sb.anti_aliasing = true


func set_value(v: float) -> void:
	v = clampf(v, 0.0, 1.0)
	if v < value - 0.004:
		_trail_delay = 0.45
		if value - v > 0.05:
			_pulse = 1.0
	value = v


func _process(delta: float) -> void:
	_t += delta
	_shown = lerpf(_shown, value, 1.0 - exp(-14.0 * delta))
	if _trail < _shown:
		_trail = _shown
	elif _trail_delay > 0.0:
		_trail_delay -= delta
	else:
		_trail = lerpf(_trail, _shown, 1.0 - exp(-3.5 * delta))
	_pulse = move_toward(_pulse, 0.0, delta * 2.5)
	queue_redraw()


func _round_rect(rect: Rect2, color: Color) -> void:
	if rect.size.x <= 0.5:
		return
	_sb.bg_color = color
	_sb.set_corner_radius_all(int(minf(rect.size.y, rect.size.x) * 0.5))
	draw_style_box(_sb, rect)


func _draw() -> void:
	var h := size.y
	var r := h * 0.5
	var c := Vector2(r, r)
	var base_col := color_full
	# Icon-Kreis (pulsiert bei Schaden)
	var icon_r := r * (1.0 + _pulse * 0.15)
	draw_circle(c, icon_r + 2.0, Color(0, 0, 0, 0.25))
	draw_circle(c, icon_r, base_col.darkened(0.12))
	if icon == Icon.HEART:
		_draw_heart(c, r * 0.55, Color(1, 1, 1))
	else:
		_draw_bolt(c, r * 0.62, Color(1, 1, 1))

	var bar := Rect2(h + 10.0, h * 0.2, size.x - h - 10.0, h * 0.6)
	_round_rect(bar.grow(3.0), Color(0, 0, 0, 0.3))
	_round_rect(bar, Color(1, 1, 1, 0.12))
	if _trail > _shown + 0.002:
		_round_rect(Rect2(bar.position, Vector2(bar.size.x * _trail, bar.size.y)), Color(1.0, 0.94, 0.82, 0.8))
	var fill_col := color_low.lerp(color_full, smoothstep(0.12, 0.55, _shown))
	if warning:
		fill_col = fill_col.lerp(Color(1.0, 0.42, 0.32), 0.45 + 0.45 * sin(_t * 9.0))
	var fill := Rect2(bar.position, Vector2(bar.size.x * _shown, bar.size.y))
	_round_rect(fill, fill_col)
	if fill.size.x > 8.0:
		_round_rect(Rect2(fill.position + Vector2(4, 3), Vector2(fill.size.x - 8, fill.size.y * 0.36)), Color(1, 1, 1, 0.28))
	if text != "":
		var font := Game.font_black
		var fs := 17
		var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var pos := Vector2(bar.position.x + bar.size.x - ts.x - 10.0, bar.position.y + bar.size.y * 0.5 + fs * 0.36)
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.45))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))


func _draw_heart(center: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(40):
		var t := TAU * i / 40.0
		var x := 16.0 * pow(sin(t), 3.0)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		pts.append(center + Vector2(x, -y - 2.0) * s / 16.0)
	draw_colored_polygon(pts, col)


func _draw_bolt(center: Vector2, s: float, col: Color) -> void:
	var raw := [Vector2(0.15, -1.0), Vector2(-0.55, 0.12), Vector2(-0.05, 0.12), Vector2(-0.2, 1.0),
		Vector2(0.55, -0.15), Vector2(0.05, -0.15)]
	var pts := PackedVector2Array()
	for p in raw:
		pts.append(center + (p as Vector2) * s)
	draw_colored_polygon(pts, col)
