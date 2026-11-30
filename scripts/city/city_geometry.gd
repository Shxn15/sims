class_name CityGeometry
extends RefCounted
## Erzeugt aus dem CityPlan die Geometrie-Daten (thread-sicher, nur Arrays):
## Gelände-Chunks, Straßen, Gehwege, Gebäude, Deko-Instanzen, Lichter, Türen.

const CHUNK := 75.0
const CHUNK_CELLS := 30                 ## Geländezellen pro Chunk (75 m / 2,5 m)
const CHUNKS_X := 8                     ## 600 m Ost-West
const CHUNKS_Z := 12                    ## 900 m Nord-Süd (Stadt, Strandviertel, flaches Meer)

var plan: CityPlan
var rng := RandomNumberGenerator.new()

## Vector2i -> {"road": MeshBuilder, "city": MeshBuilder, "glass": MeshBuilder, "terrain": Array, "terrain_faces": PackedVector3Array, "boxes": Array}
var chunks := {}
## Deko-Instanzen: Typ -> Array[Transform3D]
var props := {}
## Straßenlaternen: Array[Transform3D] (Fuß, Ausrichtung)
var lamps: Array[Transform3D] = []
## Innenlichter: {"pos": Vector3, "energy": float, "range": float, "kind": String, "building": int}
var lights: Array[Dictionary] = []
## Türen: {"xf": Transform3D (Scharnier unten), "w", "h", "t", "color", "open_sign", "building": int}
var doors: Array[Dictionary] = []
## Dachgruppen (werden ausgeblendet, wenn man drin ist): {"builder": MeshBuilder, "xf": Transform3D, "half": Vector3, "building": int}
var roofs: Array[Dictionary] = []
## Beschriftungen: {"text", "xf": Transform3D, "size": float, "color": Color, "outline": bool}
var labels: Array[Dictionary] = []


func build(p: CityPlan) -> void:
	plan = p
	rng.seed = 4242
	_build_terrain()
	plan.net.build_meshes(get_builder)
	_build_buildings()
	_build_street_props()
	_build_park_props()
	BeachGen.new(self).build()


func chunk_key(pos: Vector3) -> Vector2i:
	return Vector2i(clampi(int(floor((pos.x - CityPlan.ORIGIN) / CHUNK)), 0, CHUNKS_X - 1),
			clampi(int(floor((pos.z - CityPlan.ORIGIN) / CHUNK)), 0, CHUNKS_Z - 1))


func get_chunk(key: Vector2i) -> Dictionary:
	if not chunks.has(key):
		var road := MeshBuilder.new()
		road.collect_faces = true
		chunks[key] = {"road": road, "city": MeshBuilder.new(), "interior": MeshBuilder.new(), "glass": MeshBuilder.new(), "detail": MeshBuilder.new(),
			"terrain": [], "terrain_faces": PackedVector3Array(), "boxes": []}
	return chunks[key]


## kind: "road", "city", "interior", "glass"
func get_builder(pos: Vector3, kind: String) -> MeshBuilder:
	return get_chunk(chunk_key(pos))[kind]


func add_collision_box(pos: Vector3, xf: Transform3D, size: Vector3) -> void:
	get_chunk(chunk_key(pos))["boxes"].append([xf, size])


func add_prop(kind: String, xf: Transform3D) -> void:
	if not props.has(kind):
		props[kind] = []
	props[kind].append(xf)


# ============================================================================================
# Gelände
# ============================================================================================

func _build_terrain() -> void:
	var h := plan.heights
	var cell := CityPlan.CELL
	for cz in range(CHUNKS_Z):
		for cx in range(CHUNKS_X):
			var key := Vector2i(cx, cz)
			var verts := PackedVector3Array()
			var normals := PackedVector3Array()
			var uvs := PackedVector2Array()
			var indices := PackedInt32Array()
			var faces := PackedVector3Array()
			var i0 := cx * CHUNK_CELLS
			var j0 := cz * CHUNK_CELLS
			var row := CHUNK_CELLS + 1
			for j in range(j0, j0 + row):
				for i in range(i0, i0 + row):
					var x := plan.vx(i)
					var z := plan.vz(j)
					var y := h[plan.idx(i, j)]
					var hl := h[plan.idx(maxi(i - 1, 0), j)]
					var hr := h[plan.idx(mini(i + 1, CityPlan.NX), j)]
					var hd := h[plan.idx(i, maxi(j - 1, 0))]
					var hu := h[plan.idx(i, mini(j + 1, CityPlan.NZ))]
					verts.append(Vector3(x, y, z))
					normals.append(Vector3(hl - hr, 2.0 * cell, hd - hu).normalized())
					uvs.append(Vector2(x, z))
			for j in range(CHUNK_CELLS):
				for i in range(CHUNK_CELLS):
					var a := j * row + i
					var b := a + 1
					var c := a + row + 1
					var d := a + row
					indices.append_array([a, b, c, a, c, d])
					faces.append_array([verts[a], verts[b], verts[c], verts[a], verts[c], verts[d]])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_INDEX] = indices
			var ch := get_chunk(key)
			ch["terrain"] = arrays
			ch["terrain_faces"] = faces


## Fernes Gelände (Berge) als grobes Ring-Mesh ohne Kollision.
func build_far_terrain() -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var size := 2400.0
	var cells := 48
	var step := size / cells
	var half := size * 0.5
	var row := cells + 1
	for j in range(row):
		for i in range(row):
			var x := -half + i * step
			var z := -half + j * step
			var y := plan.natural(x, z) - 0.5
			# innerhalb der Stadt unter dem Detailgelände verstecken
			if CityPlan.in_grid(x, z) and absf(x) < 299.0 and z > -299.0 and z < 599.0:
				y -= 4.0
			var e := step * 0.5
			var dx := (plan.natural(x + e, z) - plan.natural(x - e, z)) / (2.0 * e)
			var dz := (plan.natural(x, z + e) - plan.natural(x, z - e)) / (2.0 * e)
			verts.append(Vector3(x, y, z))
			normals.append(Vector3(-dx, 1.0, -dz).normalized())
			uvs.append(Vector2(x, z))
	for j in range(cells):
		for i in range(cells):
			var a := j * row + i
			indices.append_array([a, a + 1, a + row + 1, a, a + row + 1, a + row])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


# ============================================================================================
# Gebäude
# ============================================================================================

func _build_buildings() -> void:
	var gen := BuildingGen.new(self)
	for i in range(plan.buildings.size()):
		gen.build(plan.buildings[i], i)


# ============================================================================================
# Straßen-Deko: Laternen, Bäume, Bänke, Hydranten
# ============================================================================================

func _build_street_props() -> void:
	var net := plan.net
	for e in net.edges:
		var s0 := e.trim_a + 6.0
		var s1 := e.length - e.trim_b - 6.0
		if s1 <= s0:
			continue
		var span := s1 - s0
		var count := maxi(1, int(round(span / 30.0)))
		var step := span / count
		var side := 1.0 if e.id % 2 == 0 else -1.0
		for k in range(count + 1):
			var s := s0 + k * step
			var c := net.point_at(e, s)
			var t := net.tangent_at(e, s)
			var r := RoadNetwork.right_of(t)
			var p := c + r * side * (e.half_width + 0.55) + Vector3(0, RoadNetwork.CURB_H, 0)
			if _blocked_by_building(p, 0.8):
				side = -side
				continue
			var face := -r * side
			lamps.append(Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), p))
			side = -side
		# Straßenbäume, Bänke, Hydranten auf breiten Gehwegen (abwechselnd zwischen den Laternen)
		if e.sidewalk >= 2.4:
			var coastal_edge := CityLayout.is_coastal(net.point_at(e, (s0 + s1) * 0.5).x, net.point_at(e, (s0 + s1) * 0.5).z)
			var spacing := 15.0 if coastal_edge else 24.0
			var trees := int(span / spacing)
			for k in range(trees):
				var s := s0 + spacing * 0.5 + k * spacing + rng.randf_range(-2.0, 2.0)
				if s > s1:
					break
				var sd := -1.0 if rng.randf() < 0.5 else 1.0
				var zone := e.zone_left if sd < 0.0 else e.zone_right
				var c := net.point_at(e, s)
				var r := RoadNetwork.right_of(net.tangent_at(e, s))
				var p := c + r * sd * (e.half_width + e.sidewalk - 0.7) + Vector3(0, RoadNetwork.CURB_H, 0)
				if _blocked_by_building(p, 1.6):
					continue
				var roll := rng.randf()
				var coastal := CityLayout.is_coastal(p.x, p.z)
				if (zone == "shop" or zone == "deco_shop") and roll < 0.5:
					var face := -r * sd
					add_prop("bench", Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), p + r * sd * 0.2))
				elif coastal and roll < 0.92:
					# Strandviertel: Palmenalleen statt Laubbäume
					add_prop(_palm_kind(), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.1)), p))
				elif roll < 0.8:
					add_prop("tree_%d" % rng.randi_range(0, 2), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.75, 0.95)), p))
				elif roll < 0.9:
					add_prop("hydrant", Transform3D(Basis(Vector3.UP, rng.randf() * TAU), c + r * sd * (e.half_width + 0.5) + Vector3(0, RoadNetwork.CURB_H, 0)))
				else:
					add_prop("bin", Transform3D(Basis(), p))


func _blocked_by_building(p: Vector3, margin: float) -> bool:
	for b in plan.buildings:
		var bp: Vector3 = b["pos"]
		if absf(bp.x - p.x) > 40.0 or absf(bp.z - p.z) > 40.0:
			continue
		var yaw: float = b["yaw"]
		var dx := p.x - bp.x
		var dz := p.z - bp.z
		var lx := dx * cos(yaw) - dz * sin(yaw)
		var lz := dx * sin(yaw) + dz * cos(yaw)
		if absf(lx) < float(b["w"]) * 0.5 + margin and absf(lz) < float(b["d"]) * 0.5 + margin:
			return true
	return false


## Bäume, Bänke und Blumen im Park rund um den Parcours und an freien Stellen.
func _build_park_props() -> void:
	var placed: Array[Vector2] = []
	var tries := 0
	while placed.size() < 34 and tries < 3000:
		tries += 1
		var p := Vector2(rng.randf_range(-40.0, 40.0), rng.randf_range(-40.0, 40.0))
		var q := p.abs() - Vector2(25.0, 25.0)
		var sdf := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 5.0
		if sdf < 4.5 or maxf(absf(p.x), absf(p.y)) > 39.5:
			continue
		var ok := true
		for o in placed:
			if o.distance_to(p) < 6.5:
				ok = false
				break
		if not ok:
			continue
		placed.append(p)
		var y := plan.height_at(p.x, p.y)
		var kind := "tree_3" if rng.randf() < 0.25 else "tree_%d" % rng.randi_range(0, 2)
		add_prop(kind, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.9, 1.25)), Vector3(p.x, y, p.y)))
	# Bänke am Platzrand (Blick zur Mitte)
	for k in range(12):
		var ang := TAU * (k + 0.5) / 12.0
		var dir := Vector2(cos(ang), sin(ang))
		var t := 33.5 / maxf(absf(dir.x), absf(dir.y))
		var p := dir * minf(t, 38.0)
		var y := plan.height_at(p.x, p.y)
		var face := -Vector3(dir.x, 0, dir.y)
		add_prop("bench", Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), Vector3(p.x, y, p.y)))
	# Wildwuchs: Bäume auf freien Flächen außerhalb der Bebauung (im Strandviertel Palmen)
	tries = 0
	var wild := 0
	while wild < 240 and tries < 9000:
		tries += 1
		var x := rng.randf_range(-285.0, 285.0)
		var z := rng.randf_range(-285.0, 388.0)
		if maxf(absf(x), absf(z)) < 46.0:
			continue
		if plan.road_clearance(x, z) < 3.0:
			continue
		if plan.sample(plan.plot_e, x, z) < 4.0:
			continue
		var y := plan.height_at(x, z)
		var kind := "tree_3" if (z < -150.0 or rng.randf() < 0.3) else "tree_%d" % rng.randi_range(0, 2)
		var scale := rng.randf_range(0.9, 1.5)
		if CityLayout.is_coastal(x, z):
			kind = _palm_kind() if rng.randf() < 0.85 else "bush"
			scale = rng.randf_range(0.8, 1.15)
		add_prop(kind, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale), Vector3(x, y - 0.1, z)))
		wild += 1


func _palm_kind() -> String:
	var r := rng.randf()
	return "palm_0" if r < 0.42 else ("palm_1" if r < 0.7 else "palm_2")
