class_name BeachGen
extends RefCounted
## Geometrie am Strand (thread-sicher, schreibt nur in MeshBuilder/Listen der CityGeometry):
## Strandpromenade mit Wellenpflaster, Laternen und Bänken, Holzstege über den Sand,
## Sonnenliegen, Schirme, Handtücher, Rettungsschwimmer-Türme, Strandbar, Jetski-Verleih,
## Duschen, Beachvolleyball und Palmen.

const M = preload("res://scripts/city/mesh_builder.gd")

var geo: CityGeometry
var plan: CityPlan
var rng := RandomNumberGenerator.new()


func _init(g: CityGeometry) -> void:
	geo = g
	plan = g.plan
	rng.seed = 5150


func build() -> void:
	_promenade_strip()
	_boardwalks()
	for it in plan.beach_items:
		var xf := Transform3D(Basis(Vector3.UP, float(it["yaw"])), it["pos"])
		match String(it["type"]):
			"lounger":
				_lounger(xf)
			"umbrella":
				_umbrella(xf, it["col"])
			"towel":
				_towel(xf, it["col"])
			"ball":
				_ball(xf, it["col"])
			"bag":
				_bag(xf, it["col"])
			"lifeguard":
				_lifeguard(xf, it["col"])
			"beachbar":
				_beachbar(xf)
			"rental":
				_rental(xf)
			"shower":
				_shower(xf)
			"volley":
				_volley(xf)
			"palm":
				var kind := "palm_%d" % (rng.randi() % 2)
				geo.add_prop(kind, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.1)),
						(it["pos"] as Vector3) - Vector3(0, 0.15, 0)))


# ============================================================================================
# Hilfen
# ============================================================================================

func _mb(pos: Vector3, kind := "city") -> MeshBuilder:
	return geo.get_builder(pos, kind)


func _box(xf: Transform3D, lo: Vector3, hi: Vector3, col: Color, mat := M.MAT_PLAIN, collide := false, kind := "city") -> void:
	var c := (lo + hi) * 0.5
	var wxf := Transform3D(xf.basis, xf * c)
	var size := (hi - lo).abs()
	_mb(xf.origin, kind).add_box(wxf, size, col, mat, rng.randf())
	if collide:
		geo.add_collision_box(xf.origin, wxf, size)


func _rbox(xf: Transform3D, center: Vector3, size: Vector3, radius: float, col: Color, mat := M.MAT_PLAIN, rot := Basis(), kind := "city") -> void:
	_mb(xf.origin, kind).add_rounded_box(xf * Transform3D(rot, center), size, radius, col, mat, rng.randf())


func _cyl(xf: Transform3D, base: Vector3, r0: float, r1: float, h: float, sides: int, col: Color, mat := M.MAT_PLAIN, kind := "city") -> void:
	_mb(xf.origin, kind).add_cylinder(xf * Transform3D(Basis(), base), r0, r1, h, sides, col, mat, rng.randf())


func _label(text: String, xf: Transform3D, size: float, col: Color, neon := false) -> void:
	geo.labels.append({"text": text, "xf": xf, "size": size, "color": col, "outline": true, "neon": neon})


## Waagerechte Fläche mit Kollision (begehbar), Höhe folgt dem Gelände an den Ecken.
func _walk_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, mat: int, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var mb := _mb((a + c) * 0.5)
	var was := mb.collect_faces
	mb.collect_faces = true
	var n := (c - a).cross(b - a)
	if n.y > 0.0:
		mb.add_quad_uv(a, b, c, d, ua, ub, uc, ud, col, mat, 0.0)
	else:
		mb.add_quad_uv(a, d, c, b, ua, ud, uc, ub, col, mat, 0.0)
	mb.collect_faces = was


# ============================================================================================
# Strandpromenade und Holzstege
# ============================================================================================

func _promenade_strip() -> void:
	var z0 := CityLayout.PROMENADE_Z0
	var z1 := CityLayout.PROMENADE_Z1
	var col := Color(0.93, 0.88, 0.8)
	# Stützstellen auf den Rasterlinien des Geländes -> die Fläche liegt überall knapp über dem Boden
	var zs: Array[float] = [z0]
	var zg := ceilf(z0 / CityPlan.CELL) * CityPlan.CELL
	while zg < z1 - 0.05:
		if zg > z0 + 0.05:
			zs.append(zg)
		zg += CityPlan.CELL
	zs.append(z1)
	var xs: Array[float] = [CityLayout.BEACH_X0]
	var xg := ceilf(CityLayout.BEACH_X0 / CityPlan.CELL) * CityPlan.CELL
	while xg < CityLayout.BEACH_X1 - 0.05:
		if xg > CityLayout.BEACH_X0 + 0.05:
			xs.append(xg)
		xg += CityPlan.CELL
	xs.append(CityLayout.BEACH_X1)
	for i in range(xs.size() - 1):
		var xa := xs[i]
		var xb := xs[i + 1]
		for j in range(zs.size() - 1):
			var za := zs[j]
			var zb := zs[j + 1]
			var a := Vector3(xa, _py(xa, za), za)
			var b := Vector3(xb, _py(xb, za), za)
			var c := Vector3(xb, _py(xb, zb), zb)
			var d := Vector3(xa, _py(xa, zb), zb)
			_walk_quad(a, b, c, d, col, M.MAT_STRIPES, Vector2(xa, za), Vector2(xb, za), Vector2(xb, zb), Vector2(xa, zb))
		# Kante zum Sand (Bordstein) mit Schürze
		var ya := _py(xa, z1)
		var yb := _py(xb, z1)
		var mb := _mb(Vector3(xa, ya, z1))
		mb.add_quad(Vector3(xa, ya, z1), Vector3(xa, ya - 0.8, z1), Vector3(xb, yb - 0.8, z1), Vector3(xb, yb, z1), Color(0.85, 0.82, 0.76), M.MAT_CONCRETE)
		mb.add_box(Transform3D(Basis(), Vector3((xa + xb) * 0.5, (ya + yb) * 0.5 + 0.08, z1 - 0.15)), Vector3(xb - xa, 0.16, 0.3), Color(0.96, 0.95, 0.92), M.MAT_CONCRETE)
	# Laternen und Bänke mit Blick aufs Meer
	var lx := CityLayout.BEACH_X0 + 8.0
	var k := 0
	while lx < CityLayout.BEACH_X1 - 4.0:
		if k % 2 == 0:
			geo.lamps.append(Transform3D(Basis(Vector3.UP, PI), Vector3(lx, _py(lx, z0 + 1.2), z0 + 1.2)))
		else:
			geo.add_prop("bench", Transform3D(Basis(), Vector3(lx, _py(lx, z1 - 1.1), z1 - 1.1)))
		lx += 16.0
		k += 1


## Höhe der Promenadenfläche: Gelände (an Rasterpunkten exakt) + 7 cm, nie unter Gehweghöhe am Boulevard.
func _py(x: float, z: float) -> float:
	return plan.height_at(x, z) + 0.07


func _strip_y(x: float, z0: float, z1: float) -> float:
	return maxf(plan.height_at(x, z0), plan.height_at(x, z1)) + 0.06


func _boardwalks() -> void:
	for bx: float in [-98.0, 8.0, 112.0, 222.0]:
		var z := CityLayout.PROMENADE_Z1
		var z_end := 452.0
		var w := 1.1
		while z < z_end:
			var zn := minf(z + 2.0, z_end)
			var ya := plan.height_at(bx, z) + 0.12
			var yb := plan.height_at(bx, zn) + 0.12
			_walk_quad(Vector3(bx - w, ya, z), Vector3(bx + w, ya, z), Vector3(bx + w, yb, zn), Vector3(bx - w, yb, zn),
					Color(0.72, 0.55, 0.38), M.MAT_WOOD_FLOOR, Vector2(bx - w, z), Vector2(bx + w, z), Vector2(bx + w, zn), Vector2(bx - w, zn))
			# Seitenbretter
			var mb := _mb(Vector3(bx, ya, z))
			for sx: float in [-1.0, 1.0]:
				mb.add_box(Transform3D(Basis(), Vector3(bx + sx * (w + 0.04), (ya + yb) * 0.5 - 0.06, (z + zn) * 0.5)), Vector3(0.08, 0.2, zn - z), Color(0.6, 0.45, 0.3), M.MAT_PLAIN)
			z = zn


# ============================================================================================
# Strandmöbel
# ============================================================================================

## Sonnenliege: lokale +z = Kopfende mit Rückenlehne.
func _lounger(xf: Transform3D) -> void:
	var white := Color(0.97, 0.97, 0.95)
	var cushion := Color(0.3, 0.68, 0.85) if rng.randf() < 0.5 else Color(0.98, 0.95, 0.9)
	var frame := Color(0.62, 0.46, 0.32)
	_box(xf, Vector3(-0.33, 0.24, -0.98), Vector3(0.33, 0.32, 0.35), frame, M.MAT_PLAIN, true)
	_rbox(xf, Vector3(0, 0.36, -0.32), Vector3(0.6, 0.07, 1.28), 0.03, cushion, M.MAT_FABRIC)
	var back := Basis(Vector3.RIGHT, -0.75)
	_rbox(xf, Vector3(0, 0.55, 0.62), Vector3(0.6, 0.07, 0.72), 0.03, cushion, M.MAT_FABRIC, back)
	_box(xf, Vector3(-0.33, 0.24, 0.3), Vector3(0.33, 0.3, 0.98), frame)
	for sx: float in [-0.29, 0.29]:
		for sz: float in [-0.9, 0.9]:
			_box(xf, Vector3(sx - 0.035, 0.0, sz - 0.035), Vector3(sx + 0.035, 0.26, sz + 0.035), white)


func _umbrella(xf: Transform3D, col: Color) -> void:
	var white := Color(0.98, 0.97, 0.94)
	_cyl(xf, Vector3(0, -0.3, 0), 0.04, 0.035, 2.65, 6, white, M.MAT_PLAIN)
	# Schirm: achteckiger Kegel mit abwechselnden Bahnen
	var mb := _mb(xf.origin)
	var top := xf * Vector3(0, 2.62, 0)
	var r := 1.55
	var y_rim := 2.12
	for i in range(8):
		var a0 := TAU * i / 8.0
		var a1 := TAU * (i + 1) / 8.0
		var p0 := xf * Vector3(cos(a0) * r, y_rim, sin(a0) * r)
		var p1 := xf * Vector3(cos(a1) * r, y_rim, sin(a1) * r)
		var c := col if i % 2 == 0 else white
		mb.add_tri(top, p1, p0, c, M.MAT_FABRIC)
		mb.add_tri(top, p0, p1, c.darkened(0.15), M.MAT_FABRIC)
		# Volant am Rand
		var q0 := p0 - Vector3(0, 0.16, 0)
		var q1 := p1 - Vector3(0, 0.16, 0)
		mb.add_quad(p0, p1, q1, q0, c, M.MAT_FABRIC)
		mb.add_quad(p0, q0, q1, p1, c, M.MAT_FABRIC)
	geo.add_collision_box(xf.origin, Transform3D(xf.basis, xf * Vector3(0, 1.0, 0)), Vector3(0.12, 2.0, 0.12))


func _towel(xf: Transform3D, col: Color) -> void:
	var mb := _mb(xf.origin, "detail")
	var stripe := col.lerp(Color(1, 1, 1), 0.75)
	var n := 5
	for i in range(n):
		var z0 := -0.9 + 1.8 * i / n
		var z1 := -0.9 + 1.8 * (i + 1) / n
		var c := col if i % 2 == 0 else stripe
		var a := xf * Vector3(-0.45, 0.03, z0)
		var b := xf * Vector3(0.45, 0.03, z0)
		var cc := xf * Vector3(0.45, 0.03, z1)
		var d := xf * Vector3(-0.45, 0.03, z1)
		mb.add_quad(a, d, cc, b, c, M.MAT_FABRIC)


func _ball(xf: Transform3D, col: Color) -> void:
	var mb := _mb(xf.origin, "detail")
	mb.add_blob(Transform3D(Basis(), xf.origin + Vector3(0, 0.2, 0)), 0.2, Vector3.ONE, 4242, col, M.MAT_GLOSSY)
	mb.add_box(Transform3D(Basis(Vector3.FORWARD, 0.6), xf.origin + Vector3(0, 0.2, 0)), Vector3(0.41, 0.06, 0.41), Color(1, 1, 1), M.MAT_GLOSSY)


func _bag(xf: Transform3D, col: Color) -> void:
	_rbox(xf, Vector3(0, 0.2, 0), Vector3(0.45, 0.38, 0.2), 0.06, col, M.MAT_FABRIC, Basis(), "detail")
	_box(xf, Vector3(-0.15, 0.38, -0.02), Vector3(0.15, 0.5, 0.02), col.darkened(0.2), M.MAT_FABRIC, false, "detail")


## Rettungsschwimmer-Turm im Miami-Stil: bunte Hütte auf Stelzen mit Rampe und Fahne.
func _lifeguard(xf: Transform3D, col: Color) -> void:
	var white := Color(0.98, 0.98, 0.96)
	var wood := Color(0.7, 0.55, 0.4)
	var deck_y := 2.1
	for sx: float in [-1.2, 1.2]:
		for sz: float in [-1.2, 1.2]:
			_box(xf, Vector3(sx - 0.1, -0.4, sz - 0.1), Vector3(sx + 0.1, deck_y, sz + 0.1), white, M.MAT_PLAIN, true)
	_box(xf, Vector3(-1.6, deck_y, -1.6), Vector3(1.6, deck_y + 0.16, 1.9), wood, M.MAT_WOOD_FLOOR, true)
	# Hütte
	_box(xf, Vector3(-1.25, deck_y + 0.16, -1.3), Vector3(1.25, deck_y + 2.2, 0.9), col, M.MAT_PLASTER, true)
	# Fenster (Front zum Meer = lokale -z, da yaw = PI)
	_box(xf, Vector3(-1.0, deck_y + 1.1, -1.34), Vector3(1.0, deck_y + 1.85, -1.29), Color(0.2, 0.3, 0.42), M.MAT_GLOSSY)
	for sx: float in [-1.29, 1.29]:
		_box(xf, Vector3(sx - 0.03, deck_y + 1.1, -0.9), Vector3(sx + 0.03, deck_y + 1.85, 0.4), Color(0.2, 0.3, 0.42), M.MAT_GLOSSY)
	_box(xf, Vector3(-1.35, deck_y + 2.2, -1.5), Vector3(1.35, deck_y + 2.4, 1.1), white, M.MAT_PLAIN)
	_box(xf, Vector3(-1.45, deck_y + 0.95, -1.42), Vector3(1.45, deck_y + 1.03, -1.3), white)
	# Geländer vorne
	_box(xf, Vector3(-1.6, deck_y + 0.16, -1.62), Vector3(1.6, deck_y + 0.95, -1.55), white)
	# Rampe nach hinten (zur Promenade)
	var ramp := Basis(Vector3.RIGHT, -0.62)
	_rbox(xf, Vector3(0.0, deck_y * 0.5, 3.35), Vector3(1.0, 0.1, 3.7), 0.02, wood, M.MAT_WOOD_FLOOR, ramp)
	var rxf := xf * Transform3D(ramp, Vector3(0.0, deck_y * 0.5, 3.35))
	geo.add_collision_box(xf.origin, rxf, Vector3(1.0, 0.1, 3.7))
	# Fahne (rot-gelb) und Rettungsring
	_cyl(xf, Vector3(1.4, deck_y + 2.4, 0.9), 0.03, 0.03, 1.8, 6, white)
	_box(xf, Vector3(1.43, deck_y + 3.55, 0.88), Vector3(2.2, deck_y + 4.1, 0.92), Color(0.95, 0.25, 0.2))
	_box(xf, Vector3(1.43, deck_y + 3.55, 0.88), Vector3(1.8, deck_y + 3.83, 0.925), Color(1.0, 0.85, 0.2))
	_mb(xf.origin).add_arrays(MeshFactory.torus_arc(0.3, 0.07, TAU, 16, 6).surface_get_arrays(0),
			xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, deck_y + 0.6, -1.66)), Color(0.98, 0.4, 0.3), M.MAT_GLOSSY)


## Strandbar "Flamingo": Holztheke mit Strohdach, Barhocker, Lichterkette, Schild.
func _beachbar(xf: Transform3D) -> void:
	var wood := Color(0.66, 0.48, 0.32)
	var straw := Color(0.86, 0.72, 0.42)
	var pink := Color(0.98, 0.45, 0.6)
	# Plattform
	_box(xf, Vector3(-6.0, -0.4, -4.0), Vector3(6.0, 0.25, 4.0), wood.darkened(0.1), M.MAT_WOOD_FLOOR, true)
	# Theke (U-Form), Front zum Meer
	_box(xf, Vector3(-3.6, 0.25, -1.2), Vector3(3.6, 1.35, -0.6), wood, M.MAT_SIDING, true)
	_box(xf, Vector3(-3.6, 0.25, -0.6), Vector3(-3.0, 1.35, 1.6), wood, M.MAT_SIDING, true)
	_box(xf, Vector3(3.0, 0.25, -0.6), Vector3(3.6, 1.35, 1.6), wood, M.MAT_SIDING, true)
	_box(xf, Vector3(-3.75, 1.35, -1.35), Vector3(3.75, 1.45, -0.5), Color(0.95, 0.93, 0.88), M.MAT_PLAIN)
	# Regal mit Flaschen hinten
	_box(xf, Vector3(-2.8, 0.25, 1.4), Vector3(2.8, 2.0, 1.7), wood.darkened(0.2), M.MAT_PLAIN, true)
	var bottle_cols := [Color(0.3, 0.7, 0.4), Color(0.6, 0.35, 0.2), Color(0.35, 0.5, 0.85), Color(0.95, 0.85, 0.4)]
	for i in range(14):
		_cyl(xf, Vector3(-2.5 + i * 0.38, 1.25, 1.45), 0.05, 0.03, 0.32, 6, bottle_cols[i % 4], M.MAT_GLOSSY, "detail")
	# Pfosten + Strohdach
	for sx: float in [-3.9, 3.9]:
		for sz: float in [-1.6, 1.9]:
			_cyl(xf, Vector3(sx, 0.25, sz), 0.12, 0.1, 2.8, 8, wood, M.MAT_PLAIN)
			geo.add_collision_box(xf.origin, Transform3D(xf.basis, xf * Vector3(sx, 1.6, sz)), Vector3(0.22, 2.7, 0.22))
	for side: float in [-1.0, 1.0]:
		var rb := Basis(Vector3.RIGHT, side * 0.42)
		_rbox(xf, Vector3(0, 3.3, 0.15 + side * 1.35), Vector3(9.2, 0.22, 3.4), 0.1, straw, M.MAT_FABRIC, rb)
	_box(xf, Vector3(-4.6, 2.98, -2.3), Vector3(4.6, 3.06, 2.6), straw.darkened(0.15), M.MAT_FABRIC)
	# Barhocker vor der Theke
	for i in range(6):
		var bx := -2.75 + i * 1.1
		_cyl(xf, Vector3(bx, 0.25, -1.75), 0.05, 0.05, 0.7, 6, Color(0.85, 0.85, 0.88), M.MAT_METAL)
		_cyl(xf, Vector3(bx, 0.95, -1.75), 0.22, 0.22, 0.08, 10, pink, M.MAT_GLOSSY)
	# Lichterkette
	for i in range(12):
		var lx := -4.4 + i * 0.8
		_mb(xf.origin, "detail").add_blob(xf * Transform3D(Basis(), Vector3(lx, 2.85 - 0.12 * sin(float(i % 6) / 5.0 * PI), -2.4)),
				0.07, Vector3.ONE, 77, [Color(1, 0.8, 0.4), Color(1, 0.5, 0.6), Color(0.6, 0.9, 1.0)][i % 3], M.MAT_LAMP)
	# Tische mit Schirmen davor
	for tx: float in [-4.5, 4.5]:
		var txf := xf * Transform3D(Basis(), Vector3(tx, 0.25, -3.0))
		_cyl(txf, Vector3.ZERO, 0.05, 0.05, 0.75, 6, Color(0.9, 0.9, 0.9), M.MAT_METAL)
		_cyl(txf, Vector3(0, 0.75, 0), 0.5, 0.5, 0.05, 12, Color(0.98, 0.98, 0.96), M.MAT_PLAIN)
	_label("Strandbar Flamingo", xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.95, -2.45)), 1.4, pink, true)
	geo.lights.append({"pos": xf * Vector3(0, 2.6, 0), "energy": 1.6, "range": 10.0, "kind": "shop", "building": -1})


## Jetski-Verleih: kleine blaue Hütte mit Schild, Schwimmwesten und Bojen.
func _rental(xf: Transform3D) -> void:
	var blue := Color(0.25, 0.62, 0.95)
	var white := Color(0.98, 0.98, 0.96)
	_box(xf, Vector3(-3.0, -0.4, -2.2), Vector3(3.0, 0.2, 2.4), Color(0.66, 0.5, 0.36), M.MAT_WOOD_FLOOR, true)
	_box(xf, Vector3(-2.4, 0.2, -0.4), Vector3(2.4, 2.7, 2.2), blue, M.MAT_SIDING, true)
	_box(xf, Vector3(-1.6, 1.0, -0.44), Vector3(1.6, 2.1, -0.38), Color(0.2, 0.3, 0.42), M.MAT_GLOSSY)
	_box(xf, Vector3(-2.7, 2.7, -1.4), Vector3(2.7, 2.9, 2.5), white)
	_box(xf, Vector3(-1.9, 0.95, -1.0), Vector3(1.9, 1.05, -0.4), white)
	# Schwimmwesten
	for i in range(5):
		_rbox(xf, Vector3(-2.2 + i * 0.32, 1.35, -0.48), Vector3(0.26, 0.4, 0.1), 0.05, Color(1.0, 0.5, 0.15), M.MAT_FABRIC, Basis(), "detail")
	# Bojen
	for i in range(3):
		_mb(xf.origin, "detail").add_blob(xf * Transform3D(Basis(), Vector3(2.4 + i * 0.5, 0.45, -1.6)), 0.25, Vector3.ONE, 31 + i,
				[Color(1, 0.35, 0.25), Color(1, 0.85, 0.2), white][i], M.MAT_GLOSSY)
	_label("Jetski-Verleih", xf * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 3.25, -1.45)), 1.2, Color(1.0, 0.95, 0.6), false)


func _shower(xf: Transform3D) -> void:
	var steel := Color(0.82, 0.84, 0.88)
	_box(xf, Vector3(-0.7, -0.2, -0.7), Vector3(0.7, 0.12, 0.7), Color(0.7, 0.55, 0.4), M.MAT_WOOD_FLOOR, true)
	_cyl(xf, Vector3(0, 0.12, 0), 0.07, 0.07, 2.4, 8, steel, M.MAT_METAL)
	_box(xf, Vector3(-0.04, 2.38, -0.04), Vector3(0.04, 2.44, 0.45), steel, M.MAT_METAL)
	_cyl(xf, Vector3(0, 2.3, 0.45), 0.12, 0.05, 0.1, 10, steel, M.MAT_METAL)
	geo.add_collision_box(xf.origin, Transform3D(xf.basis, xf * Vector3(0, 1.2, 0)), Vector3(0.16, 2.4, 0.16))


func _volley(xf: Transform3D) -> void:
	var white := Color(0.98, 0.98, 0.96)
	for sx: float in [-4.8, 4.8]:
		_cyl(xf, Vector3(sx, -0.3, 0), 0.07, 0.07, 2.85, 8, Color(0.95, 0.85, 0.3), M.MAT_GLOSSY)
		geo.add_collision_box(xf.origin, Transform3D(xf.basis, xf * Vector3(sx, 1.2, 0)), Vector3(0.16, 2.5, 0.16))
	_box(xf, Vector3(-4.75, 1.55, -0.02), Vector3(4.75, 2.45, 0.02), Color(0.15, 0.15, 0.18), M.MAT_FABRIC, false, "detail")
	_box(xf, Vector3(-4.75, 2.4, -0.03), Vector3(4.75, 2.48, 0.03), white, M.MAT_FABRIC)
	# Spielfeld-Linien
	for line in [[Vector3(-4.5, 0, -8.0), Vector3(4.5, 0, -7.9)], [Vector3(-4.5, 0, 7.9), Vector3(4.5, 0, 8.0)],
			[Vector3(-4.5, 0, -8.0), Vector3(-4.4, 0, 8.0)], [Vector3(4.4, 0, -8.0), Vector3(4.5, 0, 8.0)]]:
		var lo: Vector3 = line[0]
		var hi: Vector3 = line[1]
		var c := (lo + hi) * 0.5
		var y := plan.height_at((xf * c).x, (xf * c).z) - xf.origin.y + 0.03
		_box(xf, Vector3(lo.x, y, lo.z), Vector3(hi.x, y + 0.02, hi.z), Color(0.3, 0.55, 0.9), M.MAT_FABRIC, false, "detail")
	_mb(xf.origin, "detail").add_blob(xf * Transform3D(Basis(), Vector3(1.5, 0.12, 3.0)), 0.12, Vector3.ONE, 99, Color(1, 0.95, 0.85), M.MAT_GLOSSY)
