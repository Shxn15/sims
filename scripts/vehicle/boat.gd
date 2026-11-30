class_name Boat
extends Vehicle
## Fahrbare Boote (Yacht, Jetski) mit eigener Wasserphysik:
## Auftrieb an mehreren Punkten des Rumpfs auf den Wellen (OceanWaves), Wasserwiderstand längs/quer,
## Schub am Heck (nur wenn die Düse/Schraube im Wasser ist), Lenken über die Gierrate,
## Jetski legt sich in die Kurve und hebt den Bug bei Tempo. Ungesteuert liegt das Boot vertäut
## an seinem Platz (sanfte Federkraft), schaukelt aber auf den Wellen.
##
## Steuerung: W Gas, S Rückwärts/bremsen, A/D lenken, H Hupe, F aussteigen.

const PHYS := {
	"jetski": {"mass": 430.0, "inertia": Vector3(480.0, 480.0, 260.0), "com": Vector3(0, 0.1, 0.15),
		"pts": [Vector3(-0.45, -0.2, -1.15), Vector3(0.45, -0.2, -1.15), Vector3(-0.48, -0.22, -0.35), Vector3(0.48, -0.22, -0.35),
			Vector3(-0.48, -0.22, 0.45), Vector3(0.48, -0.22, 0.45), Vector3(-0.45, -0.2, 1.25), Vector3(0.45, -0.2, 1.25)],
		"draft": 0.2, "max_depth": 0.55, "thrust": 6200.0, "reverse": 1400.0, "drag_f": 11.0, "drag_l": 950.0,
		"yaw_rate": 1.7, "yaw_k": 7.0, "jet": Vector3(0, -0.12, 1.55), "plane_lift": 0.06, "lean": 0.38,
		"box": [Vector3(0, 0.12, 0.05), Vector3(1.1, 0.56, 3.05)], "box2": [Vector3(0, 0.62, 0.55), Vector3(0.5, 0.2, 1.4)]},
	"yacht": {"mass": 24000.0, "inertia": Vector3(760000.0, 820000.0, 110000.0), "com": Vector3(0, -0.15, 0.4),
		"pts": [Vector3(-1.7, -0.75, -6.0), Vector3(0.0, -0.85, -6.5), Vector3(1.7, -0.75, -6.0),
			Vector3(-2.0, -0.85, -2.5), Vector3(0.0, -0.95, -2.5), Vector3(2.0, -0.85, -2.5),
			Vector3(-2.1, -0.85, 1.5), Vector3(0.0, -0.95, 1.5), Vector3(2.1, -0.85, 1.5),
			Vector3(-2.1, -0.8, 5.5), Vector3(0.0, -0.9, 5.5), Vector3(2.1, -0.8, 5.5)],
		"draft": 0.55, "max_depth": 1.6, "thrust": 95000.0, "reverse": 30000.0, "drag_f": 340.0, "drag_l": 52000.0,
		"yaw_rate": 0.42, "yaw_k": 1.6, "jet": Vector3(0, -0.7, 7.6), "plane_lift": 0.0, "lean": 0.05,
		"box": [Vector3(0, 0.2, 0.0), Vector3(4.5, 1.9, 16.4)], "box2": [Vector3(0, 1.95, -1.3), Vector3(3.6, 1.3, 6.6)]},
}

var model: BoatModel
var audio: BoatAudio
var boarding_from := Vector3.ZERO       ## von hier aus wird gerade eingestiegen (wählt die Bordseite)
var moor_pos := Vector3.ZERO            ## Liegeplatz (ohne Fahrer hält eine Feder das Boot hier)
var moor_yaw := 0.0
var submerged := 0.0                    ## 0..1 Anteil der Auftriebspunkte unter Wasser
var _ph: Dictionary = PHYS["jetski"]
var _impact_cooldown := 0.0
var _lean := 0.0
var _rest := 0.0


func _init() -> void:
	can_sleep = false
	continuous_cd = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.6
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.05
	collision_layer = Game.LAYER_VEHICLE
	collision_mask = Game.LAYER_WORLD | Game.LAYER_PROPS | Game.LAYER_VEHICLE
	contact_monitor = true
	max_contacts_reported = 4
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.25
	physics_material_override.bounce = 0.05


func setup_kind(k: String) -> void:
	kind = k if PHYS.has(k) else "jetski"
	_ph = PHYS[kind]
	mass = _ph["mass"]
	inertia = _ph["inertia"]
	center_of_mass = _ph["com"]


func is_boat() -> bool:
	return true


func vehicle_title() -> String:
	return BoatModel.SPECS[kind]["name"]


func max_kmh() -> float:
	return float(BoatModel.SPECS[kind]["max_kmh"])


func detail_model() -> Node:
	return model


func footprint() -> Vector2:
	var sp: Dictionary = BoatModel.SPECS[kind]
	return Vector2(float(sp["half_w"]) + 0.1, float(sp["half_l"]))


func enter_hint() -> String:
	return "Jetski fahren" if kind == "jetski" else "An Bord gehen (Yacht steuern)"


func gear_name() -> String:
	if throttle_in > 0.05:
		return "V"
	if brake_in > 0.05:
		return "R"
	return "N"


func _ready() -> void:
	add_to_group("vehicles")
	add_to_group("boats")
	model = BoatModel.new()
	model.name = "Model"
	add_child(model)
	model.build(paint, kind)
	for key in ["box", "box2"]:
		var bx: Array = _ph[key]
		var shape := BoxShape3D.new()
		shape.size = bx[1]
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = bx[0]
		add_child(col)
	_ensure_occupants()
	active = true


func place(pos: Vector3, yaw: float) -> void:
	super.place(pos, yaw)
	moor_pos = pos
	moor_yaw = yaw


# ============================================================================================
# Sitze
# ============================================================================================

func seat_count() -> int:
	return (BoatModel.SPECS[kind]["seats"] as Array).size()


func seat_node(i: int) -> Node3D:
	return model.seat_nodes[clampi(i, 0, model.seat_nodes.size() - 1)] if model else null


func seat_mode(i: int) -> int:
	match String(BoatModel.SPECS[kind]["seats"][clampi(i, 0, seat_count() - 1)][1]):
		"straddle":
			return CharacterModel.Mode.STRADDLE
		"chair":
			return CharacterModel.Mode.CHAIR
		"lounge":
			return CharacterModel.Mode.LOUNGE
	return CharacterModel.Mode.SIT


## Einstiegspunkte: links, rechts, Heck – der dem Einsteigenden nächste wird genommen.
func _boarding_points() -> Array[Vector3]:
	var sp: Dictionary = BoatModel.SPECS[kind]
	var hw: float = sp["half_w"]
	var hl: float = sp["half_l"]
	var z := 0.3 if kind == "jetski" else 2.6
	return [global_transform * Vector3(-hw - 0.75, 0.0, z), global_transform * Vector3(hw + 0.75, 0.0, z),
		global_transform * Vector3(0.0, 0.0, hl + 0.7)]


func seat_stand_point(_i: int) -> Vector3:
	var pts := _boarding_points()
	var from := boarding_from if boarding_from != Vector3.ZERO else global_position
	var best := pts[0]
	var best_d := INF
	for p in pts:
		var d := Vector2(p.x - from.x, p.z - from.z).length()
		if d < best_d:
			best_d = d
			best = p
	best.y = maxf(from.y, OceanWaves.height(best.x, best.z) - Player.SWIM_DEPTH) if boarding_from != Vector3.ZERO else best.y
	return best


## Ausstiegspunkte: seitlich in mehreren Abständen (damit man den Steg erreicht) und am Heck.
func exit_points(_i: int) -> Array[Vector3]:
	var sp: Dictionary = BoatModel.SPECS[kind]
	var hw: float = sp["half_w"]
	var hl: float = sp["half_l"]
	var z := 0.3 if kind == "jetski" else 2.6
	var out: Array[Vector3] = []
	for extra: float in [0.75, 1.6, 2.6]:
		for side: float in [-1.0, 1.0]:
			out.append(global_transform * Vector3(side * (hw + extra), 0.0, z))
	for extra: float in [0.7, 1.6]:
		out.append(global_transform * Vector3(0.0, 0.0, hl + extra))
	# vom Einstiegsort aus am nächsten zuerst
	var from := boarding_from if boarding_from != Vector3.ZERO else global_position
	out.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(from) < b.distance_to(from))
	return out


func get_in_time(i: int) -> float:
	if kind == "jetski":
		return 0.7
	var sn := seat_node(i)
	var d := 3.0
	if sn:
		d = sn.global_position.distance_to(seat_stand_point(i))
	return clampf(0.7 + d * 0.18, 0.8, 2.2)


func driver_grips() -> Array[Vector3]:
	return model.grips() if model else []


## Jetski-Mitfahrer halten sich am Fahrer fest (Hüften), sonst Hände im Schoß.
func passenger_grips(i: int) -> Array[Vector3]:
	if kind != "jetski" or i != 1:
		return []
	var d: Node = occupants[0] if not occupants.is_empty() else null
	if d is Player and (d as Player).model and (d as Player).model.hips:
		var hx := (d as Player).model.hips.global_transform
		return [hx * Vector3(-0.17, 0.08, 0.05), hx * Vector3(0.17, 0.08, 0.05)]
	return []


func set_engine(on: bool) -> void:
	engine_on = on
	if on and audio == null:
		audio = BoatAudio.new()
		audio.name = "Audio"
		audio.jetski = kind == "jetski"
		add_child(audio)
	if audio:
		audio.set_running(on)
	if not on:
		throttle_in = 0.0
		brake_in = 0.0
		horn_in = false
		if audio:
			audio.set_horn(false)
		# Neuer Liegeplatz: wo das Boot verlassen wurde
		moor_pos = global_position
		moor_yaw = global_rotation.y


func rest_time() -> float:
	return _rest


# ============================================================================================
# Physik
# ============================================================================================

func _physics_process(delta: float) -> void:
	_impact_cooldown = maxf(_impact_cooldown - delta, 0.0)
	if driver == null:
		throttle_in = 0.0
		brake_in = 0.0
		steer_in = 0.0
	if audio:
		audio.update_sound(throttle_in, absf(forward_speed), submerged, delta)
		audio.set_horn(horn_in)
	if model:
		model.set_lights(1.0 if headlights else 0.0)


func _process(delta: float) -> void:
	if model == null:
		return
	var target := 0.0
	if kind == "jetski":
		target = -steer_in * clampf(absf(forward_speed) / 10.0, 0.0, 1.0) * float(_ph["lean"])
	_lean = lerpf(_lean, target, 1.0 - exp(-5.0 * delta))
	model.lean = _lean
	model.steer_visual = lerpf(model.steer_visual, steer_in, 1.0 - exp(-8.0 * delta))
	model.update_parts(delta)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var dt := state.step
	var xf := state.transform
	var up := xf.basis.y
	var fwd := -xf.basis.z
	var fwd_h := Vector3(fwd.x, 0.0, fwd.z)
	if fwd_h.length_squared() < 1e-6:
		fwd_h = Vector3.FORWARD
	fwd_h = fwd_h.normalized()
	var side_h := Vector3(-fwd_h.z, 0.0, fwd_h.x)
	var vel := state.linear_velocity
	forward_speed = vel.dot(fwd_h)
	var lat_speed := vel.dot(side_h)
	var g := 9.81
	# 1) Auftrieb an jedem Rumpfpunkt
	var pts: Array = _ph["pts"]
	var n := pts.size()
	var k: float = mass * g / (n * float(_ph["draft"]))
	var max_d: float = _ph["max_depth"]
	var wet := 0
	for p in pts:
		var wp: Vector3 = xf * (p as Vector3)
		var wh := OceanWaves.height(wp.x, wp.z)
		var depth := wh - wp.y
		if depth <= 0.0:
			continue
		wet += 1
		var off := wp - xf.origin
		var pv := state.get_velocity_at_local_position(off)
		var f := minf(depth, max_d) * k - pv.y * mass / n * 2.6
		state.apply_force(Vector3(0.0, maxf(f, 0.0), 0.0), off)
	submerged = float(wet) / n
	# 2) Wasserwiderstand (längs schwach, quer stark wie ein Kiel), nur im Wasser
	if wet > 0:
		var cf: float = _ph["drag_f"]
		var cl: float = _ph["drag_l"]
		var f_long := -forward_speed * absf(forward_speed) * cf - forward_speed * cf * 2.0
		var f_lat := -lat_speed * cl - lat_speed * absf(lat_speed) * cl * 0.3
		state.apply_central_force((fwd_h * f_long + side_h * f_lat) * submerged)
		# vertikale Dämpfung (Wellenreiten ohne Hüpfen)
		state.apply_central_force(Vector3(0.0, -vel.y * mass * 0.8 * submerged, 0.0))
	# 3) Schub am Heck (Düse/Schraube muss im Wasser sein; an Land nur schwaches Schieben)
	var jet: Vector3 = xf * (_ph["jet"] as Vector3)
	var jet_in := OceanWaves.height(jet.x, jet.z) - jet.y > -0.15
	var thrust := 0.0
	if engine_on and driver != null:
		thrust = throttle_in * float(_ph["thrust"]) - brake_in * float(_ph["reverse"])
		if forward_speed > 0.5 and brake_in > 0.05:
			thrust = -brake_in * float(_ph["thrust"]) * 0.6     # bremsen durch Rückwärtsschub
		if full_stop:
			# beim Aussteigen: Fahrt in jeder Richtung aufheben
			thrust = -clampf(forward_speed / 3.0, -1.0, 1.0) * float(_ph["thrust"]) * 0.6
		if not jet_in:
			thrust *= 0.3 if wet == 0 else 0.6
	# Schub auf Höhe des Schwerpunkts ansetzen (sonst stellt sich der Jetski auf)
	var jet_at := xf * Vector3(0.0, (_ph["com"] as Vector3).y, (_ph["jet"] as Vector3).z)
	state.apply_force(fwd_h * thrust, jet_at - xf.origin)
	# Gleitfahrt: Bug hebt sich bei Tempo (Jetski)
	var lift: float = _ph["plane_lift"]
	if lift > 0.0 and wet > 0:
		var bow := xf * Vector3(0, 0, -1.2)
		state.apply_force(Vector3.UP * mass * g * lift * clampf(forward_speed / 15.0, 0.0, 1.0), bow - xf.origin)
	# 4) Lenken: Gierrate regeln (mit Fahrt wirksamer; Yacht hat Bugstrahlruder)
	var spd := absf(forward_speed)
	var eff := clampf(0.25 + spd / (7.0 if kind == "jetski" else 5.0), 0.25, 1.0)
	if not engine_on or driver == null:
		eff = 0.0
	var target_rate := steer_in * float(_ph["yaw_rate"]) * eff * (1.0 if forward_speed > -0.5 else -1.0)
	var yaw_rate := state.angular_velocity.dot(Vector3.UP)
	var yaw_torque := (target_rate - yaw_rate) * float(_ph["inertia"].y) * float(_ph["yaw_k"])
	if wet > 0 or kind == "yacht":
		state.apply_torque(Vector3.UP * yaw_torque)
	# 5) Aufrichten (arcade): Rumpf zur Wasseroberfläche ausrichten, Rollen/Nicken dämpfen
	var target_up := OceanWaves.normal(xf.origin.x, xf.origin.z)
	if kind == "jetski":
		target_up = target_up.rotated(fwd_h, _lean)
	var axis := up.cross(target_up)
	var av := state.angular_velocity
	var av_tilt := av - Vector3.UP * av.dot(Vector3.UP)
	# Nick- und Rollachse getrennt (unterschiedliche Trägheit)
	var pitch_axis := side_h
	var roll_axis := fwd_h
	var ix: float = _ph["inertia"].x
	var iz: float = _ph["inertia"].z
	var k_r := 30.0 if wet > 0 else 8.0
	var c_r := 9.0 if wet > 0 else 3.0
	var t_pitch := pitch_axis * (axis.dot(pitch_axis) * k_r - av_tilt.dot(pitch_axis) * c_r) * ix
	var t_roll := roll_axis * (axis.dot(roll_axis) * k_r - av_tilt.dot(roll_axis) * c_r) * iz
	state.apply_torque(t_pitch + t_roll)
	# 6) Ohne Fahrer: am Liegeplatz halten (Feder + Dämpfung, auch Ausrichtung)
	if driver == null and wet > 0:
		var to := moor_pos - xf.origin
		to.y = 0.0
		var pull := to * mass * 0.4 - Vector3(vel.x, 0.0, vel.z) * mass * 0.9
		state.apply_central_force(pull)
		var yaw := atan2(-fwd.x, -fwd.z)
		var dyaw := wrapf(moor_yaw - yaw, -PI, PI)
		state.apply_torque(Vector3.UP * (dyaw * 0.6 - yaw_rate * 1.2) * float(_ph["inertia"].y))
	if vel.length() < 0.3 and driver == null:
		_rest += dt
	else:
		_rest = 0.0
	rpm = 900.0 + absf(throttle_in - brake_in) * 4200.0 + spd * 60.0
	gear = 1 if forward_speed >= -0.3 else -1
	# Aufprall (Steg, Kaimauer, andere Boote)
	if _impact_cooldown <= 0.0:
		var strongest := 0.0
		for c in range(state.get_contact_count()):
			strongest = maxf(strongest, state.get_contact_impulse(c).length())
		if strongest > mass * 2.2:
			_impact_cooldown = 0.5
			impact.emit.call_deferred(strongest * 2600.0 / (mass * 2.2))
