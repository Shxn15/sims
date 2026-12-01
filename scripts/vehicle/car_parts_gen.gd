class_name CarPartsGen
extends RefCounted
## Anbau- und Tuningteile der Autos: Reifen (mit Profil), Felgen (10 Designs), Bremsen, Lenkrad,
## Sitze (Standard/Sport/Luxus) und die Varianten für Motorhaube, Front- und Heckschürze, Spoiler,
## Seitenschweller sowie Neon-Röhren. Meshes werden je Typ/Variante einmal erzeugt und geteilt.

const B := preload("res://scripts/vehicle/car_body_gen.gd")
const WHITE := Color(1, 1, 1)
const BLACK := Color(0.06, 0.06, 0.07)

static var _cache := {}


static func cached(key: String, maker: Callable) -> Mesh:
	if not _cache.has(key):
		_cache[key] = maker.call()
	return _cache[key]


# ============================================================================================
# Räder (lokal: Achse = X, Außenseite = +X, Mitte im Ursprung)
# ============================================================================================

static func rim_ratio(kind: String) -> float:
	match kind:
		"sports", "super":
			return 0.72
		"pickup":
			return 0.68
	return 0.64


## Rotationskörper um die X-Achse aus Profil [(r, x), ...]
static func _lathe(mb: MeshBuilder, prof: Array, segs: int, col_f: Callable, mat: int, uv_r: float) -> void:
	var base := mb.verts.size()
	var n := prof.size()
	for i in range(segs + 1):
		var a := TAU * float(i) / segs
		var ca := cos(a)
		var sa := sin(a)
		for k in range(n):
			var pr: Vector2 = prof[k]
			var p := Vector3(pr.y, pr.x * ca, pr.x * sa)
			# Normale aus dem Profil (Ableitung)
			var pa: Vector2 = prof[maxi(k - 1, 0)]
			var pb: Vector2 = prof[mini(k + 1, n - 1)]
			var d := pb - pa
			var n2 := Vector2(-d.y, d.x).normalized()      # (r, x)-Ebene
			var nn := Vector3(n2.y, n2.x * ca, n2.x * sa)
			if nn.dot(Vector3(0, ca, sa)) < -0.0001 and absf(n2.x) > 0.2:
				nn = -nn
			mb.add_vertex(p, nn.normalized(), col_f.call(k), Vector2(a * uv_r, pr.y), Vector2(mat, 0.0))
	for i in range(segs):
		for k in range(n - 1):
			var i0 := base + i * n + k
			var i1 := i0 + n
			var a: Vector3 = mb.verts[i0]
			var b: Vector3 = mb.verts[i0 + 1]
			var c: Vector3 = mb.verts[i1 + 1]
			var fn := (c - a).cross(b - a)
			var want: Vector3 = mb.normals[i0] + mb.normals[i0 + 1]
			if fn.dot(want) >= 0.0:
				mb.indices.append_array([i0, i0 + 1, i1 + 1, i0, i1 + 1, i1])
			else:
				mb.indices.append_array([i0, i1 + 1, i0 + 1, i0, i1, i1 + 1])


static func tire_mesh(r: float, w: float, rim_r: float) -> Mesh:
	return cached("tire_%.3f_%.3f_%.3f" % [r, w, rim_r], func() -> Mesh:
		var mb := MeshBuilder.new()
		var hw := w * 0.5
		var prof := [
			Vector2(rim_r + 0.004, hw - 0.012), Vector2(rim_r + 0.02, hw + 0.002), Vector2((rim_r + r) * 0.5, hw + 0.012),
			Vector2(r - 0.045, hw + 0.006), Vector2(r - 0.014, hw - 0.012), Vector2(r, hw - 0.04), Vector2(r, 0.0),
			Vector2(r, -hw + 0.04), Vector2(r - 0.014, -hw + 0.012), Vector2(r - 0.045, -hw - 0.006),
			Vector2((rim_r + r) * 0.5, -hw - 0.012), Vector2(rim_r + 0.02, -hw - 0.002), Vector2(rim_r + 0.004, -hw + 0.012)]
		var tread := func(k: int) -> Color: return Color(0.1, 1.0 if k >= 5 and k <= 7 else 0.0, 0.0)
		_lathe(mb, prof, 40, tread, B.TIRE, r)
		return mb.commit())


static func _spoke(mb: MeshBuilder, a: float, r0: float, r1: float, x0: float, x1: float, w0: float, w1: float, t: float, mat: int, col := WHITE,
		twist := 0.0) -> void:
	var dir := Vector3(0, cos(a), sin(a))
	var tan := Vector3(0, -sin(a), cos(a))
	var tw0 := tan.rotated(dir, twist)
	var tw1 := tw0
	var p0 := Vector3(x0, 0, 0) + dir * r0
	var p1 := Vector3(x1, 0, 0) + dir * r1
	var ax := Vector3.RIGHT * (t * 0.5)
	var c := [p0 - tw0 * w0 * 0.5, p0 + tw0 * w0 * 0.5, p1 + tw1 * w1 * 0.5, p1 - tw1 * w1 * 0.5]
	# Vorderseite, Rückseite, Seiten
	B.quad_dir_s(mb, c[0] + ax, c[1] + ax, c[2] + ax, c[3] + ax, Vector3.RIGHT, col, mat)
	B.quad_dir_s(mb, c[0] - ax, c[1] - ax, c[2] - ax, c[3] - ax, Vector3.LEFT, col.darkened(0.3), mat)
	B.quad_dir_s(mb, c[0] + ax, c[3] + ax, c[3] - ax, c[0] - ax, -tw0, col.darkened(0.1), mat)
	B.quad_dir_s(mb, c[1] + ax, c[2] + ax, c[2] - ax, c[1] - ax, tw0, col.darkened(0.1), mat)


## Felge: design 0..9, r = Felgenradius, w = Reifenbreite
static func rim_mesh(design: int, r: float, w: float) -> Mesh:
	return cached("rim_%d_%.3f_%.3f" % [design, r, w], func() -> Mesh:
		var mb := MeshBuilder.new()
		var hw := w * 0.5
		var face := hw - 0.02
		var dish := 0.0
		var lip := 0.016
		if design == 5:
			dish = 0.07
			lip = 0.04
		elif design == 6:
			dish = 0.035
		# Felgenbett (innen sichtbar) und Felgenhorn
		var barrel := [Vector2(r - lip, face + 0.006), Vector2(r + 0.006, face + 0.004), Vector2(r + 0.008, face - 0.01), Vector2(r - 0.004, face - 0.02),
			Vector2(r - 0.02, face - 0.03), Vector2(r - 0.02, -hw + 0.03), Vector2(r, -hw + 0.01)]
		_lathe(mb, barrel, 36, func(_k: int) -> Color: return WHITE, B.RIM, r)
		var inner := [Vector2(r - 0.022, face - 0.03), Vector2(r - 0.022, -hw + 0.03)]
		_lathe(mb, inner, 24, func(_k: int) -> Color: return Color(0.35, 0.35, 0.35), B.RIM, r)
		if lip > 0.02:
			# breites poliertes Bett (Tiefbett)
			var lp := [Vector2(r - lip, face + 0.004), Vector2(r - lip + 0.004, face - dish), Vector2(r - lip - 0.004, face - dish - 0.004)]
			_lathe(mb, lp, 36, func(_k: int) -> Color: return WHITE, B.CHROME, r)
		var fx := face - dish
		var hub_r := r * 0.24
		match design:
			0:  # Serie: 5 breite Speichen
				for k in range(5):
					_spoke(mb, TAU * k / 5.0, hub_r * 0.8, r - lip, fx + 0.012, fx, 0.075, 0.1, 0.03, B.RIM)
			1:  # Fünfstern: Doppelspeichen
				for k in range(5):
					for o: float in [-0.12, 0.12]:
						_spoke(mb, TAU * k / 5.0 + o, hub_r * 0.85, r - lip, fx + 0.014, fx, 0.035, 0.035, 0.026, B.RIM)
			2:  # Vielspeiche
				for k in range(10):
					_spoke(mb, TAU * k / 10.0, hub_r * 0.85, r - lip, fx + 0.01, fx, 0.026, 0.03, 0.022, B.RIM)
			3:  # Kreuzspeiche (Mesh)
				for k in range(8):
					var a := TAU * k / 8.0
					_spoke(mb, a, hub_r * 0.85, r - lip, fx + 0.012, fx, 0.03, 0.03, 0.022, B.RIM)
					var mid := (hub_r + r) * 0.55
					_spoke(mb, a + 0.25, mid, r - lip, fx + 0.004, fx, 0.016, 0.016, 0.016, B.RIM, WHITE, 0.0)
					_spoke(mb, a - 0.25, mid, r - lip, fx + 0.004, fx, 0.016, 0.016, 0.016, B.RIM, WHITE, 0.0)
				var ring := [Vector2(r * 0.58, fx + 0.006), Vector2(r * 0.6, fx + 0.006)]
				_lathe(mb, ring, 32, func(_k: int) -> Color: return WHITE, B.RIM, r)
			4:  # Turbine: gedrehte Schaufeln
				for k in range(12):
					_spoke(mb, TAU * k / 12.0, hub_r * 0.9, r - lip, fx + 0.01, fx, 0.05, 0.07, 0.012, B.RIM, WHITE, 0.6)
			5:  # Tiefbett: 6 Speichen tief innen
				for k in range(6):
					_spoke(mb, TAU * k / 6.0, hub_r * 0.85, r - lip + 0.004, fx + 0.01, fx, 0.06, 0.05, 0.03, B.RIM)
			6:  # Monoblock: 6 gegabelte, konkave Speichen
				for k in range(6):
					var a := TAU * k / 6.0
					_spoke(mb, a, hub_r * 0.85, r * 0.62, fx + 0.03, fx + 0.012, 0.07, 0.06, 0.03, B.RIM)
					for o: float in [-0.13, 0.13]:
						_spoke(mb, a + o * 0.4, r * 0.58, r - lip, fx + 0.014, fx, 0.034, 0.04, 0.026, B.RIM, WHITE, 0.0)
			7:  # Offroad: Scheibe mit Löchern + Beadlock-Ring mit Schrauben
				var disc := [Vector2(hub_r, fx + 0.008), Vector2(r - lip, fx)]
				_lathe(mb, disc, 32, func(_k: int) -> Color: return WHITE, B.RIM, r)
				for k in range(8):
					var a := TAU * (k + 0.5) / 8.0
					var c := Vector3(fx + 0.01, cos(a) * r * 0.6, sin(a) * r * 0.6)
					mb.add_cylinder(Transform3D(Basis(Vector3.BACK, -PI * 0.5), c), r * 0.14, r * 0.14, 0.004, 10, Color(0.02, 0.02, 0.02), B.PLAIN)
				var br := [Vector2(r - 0.035, face + 0.012), Vector2(r + 0.01, face + 0.012)]
				_lathe(mb, br, 36, func(_k: int) -> Color: return Color(0.25, 0.25, 0.27), B.RIM, r)
				for k in range(20):
					var a := TAU * k / 20.0
					mb.add_box(Transform3D(Basis(), Vector3(face + 0.016, cos(a) * (r - 0.012), sin(a) * (r - 0.012))), Vector3(0.01, 0.012, 0.012), Color(0.8, 0.8, 0.82), B.CHROME)
			8:  # Stahlfelge mit Radkappe
				var disc := [Vector2(hub_r, fx + 0.004), Vector2(r * 0.75, fx + 0.012), Vector2(r - lip, fx - 0.004)]
				_lathe(mb, disc, 32, func(_k: int) -> Color: return Color(0.5, 0.5, 0.52), B.RIM, r)
				for k in range(8):
					var a := TAU * (k + 0.5) / 8.0
					var c := Vector3(fx + 0.012, cos(a) * r * 0.62, sin(a) * r * 0.62)
					mb.add_box(Transform3D(Basis(Vector3.RIGHT, a), c), Vector3(0.004, 0.04, 0.02), Color(0.02, 0.02, 0.02), B.PLAIN)
				var cap := [Vector2(0.0, fx + 0.05), Vector2(r * 0.3, fx + 0.04), Vector2(r * 0.42, fx + 0.016)]
				_lathe(mb, cap, 24, func(_k: int) -> Color: return WHITE, B.CHROME, r)
			9:  # Y-Speiche
				for k in range(5):
					var a := TAU * k / 5.0
					_spoke(mb, a, hub_r * 0.85, r * 0.55, fx + 0.016, fx + 0.008, 0.055, 0.05, 0.028, B.RIM)
					for o: float in [-0.2, 0.2]:
						_spoke(mb, a + o * 0.55, r * 0.52, r - lip, fx + 0.008, fx, 0.03, 0.036, 0.026, B.RIM)
		# Nabe mit Radmuttern und Emblem
		if design != 8:
			var hub := [Vector2(0.0, fx + 0.03), Vector2(hub_r * 0.6, fx + 0.028), Vector2(hub_r, fx + 0.016), Vector2(hub_r * 1.02, fx)]
			_lathe(mb, hub, 20, func(_k: int) -> Color: return WHITE, B.RIM, r)
			for k in range(5):
				var a := TAU * k / 5.0
				mb.add_cylinder(Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(fx + 0.02, cos(a) * hub_r * 0.62, sin(a) * hub_r * 0.62)),
						0.009, 0.009, 0.016, 6, Color(0.85, 0.85, 0.87), B.CHROME)
			mb.add_cylinder(Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(fx + 0.03, 0, 0)), hub_r * 0.4, hub_r * 0.4, 0.006, 14, Color(0.95, 0.75, 0.2), B.CHROME)
		return mb.commit())


## Bremsscheibe (dreht mit) und Bremssattel (fest), Größe je Bremsenstufe
static func disc_mesh(rim_r: float, level: int) -> Mesh:
	return cached("disc_%.3f_%d" % [rim_r, level], func() -> Mesh:
		var mb := MeshBuilder.new()
		var dr := rim_r * (0.68 + 0.05 * level)
		var prof := [Vector2(dr * 0.45, 0.012), Vector2(dr, 0.012), Vector2(dr, -0.012), Vector2(dr * 0.45, -0.012)]
		_lathe(mb, prof, 28, func(_k: int) -> Color: return WHITE, B.DISC, dr)
		var hat := [Vector2(0.0, 0.03), Vector2(dr * 0.42, 0.03), Vector2(dr * 0.46, 0.012)]
		_lathe(mb, hat, 16, func(_k: int) -> Color: return Color(0.3, 0.3, 0.32), B.PLAIN, dr)
		for i in range(mb.verts.size()):
			var v := mb.verts[i]
			mb.uvs[i] = Vector2(v.y, v.z)
		return mb.commit())


static func caliper_mesh(rim_r: float, level: int) -> Mesh:
	return cached("caliper_%.3f_%d" % [rim_r, level], func() -> Mesh:
		var mb := MeshBuilder.new()
		var dr := rim_r * (0.68 + 0.05 * level)
		var a := -0.9                 # oben hinten
		var c := Vector3(0.0, cos(a) * dr * 0.86, sin(a) * dr * 0.86)
		var rot := Basis(Vector3.RIGHT, a)
		mb.add_rounded_box(Transform3D(rot, c), Vector3(0.07 + 0.01 * level, dr * 0.32, 0.14 + 0.03 * level), 0.02, WHITE, B.CALIPER)
		return mb.commit())


# ============================================================================================
# Lenkrad
# ============================================================================================

static func steering_mesh() -> Mesh:
	return cached("steering", func() -> Mesh:
		var dark := Color(0.08, 0.08, 0.09)
		var sw := MeshBuilder.new()
		sw.add_arrays(MeshFactory.torus_arc(0.175, 0.024, TAU, 28, 8).surface_get_arrays(0), Transform3D(), dark, B.PLASTIC)
		for a: float in [PI * 0.5, -PI * 0.5, PI]:
			var d := Vector3(cos(a), sin(a), 0.0)
			sw.add_box(Transform3D(Basis(Vector3.BACK, a), d * 0.1), Vector3(0.16, 0.03, 0.025), dark, B.PLASTIC)
		sw.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, -0.02)), 0.065, 0.06, 0.05, 16, dark, B.PLASTIC)
		sw.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0.032)), 0.022, 0.022, 0.006, 12, Color(0.9, 0.9, 0.92), B.CHROME)
		sw.add_cylinder(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0, -0.02)), 0.03, 0.035, 0.28, 8, dark, B.PLASTIC)
		return sw.commit())


# ============================================================================================
# Sitze (Auto-Koordinaten, wird mit finish_builder gemeinsam mit dem Innenraum fertiggestellt)
# ============================================================================================

static func seats_builder(kind: String, style: int) -> MeshBuilder:
	var mb := MeshBuilder.new()
	var spec: Dictionary = CarModel.SPECS[kind]
	var seats: Array = spec["seats"]
	var rows := {}
	for st in seats:
		var hip: Vector3 = st[0]
		var key := snappedf(hip.z, 0.05)
		if not rows.has(key):
			rows[key] = []
		rows[key].append(hip)
	var keys := rows.keys()
	keys.sort()
	var front := true
	for key in keys:
		var hips: Array = rows[key]
		if front:
			for hip: Vector3 in hips:
				_front_seat(mb, hip, style, kind)
		else:
			var x0 := INF
			var x1 := -INF
			for hip: Vector3 in hips:
				x0 = minf(x0, hip.x)
				x1 = maxf(x1, hip.x)
			_bench(mb, hips[0], x0 - 0.27, x1 + 0.27, style)
		front = false
	return mb


static func _front_seat(mb: MeshBuilder, hip: Vector3, style: int, kind: String) -> void:
	var rec := 0.2 if kind != "sports" and kind != "super" else 0.32
	var back := Basis(Vector3.RIGHT, rec)
	var trim := Color(0.8, 0.8, 0.8)
	# Sockel
	mb.add_box(Transform3D(Basis(), hip + Vector3(0, -0.24, 0.0)), Vector3(0.34, 0.1, 0.4), BLACK, B.PLASTIC)
	match style:
		1:  # Sportsitz (Schale mit Wangen, integrierte Kopfstütze, Gurtlöcher)
			mb.add_rounded_box(Transform3D(Basis(), hip + Vector3(0, -0.15, -0.02)), Vector3(0.38, 0.1, 0.5), 0.04, WHITE, B.SEAT)
			for sx: float in [-1.0, 1.0]:
				mb.add_rounded_box(Transform3D(Basis(), hip + Vector3(sx * 0.22, -0.1, -0.02)), Vector3(0.1, 0.16, 0.5), 0.045, trim, B.TRIM)
				mb.add_rounded_box(Transform3D(back, hip + Vector3(sx * 0.22, 0.24, 0.27)), Vector3(0.1, 0.58, 0.18), 0.045, trim, B.TRIM)
			mb.add_rounded_box(Transform3D(back, hip + Vector3(0, 0.3, 0.28)), Vector3(0.36, 0.78, 0.12), 0.045, WHITE, B.SEAT)
			for sx: float in [-0.08, 0.08]:
				mb.add_box(Transform3D(back, hip + Vector3(sx, 0.58, 0.3)), Vector3(0.05, 0.08, 0.14), BLACK, B.PLAIN)
		2:  # Luxus: breit, dick gepolstert, Kissen-Kopfstütze
			mb.add_rounded_box(Transform3D(Basis(), hip + Vector3(0, -0.14, -0.02)), Vector3(0.52, 0.16, 0.54), 0.07, WHITE, B.SEAT)
			mb.add_rounded_box(Transform3D(back, hip + Vector3(0, 0.22, 0.27)), Vector3(0.52, 0.64, 0.17), 0.07, WHITE, B.SEAT)
			mb.add_rounded_box(Transform3D(back, hip + Vector3(0, 0.62, 0.33)), Vector3(0.32, 0.18, 0.13), 0.06, WHITE, B.SEAT)
			for sx: float in [-1.0, 1.0]:
				mb.add_rounded_box(Transform3D(Basis(), hip + Vector3(sx * 0.27, -0.06, 0.04)), Vector3(0.05, 0.06, 0.36), 0.02, trim, B.TRIM)
		_:  # Standard
			mb.add_rounded_box(Transform3D(Basis(), hip + Vector3(0, -0.14, -0.02)), Vector3(0.48, 0.14, 0.52), 0.05, WHITE, B.SEAT)
			mb.add_rounded_box(Transform3D(back, hip + Vector3(0, 0.2, 0.26)), Vector3(0.48, 0.6, 0.13), 0.05, WHITE, B.SEAT)
			mb.add_rounded_box(Transform3D(back, hip + Vector3(0, 0.6, 0.33)), Vector3(0.26, 0.16, 0.1), 0.04, WHITE, B.SEAT)
			for sx: float in [-0.07, 0.07]:
				mb.add_box(Transform3D(back, hip + Vector3(sx, 0.5, 0.33)), Vector3(0.014, 0.1, 0.014), Color(0.7, 0.7, 0.72), B.CHROME)
	# Rückseite der Lehne (Verkleidung)
	mb.add_box(Transform3D(back, hip + Vector3(0, 0.2, 0.34)), Vector3(0.42 if style != 2 else 0.48, 0.5, 0.02), trim, B.TRIM)


static func _bench(mb: MeshBuilder, hip: Vector3, x0: float, x1: float, style: int) -> void:
	var w := x1 - x0
	var cx := (x0 + x1) * 0.5
	var r := 0.07 if style == 2 else 0.05
	mb.add_rounded_box(Transform3D(Basis(), Vector3(cx, hip.y - 0.14, hip.z - 0.02)), Vector3(w, 0.15, 0.5), r, WHITE, B.SEAT)
	mb.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(cx, hip.y + 0.2, hip.z + 0.27)), Vector3(w, 0.6, 0.13), r, WHITE, B.SEAT)
	var n := int(round(w / 0.5))
	for k in range(n):
		var hx := x0 + (k + 0.5) * w / n
		mb.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(hx, hip.y + 0.56, hip.z + 0.32)), Vector3(0.24, 0.13, 0.09), 0.04, WHITE, B.SEAT)
	if style == 1:
		for k in range(n):
			var hx := x0 + (k + 0.5) * w / n
			mb.add_box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(hx, hip.y + 0.2, hip.z + 0.2)), Vector3(0.06, 0.5, 0.02), Color(0.7, 0.7, 0.7), B.TRIM)


# ============================================================================================
# Tuning-Varianten (Auto-Koordinaten; das Ergebnis wird mit dem System des Teils fertiggestellt)
# ============================================================================================

static func _tube(mb: MeshBuilder, a: Vector3, b: Vector3, r: float, col: Color, mat: int) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		return
	var y := d / l
	var x := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK
	var z := x.cross(y).normalized()
	x = y.cross(z).normalized()
	mb.add_cylinder(Transform3D(Basis(x, y, z), a), r, r, l, 10, col, mat, 0.0, true, true)


## Motorhaube: 1 Lüftungsschlitze, 2 Lufthutze, 3 Power-Dome (4 Carbon = Materialtausch)
static func hood_variant(g: CarBodyGen, v: int) -> MeshBuilder:
	var mb := MeshBuilder.new()
	var hood: Array = g.pr["hood"]
	var z0 := float(hood[0])
	var z1 := float(hood[1])
	var zc := lerpf(z0, z1, 0.45)
	var hw := g._c("hw", zc)
	match v:
		1:
			for side: float in [-1.0, 1.0]:
				var fr := g.frame_top(zc, side * hw * 0.42)
				g.box_on(mb, fr, Vector3(0, 0.004, 0), Vector3(0.3, 0.03, 0.42), WHITE, B.PAINT, 0.012)
				for k in range(5):
					g.box_on(mb, fr, Vector3(0, 0.02, -0.16 + k * 0.08), Vector3(0.24, 0.012, 0.04), BLACK, B.GRILLE)
		2:
			var fr := g.frame_top(zc, 0.0)
			g.box_on(mb, fr, Vector3(0, 0.03, 0.05), Vector3(0.6, 0.1, 0.62), WHITE, B.PAINT, 0.04)
			g.box_on(mb, fr, Vector3(0, 0.05, -0.24), Vector3(0.48, 0.07, 0.04), BLACK, B.GRILLE)
		3:
			var fr := g.frame_top(lerpf(z0, z1, 0.55), 0.0)
			g.box_on(mb, fr, Vector3(0, 0.0, 0.0), Vector3(hw * 0.8, 0.1, (z1 - z0) * 0.85), WHITE, B.PAINT, 0.05)
			g.box_on(mb, fr, Vector3(0, 0.03, -(z1 - z0) * 0.42), Vector3(hw * 0.5, 0.035, 0.03), BLACK, B.GRILLE)
	return mb


## Frontschürze: 1 Sport-Lippe, 2 Rennsport-Splitter, 3 Offroad-Rammschutz
static func front_variant(g: CarBodyGen, v: int) -> MeshBuilder:
	var mb := MeshBuilder.new()
	var bot := g._c("bot", g.len0 + 0.2)
	var hw := g._c("hw", g.len0 + 0.3)
	match v:
		1, 2:
			var depth := 0.08 if v == 1 else 0.18
			var mat := B.PLASTIC if v == 1 else B.CARBON
			var n := 14
			var y := bot + 0.02
			for k in range(n):
				var xa := lerpf(-hw * 0.92, hw * 0.92, float(k) / n)
				var xb := lerpf(-hw * 0.92, hw * 0.92, float(k + 1) / n)
				var za := g.front_at(xa, y + 0.04) + 0.02
				var zb := g.front_at(xb, y + 0.04) + 0.02
				var pa := Vector3(xa, y, za)
				var pb := Vector3(xb, y, zb)
				var fa := Vector3(xa, y, za - depth)
				var fb := Vector3(xb, y, zb - depth)
				g.quad_dir(mb, pa, pb, fb, fa, Vector3.UP, BLACK, mat)
				g.quad_dir(mb, pa - Vector3(0, 0.025, 0), pb - Vector3(0, 0.025, 0), fb - Vector3(0, 0.025, 0), fa - Vector3(0, 0.025, 0), Vector3.DOWN, BLACK, mat)
				g.quad_dir(mb, fa, fb, fb - Vector3(0, 0.025, 0), fa - Vector3(0, 0.025, 0), Vector3.FORWARD, BLACK, mat)
			if v == 2:
				for side: float in [-1.0, 1.0]:
					for k in range(2):
						var cy := bot + 0.14 + k * 0.09
						var cz := g.front_at(side * hw * 0.88, cy) + 0.08
						mb.add_box(Transform3D(Basis(Vector3.BACK, side * 0.25) * Basis(Vector3.UP, side * 0.35), Vector3(side * (hw * 0.95), cy, cz)),
								Vector3(0.2, 0.012, 0.16), BLACK, B.CARBON)
				var hz := g.front_at(0.35, bot + 0.1)
				mb.add_box(Transform3D(Basis(), Vector3(0.35, bot + 0.1, hz - 0.03)), Vector3(0.04, 0.06, 0.06), Color(0.85, 0.1, 0.08), B.PLAIN)
			else:
				for side: float in [-1.0, 1.0]:
					var fr := g.frame_front(side * hw * 0.7, bot + 0.12)
					g.box_on(mb, fr, Vector3(0, 0, -0.005), Vector3(0.26, 0.09, 0.05), Color(0.08, 0.08, 0.09), B.GRILLE, 0.02)
		3:
			var top := g._c("top", g.len0 + 0.1)
			var zf := g.front_at(0.0, (bot + top) * 0.5) - 0.12
			var r := 0.03
			var col := Color(0.12, 0.12, 0.13)
			var y0 := bot - 0.02
			var y1 := top - 0.04
			for sx: float in [-0.42, 0.42]:
				_tube(mb, Vector3(sx, y0, zf), Vector3(sx, y1, zf), r, col, B.PLASTIC)
			_tube(mb, Vector3(-0.42, y1, zf), Vector3(0.42, y1, zf), r, col, B.PLASTIC)
			_tube(mb, Vector3(-0.42, (y0 + y1) * 0.5, zf - 0.02), Vector3(0.42, (y0 + y1) * 0.5, zf - 0.02), r, col, B.PLASTIC)
			for side: float in [-1.0, 1.0]:
				_tube(mb, Vector3(side * 0.42, y1, zf), Vector3(side * (hw - 0.05), y1 - 0.1, zf + 0.22), r, col, B.PLASTIC)
				_tube(mb, Vector3(side * 0.42, y0 + 0.05, zf), Vector3(side * (hw - 0.05), y0 + 0.1, zf + 0.22), r, col, B.PLASTIC)
				mb.add_rounded_box(Transform3D(Basis(), Vector3(side * 0.42, y1 + 0.06, zf)), Vector3(0.12, 0.08, 0.08), 0.03, WHITE, B.HEAD)
			mb.add_box(Transform3D(Basis(Vector3.RIGHT, 0.4), Vector3(0, bot - 0.01, zf + 0.18)), Vector3(hw * 1.3, 0.02, 0.45), Color(0.55, 0.56, 0.58), B.CHROME)
			mb.add_box(Transform3D(Basis(), Vector3(0, y1 - 0.12, zf - 0.03)), Vector3(0.22, 0.12, 0.06), BLACK, B.PLASTIC)
	return mb


## Heckschürze inkl. Auspuff: 0 Serie, 1 Sport-Diffusor, 2 Rennsport-Diffusor, 3 Offroad-Heck
static func rear_variant(g: CarBodyGen, v: int) -> MeshBuilder:
	var mb := MeshBuilder.new()
	var bot := g._c("bot", g.len1 - 0.2)
	var hw := g._c("hw", g.len1 - 0.3)
	var ey := bot + 0.07
	var tips: Array = []          # [x, radius, Doppelrohr?]
	match v:
		0:
			match g.kind:
				"compact", "family":
					tips = [[-hw * 0.55, 0.035, false]]
				"sports":
					tips = [[-hw * 0.6, 0.042, true], [hw * 0.6, 0.042, true]]
				"super":
					tips = [[-0.12, 0.05, false], [0.12, 0.05, false]]
				"pickup":
					tips = [[hw * 0.7, 0.05, false]]
		1:
			tips = [[-hw * 0.62, 0.045, false], [hw * 0.62, 0.045, false]]
		2:
			tips = [[-0.08, 0.055, false], [0.08, 0.055, false]]
		3:
			tips = [[hw * 0.7, 0.05, false]]
	if v == 1 or v == 2:
		var depth := 0.14 if v == 1 else 0.24
		var mat := B.PLASTIC if v == 1 else B.CARBON
		var z := g.rear_at(0.0, bot + 0.08) - 0.03
		mb.add_box(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, bot + 0.01, z + depth * 0.5 - 0.02)), Vector3(hw * 1.5, 0.02, depth), BLACK, mat)
		var fins := 4 if v == 1 else 6
		for k in range(fins):
			var fx := lerpf(-hw * 0.6, hw * 0.6, (k + 0.5) / fins)
			if v == 2 and absf(fx) < 0.2:
				continue
			mb.add_box(Transform3D(Basis(), Vector3(fx, bot + 0.07, z + depth * 0.5)), Vector3(0.012, 0.12, depth), BLACK, mat)
		if v == 2:
			mb.add_box(Transform3D(Basis(), Vector3(0, bot + 0.2, z + 0.02)), Vector3(0.1, 0.04, 0.02), WHITE, B.TAIL)
	if v == 3:
		var z := g.rear_at(0.0, bot + 0.1)
		mb.add_box(Transform3D(Basis(), Vector3(0, bot + 0.04, z + 0.08)), Vector3(hw * 1.7, 0.1, 0.2), Color(0.14, 0.14, 0.15), B.PLASTIC)
		for k in range(6):
			mb.add_box(Transform3D(Basis(), Vector3(-hw * 0.7 + k * hw * 0.28, bot + 0.095, z + 0.08)), Vector3(0.12, 0.01, 0.16), Color(0.3, 0.3, 0.32), B.CHROME)
		mb.add_box(Transform3D(Basis(), Vector3(0, bot - 0.02, z + 0.22)), Vector3(0.08, 0.08, 0.22), Color(0.1, 0.1, 0.11), B.PLASTIC)
		_tube(mb, Vector3(0, bot - 0.02, z + 0.32), Vector3(0, bot + 0.06, z + 0.32), 0.012, Color(0.7, 0.7, 0.72), B.CHROME)
		mb.add_arrays(MeshFactory.ellipsoid(Vector3(0.026, 0.026, 0.026), 10, 8).surface_get_arrays(0), Transform3D(Basis(), Vector3(0, bot + 0.08, z + 0.32)),
				Color(0.8, 0.8, 0.82), B.CHROME)
	for t in tips:
		var x: float = t[0]
		var r: float = t[1]
		var xs := [x - r * 1.1, x + r * 1.1] if t[2] else [x]
		for xx: float in xs:
			var z := g.rear_at(xx, ey + 0.05)
			var a := Vector3(xx, ey, z - 0.15)
			var b := Vector3(xx, ey, z + 0.05)
			_tube(mb, a, b, r, Color(0.85, 0.85, 0.87), B.CHROME)
			mb.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), b + Vector3(0, 0, 0.001)), r * 0.78, r * 0.78, 0.004, 10, Color(0.02, 0.02, 0.02), B.PLAIN)
	return mb


## Spoiler-Anker: [Teil, Punkt] (Teil = "trunk" oder "body")
static func spoiler_anchor(g: CarBodyGen, v: int) -> Array:
	var trunk: String = g.pr["trunk"]
	if v == 4:
		var z := g.cab_z(2) + 0.02
		return ["trunk" if trunk == "hatch" and g.kind != "super" else "body", Vector3(0, g.roof_y(g.cab_z(2)), z)]
	match g.kind:
		"compact", "family":
			if v == 3:
				var z := g.len1 - 0.16
				return ["trunk", Vector3(0, g.top_at(z, 0.0), z)]
			return ["trunk", Vector3(0, g.roof_y(g.cab_z(2)), g.cab_z(2) + 0.02)]
		"pickup":
			if v == 3:
				var z := float(g.pr["bed"][1]) - 0.25
				return ["body", Vector3(0, g.belt_y(z), z)]
			return ["trunk", Vector3(0, g.belt_y(g.len1 - 0.04), g.len1 - 0.04)]
	var z := g.len1 - 0.1
	return ["trunk", Vector3(0, g.top_at(z, 0.0), z)]


## Spoiler: 1 Abrisskante, 2 Entenbürzel, 3 GT-Flügel, 4 Dachspoiler
static func spoiler_variant(g: CarBodyGen, v: int) -> MeshBuilder:
	var mb := MeshBuilder.new()
	var an := spoiler_anchor(g, v)
	var p: Vector3 = an[1]
	var hw := g._c("hw", clampf(p.z, g.len0, g.len1))
	var roofy := v == 4 or ((g.kind == "compact" or g.kind == "family") and v != 3)
	if roofy:
		var rw := CarShapes.curve(g.cab["rw"], g.cab_z(2))
		var size := {1: 0.18, 2: 0.3, 4: 0.24}.get(v, 0.24) as float
		var rot := Basis(Vector3.RIGHT, -0.12 - (0.1 if v == 2 else 0.0))
		mb.add_rounded_box(Transform3D(rot, p + Vector3(0, 0.0, size * 0.5)), Vector3(rw * 2.0 + 0.04, 0.03, size), 0.012, WHITE, B.PAINT)
		for sx: float in [-1.0, 1.0]:
			mb.add_box(Transform3D(rot, p + Vector3(sx * (rw + 0.02), -0.02, size * 0.5)), Vector3(0.02, 0.06, size), WHITE, B.PAINT)
		return mb
	match v:
		1:
			var w := hw * 1.7
			mb.add_box(Transform3D(Basis(Vector3.RIGHT, 0.25), p + Vector3(0, 0.02, -0.03)), Vector3(w, 0.035, 0.08), WHITE, B.PAINT)
		2:
			var w := hw * 1.75
			mb.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.4), p + Vector3(0, 0.045, -0.06)), Vector3(w, 0.06, 0.2), 0.02, WHITE, B.PAINT)
		3:
			var w := minf(hw * 1.75, 1.7)
			var h := 0.3 if g.kind != "pickup" else 0.22
			for sx: float in [-0.42, 0.42]:
				mb.add_box(Transform3D(Basis(Vector3.RIGHT, -0.15), p + Vector3(sx, h * 0.5, 0.0)), Vector3(0.025, h, 0.12), BLACK, B.CARBON)
			var wing := p + Vector3(0, h + 0.02, 0.03)
			mb.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, 0.12), wing), Vector3(w, 0.035, 0.3), 0.015, WHITE, B.CARBON)
			mb.add_box(Transform3D(Basis(Vector3.RIGHT, 0.5), wing + Vector3(0, 0.035, 0.15)), Vector3(w, 0.015, 0.08), WHITE, B.CARBON)
			for sx: float in [-1.0, 1.0]:
				mb.add_box(Transform3D(Basis(), wing + Vector3(sx * w * 0.5, 0.0, 0.02)), Vector3(0.012, 0.16, 0.36), BLACK, B.CARBON)
	return mb


## Seitenschweller: 1 Sport (Wagenfarbe), 2 Carbon
static func skirts_variant(g: CarBodyGen, v: int) -> MeshBuilder:
	var mb := MeshBuilder.new()
	if v == 0:
		return mb
	var wf: Array = g.wheel_list[0]
	var wr: Array = g.wheel_list[1]
	var z0 := float(wf[0]) + float(wf[3]) + 0.04
	var z1 := float(wr[0]) - float(wr[3]) - 0.04
	var mat := B.PAINT if v == 1 else B.CARBON
	var n := 10
	for side: float in [-1.0, 1.0]:
		for k in range(n):
			var za := lerpf(z0, z1, float(k) / n)
			var zb := lerpf(z0, z1, float(k + 1) / n)
			var ya := g._c("bot", za)
			var yb := g._c("bot", zb)
			var xa := side * (g.section(za)[5].x + 0.035)
			var xb := side * (g.section(zb)[5].x + 0.035)
			var xai := side * (g.section(za)[4].x - 0.02)
			var xbi := side * (g.section(zb)[4].x - 0.02)
			var h := 0.11
			g.quad_dir(mb, Vector3(xa, ya - 0.02, za), Vector3(xb, yb - 0.02, zb), Vector3(xb, yb + h, zb), Vector3(xa, ya + h, za), Vector3(side, 0, 0), WHITE, mat)
			g.quad_dir(mb, Vector3(xai, ya - 0.02, za), Vector3(xbi, yb - 0.02, zb), Vector3(xb, yb - 0.02, zb), Vector3(xa, ya - 0.02, za), Vector3.DOWN, WHITE, mat)
			g.quad_dir(mb, Vector3(xa, ya + h, za), Vector3(xb, yb + h, zb), Vector3(xbi, yb + h + 0.02, zb), Vector3(xai, ya + h + 0.02, za), Vector3.UP, WHITE, mat)
			if v == 2:
				g.quad_dir(mb, Vector3(xa, ya - 0.02, za), Vector3(xb, yb - 0.02, zb), Vector3(xb + side * 0.04, yb - 0.03, zb), Vector3(xa + side * 0.04, ya - 0.03, za),
						Vector3(0, -1, 0), BLACK, B.PLASTIC)
		for zz: float in [z0, z1]:
			var y := g._c("bot", zz)
			var xo := side * (g.section(zz)[5].x + 0.035)
			var xi := side * (g.section(zz)[4].x - 0.02)
			g.quad_dir(mb, Vector3(xi, y - 0.02, zz), Vector3(xo, y - 0.02, zz), Vector3(xo, y + 0.11, zz), Vector3(xi, y + 0.13, zz),
					Vector3(0, 0, -1 if zz == z0 else 1), WHITE, mat)
	return mb


## Neon-Röhren unter dem Auto
static func neon_builder(g: CarBodyGen) -> MeshBuilder:
	var mb := MeshBuilder.new()
	var wf: Array = g.wheel_list[0]
	var wr: Array = g.wheel_list[1]
	var z0 := float(wf[0]) + float(wf[3]) * 0.5
	var z1 := float(wr[0]) - float(wr[3]) * 0.5
	var col := WHITE
	for side: float in [-1.0, 1.0]:
		var x := side * (g._c("hw", (z0 + z1) * 0.5) - 0.12)
		var y := g._c("bot", (z0 + z1) * 0.5) - 0.025
		_tube(mb, Vector3(x, y, z0), Vector3(x, y, z1), 0.016, col, B.NEON)
	var yf := g._c("bot", g.len0 + 0.4) - 0.02
	var yr := g._c("bot", g.len1 - 0.4) - 0.02
	var hwf := g._c("hw", g.len0 + 0.4) * 0.7
	_tube(mb, Vector3(-hwf, yf, g.len0 + 0.35), Vector3(hwf, yf, g.len0 + 0.35), 0.016, col, B.NEON)
	_tube(mb, Vector3(-hwf, yr, g.len1 - 0.35), Vector3(hwf, yr, g.len1 - 0.35), 0.016, col, B.NEON)
	return mb
