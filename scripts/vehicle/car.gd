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

## Wie empfindlich die Typen auf Aufprall reagieren (Schaden)
const FRAGILITY := {"compact": 1.0, "sports": 1.1, "super": 1.2, "pickup": 0.6, "family": 0.85}

signal damaged(zone: String, amount: float)
signal part_lost(part: String)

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
@export var shift_time := 0.28           ## s
@export var stability := 0.0             ## Fahrhilfe (Fahrwerk): 0..1
@export var downforce := 0.35
var pull := 0.0                          ## Lenkungszug durch Unfallschaden
var drop := 0.0                          ## Tieferlegung (m)
var protect := 0.0                       ## Schadensschutz (Karosserie)
var tuning: CarTuning
var damage_enabled := true
var trunk_target := 0.0                  ## Kofferraum: 0 = zu, 1 = auf (animiert)
var hood_target := 0.0
var _pending_hit: Array = []
var _smoke: CPUParticles3D

const IDLE_RPM := 850.0
const REDLINE := 6800.0

var model: CarModel
var audio: CarAudio
var wheel_r := 0.36
var wheels: Array[Vector3] = []
var sunk := false                        ## im Meer versunken (Motor aus)
var steer_angle := 0.0
var slip_amount := 0.0                   ## starkes Rutschen (Quietschen): Drift, Handbremse, Blockieren
var scrub_amount := 0.0                  ## leichtes Schieben der Reifen in schnellen Kurven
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
	if tuning == null or tuning.kind != kind:
		tuning = CarTuning.create(kind, paint)
	_apply_physics()


## Komplette Konfiguration (Teile, Optik, Schaden) übernehmen.
func apply_tuning(t: CarTuning) -> void:
	tuning = t
	kind = t.kind
	paint = t.paint
	_apply_physics()
	if model:
		model.apply_tuning(t)
	if audio:
		audio.turbo_level = t.level("turbo")


func _apply_physics() -> void:
	var ph := tuning.physics()
	mass = ph["mass"]
	center_of_mass = ph["com"]
	inertia = ph["inertia"]
	var arr: Array[float] = []
	for g in ph["gear_ratios"]:
		arr.append(float(g))
	gear_ratios = arr
	for key in ["mount_height", "spring_k", "damper", "anti_roll", "tire_grip", "tire_grip_long", "max_torque", "final_drive", "top_speed",
			"brake_force", "max_steer", "steer_speed", "shift_time", "stability", "downforce", "pull", "drop", "protect"]:
		set(key, ph[key])
	# Federweg so, dass das Auto in Ruhe (minus Tieferlegung) auf dem Boden steht
	ray_length = mount_height - drop + mass * 9.81 / (4.0 * spring_k)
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
	tuning.paint = paint
	model.build_tuned(tuning)
	if tuning.is_damaged():
		apply_saved_damage.call_deferred()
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
		audio.turbo_level = tuning.level("turbo") if tuning else 0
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
		audio.update_sound(rpm, _thr, absf(forward_speed), slip_amount, scrub_amount, delta)
		audio.set_horn(horn_in)
	if not _pending_hit.is_empty():
		var h := _pending_hit
		_pending_hit = []
		apply_hit(h[0], h[1], h[2])
	_update_smoke()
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
	if absf(model.trunk_open - trunk_target) > 0.001:
		var was := model.trunk_open
		model.trunk_open = move_toward(model.trunk_open, trunk_target, delta * 1.6)
		if was > 0.02 and model.trunk_open <= 0.02 and trunk_target == 0.0:
			Game.play_sfx("car_door_close", global_position, -4.0, 1.15)
	model.hood_open = move_toward(model.hood_open, hood_target, delta * 1.6)
	model.update_parts(delta)


func rest_time() -> float:
	return _rest_timer


func _update_steering(delta: float) -> void:
	var spd := absf(forward_speed)
	var limit := max_steer * lerpf(1.0, 0.28 + 0.1 * stability, clampf(spd / 38.0, 0.0, 1.0))
	# Lenkwinkel nach Tempo und Reifengrip begrenzen: Kurven ohne Rutschen (und Quietschen),
	# solange man nicht die Handbremse zieht. Bessere Reifen/Fahrwerk = engere Kurven bei Tempo.
	if not handbrake_in and spd > 3.0:
		var wb := absf(wheels[WHEEL_RL].z - wheels[WHEEL_FL].z)
		var a_max := tire_grip * 9.81 * (1.12 + 0.22 * stability)
		limit = minf(limit, maxf(atan(wb * a_max / (spd * spd)), 0.035))
	var target := clampf(steer_in, -1.0, 1.0) * limit
	if driver != null and spd > 3.0:
		target += pull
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
				_shift_timer = shift_time
			elif engine_rpm < 2300.0 and gear > 1:
				gear -= 1
				_shift_timer = shift_time * 0.65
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
	var scrub_total := 0.0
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
			var ratio := absf(slip_angle) / slip_peak
			var spd_f := clampf((absf(v_long) - 4.0) / 10.0, 0.0, 1.0)
			if ratio > 1.6:
				f_lat *= 0.88
			# Reifengeräusch: erst leichtes Schieben, echtes Quietschen nur beim Driften
			scrub_total += clampf((ratio - 1.1) / 1.6, 0.0, 1.0) * spd_f * 0.25
			slip_total += clampf((ratio - 2.6) / 2.0, 0.0, 1.0) * spd_f * 0.6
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
				slip_total += clampf((absf(v_long) - 2.0) / 10.0, 0.0, 1.0) * 0.5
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
	state.apply_central_force(-vel * spd * 0.42 - up * spd * spd * downforce)
	slip_amount = clampf(slip_total, 0.0, 1.0) if wheels_on_ground > 0 else 0.0
	scrub_amount = clampf(scrub_total, 0.0, 1.0) if wheels_on_ground > 0 else 0.0
	# Fahrhilfe (gutes Fahrwerk): Gierrate folgt der Lenkung, das Heck bricht kaum aus
	if stability > 0.0 and wheels_on_ground >= 3 and not handbrake_in and absf(forward_speed) > 4.0:
		var wheelbase := absf(wheels[WHEEL_RL].z - wheels[WHEEL_FL].z)
		var yaw_rate := state.angular_velocity.dot(up)
		var want := forward_speed * tan(steer_angle) / maxf(wheelbase, 1.0)
		var err := yaw_rate - want
		state.apply_torque(-up * clampf(err, -1.5, 1.5) * inertia.y * 3.2 * stability)
		# Seitliches Wegrutschen dämpfen
		var right := xf.basis.x
		var v_side := vel.dot(right)
		state.apply_central_force(-right * v_side * mass * 0.9 * stability)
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
		var total := 0.0
		var hit_pos := Vector3.ZERO
		var hit_n := Vector3.ZERO
		for c in range(state.get_contact_count()):
			var imp := state.get_contact_impulse(c).length()
			total += imp
			if imp > strongest:
				strongest = imp
				hit_pos = state.get_contact_local_position(c)
				hit_n = state.get_contact_local_normal(c)
		if total > 2600.0:
			_impact_cooldown = 0.45
			impact.emit.call_deferred(total)
			_pending_hit = [hit_pos, hit_n, total]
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


# ============================================================================================
# Schaden
# ============================================================================================

## Aufprall an einem Punkt (Welt) mit Kontaktnormale und Impuls -> Zonenschaden, Beule, abfallende Teile.
func apply_hit(pos: Vector3, _normal: Vector3, impulse: float) -> void:
	if not damage_enabled or tuning == null or model == null:
		return
	var local := global_transform.affine_inverse() * pos
	var sp: Dictionary = CarModel.SPECS[kind]
	var hl: float = sp["half_l"]
	var hw: float = sp["half_w"]
	var zone := ""
	if absf(local.z) / hl > absf(local.x) / hw * 0.8:
		zone = "front" if local.z < 0.0 else "rear"
	else:
		zone = "left" if local.x < 0.0 else "right"
	var amount := (impulse - 2400.0) / (mass * 21.0) * (1.0 - protect) * float(FRAGILITY.get(kind, 1.0))
	amount = clampf(amount, 0.0, 0.7)
	if amount < 0.012:
		return
	tuning.damage[zone] = minf(float(tuning.damage[zone]) + amount, 1.0)
	if zone == "front" and kind != "super":
		tuning.engine_damage = minf(tuning.engine_damage + amount * 0.5, 1.0)
	elif zone == "rear" and kind == "super":
		tuning.engine_damage = minf(tuning.engine_damage + amount * 0.5, 1.0)
	# Beule: zur Wagenmitte hin eindrücken
	var p := local
	p.x = clampf(p.x, -hw, hw)
	p.z = clampf(p.z, -hl, hl)
	p.y = clampf(p.y, 0.25, float(sp["pivot"].y) + 0.6)
	var inward := Vector3(-p.x * 0.6, -0.15, -p.z) if zone == "front" or zone == "rear" else Vector3(-p.x, -0.1, -p.z * 0.2)
	model.deform(p, inward.normalized(), clampf(amount * 0.32, 0.015, 0.2), clampf(0.38 + amount * 0.9, 0.38, 0.95))
	_check_detach(zone, amount)
	model._apply_params()
	_apply_physics()
	damaged.emit(zone, amount)


func _check_detach(zone: String, amount: float) -> void:
	var d := float(tuning.damage[zone])
	var cands: Array = []
	match zone:
		"front":
			if d > 0.5 and amount > 0.1:
				cands.append("bumper_f")
			if d > 0.88 and amount > 0.18:
				cands.append("hood")
		"rear":
			if d > 0.5 and amount > 0.1:
				cands.append("bumper_r")
			if d > 0.6 and amount > 0.08:
				cands.append("spoiler")
			if d > 0.92 and amount > 0.2:
				cands.append("trunk")
		"left", "right":
			var s := "l" if zone == "left" else "r"
			if d > 0.28 and amount > 0.05:
				cands.append("mirror_" + s)
			if d > 0.93 and amount > 0.25:
				cands.append("door_0" if zone == "left" else "door_1")
	for part in cands:
		if part in tuning.lost_parts or model.part_node(part) == null:
			continue
		if part == "spoiler" and tuning.spoiler == 0:
			continue
		if randf() < 0.75:
			lose_part(part)


func lose_part(part: String, spawn_debris := true) -> void:
	if part in tuning.lost_parts:
		return
	if spawn_debris and is_inside_tree():
		CarDebris.spawn(self, part)
	tuning.lost_parts.append(part)
	model.set_part_lost(part, true)
	part_lost.emit(part)
	Game.play_sfx("part_fall", global_position, -2.0, randf_range(0.9, 1.1))


## Gespeicherten Schaden sichtbar machen (Beulen je Zone, fehlende Teile)
func apply_saved_damage() -> void:
	if model == null:
		return
	var sp: Dictionary = CarModel.SPECS[kind]
	var hl: float = sp["half_l"]
	var hw: float = sp["half_w"]
	var y := float(sp["pivot"].y)
	var spots := {"front": [Vector3(hw * 0.4, y, -hl), Vector3(0, 0, 1)], "rear": [Vector3(-hw * 0.3, y, hl), Vector3(0, 0, -1)],
		"left": [Vector3(-hw, y, 0.3), Vector3(1, 0, 0)], "right": [Vector3(hw, y, -0.2), Vector3(-1, 0, 0)]}
	for z in CarTuning.ZONES:
		var d := float(tuning.damage[z])
		if d > 0.06:
			model.deform(spots[z][0], spots[z][1], clampf(d * 0.16, 0.01, 0.16), 0.5 + d * 0.4)
	for part in tuning.lost_parts:
		model.set_part_lost(part, true)
	model._apply_params()


## Reparatur in der Werkstatt
func repair() -> void:
	tuning.repair()
	if model:
		model.restore()
	_apply_physics()
	for d in get_tree().get_nodes_in_group("car_debris"):
		if d.get_meta("car_id", 0) == get_instance_id():
			d.queue_free()


func _update_smoke() -> void:
	var e := tuning.engine_damage if tuning else 0.0
	if e < 0.35:
		if _smoke:
			_smoke.emitting = false
		return
	if _smoke == null:
		_smoke = CPUParticles3D.new()
		_smoke.name = "Rauch"
		var sp: Dictionary = CarModel.SPECS[kind]
		var z := -float(sp["half_l"]) * 0.7 if kind != "super" else float(sp["half_l"]) * 0.6
		_smoke.position = Vector3(0, float(sp["pivot"].y) + 0.35, z)
		_smoke.amount = 40
		_smoke.lifetime = 2.2
		_smoke.local_coords = false
		_smoke.direction = Vector3.UP
		_smoke.spread = 25.0
		_smoke.initial_velocity_min = 0.6
		_smoke.initial_velocity_max = 1.4
		_smoke.gravity = Vector3(0, 0.35, 0)
		_smoke.damping_min = 0.4
		_smoke.damping_max = 0.8
		_smoke.scale_amount_min = 0.5
		_smoke.scale_amount_max = 1.1
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.3))
		curve.add_point(Vector2(1, 1.6))
		_smoke.scale_amount_curve = curve
		var grad := Gradient.new()
		grad.set_color(0, Color(0.35, 0.35, 0.36, 0.55))
		grad.set_color(1, Color(0.5, 0.5, 0.52, 0.0))
		_smoke.color_ramp = grad
		var qm := QuadMesh.new()
		qm.size = Vector2(0.5, 0.5)
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = _smoke_texture()
		qm.material = m
		_smoke.mesh = qm
		add_child(_smoke)
	_smoke.emitting = active or driver != null
	_smoke.speed_scale = lerpf(0.6, 1.4, clampf((e - 0.3) / 0.7, 0.0, 1.0))


static var _smoke_tex: Texture2D


static func _smoke_texture() -> Texture2D:
	if _smoke_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_smoke_tex = gt
	return _smoke_tex
