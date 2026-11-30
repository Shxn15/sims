class_name Door
extends AnimatableBody3D
## Drehtür. Ursprung = Scharnier unten, das Türblatt reicht entlang +X, Außenseite = +Z.
## Öffnet nach innen (-Z). Mit [E] öffnen/schließen (siehe Player).

const OPEN_ANGLE := deg_to_rad(96.0)

var width := 1.0
var height := 2.1
var thickness := 0.07
var color := Color(0.8, 0.3, 0.25)
var glass_door := false
var building := -1
var is_open := false

var _angle := 0.0
var _target := 0.0
var _speed := 0.0

static var _mesh_cache := {}


func build() -> void:
	sync_to_physics = true
	collision_layer = Game.LAYER_WORLD
	collision_mask = 0
	add_to_group("doors")
	var mi := MeshInstance3D.new()
	mi.mesh = _panel_mesh(width, height, thickness, color, glass_door)
	mi.material_override = CityProps.prop_material()
	add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width - 0.04, height - 0.02, thickness)
	col.shape = shape
	col.position = Vector3(width * 0.5, height * 0.5, 0.0)
	add_child(col)


static func _panel_mesh(w: float, h: float, t: float, col: Color, glass: bool) -> ArrayMesh:
	var key := "%.2f_%.2f_%s_%s" % [w, h, col.to_html(), glass]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mb := MeshBuilder.new()
	var M := MeshBuilder
	if glass:
		var frame := col.darkened(0.1)
		var fw := 0.1
		mb.add_box(Transform3D(Basis(), Vector3(w * 0.5, fw * 0.5 + 0.01, 0)), Vector3(w - 0.04, fw, t), frame, M.MAT_METAL)
		mb.add_box(Transform3D(Basis(), Vector3(w * 0.5, h - fw * 0.5 - 0.01, 0)), Vector3(w - 0.04, fw, t), frame, M.MAT_METAL)
		mb.add_box(Transform3D(Basis(), Vector3(fw * 0.5 + 0.02, h * 0.5, 0)), Vector3(fw, h - 0.02, t), frame, M.MAT_METAL)
		mb.add_box(Transform3D(Basis(), Vector3(w - fw * 0.5 - 0.02, h * 0.5, 0)), Vector3(fw, h - 0.02, t), frame, M.MAT_METAL)
		mb.add_box(Transform3D(Basis(), Vector3(w * 0.5, h * 0.5, 0)), Vector3(w - 0.2, h - 0.2, 0.012), Color(0.62, 0.8, 0.9), M.MAT_GLOSSY)
		mb.add_box(Transform3D(Basis(), Vector3(w - 0.2, h * 0.48, t * 0.5 + 0.03)), Vector3(0.04, 0.5, 0.04), Color(0.75, 0.77, 0.8), M.MAT_METAL)
		mb.add_box(Transform3D(Basis(), Vector3(w - 0.2, h * 0.48, -t * 0.5 - 0.03)), Vector3(0.04, 0.5, 0.04), Color(0.75, 0.77, 0.8), M.MAT_METAL)
	else:
		mb.add_rounded_box(Transform3D(Basis(), Vector3(w * 0.5, h * 0.5, 0)), Vector3(w - 0.04, h - 0.02, t), 0.02, col, M.MAT_GLOSSY)
		# Kassetten
		for k in range(2):
			var y := h * (0.3 + k * 0.42)
			for s: float in [1.0, -1.0]:
				mb.add_box(Transform3D(Basis(), Vector3(w * 0.5, y, s * (t * 0.5 + 0.006))), Vector3(w * 0.62, h * 0.3, 0.012), col.lightened(0.12), M.MAT_GLOSSY)
		# Türklinke beidseitig
		for s: float in [1.0, -1.0]:
			mb.add_box(Transform3D(Basis(), Vector3(w - 0.13, 1.02, s * (t * 0.5 + 0.035))), Vector3(0.14, 0.03, 0.03), Color(0.85, 0.75, 0.35), M.MAT_METAL)
			mb.add_cylinder(Transform3D(Basis(Vector3.RIGHT, PI * 0.5 * s), Vector3(w - 0.08, 1.02, s * t * 0.5)), 0.03, 0.03, 0.04, 8,
					Color(0.85, 0.75, 0.35), M.MAT_METAL)
	var m := mb.commit()
	_mesh_cache[key] = m
	return m


## Mittelpunkt des Türblatts (für Interaktions-Abstand), in Weltkoordinaten.
func interact_point() -> Vector3:
	return global_transform * Vector3(width * 0.5, 1.0, 0.0)


## Mittelpunkt der Türöffnung (unabhängig vom Öffnungszustand).
func opening_center() -> Vector3:
	var base := get_parent_node_3d().global_transform * _closed_xf if get_parent_node_3d() else _closed_xf
	return base * Vector3(width * 0.5, 1.0, 0.0)


var _closed_xf := Transform3D()


func setup_transform(xf: Transform3D) -> void:
	_closed_xf = xf
	transform = xf


func toggle() -> void:
	set_open(not is_open)


func set_open(open: bool) -> void:
	if open == is_open:
		return
	is_open = open
	_target = OPEN_ANGLE if open else 0.0
	Game.play_sfx("door_open" if open else "door_close", interact_point(), -4.0, randf_range(0.95, 1.05))


func _physics_process(delta: float) -> void:
	if is_equal_approx(_angle, _target):
		return
	_speed = move_toward(_speed, 4.5, delta * 18.0)
	_angle = move_toward(_angle, _target, _speed * delta)
	if is_equal_approx(_angle, _target):
		_speed = 0.0
	transform = _closed_xf * Transform3D(Basis(Vector3.UP, _angle), Vector3.ZERO)
