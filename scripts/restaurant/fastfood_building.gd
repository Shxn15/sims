class_name FastFoodBuilding
extends RefCounted
## Feste Geometrie des Restaurants "Sonnen-Burger" (Wände, Glasfront, Theke, Küche, Gastraum,
## Vorplatz, Parkplatz, Schilder). Läuft im Stadt-Generator (BuildingGen) und landet in den
## zusammengeführten Stadt-Meshes. Bewegliche Teile (Schiebetür, Pommeskörbe, Pattys, Becher,
## Tabletts, Kunden) erzeugt FastFoodRestaurant zur Laufzeit.

const M = preload("res://scripts/city/mesh_builder.gd")
const L = preload("res://scripts/restaurant/fastfood_layout.gd")

const RED := Color(0.88, 0.17, 0.1)
const RED_DARK := Color(0.66, 0.1, 0.07)
const YELLOW := Color(1.0, 0.8, 0.24)
const CREAM := Color(0.99, 0.94, 0.82)
const TRIM := Color(0.98, 0.97, 0.94)
const STEEL := Color(0.78, 0.8, 0.83)
const STEEL_DARK := Color(0.42, 0.44, 0.48)
const WOOD := Color(0.72, 0.5, 0.32)


static func build(g: BuildingGen, b: Dictionary) -> void:
	g.xf = g.xf * Transform3D(Basis(), L.BUILDING_OFFSET)
	g.bpos = g.xf.origin
	g.roof = MeshBuilder.new()
	var fy := L.FLOOR_Y
	var top := fy + L.WALL_H
	var t := L.WALL
	var hx := L.HX
	var hz := L.HZ
	_site(g, b)
	# Bodenplatte (begehbar, Kollision)
	g.box(Vector3(-hx, -0.6, -hz), Vector3(hx, fy, hz), Color(0.62, 0.6, 0.58), M.MAT_CONCRETE, true)
	# Schwelle vor der Tür (kleine Rampe für die Stufe)
	g.box(Vector3(L.DOOR_X0 - 0.3, -0.05, hz), Vector3(L.DOOR_X1 + 0.3, fy * 0.5, hz + 0.6), Color(0.7, 0.7, 0.72), M.MAT_CONCRETE, true)

	# ---------------- Außenwände ----------------
	var int_col := CREAM
	var ext_col := Color(1.0, 0.93, 0.74)
	# Front: große Schaufenster + Türöffnung (Schiebetür kommt zur Laufzeit)
	var front_ops := [
		[0.35, L.DOOR_X0 - 0.45 + hx, 0.45, 3.0, "shop"],
		[L.DOOR_X0 - 0.08 + hx, L.DOOR_X1 + 0.08 + hx, 0.0, 2.55, "open"],
		[L.DOOR_X1 + 0.45 + hx, L.W - 0.35, 0.45, 3.0, "shop"],
	]
	g.wall(Vector2(-hx, hz - t * 0.5), Vector2(hx, hz - t * 0.5), Vector2(0, 1), fy, top, t, front_ops, ext_col, M.MAT_PLASTER, int_col, M.MAT_PLASTER, TRIM)
	# Türrahmen (Aluminium)
	for sx: float in [L.DOOR_X0 - 0.08, L.DOOR_X1 + 0.08]:
		g.box(Vector3(sx - 0.07, fy, hz - t), Vector3(sx + 0.07, fy + 2.62, hz + 0.04), Color(0.7, 0.72, 0.76), M.MAT_METAL)
	g.box(Vector3(L.DOOR_X0 - 0.15, fy + 2.55, hz - t), Vector3(L.DOOR_X1 + 0.15, fy + 2.72, hz + 0.04), Color(0.7, 0.72, 0.76), M.MAT_METAL)
	# Seiten
	var side_len := L.D - 2.0 * t
	var dz0 := 2.0 + hz - t
	var dz1 := 6.6 + hz - t
	var left_ops := [[dz0, dz1, 0.8, 2.9, "shop"], [-5.2 + hz - t, -3.8 + hz - t, 1.7, 2.6, "win"]]
	g.wall(Vector2(-hx + t * 0.5, -hz + t), Vector2(-hx + t * 0.5, hz - t), Vector2(-1, 0), fy, top, t, left_ops, ext_col, M.MAT_PLASTER, int_col, M.MAT_PLASTER, TRIM)
	var right_ops := [[dz0, dz1, 0.8, 2.9, "shop"]]
	g.wall(Vector2(hx - t * 0.5, -hz + t), Vector2(hx - t * 0.5, hz - t), Vector2(1, 0), fy, top, t, right_ops, ext_col, M.MAT_PLASTER, int_col, M.MAT_PLASTER, TRIM)
	# Rückseite mit Personaltür
	var bd0 := 8.75 + hx
	var bd1 := 9.75 + hx
	var back_ops := [[bd0, bd1, 0.0, 2.15, "door"], [4.6 + hx, 6.2 + hx, 1.5, 2.3, "win"]]
	var back := g.wall(Vector2(-hx, -hz + t * 0.5), Vector2(hx, -hz + t * 0.5), Vector2(0, -1), fy, top, t, back_ops, ext_col, M.MAT_PLASTER,
			Color(0.95, 0.95, 0.93), M.MAT_TILES, TRIM)
	# Die Wand-Funktion dreht Öffnungen bei nach außen zeigender Normale um (Rückseite)
	g.door_spec(back, L.W - bd1, L.W - bd0, 2.12, Color(0.65, 0.67, 0.7))
	g.box(Vector3(-9.85, -0.05, -hz - 0.9), Vector3(-8.65, fy * 0.5, -hz), Color(0.7, 0.7, 0.72), M.MAT_CONCRETE, true)
	# Rote Blende oben rundherum + gelber Streifen
	g.box(Vector3(-hx - 0.08, top - 0.75, hz - 0.02), Vector3(hx + 0.08, top, hz + 0.16), RED, M.MAT_GLOSSY)
	g.box(Vector3(-hx - 0.08, top - 0.86, hz - 0.02), Vector3(hx + 0.08, top - 0.75, hz + 0.17), YELLOW, M.MAT_GLOSSY)
	for sx: float in [-1.0, 1.0]:
		g.box(Vector3(sx * hx - 0.16 if sx > 0 else -hx - 0.08, top - 0.75, -hz), Vector3(sx * hx + 0.08 if sx > 0 else -hx + 0.16, top, hz), RED, M.MAT_GLOSSY)
	g.box(Vector3(-hx, top - 0.75, -hz - 0.08), Vector3(hx, top, -hz + 0.16), RED, M.MAT_GLOSSY)
	# Sockel
	g.box(Vector3(-hx - 0.04, 0.0, hz - 0.02), Vector3(-0.0 + L.DOOR_X0 - 0.15, 0.45 + fy, hz + 0.08), RED_DARK, M.MAT_GLOSSY)
	g.box(Vector3(L.DOOR_X1 + 0.15, 0.0, hz - 0.02), Vector3(hx + 0.04, 0.45 + fy, hz + 0.08), RED_DARK, M.MAT_GLOSSY)

	_roof_and_sign(g, top)
	g.begin_interior()
	_floors(g)
	_counter(g)
	_kitchen(g)
	_dining(g)
	g.end_interior()
	g.light(Vector3(-4.0, top - 0.45, 4.2), 1.7, 11.0, "shop")
	g.light(Vector3(5.0, top - 0.45, 4.2), 1.5, 10.0, "shop")
	g.light(Vector3(-0.5, top - 0.45, -3.0), 1.6, 11.0, "shop")
	g.geo.roofs.append({"builder": g.roof, "xf": g.xf, "half": Vector3(hx + 0.1, top + 3.0, hz + 0.1), "building": g.bidx})


# ============================================================================================
# Grundstück: Vorplatz, Parkplatz, Terrasse, Werbepylon
# ============================================================================================

static func _site(g: BuildingGen, b: Dictionary) -> void:
	var hz := L.HZ
	var hx := L.HX
	# Grundstück in Gebäude-Koordinaten
	var sx0 := -L.SITE_SIZE.x * 0.5 - L.BUILDING_OFFSET.x
	var sx1 := L.SITE_SIZE.x * 0.5 - L.BUILDING_OFFSET.x
	var sz0 := -L.SITE_SIZE.y * 0.5 - L.BUILDING_OFFSET.z
	var sz1 := L.SITE_SIZE.y * 0.5 - L.BUILDING_OFFSET.z
	var paving := Color(0.86, 0.82, 0.76)
	# Vorplatz (Platten) vor dem Gebäude bis zum Gehweg
	g.box(Vector3(-hx - 0.3, -0.4, hz), Vector3(sx1, 0.02, sz1), paving, M.MAT_PAVING, true)
	# Seitenstreifen rechts (Terrasse) und hinten
	g.box(Vector3(hx, -0.4, sz0), Vector3(sx1, 0.02, hz), Color(0.45, 0.66, 0.32), M.MAT_GRASS, true)
	g.box(Vector3(-hx, -0.4, sz0), Vector3(hx, 0.02, -hz), Color(0.62, 0.62, 0.64), M.MAT_CONCRETE, true)
	# Parkplatz links (Asphalt mit Markierungen)
	var px0 := sx0
	var px1 := -hx - 0.3
	g.box(Vector3(px0, -0.4, sz0), Vector3(px1, 0.02, sz1), Color(0.33, 0.34, 0.37), M.MAT_PARKING, true)
	var white := Color(0.95, 0.95, 0.92)
	for k in range(5):
		var z := sz0 + 1.0 + k * 2.8
		g.floor_quad(px0 + 0.6, z - 0.06, px0 + 5.6, z + 0.06, 0.026, white, M.MAT_PLAIN)
	g.label("Parken für Gäste", Vector3((px0 + px1) * 0.5, 0.05, sz1 - 0.6), 0.0, 0.8, Color(1, 1, 1), true)
	for k in range(2):
		var z := sz0 + 2.4 + k * 2.8
		var p := Vector3(px0 + 3.2, 0.02, z)
		g.geo.plan.parking_spots.append({"pos": g.xf * p, "yaw": float(b["yaw"]) - PI * 0.5, "home": false})
	# Blumenkübel entlang des Vorplatzes, Fahrradständer, Mülleimer
	for x: float in [-9.5, -6.0, 5.2, 9.2]:
		g.box(Vector3(x - 0.5, 0.02, sz1 - 1.1), Vector3(x + 0.5, 0.55, sz1 - 0.4), Color(0.85, 0.83, 0.8), M.MAT_CONCRETE, true)
		g.blob(Vector3(x, 0.75, sz1 - 0.75), 0.38, Vector3(1.3, 0.7, 0.9), 610 + int(x * 3.0), Color(0.36, 0.62, 0.3), M.MAT_GRASS)
		g.blob(Vector3(x + 0.2, 0.92, sz1 - 0.8), 0.1, Vector3(1, 1, 1), 640 + int(x), [Color(1, 0.45, 0.55), Color(1, 0.85, 0.3), Color(0.95, 0.95, 0.95)][int(absf(x)) % 3])
	for k in range(4):
		var x := 3.0 + k * 0.6
		g.cyl(Vector3(x, 0.02, hz + 2.2), 0.03, 0.03, 0.8, 6, Color(0.3, 0.32, 0.36), M.MAT_METAL)
	g.box(Vector3(2.9, 0.75, hz + 2.17), Vector3(4.9, 0.82, hz + 2.23), Color(0.3, 0.32, 0.36), M.MAT_METAL)
	g.prop("bin", Transform3D(Basis(), Vector3(-2.4, 0.02, hz + 1.2)))
	g.prop("bin", Transform3D(Basis(), Vector3(2.4, 0.02, hz + 1.2)))
	# Außentische mit Sonnenschirmen
	for tx: float in [-6.5, 7.0]:
		var tz := hz + 2.6
		g.cyl(Vector3(tx, 0.02, tz), 0.3, 0.06, 0.06, 12, Color(0.3, 0.3, 0.33), M.MAT_METAL)
		g.cyl(Vector3(tx, 0.02, tz), 0.05, 0.05, 0.74, 8, Color(0.3, 0.3, 0.33), M.MAT_METAL)
		g.cyl(Vector3(tx, 0.74, tz), 0.55, 0.55, 0.04, 16, Color(0.97, 0.97, 0.95), M.MAT_GLOSSY)
		g.cyl(Vector3(tx, 0.78, tz), 0.03, 0.03, 1.7, 6, Color(0.9, 0.9, 0.9), M.MAT_METAL)
		g.cyl(Vector3(tx, 2.25, tz), 1.35, 0.05, 0.45, 12, RED if tx < 0.0 else YELLOW, M.MAT_FABRIC)
		for k in range(4):
			var a := TAU * k / 4.0 + 0.4
			var cx := tx + cos(a) * 0.9
			var cz := tz + sin(a) * 0.9
			g.box(Vector3(cx - 0.2, 0.44, cz - 0.2), Vector3(cx + 0.2, 0.48, cz + 0.2), YELLOW if tx < 0.0 else RED, M.MAT_GLOSSY)
			for lx: float in [-0.17, 0.17]:
				for lz: float in [-0.17, 0.17]:
					g.box(Vector3(cx + lx - 0.02, 0.02, cz + lz - 0.02), Vector3(cx + lx + 0.02, 0.44, cz + lz + 0.02), Color(0.3, 0.3, 0.33), M.MAT_METAL)
	# Werbepylon an der Straßenecke
	var pp := Vector3(sx1 - 1.6, 0.02, sz1 - 1.2)
	g.cyl(pp, 0.35, 0.28, 0.4, 12, Color(0.6, 0.6, 0.62), M.MAT_CONCRETE)
	g.cyl(pp, 0.16, 0.14, 6.2, 10, Color(0.75, 0.77, 0.8), M.MAT_METAL)
	var sign_basis := Basis(Vector3.UP, deg_to_rad(45.0))
	var sign_c := pp + Vector3(0, 6.6, 0)
	g.box_xf(Transform3D(sign_basis, sign_c), Vector3(2.6, 1.7, 0.4), RED, M.MAT_GLOSSY)
	g.box_xf(Transform3D(sign_basis, sign_c + Vector3(0, -0.98, 0)), Vector3(2.7, 0.26, 0.46), YELLOW, M.MAT_GLOSSY)
	for s: float in [1.0, -1.0]:
		var n := sign_basis.z * s
		g.box_xf(Transform3D(sign_basis, sign_c + n * 0.21 + Vector3(0, 0.25, 0)), Vector3(0.7, 0.7, 0.03), YELLOW, M.MAT_LAMP)
		var yaw := deg_to_rad(45.0) + (0.0 if s > 0.0 else PI)
		g.label("SONNEN-BURGER", sign_c + n * 0.24 + Vector3(0, -0.45, 0), yaw, 0.95, Color(1.0, 0.95, 0.8), false)
	g.prop("bush", Transform3D(Basis().scaled(Vector3.ONE * 0.9), Vector3(sx1 - 2.6, 0.1, -2.0)))
	g.prop("bush", Transform3D(Basis().scaled(Vector3.ONE * 0.8), Vector3(sx1 - 2.0, 0.1, 2.5)))
	g.prop("tree_1", Transform3D(Basis().scaled(Vector3.ONE * 0.9), Vector3(sx1 - 2.4, 0.0, -6.5)))


# ============================================================================================
# Dach & Schriftzug
# ============================================================================================

static func _roof_and_sign(g: BuildingGen, top: float) -> void:
	var hx := L.HX
	var hz := L.HZ
	var r := g.roof
	# Flachdach mit Attika (eigene Gruppe: wird ausgeblendet, wenn man drin ist)
	g.box(Vector3(-hx - 0.1, top, -hz - 0.1), Vector3(hx + 0.1, top + 0.3, hz + 0.1), Color(0.6, 0.6, 0.62), M.MAT_CONCRETE, false, r)
	for s: float in [-1.0, 1.0]:
		g.box(Vector3(-hx - 0.1, top + 0.3, s * hz - 0.15), Vector3(hx + 0.1, top + 0.75, s * hz + 0.15), RED, M.MAT_GLOSSY, false, r)
		g.box(Vector3(s * hx - 0.15, top + 0.3, -hz), Vector3(s * hx + 0.15, top + 0.75, hz), RED, M.MAT_GLOSSY, false, r)
	# Lüftungsgeräte
	g.box(Vector3(-6.0, top + 0.3, -4.5), Vector3(-3.6, top + 1.4, -2.8), Color(0.75, 0.76, 0.78), M.MAT_METAL, false, r)
	g.box(Vector3(2.0, top + 0.3, -5.5), Vector3(3.4, top + 1.1, -4.3), Color(0.75, 0.76, 0.78), M.MAT_METAL, false, r)
	g.cyl(Vector3(-4.8, top + 1.4, -3.65), 0.5, 0.5, 0.15, 14, Color(0.4, 0.42, 0.45), M.MAT_METAL, r)
	# Decke innen
	g.box(Vector3(-hx + L.WALL, top - 0.08, -hz + L.WALL), Vector3(hx - L.WALL, top, hz - L.WALL), Color(0.98, 0.97, 0.94), M.MAT_PLASTER, false, r, M.FACE_NY)
	# Schriftzug mit Sonnen-Logo auf der roten Blende über dem Eingang (bleibt sichtbar, auch ohne Dach)
	var sy := top - 0.38
	var logo := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-4.9, sy, hz + 0.16))
	g.city.add_cylinder(g.xf * logo, 0.3, 0.3, 0.04, 18, YELLOW, M.MAT_LAMP, 0.0)
	for k in range(10):
		var a := TAU * k / 10.0
		var c := Vector3(-4.9 + cos(a) * 0.4, sy + sin(a) * 0.4, hz + 0.18)
		g.box_xf(Transform3D(Basis(Vector3.BACK, a), c), Vector3(0.14, 0.05, 0.03), YELLOW, M.MAT_LAMP)
	g.label("SONNEN-BURGER", Vector3(0.5, sy, hz + 0.17), 0.0, 1.75, YELLOW, false)


# ============================================================================================
# Böden
# ============================================================================================

static func _floors(g: BuildingGen) -> void:
	var fy := L.FLOOR_Y + 0.004
	var ix := L.IX
	var iz := L.IZ
	# Gastraum: Schachbrett aus Fliesen (creme/rot)
	var tile := 0.75
	var z := L.COUNTER_Z1 - 0.4
	var row := 0
	while z < iz - 0.001:
		var z1 := minf(z + tile, iz)
		var x := -ix
		var col_i := row
		while x < ix - 0.001:
			var x1 := minf(x + tile, ix)
			var c := Color(0.97, 0.93, 0.85) if col_i % 2 == 0 else Color(0.86, 0.32, 0.26)
			g.floor_quad(x, z, x1, z1, fy, c, M.MAT_TILES)
			x = x1
			col_i += 1
		z = z1
		row += 1
	# Küche: rutschfeste Fliesen
	g.floor_quad(-ix, -iz, ix, L.COUNTER_Z1 - 0.4, fy, Color(0.72, 0.5, 0.4), M.MAT_TILES)


# ============================================================================================
# Theke, Trennwände, Menütafeln
# ============================================================================================

static func _counter(g: BuildingGen) -> void:
	var fy := L.FLOOR_Y
	var z0 := L.COUNTER_Z0
	var z1 := L.COUNTER_Z1
	var top := fy + L.COUNTER_H
	for part: Vector2 in [L.COUNTER_LEFT, L.COUNTER_RIGHT]:
		g.box(Vector3(part.x, fy, z0 + 0.05), Vector3(part.y, top - 0.05, z1 - 0.05), RED, M.MAT_GLOSSY, true)
		g.box(Vector3(part.x - 0.03, top - 0.05, z0), Vector3(part.y + 0.03, top, z1), Color(0.93, 0.92, 0.9), M.MAT_GLOSSY)
		g.box(Vector3(part.x, fy + 0.35, z1 - 0.06), Vector3(part.y, fy + 0.42, z1 - 0.03), YELLOW, M.MAT_GLOSSY)
		g.box(Vector3(part.x, fy, z1 - 0.08), Vector3(part.y, fy + 0.1, z1 - 0.04), Color(0.3, 0.3, 0.33), M.MAT_METAL)
	# Kasse (Bildschirm zur Kundenseite gekippt)
	var rx := L.REGISTER_X
	g.box(Vector3(rx - 0.25, top, 0.2), Vector3(rx + 0.25, top + 0.08, 0.6), Color(0.25, 0.25, 0.28), M.MAT_GLOSSY)
	g.box(Vector3(rx - 0.04, top + 0.08, 0.36), Vector3(rx + 0.04, top + 0.3, 0.44), Color(0.3, 0.3, 0.33), M.MAT_METAL)
	g.box_xf(Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(rx, top + 0.42, 0.38)), Vector3(0.42, 0.28, 0.04), Color(0.2, 0.2, 0.22), M.MAT_GLOSSY)
	g.box_xf(Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(rx, top + 0.42, 0.405)), Vector3(0.37, 0.23, 0.01), Color(0.35, 0.65, 0.9), M.MAT_SCREEN)
	# Tablett-Ablagen (Markierung auf der Theke)
	for x: float in L.TRAY_SLOTS:
		g.box(Vector3(x - 0.36, top, 0.12), Vector3(x + 0.36, top + 0.006, 0.68), Color(0.85, 0.84, 0.82), M.MAT_PLAIN)
	g.label("Ausgabe", Vector3(-2.05, top + 0.02, 0.81), 0.0, 0.42, Color(0.98, 0.95, 0.85), true)
	# Trennwände links/rechts der Theke (Fliesen) bis zur Decke
	var wtop := fy + L.WALL_H
	for part: Vector2 in [Vector2(-L.IX, L.COUNTER_LEFT.x), Vector2(L.COUNTER_RIGHT.y, L.IX)]:
		g.box(Vector3(part.x, fy, 0.2), Vector3(part.y, wtop, 0.6), Color(0.97, 0.95, 0.9), M.MAT_TILES, true)
		g.box(Vector3(part.x, fy, 0.59), Vector3(part.y, fy + 1.1, 0.62), RED, M.MAT_TILES)
	# Blende über der Theke mit Menütafeln
	g.box(Vector3(L.COUNTER_LEFT.x, fy + 2.75, 0.1), Vector3(L.COUNTER_RIGHT.y, wtop, 0.65), RED_DARK, M.MAT_GLOSSY, true)
	var boards := [
		["Burger", ["Hamburger  4,50", "Cheeseburger  5,00", "Bacon-Burger  6,50", "Doppel-Burger  7,00"], -4.6],
		["Beilagen & Eis", ["Pommes  2,80", "Eis (Vanille, Schoko,", "Erdbeer)  2,50"], 0.0],
		["Getränke", ["Cola  2,20", "Orangenlimo  2,20", "Wasser  2,20"], 4.6],
	]
	for bd in boards:
		var bx: float = bd[2]
		g.box(Vector3(bx - 2.1, fy + 2.85, 0.65), Vector3(bx + 2.1, fy + 3.85, 0.68), Color(0.16, 0.16, 0.2), M.MAT_SCREEN)
		g.label(String(bd[0]), Vector3(bx, fy + 3.62, 0.7), 0.0, 0.62, YELLOW, false)
		var lines: Array = bd[1]
		for i in lines.size():
			g.label(String(lines[i]), Vector3(bx, fy + 3.36 - i * 0.17, 0.7), 0.0, 0.36, Color(1, 1, 1), false)
	# Stempeluhr (Küchenseite der rechten Trennwand)
	var cp := L.CLOCK_POS
	g.box(Vector3(cp.x - 0.2, fy + 1.25, 0.1), Vector3(cp.x + 0.2, fy + 1.7, 0.2), Color(0.85, 0.82, 0.7), M.MAT_GLOSSY)
	g.box(Vector3(cp.x - 0.15, fy + 1.45, 0.09), Vector3(cp.x + 0.15, fy + 1.62, 0.1), Color(0.2, 0.3, 0.25), M.MAT_SCREEN)
	g.box(Vector3(cp.x + 0.3, fy + 1.1, 0.12), Vector3(cp.x + 0.62, fy + 1.75, 0.2), Color(0.55, 0.57, 0.6), M.MAT_METAL)
	for k in range(5):
		g.box(Vector3(cp.x + 0.33 + k * 0.055, fy + 1.5, 0.1), Vector3(cp.x + 0.37 + k * 0.055, fy + 1.72, 0.12), Color(0.95, 0.9, 0.7), M.MAT_PLAIN)
	g.label("Stempeluhr", Vector3(cp.x, fy + 1.86, 0.08), PI, 0.38, Color(0.25, 0.25, 0.3), false)


# ============================================================================================
# Küche
# ============================================================================================

static func _kitchen(g: BuildingGen) -> void:
	var fy := L.FLOOR_Y
	var top := fy + L.ISLAND_H
	var z0 := L.ISLAND_Z0
	var z1 := L.ISLAND_Z1
	# Insel (Edelstahl)
	g.box(Vector3(L.ISLAND_X.x, fy, z0), Vector3(L.ISLAND_X.y, top - 0.04, z1), STEEL, M.MAT_METAL, true)
	g.box(Vector3(L.ISLAND_X.x - 0.02, top - 0.04, z0 - 0.02), Vector3(L.ISLAND_X.y + 0.02, top, z1 + 0.02), Color(0.88, 0.89, 0.91), M.MAT_METAL)
	g.box(Vector3(L.ISLAND_X.x, fy, z1 - 0.02), Vector3(L.ISLAND_X.y, fy + 0.12, z1 + 0.01), STEEL_DARK, M.MAT_METAL)
	# Fritteuse: Gehäuse mit zwei Ölbecken
	var fx := L.FRYER_X
	g.box(Vector3(fx - 0.6, top, z0 + 0.05), Vector3(fx + 0.6, top + 0.16, z1 - 0.05), Color(0.62, 0.64, 0.68), M.MAT_METAL)
	for k in range(2):
		var cx := fx - 0.28 + k * 0.56
		g.box(Vector3(cx - 0.22, top + 0.16, z0 + 0.15), Vector3(cx + 0.22, top + 0.165, z1 - 0.2), Color(0.85, 0.62, 0.18), M.MAT_GLOSSY)
	g.box(Vector3(fx - 0.6, top + 0.16, z0 + 0.03), Vector3(fx + 0.6, top + 0.55, z0 + 0.1), Color(0.62, 0.64, 0.68), M.MAT_METAL)
	g.label("Fritteuse", Vector3(fx, top + 0.62, z0 + 0.1), 0.0, 0.42, Color(0.2, 0.2, 0.25), true)
	# Grillplatte
	var gx := L.GRILL_X
	g.box(Vector3(gx - 0.7, top, z0 + 0.05), Vector3(gx + 0.7, top + 0.1, z1 - 0.05), Color(0.55, 0.56, 0.6), M.MAT_METAL)
	g.box(Vector3(gx - 0.65, top + 0.1, z0 + 0.12), Vector3(gx + 0.65, top + 0.115, z1 - 0.12), Color(0.18, 0.18, 0.2), M.MAT_METAL)
	g.box(Vector3(gx - 0.7, top + 0.1, z0 + 0.03), Vector3(gx + 0.7, top + 0.45, z0 + 0.09), Color(0.62, 0.64, 0.68), M.MAT_METAL)
	g.label("Grill", Vector3(gx, top + 0.52, z0 + 0.1), 0.0, 0.42, Color(0.2, 0.2, 0.25), true)
	# Warmhaltefach für fertige Pattys (zwischen Grill und Burger-Station)
	g.box(Vector3(gx + 0.8, top, z0 + 0.15), Vector3(gx + 1.25, top + 0.14, z0 + 0.6), Color(0.7, 0.72, 0.75), M.MAT_METAL)
	# Burger-Station: Schneidebrett + Zutatenschalen
	var bx := L.BURGER_X
	g.box(Vector3(bx - 0.45, top, z1 - 0.48), Vector3(bx + 0.45, top + 0.03, z1 - 0.08), WOOD, M.MAT_PLAIN)
	var bins := [Color(0.9, 0.7, 0.42), Color(0.45, 0.28, 0.18), Color(1.0, 0.82, 0.28), Color(0.45, 0.78, 0.3),
		Color(0.92, 0.3, 0.25), Color(0.85, 0.45, 0.4), Color(0.95, 0.75, 0.48)]
	for k in range(bins.size()):
		var cx := bx - 0.9 + k * 0.3
		g.box(Vector3(cx - 0.13, top, z0 + 0.08), Vector3(cx + 0.13, top + 0.08, z0 + 0.38), Color(0.82, 0.84, 0.86), M.MAT_METAL)
		g.box(Vector3(cx - 0.11, top + 0.06, z0 + 0.1), Vector3(cx + 0.11, top + 0.085, z0 + 0.36), bins[k], M.MAT_PLAIN)
	g.label("Burger", Vector3(bx, top + 0.5, z0 + 0.06), 0.0, 0.42, Color(0.2, 0.2, 0.25), true)
	# Getränkespender
	var dx := L.DRINK_X
	g.box(Vector3(dx - 0.5, top, z0 + 0.05), Vector3(dx + 0.5, top + 0.85, z0 + 0.45), Color(0.85, 0.2, 0.18), M.MAT_GLOSSY)
	g.box(Vector3(dx - 0.46, top + 0.6, z0 + 0.45), Vector3(dx + 0.46, top + 0.82, z0 + 0.5), Color(0.98, 0.95, 0.9), M.MAT_GLOSSY)
	var drink_cols := [Color(0.3, 0.17, 0.1), Color(1.0, 0.55, 0.12), Color(0.55, 0.8, 0.95)]
	for k in range(3):
		var cx := dx - 0.3 + k * 0.3
		g.box(Vector3(cx - 0.08, top + 0.66, z0 + 0.5), Vector3(cx + 0.08, top + 0.78, z0 + 0.52), drink_cols[k], M.MAT_GLOSSY)
		g.box(Vector3(cx - 0.035, top + 0.48, z0 + 0.45), Vector3(cx + 0.035, top + 0.6, z0 + 0.55), Color(0.3, 0.3, 0.32), M.MAT_METAL)
	g.box(Vector3(dx - 0.5, top, z0 + 0.45), Vector3(dx + 0.5, top + 0.03, z1 - 0.1), Color(0.35, 0.36, 0.4), M.MAT_METAL)
	g.label("Getränke", Vector3(dx, top + 0.95, z0 + 0.06), 0.0, 0.42, Color(0.98, 0.95, 0.9), true)
	# Becherstapel
	g.cyl(Vector3(dx + 0.68, top, z0 + 0.3), 0.06, 0.07, 0.42, 10, Color(0.98, 0.98, 0.96), M.MAT_GLOSSY)
	# Softeis-Maschine
	var ix := L.ICE_X
	g.box(Vector3(ix - 0.5, top, z0 + 0.05), Vector3(ix + 0.5, top + 0.95, z0 + 0.5), Color(0.92, 0.93, 0.95), M.MAT_GLOSSY)
	g.box(Vector3(ix - 0.5, top + 0.95, z0 + 0.05), Vector3(ix + 0.5, top + 1.05, z0 + 0.5), Color(0.55, 0.75, 0.95), M.MAT_GLOSSY)
	var ice_cols := [Color(0.98, 0.93, 0.78), Color(0.45, 0.28, 0.18), Color(0.98, 0.6, 0.7)]
	for k in range(3):
		var cx := ix - 0.3 + k * 0.3
		g.box(Vector3(cx - 0.09, top + 0.7, z0 + 0.5), Vector3(cx + 0.09, top + 0.85, z0 + 0.53), ice_cols[k], M.MAT_GLOSSY)
		g.box(Vector3(cx - 0.04, top + 0.45, z0 + 0.48), Vector3(cx + 0.04, top + 0.6, z0 + 0.58), Color(0.7, 0.72, 0.75), M.MAT_METAL)
	g.box(Vector3(ix - 0.5, top, z0 + 0.5), Vector3(ix + 0.5, top + 0.03, z1 - 0.1), Color(0.35, 0.36, 0.4), M.MAT_METAL)
	g.label("Softeis", Vector3(ix, top + 1.12, z0 + 0.06), 0.0, 0.42, Color(0.2, 0.2, 0.25), true)
	g.cyl(Vector3(ix + 0.7, top, z0 + 0.3), 0.04, 0.06, 0.3, 8, Color(0.85, 0.65, 0.38), M.MAT_PLAIN)
	# Küchen-Mülleimer
	var tp := L.TRASH_POS
	g.cyl(Vector3(tp.x, fy, tp.y), 0.3, 0.32, 0.85, 14, Color(0.4, 0.42, 0.46), M.MAT_METAL)
	g.cyl(Vector3(tp.x, fy + 0.85, tp.y), 0.33, 0.3, 0.06, 14, Color(0.3, 0.6, 0.35), M.MAT_GLOSSY)
	g.geo.add_collision_box(g.bpos, g.xf * Transform3D(Basis(), Vector3(tp.x, fy + 0.45, tp.y)), Vector3(0.6, 0.9, 0.6))
	# Rückwand: Kühlschränke, Regale, Spüle
	var bz := -L.IZ
	for k in range(2):
		var x0 := -L.IX + 0.1 + k * 1.15
		g.box(Vector3(x0, fy, bz), Vector3(x0 + 1.1, fy + 2.15, bz + 0.75), Color(0.86, 0.87, 0.9), M.MAT_METAL, true)
		g.box(Vector3(x0 + 0.95, fy + 0.9, bz + 0.75), Vector3(x0 + 1.0, fy + 1.5, bz + 0.8), Color(0.5, 0.52, 0.56), M.MAT_METAL)
	for k in range(2):
		var x0 := -7.6 + k * 2.3
		g.box(Vector3(x0, fy, bz), Vector3(x0 + 2.1, fy + 2.0, bz + 0.45), Color(0.6, 0.62, 0.66), M.MAT_METAL, true)
		for shelf in range(4):
			var y := fy + 0.35 + shelf * 0.48
			for i in range(5):
				var cx := x0 + 0.25 + i * 0.4
				var c: Color = [Color(0.85, 0.65, 0.4), Color(0.95, 0.95, 0.9), Color(0.9, 0.3, 0.25), Color(1.0, 0.8, 0.3)][(i + shelf + k) % 4]
				g.box(Vector3(cx - 0.15, y, bz + 0.48), Vector3(cx + 0.15, y + 0.28, bz + 0.75), c, M.MAT_PLAIN)
	g.box(Vector3(4.4, fy, bz), Vector3(6.6, fy + 0.9, bz + 0.65), STEEL, M.MAT_METAL, true)
	g.box(Vector3(4.6, fy + 0.84, bz + 0.1), Vector3(5.4, fy + 0.91, bz + 0.55), Color(0.5, 0.55, 0.6), M.MAT_GLOSSY)
	g.cyl(Vector3(5.0, fy + 0.9, bz + 0.08), 0.025, 0.025, 0.35, 8, Color(0.75, 0.77, 0.8), M.MAT_METAL)
	g.box(Vector3(-1.5, fy, bz), Vector3(1.5, fy + 0.9, bz + 0.6), STEEL, M.MAT_METAL, true)
	# Fliesenspiegel
	g.box(Vector3(-L.IX, fy + 0.9, bz), Vector3(L.IX, fy + 1.9, bz + 0.01), Color(0.95, 0.96, 0.97), M.MAT_TILES)
	# Dunstabzug über Fritteuse und Grill
	g.box(Vector3(-6.7, fy + 2.6, -3.6), Vector3(-2.4, fy + 3.1, -2.3), Color(0.8, 0.82, 0.85), M.MAT_METAL)
	g.box(Vector3(-5.0, fy + 3.1, -3.2), Vector3(-4.2, fy + L.WALL_H, -2.6), Color(0.8, 0.82, 0.85), M.MAT_METAL)
	# Bestell-Bildschirm über der Insel (Text zur Laufzeit)
	g.box(Vector3(-1.2, fy + 2.35, -3.0), Vector3(2.4, fy + 3.05, -2.94), Color(0.15, 0.15, 0.18), M.MAT_SCREEN)
	g.box(Vector3(0.55, fy + 3.05, -2.99), Vector3(0.65, fy + L.WALL_H, -2.95), Color(0.3, 0.3, 0.33), M.MAT_METAL)


# ============================================================================================
# Gastraum
# ============================================================================================

static func _dining(g: BuildingGen) -> void:
	var fy := L.FLOOR_Y
	var tabletop := fy + L.TABLE_H
	for i in L.TABLES.size():
		var tp: Vector2 = L.TABLES[i]
		var hw := L.TABLE_SIZE.x * 0.5
		var hd := L.TABLE_SIZE.y * 0.5
		# Tisch (Säule + Platte)
		g.cyl(Vector3(tp.x, fy, tp.y), 0.32, 0.08, 0.05, 12, Color(0.25, 0.25, 0.28), M.MAT_METAL)
		g.cyl(Vector3(tp.x, fy, tp.y), 0.06, 0.06, L.TABLE_H - 0.04, 8, Color(0.25, 0.25, 0.28), M.MAT_METAL)
		g.box(Vector3(tp.x - hw, tabletop - 0.045, tp.y - hd), Vector3(tp.x + hw, tabletop, tp.y + hd), Color(0.98, 0.97, 0.94), M.MAT_GLOSSY, true)
		g.box(Vector3(tp.x - hw - 0.005, tabletop - 0.06, tp.y - hd - 0.005), Vector3(tp.x + hw + 0.005, tabletop - 0.045, tp.y + hd + 0.005), RED, M.MAT_GLOSSY)
		# Tischnummer (Aufsteller)
		g.box(Vector3(tp.x + hw - 0.2, tabletop, tp.y - 0.06), Vector3(tp.x + hw - 0.08, tabletop + 0.16, tp.y + 0.06), YELLOW, M.MAT_GLOSSY)
		for s: float in [1.0, -1.0]:
			g.label(str(i + 1), Vector3(tp.x + hw - 0.14, tabletop + 0.085, tp.y + s * 0.065), 0.0 if s > 0.0 else PI, 0.3, Color(0.35, 0.15, 0.1), false)
		# Stühle (gepolstert)
		for st in L.seats(i):
			var sp: Vector3 = st[0]
			var face: Vector3 = st[1]
			var back_z := sp.z - face.z * 0.24
			g.box(Vector3(sp.x - 0.24, fy + L.SEAT_H - 0.06, sp.z - 0.22), Vector3(sp.x + 0.24, fy + L.SEAT_H, sp.z + 0.22), YELLOW, M.MAT_GLOSSY)
			g.box(Vector3(sp.x - 0.24, fy + L.SEAT_H, back_z - 0.03), Vector3(sp.x + 0.24, fy + 0.98, back_z + 0.03), YELLOW, M.MAT_GLOSSY)
			for lx: float in [-0.2, 0.2]:
				for lz: float in [-0.18, 0.18]:
					g.box(Vector3(sp.x + lx - 0.02, fy, sp.z + lz - 0.02), Vector3(sp.x + lx + 0.02, fy + L.SEAT_H - 0.06, sp.z + lz + 0.02),
							Color(0.3, 0.3, 0.33), M.MAT_METAL)
		# Hängelampe
		g.cyl(Vector3(tp.x, fy + 2.55, tp.y), 0.24, 0.08, 0.22, 12, RED, M.MAT_GLOSSY)
		g.cyl(Vector3(tp.x, fy + 2.5, tp.y), 0.16, 0.16, 0.05, 12, Color(1.0, 0.92, 0.7), M.MAT_LAMP)
		g.cyl(Vector3(tp.x, fy + 2.77, tp.y), 0.01, 0.01, L.WALL_H - 2.77, 4, Color(0.2, 0.2, 0.22), M.MAT_METAL)
	# Tablett-Rückgabe mit Abfalleimer
	var rp := L.RETURN_POS
	g.box(Vector3(rp.x - 0.75, fy, rp.y - 0.3), Vector3(rp.x + 0.75, fy + 1.0, rp.y + 0.3), Color(0.45, 0.3, 0.22), M.MAT_PLAIN, true)
	g.box(Vector3(rp.x - 0.78, fy + 1.0, rp.y - 0.33), Vector3(rp.x + 0.78, fy + 1.04, rp.y + 0.33), Color(0.93, 0.92, 0.9), M.MAT_GLOSSY)
	g.box(Vector3(rp.x - 0.55, fy + 0.55, rp.y - 0.31), Vector3(rp.x - 0.05, fy + 0.85, rp.y - 0.3), Color(0.08, 0.08, 0.1), M.MAT_PLAIN)
	g.box(Vector3(rp.x + 0.1, fy + 1.04, rp.y - 0.25), Vector3(rp.x + 0.7, fy + 1.06, rp.y + 0.25), Color(0.6, 0.6, 0.62), M.MAT_METAL)
	g.label("Tablett-Rückgabe", Vector3(rp.x, fy + 1.35, rp.y - 0.34), PI, 0.42, Color(1.0, 0.95, 0.85), true)
	g.label("Danke!", Vector3(rp.x - 0.3, fy + 0.72, rp.y - 0.33), PI, 0.3, YELLOW, false)
	# Pflanzen und Poster
	for p: Vector2 in [Vector2(-10.2, 1.5), Vector2(10.2, 1.5), Vector2(-10.2, 6.8), Vector2(10.2, 6.9)]:
		g.cyl(Vector3(p.x, fy, p.y), 0.25, 0.3, 0.45, 12, Color(0.9, 0.88, 0.84), M.MAT_GLOSSY)
		g.blob(Vector3(p.x, fy + 0.85, p.y), 0.42, Vector3(0.9, 1.2, 0.9), 700 + int(p.x * 2.0 + p.y), Color(0.3, 0.6, 0.3), M.MAT_GRASS)
	var posters := [[Vector3(-L.IX + 0.02, fy + 1.9, 1.2), PI * 0.5, Color(1.0, 0.8, 0.3)], [Vector3(L.IX - 0.02, fy + 1.9, 1.3), -PI * 0.5, Color(0.5, 0.8, 0.95)]]
	for po in posters:
		var pp: Vector3 = po[0]
		var yaw: float = po[1]
		var bas := Basis(Vector3.UP, yaw)
		g.box_xf(Transform3D(bas, pp), Vector3(1.2, 1.5, 0.03), po[2], M.MAT_GLOSSY)
		# stilisierter Burger
		g.box_xf(Transform3D(bas, pp + Vector3(0, 0.25, 0) + bas.z * 0.02), Vector3(0.7, 0.18, 0.02), Color(0.92, 0.65, 0.3), M.MAT_PLAIN)
		g.box_xf(Transform3D(bas, pp + Vector3(0, 0.1, 0) + bas.z * 0.02), Vector3(0.75, 0.08, 0.02), Color(0.45, 0.8, 0.3), M.MAT_PLAIN)
		g.box_xf(Transform3D(bas, pp + Vector3(0, -0.02, 0) + bas.z * 0.02), Vector3(0.72, 0.14, 0.02), Color(0.45, 0.25, 0.15), M.MAT_PLAIN)
		g.box_xf(Transform3D(bas, pp + Vector3(0, -0.16, 0) + bas.z * 0.02), Vector3(0.7, 0.12, 0.02), Color(0.92, 0.65, 0.3), M.MAT_PLAIN)
		g.label("Lecker!", pp + Vector3(0, -0.5, 0) + bas.z * 0.03, yaw, 0.5, Color(0.6, 0.15, 0.1), false)
	# Fußmatte innen
	g.floor_quad(L.DOOR_X0 - 0.2, L.IZ - 1.4, L.DOOR_X1 + 0.2, L.IZ - 0.1, L.FLOOR_Y + 0.008, Color(0.3, 0.3, 0.33), M.MAT_FABRIC)
