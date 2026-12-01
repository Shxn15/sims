class_name VehicleManager
extends Node3D
## Verwaltet alle Fahrzeuge: Autos (vier Typen) auf Parkplätzen/Einfahrten/im Parkhaus, Yachten und
## Jetskis im Hafen und am Strand. Aktiviert Autos in der Nähe des gefahrenen Fahrzeugs (sonst eingefroren
## = keine Rechenzeit), Detailstufe nach Entfernung zur Kamera, Aufprall-Effekte, Standardauto (Auto-App).

const PAINTS: Array[Color] = [
	Color(0.92, 0.3, 0.28), Color(0.3, 0.6, 0.95), Color(0.4, 0.82, 0.62), Color(0.98, 0.82, 0.3),
	Color(0.7, 0.55, 0.92), Color(0.98, 0.58, 0.28), Color(0.95, 0.55, 0.72), Color(0.95, 0.95, 0.93),
	Color(0.25, 0.7, 0.72), Color(0.35, 0.37, 0.42), Color(0.55, 0.78, 0.35), Color(0.82, 0.2, 0.35),
]
const SPORT_PAINTS: Array[Color] = [Color(0.95, 0.15, 0.12), Color(0.98, 0.78, 0.1), Color(0.15, 0.15, 0.17), Color(0.2, 0.45, 0.95), Color(0.98, 0.98, 0.96), Color(0.98, 0.45, 0.1)]
const HOME_PAINT := Color(0.18, 0.78, 0.86)
## Zufällige Typen für Parkplätze ohne Vorgabe (Gewichte)
const TYPE_WEIGHTS := [["compact", 0.42], ["family", 0.22], ["pickup", 0.16], ["sports", 0.12], ["super", 0.08]]

var cars: Array[Car] = []
var boats: Array[Boat] = []
var plan: CityPlan
var player: Player
## Auto-App: Lieferung des Standardautos
var delivery_left := -1.0                ## > 0: Auto ist unterwegs
var delivery_spot: Dictionary = {}
signal home_car_delivered(text: String)
var camera_rig: CameraRig
var home_car: Car
var _home_label: Label3D
var _lod_timer := 0.0
var _rng := RandomNumberGenerator.new()


func all_vehicles() -> Array:
	var out: Array = []
	out.append_array(cars)
	out.append_array(boats)
	return out


func spawn_from_plan(p: CityPlan) -> void:
	plan = p
	_rng.seed = 777
	for spot in plan.parking_spots:
		var home: bool = spot.get("home", false)
		var kind: String = spot.get("car", "")
		if home:
			kind = Game.home_car_kind
		elif kind == "":
			kind = _random_kind()
		var paint := _random_paint(kind)
		var t: CarTuning
		if home:
			paint = Game.home_car_paint
			t = Game.home_tuning()
		else:
			t = CarTuning.create(kind, paint)
			t.randomize_visual(_rng, false)
		var car := spawn_car(kind, paint, spot["pos"], float(spot["yaw"]), t)
		car.is_home_car = home
		if home:
			home_car = car
	for bs in plan.boat_spots:
		spawn_boat(String(bs["kind"]), bs["pos"], float(bs["yaw"]))
	if home_car:
		_home_label = Label3D.new()
		_home_label.text = "Dein Auto"
		_home_label.font = Game.font_black
		_home_label.font_size = 64
		_home_label.pixel_size = 0.006
		_home_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_home_label.outline_size = 16
		_home_label.outline_modulate = Color(0.1, 0.12, 0.2, 0.8)
		_home_label.modulate = Color(1.0, 0.95, 0.6)
		_home_label.no_depth_test = false
		_home_label.position = Vector3(0, 2.4, 0)
		home_car.add_child(_home_label)


func _ready() -> void:
	add_to_group("interaction_providers")


## Interaktion zu Fuß: Kofferraum am Heck öffnen/schließen
func query_interaction(p: Player) -> Dictionary:
	if p == null or p.state != Player.State.NORMAL or p.carrying != null:
		return {}
	var best: Car = null
	var best_d := 1.5
	for c in cars:
		if c.global_position.distance_to(p.global_position) > 6.0 or absf(c.forward_speed) > 0.5 or c.model == null:
			continue
		if c.tuning and "trunk" in c.tuning.lost_parts:
			continue
		var sp: Dictionary = CarModel.SPECS[c.kind]
		var rear := c.global_transform * Vector3(0, 0.0, float(sp["half_l"]) + 0.35)
		var d := Vector2(rear.x - p.global_position.x, rear.z - p.global_position.z).length()
		if d < best_d and absf(rear.y - p.global_position.y) < 1.5:
			best_d = d
			best = c
	if best == null:
		return {}
	var car := best
	var open := car.trunk_target > 0.5
	var noun := "Ladeklappe" if car.kind == "pickup" else ("Motorabdeckung" if car.kind == "super" else "Kofferraum")
	return {"text": "[E] %s %s" % [noun, "schließen" if open else "öffnen"], "dist": best_d, "action": func() -> void:
		car.trunk_target = 0.0 if open else 1.0
		if not open:
			Game.play_sfx("car_door_open", car.global_position, -4.0, 0.9)}


func _random_kind() -> String:
	var r := _rng.randf()
	var acc := 0.0
	for tw in TYPE_WEIGHTS:
		acc += float(tw[1])
		if r <= acc:
			return tw[0]
	return "compact"


func _random_paint(kind: String) -> Color:
	if kind == "sports" or kind == "super":
		return SPORT_PAINTS[_rng.randi() % SPORT_PAINTS.size()]
	return PAINTS[_rng.randi() % PAINTS.size()]


func spawn_car(kind: String, paint: Color, pos: Vector3, yaw: float, tuning: CarTuning = null) -> Car:
	var car := Car.new()
	car.paint = paint
	if tuning != null and tuning.kind == kind:
		car.tuning = tuning
	car.apply_kind(kind)
	car.tuning.paint = paint
	add_child(car)
	car.place(pos, yaw)
	car.impact.connect(_on_impact.bind(car))
	cars.append(car)
	return car


func spawn_boat(kind: String, pos: Vector3, yaw: float) -> Boat:
	var b := Boat.new()
	b.setup_kind(kind)
	b.paint = Color(0.15, 0.4, 0.85) if kind == "yacht" else [Color(0.98, 0.3, 0.25), Color(0.2, 0.75, 0.95), Color(0.98, 0.85, 0.2), Color(0.35, 0.9, 0.5)][boats.size() % 4]
	add_child(b)
	b.place(pos, yaw)
	b.impact.connect(_on_impact.bind(b))
	boats.append(b)
	return b


## Standardauto (Auto-App): Typ/Farbe ändern -> altes ersetzen, an gleicher Stelle.
func replace_home_car(kind: String, paint: Color) -> Car:
	var pos := home_car.global_position if home_car else Vector3.ZERO
	var yaw := home_car.global_rotation.y if home_car else 0.0
	if home_car:
		cars.erase(home_car)
		home_car.queue_free()
	var t := CarTuning.create(kind, paint)
	t.plate = Game.home_tuning().plate if Game.home_car_kind == kind else CarTuning.random_plate(_rng)
	home_car = spawn_car(kind, paint, pos, yaw, t)
	home_car.is_home_car = true
	Game.store_home_car(home_car)
	return home_car


## Macht ein vorhandenes Auto zum neuen Standardauto (Label wandert mit).
func set_home_car(car: Car) -> void:
	if home_car == car or car == null:
		return
	if home_car:
		home_car.is_home_car = false
	home_car = car
	car.is_home_car = true
	Game.home_car_kind = car.kind
	Game.home_car_paint = car.paint
	Game.store_home_car(car)
	if _home_label and is_instance_valid(_home_label):
		_home_label.reparent(car, false)
		_home_label.position = Vector3(0, 2.4, 0)


# ============================================================================================
# Auto-App: Standardauto rufen (wird immer am Straßenrand geparkt)
# ============================================================================================

## Freier Parkplatz am Straßenrand in der Nähe von 'near' ({"pos", "yaw", "street", "dist"} oder {}).
func find_curb_spot(near: Vector3, ignore: Vehicle = null) -> Dictionary:
	if plan == null:
		return {}
	var net := plan.net
	var best := {}
	var best_score := INF
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.3, 1.4, 5.2)
	q.shape = box
	q.collision_mask = Game.LAYER_WORLD | Game.LAYER_PROPS | Game.LAYER_VEHICLE
	for e in net.edges:
		var s := e.trim_a + 9.0
		while s < e.length - e.trim_b - 9.0:
			var c := net.point_at(e, s)
			var d := Vector2(c.x - near.x, c.z - near.z).length()
			if d > 160.0:
				s += 6.0
				continue
			var t := net.tangent_at(e, s)
			var r := RoadNetwork.right_of(t)
			for side: float in [1.0, -1.0]:
				var pos := c + r * side * (e.half_width - 1.15)
				var dp := Vector2(pos.x - near.x, pos.z - near.z).length()
				# lieber nicht direkt vor der Nase, aber nah
				var score := absf(dp - 14.0) + (30.0 if dp < 6.0 else 0.0)
				if score >= best_score:
					continue
				var fwd := t * side
				var yaw := atan2(-fwd.x, -fwd.z)
				if not _spot_free(pos, yaw, ignore, space, q):
					continue
				best_score = score
				best = {"pos": pos, "yaw": yaw, "street": e.name, "dist": dp}
			s += 6.0
	return best


func _spot_free(pos: Vector3, yaw: float, ignore: Vehicle, space: PhysicsDirectSpaceState3D, q: PhysicsShapeQueryParameters3D) -> bool:
	for v in all_vehicles():
		if v != ignore and (v as Vehicle).global_position.distance_to(pos) < 6.5:
			return false
	if player and player.global_position.distance_to(pos) < 3.0:
		return false
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3(0, 1.15, 0))
	q.exclude = [ignore.get_rid()] if ignore else []
	return space.intersect_shape(q, 1).is_empty()


## Auto rufen. Gibt eine Meldung zurück (für das Handy).
func request_home_car() -> String:
	if player == null:
		return ""
	if home_car and player.vehicle == home_car:
		return "Du sitzt schon in deinem Auto."
	if delivery_left > 0.0:
		return "Dein Auto ist schon unterwegs …"
	var spot := find_curb_spot(player.global_position, home_car)
	if spot.is_empty():
		return "Hier in der Nähe ist kein freier Platz am Straßenrand."
	delivery_spot = spot
	delivery_left = clampf(2.0 + home_car.global_position.distance_to(spot["pos"]) / 400.0, 2.0, 5.0) if home_car else 2.5
	return "Dein %s ist unterwegs und parkt gleich %s." % [home_car.vehicle_title() if home_car else "Auto", Navigation.street_phrase(spot["street"])]


func _deliver() -> void:
	delivery_left = -1.0
	var spot := delivery_spot
	if spot.is_empty():
		return
	# Spot nochmal prüfen (könnte inzwischen belegt sein)
	if player and home_car and player.vehicle == home_car:
		return
	var check := find_curb_spot(spot["pos"], home_car)
	if not check.is_empty() and (check["pos"] as Vector3).distance_to(spot["pos"]) > 1.0:
		spot = find_curb_spot(player.global_position if player else spot["pos"], home_car)
		if spot.is_empty():
			spot = delivery_spot
	if home_car == null or not is_instance_valid(home_car):
		home_car = spawn_car(Game.home_car_kind, Game.home_car_paint, spot["pos"], spot["yaw"], Game.home_tuning())
		home_car.is_home_car = true
	# Insassen (sollte es nicht geben) aussteigen lassen
	for o in home_car.occupants:
		if o is Player:
			(o as Player)._leave_vehicle_now()
	home_car.set_engine(false)
	home_car.headlights = false
	home_car.set_active(true)
	home_car.place((spot["pos"] as Vector3) + Vector3(0, 0.12, 0), spot["yaw"])
	var d := player.global_position.distance_to(spot["pos"]) if player else 0.0
	home_car_delivered.emit("Dein Auto parkt am Straßenrand %s (%s entfernt)." % [Navigation.street_phrase(spot["street"]), Navigation.format_distance(d)])
	Game.play_sfx("car_door_close", spot["pos"], -6.0)


func _driven() -> Vehicle:
	return player.vehicle if player and player.state == Player.State.VEHICLE and player.vehicle and player.vehicle.driver == player else null


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if delivery_left > 0.0:
		delivery_left -= delta
		if delivery_left <= 0.0:
			_deliver()
	var driven := _driven()
	if _home_label and driven == home_car:
		_home_label.queue_free()
		_home_label = null
	var driven_active := driven != null and driven.active
	for car in cars:
		if car == driven:
			continue
		if driven_active:
			var d := car.global_position.distance_to(driven.global_position)
			if not car.active and d < 13.0 + absf(driven.forward_speed) * 0.4:
				car.set_active(true)
			elif car.active and not car.has_driver() and car.rest_time() > 2.0 and d > 30.0:
				car.set_active(false)
		elif car.active and not car.has_driver() and car.rest_time() > 2.5:
			car.set_active(false)


func _process(delta: float) -> void:
	_lod_timer -= delta
	if _lod_timer > 0.0 or camera_rig == null:
		return
	_lod_timer = 0.25
	var cam3d := get_viewport().get_camera_3d()
	var cam := cam3d.global_position if cam3d else camera_rig.camera.global_position
	var driven := _driven()
	for v in all_vehicles():
		var m: Node = (v as Vehicle).detail_model()
		if m == null:
			continue
		var near: bool = v == driven or v.active or v.global_position.distance_to(cam) < (32.0 if v is Car else 60.0)
		if m.detailed != near:
			m.set_detailed(near)


func _on_impact(strength: float, v: Vehicle) -> void:
	var driven := _driven()
	var vol := clampf(remap(strength, 2600.0, 14000.0, -14.0, 2.0), -14.0, 2.0)
	Game.play_sfx("impact", v.global_position, vol, randf_range(0.9, 1.1))
	if v == driven and camera_rig:
		camera_rig.shake(clampf(strength / 12000.0, 0.15, 0.8))
