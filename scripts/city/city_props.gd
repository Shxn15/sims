class_name CityProps
extends RefCounted
## Gemeinsame Deko-Meshes (Bäume, Laternen, Bänke, Zäune ...) für MultiMesh-Instanzen.
## Jede Mesh-Art wird nur einmal erzeugt und für alle Instanzen geteilt.

static var _cache := {}


static func foliage_material(dark: Color, light: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/foliage.gdshader")
	mat.set_shader_parameter("color_dark", dark)
	mat.set_shader_parameter("color_light", light)
	return mat


## Baumtypen: Array von {"trunk", "crown", "trunk_mat", "crown_mat"}. Typ 3 = Nadelbaum.
static func tree_types() -> Array:
	if _cache.has("trees"):
		return _cache["trees"]
	var trunk_mat := MeshFactory.material(Color(0.47, 0.32, 0.22), 0.92)
	var greens := [
		foliage_material(Color(0.22, 0.48, 0.18), Color(0.48, 0.74, 0.28)),
		foliage_material(Color(0.17, 0.40, 0.17), Color(0.36, 0.64, 0.26)),
		foliage_material(Color(0.36, 0.52, 0.14), Color(0.70, 0.80, 0.30)),
	]
	var pine_mat := foliage_material(Color(0.10, 0.30, 0.20), Color(0.24, 0.50, 0.30))
	var types: Array = []
	for v in range(3):
		var trunk_h := 2.0 + v * 0.35
		var trunk := MeshFactory.cylinder(0.24, 0.15, trunk_h + 0.4, 10, 0.06)
		var parts: Array = []
		var blob_count := 4 + v
		for b in range(blob_count):
			var ang := TAU * b / blob_count + v
			var rad := 1.15 + 0.25 * sin(b * 1.7 + v)
			var off := Vector3(cos(ang) * 0.75, trunk_h + 0.9 + 0.35 * sin(b * 2.3), sin(ang) * 0.75)
			parts.append([MeshFactory.blob(rad, 0.16, 100 + v * 10 + b, Vector3.ONE, 13, 9), Transform3D(Basis(), off)])
		parts.append([MeshFactory.blob(1.35, 0.15, 300 + v, Vector3.ONE, 14, 10), Transform3D(Basis(), Vector3(0, trunk_h + 1.55, 0))])
		# Fernansicht: eine einzige grobe Kugel
		var far := MeshFactory.blob(1.85, 0.12, 300 + v, Vector3(1.0, 0.88, 1.0), 8, 6)
		types.append({"trunk": _shift(trunk, Vector3(0, -0.3, 0)), "crown": MeshFactory.merge(parts), "trunk_mat": trunk_mat, "crown_mat": greens[v],
			"crown_far": _shift(far, Vector3(0, trunk_h + 1.2, 0))})
	var pine_parts: Array = []
	for k in range(4):
		var r := 1.5 - k * 0.32
		pine_parts.append([MeshFactory.cylinder(r, 0.05, 1.5, 12, 0.08), Transform3D(Basis(), Vector3(0, 1.3 + k * 0.95, 0))])
	types.append({"trunk": _shift(MeshFactory.cylinder(0.2, 0.13, 2.0, 8, 0.04), Vector3(0, -0.3, 0)), "crown": MeshFactory.merge(pine_parts),
		"trunk_mat": trunk_mat, "crown_mat": pine_mat,
		"crown_far": _shift(MeshFactory.cylinder(1.5, 0.05, 4.2, 7, 0.0), Vector3(0, 1.3, 0))})
	_cache["trees"] = types
	return types


## Palmen: 0/1 Kokospalmen (gebogener Stamm, hängende Wedel, Kokosnüsse), 2 Königspalme (gerade).
## Gleiche Schlüssel wie bei tree_types(); "top" = Kronenansatz (für umgefahrene Palmen).
static func palm_types() -> Array:
	if _cache.has("palms"):
		return _cache["palms"]
	var specs := [
		{"h": 8.4, "bend": 1.5, "r0": 0.27, "r1": 0.17, "fronds": 11, "len": 3.7, "droop": 1.0, "nuts": true, "royal": false, "seed": 11},
		{"h": 6.6, "bend": 2.2, "r0": 0.25, "r1": 0.16, "fronds": 10, "len": 3.3, "droop": 1.15, "nuts": true, "royal": false, "seed": 23},
		{"h": 10.2, "bend": 0.2, "r0": 0.32, "r1": 0.24, "fronds": 13, "len": 3.5, "droop": 0.7, "nuts": false, "royal": true, "seed": 37},
	]
	var frond_mat := foliage_material(Color(0.16, 0.45, 0.16), Color(0.45, 0.72, 0.25))
	frond_mat.set_shader_parameter("wind_strength", 0.012)
	frond_mat.set_shader_parameter("translucency", 0.55)
	var types: Array = []
	for sp in specs:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(sp["seed"])
		var h: float = sp["h"]
		var bend: float = sp["bend"]
		var royal: bool = sp["royal"]
		# --- Stamm entlang einer Kurve (x biegt sich leicht), Ringe als Farbbänder
		var trunk := MeshBuilder.new()
		var segs := 10
		var sides := 7
		var bark_a := Color(0.55, 0.39, 0.23) if not royal else Color(0.62, 0.6, 0.55)
		var bark_b := Color(0.42, 0.29, 0.16) if not royal else Color(0.53, 0.51, 0.46)
		var center := func(t: float) -> Vector3:
			return Vector3(bend * t * t, h * t, 0.0)
		for i in range(segs + 1):
			var t := float(i) / segs
			var c: Vector3 = center.call(t)
			var tan: Vector3 = (center.call(minf(t + 0.01, 1.0)) - center.call(maxf(t - 0.01, 0.0))).normalized()
			var side := tan.cross(Vector3.BACK).normalized()
			var fwd := side.cross(tan).normalized()
			var r := lerpf(float(sp["r0"]), float(sp["r1"]), t) * (1.0 + 0.35 * exp(-t * 18.0))
			var col := bark_a if i % 2 == 0 else bark_b
			if royal and t > 0.86:
				col = Color(0.38, 0.62, 0.3)       # grüner Kronenschaft
				r *= 1.12
			for k in range(sides + 1):
				var a := TAU * k / sides
				var dir := side * cos(a) + fwd * sin(a)
				trunk.add_vertex(c + dir * r, dir, col, Vector2(a * r, h * t), Vector2(MeshBuilder.MAT_PLAIN, 0.0))
		var row := sides + 1
		for i in range(segs):
			for k in range(sides):
				var i0 := i * row + k
				trunk.indices.append_array([i0, i0 + row + 1, i0 + 1, i0, i0 + row, i0 + row + 1])
		var top: Vector3 = center.call(1.0)
		var top_dir: Vector3 = (center.call(1.0) - center.call(0.97)).normalized()
		# Kokosnüsse (Low-Poly)
		if sp["nuts"]:
			for n in range(4):
				var a2 := TAU * n / 4.0 + 0.4
				var np := top + Vector3(cos(a2) * 0.22, -0.36, sin(a2) * 0.22)
				trunk.add_cylinder(Transform3D(Basis(), np), 0.1, 0.13, 0.12, 6, Color(0.45, 0.33, 0.18), MeshBuilder.MAT_PLAIN, 0.0, false, true)
				trunk.add_cylinder(Transform3D(Basis(), np + Vector3(0, 0.12, 0)), 0.13, 0.06, 0.12, 6, Color(0.45, 0.33, 0.18), MeshBuilder.MAT_PLAIN, 0.0, true, false)
		# --- Krone: Wedel als gefiederte, gebogene Blätter (beidseitig)
		var crown := _palm_crown(top, top_dir, int(sp["fronds"]), float(sp["len"]), float(sp["droop"]), rng, 7, true)
		var far := _palm_crown(top, top_dir, int(sp["fronds"]) - 3, float(sp["len"]), float(sp["droop"]), rng, 3, false)
		var tarr := trunk.get_arrays()
		var tm := ArrayMesh.new()
		tm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tarr)
		types.append({"trunk": tm, "crown": crown, "crown_far": far, "trunk_mat": prop_material(), "crown_mat": frond_mat,
			"height": h, "top": top})
	_cache["palms"] = types
	return types


## Palmwedel rund um 'top'. segs = Abschnitte je Wedel, feathers = gezackte Fiederblätter.
static func _palm_crown(top: Vector3, up: Vector3, count: int, length: float, droop: float, rng: RandomNumberGenerator,
		segs: int, feathers: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for f in range(count):
		var ang := TAU * f / count + rng.randf_range(-0.18, 0.18)
		var out := Vector3(cos(ang), 0.0, sin(ang))
		var rise := rng.randf_range(0.35, 0.8) - (0.5 if f % 3 == 0 else 0.0)
		var len_f := length * rng.randf_range(0.82, 1.08)
		var dr := droop * rng.randf_range(0.8, 1.2)
		var side := out.cross(Vector3.UP).normalized()
		var pts: Array[Vector3] = []
		for i in range(segs + 1):
			var t := float(i) / segs
			# Bogen: erst nach oben/außen, dann hängend
			var p := top + out * (len_f * t) + Vector3.UP * (len_f * (rise * t - dr * t * t * 0.9)) + up * 0.15
			pts.append(p)
		for side_sign: float in [-1.0, 1.0]:
			for i in range(segs):
				var t0 := float(i) / segs
				var t1 := float(i + 1) / segs
				var w0 := sin(PI * minf(t0 * 1.1, 1.0)) * 0.55 + 0.04
				var w1 := sin(PI * minf(t1 * 1.1, 1.0)) * 0.55 + 0.04
				if feathers and i % 2 == 1:
					w1 *= 0.45     # gezackter Rand = Fiederung
				var a := pts[i]
				var b := pts[i + 1]
				var lift := Vector3.UP * 0.08 * (1.0 - t0)
				var ea := a + side * side_sign * w0 - Vector3.UP * 0.1 * w0 + lift
				var eb := b + side * side_sign * w1 - Vector3.UP * 0.1 * w1
				# Normale der Vorderseite passend zur Wicklung (a, b, eb) berechnen
				var n := (eb - a).cross(b - a)
				if n.length_squared() < 1e-10:
					n = Vector3.UP
				n = n.normalized()
				var base := verts.size()
				for v in [a, b, eb, ea]:
					verts.append(v)
					normals.append(n)
				# Vorder- und Rückseite
				indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
				var base2 := verts.size()
				for v in [a, b, eb, ea]:
					verts.append(v)
					normals.append(-n)
				indices.append_array([base2, base2 + 2, base2 + 1, base2, base2 + 3, base2 + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


static func _shift(mesh: ArrayMesh, offset: Vector3) -> ArrayMesh:
	return MeshFactory.merge([[mesh, Transform3D(Basis(), offset)]])


static func bush_mesh() -> ArrayMesh:
	if not _cache.has("bush"):
		_cache["bush"] = MeshFactory.blob(0.75, 0.2, 500, Vector3(1.0, 0.72, 1.0), 12, 8)
	return _cache["bush"]


static func bush_material() -> ShaderMaterial:
	if not _cache.has("bush_mat"):
		_cache["bush_mat"] = foliage_material(Color(0.20, 0.45, 0.20), Color(0.45, 0.72, 0.30))
	return _cache["bush_mat"]


## Straßenlaterne: Mast (dunkel) – Ursprung am Fuß. Bewusst Low-Poly (über 100 Stück in der Stadt).
static func lamp_pole_mesh() -> ArrayMesh:
	if _cache.has("lamp_pole"):
		return _cache["lamp_pole"]
	var h := 4.2
	var mb := MeshBuilder.new()
	var col := Color(1, 1, 1)
	mb.add_cylinder(Transform3D(), 0.17, 0.12, 0.4, 8, col, 0, 0.0, true)
	mb.add_cylinder(Transform3D(), 0.06, 0.05, h, 6, col, 0, 0.0, false)
	mb.add_cylinder(Transform3D(Basis(), Vector3(0, h + 0.42, 0)), 0.22, 0.05, 0.18, 8, col, 0, 0.0, true)
	mb.add_box(Transform3D(Basis(), Vector3(0, h - 0.02, 0)), Vector3(0.34, 0.06, 0.34), col, 0)
	var arrays := mb.get_arrays()
	arrays[Mesh.ARRAY_COLOR] = null
	arrays[Mesh.ARRAY_TEX_UV2] = null
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache["lamp_pole"] = m
	return m


static func lamp_glass_mesh() -> ArrayMesh:
	if not _cache.has("lamp_glass"):
		var mb := MeshBuilder.new()
		mb.add_box(Transform3D(Basis(), Vector3(0, 4.2 + 0.2, 0)), Vector3(0.26, 0.38, 0.26), Color(1, 1, 1), 0)
		var arrays := mb.get_arrays()
		arrays[Mesh.ARRAY_COLOR] = null
		arrays[Mesh.ARRAY_TEX_UV2] = null
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_cache["lamp_glass"] = m
	return _cache["lamp_glass"]


const LAMP_LIGHT_HEIGHT := 4.3


static func lamp_metal_material() -> StandardMaterial3D:
	if not _cache.has("lamp_metal"):
		_cache["lamp_metal"] = MeshFactory.material(Color(0.16, 0.2, 0.2), 0.45, 0.6)
	return _cache["lamp_metal"]


## Parkbank (Holzlatten auf Metallfüßen), Sitzfläche zeigt nach +Z.
static func bench_mesh() -> Array:
	if _cache.has("bench"):
		return _cache["bench"]
	var mb := MeshBuilder.new()
	var wood := Color(0.72, 0.48, 0.3)
	var metal := Color(0.2, 0.22, 0.24)
	for k in range(3):
		mb.add_rounded_box(Transform3D(Basis(), Vector3(0, 0.45, -0.12 + k * 0.14)), Vector3(1.7, 0.05, 0.11), 0.02, wood, MeshBuilder.MAT_PLAIN)
	for k in range(2):
		mb.add_rounded_box(Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, 0.68 + k * 0.16, -0.24 - k * 0.04)), Vector3(1.7, 0.11, 0.045), 0.02, wood, MeshBuilder.MAT_PLAIN)
	for sx: float in [-0.7, 0.7]:
		mb.add_box(Transform3D(Basis(), Vector3(sx, 0.22, 0.0)), Vector3(0.06, 0.44, 0.42), metal, MeshBuilder.MAT_METAL)
		mb.add_box(Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(sx, 0.66, -0.25)), Vector3(0.05, 0.5, 0.05), metal, MeshBuilder.MAT_METAL)
	var arr := [mb.commit()]
	_cache["bench"] = arr
	return arr


## Mülleimer, Hydrant, Briefkasten (je ein Mesh mit Vertexfarben).
static func small_prop_mesh(kind: String) -> ArrayMesh:
	var key := "prop_" + kind
	if _cache.has(key):
		return _cache[key]
	var mb := MeshBuilder.new()
	match kind:
		"bin":
			mb.add_cylinder(Transform3D(), 0.24, 0.27, 0.85, 12, Color(0.25, 0.55, 0.38), MeshBuilder.MAT_GLOSSY)
			mb.add_cylinder(Transform3D(Basis(), Vector3(0, 0.85, 0)), 0.29, 0.27, 0.07, 12, Color(0.2, 0.22, 0.24), MeshBuilder.MAT_METAL)
		"hydrant":
			var red := Color(0.86, 0.2, 0.17)
			mb.add_cylinder(Transform3D(), 0.13, 0.12, 0.62, 10, red, MeshBuilder.MAT_GLOSSY)
			mb.add_cylinder(Transform3D(Basis(), Vector3(0, 0.62, 0)), 0.15, 0.06, 0.16, 10, red, MeshBuilder.MAT_GLOSSY)
			mb.add_box(Transform3D(Basis(), Vector3(0, 0.42, 0)), Vector3(0.42, 0.09, 0.09), red.darkened(0.15), MeshBuilder.MAT_GLOSSY)
		"mailbox":
			mb.add_box(Transform3D(Basis(), Vector3(0, 0.55, 0)), Vector3(0.06, 1.1, 0.06), Color(0.3, 0.3, 0.32), MeshBuilder.MAT_METAL)
			mb.add_rounded_box(Transform3D(Basis(), Vector3(0, 1.18, 0)), Vector3(0.3, 0.26, 0.42), 0.07, Color(0.95, 0.78, 0.2), MeshBuilder.MAT_GLOSSY)
		"fence":
			# Weißer Lattenzaun, 2 m Segment entlang +X (von 0 bis 2)
			var white := Color(0.97, 0.96, 0.92)
			for k in range(8):
				var x := 0.125 + k * 0.25
				mb.add_box(Transform3D(Basis(), Vector3(x, 0.45, 0)), Vector3(0.1, 0.9, 0.04), white, MeshBuilder.MAT_PLAIN)
				mb.add_box(Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(x, 0.9, 0)), Vector3(0.07, 0.07, 0.04), white, MeshBuilder.MAT_PLAIN)
			for y: float in [0.25, 0.65]:
				mb.add_box(Transform3D(Basis(), Vector3(1.0, y, -0.035)), Vector3(2.0, 0.07, 0.03), white, MeshBuilder.MAT_PLAIN)
		"flowerbed":
			mb.add_box(Transform3D(Basis(), Vector3(0, 0.12, 0)), Vector3(1.6, 0.24, 0.7), Color(0.55, 0.38, 0.28), MeshBuilder.MAT_PLAIN)
			var cols := [Color(1, 0.45, 0.55), Color(1, 0.85, 0.3), Color(0.75, 0.55, 1.0), Color(1, 1, 1), Color(1.0, 0.5, 0.35)]
			for k in range(9):
				var p := Vector3(-0.6 + (k % 5) * 0.3, 0.3, -0.15 + (k / 5) * 0.3)
				mb.add_blob(Transform3D(Basis(), p), 0.13, Vector3(1, 0.8, 1), 600 + k, cols[k % cols.size()], MeshBuilder.MAT_PLAIN)
		"telescope":
			var metal := Color(0.3, 0.34, 0.4)
			mb.add_cylinder(Transform3D(), 0.06, 0.05, 1.1, 8, metal, MeshBuilder.MAT_METAL)
			mb.add_cylinder(Transform3D(Basis(Vector3.RIGHT, 1.2), Vector3(0, 1.15, 0.15)), 0.09, 0.12, 0.6, 10, Color(0.25, 0.5, 0.8), MeshBuilder.MAT_GLOSSY)
	var m := mb.commit()
	_cache[key] = m
	return m


static func prop_material() -> ShaderMaterial:
	if not _cache.has("prop_mat"):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/city_building.gdshader")
		_cache["prop_mat"] = m
	return _cache["prop_mat"]
