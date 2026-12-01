class_name Workshop
extends Node3D
## Werkstattgarage: Gebäude mit Rolltor, Grube und vollständiger Einrichtung (Regale mit Reifen,
## Werkzeugwagen, Werkbank mit Lochwand, Spinde, Ölfässer, Schleifbock, Wagenheber, Kompressor,
## Leuchtstoffröhren, sechseckige Wandleuchten). Fährt man mit einem Auto hinein und hält an, öffnet
## sich das Werkstatt-Menü (WorkshopMenu).
##
## Lokales System: Ursprung = Mitte der Grundfläche auf Bodenhöhe, +Z = Vorderseite (Tor zur Straße).

signal car_ready(workshop: Workshop, car: Car)

const W := 10.0
const D := 12.0
const WALL := 0.3
const HEIGHT := 4.6
const DOOR_W := 4.8
const DOOR_H := 3.5
const APRON := 6.5
const PIT := Rect2(-0.45, -2.9, 0.9, 5.0)      ## Grube (x, z, Breite, Länge)
const PIT_DEPTH := 1.3
## Stellplatz (lokal), in dem ein Auto als „in der Werkstatt“ gilt
const BAY := Rect2(-2.3, -4.6, 4.6, 8.4)

const M := preload("res://scripts/city/mesh_builder.gd")
const PLAIN := 0
const BRICK := 1
const CONCRETE := 2
const METAL := 3
const DOOR := 4
const LAMP := 5
const RUBBER := 6
const WOOD := 7
const HAZARD := 8
const WINDOW := 9
const CHROME := 10
const PEGBOARD := 11
const SIGN := 12
const GRATE := 13
const PLASTER := 14
const PLASTIC := 15

var title := "Werkstatt"
var player: Player
var door_open := 0.0
var menu_open := false
var _door_target := 0.0
var _door: MeshInstance3D
var _door_body: StaticBody3D
var _lights: Array[Light3D] = []
var _ambience: AudioStreamPlayer3D
var _check := 0.0
var _rest := 0.0
var _armed := true                      ## erst wieder öffnen, nachdem das Auto den Stellplatz verlassen hat
var _near := false

static var _mesh: ArrayMesh
static var _boxes: Array = []           ## Kollisionsboxen [Transform3D, Größe]
static var _material: ShaderMaterial


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/workshop.gdshader")
	return _material


func _ready() -> void:
	add_to_group("workshops")
	if _mesh == null:
		_build_static()
	var mi := MeshInstance3D.new()
	mi.name = "Gebaeude"
	mi.mesh = _mesh
	mi.material_override = material()
	mi.visibility_range_end = 260.0
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_WORLD
	body.collision_mask = 0
	add_child(body)
	for b in _boxes:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = b[1]
		cs.shape = sh
		cs.transform = b[0]
		body.add_child(cs)
	# Rolltor (bewegt sich nach oben in den Kasten)
	var door_holder := Node3D.new()
	door_holder.position = Vector3(0, DOOR_H, D * 0.5 - WALL * 0.5)
	add_child(door_holder)
	_door = MeshInstance3D.new()
	_door.mesh = _door_mesh()
	_door.material_override = material()
	door_holder.add_child(_door)
	_door_body = StaticBody3D.new()
	_door_body.collision_layer = Game.LAYER_WORLD
	var dcs := CollisionShape3D.new()
	var dsh := BoxShape3D.new()
	dsh.size = Vector3(DOOR_W, DOOR_H, 0.12)
	dcs.shape = dsh
	dcs.position = Vector3(0, DOOR_H * 0.5, D * 0.5 - WALL * 0.5)
	_door_body.add_child(dcs)
	add_child(_door_body)
	# Licht
	for p: Vector3 in [Vector3(0, HEIGHT - 0.5, -2.6), Vector3(0, HEIGHT - 0.5, 2.0)]:
		var l := OmniLight3D.new()
		l.position = p
		l.omni_range = 9.5
		l.light_energy = 1.5
		l.light_color = Color(1.0, 0.97, 0.9)
		l.shadow_enabled = false
		add_child(l)
		_lights.append(l)
	# Schilder
	_label("WERKSTATT", Vector3(0, DOOR_H + 0.72, D * 0.5 + 0.13), 150, Color(1.0, 0.82, 0.25))
	_label(title, Vector3(0, DOOR_H + 0.38, D * 0.5 + 0.13), 64, Color(1, 1, 1))
	_label("Tuning · Lack · Reparatur", Vector3(0, 2.55, -D * 0.5 + WALL + 0.08), 52, Color(1.0, 0.85, 0.3), false)
	_ambience = AudioStreamPlayer3D.new()
	_ambience.stream = CarAudio.loop_stream("garage_ambience")
	_ambience.unit_size = 4.0
	_ambience.max_distance = 30.0
	_ambience.volume_db = -6.0
	_ambience.position = Vector3(0, 3.0, 0)
	add_child(_ambience)
	_set_lights(false)


func _label(text: String, pos: Vector3, size: int, col: Color, front := true) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = Game.font_black
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = col
	l.outline_size = 18
	l.outline_modulate = Color(0.12, 0.1, 0.1, 0.9)
	l.position = pos
	if not front:
		l.rotation.y = 0.0
	l.double_sided = false
	l.visibility_range_end = 120.0
	add_child(l)


func _set_lights(on: bool) -> void:
	for l in _lights:
		l.visible = on
	if on and _ambience.stream and not _ambience.playing:
		_ambience.play()
	elif not on and _ambience.playing:
		_ambience.stop()


## Weltpunkt im lokalen System
func to_local_point(p: Vector3) -> Vector3:
	return global_transform.affine_inverse() * p


func bay_contains(p: Vector3) -> bool:
	var l := to_local_point(p)
	return BAY.has_point(Vector2(l.x, l.z)) and absf(l.y) < 2.5


## Position/Blickrichtung für ein Auto, das die Werkstatt verlässt (rückwärts eingeparkt -> Front zum Tor)
func exit_transform() -> Transform3D:
	var yaw := global_rotation.y
	return Transform3D(Basis(Vector3.UP, yaw + PI), global_transform * Vector3(0, 0.15, -0.4))


## Platz vor dem Tor (z. B. für Tests)
func entrance_point(dist := 8.0) -> Vector3:
	return global_transform * Vector3(0, 0.1, D * 0.5 + dist)


func _physics_process(delta: float) -> void:
	_check -= delta
	if player == null:
		return
	var pl_pos := player.global_position
	var d := global_position.distance_to(pl_pos)
	var near := d < 70.0
	if near != _near:
		_near = near
		_set_lights(near)
	# Tor öffnet sich, wenn man (im Auto oder zu Fuß) davorsteht
	var local := to_local_point(pl_pos)
	var want_open := menu_open or (absf(local.x) < 7.0 and local.z > -D * 0.5 and local.z < D * 0.5 + 16.0)
	var target := 1.0 if want_open else 0.0
	if target != _door_target:
		_door_target = target
		Game.play_sfx("roller_door", global_transform * Vector3(0, DOOR_H, D * 0.5), -4.0)
	if door_open != _door_target:
		door_open = move_toward(door_open, _door_target, delta / 2.4)
		var s := lerpf(1.0, 0.04, door_open)
		_door.scale = Vector3(1, s, 1)
		var cs := _door_body.get_child(0) as CollisionShape3D
		if cs.disabled != (door_open > 0.5):
			cs.disabled = door_open > 0.5
	# Auto auf dem Stellplatz?
	if menu_open:
		return
	if d > 40.0:
		_armed = true
		return
	var car := player.vehicle as Car if player.is_driving() else null
	if car == null or not bay_contains(car.global_position):
		_armed = true
		_rest = 0.0
		if player.hint_override.begins_with("[E] Werkstatt"):
			player.hint_override = ""
		return
	if not _armed:
		return
	player.hint_override = "[E] Werkstatt öffnen  (anhalten)"
	if absf(car.forward_speed) < 1.0:
		_rest += delta
	else:
		_rest = 0.0
	if _rest > 0.9 or (Input.is_action_just_pressed("interact") and absf(car.forward_speed) < 2.5):
		_armed = false
		_rest = 0.0
		player.hint_override = ""
		car_ready.emit(self, car)


## Menü wurde geschlossen: Auto gewendet vor das Tor stellen
func release_car(car: Car) -> void:
	menu_open = false
	_armed = false
	if car and is_instance_valid(car):
		var xf := exit_transform()
		car.place(xf.origin, global_rotation.y + PI)
		car.set_active(true)


# ============================================================================================
# Geometrie (einmal für alle Werkstätten)
# ============================================================================================

static func _box(mb: MeshBuilder, lo: Vector3, hi: Vector3, col: Color, mat: int, collide := false, rnd := 0.0, rot := Basis()) -> void:
	var c := (lo + hi) * 0.5
	var size := (hi - lo).abs()
	mb.add_box(Transform3D(rot, c), size, col, mat, rnd)
	if collide:
		_boxes.append([Transform3D(rot, c), size])


static func _door_mesh() -> ArrayMesh:
	var mb := MeshBuilder.new()
	# hängt vom Kasten nach unten (Ursprung = Oberkante der Öffnung)
	mb.add_box(Transform3D(Basis(), Vector3(0, -DOOR_H * 0.5, 0)), Vector3(DOOR_W - 0.06, DOOR_H, 0.06), Color(0.72, 0.74, 0.76), DOOR)
	mb.add_box(Transform3D(Basis(), Vector3(0, -DOOR_H + 0.04, 0)), Vector3(DOOR_W - 0.06, 0.08, 0.1), Color(0.2, 0.2, 0.22), PLASTIC)
	mb.add_box(Transform3D(Basis(), Vector3(0, -DOOR_H + 0.6, 0.05)), Vector3(0.3, 0.06, 0.04), Color(0.25, 0.25, 0.27), METAL)
	return mb.commit()


static func _build_static() -> void:
	_boxes.clear()
	var mb := MeshBuilder.new()
	var hx := W * 0.5
	var hz := D * 0.5
	var ix := hx - WALL
	var iz := hz - WALL
	var brick_out := Color(0.62, 0.3, 0.22)
	var brick_in := Color(0.72, 0.72, 0.7)
	var concrete := Color(0.62, 0.62, 0.6)
	# --- Boden: Estrich, Montagegrube mit Gitterrost abgedeckt ---
	var px0 := PIT.position.x
	var px1 := PIT.position.x + PIT.size.x
	var pz0 := PIT.position.y
	var pz1 := PIT.position.y + PIT.size.y
	_box(mb, Vector3(-ix, -0.3, -iz), Vector3(ix, 0.0, iz), concrete, CONCRETE, true)
	_box(mb, Vector3(px0, 0.0, pz0), Vector3(px1, 0.012, pz1), Color(0.45, 0.46, 0.48), GRATE)
	for e: Array in [[Vector3(px0 - 0.12, 0.0, pz0 - 0.12), Vector3(px0, 0.014, pz1 + 0.12)], [Vector3(px1, 0.0, pz0 - 0.12), Vector3(px1 + 0.12, 0.014, pz1 + 0.12)],
			[Vector3(px0, 0.0, pz0 - 0.12), Vector3(px1, 0.014, pz0)], [Vector3(px0, 0.0, pz1), Vector3(px1, 0.014, pz1 + 0.12)]]:
		_box(mb, e[0], e[1], WHITE, HAZARD)
	# Warnstreifen-Rahmen um den Stellplatz, Bodenablauf
	for e: Array in [[Vector3(-2.7, 0.0, -4.9), Vector3(-2.6, 0.006, 4.4)], [Vector3(2.6, 0.0, -4.9), Vector3(2.7, 0.006, 4.4)],
			[Vector3(-2.7, 0.0, -4.9), Vector3(2.7, 0.006, -4.8)]]:
		_box(mb, e[0], e[1], Color(0.95, 0.78, 0.1), PLAIN)
	_box(mb, Vector3(-1.2, 0.0, 4.6), Vector3(1.2, 0.008, 4.85), Color(0.5, 0.5, 0.52), GRATE)
	# --- Wände (außen roter Ziegel, innen hell gestrichener Ziegel) ---
	var dh := DOOR_W * 0.5
	var walls := [
		# [lo, hi, Seite der Innenfläche]
		[Vector3(-hx, 0.0, -hz), Vector3(hx, HEIGHT, -iz)],
		[Vector3(-hx, 0.0, -iz), Vector3(-ix, HEIGHT, iz)],
		[Vector3(ix, 0.0, -iz), Vector3(hx, HEIGHT, iz)],
		[Vector3(-hx, 0.0, iz), Vector3(-dh, HEIGHT, hz)],
		[Vector3(dh, 0.0, iz), Vector3(hx, HEIGHT, hz)],
		[Vector3(-dh, DOOR_H, iz), Vector3(dh, HEIGHT, hz)],
	]
	for wl in walls:
		var lo: Vector3 = wl[0]
		var hi: Vector3 = wl[1]
		var c := (lo + hi) * 0.5
		var size := hi - lo
		_boxes.append([Transform3D(Basis(), c), size])
		# Außen- und Innenseiten getrennt einfärben
		mb.add_box(Transform3D(Basis(), c), size, brick_in, BRICK, 0.3, M.FACES_ALL & ~(M.FACE_NY))
	# Außenhaut (leicht vor den Wänden): roter Ziegel
	var o := 0.012
	var Q := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3) -> void:
		CarBodyGen.quad_dir_s(mb, a, b, c, d, want, brick_out, BRICK)
	Q.call(Vector3(-hx - o, 0, -hz - o), Vector3(-hx - o, HEIGHT, -hz - o), Vector3(hx + o, HEIGHT, -hz - o), Vector3(hx + o, 0, -hz - o), Vector3.FORWARD)
	Q.call(Vector3(-hx - o, 0, hz + o), Vector3(-hx - o, HEIGHT, hz + o), Vector3(-hx - o, HEIGHT, -hz - o), Vector3(-hx - o, 0, -hz - o), Vector3.LEFT)
	Q.call(Vector3(hx + o, 0, -hz - o), Vector3(hx + o, HEIGHT, -hz - o), Vector3(hx + o, HEIGHT, hz + o), Vector3(hx + o, 0, hz + o), Vector3.RIGHT)
	for seg: Array in [[-hx - o, -dh], [dh, hx + o]]:
		Q.call(Vector3(seg[1], 0, hz + o), Vector3(seg[1], HEIGHT, hz + o), Vector3(seg[0], HEIGHT, hz + o), Vector3(seg[0], 0, hz + o), Vector3.BACK)
	Q.call(Vector3(dh, DOOR_H, hz + o), Vector3(dh, HEIGHT, hz + o), Vector3(-dh, HEIGHT, hz + o), Vector3(-dh, DOOR_H, hz + o), Vector3.BACK)
	# Laibung des Tors (Ziegel)
	for side: float in [-1.0, 1.0]:
		CarBodyGen.quad_dir_s(mb, Vector3(side * dh, 0, iz), Vector3(side * dh, DOOR_H, iz), Vector3(side * dh, DOOR_H, hz + o), Vector3(side * dh, 0, hz + o),
				Vector3(-side, 0, 0), brick_out, BRICK)
	# Betonsockel außen
	for wl: Array in [[Vector3(-hx - 0.03, 0, -hz - 0.03), Vector3(hx + 0.03, 0.35, -hz)], [Vector3(-hx - 0.03, 0, -hz), Vector3(-hx, 0.35, hz + 0.03)],
			[Vector3(hx, 0, -hz), Vector3(hx + 0.03, 0.35, hz + 0.03)], [Vector3(-hx - 0.03, 0, hz), Vector3(-dh - 0.12, 0.35, hz + 0.03)],
			[Vector3(dh + 0.12, 0, hz), Vector3(hx + 0.03, 0.35, hz + 0.03)]]:
		_box(mb, wl[0], wl[1], Color(0.55, 0.55, 0.53), CONCRETE)
	# Sockel innen (dunkelgrau gestrichen), Sockel außen (Beton)
	for s: Array in [[Vector3(-ix, 0, -iz), Vector3(ix, 0.35, -iz + 0.02)], [Vector3(-ix, 0, -iz), Vector3(-ix + 0.02, 0.35, iz)], [Vector3(ix - 0.02, 0, -iz), Vector3(ix, 0.35, iz)]]:
		_box(mb, s[0], s[1], Color(0.3, 0.31, 0.33), PLASTER)
	# Torrahmen (Stahl, gelb-schwarze Kante), Rolltorkasten
	for side: float in [-1.0, 1.0]:
		_box(mb, Vector3(side * dh - 0.12, 0, hz - 0.02), Vector3(side * dh + 0.12, DOOR_H + 0.1, hz + 0.06), Color(0.25, 0.26, 0.28), METAL)
		_box(mb, Vector3(side * dh - 0.1, 0, hz + 0.06), Vector3(side * dh + 0.1, 1.0, hz + 0.08), WHITE, HAZARD)
	_box(mb, Vector3(-dh - 0.12, DOOR_H, hz - 0.02), Vector3(dh + 0.12, DOOR_H + 0.12, hz + 0.06), Color(0.25, 0.26, 0.28), METAL)
	_box(mb, Vector3(-dh - 0.1, DOOR_H + 0.02, iz - 0.6), Vector3(dh + 0.1, DOOR_H + 0.5, iz - 0.02), Color(0.45, 0.46, 0.48), METAL)
	# --- Dach (Decke innen, Attika außen) ---
	_box(mb, Vector3(-hx, HEIGHT, -hz), Vector3(hx, HEIGHT + 0.3, hz), Color(0.85, 0.85, 0.83), PLASTER, true)
	for e: Array in [[Vector3(-hx - 0.05, HEIGHT + 0.3, -hz - 0.05), Vector3(hx + 0.05, HEIGHT + 0.6, -hz + 0.2)],
			[Vector3(-hx - 0.05, HEIGHT + 0.3, hz - 0.2), Vector3(hx + 0.05, HEIGHT + 0.6, hz + 0.05)],
			[Vector3(-hx - 0.05, HEIGHT + 0.3, -hz), Vector3(-hx + 0.2, HEIGHT + 0.6, hz)],
			[Vector3(hx - 0.2, HEIGHT + 0.3, -hz), Vector3(hx + 0.05, HEIGHT + 0.6, hz)]]:
		_box(mb, e[0], e[1], Color(0.36, 0.37, 0.4), METAL)
	# Deckenträger
	for z: float in [-3.0, 0.0, 3.0]:
		_box(mb, Vector3(-ix, HEIGHT - 0.28, z - 0.1), Vector3(ix, HEIGHT, z + 0.1), Color(0.4, 0.42, 0.45), METAL)
	# Vorplatz (Beton) bis zum Gehweg
	_box(mb, Vector3(-3.4, -0.3, hz), Vector3(3.4, 0.0, hz + APRON), Color(0.66, 0.66, 0.64), CONCRETE, true)
	for side: float in [-1.0, 1.0]:
		_box(mb, Vector3(side * 3.4 - 0.08, 0.0, hz), Vector3(side * 3.4 + 0.08, 0.06, hz + APRON - 0.2), WHITE, HAZARD)
	# --- Licht: Leuchtstoffröhren an der Decke, sechseckige Wandleuchten ---
	for x: float in [-1.7, 1.7]:
		_box(mb, Vector3(x - 0.16, HEIGHT - 0.4, -4.5), Vector3(x + 0.16, HEIGHT - 0.3, 4.0), Color(0.88, 0.88, 0.9), METAL)
		_box(mb, Vector3(x - 0.11, HEIGHT - 0.44, -4.4), Vector3(x + 0.11, HEIGHT - 0.4, 3.9), WHITE, LAMP)
		for z: float in [-4.2, 3.7]:
			_box(mb, Vector3(x - 0.01, HEIGHT - 0.3, z - 0.01), Vector3(x + 0.01, HEIGHT, z + 0.01), Color(0.3, 0.3, 0.3), METAL)
	for side: float in [-1.0, 1.0]:
		for z: float in [-3.4, 2.2]:
			var c := Vector3(side * (ix - 0.06), 3.55, z)
			mb.add_cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5 * side), c), 0.34, 0.34, 0.08, 6, Color(0.2, 0.2, 0.22), METAL, 0.0, true, true)
			mb.add_cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5 * side), c - Vector3(side * 0.02, 0, 0)), 0.28, 0.28, 0.08, 6, WHITE, LAMP, 0.0, true, true)
	# Fenster in der Rückwand
	for x: float in [-2.6, 2.6]:
		_box(mb, Vector3(x - 0.9, 2.7, -iz - 0.01), Vector3(x + 0.9, 3.7, -iz + 0.02), WHITE, WINDOW)
		_box(mb, Vector3(x - 0.98, 2.62, -iz), Vector3(x + 0.98, 2.7, -iz + 0.1), Color(0.3, 0.3, 0.32), METAL)
	# Schild an der Rückwand (Leuchtschrift-Hintergrund)
	_box(mb, Vector3(-1.6, 2.25, -iz), Vector3(1.6, 2.85, -iz + 0.05), Color(0.12, 0.13, 0.16), METAL)
	# Außenleuchte über dem Tor, Schildkasten
	_box(mb, Vector3(-2.6, DOOR_H + 0.2, hz + 0.02), Vector3(2.6, DOOR_H + 1.0, hz + 0.1), Color(0.12, 0.13, 0.16), METAL)
	for side: float in [-1.0, 1.0]:
		_box(mb, Vector3(side * 3.6 - 0.15, 3.2, hz + 0.02), Vector3(side * 3.6 + 0.15, 3.3, hz + 0.4), Color(0.2, 0.2, 0.22), METAL)
		_box(mb, Vector3(side * 3.6 - 0.12, 3.15, hz + 0.1), Vector3(side * 3.6 + 0.12, 3.2, hz + 0.38), WHITE, LAMP)
	_furnish(mb, ix, iz)
	_mesh = mb.commit()


const WHITE := Color(1, 1, 1)


static func _tire(mb: MeshBuilder, c: Vector3, axis: Basis, r := 0.33, w := 0.22, rim := true) -> void:
	mb.add_cylinder(Transform3D(axis, c - axis.y * (w * 0.5)), r, r, w, 16, Color(0.1, 1.0, 0.0), RUBBER, 0.0, true, true)
	if rim:
		mb.add_cylinder(Transform3D(axis, c - axis.y * (w * 0.5 + 0.004)), r * 0.62, r * 0.62, w + 0.008, 12, Color(0.75, 0.76, 0.78), CHROME, 0.0, true, true)


static func _furnish(mb: MeshBuilder, ix: float, iz: float) -> void:
	var red := Color(0.78, 0.12, 0.1)
	var grey := Color(0.42, 0.44, 0.47)
	var dark := Color(0.16, 0.17, 0.19)
	var blue := Color(0.15, 0.32, 0.62)
	# --- links hinten: Schwerlastregal mit Reifen und Felgen ---
	var sx := -ix + 0.35
	_shelf(mb, Vector3(sx, 0, -iz + 1.5), 2.6, 0.62, 2.5, Color(0.2, 0.36, 0.7), true)
	for lvl in range(3):
		var y := 0.12 + lvl * 0.8
		for k in range(4):
			var z := -iz + 0.45 + k * 0.62
			if lvl == 2 and k == 3:
				continue
			_tire(mb, Vector3(sx, y + 0.33, z), Basis(Vector3.RIGHT, PI * 0.5), 0.3, 0.22, lvl == 0 or k % 2 == 0)
	# Reifenstapel daneben
	for k in range(4):
		_tire(mb, Vector3(-ix + 0.55, 0.12 + k * 0.23, -iz + 3.4), Basis(), 0.34, 0.22, false)
	# --- links Mitte: Spinde (weiß) ---
	for k in range(4):
		var z0 := -1.9 + k * 0.62
		_box(mb, Vector3(-ix, 0.0, z0), Vector3(-ix + 0.55, 1.95, z0 + 0.6), Color(0.92, 0.92, 0.9), METAL, k == 0 or k == 3)
		for v in range(3):
			_box(mb, Vector3(-ix + 0.551, 1.5 + v * 0.06, z0 + 0.15), Vector3(-ix + 0.56, 1.53 + v * 0.06, z0 + 0.45), dark, PLAIN)
		_box(mb, Vector3(-ix + 0.551, 0.95, z0 + 0.5), Vector3(-ix + 0.57, 1.1, z0 + 0.53), grey, CHROME)
	_boxes.append([Transform3D(Basis(), Vector3(-ix + 0.275, 0.975, -0.67)), Vector3(0.55, 1.95, 2.48)])
	# --- links vorne: Schleifbock auf Ständer, Werkzeugwagen, Wagenheber ---
	_box(mb, Vector3(-ix + 0.3, 0.0, 1.2), Vector3(-ix + 0.6, 0.06, 1.5), dark, METAL)
	mb.add_cylinder(Transform3D(Basis(), Vector3(-ix + 0.45, 0.06, 1.35)), 0.05, 0.05, 0.9, 8, grey, METAL)
	_box(mb, Vector3(-ix + 0.3, 0.96, 1.25), Vector3(-ix + 0.6, 1.12, 1.45), Color(0.2, 0.45, 0.3), METAL)
	for dz: float in [-0.16, 0.16]:
		mb.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-ix + 0.45, 1.04, 1.35 + dz - 0.03)), 0.1, 0.1, 0.06, 14, Color(0.5, 0.5, 0.52), METAL, 0.0, true, true)
	_cart(mb, Vector3(-ix + 0.8, 0, 2.4), Color(0.85, 0.15, 0.12))
	_jack(mb, Vector3(-2.0, 0, 3.6))
	# --- rechts hinten: Regal mit Kartons, Ölkanistern ---
	var rx := ix - 0.35
	_shelf(mb, Vector3(rx, 0, -iz + 1.3), 2.2, 0.62, 2.5, grey, false)
	var cols := [Color(0.75, 0.6, 0.38), Color(0.8, 0.66, 0.42), Color(0.9, 0.2, 0.15), Color(0.2, 0.4, 0.85), Color(0.95, 0.75, 0.15)]
	for lvl in range(3):
		var y := 0.15 + lvl * 0.8
		for k in range(3):
			var z := -iz + 0.45 + k * 0.65
			var c: Color = cols[(lvl * 3 + k) % cols.size()]
			if (lvl + k) % 2 == 0:
				_box(mb, Vector3(rx - 0.25, y, z - 0.25), Vector3(rx + 0.25, y + 0.45, z + 0.25), c, PLAIN, false, 0.2)
			else:
				for q in range(3):
					_box(mb, Vector3(rx - 0.2, y, z - 0.24 + q * 0.17), Vector3(rx, y + 0.3, z - 0.1 + q * 0.17), c, PLASTIC)
	# --- rechts Mitte: Werkbank mit Lochwand und Werkzeug ---
	var bz0 := -2.5
	var bz1 := 0.3
	_box(mb, Vector3(ix - 0.75, 0.88, bz0), Vector3(ix, 0.95, bz1), Color(0.62, 0.42, 0.24), WOOD, true)
	for z: float in [bz0 + 0.05, bz1 - 0.1]:
		for x: float in [ix - 0.7, ix - 0.08]:
			_box(mb, Vector3(x, 0.0, z), Vector3(x + 0.06, 0.88, z + 0.06), dark, METAL)
	_box(mb, Vector3(ix - 0.7, 0.2, bz0 + 0.05), Vector3(ix - 0.05, 0.24, bz1 - 0.05), dark, METAL)
	_box(mb, Vector3(ix - 0.6, 0.6, bz0 + 0.3), Vector3(ix - 0.05, 0.86, bz0 + 1.1), red, METAL)
	for k in range(3):
		_box(mb, Vector3(ix - 0.605, 0.64 + k * 0.075, bz0 + 0.45), Vector3(ix - 0.6, 0.66 + k * 0.075, bz0 + 0.95), Color(0.75, 0.75, 0.77), CHROME)
	# Schraubstock
	_box(mb, Vector3(ix - 0.7, 0.95, bz1 - 0.5), Vector3(ix - 0.45, 1.1, bz1 - 0.25), blue, METAL)
	_box(mb, Vector3(ix - 0.78, 1.0, bz1 - 0.42), Vector3(ix - 0.7, 1.08, bz1 - 0.33), Color(0.6, 0.6, 0.62), CHROME)
	# Lochwand + Werkzeuge (Silhouetten)
	_box(mb, Vector3(ix - 0.03, 1.1, bz0), Vector3(ix, 2.3, bz1), Color(0.75, 0.62, 0.42), PEGBOARD)
	var t := 0
	var z := bz0 + 0.2
	while z < bz1 - 0.15:
		var len := 0.18 + 0.12 * float(t % 3)
		_box(mb, Vector3(ix - 0.06, 1.95 - len, z - 0.02), Vector3(ix - 0.03, 1.95, z + 0.02), Color(0.7, 0.71, 0.73), CHROME)
		_box(mb, Vector3(ix - 0.06, 1.25, z - 0.05), Vector3(ix - 0.03, 1.45, z + 0.05), [red, blue, Color(0.95, 0.75, 0.1)][t % 3], PLASTIC)
		z += 0.16
		t += 1
	# Werkzeug auf der Bank
	_box(mb, Vector3(ix - 0.5, 0.95, bz0 + 1.4), Vector3(ix - 0.2, 1.08, bz0 + 1.75), red, METAL)
	mb.add_cylinder(Transform3D(Basis(), Vector3(ix - 0.35, 0.95, bz0 + 2.1)), 0.06, 0.06, 0.2, 10, Color(0.2, 0.5, 0.25), PLASTIC)
	# --- rechts vorne: roter Werkzeugschrank (rollbar), Ölfässer ---
	_box(mb, Vector3(ix - 0.6, 0.08, 0.9), Vector3(ix - 0.02, 1.05, 2.3), red, METAL, true)
	for k in range(6):
		var y := 0.14 + k * 0.15
		_box(mb, Vector3(ix - 0.605, y, 0.95), Vector3(ix - 0.6, y + 0.13, 2.25), Color(0.7, 0.1, 0.08), METAL)
		_box(mb, Vector3(ix - 0.63, y + 0.05, 1.3), Vector3(ix - 0.605, y + 0.07, 1.9), Color(0.8, 0.8, 0.82), CHROME)
	_box(mb, Vector3(ix - 0.62, 1.05, 0.88), Vector3(ix, 1.09, 2.32), dark, PLASTIC)
	_box(mb, Vector3(ix - 0.55, 1.09, 1.0), Vector3(ix - 0.05, 1.55, 2.2), Color(0.8, 0.14, 0.11), METAL)
	for k in range(4):
		mb.add_cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(ix - 0.06 - (k % 2) * 0.5, 0.04, 0.95 + (k / 2) * 1.3)), 0.04, 0.04, 0.04, 8, dark, RUBBER)
	for k in range(2):
		var bc := Vector3(ix - 0.42, 0.0, 3.0 + k * 0.62)
		mb.add_cylinder(Transform3D(Basis(), bc), 0.29, 0.29, 0.88, 18, [Color(0.2, 0.35, 0.7), Color(0.85, 0.2, 0.15)][k], METAL, 0.0, true)
		for y: float in [0.28, 0.6]:
			mb.add_cylinder(Transform3D(Basis(), bc + Vector3(0, y, 0)), 0.3, 0.3, 0.03, 18, Color(0.15, 0.15, 0.16), METAL)
		_boxes.append([Transform3D(Basis(), bc + Vector3(0, 0.44, 0)), Vector3(0.58, 0.88, 0.58)])
	# --- Rückwand: Kompressor, Schlauchtrommel, Stoßstange an der Wand ---
	_box(mb, Vector3(-1.0, 0.0, -iz + 0.05), Vector3(-0.2, 0.75, -iz + 0.55), Color(0.85, 0.2, 0.12), METAL, true)
	mb.add_cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(-0.2, 0.32, -iz + 0.3)), 0.25, 0.25, 0.8, 16, Color(0.85, 0.2, 0.12), METAL, 0.0, true, true)
	mb.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(1.2, 1.6, -iz + 0.02)), 0.3, 0.3, 0.12, 16, Color(0.95, 0.75, 0.12), PLASTIC, 0.0, true, true)
	mb.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(1.2, 1.6, -iz + 0.13)), 0.2, 0.2, 0.02, 16, dark, RUBBER, 0.0, true, true)
	_box(mb, Vector3(0.4, 1.0, -iz), Vector3(2.4, 1.25, -iz + 0.12), Color(0.15, 0.15, 0.16), PLASTIC)
	# Feuerlöscher, Uhr
	mb.add_cylinder(Transform3D(Basis(), Vector3(-ix + 0.15, 0.3, 0.5)), 0.08, 0.08, 0.5, 10, red, METAL, 0.0, true)
	mb.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 3.6, -iz + 0.0)), 0.25, 0.25, 0.05, 20, Color(0.95, 0.95, 0.93), PLAIN, 0.0, true)


static func _shelf(mb: MeshBuilder, base: Vector3, length: float, depth: float, h: float, col: Color, heavy: bool) -> void:
	var hz := length * 0.5
	var hd := depth * 0.5
	for x: float in [-hd, hd - 0.05]:
		for z: float in [-hz, hz - 0.05]:
			_box(mb, base + Vector3(x, 0, z), base + Vector3(x + 0.05, h, z + 0.05), col, METAL)
	for k in range(4):
		var y := 0.1 + k * 0.8
		if y > h:
			break
		_box(mb, base + Vector3(-hd, y, -hz), base + Vector3(hd, y + 0.03, hz), Color(0.55, 0.56, 0.58) if not heavy else Color(0.7, 0.45, 0.2), METAL if not heavy else WOOD)
		_box(mb, base + Vector3(-hd, y + 0.03, -hz), base + Vector3(-hd + 0.03, y + 0.09, hz), Color(0.95, 0.55, 0.1), METAL)
	_boxes.append([Transform3D(Basis(), base + Vector3(0, h * 0.5, 0)), Vector3(depth, h, length)])


static func _cart(mb: MeshBuilder, base: Vector3, col: Color) -> void:
	_box(mb, base + Vector3(-0.3, 0.1, -0.4), base + Vector3(0.3, 0.85, 0.4), col, METAL)
	for k in range(3):
		_box(mb, base + Vector3(0.3, 0.2 + k * 0.22, -0.35), base + Vector3(0.31, 0.38 + k * 0.22, 0.35), col.darkened(0.25), METAL)
	_box(mb, base + Vector3(-0.32, 0.85, -0.42), base + Vector3(0.32, 0.88, 0.42), Color(0.15, 0.15, 0.16), PLASTIC)
	for k in range(4):
		var dx := -0.25 if k % 2 == 0 else 0.25
		var dz := -0.35 if k < 2 else 0.35
		mb.add_cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), base + Vector3(dx - 0.02, 0.05, dz)), 0.05, 0.05, 0.04, 8, Color(0.1, 0.1, 0.1), RUBBER)
	_box(mb, base + Vector3(-0.12, 0.88, -0.2), base + Vector3(0.12, 0.92, 0.1), Color(0.75, 0.76, 0.78), CHROME)


static func _jack(mb: MeshBuilder, base: Vector3) -> void:
	var red := Color(0.82, 0.12, 0.1)
	_box(mb, base + Vector3(-0.18, 0.06, -0.5), base + Vector3(0.18, 0.18, 0.4), red, METAL)
	mb.add_cylinder(Transform3D(Basis(Vector3.RIGHT, -0.9), base + Vector3(0, 0.15, 0.35)), 0.025, 0.025, 1.1, 8, Color(0.6, 0.6, 0.62), CHROME)
	_box(mb, base + Vector3(-0.12, 0.18, -0.55), base + Vector3(0.12, 0.24, -0.35), Color(0.2, 0.2, 0.22), METAL)
	for dx: float in [-0.16, 0.16]:
		mb.add_cylinder(Transform3D(Basis(Vector3.BACK, PI * 0.5), base + Vector3(dx - 0.02, 0.06, -0.4)), 0.06, 0.06, 0.04, 8, Color(0.1, 0.1, 0.1), RUBBER)
