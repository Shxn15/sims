class_name Minimap
extends Control
## Kleine, rechteckige Minimap unten links. Dreht sich mit der Kamera (oben = Blickrichtung),
## zeigt Spieler, Zuhause, Wegpunkt und die berechnete Route als farbige Linie (wie ein Navi).
## Zoomt beim schnellen Fahren automatisch heraus.

const ROUTE_COL := Color(0.26, 0.52, 0.96)

var nav: Navigation
var player: Player
var camera_rig: CameraRig
var home_pos := Vector3.ZERO
var map_texture: Texture2D
var world: Node
var _scale := 2.0          ## Pixel pro Meter
var _font: Font
var _bold: Font


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(380, 250)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


func _ready() -> void:
	_font = Game.font_semibold
	_bold = Game.font_black


func _process(delta: float) -> void:
	if player == null:
		return
	var spd := 0.0
	if player.is_driving():
		spd = absf(player.vehicle.forward_speed)
	var target := lerpf(2.1, 0.95, clampf(spd / 26.0, 0.0, 1.0))
	_scale = lerpf(_scale, target, 1.0 - exp(-2.0 * delta))
	queue_redraw()


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.64)


func _yaw() -> float:
	return camera_rig.yaw if camera_rig else 0.0


## Weltposition -> Bildschirmpunkt in der Minimap.
func world_to_screen(p: Vector3) -> Vector2:
	var o := nav.origin_position() if nav else player.global_position
	var v := Vector2(p.x - o.x, p.z - o.z) * _scale
	return _center() + v.rotated(_yaw())


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.84, 0.9, 0.79))
	if player == null:
		return
	var yaw := _yaw()
	var o := nav.origin_position() if nav else player.global_position
	# Meer jenseits der Kartentextur (Süden)
	var sea := PackedVector2Array()
	for c2: Vector2 in [Vector2(-4000, 478), Vector2(4000, 478), Vector2(4000, 6000), Vector2(-4000, 6000)]:
		sea.append(world_to_screen(Vector3(c2.x, 0, c2.y)))
	draw_colored_polygon(sea, MapRenderer.WATER_DEEP)
	if map_texture:
		var k := _scale / MapRenderer.PX_PER_M
		var rot := Transform2D(yaw, Vector2.ZERO)
		var x_axis := rot.basis_xform(Vector2(k, 0))
		var y_axis := rot.basis_xform(Vector2(0, k))
		var origin := _center() + rot.basis_xform((MapRenderer.ORIGIN - Vector2(o.x, o.z)) * _scale)
		draw_set_transform_matrix(Transform2D(x_axis, y_axis, origin))
		draw_texture(map_texture, Vector2.ZERO)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	# Route
	if nav and nav.has_waypoint and nav.route.size() >= 2:
		var pts := PackedVector2Array()
		for p in nav.route:
			pts.append(world_to_screen(p))
		draw_polyline(pts, Color(1, 1, 1, 0.9), 9.0, true)
		draw_polyline(pts, ROUTE_COL, 5.5, true)
		_draw_pin(world_to_screen(nav.waypoint), true)
	# Zuhause
	if home_pos != Vector3.ZERO:
		var hp := world_to_screen(home_pos)
		if r.grow(-10).has_point(hp):
			draw_circle(hp, 8.0, Color(1, 1, 1))
			draw_circle(hp, 6.0, Color(0.95, 0.45, 0.3))
	# Standardauto (Auto-App)
	if world and world.vehicles and world.vehicles.home_car and player.vehicle != world.vehicles.home_car:
		var cp := world_to_screen(world.vehicles.home_car.global_position)
		if r.grow(-8).has_point(cp):
			draw_rect(Rect2(cp - Vector2(9, 6), Vector2(18, 12)), Color(1, 1, 1))
			draw_rect(Rect2(cp - Vector2(7, 4), Vector2(14, 8)), Color(0.18, 0.72, 0.82))
	# Nachbarn (Familie Sommer)
	if world:
		for nb in world.neighbors:
			var np2 := world_to_screen((nb as Player).global_position)
			if r.grow(-8).has_point(np2):
				draw_circle(np2, 7.0, Color(1, 1, 1))
				draw_circle(np2, 5.0, Color(0.98, 0.6, 0.25))
	# Andere Figuren des Haushalts
	if world:
		for s in world.sims:
			var sim := s as Player
			if sim == player:
				continue
			var sp := world_to_screen(sim.global_position)
			if r.grow(-8).has_point(sp):
				draw_circle(sp, 8.0, Color(1, 1, 1))
				draw_circle(sp, 6.0, Color(0.7, 0.45, 0.95))
				draw_string(_bold, sp + Vector2(-4, 4.5), sim.display_name().substr(0, 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1))
	# Spieler-Pfeil (Blickrichtung relativ zur Kamera)
	var heading: float
	if player.is_driving():
		var f := -player.vehicle.global_transform.basis.z
		heading = atan2(f.x, -f.z)
	else:
		var fv := player.facing_vector()
		heading = atan2(fv.x, -fv.z)
	_draw_arrow(_center(), heading + yaw)
	# Nordpfeil
	var n_dir := Vector2(0, -1).rotated(yaw)
	var np := Vector2(size.x - 24, 24) + n_dir * 0.0
	draw_circle(np, 13.0, Color(0.1, 0.12, 0.18, 0.75))
	var tip := np + n_dir * 10.0
	draw_colored_polygon(PackedVector2Array([tip, np - n_dir * 4.0 + n_dir.orthogonal() * 5.0, np - n_dir * 4.0 - n_dir.orthogonal() * 5.0]), Color(1.0, 0.4, 0.35))
	draw_string(_bold, np + Vector2(-5, 26), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.9))
	# Infozeile: Straße / Navi
	var info := ""
	if nav and nav.has_waypoint:
		info = "Ziel: " + Navigation.format_distance(nav.remaining)
		if nav.next_turn_dist > 0.0 and nav.next_turn_dist < nav.remaining - 15.0:
			info += "   ·   in %s %s" % [Navigation.format_distance(nav.next_turn_dist), "rechts" if nav.next_turn_dir > 0 else "links"]
	elif nav and nav.street_name != "":
		info = nav.street_name
	if info != "":
		draw_rect(Rect2(0, size.y - 30, size.x, 30), Color(0.08, 0.1, 0.16, 0.72))
		if nav and nav.has_waypoint and nav.next_turn_dist > 0.0 and nav.next_turn_dist < nav.remaining - 15.0:
			_draw_turn_icon(Vector2(18, size.y - 15), nav.next_turn_dir)
			draw_string(_bold, Vector2(34, size.y - 9), info, HORIZONTAL_ALIGNMENT_LEFT, size.x - 40, 17, Color(1, 1, 1))
		else:
			draw_string(_bold, Vector2(12, size.y - 9), info, HORIZONTAL_ALIGNMENT_LEFT, size.x - 20, 17, Color(1, 1, 1))
	# Rahmen
	draw_rect(r, Color(1, 1, 1, 0.85), false, 3.0)


func _draw_arrow(c: Vector2, ang: float) -> void:
	var d := Vector2(sin(ang), -cos(ang))
	var side := d.orthogonal()
	var pts := PackedVector2Array([c + d * 12.0, c - d * 8.0 + side * 8.0, c - d * 3.0, c - d * 8.0 - side * 8.0])
	var outline := PackedVector2Array([c + d * 15.0, c - d * 10.5 + side * 10.5, c - d * 4.0, c - d * 10.5 - side * 10.5])
	draw_colored_polygon(outline, Color(1, 1, 1))
	draw_colored_polygon(pts, ROUTE_COL.darkened(0.1))


func _draw_pin(p: Vector2, clamp_to_edge: bool) -> void:
	var r := Rect2(Vector2.ZERO, size).grow(-14)
	if clamp_to_edge and not r.has_point(p):
		var c := _center()
		var d := p - c
		var sx := (r.size.x * 0.5 - 4.0) / maxf(absf(d.x), 0.001)
		var sy: float = ((r.end.y - c.y) if d.y > 0.0 else (c.y - r.position.y - 10.0)) / maxf(absf(d.y), 0.001)
		p = c + d * minf(1.0, minf(sx, sy))
	draw_circle(p + Vector2(0, -10), 9.0, Color(1, 1, 1))
	draw_colored_polygon(PackedVector2Array([p, p + Vector2(-7, -12), p + Vector2(7, -12)]), Color(1, 1, 1))
	draw_circle(p + Vector2(0, -10), 7.0, ROUTE_COL)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -2), p + Vector2(-5, -11), p + Vector2(5, -11)]), ROUTE_COL)
	draw_circle(p + Vector2(0, -10), 2.6, Color(1, 1, 1))


func _draw_turn_icon(c: Vector2, dir: int) -> void:
	var col := Color(1, 1, 1)
	draw_line(c + Vector2(0, 9), c + Vector2(0, -2), col, 3.0, true)
	var end := c + Vector2(8 * dir, -2)
	draw_line(c + Vector2(0, -2), end, col, 3.0, true)
	draw_colored_polygon(PackedVector2Array([end + Vector2(4 * dir, 0), end + Vector2(-2 * dir, -5), end + Vector2(-2 * dir, 5)]), col)
