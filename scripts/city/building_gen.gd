class_name BuildingGen
extends RefCounted
## Prozedurale Gebäude im Cartoon-Stil (thread-sicher, schreibt nur in MeshBuilder/Listen).
##
## Lokales Koordinatensystem eines Gebäudes: Ursprung = Mitte der Grundfläche auf Grundstückshöhe,
## +Z = Vorderseite (zur Straße), +X = rechts (von innen gesehen links), +Y = oben.
## Häuser: betretbar (Tür mit [E]), Zimmer mit Möbeln; das Dach wird ausgeblendet, wenn man drin ist.

const M = preload("res://scripts/city/mesh_builder.gd")

const WALL_COLORS: Array[Color] = [
	Color(0.98, 0.93, 0.80), Color(0.78, 0.88, 0.96), Color(0.80, 0.93, 0.82), Color(1.0, 0.84, 0.74),
	Color(0.88, 0.83, 0.96), Color(1.0, 0.95, 0.68), Color(0.96, 0.96, 0.94), Color(0.97, 0.80, 0.82),
]
const ROOF_COLORS: Array[Color] = [
	Color(0.78, 0.38, 0.28), Color(0.36, 0.42, 0.56), Color(0.32, 0.32, 0.36), Color(0.62, 0.30, 0.26),
	Color(0.27, 0.52, 0.52), Color(0.55, 0.36, 0.48),
]
const DOOR_COLORS: Array[Color] = [
	Color(0.86, 0.26, 0.24), Color(0.22, 0.45, 0.75), Color(0.25, 0.6, 0.42), Color(0.98, 0.78, 0.25),
	Color(0.55, 0.35, 0.22), Color(0.95, 0.95, 0.95),
]
const PASTELS: Array[Color] = [
	Color(0.95, 0.55, 0.5), Color(0.5, 0.72, 0.95), Color(0.55, 0.82, 0.6), Color(0.98, 0.8, 0.4),
	Color(0.75, 0.6, 0.9), Color(0.4, 0.75, 0.75), Color(0.95, 0.65, 0.8), Color(0.62, 0.5, 0.4),
]
## Küstenhäuser im Strandviertel: weiß/pastell verputzt, Terrakotta-Dächer (mediterraner Stil wie in Miami)
const COAST_WALLS: Array[Color] = [
	Color(0.98, 0.96, 0.92), Color(0.97, 0.72, 0.72), Color(0.6, 0.86, 0.84), Color(0.98, 0.86, 0.55),
	Color(0.98, 0.96, 0.92), Color(0.8, 0.74, 0.96), Color(0.99, 0.78, 0.62),
]
const COAST_ROOFS: Array[Color] = [Color(0.82, 0.42, 0.26), Color(0.76, 0.36, 0.22), Color(0.88, 0.52, 0.32)]
const BEACH_SHOPS: Array = [
	["Surf & Sun", "fashion", Color(0.15, 0.7, 0.8)],
	["Eisdiele Kokos", "cafe", Color(0.98, 0.55, 0.7)],
	["Bademoden Bikini", "fashion", Color(0.98, 0.42, 0.3)],
	["Sonnenbrillen", "books", Color(0.3, 0.3, 0.4)],
	["Cocktailbar Mojito", "cafe", Color(0.35, 0.78, 0.4)],
	["Fischrestaurant", "cafe", Color(0.2, 0.5, 0.85)],
	["Souvenirs", "toys", Color(0.98, 0.7, 0.25)],
	["Saftbar Mango", "cafe", Color(0.98, 0.6, 0.2)],
	["Tattoo Studio", "salon", Color(0.45, 0.3, 0.65)],
	["Galerie Azur", "books", Color(0.3, 0.6, 0.9)],
	["Strandmode", "fashion", Color(0.95, 0.45, 0.65)],
	["Café Paradiso", "cafe", Color(0.9, 0.35, 0.45)],
]
const SHOPS: Array = [
	["Bäckerei Krume", "bakery", Color(0.95, 0.75, 0.35)],
	["Café Sonne", "cafe", Color(0.9, 0.4, 0.35)],
	["Blumen Lotte", "flowers", Color(0.5, 0.8, 0.45)],
	["Bücherwurm", "books", Color(0.35, 0.5, 0.8)],
	["Mode Mia", "fashion", Color(0.85, 0.45, 0.7)],
	["Pizzeria Luigi", "cafe", Color(0.3, 0.65, 0.35)],
	["Eiscafé Venezia", "cafe", Color(0.45, 0.75, 0.9)],
	["Friseur Schnitt", "salon", Color(0.6, 0.45, 0.8)],
	["Apotheke", "pharmacy", Color(0.3, 0.7, 0.45)],
	["Spielwaren Kunterbunt", "toys", Color(0.98, 0.6, 0.25)],
	["Obst & Gemüse", "grocery", Color(0.55, 0.75, 0.3)],
	["Elektro Blitz", "books", Color(0.3, 0.4, 0.6)],
]

var geo: CityGeometry
var rng := RandomNumberGenerator.new()
var xf := Transform3D()
var bpos := Vector3.ZERO
var bidx := 0
var city: MeshBuilder
var glass: MeshBuilder
var roof: MeshBuilder
var inner: MeshBuilder
var detail: MeshBuilder
var _outer: MeshBuilder
var _rnd := 0.0
var _shop_counter := 0


func _init(g: CityGeometry) -> void:
	geo = g


func build(b: Dictionary, index: int) -> void:
	rng.seed = int(b["seed"])
	bidx = index
	var p: Vector3 = b["pos"]
	xf = Transform3D(Basis(Vector3.UP, float(b["yaw"])), Vector3(p.x, float(b["y"]), p.z))
	bpos = xf.origin
	city = geo.get_builder(bpos, "city")
	_outer = city
	inner = geo.get_builder(bpos, "interior")
	detail = geo.get_builder(bpos, "detail")
	glass = geo.get_builder(bpos, "glass")
	roof = null
	_rnd = rng.randf()
	match String(b["type"]):
		"house", "villa":
			_house(b)
		"shop":
			_shop(b)
		"apt":
			_apartment(b)
		"garage":
			_garage(b)
		"supermarket":
			_supermarket(b)
		"parking":
			_parking(b)
		"lookout":
			_lookout(b)
		"fastfood":
			FastFoodBuilding.build(self, b)
		"deco":
			CoastBuildings.deco(self, b)
		"tower":
			CoastBuildings.tower(self, b)
		"promenade":
			CoastBuildings.promenade(self, b)
		"harbor":
			CoastBuildings.harbor(self, b)


# ============================================================================================
# Grundbausteine (lokale Koordinaten)
# ============================================================================================

func box(lo: Vector3, hi: Vector3, col: Color, mat := 0, collide := false, mb: MeshBuilder = null, faces := M.FACES_ALL) -> void:
	var c := (lo + hi) * 0.5
	var size := (hi - lo).abs()
	var wxf := Transform3D(xf.basis, xf * c)
	(mb if mb != null else city).add_box(wxf, size, col, mat, _rnd, faces)
	if collide:
		geo.add_collision_box(bpos, wxf, size)


func box_xf(local: Transform3D, size: Vector3, col: Color, mat := 0, collide := false, mb: MeshBuilder = null, faces := M.FACES_ALL) -> void:
	var wxf := xf * local
	(mb if mb != null else city).add_box(wxf, size, col, mat, _rnd, faces)
	if collide:
		geo.add_collision_box(bpos, wxf, size)


func rbox(center: Vector3, size: Vector3, radius: float, col: Color, mat := 0, mb: MeshBuilder = null, rot := Basis()) -> void:
	(mb if mb != null else city).add_rounded_box(xf * Transform3D(rot, center), size, radius, col, mat, _rnd)


func cyl(base: Vector3, r0: float, r1: float, h: float, sides: int, col: Color, mat := 0, mb: MeshBuilder = null) -> void:
	(mb if mb != null else city).add_cylinder(xf * Transform3D(Basis(), base), r0, r1, h, sides, col, mat, _rnd)


func blob(center: Vector3, radius: float, squash: Vector3, seed_value: int, col: Color, mat := M.MAT_PLAIN) -> void:
	city.add_blob(xf * Transform3D(Basis(), center), radius, squash, seed_value, col, mat, _rnd)


## Waagerechte Fläche (Oberseite nach oben) von lo bis hi auf Höhe y.
func floor_quad(x0: float, z0: float, x1: float, z1: float, y: float, col: Color, mat: int, mb: MeshBuilder = null) -> void:
	var a := xf * Vector3(x0, y, z0)
	var b := xf * Vector3(x1, y, z0)
	var c := xf * Vector3(x1, y, z1)
	var d := xf * Vector3(x0, y, z1)
	var target := mb if mb != null else city
	# Ausrichtung so, dass die Normale nach oben zeigt
	if ((c - a).cross(b - a)).y > 0.0:
		target.add_quad(a, b, c, d, col, mat, _rnd)
	else:
		target.add_quad(a, d, c, b, col, mat, _rnd)


func prop(kind: String, local: Transform3D) -> void:
	geo.add_prop(kind, xf * local)


func light(local_pos: Vector3, energy: float, rng_m: float, kind: String) -> void:
	geo.lights.append({"pos": xf * local_pos, "energy": energy, "range": rng_m, "kind": kind, "building": bidx})


func label(text: String, local_pos: Vector3, yaw_local: float, size: float, col: Color, outline := true, neon := false) -> void:
	var lxf := xf * Transform3D(Basis(Vector3.UP, yaw_local), local_pos)
	geo.labels.append({"text": text, "xf": lxf, "size": size, "color": col, "outline": outline, "neon": neon})


## Wand im Grundriss von a nach b (lokal x,z), Außennormale out. Höhe y0..y1, Dicke t.
## openings: [x0, x1, oy0, oy1, art] relativ zu a (entlang der Wand) und zu y0.
## art: "win" (Fenster mit Glas), "door" (Türrahmen, Tür separat), "open" (Durchgang), "shop" (Schaufenster)
## Gibt den Wand-Rahmen (lokal) zurück: x entlang, y hoch, z = außen.
func wall(a: Vector2, b: Vector2, out: Vector2, y0: float, y1: float, t: float, openings: Array,
		ext_col: Color, ext_mat: int, int_col: Color, int_mat: int, trim: Color, collide := true, mb: MeshBuilder = null) -> Transform3D:
	var length := a.distance_to(b)
	var dir := (b - a) / maxf(length, 0.001)
	var right := Vector2(-dir.y, dir.x)
	var ops: Array = []
	if right.dot(out) < 0.0:
		var tmp := a
		a = b
		b = tmp
		dir = -dir
		right = -right
		for o in openings:
			ops.append([length - float(o[1]), length - float(o[0]), o[2], o[3], o[4]])
	else:
		for o in openings:
			ops.append(o.duplicate())
	ops.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
	var basis := Basis(Vector3(dir.x, 0, dir.y), Vector3.UP, Vector3(right.x, 0, right.y))
	var frame := Transform3D(basis, Vector3(a.x, y0, a.y))
	var h := y1 - y0
	var x := 0.0
	for o in ops:
		var ox0: float = o[0]
		var ox1: float = o[1]
		var oy0: float = o[2]
		var oy1: float = o[3]
		if ox0 > x + 0.001:
			_wall_piece(frame, x, ox0, 0.0, h, t, ext_col, ext_mat, int_col, int_mat, collide, mb)
		if oy0 > 0.001:
			_wall_piece(frame, ox0, ox1, 0.0, oy0, t, ext_col, ext_mat, int_col, int_mat, collide, mb)
		if oy1 < h - 0.001:
			_wall_piece(frame, ox0, ox1, oy1, h, t, ext_col, ext_mat, int_col, int_mat, collide, mb)
		x = maxf(x, ox1)
	if length > x + 0.001:
		_wall_piece(frame, x, length, 0.0, h, t, ext_col, ext_mat, int_col, int_mat, collide, mb)
	for o in ops:
		_opening_details(frame, o, t, trim)
	return frame


func _wall_piece(frame: Transform3D, x0: float, x1: float, y0: float, y1: float, t: float, ext_col: Color, ext_mat: int,
		int_col: Color, int_mat: int, collide: bool, mb: MeshBuilder) -> void:
	var local := frame * Transform3D(Basis(), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.0))
	var size := Vector3(x1 - x0, y1 - y0, t)
	var wxf := xf * local
	var target := mb if mb != null else city
	target.add_box(wxf, size, ext_col, ext_mat, _rnd, M.FACE_PZ | M.FACE_PX | M.FACE_NX | M.FACE_PY | M.FACE_NY)
	target.add_box(wxf, size, int_col, int_mat, _rnd, M.FACE_NZ)
	if collide:
		geo.add_collision_box(bpos, wxf, size)


func _opening_details(frame: Transform3D, o: Array, t: float, trim: Color) -> void:
	var kind: String = o[4]
	var x0: float = o[0]
	var x1: float = o[1]
	var y0: float = o[2]
	var y1: float = o[3]
	var fw := 0.08
	var zo := t * 0.5 + 0.025
	if kind == "win" or kind == "shop":
		# Glas in der Wandmitte
		var ga := xf * (frame * Vector3(x0, y0, 0.0))
		var gb := xf * (frame * Vector3(x1, y0, 0.0))
		var gc := xf * (frame * Vector3(x1, y1, 0.0))
		var gd := xf * (frame * Vector3(x0, y1, 0.0))
		glass.add_quad(ga, gd, gc, gb, Color(1, 1, 1), 0, 0.0)
		# Rahmen außen
		_frame_box(frame, Vector3(x0 - fw, y1, zo), Vector3(x1 + fw, y1 + fw, zo + 0.05), trim)
		_frame_box(frame, Vector3(x0 - fw, y0 - fw, zo), Vector3(x1 + fw, y0, zo + 0.05), trim)
		_frame_box(frame, Vector3(x0 - fw, y0, zo), Vector3(x0, y1, zo + 0.05), trim)
		_frame_box(frame, Vector3(x1, y0, zo), Vector3(x1 + fw, y1, zo + 0.05), trim)
		# Fensterkreuz / Sprossen
		var mid := (x0 + x1) * 0.5
		if kind == "win":
			_frame_box(frame, Vector3(mid - 0.025, y0, -0.03), Vector3(mid + 0.025, y1, 0.03), trim)
			var ym := y0 + (y1 - y0) * 0.62
			_frame_box(frame, Vector3(x0, ym - 0.025, -0.03), Vector3(x1, ym + 0.025, 0.03), trim)
			# Fensterbank außen
			_frame_box(frame, Vector3(x0 - 0.12, y0 - 0.06, zo - 0.02), Vector3(x1 + 0.12, y0, zo + 0.12), trim.darkened(0.08))
		else:
			var parts := maxi(1, int((x1 - x0) / 1.6))
			for k in range(1, parts):
				var xm := x0 + (x1 - x0) * k / parts
				_frame_box(frame, Vector3(xm - 0.03, y0, -0.04), Vector3(xm + 0.03, y1, 0.04), trim)
	elif kind == "door":
		_frame_box(frame, Vector3(x0 - fw, y1, zo), Vector3(x1 + fw, y1 + fw * 1.4, zo + 0.06), trim)
		_frame_box(frame, Vector3(x0 - fw, y0, zo), Vector3(x0, y1, zo + 0.06), trim)
		_frame_box(frame, Vector3(x1, y0, zo), Vector3(x1 + fw, y1, zo + 0.06), trim)


func _frame_box(frame: Transform3D, lo: Vector3, hi: Vector3, col: Color) -> void:
	var c := (lo + hi) * 0.5
	var local := frame * Transform3D(Basis(), c)
	# Außen: kleine Teile ins Detail-Mesh (kein Schatten, auf Distanz ausgeblendet)
	var target := detail if city == _outer else city
	target.add_box(xf * local, (hi - lo).abs(), col, M.MAT_PLAIN, _rnd)


## Undurchsichtiges Fassadenfenster (für nicht betretbare Etagen) auf der Außenseite einer Wand.
## Sparsam: eine Rahmenplatte, die Glasfläche davor und eine Fensterbank.
func facade_window(frame: Transform3D, x0: float, x1: float, y0: float, y1: float, t: float, trim: Color, shutters := Color(0, 0, 0, 0)) -> void:
	var zo := t * 0.5
	var fw := 0.08
	var plate := frame * Transform3D(Basis(), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, zo + 0.02))
	city.add_box(xf * plate, Vector3(x1 - x0 + fw * 2.0, y1 - y0 + fw * 2.0, 0.04), trim, M.MAT_PLAIN, _rnd, M.FACE_PZ)
	var z := zo + 0.042
	var a := xf * (frame * Vector3(x0, y0, z))
	var b := xf * (frame * Vector3(x1, y0, z))
	var c := xf * (frame * Vector3(x1, y1, z))
	var d := xf * (frame * Vector3(x0, y1, z))
	city.add_quad(a, d, c, b, Color(1, 1, 1), M.MAT_WINDOW, rng.randf())
	var sill := frame * Transform3D(Basis(), Vector3((x0 + x1) * 0.5, y0 - fw - 0.03, zo + 0.07))
	detail.add_box(xf * sill, Vector3(x1 - x0 + 0.26, 0.06, 0.14), trim.darkened(0.06), M.MAT_PLAIN, _rnd, M.FACES_ALL & ~M.FACE_NZ)
	if shutters.a > 0.5:
		var sw := (x1 - x0) * 0.45
		_frame_box(frame, Vector3(x0 - fw - sw, y0, zo), Vector3(x0 - fw, y1, zo + 0.05), shutters)
		_frame_box(frame, Vector3(x1 + fw, y0, zo), Vector3(x1 + fw + sw, y1, zo + 0.05), shutters)


func door_spec(frame: Transform3D, x0: float, x1: float, h: float, col: Color, glass_door := false) -> void:
	var hinge := xf * (frame * Transform3D(Basis(), Vector3(x0, 0.0, 0.0)))
	geo.doors.append({"xf": hinge, "w": x1 - x0, "h": h, "t": 0.07, "color": col, "building": bidx, "glass": glass_door})


## Ab hier landet Geometrie im Innenraum-Mesh (wird auf Distanz ausgeblendet, kein Schattenwurf).
func begin_interior() -> void:
	city = inner


func end_interior() -> void:
	city = _outer


func pick(arr: Array) -> Variant:
	return arr[rng.randi() % arr.size()]


# ============================================================================================
# Einfamilienhaus / Villa
# ============================================================================================

func _house(b: Dictionary) -> void:
	var villa := String(b["type"]) == "villa"
	var w: float = b["w"]
	var d: float = b["d"]
	var hx := w * 0.5
	var hz := d * 0.5
	var fh := 0.35
	var wh := 2.85
	var t := 0.22
	var top := fh + wh
	var wall_col: Color = pick(WALL_COLORS)
	var roof_col: Color = pick(ROOF_COLORS)
	var door_col: Color = pick(DOOR_COLORS)
	var trim := Color(0.98, 0.98, 0.96)
	var ext_mat := M.MAT_SIDING if rng.randf() < 0.45 else M.MAT_PLASTER
	if villa and rng.randf() < 0.4:
		ext_mat = M.MAT_BRICK
		wall_col = Color(0.82, 0.5, 0.4).lerp(Color(0.95, 0.85, 0.7), rng.randf() * 0.6)
	var coastal := String(b.get("style", "")) == "coastal"
	if coastal:
		wall_col = pick(COAST_WALLS)
		roof_col = pick(COAST_ROOFS)
		ext_mat = M.MAT_PLASTER
	var int_col: Color = Color(0.98, 0.96, 0.9).lerp(pick(WALL_COLORS), 0.35)
	var shutter: Color = pick(DOOR_COLORS) if rng.randf() < 0.5 else Color(0, 0, 0, 0)
	roof = MeshBuilder.new()

	# Fundament (= Fußboden-Kollision), Eingangsstufe
	box(Vector3(-hx, -0.7, -hz), Vector3(hx, fh, hz), Color(0.62, 0.6, 0.58), M.MAT_CONCRETE, true)
	var ix0 := -hx + t
	var ix1 := hx - t
	var iz0 := -hz + t
	var iz1 := hz - t
	var fd := (d - 2.0 * t) * 0.56
	var z_div := iz1 - fd
	var bw := 3.0 if villa else 2.5
	var x_bath := ix1 - bw
	var door_x := ix0 + 1.3
	var door_w := 1.0

	# Außenwände
	var front_ops := [
		[door_x - door_w * 0.5 + hx, door_x + door_w * 0.5 + hx, 0.0, 2.15, "door"],
		[door_x + 2.3 - 0.8 + hx, door_x + 2.3 + 0.8 + hx, 0.9, 2.1, "win"],
		[ix1 - 1.4 - 0.6 + hx, ix1 - 1.4 + 0.6 + hx, 0.95, 2.1, "win"],
	]
	var fwall := wall(Vector2(-hx, hz - t * 0.5), Vector2(hx, hz - t * 0.5), Vector2(0, 1), fh, top, t, front_ops, wall_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	door_spec(fwall, door_x - door_w * 0.5 + hx, door_x + door_w * 0.5 + hx, 2.12, door_col)
	var bed_cx := (ix0 + x_bath) * 0.5
	var back_ops := [
		[bed_cx - 0.75 + hx, bed_cx + 0.75 + hx, 0.9, 2.1, "win"],
		[x_bath + bw * 0.5 - 0.35 + hx, x_bath + bw * 0.5 + 0.35 + hx, 1.45, 2.1, "win"],
	]
	wall(Vector2(-hx, -hz + t * 0.5), Vector2(hx, -hz + t * 0.5), Vector2(0, -1), fh, top, t, back_ops, wall_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var side_len := d - 2.0 * t
	var front_c := (z_div + iz1) * 0.5 - iz0
	var back_c := (iz0 + z_div) * 0.5 - iz0
	var left_ops := [[front_c - 0.7, front_c + 0.7, 0.9, 2.1, "win"], [back_c - 0.6, back_c + 0.6, 0.9, 2.1, "win"]]
	wall(Vector2(-hx + t * 0.5, iz0), Vector2(-hx + t * 0.5, iz1), Vector2(-1, 0), fh, top, t, left_ops, wall_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var right_ops := [[front_c - 0.6, front_c + 0.6, 1.0, 2.1, "win"]]
	wall(Vector2(hx - t * 0.5, iz0), Vector2(hx - t * 0.5, iz1), Vector2(1, 0), fh, top, t, right_ops, wall_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	# Fensterläden außen
	if shutter.a > 0.5:
		for o in front_ops:
			if String(o[4]) == "win":
				var x0: float = o[0]
				var x1: float = o[1]
				var sw := (x1 - x0) * 0.42
				var z0 := t * 0.5
				_frame_box(fwall, Vector3(x0 - 0.08 - sw, 0.9, z0), Vector3(x0 - 0.08, 2.1, z0 + 0.05), shutter)
				_frame_box(fwall, Vector3(x1 + 0.08, 0.9, z0), Vector3(x1 + 0.08 + sw, 2.1, z0 + 0.05), shutter)

	# Innenwände
	begin_interior()
	var it := 0.12
	var bed_door := x_bath - 0.95
	var bath_door := x_bath + bw * 0.5
	var i1_ops := [
		[bed_door - 0.47 - ix0, bed_door + 0.47 - ix0, 0.0, 2.12, "open"],
		[bath_door - 0.43 - ix0, bath_door + 0.43 - ix0, 0.0, 2.12, "open"],
	]
	wall(Vector2(ix0, z_div), Vector2(ix1, z_div), Vector2(0, 1), fh, top, it, i1_ops, int_col, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)
	wall(Vector2(x_bath, iz0), Vector2(x_bath, z_div - it * 0.5), Vector2(1, 0), fh, top, it, [], int_col, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)

	# Böden
	var y_floor := fh + 0.004
	var wood := Color(0.78, 0.58, 0.4).lerp(Color(0.9, 0.75, 0.55), rng.randf())
	floor_quad(ix0, z_div, ix1 - 2.6, iz1, y_floor, wood, M.MAT_WOOD_FLOOR)
	floor_quad(ix1 - 2.6, z_div, ix1, iz1, y_floor, Color(0.92, 0.9, 0.86), M.MAT_TILES)
	floor_quad(ix0, iz0, x_bath, z_div, y_floor, wood.darkened(0.1), M.MAT_WOOD_FLOOR)
	floor_quad(x_bath, iz0, ix1, z_div, y_floor, Color(0.7, 0.86, 0.92), M.MAT_TILES)
	# Bad-Fliesen an den Wänden
	var tile := Color(0.82, 0.92, 0.96)
	box(Vector3(x_bath + it * 0.5, fh, iz0), Vector3(ix1, fh + 1.35, iz0 + 0.012), tile, M.MAT_TILES)
	box(Vector3(ix1 - 0.012, fh, iz0), Vector3(ix1, fh + 1.35, z_div - it * 0.5), tile, M.MAT_TILES)

	# Möbel
	_furnish_living(ix0, ix1 - 2.6, z_div + it * 0.5, iz1, fh, door_x, door_w)
	_furnish_kitchen(ix1 - 2.6, ix1, z_div + it * 0.5, iz1, fh)
	_furnish_bedroom(ix0, x_bath - it * 0.5, iz0, z_div - it * 0.5, fh, bed_door)
	_furnish_bath(x_bath + it * 0.5, ix1, iz0, z_div - it * 0.5, fh, bath_door)
	end_interior()
	light(Vector3((ix0 + ix1) * 0.5, top - 0.5, (z_div + iz1) * 0.5), 1.6, 9.0, "house")

	# Dach, Decke, Giebel, Schornstein (eigene Gruppe)
	_gable_roof(hx, hz, top, t, wall_col, ext_mat, roof_col, 30.0 if not villa else 26.0)
	geo.roofs.append({"builder": roof, "xf": xf, "half": Vector3(hx, top + 4.0, hz), "building": bidx})

	# Außenbereich: Stufe, Vordach, Weg, Einfahrt, Zaun, Briefkasten, Blumen
	box(Vector3(door_x - 0.85, -0.05, hz), Vector3(door_x + 0.85, fh * 0.5, hz + 0.85), Color(0.75, 0.73, 0.7), M.MAT_CONCRETE, true)
	box(Vector3(door_x - 0.95, top - 0.35, hz), Vector3(door_x + 0.95, top - 0.25, hz + 1.0), roof_col, M.MAT_PLAIN, false)
	for sx: float in [-0.85, 0.85]:
		box(Vector3(door_x + sx - 0.05, fh * 0.5, hz + 0.85), Vector3(door_x + sx + 0.05, top - 0.35, hz + 0.95), trim, M.MAT_PLAIN, true)
	var setback: float = b.get("setback", 6.0)
	var path_end := hz + setback + 0.1
	floor_quad(door_x - 0.6, hz + 0.85, door_x + 0.6, path_end, 0.03, Color(0.82, 0.78, 0.72), M.MAT_PAVING)
	if b.has("drive_x"):
		var dx: float = b["drive_x"]
		floor_quad(dx - 1.5, hz - d * 0.75, dx + 1.5, path_end, 0.025, Color(0.62, 0.62, 0.64), M.MAT_CONCRETE)
	# Blumenkästen unter den Frontfenstern
	for o in front_ops:
		if String(o[4]) == "win":
			var xm: float = (float(o[0]) + float(o[1])) * 0.5 - hx
			var half_w: float = (float(o[1]) - float(o[0])) * 0.5
			box(Vector3(xm - half_w, fh + 0.62, hz + 0.02), Vector3(xm + half_w, fh + 0.84, hz + 0.3), Color(0.6, 0.4, 0.28), M.MAT_PLAIN)
			for k in range(4):
				blob(Vector3(xm - half_w + (k + 0.5) * half_w * 0.5, fh + 0.9, hz + 0.16), 0.13, Vector3(1, 0.8, 1), 700 + k,
						[Color(1, 0.45, 0.55), Color(1, 0.85, 0.3), Color(0.8, 0.6, 1.0), Color(1, 1, 1)][(k + int(_rnd * 4.0)) % 4])
	if coastal:
		_coastal_garden(b, hx, hz, setback, door_x, wall_col)
	else:
		_house_fence(b, hx, hz, setback, door_x)
	prop("mailbox", Transform3D(Basis(), Vector3(door_x + 1.0, 0.0, hz + setback - 0.4)))
	# Büsche und ein Baum im Garten (im Strandviertel Palmen)
	prop("bush", Transform3D(Basis().scaled(Vector3.ONE * 0.8), Vector3(-hx - 0.6, 0.15, hz - 0.8)))
	prop("bush", Transform3D(Basis().scaled(Vector3.ONE * 0.7), Vector3(hx + 0.6, 0.15, -hz + 1.0)))
	if coastal:
		for k in range(2):
			prop("palm_%d" % rng.randi_range(0, 1), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.75, 0.95)),
					Vector3(rng.randf_range(-hx, hx), 0.0, -hz - 2.0 + k * 0.3)))
	elif rng.randf() < 0.8:
		prop("tree_%d" % rng.randi_range(0, 2), Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 0.95)),
				Vector3(rng.randf_range(-hx, hx), 0.0, -hz - 2.2)))


func _house_fence(b: Dictionary, hx: float, hz: float, setback: float, door_x: float) -> void:
	var plot_w: float = b["plot_w"]
	var z := hz + setback - 0.35
	var x := -plot_w * 0.5 + 0.2
	var gaps: Array = [[door_x - 0.9, door_x + 0.9]]
	if b.has("drive_x"):
		var dx: float = b["drive_x"]
		gaps.append([dx - 1.8, dx + 1.8])
	while x + 2.0 <= plot_w * 0.5 - 0.2:
		var ok := true
		for g in gaps:
			if x + 2.0 > float(g[0]) and x < float(g[1]):
				ok = false
		if ok:
			prop("fence", Transform3D(Basis(), Vector3(x, 0.0, z)))
		x += 2.0
	# Hecken an den Seiten
	var hedge := Color(0.3, 0.55, 0.25)
	for sx: float in [-1.0, 1.0]:
		var xh: float = sx * (plot_w * 0.5 - 0.4)
		var z0 := -hz - 1.2
		var z1 := hz + setback - 0.8
		if z1 - z0 > 1.0:
			rbox(Vector3(xh, 0.45, (z0 + z1) * 0.5), Vector3(0.6, 0.9, z1 - z0), 0.25, hedge, M.MAT_GRASS)


## Vorgarten im Strandviertel: niedrige verputzte Mauer statt Lattenzaun, Palme am Eingang.
func _coastal_garden(b: Dictionary, hx: float, hz: float, setback: float, door_x: float, wall_col: Color) -> void:
	var plot_w: float = b["plot_w"]
	var z := hz + setback - 0.35
	var gaps: Array = [[door_x - 0.9, door_x + 0.9]]
	if b.has("drive_x"):
		var dx: float = b["drive_x"]
		gaps.append([dx - 1.8, dx + 1.8])
	var cuts: Array = [-plot_w * 0.5 + 0.2]
	gaps.sort_custom(func(a: Array, c: Array) -> bool: return float(a[0]) < float(c[0]))
	for gp in gaps:
		cuts.append(gp[0])
		cuts.append(gp[1])
	cuts.append(plot_w * 0.5 - 0.2)
	for i in range(0, cuts.size() - 1, 2):
		var x0: float = cuts[i]
		var x1: float = cuts[i + 1]
		if x1 - x0 > 0.3:
			box(Vector3(x0, 0.0, z - 0.15), Vector3(x1, 0.75, z + 0.15), wall_col, M.MAT_PLASTER, true)
			box(Vector3(x0 - 0.03, 0.75, z - 0.19), Vector3(x1 + 0.03, 0.83, z + 0.19), Color(0.97, 0.96, 0.93), M.MAT_PLAIN)
	var hedge := Color(0.3, 0.55, 0.25)
	for sx: float in [-1.0, 1.0]:
		var xh: float = sx * (plot_w * 0.5 - 0.4)
		var z0 := -hz - 1.2
		var z1 := hz + setback - 0.8
		if z1 - z0 > 1.0:
			rbox(Vector3(xh, 0.45, (z0 + z1) * 0.5), Vector3(0.6, 0.9, z1 - z0), 0.25, hedge, M.MAT_GRASS)


func _gable_roof(hx: float, hz: float, top: float, t: float, wall_col: Color, ext_mat: int, roof_col: Color, pitch_deg: float) -> void:
	var p := deg_to_rad(pitch_deg)
	var oh := 0.45
	var side_oh := 0.35
	var rise := hz * tan(p)
	var ridge := top + rise
	var thick := 0.16
	var slab_len := (hz + oh) / cos(p)
	var length := hx * 2.0 + side_oh * 2.0
	for s: float in [1.0, -1.0]:
		var basis := Basis(Vector3.RIGHT, p * s)
		var eave_y := top - oh * tan(p)
		var mid := Vector3(0.0, (ridge + eave_y) * 0.5, s * (hz + oh) * 0.5)
		var nrm := basis.y
		var center := mid + nrm * (thick * 0.5)
		box_xf(Transform3D(basis, center), Vector3(length, thick, slab_len), roof_col.darkened(0.15), M.MAT_PLAIN, false, roof, M.FACES_ALL & ~M.FACE_PY)
		# Oberseite mit Ziegel-UVs (u entlang First, v die Schräge hinab)
		var hl := length * 0.5
		var top_c := center + nrm * (thick * 0.5)
		var down := basis.z * s
		var c_r := top_c - down * slab_len * 0.5
		var c_e := top_c + down * slab_len * 0.5
		var a := xf * (c_r + Vector3(-hl, 0, 0))
		var bb := xf * (c_r + Vector3(hl, 0, 0))
		var c := xf * (c_e + Vector3(hl, 0, 0))
		var dd := xf * (c_e + Vector3(-hl, 0, 0))
		if ((c - a).cross(bb - a)).y > 0.0:
			roof.add_quad_uv(a, bb, c, dd, Vector2(-hl, 0), Vector2(hl, 0), Vector2(hl, slab_len), Vector2(-hl, slab_len), roof_col, M.MAT_ROOF, _rnd)
		else:
			roof.add_quad_uv(a, dd, c, bb, Vector2(-hl, 0), Vector2(-hl, slab_len), Vector2(hl, slab_len), Vector2(hl, 0), roof_col, M.MAT_ROOF, _rnd)
		# Kollision auf eigener Dach-Ebene (Kamera ignoriert sie)
		geo.get_chunk(geo.chunk_key(bpos))["boxes"].append([xf * Transform3D(basis, center), Vector3(length, thick, slab_len), "roof"])
	# Firstkappe
	box(Vector3(-length * 0.5, ridge - 0.02, -0.16), Vector3(length * 0.5, ridge + 0.2, 0.16), roof_col.darkened(0.25), M.MAT_PLAIN, false, roof)
	# Giebeldreiecke
	for sx: float in [-1.0, 1.0]:
		var xo: float = sx * hx
		var xi: float = sx * (hx - t)
		for xx: float in [xo, xi]:
			var a := xf * Vector3(xx, top, -hz)
			var bb := xf * Vector3(xx, top, hz)
			var c := xf * Vector3(xx, ridge + 0.02, 0.0)
			var want := (xf.basis * Vector3(sx, 0, 0)) * (1.0 if xx == xo else -1.0)
			if ((c - a).cross(bb - a)).dot(want) > 0.0:
				roof.add_tri(a, bb, c, wall_col, ext_mat if xx == xo else M.MAT_PLASTER, _rnd)
			else:
				roof.add_tri(a, c, bb, wall_col, ext_mat if xx == xo else M.MAT_PLASTER, _rnd)
	# Decke (von innen weiß)
	box(Vector3(-hx + t, top - 0.07, -hz + t), Vector3(hx - t, top, hz - t), Color(0.97, 0.97, 0.95), M.MAT_PLASTER, false, roof)
	# Schornstein
	var cx := hx * 0.55
	var cz := -hz * 0.45
	var base_y := top + (hz - absf(cz)) * tan(p) - 0.3
	box(Vector3(cx - 0.35, base_y, cz - 0.35), Vector3(cx + 0.35, ridge + 0.7, cz + 0.35), Color(0.7, 0.42, 0.34), M.MAT_BRICK, false, roof)
	box(Vector3(cx - 0.42, ridge + 0.7, cz - 0.42), Vector3(cx + 0.42, ridge + 0.8, cz + 0.42), Color(0.4, 0.4, 0.42), M.MAT_CONCRETE, false, roof)


# ============================================================================================
# Möbel
# ============================================================================================

func _furnish_living(x0: float, x1: float, z0: float, z1: float, fy: float, door_x: float, door_w: float) -> void:
	var zc := (z0 + z1) * 0.5
	var sofa_col: Color = pick(PASTELS)
	# TV-Möbel an der linken Wand
	box(Vector3(x0, fy, zc - 0.8), Vector3(x0 + 0.45, fy + 0.5, zc + 0.8), Color(0.55, 0.38, 0.26), M.MAT_PLAIN, true)
	box(Vector3(x0 + 0.12, fy + 0.5, zc - 0.62), Vector3(x0 + 0.2, fy + 1.2, zc + 0.62), Color(0.08, 0.08, 0.1), M.MAT_GLOSSY)
	box(Vector3(x0 + 0.2, fy + 0.54, zc - 0.58), Vector3(x0 + 0.205, fy + 1.16, zc + 0.58), Color(0.3, 0.55, 0.9), M.MAT_SCREEN)
	# Sofa (Blick zum Fernseher)
	var sx := x0 + 3.1
	if sx + 0.5 > x1 - 0.3:
		sx = x1 - 0.8
	rbox(Vector3(sx, fy + 0.22, zc), Vector3(0.95, 0.44, 2.1), 0.1, sofa_col, M.MAT_FABRIC)
	rbox(Vector3(sx + 0.38, fy + 0.6, zc), Vector3(0.22, 0.6, 2.1), 0.1, sofa_col.darkened(0.1), M.MAT_FABRIC)
	for s: float in [-1.0, 1.0]:
		rbox(Vector3(sx, fy + 0.42, zc + s * 1.0), Vector3(0.95, 0.32, 0.2), 0.08, sofa_col.darkened(0.1), M.MAT_FABRIC)
		rbox(Vector3(sx - 0.05, fy + 0.5, zc + s * 0.48), Vector3(0.7, 0.14, 0.88), 0.06, sofa_col.lightened(0.12), M.MAT_FABRIC)
	box(Vector3(sx - 0.48, fy, zc - 1.1), Vector3(sx + 0.5, fy + 0.6, zc + 1.1), sofa_col, M.MAT_FABRIC, true, null, 0)
	# Couchtisch + Teppich
	var tx := (x0 + 0.45 + sx - 0.48) * 0.5
	box(Vector3(tx - 1.2, fy + 0.002, zc - 1.4), Vector3(tx + 1.0, fy + 0.014, zc + 1.4), pick(PASTELS).lightened(0.3), M.MAT_FABRIC)
	box(Vector3(tx - 0.4, fy + 0.38, zc - 0.6), Vector3(tx + 0.4, fy + 0.43, zc + 0.6), Color(0.62, 0.44, 0.3), M.MAT_GLOSSY)
	for lx: float in [-0.33, 0.33]:
		for lz: float in [-0.52, 0.52]:
			box(Vector3(tx + lx - 0.025, fy, zc + lz - 0.025), Vector3(tx + lx + 0.025, fy + 0.38, zc + lz + 0.025), Color(0.45, 0.32, 0.22))
	# Stehlampe + Pflanze + Bücherregal
	cyl(Vector3(sx, fy, zc + 1.45), 0.16, 0.12, 0.04, 10, Color(0.2, 0.2, 0.22), M.MAT_METAL)
	cyl(Vector3(sx, fy, zc + 1.45), 0.025, 0.025, 1.45, 6, Color(0.2, 0.2, 0.22), M.MAT_METAL)
	cyl(Vector3(sx, fy + 1.3, zc + 1.45), 0.26, 0.16, 0.32, 12, Color(1.0, 0.92, 0.75), M.MAT_LAMP)
	_plant(Vector3(x0 + 0.35, fy, z1 - 0.35))
	if x1 - x0 > 4.5:
		_bookshelf(Vector3(x0 + 1.4, fy, z0 + 0.2), 1.6)


func _plant(base: Vector3) -> void:
	cyl(base, 0.16, 0.2, 0.34, 10, Color(0.85, 0.5, 0.35), M.MAT_PLAIN)
	blob(base + Vector3(0, 0.7, 0), 0.32, Vector3(1, 1.3, 1), 801, Color(0.3, 0.62, 0.3), M.MAT_GRASS)


func _bookshelf(base_center: Vector3, width: float) -> void:
	var c := base_center
	box(Vector3(c.x - width * 0.5, c.y, c.z - 0.17), Vector3(c.x + width * 0.5, c.y + 1.8, c.z + 0.17), Color(0.65, 0.48, 0.32), M.MAT_PLAIN, true)
	for shelf in range(4):
		var y := c.y + 0.12 + shelf * 0.42
		var x := c.x - width * 0.5 + 0.08
		while x < c.x + width * 0.5 - 0.1:
			var bw := rng.randf_range(0.04, 0.09)
			var bh := rng.randf_range(0.24, 0.34)
			box(Vector3(x, y, c.z + 0.17), Vector3(x + bw, y + bh, c.z + 0.2), pick(PASTELS), M.MAT_PLAIN)
			x += bw + 0.01


func _furnish_kitchen(x0: float, x1: float, z0: float, z1: float, fy: float) -> void:
	var cab: Color = [Color(0.95, 0.95, 0.93), Color(0.55, 0.75, 0.85), Color(0.6, 0.78, 0.6), Color(0.95, 0.85, 0.6)][rng.randi() % 4]
	var counter_x0 := x1 - 0.62
	var cz0 := z0 + 0.85
	var cz1 := z1 - 0.05
	# Unterschränke + Arbeitsplatte
	box(Vector3(counter_x0, fy, cz0), Vector3(x1, fy + 0.86, cz1), cab, M.MAT_GLOSSY, true)
	box(Vector3(counter_x0 - 0.03, fy + 0.86, cz0), Vector3(x1, fy + 0.92, cz1), Color(0.9, 0.88, 0.84), M.MAT_GLOSSY)
	var nz := int((cz1 - cz0) / 0.6)
	for k in range(nz):
		var zz := cz0 + (k + 0.5) * (cz1 - cz0) / nz
		box(Vector3(counter_x0 - 0.012, fy + 0.62, zz - 0.06), Vector3(counter_x0, fy + 0.66, zz + 0.06), Color(0.3, 0.3, 0.32), M.MAT_METAL)
	# Spüle + Herd
	var sink_z := cz0 + (cz1 - cz0) * 0.35
	box(Vector3(counter_x0 + 0.08, fy + 0.905, sink_z - 0.3), Vector3(x1 - 0.08, fy + 0.925, sink_z + 0.3), Color(0.75, 0.77, 0.8), M.MAT_METAL)
	cyl(Vector3(x1 - 0.12, fy + 0.92, sink_z), 0.02, 0.02, 0.28, 6, Color(0.75, 0.77, 0.8), M.MAT_METAL)
	var stove_z := cz0 + (cz1 - cz0) * 0.75
	box(Vector3(counter_x0 + 0.04, fy + 0.92, stove_z - 0.32), Vector3(x1 - 0.04, fy + 0.94, stove_z + 0.32), Color(0.1, 0.1, 0.12), M.MAT_GLOSSY)
	for k in range(4):
		var bz := stove_z + (-0.15 if k < 2 else 0.15)
		var bx := counter_x0 + 0.18 + (k % 2) * 0.26
		cyl(Vector3(bx, fy + 0.94, bz), 0.08, 0.08, 0.008, 10, Color(0.3, 0.3, 0.32), M.MAT_METAL)
	# Fliesenspiegel
	box(Vector3(x1 - 0.012, fy + 0.92, cz0), Vector3(x1, fy + 1.5, cz1), Color(0.95, 0.95, 0.92), M.MAT_TILES)
	# Kühlschrank
	box(Vector3(x1 - 0.7, fy, z0 + 0.05), Vector3(x1, fy + 1.9, z0 + 0.8), Color(0.94, 0.95, 0.96), M.MAT_GLOSSY, true)
	box(Vector3(x1 - 0.72, fy + 1.0, z0 + 0.7), Vector3(x1 - 0.7, fy + 1.5, z0 + 0.74), Color(0.6, 0.62, 0.65), M.MAT_METAL)
	# Esstisch mit Stühlen
	var tx := x0 + 0.55
	var tz := (z0 + z1) * 0.5
	box(Vector3(tx - 0.45, fy + 0.72, tz - 0.7), Vector3(tx + 0.45, fy + 0.77, tz + 0.7), Color(0.75, 0.55, 0.38), M.MAT_GLOSSY)
	box(Vector3(tx - 0.42, fy, tz - 0.67), Vector3(tx + 0.42, fy + 0.72, tz + 0.67), Color(0.75, 0.55, 0.38), M.MAT_PLAIN, true, null, 0)
	for lx: float in [-0.38, 0.38]:
		for lz: float in [-0.62, 0.62]:
			box(Vector3(tx + lx - 0.03, fy, tz + lz - 0.03), Vector3(tx + lx + 0.03, fy + 0.72, tz + lz + 0.03), Color(0.6, 0.42, 0.28))
	var chair: Color = pick(PASTELS)
	for k in range(4):
		var cx := tx + (-0.75 if k < 2 else 0.75) * (1.0 if k % 2 == 0 else 1.0)
		var cz := tz + (-0.35 if k % 2 == 0 else 0.35)
		if k >= 2 and cx > x1 - 0.7:
			continue
		var back := 0.2 if k < 2 else -0.2
		box(Vector3(cx - 0.2, fy + 0.43, cz - 0.2), Vector3(cx + 0.2, fy + 0.47, cz + 0.2), chair, M.MAT_PLAIN)
		box(Vector3(cx - back - 0.03, fy + 0.47, cz - 0.2), Vector3(cx - back + 0.03, fy + 0.95, cz + 0.2), chair, M.MAT_PLAIN)
		for lx: float in [-0.17, 0.17]:
			for lz: float in [-0.17, 0.17]:
				box(Vector3(cx + lx - 0.02, fy, cz + lz - 0.02), Vector3(cx + lx + 0.02, fy + 0.43, cz + lz + 0.02), chair.darkened(0.2))


func _furnish_bedroom(x0: float, x1: float, z0: float, z1: float, fy: float, door_x: float) -> void:
	var bx := (x0 + x1) * 0.5 - 0.4
	if absf(bx - door_x) < 1.6:
		bx = door_x - 1.9
	var blanket: Color = pick(PASTELS)
	# Bett (Kopfteil an der Rückwand)
	box(Vector3(bx - 0.85, fy, z0), Vector3(bx + 0.85, fy + 0.35, z0 + 2.1), Color(0.72, 0.52, 0.36), M.MAT_PLAIN, true)
	box(Vector3(bx - 0.85, fy, z0), Vector3(bx + 0.85, fy + 1.0, z0 + 0.08), Color(0.62, 0.44, 0.3), M.MAT_PLAIN)
	rbox(Vector3(bx, fy + 0.45, z0 + 1.07), Vector3(1.6, 0.22, 2.0), 0.08, Color(0.98, 0.98, 0.97), M.MAT_FABRIC)
	rbox(Vector3(bx, fy + 0.57, z0 + 1.3), Vector3(1.66, 0.12, 1.5), 0.06, blanket, M.MAT_FABRIC)
	for s: float in [-0.4, 0.4]:
		rbox(Vector3(bx + s, fy + 0.62, z0 + 0.32), Vector3(0.62, 0.14, 0.36), 0.07, Color(1, 1, 1), M.MAT_FABRIC)
	# Nachttische mit Lampen
	for s: float in [-1.0, 1.0]:
		var nx: float = bx + s * 1.18
		if nx < x0 + 0.25 or nx > x1 - 0.25:
			continue
		box(Vector3(nx - 0.24, fy, z0 + 0.02), Vector3(nx + 0.24, fy + 0.5, z0 + 0.45), Color(0.62, 0.44, 0.3), M.MAT_PLAIN, true)
		cyl(Vector3(nx, fy + 0.5, z0 + 0.22), 0.05, 0.03, 0.22, 6, Color(0.9, 0.9, 0.9), M.MAT_PLAIN)
		cyl(Vector3(nx, fy + 0.68, z0 + 0.22), 0.14, 0.09, 0.16, 10, Color(1.0, 0.9, 0.7), M.MAT_LAMP)
	# Kleiderschrank an der linken Wand
	box(Vector3(x0, fy, z1 - 1.5), Vector3(x0 + 0.6, fy + 2.0, z1 - 0.15), Color(0.92, 0.9, 0.86), M.MAT_GLOSSY, true)
	box(Vector3(x0 + 0.6, fy + 0.05, z1 - 0.84), Vector3(x0 + 0.61, fy + 1.95, z1 - 0.82), Color(0.6, 0.6, 0.6))
	# Teppich
	box(Vector3(bx - 1.2, fy + 0.002, z0 + 1.2), Vector3(bx + 1.2, fy + 0.012, z0 + 2.9), pick(PASTELS).lightened(0.35), M.MAT_FABRIC)


func _furnish_bath(x0: float, x1: float, z0: float, z1: float, fy: float, door_x: float) -> void:
	var white := Color(0.97, 0.97, 0.98)
	# Badewanne an der Rückwand
	var tub_x0 := x0 + 0.05
	var tub_x1 := minf(x1 - 0.05, x0 + 1.75)
	box(Vector3(tub_x0, fy, z0 + 0.02), Vector3(tub_x1, fy + 0.55, z0 + 0.8), white, M.MAT_GLOSSY, true)
	box(Vector3(tub_x0 + 0.1, fy + 0.4, z0 + 0.12), Vector3(tub_x1 - 0.1, fy + 0.555, z0 + 0.7), Color(0.55, 0.8, 0.95), M.MAT_WATER)
	# Toilette
	var tz := (z0 + z1) * 0.5 + 0.2
	rbox(Vector3(x1 - 0.32, fy + 0.2, tz), Vector3(0.5, 0.4, 0.38), 0.12, white, M.MAT_GLOSSY)
	rbox(Vector3(x1 - 0.12, fy + 0.6, tz), Vector3(0.18, 0.45, 0.42), 0.06, white, M.MAT_GLOSSY)
	# Waschbecken + Spiegel an der Trennwand
	if z1 - z0 > 2.6:
		var sz := z1 - 0.55
		box(Vector3(x0, fy + 0.75, sz - 0.3), Vector3(x0 + 0.45, fy + 0.88, sz + 0.3), white, M.MAT_GLOSSY)
		box(Vector3(x0, fy, sz - 0.07), Vector3(x0 + 0.2, fy + 0.75, sz + 0.07), white, M.MAT_GLOSSY)
		box(Vector3(x0, fy + 1.15, sz - 0.3), Vector3(x0 + 0.02, fy + 1.75, sz + 0.3), Color(0.75, 0.88, 0.95), M.MAT_GLOSSY)


# ============================================================================================
# Innenstadt: Laden mit Wohnungen darüber
# ============================================================================================

func _side_attached(local_x: float, d: float) -> bool:
	var p := xf * Vector3(local_x, 0.0, 0.0)
	for i in range(geo.plan.buildings.size()):
		if i == bidx:
			continue
		var o := geo.plan.buildings[i]
		var op: Vector3 = o["pos"]
		if absf(op.x - p.x) > 30.0 or absf(op.z - p.z) > 30.0:
			continue
		var yaw: float = o["yaw"]
		var dx := p.x - op.x
		var dz := p.z - op.z
		var lx := dx * cos(yaw) - dz * sin(yaw)
		var lz := dx * sin(yaw) + dz * cos(yaw)
		if absf(lx) < float(o["w"]) * 0.5 + 0.2 and absf(lz) < float(o["d"]) * 0.5 + 0.2:
			return true
	return false


func _shop(b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var floors: int = b["floors"]
	var hx := w * 0.5
	var hz := d * 0.5
	var t := 0.25
	var gh := 3.6
	var uh := 3.2
	var total := gh + (floors - 1) * uh
	var deco_style := String(b.get("style", "")) == "deco"
	var brick := rng.randf() < 0.45 and not deco_style
	var ext_col: Color = Color(0.78, 0.42, 0.34).lerp(Color(0.9, 0.62, 0.48), rng.randf()) if brick else pick(WALL_COLORS)
	if deco_style:
		ext_col = pick(CoastBuildings.PASTEL_WALLS)
	var ext_mat := M.MAT_BRICK if brick else M.MAT_PLASTER
	var trim := Color(0.97, 0.96, 0.92)
	var shop_list: Array = BEACH_SHOPS if deco_style else SHOPS
	var shop: Array = shop_list[(_shop_counter + bidx) % shop_list.size()]
	_shop_counter += 1
	var accent: Color = shop[2]
	var int_col := Color(0.97, 0.95, 0.9)
	var fy := 0.06
	box(Vector3(-hx, -0.6, -hz), Vector3(hx, fy, hz), Color(0.6, 0.58, 0.56), M.MAT_CONCRETE, true)
	var left_att := _side_attached(-hx - 0.6, d)
	var right_att := _side_attached(hx + 0.6, d)
	# Erdgeschoss-Front: Schaufenster + Tür
	var door_w := 1.3
	var dx0 := -door_w * 0.5 + (hx * 0.35 if rng.randf() < 0.5 else -hx * 0.35)
	var ops := [[dx0 + hx, dx0 + door_w + hx, 0.0, 2.4, "door"]]
	var left_span := Vector2(0.6, dx0 + hx - 0.5)
	var right_span := Vector2(dx0 + door_w + hx + 0.5, w - 0.6)
	if left_span.y - left_span.x > 1.0:
		ops.append([left_span.x, left_span.y, 0.55, 2.9, "shop"])
	if right_span.y - right_span.x > 1.0:
		ops.append([right_span.x, right_span.y, 0.55, 2.9, "shop"])
	var fwall := wall(Vector2(-hx, hz - t * 0.5), Vector2(hx, hz - t * 0.5), Vector2(0, 1), fy, fy + gh, t, ops, ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	door_spec(fwall, dx0 + hx, dx0 + door_w + hx, 2.35, accent.darkened(0.2), true)
	# Obergeschosse
	var upper := wall(Vector2(-hx, hz - t * 0.5), Vector2(hx, hz - t * 0.5), Vector2(0, 1), fy + gh, fy + total, t, [], ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var n_win := maxi(1, int(w / 3.1))
	for f in range(floors - 1):
		var y0 := 0.9 + f * uh
		for k in range(n_win):
			var xc := w * (k + 0.5) / n_win
			facade_window(upper, xc - 0.6, xc + 0.6, y0, y0 + 1.5, t, trim)
		if rng.randf() < 0.35 and f < floors - 1:
			# Balkon
			var xc2 := w * (rng.randi_range(0, n_win - 1) + 0.5) / n_win
			_frame_box(upper, Vector3(xc2 - 1.0, y0 - 0.95, t * 0.5), Vector3(xc2 + 1.0, y0 - 0.8, t * 0.5 + 1.0), Color(0.85, 0.85, 0.83))
			_frame_box(upper, Vector3(xc2 - 1.0, y0 - 0.8, t * 0.5 + 0.95), Vector3(xc2 + 1.0, y0 + 0.1, t * 0.5 + 1.0), trim)
	# Seiten- und Rückwände
	var side_frame_l := wall(Vector2(-hx + t * 0.5, -hz + t), Vector2(-hx + t * 0.5, hz - t), Vector2(-1, 0), fy, fy + total, t, [], ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var side_frame_r := wall(Vector2(hx - t * 0.5, -hz + t), Vector2(hx - t * 0.5, hz - t), Vector2(1, 0), fy, fy + total, t, [], ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var back_frame := wall(Vector2(-hx, -hz + t * 0.5), Vector2(hx, -hz + t * 0.5), Vector2(0, -1), fy, fy + total, t, [], ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var side_len := d - 2.0 * t
	var n_side := maxi(1, int(side_len / 3.4))
	for f in range(floors - 1):
		var y0 := gh + 0.9 + f * uh
		for k in range(n_side):
			var zc := side_len * (k + 0.5) / n_side
			if not left_att:
				facade_window(side_frame_l, zc - 0.55, zc + 0.55, y0, y0 + 1.4, t, trim)
			if not right_att:
				facade_window(side_frame_r, zc - 0.55, zc + 0.55, y0, y0 + 1.4, t, trim)
		for k in range(n_win):
			var xc := w * (k + 0.5) / n_win
			facade_window(back_frame, xc - 0.55, xc + 0.55, y0, y0 + 1.4, t, trim)
	# Gesims, Dach mit Brüstung, Decke des Ladens
	box(Vector3(-hx - 0.1, fy + gh - 0.05, hz - 0.02), Vector3(hx + 0.1, fy + gh + 0.2, hz + 0.18), trim, M.MAT_PLAIN)
	box(Vector3(-hx - 0.15, fy + total, -hz - 0.15), Vector3(hx + 0.15, fy + total + 0.25, hz + 0.15), trim, M.MAT_PLAIN, true)
	box(Vector3(-hx, fy + total + 0.25, hz - 0.3), Vector3(hx, fy + total + 0.85, hz), ext_col, ext_mat)
	box(Vector3(-hx + t, fy + gh - 0.12, -hz + t), Vector3(hx - t, fy + gh, hz - t), Color(0.97, 0.97, 0.95), M.MAT_PLASTER, false, null, M.FACE_NY)
	if rng.randf() < 0.6:
		box(Vector3(-1.0 + hx * 0.3, fy + total + 0.25, -1.0), Vector3(0.6 + hx * 0.3, fy + total + 1.2, 0.4), Color(0.75, 0.76, 0.78), M.MAT_METAL)
	if deco_style:
		# Art déco: Fensterbrauen, Stufengiebel und Neonstreifen in der Akzentfarbe
		for f in range(floors - 1):
			var ey := fy + gh + 0.9 + f * uh + 1.62
			for k in range(n_win):
				var xc := -hx + w * (k + 0.5) / n_win
				box(Vector3(xc - 0.85, ey, hz), Vector3(xc + 0.85, ey + 0.1, hz + 0.5), accent, M.MAT_PLAIN)
		for st in range(2):
			var sw := w * (0.5 - st * 0.18)
			box(Vector3(-sw * 0.5, fy + total + 0.85 + st * 0.55, hz - 0.5), Vector3(sw * 0.5, fy + total + 1.4 + st * 0.55, hz), ext_col if st == 0 else accent, M.MAT_PLASTER)
		box(Vector3(-hx, fy + total + 0.7, hz), Vector3(hx, fy + total + 0.78, hz + 0.06), accent.lightened(0.3), M.MAT_LAMP)
	# Markise + Schild
	var aw_y := fy + 2.95
	var aw_depth := 1.4
	var stripes := int(w / 0.5)
	for k in range(stripes):
		var xa := -hx + w * k / stripes
		var xb := -hx + w * (k + 1) / stripes
		var col := accent if k % 2 == 0 else Color(0.98, 0.97, 0.94)
		box_xf(Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3((xa + xb) * 0.5, aw_y + 0.2, hz + aw_depth * 0.45)), Vector3(xb - xa, 0.05, aw_depth), col, M.MAT_FABRIC)
	box(Vector3(-hx * 0.8, fy + gh + 0.25, hz), Vector3(hx * 0.8, fy + gh + 0.95, hz + 0.1), Color(0.98, 0.97, 0.94), M.MAT_PLAIN)
	label(String(shop[0]), Vector3(0, fy + gh + 0.6, hz + 0.115), 0.0, minf(1.3, w / 9.0), accent.darkened(0.35), false)
	# Innenraum
	begin_interior()
	floor_quad(-hx + t, -hz + t, hx - t, hz - t, fy + 0.004, Color(0.85, 0.8, 0.72) if rng.randf() < 0.5 else Color(0.9, 0.88, 0.84),
			M.MAT_WOOD_FLOOR if rng.randf() < 0.5 else M.MAT_TILES)
	_furnish_shop(String(shop[1]), -hx + t, hx - t, -hz + t, hz - t, fy, accent)
	end_interior()
	light(Vector3(0, fy + gh - 0.5, 0), 1.8, 12.0, "shop")


func _furnish_shop(kind: String, x0: float, x1: float, z0: float, z1: float, fy: float, accent: Color) -> void:
	var wood := Color(0.7, 0.5, 0.34)
	# Theke hinten
	var cz := z0 + 1.6
	box(Vector3(x0 + 1.0, fy, cz - 0.35), Vector3(minf(x1 - 1.0, x0 + 4.5), fy + 1.0, cz + 0.35), accent.lightened(0.2), M.MAT_GLOSSY, true)
	box(Vector3(x0 + 0.95, fy + 1.0, cz - 0.4), Vector3(minf(x1 - 0.95, x0 + 4.55), fy + 1.06, cz + 0.4), Color(0.92, 0.9, 0.86), M.MAT_GLOSSY)
	box(Vector3(x0 + 1.4, fy + 1.06, cz - 0.15), Vector3(x0 + 1.8, fy + 1.32, cz + 0.15), Color(0.25, 0.25, 0.28), M.MAT_GLOSSY)
	# Regale an den Seitenwänden mit Waren
	for side: int in [0, 1]:
		var xs := x0 if side == 0 else x1 - 0.45
		var zz := cz + 1.2
		while zz + 1.6 < z1 - 0.3:
			box(Vector3(xs, fy, zz), Vector3(xs + 0.45, fy + 1.9, zz + 1.5), wood, M.MAT_PLAIN, true)
			for shelf in range(4):
				var y := fy + 0.2 + shelf * 0.44
				var k := 0
				while k < 6:
					var pz := zz + 0.12 + k * 0.23
					var pc: Color = PASTELS[(k + shelf + side) % PASTELS.size()]
					if kind == "bakery":
						pc = Color(0.85, 0.62, 0.35).lerp(Color(0.95, 0.8, 0.55), float(k % 3) / 3.0)
					elif kind == "flowers":
						pc = [Color(1, 0.45, 0.55), Color(1, 0.85, 0.3), Color(0.8, 0.6, 1.0), Color(1, 1, 1)][k % 4]
					var px := xs + (0.47 if side == 0 else -0.02)
					box(Vector3(px - 0.2 if side == 0 else px - 0.25, y, pz - 0.09), Vector3(px if side == 0 else px - 0.05, y + 0.26, pz + 0.09), pc, M.MAT_PLAIN)
					k += 1
			zz += 1.7
	# Tische (Café) oder Auslage in der Mitte
	if kind == "cafe":
		var xc := (x0 + x1) * 0.5
		for k in range(2):
			var tz := z1 - 1.6 - k * 2.0
			if tz < cz + 1.5:
				break
			for sx: float in [-1.2, 1.2]:
				var tx: float = xc + sx
				cyl(Vector3(tx, fy, tz), 0.25, 0.05, 0.05, 10, Color(0.2, 0.2, 0.22), M.MAT_METAL)
				cyl(Vector3(tx, fy, tz), 0.04, 0.04, 0.72, 6, Color(0.2, 0.2, 0.22), M.MAT_METAL)
				cyl(Vector3(tx, fy + 0.72, tz), 0.4, 0.4, 0.04, 14, Color(0.95, 0.95, 0.93), M.MAT_GLOSSY)
				for cs: float in [-0.6, 0.6]:
					box(Vector3(tx + cs - 0.18, fy + 0.44, tz - 0.18), Vector3(tx + cs + 0.18, fy + 0.48, tz + 0.18), accent, M.MAT_PLAIN)
					box(Vector3(tx + cs - 0.18, fy, tz - 0.18), Vector3(tx + cs + 0.18, fy + 0.44, tz - 0.14), accent.darkened(0.2), M.MAT_PLAIN)
	else:
		var xc := (x0 + x1) * 0.5
		var tz := (cz + z1) * 0.5 + 0.5
		if tz + 0.6 < z1 - 0.8:
			box(Vector3(xc - 0.9, fy, tz - 0.6), Vector3(xc + 0.9, fy + 0.8, tz + 0.6), wood, M.MAT_PLAIN, true)
			for k in range(6):
				var px := xc - 0.65 + (k % 3) * 0.65
				var pz := tz - 0.3 + (k / 3) * 0.6
				box(Vector3(px - 0.2, fy + 0.8, pz - 0.2), Vector3(px + 0.2, fy + 0.95 + (k % 2) * 0.1, pz + 0.2), PASTELS[(k + 3) % PASTELS.size()], M.MAT_PLAIN)
	_plant(Vector3(x1 - 0.4, fy, z1 - 0.4))


# ============================================================================================
# Mehrfamilienhaus mit Eingangshalle
# ============================================================================================

func _apartment(b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var floors: int = b["floors"]
	var hx := w * 0.5
	var hz := d * 0.5
	var t := 0.25
	var fh := 3.1
	var total := fh * floors
	var ext_col: Color = pick(WALL_COLORS)
	var ext_mat := M.MAT_PLASTER if rng.randf() < 0.7 else M.MAT_BRICK
	if ext_mat == M.MAT_BRICK:
		ext_col = Color(0.8, 0.48, 0.38).lerp(Color(0.92, 0.75, 0.6), rng.randf())
	var trim := Color(0.97, 0.96, 0.92)
	var int_col := Color(0.96, 0.94, 0.88)
	var door_col: Color = pick(DOOR_COLORS)
	var fy := 0.2
	box(Vector3(-hx, -0.6, -hz), Vector3(hx, fy, hz), Color(0.6, 0.58, 0.56), M.MAT_CONCRETE, true)
	var lobby_w := 4.2
	var door_w := 1.2
	var ops := [[hx - door_w * 0.5, hx + door_w * 0.5, 0.0, 2.3, "door"],
		[hx - 1.6 - 0.5, hx - 1.6 + 0.5, 0.95, 2.2, "win"], [hx + 1.6 - 0.5, hx + 1.6 + 0.5, 0.95, 2.2, "win"]]
	var fwall := wall(Vector2(-hx, hz - t * 0.5), Vector2(hx, hz - t * 0.5), Vector2(0, 1), fy, fy + fh, t, ops, ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	door_spec(fwall, hx - door_w * 0.5, hx + door_w * 0.5, 2.25, door_col)
	var upper := wall(Vector2(-hx, hz - t * 0.5), Vector2(hx, hz - t * 0.5), Vector2(0, 1), fy + fh, fy + total, t, [], ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var shutters: Color = pick(DOOR_COLORS) if rng.randf() < 0.4 else Color(0, 0, 0, 0)
	var n_win := maxi(2, int(w / 2.8))
	# Erdgeschoss-Fenster links/rechts der Halle (undurchsichtig)
	for k in range(n_win):
		var xc := w * (k + 0.5) / n_win
		if absf(xc - hx) < lobby_w * 0.5 + 0.8:
			continue
		facade_window(fwall, xc - 0.55, xc + 0.55, 0.95, 2.25, t, trim, shutters)
	for f in range(floors - 1):
		var y0 := 0.9 + f * fh
		for k in range(n_win):
			var xc := w * (k + 0.5) / n_win
			facade_window(upper, xc - 0.55, xc + 0.55, y0, y0 + 1.4, t, trim, shutters)
		if f % 2 == 0:
			for k in range(n_win):
				if k % 2 == 1:
					continue
				var xc := w * (k + 0.5) / n_win
				_frame_box(upper, Vector3(xc - 0.9, y0 - 0.95, t * 0.5), Vector3(xc + 0.9, y0 - 0.82, t * 0.5 + 0.9), Color(0.85, 0.85, 0.83))
				_frame_box(upper, Vector3(xc - 0.9, y0 - 0.82, t * 0.5 + 0.85), Vector3(xc + 0.9, y0 + 0.05, t * 0.5 + 0.9), trim)
	var side_len := d - 2.0 * t
	var lf := wall(Vector2(-hx + t * 0.5, -hz + t), Vector2(-hx + t * 0.5, hz - t), Vector2(-1, 0), fy, fy + total, t, [], ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var rf := wall(Vector2(hx - t * 0.5, -hz + t), Vector2(hx - t * 0.5, hz - t), Vector2(1, 0), fy, fy + total, t, [], ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var bf := wall(Vector2(-hx, -hz + t * 0.5), Vector2(hx, -hz + t * 0.5), Vector2(0, -1), fy, fy + total, t, [], ext_col, ext_mat, int_col, M.MAT_PLASTER, trim)
	var n_side := maxi(1, int(side_len / 3.0))
	for f in range(floors):
		var y0 := 0.9 + f * fh
		for k in range(n_side):
			var zc := side_len * (k + 0.5) / n_side
			facade_window(lf, zc - 0.5, zc + 0.5, y0, y0 + 1.35, t, trim)
			facade_window(rf, zc - 0.5, zc + 0.5, y0, y0 + 1.35, t, trim)
		for k in range(n_win):
			var xc := w * (k + 0.5) / n_win
			facade_window(bf, xc - 0.5, xc + 0.5, y0, y0 + 1.35, t, trim)
	# Eingangshalle (Wände links/rechts, Decke)
	begin_interior()
	var lx0 := -lobby_w * 0.5
	var lx1 := lobby_w * 0.5
	var lz0 := hz - t - 4.5
	wall(Vector2(lx0, lz0), Vector2(lx0, hz - t), Vector2(-1, 0), fy, fy + fh, 0.15, [], int_col, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)
	wall(Vector2(lx1, lz0), Vector2(lx1, hz - t), Vector2(1, 0), fy, fy + fh, 0.15, [], int_col, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)
	wall(Vector2(lx0, lz0), Vector2(lx1, lz0), Vector2(0, -1), fy, fy + fh, 0.15, [], int_col, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)
	box(Vector3(lx0, fy + fh - 0.1, lz0), Vector3(lx1, fy + fh, hz - t), Color(0.97, 0.97, 0.95), M.MAT_PLASTER, false, null, M.FACE_NY)
	floor_quad(lx0, lz0, lx1, hz - t, fy + 0.004, Color(0.86, 0.84, 0.8), M.MAT_TILES)
	# Briefkästen, Aufzug, Pflanze
	for k in range(6):
		box(Vector3(lx0 + 0.075, fy + 1.0 + (k % 3) * 0.3, lz0 + 0.8 + (k / 3) * 0.45), Vector3(lx0 + 0.3, fy + 1.27 + (k % 3) * 0.3, lz0 + 1.2 + (k / 3) * 0.45),
				Color(0.85, 0.7, 0.3), M.MAT_METAL)
	box(Vector3(-0.6, fy, lz0 + 0.075), Vector3(0.6, fy + 2.2, lz0 + 0.12), Color(0.75, 0.77, 0.8), M.MAT_METAL)
	box(Vector3(-0.01, fy, lz0 + 0.12), Vector3(0.01, fy + 2.2, lz0 + 0.13), Color(0.3, 0.3, 0.32))
	box(Vector3(0.75, fy + 1.3, lz0 + 0.075), Vector3(0.9, fy + 1.5, lz0 + 0.13), Color(0.95, 0.9, 0.5), M.MAT_LAMP)
	_plant(Vector3(lx1 - 0.4, fy, lz0 + 0.5))
	end_interior()
	light(Vector3(0, fy + fh - 0.4, (lz0 + hz) * 0.5), 1.0, 7.0, "shop")
	# Vordach, Dach
	box(Vector3(-1.5, fy + 2.7, hz), Vector3(1.5, fy + 2.85, hz + 1.3), Color(0.35, 0.36, 0.4), M.MAT_METAL)
	box(Vector3(-hx - 0.15, fy + total, -hz - 0.15), Vector3(hx + 0.15, fy + total + 0.3, hz + 0.15), trim, M.MAT_PLAIN, true)
	box(Vector3(-hx, fy + total + 0.3, hz - 0.25), Vector3(hx, fy + total + 0.8, hz), ext_col, ext_mat)
	box(Vector3(-hx, fy + total + 0.3, -hz), Vector3(hx, fy + total + 0.8, -hz + 0.25), ext_col, ext_mat)
	if rng.randf() < 0.5:
		cyl(Vector3(-hx * 0.4, fy + total + 0.3, -hz * 0.3), 0.8, 0.8, 1.6, 12, Color(0.6, 0.45, 0.35), M.MAT_PLAIN)


# ============================================================================================
# Supermarkt, Parkhaus, Parkplatz, Aussichtspunkt
# ============================================================================================

func _supermarket(b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var hx := w * 0.5
	var hz := d * 0.5
	var t := 0.3
	var h := 6.0
	var fy := 0.06
	var ext := Color(0.96, 0.96, 0.94)
	var accent := Color(0.2, 0.6, 0.4)
	var trim := Color(0.25, 0.27, 0.3)
	var int_col := Color(0.97, 0.97, 0.95)
	box(Vector3(-hx, -0.6, -hz), Vector3(hx, fy, hz), Color(0.6, 0.58, 0.56), M.MAT_CONCRETE, true)
	var door_w := 2.4
	var ops := [[hx - door_w * 0.5, hx + door_w * 0.5, 0.0, 2.6, "door"]]
	var seg := (hx - door_w * 0.5 - 1.0)
	ops.append([0.6, 0.6 + seg - 0.6, 0.3, 3.4, "shop"])
	ops.append([hx + door_w * 0.5 + 0.6, w - 0.6, 0.3, 3.4, "shop"])
	var fwall := wall(Vector2(-hx, hz - t * 0.5), Vector2(hx, hz - t * 0.5), Vector2(0, 1), fy, fy + h, t, ops, ext, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)
	door_spec(fwall, hx - door_w * 0.5, hx, 2.55, Color(0.7, 0.85, 0.9), true)
	door_spec(Transform3D(fwall.basis.rotated(Vector3.UP, PI), fwall * Vector3(hx + door_w * 0.5, 0, 0)), 0.0, door_w * 0.5, 2.55, Color(0.7, 0.85, 0.9), true)
	wall(Vector2(-hx + t * 0.5, -hz + t), Vector2(-hx + t * 0.5, hz - t), Vector2(-1, 0), fy, fy + h, t, [], ext, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)
	wall(Vector2(hx - t * 0.5, -hz + t), Vector2(hx - t * 0.5, hz - t), Vector2(1, 0), fy, fy + h, t, [], ext, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)
	wall(Vector2(-hx, -hz + t * 0.5), Vector2(hx, -hz + t * 0.5), Vector2(0, -1), fy, fy + h, t, [], ext, M.MAT_PLASTER, int_col, M.MAT_PLASTER, trim)
	# Farbband + Schild + Dach
	box(Vector3(-hx - 0.05, fy + 3.8, hz - 0.05), Vector3(hx + 0.05, fy + 4.6, hz + 0.05), accent, M.MAT_PLAIN)
	label("Supermarkt FRISCH", Vector3(0, fy + 4.2, hz + 0.07), 0.0, 3.2, Color(1, 1, 1), false)
	box(Vector3(-hx - 0.2, fy + h, -hz - 0.2), Vector3(hx + 0.2, fy + h + 0.3, hz + 0.2), Color(0.85, 0.85, 0.85), M.MAT_CONCRETE, true)
	box(Vector3(-hx + t, fy + h - 0.15, -hz + t), Vector3(hx - t, fy + h, hz - t), Color(0.95, 0.95, 0.95), M.MAT_PLASTER, false, null, M.FACE_NY)
	box(Vector3(-hx * 0.9, fy + 2.7, hz), Vector3(hx * 0.9, fy + 2.85, hz + 2.0), Color(0.3, 0.32, 0.36), M.MAT_METAL)
	begin_interior()
	floor_quad(-hx + t, -hz + t, hx - t, hz - t, fy + 0.004, Color(0.9, 0.9, 0.88), M.MAT_TILES)
	# Regalreihen
	var rows := int((w - 8.0) / 3.2)
	for r in range(rows):
		var x := -hx + 4.0 + r * 3.2
		var z0 := -hz + 3.0
		var z1 := hz - 6.0
		box(Vector3(x - 0.45, fy, z0), Vector3(x + 0.45, fy + 1.7, z1), Color(0.92, 0.92, 0.92), M.MAT_PLAIN, true)
		for side: float in [-1.0, 1.0]:
			for shelf in range(3):
				var y := fy + 0.25 + shelf * 0.5
				var z := z0 + 0.2
				var k := 0
				while z < z1 - 0.3:
					var c: Color = PASTELS[(k + r + shelf) % PASTELS.size()]
					var px: float = x + side * 0.47
					box(Vector3(px - 0.04, y, z), Vector3(px + 0.04, y + 0.3, z + 0.5), c, M.MAT_PLAIN)
					z += 0.55
					k += 1
	# Kassen
	for k in range(3):
		var x := -hx + 4.0 + k * 4.0
		box(Vector3(x - 0.4, fy, hz - 4.0), Vector3(x + 0.4, fy + 0.9, hz - 2.2), Color(0.35, 0.37, 0.42), M.MAT_GLOSSY, true)
		box(Vector3(x - 0.2, fy + 0.9, hz - 3.0), Vector3(x + 0.2, fy + 1.2, hz - 2.7), Color(0.15, 0.15, 0.18), M.MAT_GLOSSY)
	# Kühltruhen hinten
	box(Vector3(-hx + 2.0, fy, -hz + t), Vector3(hx - 2.0, fy + 2.0, -hz + t + 0.9), Color(0.85, 0.92, 0.98), M.MAT_GLOSSY, true)
	box(Vector3(-hx + 2.0, fy + 0.4, -hz + t + 0.9), Vector3(hx - 2.0, fy + 1.8, -hz + t + 0.92), Color(0.7, 0.88, 1.0), M.MAT_LAMP)
	end_interior()
	light(Vector3(-hx * 0.5, fy + h - 0.8, 0), 2.2, 16.0, "shop")
	light(Vector3(hx * 0.5, fy + h - 0.8, 0), 2.2, 16.0, "shop")


func _garage(b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var hx := w * 0.5
	var hz := d * 0.5
	var lh := 3.2
	var slab := 0.3
	var conc := Color(0.74, 0.74, 0.72)
	var dark := Color(0.5, 0.5, 0.52)
	var accent := Color(0.95, 0.75, 0.2)
	var ramp_w := 4.6
	var ramp_len := 22.0
	# Erdgeschoss-Boden
	box(Vector3(-hx, -0.6, -hz), Vector3(hx, 0.05, hz), dark, M.MAT_PARKING, true)
	# Rampe 1 (hinten): x von +11 (unten) nach -11 (oben), z in [-hz, -hz+ramp_w]
	var r1z := -hz + ramp_w * 0.5
	_ramp(Vector3(11.0, 0.05, r1z), Vector3(-11.0, lh, r1z), ramp_w, dark)
	# Rampe 2 (vorne, auf Deck 1): x von -11 (Deck 1) nach +11 (Dach)
	var r2z := hz - ramp_w * 0.5 - 0.3
	_ramp(Vector3(-11.0, lh, r2z), Vector3(11.0, lh * 2.0, r2z), ramp_w, dark)
	# Deck 1 mit Loch über Rampe 1
	_deck(lh, hx, hz, Rect2(-11.0, -hz, 22.0, ramp_w + 0.2), conc)
	# Dachdeck mit Loch über Rampe 2
	_deck(lh * 2.0, hx, hz, Rect2(-11.0, r2z - ramp_w * 0.5 - 0.1, 22.0, ramp_w + 0.2), conc)
	# Stützen
	var x := -hx + 0.3
	while x <= hx - 0.2:
		for z: float in [-hz + 0.3, 0.0, hz - 0.3]:
			if absf(z - r1z) < ramp_w * 0.5 + 0.3 and absf(x) < 11.5:
				continue
			box(Vector3(x - 0.25, 0.05, z - 0.25), Vector3(x + 0.25, lh * 2.0, z + 0.25), conc, M.MAT_CONCRETE, true)
		x += 7.3
	# Brüstungen (Deck 1 + Dach), Eingang vorne offen
	for level: int in [1, 2]:
		var y := lh * level
		box(Vector3(-hx, y, -hz), Vector3(hx, y + 1.0, -hz + 0.2), conc, M.MAT_CONCRETE, true)
		box(Vector3(-hx, y, -hz), Vector3(-hx + 0.2, y + 1.0, hz), conc, M.MAT_CONCRETE, true)
		box(Vector3(hx - 0.2, y, -hz), Vector3(hx, y + 1.0, hz), conc, M.MAT_CONCRETE, true)
		box(Vector3(-hx, y, hz - 0.2), Vector3(hx, y + 1.0, hz), conc, M.MAT_CONCRETE, true)
		box(Vector3(-hx, y + 0.45, hz - 0.01), Vector3(hx, y + 0.6, hz + 0.01), accent, M.MAT_PLAIN)
	# Erdgeschoss: niedrige Mauer mit Einfahrt (vorne, Mitte)
	box(Vector3(-hx, 0.05, -hz), Vector3(hx, 1.0, -hz + 0.2), conc, M.MAT_CONCRETE, true)
	box(Vector3(-hx, 0.05, -hz), Vector3(-hx + 0.2, 1.0, hz), conc, M.MAT_CONCRETE, true)
	box(Vector3(hx - 0.2, 0.05, -hz), Vector3(hx, 1.0, hz), conc, M.MAT_CONCRETE, true)
	box(Vector3(-hx, 0.05, hz - 0.2), Vector3(-5.0, 1.0, hz), conc, M.MAT_CONCRETE, true)
	box(Vector3(5.0, 0.05, hz - 0.2), Vector3(hx, 1.0, hz), conc, M.MAT_CONCRETE, true)
	box(Vector3(-5.2, 0.05, hz - 0.3), Vector3(-5.0, lh - 0.3, hz), accent, M.MAT_PLAIN)
	box(Vector3(5.0, 0.05, hz - 0.3), Vector3(5.2, lh - 0.3, hz), accent, M.MAT_PLAIN)
	box(Vector3(-5.2, lh - 0.6, hz - 0.3), Vector3(5.2, lh - 0.3, hz), accent, M.MAT_PLAIN)
	label("PARKHAUS", Vector3(0, lh + 1.6, hz + 0.05), 0.0, 2.6, Color(0.2, 0.45, 0.85), true)
	label("P", Vector3(-hx + 3.0, lh + 1.6, hz + 0.05), 0.0, 3.5, Color(1, 1, 1), true)
	# Zufahrt vom Gehweg
	floor_quad(-5.0, hz, 5.0, hz + 9.0, 0.03, dark, M.MAT_PARKING)
	# Parkplätze (Autos) auf allen Ebenen
	for level: int in [0, 1, 2]:
		var y := 0.05 + lh * level
		if level > 0:
			y = lh * level
		for k in range(5):
			var px := -hx + 4.0 + k * 5.5
			if rng.randf() < 0.45:
				continue
			var pz := -1.2 if level != 1 else 2.0
			if level == 0:
				pz = 3.5
			var p := xf * Vector3(px, y, pz)
			geo.plan.parking_spots.append({"pos": p, "yaw": float(b["yaw"]) + PI * 0.5, "home": false})
	geo.lamps.append(xf * Transform3D(Basis(), Vector3(-hx + 1.0, lh * 2.0, -hz + 1.0)))
	geo.lamps.append(xf * Transform3D(Basis(), Vector3(hx - 1.0, lh * 2.0, hz - 1.0)))


func _deck(y: float, hx: float, hz: float, hole: Rect2, col: Color) -> void:
	# Deck als bis zu vier Rechtecke um das Loch herum
	var xs := [-hx, hole.position.x, hole.position.x + hole.size.x, hx]
	var zs := [-hz, hole.position.y, hole.position.y + hole.size.y, hz]
	for i in range(3):
		for j in range(3):
			if i == 1 and j == 1:
				continue
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var z0: float = zs[j]
			var z1: float = zs[j + 1]
			if x1 - x0 < 0.05 or z1 - z0 < 0.05:
				continue
			box(Vector3(x0, y - 0.3, z0), Vector3(x1, y, z1), col, M.MAT_PARKING, true)


func _ramp(from: Vector3, to: Vector3, width: float, col: Color) -> void:
	var dvec := to - from
	var horiz := Vector2(dvec.x, dvec.z).length()
	var length := dvec.length()
	var pitch := atan2(dvec.y, horiz)
	var yaw_l := atan2(dvec.x, dvec.z)
	var basis := Basis(Vector3.UP, yaw_l) * Basis(Vector3.RIGHT, -pitch)
	var center := (from + to) * 0.5 - basis.y * 0.15
	box_xf(Transform3D(basis, center), Vector3(width, 0.3, length + 0.3), col, M.MAT_PARKING, true)
	# Seitenwangen
	for s: float in [-1.0, 1.0]:
		var c2 := center + basis.x * (s * (width * 0.5 + 0.1)) + basis.y * 0.55
		box_xf(Transform3D(basis, c2), Vector3(0.2, 0.8, length), Color(0.74, 0.74, 0.72), M.MAT_CONCRETE, true)


func _parking(b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var hx := w * 0.5
	var hz := d * 0.5
	var asphalt := Color(0.33, 0.34, 0.37)
	box(Vector3(-hx, -0.5, -hz), Vector3(hx, 0.02, hz), asphalt, M.MAT_PARKING, true)
	var bays: int = b.get("bays", int((w - 4.0) / 2.7))
	var white := Color(0.95, 0.95, 0.92)
	for row: float in [-1.0, 1.0]:
		var z_out: float = row * (hz - 0.3)
		var z_in: float = row * (hz - 5.2)
		for k in range(bays + 1):
			var x := -((bays - 1) * 2.7) * 0.5 + (k - 0.5) * 2.7
			floor_quad(x - 0.06, minf(z_out, z_in), x + 0.06, maxf(z_out, z_in), 0.026, white, M.MAT_PLAIN)
	# Randsteine und Laternen
	for s: float in [-1.0, 1.0]:
		box(Vector3(-hx, 0.02, s * hz - 0.15), Vector3(hx, 0.17, s * hz + 0.15), Color(0.8, 0.8, 0.78), M.MAT_CONCRETE, false)
	for corner: Vector3 in [Vector3(-hx + 0.6, 0.02, -hz + 0.6), Vector3(hx - 0.6, 0.02, -hz + 0.6), Vector3(-hx + 0.6, 0.02, hz - 0.6), Vector3(hx - 0.6, 0.02, hz - 0.6)]:
		geo.lamps.append(xf * Transform3D(Basis(), corner))
	label("Kundenparkplatz", Vector3(0, 0.05, hz - 0.5), 0.0, 1.0, Color(1, 1, 1), true)


func _lookout(b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var hx := w * 0.5
	var hz := d * 0.5
	box(Vector3(-hx, -0.8, -hz), Vector3(hx, 0.1, hz), Color(0.8, 0.76, 0.7), M.MAT_PAVING, true)
	for s: float in [-1.0, 1.0]:
		box(Vector3(-hx, 0.1, s * hz - 0.05), Vector3(hx, 1.0, s * hz + 0.05), Color(0.4, 0.3, 0.22), M.MAT_PLAIN, true)
	box(Vector3(-hx - 0.05, 0.1, -hz), Vector3(-hx + 0.05, 1.0, hz), Color(0.4, 0.3, 0.22), M.MAT_PLAIN, true)
	for k in range(3):
		prop("bench", Transform3D(Basis(Vector3.UP, PI), Vector3(-hx + 3.0 + k * 4.5, 0.1, -hz + 1.3)))
	prop("telescope", Transform3D(Basis(Vector3.UP, PI), Vector3(hx - 2.0, 0.1, -hz + 1.0)))
	prop("flowerbed", Transform3D(Basis(), Vector3(0, 0.1, hz - 1.0)))
	label("Aussichtspunkt Sonnenberg", Vector3(0, 1.6, hz + 0.1), 0.0, 1.4, Color(1, 0.95, 0.8), true)
	geo.lamps.append(xf * Transform3D(Basis(), Vector3(hx - 0.6, 0.1, hz - 0.6)))
