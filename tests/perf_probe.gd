extends Node
## Misst GPU-/CPU-Zeit pro Frame für verschiedene Grafik-Einstellungen (nur Entwicklung).
## Aufruf: xvfb-run godot --path . res://tests/perf_probe.tscn -- [--frames=20] [--cam=x,y,z,yaw]

var world: GameWorld
var frames := 16
var results: Array = []
var _cam_spec := ""


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			frames = int(arg.substr(9))
		elif arg.begins_with("--cam="):
			_cam_spec = arg.substr(6)
	Game.selected_gender = Game.Gender.MALE
	world = GameWorld.new()
	world.start_hour = 10.0
	add_child(world)
	world.cycle.time_scale = 0.0
	world.hud._help_timer = 0.01
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_run.call_deferred()


func _measure(label: String) -> void:
	for i in range(6):
		await get_tree().process_frame
	var gpu := 0.0
	var cpu := 0.0
	var proc := 0.0
	var phys := 0.0
	var vp := get_viewport().get_viewport_rid()
	for i in range(frames):
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var line := "%-28s gpu %8.2f ms  rcpu %6.2f ms  proc %6.2f ms  phys %6.2f ms  draws %5d  prims %8d" % [
		label, gpu / frames, cpu / frames, proc / frames, phys / frames, int(draws), int(prims)]
	print(line)
	results.append(line)


func _run() -> void:
	if _cam_spec != "":
		var c := _cam_spec.split(",")
		world.player.teleport(Vector3(float(c[0]), float(c[1]), float(c[2])), float(c[3]) if c.size() > 3 else 0.0)
	for i in range(40):
		await get_tree().process_frame
	var env := world.cycle.environment
	await _measure("baseline (Hoch)")
	if "--breakdown" in OS.get_cmdline_user_args():
		await _breakdown()
		get_tree().quit()
		return
	if "--quick" in OS.get_cmdline_user_args():
		print("\n".join(PackedStringArray(results)))
		get_tree().quit()
		return
	var vp := get_viewport()
	env.ssil_enabled = false
	await _measure("- SSIL")
	env.ssao_enabled = false
	await _measure("- SSAO")
	var msaa := vp.msaa_3d
	vp.msaa_3d = Viewport.MSAA_DISABLED
	await _measure("- MSAA")
	vp.msaa_3d = msaa
	env.glow_enabled = false
	await _measure("- Glow")
	world.cycle.sun.light_angular_distance = 0.0
	await _measure("- PCSS (Sonne)")
	world.cycle.sun.shadow_enabled = false
	await _measure("- Sonnenschatten")
	env.fog_enabled = false
	await _measure("- Nebel")
	for n in world.find_children("*", "MultiMeshInstance3D", true, false):
		(n as MultiMeshInstance3D).visible = false
	await _measure("- Gras/Blumen")
	print("\n".join(PackedStringArray(results)))
	get_tree().quit()


func _breakdown() -> void:
	var groups := {
		"Gelaende": [], "Strassen": [], "Stadt": [], "Innen": [], "Glas": [], "Dach": [], "Baeume": [],
		"Deko": [], "Laternen": [], "Gras": [], "Autos": [], "NPCs": [], "Park": [], "Labels": [], "Tueren": []}
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		var nm := String(n.name)
		var path := String(n.get_path())
		var key := "Deko"
		if nm.begins_with("Gelaende") or nm.begins_with("FernesGelaende"):
			key = "Gelaende"
		elif nm.begins_with("Strassen"):
			key = "Strassen"
		elif nm.begins_with("Stadt"):
			key = "Stadt"
		elif nm.begins_with("Innen"):
			key = "Innen"
		elif nm.begins_with("Glas"):
			key = "Glas"
		elif nm.begins_with("Dach"):
			key = "Dach"
		elif nm.begins_with("tree_"):
			key = "Baeume"
		elif "Autos" in path:
			key = "Autos"
		elif "Fussgaenger" in path:
			key = "NPCs"
		elif "ParkourPark" in path:
			key = "Gras" if n is MultiMeshInstance3D else "Park"
		elif n is Label3D:
			key = "Labels"
		elif n.get_parent() is Door:
			key = "Tueren"
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh.mesh == CityProps.lamp_pole_mesh():
			key = "Laternen"
		groups[key].append(n)
	var all_prims := 0
	await _measure("alles")
	for n in groups["Deko"]:
		if n is MultiMeshInstance3D and String(n.name).begins_with("@"):
			var mm := (n as MultiMeshInstance3D).multimesh
			var tris := 0
			if mm.mesh:
				for si in range(mm.mesh.get_surface_count()):
					tris += mm.mesh.surface_get_array_index_len(si) / 3
			print("    MMI %s parent=%s inst=%d tris/inst=%d mat=%s" % [n.name, n.get_parent().name, mm.instance_count, tris, str(n.material_override)])
			break
	# Feinaufschlüsselung der Deko nach Namenspräfix
	var sub := {}
	for n in groups["Deko"]:
		var pre := String(n.name).split("_")[0]
		if pre.begins_with("@"):
			pre = pre.split("@")[1]     # anonyme Knoten nach Klasse zusammenfassen
		if n.get_parent() and String(n.get_parent().name) == "Model":
			pre = "Spielerfigur"
		if not sub.has(pre):
			sub[pre] = []
		sub[pre].append(n)
	for pre in sub:
		for n in sub[pre]:
			n.visible = false
		for i in range(3):
			await get_tree().process_frame
		print("  ohne Deko/%-14s (%3d): prims %8d" % [pre, sub[pre].size(), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))])
		for n in sub[pre]:
			n.visible = true
		await get_tree().process_frame
	for key in groups:
		for n in groups[key]:
			n.visible = false
		for i in range(4):
			await get_tree().process_frame
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		print("ohne %-10s (%3d Knoten): draws %5d  prims %8d" % [key, groups[key].size(), int(draws), int(prims)])
		for n in groups[key]:
			n.visible = true
		for i in range(2):
			await get_tree().process_frame
