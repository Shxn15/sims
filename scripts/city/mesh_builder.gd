class_name MeshBuilder
extends RefCounted
## Sammelt Geometrie für große, zusammengeführte Meshes (wenige Draw-Calls = gute Performance).
##
## Vertex-Daten:
##   COLOR  = Grundfarbe
##   UV     = Musterkoordinaten in Metern (z. B. für Ziegel, Fliesen, Holzdielen)
##   UV2.x  = Material-ID (siehe shaders/city_building.gdshader, Konstanten unten)
##   UV2.y  = Zufallswert 0..1 (Variation, z. B. welche Fenster nachts leuchten)
##
## Alle Funktionen sind reine Datenoperationen (Packed-Arrays) und damit thread-sicher.
## Godot rendert Dreiecke im Uhrzeigersinn (von vorne gesehen) als Vorderseite.

const MAT_PLAIN := 0
const MAT_PLASTER := 1
const MAT_BRICK := 2
const MAT_SIDING := 3
const MAT_ROOF := 4
const MAT_WOOD_FLOOR := 5
const MAT_TILES := 6
const MAT_CONCRETE := 7
const MAT_FABRIC := 8
const MAT_METAL := 9
const MAT_WINDOW := 10      ## undurchsichtiges Fassadenfenster, leuchtet nachts zufällig
const MAT_LAMP := 11        ## leuchtet nachts
const MAT_PAVING := 12      ## Gehweg-Platten (UV.x = Abstand zum Bordstein)
const MAT_PARKING := 13     ## Asphalt mit Parkbucht-Linien
const MAT_GRASS := 14
const MAT_WATER := 15
const MAT_SCREEN := 16      ## Fernseher / Displays (leicht leuchtend)
const MAT_GLOSSY := 17      ## glänzend (Keramik, Lack)
const MAT_STRIPES := 18     ## Wellen-/Zebrapflaster (Promenaden), UV = Meter

const FACE_PX := 1
const FACE_NX := 2
const FACE_PY := 4
const FACE_NY := 8
const FACE_PZ := 16
const FACE_NZ := 32
const FACES_ALL := 63
const FACES_NO_BOTTOM := 63 & ~8

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var indices := PackedInt32Array()

## Optional: gesammelte Dreiecke für eine Trimesh-Kollision (ConcavePolygonShape3D).
var collect_faces := false
var faces := PackedVector3Array()

static var _arrays_cache := {}


func is_empty() -> bool:
	return indices.is_empty()


func vertex_count() -> int:
	return verts.size()


func add_vertex(p: Vector3, n: Vector3, c: Color, uv: Vector2, uv2: Vector2) -> int:
	verts.append(p)
	normals.append(n)
	colors.append(c)
	uvs.append(uv)
	uv2s.append(uv2)
	return verts.size() - 1


## Automatische Musterkoordinaten (Meter): senkrechte Flächen -> (entlang, Höhe), waagrechte -> (x, z).
static func auto_uv(p: Vector3, n: Vector3) -> Vector2:
	if absf(n.y) > 0.7:
		return Vector2(p.x, p.z)
	var t := Vector3(-n.z, 0.0, n.x).normalized()
	return Vector2(p.dot(t), p.y)


## Dreieck (a, b, c im Uhrzeigersinn von vorne). Normale wird berechnet.
func add_tri(a: Vector3, b: Vector3, c: Vector3, col: Color, mat := 0, rnd := 0.0) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-14:
		return
	n = n.normalized()
	var m := Vector2(mat, rnd)
	var i := verts.size()
	add_vertex(a, n, col, auto_uv(a, n), m)
	add_vertex(b, n, col, auto_uv(b, n), m)
	add_vertex(c, n, col, auto_uv(c, n), m)
	indices.append_array([i, i + 1, i + 2])
	if collect_faces:
		faces.append_array([a, b, c])


## Viereck a-b-c-d im Uhrzeigersinn von vorne (flach schattiert).
func add_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, mat := 0, rnd := 0.0) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-14:
		n = (d - a).cross(c - a)
		if n.length_squared() < 1e-14:
			return
	n = n.normalized()
	var m := Vector2(mat, rnd)
	var i := verts.size()
	add_vertex(a, n, col, auto_uv(a, n), m)
	add_vertex(b, n, col, auto_uv(b, n), m)
	add_vertex(c, n, col, auto_uv(c, n), m)
	add_vertex(d, n, col, auto_uv(d, n), m)
	indices.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	if collect_faces:
		faces.append_array([a, b, c, a, c, d])


## Viereck mit eigenen UVs.
func add_quad_uv(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2,
		col: Color, mat := 0, rnd := 0.0) -> void:
	var n := (c - a).cross(b - a)
	if n.length_squared() < 1e-14:
		n = (d - a).cross(c - a)
		if n.length_squared() < 1e-14:
			return
	n = n.normalized()
	var m := Vector2(mat, rnd)
	var i := verts.size()
	add_vertex(a, n, col, ua, m)
	add_vertex(b, n, col, ub, m)
	add_vertex(c, n, col, uc, m)
	add_vertex(d, n, col, ud, m)
	indices.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	if collect_faces:
		faces.append_array([a, b, c, a, c, d])


## Quader. xf = Mittelpunkt + Ausrichtung (Basis ohne Skalierung), size = volle Kantenlängen.
## faces = Bitmaske der zu erzeugenden Seiten (FACE_*), z. B. ohne Unterseite.
func add_box(xf: Transform3D, size: Vector3, col: Color, mat := 0, rnd := 0.0, face_mask := FACES_ALL) -> void:
	var h := size * 0.5
	var bx := xf.basis.x * h.x
	var by := xf.basis.y * h.y
	var bz := xf.basis.z * h.z
	var o := xf.origin
	# Ecken: Vorzeichen (x, y, z)
	var p000 := o - bx - by - bz
	var p100 := o + bx - by - bz
	var p010 := o - bx + by - bz
	var p110 := o + bx + by - bz
	var p001 := o - bx - by + bz
	var p101 := o + bx - by + bz
	var p011 := o - bx + by + bz
	var p111 := o + bx + by + bz
	if face_mask & FACE_PX:
		add_quad(p101, p111, p110, p100, col, mat, rnd)
	if face_mask & FACE_NX:
		add_quad(p000, p010, p011, p001, col, mat, rnd)
	if face_mask & FACE_PY:
		add_quad(p010, p110, p111, p011, col, mat, rnd)
	if face_mask & FACE_NY:
		add_quad(p001, p101, p100, p000, col, mat, rnd)
	if face_mask & FACE_PZ:
		add_quad(p001, p011, p111, p101, col, mat, rnd)
	if face_mask & FACE_NZ:
		add_quad(p100, p110, p010, p000, col, mat, rnd)


## Achsparalleler Quader im Koordinatensystem 'frame' (lokal min/max).
func add_box_local(frame: Transform3D, lo: Vector3, hi: Vector3, col: Color, mat := 0, rnd := 0.0, face_mask := FACES_ALL) -> void:
	var c := (lo + hi) * 0.5
	add_box(Transform3D(frame.basis, frame * c), (hi - lo).abs(), col, mat, rnd, face_mask)


## Prisma mit n Seiten (Zylinder-Ersatz) entlang +Y von Höhe 0 bis height.
func add_cylinder(xf: Transform3D, r_bottom: float, r_top: float, height: float, sides: int, col: Color, mat := 0,
		rnd := 0.0, cap_top := true, cap_bottom := false) -> void:
	var m := Vector2(mat, rnd)
	var base := verts.size()
	var slope := (r_bottom - r_top) / maxf(height, 0.001)
	for i in range(sides + 1):
		var a := TAU * i / sides
		var dir := Vector3(cos(a), 0.0, sin(a))
		var n := xf.basis * (dir + Vector3(0.0, slope, 0.0)).normalized()
		var pb := xf * (dir * r_bottom)
		var pt := xf * (dir * r_top + Vector3(0.0, height, 0.0))
		var u := float(i) / sides * TAU * maxf(r_bottom, r_top)
		add_vertex(pb, n, col, Vector2(u, 0.0), m)
		add_vertex(pt, n, col, Vector2(u, height), m)
	for i in range(sides):
		var i0 := base + i * 2
		indices.append_array([i0, i0 + 3, i0 + 1, i0, i0 + 2, i0 + 3])
		if collect_faces:
			faces.append_array([verts[i0], verts[i0 + 3], verts[i0 + 1], verts[i0], verts[i0 + 2], verts[i0 + 3]])
	if cap_top and r_top > 0.001:
		_add_disc(xf, height, r_top, sides, col, m, true)
	if cap_bottom and r_bottom > 0.001:
		_add_disc(xf, 0.0, r_bottom, sides, col, m, false)


func _add_disc(xf: Transform3D, y: float, r: float, sides: int, col: Color, m: Vector2, up: bool) -> void:
	var n := (xf.basis * (Vector3.UP if up else Vector3.DOWN)).normalized()
	var center := add_vertex(xf * Vector3(0.0, y, 0.0), n, col, Vector2.ZERO, m)
	var first := verts.size()
	for i in range(sides):
		var a := TAU * i / sides
		var p := Vector3(cos(a) * r, y, sin(a) * r)
		add_vertex(xf * p, n, col, Vector2(p.x, p.z), m)
	for i in range(sides):
		var a := first + i
		var b := first + (i + 1) % sides
		if up:
			indices.append_array([center, a, b])
		else:
			indices.append_array([center, b, a])


## Fügt ein vorhandenes Mesh (z. B. aus MeshFactory) transformiert hinzu.
## Ohne Vertexfarben wird 'col' verwendet; UVs werden automatisch aus der Lage berechnet.
func add_arrays(arrays: Array, xf: Transform3D, col: Color, mat := 0, rnd := 0.0) -> void:
	var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var src_n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var src_i: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	var base := verts.size()
	var m := Vector2(mat, rnd)
	for k in range(src_v.size()):
		var p := xf * src_v[k]
		var n := (nb * src_n[k]).normalized()
		add_vertex(p, n, col, auto_uv(p, n), m)
	for k in range(src_i.size()):
		indices.append(base + src_i[k])
	if collect_faces:
		for k in range(0, src_i.size(), 3):
			faces.append_array([verts[base + src_i[k]], verts[base + src_i[k + 1]], verts[base + src_i[k + 2]]])


## Abgerundete Box (gecacht nach Größe), Mittelpunkt im Ursprung von xf.
func add_rounded_box(xf: Transform3D, size: Vector3, radius: float, col: Color, mat := 0, rnd := 0.0) -> void:
	var key := "rb_%.3f_%.3f_%.3f_%.3f" % [size.x, size.y, size.z, radius]
	var arrays: Array = _arrays_cache.get(key, [])
	if arrays.is_empty():
		arrays = MeshFactory.rounded_box(size, radius, 2).surface_get_arrays(0)
		_arrays_cache[key] = arrays
	add_arrays(arrays, xf, col, mat, rnd)


## Verformte Kugel (gecacht), z. B. Büsche/Pflanzen.
func add_blob(xf: Transform3D, radius: float, squash: Vector3, seed_value: int, col: Color, mat := 0, rnd := 0.0) -> void:
	var key := "blob_%.3f_%d_%.2f_%.2f" % [radius, seed_value, squash.x, squash.y]
	var arrays: Array = _arrays_cache.get(key, [])
	if arrays.is_empty():
		arrays = MeshFactory.blob(radius, 0.18, seed_value, squash, 14, 9).surface_get_arrays(0)
		_arrays_cache[key] = arrays
	add_arrays(arrays, xf, col, mat, rnd)


## Hängt einen anderen Builder an.
func append(other: MeshBuilder) -> void:
	var base := verts.size()
	verts.append_array(other.verts)
	normals.append_array(other.normals)
	colors.append_array(other.colors)
	uvs.append_array(other.uvs)
	uv2s.append_array(other.uv2s)
	for k in range(other.indices.size()):
		indices.append(base + other.indices[k])
	if collect_faces:
		faces.append_array(other.faces)


func get_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func commit(mesh: ArrayMesh = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if not is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, get_arrays())
	return mesh
