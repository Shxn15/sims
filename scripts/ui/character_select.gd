class_name CharacterSelect
extends Node3D
## Startbildschirm: Auswahl zwischen Mann und Frau. Beide Charaktere stehen auf einer Bühne,
## der überfahrene Charakter winkt. Auswahl per Klick, Pfeiltasten + Enter.

signal character_chosen(gender: int)

var models: Array[CharacterModel] = []
var rings: Array[MeshInstance3D] = []
var ring_mats: Array[StandardMaterial3D] = []
var cards: Array[Button] = []
var hovered := -1
var cycle: DayNightCycle
var cam: Camera3D
var _chosen := false
var _keyboard_focus := false


func _ready() -> void:
	cycle = DayNightCycle.new()
	cycle.start_hour = 17.2
	cycle.cloud_coverage = 0.42
	add_child(cycle)
	cycle.time_scale = 0.0
	_build_stage()
	_build_models()
	cam = Camera3D.new()
	cam.fov = 36.0
	cam.far = 2000.0
	add_child(cam)
	cam.position = Vector3(0.0, 1.22, 4.6)
	cam.look_at(Vector3(0.0, 0.98, 0.0))
	cam.make_current()
	cam.add_child(CameraRig.make_character_fill_light())
	_build_ui()


func _build_stage() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	plane.subdivide_width = 4
	plane.subdivide_depth = 4
	ground.mesh = plane
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://shaders/ground.gdshader")
	gmat.set_shader_parameter("plaza_half", -5.0)
	ground.material_override = gmat
	add_child(ground)

	var stage := MeshInstance3D.new()
	stage.mesh = MeshFactory.cylinder(2.5, 2.45, 0.18, 48, 0.05)
	stage.material_override = MeshFactory.material(Color(0.96, 0.93, 0.87), 0.55)
	add_child(stage)
	var inlay := MeshInstance3D.new()
	inlay.mesh = MeshFactory.cylinder(2.15, 2.15, 0.012, 48, 0.004)
	inlay.material_override = MeshFactory.material(Color(0.55, 0.82, 0.72), 0.5)
	inlay.position.y = 0.175
	add_child(inlay)

	# Ein paar Bäume und Büsche im Hintergrund
	var foliage := ShaderMaterial.new()
	foliage.shader = load("res://shaders/foliage.gdshader")
	var trunk_mat := MeshFactory.material(Color(0.47, 0.32, 0.22), 0.9)
	var spots := [Vector3(-5.5, 0, -7), Vector3(4.8, 0, -8.5), Vector3(-10, 0, -14), Vector3(9.5, 0, -13), Vector3(1.5, 0, -18),
		Vector3(-3.2, 0, -12.5), Vector3(14, 0, -20), Vector3(-15, 0, -22)]
	for i in spots.size():
		var root := Node3D.new()
		root.position = spots[i]
		root.scale = Vector3.ONE * (1.0 + 0.15 * (i % 3))
		add_child(root)
		var trunk := MeshInstance3D.new()
		trunk.mesh = MeshFactory.cylinder(0.22, 0.14, 2.6, 10, 0.05)
		trunk.material_override = trunk_mat
		root.add_child(trunk)
		var crown := MeshInstance3D.new()
		crown.mesh = MeshFactory.blob(1.5, 0.18, 40 + i, Vector3(1, 0.9, 1), 24, 16)
		crown.material_override = foliage
		crown.position.y = 3.2
		root.add_child(crown)
	for i in range(7):
		var bush := MeshInstance3D.new()
		bush.mesh = MeshFactory.blob(0.7, 0.2, 70 + i, Vector3(1, 0.7, 1), 18, 12)
		bush.material_override = foliage
		bush.position = Vector3(-6.0 + i * 2.1, 0.2, -4.5 - (i % 2) * 1.3)
		add_child(bush)


func _build_models() -> void:
	for i in range(2):
		var m := CharacterModel.new()
		add_child(m)
		m.build(Game.Gender.MALE if i == 0 else Game.Gender.FEMALE)
		var x := -0.75 if i == 0 else 0.75
		m.position = Vector3(x, 0.18, 0.0)
		m.rotation.y = PI + (0.22 if i == 0 else -0.22)
		models.append(m)
		var ring := MeshInstance3D.new()
		ring.mesh = MeshFactory.torus_arc(0.48, 0.022, TAU, 48, 8)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.45, 0.95, 0.7, 0.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = mat
		ring.rotation.x = PI * 0.5
		ring.position = Vector3(x, 0.2, 0.0)
		add_child(ring)
		rings.append(ring)
		ring_mats.append(mat)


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
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_panel.add_child(top)
	var title := UiStyle.label(Game.GAME_TITLE, 78, Game.font_black, UiStyle.TEXT, 0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(title)
	var sub := UiStyle.label("Wähle deinen Charakter", 28, Game.font_bold, Color(1.0, 0.88, 0.55), 0)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(sub)

	var bottom := HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 230)
	bottom.position = Vector2(-415, -190)
	root.add_child(bottom)
	var names := ["Mann", "Frau"]
	for i in range(2):
		var b := UiStyle.button(names[i], 34, 300)
		b.custom_minimum_size = Vector2(300, 76)
		b.add_theme_stylebox_override("normal", UiStyle.panel(20, Color(0.07, 0.09, 0.16, 0.66), 12))
		b.mouse_entered.connect(func() -> void: _set_hover(i))
		b.focus_entered.connect(func() -> void: _set_hover(i))
		b.pressed.connect(func() -> void: _choose(i))
		bottom.add_child(b)
		cards.append(b)

	var info := UiStyle.label("%s  ·  Klicke auf einen Charakter  ·  F11 Vollbild" % Game.GAME_VERSION, 18, Game.font_semibold, Color(1, 1, 1, 0.75), 4)
	info.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.position = Vector2(-300, -60)
	info.custom_minimum_size = Vector2(600, 0)
	root.add_child(info)


func _set_hover(i: int) -> void:
	hovered = i


func _process(_delta: float) -> void:
	if _chosen:
		return
	# Maus über linker/rechter Bildschirmhälfte -> Charakter hervorheben
	if not _keyboard_focus:
		var vp := get_viewport()
		var mouse := vp.get_mouse_position()
		var w := vp.get_visible_rect().size.x
		if mouse.y < vp.get_visible_rect().size.y * 0.86 and mouse.y > 160.0:
			if mouse.x > w * 0.2 and mouse.x < w * 0.5:
				hovered = 0
			elif mouse.x >= w * 0.5 and mouse.x < w * 0.8:
				hovered = 1


func _physics_process(delta: float) -> void:
	for i in models.size():
		var m := models[i]
		m.wave_target = 1.0 if i == hovered else 0.0
		m.animate(delta)
		var a := ring_mats[i].albedo_color.a
		ring_mats[i].albedo_color.a = move_toward(a, 0.9 if i == hovered else 0.0, delta * 4.0)
		if i < cards.size():
			var target_scale := 1.08 if i == hovered else 1.0
			cards[i].pivot_offset = cards[i].size * 0.5
			cards[i].scale = cards[i].scale.lerp(Vector2.ONE * target_scale, 1.0 - exp(-10.0 * delta))
			cards[i].modulate = Color(1, 1, 1, 1) if i == hovered else Color(0.85, 0.88, 0.95, 0.9)


func _unhandled_input(event: InputEvent) -> void:
	if _chosen:
		return
	if event is InputEventMouseMotion:
		_keyboard_focus = false
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and hovered >= 0:
		_choose(hovered)
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("move_left"):
		_keyboard_focus = true
		hovered = 0
		cards[0].grab_focus()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("move_right"):
		_keyboard_focus = true
		hovered = 1
		cards[1].grab_focus()
	elif event.is_action_pressed("ui_accept") and hovered >= 0:
		_choose(hovered)


func _choose(i: int) -> void:
	if _chosen:
		return
	_chosen = true
	hovered = i
	character_chosen.emit(Game.Gender.MALE if i == 0 else Game.Gender.FEMALE)
