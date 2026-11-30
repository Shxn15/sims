extends Node
## Tests für Autos, Türen und Häuser (simulierte Eingaben).
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/vehicle_test.tscn

var world: GameWorld
var player: Player
var results: Array = []


func _ready() -> void:
	world = GameWorld.new()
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
	for a in ["move_forward", "move_back", "move_left", "move_right", "handbrake", "vehicle_enter", "interact", "jump"]:
		Input.action_release(a)


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _run() -> void:
	await _frames(20)
	await test_enter_car()
	await test_driving()
	await test_exit_car()
	await test_door_and_roof()
	var failed := 0
	for r in results:
		if not r[1]:
			failed += 1
	print("\n==== Auto/Haus: %d/%d Tests bestanden ====" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)


func test_enter_car() -> void:
	var car := world.vehicles.home_car
	_check("Spielerauto existiert", car != null)
	if car == null:
		return
	player.teleport(car.stand_point() + car.global_transform.basis.x * -0.6, 0.0)
	await _frames(10)
	_check("Hinweis [F] Einsteigen in der Nähe", player.nearest_car() == car)
	await _tap("vehicle_enter")
	await _frames(5)
	_check("F startet das Einsteigen", player.state == Player.State.VEHICLE)
	var saw_open := false
	for i in range(240):
		if car.model.door_angle > 0.9:
			saw_open = true
		if player.vphase == Player.VPhase.DRIVE:
			break
		await get_tree().physics_frame
	_check("Tür öffnet sich beim Einsteigen", saw_open)
	_check("Sitzt im Auto (Fahrmodus)", player.vphase == Player.VPhase.DRIVE and player.model.get_parent() == car.model.seat)
	await _frames(60)
	_check("Tür wieder zu, Motor an", car.model.door_angle < 0.05 and car.engine_on)


func test_driving() -> void:
	var car := player.vehicle as Car
	if car == null:
		_check("Fahren (kein Auto)", false)
		return
	# Auf die gerade Bahnhofstraße setzen (Richtung Westen)
	var y := _ground_at(Vector3(-62, 5, -52.3))
	car.place(Vector3(-62, y + 0.05, -52.3), PI * 0.5)
	await _frames(40)
	var start := car.global_position
	Input.action_press("move_forward")
	var t0 := 0
	var v100 := -1.0
	for i in range(int(60 * 5.0)):
		await get_tree().physics_frame
		if v100 < 0.0 and car.speed_kmh() >= 80.0:
			v100 = i / 60.0
	Input.action_release("move_forward")
	var spd := car.speed_kmh()
	_check("W beschleunigt (5 s)", spd > 70.0, "%.0f km/h, 0-80 in %.1f s, Gang %s" % [spd, v100, car.gear_name()])
	var moved := start.distance_to(car.global_position)
	var heading := -car.global_transform.basis.z
	_check("Fährt geradeaus nach vorne", heading.x < -0.95 and car.global_position.x < start.x - 40.0, "Strecke %.0f m" % moved)
	_check("Bleibt auf den Rädern", car.global_transform.basis.y.y > 0.95 and car.wheels_on_ground >= 3)
	# Bremsen
	Input.action_press("move_back")
	var v0 := absf(car.forward_speed)
	var frames := 0
	while car.forward_speed > 0.5 and frames < 400:
		await get_tree().physics_frame
		frames += 1
	Input.action_release("move_back")
	var decel := v0 / maxf(frames / 60.0, 0.01)
	_check("S bremst kräftig", decel > 7.0, "%.1f m/s² aus %.0f km/h" % [decel, v0 * 3.6])
	# Rückwärts
	Input.action_press("move_back")
	await _frames(120)
	var rev := car.forward_speed
	Input.action_release("move_back")
	_check("S im Stand fährt rückwärts", rev < -2.0 and car.gear == -1, "%.1f m/s" % rev)
	Input.action_press("move_forward")
	await _frames(40)
	Input.action_release("move_forward")
	await _frames(30)
	# Lenken bei mittlerem Tempo
	Input.action_press("move_forward")
	while car.speed_kmh() < 40.0:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	var yaw0 := car.global_rotation.y
	Input.action_press("move_left")
	await _frames(50)
	var lean := car.model.body_root.rotation.z
	await _frames(20)
	Input.action_release("move_left")
	var dyaw := wrapf(car.global_rotation.y - yaw0, -PI, PI)
	_check("A lenkt nach links", dyaw > 0.35, "Drehung %.2f rad" % dyaw)
	_check("Karosserie neigt sich in der Kurve", absf(lean) > 0.01, "Neigung %.3f rad" % lean)
	Input.action_press("move_back")
	await _frames(150)
	Input.action_release("move_back")
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	await _frames(60)


func test_exit_car() -> void:
	var car := player.vehicle as Car
	if car == null:
		_check("Aussteigen (kein Auto)", false)
		return
	await _tap("vehicle_enter")
	for i in range(300):
		if player.state == Player.State.NORMAL:
			break
		await get_tree().physics_frame
	_check("F: Aussteigen", player.state == Player.State.NORMAL and player.model.get_parent() == player)
	_check("Steht neben dem Auto", player.global_position.distance_to(car.global_position) < 3.5)
	_check("Kollision wieder an", not player.get_node("Collider").disabled)
	_check("Motor aus, Tür zu", not car.engine_on and car.model.door_angle < 0.05)


func test_door_and_roof() -> void:
	var home: Dictionary = world.city.plan.home
	var hp: Vector3 = home["pos"]
	var yaw: float = home["yaw"]
	var basis := Basis(Vector3.UP, yaw)
	var d: float = home["d"]
	var door: Door = null
	var best := INF
	for dd in world.city.doors:
		var dist := dd.opening_center().distance_to(hp)
		if dist < best:
			best = dist
			door = dd
	_check("Haustür gefunden", door != null)
	if door == null:
		return
	var front := basis * Vector3(0, 0, 1)
	var outside := door.opening_center() + front * 1.1
	outside.y = hp.y + 0.2
	player.teleport(outside, atan2(front.x, front.z))
	await _frames(30)
	_check("Hinweis [E] Tür öffnen", player.nearest_door() == door)
	await _tap("interact")
	await _frames(60)
	_check("E öffnet die Tür", door.is_open and door.rotation.y != 0.0)
	# hineinlaufen
	Input.action_press("move_forward")
	await _frames(100)
	Input.action_release("move_forward")
	await _frames(20)
	var inside := world.city.is_inside_building()
	_check("Im Haus (Dach wird ausgeblendet)", inside, "Pos " + str(player.global_position.round()))
	await _tap("interact")
	await _frames(10)


func _ground_at(p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 20.0, p + Vector3.DOWN * 30.0, Game.LAYER_WORLD)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	return (hit["position"] as Vector3).y if not hit.is_empty() else p.y
