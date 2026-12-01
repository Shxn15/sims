extends Node
## Tests für Boote, Schwimmen und das Strandviertel (simulierte Eingaben).
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/boat_test.tscn

var world: GameWorld
var player: Player
var results: Array = []


func _ready() -> void:
	Game.save_path = "user://test_boat.json"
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


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _boat(kind: String, where: String) -> Boat:
	for b in world.vehicles.boats:
		var spot_ok := true
		if where == "beach":
			spot_ok = b.global_position.x > -100.0
		elif where == "harbor":
			spot_ok = b.global_position.x < -140.0
		if b.kind == kind and spot_ok:
			return b
	return null


func _run() -> void:
	await _frames(30)
	await test_world()
	await test_jetski()
	await test_swim()
	await test_yacht()
	var failed := 0
	for r in results:
		if not r[1]:
			failed += 1
	print("\n==== Boote/Strand: %d/%d Tests bestanden ====" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)


func test_world() -> void:
	var plan := world.city.plan
	_check("Strandviertel: Hotels, Türme, Promenade, Hafen", _count(plan, "deco") >= 6 and _count(plan, "tower") >= 4
			and _count(plan, "promenade") == 1 and _count(plan, "harbor") == 1,
			"deco %d, tower %d" % [_count(plan, "deco"), _count(plan, "tower")])
	_check("Strand mit Liegen, Handtüchern und Badegästen", plan.beach_items.size() > 150 and plan.beach_guests.size() > 60,
			"%d Dinge, %d Gäste" % [plan.beach_items.size(), plan.beach_guests.size()])
	_check("Meer südlich des Strandes", plan.is_water(50.0, 520.0) and not plan.is_water(50.0, 430.0) and plan.is_water(-220.0, 470.0))
	var yachts := 0
	var skis := 0
	var beach_skis := 0
	for b in world.vehicles.boats:
		if b.kind == "yacht":
			yachts += 1
		else:
			skis += 1
			if b.global_position.x > -100.0:
				beach_skis += 1
	_check("Yachten und Jetskis im Hafen, Jetskis am Strand", yachts >= 3 and skis >= 5 and beach_skis >= 3, "%d Yachten, %d Jetskis (%d am Strand)" % [yachts, skis, beach_skis])
	var kinds := {}
	for c in world.vehicles.cars:
		kinds[c.kind] = int(kinds.get(c.kind, 0)) + 1
	_check("Autotypen: Kleinwagen, Sportwagen, Supersportwagen, Pickup, Familienvan", kinds.size() == 5 and kinds.get("sports", 0) >= 3 and kinds.get("pickup", 0) >= 3 and kinds.get("family", 0) >= 3, str(kinds))
	# Schwimmen die Boote?
	await _frames(120)
	var j := _boat("jetski", "harbor")
	var y := _boat("yacht", "harbor")
	if j and y:
		var jh := j.global_position.y - OceanWaves.height(j.global_position.x, j.global_position.z)
		var yh := y.global_position.y - OceanWaves.height(y.global_position.x, y.global_position.z)
		_check("Jetski und Yacht schwimmen auf dem Wasser", absf(jh) < 0.4 and absf(yh) < 0.6 and j.global_transform.basis.y.y > 0.9,
				"Jetski %.2f m, Yacht %.2f m über/unter Wasserlinie" % [jh, yh])


func _count(plan: CityPlan, t: String) -> int:
	var n := 0
	for b in plan.buildings:
		if b["type"] == t:
			n += 1
	return n


func test_jetski() -> void:
	var j := _boat("jetski", "harbor")
	if j == null:
		_check("Jetski gefunden", false)
		return
	# Auf dem Schwimmsteg hinter dem Jetski stehen
	var dock: Rect2 = world.city.plan.jetski_dock["rect"]
	var stand := Vector3(j.global_position.x, float(world.city.plan.jetski_dock["y"]) + 0.05, dock.end.y - 0.6)
	player.teleport(stand, PI)
	await _frames(20)
	_check("Hinweis [F] Jetski fahren auf dem Steg", player.nearest_vehicle() == j, player.hint)
	await _tap("vehicle_enter")
	for i in range(200):
		if player.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame
	_check("Aufgestiegen (rittlings, Hände am Lenker)", player.vphase == Player.VPhase.DRIVE and player.model.get_parent() == j.seat_node(0)
			and player.model.mode == CharacterModel.Mode.STRADDLE)
	await _frames(40)
	_check("Motor läuft", j.engine_on)
	Input.action_press("move_forward")
	var top := 0.0
	for i in range(60 * 6):
		await get_tree().physics_frame
		top = maxf(top, j.speed_kmh())
	Input.action_release("move_forward")
	_check("W: Jetski fährt aufs Meer hinaus", top > 45.0 and j.global_position.z > 520.0, "%.0f km/h, z=%.0f" % [top, j.global_position.z])
	Input.action_press("move_forward")
	Input.action_press("move_left")
	var dyaw := 0.0
	var last := j.global_rotation.y
	for i in range(90):
		await get_tree().physics_frame
		dyaw += wrapf(j.global_rotation.y - last, -PI, PI)
		last = j.global_rotation.y
	Input.action_release("move_left")
	Input.action_release("move_forward")
	_check("A lenkt nach links, Jetski legt sich in die Kurve", dyaw > 0.6 and j.global_transform.basis.y.y > 0.8, "Drehung %.2f rad" % dyaw)
	await _frames(240)
	_check("Bleibt aufrecht auf dem Wasser", j.global_transform.basis.y.y > 0.9 and absf(j.global_position.y - OceanWaves.height(j.global_position.x, j.global_position.z)) < 0.6)
	# Auf offenem Meer aussteigen -> schwimmen
	await _tap("vehicle_enter")
	for i in range(300):
		if player.state != Player.State.VEHICLE:
			break
		await get_tree().physics_frame
	_check("F auf offenem Meer: ins Wasser, schwimmt", player.state == Player.State.SWIM, Player.State.keys()[player.state])
	await _frames(30)
	# Vom Wasser aus wieder aufsteigen
	await _tap("vehicle_enter")
	for i in range(200):
		if player.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame
	_check("Vom Wasser wieder auf den Jetski", player.vphase == Player.VPhase.DRIVE and player.vehicle == j)
	player.teleport(world.city.spawn_position, 0.0)
	await _frames(10)


func test_swim() -> void:
	# Vom Strand ins Wasser laufen
	player.teleport(Vector3(20.0, world.city.plan.height_at(20.0, 455.0) + 0.1, 455.0), PI)
	world.camera_rig.snap_behind(PI)
	await _frames(20)
	Input.action_press("move_forward")
	var swam := false
	for i in range(60 * 30):
		await get_tree().physics_frame
		if player.state == Player.State.SWIM:
			swam = true
			break
	await _frames(60)
	Input.action_release("move_forward")
	var wh := OceanWaves.height(player.global_position.x, player.global_position.z)
	_check("Ins tiefe Wasser gelaufen: schwimmt", swam and player.state == Player.State.SWIM, "z=%.0f" % player.global_position.z)
	_check("Kopf über Wasser", player.model.head.global_position.y > wh - 0.05, "Kopf %.2f, Wasser %.2f" % [player.model.head.global_position.y, wh])
	# zurück zum Strand
	world.camera_rig.snap_behind(0.0)
	Input.action_press("move_forward")
	for i in range(60 * 40):
		await get_tree().physics_frame
		if player.state == Player.State.NORMAL:
			break
	Input.action_release("move_forward")
	_check("Zurück an Land: geht wieder", player.state == Player.State.NORMAL, "z=%.0f" % player.global_position.z)


func test_yacht() -> void:
	var y := _boat("yacht", "harbor")
	if y == null:
		_check("Yacht gefunden", false)
		return
	# Auf den Steg neben die Yacht
	var best: Dictionary = {}
	var best_d := INF
	for pier in world.city.plan.piers:
		var d := absf(float(pier["x"]) - y.global_position.x)
		if d < best_d:
			best_d = d
			best = pier
	var px: float = best["x"]
	var stand := Vector3(px + signf(y.global_position.x - px) * 0.8, float(best["y"]) + 0.05, y.global_position.z + 2.5)
	player.teleport(stand, 0.0)
	await _frames(20)
	_check("Hinweis [F] An Bord gehen", player.nearest_vehicle() == y, player.hint)
	await _tap("vehicle_enter")
	for i in range(300):
		if player.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame
	_check("An Bord am Steuerstand", player.vphase == Player.VPhase.DRIVE and player.model.get_parent() == y.seat_node(0))
	await _frames(60)
	var z0 := y.global_position.z
	Input.action_press("move_forward")
	await _frames(60 * 8)
	Input.action_release("move_forward")
	_check("Yacht fährt aus dem Hafen", y.global_position.z > z0 + 25.0 and y.speed_kmh() > 15.0, "%.0f m, %.0f km/h" % [y.global_position.z - z0, y.speed_kmh()])
	_check("Yacht bleibt stabil", y.global_transform.basis.y.y > 0.95)
	Input.action_press("move_back")
	await _frames(60 * 6)
	Input.action_release("move_back")
	_check("S bremst die Yacht", y.speed_kmh() < 8.0, "%.0f km/h" % y.speed_kmh())
