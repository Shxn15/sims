class_name Phone
extends CanvasLayer
## Smartphone (Pfeiltaste hoch). Apps mit Pfeiltasten oder Maus auswählen, Enter/Klick öffnet.
## Rücktaste = zurück, Pfeil runter in der untersten Reihe oder Esc = Handy weglegen.
## Vorerst funktioniert nur die Job-App (Job annehmen/kündigen, Route zum Arbeitsplatz).

signal opened_changed(open: bool)

const W := 400.0
const H := 760.0
const MARGIN := 40.0
const COLS := 4
const APPS: Array[Dictionary] = [
	{"id": "jobs", "name": "Jobs", "color": Color(0.96, 0.5, 0.2), "glyph": "J", "enabled": true},
	{"id": "contacts", "name": "Kontakte", "color": Color(0.35, 0.65, 0.95), "glyph": "K", "enabled": false},
	{"id": "bank", "name": "Bank", "color": Color(0.3, 0.72, 0.45), "glyph": "€", "enabled": false},
	{"id": "camera", "name": "Kamera", "color": Color(0.55, 0.5, 0.7), "glyph": "O", "enabled": false},
]

var world: Node
var is_open := false
var page := "home"

var _root: Control
var _body: PanelContainer
var _time_label: Label
var _money_label: Label
var _home: VBoxContainer
var _jobs: VBoxContainer
var _job_list: VBoxContainer
var _job_status: Label
var _icons: Array[Control] = []
var _sel := 0
var _items: Array[Button] = []
var _item_styles: Array = []        ## [normal, selected] je Eintrag
var _item_sel := 0
var _toast: Label
var _toast_t := 0.0
var _slide := 0.0
var _clock_big: Label
var _date_label: Label
var _who_label: Label


func _ready() -> void:
	layer = 22
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_body = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.11, 0.14)
	sb.set_corner_radius_all(48)
	sb.set_content_margin_all(14)
	sb.border_color = Color(0.03, 0.03, 0.05)
	sb.set_border_width_all(4)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 18
	sb.anti_aliasing = true
	_body.add_theme_stylebox_override("panel", sb)
	_body.size = Vector2(W, H)
	_body.custom_minimum_size = Vector2(W, H)
	_body.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_body)
	var screen := PanelContainer.new()
	var ss := StyleBoxFlat.new()
	ss.bg_color = Color(0.13, 0.17, 0.3)
	ss.set_corner_radius_all(36)
	ss.set_content_margin_all(16)
	ss.anti_aliasing = true
	screen.add_theme_stylebox_override("panel", ss)
	_body.add_child(screen)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	screen.add_child(vb)
	# Statusleiste
	var status := HBoxContainer.new()
	vb.add_child(status)
	_time_label = UiStyle.label("09:00", 17, Game.font_black)
	status.add_child(_time_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_child(sp)
	_money_label = UiStyle.label("", 17, Game.font_black, Color(0.6, 1.0, 0.65))
	status.add_child(_money_label)
	# Startbildschirm
	_home = VBoxContainer.new()
	_home.add_theme_constant_override("separation", 14)
	_home.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_home)
	_clock_big = UiStyle.label("09:00", 72, Game.font_black)
	_clock_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_home.add_child(_clock_big)
	_date_label = UiStyle.label("", 18, Game.font_bold, UiStyle.TEXT_DIM)
	_date_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_home.add_child(_date_label)
	_who_label = UiStyle.label("", 18, Game.font_bold, Color(1.0, 0.88, 0.55))
	_who_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_who_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_home.add_child(_who_label)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 30)
	_home.add_child(gap)
	var grid := GridContainer.new()
	grid.columns = COLS
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 14)
	_home.add_child(grid)
	for i in range(APPS.size()):
		var icon := _make_icon(i)
		grid.add_child(icon)
		_icons.append(icon)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_home.add_child(spacer)
	_home.add_child(_hint_label("Pfeiltasten: App wählen   Enter: öffnen\nPfeil runter / Esc: Handy weglegen"))
	# Job-App
	_jobs = VBoxContainer.new()
	_jobs.add_theme_constant_override("separation", 10)
	_jobs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_jobs.visible = false
	vb.add_child(_jobs)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_jobs.add_child(head)
	var back := Button.new()
	back.text = "<"
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_override("font", Game.font_black)
	back.add_theme_font_size_override("font_size", 22)
	back.add_theme_stylebox_override("normal", UiStyle.panel(12, Color(1, 1, 1, 0.12), 6, false))
	back.add_theme_stylebox_override("hover", UiStyle.panel(12, UiStyle.ACCENT, 6, false))
	back.pressed.connect(_go_home)
	head.add_child(back)
	head.add_child(UiStyle.label("Jobs", 30, Game.font_black))
	_job_status = UiStyle.label("", 16, Game.font_bold, Color(1.0, 0.9, 0.6))
	_job_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_jobs.add_child(_job_status)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_jobs.add_child(scroll)
	_job_list = VBoxContainer.new()
	_job_list.add_theme_constant_override("separation", 12)
	_job_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_job_list)
	_jobs.add_child(_hint_label("Pfeiltasten: Eintrag wählen   Enter: ausführen\nRücktaste: zurück"))
	# Mitteilung im Handy
	_toast = UiStyle.label("", 16, Game.font_bold, Color(1, 1, 1))
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tp := PanelContainer.new()
	tp.add_theme_stylebox_override("panel", UiStyle.panel(14, Color(0.05, 0.06, 0.1, 0.92), 10, false))
	tp.add_child(_toast)
	tp.visible = false
	vb.add_child(tp)
	_place(0.0)
	_root.visible = false


func _hint_label(text: String) -> Label:
	var l := UiStyle.label(text, 13, Game.font_semibold, Color(1, 1, 1, 0.55))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _make_icon(i: int) -> Control:
	var app: Dictionary = APPS[i]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.custom_minimum_size = Vector2(76, 98)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(76, 72)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.draw.connect(func() -> void: _draw_icon(icon, i))
	box.add_child(icon)
	var name := UiStyle.label(app["name"], 14, Game.font_bold, Color(1, 1, 1) if app["enabled"] else Color(1, 1, 1, 0.5))
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name)
	box.mouse_entered.connect(func() -> void: _select_icon(i))
	box.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_select_icon(i)
			_open_app(i))
	box.set_meta("icon", icon)
	return box


func _draw_icon(c: Control, i: int) -> void:
	var app: Dictionary = APPS[i]
	var r := Rect2(Vector2(4, 0), Vector2(68, 68))
	var sb := StyleBoxFlat.new()
	sb.bg_color = app["color"] if app["enabled"] else (app["color"] as Color).lerp(Color(0.4, 0.42, 0.48), 0.65)
	sb.set_corner_radius_all(18)
	sb.anti_aliasing = true
	if i == _sel and page == "home":
		sb.border_color = Color(1, 1, 1)
		sb.set_border_width_all(4)
		sb.expand_margin_left = 3
		sb.expand_margin_right = 3
		sb.expand_margin_top = 3
		sb.expand_margin_bottom = 3
	c.draw_style_box(sb, r)
	var center := r.get_center()
	match String(app["id"]):
		"jobs":
			# Aktentasche
			var bag := Rect2(center + Vector2(-20, -8), Vector2(40, 28))
			var bsb := StyleBoxFlat.new()
			bsb.bg_color = Color(1, 1, 1)
			bsb.set_corner_radius_all(5)
			c.draw_style_box(bsb, bag)
			c.draw_rect(Rect2(center + Vector2(-8, -16), Vector2(16, 9)), Color(1, 1, 1), false, 3.0)
			c.draw_rect(Rect2(center + Vector2(-20, 0), Vector2(40, 3)), app["color"])
		_:
			var font := Game.font_black
			var g: String = app["glyph"]
			var ts := font.get_string_size(g, HORIZONTAL_ALIGNMENT_LEFT, -1, 34)
			c.draw_string(font, center + Vector2(-ts.x * 0.5, 12), g, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(1, 1, 1, 0.85))
	if not app["enabled"]:
		var tag := Rect2(Vector2(r.end.x - 34, r.position.y - 4), Vector2(36, 18))
		var tsb := StyleBoxFlat.new()
		tsb.bg_color = Color(0.95, 0.35, 0.3)
		tsb.set_corner_radius_all(9)
		c.draw_style_box(tsb, tag)
		c.draw_string(Game.font_black, tag.position + Vector2(4, 14), "bald", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1))


func _place(t: float) -> void:
	var e := t * t * (3.0 - 2.0 * t)
	_body.position = Vector2(-W - MARGIN, lerpf(40.0, -H - MARGIN, e))


# ============================================================================================
# Öffnen / Schließen / Eingabe
# ============================================================================================

func open() -> void:
	if is_open or get_tree().paused:
		return
	is_open = true
	_root.visible = true
	page = "home"
	_show_page()
	_refresh_status()
	if world and world.camera_rig:
		world.camera_rig.release_mouse()
	Game.play_sfx("map_open", world.player.global_position if world and world.player else Vector3.ZERO, -8.0, 1.4)
	opened_changed.emit(true)


func close() -> void:
	if not is_open:
		return
	is_open = false
	opened_changed.emit(false)


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func _process(delta: float) -> void:
	var target := 1.0 if is_open else 0.0
	_slide = move_toward(_slide, target, delta * 4.5)
	_place(_slide)
	if not is_open and _slide <= 0.0:
		_root.visible = false
	if _root.visible:
		_refresh_status()
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast.get_parent().visible = false


func _unhandled_input(event: InputEvent) -> void:
	if world == null:
		return
	if not is_open:
		if event.is_action_pressed("phone_up") and not get_tree().paused:
			open()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()
		return
	if page == "home":
		if event.is_action_pressed("phone_left"):
			_select_icon(posmod(_sel - 1, APPS.size()))
		elif event.is_action_pressed("phone_right"):
			_select_icon(posmod(_sel + 1, APPS.size()))
		elif event.is_action_pressed("phone_up"):
			if _sel - COLS >= 0:
				_select_icon(_sel - COLS)
		elif event.is_action_pressed("phone_down"):
			if _sel + COLS < APPS.size():
				_select_icon(_sel + COLS)
			else:
				close()
		elif event.is_action_pressed("phone_select"):
			_open_app(_sel)
		elif event.is_action_pressed("phone_back"):
			close()
		else:
			return
		get_viewport().set_input_as_handled()
	else:
		if event.is_action_pressed("phone_up"):
			_select_item(_item_sel - 1)
		elif event.is_action_pressed("phone_down"):
			_select_item(_item_sel + 1)
		elif event.is_action_pressed("phone_left") or event.is_action_pressed("phone_back"):
			_go_home()
		elif event.is_action_pressed("phone_select"):
			if _item_sel >= 0 and _item_sel < _items.size() and not _items[_item_sel].disabled:
				_items[_item_sel].pressed.emit()
		else:
			return
		get_viewport().set_input_as_handled()


func _select_icon(i: int) -> void:
	_sel = clampi(i, 0, APPS.size() - 1)
	for ic in _icons:
		(ic.get_meta("icon") as Control).queue_redraw()


func _open_app(i: int) -> void:
	var app: Dictionary = APPS[i]
	if not app["enabled"]:
		show_toast("%s kommt in einer späteren Version." % app["name"])
		return
	match String(app["id"]):
		"jobs":
			page = "jobs"
			_build_jobs()
			_show_page()


func _go_home() -> void:
	page = "home"
	_show_page()


func _show_page() -> void:
	_home.visible = page == "home"
	_jobs.visible = page == "jobs"
	for ic in _icons:
		(ic.get_meta("icon") as Control).queue_redraw()


func show_toast(text: String) -> void:
	_toast.text = text
	_toast.get_parent().visible = true
	_toast_t = 3.2


func _refresh_status() -> void:
	if world == null:
		return
	var cycle: DayNightCycle = world.cycle
	var p: Player = world.player
	if cycle:
		_time_label.text = cycle.get_time_string()
		_clock_big.text = cycle.get_time_string()
		_date_label.text = "Tag %d · %s" % [cycle.day, cycle.get_daytime_name()]
	if p and p.data:
		_money_label.text = p.data.money_text()
		_who_label.text = "%s\n%s" % [p.data.sim_name, p.data.job_title()]
	if page == "jobs" and p:
		_job_status.text = "%s · Konto: %s\n%s" % [p.data.sim_name, p.data.money_text(),
				world.restaurant.status_text(p) if world.restaurant and p.data.job == Jobs.FASTFOOD else p.data.job_title()]


# ============================================================================================
# Job-App
# ============================================================================================

func _build_jobs() -> void:
	for c in _job_list.get_children():
		c.queue_free()
	_items.clear()
	_item_styles.clear()
	var p: Player = world.player
	var my_job := p.data.job if p and p.data else ""
	for job in Jobs.LIST:
		var card := PanelContainer.new()
		var open_job: bool = job["open"]
		var mine: bool = my_job == job["id"]
		var bg := Color(1, 1, 1, 0.1) if not mine else Color(0.35, 0.75, 0.45, 0.28)
		card.add_theme_stylebox_override("panel", UiStyle.panel(16, bg, 12, false))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)
		var top := HBoxContainer.new()
		vb.add_child(top)
		var dot := ColorRect.new()
		dot.color = job["color"]
		dot.custom_minimum_size = Vector2(10, 10)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(dot)
		top.add_child(UiStyle.label("  " + String(job["company"]), 20, Game.font_black))
		vb.add_child(UiStyle.label(String(job["title"]) + ("   (dein Job)" if mine else ""), 17, Game.font_bold, Color(1.0, 0.88, 0.55)))
		for line in ["Ort: " + String(job["place"]), "Zeiten: " + String(job["hours"]), "Lohn: " + String(job["pay"])]:
			var l := UiStyle.label(line, 14, Game.font_semibold, UiStyle.TEXT_DIM)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(l)
		var desc := UiStyle.label(String(job["desc"]), 14, Game.font_semibold, Color(1, 1, 1, 0.85))
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(desc)
		if open_job:
			if mine:
				_add_item(vb, "Route zum Arbeitsplatz", _route_to_job)
				_add_item(vb, "Kündigen", _quit_job)
			else:
				_add_item(vb, "Job annehmen", _accept_job.bind(String(job["id"])))
		else:
			var b := _add_item(vb, "Keine freie Stelle", func() -> void: pass)
			b.disabled = true
		_job_list.add_child(card)
	_select_item(clampi(_item_sel, 0, maxi(0, _items.size() - 1)))
	_refresh_status()


func _add_item(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Game.font_bold)
	b.add_theme_font_size_override("font_size", 17)
	b.custom_minimum_size = Vector2(0, 42)
	var normal := UiStyle.panel(12, Color(1, 1, 1, 0.14), 8, false)
	var sel := UiStyle.panel(12, UiStyle.ACCENT, 8, false)
	sel.border_color = Color(1, 1, 1)
	sel.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", sel)
	b.add_theme_stylebox_override("pressed", UiStyle.panel(12, UiStyle.ACCENT_DARK, 8, false))
	b.add_theme_stylebox_override("disabled", UiStyle.panel(12, Color(1, 1, 1, 0.05), 8, false))
	b.add_theme_color_override("font_hover_color", Color(0.06, 0.12, 0.1))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	b.pressed.connect(action)
	var idx := _items.size()
	b.mouse_entered.connect(func() -> void: _select_item(idx))
	parent.add_child(b)
	_items.append(b)
	_item_styles.append([normal, sel])
	return b


func _select_item(i: int) -> void:
	if _items.is_empty():
		_item_sel = 0
		return
	_item_sel = clampi(i, 0, _items.size() - 1)
	for k in range(_items.size()):
		var st: Array = _item_styles[k]
		_items[k].add_theme_stylebox_override("normal", st[1] if k == _item_sel else st[0])
		_items[k].add_theme_color_override("font_color", Color(0.06, 0.12, 0.1) if k == _item_sel else Color(1, 1, 1))
	# sichtbar scrollen
	var scroll := _job_list.get_parent() as ScrollContainer
	if scroll and _items[_item_sel].is_inside_tree():
		scroll.ensure_control_visible(_items[_item_sel])


func _accept_job(id: String) -> void:
	var p: Player = world.player
	if p == null or p.data == null:
		return
	p.data.job = id
	p.data.job_day = world.cycle.day if world.cycle else 1
	_build_jobs()
	show_toast("Glückwunsch! Du arbeitest jetzt als %s. Stempel dich im Laden an der Stempeluhr ein." % Jobs.get_job(id)["title"])
	if world.hud:
		world.hud.toast("Neuer Job: %s" % Jobs.title(id), Color(0.7, 1.0, 0.75))
	_route_to_job(false)


func _quit_job() -> void:
	var p: Player = world.player
	if p == null or p.data == null:
		return
	if world.restaurant and world.restaurant.is_working(p):
		world.restaurant.clock_out()
	p.data.job = ""
	_item_sel = 0
	_build_jobs()
	show_toast("Du hast gekündigt.")


func _route_to_job(toast := true) -> void:
	if world.restaurant == null or world.nav == null:
		return
	world.nav.set_waypoint(world.restaurant.front_point())
	if toast:
		show_toast("Route zum Sonnen-Burger ist gesetzt – folge der blauen Linie auf der Minimap.")
