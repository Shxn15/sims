class_name PedGraph
extends RefCounted
## Wegenetz für Fußgänger-Routen (Gehwege, Ecken, Zebrastreifen) mit kürzester-Weg-Suche.
## Knoten = zusammenfallende Pfad-Enden, Kanten = Pfade. Wird von den KI-Figuren des Haushalts
## benutzt, um gezielt irgendwohin zu laufen (Arbeit, Park, nach Hause ...).

var paths: Array[PackedVector3Array] = []
var cum: Array[PackedFloat32Array] = []
var lengths := PackedFloat32Array()
var node_pos: Array[Vector3] = []
var path_nodes: Array[Vector2i] = []        ## pro Pfad: (Knoten am Anfang, Knoten am Ende)
var node_edges: Array = []                  ## pro Knoten: Array von [pfad, anderer_knoten]
var _grid := {}                              ## Vector2i -> Array[Knoten]


func build(src_paths: Array[PackedVector3Array], src_cum: Array[PackedFloat32Array], src_lengths: PackedFloat32Array) -> void:
	paths = src_paths
	cum = src_cum
	lengths = src_lengths
	for i in range(paths.size()):
		var pts := paths[i]
		var a := _node_for(pts[0])
		var b := _node_for(pts[pts.size() - 1])
		path_nodes.append(Vector2i(a, b))
		node_edges[a].append([i, b])
		node_edges[b].append([i, a])


func _cell(p: Vector3) -> Vector2i:
	return Vector2i(int(floor(p.x / 1.0)), int(floor(p.z / 1.0)))


func _node_for(p: Vector3) -> int:
	var c := _cell(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k := c + Vector2i(dx, dz)
			if _grid.has(k):
				for n in _grid[k]:
					if node_pos[n].distance_to(p) < 0.9:
						return n
	var id := node_pos.size()
	node_pos.append(p)
	node_edges.append([])
	if not _grid.has(c):
		_grid[c] = []
	_grid[c].append(id)
	return id


## Punkt auf Pfad i bei Bogenlänge s.
func point_at(i: int, s: float) -> Vector3:
	var pts := paths[i]
	var c := cum[i]
	s = clampf(s, 0.0, lengths[i])
	var k := clampi(c.bsearch(s) - 1, 0, pts.size() - 2)
	var span := maxf(c[k + 1] - c[k], 1e-5)
	return pts[k].lerp(pts[k + 1], clampf((s - c[k]) / span, 0.0, 1.0))


## Nächster Punkt im Wegenetz: {"path": int, "s": float, "point": Vector3, "dist": float}.
## max_y_diff verhindert, dass ein Pfad auf einem anderen Höhenniveau gewählt wird.
func nearest(pos: Vector3, max_y_diff := 6.0) -> Dictionary:
	var best := {}
	var best_d := INF
	var p2 := Vector2(pos.x, pos.z)
	for i in range(paths.size()):
		var pts := paths[i]
		# grober Vorab-Test über das erste Pfadstück
		if Vector2(pts[0].x, pts[0].z).distance_to(p2) > lengths[i] + 60.0:
			continue
		for k in range(pts.size() - 1):
			var a := Vector2(pts[k].x, pts[k].z)
			var b := Vector2(pts[k + 1].x, pts[k + 1].z)
			var ab := b - a
			var l2 := ab.length_squared()
			var t := 0.0 if l2 < 1e-9 else clampf((p2 - a).dot(ab) / l2, 0.0, 1.0)
			var q := a + ab * t
			var d := q.distance_squared_to(p2)
			if d < best_d:
				var y := lerpf(pts[k].y, pts[k + 1].y, t)
				if absf(y - pos.y) > max_y_diff:
					continue
				best_d = d
				best = {"path": i, "s": lerpf(cum[i][k], cum[i][k + 1], t)}
	if best.is_empty():
		return best
	best["point"] = point_at(best["path"], best["s"])
	best["dist"] = sqrt(best_d)
	return best


## Kürzester Fußweg von from nach to (beide beliebig, werden aufs Netz projiziert).
## Rückgabe: Punktfolge inklusive Start-Anschluss und Ziel.
func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ns := nearest(from)
	var ng := nearest(to)
	if ns.is_empty() or ng.is_empty():
		out.append(to)
		return out
	var ps: int = ns["path"]
	var pg: int = ng["path"]
	var ss: float = ns["s"]
	var sg: float = ng["s"]
	out.append(ns["point"])
	if ps == pg:
		_append_part(out, ps, ss, sg)
		out.append(to)
		return out
	# Dijkstra über Knoten, Start an beiden Enden des Startpfads
	var dist := {}
	var prev := {}       # Knoten -> [pfad, vorheriger Knoten]
	var open: Array[int] = []
	var na := path_nodes[ps].x
	var nb := path_nodes[ps].y
	dist[na] = ss
	dist[nb] = lengths[ps] - ss
	prev[na] = [-1, -1]
	prev[nb] = [-1, -1]
	open.append(na)
	open.append(nb)
	var done := {}
	var goal_a := path_nodes[pg].x
	var goal_b := path_nodes[pg].y
	while not open.is_empty():
		var bi := 0
		for i in range(1, open.size()):
			if dist[open[i]] < dist[open[bi]]:
				bi = i
		var u: int = open[bi]
		open.remove_at(bi)
		if done.has(u):
			continue
		done[u] = true
		if done.has(goal_a) and done.has(goal_b):
			break
		for e in node_edges[u]:
			var pi: int = e[0]
			var v: int = e[1]
			if pi == ps:
				continue
			var nd: float = dist[u] + lengths[pi]
			if not dist.has(v) or nd < dist[v]:
				dist[v] = nd
				prev[v] = [pi, u]
				open.append(v)
	var cost_a: float = dist.get(goal_a, INF) + sg
	var cost_b: float = dist.get(goal_b, INF) + (lengths[pg] - sg)
	if cost_a == INF and cost_b == INF:
		out.append(to)
		return out
	var end_node := goal_a if cost_a <= cost_b else goal_b
	# Kette rückwärts
	var chain: Array = []      # [pfad, von_knoten, zu_knoten]
	var cur := end_node
	var guard := 0
	while guard < 2000:
		guard += 1
		var pv: Array = prev.get(cur, [-1, -1])
		if int(pv[0]) < 0:
			break
		chain.push_front([pv[0], pv[1], cur])
		cur = pv[1]
	var first_node := cur
	# Start: auf dem Startpfad zum ersten Knoten
	_append_part(out, ps, ss, 0.0 if first_node == na else lengths[ps])
	for c in chain:
		var pi: int = c[0]
		var from_node: int = c[1]
		if path_nodes[pi].x == from_node:
			_append_part(out, pi, 0.0, lengths[pi])
		else:
			_append_part(out, pi, lengths[pi], 0.0)
	_append_part(out, pg, 0.0 if end_node == goal_a else lengths[pg], sg)
	out.append(to)
	return out


func _append_part(out: PackedVector3Array, i: int, s_from: float, s_to: float) -> void:
	var pts := paths[i]
	var c := cum[i]
	var forward := s_to >= s_from
	if forward:
		for k in range(pts.size()):
			if c[k] > s_from + 0.05 and c[k] < s_to - 0.05:
				out.append(pts[k])
	else:
		for k in range(pts.size() - 1, -1, -1):
			if c[k] < s_from - 0.05 and c[k] > s_to + 0.05:
				out.append(pts[k])
	out.append(point_at(i, s_to))


## Zufälliger Punkt auf dem Wegenetz innerhalb eines Rechtecks (x0, z0, x1, z1).
func random_point_in(rng: RandomNumberGenerator, area: Rect2) -> Vector3:
	for attempt in range(60):
		var i := rng.randi() % paths.size()
		var p := point_at(i, rng.randf() * lengths[i])
		if area.has_point(Vector2(p.x, p.z)):
			return p
	return point_at(0, 0.0)
