class_name NpcManager
extends Node3D
## Steuert alle Fußgänger: Wege entlang der Gehwege (Graph aus Gehweg-, Ecken- und
## Zebrastreifen-Pfaden), Anhalten, Winken, Ausweichen vor Autos, Umfallen bei Zusammenstoß.
## Entfernte NPCs werden unsichtbar und nur noch billig weiterbewegt (Performance).

const SKIN: Array[Color] = [Color(0.98, 0.84, 0.72), Color(0.92, 0.72, 0.58), Color(0.8, 0.58, 0.42),
	Color(0.62, 0.42, 0.28), Color(0.45, 0.3, 0.2), Color(0.95, 0.78, 0.62)]
const SHIRTS: Array[Color] = [Color(0.95, 0.45, 0.4), Color(0.4, 0.62, 0.95), Color(0.5, 0.82, 0.55), Color(0.98, 0.8, 0.35),
	Color(0.72, 0.52, 0.92), Color(0.98, 0.98, 0.96), Color(0.3, 0.32, 0.38), Color(0.95, 0.6, 0.78), Color(0.3, 0.7, 0.72),
	Color(0.98, 0.6, 0.3)]
const PANTS: Array[Color] = [Color(0.25, 0.32, 0.5), Color(0.2, 0.2, 0.24), Color(0.55, 0.45, 0.35), Color(0.4, 0.55, 0.75),
	Color(0.75, 0.72, 0.65), Color(0.35, 0.45, 0.3)]
const HAIR: Array[Color] = [Color(0.15, 0.1, 0.08), Color(0.35, 0.22, 0.14), Color(0.55, 0.3, 0.16), Color(0.85, 0.68, 0.38),
	Color(0.7, 0.7, 0.72), Color(0.6, 0.18, 0.12)]
const SHOES: Array[Color] = [Color(0.96, 0.96, 0.95), Color(0.2, 0.2, 0.22), Color(0.55, 0.35, 0.22), Color(0.9, 0.3, 0.3)]

var paths: Array[PackedVector3Array] = []
var cum: Array[PackedFloat32Array] = []
var lengths := PackedFloat32Array()
var ends := {}                      ## Vector2i -> Array[[pfad, ende(0/1)]]
var npcs: Array[Npc] = []
var graph: PedGraph                  ## Routen-Netz für die KI-Figuren des Haushalts
var player: Player
var camera_rig: CameraRig
var _rng := RandomNumberGenerator.new()
var _lod_timer := 0.0


func setup(net: RoadNetwork, count: int, extra_paths: Array[PackedVector3Array] = []) -> void:
	_rng.seed = 31337
	var all: Array = net.build_pedestrian_paths()
	var net_count := all.size()
	all.append_array(extra_paths)
	var graph_paths: Array[PackedVector3Array] = []
	var graph_cum: Array[PackedFloat32Array] = []
	var graph_len := PackedFloat32Array()
	var k := 0
	for p in all:
		k += 1
		var pts: PackedVector3Array = p
		if pts.size() < 2:
			continue
		var c := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			c.append(c[i - 1] + pts[i].distance_to(pts[i - 1]))
		if c[c.size() - 1] < 0.5:
			continue
		var idx := paths.size()
		paths.append(pts)
		cum.append(c)
		lengths.append(c[c.size() - 1])
		_add_end(pts[0], idx, 0)
		_add_end(pts[pts.size() - 1], idx, 1)
		if k <= net_count:
			graph_paths.append(pts)
			graph_cum.append(c)
			graph_len.append(c[c.size() - 1])
	# Routen-Netz nur aus den Gehwegen (Promenaden sind Sackgassen-Wege für Spaziergänger)
	graph = PedGraph.new()
	graph.build(graph_paths, graph_cum, graph_len)
	_spawn(count)


func _key(p: Vector3) -> Vector2i:
	return Vector2i(int(round(p.x / 0.7)), int(round(p.z / 0.7)))


func _add_end(p: Vector3, path_idx: int, end: int) -> void:
	var k := _key(p)
	if not ends.has(k):
		ends[k] = []
	ends[k].append([path_idx, end])


## Anschlusspfade an einem Punkt (ohne den aktuellen Pfad).
func _neighbors(p: Vector3, exclude: int) -> Array:
	var out: Array = []
	var k := _key(p)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var kk := k + Vector2i(dx, dz)
			if not ends.has(kk):
				continue
			for e in ends[kk]:
				if int(e[0]) == exclude:
					continue
				var q: Vector3 = paths[e[0]][0] if int(e[1]) == 0 else paths[e[0]][paths[e[0]].size() - 1]
				if q.distance_to(p) < 0.9:
					out.append(e)
	return out


func _spawn(count: int) -> void:
	var total := 0.0
	for l in lengths:
		total += l
	for i in range(count):
		# zufälliger Pfad, gewichtet nach Länge, bevorzugt nicht auf dem Berg
		var pick := -1
		for attempt in range(20):
			var r := _rng.randf() * total
			var acc := 0.0
			for j in range(lengths.size()):
				acc += lengths[j]
				if acc >= r:
					pick = j
					break
			if pick >= 0 and paths[pick][0].z > -120.0 and lengths[pick] > 8.0:
				break
		if pick < 0:
			continue
		var npc := Npc.new()
		var g := Game.Gender.FEMALE if _rng.randf() < 0.5 else Game.Gender.MALE
		var colors := {
			"skin_col": SKIN[_rng.randi() % SKIN.size()],
			"shirt_col": SHIRTS[_rng.randi() % SHIRTS.size()],
			"pants_col": PANTS[_rng.randi() % PANTS.size()],
			"hair_col": HAIR[_rng.randi() % HAIR.size()],
			"shoe_col": SHOES[_rng.randi() % SHOES.size()],
			"accent_col": SHIRTS[_rng.randi() % SHIRTS.size()],
		}
		add_child(npc)
		npc.setup(g, colors, _rng)
		npc.path = pick
		npc.s = _rng.randf() * lengths[pick]
		npc.dir = 1 if _rng.randf() < 0.5 else -1
		npc.lateral = _rng.randf_range(0.15, 0.6)
		npc.name = "Fussgaenger%d" % i
		npcs.append(npc)
		_place(npc, 0.0)


func _point(path_idx: int, s: float) -> Array:
	var pts := paths[path_idx]
	var c := cum[path_idx]
	s = clampf(s, 0.0, lengths[path_idx])
	var i := c.bsearch(s) - 1
	i = clampi(i, 0, pts.size() - 2)
	var span := maxf(c[i + 1] - c[i], 1e-5)
	var t := clampf((s - c[i]) / span, 0.0, 1.0)
	var p := pts[i].lerp(pts[i + 1], t)
	var d := pts[i + 1] - pts[i]
	d.y = 0.0
	return [p, d.normalized() if d.length_squared() > 1e-8 else Vector3.FORWARD]


func _place(npc: Npc, delta: float) -> void:
	var pd := _point(npc.path, npc.s)
	var p: Vector3 = pd[0]
	var d: Vector3 = pd[1] * float(npc.dir)
	var right := Vector3(-d.z, 0, d.x)
	var target_yaw := atan2(-d.x, -d.z)
	if npc.state == Npc.S.WALK or npc.state == Npc.S.IDLE:
		npc.facing = lerp_angle(npc.facing, target_yaw, 1.0 - exp(-8.0 * delta)) if delta > 0.0 else target_yaw
	npc.position = p + right * npc.lateral + npc.offset
	npc.rotation.y = npc.facing


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var ppos := player.global_position
	var driving := player.is_driving()
	var car: Vehicle = player.vehicle if driving and not player.vehicle.is_boat() else null
	var car_inv := car.global_transform.affine_inverse() if car else Transform3D()
	var car_speed := absf(car.forward_speed) if car else 0.0
	for npc in npcs:
		var busy := npc.update_offset(delta)
		var move := 0.0
		var dist_p := npc.position.distance_to(ppos)
		# Autos: ausweichen oder umfallen
		if car and car_speed > 2.5 and npc.position.distance_to(car.global_position) < 22.0 and not busy:
			var l := car_inv * npc.position
			var ahead := -l.z
			var reach := 2.2 + car_speed * 1.1
			if absf(l.x) < 1.45 and ahead > -2.3 and ahead < reach:
				if ahead < 2.25 and absf(l.x) < 1.1:
					npc.knock(-car.global_transform.basis.z * signf(car.forward_speed), car_speed)
					Game.play_sfx("curb", npc.position, -6.0, 1.3)
				else:
					var side := signf(l.x) if absf(l.x) > 0.15 else (1.0 if _rng.randf() < 0.5 else -1.0)
					npc.dodge(car.global_transform.basis.x * side)
			busy = npc.state != Npc.S.WALK and npc.state != Npc.S.IDLE
		if not busy:
			npc.wave_cooldown = maxf(npc.wave_cooldown - delta, 0.0)
			match npc.state:
				Npc.S.WALK:
					move = npc.speed
					# Spieler im Weg? kurz warten
					if not driving and dist_p < 1.3:
						var fwd := Vector3(-sin(npc.facing), 0, -cos(npc.facing))
						var to_p := ppos - npc.position
						to_p.y = 0.0
						if to_p.normalized().dot(fwd) > 0.5:
							move = 0.0
							npc.lateral = move_toward(npc.lateral, 0.9, delta * 0.8)
					# Spieler grüßen
					if not driving and npc.wave_cooldown <= 0.0 and dist_p < 5.5 and dist_p > 1.5 and _rng.randf() < delta * 0.6:
						var to_p2 := ppos - npc.position
						var fwd2 := Vector3(-sin(npc.facing), 0, -cos(npc.facing))
						if Vector3(to_p2.x, 0, to_p2.z).normalized().dot(fwd2) > 0.3:
							npc.state = Npc.S.WAVE
							npc.state_t = 0.0
							npc.wave_cooldown = 25.0
					npc.s += move * delta * float(npc.dir)
					if npc.s < 0.0 or npc.s > lengths[npc.path]:
						_next_path(npc)
				Npc.S.IDLE:
					npc.idle_left -= delta
					if npc.idle_left <= 0.0:
						npc.state = Npc.S.WALK
				Npc.S.WAVE:
					var to_p3 := ppos - npc.position
					npc.facing = lerp_angle(npc.facing, atan2(-to_p3.x, -to_p3.z), 1.0 - exp(-6.0 * delta))
					if npc.state_t > 2.3:
						npc.state = Npc.S.WALK
		_place(npc, delta)
		if npc.detail > 0:
			npc.animate(delta, move)
		else:
			npc.phase += move * delta * 4.0


func _next_path(npc: Npc) -> void:
	var at_end := npc.s > lengths[npc.path] * 0.5
	var pt: Vector3 = paths[npc.path][paths[npc.path].size() - 1] if at_end else paths[npc.path][0]
	var options := _neighbors(pt, npc.path)
	if options.is_empty():
		# Sackgasse: umdrehen
		npc.dir = -npc.dir
		npc.s = clampf(npc.s, 0.0, lengths[npc.path])
		return
	# Zebrastreifen (kurze Pfade mit 6 Punkten) seltener nehmen
	var choice: Array = options[_rng.randi() % options.size()]
	if paths[choice[0]].size() == 6 and options.size() > 1 and _rng.randf() < 0.55:
		choice = options[_rng.randi() % options.size()]
	npc.path = choice[0]
	if int(choice[1]) == 0:
		npc.s = 0.0
		npc.dir = 1
	else:
		npc.s = lengths[npc.path]
		npc.dir = -1
	if _rng.randf() < 0.08:
		npc.state = Npc.S.IDLE
		npc.idle_left = _rng.randf_range(1.5, 5.0)


func _process(delta: float) -> void:
	_lod_timer -= delta
	if _lod_timer > 0.0 or camera_rig == null:
		return
	_lod_timer = 0.3
	var cam3d := get_viewport().get_camera_3d()
	var cam := cam3d.global_position if cam3d else camera_rig.camera.global_position
	for npc in npcs:
		var d := npc.position.distance_to(cam)
		npc.set_detail(2 if d < 40.0 else (1 if d < 85.0 else 0))
