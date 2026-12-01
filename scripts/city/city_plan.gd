class_name CityPlan
extends RefCounted
## Planungsphase der Stadt (reine Daten, thread-sicher):
## Straßennetz backen, Straßen in ein Geländeraster eintragen, Grundstücke/Gebäude platzieren,
## Gelände an Straßen und Grundstücke anpassen. Seit v0.3 mit Strandviertel, Hafen und Strand.

const CELL := 2.5                       ## Rasterweite des Geländes (m)
const NX := 240                         ## Zellen in x-Richtung (600 m)
const NZ := 360                         ## Zellen in z-Richtung (900 m, bis ins flache Meer)
const ORIGIN := -300.0                  ## linke/obere Ecke (x und z)
const BLEND_ROAD := 13.0                ## Übergang Straße -> natürliches Gelände (m)
const BLEND_PLOT := 9.0

var noise: FastNoiseLite
var net: RoadNetwork
var rng := RandomNumberGenerator.new()

## Raster (NX+1) x (NZ+1) Eckpunkte
var road_e := PackedFloat32Array()      ## Abstand außerhalb des Straßenkerns (Fahrbahn+Gehweg), negativ = innen
var road_y := PackedFloat32Array()      ## Fahrbahnhöhe der nächsten Straße
var plot_e := PackedFloat32Array()
var plot_y := PackedFloat32Array()
var heights := PackedFloat32Array()     ## endgültige Geländehöhen

var buildings: Array[Dictionary] = []
var parking_spots: Array[Dictionary] = []   ## {"pos": Vector3, "yaw": float, "home": bool, "car": String (bevorzugter Typ)}
var home: Dictionary = {}
var neighbor_home: Dictionary = {}          ## Haus der Nachbarsfamilie (Kontakte)
var spawn_position := Vector3(0, 0, 14)
var spawn_yaw := 0.0
var neighbor_spawn := Vector3.ZERO
var neighbor_spawn_yaw := 0.0

## Strandviertel
var harbor: Dictionary = {}                 ## Gebäude-Eintrag des Yachthafens
var piers: Array[Dictionary] = []           ## {"x", "z0", "z1", "w", "y"}
var jetski_dock := {}                       ## {"rect": Rect2 (x, z), "y": float}
var boat_spots: Array[Dictionary] = []      ## {"kind": "yacht"/"jetski", "pos": Vector3, "yaw": float, "where": String}
var beach_items: Array[Dictionary] = []     ## Liegen, Schirme, Handtücher, Türme ... {"type", "pos", "yaw", "col"}
var beach_guests: Array[Dictionary] = []    ## Badegäste {"pose", "pos", "yaw", "seed", ...}
var extra_ped_paths: Array[PackedVector3Array] = []   ## zusätzliche Fußwege (Promenaden)
var workshops: Array[Dictionary] = []       ## Werkstattgaragen (Gebäude-Einträge)


func _init() -> void:
	noise = CityLayout.make_noise()
	rng.seed = 20261130


func natural(x: float, z: float) -> float:
	return CityLayout.natural_height(x, z, noise)


func generate() -> void:
	net = CityLayout.build_network()
	net.bake(natural)
	_rasterize_roads()
	_place_special_sites()
	_place_lots()
	_place_workshops()
	_choose_home()
	_choose_neighbor_home()
	_rasterize_plots()
	_compute_heights()
	_plan_beach()
	_plan_paths()


# ============================================================================================
# Raster-Hilfen
# ============================================================================================

func idx(i: int, j: int) -> int:
	return j * (NX + 1) + i


func vx(i: int) -> float:
	return ORIGIN + i * CELL


func vz(j: int) -> float:
	return ORIGIN + j * CELL


func _range_x(x0: float, x1: float) -> Vector2i:
	return Vector2i(clampi(int(floor((x0 - ORIGIN) / CELL)), 0, NX), clampi(int(ceil((x1 - ORIGIN) / CELL)), 0, NX))


func _range_z(z0: float, z1: float) -> Vector2i:
	return Vector2i(clampi(int(floor((z0 - ORIGIN) / CELL)), 0, NZ), clampi(int(ceil((z1 - ORIGIN) / CELL)), 0, NZ))


## Bilinear interpoliert aus einem Raster.
func sample(arr: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x - ORIGIN) / CELL, 0.0, NX - 0.001)
	var fz := clampf((z - ORIGIN) / CELL, 0.0, NZ - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := lerpf(arr[idx(i, j)], arr[idx(i + 1, j)], tx)
	var b := lerpf(arr[idx(i, j + 1)], arr[idx(i + 1, j + 1)], tx)
	return lerpf(a, b, tz)


## Liegt der Punkt im Detailgelände?
static func in_grid(x: float, z: float) -> bool:
	return x >= ORIGIN and x <= ORIGIN + NX * CELL and z >= ORIGIN and z <= ORIGIN + NZ * CELL


## Geländehöhe (endgültig) an beliebiger Stelle (außerhalb des Rasters: natürliche Höhe).
func height_at(x: float, z: float) -> float:
	if not in_grid(x, z):
		return natural(x, z)
	return sample(heights, x, z)


## Abstand zum nächsten Straßenkern (Fahrbahn + Gehweg), negativ = auf Straße/Gehweg.
func road_clearance(x: float, z: float) -> float:
	if not in_grid(x, z):
		return 1e9
	return sample(road_e, x, z)


# ============================================================================================
# Straßen ins Raster
# ============================================================================================

func _rasterize_roads() -> void:
	var count := (NX + 1) * (NZ + 1)
	road_e.resize(count)
	road_y.resize(count)
	road_e.fill(1e9)
	road_y.fill(0.0)
	for e in net.edges:
		var core := e.core()
		var reach := core + BLEND_ROAD
		for k in range(e.pts.size() - 1):
			_raster_segment(e.pts[k], e.pts[k + 1], core, reach)
	for n in net.nodes:
		if n.turnaround > 0.0 and not n.mouths.is_empty():
			var m: Dictionary = n.mouths[0]
			var y: float = (m["c"] as Vector3).y
			var core2: float = n.turnaround + float(m["sw"])
			_raster_disc(n.pos, y, core2, core2 + BLEND_ROAD)


func _raster_segment(p0: Vector3, p1: Vector3, core: float, reach: float) -> void:
	var ri := _range_x(minf(p0.x, p1.x) - reach, maxf(p0.x, p1.x) + reach)
	var rj := _range_z(minf(p0.z, p1.z) - reach, maxf(p0.z, p1.z) + reach)
	var ax := p0.x
	var az := p0.z
	var abx := p1.x - p0.x
	var abz := p1.z - p0.z
	var l2 := maxf(abx * abx + abz * abz, 1e-9)
	var reach2 := reach * reach
	for j in range(rj.x, rj.y + 1):
		var z := ORIGIN + j * CELL
		var row := j * (NX + 1)
		for i in range(ri.x, ri.y + 1):
			var x := ORIGIN + i * CELL
			var t := clampf(((x - ax) * abx + (z - az) * abz) / l2, 0.0, 1.0)
			var dx := x - (ax + abx * t)
			var dz := z - (az + abz * t)
			var d2 := dx * dx + dz * dz
			if d2 > reach2:
				continue
			var ev := sqrt(d2) - core
			var id := row + i
			if ev < road_e[id]:
				road_e[id] = ev
				road_y[id] = lerpf(p0.y, p1.y, t)


func _raster_disc(c: Vector3, y: float, core: float, reach: float) -> void:
	var ri := _range_x(c.x - reach, c.x + reach)
	var rj := _range_z(c.z - reach, c.z + reach)
	for j in range(rj.x, rj.y + 1):
		for i in range(ri.x, ri.y + 1):
			var d := Vector2(vx(i) - c.x, vz(j) - c.z).length()
			var ev := d - core
			var id := idx(i, j)
			if ev < road_e[id]:
				road_e[id] = ev
				road_y[id] = y


# ============================================================================================
# Grundstücke & Gebäude
# ============================================================================================

## Ecken eines Gebäudes (oder Rechtecks) als Vector2 (x, z).
func footprint_corners(b: Dictionary, margin := 0.0) -> Array[Vector2]:
	return rect_corners(b["pos"], b["yaw"], b["w"] + margin * 2.0, b["d"] + margin * 2.0)


static func rect_corners(pos: Vector3, yaw: float, w: float, d: float) -> Array[Vector2]:
	var ax := Vector2(cos(yaw), -sin(yaw)) * (w * 0.5)      # lokale +x-Achse
	var az := Vector2(sin(yaw), cos(yaw)) * (d * 0.5)       # lokale +z-Achse (Front)
	var c := Vector2(pos.x, pos.z)
	return [c - ax - az, c + ax - az, c + ax + az, c - ax + az]


static func _rects_overlap(a: Array[Vector2], b: Array[Vector2]) -> bool:
	for poly: Array in [a, b]:
		for i in range(4):
			var p1: Vector2 = poly[i]
			var p2: Vector2 = poly[(i + 1) % 4]
			var axis := Vector2(-(p2.y - p1.y), p2.x - p1.x)
			var amin := INF
			var amax := -INF
			for p in a:
				var v := axis.dot(p)
				amin = minf(amin, v)
				amax = maxf(amax, v)
			var bmin := INF
			var bmax := -INF
			for p in b:
				var v := axis.dot(p)
				bmin = minf(bmin, v)
				bmax = maxf(bmax, v)
			if amax < bmin or bmax < amin:
				return false
	return true


## Prüft Rechteck auf freie Fläche (keine Straße, keine Gebäude, Hangneigung begrenzt).
func _area_free(pos: Vector3, yaw: float, w: float, d: float, min_clear: float, max_slope_h: float, gap: float) -> bool:
	var corners := rect_corners(pos, yaw, w, d)
	for c in corners:
		if c.x < CityLayout.X_MIN + 25.0 or c.x > CityLayout.X_MAX - 25.0 or c.y < CityLayout.Z_MIN + 25.0:
			return false
		# Kein Bauland südlich des Ozean-Boulevards (Strand, Hafen, Meer)
		if c.y > CityLayout.BOULEVARD_Z - 6.0:
			return false
	# Rasterpunkte im Rechteck prüfen
	var ax := Vector3(cos(yaw), 0, -sin(yaw))
	var az := Vector3(sin(yaw), 0, cos(yaw))
	var hmin := INF
	var hmax := -INF
	var nx := maxi(2, int(ceil(w / 2.0)))
	var nz := maxi(2, int(ceil(d / 2.0)))
	for a in range(nx + 1):
		for b in range(nz + 1):
			var p := pos + ax * (w * (float(a) / nx - 0.5)) + az * (d * (float(b) / nz - 0.5))
			if road_clearance(p.x, p.z) < min_clear:
				return false
			var h := natural(p.x, p.z)
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
	if hmax - hmin > max_slope_h:
		return false
	var grown := rect_corners(pos, yaw, w + gap, d + gap)
	var reach := (maxf(w, d) + gap) * 0.75
	for other in buildings:
		# schneller Vorfilter (ändert das Ergebnis nicht)
		var op: Vector3 = other["plot_pos"]
		var om: float = maxf(float(other["plot_w"]), float(other["plot_d"])) * 0.75
		if absf(op.x - pos.x) > reach + om or absf(op.z - pos.z) > reach + om:
			continue
		if _rects_overlap(grown, rect_corners(other["plot_pos"], other["yaw"], other["plot_w"], other["plot_d"])):
			return false
	return true


func _place_special_sites() -> void:
	for site in CityLayout.special_sites():
		var p2: Vector2 = site["pos"]
		var size: Vector2 = site["size"]
		var yaw := deg_to_rad(site["yaw"])
		var pos := Vector3(p2.x, 0.0, p2.y)
		# Höhe: Straßenhöhe in der Nähe (+ Bordstein)
		var near := net.nearest(pos)
		var y: float = (near["point"] as Vector3).y + RoadNetwork.CURB_H if not near.is_empty() else natural(p2.x, p2.y)
		pos.y = y
		var kind: String = site["type"]
		var margin := 0.0 if kind == "harbor" or kind == "promenade" else 2.0
		var b := {"type": kind, "pos": pos, "yaw": yaw, "w": size.x, "d": size.y, "y": y, "zone": "special",
			"plot_pos": pos, "plot_w": size.x + margin, "plot_d": size.y + margin, "seed": rng.randi(), "floors": 1}
		buildings.append(b)
		match kind:
			"parking":
				_add_parking_lot_spots(b)
			"promenade":
				_add_promenade_shops(b)
			"harbor":
				harbor = b
				_plan_harbor(b)


func _add_parking_lot_spots(b: Dictionary) -> void:
	# Zwei Reihen Parkbuchten (2,7 m breit, 5 m tief) entlang der langen Seiten
	var pos: Vector3 = b["pos"]
	var yaw: float = b["yaw"]
	var ax := Vector3(cos(yaw), 0, -sin(yaw))
	var az := Vector3(sin(yaw), 0, cos(yaw))
	var w: float = b["w"]
	var d: float = b["d"]
	var bays := int((w - 4.0) / 2.7)
	b["bays"] = bays
	for row: float in [-1.0, 1.0]:
		for k in range(bays):
			if rng.randf() < 0.42:
				continue
			var x := -((bays - 1) * 2.7) * 0.5 + k * 2.7
			var z: float = row * (d * 0.5 - 2.6)
			var p := pos + ax * x + az * z
			var car_yaw := yaw + (0.0 if row > 0.0 else PI)
			parking_spots.append({"pos": Vector3(p.x, pos.y, p.z), "yaw": car_yaw, "home": false})


## Läden zu beiden Seiten der Palmenpromenade (Fronten zur Fußgängerzone, Türen betretbar).
func _add_promenade_shops(site: Dictionary) -> void:
	var y: float = site["y"]
	var x0 := CityLayout.MALL_X0 + 1.5
	var x1 := CityLayout.MALL_X1 - 1.5
	for row in range(2):
		var x := x0
		var guard := 0
		while x < x1 - 9.0 and guard < 30:
			guard += 1
			var w := minf(rng.randf_range(13.0, 19.0), x1 - x)
			if x1 - (x + w) < 9.0:
				w = x1 - x
			var d := rng.randf_range(14.0, 17.5)
			var cx := x + w * 0.5
			var yaw := 0.0 if row == 0 else PI
			var cz := CityLayout.MALL_Z0 - 0.4 - d * 0.5 if row == 0 else CityLayout.MALL_Z1 + 0.4 + d * 0.5
			var pos := Vector3(cx, y, cz)
			var b := {"type": "shop", "style": "deco", "pos": pos, "yaw": yaw, "w": w - 1.2, "d": d, "y": y, "zone": "promenade",
				"plot_pos": pos, "plot_w": w, "plot_d": d + 0.8, "seed": rng.randi(), "floors": rng.randi_range(2, 3),
				"road_name": "Palmenpromenade"}
			buildings.append(b)
			x += w + 0.6


## Yachthafen: Stege, Liegeplätze der Yachten, Jetski-Steg, Parkplätze auf dem Kai.
func _plan_harbor(b: Dictionary) -> void:
	var y: float = b["y"]
	var q := CityLayout.QUAY_Z
	for px: float in [-282.0, -248.0, -214.0, -180.0]:
		piers.append({"x": px, "z0": q - 0.5, "z1": q + 74.0, "w": 3.2, "y": y - 0.2})
	# Liegeplätze (Bug zeigt aufs Meer = Süden)
	var berths := [[-248.0 + 5.4, q + 22.0], [-214.0 - 5.4, q + 30.0], [-214.0 + 5.4, q + 50.0], [-180.0 - 5.4, q + 20.0]]
	for be in berths:
		boat_spots.append({"kind": "yacht", "pos": Vector3(be[0], CityLayout.SEA_LEVEL, be[1]), "yaw": PI, "where": "harbor"})
	# Schwimmsteg für Jetskis am Ostende des Hafens (mit Rampe vom Kai)
	jetski_dock = {"rect": Rect2(-171.0, q + 1.1, 14.0, 3.6), "y": CityLayout.SEA_LEVEL + 0.45}
	for k in range(3):
		boat_spots.append({"kind": "jetski", "pos": Vector3(-168.5 + k * 4.5, CityLayout.SEA_LEVEL, q + 7.2), "yaw": PI, "where": "harbor"})
	# Parkplätze entlang der Nordseite des Kais (Pickups, Sportwagen)
	for k in range(22):
		if rng.randf() < 0.35:
			continue
		var x := -290.0 + k * 2.8
		if x > -205.0 and x < -178.0:
			continue     # Einfahrt / Hafenmeisterei
		parking_spots.append({"pos": Vector3(x, y, 405.5), "yaw": 0.0, "home": false,
			"car": "pickup" if rng.randf() < 0.45 else ("sports" if rng.randf() < 0.5 else "")})


const ZONES := {
	"shop": {"lot": [13.0, 19.0], "gap_side": 0.0, "depth": [12.0, 15.0], "setback": 0.3, "floors": [2, 4], "slope": 2.5},
	"apt": {"lot": [19.0, 25.0], "gap_side": 5.0, "depth": [11.0, 13.0], "setback": 3.5, "floors": [3, 5], "slope": 2.5},
	"house": {"lot": [21.0, 25.0], "gap_side": 10.0, "depth": [8.2, 9.2], "setback": 6.0, "floors": [1, 1], "slope": 3.0},
	"villa": {"lot": [27.0, 33.0], "gap_side": 13.0, "depth": [10.0, 11.5], "setback": 7.0, "floors": [1, 1], "slope": 4.5},
	# Strandviertel
	"coast_house": {"lot": [21.0, 25.0], "gap_side": 10.0, "depth": [8.2, 9.2], "setback": 6.0, "floors": [1, 1], "slope": 3.0},
	"deco": {"lot": [17.0, 23.0], "gap_side": 1.2, "depth": [12.0, 14.5], "setback": 4.5, "floors": [3, 4], "slope": 3.0},
	"deco_shop": {"lot": [13.0, 18.0], "gap_side": 0.0, "depth": [11.0, 13.5], "setback": 0.3, "floors": [2, 3], "slope": 3.0},
	"tower": {"lot": [27.0, 34.0], "gap_side": 9.0, "depth": [15.0, 18.0], "setback": 6.5, "floors": [6, 10], "slope": 3.0},
}
## Zone -> [Gebäudetyp, Stil]
const ZONE_TYPES := {
	"shop": ["shop", ""], "apt": ["apt", ""], "house": ["house", ""], "villa": ["villa", ""],
	"coast_house": ["house", "coastal"], "deco": ["deco", ""], "deco_shop": ["shop", "deco"], "tower": ["tower", ""],
}


func _place_lots() -> void:
	for e in net.edges:
		if e.zone_left != "" and ZONES.has(e.zone_left):
			_place_lots_on_side(e, -1.0, e.zone_left)
		if e.zone_right != "" and ZONES.has(e.zone_right):
			_place_lots_on_side(e, 1.0, e.zone_right)


func _place_lots_on_side(e: RoadNetwork.REdge, side: float, zone: String) -> void:
	var spec: Dictionary = ZONES[zone]
	var btype: String = ZONE_TYPES[zone][0]
	var style: String = ZONE_TYPES[zone][1]
	var shoplike := btype == "shop"
	var s := e.trim_a + (3.0 if shoplike else 5.0)
	var s_end := e.length - e.trim_b - (3.0 if shoplike else 5.0)
	var tries := 0
	while s < s_end and tries < 200:
		tries += 1
		var lot_w := rng.randf_range(spec["lot"][0], spec["lot"][1])
		if s + lot_w > s_end:
			lot_w = s_end - s
			if lot_w < float(spec["lot"][0]) * 0.8:
				break
		var bw: float = lot_w - float(spec["gap_side"])
		var bd := rng.randf_range(spec["depth"][0], spec["depth"][1])
		var setback: float = spec["setback"]
		var s_mid := s + lot_w * 0.5
		var c := net.point_at(e, s_mid)
		var t := net.tangent_at(e, s_mid)
		var r := RoadNetwork.right_of(t) * side
		var edge_dist := e.half_width + e.sidewalk
		var center := c + r * (edge_dist + setback + bd * 0.5)
		var front := -r
		var yaw := atan2(front.x, front.z)
		var y := c.y + RoadNetwork.CURB_H
		# Grundstück: vom Gehweg bis 3 m hinter das Haus
		var plot_d := setback + bd + (1.8 if not shoplike else 0.0)
		var plot_pos := c + r * (edge_dist + plot_d * 0.5)
		var plot_w := lot_w - (0.6 if not shoplike else 0.0)
		var ok := _area_free(center, yaw, bw, bd, 0.05 if shoplike else 0.4, spec["slope"], -0.3 if shoplike else 0.6)
		if ok and not shoplike:
			ok = _area_free(plot_pos, yaw, plot_w, plot_d - 0.8, -0.2, float(spec["slope"]) + 1.0, -0.2) or btype == "apt" or btype == "deco"
		if not ok:
			s += 3.0
			continue
		center.y = y
		plot_pos.y = y
		var floors := rng.randi_range(spec["floors"][0], spec["floors"][1])
		var b := {"type": btype, "pos": center, "yaw": yaw, "w": bw, "d": bd, "y": y, "zone": zone,
			"plot_pos": plot_pos, "plot_w": plot_w, "plot_d": plot_d, "seed": rng.randi(), "floors": floors,
			"edge": e.id, "s": s_mid, "side": side, "setback": setback, "road_name": e.name}
		if style != "":
			b["style"] = style
		if btype == "house" or btype == "villa":
			_add_driveway(b)
		buildings.append(b)
		s += lot_w


## Einfahrt neben dem Haus (Seite mit genug Platz), evtl. mit geparktem Auto.
func _add_driveway(b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var plot_w: float = b["plot_w"]
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	var x := side * (w * 0.5 + 2.4)
	if absf(x) + 1.6 > plot_w * 0.5:
		return
	var setback: float = b["setback"]
	b["drive_x"] = x
	b["drive_len"] = setback + d * 0.6
	var yaw: float = b["yaw"]
	var ax := Vector3(cos(yaw), 0, -sin(yaw))
	var az := Vector3(sin(yaw), 0, cos(yaw))
	var pos: Vector3 = b["pos"]
	# Auto: in der Einfahrt, Front zur Straße
	if rng.randf() < 0.62:
		var p := pos + ax * x + az * (d * 0.5 - 1.2)
		b["drive_car"] = parking_spots.size()
		var pref := ""
		if b.get("style", "") == "coastal":
			pref = "family" if rng.randf() < 0.45 else ("sports" if rng.randf() < 0.3 else "")
		elif String(b["type"]) == "villa":
			pref = "sports" if rng.randf() < 0.5 else "family"
		parking_spots.append({"pos": Vector3(p.x, pos.y, p.z), "yaw": yaw + PI, "home": false, "car": pref})


## Werkstattgaragen in der Stadt verteilt: je Wunsch [Straße, Zielpunkt, Name] den freien Platz am
## Straßenrand suchen, der dem Zielpunkt am nächsten liegt (Tor zur Straße, Vorplatz bis zum Gehweg).
const WORKSHOP_WISHES := [
	["Ringstraße", Vector2(-200, 125), "Schrauber-Werkstatt West"],
	["Ringstraße", Vector2(176, 92), "Tuning-Werk Ost"],
	["Ringstraße", Vector2(-40, 158), "Garage am Südring"],
	["Leuchtturmweg", Vector2(250, 330), "Strand-Garage"],
	["Ringstraße", Vector2(-190, -95), "Bergwerkstatt Nord"],
]


func _place_workshops() -> void:
	var w := Workshop.W
	var d := Workshop.D
	var apron := Workshop.APRON
	for wish in WORKSHOP_WISHES:
		var target: Vector2 = wish[1]
		var best := {}
		var best_d := INF
		for e in net.edges:
			if e.name != wish[0]:
				continue
			var s := e.trim_a + 14.0
			while s < e.length - e.trim_b - 14.0:
				var c := net.point_at(e, s)
				var dist := Vector2(c.x, c.z).distance_to(target)
				if dist > 80.0 or dist > best_d:
					s += 3.0
					continue
				var t := net.tangent_at(e, s)
				for side: float in [-1.0, 1.0]:
					var r := RoadNetwork.right_of(t) * side
					var edge_dist := e.half_width + e.sidewalk
					var plot_d := apron + d + 1.0
					var center := c + r * (edge_dist + apron + d * 0.5)
					var plot_pos := c + r * (edge_dist + plot_d * 0.5)
					var front := -r
					var yaw := atan2(front.x, front.z)
					if not _area_free(center, yaw, w + 1.0, d + 0.6, 0.4, 3.2, 1.0):
						continue
					if not _area_free(plot_pos, yaw, w + 2.0, plot_d, -0.2, 3.6, 0.6):
						continue
					var y := c.y + RoadNetwork.CURB_H
					center.y = y
					plot_pos.y = y
					best_d = dist
					best = {"type": "workshop", "pos": center, "yaw": yaw, "w": w, "d": d, "y": y, "zone": "special",
						"plot_pos": plot_pos, "plot_w": w + 2.0, "plot_d": plot_d, "seed": rng.randi(), "floors": 1,
						"name": wish[2], "road_name": e.name, "edge": e.id, "s": s}
				s += 3.0
		if not best.is_empty():
			buildings.append(best)
			workshops.append(best)


func _choose_home() -> void:
	var best := -1
	var best_d := INF
	var target := Vector2(92.0, -14.0)
	for i in range(buildings.size()):
		var b := buildings[i]
		if b["type"] != "house" or not b.has("drive_x") or b.get("style", "") == "coastal":
			continue
		var p: Vector3 = b["pos"]
		var dd := Vector2(p.x, p.z).distance_to(target)
		if dd < best_d:
			best_d = dd
			best = i
	if best < 0:
		return
	home = buildings[best]
	home["home"] = true
	var yaw: float = home["yaw"]
	var ax := Vector3(cos(yaw), 0, -sin(yaw))
	var az := Vector3(sin(yaw), 0, cos(yaw))
	var pos: Vector3 = home["pos"]
	var d: float = home["d"]
	# Spielerauto in der Einfahrt sicherstellen
	var p := pos + ax * float(home["drive_x"]) + az * (d * 0.5 - 1.2)
	if home.has("drive_car"):
		parking_spots[home["drive_car"]]["home"] = true
		parking_spots[home["drive_car"]]["car"] = "compact"
	else:
		home["drive_car"] = parking_spots.size()
		parking_spots.append({"pos": Vector3(p.x, pos.y, p.z), "yaw": yaw + PI, "home": true, "car": "compact"})
	# Start: vor der Haustür (Blick zur Straße)
	spawn_position = pos + az * (d * 0.5 + 2.2) + Vector3(0, 0.05, 0)
	spawn_yaw = wrapf(yaw + PI, -PI, PI)     # Blick zur Straße


## Die Nachbarsfamilie (Kontakte-App) wohnt in einem Küstenhaus nahe der Flamingoallee.
func _choose_neighbor_home() -> void:
	var best := -1
	var best_d := INF
	var target := Vector2(58.0, 250.0)
	for i in range(buildings.size()):
		var b := buildings[i]
		if b["type"] != "house" or b.get("style", "") != "coastal":
			continue
		var p: Vector3 = b["pos"]
		var dd := Vector2(p.x, p.z).distance_to(target)
		if dd < best_d:
			best_d = dd
			best = i
	if best < 0:
		return
	neighbor_home = buildings[best]
	neighbor_home["neighbor_home"] = true
	var yaw: float = neighbor_home["yaw"]
	var az := Vector3(sin(yaw), 0, cos(yaw))
	var pos: Vector3 = neighbor_home["pos"]
	neighbor_spawn = pos + az * (float(neighbor_home["d"]) * 0.5 + 2.4) + Vector3(0, 0.05, 0)
	neighbor_spawn_yaw = wrapf(yaw + PI, -PI, PI)


func _rasterize_plots() -> void:
	var count := (NX + 1) * (NZ + 1)
	plot_e.resize(count)
	plot_y.resize(count)
	plot_e.fill(1e9)
	plot_y.fill(0.0)
	for b in buildings:
		var pos: Vector3 = b["plot_pos"]
		var yaw: float = b["yaw"]
		var hw: float = b["plot_w"] * 0.5
		var hd: float = b["plot_d"] * 0.5
		var reach := maxf(hw, hd) * 1.5 + BLEND_PLOT
		var ri := _range_x(pos.x - reach, pos.x + reach)
		var rj := _range_z(pos.z - reach, pos.z + reach)
		var cs := cos(yaw)
		var sn := sin(yaw)
		var y: float = b["y"]
		for j in range(rj.x, rj.y + 1):
			var z := vz(j) - pos.z
			for i in range(ri.x, ri.y + 1):
				var x := vx(i) - pos.x
				# in lokale Koordinaten drehen
				var lx := x * cs - z * sn
				var lz := x * sn + z * cs
				var dx := absf(lx) - hw
				var dz := absf(lz) - hd
				var outside := Vector2(maxf(dx, 0.0), maxf(dz, 0.0)).length()
				var ev := outside + minf(maxf(dx, dz), 0.0)
				var id := idx(i, j)
				if ev < plot_e[id]:
					plot_e[id] = ev
					plot_y[id] = y


func _compute_heights() -> void:
	var count := (NX + 1) * (NZ + 1)
	heights.resize(count)
	for j in range(NZ + 1):
		var z := vz(j)
		for i in range(NX + 1):
			var x := vx(i)
			var id := idx(i, j)
			var nat := natural(x, z)
			var er := road_e[id]
			var ep := plot_e[id]
			var h := nat
			if er < 0.0:
				h = road_y[id] - 0.3
			elif ep < 0.0:
				h = plot_y[id] - 0.04
			elif nat < CityLayout.SEA_LEVEL - 0.4:
				h = nat       # Meeresboden: nicht an Kai/Straßen angleichen (sonst Böschung im Wasser)
			else:
				var wr := 1.0 - smoothstep(1.6, BLEND_ROAD, er)
				var wp := 1.0 - smoothstep(0.0, BLEND_PLOT, ep)
				if er < 1.6:
					h = road_y[id] + 0.11
				elif wr + wp > 0.0001:
					var target := (wr * (road_y[id] + 0.11) + wp * (plot_y[id] - 0.04)) / (wr + wp)
					h = lerpf(nat, target, maxf(wr, wp))
			heights[id] = h


# ============================================================================================
# Strand: Liegen, Schirme, Handtücher, Rettungstürme, Strandbar, Jetskis, Badegäste
# ============================================================================================

const TOWEL_COLORS: Array[Color] = [
	Color(0.98, 0.42, 0.45), Color(0.3, 0.65, 0.95), Color(0.98, 0.82, 0.3), Color(0.45, 0.85, 0.6),
	Color(0.85, 0.5, 0.95), Color(1.0, 0.6, 0.3), Color(0.3, 0.82, 0.85), Color(0.98, 0.98, 0.95),
]
const UMBRELLA_COLORS: Array[Color] = [
	Color(0.98, 0.45, 0.22), Color(0.98, 0.35, 0.55), Color(0.25, 0.7, 0.85), Color(0.98, 0.85, 0.3),
	Color(0.45, 0.8, 0.55), Color(0.65, 0.45, 0.9),
]

## Gruppen von Liegen (x-Bereiche) – dazwischen Platz für Turm, Bar, Volleyball, Verleih
const LOUNGER_GROUPS := [[-132.0, -78.0], [-36.0, 34.0], [86.0, 150.0], [196.0, 278.0]]


func _beach_y(x: float, z: float) -> float:
	return height_at(x, z)


func _add_item(type: String, x: float, z: float, yaw: float, col := Color.WHITE, extra := {}) -> Dictionary:
	var it := {"type": type, "pos": Vector3(x, _beach_y(x, z), z), "yaw": yaw, "col": col}
	it.merge(extra)
	beach_items.append(it)
	return it


func _plan_beach() -> void:
	var brng := RandomNumberGenerator.new()
	brng.seed = 7711
	var taken: Array[Rect2] = []
	# Rettungsschwimmer-Türme (bunt wie in Miami)
	var tower_cols := [Color(0.98, 0.55, 0.65), Color(0.35, 0.8, 0.85), Color(0.98, 0.82, 0.35), Color(0.6, 0.85, 0.5)]
	var k := 0
	for tx: float in [-56.0, 62.0, 172.0, 268.0]:
		_add_item("lifeguard", tx, 448.0, PI, tower_cols[k % tower_cols.size()])
		taken.append(Rect2(tx - 4.0, 443.0, 8.0, 10.0))
		k += 1
	# Strandbar und Jetski-Verleih (Holzhütten mit Schild)
	_add_item("beachbar", -55.0, 414.5, PI, Color(0.95, 0.45, 0.4))
	taken.append(Rect2(-66.0, 407.0, 22.0, 16.0))
	_add_item("rental", 62.0, 414.0, PI, Color(0.25, 0.65, 0.95))
	taken.append(Rect2(54.0, 407.0, 16.0, 14.0))
	# Beachvolleyball
	_add_item("volley", 172.0, 427.0, 0.0)
	taken.append(Rect2(163.0, 418.0, 18.0, 18.0))
	# Strandduschen an der Promenade
	for sx: float in [-110.0, 0.0, 120.0, 228.0]:
		_add_item("shower", sx, 409.0, 0.0)
	# Jetskis am Wasser vor dem Verleih (Bug zum Meer)
	for j in range(4):
		var jx := 50.0 + j * 7.0
		boat_spots.append({"kind": "jetski", "pos": Vector3(jx, CityLayout.SEA_LEVEL, CityLayout.SHORE_Z - 0.6), "yaw": PI, "where": "beach"})
		taken.append(Rect2(jx - 2.0, 460.0, 4.0, 12.0))
	# Liegen-Reihen mit Schirmen
	for g in LOUNGER_GROUPS:
		var gx0: float = g[0]
		var gx1: float = g[1]
		var ucol: Color = UMBRELLA_COLORS[brng.randi() % UMBRELLA_COLORS.size()]
		for row_z: float in [423.0, 431.5, 440.0]:
			var x := gx0 + 2.0
			while x < gx1 - 2.0:
				if brng.randf() < 0.86:
					_add_item("umbrella", x, row_z - 1.4, 0.0, ucol)
					for side: float in [-0.85, 0.85]:
						var it := _add_item("lounger", x + side, row_z, PI, Color(0.98, 0.98, 0.96))
						if brng.randf() < 0.3:
							var pose := "lounger_lie" if brng.randf() < 0.6 else "lounger_sit"
							beach_guests.append({"pose": pose, "pos": it["pos"], "yaw": PI, "seed": brng.randi()})
				x += 4.6
		taken.append(Rect2(gx0, 420.0, gx1 - gx0, 23.0))
	# Handtücher verstreut (zwischen den Gruppen und näher am Wasser)
	var towels := 0
	var tries := 0
	while towels < 46 and tries < 2000:
		tries += 1
		var x := brng.randf_range(CityLayout.BEACH_X0 + 6.0, CityLayout.BEACH_X1 - 8.0)
		var z := brng.randf_range(416.0, 462.0)
		var ok := true
		for r in taken:
			if r.grow(1.2).has_point(Vector2(x, z)):
				ok = false
				break
		if not ok:
			continue
		var yaw := brng.randf_range(-0.5, 0.5) + (0.0 if brng.randf() < 0.5 else PI)
		var col := TOWEL_COLORS[brng.randi() % TOWEL_COLORS.size()]
		var it := _add_item("towel", x, z, yaw, col)
		taken.append(Rect2(x - 1.4, z - 1.4, 2.8, 2.8))
		towels += 1
		var roll := brng.randf()
		if roll < 0.72:
			var pose := "towel_back" if roll < 0.34 else ("towel_front" if roll < 0.55 else "towel_sit")
			beach_guests.append({"pose": pose, "pos": it["pos"], "yaw": yaw, "seed": brng.randi()})
		if brng.randf() < 0.18:
			_add_item("ball", x + 1.4, z + 0.8, 0.0, TOWEL_COLORS[brng.randi() % TOWEL_COLORS.size()])
		elif brng.randf() < 0.2:
			_add_item("bag", x - 1.2, z + 0.6, brng.randf() * TAU, TOWEL_COLORS[brng.randi() % TOWEL_COLORS.size()])
	# Stehende Grüppchen, Spaziergänger am Wasser, Schwimmer
	for i in range(10):
		var x := brng.randf_range(-130.0, 280.0)
		var z := brng.randf_range(448.0, 466.0)
		beach_guests.append({"pose": "stand", "pos": Vector3(x, _beach_y(x, z), z), "yaw": brng.randf() * TAU, "seed": brng.randi()})
	for i in range(12):
		var x := brng.randf_range(-125.0, 275.0)
		var z := brng.randf_range(463.0, 468.5)
		var length := brng.randf_range(40.0, 110.0)
		beach_guests.append({"pose": "walk", "pos": Vector3(x, _beach_y(x, z), z), "yaw": PI * 0.5, "seed": brng.randi(),
			"x0": maxf(x - length * 0.5, -132.0), "x1": minf(x + length * 0.5, 282.0)})
	for i in range(16):
		var x := brng.randf_range(-125.0, 275.0)
		var z := brng.randf_range(478.0, 530.0)
		var pose := "wade" if z < 492.0 else "swim"
		beach_guests.append({"pose": pose, "pos": Vector3(x, CityLayout.SEA_LEVEL, z), "yaw": brng.randf() * TAU, "seed": brng.randi()})
	# Volleyballer
	for i in range(4):
		var side := -1.0 if i < 2 else 1.0
		var x := 172.0 + brng.randf_range(-3.5, 3.5)
		var z := 427.0 + side * brng.randf_range(2.5, 5.5)
		beach_guests.append({"pose": "volley", "pos": Vector3(x, _beach_y(x, z), z), "yaw": 0.0 if side > 0.0 else PI, "seed": brng.randi()})
	# Palmen an der Strandpromenade und kleine Gruppen am Strand
	var px := CityLayout.BEACH_X0 + 4.0
	while px < CityLayout.BEACH_X1:
		_add_item("palm", px + brng.randf_range(-1.0, 1.0), CityLayout.PROMENADE_Z1 - 1.2, brng.randf() * TAU)
		px += brng.randf_range(11.0, 15.0)
	for c in range(7):
		var cx := brng.randf_range(-120.0, 270.0)
		var cz := brng.randf_range(409.0, 414.0)
		var blocked := false
		for r in taken:
			if r.grow(3.0).has_point(Vector2(cx, cz)):
				blocked = true
				break
		if blocked:
			continue
		for m in range(brng.randi_range(2, 3)):
			_add_item("palm", cx + brng.randf_range(-3.0, 3.0), cz + brng.randf_range(-1.5, 2.5), brng.randf() * TAU)


# ============================================================================================
# Zusätzliche Fußwege (Palmenpromenade, Strandpromenade) für Fußgänger
# ============================================================================================

func _plan_paths() -> void:
	# Palmenpromenade: zwei Wege entlang der Ladenfronten
	for z: float in [CityLayout.MALL_Z0 + 4.0, CityLayout.MALL_Z1 - 4.0]:
		var path := PackedVector3Array()
		var x := CityLayout.MALL_X0 + 1.0
		while x <= CityLayout.MALL_X1 - 1.0:
			path.append(Vector3(x, height_at(x, z) + 0.06, z))
			x += 3.0
		extra_ped_paths.append(path)
	# Strandpromenade (Palmen, Blick aufs Meer)
	var pz := (CityLayout.PROMENADE_Z0 + CityLayout.PROMENADE_Z1) * 0.5 + 0.6
	var p2 := PackedVector3Array()
	var x2 := CityLayout.BEACH_X0 + 2.0
	while x2 <= CityLayout.BEACH_X1 - 4.0:
		p2.append(Vector3(x2, height_at(x2, pz) + 0.06, pz))
		x2 += 3.0
	extra_ped_paths.append(p2)


## Ist der Punkt Wasser (Meer), d. h. liegt der Boden unter dem Meeresspiegel?
func is_water(x: float, z: float) -> bool:
	return height_at(x, z) < CityLayout.SEA_LEVEL - 0.05
