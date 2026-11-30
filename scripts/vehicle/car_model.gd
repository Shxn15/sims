class_name CarModel
extends Node3D
## Prozedurales Cartoon-Auto (Kleinwagen). Ursprung = Boden in der Mitte, vorne = -Z, rechts = +X.
##
## Aufbau:
##  - "Body" (schwenkt bei Kurven/Bremsen leicht mit): Karosserie, Innenraum, Fahrertür, Lenkrad, Glas
##  - 4 Räder (federn ein/aus, drehen, vordere lenken)
##  - Für geparkte, entfernte Autos ein einziges zusammengefügtes Mesh (1 Draw-Call)
## Alle Meshes werden einmal erzeugt und von allen Autos geteilt; die Lackfarbe ist ein Instanz-Parameter.

const M := preload("res://scripts/city/mesh_builder.gd")
const WHEEL_R := 0.36
const WHEEL_W := 0.25
const WHEELS: Array[Vector3] = [Vector3(-0.79, 0.0, -1.22), Vector3(0.79, 0.0, -1.22), Vector3(-0.79, 0.0, 1.23), Vector3(0.79, 0.0, 1.23)]
const SEAT_HIP := Vector3(-0.38, 0.66, 0.24)        ## Hüftpunkt des Fahrers
const DOOR_HINGE := Vector3(-0.83, 0.30, -0.64)
const DOOR_LEN := 1.16
const DOOR_OPEN := -1.2                              ## Öffnungswinkel (rad), Hinterkante schwenkt nach außen
const STAND_POINT := Vector3(-1.5, 0.0, 0.42)        ## hier steht man zum Einsteigen
const WHEEL_CENTER := Vector3(-0.38, 1.0, -0.3)      ## Lenkrad-Mitte
const WHEEL_TILT := 0.42
const BODY_PIVOT := Vector3(0.0, 0.55, 0.0)

var paint := Color(0.9, 0.35, 0.3)
var body_root: Node3D          ## schwenkt
var body: Node3D               ## Inhalt (um den Drehpunkt verschoben)
var seat: Node3D               ## Befestigung für den Fahrer
var door: Node3D
var steering: Node3D
var wheel_nodes: Array[Node3D] = []
var wheel_spin_nodes: Array[Node3D] = []
var lod: MeshInstance3D
var dynamic_root: Node3D
var detailed := true
var head_lights: Array[SpotLight3D] = []

var door_angle := 0.0          ## 0 = zu, 1 = offen
var steer_visual := 0.0        ## rad, Vorderräder
var wheel_heights: Array[float] = [WHEEL_R, WHEEL_R, WHEEL_R, WHEEL_R]
var wheel_spin: Array[float] = [0.0, 0.0, 0.0, 0.0]

var _roll := 0.0
var _roll_v := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _geoms: Array[GeometryInstance3D] = []

static var _meshes := {}
static var _material: ShaderMaterial
static var _glass_material: ShaderMaterial


static func car_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/car.gdshader")
	return _material


static func glass_material() -> ShaderMaterial:
	if _glass_material == null:
		_glass_material = ShaderMaterial.new()
		_glass_material.shader = load("res://shaders/city_glass.gdshader")
		_glass_material.set_shader_parameter("tint", Color(0.55, 0.7, 0.82, 0.35))
	return _glass_material


func build(color: Color) -> void:
	paint = color
	_ensure_meshes()
	var mat := car_material()
	lod = MeshInstance3D.new()
	lod.name = "LOD"
	lod.mesh = _meshes["lod"]
	lod.material_override = mat
	add_child(lod)
	_geoms.append(lod)
	dynamic_root = Node3D.new()
	dynamic_root.name = "Detail"
	add_child(dynamic_root)
	body_root = Node3D.new()
	body_root.name = "Body"
	body_root.position = BODY_PIVOT
	dynamic_root.add_child(body_root)
	body = Node3D.new()
	body.position = -BODY_PIVOT
	body_root.add_child(body)
	_part(body, "body", mat)
	_part(body, "interior", mat).visibility_range_end = 45.0
	var gl := _part(body, "glass", glass_material())
	gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	door = Node3D.new()
	door.name = "Door"
	door.position = DOOR_HINGE
	body.add_child(door)
	_part(door, "door", mat)
	var dg := _part(door, "door_glass", glass_material())
	dg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steering = Node3D.new()
	steering.name = "Steering"
	steering.position = WHEEL_CENTER
	steering.rotation.x = WHEEL_TILT
	body.add_child(steering)
	_part(steering, "steering", mat)
	seat = Node3D.new()
	seat.name = "Seat"
	seat.position = SEAT_HIP
	body.add_child(seat)
	for i in range(4):
		var pivot := Node3D.new()
		pivot.name = "Wheel%d" % i
		pivot.position = WHEELS[i] + Vector3(0, WHEEL_R, 0)
		dynamic_root.add_child(pivot)
		var spin := Node3D.new()
		pivot.add_child(spin)
		var w := _part(spin, "wheel", mat)
		if WHEELS[i].x > 0.0:
			w.rotation.y = PI
		wheel_nodes.append(pivot)
		wheel_spin_nodes.append(spin)
	set_detailed(false)


func _part(parent: Node3D, key: String, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[key]
	mi.material_override = mat
	parent.add_child(mi)
	_geoms.append(mi)
	mi.set_instance_shader_parameter("paint", paint)
	return mi


func set_detailed(on: bool) -> void:
	detailed = on
	dynamic_root.visible = on
	lod.visible = not on
	lod.set_instance_shader_parameter("paint", paint)


func set_lights(head: float, brake: float, reverse: float) -> void:
	for g in _geoms:
		g.set_instance_shader_parameter("head_light", head)
		g.set_instance_shader_parameter("brake_light", brake)
		g.set_instance_shader_parameter("reverse_light", reverse)
	if head > 0.5 and head_lights.is_empty():
		for sx: float in [-0.56, 0.56]:
			var l := SpotLight3D.new()
			l.light_color = Color(1.0, 0.95, 0.82)
			l.light_energy = 6.0
			l.spot_range = 32.0
			l.spot_angle = 28.0
			l.spot_attenuation = 0.8
			l.shadow_enabled = false
			l.position = Vector3(sx, 0.72, -1.98) - BODY_PIVOT
			l.rotation.x = -0.08
			body.add_child(l)
			head_lights.append(l)
	for l in head_lights:
		l.visible = head > 0.5


## Visuelles Nachschwingen der Karosserie (lateral/longitudinal in m/s²).
func update_sway(lat_accel: float, long_accel: float, steer_in: float, delta: float) -> void:
	var roll_target := clampf(-lat_accel * 0.011 + steer_in * 0.012, -0.1, 0.1)
	var pitch_target := clampf(long_accel * 0.0075, -0.06, 0.06)
	_roll_v += ((roll_target - _roll) * 70.0 - _roll_v * 9.0) * delta
	_roll += _roll_v * delta
	_pitch_v += ((pitch_target - _pitch) * 60.0 - _pitch_v * 8.5) * delta
	_pitch += _pitch_v * delta
	body_root.rotation = Vector3(_pitch, 0.0, _roll)


func update_parts(delta: float) -> void:
	if not detailed:
		return
	for i in range(4):
		var pivot := wheel_nodes[i]
		pivot.position.y = wheel_heights[i]
		pivot.rotation.y = steer_visual if i < 2 else 0.0
		wheel_spin_nodes[i].rotation.x = wheel_spin[i]
	door.rotation.y = DOOR_OPEN * smoothstep(0.0, 1.0, door_angle)
	steering.rotation = Vector3(WHEEL_TILT, 0.0, 0.0)
	steering.rotate_object_local(Vector3.BACK, steer_visual * 7.0)


## Griffpunkte der Hände am Lenkrad (Weltkoordinaten).
func steering_grips() -> Array[Vector3]:
	var xf := steering.global_transform
	return [xf * Vector3(-0.17, 0.02, 0.02), xf * Vector3(0.17, 0.02, 0.02)]


func door_handle() -> Vector3:
	return door.global_transform * Vector3(0.0, 0.5, DOOR_LEN - 0.18) + door.global_transform.basis.x * -0.06


# ============================================================================================
# Meshes (einmalig)
# ============================================================================================

static func _seg_box(mb: MeshBuilder, a: Vector3, b: Vector3, tx: float, tz: float, col: Color, mat: int) -> void:
	var y := (b - a)
	var length := y.length()
	y /= length
	var x := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	mb.add_box(Transform3D(Basis(x, y, z), (a + b) * 0.5), Vector3(tx, length, tz), col, mat)


static func _quad(mb: MeshBuilder, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, mat: int) -> void:
	mb.add_quad(a, b, c, d, col, mat)


static func _ensure_meshes() -> void:
	if not _meshes.is_empty():
		return
	var white := Color(1, 1, 1)
	var paint_c := Color(1, 1, 1)          # mat 1 = Lack (Farbe kommt aus dem Instanz-Parameter)
	var dark := Color(0.13, 0.14, 0.16)
	var trim := Color(0.2, 0.21, 0.24)
	var inner := Color(0.26, 0.24, 0.25)
	var seat_col := Color(0.42, 0.33, 0.3)

	# --- Karosserie ---
	var body := MeshBuilder.new()
	var B := func(center: Vector3, size: Vector3, r: float, col: Color, mat: int) -> void:
		body.add_rounded_box(Transform3D(Basis(), center), size, r, col, mat)
	B.call(Vector3(0, 0.61, -1.29), Vector3(1.74, 0.62, 1.32), 0.2, paint_c, 1)        # Vorderwagen
	B.call(Vector3(0, 0.62, 1.52), Vector3(1.74, 0.64, 0.86), 0.2, paint_c, 1)         # Heck
	body.add_box(Transform3D(Basis(), Vector3(0, 0.26, 0.23)), Vector3(1.62, 0.08, 1.76), inner, 6)       # Boden
	body.add_box(Transform3D(Basis(), Vector3(0.82, 0.61, 0.23)), Vector3(0.1, 0.62, 1.76), paint_c, 1)   # rechte Seite
	body.add_box(Transform3D(Basis(), Vector3(-0.82, 0.61, 0.82)), Vector3(0.1, 0.62, 0.6), paint_c, 1)   # links hinter der Tür
	body.add_box(Transform3D(Basis(), Vector3(-0.82, 0.27, -0.07)), Vector3(0.12, 0.08, 1.2), trim, 8)    # Schweller
	for z: float in [-1.22, 1.23]:
		B.call(Vector3(0, 0.75, z), Vector3(1.84, 0.33, 1.0), 0.07, paint_c, 1)       # Kotflügel (leicht ausgestellt)
	B.call(Vector3(0, 0.4, -1.93), Vector3(1.8, 0.22, 0.26), 0.09, trim, 8)            # Stoßstangen
	B.call(Vector3(0, 0.4, 1.93), Vector3(1.8, 0.22, 0.26), 0.09, trim, 8)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.66, -1.955)), Vector3(0.82, 0.2, 0.04), dark, 8)       # Kühlergrill
	for sx: float in [-0.56, 0.56]:
		B.call(Vector3(sx, 0.72, -1.93), Vector3(0.36, 0.2, 0.1), 0.06, white, 3)        # Scheinwerfer
		B.call(Vector3(sx * 1.05, 0.78, 1.945), Vector3(0.3, 0.17, 0.08), 0.05, white, 4)   # Rücklichter
	body.add_box(Transform3D(Basis(), Vector3(-0.3, 0.6, 1.985)), Vector3(0.18, 0.08, 0.02), white, 9)    # Rückfahrlicht
	body.add_box(Transform3D(Basis(), Vector3(0, 0.44, -2.07)), Vector3(0.5, 0.12, 0.02), Color(0.95, 0.95, 0.93), 0)  # Nummernschilder
	body.add_box(Transform3D(Basis(), Vector3(0, 0.5, 2.07)), Vector3(0.5, 0.12, 0.02), Color(0.95, 0.95, 0.93), 0)
	body.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.5, 0.33, 1.9)), 0.045, 0.045, 0.18, 8, Color(0.8, 0.8, 0.8), 2)
	# Dach + Säulen
	B.call(Vector3(0, 1.62, 0.3), Vector3(1.5, 0.1, 1.42), 0.05, paint_c, 1)
	for sx: float in [-1.0, 1.0]:
		_seg_box(body, Vector3(sx * 0.74, 0.92, -0.66), Vector3(sx * 0.7, 1.6, -0.36), 0.08, 0.1, paint_c, 1)   # A
		_seg_box(body, Vector3(sx * 0.77, 0.92, 0.55), Vector3(sx * 0.72, 1.6, 0.55), 0.08, 0.12, paint_c, 1)   # B
		_seg_box(body, Vector3(sx * 0.76, 0.94, 1.12), Vector3(sx * 0.71, 1.6, 0.98), 0.08, 0.14, paint_c, 1)   # C
		B.call(Vector3(sx * 0.98, 1.0, -0.58), Vector3(0.1, 0.13, 0.2), 0.04, paint_c, 1)   # Spiegel
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.82, 0.93, 0.23)), Vector3(0.12, 0.04, 1.75 if sx > 0.0 else 0.0), trim, 8)
	# Türgriff rechts (statisch) und Zierleisten
	body.add_box(Transform3D(Basis(), Vector3(0.88, 0.78, 0.25)), Vector3(0.03, 0.035, 0.16), Color(0.8, 0.8, 0.8), 2)
	body.add_box(Transform3D(Basis(), Vector3(0.875, 0.61, 0.23)), Vector3(0.01, 0.01, 1.7), dark, 8)
	_meshes["body"] = body.commit()

	# --- Innenraum ---
	var inr := MeshBuilder.new()
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 0.84, -0.52)), Vector3(1.52, 0.24, 0.34), 0.06, dark, 8)    # Armaturenbrett
	inr.add_box(Transform3D(Basis(), Vector3(0.0, 0.72, -0.4)), Vector3(0.24, 0.3, 0.3), trim, 8)                   # Mittelkonsole
	for sx: float in [-0.38, 0.38]:
		inr.add_rounded_box(Transform3D(Basis(), Vector3(sx, 0.52, 0.22)), Vector3(0.5, 0.14, 0.52), 0.05, seat_col, 6)
		inr.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(sx, 0.86, 0.5)), Vector3(0.5, 0.62, 0.13), 0.05, seat_col, 6)
		inr.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.2), Vector3(sx, 1.25, 0.58)), Vector3(0.28, 0.17, 0.1), 0.04, seat_col, 6)
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 0.55, 0.95)), Vector3(1.4, 0.14, 0.42), 0.05, seat_col, 6)  # Rückbank
	inr.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.15), Vector3(0, 0.88, 1.13)), Vector3(1.4, 0.6, 0.12), 0.05, seat_col, 6)
	_meshes["interior"] = inr.commit()

	# --- feste Scheiben ---
	var gl := MeshBuilder.new()
	_quad(gl, Vector3(-0.72, 0.93, -0.66), Vector3(-0.68, 1.58, -0.37), Vector3(0.68, 1.58, -0.37), Vector3(0.72, 0.93, -0.66), white, 0)  # Frontscheibe
	_quad(gl, Vector3(0.72, 0.95, 1.11), Vector3(0.69, 1.58, 0.98), Vector3(-0.69, 1.58, 0.98), Vector3(-0.72, 0.95, 1.11), white, 0)     # Heckscheibe
	_quad(gl, Vector3(0.81, 0.93, -0.62), Vector3(0.81, 0.93, 0.5), Vector3(0.77, 1.57, 0.5), Vector3(0.77, 1.57, -0.36), white, 0)       # rechts vorne
	_quad(gl, Vector3(0.81, 0.93, 0.6), Vector3(0.81, 0.95, 1.08), Vector3(0.77, 1.57, 0.96), Vector3(0.77, 1.57, 0.6), white, 0)         # rechts hinten
	_quad(gl, Vector3(-0.81, 0.93, 0.6), Vector3(-0.81, 0.95, 1.08), Vector3(-0.77, 1.57, 0.96), Vector3(-0.77, 1.57, 0.6), white, 0)     # links hinten
	_meshes["glass"] = gl.commit()

	# --- Fahrertür (Ursprung = Scharnier, Tür reicht entlang +Z) ---
	var dr := MeshBuilder.new()
	dr.add_rounded_box(Transform3D(Basis(), Vector3(0.0, 0.31, DOOR_LEN * 0.5)), Vector3(0.09, 0.62, DOOR_LEN), 0.04, paint_c, 1)
	dr.add_box(Transform3D(Basis(), Vector3(0.0, 0.63, DOOR_LEN * 0.5)), Vector3(0.12, 0.04, DOOR_LEN), trim, 8)
	_seg_box(dr, Vector3(0.0, 0.62, 0.02), Vector3(0.05, 1.28, 0.3), 0.06, 0.07, paint_c, 1)
	_seg_box(dr, Vector3(0.05, 1.28, 0.3), Vector3(0.05, 1.28, DOOR_LEN - 0.03), 0.06, 0.07, paint_c, 1)
	_seg_box(dr, Vector3(0.0, 0.62, DOOR_LEN - 0.03), Vector3(0.05, 1.28, DOOR_LEN - 0.03), 0.06, 0.07, paint_c, 1)
	dr.add_box(Transform3D(Basis(), Vector3(-0.055, 0.48, DOOR_LEN - 0.2)), Vector3(0.03, 0.035, 0.16), Color(0.8, 0.8, 0.8), 2)
	dr.add_box(Transform3D(Basis(), Vector3(0.05, 0.4, DOOR_LEN * 0.5)), Vector3(0.02, 0.3, DOOR_LEN - 0.2), inner, 6)
	_meshes["door"] = dr.commit()
	var dg := MeshBuilder.new()
	_quad(dg, Vector3(0.02, 0.63, 0.05), Vector3(0.05, 1.26, 0.32), Vector3(0.05, 1.26, DOOR_LEN - 0.06), Vector3(0.02, 0.63, DOOR_LEN - 0.06), white, 0)
	_meshes["door_glass"] = dg.commit()

	# --- Lenkrad (Ursprung Mitte, Ring in XY-Ebene) ---
	var sw := MeshBuilder.new()
	sw.add_arrays(MeshFactory.torus_arc(0.18, 0.025, TAU, 20, 6).surface_get_arrays(0), Transform3D(), dark, 8)
	sw.add_box(Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(0.34, 0.035, 0.03), dark, 8)
	sw.add_box(Transform3D(Basis(), Vector3(0, -0.08, 0)), Vector3(0.035, 0.16, 0.03), dark, 8)
	sw.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.0)), 0.06, 0.06, 0.05, 10, Color(0.95, 0.8, 0.3), 2)
	sw.add_cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 0.0)), 0.03, 0.03, 0.25, 6, dark, 8)
	_meshes["steering"] = sw.commit()

	# --- Rad (Achse = X, Mitte im Ursprung) ---
	var wh := MeshBuilder.new()
	var to_x := Basis(Vector3.BACK, PI * 0.5)
	wh.add_arrays(MeshFactory.cylinder(WHEEL_R, WHEEL_R, WHEEL_W, 22, 0.07).surface_get_arrays(0), Transform3D(to_x, Vector3(WHEEL_W * 0.5, 0, 0)), Color(0.12, 0.12, 0.13), 5)
	wh.add_cylinder(Transform3D(to_x, Vector3(WHEEL_W * 0.5 + 0.012, 0, 0)), 0.23, 0.23, WHEEL_W + 0.024, 18, Color(0.92, 0.92, 0.94), 2, 0.0, true, true)
	for k in range(5):
		var a := TAU * k / 5.0
		var rb := Basis(Vector3.RIGHT, a)
		for sx: float in [-1.0, 1.0]:
			wh.add_box(Transform3D(rb, Vector3(sx * (WHEEL_W * 0.5 + 0.02), 0, 0) + rb * Vector3(0, 0.12, 0)), Vector3(0.03, 0.17, 0.05), Color(0.6, 0.62, 0.66), 2)
	wh.add_cylinder(Transform3D(to_x, Vector3(WHEEL_W * 0.5 + 0.04, 0, 0)), 0.06, 0.05, WHEEL_W + 0.08, 10, Color(0.85, 0.2, 0.2), 0)
	_meshes["wheel"] = wh.commit()

	# --- LOD: stark vereinfachtes Mesh für geparkte/entfernte Autos (ca. 500 Dreiecke) ---
	var lod := MeshBuilder.new()
	var P := 1
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.61, -1.29)), Vector3(1.74, 0.62, 1.32), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.62, 1.52)), Vector3(1.74, 0.64, 0.86), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.61, 0.23)), Vector3(1.74, 0.62, 1.78), paint_c, P)
	for z: float in [-1.22, 1.23]:
		lod.add_box(Transform3D(Basis(), Vector3(0, 0.75, z)), Vector3(1.84, 0.33, 1.0), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.62, 0.3)), Vector3(1.5, 0.1, 1.42), paint_c, P)
	# Kabine als dunkle "Glas"-Hülle mit Säulen
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.25, 0.25)), Vector3(1.5, 0.66, 1.62), white, 7)
	for sx: float in [-0.74, 0.74]:
		lod.add_box(Transform3D(Basis(), Vector3(sx, 1.25, 0.55)), Vector3(0.06, 0.66, 0.12), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.4, -1.93)), Vector3(1.8, 0.22, 0.26), trim, 8)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.4, 1.93)), Vector3(1.8, 0.22, 0.26), trim, 8)
	for sx: float in [-0.56, 0.56]:
		lod.add_box(Transform3D(Basis(), Vector3(sx, 0.72, -1.94)), Vector3(0.34, 0.18, 0.06), white, 3)
		lod.add_box(Transform3D(Basis(), Vector3(sx * 1.05, 0.78, 1.95)), Vector3(0.3, 0.16, 0.06), white, 4)
	for i in range(4):
		var wp := WHEELS[i] + Vector3(0, WHEEL_R, 0)
		lod.add_cylinder(Transform3D(to_x, wp + Vector3(WHEEL_W * 0.5, 0, 0)), WHEEL_R, WHEEL_R, WHEEL_W, 10, Color(0.12, 0.12, 0.13), 5, 0.0, true, true)
	_meshes["lod"] = lod.commit()


## Kopiert die Glas-Geometrie als undurchsichtige, dunkle Fläche (Material 7) in einen Builder.
static func _retint_glass(target: MeshBuilder, src: MeshBuilder, xf: Transform3D) -> void:
	var base := target.verts.size()
	var nb := xf.basis
	for i in range(src.verts.size()):
		target.add_vertex(xf * src.verts[i], (nb * src.normals[i]).normalized(), Color(1, 1, 1), src.uvs[i], Vector2(7, 0))
	for i in range(src.indices.size()):
		target.indices.append(base + src.indices[i])
	# Rückseiten ergänzen (Glas ist sonst nur von einer Seite sichtbar)
	var base2 := target.verts.size()
	for i in range(src.verts.size()):
		target.add_vertex(xf * src.verts[i], -(nb * src.normals[i]).normalized(), Color(1, 1, 1), src.uvs[i], Vector2(7, 0))
	for i in range(0, src.indices.size(), 3):
		target.indices.append_array([base2 + src.indices[i], base2 + src.indices[i + 2], base2 + src.indices[i + 1]])
