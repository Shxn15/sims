class_name TestLevel
extends Node3D
## Baut die Testwelt: Gelände mit gefliestem Testplatz, Kletter-Parcours, Treppe, Rampen,
## Sprung-Parcours, Hindernisse sowie Deko (Bäume, Büsche, Steine, Blumen, Gras, Laternen).

const PLAZA_HALF := 30.0
const PLAZA_CORNER := 5.0
const COLORS := {
	"coral": Color(1.0, 0.56, 0.47),
	"teal": Color(0.33, 0.76, 0.71),
	"yellow": Color(1.0, 0.82, 0.42),
	"lavender": Color(0.70, 0.63, 0.88),
	"sky": Color(0.45, 0.72, 0.96),
	"mint": Color(0.56, 0.84, 0.66),
	"peach": Color(1.0, 0.73, 0.56),
	"rose": Color(0.96, 0.58, 0.70),
	"sand": Color(0.93, 0.86, 0.72),
}

var spawn_position := Vector3(0.0, 0.0, 14.0)
var spawn_yaw := 0.0
var lamps: Array[StreetLamp] = []
## true: als Park in der Stadt (ohne eigenes Gelände, Bäume nur im Park)
var park_mode := false
const PARK_LIMIT := 40.5

var _noise: FastNoiseLite
var _rng := RandomNumberGenerator.new()
var _block_materials := {}
var _grass_nodes: Array[MultiMeshInstance3D] = []
var _flower_nodes: Array[MultiMeshInstance3D] = []
var _shadow_lamps: Array[StreetLamp] = []
var _tree_spots: Array[Vector2] = []


func _ready() -> void:
	_rng.seed = 20261130
	_noise = FastNoiseLite.new()
	_noise.seed = 7
	_noise.frequency = 0.0055
	_noise.fractal_octaves = 4
	if not park_mode:
		_build_terrain()
	_build_parcours()
	_build_signs()
	_build_lamps()
	if not park_mode:
		_build_trees()
	_build_bushes_and_rocks()
	_build_grass()
	_build_flowers()
	Game.quality_changed.connect(_apply_quality)
	_apply_quality(Game.quality)


# --------------------------------------------------------------------------------------------
# Gelände
# --------------------------------------------------------------------------------------------

## Höhe des Geländes. Innerhalb von 80 m um den Ursprung ist alles flach (Testbereich).
func terrain_height(x: float, z: float) -> float:
	if park_mode:
		return 0.0
	var r := Vector2(x, z).length()
	var t := smoothstep(80.0, 210.0, r)
	if t <= 0.0:
		return 0.0
	var n := _noise.get_noise_2d(x, z) * 0.5 + 0.5
	var ridge := smoothstep(180.0, 520.0, r)
	return t * (n * 30.0 + 5.0) + ridge * (35.0 + n * 70.0)


func _build_terrain() -> void:
	var result := MeshFactory.terrain(1120.0, 140, terrain_height)
	var mesh: ArrayMesh = result[0]
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground.gdshader")
	mat.set_shader_parameter("plaza_half", PLAZA_HALF)
	mat.set_shader_parameter("plaza_corner", PLAZA_CORNER)
	var mi := MeshInstance3D.new()
	mi.name = "Gelaende"
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)

	var body := StaticBody3D.new()
	body.name = "GelaendeKollision"
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(result[1])
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)

	# Unsichtbare Weltgrenze
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var wall := StaticBody3D.new()
		wall.collision_layer = Game.LAYER_PROPS
		var wc := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(800, 400, 4) if side.z != 0.0 else Vector3(4, 400, 800)
		wc.shape = box
		wall.add_child(wc)
		wall.position = side * 380.0
		add_child(wall)


# --------------------------------------------------------------------------------------------
# Parcours
# --------------------------------------------------------------------------------------------

func _block_material(color: Color) -> ShaderMaterial:
	var key := color.to_html()
	if _block_materials.has(key):
		return _block_materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/block.gdshader")
	mat.set_shader_parameter("base_color", color)
	_block_materials[key] = mat
	return mat


## Fester, kletterbarer Block (abgerundete Kanten, Kollisionsbox).
func add_block(center: Vector3, size: Vector3, color: Color, radius := 0.07) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	body.position = center
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	var mi := MeshInstance3D.new()
	mi.mesh = MeshFactory.rounded_box(size, radius, 3)
	mi.material_override = _block_material(color)
	body.add_child(mi)
	add_child(body)
	return body


## Rampe, die (ohne Drehung) entlang -Z ansteigt. pos = Mitte der Grundfläche.
func add_ramp(pos: Vector3, width: float, length: float, height: float, color: Color, yaw_deg := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	body.rotation_degrees.y = yaw_deg
	var mesh := MeshFactory.wedge(width, length, height)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _block_material(color)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var hw := width * 0.5
	var hl := length * 0.5
	shape.points = PackedVector3Array([
		Vector3(-hw, 0, hl), Vector3(hw, 0, hl), Vector3(hw, 0, -hl), Vector3(-hw, 0, -hl),
		Vector3(hw, height, -hl), Vector3(-hw, height, -hl)])
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body


func add_label(text: String, pos: Vector3, yaw_deg := 0.0, size := 1.0, color := Color(1, 1, 1)) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = Game.font_black
	label.font_size = 96
	label.pixel_size = 0.0022 * size
	label.outline_size = 22
	label.outline_modulate = Color(0.12, 0.14, 0.2, 0.85)
	label.modulate = color
	label.position = pos
	label.rotation_degrees.y = yaw_deg
	label.double_sided = false
	add_child(label)
	return label


func _fmt_m(value: float) -> String:
	return ("%.1f m" % value).replace(".", ",")


func _build_parcours() -> void:
	# A) Höhen-Test: Kisten von 0,5 m bis 3,0 m
	var heights := [0.5, 1.0, 1.5, 2.0, 2.5, 3.0]
	var cols := ["mint", "sky", "lavender", "yellow", "peach", "coral"]
	for i in heights.size():
		var h: float = heights[i]
		var x := -10.0 + i * 4.0
		add_block(Vector3(x, h * 0.5, -4.0), Vector3(2.4, h, 2.4), COLORS[cols[i]])
		add_label(_fmt_m(h), Vector3(x, minf(h * 0.5, 1.2), -2.79), 0.0, 1.7)

	# B) Kletterturm (3 Stufen à 2,2 m)
	add_block(Vector3(-15.0, 1.1, -17.0), Vector3(6.0, 2.2, 6.0), COLORS["teal"])
	add_block(Vector3(-15.5, 3.3, -17.5), Vector3(4.0, 2.2, 4.0), COLORS["lavender"])
	add_block(Vector3(-16.0, 5.5, -18.0), Vector3(2.4, 2.2, 2.4), COLORS["coral"])
	_build_flag(Vector3(-16.0, 6.6, -18.0))

	# C) Hangelwand (2,6 m hoch, 12 m lang) + hohe Wand mit Trittkiste
	add_block(Vector3(9.0, 1.3, -17.0), Vector3(12.0, 2.6, 0.9), COLORS["sky"])
	add_block(Vector3(17.5, 1.9, -17.0), Vector3(4.0, 3.8, 0.9), COLORS["rose"])
	add_block(Vector3(17.5, 0.6, -15.75), Vector3(2.0, 1.2, 1.6), COLORS["sand"])

	# D) Treppe (10 Stufen à 20 cm) -> Plattform (2 m) -> Rampe (20°)
	for k in range(10):
		var top := 0.2 * (k + 1)
		var col: Color = COLORS["yellow"] if k % 2 == 0 else COLORS["peach"]
		add_block(Vector3(14.0 + 0.4 * k + 0.2, top * 0.5, 0.0), Vector3(0.4, top, 3.0), col, 0.025)
	add_block(Vector3(20.0, 1.0, 0.0), Vector3(4.0, 2.0, 3.0), COLORS["mint"])
	# Rampe fällt nach +X ab (hohes Ende zur Plattform -> 90° gedreht)
	var ramp_len := 2.0 / tan(deg_to_rad(20.0))
	add_ramp(Vector3(22.0 + ramp_len * 0.5, 0.0, 0.0), 3.0, ramp_len, 2.0, COLORS["teal"], 90.0)

	# E) Schrägen 15° / 30° / 50° (steigen nach -Z an)
	var slopes := [[15.0, 5.0, "mint"], [30.0, 5.0, "yellow"], [50.0, 3.0, "coral"]]
	for i in slopes.size():
		var ang: float = slopes[i][0]
		var length: float = slopes[i][1]
		var h := length * tan(deg_to_rad(ang))
		var x := -19.0 - i * 4.0
		add_ramp(Vector3(x, 0.0, 5.0), 3.0, length, h, COLORS[slopes[i][2]])
		add_label("%d°" % int(ang), Vector3(x, 0.45, 5.0 + length * 0.5 + 0.6), 0.0, 1.2)

	# F) Sprung-Parcours: Plattformen (1 m hoch) mit wachsenden Lücken
	var gaps := [1.0, 1.5, 2.0, 2.5, 3.0]
	var px := 9.0
	for i in range(gaps.size() + 1):
		add_block(Vector3(px, 0.5, 16.0), Vector3(1.6, 1.0, 1.6), COLORS["lavender"] if i % 2 == 0 else COLORS["sky"])
		if i < gaps.size():
			var gap: float = gaps[i]
			add_label(_fmt_m(gap), Vector3(px + 0.8 + gap * 0.5, 0.35, 17.2), 0.0, 0.8)
			px += 1.6 + gap

	# G) Hindernisse zum Überklettern
	add_block(Vector3(-11.0, 0.4, 12.0), Vector3(4.0, 0.8, 1.0), COLORS["peach"])
	add_label(_fmt_m(0.8), Vector3(-11.0, 0.4, 12.51), 0.0, 0.9)
	add_block(Vector3(-11.0, 0.55, 16.5), Vector3(4.0, 1.1, 1.0), COLORS["rose"])
	add_label(_fmt_m(1.1), Vector3(-11.0, 0.55, 17.01), 0.0, 0.9)
	add_block(Vector3(-16.5, 0.65, 14.0), Vector3(1.6, 1.3, 1.6), COLORS["sand"])
	add_label(_fmt_m(1.3), Vector3(-16.5, 0.65, 14.81), 0.0, 0.9)
	# Kistentreppe: jede Kiste 1,2 m höher
	for i in range(3):
		var h2 := 1.2 * (i + 1)
		add_block(Vector3(-20.5 - i * 1.5, h2 * 0.5, 14.0), Vector3(1.5, h2, 1.5), COLORS["sand"] if i % 2 == 0 else COLORS["peach"])


func _build_flag(base: Vector3) -> void:
	var pole := MeshInstance3D.new()
	pole.mesh = MeshFactory.cylinder(0.04, 0.035, 2.2, 10, 0.01)
	pole.material_override = MeshFactory.material(Color(0.9, 0.9, 0.92), 0.3, 0.5)
	pole.position = base
	add_child(pole)
	var cloth := MeshInstance3D.new()
	cloth.mesh = MeshFactory.rounded_box(Vector3(0.9, 0.55, 0.03), 0.012, 2)
	var m := MeshFactory.material(COLORS["yellow"], 0.8)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.material_override = m
	cloth.position = base + Vector3(0.47, 1.88, 0.0)
	add_child(cloth)


func _build_signs() -> void:
	var signs := [
		["Höhen-Test", Vector3(-14.5, 0, -1.5), 20.0],
		["Kletterturm", Vector3(-10.0, 0, -12.5), 0.0],
		["Hangelwand", Vector3(2.0, 0, -14.0), 0.0],
		["Treppe & Rampe", Vector3(12.5, 0, 3.2), -30.0],
		["Schrägen", Vector3(-17.0, 0, 9.5), 15.0],
		["Sprung-Parcours", Vector3(7.0, 0, 18.8), 0.0],
		["Hindernisse", Vector3(-7.5, 0, 19.0), 10.0],
	]
	var wood := MeshFactory.material(Color(0.62, 0.42, 0.28), 0.85)
	var board_mat := MeshFactory.material(Color(0.97, 0.94, 0.86), 0.8)
	var post_mesh := MeshFactory.cylinder(0.05, 0.045, 1.5, 8, 0.01)
	for s in signs:
		var root := Node3D.new()
		root.position = s[1]
		root.rotation_degrees.y = s[2]
		add_child(root)
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = wood
		root.add_child(post)
		var text: String = s[0]
		var width := maxf(1.0, text.length() * 0.13 + 0.3)
		var board := MeshInstance3D.new()
		board.mesh = MeshFactory.rounded_box(Vector3(width, 0.42, 0.06), 0.04, 2)
		board.material_override = board_mat
		board.position = Vector3(0, 1.45, 0.0)
		root.add_child(board)
		var label := Label3D.new()
		label.text = text
		label.font = Game.font_black
		label.font_size = 64
		label.pixel_size = 0.0028
		label.modulate = Color(0.25, 0.22, 0.3)
		label.outline_size = 0
		label.position = Vector3(0, 1.45, 0.035)
		root.add_child(label)


# --------------------------------------------------------------------------------------------
# Laternen
# --------------------------------------------------------------------------------------------

func _build_lamps() -> void:
	var spots := [
		Vector3(-26, 0, -26), Vector3(26, 0, -26), Vector3(-26, 0, 26), Vector3(26, 0, 26),
		Vector3(0, 0, -27), Vector3(0, 0, 27), Vector3(-27, 0, 0), Vector3(27, 0, -6),
		Vector3(-5, 0, 7), Vector3(5, 0, 7),
	]
	for i in spots.size():
		var lamp := StreetLamp.new()
		lamp.position = spots[i]
		var with_shadow := i >= 8
		add_child(lamp)
		lamp.build(3.3, with_shadow)
		lamps.append(lamp)
		if with_shadow:
			_shadow_lamps.append(lamp)


# --------------------------------------------------------------------------------------------
# Bäume, Büsche, Steine
# --------------------------------------------------------------------------------------------

func _foliage_material(dark: Color, light: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/foliage.gdshader")
	mat.set_shader_parameter("color_dark", dark)
	mat.set_shader_parameter("color_light", light)
	return mat


func _plaza_sdf(p: Vector2) -> float:
	var q := p.abs() - Vector2(PLAZA_HALF - PLAZA_CORNER, PLAZA_HALF - PLAZA_CORNER)
	return Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - PLAZA_CORNER


func _make_tree_types() -> Array:
	var trunk_mat := MeshFactory.material(Color(0.47, 0.32, 0.22), 0.92)
	var greens := [
		_foliage_material(Color(0.22, 0.48, 0.18), Color(0.48, 0.74, 0.28)),
		_foliage_material(Color(0.17, 0.40, 0.17), Color(0.36, 0.64, 0.26)),
		_foliage_material(Color(0.36, 0.52, 0.14), Color(0.70, 0.80, 0.30)),
	]
	var pine_mat := _foliage_material(Color(0.10, 0.30, 0.20), Color(0.24, 0.50, 0.30))
	var types: Array = []
	# Laubbäume (runde Krone aus mehreren Blobs)
	for v in range(3):
		var trunk_h := 2.0 + v * 0.35
		var trunk := MeshFactory.cylinder(0.24, 0.15, trunk_h + 0.4, 10, 0.06)
		var parts: Array = []
		var blob_count := 4 + v
		for b in range(blob_count):
			var ang := TAU * b / blob_count + v
			var rad := 1.15 + 0.25 * sin(b * 1.7 + v)
			var off := Vector3(cos(ang) * 0.75, trunk_h + 0.9 + 0.35 * sin(b * 2.3), sin(ang) * 0.75)
			parts.append([MeshFactory.blob(rad, 0.16, 100 + v * 10 + b, Vector3.ONE, 22, 14), Transform3D(Basis(), off)])
		parts.append([MeshFactory.blob(1.35, 0.15, 300 + v, Vector3.ONE, 24, 16), Transform3D(Basis(), Vector3(0, trunk_h + 1.55, 0))])
		types.append({"trunk": trunk, "crown": MeshFactory.merge(parts), "trunk_mat": trunk_mat, "crown_mat": greens[v], "height": trunk_h})
	# Nadelbaum (gestapelte Kegel)
	var pine_parts: Array = []
	for k in range(4):
		var r := 1.5 - k * 0.32
		var cone := MeshFactory.cylinder(r, 0.05, 1.5, 14, 0.08)
		pine_parts.append([cone, Transform3D(Basis(), Vector3(0, 1.3 + k * 0.95, 0))])
	types.append({"trunk": MeshFactory.cylinder(0.2, 0.13, 2.0, 8, 0.04), "crown": MeshFactory.merge(pine_parts),
		"trunk_mat": trunk_mat, "crown_mat": pine_mat, "height": 1.6})
	return types


func _place_tree(types: Array, pos: Vector3, type_index: int, scale_f: float) -> void:
	var t: Dictionary = types[type_index]
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = _rng.randf() * TAU
	root.scale = Vector3.ONE * scale_f
	add_child(root)
	var trunk := MeshInstance3D.new()
	trunk.mesh = t["trunk"]
	trunk.material_override = t["trunk_mat"]
	trunk.position.y = -0.3
	root.add_child(trunk)
	var crown := MeshInstance3D.new()
	crown.mesh = t["crown"]
	crown.material_override = t["crown_mat"]
	root.add_child(crown)
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_PROPS
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.26
	shape.height = 3.0
	col.shape = shape
	col.position.y = 1.5
	body.add_child(col)
	root.add_child(body)


func _build_trees() -> void:
	var types := _make_tree_types()
	var placed := 0
	var attempts := 0
	# Nahe Bäume rund um den Platz
	while placed < 46 and attempts < 2000:
		attempts += 1
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(37.0, 88.0)
		var p := Vector2(cos(ang), sin(ang)) * r
		if _plaza_sdf(p) < 5.0 or _too_close(p, 7.0):
			continue
		_tree_spots.append(p)
		var type_index := 3 if _rng.randf() < 0.28 else _rng.randi_range(0, 2)
		_place_tree(types, Vector3(p.x, terrain_height(p.x, p.y), p.y), type_index, _rng.randf_range(0.85, 1.35))
		placed += 1
	# Bäume auf den Hügeln
	placed = 0
	attempts = 0
	while placed < 90 and attempts < 3000:
		attempts += 1
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(95.0, 260.0)
		var p := Vector2(cos(ang), sin(ang)) * r
		if _too_close(p, 9.0):
			continue
		_tree_spots.append(p)
		var type_index := 3 if _rng.randf() < 0.45 else _rng.randi_range(0, 2)
		_place_tree(types, Vector3(p.x, terrain_height(p.x, p.y) - 0.2, p.y), type_index, _rng.randf_range(1.0, 1.7))
		placed += 1


func _too_close(p: Vector2, min_dist: float) -> bool:
	for s in _tree_spots:
		if s.distance_to(p) < min_dist:
			return true
	return false


func _build_bushes_and_rocks() -> void:
	var bush_mats := [
		_foliage_material(Color(0.20, 0.45, 0.20), Color(0.42, 0.70, 0.30)),
		_foliage_material(Color(0.26, 0.46, 0.16), Color(0.55, 0.74, 0.30)),
	]
	var bush_meshes: Array[ArrayMesh] = []
	for i in range(4):
		bush_meshes.append(MeshFactory.blob(0.75, 0.2, 500 + i, Vector3(1.0, 0.72, 1.0), 20, 12))
	# Büsche entlang des Platzrandes
	var count := 0
	var tries := 0
	while count < 44 and tries < 1500:
		tries += 1
		var side := _rng.randi_range(0, 3)
		var along := _rng.randf_range(-PLAZA_HALF + 4.0, PLAZA_HALF - 4.0)
		var out := _rng.randf_range(1.6, 4.5)
		var p := Vector2.ZERO
		match side:
			0: p = Vector2(along, -PLAZA_HALF - out)
			1: p = Vector2(along, PLAZA_HALF + out)
			2: p = Vector2(-PLAZA_HALF - out, along)
			_: p = Vector2(PLAZA_HALF + out, along)
		if _too_close(p, 2.2):
			continue
		_tree_spots.append(p)
		var mi := MeshInstance3D.new()
		mi.mesh = bush_meshes[_rng.randi() % bush_meshes.size()]
		mi.material_override = bush_mats[_rng.randi() % bush_mats.size()]
		mi.position = Vector3(p.x, 0.25, p.y)
		mi.rotation.y = _rng.randf() * TAU
		mi.scale = Vector3.ONE * _rng.randf_range(0.8, 1.4)
		add_child(mi)
		count += 1

	# Steine (kletterbar)
	if park_mode:
		return
	var rock_mat := MeshFactory.material(Color(0.62, 0.61, 0.60), 0.9)
	for i in range(26):
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(36.0, 95.0)
		var p := Vector2(cos(ang), sin(ang)) * r
		if _too_close(p, 3.0):
			continue
		_tree_spots.append(p)
		var size := _rng.randf_range(0.45, 1.3)
		var mesh := MeshFactory.blob(size, 0.28, 900 + i, Vector3(1.0, _rng.randf_range(0.5, 0.8), 1.0), 18, 12, 1.1)
		var body := StaticBody3D.new()
		body.collision_layer = Game.LAYER_WORLD
		body.position = Vector3(p.x, terrain_height(p.x, p.y) - size * 0.15, p.y)
		body.rotation.y = _rng.randf() * TAU
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = rock_mat
		body.add_child(mi)
		var col := CollisionShape3D.new()
		col.shape = mesh.create_convex_shape(true, true)
		body.add_child(col)
		add_child(body)


# --------------------------------------------------------------------------------------------
# Gras & Blumen
# --------------------------------------------------------------------------------------------

func _make_grass_tuft() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for b in range(7):
		var ang := rng.randf() * TAU
		var facing := Vector3(cos(ang), 0, sin(ang))
		var side := Vector3(-facing.z, 0, facing.x)
		var base := Vector3(rng.randf_range(-0.13, 0.13), 0, rng.randf_range(-0.13, 0.13))
		var h := rng.randf_range(0.2, 0.42)
		var w := rng.randf_range(0.025, 0.045)
		var lean := facing * rng.randf_range(0.03, 0.15)
		var start := verts.size()
		for s in range(4):
			var t := s / 3.0
			var center := base + Vector3.UP * h * t + lean * t * t
			var width := w * (1.0 - t * 0.92)
			verts.append(center - side * width)
			verts.append(center + side * width)
			normals.append(facing)
			normals.append(facing)
			uvs.append(Vector2(0.0, 1.0 - t))
			uvs.append(Vector2(1.0, 1.0 - t))
		for s in range(3):
			var i0 := start + s * 2
			indices.append_array([i0, i0 + 2, i0 + 1, i0 + 1, i0 + 2, i0 + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _build_grass() -> void:
	var tuft := _make_grass_tuft()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/grass.gdshader")
	var chunk := 12.0
	var radius := 50.0
	var steps := int(ceil(radius / chunk))
	for cz in range(-steps, steps):
		for cx in range(-steps, steps):
			var origin := Vector2(cx * chunk, cz * chunk)
			var center := origin + Vector2(chunk, chunk) * 0.5
			if center.length() > radius + chunk:
				continue
			# Chunks komplett im Platz überspringen
			if _plaza_sdf(center) < -chunk * 0.75:
				continue
			var transforms: Array[Transform3D] = []
			var target := int(chunk * chunk * (4.5 if park_mode else 7.0))
			for i in range(target):
				var p := origin + Vector2(_rng.randf() * chunk, _rng.randf() * chunk)
				if _plaza_sdf(p) < 0.35 or p.length() > radius:
					continue
				if park_mode and maxf(absf(p.x), absf(p.y)) > PARK_LIMIT:
					continue
				var b := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.75, 1.3))
				transforms.append(Transform3D(b, Vector3(p.x, 0.0, p.y)))
			if transforms.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = tuft
			mm.instance_count = transforms.size()
			for i in transforms.size():
				mm.set_instance_transform(i, transforms[i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = mm
			node.material_override = mat
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end = 50.0 if park_mode else 60.0
			node.visibility_range_end_margin = 6.0
			node.set_meta("full_count", transforms.size())
			add_child(node)
			_grass_nodes.append(node)


func _build_flowers() -> void:
	var stem_mesh := MeshFactory.cylinder(0.008, 0.006, 0.26, 5, 0.002)
	var head_mesh := MeshFactory.blob(0.045, 0.25, 4242, Vector3(1.0, 0.6, 1.0), 7, 4, 6.0)
	var colors := [Color(1, 1, 1), Color(1.0, 0.85, 0.3), Color(1.0, 0.55, 0.7), Color(0.75, 0.6, 1.0), Color(1.0, 0.5, 0.4)]
	var stem_xf: Array[Transform3D] = []
	var head_xf: Array[Transform3D] = []
	var head_col: Array[Color] = []
	var placed := 0
	var tries := 0
	while placed < (380 if park_mode else 1400) and tries < 6000:
		tries += 1
		var lim := PARK_LIMIT - 1.5 if park_mode else 58.0
		var cluster := Vector2(_rng.randf_range(-lim, lim), _rng.randf_range(-lim, lim))
		if _plaza_sdf(cluster) < 1.5:
			continue
		var col: Color = colors[_rng.randi() % colors.size()]
		for k in range(_rng.randi_range(6, 14)):
			var p := cluster + Vector2(_rng.randfn(0.0, 0.9), _rng.randfn(0.0, 0.9))
			if _plaza_sdf(p) < 0.6 or (park_mode and maxf(absf(p.x), absf(p.y)) > PARK_LIMIT):
				continue
			var s := _rng.randf_range(0.8, 1.25)
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s)
			var pos := Vector3(p.x, 0.0, p.y)
			stem_xf.append(Transform3D(basis, pos))
			head_xf.append(Transform3D(basis, pos + Vector3.UP * 0.26 * s))
			head_col.append(col)
			placed += 1
	var stem_mat := MeshFactory.material(Color(0.3, 0.55, 0.22), 0.9)
	var head_mat := StandardMaterial3D.new()
	head_mat.vertex_color_use_as_albedo = true
	head_mat.roughness = 0.7
	head_mat.backlight_enabled = true
	head_mat.backlight = Color(0.4, 0.4, 0.4)
	for pass_i in range(2):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = pass_i == 1
		mm.mesh = stem_mesh if pass_i == 0 else head_mesh
		var xfs: Array[Transform3D] = stem_xf if pass_i == 0 else head_xf
		mm.instance_count = xfs.size()
		for i in xfs.size():
			mm.set_instance_transform(i, xfs[i])
			if pass_i == 1:
				mm.set_instance_color(i, head_col[i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = stem_mat if pass_i == 0 else head_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_flower_nodes.append(node)


func _apply_quality(level: int) -> void:
	var fraction := 0.0
	match level:
		Game.Quality.LOW:
			fraction = 0.0
		Game.Quality.MEDIUM:
			fraction = 0.35
		Game.Quality.HIGH:
			fraction = 0.5
		_:
			fraction = 1.0
	for node in _grass_nodes:
		var full: int = node.get_meta("full_count")
		node.multimesh.visible_instance_count = int(full * fraction)
		node.visible = fraction > 0.0
	for lamp in _shadow_lamps:
		lamp.light.shadow_enabled = level >= Game.Quality.ULTRA


func register_lamps(cycle: DayNightCycle) -> void:
	for lamp in lamps:
		cycle.register_lamp(lamp)
