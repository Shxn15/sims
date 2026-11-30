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
const TYPE_WEIGHTS := [["compact", 0.46], ["family", 0.24], ["pickup", 0.16], ["sports", 0.14]]

var cars: Array[Car] = []
var boats: Array[Boat] = []
var player: Player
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


func spawn_from_plan(plan: CityPlan) -> void:
	_rng.seed = 777
	for spot in plan.parking_spots:
		var home: bool = spot.get("home", false)
		var kind: String = spot.get("car", "")
		if home:
			kind = Game.home_car_kind
		elif kind == "":
			kind = _random_kind()
		var paint := _random_paint(kind)
		if home:
			paint = Game.home_car_paint
		var car := spawn_car(kind, paint, spot["pos"], float(spot["yaw"]))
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


func _random_kind() -> String:
	var r := _rng.randf()
	var acc := 0.0
	for tw in TYPE_WEIGHTS:
		acc += float(tw[1])
		if r <= acc:
			return tw[0]
	return "compact"


func _random_paint(kind: String) -> Color:
	if kind == "sports":
		return SPORT_PAINTS[_rng.randi() % SPORT_PAINTS.size()]
	return PAINTS[_rng.randi() % PAINTS.size()]


func spawn_car(kind: String, paint: Color, pos: Vector3, yaw: float) -> Car:
	var car := Car.new()
	car.apply_kind(kind)
	car.paint = paint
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
	home_car = spawn_car(kind, paint, pos, yaw)
	home_car.is_home_car = true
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


func _driven() -> Vehicle:
	return player.vehicle if player and player.state == Player.State.VEHICLE and player.vehicle and player.vehicle.driver == player else null


func _physics_process(_delta: float) -> void:
	if player == null:
		return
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
