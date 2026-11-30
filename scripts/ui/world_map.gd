class_name WorldMap
extends CanvasLayer
## Große Karte (Taste M). Mausrad = Zoom (zur Mausposition), Ziehen = verschieben,
## Linksklick = Wegpunkt setzen, Rechtsklick = Wegpunkt entfernen, M/Esc = schließen.
## Das Spiel pausiert, solange die Karte offen ist.

signal opened_changed(open: bool)

var nav: Navigation
var player: Player
var camera_rig: CameraRig
var map_texture: Texture2D
var home_pos := Vector3.ZERO
var is_open := false
var world: Node

var _root: Control
var _view: MapView


class MapView extends Control:
	var owner_map: WorldMap
	var center := Vector2.ZERO          ## Welt-xz in der Mitte
	var zoom := 1.6                     ## Pixel pro Meter
	var _dragging := false
	var _press_pos := Vector2.ZERO
	var _moved := false
	var _hover_world := Vector2.ZERO

	func _ready() -> void:
		clip_contents = true
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		mouse_filter = Control.MOUSE_FILTER_STOP

	func screen_to_world(p: Vector2) -> Vector2:
		return center + (p - size * 0.5) / zoom

	func world_to_screen(w: Vector2) -> Vector2:
		return size * 0.5 + (w - center) * zoom

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
				_zoom_at(mb.position, 1.18)
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
				_zoom_at(mb.position, 1.0 / 1.18)
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_dragging = true
					_moved = false
					_press_pos = mb.position
				else:
					_dragging = false
					if not _moved:
						owner_map.place_waypoint(screen_to_world(mb.position))
			elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
				owner_map.remove_waypoint()
			accept_event()
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			_hover_world = screen_to_world(mm.position)
			if _dragging:
				if mm.position.distance_to(_press_pos) > 6.0:
					_moved = true
				if _moved:
					center -= mm.relative / zoom
					_clamp()
			queue_redraw()
			accept_event()

	func _zoom_at(p: Vector2, factor: float) -> void:
		var before := screen_to_world(p)
		zoom = clampf(zoom * factor, 0.9, 9.0)
		var after := screen_to_world(p)
		center += before - after
		_clamp()
		queue_redraw()

	func _clamp() -> void:
		# Karte möglichst bildfüllend halten (Stadt + Strandviertel + etwas Meer)
		var half := size * 0.5 / zoom
		var lo := Vector2(-300.0, -300.0)
		var hi := Vector2(300.0, 700.0)
		for axis in range(2):
			var a := lo[axis] + half[axis]
			var b := hi[axis] - half[axis]
			if a > b:
				center[axis] = (lo[axis] + hi[axis]) * 0.5
			else:
				center[axis] = clampf(center[axis], a, b)

	func _draw() -> void:
		var m := owner_map
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.86, 0.76))
		var sea_tl := world_to_screen(Vector2(-4000.0, 478.0))
		draw_rect(Rect2(sea_tl, Vector2(8000.0, 6000.0) * zoom), MapRenderer.WATER_DEEP)
		if m.map_texture:
			var k := zoom / MapRenderer.PX_PER_M
			var origin := world_to_screen(MapRenderer.ORIGIN)
			draw_set_transform(origin, 0.0, Vector2(k, k))
			draw_texture(m.map_texture, Vector2.ZERO)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			_draw_fallback()
		var nav := m.nav
		if nav and nav.has_waypoint:
			if nav.route.size() >= 2:
				var pts := PackedVector2Array()
				for p in nav.route:
					pts.append(world_to_screen(Vector2(p.x, p.z)))
				draw_polyline(pts, Color(1, 1, 1, 0.95), 10.0, true)
				draw_polyline(pts, Minimap.ROUTE_COL, 6.0, true)
			_draw_pin(world_to_screen(Vector2(nav.waypoint.x, nav.waypoint.z)))
		if m.home_pos != Vector3.ZERO:
			var hp := world_to_screen(Vector2(m.home_pos.x, m.home_pos.z))
			draw_circle(hp, 10.0, Color(1, 1, 1))
			draw_circle(hp, 7.5, Color(0.95, 0.45, 0.3))
		# Andere Figuren des Haushalts (mit Namen)
		if m.world:
			for s in m.world.sims:
				var sim := s as Player
				if sim == m.player:
					continue
				var sp := world_to_screen(Vector2(sim.global_position.x, sim.global_position.z))
				draw_circle(sp, 11.0, Color(1, 1, 1))
				draw_circle(sp, 8.5, Color(0.7, 0.45, 0.95))
				var nm := sim.display_name()
				draw_string_outline(Game.font_black, sp + Vector2(14, 6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 6, Color(1, 1, 1, 0.95))
				draw_string(Game.font_black, sp + Vector2(14, 6), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.45, 0.25, 0.7))
		# Spieler
		if m.player:
			var o := nav.origin_position() if nav else m.player.global_position
			var sp := world_to_screen(Vector2(o.x, o.z))
			var f: Vector3 = -m.player.vehicle.global_transform.basis.z if m.player.is_driving() else m.player.facing_vector()
			var ang := atan2(f.x, -f.z)
			var d := Vector2(sin(ang), -cos(ang))
			var side := d.orthogonal()
			draw_circle(sp, 22.0, Color(0.26, 0.52, 0.96, 0.18))
			draw_colored_polygon(PackedVector2Array([sp + d * 17, sp - d * 12 + side * 12, sp - d * 5, sp - d * 12 - side * 12]), Color(1, 1, 1))
			draw_colored_polygon(PackedVector2Array([sp + d * 13, sp - d * 9 + side * 9, sp - d * 4, sp - d * 9 - side * 9]), Minimap.ROUTE_COL.darkened(0.1))
		# Maßstab
		var meters := 100.0 if zoom > 1.2 else 200.0
		var bar := meters * zoom
		var bp := Vector2(24, size.y - 30)
		draw_line(bp, bp + Vector2(bar, 0), Color(0.2, 0.22, 0.28), 4.0)
		draw_string(Game.font_bold, bp + Vector2(0, -8), "%d m" % int(meters), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.2, 0.22, 0.28))

	func _draw_fallback() -> void:
		# Ohne gerenderte Textur (z. B. Headless): Straßen direkt zeichnen
		var plan: CityPlan = owner_map.nav.plan if owner_map.nav else null
		if plan == null:
			return
		for e in plan.net.edges:
			var pts := PackedVector2Array()
			for p in e.pts:
				pts.append(world_to_screen(Vector2(p.x, p.z)))
			draw_polyline(pts, Color(1, 1, 1), e.half_width * 2.0 * zoom, true)

	func _draw_pin(p: Vector2) -> void:
		var col := Minimap.ROUTE_COL
		draw_circle(p + Vector2(0, -16), 13.0, Color(1, 1, 1))
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(-10, -19), p + Vector2(10, -19)]), Color(1, 1, 1))
		draw_circle(p + Vector2(0, -16), 10.5, col)
		draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3), p + Vector2(-8, -17), p + Vector2(8, -17)]), col)
		draw_circle(p + Vector2(0, -16), 4.0, Color(1, 1, 1))


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.08, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel(24, UiStyle.BG_SOLID, 14))
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 70
	panel.offset_top = 50
	panel.offset_right = -70
	panel.offset_bottom = -50
	_root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	vb.add_child(top)
	top.add_child(UiStyle.label("Karte von Sonnental & Sonnenstrand", 30, Game.font_black))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	for pair in [["Linksklick", "Wegpunkt"], ["Rechtsklick", "Entfernen"], ["Mausrad", "Zoom"], ["Ziehen", "Verschieben"], ["M", "Schließen"]]:
		top.add_child(UiStyle.key_cap(pair[0], 16))
		top.add_child(UiStyle.label(pair[1], 17, Game.font_semibold, UiStyle.TEXT_DIM))
	_view = MapView.new()
	_view.owner_map = self
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(_view)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map"):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	if is_open or get_tree().paused:
		return
	is_open = true
	visible = true
	if world and world.phone:
		world.phone.close()
	if camera_rig:
		camera_rig.release_mouse()
	if nav:
		var o := nav.origin_position()
		_view.center = Vector2(o.x, o.z)
	_view.zoom = 1.7
	_view.call_deferred("_clamp")
	get_tree().paused = true
	Game.play_sfx("map_open", nav.origin_position() if nav else Vector3.ZERO, -6.0)
	_view.queue_redraw()
	opened_changed.emit(true)


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	get_tree().paused = false
	opened_changed.emit(false)


func place_waypoint(world: Vector2) -> void:
	if nav:
		nav.set_waypoint(Vector3(world.x, 0.0, world.y))
	_view.queue_redraw()


func remove_waypoint() -> void:
	if nav:
		nav.clear_waypoint()
	_view.queue_redraw()
