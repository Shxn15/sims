extends Node3D
## Vorschau der neuen organischen Figuren (HumanFigure): 4 unterschiedlich eingestellte Figuren im
## Fotostudio-Licht. Speichert Ganzkörperbild + Gesichts-Nahaufnahmen.
## Aufruf: xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --resolution 1600x900 \
##         res://tests/human_preview.tscn -- --out=DIR [--only=full|faces|expr]

var out_dir := "res://tests/output"
var figures: Array[HumanFigure] = []
var cam: Camera3D


func _specs() -> Array:
	var specs: Array = []
	# 1) Lange braune Haare, grüne Augen, Sommersprossen, olivgrünes Shirt, braune Jeans (Referenz 1)
	var a := Appearance.default_for(1)
	a.merge({"height": 0.45, "weight": 0.35, "muscle": 0.35, "skin": Color(0.96, 0.78, 0.68),
		"hair": 3, "hair_color": Color(0.36, 0.2, 0.12), "eye_color": Color(0.42, 0.58, 0.42),
		"top": 0, "top_color": Color(0.36, 0.38, 0.27), "bottom_color": Color(0.42, 0.28, 0.2),
		"shoe_color": Color(0.93, 0.93, 0.92), "freckles": 0.55, "blush": 0.55,
		"face_width": 0.4, "jaw": 0.35, "chin": 0.45, "cheeks": 0.6, "nose": 0.4, "lips": 0.55, "eye_size": 0.65}, true)
	specs.append(a)
	# 2) Muskulös, dunkle Haut, schwarzer Mittelscheitel, schwarze Jeans (Referenz 2)
	a = Appearance.default_for(0)
	a.merge({"height": 0.65, "weight": 0.45, "muscle": 0.9, "skin": Color(0.48, 0.3, 0.21),
		"hair": 0, "hair_color": Color(0.05, 0.04, 0.04), "eye_color": Color(0.25, 0.15, 0.08),
		"top": 0, "top_color": Color(0.9, 0.9, 0.88), "bottom_color": Color(0.12, 0.12, 0.13),
		"shoe_color": Color(0.95, 0.95, 0.95), "beard": 1, "shoulders": 0.75, "hips": 0.4, "waist": 0.35,
		"face_width": 0.55, "jaw": 0.7, "chin": 0.55, "cheeks": 0.55, "nose": 0.65, "lips": 0.7, "eye_size": 0.45}, true)
	specs.append(a)
	# 3) Schlank, gebräunt, Mittelscheitel (Referenz 4), gestreiftes Shirt, helle Jeans (Referenz 3/4)
	a = Appearance.default_for(0)
	a.merge({"height": 0.55, "weight": 0.4, "muscle": 0.55, "skin": Color(0.86, 0.63, 0.5),
		"hair": 0, "hair_color": Color(0.25, 0.14, 0.08), "eye_color": Color(0.55, 0.38, 0.22),
		"top": 0, "top_color": Color(0.93, 0.91, 0.86), "accent": Color(0.62, 0.58, 0.52), "top_pattern": 1,
		"bottom_color": Color(0.9, 0.89, 0.86), "shoe_color": Color(0.96, 0.96, 0.96), "beard": 2,
		"face_width": 0.45, "jaw": 0.65, "chin": 0.6, "cheeks": 0.65, "nose": 0.5, "lips": 0.55, "eye_size": 0.4}, true)
	specs.append(a)
	# 4) Kurviger, blondes langes Haar (Referenz 3), Kleid mit Camouflage-Muster in Orange
	a = Appearance.default_for(1)
	a.merge({"height": 0.6, "weight": 0.62, "muscle": 0.3, "skin": Color(0.94, 0.75, 0.64),
		"hair": 3, "hair_color": Color(0.86, 0.66, 0.4), "eye_color": Color(0.42, 0.55, 0.8),
		"top": 4, "top_color": Color(0.95, 0.5, 0.2), "accent": Color(0.4, 0.6, 0.6), "top_pattern": 4,
		"shoe_color": Color(0.85, 0.55, 0.25), "hips": 0.8, "waist": 0.4, "bust": 0.65,
		"face_width": 0.5, "jaw": 0.4, "chin": 0.5, "cheeks": 0.7, "nose": 0.45, "lips": 0.6, "eye_size": 0.6}, true)
	specs.append(a)
	return specs


func _ready() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg.begins_with("--only="):
			only = arg.substr(7)
	DirAccess.make_dir_recursive_absolute(out_dir)
	_studio()
	var specs := _specs()
	for i in specs.size():
		var f := HumanFigure.new()
		add_child(f)
		f.build_from(specs[i])
		f.position = Vector3(-1.5 + i * 1.0, 0.0, 0.0)
		f.rotation.y = [0.25, -0.1, 0.12, -0.25][i]
		figures.append(f)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--param="):   # Debug: --param=Teil:Name:Wert
			var pp := arg.substr(8).split(":")
			for f in figures:
				f.mats[pp[0]].set_shader_parameter(pp[1], float(pp[2]))
	figures[0].set_expression(0.0, 0.35, 0.0)
	figures[2].set_expression(0.0, 0.6, 0.12)
	cam = Camera3D.new()
	add_child(cam)
	cam.make_current()
	if only == "" or only == "full":
		cam.fov = 30.0
		cam.position = Vector3(0.0, 1.0, 6.3)
		cam.look_at(Vector3(0.0, 0.9, 0.0))
		await _shot("human_full.png")
	if only == "" or only == "faces":
		for i in figures.size():
			var f := figures[i]
			var head := f.to_global(Vector3(0, f.stand_height - 0.12, 0))
			var fwd := f.global_transform.basis.z
			cam.fov = 24.0
			cam.position = head + fwd * 0.95 + Vector3(0.0, 0.03, 0.0)
			cam.look_at(head + Vector3(0, -0.04, 0))
			await _shot("human_face_%d.png" % (i + 1))
	if only == "" or only == "live":
		# Regler live zur Laufzeit ändern (Körper + Kleidung + Knochen passen sich an)
		figures[0].set_value("weight", 0.95)
		figures[1].set_value("masculine", 0.0)
		figures[2].set_value("height", 1.0)
		figures[2].set_value("muscle", 0.05)
		figures[2].set_value("shoulders", 0.2)
		figures[3].set_value("weight", 0.15)
		figures[3].set_value("hips", 0.3)
		cam.fov = 30.0
		cam.position = Vector3(0.0, 1.0, 6.3)
		cam.look_at(Vector3(0.0, 0.9, 0.0))
		await _shot("human_live_sliders.png")
	if only == "top":
		var f := figures[0]
		cam.fov = 30.0
		cam.position = f.to_global(Vector3(0, f.stand_height + 0.6, 0.25))
		cam.look_at(f.to_global(Vector3(0, f.stand_height - 0.1, 0)))
		await _shot("human_top.png")
	if only == "eyes":
		var f := figures[0]
		var head := f.to_global(Vector3(0, f.stand_height - 0.1, 0))
		cam.fov = 12.0
		cam.position = head + f.global_transform.basis.z * 0.9
		cam.look_at(head)
		await _shot("human_eyes_1.png")
		f = figures[1]
		head = f.to_global(Vector3(0, f.stand_height - 0.1, 0))
		cam.position = head + f.global_transform.basis.z * 0.9
		cam.look_at(head)
		await _shot("human_eyes_2.png")
	if only == "feet":
		cam.fov = 30.0
		cam.position = Vector3(-1.0, 0.35, 1.6)
		cam.look_at(Vector3(-1.0, 0.08, 0.0))
		await _shot("human_feet.png")
	if only == "expr":
		var f := figures[0]
		var head := f.to_global(Vector3(0, f.stand_height - 0.12, 0))
		var fwd := f.global_transform.basis.z
		cam.fov = 24.0
		cam.position = head + fwd * 0.95
		cam.look_at(head + Vector3(0, -0.04, 0))
		var exprs := [[0.0, 1.0, 0.1, 0.0], [1.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.8, 0.0], [0.0, 0.2, 0.3, 0.8]]
		for k in exprs.size():
			var e: Array = exprs[k]
			f.set_expression(e[0], e[1], e[2], e[3])
			await _shot("human_expr_%d.png" % (k + 1))
	get_tree().quit()


func _shot(file: String) -> void:
	for i in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s" % [out_dir, file]
	img.save_png(path)
	print("saved ", path)


func _studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.8, 0.8, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.82, 0.86)
	env.ambient_light_energy = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.6
	env.tonemap_white = 4.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-28, -22, 0)
	key.light_energy = 0.34
	key.shadow_enabled = true
	key.shadow_blur = 2.0
	key.directional_shadow_max_distance = 12.0
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-8, 35, 0)
	fill.light_energy = 0.24
	fill.light_color = Color(0.92, 0.95, 1.0)
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-25, 165, 0)
	rim.light_energy = 0.28
	rim.light_color = Color(1.0, 0.97, 0.92)
	add_child(rim)
	var floor_ := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(30, 30)
	floor_.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.62, 0.62, 0.63)
	fm.roughness = 0.95
	floor_.material_override = fm
	add_child(floor_)
