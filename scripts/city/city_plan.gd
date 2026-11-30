class_name CityPlan
extends RefCounted
## Planungsphase der Stadt (reine Daten, thread-sicher):
## Straßennetz backen, Straßen in ein Geländeraster eintragen, Grundstücke/Gebäude platzieren,
## Gelände an Straßen und Grundstücke anpassen.

const CELL := 2.5                       ## Rasterweite des Geländes (m)
const N := 240                          ## Zellen pro Seite (600 m)
const ORIGIN := -300.0
const BLEND_ROAD := 13.0                ## Übergang Straße -> natürliches Gelände (m)
const BLEND_PLOT := 9.0

var noise: FastNoiseLite
var net: RoadNetwork
var rng := RandomNumberGenerator.new()

## Raster (N+1)² Eckpunkte
var road_e := PackedFloat32Array()      ## Abstand außerhalb des Straßenkerns (Fahrbahn+Gehweg), negativ = innen
var road_y := PackedFloat32Array()      ## Fahrbahnhöhe der nächsten Straße
var plot_e := PackedFloat32Array()
var plot_y := PackedFloat32Array()
var heights := PackedFloat32Array()     ## endgültige Geländehöhen

var buildings: Array[Dictionary] = []
var parking_spots: Array[Dictionary] = []   ## {"pos": Vector3, "yaw": float, "home": bool}
var home: Dictionary = {}
var spawn_position := Vector3(0, 0, 14)
var spawn_yaw := 0.0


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
	_choose_home()
	_rasterize_plots()
	_compute_heights()


# ============================================================================================
# Raster-Hilfen
# ============================================================================================

func idx(i: int, j: int) -> int:
	return j * (N + 1) + i


func vx(i: int) -> float:
	return ORIGIN + i * CELL


func _range_i(x0: float, x1: float) -> Vector2i:
	return Vector2i(clampi(int(floor((x0 - ORIGIN) / CELL)), 0, N), clampi(int(ceil((x1 - ORIGIN) / CELL)), 0, N))


## Bilinear interpoliert aus einem Raster.
func sample(arr: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf((x - ORIGIN) / CELL, 0.0, N - 0.001)
	var fz := clampf((z - ORIGIN) / CELL, 0.0, N - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var a := lerpf(arr[idx(i, j)], arr[idx(i + 1, j)], tx)
	var b := lerpf(arr[idx(i, j + 1)], arr[idx(i + 1, j + 1)], tx)
	return lerpf(a, b, tz)


## Geländehöhe (endgültig) an beliebiger Stelle.
func height_at(x: float, z: float) -> float:
	return sample(heights, x, z)


## Abstand zum nächsten Straßenkern (Fahrbahn + Gehweg), negativ = auf Straße/Gehweg.
func road_clearance(x: float, z: float) -> float:
	return sample(road_e, x, z)


# ============================================================================================
# Straßen ins Raster
# ============================================================================================

func _rasterize_roads() -> void:
	var count := (N + 1) * (N + 1)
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
	var ri := _range_i(minf(p0.x, p1.x) - reach, maxf(p0.x, p1.x) + reach)
	var rj := _range_i(minf(p0.z, p1.z) - reach, maxf(p0.z, p1.z) + reach)
	var ax := p0.x
	var az := p0.z
	var abx := p1.x - p0.x
	var abz := p1.z - p0.z
	var l2 := maxf(abx * abx + abz * abz, 1e-9)
	var reach2 := reach * reach
	for j in range(rj.x, rj.y + 1):
		var z := ORIGIN + j * CELL
		var row := j * (N + 1)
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
	var ri := _range_i(c.x - reach, c.x + reach)
	var rj := _range_i(c.z - reach, c.z + reach)
	for j in range(rj.x, rj.y + 1):
		for i in range(ri.x, ri.y + 1):
			var d := Vector2(vx(i) - c.x, vx(j) - c.z).length()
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
		if absf(c.x) > CityLayout.HALF - 25.0 or absf(c.y) > CityLayout.HALF - 25.0:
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
	for other in buildings:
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
		var b := {"type": site["type"], "pos": pos, "yaw": yaw, "w": size.x, "d": size.y, "y": y, "zone": "special",
			"plot_pos": pos, "plot_w": size.x + 2.0, "plot_d": size.y + 2.0, "seed": rng.randi(), "floors": 1}
		buildings.append(b)
		if site["type"] == "parking":
			_add_parking_lot_spots(b)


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


const ZONES := {
	"shop": {"lot": [13.0, 19.0], "gap_side": 0.0, "depth": [12.0, 15.0], "setback": 0.3, "floors": [2, 4], "slope": 2.5},
	"apt": {"lot": [19.0, 25.0], "gap_side": 5.0, "depth": [11.0, 13.0], "setback": 3.5, "floors": [3, 5], "slope": 2.5},
	"house": {"lot": [21.0, 25.0], "gap_side": 10.0, "depth": [8.2, 9.2], "setback": 6.0, "floors": [1, 1], "slope": 3.0},
	"villa": {"lot": [27.0, 33.0], "gap_side": 13.0, "depth": [10.0, 11.5], "setback": 7.0, "floors": [1, 1], "slope": 4.5},
}


func _place_lots() -> void:
	for e in net.edges:
		if e.zone_left != "" and ZONES.has(e.zone_left):
			_place_lots_on_side(e, -1.0, e.zone_left)
		if e.zone_right != "" and ZONES.has(e.zone_right):
			_place_lots_on_side(e, 1.0, e.zone_right)


func _place_lots_on_side(e: RoadNetwork.REdge, side: float, zone: String) -> void:
	var spec: Dictionary = ZONES[zone]
	var s := e.trim_a + (3.0 if zone == "shop" else 5.0)
	var s_end := e.length - e.trim_b - (3.0 if zone == "shop" else 5.0)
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
		var plot_d := setback + bd + (1.8 if zone != "shop" else 0.0)
		var plot_pos := c + r * (edge_dist + plot_d * 0.5)
		var plot_w := lot_w - (0.6 if zone != "shop" else 0.0)
		var is_shop := zone == "shop"
		var ok := _area_free(center, yaw, bw, bd, 0.05 if is_shop else 0.4, spec["slope"], -0.3 if is_shop else 0.6)
		if ok and zone != "shop":
			ok = _area_free(plot_pos, yaw, plot_w, plot_d - 0.8, -0.2, float(spec["slope"]) + 1.0, -0.2) or zone == "apt"
		if not ok:
			s += 3.0
			continue
		center.y = y
		plot_pos.y = y
		var floors := rng.randi_range(spec["floors"][0], spec["floors"][1])
		var b := {"type": zone, "pos": center, "yaw": yaw, "w": bw, "d": bd, "y": y, "zone": zone,
			"plot_pos": plot_pos, "plot_w": plot_w, "plot_d": plot_d, "seed": rng.randi(), "floors": floors,
			"edge": e.id, "s": s_mid, "side": side, "setback": setback, "road_name": e.name}
		if zone == "house" or zone == "villa":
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
		parking_spots.append({"pos": Vector3(p.x, pos.y, p.z), "yaw": yaw + PI, "home": false})


func _choose_home() -> void:
	var best := -1
	var best_d := INF
	var target := Vector2(92.0, -14.0)
	for i in range(buildings.size()):
		var b := buildings[i]
		if b["type"] != "house" or not b.has("drive_x"):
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
	else:
		home["drive_car"] = parking_spots.size()
		parking_spots.append({"pos": Vector3(p.x, pos.y, p.z), "yaw": yaw + PI, "home": true})
	# Start: vor der Haustür (Blick zur Straße)
	spawn_position = pos + az * (d * 0.5 + 2.2) + Vector3(0, 0.05, 0)
	spawn_yaw = wrapf(yaw + PI, -PI, PI)     # Blick zur Straße


func _rasterize_plots() -> void:
	var count := (N + 1) * (N + 1)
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
		var ri := _range_i(pos.x - reach, pos.x + reach)
		var rj := _range_i(pos.z - reach, pos.z + reach)
		var cs := cos(yaw)
		var sn := sin(yaw)
		var y: float = b["y"]
		for j in range(rj.x, rj.y + 1):
			var z := vx(j) - pos.z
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
	var count := (N + 1) * (N + 1)
	heights.resize(count)
	for j in range(N + 1):
		var z := vx(j)
		for i in range(N + 1):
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
			else:
				var wr := 1.0 - smoothstep(1.6, BLEND_ROAD, er)
				var wp := 1.0 - smoothstep(0.0, BLEND_PLOT, ep)
				if er < 1.6:
					h = road_y[id] + 0.11
				elif wr + wp > 0.0001:
					var target := (wr * (road_y[id] + 0.11) + wp * (plot_y[id] - 0.04)) / (wr + wp)
					h = lerpf(nat, target, maxf(wr, wp))
			heights[id] = h
