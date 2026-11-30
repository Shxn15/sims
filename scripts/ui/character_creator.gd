class_name CharacterCreator
extends Node3D
## Charakter-Editor (wie in Sims): Haushalt mit bis zu 6 Figuren erstellen. Für jede Figur:
## Name, Körperform, Größe, Statur, Muskeln, Hautfarbe, Frisur, Haarfarbe, Augenfarbe, Bart,
## Brille, Oberteil, Unterteil, Schuhe (jeweils mit Farbe). Vorschau dreht sich per Maus.

signal finished(sims: Array[SimData])
signal cancelled

const PREVIEW_X := -0.32

var edit_mode := false
var sims: Array[SimData] = []
var current := 0
var preview: CharacterModel
var cam: Camera3D
var cycle: DayNightCycle

var _rng := RandomNumberGenerator.new()
var _rebuild_timer := -1.0
var _face_view := false
var _yaw := PI + 0.25
var _dragging := false
var _updating := false
var _name_edit: LineEdit
var _sliders := {}
var _slider_values := {}
var _options := {}
var _swatches := {}
var _pickers := {}
var _sim_list: VBoxContainer
var _add_button: Button
var _remove_button: Button
var _view_button: Button
var _info_label: Label
var _cam_pos := Vector3.ZERO
var _cam_look := Vector3.ZERO


## Vorhandenen Haushalt bearbeiten (Kopien – Abbrechen verwirft die Änderungen).
func load_household(list: Array[SimData]) -> void:
	sims.clear()
	for s in list:
		sims.append(SimData.from_dict(s.to_dict()))


func _ready() -> void:
	_rng.randomize()
	if sims.is_empty():
		var a := SimData.create(Appearance.random_name(_rng, 0), Appearance.default_for(0))
		a.money = Game.START_MONEY
		sims.append(a)
	cycle = DayNightCycle.new()
	cycle.start_hour = 15.5
	cycle.cloud_coverage = 0.35
	add_child(cycle)
	cycle.time_scale = 0.0
	Stage.build(self)
	preview = CharacterModel.new()
	add_child(preview)
	preview.position = Vector3(0, 0.18, 0)
	cam = Camera3D.new()
	cam.fov = 36.0
	cam.far = 2000.0
	add_child(cam)
	cam.make_current()
	cam.add_child(CameraRig.make_character_fill_light())
	_build_ui()
	_select(0)


# ============================================================================================
# Oberfläche
# ============================================================================================

func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)

	# --- linke Seite: Aussehen ---
	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", UiStyle.panel(26, Color(0.07, 0.09, 0.16, 0.86), 18))
	left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 24
	left.offset_top = 24
	left.offset_bottom = -24
	left.offset_right = 24 + 610
	root.add_child(left)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left.add_child(scroll)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vb)
	vb.add_child(UiStyle.label("Charakter erstellen", 34, Game.font_black))

	var sec := _section(vb, "Name")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	sec.add_child(row)
	_name_edit = LineEdit.new()
	_name_edit.max_length = 16
	_name_edit.placeholder_text = "Name eingeben"
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.add_theme_font_override("font", Game.font_bold)
	_name_edit.add_theme_font_size_override("font_size", 22)
	_name_edit.add_theme_stylebox_override("normal", UiStyle.panel(12, Color(1, 1, 1, 0.12), 10, false))
	_name_edit.add_theme_stylebox_override("focus", UiStyle.panel(12, Color(1, 1, 1, 0.2), 10, false))
	_name_edit.text_changed.connect(_on_name_changed)
	row.add_child(_name_edit)
	var rnd_name := _small_button("Zufälliger Name")
	rnd_name.pressed.connect(func() -> void:
		var n := Appearance.random_name(_rng, int(_cur_app()["body"]))
		_name_edit.text = n
		_on_name_changed(n))
	row.add_child(rnd_name)

	sec = _section(vb, "Körper")
	_option_row(sec, "body", Appearance.BODY_NAMES, 2)
	_slider(sec, "height", "Größe", "klein", "groß")
	_slider(sec, "weight", "Statur", "schlank", "kräftig")
	_slider(sec, "muscle", "Muskeln", "wenig", "viele")
	sec.add_child(_sub_label("Hautfarbe"))
	_swatch_row(sec, "skin", Appearance.SKIN_TONES, false)

	sec = _section(vb, "Haare & Gesicht")
	_option_row(sec, "hair", Appearance.HAIR_NAMES, 4)
	sec.add_child(_sub_label("Haarfarbe"))
	_swatch_row(sec, "hair_color", Appearance.HAIR_COLORS, true)
	sec.add_child(_sub_label("Augenfarbe"))
	_swatch_row(sec, "eye_color", Appearance.EYE_COLORS, true)
	sec.add_child(_sub_label("Bart"))
	_option_row(sec, "beard", Appearance.BEARD_NAMES, 3)
	sec.add_child(_sub_label("Brille"))
	_option_row(sec, "glasses", Appearance.GLASSES_NAMES, 2)

	sec = _section(vb, "Kleidung")
	sec.add_child(_sub_label("Oberteil"))
	_option_row(sec, "top", Appearance.TOP_NAMES, 5)
	_swatch_row(sec, "top_color", Appearance.CLOTH_COLORS, true)
	sec.add_child(_sub_label("Hose / Rock"))
	_option_row(sec, "bottom", Appearance.BOTTOM_NAMES, 3)
	_swatch_row(sec, "bottom_color", Appearance.CLOTH_COLORS, true)
	sec.add_child(_sub_label("Schuhe"))
	_swatch_row(sec, "shoe_color", [Color(0.96, 0.96, 0.95), Color(0.2, 0.2, 0.22), Color(0.55, 0.35, 0.22), Color(0.9, 0.3, 0.3),
			Color(0.3, 0.45, 0.8), Color(0.98, 0.8, 0.3), Color(0.55, 0.8, 0.45), Color(0.95, 0.6, 0.78)], true)
	var rnd := UiStyle.button("Zufälliges Aussehen", 22, 300)
	rnd.pressed.connect(_randomize_current)
	vb.add_child(rnd)

	# --- rechte Seite: Haushalt ---
	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UiStyle.panel(26, Color(0.07, 0.09, 0.16, 0.86), 18))
	right.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_right = -24
	right.offset_top = 24
	right.offset_bottom = -24
	right.offset_left = -24 - 390
	root.add_child(right)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	right.add_child(rv)
	rv.add_child(UiStyle.label("Dein Haushalt", 30, Game.font_black))
	var hint := UiStyle.label("Alle Figuren leben zusammen in Sonnental. Im Spiel wechselst du mit Tab zwischen ihnen – die anderen gehen derweil ihrem Alltag nach.",
			15, Game.font_semibold, UiStyle.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(hint)
	_sim_list = VBoxContainer.new()
	_sim_list.add_theme_constant_override("separation", 6)
	rv.add_child(_sim_list)
	_add_button = UiStyle.button("+ Figur hinzufügen", 22, 350)
	_add_button.pressed.connect(_add_sim)
	rv.add_child(_add_button)
	_remove_button = UiStyle.button("Figur entfernen", 20, 350)
	_remove_button.pressed.connect(_remove_sim)
	rv.add_child(_remove_button)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(sp)
	_info_label = UiStyle.label("", 15, Game.font_semibold, UiStyle.TEXT_DIM)
	_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_info_label)
	var start := UiStyle.button("Fertig – weiter spielen" if edit_mode else "Spiel starten", 26, 350)
	start.add_theme_stylebox_override("normal", UiStyle.panel(18, UiStyle.ACCENT_DARK, 12, false))
	start.pressed.connect(_finish)
	rv.add_child(start)
	var back := UiStyle.button("Abbrechen" if edit_mode else "Zurück zum Menü", 20, 350)
	back.pressed.connect(func() -> void: cancelled.emit())
	rv.add_child(back)

	# --- unten in der Mitte: Ansicht ---
	var bottom := Control.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.position = Vector2(-120, -96)
	bottom.add_child(hb)
	_view_button = UiStyle.button("Gesicht zeigen", 20, 220)
	_view_button.add_theme_stylebox_override("normal", UiStyle.panel(18, Color(0.07, 0.09, 0.16, 0.86), 12, false))
	_view_button.pressed.connect(func() -> void:
		_face_view = not _face_view
		_view_button.text = "Ganzkörper zeigen" if _face_view else "Gesicht zeigen"
		_update_camera(true))
	hb.add_child(_view_button)
	var tip := UiStyle.label("Figur mit der Maus drehen", 16, Game.font_semibold, Color(1, 1, 1, 0.85), 6)
	tip.position = Vector2(-100, -30)
	bottom.add_child(tip)


func _section(parent: Control, title: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	parent.add_child(box)
	var l := UiStyle.label(title, 22, Game.font_black, Color(1.0, 0.86, 0.45))
	box.add_child(l)
	return box


func _sub_label(text: String) -> Label:
	return UiStyle.label(text, 16, Game.font_bold, UiStyle.TEXT_DIM)


func _small_button(text: String) -> Button:
	var b := UiStyle.button(text, 16, 150)
	b.custom_minimum_size = Vector2(150, 44)
	return b


func _option_row(parent: Control, key: String, names: Array[String], columns: int) -> void:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)
	var buttons: Array[Button] = []
	for i in range(names.size()):
		var b := Button.new()
		b.text = names[i]
		b.custom_minimum_size = Vector2(0, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", Game.font_bold)
		b.add_theme_font_size_override("font_size", 16)
		b.add_theme_stylebox_override("normal", UiStyle.panel(12, Color(1, 1, 1, 0.1), 8, false))
		b.add_theme_stylebox_override("hover", UiStyle.panel(12, Color(1, 1, 1, 0.22), 8, false))
		b.add_theme_stylebox_override("pressed", UiStyle.panel(12, UiStyle.ACCENT_DARK, 8, false))
		b.add_theme_stylebox_override("disabled", UiStyle.panel(12, Color(1, 1, 1, 0.04), 8, false))
		b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
		b.pressed.connect(func() -> void: _set_value(key, i))
		grid.add_child(b)
		buttons.append(b)
	_options[key] = buttons


func _swatch_row(parent: Control, key: String, colors: Array, with_picker: bool) -> void:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	parent.add_child(flow)
	var buttons: Array[Button] = []
	for c in colors:
		var col: Color = c
		var b := Button.new()
		b.custom_minimum_size = Vector2(40, 40)
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("color", col)
		b.pressed.connect(func() -> void: _set_value(key, col))
		flow.add_child(b)
		buttons.append(b)
	_swatches[key] = buttons
	if with_picker:
		var picker := ColorPickerButton.new()
		picker.custom_minimum_size = Vector2(84, 40)
		picker.text = "eigene"
		picker.edit_alpha = false
		picker.add_theme_font_override("font", Game.font_bold)
		picker.add_theme_font_size_override("font_size", 14)
		picker.color_changed.connect(func(c: Color) -> void: _set_value(key, c))
		flow.add_child(picker)
		_pickers[key] = picker


func _slider(parent: Control, key: String, title: String, lo: String, hi: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var l := UiStyle.label(title, 17, Game.font_bold)
	l.custom_minimum_size = Vector2(90, 0)
	row.add_child(l)
	row.add_child(UiStyle.label(lo, 14, Game.font_semibold, UiStyle.TEXT_DIM))
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.01
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 30)
	s.value_changed.connect(func(v: float) -> void:
		if not _updating:
			_set_value(key, v))
	row.add_child(s)
	row.add_child(UiStyle.label(hi, 14, Game.font_semibold, UiStyle.TEXT_DIM))
	var val := UiStyle.label("", 15, Game.font_bold, Color(1.0, 0.9, 0.6))
	val.custom_minimum_size = Vector2(64, 0)
	row.add_child(val)
	_sliders[key] = s
	_slider_values[key] = val


# ============================================================================================
# Daten <-> Oberfläche
# ============================================================================================

func _cur() -> SimData:
	return sims[current]


func _cur_app() -> Dictionary:
	return sims[current].appearance


func _set_value(key: String, value: Variant) -> void:
	if _updating:
		return
	var app := _cur_app()
	app[key] = value
	if key == "body":
		# Bei Wechsel der Körperform passende Standard-Frisur, wenn bisher Standard
		var other := Appearance.default_for(1 - int(value))
		if int(app["hair"]) == int(other["hair"]):
			app["hair"] = Appearance.default_for(int(value))["hair"]
	sims[current].appearance = Appearance.sanitize(app)
	_refresh_controls()
	_refresh_list()
	_rebuild_timer = 0.12


func _on_name_changed(text: String) -> void:
	_cur().sim_name = text.strip_edges()
	_refresh_list()


func _select(i: int) -> void:
	current = clampi(i, 0, sims.size() - 1)
	_name_edit.text = _cur().sim_name
	_refresh_controls()
	_refresh_list()
	_rebuild_now()
	_update_camera(true)


func _refresh_controls() -> void:
	_updating = true
	var app := _cur_app()
	for key in _sliders:
		(_sliders[key] as HSlider).value = float(app[key])
	(_slider_values["height"] as Label).text = ("%.2f m" % Appearance.height_meters(app)).replace(".", ",")
	(_slider_values["weight"] as Label).text = "%d %%" % int(round(float(app["weight"]) * 100.0))
	(_slider_values["muscle"] as Label).text = "%d %%" % int(round(float(app["muscle"]) * 100.0))
	for key in _options:
		var buttons: Array = _options[key]
		var sel := int(app[key])
		for i in range(buttons.size()):
			var b: Button = buttons[i]
			var on := i == sel
			b.add_theme_stylebox_override("normal", UiStyle.panel(12, UiStyle.ACCENT if on else Color(1, 1, 1, 0.1), 8, false))
			b.add_theme_color_override("font_color", Color(0.06, 0.12, 0.1) if on else Color(1, 1, 1))
	var dress := int(app["top"]) == Appearance.TOP_DRESS
	for b in _options["bottom"]:
		(b as Button).disabled = dress
	for b in _swatches["bottom_color"]:
		(b as Button).disabled = dress
	for key in _swatches:
		var cur: Color = app[key]
		for b in _swatches[key]:
			var bc: Color = (b as Button).get_meta("color")
			var on := bc.is_equal_approx(cur)
			var sb := StyleBoxFlat.new()
			sb.bg_color = bc
			sb.set_corner_radius_all(20)
			sb.anti_aliasing = true
			sb.border_color = Color(1, 1, 1) if on else Color(0, 0, 0, 0.35)
			sb.set_border_width_all(4 if on else 2)
			for st in ["normal", "hover", "pressed", "disabled"]:
				(b as Button).add_theme_stylebox_override(st, sb)
		if _pickers.has(key):
			(_pickers[key] as ColorPickerButton).color = cur
	_updating = false


func _refresh_list() -> void:
	for c in _sim_list.get_children():
		c.queue_free()
	for i in range(sims.size()):
		var s := sims[i]
		var app := s.appearance
		var nm := s.sim_name if s.sim_name != "" else "(ohne Namen)"
		var b := Button.new()
		b.text = "%d.  %s   ·   %s, %s" % [i + 1, nm, Appearance.BODY_NAMES[int(app["body"])],
				("%.2f m" % Appearance.height_meters(app)).replace(".", ",")]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 48)
		b.add_theme_font_override("font", Game.font_bold)
		b.add_theme_font_size_override("font_size", 17)
		var on := i == current
		b.add_theme_stylebox_override("normal", UiStyle.panel(14, UiStyle.ACCENT if on else Color(1, 1, 1, 0.1), 10, false))
		b.add_theme_stylebox_override("hover", UiStyle.panel(14, UiStyle.ACCENT if on else Color(1, 1, 1, 0.2), 10, false))
		b.add_theme_color_override("font_color", Color(0.06, 0.12, 0.1) if on else Color(1, 1, 1))
		b.add_theme_color_override("font_hover_color", Color(0.06, 0.12, 0.1) if on else Color(1, 1, 1))
		b.pressed.connect(func() -> void: _select(i))
		_sim_list.add_child(b)
	_add_button.disabled = sims.size() >= Game.MAX_SIMS
	_remove_button.disabled = sims.size() <= 1
	var extra := "" if not edit_mode else "\nGeld, Job und Position bleiben erhalten."
	_info_label.text = "%d von %d Figuren. Jede Figur startet mit %s und hat eigenes Geld und einen eigenen Job.%s" % [
			sims.size(), Game.MAX_SIMS, SimData.format_money(Game.START_MONEY), extra]


func _add_sim() -> void:
	if sims.size() >= Game.MAX_SIMS:
		return
	var body := 1 - int(_cur_app()["body"])
	var s := SimData.create(Appearance.random_name(_rng, body), Appearance.random(_rng, body))
	s.money = Game.START_MONEY
	sims.append(s)
	_select(sims.size() - 1)


func _remove_sim() -> void:
	if sims.size() <= 1:
		return
	sims.remove_at(current)
	_select(mini(current, sims.size() - 1))


func _randomize_current() -> void:
	var body := int(_cur_app()["body"])
	_cur().appearance = Appearance.random(_rng, body)
	_refresh_controls()
	_refresh_list()
	_rebuild_now()


func _finish() -> void:
	for i in range(sims.size()):
		if sims[i].sim_name.strip_edges() == "":
			sims[i].sim_name = Appearance.random_name(_rng, int(sims[i].appearance["body"]))
	finished.emit(sims)


# ============================================================================================
# Vorschau
# ============================================================================================

func _rebuild_now() -> void:
	_rebuild_timer = -1.0
	preview.build_from(_cur_app())
	preview.rotation.y = _yaw
	_update_camera(false)


func _update_camera(snap: bool) -> void:
	if preview == null or preview.dims.is_empty():
		return
	var h := preview.stand_height
	if _face_view:
		var head_y := h - 0.1 + 0.18
		_cam_pos = Vector3(PREVIEW_X * 0.28, head_y + 0.05, 1.45)
		_cam_look = Vector3(PREVIEW_X * 0.28, head_y - 0.03, 0.0)
	else:
		_cam_pos = Vector3(PREVIEW_X, 1.15 + (h - 1.75) * 0.5, 4.6)
		_cam_look = Vector3(PREVIEW_X, 0.98 + (h - 1.75) * 0.5, 0.0)
	if snap:
		cam.position = _cam_pos
		cam.look_at(_cam_look)


func _process(delta: float) -> void:
	if _rebuild_timer >= 0.0:
		_rebuild_timer -= delta
		if _rebuild_timer < 0.0:
			_rebuild_now()
	cam.position = cam.position.lerp(_cam_pos, 1.0 - exp(-6.0 * delta))
	var look_now := cam.position + -cam.global_transform.basis.z
	var want_dir := (_cam_look - cam.position).normalized()
	var dir := (look_now - cam.position).normalized().lerp(want_dir, 1.0 - exp(-8.0 * delta))
	cam.look_at(cam.position + dir)


func _physics_process(delta: float) -> void:
	preview.rotation.y = lerp_angle(preview.rotation.y, _yaw, 1.0 - exp(-10.0 * delta))
	preview.animate(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
	elif event is InputEventMouseMotion and _dragging:
		_yaw += (event as InputEventMouseMotion).relative.x * 0.012
