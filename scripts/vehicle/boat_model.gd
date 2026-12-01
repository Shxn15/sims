class_name BoatModel
extends Node3D
## Prozedurale Cartoon-Boote: Motoryacht ("yacht") und Jetski ("jetski").
## Ursprung = Konstruktionswasserlinie in der Mitte, vorne = -Z, rechts = +X.
## "Body" neigt sich (Jetski legt sich in die Kurve), Sitzknoten für Fahrer und Mitfahrer,
## Lenkrad bzw. Lenker dreht mit. Meshes je Typ einmal erzeugt; Lackfarbe = Instanz-Parameter.

const M := preload("res://scripts/city/mesh_builder.gd")

## Geometrie-Daten: Sitze [Hüftpunkt, Pose, Blickrichtung (Yaw)], Lenkung, Abmessungen
const SPECS := {
	"jetski": {
		"name": "Jetski", "half_w": 0.6, "half_l": 1.62, "deck": 0.45,
		"seats": [[Vector3(0, 0.8, 0.36), "straddle", 0.0], [Vector3(0, 0.83, 0.92), "straddle", 0.0]],
		"steer": Vector3(0, 0.86, -0.4), "steer_tilt": -0.35, "grip_w": 0.33, "max_kmh": 90.0,
	},
	"yacht": {
		"name": "Yacht", "half_w": 2.42, "half_l": 8.6, "deck": 1.25,
		"seats": [
			[Vector3(-1.05, 1.86, 3.05), "sit", 0.0],
			[Vector3(-1.45, 1.93, 6.8), "chair", 0.0], [Vector3(-0.48, 1.93, 6.8), "chair", 0.0],
			[Vector3(0.48, 1.93, 6.8), "chair", 0.0], [Vector3(1.45, 1.93, 6.8), "chair", 0.0],
			[Vector3(-0.55, 1.8, -5.85), "lounge", 0.0], [Vector3(0.55, 1.8, -5.85), "lounge", 0.0],
		],
		"steer": Vector3(-1.05, 2.5, 2.42), "steer_tilt": 0.55, "grip_w": 0.17, "max_kmh": 65.0,
	},
}

var kind := "jetski"
var spec: Dictionary = SPECS["jetski"]
var paint := Color(0.98, 0.3, 0.25)
var body: Node3D
var seat_nodes: Array[Node3D] = []
var steering: Node3D
var detailed := true
var steer_visual := 0.0
var lean := 0.0                ## Rollwinkel (rad), Jetski legt sich in die Kurve
var _geoms: Array[GeometryInstance3D] = []
var _lod: MeshInstance3D
var _detail_root: Node3D

static var _meshes := {}
var _mat: ShaderMaterial


func build(color: Color, boat_kind: String) -> void:
	kind = boat_kind if SPECS.has(boat_kind) else "jetski"
	spec = SPECS[kind]
	paint = color
	var meshes := _ensure(kind)
	_mat = CarModel.car_material().duplicate() as ShaderMaterial
	_mat.set_shader_parameter("paint", Vector3(paint.r, paint.g, paint.b))
	_mat.set_shader_parameter("interior", Vector4(1.0, 1.0, 1.0, 1.0))
	_mat.set_shader_parameter("paint2_fx", Vector4(1, 1, 1, 0))
	var mat := _mat
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	_lod = _part(body, meshes["lod"], mat)
	_detail_root = Node3D.new()
	body.add_child(_detail_root)
	_part(_detail_root, meshes["hull"], mat)
	var gl := _part(_detail_root, meshes["glass"], CarModel.glass_material())
	gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steering = Node3D.new()
	steering.name = "Steering"
	steering.position = spec["steer"]
	steering.rotation.x = spec["steer_tilt"]
	_detail_root.add_child(steering)
	_part(steering, meshes["steer"], mat)
	for s in spec["seats"]:
		var sn := Node3D.new()
		sn.position = s[0]
		sn.rotation.y = float(s[2])
		body.add_child(sn)
		seat_nodes.append(sn)
	if kind == "yacht":
		var name_label := Label3D.new()
		name_label.text = "SONNENKIND"
		name_label.font = Game.font_black
		name_label.font_size = 64
		name_label.pixel_size = 0.0085
		name_label.modulate = Color(0.15, 0.25, 0.45)
		name_label.outline_size = 0
		name_label.position = Vector3(0, 0.95, 8.06)
		name_label.visibility_range_end = 60.0
		_detail_root.add_child(name_label)
	set_detailed(false)


func _part(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	_geoms.append(mi)
	return mi


func set_detailed(on: bool) -> void:
	detailed = on
	_detail_root.visible = on
	_lod.visible = not on


func set_lights(head: float) -> void:
	if _mat:
		_mat.set_shader_parameter("lights", Vector4(head, 0.0, 0.0, 0.0))


func update_parts(_delta: float) -> void:
	body.rotation = Vector3(0.0, 0.0, lean)
	if steering:
		var tilt: float = spec["steer_tilt"]
		steering.rotation = Vector3(tilt, 0.0, 0.0)
		if kind == "jetski":
			steering.rotate_object_local(Vector3.UP, steer_visual * 0.6)
		else:
			steering.rotate_object_local(Vector3.BACK, steer_visual * 5.0)


## Griffpunkte der Hände am Lenker/Steuerrad (Welt).
func grips() -> Array[Vector3]:
	var xf := steering.global_transform
	var gw: float = spec["grip_w"]
	if kind == "jetski":
		return [xf * Vector3(-gw, 0.0, 0.0), xf * Vector3(gw, 0.0, 0.0)]
	return [xf * Vector3(-gw, 0.02, 0.02), xf * Vector3(gw, 0.02, 0.02)]


# ============================================================================================
# Meshes
# ============================================================================================

static func _ensure(k: String) -> Dictionary:
	if _meshes.has(k):
		return _meshes[k]
	var parts := _build_yacht() if k == "yacht" else _build_jetski()
	var out := {}
	for key in parts:
		var v: Variant = parts[key]
		out[key] = (v as MeshBuilder).commit() if v is MeshBuilder else v
	_meshes[k] = out
	return out


static func _rb(mb: MeshBuilder, center: Vector3, size: Vector3, r: float, col: Color, mat: int, rot := Basis()) -> void:
	mb.add_rounded_box(Transform3D(rot, center), size, r, col, mat)


static func _glass2(mb: MeshBuilder, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	mb.add_quad(a, b, c, d, Color(1, 1, 1), 0)
	mb.add_quad(a, d, c, b, Color(1, 1, 1), 0)


static func _build_jetski() -> Dictionary:
	var white := Color(0.97, 0.97, 0.96)
	var paint_c := Color(1, 1, 1)
	var dark := Color(0.12, 0.13, 0.15)
	var seat_col := Color(0.16, 0.17, 0.2)
	var hull := MeshBuilder.new()
	# Rumpf (weiß), Bug angehoben
	_rb(hull, Vector3(0, -0.04, 0.12), Vector3(1.14, 0.42, 2.85), 0.18, white, 0)
	_rb(hull, Vector3(0, 0.08, -1.3), Vector3(0.86, 0.36, 0.72), 0.16, white, 0, Basis(Vector3.RIGHT, -0.35))
	# Oberdeck in Lackfarbe, Fußmulden dunkel
	_rb(hull, Vector3(0, 0.29, 0.28), Vector3(1.08, 0.24, 2.4), 0.11, paint_c, 1)
	for sx: float in [-0.42, 0.42]:
		hull.add_box(Transform3D(Basis(), Vector3(sx, 0.42, 0.55)), Vector3(0.26, 0.02, 1.3), dark, 8)
	# Haube vorne (Lack) mit kleiner Scheibe
	_rb(hull, Vector3(0, 0.5, -0.78), Vector3(0.86, 0.34, 0.95), 0.16, paint_c, 1, Basis(Vector3.RIGHT, -0.22))
	_rb(hull, Vector3(0, 0.62, -0.42), Vector3(0.36, 0.3, 0.3), 0.08, dark, 8)
	# Sitzbank (zwei Plätze)
	_rb(hull, Vector3(0, 0.62, 0.62), Vector3(0.46, 0.22, 1.42), 0.09, seat_col, 6)
	_rb(hull, Vector3(0, 0.7, 1.28), Vector3(0.38, 0.12, 0.16), 0.05, seat_col, 6)
	# Zierstreifen, Jetdüse, Haltegriff hinten
	for sx: float in [-1.0, 1.0]:
		hull.add_box(Transform3D(Basis(), Vector3(sx * 0.565, 0.12, 0.1)), Vector3(0.02, 0.07, 2.2), dark, 8)
		hull.add_box(Transform3D(Basis(), Vector3(sx * 0.57, 0.02, 0.1)), Vector3(0.02, 0.04, 2.3), paint_c, 1)
	hull.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, -0.06, 1.62)), 0.11, 0.09, 0.22, 10, Color(0.3, 0.32, 0.36), 9)
	hull.add_box(Transform3D(Basis(), Vector3(0, 0.82, 1.36)), Vector3(0.36, 0.04, 0.04), Color(0.75, 0.76, 0.78), 2)
	# Scheinwerfer
	for sx: float in [-0.2, 0.2]:
		_rb(hull, Vector3(sx, 0.42, -1.25), Vector3(0.18, 0.08, 0.06), 0.03, white, 3, Basis(Vector3.RIGHT, -0.35))
	var glass := MeshBuilder.new()
	_glass2(glass, Vector3(-0.28, 0.72, -0.58), Vector3(-0.22, 0.88, -0.48), Vector3(0.22, 0.88, -0.48), Vector3(0.28, 0.72, -0.58))
	# Lenker (Ursprung = Lenkerachse, quer = X)
	var steer := MeshBuilder.new()
	steer.add_cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.36, 0, 0)), 0.022, 0.022, 0.72, 8, Color(0.75, 0.76, 0.78), 2)
	for sx: float in [-0.33, 0.33]:
		steer.add_cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(sx + 0.07, 0, 0)), 0.035, 0.035, 0.14, 8, dark, 8)
	steer.add_cylinder(Transform3D(Basis(), Vector3(0, -0.22, 0)), 0.04, 0.04, 0.22, 8, dark, 8)
	var lod := MeshBuilder.new()
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.05, 0.0)), Vector3(1.1, 0.5, 3.1), white, 0)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.38, 0.1)), Vector3(1.0, 0.24, 2.3), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.62, 0.6)), Vector3(0.44, 0.2, 1.4), seat_col, 6)
	return {"hull": hull, "glass": glass, "steer": steer, "lod": lod}


## Rumpf-Querschnitte der Yacht: [z, halbe Breite, Deckhöhe, Kielhöhe]
const YACHT_SECTIONS := [
	[-8.55, 0.04, 1.62, -0.1], [-7.6, 0.95, 1.55, -0.5], [-6.1, 1.72, 1.47, -0.78], [-4.0, 2.2, 1.38, -0.94],
	[-1.5, 2.4, 1.3, -1.0], [3.0, 2.4, 1.26, -0.96], [7.0, 2.36, 1.24, -0.84], [8.05, 2.32, 1.24, -0.76],
]


static func _build_yacht() -> Dictionary:
	var white := Color(0.97, 0.97, 0.96)
	var paint_c := Color(1, 1, 1)
	var navy := Color(0.12, 0.16, 0.28)
	var teak := Color(0.72, 0.52, 0.33)
	var chrome := Color(0.85, 0.86, 0.88)
	var dark := Color(0.12, 0.14, 0.18)
	var cushion := Color(0.96, 0.95, 0.9)
	var hull := MeshBuilder.new()
	# --- Rumpf aus Querschnitten (je Seite: Deckkante, Bordwand, Knick, Boden, Kiel)
	var secs: Array = []
	for sc in YACHT_SECTIONS:
		var z: float = sc[0]
		var hb: float = sc[1]
		var dy: float = sc[2]
		var ky: float = sc[3]
		secs.append([Vector3(hb, dy, z), Vector3(hb * 0.99, 0.62, z), Vector3(hb * 0.9, -0.18, z), Vector3(hb * 0.45, ky * 0.78, z), Vector3(0.0, ky, z)])
	var band_cols := [white, paint_c, navy, navy]
	var band_mats := [0, 1, 0, 0]
	for i in range(secs.size() - 1):
		var a: Array = secs[i]
		var b: Array = secs[i + 1]
		for k in range(4):
			for sx: float in [1.0, -1.0]:
				var p0: Vector3 = a[k] * Vector3(sx, 1, 1)
				var p1: Vector3 = a[k + 1] * Vector3(sx, 1, 1)
				var q0: Vector3 = b[k] * Vector3(sx, 1, 1)
				var q1: Vector3 = b[k + 1] * Vector3(sx, 1, 1)
				var want := Vector3(sx, 0.0, 0.0) if k < 2 else Vector3(sx * 0.4, -1.0, 0.0)
				var n := (q1 - p0).cross(q0 - p0)
				if n.dot(want) >= 0.0:
					hull.add_quad(p0, q0, q1, p1, band_cols[k], band_mats[k])
				else:
					hull.add_quad(p0, p1, q1, q0, band_cols[k], band_mats[k])
	# Heckspiegel (flach)
	var last: Array = secs[secs.size() - 1]
	var tz: float = last[0].z
	var poly: Array[Vector3] = []
	for k in range(5):
		poly.append(last[k])
	for k in range(3, -1, -1):
		poly.append((last[k] as Vector3) * Vector3(-1, 1, 1))
	var tc := Vector3(0.0, 0.3, tz)
	for i in range(poly.size()):
		var p0 := poly[i]
		var p1 := poly[(i + 1) % poly.size()]
		var n := (p1 - tc).cross(p0 - tc)
		if n.z > 0.0:
			hull.add_tri(tc, p1, p0, white, 0)
		else:
			hull.add_tri(tc, p0, p1, white, 0)
	# Deck (Teak) als Fläche über alle Abschnitte
	for i in range(secs.size() - 1):
		var a0: Vector3 = secs[i][0]
		var b0: Vector3 = secs[i + 1][0]
		var la := Vector3(-a0.x * 0.97, a0.y + 0.01, a0.z)
		var ra := Vector3(a0.x * 0.97, a0.y + 0.01, a0.z)
		var lb := Vector3(-b0.x * 0.97, b0.y + 0.01, b0.z)
		var rbv := Vector3(b0.x * 0.97, b0.y + 0.01, b0.z)
		var n := (rbv - la).cross(ra - la)
		if n.y > 0.0:
			hull.add_quad(la, ra, rbv, lb, teak, 0)
		else:
			hull.add_quad(la, lb, rbv, ra, teak, 0)
	# Reling-Kante (weiß) und Chrom-Reling vorne
	for i in range(secs.size() - 1):
		var a0: Vector3 = secs[i][0]
		var b0: Vector3 = secs[i + 1][0]
		for sx: float in [1.0, -1.0]:
			var pa := a0 * Vector3(sx, 1, 1)
			var pb := b0 * Vector3(sx, 1, 1)
			var mid := (pa + pb) * 0.5 + Vector3(0, 0.08, 0)
			var dir := pb - pa
			var length := dir.length()
			var basis := Basis.looking_at(dir.normalized(), Vector3.UP)
			hull.add_box(Transform3D(basis, mid), Vector3(0.12, 0.16, length + 0.05), white, 0)
			if pa.z < 1.5:
				hull.add_box(Transform3D(basis, mid + Vector3(-sx * 0.1, 0.62, 0)), Vector3(0.04, 0.04, length + 0.04), chrome, 2)
				hull.add_cylinder(Transform3D(Basis(), pa + Vector3(-sx * 0.1, 0.12, 0)), 0.02, 0.02, 0.6, 6, chrome, 2)
	# --- Aufbau (Kabine) mit Fensterband, Frontscheibe, Dach
	var deck := 1.3
	hull.add_box(Transform3D(Basis(), Vector3(0, deck + 0.55, -1.4)), Vector3(3.7, 1.1, 6.6), white, 0)
	_rb(hull, Vector3(0, deck + 1.18, -1.2), Vector3(3.9, 0.18, 7.2), 0.08, white, 0)
	for sx: float in [-1.0, 1.0]:
		hull.add_box(Transform3D(Basis(), Vector3(sx * 1.86, deck + 0.68, -1.6)), Vector3(0.03, 0.48, 5.2), dark, 7)
		_rb(hull, Vector3(sx * 1.88, deck + 0.95, -4.1), Vector3(0.06, 0.1, 0.2), 0.03, Color(1, 1, 1), 3 if sx > 0.0 else 4)
	# Frontaufbau schräg (zur Scheibe)
	_rb(hull, Vector3(0, deck + 0.5, -4.9), Vector3(3.5, 0.6, 0.9), 0.15, white, 0)
	# Radarbügel mit Radarkuppel und Antenne
	for sx: float in [-1.5, 1.5]:
		hull.add_box(Transform3D(Basis(Vector3.BACK, sx * -0.08), Vector3(sx, deck + 2.15, 0.9)), Vector3(0.22, 1.8, 0.5), white, 0)
	_rb(hull, Vector3(0, deck + 3.05, 0.9), Vector3(3.3, 0.24, 0.6), 0.1, white, 0)
	hull.add_cylinder(Transform3D(Basis(), Vector3(0, deck + 3.17, 0.9)), 0.42, 0.38, 0.22, 16, white, 0)
	hull.add_cylinder(Transform3D(Basis(), Vector3(0.9, deck + 3.17, 0.9)), 0.03, 0.02, 1.3, 6, chrome, 2)
	# Hardtop über dem Cockpit
	_rb(hull, Vector3(0, deck + 2.32, 3.0), Vector3(3.8, 0.14, 4.2), 0.06, white, 0)
	for sx: float in [-1.7, 1.7]:
		hull.add_cylinder(Transform3D(Basis(), Vector3(sx, deck, 4.8)), 0.05, 0.05, 2.3, 8, chrome, 2)
	# Steuerstand: Konsole + Fahrersitz
	_rb(hull, Vector3(-1.05, deck + 0.55, 2.2), Vector3(0.9, 1.1, 0.5), 0.08, white, 0)
	hull.add_box(Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(-1.05, deck + 1.12, 2.1)), Vector3(0.7, 0.04, 0.35), dark, 8)
	_rb(hull, Vector3(-1.05, deck + 0.42, 3.1), Vector3(0.62, 0.16, 0.56), 0.06, cushion, 6)
	_rb(hull, Vector3(-1.05, deck + 0.78, 3.36), Vector3(0.62, 0.6, 0.12), 0.05, cushion, 6, Basis(Vector3.RIGHT, 0.12))
	hull.add_cylinder(Transform3D(Basis(), Vector3(-1.05, deck, 3.1)), 0.08, 0.08, 0.36, 8, chrome, 2)
	# Heck-Sofa (U-Form), Tisch
	_rb(hull, Vector3(0, deck + 0.24, 6.85), Vector3(4.0, 0.48, 0.7), 0.08, white, 0)
	_rb(hull, Vector3(0, deck + 0.52, 6.85), Vector3(3.9, 0.14, 0.66), 0.06, cushion, 6)
	_rb(hull, Vector3(0, deck + 0.85, 7.15), Vector3(3.9, 0.56, 0.14), 0.06, cushion, 6, Basis(Vector3.RIGHT, 0.15))
	for sx: float in [-1.75, 1.75]:
		_rb(hull, Vector3(sx, deck + 0.38, 5.7), Vector3(0.6, 0.62, 1.6), 0.08, cushion, 6)
	hull.add_cylinder(Transform3D(Basis(), Vector3(0, deck, 5.4)), 0.06, 0.06, 0.62, 8, chrome, 2)
	_rb(hull, Vector3(0, deck + 0.64, 5.4), Vector3(1.4, 0.06, 0.9), 0.03, teak.darkened(0.1), 0)
	# Sonnendeck vorne (Polster vor der Frontscheibe)
	_rb(hull, Vector3(0, deck + 0.32, -6.0), Vector3(2.4, 0.22, 1.8), 0.1, cushion, 6)
	_rb(hull, Vector3(0, deck + 0.5, -5.25), Vector3(2.4, 0.3, 0.28), 0.1, cushion, 6, Basis(Vector3.RIGHT, -0.5))
	# Badeplattform am Heck mit Leiter
	hull.add_box(Transform3D(Basis(), Vector3(0, 0.42, 8.55)), Vector3(4.2, 0.14, 1.0), teak, 0)
	for k in range(3):
		hull.add_box(Transform3D(Basis(), Vector3(1.5, 0.2 - k * 0.25, 9.0)), Vector3(0.5, 0.03, 0.06), chrome, 2)
	# Positionslichter, Anker
	hull.add_box(Transform3D(Basis(), Vector3(0, 1.42, -8.25)), Vector3(0.16, 0.12, 0.3), chrome, 2)
	var glass := MeshBuilder.new()
	_glass2(glass, Vector3(-1.75, deck + 0.82, -4.5), Vector3(-1.6, deck + 1.1, -3.95), Vector3(1.6, deck + 1.1, -3.95), Vector3(1.75, deck + 0.82, -4.5))
	_glass2(glass, Vector3(-1.4, deck + 1.1, 2.0), Vector3(-1.4, deck + 2.1, 2.0), Vector3(1.4, deck + 2.1, 2.0), Vector3(1.4, deck + 1.1, 2.0))
	var steer := MeshBuilder.new()
	steer.add_arrays(MeshFactory.torus_arc(0.22, 0.025, TAU, 20, 6).surface_get_arrays(0), Transform3D(), Color(0.85, 0.86, 0.88), 2)
	for k in range(6):
		var a := TAU * k / 6.0
		steer.add_box(Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a), sin(a), 0) * 0.11), Vector3(0.22, 0.02, 0.02), Color(0.85, 0.86, 0.88), 2)
	steer.add_cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, 0)), 0.03, 0.03, 0.3, 6, dark, 8)
	var lod := MeshBuilder.new()
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.6, 0.0)), Vector3(4.6, 1.3, 15.5), white, 0)
	lod.add_box(Transform3D(Basis(), Vector3(0, 0.15, 0.0)), Vector3(4.7, 0.5, 15.6), paint_c, 1)
	lod.add_box(Transform3D(Basis(), Vector3(0, deck + 0.6, -1.4)), Vector3(3.7, 1.2, 6.6), white, 0)
	lod.add_box(Transform3D(Basis(), Vector3(0, deck + 0.68, -1.6)), Vector3(3.76, 0.48, 5.2), dark, 7)
	lod.add_box(Transform3D(Basis(), Vector3(0, deck + 2.32, 3.0)), Vector3(3.8, 0.14, 4.2), white, 0)
	return {"hull": hull, "glass": glass, "steer": steer, "lod": lod}
