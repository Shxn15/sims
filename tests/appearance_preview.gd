extends Node3D
## Entwickler-Vorschau: stellt Figuren mit verschiedenen Frisuren/Outfits nebeneinander und speichert ein Bild.
## Aufruf: xvfb-run godot --path . res://tests/appearance_preview.tscn -- --out=DIR

var out_dir := "res://tests/output"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var cycle := DayNightCycle.new()
	cycle.start_hour = 11.0
	add_child(cycle)
	cycle.time_scale = 0.0
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	ground.material_override = MeshFactory.material(Color(0.75, 0.8, 0.72), 0.9)
	add_child(ground)
	var specs: Array = []
	for style in range(Appearance.HAIR_NAMES.size()):
		var a := Appearance.default_for(1 if style in [1, 2, 3, 5] else 0)
		a["hair"] = style
		a["top"] = style % Appearance.TOP_NAMES.size()
		a["bottom"] = [0, 1, 2, 0, 1, 0, 0, 1][style]
		a["hair_color"] = Appearance.HAIR_COLORS[(style * 3) % Appearance.HAIR_COLORS.size()]
		a["top_color"] = Appearance.CLOTH_COLORS[(style * 5) % Appearance.CLOTH_COLORS.size()]
		a["beard"] = 2 if style == 7 else (1 if style == 6 else 0)
		a["glasses"] = 1 if style in [3, 6] else 0
		a["height"] = [0.5, 0.2, 0.8, 0.6, 0.4, 0.5, 0.9, 0.3][style]
		a["weight"] = [0.5, 0.3, 0.6, 0.4, 0.9, 0.5, 0.7, 0.1][style]
		a["muscle"] = [0.3, 0.2, 0.3, 0.4, 0.2, 0.3, 0.9, 0.1][style]
		specs.append(a)
	var face := "--face" in OS.get_cmdline_user_args()
	var models: Array[CharacterModel] = []
	for i in specs.size():
		var m := CharacterModel.new()
		add_child(m)
		m.build_from(specs[i])
		m.position = Vector3(-4.9 + i * 1.4, 0.0, 0.0)
		m.rotation.y = PI + (0.5 if face else 0.25)
		models.append(m)
	if "--uniform" in OS.get_cmdline_user_args():
		for m in models:
			m.set_uniform(true)
	var cam := Camera3D.new()
	cam.fov = 40.0 if not face else 26.0
	add_child(cam)
	var shift := 0.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shift="):
			shift = float(arg.substr(8))
	if face:
		cam.position = Vector3(shift, 1.62, 4.2)
		cam.look_at(Vector3(shift, 1.5, 0.0))
	else:
		cam.position = Vector3(0.0, 1.3, 9.5)
		cam.look_at(Vector3(0.0, 0.95, 0.0))
	cam.make_current()
	cam.add_child(CameraRig.make_character_fill_light())
	for i in range(40):
		for m in models:
			m.animate(1.0 / 30.0)
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var path := "%s/appearance%s.png" % [out_dir, ("_face%d" % int(shift)) if face else ""]
	img.save_png(path)
	print("saved ", path)
	get_tree().quit()
