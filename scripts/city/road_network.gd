class_name RoadNetwork
extends RefCounted
## Straßennetz aus Knoten (Kreuzungen) und Kanten (Straßen als Splines).
##
## Liefert:
##  - gleichmäßig abgetastete Mittellinien (mit Höhenverlauf),
##  - Kreuzungsflächen mit gerundeten Bordstein-Ecken (Polygon + Bordstein-Ketten),
##  - Meshes für Asphalt und Gehwege,
##  - nächstgelegene Punkte und Routen (Dijkstra) für Karte und Navigation,
##  - Gehweg-Pfade für Fußgänger.
##
## Koordinaten: x = Osten, z = Süden (Norden = -z), y = oben.

const STEP := 2.0           ## Abtastabstand der Mittellinie (m)
const CURB_H := 0.15        ## Bordsteinhöhe (m)
const SKIRT := 0.9          ## Schürze unter dem Gehwegrand (verdeckt Spalten zum Gelände)

class RNode:
	var id := 0
	var pos := Vector3.ZERO
	var fixed_height := false
	var edge_ids: Array[int] = []
	var corner_radius := 6.0
	var turnaround := 0.0                  ## > 0: Wendehammer mit diesem Radius
	var polygon := PackedVector3Array()    ## Kreuzungsfläche, im Uhrzeigersinn von oben
	var curbs: Array = []                  ## [PackedVector3Array punkte, PackedVector3Array normalen, PackedFloat32Array gehwegbreite]
	var mouths: Array = []                 ## je Straße: {"edge", "start", "a", "b", "c", "dir"}
	var name := ""


class REdge:
	var id := 0
	var a := 0
	var b := 0
	var ctrl := PackedVector2Array()       ## Kontrollpunkte (x, z) inkl. beider Endknoten
	var half_width := 4.0
	var sidewalk := 3.0
	var style := 1                         ## 1 = Hauptstraße (Randlinien), 2 = Wohnstraße
	var name := ""
	var zone_left := ""                    ## Bebauung links/rechts (in Richtung a -> b)
	var zone_right := ""
	var pts := PackedVector3Array()        ## abgetastete Mittellinie von a nach b
	var s := PackedFloat32Array()          ## horizontale Bogenlänge je Punkt
	var length := 0.0
	var trim_a := 0.0
	var trim_b := 0.0
	var crosswalk_a := false
	var crosswalk_b := false

	func core() -> float:
		return half_width + sidewalk


var nodes: Array[RNode] = []
var edges: Array[REdge] = []


# ============================================================================================
# Aufbau
# ============================================================================================

func add_node(x: float, z: float, y := NAN) -> int:
	var n := RNode.new()
	n.id = nodes.size()
	n.pos = Vector3(x, 0.0 if is_nan(y) else y, z)
	n.fixed_height = not is_nan(y)
	nodes.append(n)
	return n.id


## mids = Zwischen-Kontrollpunkte (Vector2 x, z).
func add_edge(a: int, b: int, mids: Array, half_width: float, sidewalk: float, style: int, road_name: String,
		zone_left := "", zone_right := "") -> int:
	var e := REdge.new()
	e.id = edges.size()
	e.a = a
	e.b = b
	e.half_width = half_width
	e.sidewalk = sidewalk
	e.style = style
	e.name = road_name
	e.zone_left = zone_left
	e.zone_right = zone_right
	e.ctrl.append(Vector2(nodes[a].pos.x, nodes[a].pos.z))
	for m in mids:
		e.ctrl.append(m)
	e.ctrl.append(Vector2(nodes[b].pos.x, nodes[b].pos.z))
	edges.append(e)
	nodes[a].edge_ids.append(e.id)
	nodes[b].edge_ids.append(e.id)
	return e.id


## Tastet alle Straßen ab und berechnet die Kreuzungen. height_f(x, z) -> natürliche Geländehöhe.
func bake(height_f: Callable) -> void:
	for n in nodes:
		if not n.fixed_height:
			n.pos.y = height_f.call(n.pos.x, n.pos.z)
	for e in edges:
		_bake_edge(e, height_f)
	for n in nodes:
		_compute_trims(n)
	for n in nodes:
		_compute_polygon(n)


static func _cr(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	# Zentripetaler Catmull-Rom-Spline (kein Überschwingen, keine Schlaufen)
	var t0 := 0.0
	var t1 := t0 + maxf(sqrt(p0.distance_to(p1)), 1e-3)
	var t2 := t1 + maxf(sqrt(p1.distance_to(p2)), 1e-3)
	var t3 := t2 + maxf(sqrt(p2.distance_to(p3)), 1e-3)
	var tt := lerpf(t1, t2, t)
	var a1 := p0 * ((t1 - tt) / (t1 - t0)) + p1 * ((tt - t0) / (t1 - t0))
	var a2 := p1 * ((t2 - tt) / (t2 - t1)) + p2 * ((tt - t1) / (t2 - t1))
	var a3 := p2 * ((t3 - tt) / (t3 - t2)) + p3 * ((tt - t2) / (t3 - t2))
	var b1 := a1 * ((t2 - tt) / (t2 - t0)) + a2 * ((tt - t0) / (t2 - t0))
	var b2 := a2 * ((t3 - tt) / (t3 - t1)) + a3 * ((tt - t1) / (t3 - t1))
	return b1 * ((t2 - tt) / (t2 - t1)) + b2 * ((tt - t1) / (t2 - t1))


func _bake_edge(e: REdge, height_f: Callable) -> void:
	var c := e.ctrl
	var n := c.size()
	var dense := PackedVector2Array()
	for i in range(n - 1):
		var p0 := c[i - 1] if i > 0 else c[0] * 2.0 - c[1]
		var p3 := c[i + 2] if i + 2 < n else c[n - 1] * 2.0 - c[n - 2]
		var seg := c[i].distance_to(c[i + 1])
		var m := maxi(4, int(ceil(seg / 0.5)))
		for k in range(m):
			dense.append(_cr(p0, c[i], c[i + 1], p3, float(k) / m))
	dense.append(c[n - 1])
	var acc := PackedFloat32Array()
	acc.resize(dense.size())
	acc[0] = 0.0
	for i in range(1, dense.size()):
		acc[i] = acc[i - 1] + dense[i].distance_to(dense[i - 1])
	var total := acc[dense.size() - 1]
	var count := maxi(2, int(ceil(total / STEP)) + 1)
	e.pts = PackedVector3Array()
	e.s = PackedFloat32Array()
	e.pts.resize(count)
	e.s.resize(count)
	var j := 0
	for i in range(count):
		var target := total * float(i) / (count - 1)
		while j < dense.size() - 2 and acc[j + 1] < target:
			j += 1
		var span := maxf(acc[j + 1] - acc[j], 1e-6)
		var t := clampf((target - acc[j]) / span, 0.0, 1.0)
		var p := dense[j].lerp(dense[j + 1], t)
		e.pts[i] = Vector3(p.x, 0.0, p.y)
		e.s[i] = target
	e.length = total
	# Höhen: Gelände entlang der Straße, geglättet, Enden an den Knoten fixiert
	var ya := nodes[e.a].pos.y
	var yb := nodes[e.b].pos.y
	var ys := PackedFloat32Array()
	ys.resize(count)
	for i in range(count):
		ys[i] = height_f.call(e.pts[i].x, e.pts[i].z)
	ys[0] = ya
	ys[count - 1] = yb
	var win := 7
	for _iter in range(5):
		var out := ys.duplicate()
		for i in range(1, count - 1):
			var sum := 0.0
			var wsum := 0.0
			for k in range(-win, win + 1):
				var idx := clampi(i + k, 0, count - 1)
				var w := 1.0 - absf(k) / (win + 1.0)
				sum += ys[idx] * w
				wsum += w
			out[i] = sum / wsum
		out[0] = ya
		out[count - 1] = yb
		ys = out
	# Kreuzungsnähe: Höhe sanft an den Knoten angleichen (ebene Kreuzungen)
	for i in range(count):
		var da := e.s[i]
		var db := total - e.s[i]
		ys[i] = lerpf(ya, ys[i], smoothstep(4.0, 16.0, da))
		ys[i] = lerpf(yb, ys[i], smoothstep(4.0, 16.0, db))
		e.pts[i].y = ys[i]


# ============================================================================================
# Abfragen entlang einer Straße
# ============================================================================================

func _index_at(e: REdge, s: float) -> int:
	var count := e.pts.size()
	var step := e.length / (count - 1)
	return clampi(int(s / step), 0, count - 2)


## Punkt auf der Mittellinie bei Bogenlänge s (ab Knoten a).
func point_at(e: REdge, s: float) -> Vector3:
	s = clampf(s, 0.0, e.length)
	var i := _index_at(e, s)
	var span := maxf(e.s[i + 1] - e.s[i], 1e-6)
	return e.pts[i].lerp(e.pts[i + 1], clampf((s - e.s[i]) / span, 0.0, 1.0))


## Horizontale Fahrtrichtung (Einheitsvektor) bei s, in Richtung a -> b (stetig geglättet).
func tangent_at(e: REdge, s: float) -> Vector3:
	s = clampf(s, 0.0, e.length)
	var i := _index_at(e, s)
	var span := maxf(e.s[i + 1] - e.s[i], 1e-6)
	var t := clampf((s - e.s[i]) / span, 0.0, 1.0)
	var d := _seg_dir(e, i)
	if t < 0.5 and i > 0:
		d = _seg_dir(e, i - 1).lerp(d, 0.5 + t)
	elif t >= 0.5 and i < e.pts.size() - 2:
		d = d.lerp(_seg_dir(e, i + 1), t - 0.5)
	d.y = 0.0
	return d.normalized()


func _seg_dir(e: REdge, i: int) -> Vector3:
	var d := e.pts[i + 1] - e.pts[i]
	d.y = 0.0
	return d.normalized() if d.length_squared() > 1e-10 else Vector3.FORWARD


static func right_of(dir: Vector3) -> Vector3:
	return Vector3(-dir.z, 0.0, dir.x)


static func _cross2(a: Vector3, b: Vector3) -> float:
	return a.x * b.z - a.z * b.x


# ============================================================================================
# Kreuzungen
# ============================================================================================

func _incident(n: RNode) -> Array:
	var items: Array = []
	for eid in n.edge_ids:
		var e := edges[eid]
		var starts := e.a == n.id
		if e.a == e.b:
			continue
		var far := point_at(e, minf(8.0, e.length * 0.4) if starts else e.length - minf(8.0, e.length * 0.4))
		var d := far - n.pos
		d.y = 0.0
		d = d.normalized()
		items.append({"edge": e, "start": starts, "dir": d, "w": e.half_width, "sw": e.sidewalk, "ang": atan2(d.z, d.x)})
	items.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["ang"] < q["ang"])
	return items


func _compute_trims(n: RNode) -> void:
	var items := _incident(n)
	var k := items.size()
	var trims: Array[float] = []
	for i in range(k):
		trims.append(1.5 if k > 1 else 0.0)
	if k == 1 and n.turnaround > 0.0:
		trims[0] = n.turnaround * 0.62
	if k >= 2:
		for i in range(k):
			var j := (i + 1) % k
			var di: Vector3 = items[i]["dir"]
			var dj: Vector3 = items[j]["dir"]
			var phi := fposmod(float(items[j]["ang"]) - float(items[i]["ang"]), TAU)
			if phi >= PI - 0.06:
				continue
			var ri := right_of(di)
			var rj := right_of(dj)
			var pa: Vector3 = ri * float(items[i]["w"])
			var pb: Vector3 = -rj * float(items[j]["w"])
			var cr := _cross2(di, dj)
			if absf(cr) < 1e-5:
				continue
			var ba := pb - pa
			var t := _cross2(ba, dj) / cr
			var u := _cross2(ba, di) / cr
			var tl := n.corner_radius / tan(phi * 0.5)
			trims[i] = maxf(trims[i], t + tl)
			trims[j] = maxf(trims[j], u + tl)
	for i in range(k):
		var e: REdge = items[i]["edge"]
		var tr := minf(trims[i], e.length * 0.45)
		if items[i]["start"]:
			e.trim_a = tr
			e.crosswalk_a = k >= 3
		else:
			e.trim_b = tr
			e.crosswalk_b = k >= 3


func _compute_polygon(n: RNode) -> void:
	var items := _incident(n)
	var k := items.size()
	n.polygon = PackedVector3Array()
	n.curbs.clear()
	n.mouths.clear()
	if k == 0:
		return
	for it in items:
		var e: REdge = it["edge"]
		var starts: bool = it["start"]
		var s := e.trim_a if starts else e.length - e.trim_b
		var c := point_at(e, s)
		var d := tangent_at(e, s)
		if not starts:
			d = -d
		var r := right_of(d)
		var w := e.half_width
		n.mouths.append({"edge": e, "start": starts, "a": c - r * w, "b": c + r * w, "c": c, "dir": d, "sw": e.sidewalk})
	if k == 1:
		_polygon_dead_end(n)
		return
	for i in range(k):
		var j := (i + 1) % k
		var mi: Dictionary = n.mouths[i]
		var mj: Dictionary = n.mouths[j]
		n.polygon.append(mi["a"])
		n.polygon.append(mi["b"])
		var chain := _corner_curve(mi["b"], mi["dir"], mj["a"], mj["dir"])
		for q in range(1, chain.size() - 1):
			n.polygon.append(chain[q])
		_add_curb_chain(n, chain, float(mi["sw"]), float(mj["sw"]))


## Gerundete Bordstein-Ecke von p (Ende Straße i, Richtung di nach außen) nach q (Straße j).
## Die Kurve verlässt p in Richtung -di (zur Kreuzung hin) und erreicht q in Richtung +dj.
func _corner_curve(p: Vector3, di: Vector3, q: Vector3, dj: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var chord := p.distance_to(q)
	var a_dir := -di
	var b_dir := dj
	var turn := acos(clampf(a_dir.dot(b_dir), -1.0, 1.0))
	var segments := 2
	var kk := 0.0
	if turn > 0.05 and _cross2(a_dir, b_dir) < 1e-4:
		segments = clampi(int(turn / 0.16) + 2, 3, 14)
		kk = (4.0 / 3.0) * tan(turn * 0.25) / (2.0 * maxf(sin(turn * 0.5), 1e-3)) * chord
	var c1 := p + a_dir * kk
	var c2 := q - b_dir * kk
	for i in range(segments + 1):
		var t := float(i) / segments
		var mt := 1.0 - t
		var pt := p * (mt * mt * mt) + c1 * (3.0 * mt * mt * t) + c2 * (3.0 * mt * t * t) + q * (t * t * t)
		pt.y = lerpf(p.y, q.y, t)
		out.append(pt)
	return out


func _polygon_dead_end(n: RNode) -> void:
	var m: Dictionary = n.mouths[0]
	var a: Vector3 = m["a"]
	var b: Vector3 = m["b"]
	var d: Vector3 = m["dir"]
	var y: float = (m["c"] as Vector3).y
	var chain := PackedVector3Array()
	if n.turnaround > 0.0:
		var rad := n.turnaround
		var th0 := atan2(d.z, d.x)
		var pts: Array[Vector3] = [b]
		var steps := 16
		for i in range(steps + 1):
			var th := th0 + deg_to_rad(42.0) + (TAU - deg_to_rad(84.0)) * float(i) / steps
			pts.append(Vector3(n.pos.x + cos(th) * rad, y, n.pos.z + sin(th) * rad))
		pts.append(a)
		# leicht glätten
		chain.append(pts[0])
		for i in range(1, pts.size() - 1):
			var sm := (pts[i - 1] + pts[i] * 2.0 + pts[i + 1]) * 0.25
			sm.y = y
			chain.append(sm)
		chain.append(pts[pts.size() - 1])
	else:
		# einfache runde Kappe
		var c: Vector3 = m["c"]
		var r := right_of(d)
		var w := a.distance_to(b) * 0.5
		chain.append(b)
		for i in range(1, 8):
			var ang := PI * float(i) / 8.0
			chain.append(c + r * cos(ang) * w - d * sin(ang) * w)
		chain.append(a)
	n.polygon.append(a)
	for p in chain:
		n.polygon.append(p)
	n.polygon.remove_at(n.polygon.size() - 1)
	_add_curb_chain(n, chain, float(m["sw"]), float(m["sw"]))


func _add_curb_chain(n: RNode, chain: PackedVector3Array, sw_from: float, sw_to: float) -> void:
	var cnt := chain.size()
	if cnt < 2:
		return
	var normals := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in range(cnt):
		var t: Vector3
		if i == 0:
			t = chain[1] - chain[0]
		elif i == cnt - 1:
			t = chain[cnt - 1] - chain[cnt - 2]
		else:
			t = chain[i + 1] - chain[i - 1]
		t.y = 0.0
		t = t.normalized()
		# Umlauf im Uhrzeigersinn (von oben) -> außen liegt links der Laufrichtung
		normals.append(Vector3(t.z, 0.0, -t.x))
		widths.append(lerpf(sw_from, sw_to, float(i) / (cnt - 1)))
	n.curbs.append([chain, normals, widths])


# ============================================================================================
# Meshes
# ============================================================================================

## Erzeugt Asphalt- und Gehweg-Geometrie. get_builder(pos: Vector3, kind: String) -> MeshBuilder
## kind: "road" (Straßen-Shader) oder "city" (Gehwege, Gebäude-Shader).
func build_meshes(get_builder: Callable) -> void:
	for e in edges:
		_build_edge_meshes(e, get_builder)
	for n in nodes:
		_build_node_meshes(n, get_builder)


func _build_edge_meshes(e: REdge, get_builder: Callable) -> void:
	var s0 := e.trim_a
	var s1 := e.length - e.trim_b
	if s1 - s0 < 0.2:
		return
	var samples := PackedFloat32Array([s0])
	for i in range(e.s.size()):
		if e.s[i] > s0 + 0.3 and e.s[i] < s1 - 0.3:
			samples.append(e.s[i])
	samples.append(s1)
	var cs := PackedVector3Array()
	var rs := PackedVector3Array()
	for s in samples:
		cs.append(point_at(e, s))
		rs.append(right_of(tangent_at(e, s)))
	var w := e.half_width
	var style_col := Color(1.0 if e.crosswalk_a else 0.0, 1.0 if e.crosswalk_b else 0.0, e.style * 0.5, 1.0)
	var crown := Vector3(0.0, 0.03, 0.0)
	for i in range(samples.size() - 1):
		var mid := (cs[i] + cs[i + 1]) * 0.5
		var mb: MeshBuilder = get_builder.call(mid, "road")
		var sa := samples[i] - s0
		var sb := samples[i + 1] - s0
		var ea := s1 - samples[i]
		var eb := s1 - samples[i + 1]
		var la := cs[i] - rs[i] * w
		var ra := cs[i] + rs[i] * w
		var lb := cs[i + 1] - rs[i + 1] * w
		var rb := cs[i + 1] + rs[i + 1] * w
		var ca := cs[i] + crown
		var cb := cs[i + 1] + crown
		var base := mb.verts.size()
		_road_vert(mb, la, -w, sa, ea, w, style_col)
		_road_vert(mb, lb, -w, sb, eb, w, style_col)
		_road_vert(mb, cb, 0.0, sb, eb, w, style_col)
		_road_vert(mb, ca, 0.0, sa, ea, w, style_col)
		_road_vert(mb, rb, w, sb, eb, w, style_col)
		_road_vert(mb, ra, w, sa, ea, w, style_col)
		# links: la-lb-cb-ca, rechts: ca-cb-rb-ra (von oben im Uhrzeigersinn)
		mb.indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3,
				base + 3, base + 2, base + 4, base + 3, base + 4, base + 5])
		if mb.collect_faces:
			mb.faces.append_array([la, lb, cb, la, cb, ca, ca, cb, rb, ca, rb, ra])
	# Bordsteine + Gehwege links und rechts
	var left_p := PackedVector3Array()
	var left_n := PackedVector3Array()
	var right_p := PackedVector3Array()
	var right_n := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in range(samples.size()):
		left_p.append(cs[i] - rs[i] * w)
		left_n.append(-rs[i])
		right_p.append(cs[i] + rs[i] * w)
		right_n.append(rs[i])
		widths.append(e.sidewalk)
	build_sidewalk_strip(left_p, left_n, widths, get_builder)
	build_sidewalk_strip(right_p, right_n, widths, get_builder)


func _road_vert(mb: MeshBuilder, p: Vector3, lateral: float, s_from: float, s_to: float, w: float, col: Color) -> void:
	mb.add_vertex(p, Vector3.UP, col, Vector2(lateral, s_from), Vector2(s_to, w))


func _build_node_meshes(n: RNode, get_builder: Callable) -> void:
	var poly := n.polygon
	var cnt := poly.size()
	if cnt >= 3:
		var mb: MeshBuilder = get_builder.call(n.pos, "road")
		var center := n.pos
		if n.turnaround > 0.0 or n.edge_ids.size() == 1:
			center.y = poly[0].y
		var col := Color(0, 0, 0, 1)
		var up := Vector3.UP
		var ci := mb.add_vertex(center, up, col, Vector2(center.x, center.z), Vector2(999.0, 0.0))
		var first := mb.verts.size()
		for p in poly:
			mb.add_vertex(p, up, col, Vector2(p.x, p.z), Vector2(999.0, 0.0))
		for i in range(cnt):
			var a := first + i
			var b := first + (i + 1) % cnt
			var pa := poly[i]
			var pb := poly[(i + 1) % cnt]
			# Ausrichtung prüfen (Oberseite nach oben)
			var nrm := (pb - center).cross(pa - center)
			if nrm.y >= 0.0:
				mb.indices.append_array([ci, a, b])
				if mb.collect_faces:
					mb.faces.append_array([center, pa, pb])
			else:
				mb.indices.append_array([ci, b, a])
				if mb.collect_faces:
					mb.faces.append_array([center, pb, pa])
	for curb in n.curbs:
		build_sidewalk_strip(curb[0], curb[1], curb[2], get_builder)


## Bordstein + Gehweg + Außenschürze entlang einer Bordsteinlinie (Punkte auf Fahrbahnhöhe).
func build_sidewalk_strip(pts: PackedVector3Array, nrm: PackedVector3Array, widths: PackedFloat32Array, get_builder: Callable) -> void:
	var cnt := pts.size()
	if cnt < 2:
		return
	var curb_col := Color(0.80, 0.79, 0.76)
	var walk_col := Color(0.74, 0.73, 0.70)
	var up_c := Vector3(0.0, CURB_H, 0.0)
	var along := 0.0
	for i in range(cnt - 1):
		var p0 := pts[i]
		var p1 := pts[i + 1]
		var seg := Vector2(p1.x - p0.x, p1.z - p0.z).length()
		var mid := (p0 + p1) * 0.5
		var mb: MeshBuilder = get_builder.call(mid, "city")
		var was_collecting := mb.collect_faces
		mb.collect_faces = true
		var n0 := nrm[i]
		var n1 := nrm[i + 1]
		var w0 := widths[i]
		var w1 := widths[i + 1]
		var t0 := p0 + up_c
		var t1 := p1 + up_c
		var o0 := t0 + n0 * w0
		var o1 := t1 + n1 * w1
		# Bordsteinkante (senkrecht, zur Fahrbahn)
		_strip_quad(mb, p0, p1, t1, t0, -(n0 + n1).normalized(), curb_col, MeshBuilder.MAT_CONCRETE,
				Vector2(along, 0.0), Vector2(along + seg, 0.0), Vector2(along + seg, CURB_H), Vector2(along, CURB_H))
		# Gehweg-Oberfläche: UV.x = Abstand vom Bordstein, UV.y = Strecke
		_strip_quad(mb, t0, t1, o1, o0, Vector3.UP, walk_col, MeshBuilder.MAT_PAVING,
				Vector2(0.0, along), Vector2(0.0, along + seg), Vector2(w1, along + seg), Vector2(w0, along))
		# Schürze außen
		_strip_quad(mb, o0, o1, o1 - Vector3(0, SKIRT, 0), o0 - Vector3(0, SKIRT, 0), (n0 + n1).normalized(), curb_col,
				MeshBuilder.MAT_CONCRETE, Vector2(along, CURB_H), Vector2(along + seg, CURB_H), Vector2(along + seg, -SKIRT), Vector2(along, -SKIRT))
		mb.collect_faces = was_collecting
		along += seg


## Viereck, dessen Ausrichtung anhand der gewünschten Normale korrigiert wird.
func _strip_quad(mb: MeshBuilder, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want_n: Vector3, col: Color, mat: int,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var n := (c - a).cross(b - a)
	if n.dot(want_n) < 0.0:
		mb.add_quad_uv(a, d, c, b, ua, ud, uc, ub, col, mat, 0.0)
	else:
		mb.add_quad_uv(a, b, c, d, ua, ub, uc, ud, col, mat, 0.0)


# ============================================================================================
# Navigation
# ============================================================================================

## Nächster Punkt im Netz: {"edge": REdge, "s": float, "point": Vector3, "dist": float}
func nearest(pos: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	var p2 := Vector2(pos.x, pos.z)
	for e in edges:
		for i in range(e.pts.size() - 1):
			var a := Vector2(e.pts[i].x, e.pts[i].z)
			var b := Vector2(e.pts[i + 1].x, e.pts[i + 1].z)
			var ab := b - a
			var l2 := ab.length_squared()
			var t := 0.0 if l2 < 1e-9 else clampf((p2 - a).dot(ab) / l2, 0.0, 1.0)
			var q := a + ab * t
			var d := q.distance_squared_to(p2)
			if d < best_d:
				best_d = d
				best = {"edge": e, "s": lerpf(e.s[i], e.s[i + 1], t), "seg": i, "t": t}
	if best.is_empty():
		return best
	var e2: REdge = best["edge"]
	best["point"] = point_at(e2, best["s"])
	best["dist"] = sqrt(best_d)
	return best


## Kürzeste Route über das Straßennetz von 'from' nach 'to'. Gibt Punkte der Route zurück
## (beginnend am nächsten Straßenpunkt zu 'from', endend am nächsten Straßenpunkt zu 'to').
func find_route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ns := nearest(from)
	var ng := nearest(to)
	if ns.is_empty() or ng.is_empty():
		return out
	var es: REdge = ns["edge"]
	var eg: REdge = ng["edge"]
	var ss: float = ns["s"]
	var sg: float = ng["s"]
	# Dijkstra über Knoten mit zwei Startkosten
	var dist := {}
	var prev := {}
	var open: Array = []
	dist[es.a] = ss
	dist[es.b] = es.length - ss
	prev[es.a] = -1
	prev[es.b] = -1
	open.append(es.a)
	open.append(es.b)
	var visited := {}
	while not open.is_empty():
		var best_i := 0
		for i in range(1, open.size()):
			if dist[open[i]] < dist[open[best_i]]:
				best_i = i
		var u: int = open[best_i]
		open.remove_at(best_i)
		if visited.has(u):
			continue
		visited[u] = true
		for eid in nodes[u].edge_ids:
			var e := edges[eid]
			var v := e.b if e.a == u else e.a
			var nd: float = dist[u] + e.length
			if not dist.has(v) or nd < dist[v]:
				dist[v] = nd
				prev[v] = eid
				open.append(v)
	# Zielkante: über a oder b erreichen
	var cost_a: float = dist.get(eg.a, INF) + sg
	var cost_b: float = dist.get(eg.b, INF) + (eg.length - sg)
	var direct := INF
	if es == eg:
		direct = absf(sg - ss)
	if direct <= minf(cost_a, cost_b):
		_append_edge_part(out, es, ss, sg)
		return out
	var end_node := eg.a if cost_a <= cost_b else eg.b
	# Knotenkette rückwärts
	var chain: Array[int] = []
	var cur := end_node
	var guard := 0
	while cur != -1 and guard < 500:
		guard += 1
		chain.push_front(cur)
		var pe: int = prev.get(cur, -1)
		if pe == -1:
			break
		var e := edges[pe]
		cur = e.a if e.b == cur else e.b
	var first := chain[0]
	# Start: entlang der Startkante zum ersten Knoten
	_append_edge_part(out, es, ss, 0.0 if first == es.a else es.length)
	for i in range(1, chain.size()):
		var u := chain[i - 1]
		var v := chain[i]
		var eid: int = prev[v]
		var e := edges[eid]
		if e.a == u:
			_append_edge_part(out, e, 0.0, e.length)
		else:
			_append_edge_part(out, e, e.length, 0.0)
	_append_edge_part(out, eg, 0.0 if end_node == eg.a else eg.length, sg)
	return out


func _append_edge_part(out: PackedVector3Array, e: REdge, s_from: float, s_to: float) -> void:
	var dir := 1.0 if s_to >= s_from else -1.0
	var p := point_at(e, s_from)
	if out.is_empty() or out[out.size() - 1].distance_to(p) > 0.5:
		out.append(p)
	var step := STEP * 2.0
	var s := s_from + step * dir
	while (s - s_to) * dir < 0.0:
		out.append(point_at(e, s))
		s += step * dir
	out.append(point_at(e, s_to))


static func polyline_length(pts: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	return total


# ============================================================================================
# Gehwege für Fußgänger
# ============================================================================================

## Pfade (Gehweg-Mitte) als Liste von PackedVector3Array. Endpunkte benachbarter Pfade
## liegen aufeinander und bilden so einen Graphen (Zebrastreifen inklusive).
func build_pedestrian_paths() -> Array:
	var paths: Array = []
	for e in edges:
		var s0 := e.trim_a
		var s1 := e.length - e.trim_b
		if s1 - s0 < 4.0:
			continue
		for side: float in [-1.0, 1.0]:
			var path := PackedVector3Array()
			var off := e.half_width + e.sidewalk * 0.5
			var s := s0
			while s < s1:
				path.append(point_at(e, s) + right_of(tangent_at(e, s)) * off * side + Vector3(0, CURB_H, 0))
				s += 3.0
			path.append(point_at(e, s1) + right_of(tangent_at(e, s1)) * off * side + Vector3(0, CURB_H, 0))
			paths.append(path)
	for n in nodes:
		for curb in n.curbs:
			var pts: PackedVector3Array = curb[0]
			var nr: PackedVector3Array = curb[1]
			var wd: PackedFloat32Array = curb[2]
			var path := PackedVector3Array()
			for i in range(pts.size()):
				path.append(pts[i] + nr[i] * wd[i] * 0.5 + Vector3(0, CURB_H, 0))
			paths.append(path)
		# Zebrastreifen über jede einmündende Straße (nur an echten Kreuzungen).
		# Endpunkte liegen genau auf den Gehweg-Endpunkten, gequert wird auf dem Zebrastreifen.
		if n.mouths.size() >= 3:
			for m in n.mouths:
				var e: REdge = m["edge"]
				var d: Vector3 = m["dir"]
				var c: Vector3 = m["c"]
				var r := right_of(d)
				var off := e.half_width + e.sidewalk * 0.5
				var on_zebra := 2.5
				var cross := PackedVector3Array([
					c - r * off + Vector3(0, CURB_H, 0),
					c + d * on_zebra - r * (e.half_width + 0.2) + Vector3(0, CURB_H, 0),
					c + d * on_zebra - r * (e.half_width - 0.4) + Vector3(0, 0.03, 0),
					c + d * on_zebra + r * (e.half_width - 0.4) + Vector3(0, 0.03, 0),
					c + d * on_zebra + r * (e.half_width + 0.2) + Vector3(0, CURB_H, 0),
					c + r * off + Vector3(0, CURB_H, 0)])
				paths.append(cross)
	return paths
