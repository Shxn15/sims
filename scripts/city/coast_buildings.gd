class_name CoastBuildings
extends RefCounted
## Gebäude des Strandviertels "Sonnenstrand" (Miami-Stil), erzeugt im Stadt-Generator (BuildingGen):
##  - deco:      Art-déco-Hotels am Ozean-Boulevard (Pastellfarben, Fensterbrauen, Neon-Schriftzug, Terrassencafé)
##  - tower:     moderne weiße Wohntürme mit Glasbalkonen und Dachpool an der Flamingoallee
##  - promenade: Palmenpromenade (Fußgängerzone wie die Lincoln Road) mit Zebra-Pflaster, Rasenstreifen,
##               rosa Bänken, Palmen und orangen Café-Schirmen
##  - harbor:    Yachthafen mit Kai, Stegen, Jetski-Schwimmsteg, Hafenmeisterei und Molen
## Lokale Koordinaten wie in BuildingGen: +Z = Front (zur Straße), Ursprung = Mitte auf Grundstückshöhe.

const M = preload("res://scripts/city/mesh_builder.gd")

const PASTEL_WALLS: Array[Color] = [
	Color(0.97, 0.95, 0.91), Color(0.96, 0.6, 0.7), Color(0.45, 0.84, 0.82), Color(0.98, 0.84, 0.45),
	Color(0.74, 0.66, 0.95), Color(0.99, 0.72, 0.55), Color(0.58, 0.88, 0.66), Color(0.97, 0.95, 0.91),
]
const ACCENTS: Array[Color] = [
	Color(0.98, 0.42, 0.62), Color(0.15, 0.72, 0.78), Color(0.98, 0.62, 0.25), Color(0.55, 0.4, 0.9),
	Color(0.3, 0.78, 0.5), Color(0.98, 0.8, 0.25), Color(0.3, 0.55, 0.95),
]
const NEON: Array[Color] = [
	Color(1.0, 0.35, 0.75), Color(0.35, 0.95, 1.0), Color(1.0, 0.85, 0.3), Color(0.6, 0.45, 1.0), Color(0.45, 1.0, 0.6),
]
const HOTELS: Array[String] = [
	"Hotel Flamingo", "Ocean Breeze", "Hotel Coral", "The Palms", "Sunset Hotel", "Hotel Delfino", "Starlite",
	"Pelican", "Casa Marina", "Seaview", "Hotel Miramar", "Bayside", "Hotel Tropicana", "Blue Lagoon",
]
const TOWERS: Array[String] = ["Ocean Tower", "Palm Residences", "Coral Heights", "Bay View", "Sunrise Tower", "Azur"]


static func _pick(g: BuildingGen, arr: Array) -> Variant:
	return arr[g.rng.randi() % arr.size()]


# ============================================================================================
# Art-déco-Hotel
# ============================================================================================

static func deco(g: BuildingGen, b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var floors: int = b["floors"]
	var hx := w * 0.5
	var hz := d * 0.5
	var gh := 3.8
	var fh := 3.2
	var top := gh + (floors - 1) * fh
	var wall_col: Color = _pick(g, PASTEL_WALLS)
	var accent: Color = _pick(g, ACCENTS)
	if not wall_col.is_equal_approx(PASTEL_WALLS[0]) and g.rng.randf() < 0.4:
		accent = Color(0.99, 0.98, 0.95)
	var neon: Color = _pick(g, NEON)
	var trim := Color(0.99, 0.98, 0.96)
	var name: String = HOTELS[(g.bidx * 7 + int(g._rnd * 13.0)) % HOTELS.size()]
	# Sockel (begehbar) und Baukörper (geschlossen, Kollision)
	g.box(Vector3(-hx, -0.6, -hz), Vector3(hx, 0.12, hz), Color(0.75, 0.72, 0.68), M.MAT_CONCRETE, true)
	g.box(Vector3(-hx, 0.12, -hz), Vector3(hx, top, hz), wall_col, M.MAT_PLASTER, true)
	# Abgerundete Ecken vorne (typisch Art déco)
	if g.rng.randf() < 0.5:
		for sx: float in [-1.0, 1.0]:
			g.cyl(Vector3(sx * (hx - 0.6), 0.12, hz - 0.6), 0.9, 0.9, top - 0.12, 16, wall_col, M.MAT_PLASTER)
	var front := Transform3D(Basis(), Vector3(-hx, 0.0, hz))
	var back := Transform3D(Basis(Vector3.UP, PI), Vector3(hx, 0.0, -hz))
	var left := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-hx, 0.0, -hz))
	var right := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(hx, 0.0, hz))
	# Erdgeschoss: Lobby-Glasfront mit Eingang und Vordach
	var lob := w * 0.62
	var lx0 := hx - lob * 0.5
	g.facade_window(front, lx0, lx0 + lob, 0.5, 3.0, 0.0, trim)
	g.box(Vector3(-1.2, 0.12, hz), Vector3(1.2, 2.6, hz + 0.08), Color(0.15, 0.2, 0.28), M.MAT_GLOSSY)
	g.box(Vector3(-2.2, 3.05, hz), Vector3(2.2, 3.25, hz + 1.8), accent, M.MAT_PLAIN)
	g.box(Vector3(-2.2, 3.25, hz + 1.6), Vector3(2.2, 3.55, hz + 1.8), trim, M.MAT_PLAIN)
	# Obergeschosse: Fensterbänder mit "Augenbrauen" (Sonnenschutz-Kanten)
	var n_win := maxi(2, int(w / 3.0))
	for f in range(floors - 1):
		var y0 := gh + 0.75 + f * fh
		for k in range(n_win):
			var xc := w * (k + 0.5) / n_win
			if absf(xc - hx) < 1.0 and floors >= 3:
				continue     # Mittelachse: Turm-Element
			g.facade_window(front, xc - 0.7, xc + 0.7, y0, y0 + 1.45, 0.0, trim)
			g._frame_box(front, Vector3(xc - 0.95, y0 + 1.6, 0.0), Vector3(xc + 0.95, y0 + 1.72, 0.55), accent)
		# Seiten und Rückseite (schlichter)
		var n_side := maxi(1, int(d / 3.4))
		for k in range(n_side):
			var zc := d * (k + 0.5) / n_side
			g.facade_window(left, zc - 0.55, zc + 0.55, y0, y0 + 1.4, 0.0, trim)
			g.facade_window(right, zc - 0.55, zc + 0.55, y0, y0 + 1.4, 0.0, trim)
		for k in range(n_win):
			var xc := w * (k + 0.5) / n_win
			g.facade_window(back, xc - 0.55, xc + 0.55, y0, y0 + 1.4, 0.0, trim)
	# Horizontale Zierbänder
	for y: float in [gh, top - 0.4]:
		g.box(Vector3(-hx - 0.05, y - 0.12, hz - 0.02), Vector3(hx + 0.05, y + 0.12, hz + 0.12), accent, M.MAT_PLAIN)
	# Dachkante mit Stufengiebel (Zikkurat) in der Mitte
	g.box(Vector3(-hx - 0.1, top, -hz - 0.1), Vector3(hx + 0.1, top + 0.9, hz + 0.1), trim, M.MAT_PLAIN, true)
	var steps := 3
	for s in range(steps):
		var sw := w * (0.42 - s * 0.11)
		g.box(Vector3(-sw * 0.5, top + 0.9 + s * 0.7, hz - 1.2), Vector3(sw * 0.5, top + 1.6 + s * 0.7, hz + 0.1), wall_col if s % 2 == 0 else accent, M.MAT_PLASTER)
	# Senkrechte Turm-"Flosse" mit Neon-Buchstaben
	var fin_h := top + 4.2
	g.box(Vector3(-0.55, gh, hz - 0.3), Vector3(0.55, fin_h, hz + 0.6), accent, M.MAT_PLAIN)
	var letters := ""
	var short := name.replace("Hotel ", "").to_upper()
	if short.length() > 8:
		short = short.substr(0, 8)
	for i in range(short.length()):
		letters += short[i] + ("\n" if i < short.length() - 1 else "")
	g.label(letters, Vector3(0.0, (gh + fin_h) * 0.5 + 0.4, hz + 0.63), 0.0, 1.15, neon, true, true)
	# Schriftzug über der Lobby
	g.label(name.to_upper(), Vector3(0.0, gh - 0.5, hz + 0.14), 0.0, minf(1.5, w / 10.0), neon, true, true)
	# Neon-Leuchtstreifen an der Dachkante (leuchtet nachts)
	g.box(Vector3(-hx, top + 0.75, hz + 0.1), Vector3(hx, top + 0.83, hz + 0.16), neon, M.MAT_LAMP)
	g.box(Vector3(-hx, gh + 0.05, hz + 0.12), Vector3(hx, gh + 0.11, hz + 0.18), neon, M.MAT_LAMP)
	# Terrassen-Café im Vorgarten (Setback): Tische mit Schirmen, niedrige Mauer
	var setback: float = b.get("setback", 4.0)
	var tz0 := hz + 0.3
	var tz1 := hz + setback - 0.2
	g.floor_quad(-hx, tz0, hx, tz1, 0.1, Color(0.95, 0.9, 0.82), M.MAT_TILES)
	g.box(Vector3(-hx, 0.0, tz1 - 0.25), Vector3(-1.4, 0.55, tz1), wall_col, M.MAT_PLASTER, true)
	g.box(Vector3(1.4, 0.0, tz1 - 0.25), Vector3(hx, 0.55, tz1), wall_col, M.MAT_PLASTER, true)
	var umbrella: Color = _pick(g, [Color(0.98, 0.5, 0.2), Color(0.98, 0.38, 0.55), Color(0.2, 0.7, 0.8), Color(0.98, 0.98, 0.95)])
	var tables := maxi(1, int((w - 3.5) / 4.2))
	for k in range(tables):
		var tx := -hx + 1.8 + (w - 3.6) * (k + 0.5) / tables
		if absf(tx) < 1.8:
			continue
		cafe_table(g, Vector3(tx, 0.1, (tz0 + tz1) * 0.5), umbrella, true)
	g.light(Vector3(0, 2.5, hz - 1.0), 1.4, 9.0, "shop")


## Café-Tisch mit zwei Stühlen und optionalem Sonnenschirm (lokal zum aktuellen Gebäude).
static func cafe_table(g: BuildingGen, p: Vector3, umbrella: Color, with_umbrella: bool) -> void:
	var metal := Color(0.25, 0.26, 0.3)
	g.cyl(p, 0.05, 0.05, 0.74, 6, metal, M.MAT_METAL)
	g.cyl(p + Vector3(0, 0.74, 0), 0.42, 0.42, 0.04, 12, Color(0.98, 0.98, 0.96), M.MAT_PLAIN)
	for sx: float in [-0.75, 0.75]:
		g.box(p + Vector3(sx - 0.2, 0.42, -0.2), p + Vector3(sx + 0.2, 0.47, 0.2), metal, M.MAT_METAL)
		g.box(p + Vector3(sx + signf(sx) * 0.17, 0.47, -0.2), p + Vector3(sx + signf(sx) * 0.21, 0.9, 0.2), metal, M.MAT_METAL)
		for cz: float in [-0.16, 0.16]:
			g.box(p + Vector3(sx - 0.17, 0.0, cz - 0.02), p + Vector3(sx - 0.13, 0.42, cz + 0.02), metal, M.MAT_METAL)
	g.geo.add_collision_box(g.bpos, g.xf * Transform3D(Basis(), p + Vector3(0, 0.4, 0)), Vector3(0.9, 0.8, 0.9))
	if with_umbrella:
		g.cyl(p + Vector3(0, 0.74, 0), 0.03, 0.03, 1.6, 6, Color(0.95, 0.95, 0.93), M.MAT_PLAIN)
		var mb := g.city
		var top := g.xf * (p + Vector3(0, 2.55, 0))
		var r := 1.45
		for i in range(8):
			var a0 := TAU * i / 8.0
			var a1 := TAU * (i + 1) / 8.0
			var p0 := g.xf * (p + Vector3(cos(a0) * r, 2.1, sin(a0) * r))
			var p1 := g.xf * (p + Vector3(cos(a1) * r, 2.1, sin(a1) * r))
			mb.add_tri(top, p1, p0, umbrella, M.MAT_FABRIC)
			mb.add_tri(top, p0, p1, umbrella.darkened(0.2), M.MAT_FABRIC)


# ============================================================================================
# Moderner Wohnturm
# ============================================================================================

static func tower(g: BuildingGen, b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var floors: int = b["floors"]
	var hx := w * 0.5
	var hz := d * 0.5
	var fh := 3.1
	var gh := 4.2
	var top := gh + (floors - 1) * fh
	var white := Color(0.97, 0.97, 0.96)
	var accent: Color = _pick(g, [Color(0.55, 0.82, 0.88), Color(0.95, 0.88, 0.75), Color(0.97, 0.97, 0.96), Color(0.85, 0.9, 0.97)])
	var trim := Color(0.92, 0.93, 0.95)
	g.box(Vector3(-hx, -0.6, -hz), Vector3(hx, 0.15, hz), Color(0.78, 0.76, 0.72), M.MAT_CONCRETE, true)
	g.box(Vector3(-hx + 0.3, 0.15, -hz + 0.3), Vector3(hx - 0.3, top, hz - 0.3), accent, M.MAT_PLASTER, true)
	# Fensterbänder rundum (je Etage ein durchgehendes Band)
	var faces := [
		[Transform3D(Basis(), Vector3(-hx + 0.3, 0.0, hz - 0.3)), w - 0.6],
		[Transform3D(Basis(Vector3.UP, PI), Vector3(hx - 0.3, 0.0, -hz + 0.3)), w - 0.6],
		[Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-hx + 0.3, 0.0, -hz + 0.3)), d - 0.6],
		[Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(hx - 0.3, 0.0, hz - 0.3)), d - 0.6],
	]
	for f in range(1, floors):
		var y0 := gh + (f - 1) * fh + 0.45
		for fc in faces:
			var frame: Transform3D = fc[0]
			var length: float = fc[1]
			var n := maxi(2, int(length / 2.4))
			for k in range(n):
				var x0 := length * k / n + 0.12
				var x1 := length * (k + 1) / n - 0.12
				g.facade_window(frame, x0, x1, y0, y0 + 2.1, 0.0, trim)
		# Balkonplatten vorne und hinten (weiß), Glasgeländer
		var by := gh + (f - 1) * fh
		for s: float in [1.0, -1.0]:
			var z_in := s * (hz - 0.3)
			var z_out := s * (hz + 1.4)
			g.box(Vector3(-hx - 0.2, by - 0.1, minf(z_in, z_out)), Vector3(hx + 0.2, by + 0.12, maxf(z_in, z_out)), white, M.MAT_PLAIN, f == 1)
			var ga := g.xf * Vector3(-hx - 0.15, by + 0.12, z_out)
			var gb := g.xf * Vector3(hx + 0.15, by + 0.12, z_out)
			var gc := g.xf * Vector3(hx + 0.15, by + 1.12, z_out)
			var gd := g.xf * Vector3(-hx - 0.15, by + 1.12, z_out)
			g.glass.add_quad(ga, gd, gc, gb, Color(1, 1, 1), 0, 0.0)
			g.glass.add_quad(ga, gb, gc, gd, Color(1, 1, 1), 0, 0.0)
			g._frame_box(Transform3D(), Vector3(-hx - 0.2, by + 1.1, z_out - 0.04 * s), Vector3(hx + 0.2, by + 1.16, z_out + 0.04 * s), white)
	# Lobby
	var front := Transform3D(Basis(), Vector3(-hx + 0.3, 0.0, hz - 0.3))
	g.facade_window(front, 1.0, w - 1.6, 0.4, 3.7, 0.0, trim)
	g.box(Vector3(-3.0, gh - 0.35, hz - 0.3), Vector3(3.0, gh - 0.1, hz + 3.0), white, M.MAT_PLAIN)
	for sx: float in [-2.8, 2.8]:
		g.box(Vector3(sx - 0.1, 0.15, hz + 2.7), Vector3(sx + 0.1, gh - 0.35, hz + 2.9), Color(0.75, 0.77, 0.8), M.MAT_METAL, true)
	g.label(String(_pick(g, TOWERS)), Vector3(0, gh - 0.2, hz + 3.02), 0.0, 1.2, Color(0.2, 0.35, 0.5), false)
	# Dach: Brüstung, Technik, Pool mit Liegen
	g.box(Vector3(-hx + 0.2, top, -hz + 0.2), Vector3(hx - 0.2, top + 0.25, hz - 0.2), white, M.MAT_CONCRETE, true)
	for s: float in [1.0, -1.0]:
		g.box(Vector3(-hx + 0.2, top + 0.25, s * (hz - 0.35) - 0.15), Vector3(hx - 0.2, top + 1.1, s * (hz - 0.35) + 0.15), white, M.MAT_PLAIN)
	g.box(Vector3(-hx + 1.0, top + 0.25, -hz + 1.2), Vector3(-hx + 5.0, top + 2.8, -hz + 4.6), Color(0.8, 0.8, 0.82), M.MAT_METAL)
	var pool_x0 := -hx + 6.5
	var pool_x1 := hx - 2.0
	if pool_x1 - pool_x0 > 4.0:
		g.box(Vector3(pool_x0 - 0.4, top + 0.25, -2.2), Vector3(pool_x1 + 0.4, top + 0.55, 2.2), Color(0.95, 0.93, 0.88), M.MAT_TILES)
		g.box(Vector3(pool_x0, top + 0.55, -1.8), Vector3(pool_x1, top + 0.57, 1.8), Color(0.25, 0.75, 0.95), M.MAT_WATER)


# ============================================================================================
# Palmenpromenade (Fußgängerzone)
# ============================================================================================

static func promenade(g: BuildingGen, b: Dictionary) -> void:
	var w: float = b["w"]
	var d: float = b["d"]
	var hx := w * 0.5
	var hz := d * 0.5
	var cream := Color(0.95, 0.92, 0.86)
	var pink := Color(0.97, 0.66, 0.72)
	# Pflaster mit Zebra-Wellenmuster (begehbar)
	g.box(Vector3(-hx, -0.5, -hz), Vector3(hx, 0.06, hz), cream, M.MAT_STRIPES, true)
	# Mittelstreifen: Rasenbeete mit rosa Sitzkanten, Palmen
	var bed_w := 4.6
	var x := -hx + 6.0
	var k := 0
	while x < hx - 10.0:
		var bl := minf(16.0, hx - 4.0 - x)
		var x0 := x
		var x1 := x + bl
		# Sitzkante (rosa Beton) rundum, Rasen innen
		g.box(Vector3(x0, 0.06, -bed_w * 0.5), Vector3(x1, 0.5, -bed_w * 0.5 + 0.45), pink, M.MAT_CONCRETE, true)
		g.box(Vector3(x0, 0.06, bed_w * 0.5 - 0.45), Vector3(x1, 0.5, bed_w * 0.5), pink, M.MAT_CONCRETE, true)
		g.box(Vector3(x0, 0.06, -bed_w * 0.5), Vector3(x0 + 0.45, 0.5, bed_w * 0.5), pink, M.MAT_CONCRETE, true)
		g.box(Vector3(x1 - 0.45, 0.06, -bed_w * 0.5), Vector3(x1, 0.5, bed_w * 0.5), pink, M.MAT_CONCRETE, true)
		g.box(Vector3(x0 + 0.45, 0.06, -bed_w * 0.5 + 0.45), Vector3(x1 - 0.45, 0.32, bed_w * 0.5 - 0.45), Color(0.34, 0.62, 0.26), M.MAT_GRASS)
		# Palmen im Beet
		var n_palms := 2 if bl > 10.0 else 1
		for p in range(n_palms):
			var px := x0 + bl * (p + 0.5) / n_palms
			g.prop("palm_%d" % (2 if k % 2 == 0 else 0), Transform3D(Basis(Vector3.UP, g.rng.randf() * TAU).scaled(Vector3.ONE * g.rng.randf_range(0.9, 1.05)),
					Vector3(px, 0.32, g.rng.randf_range(-0.6, 0.6))))
		# Büsche an den Enden
		g.prop("bush", Transform3D(Basis().scaled(Vector3.ONE * 0.7), Vector3(x0 + 1.2, 0.32, 0.0)))
		g.prop("bush", Transform3D(Basis().scaled(Vector3.ONE * 0.7), Vector3(x1 - 1.2, 0.32, 0.0)))
		x += bl + 7.0
		k += 1
	# Laternen (türkis wie auf der Lincoln Road) zwischen den Beeten
	var lx := -hx + 3.0
	while lx < hx - 2.0:
		g.geo.lamps.append(g.xf * Transform3D(Basis(), Vector3(lx, 0.06, -bed_w * 0.5 - 0.8)))
		g.geo.lamps.append(g.xf * Transform3D(Basis(Vector3.UP, PI), Vector3(lx + 11.5, 0.06, bed_w * 0.5 + 0.8)))
		lx += 23.0
	# Cafés vor den Läden: Tische mit orangen Schirmen
	var orange := Color(0.98, 0.45, 0.12)
	for s: float in [-1.0, 1.0]:
		var tz := s * (hz - 4.2)
		var tx := -hx + 9.0
		while tx < hx - 6.0:
			if g.rng.randf() < 0.55:
				cafe_table(g, Vector3(tx, 0.06, tz), orange if g.rng.randf() < 0.75 else Color(0.98, 0.85, 0.3), true)
				cafe_table(g, Vector3(tx + 3.2, 0.06, tz), orange, g.rng.randf() < 0.5)
			tx += 13.0
	# Zebrastreifen an beiden Enden über die Querstraßen
	for ex: float in [-hx - 3.0, hx + 3.0]:
		var sy := 0.02
		for i in range(7):
			var zz := -4.5 + i * 1.5
			g.box(Vector3(ex - 5.5, sy - 0.35, zz - 0.35), Vector3(ex + 5.5, sy - 0.33, zz + 0.35), Color(0.97, 0.97, 0.95), M.MAT_PLAIN, false, g.detail)
	g.label("Palmenpromenade", Vector3(-hx + 0.6, 4.2, 0.0), -PI * 0.5, 1.6, Color(1.0, 0.95, 0.75), true)
	g.label("Palmenpromenade", Vector3(hx - 0.6, 4.2, 0.0), PI * 0.5, 1.6, Color(1.0, 0.95, 0.75), true)
	for ex: float in [-hx + 0.6, hx - 0.6]:
		for s: float in [-1.0, 1.0]:
			g.box(Vector3(ex - 0.15, 0.06, s * 5.5 - 0.15), Vector3(ex + 0.15, 4.6, s * 5.5 + 0.15), Color(0.18, 0.62, 0.66), M.MAT_METAL, true)
		g.box(Vector3(ex - 0.12, 4.6, -5.7), Vector3(ex + 0.12, 4.85, 5.7), Color(0.18, 0.62, 0.66), M.MAT_METAL)


# ============================================================================================
# Yachthafen
# ============================================================================================

static func harbor(g: BuildingGen, b: Dictionary) -> void:
	var plan := g.geo.plan
	var w: float = b["w"]
	var d: float = b["d"]
	var hx := w * 0.5
	var hz := d * 0.5
	var apron_y := 0.02
	var conc := Color(0.78, 0.77, 0.74)
	var asphalt := Color(0.38, 0.39, 0.42)
	var white := Color(0.97, 0.97, 0.95)
	var wood := Color(0.66, 0.5, 0.34)
	var y_world: float = b["y"]
	var sea_local := CityLayout.SEA_LEVEL - y_world      # Meeresspiegel in lokaler Höhe
	# Kaifläche
	g.box(Vector3(-hx, -0.8, -hz), Vector3(hx, apron_y, hz - 3.0), asphalt, M.MAT_PARKING, true)
	g.box(Vector3(-hx, -0.8, hz - 3.0), Vector3(hx, apron_y + 0.02, hz), conc, M.MAT_PAVING, true)
	# Kaimauer (bis unter den Meeresboden) mit dunklem Nassstreifen, Fendern und Pollern
	g.box(Vector3(-hx, sea_local - 6.5, hz - 0.6), Vector3(hx, apron_y, hz + 1.0), conc.darkened(0.08), M.MAT_CONCRETE, true)
	g.box(Vector3(-hx, sea_local - 0.6, hz + 1.0), Vector3(hx, sea_local + 0.35, hz + 1.03), Color(0.3, 0.33, 0.3), M.MAT_CONCRETE)
	g.box(Vector3(-hx, apron_y, hz + 0.7), Vector3(hx, apron_y + 0.18, hz + 1.05), Color(0.92, 0.75, 0.2), M.MAT_PLAIN)
	var bx := -hx + 3.0
	while bx < hx - 2.0:
		g.cyl(Vector3(bx, apron_y, hz + 0.3), 0.16, 0.13, 0.42, 10, Color(0.2, 0.22, 0.26), M.MAT_METAL)
		g.cyl(Vector3(bx, apron_y + 0.42, hz + 0.3), 0.22, 0.22, 0.08, 10, Color(0.2, 0.22, 0.26), M.MAT_METAL)
		g.cyl(Vector3(bx + 2.0, sea_local - 0.2, hz + 1.2), 0.2, 0.2, 1.2, 10, Color(0.12, 0.12, 0.14), M.MAT_PLAIN)
		bx += 8.0
	# Parkbucht-Linien vorne an der Nordseite
	var px := -hx + 6.6
	while px < hx - 4.0:
		g.box(Vector3(px - 0.06, apron_y, -hz + 2.6), Vector3(px + 0.06, apron_y + 0.02, -hz + 7.8), white, M.MAT_PLAIN, false, g.detail)
		px += 2.8
	# Stege (Holz auf Pfählen)
	for pier in plan.piers:
		var pxw: float = pier["x"]
		var z0: float = pier["z0"]
		var z1: float = pier["z1"]
		var pw: float = pier["w"]
		var py: float = float(pier["y"]) - y_world
		var lx := pxw - (b["pos"] as Vector3).x
		var lz0 := z0 - (b["pos"] as Vector3).z
		var lz1 := z1 - (b["pos"] as Vector3).z
		g.box(Vector3(lx - pw * 0.5, py - 0.3, lz0), Vector3(lx + pw * 0.5, py, lz1), wood, M.MAT_WOOD_FLOOR, true)
		var z := lz0 + 2.0
		while z < lz1:
			for sx: float in [-1.0, 1.0]:
				var pile := Vector3(lx + sx * (pw * 0.5 + 0.12), sea_local - 6.0, z)
				g.cyl(pile, 0.16, 0.16, py - (sea_local - 6.0) + 0.5, 8, Color(0.42, 0.32, 0.24), M.MAT_PLAIN)
				g.geo.add_collision_box(g.bpos, g.xf * Transform3D(Basis(), pile + Vector3(0, (py - (sea_local - 6.0) + 0.5) * 0.5, 0)), Vector3(0.32, py - (sea_local - 6.0) + 0.5, 0.32))
			z += 6.0
		# Kleine Pollerleuchten
		var lz := lz0 + 6.0
		while lz < lz1:
			g.box(Vector3(lx - pw * 0.5 + 0.05, py, lz - 0.1), Vector3(lx - pw * 0.5 + 0.25, py + 0.5, lz + 0.1), Color(0.25, 0.27, 0.3), M.MAT_METAL)
			g.box(Vector3(lx - pw * 0.5 + 0.04, py + 0.4, lz - 0.11), Vector3(lx - pw * 0.5 + 0.26, py + 0.52, lz + 0.11), Color(1.0, 0.9, 0.7), M.MAT_LAMP)
			lz += 12.0
	# Jetski-Schwimmsteg mit Rampe vom Kai
	var dock: Dictionary = plan.jetski_dock
	if not dock.is_empty():
		var r: Rect2 = dock["rect"]
		var dy: float = float(dock["y"]) - y_world
		var c := Vector3(r.get_center().x, 0, r.get_center().y) - Vector3((b["pos"] as Vector3).x, 0, (b["pos"] as Vector3).z)
		g.box(Vector3(c.x - r.size.x * 0.5, dy - 0.35, c.z - r.size.y * 0.5), Vector3(c.x + r.size.x * 0.5, dy, c.z + r.size.y * 0.5), Color(0.82, 0.82, 0.8), M.MAT_PAVING, true)
		g.box(Vector3(c.x - r.size.x * 0.5, dy - 0.6, c.z - r.size.y * 0.5 + 0.1), Vector3(c.x + r.size.x * 0.5, dy - 0.35, c.z + r.size.y * 0.5 - 0.1), Color(0.2, 0.45, 0.75), M.MAT_PLAIN)
		# Rampe: oben auf dem Kai (Westen), unten am Steg
		var top_p := Vector3(c.x - r.size.x * 0.5 - 7.5, apron_y, hz + 1.9)
		var bot_p := Vector3(c.x - r.size.x * 0.5 + 0.2, dy, hz + 1.9)
		var dv := bot_p - top_p
		var length := dv.length()
		var pitch := atan2(-dv.y, dv.x)
		var rb := Basis(Vector3.BACK, -pitch)
		var center := (top_p + bot_p) * 0.5 + rb.y * -0.08
		g.box_xf(Transform3D(rb, center), Vector3(length + 0.4, 0.16, 1.6), Color(0.75, 0.75, 0.72), M.MAT_PAVING, true)
		for s: float in [-0.82, 0.82]:
			g.box_xf(Transform3D(rb, center + Vector3(0, 0.55, s)), Vector3(length, 0.05, 0.05), Color(0.8, 0.82, 0.86), M.MAT_METAL)
		g.label("Jetski", Vector3(c.x, apron_y + 2.6, hz + 0.2), 0.0, 1.1, Color(0.3, 0.75, 1.0), true)
		g.cyl(Vector3(c.x - 1.0, apron_y, hz - 0.3), 0.06, 0.06, 2.3, 6, white, M.MAT_METAL)
		g.cyl(Vector3(c.x + 1.0, apron_y, hz - 0.3), 0.06, 0.06, 2.3, 6, white, M.MAT_METAL)
	# Hafenmeisterei (kleines weißes Haus mit blauem Band)
	var ho := Vector3(-192.0, 0, 413.0) - Vector3((b["pos"] as Vector3).x, 0, (b["pos"] as Vector3).z)
	g.box(Vector3(ho.x - 5.0, apron_y, ho.z - 3.5), Vector3(ho.x + 5.0, apron_y + 3.4, ho.z + 3.5), white, M.MAT_PLASTER, true)
	g.box(Vector3(ho.x - 5.05, apron_y + 2.6, ho.z - 3.55), Vector3(ho.x + 5.05, apron_y + 2.9, ho.z + 3.55), Color(0.2, 0.45, 0.8), M.MAT_PLAIN)
	g.box(Vector3(ho.x - 5.4, apron_y + 3.4, ho.z - 3.9), Vector3(ho.x + 5.4, apron_y + 3.65, ho.z + 3.9), Color(0.92, 0.92, 0.9), M.MAT_PLAIN)
	var hfront := Transform3D(Basis(), Vector3(ho.x - 5.0, 0.0, ho.z + 3.5))
	g.facade_window(hfront, 1.0, 4.0, apron_y + 1.0, apron_y + 2.3, 0.0, white)
	g.facade_window(hfront, 6.0, 9.0, apron_y + 1.0, apron_y + 2.3, 0.0, white)
	g.box(Vector3(ho.x - 0.6, apron_y, ho.z + 3.5), Vector3(ho.x + 0.6, apron_y + 2.2, ho.z + 3.56), Color(0.2, 0.45, 0.8), M.MAT_PLAIN)
	g.label("Hafenmeister", Vector3(ho.x, apron_y + 3.05, ho.z + 3.62), 0.0, 1.0, Color(1, 1, 1), true)
	g.cyl(Vector3(ho.x + 3.8, apron_y + 3.65, ho.z), 0.05, 0.05, 4.5, 6, white, M.MAT_METAL)
	g.box(Vector3(ho.x + 3.85, apron_y + 7.4, ho.z - 0.02), Vector3(ho.x + 5.2, apron_y + 8.1, ho.z + 0.02), Color(0.2, 0.45, 0.8), M.MAT_FABRIC)
	# Einfahrt-Bogen vom Boulevard
	var gx := -225.0 - (b["pos"] as Vector3).x
	for sx: float in [-6.0, 6.0]:
		g.box(Vector3(gx + sx - 0.3, apron_y, -hz + 0.6), Vector3(gx + sx + 0.3, apron_y + 5.2, -hz + 1.2), white, M.MAT_PLASTER, true)
	g.box(Vector3(gx - 6.6, apron_y + 4.6, -hz + 0.5), Vector3(gx + 6.6, apron_y + 5.6, -hz + 1.3), Color(0.2, 0.45, 0.8), M.MAT_PLAIN)
	g.label("Yachthafen Sonnenstrand", Vector3(gx, apron_y + 5.1, -hz + 1.33), 0.0, 1.1, Color(1, 1, 1), true)
	g.label("Yachthafen Sonnenstrand", Vector3(gx, apron_y + 5.1, -hz + 0.47), PI, 1.1, Color(1, 1, 1), true)
	# Kisten, Netze, Bojen beim Hafenmeister
	for i in range(4):
		g.box(Vector3(ho.x + 6.0 + i * 1.2, apron_y, ho.z - 2.0), Vector3(ho.x + 7.0 + i * 1.2, apron_y + 0.9 + (i % 2) * 0.3, ho.z - 1.0), Color(0.62, 0.45, 0.28), M.MAT_WOOD_FLOOR, true)
	# Laternen entlang des Kais
	var lx2 := -hx + 10.0
	while lx2 < hx - 5.0:
		g.geo.lamps.append(g.xf * Transform3D(Basis(Vector3.UP, PI), Vector3(lx2, apron_y, hz - 2.0)))
		lx2 += 24.0
	# Molen aus Felsbrocken: Ostseite (zum Strand) und Westseite
	_breakwater(g, Vector3(CityLayout.HARBOR_X1 + 1.5, 0, CityLayout.QUAY_Z - 8.0), Vector3(CityLayout.HARBOR_X1 + 4.0, 0, CityLayout.QUAY_Z + 58.0), sea_local, y_world)
	_breakwater(g, Vector3(-296.0, 0, CityLayout.QUAY_Z + 1.0), Vector3(-292.0, 0, CityLayout.QUAY_Z + 80.0), sea_local, y_world)
	_harbor_apron(g, b, apron_y)


## Kaifläche beleben: Palmeninsel zwischen den Parkreihen, Bootslager (Boote auf Anhängern),
## Bootskran, Fischimbiss mit Terrasse, Palmenkübel und Bänke an der Kaikante.
static func _harbor_apron(g: BuildingGen, b: Dictionary, apron_y: float) -> void:
	var o := Vector3((b["pos"] as Vector3).x, 0.0, (b["pos"] as Vector3).z)
	var white := Color(0.97, 0.97, 0.95)
	var curb := Color(0.88, 0.87, 0.84)
	# Palmeninsel (Hochbeet) südlich der Parkreihe: West- und Ostteil, dazwischen die Zufahrt
	for seg: Vector2 in [Vector2(-292.0, -234.0), Vector2(-178.0, -158.0)]:
		var x0 := seg.x - o.x
		var x1 := seg.y - o.x
		var z0 := 412.2 - o.z
		var z1 := 414.4 - o.z
		g.box(Vector3(x0, apron_y, z0), Vector3(x1, apron_y + 0.4, z1), curb, M.MAT_CONCRETE, true)
		g.box(Vector3(x0 + 0.25, apron_y + 0.4, z0 + 0.25), Vector3(x1 - 0.25, apron_y + 0.46, z1 - 0.25), Color(0.34, 0.62, 0.26), M.MAT_GRASS)
		var n := maxi(1, int((x1 - x0) / 8.5))
		for i in range(n):
			var px := x0 + (x1 - x0) * (i + 0.5) / n
			g.prop("palm_%d" % (i % 2), Transform3D(Basis(Vector3.UP, g.rng.randf() * TAU).scaled(Vector3.ONE * g.rng.randf_range(0.85, 1.0)),
					Vector3(px, apron_y + 0.46, (z0 + z1) * 0.5)))
		g.prop("bush", Transform3D(Basis().scaled(Vector3.ONE * 0.6), Vector3(x0 + 1.0, apron_y + 0.46, (z0 + z1) * 0.5)))
		g.prop("bush", Transform3D(Basis().scaled(Vector3.ONE * 0.6), Vector3(x1 - 1.0, apron_y + 0.46, (z0 + z1) * 0.5)))
	# Bootslager: zwei Reihen Motorboote auf Anhängern (Westteil)
	var hulls := [Color(0.97, 0.97, 0.95), Color(0.2, 0.42, 0.78), Color(0.95, 0.95, 0.92), Color(0.85, 0.25, 0.22), Color(0.98, 0.98, 0.96), Color(0.15, 0.55, 0.6)]
	var k := 0
	for row_z: float in [425.0, 437.5]:
		for i in range(8):
			var x := -287.0 + i * 6.0
			if g.rng.randf() < 0.15:
				continue
			_trailer_boat(g, Vector3(x - o.x, apron_y, row_z - o.z), PI if (i + int(row_z)) % 3 == 0 else 0.0, hulls[k % hulls.size()], g.rng.randf_range(5.2, 6.6))
			k += 1
	# Bootskran (Portalkran) über einer Slipbahn neben dem Bootslager
	var cx := -239.5 - o.x
	var cz := 446.0 - o.z
	var crane := Color(0.2, 0.42, 0.85)
	for sx: float in [-3.2, 3.2]:
		for sz: float in [-2.6, 2.6]:
			g.box(Vector3(cx + sx - 0.25, apron_y, cz + sz - 0.25), Vector3(cx + sx + 0.25, apron_y + 7.2, cz + sz + 0.25), crane, M.MAT_METAL, true)
			g.cyl(Vector3(cx + sx, apron_y, cz + sz), 0.42, 0.42, 0.5, 10, Color(0.15, 0.15, 0.17), M.MAT_PLAIN)
		g.box(Vector3(cx + sx - 0.3, apron_y + 7.2, cz - 2.9), Vector3(cx + sx + 0.3, apron_y + 7.8, cz + 2.9), crane, M.MAT_METAL)
	for sz: float in [-2.6, 2.6]:
		g.box(Vector3(cx - 3.5, apron_y + 6.6, cz + sz - 0.2), Vector3(cx + 3.5, apron_y + 7.2, cz + sz + 0.2), crane, M.MAT_METAL)
	for sx: float in [-1.6, 1.6]:
		g.box(Vector3(cx + sx - 0.03, apron_y + 3.6, cz - 0.03), Vector3(cx + sx + 0.03, apron_y + 7.2, cz + 0.03), Color(0.2, 0.2, 0.22), M.MAT_METAL)
	g.box(Vector3(cx - 1.9, apron_y + 3.3, cz - 1.8), Vector3(cx + 1.9, apron_y + 3.6, cz + 1.8), Color(0.25, 0.25, 0.27), M.MAT_METAL)
	_trailer_boat(g, Vector3(cx, apron_y + 1.5, cz), PI * 0.5, Color(0.97, 0.97, 0.95), 6.0, false)
	g.label("Bootsservice", Vector3(cx, apron_y + 7.5, cz - 2.95), PI, 0.9, Color(1, 1, 1), true)
	# Fischimbiss "Fisch & Meer" mit Terrasse (Ostteil, nahe Jetski-Steg)
	var fx := -170.0 - o.x
	var fz := 430.0 - o.z
	var wood := Color(0.55, 0.38, 0.24)
	g.box(Vector3(fx - 4.5, apron_y, fz - 3.0), Vector3(fx + 4.5, apron_y + 3.0, fz + 3.0), Color(0.62, 0.44, 0.28), M.MAT_WOOD_FLOOR, true)
	g.box(Vector3(fx - 5.0, apron_y + 3.0, fz - 3.5), Vector3(fx + 5.0, apron_y + 3.3, fz + 3.5), Color(0.95, 0.95, 0.92), M.MAT_PLAIN)
	# Verkaufsfenster mit Markise zur Terrasse (Süden)
	g.box(Vector3(fx - 3.4, apron_y + 1.1, fz + 3.0), Vector3(fx + 3.4, apron_y + 2.4, fz + 3.05), Color(0.18, 0.2, 0.24), M.MAT_PLAIN)
	g.box(Vector3(fx - 3.6, apron_y + 1.0, fz + 3.0), Vector3(fx + 3.6, apron_y + 1.12, fz + 3.5), wood, M.MAT_WOOD_FLOOR)
	var aw_b := Basis(Vector3.RIGHT, 0.35)
	for j in range(7):
		var ax := fx - 3.6 + j * 1.2 + 0.6
		g.box_xf(Transform3D(aw_b, Vector3(ax, apron_y + 2.75, fz + 3.75)), Vector3(1.2, 0.06, 1.6), white if j % 2 == 0 else Color(0.2, 0.45, 0.85), M.MAT_FABRIC)
	g.label("Fisch & Meer", Vector3(fx, apron_y + 3.75, fz + 3.52), 0.0, 1.0, Color(0.2, 0.45, 0.85), true)
	g.label("Fisch & Meer", Vector3(fx, apron_y + 3.75, fz - 3.52), PI, 1.0, Color(0.2, 0.45, 0.85), true)
	g.light(Vector3(fx, apron_y + 2.6, fz + 4.2), 1.2, 9.0, "shop")
	for t in range(6):
		var tx := fx - 5.0 + (t % 3) * 5.0
		var tz := fz + 7.5 + int(t / 3) * 4.6
		cafe_table(g, Vector3(tx, apron_y, tz), Color(0.2, 0.45, 0.85) if t % 2 == 0 else white, true)
	# Platzmitte: runde Palmenbeete mit Sitzkante
	for px: float in [-229.0, -215.0, -201.0]:
		for pz: float in [425.0, 438.0]:
			var c := Vector3(px - o.x, apron_y, pz - o.z)
			g.cyl(c, 1.5, 1.5, 0.45, 16, curb, M.MAT_CONCRETE)
			g.cyl(c + Vector3(0, 0.45, 0), 1.25, 1.25, 0.05, 16, Color(0.34, 0.62, 0.26), M.MAT_GRASS)
			g.geo.add_collision_box(g.bpos, g.xf * Transform3D(Basis(), c + Vector3(0, 0.23, 0)), Vector3(2.6, 0.46, 2.6))
			g.prop("palm_%d" % (2 if int(px) % 2 == 0 else 0), Transform3D(Basis(Vector3.UP, g.rng.randf() * TAU).scaled(Vector3.ONE * g.rng.randf_range(0.8, 0.95)), c + Vector3(0, 0.5, 0)))
	# Kaikante: Palmenkübel und Bänke zwischen den Laternen (Stegköpfe frei lassen)
	for x: float in [-270.0, -258.0, -233.0, -226.0, -202.0, -194.0]:
		var lx := x - o.x
		var lz := 450.5 - o.z
		if absf(x + 270.0) < 1.0 or absf(x + 233.0) < 1.0 or absf(x + 202.0) < 1.0:
			g.box(Vector3(lx - 0.8, apron_y, lz - 0.8), Vector3(lx + 0.8, apron_y + 0.75, lz + 0.8), Color(0.93, 0.9, 0.84), M.MAT_PLASTER, true)
			g.box(Vector3(lx - 0.65, apron_y + 0.75, lz - 0.65), Vector3(lx + 0.65, apron_y + 0.8, lz + 0.65), Color(0.4, 0.3, 0.22), M.MAT_PLAIN)
			g.prop("palm_1", Transform3D(Basis(Vector3.UP, g.rng.randf() * TAU).scaled(Vector3.ONE * 0.8), Vector3(lx, apron_y + 0.8, lz)))
		else:
			g.prop("bench", Transform3D(Basis(), Vector3(lx, apron_y, lz + 0.4)))


## Motorboot auf einem Anhänger (Rumpf mit Bug, Streifen, Scheibe, Persenning).
static func _trailer_boat(g: BuildingGen, p: Vector3, yaw: float, hull: Color, length: float, with_trailer := true) -> void:
	var bs := Basis(Vector3.UP, yaw)
	var half := length * 0.5
	var y := p.y
	if with_trailer:
		var frame := Color(0.3, 0.32, 0.36)
		for sx: float in [-0.75, 0.75]:
			g.box_xf(Transform3D(bs, p + bs * Vector3(sx, 0.55, 0.3)), Vector3(0.12, 0.12, length - 0.6), frame, M.MAT_METAL, false)
			g.box_xf(Transform3D(bs * Basis(Vector3.FORWARD, PI * 0.5), p + bs * Vector3(sx * 1.25, 0.33, 0.9)), Vector3(0.62, 0.22, 0.62), Color(0.1, 0.1, 0.11), M.MAT_PLAIN)
		g.box_xf(Transform3D(bs, p + bs * Vector3(0, 0.55, -half - 0.3)), Vector3(0.12, 0.12, 1.4), frame, M.MAT_METAL)
		g.box_xf(Transform3D(bs, p + bs * Vector3(0, 0.3, -half - 0.95)), Vector3(0.1, 0.5, 0.1), frame, M.MAT_METAL)
		y += 0.62
	var base := Vector3(p.x, y, p.z)
	# Rumpf: unten schmal, oben breit; Bug als zwei schräge Platten
	g.box_xf(Transform3D(bs, base + bs * Vector3(0, 0.25, 0.35)), Vector3(1.3, 0.5, length - 1.3), hull.darkened(0.1), M.MAT_GLOSSY, with_trailer)
	g.box_xf(Transform3D(bs, base + bs * Vector3(0, 0.75, 0.25)), Vector3(2.1, 0.5, length - 1.5), hull, M.MAT_GLOSSY, with_trailer)
	for sx: float in [-1.0, 1.0]:
		var bow := Basis(Vector3.UP, yaw + sx * 0.5)
		g.box_xf(Transform3D(bow, base + bs * Vector3(sx * 0.48, 0.62, -half + 0.85)), Vector3(0.12, 0.76, 1.9), hull, M.MAT_GLOSSY)
	g.box_xf(Transform3D(bs, base + bs * Vector3(0, 0.98, 0.25)), Vector3(2.14, 0.08, length - 1.45), Color(0.2, 0.42, 0.8) if hull.b < 0.6 or hull.r > 0.9 else Color(0.95, 0.95, 0.92), M.MAT_PLAIN)
	# Deck mit Persenning und Windschutzscheibe
	g.box_xf(Transform3D(bs, base + bs * Vector3(0, 1.04, 0.6)), Vector3(1.8, 0.1, length * 0.55), Color(0.24, 0.3, 0.38), M.MAT_FABRIC)
	g.box_xf(Transform3D(bs * Basis(Vector3.RIGHT, -0.5), base + bs * Vector3(0, 1.3, -0.4)), Vector3(1.6, 0.5, 0.05), Color(0.55, 0.7, 0.8), M.MAT_GLOSSY)
	# Außenborder
	g.box_xf(Transform3D(bs, base + bs * Vector3(0, 0.75, half + 0.05)), Vector3(0.45, 1.1, 0.5), Color(0.15, 0.15, 0.17), M.MAT_GLOSSY)


static func _breakwater(g: BuildingGen, a_world: Vector3, b_world: Vector3, sea_local: float, y_world: float) -> void:
	var o := Vector3(g.bpos.x, 0, g.bpos.z)
	var a := a_world - o
	var b := b_world - o
	var length := Vector2(b.x - a.x, b.z - a.z).length()
	var n := int(length / 2.6)
	var grey := Color(0.56, 0.55, 0.53)
	for i in range(n + 1):
		var t := float(i) / maxf(n, 1)
		var p := a.lerp(b, t)
		var top := sea_local + 1.6 - t * 0.6
		for k in range(2):
			var off := Vector3(g.rng.randf_range(-1.6, 1.6), 0.0, g.rng.randf_range(-1.0, 1.0))
			var r := g.rng.randf_range(1.2, 1.9)
			g.blob(p + off + Vector3(0, top - r * 0.5 - k * 0.8, 0), r, Vector3(1.0, 0.75, 1.0), 300 + (i * 3 + k) % 17, grey.darkened(g.rng.randf() * 0.2), M.MAT_CONCRETE)
		g.geo.add_collision_box(g.bpos, g.xf * Transform3D(Basis(), p + Vector3(0, (top + sea_local - 6.0) * 0.5, 0)), Vector3(4.0, top - (sea_local - 6.0), 3.0))
