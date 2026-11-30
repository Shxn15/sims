class_name Navigation
extends Node3D
## Wegpunkt + Routenführung über das Straßennetz (wie ein Navi):
## berechnet regelmäßig die kürzeste Route vom Spieler (oder seinem Auto) zum Wegpunkt,
## die Restdistanz und die nächste Abbiegung. Zeigt in der Welt eine Leuchtsäule am Ziel.

signal waypoint_changed(active: bool)
signal arrived

var net: RoadNetwork
var plan: CityPlan
var player: Player
var has_waypoint := false
var waypoint := Vector3.ZERO
var route := PackedVector3Array()
var remaining := 0.0
var next_turn_dist := -1.0
var next_turn_dir := 0           ## -1 links, +1 rechts, 0 geradeaus
var street_name := ""
var _timer := 0.0
var _street_timer := 0.0
var _marker: Node3D
var _pin: Node3D
var _t := 0.0


func _ready() -> void:
	_build_marker()


func _build_marker() -> void:
	_marker = Node3D.new()
	_marker.name = "Zielmarkierung"
	_marker.visible = false
	add_child(_marker)
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	beam_mat.albedo_color = Color(0.3, 0.6, 1.0, 0.35)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.no_depth_test = false
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.9
	cyl.height = 70.0
	cyl.radial_segments = 16
	cyl.cap_top = false
	cyl.cap_bottom = false
	beam.mesh = cyl
	beam.material_override = beam_mat
	beam.position.y = 35.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.add_child(beam)
	_pin = Node3D.new()
	_marker.add_child(_pin)
	var pin_mat := StandardMaterial3D.new()
	pin_mat.albedo_color = Color(0.26, 0.52, 0.96)
	pin_mat.emission_enabled = true
	pin_mat.emission = Color(0.26, 0.52, 0.96)
	pin_mat.emission_energy_multiplier = 0.8
	pin_mat.roughness = 0.3
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.55
	sph.height = 1.1
	head.mesh = sph
	head.material_override = pin_mat
	head.position.y = 1.0
	_pin.add_child(head)
	var tip := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.42
	cone.bottom_radius = 0.0
	cone.height = 0.9
	tip.mesh = cone
	tip.material_override = pin_mat
	tip.position.y = 0.35
	_pin.add_child(tip)
	var dot := MeshInstance3D.new()
	var dsph := SphereMesh.new()
	dsph.radius = 0.24
	dsph.height = 0.48
	dot.mesh = dsph
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(1, 1, 1)
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.material_override = white
	dot.position = Vector3(0, 1.0, 0.42)
	_pin.add_child(dot)


func origin_position() -> Vector3:
	if player == null:
		return Vector3.ZERO
	if player.is_driving():
		return player.vehicle.global_position
	return player.global_position


func set_waypoint(world_xz: Vector3) -> void:
	var y := plan.height_at(world_xz.x, world_xz.z) if plan else world_xz.y
	if plan and plan.road_clearance(world_xz.x, world_xz.z) < 0.0:
		var near := net.nearest(world_xz)
		if not near.is_empty():
			y = (near["point"] as Vector3).y
	waypoint = Vector3(world_xz.x, y, world_xz.z)
	has_waypoint = true
	_marker.visible = true
	_marker.global_position = waypoint
	_recompute()
	Game.play_sfx("waypoint", origin_position(), -4.0)
	waypoint_changed.emit(true)


func clear_waypoint() -> void:
	has_waypoint = false
	route = PackedVector3Array()
	remaining = 0.0
	next_turn_dist = -1.0
	_marker.visible = false
	waypoint_changed.emit(false)


func _process(delta: float) -> void:
	_t += delta
	if _pin:
		_pin.position.y = 2.6 + sin(_t * 2.2) * 0.35
		_pin.rotation.y = _t * 1.4
	_street_timer -= delta
	if _street_timer <= 0.0 and net and player:
		_street_timer = 0.6
		var near := net.nearest(origin_position())
		street_name = (near["edge"] as RoadNetwork.REdge).name if not near.is_empty() and float(near["dist"]) < 14.0 else ""
	if not has_waypoint:
		return
	var o := origin_position()
	if Vector2(o.x - waypoint.x, o.z - waypoint.z).length() < 12.0:
		clear_waypoint()
		Game.play_sfx("goal_reached", o, -3.0)
		arrived.emit()
		return
	_timer -= delta
	if _timer <= 0.0:
		_recompute()
	elif route.size() >= 2:
		# Startpunkt der Linie folgt dem Spieler flüssig
		route[0] = o


func _recompute() -> void:
	_timer = 0.4
	var o := origin_position()
	var r := net.find_route(o, waypoint)
	var out := PackedVector3Array([o])
	out.append_array(r)
	out.append(waypoint)
	route = out
	remaining = RoadNetwork.polyline_length(route)
	_compute_next_turn()


func _compute_next_turn() -> void:
	next_turn_dist = -1.0
	next_turn_dir = 0
	var acc := 0.0
	var n := route.size()
	if n < 4:
		return
	for i in range(1, n - 1):
		acc += route[i].distance_to(route[i - 1])
		if acc > 450.0:
			return
		if acc < 8.0:
			continue
		# Richtung vorher/nachher über ca. 6 m
		var a := _back(i, 6.0)
		var b := _fwd(i, 6.0)
		var d1 := Vector2(route[i].x - a.x, route[i].z - a.z)
		var d2 := Vector2(b.x - route[i].x, b.z - route[i].z)
		if d1.length() < 1.0 or d2.length() < 1.0:
			continue
		var ang := d1.angle_to(d2)
		if absf(ang) > deg_to_rad(38.0):
			next_turn_dist = acc
			next_turn_dir = 1 if ang > 0.0 else -1
			return


func _back(i: int, dist: float) -> Vector3:
	var acc := 0.0
	var j := i
	while j > 0 and acc < dist:
		acc += route[j].distance_to(route[j - 1])
		j -= 1
	return route[j]


func _fwd(i: int, dist: float) -> Vector3:
	var acc := 0.0
	var j := i
	while j < route.size() - 1 and acc < dist:
		acc += route[j].distance_to(route[j + 1])
		j += 1
	return route[j]


## Straßenname mit passender Präposition: "am Lindenweg", "in der Strandallee", "am Ozean-Boulevard".
static func street_phrase(street: String) -> String:
	var l := street.to_lower()
	if l.ends_with("allee") or l.ends_with("straße") or l.ends_with("gasse") or l.ends_with("promenade"):
		return "in der " + street
	if l.ends_with("weg") or l.ends_with("boulevard") or l.ends_with("ring") or l.ends_with("platz"):
		return "am " + street
	if l.begins_with("am ") or l.begins_with("an "):
		return street
	return "an der " + street


static func format_distance(m: float) -> String:
	if m >= 1000.0:
		return ("%.1f km" % (m / 1000.0)).replace(".", ",")
	return "%d m" % int(round(m / 10.0) * 10.0)
