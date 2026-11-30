class_name CameraRig
extends Node3D
## MMO-artige Third-Person-Kamera, mittig hinter dem Spieler.
##  - Linke Maustaste ziehen:  Kamera um den Spieler drehen (Laufrichtung bleibt erhalten).
##  - Rechte Maustaste ziehen: Kamera drehen UND Laufrichtung/Blickrichtung mitsteuern.
##  - Beide Maustasten:        geradeaus laufen.
##  - Mausrad:                 Zoom.

@export var distance := 3.0
@export var min_distance := 1.2
@export var max_distance := 9.0
@export var fov := 62.0
@export var sensitivity := 0.2            ## Grad pro Pixel
@export var invert_y := false
@export var collision_radius := 0.22
@export var start_pitch_deg := -9.0

var yaw := 0.0
var pitch := 0.0
var target: Player
var camera: Camera3D
var fill_light: DirectionalLight3D   ## sanftes Licht nur für Charaktere (Ebene 2)

var _lmb := false
var _rmb := false
var _move_yaw := 0.0
var _returning := false
var _zoom := 3.0
var _zoom_smooth := 3.0
var _cam_dist := 3.0
var _pivot := Vector3.ZERO
var _drag_mouse_pos := Vector2i.ZERO
var _captured := false
var _shake := 0.0
var _sphere: SphereShape3D
var _car_zoom := 6.6
var _orbit_hold := 0.0
var _in_car := false
var _last_vehicle: Vehicle


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pitch = deg_to_rad(start_pitch_deg)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = fov
	camera.near = 0.05
	camera.far = 2500.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.make_current()
	fill_light = make_character_fill_light()
	camera.add_child(fill_light)
	_sphere = SphereShape3D.new()
	_sphere.radius = collision_radius
	_zoom = distance
	_zoom_smooth = distance
	_cam_dist = distance


## Weiches Fülllicht aus Kamerarichtung, das nur Charaktere beleuchtet (Gesichter nie ganz dunkel).
static func make_character_fill_light() -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.name = "CharacterFill"
	l.light_cull_mask = 2
	l.shadow_enabled = false
	l.light_energy = 0.3
	l.light_specular = 0.15
	l.light_color = Color(1.0, 0.95, 0.9)
	l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	l.rotation_degrees = Vector3(-16.0, 14.0, 0.0)
	l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return l


func set_target(p: Player) -> void:
	if target and is_instance_valid(target) and target.landed.is_connected(_on_target_landed):
		target.landed.disconnect(_on_target_landed)
	target = p
	target.landed.connect(_on_target_landed)
	snap_behind(p.facing_yaw)


func snap_behind(target_yaw: float) -> void:
	yaw = target_yaw
	_move_yaw = target_yaw
	_returning = false
	if target:
		_pivot = target.global_position + Vector3.UP * target.get_camera_pivot_height()
	_cam_dist = _zoom_smooth
	_update_transform(0.0)


func get_move_yaw() -> float:
	return _move_yaw


func is_steering() -> bool:
	return _rmb


func both_buttons_held() -> bool:
	return _lmb and _rmb


func release_mouse() -> void:
	_lmb = false
	_rmb = false
	_set_capture(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_mouse()


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				set_button(true, mb.pressed)
			MOUSE_BUTTON_RIGHT:
				set_button(false, mb.pressed)
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					if _in_car:
						_car_zoom = maxf(3.8, _car_zoom / 1.12)
					else:
						_zoom = maxf(min_distance, _zoom / 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					if _in_car:
						_car_zoom = minf(30.0, _car_zoom * 1.12)
					else:
						_zoom = minf(max_distance, _zoom * 1.12)
	elif event is InputEventMouseMotion and (_lmb or _rmb):
		var mm := event as InputEventMouseMotion
		rotate_by(mm.screen_relative * Game.mouse_sensitivity)


## Kamera um rel (Pixel) drehen. Mit gedrückter rechter Taste folgt die Laufrichtung.
func rotate_by(rel: Vector2) -> void:
	yaw = wrapf(yaw - deg_to_rad(rel.x * sensitivity), -PI, PI)
	var dy := rel.y * (-1.0 if invert_y else 1.0)
	pitch = clampf(pitch - deg_to_rad(dy * sensitivity), deg_to_rad(-75.0), deg_to_rad(55.0))
	if _rmb:
		_move_yaw = yaw
		_returning = false


func set_button(left: bool, pressed: bool) -> void:
	var was_dragging := _lmb or _rmb
	if left:
		_lmb = pressed
	else:
		_rmb = pressed
	if not left and pressed:
		# Rechte Taste: Laufrichtung sofort an die Kamera koppeln
		_move_yaw = yaw
		_returning = false
	if left and not pressed and not _rmb:
		if _is_moving_input():
			_returning = true    # Kamera schwenkt zurück hinter die Laufrichtung
		else:
			_move_yaw = yaw
	var dragging := _lmb or _rmb
	if dragging != was_dragging:
		_set_capture(dragging)


func _set_capture(on: bool) -> void:
	if DisplayServer.get_name() == "headless" or on == _captured:
		return
	_captured = on
	if on:
		_drag_mouse_pos = DisplayServer.mouse_get_position() - DisplayServer.window_get_position()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		DisplayServer.warp_mouse(_drag_mouse_pos)


func _is_moving_input() -> bool:
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.1


func _on_target_landed(impact: float) -> void:
	if impact > 8.0:
		_shake = maxf(_shake, clampf((impact - 8.0) / 9.0, 0.0, 1.0))


## Das Fahrzeug, dem die Kamera folgt (wenn der Spieler fährt).
func current_vehicle() -> Vehicle:
	if target and target.is_driving():
		return target.vehicle
	return null


## Kamera-Abstand und Blickhöhe je Fahrzeugtyp
static func vehicle_cam(v: Vehicle) -> Vector2:
	match v.kind:
		"yacht":
			return Vector2(17.0, 4.2)
		"jetski":
			return Vector2(5.4, 1.35)
		"pickup":
			return Vector2(7.6, 2.1)
		"family":
			return Vector2(7.2, 1.9)
		"sports":
			return Vector2(6.3, 1.35)
	return Vector2(6.6, 1.6)


func shake(amount: float) -> void:
	_shake = maxf(_shake, clampf(amount, 0.0, 1.0))


func _process(delta: float) -> void:
	if target == null:
		return
	var car := current_vehicle()
	_in_car = car != null
	if car:
		if car != _last_vehicle:
			_last_vehicle = car
			_car_zoom = vehicle_cam(car).x
		_process_vehicle(car, delta)
		return
	_last_vehicle = null
	var dragging := _lmb or _rmb
	if _returning:
		yaw = lerp_angle(yaw, _move_yaw, 1.0 - exp(-7.0 * delta))
		if absf(wrapf(_move_yaw - yaw, -PI, PI)) < 0.01:
			yaw = _move_yaw
			_returning = false
		if not _is_moving_input():
			_returning = false
			_move_yaw = yaw
	elif not dragging:
		_move_yaw = yaw
	_update_transform(delta)


func _process_vehicle(car: Vehicle, delta: float) -> void:
	if _lmb or _rmb:
		_orbit_hold = 1.3
	else:
		_orbit_hold = maxf(_orbit_hold - delta, 0.0)
	var fwd := -car.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() > 0.1 and _orbit_hold <= 0.0:
		var target_yaw := atan2(-fwd.x, -fwd.z)
		var rate := 2.6 + minf(absf(car.forward_speed), 25.0) * 0.14
		yaw = lerp_angle(yaw, target_yaw, 1.0 - exp(-rate * delta))
		pitch = lerpf(pitch, deg_to_rad(-12.0), 1.0 - exp(-2.0 * delta))
	_move_yaw = yaw
	_update_transform(delta)


func _update_transform(delta: float) -> void:
	if target == null:
		return
	var car := current_vehicle()
	var origin: Vector3
	var desired: Vector3
	if car:
		origin = car.get_global_transform_interpolated().origin if delta > 0.0 else car.global_position
		desired = origin + Vector3.UP * vehicle_cam(car).y
	else:
		origin = target.get_global_transform_interpolated().origin if delta > 0.0 else target.global_position
		desired = origin + Vector3.UP * target.get_camera_pivot_height()
	var zoom_target := _car_zoom if car else _zoom
	if delta > 0.0:
		if car:
			_pivot = _pivot.lerp(desired, 1.0 - exp(-18.0 * delta))
		else:
			_pivot.x = desired.x
			_pivot.z = desired.z
			_pivot.y = lerpf(_pivot.y, desired.y, 1.0 - exp(-10.0 * delta))
		_zoom_smooth = lerpf(_zoom_smooth, zoom_target, 1.0 - exp(-(4.0 if car else 10.0) * delta))
	else:
		_pivot = desired
		_zoom_smooth = zoom_target
	global_position = _pivot
	rotation = Vector3(pitch, yaw, 0.0)

	# Kollision: Kamera rückt näher, wenn etwas zwischen Spieler und Kamera ist
	var back := global_transform.basis.z
	var safe := _cast(_pivot, _pivot + back * _zoom_smooth)
	var allowed := _zoom_smooth * safe
	if safe < 0.02:
		allowed = _cam_dist
	if allowed < _cam_dist or delta == 0.0:
		_cam_dist = allowed
	else:
		_cam_dist = lerpf(_cam_dist, allowed, 1.0 - exp(-5.0 * delta))
	camera.position = Vector3(0.0, 0.0, maxf(_cam_dist, 0.2))
	# Nie unter die Wasseroberfläche (Meer)
	var cp := camera.global_position
	if cp.z > CityLayout.QUAY_Z - 8.0:
		var wh := OceanWaves.height(cp.x, cp.z) + 0.35
		if cp.y < wh:
			camera.global_position = Vector3(cp.x, wh, cp.z)

	if _shake > 0.0:
		camera.position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * _shake * 0.06
		_shake = move_toward(_shake, 0.0, delta * 3.0)
	var target_fov := fov + (7.0 if target.sprinting and target.velocity.length() > 3.0 else 0.0)
	if car:
		target_fov = fov + 2.0 + clampf(absf(car.forward_speed) * 0.3, 0.0, 14.0)
	camera.fov = lerpf(camera.fov, target_fov, 1.0 - exp(-4.0 * maxf(delta, 0.0)))


func _cast(from: Vector3, to: Vector3) -> float:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _sphere
	q.transform = Transform3D(Basis(), from)
	q.motion = to - from
	q.collision_mask = Game.LAYER_WORLD
	if target:
		var car := current_vehicle()
		q.exclude = [target.get_rid(), car.get_rid()] if car else [target.get_rid()]
	var r := get_world_3d().direct_space_state.cast_motion(q)
	if r.is_empty():
		return 1.0
	return r[0]
