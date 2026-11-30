extends Node
## Screenshots der Features aus Version 0.3 (nur Entwicklung, braucht Rendering):
## Strand mit Badegästen, Ozean-Boulevard (Tag/Nacht), Palmenpromenade, Yachthafen, Jetski zu zweit,
## Yacht mit Gästen, Treffen (Begleiter folgen), Mitfahrer im Auto, Handy (Kontakte, Auto), Umfahren, Karte.
## Aufruf: xvfb-run godot --path . --resolution 1600x900 res://tests/coast_shots.tscn -- --out=DIR [--only=a,b]

var out_dir := "res://tests/output"
var only: PackedStringArray = []
var world: GameWorld
var cam: Camera3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg.begins_with("--only="):
			only = arg.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.save_path = "user://test_coast_shots.json"
	var a := SimData.create("Lea", Appearance.default_for(1))
	a.appearance["hair"] = 3
	a.appearance["top"] = 2
	a.appearance["top_color"] = Appearance.CLOTH_COLORS[6]
	a.appearance["bottom"] = 1
	a.appearance["bottom_color"] = Appearance.CLOTH_COLORS[11]
	var b := SimData.create("Max", Appearance.default_for(0))
	b.appearance["top"] = 3
	b.appearance["top_color"] = Appearance.CLOTH_COLORS[2]
	b.appearance["bottom"] = 1
	var list: Array[SimData] = [a, b]
	Game.new_household(list)
	world = GameWorld.new()
	world.start_hour = 11.0
	world.autosave_enabled = false
	add_child(world)
	world.cycle.time_scale = 0.0
	world.hud._help_timer = 0.01
	_run.call_deferred()


func _want(n: String) -> bool:
	return only.is_empty() or n in only


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _phys(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _shot(n: String) -> void:
	await _frames(3)
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [out_dir, n]
	img.save_png(path)
	print("saved ", path)


func _free_cam(pos: Vector3, look: Vector3, fov := 60.0) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.far = 3000.0
		add_child(cam)
	cam.fov = fov
	cam.global_position = pos
	cam.look_at(look)
	cam.make_current()


func _player_cam() -> void:
	world.camera_rig.camera.make_current()


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30.0, p + Vector3.DOWN * 40.0, Game.LAYER_WORLD)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else p.y


func _hide_hud(on: bool) -> void:
	world.hud.root.visible = not on


func _wait_drive(p: Player) -> void:
	for i in range(400):
		if p.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame


func _run() -> void:
	await _phys(30)
	var p := world.player
	if _want("beach"):
		_hide_hud(true)
		_free_cam(Vector3(-36, 12.0, 416), Vector3(30, 0.5, 462), 60.0)
		await _phys(40)
		await _shot("beach")
		_free_cam(Vector3(95, 2.2, 444), Vector3(110, 0.6, 428), 58.0)
		await _phys(20)
		await _shot("beach_close")
		_hide_hud(false)
	if _want("boulevard"):
		_hide_hud(true)
		_free_cam(Vector3(-75, 3.0, 404.5), Vector3(-30, 6.0, 378), 62.0)
		await _phys(20)
		await _shot("boulevard")
		world.cycle.time_of_day = 21.3
		world.cycle.skip_hours(0.0)
		await _phys(30)
		await _shot("boulevard_night")
		world.cycle.time_of_day = 11.0
		world.cycle.skip_hours(0.0)
		await _phys(150)     # Belichtung/Licht nach dem Nachtbild wieder angleichen
		_hide_hud(false)
	if _want("promenade"):
		_hide_hud(true)
		var pg := _ground(Vector3(16, 0, 331))
		_free_cam(Vector3(16, pg + 1.9, 331), Vector3(64, pg + 3.2, 338), 64.0)
		await _phys(30)
		await _shot("promenade")
		_hide_hud(false)
	if _want("harbor"):
		_hide_hud(true)
		_free_cam(Vector3(-188, 8.5, 450), Vector3(-238, 0.5, 482), 60.0)
		for b in world.vehicles.boats:
			b.model.set_detailed(true)
		world.vehicles._lod_timer = 999.0
		await _phys(30)
		await _shot("harbor")
		world.vehicles._lod_timer = 0.0
		_hide_hud(false)
	var sophie: Player = world.neighbors[0]
	var jonas: Player = world.neighbors[1]
	if _want("meeting") or _want("phone") or _want("car_passengers") or _want("jetski") or _want("yacht"):
		# Treffen: Sophie und Jonas begleiten Lea über die Palmenpromenade
		var start := Vector3(30.0, 0.0, 337.0)
		start.y = _ground(start) + 0.05
		p.teleport(start, -PI * 0.5)
		world.meeting.invite(sophie)
		world.meeting.invite(jonas)
		sophie.brain._arrive_near_leader()
		jonas.brain._arrive_near_leader()
		_player_cam()
		world.camera_rig.snap_behind(-PI * 0.5)
		Input.action_press("move_forward")
		await _phys(60 * 3)
		Input.action_release("move_forward")
		await _phys(40)
	if _want("meeting"):
		_free_cam(p.global_position + Vector3(4.5, 2.4, 3.5), p.global_position + Vector3(-1.5, 0.9, 0.0), 55.0)
		await _phys(5)
		await _shot("meeting")
		_player_cam()
	if _want("phone"):
		world.camera_rig.snap_behind(p.facing_yaw)
		world.phone.open()
		await _phys(30)
		await _shot("phone_home")
		world.phone._open_app(1)
		await _phys(20)
		await _shot("phone_contacts")
		world.phone._go_home()
		world.phone._open_app(2)
		await _phys(20)
		await _shot("phone_car")
		world.phone.close()
		await _phys(30)
	if _want("car_passengers"):
		# Familienvan auf dem Ozean-Boulevard, beide steigen mit ein
		var y := _ground(Vector3(-40, 0, CityLayout.BOULEVARD_Z + 2.4))
		var van := world.vehicles.spawn_car("family", Color(0.98, 0.75, 0.3), Vector3(-40, y + 0.3, CityLayout.BOULEVARD_Z + 2.4), -PI * 0.5)
		await _phys(10)
		p.teleport(van.stand_point() + van.global_transform.basis.x * -0.6, 0.0)
		sophie.brain._arrive_near_leader()
		jonas.brain._arrive_near_leader()
		await _phys(20)
		p.enter_vehicle(van, 0)
		for i in range(60 * 8):
			await get_tree().physics_frame
			if p.vphase == Player.VPhase.DRIVE and sophie.in_vehicle() and jonas.in_vehicle() and sophie.vphase == Player.VPhase.DRIVE and jonas.vphase == Player.VPhase.DRIVE:
				break
		Input.action_press("move_forward")
		await _phys(80)
		Input.action_release("move_forward")
		await _phys(5)
		_free_cam(van.global_transform * Vector3(-4.6, 2.5, -4.6), van.global_transform * Vector3(0.0, 1.1, 0.2), 50.0)
		await _phys(3)
		await _shot("car_passengers")
		_player_cam()
		await _phys(30)
		await _shot("car_drive")
		p.teleport(Vector3(-224, world.city.plan.harbor["y"] + 0.1, 440.0), PI)
		await _phys(60 * 3)
	if _want("jetski"):
		var j: Boat = null
		for b in world.vehicles.boats:
			if b.kind == "jetski" and b.global_position.x < -140.0:
				j = b
				break
		world.meeting.dismiss(jonas)
		var dock: Rect2 = world.city.plan.jetski_dock["rect"]
		p.teleport(Vector3(j.global_position.x + 0.4, float(world.city.plan.jetski_dock["y"]) + 0.05, dock.end.y - 0.6), PI)
		sophie.brain._arrive_near_leader()
		await _phys(20)
		p.enter_vehicle(j, 0)
		for i in range(60 * 8):
			await get_tree().physics_frame
			if p.vphase == Player.VPhase.DRIVE and sophie.in_vehicle() and sophie.vphase == Player.VPhase.DRIVE:
				break
		_player_cam()
		Input.action_press("move_forward")
		await _phys(60 * 4)
		Input.action_press("move_left")
		await _phys(40)
		await _shot("jetski_drive")
		Input.action_release("move_left")
		Input.action_release("move_forward")
		for i in range(60 * 6):
			await get_tree().physics_frame
			if j.speed_kmh() < 6.0:
				break
		_free_cam(j.global_transform * Vector3(3.4, 1.7, -3.2), j.global_transform * Vector3(0, 0.9, 0.3), 50.0)
		await _phys(2)
		await _shot("jetski_duo")
		_player_cam()
		j.place(j.moor_pos, PI)
		await _phys(20)
		p.request_vehicle_exit()
		await _phys(60 * 3)
	if _want("yacht"):
		var yt: Boat = null
		for b in world.vehicles.boats:
			if b.kind == "yacht":
				yt = b
				break
		world.meeting.invite(jonas)
		var best: Dictionary = {}
		var best_d := INF
		for pier in world.city.plan.piers:
			var d := absf(float(pier["x"]) - yt.global_position.x)
			if d < best_d:
				best_d = d
				best = pier
		var px: float = best["x"]
		p.teleport(Vector3(px + signf(yt.global_position.x - px) * 0.8, float(best["y"]) + 0.05, yt.global_position.z + 2.5), 0.0)
		sophie.brain._arrive_near_leader()
		jonas.brain._arrive_near_leader()
		await _phys(20)
		p.enter_vehicle(yt, 0)
		for i in range(60 * 10):
			await get_tree().physics_frame
			if p.vphase == Player.VPhase.DRIVE and sophie.in_vehicle() and jonas.in_vehicle() and sophie.vphase == Player.VPhase.DRIVE and jonas.vphase == Player.VPhase.DRIVE:
				break
		_player_cam()
		Input.action_press("move_forward")
		await _phys(60 * 9)
		Input.action_press("move_left")
		await _phys(60 * 2)
		Input.action_release("move_left")
		await _shot("yacht_drive")
		Input.action_release("move_forward")
		_free_cam(yt.global_transform * Vector3(7.5, 6.0, 12.0), yt.global_transform * Vector3(0, 1.8, 2.0), 52.0)
		await _phys(2)
		await _shot("yacht_party")
		_player_cam()
	if _want("knock"):
		world.meeting.dismiss_all()
		var br := world.city.breakables
		var target: Dictionary = {}
		for k in br.entries:
			var e: Dictionary = br.entries[k]
			var o: Vector3 = (e["xf"] as Transform3D).origin
			if e["kind"] == "lamp" and o.z > 395.0 and o.z < 402.0 and o.x > 140.0 and o.x < 220.0:
				target = e
				break
		var o: Vector3 = (target["xf"] as Transform3D).origin
		var car := world.vehicles.spawn_car("sports", Color(0.95, 0.15, 0.12), o + Vector3(-30, 0.4, 0), -PI * 0.5)
		p.teleport(car.stand_point() + car.global_transform.basis.x * -0.6, 0.0)
		await _phys(5)
		p.enter_vehicle(car, 0)
		await _wait_drive(p)
		car.place(o + Vector3(-30, 0.4, 0), -PI * 0.5)
		await _phys(20)
		_player_cam()
		Input.action_press("move_forward")
		for i in range(60 * 5):
			await get_tree().physics_frame
			if target["down"]:
				break
		await _phys(14)
		Input.action_release("move_forward")
		_free_cam(o + Vector3(-7.0, 3.0, -9.5), o + Vector3(3.0, 0.8, 0.5), 58.0)
		await _phys(2)
		await _shot("knock")
		_player_cam()
	if _want("swim"):
		var sp := Vector3(60.0, 0.0, 500.0)
		p.teleport(Vector3(sp.x, -1.0, sp.z), 0.0)
		await _phys(30)
		world.camera_rig.snap_behind(0.0)
		Input.action_press("move_forward")
		await _phys(60)
		await _shot("swim")
		Input.action_release("move_forward")
	if _want("map"):
		p.teleport(Vector3(40.0, _ground(Vector3(40, 0, 430)) + 0.05, 430.0), PI)
		await _phys(20)
		world.world_map.open()
		world.world_map._view.center = Vector2(0, 330)
		world.world_map._view.zoom = 1.15
		await _frames(10)
		await _shot("worldmap")
		world.world_map.close()
	Game.delete_save()
	get_tree().quit()
