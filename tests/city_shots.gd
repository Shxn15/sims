extends Node
## Screenshots der Stadt aus verschiedenen Perspektiven (nur Entwicklung, braucht Rendering).
## Aufruf: xvfb-run godot --path . --resolution 1280x720 res://tests/city_shots.tscn -- --out=DIR [--only=a,b] [--hour=10]

var out_dir := "res://tests/output"
var only: PackedStringArray = []
var hour := 10.5
var world: GameWorld
var cam: Camera3D


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg.begins_with("--only="):
			only = arg.substr(7).split(",")
		elif arg.begins_with("--hour="):
			hour = float(arg.substr(7))
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.selected_gender = Game.Gender.MALE
	world = GameWorld.new()
	world.start_hour = hour
	add_child(world)
	world.cycle.time_scale = 0.0
	world.hud._help_timer = 0.01
	_run.call_deferred()


func _want(n: String) -> bool:
	return only.is_empty() or n in only


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _shot(n: String) -> void:
	await _frames(3)
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [out_dir, n]
	img.save_png(path)
	print("saved ", path)


## Freie Kamera (ersetzt die Spielerkamera)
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


func _run() -> void:
	await _frames(8)
	var p := world.player
	if _want("spawn"):
		_player_cam()
		world.camera_rig.snap_behind(p.facing_yaw)
		await _frames(20)
		await _shot("spawn")
	if _want("aerial"):
		_free_cam(Vector3(120, 140, 220), Vector3(-20, 0, -20), 55.0)
		await _frames(10)
		await _shot("aerial")
	if _want("downtown"):
		_free_cam(Vector3(-90, 9, 22), Vector3(-160, 4, -5), 62.0)
		await _frames(10)
		await _shot("downtown")
	if _want("hill"):
		_free_cam(Vector3(80, 45, -60), Vector3(0, 10, -190), 60.0)
		await _frames(10)
		await _shot("hill")
	if _want("street"):
		var home: Dictionary = world.city.plan.home
		var hp: Vector3 = home.get("pos", Vector3.ZERO)
		_free_cam(hp + Vector3(14, 6, 18), hp, 60.0)
		await _frames(10)
		await _shot("street")
	if _want("inside"):
		var home: Dictionary = world.city.plan.home
		var hp: Vector3 = home.get("pos", Vector3.ZERO)
		var yaw: float = home.get("yaw", 0.0)
		var basis := Basis(Vector3.UP, yaw)
		p.teleport(hp + basis * Vector3(-1.0, 0.4, 1.0), yaw)
		world.city._check_timer = 0.0
		await _frames(10)
		_free_cam(hp + basis * Vector3(2.5, 7.5, 6.5), hp + basis * Vector3(0, 0.5, 0), 60.0)
		await _frames(10)
		await _shot("inside")
	if _want("car"):
		var car: Car = world.vehicles.home_car
		_player_cam()
		p.enter_vehicle(car)
		for i in range(150):
			await get_tree().physics_frame
		car.place(Vector3(-62, 0.2, -52.3), PI * 0.5)
		Input.action_press("move_forward")
		for i in range(70):
			await get_tree().physics_frame
		Input.action_press("move_left")
		for i in range(25):
			await get_tree().physics_frame
		await _shot("car_drive")
		Input.action_release("move_left")
		Input.action_release("move_forward")
		_free_cam(car.global_position + car.global_transform.basis * Vector3(-3.2, 1.6, -2.6), car.global_position + Vector3(0, 0.8, 0), 55.0)
		await _frames(4)
		await _shot("car_side")
	if _want("enter"):
		var car2: Car = world.vehicles.home_car
		p.teleport(car2.stand_point() + Vector3(-1.5, 0, 0), 0.0)
		await _frames(5)
		p.enter_vehicle(car2)
		for i in range(48):
			await get_tree().physics_frame
		_free_cam(car2.global_position + car2.global_transform.basis * Vector3(-3.6, 1.8, 2.8), car2.global_position + car2.global_transform.basis * Vector3(-0.6, 0.9, 0.0), 55.0)
		await _frames(2)
		await _shot("car_enter")
		for i in range(30):
			await get_tree().physics_frame
		await _shot("car_enter2")
	if _want("npcs"):
		var mgr: NpcManager = world.npcs
		var best: Npc = null
		for n in mgr.npcs:
			if n.position.z > -60 and n.position.x < -40:
				best = n
				break
		if best == null:
			best = mgr.npcs[0]
		for i in range(30):
			await get_tree().physics_frame
		var f := Vector3(-sin(best.facing), 0, -cos(best.facing))
		_free_cam(best.position + f * 3.2 + Vector3(1.2, 1.6, 0), best.position + Vector3(0, 1.0, 0), 55.0)
		await _frames(6)
		await _shot("npcs")
		_free_cam(Vector3(-75, 3.0, 8), Vector3(-110, 1.5, -10), 60.0)
		await _frames(6)
		await _shot("npcs2")
	if _want("map"):
		_player_cam()
		p.teleport(world.city.spawn_position, world.city.spawn_yaw)
		world.camera_rig.snap_behind(p.facing_yaw)
		await _frames(30)
		world.nav.set_waypoint(Vector3(-170, 0, 82))
		await _frames(20)
		await _shot("minimap")
		world.world_map.open()
		await _frames(10)
		await _shot("worldmap")
		world.world_map.close()
	if _want("ff_front") or _want("ff_inside") or _want("ff_kitchen"):
		var bxf := _fastfood_xf()
		if _want("ff_front"):
			_free_cam(bxf * Vector3(9.0, 4.5, 24.0), bxf * Vector3(0.0, 2.0, 0.0), 58.0)
			await _frames(10)
			await _shot("ff_front")
		if _want("ff_inside") or _want("ff_kitchen"):
			p.teleport(bxf * Vector3(0.0, 0.2, 3.0), 0.0)
			world.city._check_timer = 0.0
			await _frames(10)
		if _want("ff_inside"):
			_free_cam(bxf * Vector3(0.0, 9.5, 12.5), bxf * Vector3(0.0, 0.0, 0.5), 62.0)
			await _frames(10)
			await _shot("ff_inside")
		if _want("ff_kitchen"):
			_free_cam(bxf * Vector3(1.0, 3.2, 3.2), bxf * Vector3(-0.8, 1.0, -2.9), 62.0)
			await _frames(10)
			await _shot("ff_kitchen")
	if _want("beach"):
		_free_cam(Vector3(40, 9, 395), Vector3(120, 0, 470), 62.0)
		await _frames(30)
		await _shot("beach")
	if _want("beach_aerial"):
		_free_cam(Vector3(-40, 120, 620), Vector3(20, 0, 300), 60.0)
		await _frames(20)
		await _shot("beach_aerial")
	if _want("boulevard"):
		_free_cam(Vector3(-60, 3.2, 404), Vector3(-10, 4, 380), 62.0)
		await _frames(20)
		await _shot("boulevard")
	if _want("promenade"):
		_free_cam(Vector3(14, 2.4, 330), Vector3(70, 3.5, 338), 62.0)
		await _frames(20)
		await _shot("promenade")
	if _want("harbor"):
		_free_cam(Vector3(-140, 22, 430), Vector3(-230, 0, 490), 60.0)
		await _frames(20)
		await _shot("harbor")
	if _want("avenue"):
		_free_cam(Vector3(-20, 4, 290), Vector3(-120, 10, 275), 62.0)
		await _frames(20)
		await _shot("avenue")
	if _want("palm_close"):
		_free_cam(Vector3(-20, 2.5, 396), Vector3(-25, 4.0, 404), 60.0)
		await _frames(20)
		await _shot("palm_close")
	if _want("cars"):
		var base := Vector3(-262.0, world.city.plan.harbor["y"], 420.0)
		var kinds := ["compact", "sports", "pickup", "family"]
		var paints := [Color(0.18, 0.78, 0.86), Color(0.95, 0.15, 0.12), Color(0.2, 0.3, 0.5), Color(0.98, 0.75, 0.3)]
		var shown: Array = []
		for i in range(4):
			var c: Car = world.vehicles.spawn_car(kinds[i], paints[i], base + Vector3(i * 4.2, 0.1, 0), PI * 0.82)
			shown.append(c)
		await _frames(5)
		for c in shown:
			(c as Car).model.set_detailed(true)
			(c as Car).set_door_open(1, 1.0)
		world.vehicles._lod_timer = 999.0
		_free_cam(base + Vector3(7.0, 2.6, 9.5), base + Vector3(6.0, 0.7, 0.0), 55.0)
		await _frames(12)
		await _shot("cars")
	if _want("boats"):
		var y: Boat = null
		var j: Boat = null
		for b in world.vehicles.boats:
			if b.kind == "yacht" and y == null:
				y = b
			if b.kind == "jetski" and j == null and b.global_position.x < -140.0:
				j = b
		y.model.set_detailed(true)
		j.model.set_detailed(true)
		world.vehicles._lod_timer = 999.0
		_free_cam(y.global_position + Vector3(14.0, 7.0, 12.0), y.global_position + Vector3(0, 1.0, 0), 55.0)
		await _frames(12)
		await _shot("yacht")
		_free_cam(j.global_position + Vector3(4.0, 2.5, 4.5), j.global_position + Vector3(0, 0.4, 0), 55.0)
		await _frames(8)
		await _shot("jetski")
	if _want("night"):
		world.cycle.time_of_day = 22.0
		world.cycle.skip_hours(0.0)
		_free_cam(Vector3(-60, 12, 30), Vector3(-130, 3, 0), 62.0)
		await _frames(30)
		await _shot("night")
	get_tree().quit()


func _fastfood_xf() -> Transform3D:
	for b in world.city.plan.buildings:
		if b["type"] == "fastfood":
			return FastFoodLayout.building_transform(float(b["y"]))
	return Transform3D()
