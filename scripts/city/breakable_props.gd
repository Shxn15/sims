class_name BreakableProps
extends Node3D
## Umfahrbare Deko: Straßenlaternen, Bäume und Palmen.
## Die stehenden Objekte sind MultiMesh-Instanzen mit statischer Kollision (PhysicsServer). Fährt ein Auto
## schnell genug dagegen, wird die Kollision abgeschaltet, die Instanz ausgeblendet und eine physikalische
## Kopie (RigidBody3D) erzeugt, die umkippt. Nach einiger Zeit verschwinden die umgefallenen Teile und das
## Original steht wieder (wenn niemand in der Nähe ist).

const SPEED_LAMP := 3.0          ## m/s, ab dieser Geschwindigkeit knickt eine Laterne um
const SPEED_PALM := 4.5
const SPEED_TREE := 5.5
const FALLEN_LIFETIME := 45.0
const RESPAWN_AFTER := 90.0

static var current: BreakableProps

## "rid:shape" -> Eintrag {"kind", "xf", "parts": [[MultiMesh, idx, Mesh, Material, schatten]], "body", "shape", "light", "node", "down", "t"}
var entries := {}
var knocked_count := 0
var player: Node3D
var _fallen: Array = []          ## [RigidBody3D, Lebenszeit]
var _down: Array = []            ## umgefallene Einträge
var _query := PhysicsShapeQueryParameters3D.new()
var _box := BoxShape3D.new()
var _timer := 0.0


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func register(body: RID, shape: int, kind: String, xf: Transform3D, parts: Array, light: OmniLight3D = null, node: Node3D = null) -> void:
	entries["%d:%d" % [body.get_id(), shape]] = {"kind": kind, "xf": xf, "parts": parts, "body": body, "shape": shape,
		"light": light, "node": node, "down": false, "t": 0.0}


## Für ein fahrendes Fahrzeug prüfen, ob es gleich gegen Laternen/Bäume fährt (vor der Kollision!).
## Gibt den Geschwindigkeitsfaktor zurück (1 = nichts getroffen).
func check_vehicle(v: Vehicle, half_extents: Vector3, center: Vector3, velocity: Vector3, dt: float) -> float:
	var spd := velocity.length()
	if spd < SPEED_LAMP:
		return 1.0
	var ahead := velocity * dt * 2.5
	_box.size = half_extents * 2.0 + Vector3(0.3, 0.0, 0.3)
	_query.shape = _box
	_query.transform = Transform3D(v.global_transform.basis, v.global_transform * center + ahead)
	_query.collision_mask = Game.LAYER_PROPS
	_query.exclude = [v.get_rid()]
	var hits := v.get_world_3d().direct_space_state.intersect_shape(_query, 8)
	var factor := 1.0
	for h in hits:
		var key := "%d:%d" % [(h["rid"] as RID).get_id(), int(h["shape"])]
		if not entries.has(key):
			continue
		var e: Dictionary = entries[key]
		if e["down"]:
			continue
		var need := SPEED_LAMP if e["kind"] == "lamp" else (SPEED_PALM if e["kind"] == "palm" else SPEED_TREE)
		if spd < need:
			continue
		_knock(e, velocity)
		factor *= 0.9 if e["kind"] == "lamp" else (0.8 if e["kind"] == "palm" else 0.74)
	return factor


func _knock(e: Dictionary, velocity: Vector3) -> void:
	e["down"] = true
	e["t"] = 0.0
	knocked_count += 1
	_down.append(e)
	PhysicsServer3D.body_set_shape_disabled(e["body"], e["shape"], true)
	var xf: Transform3D = e["xf"]
	for p in e["parts"]:
		(p[0] as MultiMesh).set_instance_transform(int(p[1]), Transform3D(Basis().scaled(Vector3.ONE * 0.0001), xf.origin - Vector3(0, 50, 0)))
	if e["light"]:
		(e["light"] as OmniLight3D).set_meta("broken", true)
		(e["light"] as OmniLight3D).visible = false
	if e["node"]:
		(e["node"] as Node3D).visible = false
	# Umfallende Kopie
	var rb := RigidBody3D.new()
	rb.collision_layer = Game.LAYER_PROPS
	rb.collision_mask = Game.LAYER_WORLD | Game.LAYER_PROPS | Game.LAYER_VEHICLE
	var kind: String = e["kind"]
	var height := 4.4 if kind == "lamp" else (8.0 if kind == "palm" else 4.6)
	rb.mass = 70.0 if kind == "lamp" else (260.0 if kind == "palm" else 380.0)
	rb.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	rb.center_of_mass = Vector3(0, height * 0.42, 0)
	rb.linear_damp = 0.4
	rb.angular_damp = 1.2
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.05
	rb.physics_material_override = pm
	add_child(rb)
	rb.global_transform = Transform3D(xf.basis.orthonormalized(), xf.origin)
	var sc := xf.basis.get_scale()
	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = (0.12 if kind == "lamp" else 0.24) * sc.x
	shape.height = height * 0.92 * sc.y
	col.shape = shape
	col.position = Vector3(0, height * 0.46, 0)
	rb.add_child(col)
	for p in e["parts"]:
		if p.size() > 5 and p[5]:
			continue     # Fern-LOD nicht mitnehmen
		var mi := MeshInstance3D.new()
		mi.mesh = p[2]
		mi.material_override = p[3]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if p[4] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rb.add_child(mi)
		# Teile liegen bereits in xf (inkl. Skalierung) -> lokal nur die Skalierung
		mi.transform = Transform3D(Basis().scaled(sc), Vector3.ZERO)
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var push := hv.normalized() if hv.length() > 0.1 else Vector3.FORWARD
	rb.linear_velocity = push * minf(hv.length() * 0.35, 6.0) + Vector3.UP * 0.6
	rb.angular_velocity = push.cross(Vector3.UP) * -(1.6 if kind == "lamp" else 1.0)
	_fallen.append([rb, 0.0])
	Game.play_sfx("lamp_hit" if kind == "lamp" else "tree_crack", xf.origin + Vector3.UP, 0.0, randf_range(0.9, 1.1))


func _process(delta: float) -> void:
	_timer -= delta
	for f in _fallen:
		f[1] += delta
	if _timer > 0.0:
		return
	_timer = 1.0
	var ppos := player.global_position if player else Vector3.ZERO
	# Umgefallene Teile nach einer Weile entfernen (wenn weiter weg)
	for i in range(_fallen.size() - 1, -1, -1):
		var rb: RigidBody3D = _fallen[i][0]
		var age: float = _fallen[i][1]
		if not is_instance_valid(rb):
			_fallen.remove_at(i)
			continue
		if age > FALLEN_LIFETIME and (rb.global_position.distance_to(ppos) > 35.0 or age > FALLEN_LIFETIME * 3.0):
			rb.queue_free()
			_fallen.remove_at(i)
	# Originale wieder aufstellen
	for i in range(_down.size() - 1, -1, -1):
		var e: Dictionary = _down[i]
		e["t"] = float(e["t"]) + 1.0
		var xf: Transform3D = e["xf"]
		if float(e["t"]) > RESPAWN_AFTER and xf.origin.distance_to(ppos) > 45.0:
			_restore(e)
			_down.remove_at(i)


func _restore(e: Dictionary) -> void:
	e["down"] = false
	PhysicsServer3D.body_set_shape_disabled(e["body"], e["shape"], false)
	var xf: Transform3D = e["xf"]
	for p in e["parts"]:
		(p[0] as MultiMesh).set_instance_transform(int(p[1]), xf)
	if e["light"]:
		var l := e["light"] as OmniLight3D
		l.remove_meta("broken")
		l.visible = l.light_energy > 0.01
	if e["node"]:
		(e["node"] as Node3D).visible = true


## Alle umgefallenen sofort wieder aufstellen (z. B. für Tests).
func restore_all() -> void:
	for e in _down:
		_restore(e)
	_down.clear()
	for f in _fallen:
		if is_instance_valid(f[0]):
			(f[0] as Node).queue_free()
	_fallen.clear()
