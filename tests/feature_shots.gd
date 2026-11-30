extends Node
## Screenshots der Features aus Version 0.2 (nur Entwicklung, braucht Rendering):
## Charakter-Editor, Hauptmenü, Handy, Fastfood-Job (Küche, Gastraum), Haushalt im HUD.
## Aufruf: xvfb-run godot --path . --resolution 1600x900 res://tests/feature_shots.tscn -- --out=DIR [--only=a,b]

const L = preload("res://scripts/restaurant/fastfood_layout.gd")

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
	Game.save_path = "user://test_shots.json"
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


func _household() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var a := SimData.create("Lea", Appearance.default_for(1))
	a.appearance["hair"] = 2
	a.appearance["hair_color"] = Appearance.HAIR_COLORS[6]
	a.appearance["top"] = 1
	a.appearance["top_color"] = Appearance.CLOTH_COLORS[6]
	a.job = Jobs.FASTFOOD
	var b := SimData.create("Max", Appearance.default_for(0))
	b.appearance["beard"] = 1
	b.appearance["glasses"] = 1
	b.appearance["top"] = 3
	b.appearance["top_color"] = Appearance.CLOTH_COLORS[7]
	var c := SimData.create("Finn", Appearance.random(rng, 0))
	var list: Array[SimData] = [a, b, c]
	Game.new_household(list)


func _run() -> void:
	_household()
	if _want("creator"):
		var cr := CharacterCreator.new()
		cr.load_household(Game.household)
		add_child(cr)
		await _phys(40)
		await _shot("creator")
		cr._face_view = true
		cr._update_camera(true)
		cr._select(1)
		await _phys(30)
		await _shot("creator_face")
		cr.queue_free()
		await _frames(2)
	if _want("menu"):
		Game.save_game()
		var m := MainMenu.new()
		add_child(m)
		await _phys(50)
		await _shot("menu")
		m.queue_free()
		await _frames(2)
	if not (_want("phone") or _want("kitchen") or _want("dining") or _want("hud") or _want("burger") or _want("seat")):
		Game.delete_save()
		get_tree().quit()
		return
	world = GameWorld.new()
	world.start_hour = 12.5
	world.autosave_enabled = false
	add_child(world)
	world.cycle.time_scale = 0.0
	world.hud._help_timer = 0.01
	await _phys(30)
	var p := world.player
	var rest := world.restaurant
	if _want("hud") or _want("phone"):
		world.sims[1].global_position = p.global_position + p.facing_vector() * 3.0 + Vector3(1.0, 0, 0)
		world.camera_rig.snap_behind(p.facing_yaw)
		await _phys(40)
		if _want("hud"):
			await _shot("hud")
		if _want("phone"):
			world.phone.open()
			await _phys(40)
			await _shot("phone_home")
			world.phone._open_app(0)
			await _phys(20)
			await _shot("phone_jobs")
			world.phone.close()
			await _phys(30)
	# Restaurant: einstempeln, Gäste, Bestellungen
	p.teleport(rest.to_global(Vector3(L.CLOCK_POS.x, L.FLOOR_Y + 0.05, -0.5)), rest.work_yaw())
	rest.clock_in(p)
	rest._orders_in_shift = 5
	for i in range(4):
		rest.spawn_group(2 if i % 2 == 0 else 1)
	for i in range(60 * 14):
		await get_tree().physics_frame
	# zwei Bestellungen aufnehmen
	for k in range(2):
		for i in range(60 * 6):
			if rest._ordering_group() != null:
				break
			await get_tree().physics_frame
		rest.take_order()
	await _phys(60 * 6)
	# eine Bestellung servieren, damit Gäste essen
	if not rest.orders.is_empty():
		var o: FastFoodRestaurant.Order = rest.orders[0]
		for e in o.items:
			var n := Food.make_node(e["kind"], e["variant"])
			n.set_meta("quality", 1.0)
			add_child(n)
			rest.place_on_tray(n)
		rest.serve(o)
	rest.grill[0] = {"state": "cooking", "t": 5.0}
	rest.grill[1] = {"state": "cooking", "t": 9.0}
	rest.fryer[0] = {"state": "frying", "t": 3.0}
	rest.warm_patties = 3
	await _phys(60 * 3)
	if _want("dining"):
		cam = Camera3D.new()
		cam.fov = 60.0
		add_child(cam)
		cam.global_position = rest.to_global(Vector3(2.0, 7.8, 10.5))
		cam.look_at(rest.to_global(Vector3(0.0, 0.5, 1.5)))
		cam.make_current()
		await _phys(10)
		await _shot("dining")
		world.camera_rig.camera.make_current()
	if _want("seat"):
		var gr2: FastFoodRestaurant.CustomerGroup = null
		for g in rest.groups:
			if g.state == FastFoodRestaurant.G.WAITING or g.state == FastFoodRestaurant.G.EATING:
				gr2 = g
				break
		if gr2:
			var tp := L.TABLES[gr2.table]
			cam = Camera3D.new()
			cam.fov = 55.0
			add_child(cam)
			cam.global_position = rest.to_global(Vector3(tp.x + 2.2, 1.6, tp.y + 0.4))
			cam.look_at(rest.to_global(Vector3(tp.x, 0.8, tp.y)))
			cam.make_current()
			for c in gr2.members:
				var cc := c as RestaurantCustomer
				print("seat dbg: root=", cc.global_position, " model=", cc.model.global_position, " head=", cc.model.head.global_position, " seated=", cc.seated)
			await _phys(10)
			await _shot("seat")
			world.camera_rig.camera.make_current()
	if _want("kitchen") or _want("burger"):
		p.teleport(rest.to_global(Vector3(L.BURGER_X, L.FLOOR_Y + 0.05, L.STATION_Z)), rest.work_yaw())
		world.camera_rig.snap_behind(rest.work_yaw())
		world.camera_rig.pitch = deg_to_rad(-24.0)
		world.camera_rig._zoom = 3.4
		await _phys(20)
		rest._action_burger()
		rest._add_ingredient("bun_bottom")
		rest._add_ingredient("patty")
		rest._add_ingredient("cheese")
		await _phys(20)
		await _shot("kitchen_burger")
		rest._abort_mini()
		p.teleport(rest.to_global(Vector3(L.DRINK_X, L.FLOOR_Y + 0.05, L.STATION_Z)), rest.work_yaw())
		await _phys(10)
		rest._action_drink()
		rest.minigame = "drink_fill"
		rest.mini_variant = "orange"
		rest._spawn_mini_cup(true, 1)
		rest.mini_fill = 0.7
		rest._update_mini_cup()
		await _phys(20)
		await _shot("kitchen_drink")
	Game.delete_save()
	get_tree().quit()
