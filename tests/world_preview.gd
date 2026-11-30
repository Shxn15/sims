extends Node3D
## Render-Vorschau der Testwelt zu verschiedenen Uhrzeiten (nur für Entwicklung).
## Aufruf: godot --path . res://tests/world_preview.tscn -- --out=/pfad --hours=9,13,19
## Optional: --cam=x,y,z --look=x,y,z

var out_dir := "res://tests/output"
var hours: Array[float] = [9.0, 13.0, 18.7, 19.5, 23.0]
var cycle: DayNightCycle
var cam: Camera3D


func _ready() -> void:
	var cam_pos := Vector3(7.0, 4.5, 24.0)
	var look := Vector3(-2.0, 1.0, -6.0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg.begins_with("--hours="):
			hours.clear()
			for h in arg.substr(8).split(","):
				hours.append(float(h))
		elif arg.begins_with("--cam="):
			var c := arg.substr(6).split(",")
			cam_pos = Vector3(float(c[0]), float(c[1]), float(c[2]))
		elif arg.begins_with("--look="):
			var l := arg.substr(7).split(",")
			look = Vector3(float(l[0]), float(l[1]), float(l[2]))
	DirAccess.make_dir_recursive_absolute(out_dir)
	var level := TestLevel.new()
	add_child(level)
	cycle = DayNightCycle.new()
	cycle.start_hour = hours[0]
	add_child(cycle)
	level.register_lamps(cycle)
	cycle.time_scale = 0.0
	cam = Camera3D.new()
	cam.fov = 60.0
	cam.far = 2000.0
	add_child(cam)
	cam.position = cam_pos
	cam.look_at(look)
	_run.call_deferred()


func _run() -> void:
	for h in hours:
		cycle.time_of_day = h
		cycle.skip_hours(0.0)
		for i in range(14):
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := "%s/world_%05.2f.png" % [out_dir, h]
		img.save_png(path)
		print("saved ", path, "  sun_alt=", snappedf(cycle.sun_altitude, 0.1))
	get_tree().quit()
