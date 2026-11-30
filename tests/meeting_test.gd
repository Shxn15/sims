extends Node
## Tests für Version 0.3: Kontakte-App und Treffen (Folgen, Mitfahren im Auto, auf dem Jetski und
## der Yacht), Auto-App (Standardauto rufen, parkt am Straßenrand), Autotypen, Laternen/Bäume umfahren.
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/meeting_test.tscn

var world: GameWorld
var player: Player
var results: Array = []


func _ready() -> void:
	Game.save_path = "user://test_meeting.json"
	var a := SimData.create("Lea", Appearance.default_for(1))
	var b := SimData.create("Max", Appearance.default_for(0))
	var list: Array[SimData] = [a, b]
	Game.new_household(list)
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


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _key(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = action
	ev2.pressed = false
	Input.parse_input_event(ev2)
	await get_tree().process_frame
	await get_tree().process_frame


func _ground(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 20.0, p + Vector3.DOWN * 40.0, Game.LAYER_WORLD)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else p.y


func _run() -> void:
	await _frames(30)
	await test_contacts_app()
	await test_follow_walk()
	await test_ride_car()
	await test_jetski_passenger()
	await test_yacht_passengers()
	await test_car_app()
	await test_car_types()
	await test_knock()
	var failed := 0
	for r in results:
		if not r[1]:
			failed += 1
	print("\n==== Kontakte/Treffen/Auto-App: %d/%d Tests bestanden ====" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)


func _sophie() -> Player:
	for n in world.neighbors:
		if n.display_name().begins_with("Sophie"):
			return n
	return world.neighbors[0] if not world.neighbors.is_empty() else null


func test_contacts_app() -> void:
	_check("Nachbarsfamilie Sommer existiert", world.neighbors.size() == 3, str(world.neighbors.size()))
	var contacts := world.contacts()
	_check("Kontakte: Haushalt + Nachbarn", contacts.size() == 4, "%d Kontakte" % contacts.size())
	# Handy öffnen, Kontakte-App wählen (zweites Symbol), Sophie einladen
	await _key("phone_up")
	_check("Handy offen", world.phone.is_open)
	await _key("phone_right")
	await _key("phone_select")
	_check("Kontakte-App geöffnet", world.phone.page == "contacts")
	# Einträge: [Lea/Max einladen], Sophie, Jonas, Luca -> zweiter Eintrag = erster Nachbar
	var sophie := _sophie()
	var idx := -1
	for i in range(world.phone._items.size()):
		if world.phone._items[i].text == "Zum Treffen einladen":
			idx += 1
			if idx == 1:
				world.phone._select_item(i)
				break
	await _key("phone_select")
	await _frames(5)
	_check("Sophie zum Treffen eingeladen", world.meeting.has(sophie), world.meeting.names())
	await _key("pause")
	await _frames(10)
	_check("Handy wieder zu", not world.phone.is_open)


func test_follow_walk() -> void:
	var sophie := _sophie()
	# Sophie kommt (ist weit weg) -> erscheint nach einigen Sekunden in der Nähe
	var arrived := false
	for i in range(60 * 14):
		await get_tree().physics_frame
		if sophie.brain.task == SimBrain.Task.FOLLOW and sophie.global_position.distance_to(player.global_position) < 12.0:
			arrived = true
			break
	_check("Sophie kommt zu dir", arrived, "%.0f m, %s" % [sophie.global_position.distance_to(player.global_position), sophie.brain.activity])
	# Ein Stück laufen: sie folgt
	world.camera_rig.snap_behind(player.facing_yaw)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(60 * 4)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await _frames(60 * 3)
	var d := sophie.global_position.distance_to(player.global_position)
	_check("Sophie folgt dir (läuft/rennt hinterher)", d < 6.0, "Abstand %.1f m" % d)
	# Max (Haushalt) dazuholen
	var other: Player = world.sims[1] if world.sims[0] == player else world.sims[0]
	var msg := world.meeting.invite(other)
	_check("Haushaltsmitglied eingeladen", world.meeting.members.size() == 2, msg)
	for i in range(60 * 12):
		await get_tree().physics_frame
		if other.brain.task == SimBrain.Task.FOLLOW and other.global_position.distance_to(player.global_position) < 8.0:
			break
	_check("Beide begleiten dich", other.global_position.distance_to(player.global_position) < 10.0 and sophie.global_position.distance_to(player.global_position) < 10.0)


func test_ride_car() -> void:
	var car := world.vehicles.home_car
	var sophie := _sophie()
	var other: Player = world.meeting.members[1]
	# Zum Auto teleportieren (Begleiter kommen nach)
	player.teleport(car.stand_point() + car.global_transform.basis.x * -0.8, 0.0)
	for m in world.meeting.members:
		m.brain._arrive_near_leader()
	await _frames(40)
	await _tap("vehicle_enter")
	var both_in := false
	for i in range(60 * 12):
		await get_tree().physics_frame
		if player.vphase == Player.VPhase.DRIVE and sophie.in_vehicle() and other.in_vehicle() \
				and sophie.vphase == Player.VPhase.DRIVE and other.vphase == Player.VPhase.DRIVE:
			both_in = true
			break
	_check("Begleiter steigen als Beifahrer ein", both_in, "%s / %s" % [sophie.brain.activity, other.brain.activity])
	_check("Sitzen auf Beifahrersitzen", sophie.vehicle == car and sophie.vseat > 0 and other.vseat > 0 and sophie.vseat != other.vseat
			and sophie.model.get_parent() == car.seat_node(sophie.vseat), "Sitze %d, %d" % [sophie.vseat, other.vseat])
	# kurz fahren
	var y := _ground(Vector3(-62, 5, -52.3))
	car.place(Vector3(-62, y + 0.05, -52.3), PI * 0.5)
	await _frames(30)
	Input.action_press("move_forward")
	await _frames(60 * 3)
	Input.action_release("move_forward")
	_check("Fahren mit Mitfahrern", car.speed_kmh() > 30.0 and sophie.vehicle == car, "%.0f km/h" % car.speed_kmh())
	Input.action_press("move_back")
	await _frames(60 * 3)
	Input.action_release("move_back")
	await _tap("vehicle_enter")
	var all_out := false
	for i in range(60 * 8):
		await get_tree().physics_frame
		if player.state == Player.State.NORMAL and not sophie.in_vehicle() and not other.in_vehicle():
			all_out = true
			break
	_check("Alle steigen aus", all_out, "Spieler %s/%s, Sophie %s/%s, Max %s/%s, v=%.1f" % [Player.State.keys()[player.state], Player.VPhase.keys()[player.vphase],
			Player.State.keys()[sophie.state], Player.VPhase.keys()[sophie.vphase], Player.State.keys()[other.state], Player.VPhase.keys()[other.vphase], car.forward_speed])
	await _frames(60 * 2)
	_check("Begleiter folgen wieder", sophie.brain.task == SimBrain.Task.FOLLOW and sophie.global_position.distance_to(player.global_position) < 8.0)


func _harbor_boat(kind: String) -> Boat:
	for b in world.vehicles.boats:
		if b.kind == kind and b.global_position.x < -140.0:
			return b
	return null


func test_jetski_passenger() -> void:
	var sophie := _sophie()
	var other: Player = world.meeting.members[1]
	world.meeting.dismiss(other)
	await _frames(5)
	var j := _harbor_boat("jetski")
	var dock: Rect2 = world.city.plan.jetski_dock["rect"]
	player.teleport(Vector3(j.global_position.x + 0.5, float(world.city.plan.jetski_dock["y"]) + 0.05, dock.end.y - 0.6), PI)
	sophie.brain._arrive_near_leader()
	await _frames(30)
	await _tap("vehicle_enter")
	var ok := false
	for i in range(60 * 10):
		await get_tree().physics_frame
		if player.vphase == Player.VPhase.DRIVE and sophie.in_vehicle() and sophie.vphase == Player.VPhase.DRIVE:
			ok = true
			break
	_check("Sophie sitzt hinten auf dem Jetski", ok and sophie.vehicle == j and sophie.vseat == 1 and sophie.model.mode == CharacterModel.Mode.STRADDLE)
	var grips := j.passenger_grips(1)
	_check("Mitfahrerin hält sich am Fahrer fest", grips.size() == 2 and grips[0].distance_to(player.model.hips.global_position) < 0.5)
	Input.action_press("move_forward")
	await _frames(60 * 3)
	Input.action_release("move_forward")
	_check("Jetski fährt mit zwei Personen", j.speed_kmh() > 25.0 and sophie.vehicle == j, "%.0f km/h" % j.speed_kmh())
	# zurück an den Steg und aussteigen
	j.place(Vector3(j.moor_pos.x, 0.0, j.moor_pos.z), PI)
	await _frames(30)
	await _tap("vehicle_enter")
	for i in range(60 * 6):
		await get_tree().physics_frame
		if player.state == Player.State.NORMAL and not sophie.in_vehicle():
			break
	_check("Beide steigen am Steg ab", player.state == Player.State.NORMAL and not sophie.in_vehicle(), Player.State.keys()[player.state])


func test_yacht_passengers() -> void:
	var sophie := _sophie()
	var y := _harbor_boat("yacht")
	var best: Dictionary = {}
	var best_d := INF
	for pier in world.city.plan.piers:
		var d := absf(float(pier["x"]) - y.global_position.x)
		if d < best_d:
			best_d = d
			best = pier
	var px: float = best["x"]
	player.teleport(Vector3(px + signf(y.global_position.x - px) * 0.8, float(best["y"]) + 0.05, y.global_position.z + 2.5), 0.0)
	sophie.brain._arrive_near_leader()
	await _frames(30)
	await _tap("vehicle_enter")
	var ok := false
	for i in range(60 * 12):
		await get_tree().physics_frame
		if player.vphase == Player.VPhase.DRIVE and sophie.in_vehicle() and sophie.vphase == Player.VPhase.DRIVE:
			ok = true
			break
	_check("Sophie kommt mit an Bord der Yacht", ok and sophie.vehicle == y and sophie.vseat > 0,
			"Sitz %d, Pose %s" % [sophie.vseat, CharacterModel.Mode.keys()[sophie.model.mode]])
	Input.action_press("move_forward")
	await _frames(60 * 4)
	Input.action_release("move_forward")
	_check("Yacht fährt mit Gast an Bord", y.speed_kmh() > 10.0 and sophie.vehicle == y, "%.0f km/h" % y.speed_kmh())
	player.teleport(world.city.spawn_position, 0.0)
	await _frames(60 * 3)
	_check("Gast verlässt das Boot, wenn du gehst", not sophie.in_vehicle())
	world.meeting.dismiss_all()
	await _frames(5)
	_check("Treffen beendet", world.meeting.members.is_empty())


func test_car_app() -> void:
	var car := world.vehicles.home_car
	# Weit weg vom Auto an den Strand gehen
	var beach := Vector3(40.0, 0.0, 430.0)
	beach.y = _ground(beach) + 0.05
	player.teleport(beach, PI)
	await _frames(20)
	var far := car.global_position.distance_to(player.global_position)
	await _key("phone_up")
	world.phone._select_icon(1)
	await _key("phone_right")
	await _key("phone_select")
	_check("Auto-App geöffnet", world.phone.page == "car")
	await _key("phone_select")   # "Zu mir rufen"
	_check("Auto ist unterwegs", world.vehicles.delivery_left > 0.0, world.phone._toast.text)
	await _key("pause")
	for i in range(60 * 7):
		await get_tree().physics_frame
		if world.vehicles.delivery_left <= 0.0:
			break
	await _frames(60)
	var d := car.global_position.distance_to(player.global_position)
	var clr := world.city.plan.road_clearance(car.global_position.x, car.global_position.z)
	var near: Dictionary = world.city.plan.net.nearest(car.global_position)
	var e: RoadNetwork.REdge = near["edge"]
	var lateral := float(near["dist"])
	_check("Auto parkt in der Nähe", d < 45.0, "vorher %.0f m, jetzt %.0f m" % [far, d])
	_check("Geparkt am Straßenrand (auf der Fahrbahn, rechts außen)", clr < 0.0 and lateral > e.half_width - 2.4 and lateral < e.half_width,
			"%s, %.1f m von der Mitte" % [e.name, lateral])
	_check("Steht ruhig und aufrecht", car.global_transform.basis.y.y > 0.97 and car.linear_velocity.length() < 0.5)
	# Als Standardauto: in einen Sportwagen steigen und speichern
	var sport: Car = null
	for c in world.vehicles.cars:
		if c.kind == "sports" and c.global_position.distance_to(player.global_position) < 400.0:
			sport = c
			break
	player.teleport(sport.stand_point() + sport.global_transform.basis.x * -0.6, 0.0)
	await _frames(10)
	player.enter_vehicle(sport, 0)
	for i in range(200):
		if player.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame
	world.phone.open()
	world.phone._open_app(2)
	await _frames(3)
	world.phone._make_standard()
	world.phone.close()
	_check("Sportwagen als Standardauto gespeichert", world.vehicles.home_car == sport and Game.home_car_kind == "sports")
	await _tap("vehicle_enter")
	for i in range(300):
		if player.state == Player.State.NORMAL:
			break
		await get_tree().physics_frame


func test_car_types() -> void:
	# Teststrecke: Ozean-Boulevard Richtung Osten (gerade, frei)
	var start := Vector3(-120.0, 0.0, CityLayout.BOULEVARD_Z + 2.4)
	var y := _ground(start)
	var times := {}
	for k in ["compact", "sports", "pickup", "family"]:
		var car := world.vehicles.spawn_car(k, Color.WHITE, Vector3(start.x, y + 0.3, start.z), -PI * 0.5)
		player.teleport(car.stand_point() + car.global_transform.basis.x * -0.6, 0.0)
		await _frames(5)
		player.enter_vehicle(car, 0)
		for i in range(240):
			if player.vphase == Player.VPhase.DRIVE:
				break
			await get_tree().physics_frame
		await _frames(30)
		Input.action_press("move_forward")
		var t := -1.0
		for i in range(60 * 8):
			await get_tree().physics_frame
			if car.speed_kmh() >= 60.0:
				t = i / 60.0
				break
		Input.action_release("move_forward")
		times[k] = t
		_check("%s fährt (0-60 km/h)" % CarModel.type_name(k), t > 0.0 and car.global_transform.basis.y.y > 0.9, "%.1f s" % t)
		player.teleport(world.city.spawn_position, 0.0)
		await _frames(5)
		world.vehicles.cars.erase(car)
		car.queue_free()
		await _frames(5)
	_check("Sportwagen beschleunigt am schnellsten", float(times["sports"]) < float(times["compact"]) and float(times["sports"]) < float(times["pickup"]), str(times))


func test_knock() -> void:
	var br := world.city.breakables
	var target: Dictionary = {}
	for k in br.entries:
		var e: Dictionary = br.entries[k]
		var o: Vector3 = (e["xf"] as Transform3D).origin
		if e["kind"] == "lamp" and o.z > 395.0 and o.z < 402.0 and o.x > -50.0 and o.x < 50.0:
			target = e
			break
	_check("Laternen/Bäume registriert", br.entries.size() > 500, str(br.entries.size()))
	if target.is_empty():
		_check("Laterne am Boulevard gefunden", false)
		return
	var o: Vector3 = (target["xf"] as Transform3D).origin
	var car := world.vehicles.spawn_car("pickup", Color.ORANGE, o + Vector3(-28, 0.4, 0), -PI * 0.5)
	player.teleport(car.stand_point() + car.global_transform.basis.x * -0.6, 0.0)
	await _frames(5)
	player.enter_vehicle(car, 0)
	for i in range(240):
		if player.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame
	car.place(o + Vector3(-28, 0.4, 0), -PI * 0.5)
	await _frames(30)
	Input.action_press("move_forward")
	var v_at := 0.0
	for i in range(60 * 5):
		await get_tree().physics_frame
		if target["down"] and v_at == 0.0:
			v_at = car.speed_kmh()
	Input.action_release("move_forward")
	_check("Laterne umgefahren", target["down"], "bei %.0f km/h" % v_at)
	_check("Auto fährt weiter (kein Totalstopp)", car.global_position.x > o.x + 5.0, "x %.0f" % (car.global_position.x - o.x))
	# Ein Baum/eine Palme in der Nähe
	var tree: Dictionary = {}
	for k in br.entries:
		var e: Dictionary = br.entries[k]
		if e["kind"] != "lamp" and not e["down"]:
			var p: Vector3 = (e["xf"] as Transform3D).origin
			if world.city.plan.road_clearance(p.x, p.z) < -0.5 and absf(p.z) < 120.0:
				tree = e
				break
	if not tree.is_empty():
		var tp: Vector3 = (tree["xf"] as Transform3D).origin
		var near: Dictionary = world.city.plan.net.nearest(tp)
		var road_p: Vector3 = near["point"]
		var dir := (tp - road_p)
		dir.y = 0.0
		var along := world.city.plan.net.tangent_at(near["edge"], near["s"])
		var start := tp - along * 30.0
		start.y = _ground(start) + 0.4
		car.place(start, atan2(-along.x, -along.z))
		await _frames(20)
		Input.action_press("move_forward")
		for i in range(60 * 5):
			await get_tree().physics_frame
			if tree["down"]:
				break
		Input.action_release("move_forward")
		_check("Baum/Palme umgefahren", tree["down"], String(tree["kind"]))
	br.restore_all()
