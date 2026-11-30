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
