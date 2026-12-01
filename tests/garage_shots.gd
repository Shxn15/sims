extends Node
## Screenshots für Version 0.4 (nur Entwicklung, braucht Rendering): Werkstatt außen/innen, Menü
## (Leistung, Lack, Felgen, Anbauteile, Innenraum, Neon), Unfallschaden, getuntes Auto in der Stadt.
## Aufruf: xvfb-run godot --path . --resolution 1600x900 res://tests/garage_shots.tscn -- --out=DIR [--only=a,b]

var out_dir := "res://tests/output/garage"
var only: PackedStringArray = []
var world: GameWorld
var cam: Camera3D
var car: Car
var ws: Workshop


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg.begins_with("--only="):
			only = arg.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.save_path = "user://test_garage_shots.json"
	Game.default_household(Game.Gender.FEMALE)
	world = GameWorld.new()
	world.start_hour = 13.0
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
	await _frames(4)
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [out_dir, n])
	print("Bild: ", n)


func _free_cam(from: Vector3, at: Vector3, fov := 55.0) -> void:
	if cam == null:
		cam = Camera3D.new()
		world.add_child(cam)
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.make_current()


func _run() -> void:
	await _phys(30)
	car = world.vehicles.home_car
	var best: Workshop = null
	for w in world.city.workshops:
		if best == null or w.global_position.distance_to(car.global_position) < best.global_position.distance_to(car.global_position):
			best = w
	ws = best
	ws.player = world.player
	# Aufstellung: alle fünf Typen mit unterschiedlicher Optik auf dem Kundenparkplatz
	if _want("lineup") or _want("lineup_rear"):
		var lot := Vector3(-170, 0, 82)
		var nr: Dictionary = world.city.plan.net.nearest(lot)
		var y: float = (nr["point"] as Vector3).y + 0.2 if not nr.is_empty() else 0.5
		for c in world.vehicles.cars:
			if c.global_position.distance_to(lot) < 40.0:
				c.place(c.global_position + Vector3(0, -200, 0), 0.0)
		var kinds := ["compact", "sports", "super", "pickup", "family"]
		var paints := [Color(0.95, 0.38, 0.32), Color(0.98, 0.78, 0.1), Color(0.12, 0.38, 0.88), Color(0.2, 0.21, 0.23), Color(0.55, 0.88, 0.7)]
		var setups := [
			{"rims": 1, "finish": "metallic", "spoiler": 4, "front": 1},
			{"rims": 3, "finish": "pearl", "paint2": Color(0.98, 0.45, 0.1), "spoiler": 2, "rim_color": 2, "hood": 1},
			{"rims": 6, "finish": "candy", "spoiler": 3, "front": 2, "rear": 2, "rim_color": 2, "skirts": 2},
			{"rims": 7, "finish": "matte", "front": 3, "rear": 3, "rim_color": 2},
			{"rims": 9, "finish": "gloss", "rim_color": 0},
		]
		for i in range(5):
			var t := CarTuning.create(kinds[i], paints[i])
			for k in setups[i]:
				t.set(k, setups[i][k])
			t.plate = "SO-%s %d" % [["AB", "GT", "XX", "PK", "FM"][i], 100 + i * 111]
			var c: Car = world.vehicles.spawn_car(kinds[i], paints[i], Vector3(-178.4 + i * 4.3, y, 84.0 + absf(i - 2) * 0.9), PI - 0.42, t)
			c.set_active(true)
		world.hud.visible = false
		await _phys(90)
		if _want("lineup"):
			_free_cam(Vector3(-169.6, y + 3.1, 99.5), Vector3(-169.8, y + 0.5, 85.2), 46.0)
			await _shot("lineup")
		if _want("lineup_rear"):
			_free_cam(Vector3(-170.2, y + 3.1, 70.0), Vector3(-169.8, y + 0.5, 85.0), 46.0)
			await _shot("lineup_rear")
		world.hud.visible = true
	# Außenansicht (Tor offen)
	world.player.teleport(ws.entrance_point(5.0), ws.global_rotation.y)
	await _phys(200)
	if _want("exterior"):
		_free_cam(ws.global_transform * Vector3(-9.5, 3.2, 21.0), ws.global_transform * Vector3(0, 2.2, 3.0), 50.0)
		await _shot("exterior")
	# Auto auf den Stellplatz (Innenansicht), dann Fahrer rein -> Menü
	car.set_active(true)
	car.place(ws.global_transform * Vector3(0, 0.3, -0.4), ws.global_rotation.y)
	if _want("interior"):
		world.player.teleport(ws.global_transform * Vector3(-2.6, 0.1, 3.0), ws.global_rotation.y + 2.4)
		await _phys(30)
		_free_cam(ws.global_transform * Vector3(-3.9, 2.6, 5.4), ws.global_transform * Vector3(0.6, 1.0, -2.0), 62.0)
		await _shot("interior")
	world.player.teleport(car.stand_point() + car.global_transform.basis.x * -0.6, 0.0)
	await _phys(10)
	world.player.enter_vehicle(car, 0)
	for i in range(240):
		if world.player.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame
	for i in range(200):
		if world.workshop_menu.is_open:
			break
		await get_tree().physics_frame
	var m := world.workshop_menu
	world.player.data.money = 5_000_000
	var shots := [
		["menu_perf", "engine", 3], ["menu_paint", "paint", 21], ["menu_finish", "finish", 2], ["menu_rims", "rims", 6],
		["menu_spoiler", "spoiler", 3], ["menu_front", "front", 2], ["menu_interior", "interior_style", 2], ["menu_neon", "neon", 1],
	]
	for sh in shots:
		m._select_cat(_cat(sh[1]))
		m._focus = "items"
		m._select_item(int(sh[2]))
		await _frames(50)
		if _want(sh[0]):
			await _shot(sh[0])
		m._buy()
	# weitere Käufe für das Abschlussbild
	for kv in [["rim_color", 2], ["hood", 2], ["rear", 2], ["skirts", 2], ["suspension", 3], ["caliper", 1], ["tint", 2], ["headlight", 1]]:
		m._select_cat(_cat(kv[0]))
		m._select_item(int(kv[1]))
		m._buy()
	m._select_cat(_cat("paint"))
	await _frames(40)
	if _want("menu_tuned"):
		await _shot("menu_tuned")
	m.close()
	await _phys(60)
	# Getuntes Auto vor der Werkstatt, abends mit Neon
	if _want("tuned_dusk"):
		world.cycle.time_of_day = 20.6
		await _phys(30)
		_free_cam(car.global_transform * Vector3(-4.6, 1.3, -4.2), car.global_transform * Vector3(0, 0.5, 0), 50.0)
		await _shot("tuned_dusk")
		world.cycle.time_of_day = 13.0
		await _phys(10)
	# Unfall: gegen eine Wand
	if _want("crash"):
		var wall := StaticBody3D.new()
		wall.collision_layer = Game.LAYER_WORLD
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(12, 4, 1)
		cs.shape = bs
		wall.add_child(cs)
		world.add_child(wall)
		var start := ws.entrance_point(14.0)
		var fwd := ws.global_transform.basis.z
		wall.global_position = start + fwd * 18.0 + Vector3(0, 1.5, 0)
		wall.look_at(start + Vector3(0, 1.5, 0), Vector3.UP)
		car.place(start + Vector3(0, 0.3, 0), ws.global_rotation.y + PI)
		car.set_active(true)
		await _phys(5)
		for k in range(2):
			car.place(start + Vector3(0, 0.3, 0), ws.global_rotation.y + PI)
			await _phys(3)
			car.linear_velocity = fwd * 19.0
			await _phys(70)
		wall.queue_free()
		await _phys(20)
		_free_cam(car.global_transform * Vector3(-3.2, 1.6, -4.4), car.global_transform * Vector3(0, 0.6, -1.0), 50.0)
		await _shot("crash")
	get_tree().quit()


func _cat(id: String) -> int:
	for i in range(WorkshopMenu.CATS.size()):
		if WorkshopMenu.CATS[i]["id"] == id:
			return i
	return 0
