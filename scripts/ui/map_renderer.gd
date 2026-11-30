class_name MapRenderer
extends SubViewport
## Zeichnet einmalig eine Stadtkarte (Google-Maps-Stil) in eine Textur:
## Gelände mit Schummerung, Park, Grundstücke, Gebäude, Straßen mit Namen und Symbole.
## Danach wird das Bild mit Mipmaps als ImageTexture bereitgestellt (scharf bei jedem Zoom).

signal map_ready(texture: Texture2D)

const PX := 2048
const WORLD := 600.0
const ORIGIN := -300.0

var plan: CityPlan
var map_texture: Texture2D
var _canvas: Control
var _hillshade: ImageTexture


static func world_to_px(p: Vector2) -> Vector2:
	return (p - Vector2(ORIGIN, ORIGIN)) / WORLD * PX


static func px_per_meter() -> float:
	return PX / WORLD


func setup(p: CityPlan) -> void:
	plan = p
	size = Vector2i(PX, PX)
	disable_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_hillshade = _make_hillshade()
	_canvas = Control.new()
	_canvas.size = Vector2(PX, PX)
	_canvas.draw.connect(_draw_map)
	add_child(_canvas)
	_finish.call_deferred()


func _finish() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.generate_mipmaps()
	map_texture = ImageTexture.create_from_image(img)
	map_ready.emit(map_texture)


func _make_hillshade() -> ImageTexture:
	var n := CityPlan.N + 1
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var h := plan.heights
	var light := Vector3(-0.5, 0.75, -0.45).normalized()
	var low := Color(0.86, 0.92, 0.80)
	var high := Color(0.78, 0.86, 0.70)
	for j in range(n):
		for i in range(n):
			var y := h[j * n + i]
			var hl := h[j * n + maxi(i - 1, 0)]
			var hr := h[j * n + mini(i + 1, n - 1)]
			var hd := h[maxi(j - 1, 0) * n + i]
			var hu := h[mini(j + 1, n - 1) * n + i]
			var nrm := Vector3(hl - hr, 2.0 * CityPlan.CELL, hd - hu).normalized()
			var shade := clampf(nrm.dot(light), 0.0, 1.0)
			var c := low.lerp(high, clampf(y / 22.0, 0.0, 1.0))
			c = c * (0.86 + 0.2 * shade)
			c.a = 1.0
			img.set_pixel(i, j, c)
	return ImageTexture.create_from_image(img)


func _poly_px(corners: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for c: Vector2 in corners:
		out.append(world_to_px(c))
	return out


func _draw_map() -> void:
	var c := _canvas
	var k := px_per_meter()
	c.draw_texture_rect(_hillshade, Rect2(Vector2.ZERO, Vector2(PX, PX)), false)
	# Park
	var park := PackedVector2Array()
	for i in range(32):
		var a := TAU * i / 32.0
		var d := Vector2(cos(a), sin(a))
		var t := 42.0 / maxf(absf(d.x), absf(d.y))
		park.append(world_to_px(d * t))
	c.draw_colored_polygon(park, Color(0.7, 0.87, 0.63))
	c.draw_rect(Rect2(world_to_px(Vector2(-30, -30)), Vector2(60, 60) * k), Color(0.86, 0.85, 0.82))
	# Grundstücke (Gärten) und Gebäude
	for b in plan.buildings:
		var t: String = b["type"]
		if t == "house" or t == "villa":
			var plot := CityPlan.rect_corners(b["plot_pos"], b["yaw"], b["plot_w"], b["plot_d"])
			c.draw_colored_polygon(_poly_px(plot), Color(0.78, 0.9, 0.7))
	for b in plan.buildings:
		var t: String = b["type"]
		var corners := plan.footprint_corners(b)
		var poly := _poly_px(corners)
		var fill := Color(0.9, 0.88, 0.85)
		match t:
			"parking":
				fill = Color(0.82, 0.83, 0.86)
			"shop":
				fill = Color(0.95, 0.86, 0.78)
			"supermarket", "garage":
				fill = Color(0.88, 0.84, 0.92)
			"lookout":
				fill = Color(0.88, 0.85, 0.75)
			"fastfood":
				fill = Color(0.98, 0.72, 0.55)
		c.draw_colored_polygon(poly, fill)
		var outline := poly.duplicate()
		outline.append(poly[0])
		c.draw_polyline(outline, fill.darkened(0.18), 2.0, true)
	# Straßen: erst alle Konturen, dann Füllung
	var net := plan.net
	for e in net.edges:
		var pts := _edge_px(e)
		var w := e.half_width * 2.0 * k
		c.draw_polyline(pts, Color(0.72, 0.7, 0.66), w + 5.0, true)
	for n in net.nodes:
		if n.polygon.size() >= 3:
			var poly := PackedVector2Array()
			for p in n.polygon:
				poly.append(world_to_px(Vector2(p.x, p.z)))
			c.draw_colored_polygon(poly, Color(0.72, 0.7, 0.66))
	for e in net.edges:
		var pts := _edge_px(e)
		var w := e.half_width * 2.0 * k
		c.draw_polyline(pts, _road_color(e), w, true)
	for n in net.nodes:
		if n.polygon.size() >= 3:
			var poly := PackedVector2Array()
			var big := Vector2.ZERO
			for p in n.polygon:
				poly.append(world_to_px(Vector2(p.x, p.z)))
			# Kreuzungsfläche leicht schrumpfen, damit die Kontur sichtbar bleibt
			var center := world_to_px(Vector2(n.pos.x, n.pos.z))
			for i in range(poly.size()):
				poly[i] = center + (poly[i] - center) * 0.97
			var col := _road_color(net.edges[n.edge_ids[0]])
			for eid in n.edge_ids:
				if net.edges[eid].style == 1:
					col = _road_color(net.edges[eid])
			c.draw_colored_polygon(poly, col)
	# Straßennamen (je Name einmal, an der längsten Kante)
	var best := {}
	for e in net.edges:
		if not best.has(e.name) or e.length > (best[e.name] as RoadNetwork.REdge).length:
			best[e.name] = e
	var font := Game.font_bold
	for name in best:
		var e: RoadNetwork.REdge = best[name]
		var s := e.length * 0.5
		var p := net.point_at(e, s)
		var d := net.tangent_at(e, s)
		var ang := atan2(d.z, d.x)
		if ang > PI * 0.5:
			ang -= PI
		elif ang < -PI * 0.5:
			ang += PI
		var fs := 22
		var ts := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		c.draw_set_transform(world_to_px(Vector2(p.x, p.z)), ang, Vector2.ONE)
		c.draw_string_outline(font, Vector2(-ts.x * 0.5, fs * 0.36), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(1, 1, 1, 0.9))
		c.draw_string(font, Vector2(-ts.x * 0.5, fs * 0.36), name, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.35, 0.36, 0.42))
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Symbole
	_poi(Vector2(0, 0), "Parkour-Park", Color(0.3, 0.62, 0.35))
	for b in plan.buildings:
		var pos: Vector3 = b["pos"]
		var p2 := Vector2(pos.x, pos.z)
		match String(b["type"]):
			"supermarket":
				_poi(p2, "Supermarkt", Color(0.25, 0.55, 0.4))
			"garage":
				_poi(p2, "Parkhaus", Color(0.25, 0.45, 0.85))
			"parking":
				_poi(p2, "P", Color(0.25, 0.45, 0.85))
			"lookout":
				_poi(p2, "Aussichtspunkt", Color(0.6, 0.45, 0.25))
			"fastfood":
				_poi(p2, "Sonnen-Burger", Color(0.92, 0.35, 0.2))
	if not plan.home.is_empty():
		var hp: Vector3 = plan.home["pos"]
		_poi(Vector2(hp.x, hp.z), "Zuhause", Color(0.95, 0.45, 0.3))


func _edge_px(e: RoadNetwork.REdge) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in e.pts:
		pts.append(world_to_px(Vector2(p.x, p.z)))
	return pts


func _road_color(e: RoadNetwork.REdge) -> Color:
	if e.name == "Ringstraße":
		return Color(1.0, 0.86, 0.55)
	if e.style == 1:
		return Color(1.0, 0.97, 0.86)
	return Color(1, 1, 1)


func _poi(world: Vector2, text: String, col: Color) -> void:
	var c := _canvas
	var p := world_to_px(world)
	c.draw_circle(p, 13.0, Color(1, 1, 1))
	c.draw_circle(p, 10.0, col)
	var font := Game.font_black
	var fs := 20
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var tp := p + Vector2(-ts.x * 0.5, -20)
	c.draw_string_outline(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(1, 1, 1, 0.95))
	c.draw_string(font, tp, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.darkened(0.25))
