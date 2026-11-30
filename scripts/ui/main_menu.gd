class_name MainMenu
extends Node3D
## Hauptmenü: Weiterspielen (lokaler Spielstand), Neues Spiel (-> Charakter-Editor), Beenden.
## Im Hintergrund steht der Haushalt aus dem Spielstand (oder zwei Beispiel-Figuren) auf einer Bühne.

signal continue_game
signal new_game

var cycle: DayNightCycle
var cam: Camera3D
var models: Array[CharacterModel] = []
var _new_confirm := 0.0
var _new_button: Button
var _continue_button: Button
var _t := 0.0


func _ready() -> void:
	cycle = DayNightCycle.new()
	cycle.start_hour = 17.2
	cycle.cloud_coverage = 0.42
	add_child(cycle)
	cycle.time_scale = 0.0
	Stage.build(self)
	_build_models()
	cam = Camera3D.new()
	cam.fov = 38.0
	cam.far = 2000.0
	add_child(cam)
	cam.position = Vector3(0.0, 1.3, 5.4)
	cam.look_at(Vector3(0.0, 0.95, 0.0))
	cam.make_current()
	cam.add_child(CameraRig.make_character_fill_light())
	_build_ui()


func _build_models() -> void:
	var apps: Array = []
	var info := Game.read_save_info()
	for d in info.get("sims", []):
		if d is Dictionary:
			apps.append(Appearance.sanitize(d.get("appearance", {})))
	if apps.is_empty():
		apps = [Appearance.default_for(0), Appearance.default_for(1)]
	apps = apps.slice(0, 4)
	var n := apps.size()
	for i in range(n):
		var m := CharacterModel.new()
		add_child(m)
		m.build_from(apps[i])
		var x := (float(i) - float(n - 1) * 0.5) * 0.95
		m.position = Vector3(x, 0.18, 0.0)
		m.rotation.y = PI - x * 0.18
		models.append(m)


func _build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(root)
	var top_anchor := Control.new()
	top_anchor.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top_anchor)
	var title_panel := PanelContainer.new()
	title_panel.add_theme_stylebox_override("panel", UiStyle.panel(30, Color(0.07, 0.09, 0.16, 0.5), 16))
	title_panel.custom_minimum_size = Vector2(720, 0)
	title_panel.position = Vector2(-360, 30)
	title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_anchor.add_child(title_panel)
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", -4)
	title_panel.add_child(top)
	var title := UiStyle.label(Game.GAME_TITLE, 78, Game.font_black)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(title)
	var sub := UiStyle.label("Das Leben in Sonnental", 28, Game.font_bold, Color(1.0, 0.88, 0.55))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(sub)

	var bottom := Control.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel(26, Color(0.07, 0.09, 0.16, 0.72), 20))
	panel.position = Vector2(-230, -330)
	panel.custom_minimum_size = Vector2(460, 0)
	bottom.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	var info := Game.read_save_info()
	if not info.is_empty():
		_continue_button = UiStyle.button("Weiterspielen", 30, 420)
		_continue_button.pressed.connect(func() -> void: continue_game.emit())
		vb.add_child(_continue_button)
		var names: Array[String] = []
		var money := 0
		for d in info.get("sims", []):
			if d is Dictionary:
				names.append(str(d.get("name", "?")))
				money += int(d.get("money", 0))
		var l := UiStyle.label("Tag %d · %s · zusammen %s" % [int(info.get("day", 1)), ", ".join(names), SimData.format_money(money)],
				16, Game.font_semibold, UiStyle.TEXT_DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(l)
	_new_button = UiStyle.button("Neues Spiel", 30, 420)
	_new_button.pressed.connect(_on_new)
	vb.add_child(_new_button)
	var quit := UiStyle.button("Beenden", 26, 420)
	quit.pressed.connect(func() -> void: get_tree().quit())
	vb.add_child(quit)
	(_continue_button if _continue_button else _new_button).grab_focus.call_deferred()
	var foot := UiStyle.label("%s  ·  Spielstand: %s  ·  F11 Vollbild" % [Game.GAME_VERSION, Game.save_folder()], 15, Game.font_semibold, Color(1, 1, 1, 0.7), 4)
	foot.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.position = Vector2(-500, -46)
	foot.custom_minimum_size = Vector2(1000, 0)
	root.add_child(foot)


func _on_new() -> void:
	if Game.has_save() and _new_confirm <= 0.0:
		_new_confirm = 4.0
		_new_button.text = "Alten Spielstand überschreiben?"
		return
	new_game.emit()


func _process(delta: float) -> void:
	_t += delta
	if _new_confirm > 0.0:
		_new_confirm -= delta
		if _new_confirm <= 0.0:
			_new_button.text = "Neues Spiel"


func _physics_process(delta: float) -> void:
	for i in range(models.size()):
		var m := models[i]
		# nacheinander winken
		var phase := fposmod(_t * 0.25 - i * 0.37, 1.0)
		m.wave_target = 1.0 if phase < 0.22 else 0.0
		m.animate(delta)
