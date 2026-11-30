class_name Car
extends Vehicle
## Fahrbares Auto mit eigener Raycast-Fahrphysik (Federung, Reifenkräfte, Gewichtsverlagerung).
## Vier Typen (siehe CarModel.SPECS / PHYSICS): Kleinwagen, Sportwagen, Pickup-Truck, Familienvan.
##
## Steuerung (wenn ein Fahrer drin sitzt): W Gas, S Bremse/Rückwärts, A/D Lenken,
## Leertaste Handbremse, H Hupe, L Licht.
## Geparkte Autos sind eingefroren (kosten keine Rechenzeit) und werden aktiviert, sobald sich
## das gefahrene Auto nähert – dann kann man sie anschieben.

const WHEEL_FL := 0
const WHEEL_FR := 1
const WHEEL_RL := 2
const WHEEL_RR := 3

## Fahrwerte je Typ (überschreiben die Standardwerte unten)
const PHYSICS := {
	"compact": {},
	"sports": {"mass": 1320.0, "mount_height": 0.66, "ray_length": 0.74, "spring_k": 52000.0, "damper": 4300.0, "anti_roll": 26000.0,
		"tire_grip": 1.6, "tire_grip_long": 1.62, "max_torque": 560.0, "final_drive": 3.3, "gear_ratios": [3.1, 2.15, 1.6, 1.25, 1.0, 0.82],
		"top_speed": 76.0, "brake_force": 17500.0, "max_steer": 0.56, "steer_speed": 3.8, "com": Vector3(0.0, 0.36, 0.1),
		"inertia": Vector3(1900.0, 2500.0, 560.0)},
	"pickup": {"mass": 2150.0, "mount_height": 1.02, "ray_length": 1.12, "spring_k": 64000.0, "damper": 5600.0, "anti_roll": 26000.0,
		"tire_grip": 1.18, "tire_grip_long": 1.25, "max_torque": 560.0, "final_drive": 3.7, "gear_ratios": [3.4, 2.2, 1.5, 1.14, 0.9],
		"top_speed": 52.0, "brake_force": 21000.0, "max_steer": 0.6, "steer_speed": 2.9, "com": Vector3(0.0, 0.78, -0.2),
		"inertia": Vector3(3600.0, 4300.0, 1100.0)},
	"family": {"mass": 1750.0, "mount_height": 0.9, "ray_length": 0.98, "spring_k": 50000.0, "damper": 4100.0, "anti_roll": 20000.0,
		"tire_grip": 1.24, "tire_grip_long": 1.3, "max_torque": 340.0, "final_drive": 3.7, "gear_ratios": [3.3, 2.05, 1.45, 1.12, 0.9],
		"top_speed": 52.0, "brake_force": 16500.0, "max_steer": 0.6, "steer_speed": 3.1, "com": Vector3(0.0, 0.62, 0.05),
		"inertia": Vector3(2700.0, 3200.0, 800.0)},
}

@export_group("Fahrwerk")
@export var mount_height := 0.8          ## Höhe des Federbein-Ansatzes über dem Ursprung
@export var ray_length := 0.88           ## max. Länge Ansatz -> Boden (Ruhe-Einfederung = 0,08 m)
@export var spring_k := 35200.0
@export var damper := 2900.0
@export var anti_roll := 15000.0
@export var tire_grip := 1.28            ## Reibwert seitlich
@export var tire_grip_long := 1.32       ## Reibwert längs
@export var slip_peak := 0.085           ## Schräglaufwinkel mit maximaler Seitenkraft (rad)

@export_group("Antrieb")
@export var max_torque := 262.0          ## Nm
@export var final_drive := 3.6
@export var gear_ratios: Array[float] = [3.3, 2.05, 1.45, 1.12, 0.9]
@export var reverse_ratio := 3.2
@export var top_speed := 46.0            ## m/s (~165 km/h)
@export var reverse_top_speed := 9.0
@export var brake_force := 12500.0       ## gesamt (N)
@export var handbrake_grip := 0.42       ## Seitenhaftung hinten mit Handbremse
@export var max_steer := 0.62            ## rad bei Schrittgeschwindigkeit
@export var steer_speed := 3.2           ## rad/s

const IDLE_RPM := 850.0
const REDLINE := 6800.0

var model: CarModel
var audio: CarAudio
var wheel_r := 0.36
var wheels: Array[Vector3] = []
var sunk := false                        ## im Meer versunken (Motor aus)
var steer_angle := 0.0
var slip_amount := 0.0
var wheels_on_ground := 0

var _comp: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _contact: Array[bool] = [false, false, false, false]
var _spin: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _shift_timer := 0.0
var _prev_velocity := Vector3.ZERO
var _accel_local := Vector3.ZERO
var _air_time := 0.0
var _flip_timer := 0.0
var _rest_timer := 0.0
var _impact_cooldown := 0.0
var _drive_force := 0.0
var _brake_light := 0.0
var _thr := 0.0                          ## wirksames Gas (je nach Gang aus W oder S)
var _brk := 0.0                          ## wirksame Bremse
var _ray_query: PhysicsRayQueryParameters3D


func _init() -> void:
	mass = 1150.0
	gravity_scale = 1.0
	can_sleep = false
	continuous_cd = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.46, 0.05)
	inertia = Vector3(1750.0, 2100.0, 520.0)
	# REPLACE: sonst addiert Godot die Standard-Dämpfung (0,1) -> spürbare "Bremse" bei Tempo
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.4
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	collision_layer = Game.LAYER_VEHICLE
	collision_mask = Game.LAYER_WORLD | Game.LAYER_PROPS | Game.LAYER_VEHICLE
	contact_monitor = true
	max_contacts_reported = 4
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.45
	physics_material_override.bounce = 0.05


## Fahrwerte des Typs übernehmen (vor _ready aufrufen).
func apply_kind(k: String) -> void:
	kind = k if CarModel.SPECS.has(k) else "compact"
	var ph: Dictionary = PHYSICS.get(kind, {})
	for key in ph:
		match key:
			"mass":
				mass = ph[key]
			"com":
				center_of_mass = ph[key]
			"inertia":
				inertia = ph[key]
			"gear_ratios":
				var arr: Array[float] = []
				for g in ph[key]:
					arr.append(float(g))
				gear_ratios = arr
			_:
				set(key, ph[key])
	var sp: Dictionary = CarModel.SPECS[kind]
	wheel_r = sp["wheel_r"]
	wheels.clear()
	for w in sp["wheels"]:
		wheels.append(w)


func vehicle_title() -> String:
	return CarModel.type_name(kind)


func max_kmh() -> float:
	return float(CarModel.SPECS[kind]["max_kmh"])


func detail_model() -> Node:
	return model


func footprint() -> Vector2:
	var sp: Dictionary = CarModel.SPECS[kind]
	return Vector2(float(sp["half_w"]) + 0.08, float(sp["half_l"]) - 0.02)


func _ready() -> void:
	add_to_group("cars")
	add_to_group("vehicles")
	if wheels.is_empty():
		apply_kind(kind)
	model = CarModel.new()
	model.name = "Model"
	add_child(model)
	model.build(paint, kind)
	for cb in CarModel.SPECS[kind]["col"]:
		var shape := BoxShape3D.new()
		shape.size = cb[1]
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = cb[0]
		add_child(col)
	_ensure_occupants()
	_ray_query = PhysicsRayQueryParameters3D.new()
	_ray_query.collision_mask = Game.LAYER_WORLD | Game.LAYER_PROPS
	_ray_query.exclude = [get_rid()]


## Parkendes Auto einfrieren / für die Physik aktivieren.
func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	freeze = not on
	if on:
		_rest_timer = 0.0
		reset_physics_interpolation()


func set_engine(on: bool) -> void:
	if on and sunk:
		on = false
	engine_on = on
	if on and audio == null:
		audio = CarAudio.new()
		audio.name = "Audio"
		add_child(audio)
	if audio:
		audio.set_running(on)
	if not on:
		throttle_in = 0.0
		horn_in = false
		if audio:
			audio.set_horn(false)


# ============================================================================================
# Sitze & Türen
# ============================================================================================

func seat_count() -> int:
	return (CarModel.SPECS[kind]["seats"] as Array).size()


func seat_node(i: int) -> Node3D:
	return model.seat_nodes[clampi(i, 0, model.seat_nodes.size() - 1)] if model else null


func seat_mode(_i: int) -> int:
	return CharacterModel.Mode.SIT


func seat_door(i: int) -> int:
	return int(CarModel.SPECS[kind]["seats"][clampi(i, 0, seat_count() - 1)][1])


## Hier steht man zum Einsteigen: neben der (geöffneten) Tür des Sitzes.
func seat_stand_point(i: int) -> Vector3:
	var sp: Dictionary = CarModel.SPECS[kind]
	var door: Array = sp["doors"][seat_door(i)]
	var hinge: Vector3 = door[0]
	var length: float = door[1]
	var side := signf(hinge.x)
	return global_transform * Vector3(side * (float(sp["half_w"]) + 0.63), 0.0, hinge.z + length * 0.92)


func exit_points(i: int) -> Array[Vector3]:
	var sp: Dictionary = CarModel.SPECS[kind]
	var hl: float = sp["half_l"]
	var out: Array[Vector3] = [seat_stand_point(i)]
	# Gegenüberliegende Seite, dann hinter/vor dem Auto
	var door: Array = sp["doors"][seat_door(i)]
	var hinge: Vector3 = door[0]
	out.append(global_transform * Vector3(-signf(hinge.x) * (float(sp["half_w"]) + 0.63), 0.0, hinge.z + float(door[1]) * 0.92))
	out.append(global_transform * Vector3(0.0, 0.0, hl + 1.1))
	out.append(global_transform * Vector3(0.0, 0.0, -hl - 1.2))
	return out


func set_door_open(door: int, t: float) -> void:
	if model and door >= 0 and door < model.door_angles.size():
		model.door_angles[door] = t


func door_open_amount(door: int) -> float:
	if model and door >= 0 and door < model.door_angles.size():
		return model.door_angles[door]
	return 0.0


func door_handle(door: int) -> Vector3:
	return model.door_handle(door) if model else global_position


func driver_grips() -> Array[Vector3]:
	return model.steering_grips() if model else []


## Kompatibilität: rechter Einstiegspunkt
func stand_point_right() -> Vector3:
	return seat_stand_point(1)


# ============================================================================================
# Physik
# ============================================================================================

func _physics_process(delta: float) -> void:
	_impact_cooldown = maxf(_impact_cooldown - delta, 0.0)
	# Laternen, Bäume und Palmen umfahren (vor der Kollision erkennen, dann nur abbremsen)
	if active and BreakableProps.current and linear_velocity.length() > BreakableProps.SPEED_LAMP:
		var cb: Array = CarModel.SPECS[kind]["col"][0]
		var factor := BreakableProps.current.check_vehicle(self, (cb[1] as Vector3) * 0.5, cb[0], linear_velocity, delta)
		if factor < 1.0:
			linear_velocity *= factor
			angular_velocity *= 0.8
			if driver != null:
				impact.emit(2900.0)
	# Ins Meer gefahren: Motor aus, Auto sinkt
	if active and not sunk and global_position.z > CityLayout.QUAY_Z - 4.0 and global_position.y < CityLayout.SEA_LEVEL - 0.7:
		sunk = true
		set_engine(false)
		Game.play_sfx("splash", global_position, 2.0, 0.8)
	if driver == null and active:
		throttle_in = 0.0
		brake_in = 0.0
		handbrake_in = absf(forward_speed) < 1.0
	if not active:
		return
	_update_steering(delta)
	_update_gearbox(delta)
	# Beschleunigung im Autosystem für das Nachschwingen der Karosserie
	var acc := (linear_velocity - _prev_velocity) / maxf(delta, 1e-4)
	_prev_velocity = linear_velocity
	var inv := global_transform.basis.inverse()
	_accel_local = _accel_local.lerp(inv * acc, 1.0 - exp(-12.0 * delta))
	if model:
		var lights := 1.0 if headlights else 0.0
		_brake_light = move_toward(_brake_light, 1.0 if _brk > 0.1 else 0.0, delta * 10.0)
		model.set_lights(lights, _brake_light, 1.0 if gear < 0 and driver != null else 0.0)
	if audio:
		audio.update_sound(rpm, _thr, absf(forward_speed), slip_amount, delta)
		audio.set_horn(horn_in)
	# Ruhe -> wieder einfrieren (nur ohne Fahrer)
	if driver == null:
		if linear_velocity.length() < 0.15 and angular_velocity.length() < 0.15 and wheels_on_ground >= 3:
			_rest_timer += delta
		else:
			_rest_timer = 0.0


func _process(delta: float) -> void:
	if model == null:
		return
	# Karosserie-Schwenk und Räder (visuell, pro Bild)
	model.update_sway(-_accel_local.x if active else 0.0, _accel_local.z if active else 0.0, steer_in * minf(absf(forward_speed) / 8.0, 1.0), delta)
	model.steer_visual = steer_angle
	model.update_parts(delta)


func rest_time() -> float:
	return _rest_timer


func _update_steering(delta: float) -> void:
	var spd := absf(forward_speed)
	var limit := max_steer * lerpf(1.0, 0.28, clampf(spd / 38.0, 0.0, 1.0))
	var target := clampf(steer_in, -1.0, 1.0) * limit
	var rate := steer_speed * (1.6 if absf(target) < absf(steer_angle) else 1.0)
	steer_angle = move_toward(steer_angle, target, rate * delta)


func _update_gearbox(delta: float) -> void:
	_shift_timer = maxf(_shift_timer - delta, 0.0)
	# Rückwärtsgang: S im Stand, zurück in den 1. Gang mit W im Stand
	if driver != null:
		if gear >= 1 and brake_in > 0.5 and throttle_in < 0.1 and forward_speed < 0.5:
			gear = -1
		elif gear == -1 and throttle_in > 0.5 and brake_in < 0.1 and forward_speed > -0.5:
			gear = 1
		if gear == -1:
			_thr = brake_in
			_brk = throttle_in
		else:
			_thr = throttle_in
			_brk = brake_in
		if full_stop:
			_thr = 0.0
			_brk = 1.0
	else:
		_thr = 0.0
		_brk = 1.0 if active else 0.0
	var wheel_rpm := absf(forward_speed) / wheel_r * 60.0 / TAU
	if gear >= 1:
		var ratio := gear_ratios[gear - 1] * final_drive
		var engine_rpm := wheel_rpm * ratio
		# Anfahren: Kupplung schleift -> Drehzahl folgt dem Gaspedal
		var launch := IDLE_RPM + _thr * 2600.0
		rpm = lerpf(rpm, maxf(engine_rpm, launch if gear == 1 else IDLE_RPM), 1.0 - exp(-14.0 * delta))
		if _shift_timer <= 0.0:
			if engine_rpm > 5900.0 and gear < gear_ratios.size():
				gear += 1
				_shift_timer = 0.28
			elif engine_rpm < 2300.0 and gear > 1:
				gear -= 1
				_shift_timer = 0.18
	elif gear == -1:
		var engine_rpm2 := wheel_rpm * reverse_ratio * final_drive
		rpm = lerpf(rpm, maxf(engine_rpm2, IDLE_RPM + _thr * 2000.0), 1.0 - exp(-12.0 * delta))
	else:
		rpm = lerpf(rpm, IDLE_RPM + _thr * 4500.0, 1.0 - exp(-6.0 * delta))
	if not engine_on:
		rpm = lerpf(rpm, 0.0, 1.0 - exp(-3.0 * delta))
	rpm = clampf(rpm, 0.0, REDLINE)


func _torque_curve(r: float) -> float:
	var x := clampf(r / REDLINE, 0.0, 1.0)
	return max_torque * (0.62 + 0.38 * sin(clampf(x * 1.25, 0.0, 1.0) * PI * 0.92))


func _engine_force() -> float:
	if not engine_on or _shift_timer > 0.0:
		return 0.0
	var ratio := 0.0
	var limit := top_speed
	if gear >= 1:
		ratio = gear_ratios[gear - 1] * final_drive
	elif gear == -1:
		ratio = -reverse_ratio * final_drive
		limit = reverse_top_speed
	else:
		return 0.0
	var f := _torque_curve(rpm) * ratio * 0.9 / wheel_r * _thr
	var spd := absf(forward_speed)
	f *= 1.0 - smoothstep(limit - 4.0, limit, spd)
	if rpm >= REDLINE - 50.0:
		f *= 0.2
	return f


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	var xf := state.transform
	var up := xf.basis.y
	var fwd := -xf.basis.z
	var vel := state.linear_velocity
	forward_speed = vel.dot(fwd)
	var space := state.get_space_state()
	_drive_force = _engine_force()
	var mass_share := mass * 0.25
	# 1) Federung: Einfederung aller Räder bestimmen
	var hits: Array = [null, null, null, null]
	wheels_on_ground = 0
	for i in range(4):
		var mount := xf * (wheels[i] + Vector3(0.0, mount_height, 0.0))
		_ray_query.from = mount
		_ray_query.to = mount - up * ray_length
		var hit := space.intersect_ray(_ray_query)
		var comp := 0.0
		if not hit.is_empty():
			comp = ray_length - mount.distance_to(hit["position"])
			hits[i] = hit
			wheels_on_ground += 1
		var comp_vel := (comp - _comp[i]) / dt
		_comp[i] = comp
		_contact[i] = not hit.is_empty()
		hits[i] = [hit, comp_vel] if not hit.is_empty() else null
	var arb_f := (_comp[WHEEL_FL] - _comp[WHEEL_FR]) * anti_roll
	var arb_r := (_comp[WHEEL_RL] - _comp[WHEEL_RR]) * anti_roll
	var slip_total := 0.0
	var steer_basis := Basis(up, steer_angle)
	for i in range(4):
		if hits[i] == null:
			continue
		var hit: Dictionary = hits[i][0]
		var comp_vel: float = hits[i][1]
		var n: Vector3 = hit["normal"]
		var p: Vector3 = hit["position"]
		var spring := _comp[i] * spring_k + clampf(comp_vel, -3.0, 3.0) * damper
		match i:
			WHEEL_FL:
				spring += arb_f
			WHEEL_FR:
				spring -= arb_f
			WHEEL_RL:
				spring += arb_r
			WHEEL_RR:
				spring -= arb_r
		spring = maxf(spring, 0.0)
		var load := spring
		var offset := p - xf.origin
		var v := state.get_velocity_at_local_position(offset)
		var wf := steer_basis * fwd if i < 2 else fwd
		wf = (wf - n * wf.dot(n)).normalized()
		var ws := wf.cross(n).normalized()
		var v_long := v.dot(wf)
		var v_lat := v.dot(ws)
		var rear := i >= 2
		# Seitenkraft (Schräglaufwinkel)
		var grip := tire_grip * (handbrake_grip if (rear and handbrake_in) else 1.0)
		var f_lat := 0.0
		if absf(v_long) < 1.5:
			f_lat = clampf(-v_lat * mass_share / dt * 0.6, -grip * load, grip * load)
		else:
			var slip_angle := atan2(v_lat, absf(v_long))
			f_lat = -grip * load * clampf(slip_angle / slip_peak, -1.0, 1.0)
			if absf(slip_angle) > slip_peak * 1.6:
				f_lat *= 0.88
				slip_total += clampf((absf(slip_angle) - slip_peak * 1.6) * 3.0, 0.0, 1.0) * clampf(absf(v_long) / 8.0, 0.0, 1.0)
		# Längskraft: Antrieb (Hinterräder), Bremse, Rollwiderstand, Motorbremse
		var f_long := 0.0
		if rear:
			f_long += _drive_force * 0.5
			if _thr < 0.05 and gear != 0 and engine_on:
				f_long -= signf(v_long) * minf(180.0 + rpm * 0.04, absf(v_long) * mass_share / dt)
		var brake_share := 0.3 if i < 2 else 0.2
		var brake := _brk * brake_force * brake_share
		if rear and handbrake_in:
			brake = maxf(brake, tire_grip_long * load * 0.75)
		if brake > 0.0:
			var stop_force := absf(v_long) * mass_share / dt
			f_long -= signf(v_long) * minf(brake, stop_force)
		if absf(v_long) > 0.1:
			f_long -= signf(v_long) * load * 0.013
		# Reibungskreis (ABS-artig begrenzt)
		var limit := tire_grip_long * load
		var total := Vector2(f_long, f_lat)
		if total.length() > limit:
			if rear and handbrake_in or absf(f_long) > limit * 0.98:
				slip_total += clampf(absf(v_long) / 10.0, 0.0, 1.0) * 0.8
			total = total.normalized() * limit
		var force := up * spring + wf * total.x + ws * total.y
		state.apply_force(force, offset)
		if not (rear and handbrake_in and absf(v_long) > 1.0):
			_spin[i] += v_long / wheel_r * dt
	# Im Wasser: starker Widerstand, langsames Absinken
	if xf.origin.z > CityLayout.QUAY_Z - 4.0:
		var wdepth := OceanWaves.height(xf.origin.x, xf.origin.z) - (xf.origin.y + 0.5)
		if wdepth > 0.0:
			var f := clampf(wdepth, 0.0, 1.5)
			state.apply_central_force(-vel * mass * 1.6 * f + Vector3.UP * mass * 9.81 * 0.55 * minf(f, 1.0))
			state.apply_torque(-state.angular_velocity * mass * 1.2)
	# Luftwiderstand + Abtrieb
	var spd := vel.length()
	state.apply_central_force(-vel * spd * 0.42 - up * spd * spd * 0.35)
	slip_amount = clampf(slip_total, 0.0, 1.0) if wheels_on_ground > 0 else 0.0
	# In der Luft: sanft ausrichten, damit Sprünge nicht im Überschlag enden
	if wheels_on_ground == 0:
		_air_time += dt
		if _air_time > 0.25:
			var axis := up.cross(Vector3.UP)
			state.apply_torque(axis * 2600.0 - state.angular_velocity * 350.0)
	else:
		_air_time = 0.0
	# Aufprall erkennen (für Sound/Kamera)
	if _impact_cooldown <= 0.0:
		var strongest := 0.0
		for c in range(state.get_contact_count()):
			strongest = maxf(strongest, state.get_contact_impulse(c).length())
		if strongest > 2600.0:
			_impact_cooldown = 0.45
			impact.emit.call_deferred(strongest)
	# Auf dem Dach? -> nach kurzer Zeit automatisch aufrichten
	if up.y < 0.25 and spd < 2.0:
		_flip_timer += dt
		if _flip_timer > 1.6:
			_flip_timer = 0.0
			var yaw := atan2(-fwd.x, -fwd.z)
			state.transform = Transform3D(Basis(Vector3.UP, yaw), xf.origin + Vector3(0, 1.2, 0))
			state.linear_velocity = Vector3.ZERO
			state.angular_velocity = Vector3.ZERO
	else:
		_flip_timer = 0.0
	for i in range(4):
		if model:
			var dist := ray_length - _comp[i] if _contact[i] else ray_length - 0.02
			model.wheel_heights[i] = clampf(mount_height - dist + wheel_r, wheel_r - 0.25, wheel_r + 0.2)
			model.wheel_spin[i] = fmod(_spin[i], TAU)


## Setzt das Auto aufrecht an eine Stelle (z. B. nach dem Spawnen).
func place(pos: Vector3, yaw: float) -> void:
	super.place(pos, yaw)
	_prev_velocity = Vector3.ZERO
	sunk = false
