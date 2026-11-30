class_name VehicleManager
extends Node3D
## Verwaltet alle Autos der Stadt: Spawnen auf Parkplätzen/Einfahrten/im Parkhaus,
## Aktivieren in der Nähe des gefahrenen Autos (sonst eingefroren = keine Rechenzeit),
## Detailstufe nach Entfernung zur Kamera, Aufprall-Effekte.

const PAINTS: Array[Color] = [
	Color(0.92, 0.3, 0.28), Color(0.3, 0.6, 0.95), Color(0.4, 0.82, 0.62), Color(0.98, 0.82, 0.3),
	Color(0.7, 0.55, 0.92), Color(0.98, 0.58, 0.28), Color(0.95, 0.55, 0.72), Color(0.95, 0.95, 0.93),
	Color(0.25, 0.7, 0.72), Color(0.35, 0.37, 0.42), Color(0.55, 0.78, 0.35), Color(0.82, 0.2, 0.35),
]
const HOME_PAINT := Color(0.18, 0.78, 0.86)

var cars: Array[Car] = []
var player: Player
var camera_rig: CameraRig
var home_car: Car
var _home_label: Label3D
var _lod_timer := 0.0
var _rng := RandomNumberGenerator.new()


func spawn_from_plan(plan: CityPlan) -> void:
	_rng.seed = 777
	for spot in plan.parking_spots:
		var car := Car.new()
		var home: bool = spot.get("home", false)
		car.paint = HOME_PAINT if home else PAINTS[_rng.randi() % PAINTS.size()]
		car.is_home_car = home
		add_child(car)
		car.place(spot["pos"], float(spot["yaw"]))
		car.impact.connect(_on_impact.bind(car))
		cars.append(car)
		if home:
			home_car = car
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


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var driven: Car = player.vehicle if player.state == Player.State.VEHICLE else null
	if _home_label and driven == home_car:
		_home_label.queue_free()
		_home_label = null
	for car in cars:
		if car == driven:
			continue
		if driven != null and driven.active:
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
	var driven: Car = player.vehicle if player and player.state == Player.State.VEHICLE else null
	for car in cars:
		var near := car == driven or car.active or car.global_position.distance_to(cam) < 32.0
		if car.model.detailed != near:
			car.model.set_detailed(near)


func _on_impact(strength: float, car: Car) -> void:
	var driven: Car = player.vehicle if player and player.state == Player.State.VEHICLE else null
	var vol := clampf(remap(strength, 2600.0, 14000.0, -14.0, 2.0), -14.0, 2.0)
	Game.play_sfx("impact", car.global_position, vol, randf_range(0.9, 1.1))
	if car == driven and camera_rig:
		camera_rig.shake(clampf(strength / 12000.0, 0.15, 0.8))
