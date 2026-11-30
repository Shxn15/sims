class_name UiStyle
extends RefCounted
## Gemeinsame UI-Stile (abgerundete Panels, Buttons, Labels) im freundlichen Cartoon-Look.

const BG := Color(0.07, 0.09, 0.15, 0.58)
const BG_SOLID := Color(0.11, 0.13, 0.21, 0.94)
const ACCENT := Color(0.38, 0.8, 0.62)
const ACCENT_DARK := Color(0.24, 0.62, 0.47)
const TEXT := Color(1, 1, 1)
const TEXT_DIM := Color(0.8, 0.85, 0.95)


static func panel(radius := 18, bg := BG, pad := 14, shadow := true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.anti_aliasing = true
	if shadow:
		sb.shadow_color = Color(0, 0, 0, 0.22)
		sb.shadow_size = 10
		sb.shadow_offset = Vector2(0, 4)
	return sb


static func label(text: String, size: int, font: Font = null, color := TEXT, outline := 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	if font:
		l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.12, 0.55))
	return l


static func button(text: String, size := 26, min_width := 340.0) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_override("font", Game.font_bold)
	b.add_theme_font_size_override("font_size", size)
	var normal := panel(18, Color(1, 1, 1, 0.1), 12, false)
	var hover := panel(18, ACCENT, 12, true)
	var pressed := panel(18, ACCENT_DARK, 12, false)
	var focus := panel(18, Color(0, 0, 0, 0), 12, false)
	focus.border_color = Color(1, 1, 1, 0.6)
	focus.set_border_width_all(3)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color(0.06, 0.12, 0.1))
	b.add_theme_color_override("font_pressed_color", Color(1, 1, 1))
	b.add_theme_color_override("font_focus_color", TEXT)
	b.custom_minimum_size = Vector2(min_width, 60)
	return b


## Tastenkappe, z.B. für Hinweise "[Leertaste] Klettern".
static func key_cap(text: String, size := 20) -> PanelContainer:
	var pc := PanelContainer.new()
	var sb := panel(8, Color(1, 1, 1, 0.92), 6, false)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 2
	sb.content_margin_bottom = 4
	sb.border_color = Color(0.7, 0.74, 0.82)
	sb.border_width_bottom = 3
	pc.add_theme_stylebox_override("panel", sb)
	pc.add_child(label(text, size, Game.font_black, Color(0.12, 0.14, 0.22)))
	return pc
