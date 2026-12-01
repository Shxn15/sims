extends Node
## Tests für Version 0.4: Werkstätten, Tuning, Optik, Schaden, Reparatur, Kofferraum, Reifengeräusche.
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/garage_test.tscn

var world: GameWorld
var player: Player
var results: Array = []


func _ready() -> void:
	Game.save_path = "user://test_garage.json"
	Game.default_household(Game.Gender.MALE)
	world = GameWorld.new()
	world.autosave_enabled = false
	add_child(world)
	player = world.player
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _check(test_name: String, ok: bool, info := "") -> void:
	results.append([test_name, ok])
	print(("PASS  " if ok else "FAIL  ") + test_name + ("   (" + info + ")" if info != "" else ""))


func _release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "handbrake", "vehicle_enter", "interact"]:
		Input.action_release(a)


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var up := ev.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await _frames(2)


func _run() -> void:
	await _frames(30)
	await test_workshops_exist()
	await test_tuning_model()
	await test_drive_in()
	await test_menu_buy()
	await test_close_menu()
	await test_tire_sound()
	await test_crash_damage()
	await test_repair()
	await test_trunk()
	await test_save_load()
	var failed := 0
	for r in results:
		if not r[1]:
			failed += 1
	print("\n==== Werkstatt/Tuning: %d/%d Tests bestanden ====" % [results.size() - failed, results.size()])
	Game.delete_save()
	get_tree().quit(1 if failed > 0 else 0)


func _nearest_workshop(p: Vector3) -> Workshop:
	var best: Workshop = null
	for ws in world.city.workshops:
		if best == null or ws.global_position.distance_to(p) < best.global_position.distance_to(p):
			best = ws
	return best


func test_workshops_exist() -> void:
	var n := world.city.workshops.size()
	_check("Werkstätten in der Stadt verteilt", n >= 4, "%d Stück" % n)
	var spread := 0.0
	for a in world.city.workshops:
		for b in world.city.workshops:
			spread = maxf(spread, a.global_position.distance_to(b.global_position))
	_check("Werkstätten liegen weit auseinander", spread > 250.0, "%.0f m" % spread)
	var near_road := true
	for ws in world.city.workshops:
		var nr: Dictionary = world.city.plan.net.nearest(ws.entrance_point(6.0))
		if nr.is_empty() or (nr["point"] as Vector3).distance_to(ws.entrance_point(6.0)) > 12.0:
			near_road = false
	_check("Tor zeigt zur Straße (Zufahrt)", near_road)


func test_tuning_model() -> void:
	var t := CarTuning.create("compact", Color.RED)
	var base := t.stats()
	t.perf = {"engine": 4, "turbo": 2, "transmission": 3, "brakes": 3, "suspension": 3, "tires": 3, "armor": 3}
	var full := t.stats()
	_check("Teile verbessern Höchstgeschwindigkeit", full["speed"] > base["speed"] + 10.0, "%.0f -> %.0f" % [base["speed"], full["speed"]])
	_check("Teile verbessern Beschleunigung", full["t100"] < base["t100"] - 2.0, "0-100: %.1f s -> %.1f s" % [base["t100"], full["t100"]])
	_check("Teile verbessern Handling stark", full["handling"] > base["handling"] + 30.0, "%.0f -> %.0f" % [base["handling"], full["handling"]])
	_check("Teile verbessern Bremsen und Robustheit", full["brakes"] > base["brakes"] + 15.0 and full["robust"] > base["robust"] + 30.0)
	var d := CarTuning.from_dict(t.to_dict())
	_check("Tuning speichern/laden (Dictionary)", d.level("engine") == 4 and d.level("tires") == 3 and d.kind == "compact")
	var kinds := {}
	for c in world.vehicles.cars:
		kinds[c.kind] = int(kinds.get(c.kind, 0)) + 1
	_check("Fünf Autotypen in der Stadt (auch Supersportwagen)", kinds.size() == 5, str(kinds))


var ws: Workshop
var car: Car


func test_drive_in() -> void:
	car = world.vehicles.home_car
	ws = _nearest_workshop(car.global_position)
	var entry := ws.entrance_point(7.0)
	car.set_active(true)
	car.place(entry + Vector3(0, 0.3, 0), ws.global_rotation.y)
	await _frames(10)
	player.teleport(car.stand_point() + car.global_transform.basis.x * -0.6, 0.0)
	await _frames(10)
	await _tap("vehicle_enter")
	for i in range(240):
		if player.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame
	_check("Im Auto vor der Werkstatt", player.is_driving())
	await _frames(150)
	_check("Rolltor öffnet sich", ws.door_open > 0.9, "%.2f" % ws.door_open)
	# langsam hineinfahren und auf dem Stellplatz anhalten
	var inside := false
	for i in range(900):
		await get_tree().physics_frame
		var l := ws.to_local_point(car.global_position)
		if l.z > 0.8:
			if car.forward_speed < 4.0:
				Input.action_press("move_forward")
			else:
				Input.action_release("move_forward")
		else:
			Input.action_release("move_forward")
			if car.forward_speed > 0.3:
				Input.action_press("move_back")
			else:
				Input.action_release("move_back")
				inside = ws.bay_contains(car.global_position)
				break
	_release_all()
	_check("In die Werkstatt hineingefahren", inside and ws.bay_contains(car.global_position), str(ws.to_local_point(car.global_position)))
	for i in range(200):
		if world.workshop_menu.is_open:
			break
		await get_tree().physics_frame
	_check("Werkstatt-Menü öffnet sich nach dem Anhalten", world.workshop_menu.is_open)
	_check("Werkstatt-Kamera aktiv, Spieler blockiert", get_viewport().get_camera_3d() != world.camera_rig.camera and player.busy)


func test_menu_buy() -> void:
	var m := world.workshop_menu
	if not m.is_open:
		_check("Menü offen (Kauf-Tests)", false)
		return
	player.data.money = 2_000_000
	var torque0 := car.max_torque
	var stats0: Dictionary = car.tuning.stats()
	# Motor: Kategorie wählen, Stufe 2
	m._select_cat(1)
	m._focus = "items"
	m._select_item(2)
	_check("Vorschau zeigt bessere Beschleunigung", float(m.preview.stats()["accel"]) > float(stats0["accel"]))
	var money0: int = player.data.money
	await _key(KEY_ENTER)
	_check("Motor gekauft (Geld abgezogen)", car.tuning.level("engine") == 2 and player.data.money == money0 - 80000,
			"Stufe %d, %s" % [car.tuning.level("engine"), SimData.format_money(money0 - player.data.money)])
	_check("Mehr Drehmoment im Fahrverhalten", car.max_torque > torque0 * 1.2, "%.0f -> %.0f Nm" % [torque0, car.max_torque])
	# Fahrwerk & Reifen
	for cat_id in ["suspension", "tires", "brakes", "turbo"]:
		m._select_cat(_cat_index(cat_id))
		m._focus = "items"
		m._select_item(m._items.size() - 1)
		m._buy()
	_check("Fahrwerk tiefer und stabiler", car.drop > 0.05 and car.stability > 0.9 and car.ray_length < 0.85, "drop %.2f" % car.drop)
	_check("Reifen: mehr Grip", car.tire_grip > 1.6, "%.2f" % car.tire_grip)
	# Optik: Lack (Perlmutt), Felgen, Spoiler, Neon, Haube, Front, Innenraum, Tönung
	m._select_cat(_cat_index("paint"))
	m._select_item(16)
	m._buy()
	m._select_cat(_cat_index("finish"))
	m._select_item(2)
	m._buy()
	_check("Lackfarbe und Lackart (Perlmutt) gekauft", car.tuning.finish == "pearl" and car.tuning.paint.is_equal_approx(CarTuning.PALETTE[16][1]))
	var sets := {"rims": 6, "rim_color": 2, "spoiler": 3, "neon": 1, "hood": 2, "front": 2, "rear": 1, "skirts": 2, "interior_style": 2,
		"interior_mat": 1, "interior_color": 6, "tint": 2, "headlight": 2, "caliper": 1}
	for k in sets:
		m._select_cat(_cat_index(k))
		m._select_item(int(sets[k]))
		m._buy()
	var t := car.tuning
	_check("Optik-Teile eingebaut", t.rims == 6 and t.spoiler == 3 and t.neon == 0 and t.hood == 2 and t.front == 2 and t.skirts == 2
			and t.interior_style == 2 and t.tint == 2, str(t.to_dict()).substr(0, 160))
	var spoiler := car.model.part_node("spoiler")
	_check("GT-Flügel am Auto sichtbar", spoiler != null and spoiler.visible)
	_check("Neon-Licht unter dem Auto", car.model._neon_light != null and car.model._neon_light.visible)
	_check("Auto ist jetzt dein Auto", world.vehicles.home_car == car and Game.home_car_tuning.get("spoiler", 0) == 3)
	var stats1: Dictionary = car.tuning.stats()
	_check("Handling mit guten Teilen sehr gut", float(stats1["handling"]) > 85.0, "%.0f" % float(stats1["handling"]))
	# zu wenig Geld
	player.data.money = 100
	m._select_cat(_cat_index("engine"))
	m._select_item(4)
	m._buy()
	_check("Ohne Geld kein Kauf", car.tuning.level("engine") == 2 and player.data.money == 100)
	player.data.money = 2_000_000


func _cat_index(id: String) -> int:
	for i in range(WorkshopMenu.CATS.size()):
		if WorkshopMenu.CATS[i]["id"] == id:
			return i
	return 0


func test_close_menu() -> void:
	var m := world.workshop_menu
	await _key(KEY_ESCAPE)
	await _frames(40)
	_check("Esc schließt das Menü", not m.is_open and not player.busy)
	_check("Spielkamera wieder aktiv", get_viewport().get_camera_3d() == world.camera_rig.camera)
	var fwd := -car.global_transform.basis.z
	var to_door := (ws.entrance_point(6.0) - car.global_position).normalized()
	_check("Auto steht gewendet zum Tor", fwd.dot(to_door) > 0.8, "%.2f" % fwd.dot(to_door))
	# hinausfahren
	Input.action_press("move_forward")
	await _frames(150)
	Input.action_release("move_forward")
	_check("Aus der Werkstatt hinausgefahren", not ws.bay_contains(car.global_position) and not world.workshop_menu.is_open)
	Input.action_press("move_back")
	await _frames(90)
	Input.action_release("move_back")


func test_tire_sound() -> void:
	# Normale Kurvenfahrt (Serienauto): kein Quietschen
	var stock: Car = null
	for c in world.vehicles.cars:
		if c.kind == "compact" and c != car and not c.has_driver():
			stock = c
			break
	if stock == null:
		_check("Serienauto für Reifentest", false)
		return
	var o := Vector3(0, 0, -150)
	var nr: Dictionary = world.city.plan.net.nearest(o)
	stock.set_active(true)
	stock.engine_on = true
	stock.place(Vector3(-150, 60.0, -150), 0.0)
	# Testfläche: der Platz am Parkhaus? -> wir nutzen eine flache Ebene unter dem Auto
	var floor := StaticBody3D.new()
	floor.collision_layer = Game.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	cs.shape = bs
	floor.add_child(cs)
	world.add_child(floor)
	floor.global_position = Vector3(-150, 59.5, -150)
	stock.place(Vector3(-150, 60.4, -150), 0.0)
	await _frames(20)
	# Fahrer simulieren: Gas bis 45 km/h, dann voll einlenken (wie mit der Taste A)
	stock.driver = player
	var max_skid := 0.0
	var max_scrub := 0.0
	for i in range(600):
		var kmh := stock.speed_kmh()
		stock.throttle_in = 1.0 if kmh < 45.0 else 0.25
		stock.brake_in = 0.0
		stock.handbrake_in = false
		stock.steer_in = 1.0 if i > 240 else 0.0
		if i > 300:
			max_skid = maxf(max_skid, stock.slip_amount)
			max_scrub = maxf(max_scrub, stock.scrub_amount)
		await get_tree().physics_frame
	_check("Normale Kurve: kein Reifenquietschen", max_skid < 0.05, "Quietschen %.2f, Schieben %.2f" % [max_skid, max_scrub])
	# Handbremse in der Kurve: jetzt quietscht es
	var skid := 0.0
	var v0 := stock.speed_kmh()
	for i in range(120):
		stock.throttle_in = 0.4
		stock.steer_in = 1.0
		stock.handbrake_in = true
		skid = maxf(skid, stock.slip_amount)
		await get_tree().physics_frame
	_check("Handbremse/Drift: Reifen quietschen", skid > 0.2, "%.2f bei %.0f km/h" % [skid, v0])
	stock.driver = null
	stock.handbrake_in = false
	stock.steer_in = 0.0
	stock.throttle_in = 0.0
	_test_floor = floor
	_stock = stock


var _test_floor: StaticBody3D
var _stock: Car


func test_crash_damage() -> void:
	# Mit dem getunten Auto gegen eine Wand fahren (Wand auf der Testfläche)
	var wall := StaticBody3D.new()
	wall.collision_layer = Game.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(20, 4, 1)
	cs.shape = bs
	wall.add_child(cs)
	world.add_child(wall)
	wall.global_position = Vector3(-150, 61.0, -190)
	var was_driver := player.vehicle == car
	car.place(Vector3(-150, 60.4, -150), 0.0)
	car.set_active(true)
	if not was_driver:
		car.driver = player
	await _frames(10)
	car.linear_velocity = -car.global_transform.basis.z * 16.0
	var lost_before := car.tuning.lost_parts.size()
	Input.action_press("move_forward")
	for i in range(240):
		await get_tree().physics_frame
		if car.tuning.damage["front"] > 0.3:
			break
	Input.action_release("move_forward")
	await _frames(30)
	var dmg: float = car.tuning.damage["front"]
	_check("Aufprall: Frontschaden", dmg > 0.15, "%.2f" % dmg)
	var deformed := false
	for mi in car.model._deformable:
		if is_instance_valid(mi) and mi.has_meta("orig_mesh"):
			deformed = true
	_check("Karosserie verbeult (Mesh verformt)", deformed)
	# zweiter, harter Aufprall -> Teile fallen ab
	for k in range(3):
		car.place(Vector3(-150, 60.4, -170), 0.0)
		car.set_active(true)
		await _frames(5)
		car.linear_velocity = -car.global_transform.basis.z * 22.0
		await _frames(60)
	_check("Teile abgefallen (z. B. Stoßstange)", car.tuning.lost_parts.size() > lost_before, str(car.tuning.lost_parts))
	_check("Trümmerteil liegt auf der Straße", get_tree().get_nodes_in_group("car_debris").size() > 0)
	_check("Motorschaden raucht", car.tuning.engine_damage > 0.35 and car._smoke != null, "%.2f" % car.tuning.engine_damage)
	_check("Reparaturkosten berechnet", car.tuning.repair_cost() > 0, SimData.format_money(car.tuning.repair_cost()))
	wall.queue_free()


func test_repair() -> void:
	if not player.is_driving():
		_check("Fahrer im Auto für Reparatur", false)
		return
	# zurück in die Werkstatt (direkt auf den Stellplatz setzen) -> Menü -> Reparatur
	car.place(ws.global_transform * Vector3(0, 0.3, -0.5), ws.global_rotation.y)
	car.set_active(true)
	for i in range(200):
		if world.workshop_menu.is_open:
			break
		await get_tree().physics_frame
	var m := world.workshop_menu
	_check("Menü öffnet sich mit beschädigtem Auto (Reparatur zuerst)", m.is_open and m._cat == 0)
	var money0: int = player.data.money
	var cost := car.tuning.repair_cost()
	m._select_cat(0)
	m._select_item(0)
	m._buy()
	_check("Repariert: kein Schaden, Teile wieder dran", not car.tuning.is_damaged() and not car.model.is_part_lost("bumper_f"))
	_check("Reparatur kostet Geld", player.data.money == money0 - cost, SimData.format_money(cost))
	var deformed := false
	for mi in car.model._deformable:
		if is_instance_valid(mi) and mi.has_meta("orig_mesh"):
			deformed = true
	_check("Beulen ausgebeult", not deformed)
	_check("Trümmer weggeräumt", get_tree().get_nodes_in_group("car_debris").filter(func(d: Node) -> bool: return not d.is_queued_for_deletion()).is_empty())
	# Kofferraum in der Werkstatt öffnen (Taste K)
	await _key(KEY_K)
	await _frames(50)
	_check("Kofferraum im Menü öffnen (K)", car.model.trunk_open > 0.9)
	await _key(KEY_K)
	await _key(KEY_ESCAPE)
	await _frames(30)


func test_trunk() -> void:
	# Kofferraum zu Fuß öffnen: am Heck [E]
	if player.is_driving():
		await _tap("vehicle_enter")
		for i in range(240):
			if player.state != Player.State.VEHICLE:
				break
			await get_tree().physics_frame
	await _frames(20)
	var sp: Dictionary = CarModel.SPECS[car.kind]
	var rear := car.global_transform * Vector3(0, 0, float(sp["half_l"]) + 0.9)
	player.teleport(rear, car.global_rotation.y)
	await _frames(15)
	var inter := player.best_interaction()
	_check("Hinweis [E] Kofferraum öffnen", not inter.is_empty() and String(inter["text"]).contains("Kofferraum"), str(inter.get("text", "")))
	await _tap("interact")
	await _frames(50)
	_check("Kofferraum geht auf", car.model.trunk_open > 0.9)
	await _tap("interact")
	await _frames(50)
	_check("Kofferraum geht zu", car.model.trunk_open < 0.1)


func test_save_load() -> void:
	_check("Speichern", Game.save_game(world))
	var lvl := car.tuning.level("engine")
	Game.home_car_tuning = {}
	_check("Laden", Game.load_game())
	var t := Game.home_tuning()
	_check("Tuning des eigenen Autos im Spielstand", t.level("engine") == lvl and t.spoiler == 3 and t.finish == "pearl", str(t.level("engine")))
