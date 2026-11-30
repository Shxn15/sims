class_name CarModel
extends Node3D
## Prozedurale Cartoon-Autos in vier Varianten: Kleinwagen ("compact"), Sportwagen ("sports"),
## Pickup-Truck ("pickup") und Familienvan ("family"). Ursprung = Boden in der Mitte, vorne = -Z, rechts = +X.
##
## Aufbau:
##  - "Body" (schwenkt bei Kurven/Bremsen leicht mit): Karosserie, Innenraum, Türen, Lenkrad, Glas, Sitze
##  - 4 Räder (federn ein/aus, drehen, vordere lenken)
##  - Für geparkte, entfernte Autos ein einziges zusammengefügtes Mesh (1 Draw-Call)
## Alle Meshes werden je Typ einmal erzeugt und von allen Autos geteilt; die Lackfarbe ist ein Instanz-Parameter.

const M := preload("res://scripts/city/mesh_builder.gd")
const DOOR_OPEN := 1.2                               ## Öffnungswinkel (rad), Hinterkante schwenkt nach außen

## Geometrie-Daten je Autotyp (Sitze: Hüftpunkt, Tür; Türen: Scharnier, Länge, Seite)
const SPECS := {
	"compact": {
		"name": "Kleinwagen", "wheel_r": 0.36, "wheel_w": 0.25, "half_w": 0.87, "half_l": 2.07, "pivot": Vector3(0, 0.55, 0),
		"wheels": [Vector3(-0.79, 0.0, -1.22), Vector3(0.79, 0.0, -1.22), Vector3(-0.79, 0.0, 1.23), Vector3(0.79, 0.0, 1.23)],
		"doors": [[Vector3(-0.83, 0.30, -0.64), 1.16], [Vector3(0.83, 0.30, -0.64), 1.16]],
		"seats": [[Vector3(-0.38, 0.66, 0.24), 0], [Vector3(0.38, 0.66, 0.24), 1], [Vector3(-0.36, 0.69, 0.98), 0], [Vector3(0.36, 0.69, 0.98), 1]],
		"steer": Vector3(-0.38, 1.0, -0.3), "steer_tilt": 0.42, "lights_z": -1.98, "lights_y": 0.72, "lights_x": 0.56,
		"col": [[Vector3(0, 0.68, 0), Vector3(1.74, 0.62, 3.9)], [Vector3(0, 1.3, 0.28), Vector3(1.46, 0.66, 1.62)]],
		"max_kmh": 180.0,
	},
	"sports": {
		"name": "Sportwagen", "wheel_r": 0.37, "wheel_w": 0.31, "half_w": 0.99, "half_l": 2.27, "pivot": Vector3(0, 0.5, 0),
		"wheels": [Vector3(-0.85, 0.0, -1.38), Vector3(0.85, 0.0, -1.38), Vector3(-0.87, 0.0, 1.34), Vector3(0.87, 0.0, 1.34)],
		"doors": [[Vector3(-0.97, 0.3, -0.62), 1.28], [Vector3(0.97, 0.3, -0.62), 1.28]],
		"seats": [[Vector3(-0.4, 0.47, 0.34), 0], [Vector3(0.4, 0.47, 0.34), 1]],
		"steer": Vector3(-0.4, 0.82, -0.24), "steer_tilt": 0.55, "lights_z": -2.2, "lights_y": 0.62, "lights_x": 0.62,
		"col": [[Vector3(0, 0.55, 0), Vector3(1.94, 0.55, 4.45)], [Vector3(0, 1.0, 0.35), Vector3(1.42, 0.45, 1.6)]],
		"max_kmh": 280.0,
	},
	"pickup": {
		"name": "Pickup-Truck", "wheel_r": 0.47, "wheel_w": 0.33, "half_w": 1.02, "half_l": 2.85, "pivot": Vector3(0, 0.95, 0),
		"wheels": [Vector3(-0.88, 0.0, -1.7), Vector3(0.88, 0.0, -1.7), Vector3(-0.88, 0.0, 1.72), Vector3(0.88, 0.0, 1.72)],
		"doors": [[Vector3(-1.0, 0.62, -1.12), 1.04], [Vector3(1.0, 0.62, -1.12), 1.04], [Vector3(-1.0, 0.62, -0.06), 0.98], [Vector3(1.0, 0.62, -0.06), 0.98]],
		"seats": [[Vector3(-0.45, 1.14, -0.42), 0], [Vector3(0.45, 1.14, -0.42), 1], [Vector3(-0.45, 1.16, 0.5), 2], [Vector3(0.45, 1.16, 0.5), 3]],
		"steer": Vector3(-0.45, 1.5, -0.96), "steer_tilt": 0.55, "lights_z": -2.84, "lights_y": 1.22, "lights_x": 0.68,
		"col": [[Vector3(0, 1.0, 0), Vector3(2.0, 0.9, 5.6)], [Vector3(0, 1.72, -0.12), Vector3(1.82, 0.55, 2.05)]],
		"max_kmh": 190.0,
	},
	"family": {
		"name": "Familienvan", "wheel_r": 0.39, "wheel_w": 0.27, "half_w": 0.96, "half_l": 2.47, "pivot": Vector3(0, 0.75, 0),
		"wheels": [Vector3(-0.85, 0.0, -1.48), Vector3(0.85, 0.0, -1.48), Vector3(-0.85, 0.0, 1.5), Vector3(0.85, 0.0, 1.5)],
		"doors": [[Vector3(-0.95, 0.42, -1.38), 1.08], [Vector3(0.95, 0.42, -1.38), 1.08], [Vector3(-0.95, 0.42, -0.24), 1.12], [Vector3(0.95, 0.42, -0.24), 1.12]],
		"seats": [[Vector3(-0.43, 0.84, -0.52), 0], [Vector3(0.43, 0.84, -0.52), 1], [Vector3(-0.5, 0.86, 0.62), 2], [Vector3(0.5, 0.86, 0.62), 3], [Vector3(0.0, 0.86, 0.62), 3]],
		"steer": Vector3(-0.43, 1.22, -1.05), "steer_tilt": 0.62, "lights_z": -2.44, "lights_y": 0.86, "lights_x": 0.62,
		"col": [[Vector3(0, 0.78, 0), Vector3(1.9, 0.75, 4.9)], [Vector3(0, 1.5, 0.35), Vector3(1.8, 0.8, 3.5)]],
		"max_kmh": 190.0,
	},
}

var kind := "compact"
var spec: Dictionary = SPECS["compact"]
var paint := Color(0.9, 0.35, 0.3)
var body_root: Node3D          ## schwenkt
var body: Node3D               ## Inhalt (um den Drehpunkt verschoben)
var seat: Node3D               ## Fahrersitz (Kompatibilität)
var seat_nodes: Array[Node3D] = []
var doors: Array[Node3D] = []
var door_angles: Array[float] = []
var steering: Node3D
var wheel_nodes: Array[Node3D] = []
var wheel_spin_nodes: Array[Node3D] = []
var lod: MeshInstance3D
var dynamic_root: Node3D
var detailed := true
var head_lights: Array[SpotLight3D] = []
var wheel_r := 0.36
var wheels: Array[Vector3] = []

## Öffnung der Fahrertür (0 = zu, 1 = offen) – Kurzform für door_angles[0]
var door_angle: float:
	get:
		return door_angles[0] if not door_angles.is_empty() else 0.0
	set(v):
		if not door_angles.is_empty():
			door_angles[0] = v
var steer_visual := 0.0        ## rad, Vorderräder
var wheel_heights: Array[float] = [0.36, 0.36, 0.36, 0.36]
var wheel_spin: Array[float] = [0.0, 0.0, 0.0, 0.0]

var _roll := 0.0
var _roll_v := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _geoms: Array[GeometryInstance3D] = []

static var _meshes := {}       ## Typ -> {Name -> Mesh}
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


static func type_name(k: String) -> String:
	return SPECS.get(k, SPECS["compact"])["name"]


func build(color: Color, car_kind := "compact") -> void:
	kind = car_kind if SPECS.has(car_kind) else "compact"
	spec = SPECS[kind]
	paint = color
	wheel_r = spec["wheel_r"]
	wheels.clear()
	for w in spec["wheels"]:
		wheels.append(w)
	wheel_heights = [wheel_r, wheel_r, wheel_r, wheel_r]
	var meshes := _ensure_meshes(kind)
	var mat := car_material()
	lod = MeshInstance3D.new()
	lod.name = "LOD"
	lod.mesh = meshes["lod"]
	lod.material_override = mat
	add_child(lod)
	_geoms.append(lod)
	dynamic_root = Node3D.new()
	dynamic_root.name = "Detail"
	add_child(dynamic_root)
	var pivot: Vector3 = spec["pivot"]
	body_root = Node3D.new()
	body_root.name = "Body"
	body_root.position = pivot
	dynamic_root.add_child(body_root)
	body = Node3D.new()
	body.position = -pivot
	body_root.add_child(body)
	_part(body, meshes["body"], mat)
	_part(body, meshes["interior"], mat).visibility_range_end = 45.0
	var gl := _part(body, meshes["glass"], glass_material())
	gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var di := 0
	for d in spec["doors"]:
		var hinge: Vector3 = d[0]
		var door := Node3D.new()
		door.name = "Door%d" % di
		door.position = hinge
		body.add_child(door)
		var side := "r" if hinge.x > 0.0 else "l"
		_part(door, meshes["door_%d_%s" % [di, side]], mat)
		var dg := _part(door, meshes["door_glass_%d_%s" % [di, side]], glass_material())
		dg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		doors.append(door)
		door_angles.append(0.0)
		di += 1
	steering = Node3D.new()
	steering.name = "Steering"
	steering.position = spec["steer"]
	steering.rotation.x = spec["steer_tilt"]
	body.add_child(steering)
	_part(steering, meshes["steering"], mat)
	var si := 0
	for st in spec["seats"]:
		var sn := Node3D.new()
		sn.name = "Seat%d" % si
		sn.position = st[0]
		body.add_child(sn)
		seat_nodes.append(sn)
		si += 1
	seat = seat_nodes[0]
	for i in range(4):
		var pv := Node3D.new()
		pv.name = "Wheel%d" % i
		pv.position = wheels[i] + Vector3(0, wheel_r, 0)
		dynamic_root.add_child(pv)
		var spin := Node3D.new()
		pv.add_child(spin)
		var w := _part(spin, meshes["wheel"], mat)
		if wheels[i].x > 0.0:
			w.rotation.y = PI
		wheel_nodes.append(pv)
		wheel_spin_nodes.append(spin)
	set_detailed(false)


func _part(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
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


## Lackfarbe nachträglich ändern (z. B. Standardauto).
func set_paint(c: Color) -> void:
	paint = c
	for g in _geoms:
		g.set_instance_shader_parameter("paint", c)


func set_lights(head: float, brake: float, reverse: float) -> void:
	for g in _geoms:
		g.set_instance_shader_parameter("head_light", head)
		g.set_instance_shader_parameter("brake_light", brake)
		g.set_instance_shader_parameter("reverse_light", reverse)
	if head > 0.5 and head_lights.is_empty():
		var lx: float = spec["lights_x"]
		for sx: float in [-lx, lx]:
			var l := SpotLight3D.new()
			l.light_color = Color(1.0, 0.95, 0.82)
			l.light_energy = 6.0
			l.spot_range = 32.0
			l.spot_angle = 28.0
			l.spot_attenuation = 0.8
			l.shadow_enabled = false
			l.position = Vector3(sx, float(spec["lights_y"]), float(spec["lights_z"])) - (spec["pivot"] as Vector3)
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
		var pv := wheel_nodes[i]
		pv.position.y = wheel_heights[i]
		pv.rotation.y = steer_visual if i < 2 else 0.0
		wheel_spin_nodes[i].rotation.x = wheel_spin[i]
	for i in range(doors.size()):
		var side := -1.0 if doors[i].position.x < 0.0 else 1.0
		doors[i].rotation.y = -side * DOOR_OPEN * smoothstep(0.0, 1.0, door_angles[i])
	var tilt: float = spec["steer_tilt"]
	steering.rotation = Vector3(tilt, 0.0, 0.0)
	steering.rotate_object_local(Vector3.BACK, steer_visual * 7.0)


## Griffpunkte der Hände am Lenkrad (Weltkoordinaten).
func steering_grips() -> Array[Vector3]:
	var xf := steering.global_transform
	return [xf * Vector3(-0.17, 0.02, 0.02), xf * Vector3(0.17, 0.02, 0.02)]


func door_handle(door_i := 0) -> Vector3:
	var d := doors[clampi(door_i, 0, doors.size() - 1)]
	var length: float = spec["doors"][clampi(door_i, 0, doors.size() - 1)][1]
	var side := -1.0 if d.position.x < 0.0 else 1.0
	return d.global_transform * Vector3(side * 0.06, 0.5, length - 0.18)


# ============================================================================================
# Meshes (je Typ einmalig)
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


## Glasfläche von beiden Seiten sichtbar
static func _glass2(mb: MeshBuilder, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	mb.add_quad(a, b, c, d, Color(1, 1, 1), 0)
	mb.add_quad(a, d, c, b, Color(1, 1, 1), 0)


static func _rb(mb: MeshBuilder, center: Vector3, size: Vector3, r: float, col: Color, mat: int, rot := Basis()) -> void:
	mb.add_rounded_box(Transform3D(rot, center), size, r, col, mat)


## Spiegelt einen Builder an der YZ-Ebene (x -> -x) mit korrigierter Wicklung.
static func _mirror(src: MeshBuilder) -> MeshBuilder:
	var out := MeshBuilder.new()
	for i in range(src.verts.size()):
		var v := src.verts[i]
		var n := src.normals[i]
		out.add_vertex(Vector3(-v.x, v.y, v.z), Vector3(-n.x, n.y, n.z), src.colors[i], src.uvs[i], src.uv2s[i])
	for i in range(0, src.indices.size(), 3):
		out.indices.append_array([src.indices[i], src.indices[i + 2], src.indices[i + 1]])
	return out


static func _wheel_mesh(r: float, w: float, rim_col: Color) -> ArrayMesh:
	var wh := MeshBuilder.new()
	var to_x := Basis(Vector3.BACK, PI * 0.5)
	wh.add_arrays(MeshFactory.cylinder(r, r, w, 22, 0.07).surface_get_arrays(0), Transform3D(to_x, Vector3(w * 0.5, 0, 0)), Color(0.12, 0.12, 0.13), 5)
	var rim := r * 0.64
	wh.add_cylinder(Transform3D(to_x, Vector3(w * 0.5 + 0.012, 0, 0)), rim, rim, w + 0.024, 18, rim_col, 2, 0.0, true, true)
	for k in range(5):
		var a := TAU * k / 5.0
		var rb := Basis(Vector3.RIGHT, a)
		for sx: float in [-1.0, 1.0]:
			wh.add_box(Transform3D(rb, Vector3(sx * (w * 0.5 + 0.02), 0, 0) + rb * Vector3(0, rim * 0.52, 0)), Vector3(0.03, rim * 0.74, 0.05), rim_col.darkened(0.35), 2)
	wh.add_cylinder(Transform3D(to_x, Vector3(w * 0.5 + 0.04, 0, 0)), 0.06, 0.05, w + 0.08, 10, Color(0.85, 0.2, 0.2), 0)
	return wh.commit()


static func _steering_mesh() -> ArrayMesh:
	var dark := Color(0.13, 0.14, 0.16)
	var sw := MeshBuilder.new()
	sw.add_arrays(MeshFactory.torus_arc(0.18, 0.025, TAU, 20, 6).surface_get_arrays(0), Transform3D(), dark, 8)
	sw.add_box(Transform3D(Basis(), Vector3(0, 0, 0)), Vector3(0.34, 0.035, 0.03), dark, 8)
	sw.add_box(Transform3D(Basis(), Vector3(0, -0.08, 0)), Vector3(0.035, 0.16, 0.03), dark, 8)
	sw.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.0)), 0.06, 0.06, 0.05, 10, Color(0.95, 0.8, 0.3), 2)
	sw.add_cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 0.0)), 0.03, 0.03, 0.25, 6, dark, 8)
	return sw.commit()


## Tür (linke Seite): Ursprung = Scharnier unten vorne, Tür reicht entlang +Z.
## y_belt/y_top relativ zum Scharnier, front_lean = Versatz der Fensteroberkante nach hinten (A-Säule).
static func _door(length: float, y_belt: float, y_top: float, front_lean: float, rear_lean: float) -> Array:
	var paint_c := Color(1, 1, 1)
	var trim := Color(0.2, 0.21, 0.24)
	var inner := Color(0.26, 0.24, 0.25)
	var dr := MeshBuilder.new()
	dr.add_rounded_box(Transform3D(Basis(), Vector3(0.0, y_belt * 0.5, length * 0.5)), Vector3(0.09, y_belt, length), 0.04, paint_c, 1)
	dr.add_box(Transform3D(Basis(), Vector3(0.0, y_belt + 0.01, length * 0.5)), Vector3(0.12, 0.04, length), trim, 8)
	var f0 := Vector3(0.0, y_belt, 0.02)
	var f1 := Vector3(0.05, y_top, 0.02 + front_lean)
	var r1 := Vector3(0.05, y_top, length - 0.03 - rear_lean)
	var r0 := Vector3(0.0, y_belt, length - 0.03)
	_seg_box(dr, f0, f1, 0.06, 0.07, paint_c, 1)
	_seg_box(dr, f1, r1, 0.06, 0.07, paint_c, 1)
	_seg_box(dr, r0, r1, 0.06, 0.07, paint_c, 1)
	dr.add_box(Transform3D(Basis(), Vector3(-0.055, y_belt * 0.78, length - 0.2)), Vector3(0.03, 0.035, 0.16), Color(0.8, 0.8, 0.8), 2)
	dr.add_box(Transform3D(Basis(), Vector3(0.05, y_belt * 0.62, length * 0.5)), Vector3(0.02, y_belt * 0.5, length - 0.2), inner, 6)
	var dg := MeshBuilder.new()
	_glass2(dg, Vector3(0.02, y_belt + 0.01, 0.05), Vector3(0.05, y_top - 0.02, 0.05 + front_lean), Vector3(0.05, y_top - 0.02, length - 0.06 - rear_lean), Vector3(0.02, y_belt + 0.01, length - 0.06))
	return [dr, dg]


## Sitz (Schale) für Fahrer/Beifahrer
static func _bucket(mb: MeshBuilder, hip: Vector3, col: Color, recline := 0.2) -> void:
	mb.add_rounded_box(Transform3D(Basis(), hip + Vector3(0, -0.14, -0.02)), Vector3(0.5, 0.14, 0.52), 0.05, col, 6)
	mb.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, recline), hip + Vector3(0, 0.2, 0.26)), Vector3(0.5, 0.62, 0.13), 0.05, col, 6)
	mb.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, recline), hip + Vector3(0, 0.59, 0.34)), Vector3(0.28, 0.17, 0.1), 0.04, col, 6)


static func _ensure_meshes(k: String) -> Dictionary:
	if _meshes.has(k):
		return _meshes[k]
	var parts: Dictionary
	match k:
		"sports":
			parts = _build_sports()
		"pickup":
			parts = _build_pickup()
		"family":
			parts = _build_family()
		_:
			parts = _build_compact()
	var out := {}
	for key in parts:
		var v: Variant = parts[key]
		out[key] = (v as MeshBuilder).commit() if v is MeshBuilder else v
	_meshes[k] = out
	return out


## Fügt die Türen (links + gespiegelt rechts) als Builder in parts ein.
static func _add_doors(parts: Dictionary, specs: Array, door_shapes: Array) -> void:
	for i in range(specs.size()):
		var hinge: Vector3 = specs[i][0]
		var shape: Array = door_shapes[i]
		var side := "r" if hinge.x > 0.0 else "l"
		if side == "l":
			parts["door_%d_l" % i] = shape[0]
			parts["door_glass_%d_l" % i] = shape[1]
		else:
			parts["door_%d_r" % i] = _mirror(shape[0])
			parts["door_glass_%d_r" % i] = _mirror(shape[1])


# --------------------------------------------------------------------------------------------
# Kleinwagen (wie bisher, jetzt mit Beifahrertür)
# --------------------------------------------------------------------------------------------

static func _build_compact() -> Dictionary:
	var white := Color(1, 1, 1)
	var paint_c := Color(1, 1, 1)
	var dark := Color(0.13, 0.14, 0.16)
	var trim := Color(0.2, 0.21, 0.24)
	var inner := Color(0.26, 0.24, 0.25)
	var seat_col := Color(0.42, 0.33, 0.3)
	var body := MeshBuilder.new()
	var B := func(center: Vector3, size: Vector3, r: float, col: Color, mat: int) -> void:
		body.add_rounded_box(Transform3D(Basis(), center), size, r, col, mat)
	B.call(Vector3(0, 0.61, -1.29), Vector3(1.74, 0.62, 1.32), 0.2, paint_c, 1)
	B.call(Vector3(0, 0.62, 1.52), Vector3(1.74, 0.64, 0.86), 0.2, paint_c, 1)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.26, 0.23)), Vector3(1.62, 0.08, 1.76), inner, 6)
	for sx: float in [-1.0, 1.0]:
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.82, 0.61, 0.82)), Vector3(0.1, 0.62, 0.6), paint_c, 1)
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.82, 0.27, -0.07)), Vector3(0.12, 0.08, 1.2), trim, 8)
	for z: float in [-1.22, 1.23]:
		B.call(Vector3(0, 0.75, z), Vector3(1.84, 0.33, 1.0), 0.07, paint_c, 1)
	B.call(Vector3(0, 0.4, -1.93), Vector3(1.8, 0.22, 0.26), 0.09, trim, 8)
	B.call(Vector3(0, 0.4, 1.93), Vector3(1.8, 0.22, 0.26), 0.09, trim, 8)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.66, -1.955)), Vector3(0.82, 0.2, 0.04), dark, 8)
	for sx: float in [-0.56, 0.56]:
		B.call(Vector3(sx, 0.72, -1.93), Vector3(0.36, 0.2, 0.1), 0.06, white, 3)
		B.call(Vector3(sx * 1.05, 0.78, 1.945), Vector3(0.3, 0.17, 0.08), 0.05, white, 4)
	body.add_box(Transform3D(Basis(), Vector3(-0.3, 0.6, 1.985)), Vector3(0.18, 0.08, 0.02), white, 9)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.44, -2.07)), Vector3(0.5, 0.12, 0.02), Color(0.95, 0.95, 0.93), 0)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.5, 2.07)), Vector3(0.5, 0.12, 0.02), Color(0.95, 0.95, 0.93), 0)
	body.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.5, 0.33, 1.9)), 0.045, 0.045, 0.18, 8, Color(0.8, 0.8, 0.8), 2)
	B.call(Vector3(0, 1.62, 0.3), Vector3(1.5, 0.1, 1.42), 0.05, paint_c, 1)
	for sx: float in [-1.0, 1.0]:
		_seg_box(body, Vector3(sx * 0.74, 0.92, -0.66), Vector3(sx * 0.7, 1.6, -0.36), 0.08, 0.1, paint_c, 1)
		_seg_box(body, Vector3(sx * 0.77, 0.92, 0.55), Vector3(sx * 0.72, 1.6, 0.55), 0.08, 0.12, paint_c, 1)
		_seg_box(body, Vector3(sx * 0.76, 0.94, 1.12), Vector3(sx * 0.71, 1.6, 0.98), 0.08, 0.14, paint_c, 1)
		B.call(Vector3(sx * 0.98, 1.0, -0.58), Vector3(0.1, 0.13, 0.2), 0.04, paint_c, 1)
	var parts := {"body": body}
	var inr := MeshBuilder.new()
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 0.84, -0.52)), Vector3(1.52, 0.24, 0.34), 0.06, dark, 8)
	inr.add_box(Transform3D(Basis(), Vector3(0.0, 0.72, -0.4)), Vector3(0.24, 0.3, 0.3), trim, 8)
	for sx: float in [-0.38, 0.38]:
		_bucket(inr, Vector3(sx, 0.66, 0.24), seat_col)
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 0.55, 0.95)), Vector3(1.4, 0.14, 0.42), 0.05, seat_col, 6)
	inr.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.15), Vector3(0, 0.88, 1.13)), Vector3(1.4, 0.6, 0.12), 0.05, seat_col, 6)
	parts["interior"] = inr
	var gl := MeshBuilder.new()
	_quad(gl, Vector3(-0.72, 0.93, -0.66), Vector3(-0.68, 1.58, -0.37), Vector3(0.68, 1.58, -0.37), Vector3(0.72, 0.93, -0.66), white, 0)
	_quad(gl, Vector3(0.72, 0.95, 1.11), Vector3(0.69, 1.58, 0.98), Vector3(-0.69, 1.58, 0.98), Vector3(-0.72, 0.95, 1.11), white, 0)
	_quad(gl, Vector3(0.81, 0.93, 0.6), Vector3(0.81, 0.95, 1.08), Vector3(0.77, 1.57, 0.96), Vector3(0.77, 1.57, 0.6), white, 0)
	_quad(gl, Vector3(-0.81, 0.93, 0.6), Vector3(-0.81, 0.95, 1.08), Vector3(-0.77, 1.57, 0.96), Vector3(-0.77, 1.57, 0.6), white, 0)
	parts["glass"] = gl
	var d := _door(1.16, 0.62, 1.28 - 0.3 + 0.3 - 0.0, 0.28, 0.0)
	_add_doors(parts, SPECS["compact"]["doors"], [d, d])
	parts["steering"] = _steering_mesh()
	parts["wheel"] = _wheel_mesh(0.36, 0.25, Color(0.92, 0.92, 0.94))
	var lod := MeshBuilder.new()
	var P := 1
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.61, -1.29)), Vector3(1.74, 0.62, 1.32), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.62, 1.52)), Vector3(1.74, 0.64, 0.86), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.61, 0.23)), Vector3(1.74, 0.62, 1.78), paint_c, P)
	for z: float in [-1.22, 1.23]:
		lod.add_box(Transform3D(Basis(), Vector3(0, 0.75, z)), Vector3(1.84, 0.33, 1.0), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.62, 0.3)), Vector3(1.5, 0.1, 1.42), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.25, 0.25)), Vector3(1.5, 0.66, 1.62), white, 7)
	for sx: float in [-0.74, 0.74]:
		lod.add_box(Transform3D(Basis(), Vector3(sx, 1.25, 0.55)), Vector3(0.06, 0.66, 0.12), paint_c, P)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.4, -1.93)), Vector3(1.8, 0.22, 0.26), trim, 8)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.4, 1.93)), Vector3(1.8, 0.22, 0.26), trim, 8)
	for sx: float in [-0.56, 0.56]:
		lod.add_box(Transform3D(Basis(), Vector3(sx, 0.72, -1.94)), Vector3(0.34, 0.18, 0.06), white, 3)
		lod.add_box(Transform3D(Basis(), Vector3(sx * 1.05, 0.78, 1.95)), Vector3(0.3, 0.16, 0.06), white, 4)
	_lod_wheels(lod, SPECS["compact"])
	parts["lod"] = lod
	return parts


static func _lod_wheels(lod: MeshBuilder, sp: Dictionary) -> void:
	var to_x := Basis(Vector3.BACK, PI * 0.5)
	var r: float = sp["wheel_r"]
	var w: float = sp["wheel_w"]
	for wp: Vector3 in sp["wheels"]:
		var p := wp + Vector3(0, r, 0)
		lod.add_cylinder(Transform3D(to_x, p + Vector3(w * 0.5, 0, 0)), r, r, w, 10, Color(0.12, 0.12, 0.13), 5, 0.0, true, true)


# --------------------------------------------------------------------------------------------
# Sportwagen: flach, breit, lange Haube, Fließheck, Heckflügel
# --------------------------------------------------------------------------------------------

static func _build_sports() -> Dictionary:
	var white := Color(1, 1, 1)
	var paint_c := Color(1, 1, 1)
	var dark := Color(0.1, 0.1, 0.12)
	var trim := Color(0.16, 0.17, 0.2)
	var inner := Color(0.2, 0.18, 0.2)
	var seat_col := Color(0.15, 0.15, 0.17)
	var body := MeshBuilder.new()
	# Bug und Heck (flach), Haube leicht abfallend
	_rb(body, Vector3(0, 0.48, -1.62), Vector3(1.92, 0.4, 1.3), 0.17, paint_c, 1)
	_rb(body, Vector3(0, 0.69, -1.36), Vector3(1.84, 0.16, 1.66), 0.07, paint_c, 1, Basis(Vector3.RIGHT, -0.12))
	_rb(body, Vector3(0, 0.55, 1.6), Vector3(1.94, 0.52, 1.3), 0.19, paint_c, 1)
	# Kotflügel-Backen
	_rb(body, Vector3(0, 0.6, -1.38), Vector3(2.0, 0.32, 0.98), 0.12, paint_c, 1)
	_rb(body, Vector3(0, 0.64, 1.34), Vector3(2.04, 0.36, 1.05), 0.13, paint_c, 1)
	# Boden, Schweller, Lufteinlass hinter der Tür
	body.add_box(Transform3D(Basis(), Vector3(0, 0.26, 0.05)), Vector3(1.8, 0.08, 1.4), inner, 6)
	for sx: float in [-1.0, 1.0]:
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.93, 0.27, 0.02)), Vector3(0.14, 0.1, 1.3), trim, 8)
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.95, 0.58, 0.85)), Vector3(0.12, 0.52, 0.42), paint_c, 1)
		body.add_box(Transform3D(Basis(), Vector3(sx * 1.0, 0.6, 0.85)), Vector3(0.04, 0.22, 0.3), dark, 8)
	# Frontschürze mit Grill, schmale Scheinwerfer, Rückleuchten-Band, Diffusor, Auspuff
	body.add_box(Transform3D(Basis(), Vector3(0, 0.36, -2.24)), Vector3(1.3, 0.14, 0.05), dark, 8)
	for sx: float in [-0.62, 0.62]:
		_rb(body, Vector3(sx, 0.62, -2.18), Vector3(0.42, 0.09, 0.12), 0.04, white, 3)
	_rb(body, Vector3(0, 0.74, 2.25), Vector3(1.6, 0.08, 0.06), 0.03, white, 4)
	body.add_box(Transform3D(Basis(), Vector3(-0.35, 0.62, 2.255)), Vector3(0.16, 0.06, 0.02), white, 9)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.36, 2.22)), Vector3(1.5, 0.14, 0.08), dark, 8)
	for sx: float in [-0.32, 0.32]:
		body.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(sx, 0.36, 2.2)), 0.06, 0.06, 0.12, 10, Color(0.8, 0.8, 0.82), 2)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.44, -2.27)), Vector3(0.46, 0.11, 0.02), Color(0.95, 0.95, 0.93), 0)
	# Kabine: Säulen + Dach + Fließheck
	_rb(body, Vector3(0, 1.21, 0.42), Vector3(1.3, 0.07, 0.7), 0.03, paint_c, 1)
	for sx: float in [-1.0, 1.0]:
		_seg_box(body, Vector3(sx * 0.8, 0.82, -0.6), Vector3(sx * 0.65, 1.2, 0.08), 0.07, 0.08, paint_c, 1)
		_seg_box(body, Vector3(sx * 0.66, 1.2, 0.78), Vector3(sx * 0.86, 0.84, 1.42), 0.08, 0.2, paint_c, 1)
		_rb(body, Vector3(sx * 1.02, 0.9, -0.5), Vector3(0.1, 0.1, 0.18), 0.04, paint_c, 1)
	# Heckflügel
	body.add_box(Transform3D(Basis(), Vector3(0, 1.02, 2.0)), Vector3(1.76, 0.05, 0.34), paint_c, 1)
	for sx: float in [-0.6, 0.6]:
		body.add_box(Transform3D(Basis(), Vector3(sx, 0.9, 2.0)), Vector3(0.05, 0.22, 0.12), dark, 8)
	var parts := {"body": body}
	var inr := MeshBuilder.new()
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 0.7, -0.5)), Vector3(1.6, 0.2, 0.34), 0.06, dark, 8)
	inr.add_box(Transform3D(Basis(), Vector3(0.0, 0.48, 0.0)), Vector3(0.26, 0.36, 1.0), trim, 8)
	for sx: float in [-0.4, 0.4]:
		_bucket(inr, Vector3(sx, 0.47, 0.34), seat_col, 0.32)
	parts["interior"] = inr
	var gl := MeshBuilder.new()
	_glass2(gl, Vector3(-0.78, 0.83, -0.58), Vector3(-0.64, 1.19, 0.08), Vector3(0.64, 1.19, 0.08), Vector3(0.78, 0.83, -0.58))
	_glass2(gl, Vector3(0.64, 1.19, 0.78), Vector3(0.82, 0.85, 1.4), Vector3(-0.82, 0.85, 1.4), Vector3(-0.64, 1.19, 0.78))
	parts["glass"] = gl
	var d := _door(1.28, 0.55, 0.9, 0.56, 0.5)
	_add_doors(parts, SPECS["sports"]["doors"], [d, d])
	parts["steering"] = _steering_mesh()
	parts["wheel"] = _wheel_mesh(0.37, 0.31, Color(0.2, 0.2, 0.22))
	var lod := MeshBuilder.new()
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.5, -1.4)), Vector3(1.92, 0.44, 1.7), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.55, 1.4)), Vector3(1.94, 0.54, 1.7), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.55, 0.0)), Vector3(1.9, 0.52, 1.2), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.98, 0.42)), Vector3(1.4, 0.44, 1.5), white, 7)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.02, 2.0)), Vector3(1.76, 0.05, 0.34), paint_c, 1)
	for sx: float in [-0.62, 0.62]:
		lod.add_box(Transform3D(Basis(), Vector3(sx, 0.62, -2.18)), Vector3(0.42, 0.09, 0.12), white, 3)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.74, 2.25)), Vector3(1.6, 0.08, 0.06), white, 4)
	_lod_wheels(lod, SPECS["sports"])
	parts["lod"] = lod
	return parts


# --------------------------------------------------------------------------------------------
# Pickup-Truck: hoch, große Räder, Doppelkabine, Ladefläche, Chrom-Grill
# --------------------------------------------------------------------------------------------

static func _build_pickup() -> Dictionary:
	var white := Color(1, 1, 1)
	var paint_c := Color(1, 1, 1)
	var dark := Color(0.12, 0.12, 0.14)
	var trim := Color(0.18, 0.19, 0.22)
	var inner := Color(0.25, 0.24, 0.24)
	var seat_col := Color(0.35, 0.3, 0.26)
	var chrome := Color(0.88, 0.88, 0.9)
	var body := MeshBuilder.new()
	# Motorhaube/Vorderwagen (flach, kantig)
	_rb(body, Vector3(0, 1.0, -2.0), Vector3(2.0, 0.9, 1.66), 0.12, paint_c, 1)
	# Kabine unten (Türen decken die Seiten ab), Säule zwischen den Türen
	body.add_box(Transform3D(Basis(), Vector3(0, 0.62, -0.12)), Vector3(1.9, 0.1, 2.1), inner, 6)
	for sx: float in [-1.0, 1.0]:
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.98, 1.02, -0.1)), Vector3(0.06, 0.82, 0.1), paint_c, 1)
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.98, 0.6, -0.1)), Vector3(0.14, 0.12, 2.1), trim, 8)
	body.add_box(Transform3D(Basis(), Vector3(0, 1.05, 0.96)), Vector3(1.96, 0.9, 0.1), paint_c, 1)
	# Kotflügel / Radläufe (breiter, schwarz abgesetzt)
	for z: float in [-1.7, 1.72]:
		_rb(body, Vector3(0, 1.08, z), Vector3(2.08, 0.36, 1.2), 0.1, paint_c, 1)
		body.add_box(Transform3D(Basis(), Vector3(0, 0.92, z)), Vector3(2.12, 0.08, 1.26), dark, 8)
	# Ladefläche
	body.add_box(Transform3D(Basis(), Vector3(0, 0.92, 1.88)), Vector3(1.96, 0.1, 1.8), inner, 6)
	for sx: float in [-1.0, 1.0]:
		_rb(body, Vector3(sx * 0.95, 1.18, 1.88), Vector3(0.1, 0.56, 1.8), 0.03, paint_c, 1)
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.95, 1.47, 1.88)), Vector3(0.14, 0.04, 1.8), trim, 8)
	_rb(body, Vector3(0, 1.18, 2.78), Vector3(1.96, 0.56, 0.1), 0.03, paint_c, 1)
	# Kühlergrill mit Chrom, Scheinwerfer, Stoßstangen, Rückleuchten, Trittbretter
	body.add_box(Transform3D(Basis(), Vector3(0, 1.08, -2.84)), Vector3(1.4, 0.5, 0.06), chrome, 2)
	for k in range(4):
		body.add_box(Transform3D(Basis(), Vector3(0, 0.9 + k * 0.12, -2.875)), Vector3(1.3, 0.04, 0.02), dark, 8)
	for sx: float in [-0.7, 0.7]:
		_rb(body, Vector3(sx * 1.0, 1.22, -2.83), Vector3(0.34, 0.2, 0.08), 0.05, white, 3)
		_rb(body, Vector3(sx * 1.35, 1.2, 2.83), Vector3(0.12, 0.42, 0.06), 0.03, white, 4)
	body.add_box(Transform3D(Basis(), Vector3(0.68, 1.0, 2.84)), Vector3(0.1, 0.1, 0.02), white, 9)
	_rb(body, Vector3(0, 0.66, -2.9), Vector3(2.04, 0.24, 0.24), 0.08, chrome, 2)
	_rb(body, Vector3(0, 0.7, 2.88), Vector3(2.0, 0.2, 0.2), 0.06, chrome, 2)
	for sx: float in [-1.0, 1.0]:
		body.add_box(Transform3D(Basis(), Vector3(sx * 1.08, 0.5, -0.1)), Vector3(0.18, 0.05, 2.0), trim, 8)
		_rb(body, Vector3(sx * 1.08, 1.62, -1.0), Vector3(0.1, 0.16, 0.22), 0.04, chrome, 2)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.86, -2.93)), Vector3(0.52, 0.13, 0.02), Color(0.95, 0.95, 0.93), 0)
	# Dach + Säulen
	_rb(body, Vector3(0, 1.98, -0.08), Vector3(1.86, 0.1, 1.86), 0.05, paint_c, 1)
	for sx: float in [-1.0, 1.0]:
		_seg_box(body, Vector3(sx * 0.95, 1.46, -1.14), Vector3(sx * 0.9, 1.96, -0.95), 0.08, 0.1, paint_c, 1)
		_seg_box(body, Vector3(sx * 0.95, 1.46, 0.95), Vector3(sx * 0.9, 1.96, 0.85), 0.08, 0.14, paint_c, 1)
		_seg_box(body, Vector3(sx * 0.95, 1.46, -0.1), Vector3(sx * 0.9, 1.96, -0.1), 0.07, 0.1, paint_c, 1)
	var parts := {"body": body}
	var inr := MeshBuilder.new()
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 1.32, -1.0)), Vector3(1.8, 0.28, 0.3), 0.06, dark, 8)
	for sx: float in [-0.45, 0.45]:
		_bucket(inr, Vector3(sx, 1.14, -0.42), seat_col)
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 1.02, 0.5)), Vector3(1.75, 0.14, 0.5), 0.05, seat_col, 6)
	inr.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 1.38, 0.8)), Vector3(1.75, 0.6, 0.12), 0.05, seat_col, 6)
	parts["interior"] = inr
	var gl := MeshBuilder.new()
	_glass2(gl, Vector3(-0.9, 1.47, -1.13), Vector3(-0.86, 1.94, -0.94), Vector3(0.86, 1.94, -0.94), Vector3(0.9, 1.47, -1.13))
	_glass2(gl, Vector3(0.86, 1.5, 0.9), Vector3(0.86, 1.92, 0.88), Vector3(-0.86, 1.92, 0.88), Vector3(-0.86, 1.5, 0.9))
	parts["glass"] = gl
	var df := _door(1.04, 0.84, 1.33, 0.12, 0.0)
	var dbk := _door(0.98, 0.84, 1.33, 0.0, 0.0)
	_add_doors(parts, SPECS["pickup"]["doors"], [df, df, dbk, dbk])
	parts["steering"] = _steering_mesh()
	parts["wheel"] = _wheel_mesh(0.47, 0.33, Color(0.75, 0.76, 0.78))
	var lod := MeshBuilder.new()
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.0, -2.0)), Vector3(2.0, 0.9, 1.66), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.0, -0.1)), Vector3(1.96, 0.9, 2.1), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.72, -0.1)), Vector3(1.82, 0.52, 1.95), white, 7)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.98, -0.08)), Vector3(1.86, 0.1, 1.86), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.1, 1.88)), Vector3(1.96, 0.7, 1.8), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.08, -2.84)), Vector3(1.4, 0.5, 0.06), chrome, 2)
	for sx: float in [-0.7, 0.7]:
		lod.add_box(Transform3D(Basis(), Vector3(sx, 1.22, -2.86)), Vector3(0.34, 0.2, 0.06), white, 3)
	_lod_wheels(lod, SPECS["pickup"])
	parts["lod"] = lod
	return parts


# --------------------------------------------------------------------------------------------
# Familienvan: hoch, lange Fensterfläche, vier Türen, Dachreling
# --------------------------------------------------------------------------------------------

static func _build_family() -> Dictionary:
	var white := Color(1, 1, 1)
	var paint_c := Color(1, 1, 1)
	var dark := Color(0.13, 0.14, 0.16)
	var trim := Color(0.2, 0.21, 0.24)
	var inner := Color(0.26, 0.24, 0.25)
	var seat_col := Color(0.45, 0.4, 0.36)
	var body := MeshBuilder.new()
	# Bug (rundlich, Haube steigt zur Scheibe)
	_rb(body, Vector3(0, 0.72, -1.92), Vector3(1.88, 0.62, 1.06), 0.22, paint_c, 1)
	_rb(body, Vector3(0, 0.98, -1.6), Vector3(1.82, 0.2, 0.62), 0.08, paint_c, 1, Basis(Vector3.RIGHT, -0.2))
	# Heck (hoch, mit Heckklappe)
	_rb(body, Vector3(0, 0.95, 2.05), Vector3(1.9, 1.08, 0.82), 0.18, paint_c, 1)
	# Boden, Säule zwischen den Türen, Schweller
	body.add_box(Transform3D(Basis(), Vector3(0, 0.46, 0.1)), Vector3(1.78, 0.08, 3.0), inner, 6)
	for sx: float in [-1.0, 1.0]:
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.93, 0.8, -0.27)), Vector3(0.06, 0.78, 0.1), paint_c, 1)
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.94, 0.8, 1.32)), Vector3(0.1, 0.78, 0.6), paint_c, 1)
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.95, 0.44, 0.1)), Vector3(0.12, 0.1, 2.9), trim, 8)
	for z: float in [-1.48, 1.5]:
		_rb(body, Vector3(0, 0.82, z), Vector3(1.98, 0.32, 1.02), 0.09, paint_c, 1)
	_rb(body, Vector3(0, 0.5, -2.4), Vector3(1.9, 0.26, 0.24), 0.09, trim, 8)
	_rb(body, Vector3(0, 0.52, 2.44), Vector3(1.9, 0.26, 0.22), 0.09, trim, 8)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.74, -2.46)), Vector3(0.9, 0.18, 0.04), dark, 8)
	for sx: float in [-0.62, 0.62]:
		_rb(body, Vector3(sx, 0.86, -2.42), Vector3(0.4, 0.2, 0.1), 0.06, white, 3)
		_rb(body, Vector3(sx * 1.36, 1.12, 2.45), Vector3(0.16, 0.42, 0.06), 0.04, white, 4)
	body.add_box(Transform3D(Basis(), Vector3(-0.3, 0.7, 2.465)), Vector3(0.16, 0.07, 0.02), white, 9)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.54, -2.53)), Vector3(0.5, 0.12, 0.02), Color(0.95, 0.95, 0.93), 0)
	body.add_box(Transform3D(Basis(), Vector3(0, 0.82, 2.47)), Vector3(0.5, 0.12, 0.02), Color(0.95, 0.95, 0.93), 0)
	# Dach, Säulen, Dachreling
	_rb(body, Vector3(0, 1.86, 0.42), Vector3(1.76, 0.1, 3.5), 0.05, paint_c, 1)
	for sx: float in [-1.0, 1.0]:
		_seg_box(body, Vector3(sx * 0.9, 1.16, -1.36), Vector3(sx * 0.86, 1.84, -0.72), 0.08, 0.1, paint_c, 1)
		_seg_box(body, Vector3(sx * 0.92, 1.18, -0.27), Vector3(sx * 0.88, 1.84, -0.27), 0.07, 0.1, paint_c, 1)
		_seg_box(body, Vector3(sx * 0.93, 1.18, 0.92), Vector3(sx * 0.88, 1.84, 0.92), 0.07, 0.12, paint_c, 1)
		_seg_box(body, Vector3(sx * 0.92, 1.5, 2.38), Vector3(sx * 0.87, 1.84, 2.2), 0.08, 0.14, paint_c, 1)
		body.add_box(Transform3D(Basis(), Vector3(sx * 0.7, 1.96, 0.42)), Vector3(0.06, 0.06, 2.9), Color(0.25, 0.26, 0.3), 8)
		for z: float in [-0.9, 1.7]:
			body.add_box(Transform3D(Basis(), Vector3(sx * 0.7, 1.92, z)), Vector3(0.06, 0.08, 0.08), Color(0.25, 0.26, 0.3), 8)
		_rb(body, Vector3(sx * 1.02, 1.2, -1.28), Vector3(0.1, 0.14, 0.2), 0.04, paint_c, 1)
	var parts := {"body": body}
	var inr := MeshBuilder.new()
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 1.08, -1.2)), Vector3(1.7, 0.28, 0.42), 0.06, dark, 8)
	for sx: float in [-0.43, 0.43]:
		_bucket(inr, Vector3(sx, 0.84, -0.52), seat_col)
	inr.add_rounded_box(Transform3D(Basis(), Vector3(0, 0.72, 0.62)), Vector3(1.65, 0.14, 0.5), 0.05, seat_col, 6)
	inr.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, 1.1, 0.92)), Vector3(1.65, 0.66, 0.12), 0.05, seat_col, 6)
	parts["interior"] = inr
	var gl := MeshBuilder.new()
	_glass2(gl, Vector3(-0.88, 1.18, -1.36), Vector3(-0.84, 1.83, -0.73), Vector3(0.84, 1.83, -0.73), Vector3(0.88, 1.18, -1.36))
	_glass2(gl, Vector3(0.86, 1.5, 2.43), Vector3(0.84, 1.82, 2.3), Vector3(-0.84, 1.82, 2.3), Vector3(-0.86, 1.5, 2.43))
	for sx: float in [-1.0, 1.0]:
		_glass2(gl, Vector3(sx * 0.95, 1.2, 1.03), Vector3(sx * 0.95, 1.2, 2.15), Vector3(sx * 0.9, 1.82, 2.15), Vector3(sx * 0.9, 1.82, 1.03))
	parts["glass"] = gl
	var df := _door(1.08, 0.74, 1.4, 0.52, 0.0)
	var dbk := _door(1.12, 0.74, 1.4, 0.0, 0.0)
	_add_doors(parts, SPECS["family"]["doors"], [df, df, dbk, dbk])
	parts["steering"] = _steering_mesh()
	parts["wheel"] = _wheel_mesh(0.39, 0.27, Color(0.85, 0.86, 0.88))
	var lod := MeshBuilder.new()
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.72, -1.92)), Vector3(1.88, 0.62, 1.06), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.8, 0.3)), Vector3(1.9, 0.78, 3.5), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.5, 0.45)), Vector3(1.8, 0.66, 3.6), white, 7)
	lod.add_box(Transform3D(Basis(), Vector3(0, 1.86, 0.42)), Vector3(1.76, 0.1, 3.5), paint_c, 1)
	for sx: float in [-0.62, 0.62]:
		lod.add_box(Transform3D(Basis(), Vector3(sx, 0.86, -2.43)), Vector3(0.4, 0.2, 0.06), white, 3)
	_lod_wheels(lod, SPECS["family"])
	parts["lod"] = lod
	return parts
