class_name CarBodyGen
extends RefCounted
## Erzeugt die Karosserie eines Autotyps aus den Formdaten (CarShapes.PROFILES):
## Unterbau und Kabine als Querschnitts-Loft (glatte, weich schattierte Flächen), aufgeteilt in Teile
## (Karosserie, Türen, Haube, Kofferraum/Heckklappe, Stoßstangen, Glas), die eine Materialstärke und
## Kanten bekommen – so sehen geöffnete Türen und abgefallene Teile wie echte Blechteile aus.
## Dazu Innenraum, Radhäuser, Motorraum, Lichter, Grill, Spiegel, Griffe, Kennzeichen usw.
##
## Alle Teile werden zuerst in Auto-Koordinaten gebaut; finish() speichert die Auto-Position in
## UV/UV2.y (für Kratzer/Muster im Shader) und rechnet in das lokale System des Teils um.

const PLAIN := 0
const PAINT := 1
const CHROME := 2
const HEAD := 3
const TAIL := 4
const TIRE := 5
const SEAT := 6
const DARKGLASS := 7
const PLASTIC := 8
const REVERSE := 9
const TRIM := 10
const CARBON := 11
const RIM := 12
const CALIPER := 13
const DISC := 14
const GRILLE := 15
const INDICATOR := 16
const UNDER := 17
const SCREEN := 18
const PLATE := 19
const DRL := 20
const NEON := 21
const MIRROR := 22
const CARPET := 23
const ENGINE := 24

const WHITE := Color(1, 1, 1)
const BLACK := Color(0.06, 0.06, 0.07)
const DARK := Color(0.12, 0.12, 0.13)

## Halber Querschnitt des Unterbaus: 16 Punkte von unten Mitte (0) bis oben Mitte (15)
const H := 16
const I_ROCKER := 4
const I_BELT := 10
## Halber Querschnitt der Kabine: 11 Punkte von der Gürtellinie (0) bis zur Dachmitte (10)
const G := 11

var kind := "compact"
var pr: Dictionary
var sp: Dictionary
var cab: Dictionary
var len0 := -2.0
var len1 := 2.0
var stations := PackedFloat32Array()
var sections: Array = []                ## je Station: PackedVector2Array (halber Querschnitt)
var gstations := PackedFloat32Array()
var gsections: Array = []
var parts := {}                         ## Name -> MeshBuilder (Auto-Koordinaten)
var frames := {}                        ## Name -> Transform3D (lokales System des Teils in Auto-Koordinaten)
var wheel_list: Array = []              ## [z, x, r, R(Radlauf)]
var _orient_body := 1
var _orient_glass := 1


func _init(k: String) -> void:
	kind = k
	pr = CarShapes.PROFILES[k]
	sp = CarModel.SPECS[k]
	cab = pr["cab"]
	len0 = float(pr["len"][0])
	len1 = float(pr["len"][1])
	var r: float = sp["wheel_r"]
	for w: Vector3 in sp["wheels"]:
		if w.x > 0.0:
			wheel_list.append([w.z, w.x, r, r + float(pr.get("arch_extra", 0.08))])


func mb(name: String) -> MeshBuilder:
	if not parts.has(name):
		parts[name] = MeshBuilder.new()
	return parts[name]


# ============================================================================================
# Formfunktionen
# ============================================================================================

func _c(key: String, z: float) -> float:
	return CarShapes.curve(pr[key], z)


## Halber Querschnitt des Unterbaus an der Stelle z (16 Punkte, x >= 0).
func section(z: float) -> PackedVector2Array:
	var top := _c("top", z)
	var bot := _c("bot", z)
	var base_bot := bot
	var hw := _c("hw", z)
	var crown := _c("crown", z)
	var x_in := 0.5 * hw
	for w in wheel_list:
		var dz: float = z - float(w[0])
		var big_r: float = w[3]
		var f := exp(-pow(dz / (big_r * 1.15), 4.0))
		hw += float(pr.get("flare", 0.02)) * f
		if absf(dz) < big_r:
			bot = maxf(bot, float(w[2]) + sqrt(big_r * big_r - dz * dz))
			x_in = float(w[1]) - float(sp["wheel_w"]) * 0.5 - 0.07
	var sharp: bool = pr.get("sharp", false)
	var yt := func(f: float) -> float: return top - crown * f * f
	var belt_y: float = yt.call(0.945)
	var sh := belt_y - 0.006
	var pts := PackedVector2Array()
	pts.resize(H)
	# Unterboden: innen flach, außen (über dem Rad) als Radkasten hochgezogen – nie über die Haube
	var x2 := hw * (0.9 if sharp else 0.84)
	var x3 := hw * (0.965 if sharp else 0.94)
	var b2 := minf(bot, yt.call(minf(x_in / hw + 0.02, 1.0)) - 0.035)
	var b3 := minf(bot, yt.call(x3 / hw) - 0.03)
	b2 = maxf(b2, base_bot)
	b3 = maxf(b3, base_bot)
	bot = maxf(minf(bot, sh - 0.09), base_bot)
	pts[0] = Vector2(0.0, base_bot)
	pts[1] = Vector2(minf(x_in, x2 - 0.02), base_bot)
	pts[2] = Vector2(minf(x_in + 0.006, x2 - 0.015), b2)
	pts[3] = Vector2(x3, minf(b3, bot) + 0.018)
	pts[4] = Vector2(hw * 0.988, bot + 0.055)
	# Seitenpunkte in festen Höhen (durchgehende Linien), zwischen Unterkante und Schulter gequetscht
	var line_y: float = pr.get("line_y", 0.6)
	var ys := [maxf(float(pr.get("rocker_y", 0.3)), bot + 0.1), line_y, line_y + (sh - line_y) * 0.6, sh - 0.035, sh - 0.008]
	var lo := bot + 0.07
	for k in range(5):
		var mn := lo + k * 0.006
		var mx := sh - (4 - k) * 0.005
		ys[k] = clampf(float(ys[k]), mn, maxf(mx, mn))
		if k > 0:
			ys[k] = maxf(float(ys[k]), float(ys[k - 1]) + 0.002)
	var xs := [1.0, 1.0, 0.995, 0.985, 0.968] if not sharp else [1.0, 1.0, 0.997, 0.99, 0.982]
	for k in range(5):
		pts[5 + k] = Vector2(hw * float(xs[k]), float(ys[k]))
	pts[10] = Vector2(hw * (0.952 if sharp else 0.945), belt_y)
	var fr := [0.88, 0.74, 0.52, 0.26]
	for k in range(4):
		pts[11 + k] = Vector2(hw * float(fr[k]), yt.call(float(fr[k])))
	pts[15] = Vector2(0.0, top)
	return pts


## Oberkante (y) des Unterbaus bei (z, x)
func top_at(z: float, x: float) -> float:
	var s := section(z)
	var ax := absf(x)
	for k in range(I_BELT, H - 1):
		var a := s[k]
		var b := s[k + 1]
		if ax <= a.x and ax >= b.x:
			var t := (ax - b.x) / maxf(a.x - b.x, 1e-5)
			return lerpf(b.y, a.y, t)
	return s[I_BELT].y


## Seitenwand (x) bei (z, y)
func side_at(z: float, y: float) -> float:
	var s := section(z)
	for k in range(2, I_BELT):
		var a := s[k]
		var b := s[k + 1]
		if y >= a.y and y <= b.y:
			var t := (y - a.y) / maxf(b.y - a.y, 1e-5)
			return lerpf(a.x, b.x, t)
	return s[6].x


func _inside(z: float, x: float, y: float) -> bool:
	return Geometry2D.is_point_in_polygon(Vector2(absf(x), y), section(z))


## Vorderste Karosserie-Fläche (z) bei (x, y)
func front_at(x: float, y: float) -> float:
	var z := len0
	while z < len0 + 1.2:
		if _inside(z, x, y):
			return z
		z += 0.004
	return len0


func rear_at(x: float, y: float) -> float:
	var z := len1
	while z > len1 - 1.2:
		if _inside(z, x, y):
			return z
		z -= 0.004
	return len1


## Ausrichtung auf der Front/Heckfläche: Ursprung auf der Fläche, Basis z = Flächennormale nach außen.
func frame_front(x: float, y: float, rear := false) -> Transform3D:
	var f := func(px: float, py: float) -> float: return rear_at(px, py) if rear else front_at(px, py)
	var e := 0.03
	var p := Vector3(x, y, f.call(x, y))
	var px := Vector3(x + e, y, f.call(x + e, y))
	var mx := Vector3(x - e, y, f.call(x - e, y))
	var py := Vector3(x, y + e, f.call(x, y + e))
	var my := Vector3(x, y - e, f.call(x, y - e))
	var tx := (px - mx).normalized()
	var ty := (py - my).normalized()
	var n := tx.cross(ty).normalized()
	if (n.z > 0.0) != rear:
		n = -n
	# Basis: x entlang der Fläche (nach außen = Vorzeichen von x), y nach oben, z = Normale
	var bx := ty.cross(n).normalized()
	var by := n.cross(bx).normalized()
	return Transform3D(Basis(bx, by, n), p)


## Ausrichtung auf der Seitenwand (side = -1 links, +1 rechts): Basis z = Normale nach außen, x = nach hinten
func frame_side(z: float, y: float, side: float) -> Transform3D:
	var e := 0.03
	var p := Vector3(side * side_at(z, y), y, z)
	var pz := Vector3(side * side_at(z + e, y), y, z + e)
	var mz := Vector3(side * side_at(z - e, y), y, z - e)
	var py := Vector3(side * side_at(z, y + e), y + e, z)
	var my := Vector3(side * side_at(z, y - e), y - e, z)
	var tz := (pz - mz).normalized()
	var ty := (py - my).normalized()
	var n := tz.cross(ty).normalized()
	if n.x * side < 0.0:
		n = -n
	var by := (ty - n * ty.dot(n)).normalized()
	var bx := by.cross(n).normalized()
	return Transform3D(Basis(bx, by, n), p)


## Ausrichtung auf der Oberseite (Haube/Deckel): Basis y = Normale nach oben
func frame_top(z: float, x: float) -> Transform3D:
	var e := 0.03
	var p := Vector3(x, top_at(z, x), z)
	var pz := Vector3(x, top_at(z + e, x), z + e)
	var mz := Vector3(x, top_at(z - e, x), z - e)
	var px := Vector3(x + e, top_at(z, x + e), z)
	var mx := Vector3(x - e, top_at(z, x - e), z)
	var tz := (pz - mz).normalized()
	var tx := (px - mx).normalized()
	var n := tz.cross(tx).normalized()
	if n.y < 0.0:
		n = -n
	var bx := n.cross(tz).normalized() * -1.0
	if bx.x < 0.0:
		bx = -bx
	var bz := bx.cross(n).normalized()
	return Transform3D(Basis(bx, n, bz), p)


func cab_z(i: int) -> float:
	return float(cab["z"][i])


func roof_y(z: float) -> float:
	return CarShapes.curve(cab["roof"], clampf(z, cab_z(1), cab_z(2)))


func belt_y(z: float) -> float:
	return section(z)[I_BELT].y


# ============================================================================================
# Kabine (Glas/Säulen/Dach)
# ============================================================================================

## Punkt der Haubenoberkante (Gürtellinie -> Mitte) nach Bogenlänge t (0..1)
func _base_curve(s: PackedVector2Array, t: float) -> Vector2:
	var total := 0.0
	for k in range(I_BELT, H - 1):
		total += s[k].distance_to(s[k + 1])
	var target := t * total
	var acc := 0.0
	for k in range(I_BELT, H - 1):
		var d := s[k].distance_to(s[k + 1])
		if acc + d >= target or k == H - 2:
			return s[k].lerp(s[k + 1], clampf((target - acc) / maxf(d, 1e-5), 0.0, 1.0))
		acc += d
	return s[H - 1]


const G_T := [0.0, 0.12, 0.24, 0.36, 0.42, 0.5, 0.58, 0.66, 0.78, 0.89, 1.0]


## Halber Querschnitt der Kabine bei z (11 Punkte)
func gsection(z: float) -> PackedVector2Array:
	var z0 := cab_z(0)
	var z1 := cab_z(1)
	var z2 := cab_z(2)
	var z3 := cab_z(3)
	var s := section(z)
	var zr := clampf(z, z1, z2)
	var top := roof_y(zr)
	var rw := CarShapes.curve(cab["rw"], zr)
	var rr: float = cab["rr"]
	var crown: float = cab.get("crown", 0.03)
	var bw := s[I_BELT].x - float(cab.get("inset", 0.04))
	var by := s[I_BELT].y
	var g0 := Vector2(bw, by)
	var g3 := Vector2(rw + rr * 0.3, top - rr)
	var full := PackedVector2Array([
		g0, g0.lerp(g3, 0.34) + Vector2(0.012, 0.0), g0.lerp(g3, 0.68) + Vector2(0.01, 0.0), g3,
		Vector2(rw + rr * 0.24, top - rr * 0.66), Vector2(rw + rr * 0.08, top - rr * 0.28), Vector2(rw - rr * 0.28, top - rr * 0.03),
		Vector2(rw - rr * 0.75, top + crown * 0.06), Vector2(rw * 0.62, top + crown * 0.55), Vector2(rw * 0.3, top + crown * 0.88),
		Vector2(0.0, top + crown)])
	var w := 1.0
	if z < z1:
		w = pow(clampf((z - z0) / (z1 - z0), 0.0, 1.0), float(cab.get("ws_pow", 0.85)))
	elif z > z2:
		w = pow(clampf((z3 - z) / (z3 - z2), 0.0, 1.0), float(cab.get("rear_pow", 0.9)))
	if w >= 0.9999:
		return full
	var out := PackedVector2Array()
	out.resize(G)
	for k in range(G):
		out[k] = _base_curve(s, _base_t(float(G_T[k]))).lerp(full[k], w)
	return out


## Seiten- und Eckband der Kabine liegen am Scheibenfuß ganz außen (A-Säule am Rand der Haube)
static func _base_t(t: float) -> float:
	if t <= 0.36:
		return t / 0.36 * 0.025
	if t <= 0.66:
		return 0.025 + (t - 0.36) / 0.3 * 0.085
	return 0.11 + (t - 0.66) / 0.34 * 0.89


# ============================================================================================
# Stationen
# ============================================================================================

func _build_stations() -> void:
	var zs: Array[float] = []
	var z := len0
	while z < len1:
		zs.append(z)
		z += 0.085
	zs.append(len1)
	for k: float in [0.006, 0.016, 0.03, 0.05, 0.075]:
		zs.append(len0 + k)
		zs.append(len1 - k)
	for w in wheel_list:
		var wz: float = w[0]
		var big_r: float = w[3]
		for k in range(-10, 11):
			zs.append(wz + big_r * 0.9985 * sin(PI * 0.5 * k / 10.0))
		zs.append(wz - big_r - 0.007)
		zs.append(wz + big_r + 0.007)
	var feats: Array = []
	for d in pr["doors"]:
		feats.append_array([d[0], d[1]])
	feats.append_array(pr["hood"])
	feats.append_array(cab["z"])
	feats.append(pr["bumper_f"][0])
	feats.append(pr["bumper_r"][0])
	for wnd in pr["windows"]:
		feats.append_array(wnd)
	for tr in pr["trims"]:
		feats.append_array(tr)
	if pr.has("bed"):
		feats.append_array(pr["bed"])
	if pr.has("deck_z"):
		feats.append(pr["deck_z"])
	for f in feats:
		var fz := float(f)
		if fz > len0 + 0.01 and fz < len1 - 0.01:
			zs.append(fz)
	zs.sort()
	stations = PackedFloat32Array()
	for v in zs:
		if stations.is_empty() or v - stations[stations.size() - 1] > 0.004:
			stations.append(v)
	sections.clear()
	for sz in stations:
		sections.append(section(sz))
	# Kabine
	var gz: Array[float] = []
	var z0 := cab_z(0)
	var z1 := cab_z(1)
	var z2 := cab_z(2)
	var z3 := cab_z(3)
	for k in range(9):
		var t := float(k) / 8.0
		gz.append(z0 + (z1 - z0) * (1.0 - cos(t * PI * 0.5)) if k < 8 else z1)
	z = z1
	while z < z2:
		gz.append(z)
		z += 0.1
	var rear_n := 8 if z3 - z2 < 0.6 else 14
	for k in range(rear_n + 1):
		var t := float(k) / rear_n
		gz.append(z2 + (z3 - z2) * sin(t * PI * 0.5))
	for f in feats:
		var fz := float(f)
		if fz > z0 + 0.005 and fz < z3 - 0.005:
			gz.append(fz)
	gz.sort()
	gstations = PackedFloat32Array()
	for v in gz:
		if gstations.is_empty() or v - gstations[gstations.size() - 1] > 0.004:
			gstations.append(v)
	gsections.clear()
	for gzz in gstations:
		gsections.append(gsection(gzz))


# ============================================================================================
# Teile-Zuordnung
# ============================================================================================

func _in_ranges(z: float, ranges: Array) -> bool:
	for r in ranges:
		if z >= float(r[0]) and z <= float(r[1]):
			return true
	return false


## Tür-Index (0 = links vorne, 1 = rechts vorne, 2 = links hinten, 3 = rechts hinten) oder -1
func door_at(z: float, side: float) -> int:
	var i := 0
	for d in pr["doors"]:
		if z > float(d[0]) and z < float(d[1]):
			return i * 2 + (0 if side < 0.0 else 1)
		i += 1
	return -1


func _cab_open(z: float) -> bool:
	return z > cab_z(0) and z < cab_z(3)


func _bed_open(z: float) -> bool:
	return pr.has("bed") and z > float(pr["bed"][0]) and z < float(pr["bed"][1])


## Teil und Material eines Unterbau-Vierecks (halber Index hj = untere Querschnittskante)
func _body_part(hj: int, side: float, zc: float, yc: float) -> Array:
	if hj >= I_BELT and (_cab_open(zc) or _bed_open(zc)):
		return []
	var cladding: bool = pr.get("cladding", false)
	var mat := UNDER if hj < 2 else (PLASTIC if cladding and hj < 6 and yc < float(pr["rocker_y"]) + 0.06 else PAINT)
	var bf: Array = pr["bumper_f"]
	var br: Array = pr["bumper_r"]
	var bmat := mat
	if pr.get("chrome_bumpers", false) and mat == PAINT:
		bmat = CHROME
	if zc < float(bf[0]) and yc < float(bf[1]):
		return ["bumper_f", bmat]
	if zc > float(br[0]) and yc < float(br[1]):
		return ["bumper_r", bmat]
	if hj >= I_ROCKER and hj < I_BELT:
		var di := door_at(zc, side)
		if di >= 0:
			return ["door_%d" % di, mat]
	var hood: Array = pr["hood"]
	if hj >= I_BELT and zc > float(hood[0]) and zc < float(hood[1]):
		return ["hood", PAINT]
	match String(pr["trunk"]):
		"hatch":
			if hj >= I_BELT and zc > cab_z(3):
				return ["trunk", PAINT]
		"deck":
			if hj >= I_BELT and zc > float(pr["deck_z"]):
				return ["trunk", PAINT]
		"tailgate":
			if zc > float(pr["bed"][1]) and yc > float(br[1]) and hj >= I_ROCKER:
				return ["trunk", PAINT]
	return ["body", mat]


## Teil der Endkappe (Reihe mit Höhe yc)
func _cap_part(front: bool, yc: float) -> Array:
	var b: Array = pr["bumper_f"] if front else pr["bumper_r"]
	if yc < float(b[1]):
		var m := CHROME if pr.get("chrome_bumpers", false) else PAINT
		return ["bumper_f" if front else "bumper_r", m]
	if not front and (String(pr["trunk"]) == "hatch" or String(pr["trunk"]) == "tailgate"):
		return ["trunk", PAINT]
	return ["body", PAINT]


const THICK := {"door": 0.065, "hood": 0.035, "trunk": 0.035, "bumper_f": 0.05, "bumper_r": 0.05}


func _thick(part: String) -> float:
	if part.begins_with("door_"):
		return THICK["door"]
	return float(THICK.get(part, 0.0))


func _inner_mat(part: String) -> int:
	if part.begins_with("door_"):
		return TRIM
	if part.begins_with("bumper"):
		return UNDER
	return PAINT


# ============================================================================================
# Aufbau
# ============================================================================================

func build() -> void:
	_build_stations()
	_build_lower()
	_build_greenhouse()
	_build_caps()
	_build_interior()
	_build_bays()
	if pr.has("bed"):
		_build_bed()
	_build_details()
	_compute_frames()


## Vollring-Punkt j (0..29) aus halbem Querschnitt
func _ring(s: PackedVector2Array, j: int, z: float) -> Vector3:
	var n := (H - 1) * 2
	j = posmod(j, n)
	if j <= H - 1:
		return Vector3(s[j].x, s[j].y, z)
	var h := n - j
	return Vector3(-s[h].x, s[h].y, z)


func _half_of(j: int) -> int:
	var n := (H - 1) * 2
	j = posmod(j, n)
	return j if j < H - 1 else n - 1 - j


func _build_lower() -> void:
	var n_ring := (H - 1) * 2
	var ns := stations.size()
	# Punkte und Normalen
	var P: Array = []
	for s in range(ns):
		var row := PackedVector3Array()
		row.resize(n_ring)
		for j in range(n_ring):
			row[j] = _ring(sections[s], j, stations[s])
		P.append(row)
	var N: Array = []
	for s in range(ns):
		var row := PackedVector3Array()
		row.resize(n_ring)
		var sa := maxi(s - 1, 0)
		var sb := mini(s + 1, ns - 1)
		for j in range(n_ring):
			var tz: Vector3 = (P[sb] as PackedVector3Array)[j] - (P[sa] as PackedVector3Array)[j]
			var tj: Vector3 = (P[s] as PackedVector3Array)[(j + 1) % n_ring] - (P[s] as PackedVector3Array)[(j - 1 + n_ring) % n_ring]
			var nn := tj.cross(tz)
			if nn.length_squared() < 1e-12:
				nn = tj.cross(Vector3.BACK)
			nn = nn.normalized()
			var p: Vector3 = (P[s] as PackedVector3Array)[j]
			var hs: PackedVector2Array = sections[s]
			var axis := Vector3(0.0, (hs[0].y + hs[H - 1].y) * 0.5, p.z)
			if nn.dot(p - axis) < 0.0:
				nn = -nn
			row[j] = nn
		N.append(row)
	# Zuordnung je Viereck
	var qpart: Array = []
	for s in range(ns - 1):
		var row: Array = []
		for j in range(n_ring):
			var a: Vector3 = (P[s] as PackedVector3Array)[j]
			var c: Vector3 = (P[s + 1] as PackedVector3Array)[(j + 1) % n_ring]
			var mid := (a + c) * 0.5
			var side := 1.0 if j < H - 1 else -1.0
			row.append(_body_part(_half_of(j), side, mid.z, mid.y))
		qpart.append(row)
	var maps := {}
	for s in range(ns - 1):
		for j in range(n_ring):
			var q: Array = qpart[s][j]
			if q.is_empty():
				continue
			var part: String = q[0]
			var mat: int = q[1]
			var b := mb(part)
			if not maps.has(part):
				maps[part] = {}
			var vmap: Dictionary = maps[part]
			var jj := (j + 1) % n_ring
			var ids := [
				_vid(b, vmap, s, j, mat, P, N), _vid(b, vmap, s, jj, mat, P, N),
				_vid(b, vmap, s + 1, jj, mat, P, N), _vid(b, vmap, s + 1, j, mat, P, N)]
			_tri_quad(b, ids, N[s][j])
			# Innenseite und Kanten (Türen, Haube, Deckel, Stoßstangen)
			var th := _thick(part)
			var zc: float = ((P[s] as PackedVector3Array)[j].z + (P[s + 1] as PackedVector3Array)[j].z) * 0.5
			var hj := _half_of(j)
			if th > 0.0:
				_inner_quad(b, s, j, jj, P, N, th, _inner_mat(part), 0.75 if part == "hood" or part == "trunk" else 1.0)
				_edges(b, s, j, part, qpart, P, N, th, PAINT if not part.begins_with("bumper") else mat)
			elif part == "body":
				# Innenverkleidung der Fahrgastzelle
				if _cab_open(zc) and hj >= 3 and hj < I_BELT and zc > cab_z(0) + 0.02:
					_inner_quad(mb("interior"), s, j, jj, P, N, 0.05, TRIM, 1.0)
				_edges(b, s, j, part, qpart, P, N, 0.06, PAINT)


func _vid(b: MeshBuilder, vmap: Dictionary, s: int, j: int, mat: int, P: Array, N: Array) -> int:
	var key := s * 65536 + j * 64 + mat
	if vmap.has(key):
		return vmap[key]
	var p: Vector3 = (P[s] as PackedVector3Array)[j]
	var id := b.add_vertex(p, (N[s] as PackedVector3Array)[j], WHITE, Vector2.ZERO, Vector2(mat, 0.0))
	vmap[key] = id
	return id


## Viereck aus vier Indizes, Wicklung passend zur Normalen
func _tri_quad(b: MeshBuilder, ids: Array, n: Vector3) -> void:
	var a := b.verts[ids[0]]
	var c := b.verts[ids[2]]
	var bb := b.verts[ids[1]]
	var d := b.verts[ids[3]]
	var fn := (c - a).cross(bb - a)
	if fn.length_squared() < 1e-14:
		fn = (d - a).cross(c - a)
	if fn.dot(n) >= 0.0:
		b.indices.append_array([ids[0], ids[1], ids[2], ids[0], ids[2], ids[3]])
	else:
		b.indices.append_array([ids[0], ids[2], ids[1], ids[0], ids[3], ids[2]])


## Viereck mit eigener (flacher) Normale in Richtung 'want'
func quad_dir(b: MeshBuilder, a: Vector3, bb: Vector3, c: Vector3, d: Vector3, want: Vector3, col: Color, mat: int) -> void:
	quad_dir_s(b, a, bb, c, d, want, col, mat)


static func quad_dir_s(b: MeshBuilder, a: Vector3, bb: Vector3, c: Vector3, d: Vector3, want: Vector3, col: Color, mat: int) -> void:
	var fn := (c - a).cross(bb - a)
	if fn.length_squared() < 1e-14:
		fn = (d - a).cross(c - a)
		if fn.length_squared() < 1e-14:
			return
	if fn.dot(want) >= 0.0:
		b.add_quad(a, bb, c, d, col, mat)
	else:
		b.add_quad(a, d, c, bb, col, mat)


func _inner_quad(b: MeshBuilder, s: int, j: int, jj: int, P: Array, N: Array, th: float, mat: int, shade: float) -> void:
	var c := Color(shade, shade, shade)
	var pts := []
	var nrm := []
	for sj: Array in [[s, j], [s, jj], [s + 1, jj], [s + 1, j]]:
		var p: Vector3 = (P[sj[0]] as PackedVector3Array)[sj[1]]
		var nn: Vector3 = (N[sj[0]] as PackedVector3Array)[sj[1]]
		pts.append(p - nn * th)
		nrm.append(-nn)
	var base := b.verts.size()
	for k in range(4):
		b.add_vertex(pts[k], nrm[k], c, Vector2.ZERO, Vector2(mat, 0.0))
	_tri_quad(b, [base, base + 1, base + 2, base + 3], nrm[0])


## Kantenstreifen an Teilgrenzen (Materialstärke)
func _edges(b: MeshBuilder, s: int, j: int, part: String, qpart: Array, P: Array, N: Array, th: float, mat: int) -> void:
	var n_ring := (H - 1) * 2
	var jj := (j + 1) % n_ring
	var jm := (j - 1 + n_ring) % n_ring
	var ns := qpart.size()
	# [Nachbar-Station, Nachbar-Ring, Kante p, Kante q]
	var checks := [
		[s - 1, j, [s, j], [s, jj]],
		[s + 1, j, [s + 1, j], [s + 1, jj]],
		[s, jm, [s, j], [s + 1, j]],
		[s, jj, [s, jj], [s + 1, jj]],
	]
	var center: Vector3 = ((P[s] as PackedVector3Array)[j] + (P[s + 1] as PackedVector3Array)[jj]) * 0.5
	for ck in checks:
		var ns_i: int = ck[0]
		if ns_i < 0 or ns_i >= ns:
			continue
		var other: Array = qpart[ns_i][ck[1]]
		var other_part := "" if other.is_empty() else String(other[0])
		if other_part == part:
			continue
		if part == "body":
			# Karosserie nur an Türen/Klappen/Öffnungen (Falz), nicht an Stoßstangen
			if other_part.begins_with("bumper"):
				continue
		var pa: Array = ck[2]
		var pb: Array = ck[3]
		var p1: Vector3 = (P[pa[0]] as PackedVector3Array)[pa[1]]
		var p2: Vector3 = (P[pb[0]] as PackedVector3Array)[pb[1]]
		var n1: Vector3 = (N[pa[0]] as PackedVector3Array)[pa[1]]
		var n2: Vector3 = (N[pb[0]] as PackedVector3Array)[pb[1]]
		var mid := (p1 + p2) * 0.5
		var out := mid - center
		quad_dir(b, p1, p2, p2 - n2 * th, p1 - n1 * th, out, WHITE if mat != UNDER else WHITE, mat)


# --------------------------------------------------------------------------------------------
# Kabine
# --------------------------------------------------------------------------------------------

func _gring(s: PackedVector2Array, j: int, z: float) -> Vector3:
	if j <= G - 1:
		return Vector3(s[j].x, s[j].y, z)
	var h := (G - 1) * 2 - j
	return Vector3(-s[h].x, s[h].y, z)


func _ghalf(j: int) -> int:
	return j if j < G - 1 else (G - 1) * 2 - 1 - j


func _build_greenhouse() -> void:
	var n_ring := (G - 1) * 2 + 1
	var ns := gstations.size()
	var P: Array = []
	for s in range(ns):
		var row := PackedVector3Array()
		row.resize(n_ring)
		for j in range(n_ring):
			row[j] = _gring(gsections[s], j, gstations[s])
		P.append(row)
	var N: Array = []
	for s in range(ns):
		var row := PackedVector3Array()
		row.resize(n_ring)
		var sa := maxi(s - 1, 0)
		var sb := mini(s + 1, ns - 1)
		for j in range(n_ring):
			var tz: Vector3 = (P[sb] as PackedVector3Array)[j] - (P[sa] as PackedVector3Array)[j]
			var tj: Vector3 = (P[s] as PackedVector3Array)[mini(j + 1, n_ring - 1)] - (P[s] as PackedVector3Array)[maxi(j - 1, 0)]
			var nn := tj.cross(tz)
			if nn.length_squared() < 1e-12:
				nn = Vector3.UP
			nn = nn.normalized()
			var p: Vector3 = (P[s] as PackedVector3Array)[j]
			var axis := Vector3(0.0, belt_y(p.z) - 0.2, p.z)
			if nn.dot(p - axis) < 0.0:
				nn = -nn
			row[j] = nn
		N.append(row)
	var z1 := cab_z(1)
	var z2 := cab_z(2)
	var trunk: String = pr["trunk"]
	var maps := {}
	for s in range(ns - 1):
		for j in range(n_ring - 1):
			var a: Vector3 = (P[s] as PackedVector3Array)[j]
			var c: Vector3 = (P[s + 1] as PackedVector3Array)[j + 1]
			var mid := (a + c) * 0.5
			var hj := _ghalf(j)
			var side := 1.0 if j < G - 1 else -1.0
			var seg := 0 if mid.z < z1 else (2 if mid.z > z2 else 1)
			var part := "body"
			var mat := PAINT
			if hj < 3:
				var win := _in_ranges(mid.z, pr["windows"]) and not _in_ranges(mid.z, pr["trims"])
				if win:
					var di := door_at(mid.z, side)
					part = "door_glass_%d" % di if di >= 0 else "glass"
					mat = 0
				elif _in_ranges(mid.z, pr["trims"]):
					mat = PLASTIC
			elif hj == 3:
				mat = PLASTIC if seg == 1 and _in_ranges(mid.z, pr["windows"]) else PAINT
			elif hj >= 7:
				if seg == 0:
					part = "glass"
					mat = 0
				elif seg == 2:
					part = "trunk_glass" if trunk == "hatch" else "glass"
					mat = 0
			var b := mb(part)
			if not maps.has(part):
				maps[part] = {}
			var vmap: Dictionary = maps[part]
			var ids := [_vid(b, vmap, s, j, mat, P, N), _vid(b, vmap, s, j + 1, mat, P, N),
				_vid(b, vmap, s + 1, j + 1, mat, P, N), _vid(b, vmap, s + 1, j, mat, P, N)]
			_tri_quad(b, ids, N[s][j])
			if part == "body":
				# Himmel / Säulenverkleidung innen
				_inner_quad(mb("interior"), s, j, j + 1, P, N, 0.03, TRIM, 1.0)
				if seg == 2 and trunk == "hatch" and hj >= 4:
					pass
	# Zierleiste an der Gürtellinie (schwarz), auf Türen mitbewegt
	for s in range(ns - 1):
		for side: float in [-1.0, 1.0]:
			var j := 0 if side > 0.0 else n_ring - 1
			var a: Vector3 = (P[s] as PackedVector3Array)[j]
			var b2: Vector3 = (P[s + 1] as PackedVector3Array)[j]
			var zc := (a.z + b2.z) * 0.5
			if not _in_ranges(zc, pr["windows"]):
				continue
			var di := door_at(zc, side)
			var b := mb("door_%d" % di if di >= 0 else "body")
			var o := Vector3(side * 0.012, 0.0, 0.0)
			quad_dir(b, a + o, b2 + o, b2 + o + Vector3(0, 0.022, 0), a + o + Vector3(0, 0.022, 0), Vector3(side, 0.3, 0), BLACK, PLASTIC)
			quad_dir(b, a + o + Vector3(0, 0.022, 0), b2 + o + Vector3(0, 0.022, 0), b2 + Vector3(-side * 0.02, 0.022, 0), a + Vector3(-side * 0.02, 0.022, 0), Vector3.UP, BLACK, PLASTIC)


# --------------------------------------------------------------------------------------------
# Endkappen (Front- und Heckfläche)
# --------------------------------------------------------------------------------------------

func _build_caps() -> void:
	for front: bool in [true, false]:
		var s: PackedVector2Array = sections[0] if front else sections[sections.size() - 1]
		var z := stations[0] if front else stations[stations.size() - 1]
		var want := Vector3(0, 0, -1 if front else 1)
		for k in range(H - 1):
			var a := Vector3(-s[k].x, s[k].y, z)
			var b := Vector3(s[k].x, s[k].y, z)
			var c := Vector3(s[k + 1].x, s[k + 1].y, z)
			var d := Vector3(-s[k + 1].x, s[k + 1].y, z)
			var q := _cap_part(front, (s[k].y + s[k + 1].y) * 0.5)
			var mat: int = q[1] if k >= 2 else UNDER
			quad_dir(mb(q[0]), a, b, c, d, want, WHITE, mat)


# --------------------------------------------------------------------------------------------
# Radhäuser, Motorraum, Kofferraumwanne, Unterboden
# --------------------------------------------------------------------------------------------

func _build_wells() -> void:
	var u := mb("under")
	for w in wheel_list:
		var wz: float = w[0]
		var big_r: float = w[3]
		var r: float = w[2]
		var ww: float = sp["wheel_w"]
		for side: float in [-1.0, 1.0]:
			var xin := side * (float(w[1]) - ww * 0.5 - 0.07)
			var xout := side * (side_at(wz, r) - 0.01)
			var steps := 14
			for k in range(steps):
				var a0 := PI * float(k) / steps
				var a1 := PI * float(k + 1) / steps
				var p0 := Vector3(0, r + sin(a0) * big_r * 0.985, wz + cos(a0) * big_r * 0.985)
				var p1 := Vector3(0, r + sin(a1) * big_r * 0.985, wz + cos(a1) * big_r * 0.985)
				# Innenwand (Halbkreis)
				quad_dir(u, Vector3(xin, r - 0.12, p0.z), Vector3(xin, p0.y, p0.z), Vector3(xin, p1.y, p1.z), Vector3(xin, r - 0.12, p1.z),
						Vector3(side, 0, 0), WHITE, UNDER)
				# Radlauf-Schale
				quad_dir(u, Vector3(xin, p0.y, p0.z), Vector3(xout, p0.y, p0.z), Vector3(xout, p1.y, p1.z), Vector3(xin, p1.y, p1.z),
						Vector3(0, -1, 0), WHITE, UNDER)


func _build_bays() -> void:
	var u := mb("under")
	var hood: Array = pr["hood"]
	var hz0 := float(hood[0]) + 0.08
	var hz1 := float(hood[1]) - 0.05
	var hw := _c("hw", (hz0 + hz1) * 0.5) * 0.8
	var floor_y := _c("bot", (hz0 + hz1) * 0.5) + 0.12
	# niedrigste Haubenstelle über dem Motorraum
	var top := INF
	for k in range(6):
		var zz := lerpf(hz0, hz1, float(k) / 5.0)
		for xx: float in [0.0, hw * 0.5, hw]:
			top = minf(top, top_at(zz, xx))
	top -= 0.07
	if hz1 - hz0 > 0.4 and kind != "super":
		# Motorraum: Wanne + Motorblock + Ansaugbrücke + Batterie
		u.add_box(Transform3D(Basis(), Vector3(0, floor_y, (hz0 + hz1) * 0.5)), Vector3(hw * 2.0, 0.03, hz1 - hz0), DARK, UNDER)
		var eh := maxf(top - floor_y - 0.08, 0.12)
		u.add_rounded_box(Transform3D(Basis(), Vector3(0, floor_y + eh * 0.5, (hz0 + hz1) * 0.5 + 0.05)), Vector3(hw * 1.1, eh, (hz1 - hz0) * 0.6), 0.04,
				Color(0.32, 0.33, 0.35), ENGINE)
		u.add_rounded_box(Transform3D(Basis(), Vector3(0, floor_y + eh + 0.025, (hz0 + hz1) * 0.5 + 0.05)), Vector3(hw * 0.7, 0.05, (hz1 - hz0) * 0.45), 0.02,
				Color(0.75, 0.12, 0.1), PLAIN)
		u.add_box(Transform3D(Basis(), Vector3(-hw * 0.6, floor_y + eh * 0.35, hz1 - 0.2)), Vector3(0.22, eh * 0.6, 0.18), Color(0.1, 0.1, 0.11), PLASTIC)
		u.add_box(Transform3D(Basis(), Vector3(0, floor_y + eh * 0.5, hz0 + 0.04)), Vector3(hw * 1.6, eh * 0.85, 0.05), Color(0.15, 0.15, 0.16), GRILLE)
	elif hz1 - hz0 > 0.4:
		# Frunk des Mittelmotor-Wagens
		u.add_box(Transform3D(Basis(), Vector3(0, floor_y, (hz0 + hz1) * 0.5)), Vector3(hw * 1.6, 0.03, (hz1 - hz0) * 0.8), Color(1, 1, 1), CARPET)
	# Kofferraumwanne
	var trunk: String = pr["trunk"]
	var bed: bool = pr.has("bed")
	if not bed:
		var tz0 := cab_z(3) - (0.5 if trunk == "hatch" else 0.0)
		if trunk == "deck":
			tz0 = float(pr["deck_z"]) + 0.03
		var tz1 := len1 - 0.14
		if tz1 - tz0 > 0.1:
			var ty0 := float(pr["floor_y"]) + 0.12
			var thw := _c("hw", (tz0 + tz1) * 0.5) * 0.86
			var tc := (tz0 + tz1) * 0.5
			var it := mb("interior")
			it.add_box(Transform3D(Basis(), Vector3(0, ty0, tc)), Vector3(thw * 2.0, 0.03, tz1 - tz0), Color(1, 1, 1), CARPET)
			var tt := top_at(tc, 0.0) - 0.06
			for sx: float in [-1.0, 1.0]:
				it.add_box(Transform3D(Basis(), Vector3(sx * thw, (ty0 + tt) * 0.5, tc)), Vector3(0.03, tt - ty0, tz1 - tz0), Color(0.8, 0.8, 0.8), TRIM)
			it.add_box(Transform3D(Basis(), Vector3(0, (ty0 + tt) * 0.5, tz1)), Vector3(thw * 2.0, tt - ty0, 0.03), Color(0.8, 0.8, 0.8), TRIM)


# --------------------------------------------------------------------------------------------
# Ladefläche (Pickup)
# --------------------------------------------------------------------------------------------

func _build_bed() -> void:
	var b := mb("body")
	var it := mb("under")
	var bz0 := float(pr["bed"][0])
	var bz1 := float(pr["bed"][1])
	var fy := float(pr["bed_floor"])
	var steps := 10
	for k in range(steps):
		var za := lerpf(bz0, bz1, float(k) / steps)
		var zb := lerpf(bz0, bz1, float(k + 1) / steps)
		for side: float in [-1.0, 1.0]:
			var sa := section(za)
			var sb := section(zb)
			var xa := sa[I_BELT].x
			var xb := sb[I_BELT].x
			var ya := sa[I_BELT].y
			var yb := sb[I_BELT].y
			var ia := xa - 0.07
			var ib := xb - 0.07
			# Ladekante (Abdeckung)
			quad_dir(b, Vector3(side * xa, ya, za), Vector3(side * xb, yb, zb), Vector3(side * ib, yb, zb), Vector3(side * ia, ya, za), Vector3.UP, BLACK, PLASTIC)
			# Innenwand
			quad_dir(b, Vector3(side * ia, ya, za), Vector3(side * ib, yb, zb), Vector3(side * ib, fy, zb), Vector3(side * ia, fy, za),
					Vector3(-side, 0, 0), Color(0.85, 0.85, 0.85), PAINT)
	# Boden mit Rippen, Stirnwand
	var iw := section((bz0 + bz1) * 0.5)[I_BELT].x - 0.07
	b.add_box(Transform3D(Basis(), Vector3(0, fy - 0.02, (bz0 + bz1) * 0.5)), Vector3(iw * 2.0, 0.04, bz1 - bz0), Color(0.16, 0.16, 0.17), PLASTIC)
	var rx := -iw + 0.12
	while rx < iw - 0.05:
		b.add_box(Transform3D(Basis(), Vector3(rx, fy + 0.012, (bz0 + bz1) * 0.5)), Vector3(0.05, 0.025, bz1 - bz0 - 0.04), Color(0.2, 0.2, 0.21), PLASTIC)
		rx += 0.22
	var fh := section(bz0)[I_BELT].y
	quad_dir(b, Vector3(-iw, fy, bz0), Vector3(iw, fy, bz0), Vector3(iw, fh, bz0), Vector3(-iw, fh, bz0), Vector3.BACK, Color(0.85, 0.85, 0.85), PAINT)
	# Innenseite der Ladeklappe (gehört zur Klappe)
	var t := mb("trunk")
	var th := section(bz1)[I_BELT].y
	quad_dir(t, Vector3(-iw, fy, bz1 + 0.005), Vector3(iw, fy, bz1 + 0.005), Vector3(iw, th, bz1 + 0.005), Vector3(-iw, th, bz1 + 0.005), Vector3.FORWARD,
			Color(0.85, 0.85, 0.85), PAINT)
	t.add_box(Transform3D(Basis(), Vector3(0, th + 0.01, bz1 + 0.04)), Vector3(iw * 2.0 + 0.12, 0.025, 0.09), BLACK, PLASTIC)
	it.add_box(Transform3D(Basis(), Vector3(0, fy - 0.2, (bz0 + bz1) * 0.5)), Vector3(iw * 1.6, 0.3, bz1 - bz0), DARK, UNDER)


# --------------------------------------------------------------------------------------------
# Innenraum
# --------------------------------------------------------------------------------------------

func _build_interior() -> void:
	var it := mb("interior")
	var fy: float = pr["floor_y"]
	var z0 := cab_z(0)
	var z3 := cab_z(3)
	var dash_z: float = pr["dash_z"]
	var zc := (z0 + z3) * 0.5
	var hw := _c("hw", zc) - 0.07
	var belt := belt_y(dash_z)
	# Boden (Teppich)
	var fz0 := dash_z - 0.25
	var fz1 := minf(z3, len1 - 0.3) if String(pr["trunk"]) != "deck" else float(pr["deck_z"])
	if pr.has("bed"):
		fz1 = z3 - 0.04
	it.add_box(Transform3D(Basis(), Vector3(0, fy, (fz0 + fz1) * 0.5)), Vector3(hw * 2.0, 0.03, fz1 - fz0), WHITE, CARPET)
	# Stirnwand
	it.add_box(Transform3D(Basis(), Vector3(0, (fy + belt) * 0.5, fz0)), Vector3(hw * 2.0, belt - fy, 0.03), DARK, PLASTIC)
	# Armaturenbrett: Oberteil (dunkel), Mittelteil (Innenraumfarbe), Instrumente, Bildschirm, Lüftungsdüsen
	var dz := dash_z
	var dash_h := clampf(belt - fy - 0.2, 0.2, 0.5)
	it.add_rounded_box(Transform3D(Basis(), Vector3(0, belt - 0.05, dz - 0.06)), Vector3(hw * 2.0 - 0.02, 0.14, 0.42), 0.06, DARK, PLASTIC)
	it.add_rounded_box(Transform3D(Basis(), Vector3(0, belt - 0.15, dz + 0.1)), Vector3(hw * 2.0 - 0.06, 0.1, 0.12), 0.04, WHITE, TRIM)
	it.add_box(Transform3D(Basis(), Vector3(0, belt - 0.12 - dash_h * 0.5, dz - 0.02)), Vector3(hw * 2.0 - 0.06, dash_h, 0.3), DARK, PLASTIC)
	var drv_x := float(sp["steer"].x)
	it.add_box(Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(drv_x, belt + 0.03, dz + 0.04)), Vector3(0.34, 0.12, 0.02), WHITE, SCREEN)
	it.add_box(Transform3D(Basis(Vector3.RIGHT, -0.15), Vector3(0.0, belt - 0.07, dz + 0.17)), Vector3(0.24, 0.15, 0.02), WHITE, SCREEN)
	for vx: float in [-hw + 0.18, -0.14, 0.14, hw - 0.18]:
		it.add_box(Transform3D(Basis(), Vector3(vx, belt - 0.15, dz + 0.165)), Vector3(0.12, 0.05, 0.02), BLACK, GRILLE)
	# Mittelkonsole mit Schalthebel
	var rows: Array = pr["seat_rows"]
	var cz1 := float(rows[0]) + 0.05
	it.add_rounded_box(Transform3D(Basis(), Vector3(0, fy + 0.14, (dz + 0.15 + cz1) * 0.5)), Vector3(0.24, 0.26, cz1 - dz - 0.15), 0.04, DARK, PLASTIC)
	it.add_rounded_box(Transform3D(Basis(), Vector3(0, fy + 0.28, (dz + 0.15 + cz1) * 0.5 + 0.1)), Vector3(0.2, 0.04, (cz1 - dz) * 0.5), 0.02, WHITE, TRIM)
	it.add_cylinder(Transform3D(Basis(), Vector3(0, fy + 0.27, dz + 0.42)), 0.012, 0.012, 0.14, 6, Color(0.6, 0.6, 0.62), CHROME)
	it.add_rounded_box(Transform3D(Basis(), Vector3(0, fy + 0.42, dz + 0.42)), Vector3(0.05, 0.06, 0.05), 0.02, BLACK, PLASTIC)
	# Pedale
	for px: float in [drv_x - 0.08, drv_x + 0.1]:
		it.add_box(Transform3D(Basis(Vector3.RIGHT, 0.4), Vector3(px, fy + 0.12, fz0 + 0.14)), Vector3(0.06, 0.12, 0.015), Color(0.5, 0.5, 0.52), CHROME)
	# Hutablage / Rückwand
	match String(pr["trunk"]):
		"deck":
			var dzr := float(pr["deck_z"])
			it.add_box(Transform3D(Basis(), Vector3(0, (fy + belt) * 0.5, dzr)), Vector3(hw * 2.0, belt - fy, 0.03), DARK, TRIM)
			it.add_box(Transform3D(Basis(), Vector3(0, belt - 0.03, dzr - 0.2)), Vector3(hw * 2.0, 0.03, 0.4), WHITE, TRIM)
		"hatch":
			if kind != "super":
				var hz := cab_z(3) - 0.42
				it.add_box(Transform3D(Basis(), Vector3(0, belt - 0.02, hz + 0.21)), Vector3(hw * 2.0 - 0.04, 0.02, 0.42), WHITE, TRIM)
			else:
				var ez := 0.95
				it.add_box(Transform3D(Basis(), Vector3(0, (fy + belt) * 0.5 + 0.1, ez)), Vector3(hw * 2.0, belt - fy + 0.2, 0.04), DARK, PLASTIC)
		"tailgate":
			it.add_box(Transform3D(Basis(), Vector3(0, (fy + belt) * 0.5 + 0.2, z3 - 0.05)), Vector3(hw * 2.0, belt - fy + 0.4, 0.03), WHITE, TRIM)


# --------------------------------------------------------------------------------------------
# Lichter, Grill, Kennzeichen, Spiegel, Griffe, Scheibenwischer ...
# --------------------------------------------------------------------------------------------

## Box auf einer Fläche: frame = Flächen-Ausrichtung (z = Normale), off = Versatz in diesem System
func box_on(b: MeshBuilder, frame: Transform3D, off: Vector3, size: Vector3, col: Color, mat: int, round_r := 0.0, rot := Basis()) -> void:
	var xf := Transform3D(frame.basis * rot, frame * off)
	if round_r > 0.0:
		b.add_rounded_box(xf, size, round_r, col, mat)
	else:
		b.add_box(xf, size, col, mat)


func _build_details() -> void:
	var b := mb("body")
	var hl: Dictionary = _light_layout()
	# Scheinwerfer
	for side: float in [-1.0, 1.0]:
		var lx: float = hl["hx"] * side
		var ly: float = hl["hy"]
		var fr := frame_front(lx, ly)
		var w: float = hl["hw"]
		var h: float = hl["hh"]
		box_on(b, fr, Vector3(0, 0, -0.02), Vector3(w + 0.03, h + 0.03, 0.1), BLACK, PLASTIC, minf(h * 0.4, 0.04))
		box_on(b, fr, Vector3(-side * w * 0.18, 0, 0.012), Vector3(w * 0.5, h * 0.72, 0.06), WHITE, HEAD, minf(h * 0.3, 0.03))
		box_on(b, fr, Vector3(side * w * 0.26, 0, 0.008), Vector3(w * 0.36, h * 0.62, 0.05), Color(0.8, 0.8, 0.82), CHROME, minf(h * 0.25, 0.025))
		box_on(b, fr, Vector3(0, h * 0.42, 0.018), Vector3(w * 0.92, 0.018, 0.03), WHITE, DRL)
		if kind == "super":
			box_on(b, fr, Vector3(side * w * 0.1, -h * 0.1, 0.02), Vector3(0.018, h * 0.9, 0.03), WHITE, DRL, 0.0, Basis(Vector3.BACK, side * 0.6))
		# Blinker seitlich
		var bz := float(wheel_list[0][0]) - float(wheel_list[0][3]) - 0.12
		var fs := frame_side(bz, float(hl["hy"]) - 0.05, side)
		box_on(b, fs, Vector3(0, 0, 0.0), Vector3(0.08, 0.03, 0.03), WHITE, INDICATOR, 0.01)
	# Rückleuchten
	var tl: Dictionary = _tail_layout()
	for side: float in [-1.0, 1.0]:
		var tx: float = float(tl["x"]) * side
		var fr := frame_front(tx, float(tl["y"]), true)
		var w: float = tl["w"]
		var h: float = tl["h"]
		var tpart: String = tl.get("part", "body")
		var tb := mb(tpart)
		box_on(tb, fr, Vector3(0, 0, -0.02), Vector3(w + 0.02, h + 0.02, 0.08), BLACK, PLASTIC, minf(h * 0.3, 0.03))
		box_on(tb, fr, Vector3(0, 0, 0.012), Vector3(w, h, 0.05), WHITE, TAIL, minf(h * 0.3, 0.025))
		box_on(tb, fr, Vector3(-side * w * 0.3, -h * 0.25, 0.03), Vector3(w * 0.3, h * 0.3, 0.02), WHITE, REVERSE, 0.005)
		box_on(tb, fr, Vector3(side * w * 0.3, -h * 0.25, 0.03), Vector3(w * 0.25, h * 0.25, 0.02), WHITE, INDICATOR, 0.005)
	if tl.get("bar", false):
		var fr := frame_front(0.0, float(tl["y"]), true)
		box_on(mb(String(tl.get("part", "body"))), fr, Vector3(0, 0, 0.005), Vector3(float(tl["x"]) * 2.0, 0.025, 0.03), WHITE, TAIL)
	_build_grille()
	_build_plates()
	_build_mirrors_handles()
	_build_misc()


## Lage der Scheinwerfer je Typ
func _light_layout() -> Dictionary:
	var top := _c("top", len0 + 0.12)
	match kind:
		"sports":
			return {"hx": 0.62, "hy": top - 0.06, "hw": 0.36, "hh": 0.09}
		"super":
			return {"hx": 0.66, "hy": top - 0.06, "hw": 0.36, "hh": 0.06}
		"pickup":
			return {"hx": 0.74, "hy": top - 0.17, "hw": 0.34, "hh": 0.2}
		"family":
			return {"hx": 0.64, "hy": top - 0.08, "hw": 0.36, "hh": 0.13}
	return {"hx": 0.58, "hy": top - 0.06, "hw": 0.32, "hh": 0.14}


func _tail_layout() -> Dictionary:
	var top := _c("top", len1 - 0.1)
	match kind:
		"sports":
			return {"x": 0.68, "y": top - 0.07, "w": 0.3, "h": 0.06, "bar": true}
		"super":
			return {"x": 0.72, "y": top - 0.08, "w": 0.32, "h": 0.05, "bar": true}
		"pickup":
			return {"x": 0.92, "y": top - 0.24, "w": 0.09, "h": 0.36}
		"family":
			return {"x": 0.78, "y": top - 0.2, "w": 0.14, "h": 0.32}
	return {"x": 0.7, "y": top - 0.12, "w": 0.2, "h": 0.14}


func _build_grille() -> void:
	var bf := mb("bumper_f")
	var b := mb("body")
	match kind:
		"compact":
			var fr := frame_front(0.0, _c("top", len0 + 0.1) - 0.1)
			box_on(b, fr, Vector3(0, 0, 0.0), Vector3(0.62, 0.1, 0.05), Color(0.12, 0.12, 0.13), GRILLE, 0.03)
			box_on(b, fr, Vector3(0, 0, 0.02), Vector3(0.1, 0.1, 0.03), Color(0.9, 0.9, 0.92), CHROME, 0.04)
			var fl := frame_front(0.0, 0.42)
			box_on(bf, fl, Vector3(0, 0, -0.005), Vector3(0.9, 0.14, 0.05), Color(0.1, 0.1, 0.11), GRILLE, 0.04)
		"sports":
			var fr := frame_front(0.0, 0.42)
			box_on(bf, fr, Vector3(0, 0, -0.01), Vector3(0.82, 0.2, 0.06), Color(0.12, 0.12, 0.13), GRILLE, 0.08)
			box_on(bf, fr, Vector3(0, 0, 0.012), Vector3(0.86, 0.22, 0.02), Color(0.85, 0.85, 0.87), CHROME, 0.08)
			for side: float in [-1.0, 1.0]:
				var fs := frame_front(side * 0.72, 0.32)
				box_on(bf, fs, Vector3(0, 0, -0.01), Vector3(0.24, 0.1, 0.05), Color(0.1, 0.1, 0.11), GRILLE, 0.03)
		"super":
			var fr := frame_front(0.0, 0.3)
			box_on(bf, fr, Vector3(0, 0, -0.01), Vector3(0.7, 0.1, 0.05), Color(0.1, 0.1, 0.11), GRILLE, 0.02)
			for side: float in [-1.0, 1.0]:
				var fs := frame_front(side * 0.62, 0.28)
				box_on(bf, fs, Vector3(0, 0, -0.01), Vector3(0.36, 0.16, 0.05), Color(0.1, 0.1, 0.11), GRILLE, 0.0, Basis(Vector3.BACK, side * 0.15))
		"pickup":
			var gy := _c("top", len0 + 0.1) - 0.2
			var fr := frame_front(0.0, gy)
			box_on(b, fr, Vector3(0, 0, -0.01), Vector3(1.12, 0.36, 0.06), Color(0.1, 0.1, 0.11), GRILLE, 0.02)
			box_on(b, fr, Vector3(0, 0.19, 0.02), Vector3(1.2, 0.05, 0.05), Color(0.9, 0.9, 0.92), CHROME, 0.02)
			box_on(b, fr, Vector3(0, -0.19, 0.02), Vector3(1.2, 0.05, 0.05), Color(0.9, 0.9, 0.92), CHROME, 0.02)
			for sx: float in [-1.0, 1.0]:
				box_on(b, fr, Vector3(sx * 0.58, 0, 0.02), Vector3(0.05, 0.42, 0.05), Color(0.9, 0.9, 0.92), CHROME, 0.02)
			for k in range(3):
				box_on(b, fr, Vector3(0, -0.09 + k * 0.09, 0.012), Vector3(1.1, 0.025, 0.03), Color(0.85, 0.85, 0.87), CHROME)
			box_on(b, fr, Vector3(0, 0, 0.04), Vector3(0.16, 0.16, 0.03), Color(0.95, 0.95, 0.96), CHROME, 0.06)
			box_on(b, fr, Vector3(0, 0, 0.055), Vector3(0.1, 0.1, 0.02), Color(0.9, 0.55, 0.1), PLAIN, 0.04)
			var fl := frame_front(0.0, 0.66)
			box_on(bf, fl, Vector3(0, 0, 0.0), Vector3(0.9, 0.1, 0.05), Color(0.1, 0.1, 0.11), GRILLE, 0.02)
			for side: float in [-1.0, 1.0]:
				var ff := frame_front(side * 0.72, 0.68)
				box_on(bf, ff, Vector3(0, 0, 0.0), Vector3(0.12, 0.08, 0.04), WHITE, HEAD, 0.03)
		"family":
			var fr := frame_front(0.0, _c("top", len0 + 0.1) - 0.08)
			box_on(b, fr, Vector3(0, 0, 0.0), Vector3(0.7, 0.12, 0.05), Color(0.12, 0.12, 0.13), GRILLE, 0.04)
			box_on(b, fr, Vector3(0, 0, 0.02), Vector3(0.74, 0.02, 0.03), Color(0.9, 0.9, 0.92), CHROME)
			var fl := frame_front(0.0, 0.5)
			box_on(bf, fl, Vector3(0, 0, -0.005), Vector3(1.0, 0.16, 0.05), Color(0.1, 0.1, 0.11), GRILLE, 0.05)


## Kennzeichen (Farbe.b = Position entlang des Schilds für das EU-Feld)
func plate_quad(b: MeshBuilder, frame: Transform3D, w: float, h: float) -> void:
	var o := frame.origin + frame.basis.z * 0.012
	var bx := frame.basis.x * (w * 0.5)
	var by := frame.basis.y * (h * 0.5)
	var n := frame.basis.z
	box_on(b, frame, Vector3(0, 0, 0.004), Vector3(w + 0.02, h + 0.02, 0.012), BLACK, PLASTIC)
	var base := b.verts.size()
	var cs := [Color(1, 1, 0.0), Color(1, 1, 1.0), Color(1, 1, 1.0), Color(1, 1, 0.0)]
	var ps := [o - bx - by, o + bx - by, o + bx + by, o - bx + by]
	# linke Kante (aus Sicht des Betrachters) = -x im Flächensystem, außer am Heck (gespiegelt)
	for k in range(4):
		b.add_vertex(ps[k], n, cs[k], Vector2.ZERO, Vector2(PLATE, 0.0))
	var fn: Vector3 = (ps[2] - ps[0]).cross(ps[1] - ps[0])
	if fn.dot(n) >= 0.0:
		b.indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	else:
		b.indices.append_array([base, base + 2, base + 1, base, base + 3, base + 2])


var plate_front := Transform3D()
var plate_rear := Transform3D()


func _build_plates() -> void:
	var fy := 0.44 if kind != "pickup" else 0.7
	if kind == "super":
		fy = 0.24
	if kind == "sports":
		fy = 0.28
	var fr := frame_front(0.0, fy)
	plate_front = fr
	plate_quad(mb("bumper_f"), fr, 0.52, 0.12)
	var ry := 0.56
	var rpart := "bumper_r"
	match kind:
		"compact":
			ry = 0.72
			rpart = "trunk"
		"family":
			ry = 0.86
			rpart = "trunk"
		"pickup":
			ry = 0.72
		"sports":
			ry = 0.42
		"super":
			ry = 0.4
	var rr := frame_front(0.0, ry, true)
	plate_rear = rr
	plate_rear_part = rpart
	plate_quad(mb(rpart), rr, 0.52, 0.12)


var plate_rear_part := "bumper_r"


func _build_mirrors_handles() -> void:
	var doors: Array = pr["doors"]
	for side: float in [-1.0, 1.0]:
		# Spiegel auf der Vordertür
		var d0 := float(doors[0][0])
		var mz := maxf(d0 + 0.14, cab_z(0) + 0.12)
		var by := belt_y(mz)
		var bx := section(mz)[I_BELT].x
		var di := 0 if side < 0.0 else 1
		var m := mb("mirror_%s" % ("l" if side < 0.0 else "r"))
		var base := Vector3(side * (bx - 0.02), by + 0.03, mz)
		m.add_box(Transform3D(Basis(), base + Vector3(side * 0.06, 0.03, 0.02)), Vector3(0.14, 0.04, 0.08), BLACK, PLASTIC)
		var hp := base + Vector3(side * 0.17, 0.08, 0.04)
		m.add_rounded_box(Transform3D(Basis(Vector3.UP, -side * 0.12), hp), Vector3(0.2, 0.12, 0.1), 0.045, WHITE, PAINT)
		m.add_box(Transform3D(Basis(Vector3.UP, -side * 0.12), hp + Vector3(0, 0, 0.051)), Vector3(0.17, 0.095, 0.004), WHITE, MIRROR)
		m.add_box(Transform3D(Basis(Vector3.UP, -side * 0.12), hp + Vector3(side * 0.07, -0.04, -0.03)), Vector3(0.05, 0.015, 0.04), WHITE, INDICATOR)
		frames["mirror_%s" % ("l" if side < 0.0 else "r")] = Transform3D(Basis(), base)
		mirror_door["mirror_%s" % ("l" if side < 0.0 else "r")] = di
		# Türgriffe
		var i := 0
		for d in doors:
			var hz := float(d[1]) - 0.24
			var hy := belt_y(hz) - 0.1
			var fs := frame_side(hz, hy, side)
			var dn := "door_%d" % (i * 2 + (0 if side < 0.0 else 1))
			box_on(mb(dn), fs, Vector3(0, 0, -0.004), Vector3(0.05, 0.18, 0.045), BLACK, PLASTIC, 0.015)
			box_on(mb(dn), fs, Vector3(0, 0, 0.012), Vector3(0.03, 0.15, 0.03), Color(0.9, 0.9, 0.92), CHROME if kind != "super" else PAINT, 0.012)
			i += 1


var mirror_door := {}


func _build_misc() -> void:
	var b := mb("body")
	# Scheibenwischer
	var wz := cab_z(0) + 0.04
	var wy := belt_y(wz)
	for wx: float in [-0.42, 0.18]:
		var p := Vector3(wx, top_at(wz, wx) + 0.015, wz + 0.02)
		b.add_box(Transform3D(Basis(Vector3.UP, 0.12) * Basis(Vector3.RIGHT, -0.5), p + Vector3(0.22, 0.02, 0.04)), Vector3(0.5, 0.012, 0.02), BLACK, PLASTIC)
	# Tankdeckel (rechts hinten)
	var fz := float(wheel_list[1][0]) - float(wheel_list[1][3]) - 0.18 if kind != "pickup" else float(pr["bed"][0]) + 0.3
	var fyy := belt_y(fz) - 0.1
	var fs := frame_side(fz, fyy, 1.0)
	box_on(b, fs, Vector3(0, 0, 0.002), Vector3(0.14, 0.14, 0.01), WHITE, PAINT, 0.004)
	# Logo vorne/hinten (Sonne)
	var lf := frame_front(0.0, _c("top", len0 + 0.1) - 0.05)
	if kind != "pickup":
		box_on(b, lf, Vector3(0, 0, 0.004), Vector3(0.08, 0.08, 0.012), Color(0.95, 0.95, 0.96), CHROME, 0.035)
	# dritte Bremsleuchte
	var z3 := cab_z(3)
	match kind:
		"compact", "family":
			var rz := cab_z(2) + 0.04
			var ry := roof_y(cab_z(2)) - 0.02
			mb("trunk").add_box(Transform3D(Basis(), Vector3(0, ry, rz)), Vector3(0.36, 0.03, 0.04), WHITE, TAIL)
		"pickup":
			mb("body").add_box(Transform3D(Basis(), Vector3(0, roof_y(cab_z(2)) - 0.03, z3 + 0.005)), Vector3(0.4, 0.04, 0.03), WHITE, TAIL)
			# Dach-Positionsleuchten
			for k in range(5):
				var lx := -0.3 + k * 0.15
				mb("body").add_rounded_box(Transform3D(Basis(), Vector3(lx, roof_y(-0.78) + 0.035, -0.72)), Vector3(0.07, 0.03, 0.04), 0.012, WHITE, INDICATOR)
			# Trittbretter
			for side: float in [-1.0, 1.0]:
				var x := side * (_c("hw", -0.1) + 0.12)
				b.add_rounded_box(Transform3D(Basis(), Vector3(x, 0.52, -0.1)), Vector3(0.2, 0.05, 1.9), 0.02, Color(0.1, 0.1, 0.11), PLASTIC)
				for zz: float in [-0.9, 0.7]:
					b.add_box(Transform3D(Basis(), Vector3(x - side * 0.08, 0.56, zz)), Vector3(0.06, 0.08, 0.06), BLACK, PLASTIC)
				# Kotflügelverbreiterungen
				for w in wheel_list:
					var steps := 10
					for k in range(steps):
						var a0 := PI * float(k) / steps
						var a1 := PI * float(k + 1) / steps
						var big_r: float = float(w[3]) + 0.03
						var r: float = w[2]
						var wz2: float = w[0]
						var p0 := Vector3(0, r + sin(a0) * big_r, wz2 + cos(a0) * big_r)
						var p1 := Vector3(0, r + sin(a1) * big_r, wz2 + cos(a1) * big_r)
						var xo := side * (side_at(wz2, r + big_r * 0.8) + 0.015)
						var xi := side * (side_at(wz2, r + big_r * 0.8) - 0.03)
						var out0 := Vector3(0, sin(a0), cos(a0)) * 0.07
						var out1 := Vector3(0, sin(a1), cos(a1)) * 0.07
						quad_dir(b, Vector3(xo, p0.y, p0.z), Vector3(xo, p1.y, p1.z), Vector3(xo, p1.y + out1.y, p1.z + out1.z), Vector3(xo, p0.y + out0.y, p0.z + out0.z),
								Vector3(side, 0, 0), BLACK, PLASTIC)
						quad_dir(b, Vector3(xi, p0.y, p0.z), Vector3(xo, p0.y, p0.z), Vector3(xo, p1.y, p1.z), Vector3(xi, p1.y, p1.z), -Vector3(0, sin(a0), cos(a0)), BLACK, PLASTIC)
						quad_dir(b, Vector3(xi, p0.y + out0.y, p0.z + out0.z), Vector3(xo, p0.y + out0.y, p0.z + out0.z), Vector3(xo, p1.y + out1.y, p1.z + out1.z),
								Vector3(xi, p1.y + out1.y, p1.z + out1.z), Vector3(0, sin(a0), cos(a0)), BLACK, PLASTIC)
		"super":
			# seitliche Lufteinlässe vor den Hinterrädern
			for side: float in [-1.0, 1.0]:
				var iz := float(wheel_list[1][0]) - float(wheel_list[1][3]) - 0.32
				var fsi := frame_side(iz, 0.6, side)
				box_on(b, fsi, Vector3(0, 0, -0.02), Vector3(0.5, 0.22, 0.06), Color(0.08, 0.08, 0.09), GRILLE, 0.0, Basis(Vector3.BACK, -0.25))
				box_on(b, fsi, Vector3(0.0, 0.13, 0.01), Vector3(0.56, 0.03, 0.03), WHITE, PAINT, 0.0, Basis(Vector3.BACK, -0.25))
			# Lamellen auf der Motorabdeckung
			var t := mb("trunk")
			var zz := cab_z(2) + 0.5
			while zz < cab_z(3) - 0.15:
				var gs := gsection(zz)
				var yy := gs[G - 1].y
				t.add_box(Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0, yy + 0.012, zz)), Vector3(0.8, 0.012, 0.06), BLACK, PLASTIC)
				zz += 0.11
		"sports":
			# Kiemen hinter den Vorderrädern
			for side: float in [-1.0, 1.0]:
				var vz := float(wheel_list[0][0]) + float(wheel_list[0][3]) + 0.14
				var fsv := frame_side(vz, 0.55, side)
				for k in range(3):
					box_on(b, fsv, Vector3(0, -0.06 + k * 0.06, -0.005), Vector3(0.22, 0.02, 0.03), BLACK, PLASTIC, 0.0, Basis(Vector3.BACK, 0.2))
		"family":
			# Dachreling
			for side: float in [-1.0, 1.0]:
				var x := side * 0.66
				var rz0 := cab_z(1) + 0.15
				var rz1 := cab_z(2) - 0.1
				var ry := roof_y((rz0 + rz1) * 0.5) + 0.09
				b.add_rounded_box(Transform3D(Basis(), Vector3(x, ry, (rz0 + rz1) * 0.5)), Vector3(0.04, 0.035, rz1 - rz0), 0.015, Color(0.7, 0.72, 0.75), CHROME)
				for zz: float in [rz0 + 0.05, (rz0 + rz1) * 0.5, rz1 - 0.05]:
					b.add_box(Transform3D(Basis(), Vector3(x, roof_y(zz) + 0.045, zz)), Vector3(0.035, 0.08, 0.06), BLACK, PLASTIC)
	# Antenne
	if kind == "compact" or kind == "family":
		var az := cab_z(2) - 0.15
		b.add_cylinder(Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0, roof_y(az) + 0.02, az)), 0.008, 0.004, 0.22, 5, BLACK, PLASTIC)


# ============================================================================================
# Lokale Systeme der beweglichen Teile
# ============================================================================================

func _compute_frames() -> void:
	frames["body"] = Transform3D()
	frames["glass"] = Transform3D()
	frames["interior"] = Transform3D()
	frames["under"] = Transform3D()
	var i := 0
	for d in pr["doors"]:
		for side: float in [-1.0, 1.0]:
			var dz := float(d[0])
			var s := section(dz + 0.02)
			var hx := side * s[6].x
			var idx := i * 2 + (0 if side < 0.0 else 1)
			frames["door_%d" % idx] = Transform3D(Basis(), Vector3(hx, s[I_ROCKER].y, dz))
			frames["door_glass_%d" % idx] = frames["door_%d" % idx]
		i += 1
	var hood: Array = pr["hood"]
	frames["hood"] = Transform3D(Basis(), Vector3(0, belt_y(float(hood[1])), float(hood[1])))
	match String(pr["trunk"]):
		"hatch":
			frames["trunk"] = Transform3D(Basis(), Vector3(0, roof_y(cab_z(2)), cab_z(2)))
		"deck":
			var dz := float(pr["deck_z"])
			frames["trunk"] = Transform3D(Basis(), Vector3(0, top_at(dz, 0.0), dz))
		"tailgate":
			frames["trunk"] = Transform3D(Basis(), Vector3(0, float(pr["bumper_r"][1]), len1))
	frames["trunk_glass"] = frames["trunk"]
	frames["bumper_f"] = Transform3D(Basis(), Vector3(0, 0.4, len0 + 0.2))
	frames["bumper_r"] = Transform3D(Basis(), Vector3(0, 0.4, len1 - 0.2))


## Teil in sein lokales System umrechnen; Auto-Position in UV/UV2.y speichern.
static func finish_builder(b: MeshBuilder, frame: Transform3D) -> MeshBuilder:
	var inv := frame.affine_inverse()
	var nb := inv.basis
	for i in range(b.verts.size()):
		var v := b.verts[i]
		b.uvs[i] = Vector2(v.x, v.z)
		b.uv2s[i] = Vector2(b.uv2s[i].x, v.y)
		b.verts[i] = inv * v
		b.normals[i] = (nb * b.normals[i]).normalized()
	return b


## Alle Teile als Meshes (lokal) + Systeme
func commit_all() -> Dictionary:
	var out := {}
	for name in parts:
		var b: MeshBuilder = parts[name]
		if b.is_empty():
			continue
		var fr: Transform3D = frames.get(name, Transform3D())
		finish_builder(b, fr)
		out[name] = b.commit()
	return out


# ============================================================================================
# Detailstufe für entfernte Autos (ein Mesh)
# ============================================================================================

func build_lod() -> ArrayMesh:
	var lod := MeshBuilder.new()
	var idx := [0, 2, 4, 6, 8, 10, 12, 15]
	var zs: Array[float] = []
	var z := len0
	while z < len1:
		zs.append(z)
		z += 0.3
	zs.append(len1)
	for w in wheel_list:
		for k in range(-3, 4):
			zs.append(float(w[0]) + float(w[3]) * 0.99 * sin(PI * 0.5 * k / 3.0))
		zs.append(float(w[0]) - float(w[3]) - 0.01)
		zs.append(float(w[0]) + float(w[3]) + 0.01)
	zs.sort()
	var secs: Array = []
	for zz in zs:
		secs.append(section(zz))
	for s in range(zs.size() - 1):
		var a: PackedVector2Array = secs[s]
		var b: PackedVector2Array = secs[s + 1]
		for k in range(idx.size() - 1):
			var i0: int = idx[k]
			var i1: int = idx[k + 1]
			var mat := UNDER if i0 < 2 else PAINT
			for side: float in [-1.0, 1.0]:
				var p0 := Vector3(side * a[i0].x, a[i0].y, zs[s])
				var p1 := Vector3(side * a[i1].x, a[i1].y, zs[s])
				var p2 := Vector3(side * b[i1].x, b[i1].y, zs[s + 1])
				var p3 := Vector3(side * b[i0].x, b[i0].y, zs[s + 1])
				var want := Vector3(side * (a[i0].x + a[i1].x), (a[i0].y + a[i1].y) * 0.5 - (a[0].y + a[15].y) * 0.5, 0.0)
				quad_dir(lod, p0, p1, p2, p3, want, WHITE, mat)
	for front: bool in [true, false]:
		var s: PackedVector2Array = secs[0] if front else secs[secs.size() - 1]
		var zz := zs[0] if front else zs[zs.size() - 1]
		for k in range(idx.size() - 1):
			var i0: int = idx[k]
			var i1: int = idx[k + 1]
			quad_dir(lod, Vector3(-s[i0].x, s[i0].y, zz), Vector3(s[i0].x, s[i0].y, zz), Vector3(s[i1].x, s[i1].y, zz), Vector3(-s[i1].x, s[i1].y, zz),
					Vector3(0, 0, -1 if front else 1), WHITE, PAINT)
	# Kabine grob
	var gidx := [0, 3, 5, 7, 10]
	var gz: Array[float] = []
	for k in range(4):
		gz.append(lerpf(cab_z(0), cab_z(1), float(k) / 3.0))
	gz.append(lerpf(cab_z(1), cab_z(2), 0.5))
	for k in range(4):
		gz.append(lerpf(cab_z(2), cab_z(3), float(k) / 3.0))
	for s in range(gz.size() - 1):
		var a := gsection(gz[s])
		var b := gsection(gz[s + 1])
		for k in range(gidx.size() - 1):
			var i0: int = gidx[k]
			var i1: int = gidx[k + 1]
			var mid := (gz[s] + gz[s + 1]) * 0.5
			var mat := DARKGLASS
			if k >= 2 and mid > cab_z(1) and mid < cab_z(2):
				mat = PAINT
			elif k == 1:
				mat = PAINT if (mid < cab_z(1) or mid > cab_z(2)) else PLASTIC
			for side: float in [-1.0, 1.0]:
				var p0 := Vector3(side * a[i0].x, a[i0].y, gz[s])
				var p1 := Vector3(side * a[i1].x, a[i1].y, gz[s])
				var p2 := Vector3(side * b[i1].x, b[i1].y, gz[s + 1])
				var p3 := Vector3(side * b[i0].x, b[i0].y, gz[s + 1])
				quad_dir(lod, p0, p1, p2, p3, Vector3(side * 0.6, 1.0, 0.0), WHITE, mat)
	# Lichter
	var hl := _light_layout()
	for side: float in [-1.0, 1.0]:
		var fr := frame_front(side * float(hl["hx"]), float(hl["hy"]))
		box_on(lod, fr, Vector3(0, 0, 0.0), Vector3(float(hl["hw"]), float(hl["hh"]), 0.04), WHITE, HEAD)
		var tl := _tail_layout()
		var rr := frame_front(side * float(tl["x"]), float(tl["y"]), true)
		box_on(lod, rr, Vector3(0, 0, 0.0), Vector3(float(tl["w"]), float(tl["h"]), 0.04), WHITE, TAIL)
	# Räder
	var to_x := Basis(Vector3.BACK, PI * 0.5)
	var r: float = sp["wheel_r"]
	var ww: float = sp["wheel_w"]
	for wp: Vector3 in sp["wheels"]:
		var p := wp + Vector3(0, r, 0)
		lod.add_cylinder(Transform3D(to_x, p + Vector3(ww * 0.5, 0, 0)), r, r, ww, 10, Color(0.1, 0.1, 0.1), PLAIN, 0.0, true, true)
		lod.add_cylinder(Transform3D(to_x, p + Vector3(signf(wp.x) * (ww * 0.5 + 0.004), 0, 0)), r * 0.62, r * 0.62, 0.01, 8, Color(0.75, 0.75, 0.77), PLAIN, 0.0, true, true)
	finish_builder(lod, Transform3D())
	return lod.commit()
