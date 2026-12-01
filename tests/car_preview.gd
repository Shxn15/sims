extends Node3D
## Fotostudio für Automodelle (nur Entwicklung, braucht Rendering):
## stellt Autos auf eine Fläche und speichert Bilder aus mehreren Blickwinkeln.
## Aufruf: xvfb-run godot --path . --resolution 1280x720 res://tests/car_preview.tscn -- --out=DIR [--kinds=a,b] [--views=...]

var out_dir := "res://tests/output/cars"
var kinds: PackedStringArray = ["compact", "sports", "super", "pickup", "family"]
var views: PackedStringArray = ["fl", "rr", "side", "top", "front", "rear", "open", "interior"]
var tuning := ""
var cam: Camera3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg.begins_with("--kinds="):
			kinds = arg.substr(8).split(",")
		elif arg.begins_with("--views="):
			views = arg.substr(8).split(",")
		elif arg.begins_with("--tuning="):
			tuning = arg.substr(9)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.35, 0.55, 0.85)
	sm.sky_horizon_color = Color(0.75, 0.82, 0.9)
	sm.ground_horizon_color = Color(0.6, 0.6, 0.6)
	sm.ground_bottom_color = Color(0.3, 0.3, 0.3)
	sky.sky_material = sm
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.62, 0.62, 0.6)
	gm.roughness = 0.9
	ground.material_override = gm
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.current = true
	_run.call_deferred()


func _shot(n: String) -> void:
	for i in range(4):
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, n])
	print("Bild: ", n)


func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)


func _run() -> void:
	for k in kinds:
		var model := CarModel.new()
		add_child(model)
		var t := CarTuning.new()
		t.kind = k
		if tuning != "":
			t.randomize_visual(RandomNumberGenerator.new(), true)
		model.build_tuned(t)
		model.set_detailed(true)
		model.update_parts(0.016)
		var hl: float = CarModel.SPECS[k]["half_l"]
		var h := 0.8
		for v in views:
			match v:
				"fl":
					_look(Vector3(-4.2, 2.0, -hl - 3.2), Vector3(0, h, 0))
				"rr":
					_look(Vector3(4.0, 2.2, hl + 3.4), Vector3(0, h, 0))
				"side":
					_look(Vector3(-8.5, 1.0, 0), Vector3(0, h * 0.9, 0))
				"top":
					_look(Vector3(-0.01, 9.0, 0.5), Vector3(0, 0, 0))
				"front":
					_look(Vector3(0, 1.1, -hl - 5.0), Vector3(0, h, 0))
				"rear":
					_look(Vector3(0, 1.4, hl + 5.0), Vector3(0, h, 0))
				"open":
					for i in range(model.door_angles.size()):
						model.door_angles[i] = 1.0
					model.trunk_open = 1.0
					model.update_parts(0.016)
					_look(Vector3(-4.0, 2.6, 4.6), Vector3(0, h, 0))
				"topopen":
					for i in range(model.door_angles.size()):
						model.door_angles[i] = 1.0
					model.trunk_open = 1.0
					model.update_parts(0.016)
					_look(Vector3(-0.01, 9.0, 0.5), Vector3(0, 0, 0))
				"interior":
					for i in range(model.door_angles.size()):
						model.door_angles[i] = 1.0
					model.update_parts(0.016)
					_look(Vector3(-2.4, 1.6, 0.2), Vector3(0, h * 0.9, -0.1))
				"wheel":
					var wp: Vector3 = CarModel.SPECS[k]["wheels"][0]
					_look(Vector3(wp.x - 1.6, 0.6, wp.z - 0.9), Vector3(wp.x, 0.35, wp.z))
				"hoodtop":
					_look(Vector3(-1.6, 2.4, -hl - 1.2), Vector3(0, 0.6, -hl + 0.9))
				"under":
					_look(Vector3(-3.0, 0.5, -3.5), Vector3(0, 0.3, 0))
			await _shot("%s_%s" % [k, v])
			for i in range(model.door_angles.size()):
				model.door_angles[i] = 0.0
			model.trunk_open = 0.0
			model.update_parts(0.016)
		model.queue_free()
		await get_tree().process_frame
	get_tree().quit()
