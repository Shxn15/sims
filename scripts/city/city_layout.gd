class_name CityLayout
extends RefCounted
## Der Stadtplan von "Sonnental": Straßennetz, Geländeform und Sonderbauten.
##
## Übersicht (x = Osten, z = Süden):
##  - Mitte: Parkour-Park (Test-Parcours aus v0.1) umgeben vom "Parkring"
##  - Westen: Innenstadt mit Läden, Parkhaus und Supermarkt
##  - Osten: Wohngebiet mit geschwungenen Straßen und Wendehammer
##  - Norden: der Sonnenberg mit Serpentinen ("Bergstraße") und Aussichtspunkt
##  - außen: die "Ringstraße" mit langen Kurven
##  - Parkring/Ecke Südstraße: Fastfood-Restaurant "Sonnen-Burger"
##  - Süden (neu in v0.3): Strandviertel "Sonnenstrand" im Miami-Stil mit Flamingoallee,
##    Ozean-Boulevard, Palmenpromenade (Fußgängerzone), Strand, Yachthafen und dem Meer

const HALF := 300.0                 ## halbe Kantenlänge (Ost-West) des bebaubaren Geländes
const WORLD_LIMIT := 292.0          ## unsichtbare Weltgrenze an Land

## Rechteckiges Gelände-Raster (Detailgelände mit Kollision)
const X_MIN := -300.0
const X_MAX := 300.0
const Z_MIN := -300.0
const Z_MAX := 600.0

## Küste
const SEA_LEVEL := 0.0
const AVENUE_Z := 282.0             ## Flamingoallee
const BOULEVARD_Z := 392.0          ## Ozean-Boulevard (Strandstraße)
const PROMENADE_Z0 := 399.5         ## Strandpromenade (breiter Gehweg zwischen Boulevard und Sand)
const PROMENADE_Z1 := 406.0
const BEACH_X0 := -142.0            ## Sandstrand von hier nach Osten
const BEACH_X1 := 288.0
const SHORE_Z := 470.0              ## Wasserlinie am Strand
const QUAY_Z := 458.0               ## Kaimauer des Yachthafens
const HARBOR_X1 := -150.0           ## Hafen westlich davon
## Fahrbares Meer (Boote): x-Bereich und südliche Grenze
const SEA_X_LIMIT := 560.0
const SEA_Z_LIMIT := 1500.0

## Palmenpromenade (Fußgängerzone wie die Lincoln Road): Gehweg-Streifen zwischen Strandallee und Delfinweg
const MALL_X0 := 7.5
const MALL_X1 := 122.5
const MALL_Z0 := 322.0
const MALL_Z1 := 352.0

# Straßentypen: [halbe Breite, Gehwegbreite, Stil]
const MAIN := [4.5, 3.0, 1]
const RING := [4.25, 2.5, 1]
const RES := [3.5, 2.5, 2]
const HILL := [3.75, 2.0, 2]
const BLVD := [4.75, 3.5, 1]

## Hügel "Sonnenberg"
const HILL_CENTER := Vector2(0.0, -225.0)
const HILL_HEIGHT := 18.0
const HILL_SIGMA := Vector2(100.0, 60.0)


static func make_noise() -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.006
	n.fractal_octaves = 3
	return n


## Liegt der Punkt im Strandviertel (Palmen statt Laubbäume, Küsten-Stil)?
static func is_coastal(x: float, z: float) -> bool:
	return z > 172.0 and absf(x) < 320.0


## Natürliche Geländehöhe (ohne Straßen-/Grundstücksanpassung).
static func natural_height(x: float, z: float, noise: FastNoiseLite) -> float:
	var box := maxf(absf(x), absf(z))
	var dx := x - HILL_CENTER.x
	var dz := z - HILL_CENTER.y
	var hill := HILL_HEIGHT * exp(-(dx * dx) / (2.0 * HILL_SIGMA.x * HILL_SIGMA.x) - (dz * dz) / (2.0 * HILL_SIGMA.y * HILL_SIGMA.y))
	hill *= smoothstep(60.0, 120.0, box)
	# leichte Wellen außerhalb der Stadtmitte
	var wave := noise.get_noise_2d(x, z) * 2.2 * smoothstep(110.0, 200.0, box)
	# Berge am Horizont
	var r := Vector2(x, z).length()
	var mountains := smoothstep(310.0, 560.0, r) * (45.0 + noise.get_noise_2d(x * 0.5 + 300.0, z * 0.5) * 55.0)
	mountains += smoothstep(285.0, 330.0, box) * 6.0
	# Süden: flache Küstenstadt, Berge nur noch seitlich (sie rahmen die Bucht ein)
	var south := smoothstep(150.0, 240.0, z)
	if south <= 0.0:
		return hill + wave + mountains
	var side := smoothstep(330.0, 470.0, absf(x))
	var hills := mountains * lerpf(1.0, side, south)
	var town := 2.1 + noise.get_noise_2d(x * 1.7 + 50.0, z * 1.7) * 0.45
	var h := lerpf(hill + wave, town, south) + hills
	return coast_profile(x, z, h)


## Strand, Hafen und Meeresboden südlich des Ozean-Boulevards.
static func coast_profile(x: float, z: float, land: float) -> float:
	if z < 396.0:
		return land
	# Sandstrand: von der Promenade (1,9 m) sanft zum Wasser, darunter flacher Meeresboden
	var beach: float
	if z <= 410.0:
		beach = lerpf(land, 1.9, smoothstep(396.0, 410.0, z))
	elif z <= SHORE_Z:
		var t := (z - 410.0) / (SHORE_Z - 410.0)
		beach = lerpf(1.9, SEA_LEVEL, t * (0.55 + 0.45 * t))
	else:
		beach = seabed(z)
	# Hafen: ebene Kaifläche, dahinter sofort tiefes Wasser
	var harbor: float
	if z <= QUAY_Z:
		harbor = lerpf(land, 2.0, smoothstep(396.0, 404.0, z))
	else:
		harbor = minf(lerpf(-1.0, -5.5, smoothstep(QUAY_Z, QUAY_Z + 5.0, z)), seabed(z) - 3.0)
	var h := lerpf(harbor, beach, smoothstep(HARBOR_X1 - 8.0, HARBOR_X1 + 8.0, x))
	# Außerhalb der Stadt (Hügel) fällt das Land als Steilküste ins Meer
	var outside := smoothstep(296.0, 330.0, absf(x))
	if outside > 0.0:
		var cliff := land if z < 430.0 else lerpf(land, seabed(z), smoothstep(430.0, 478.0, z))
		h = lerpf(h, cliff, outside)
	return h


## Tiefe des Meeresbodens (negativ) südlich der Wasserlinie.
static func seabed(z: float) -> float:
	var d := z - SHORE_Z
	if d <= 0.0:
		return SEA_LEVEL
	if d < 70.0:
		return SEA_LEVEL - 1.4 * (d / 70.0)
	if d < 250.0:
		return SEA_LEVEL - 1.4 - 4.6 * ((d - 70.0) / 180.0)
	if d < 750.0:
		return SEA_LEVEL - 6.0 - 12.0 * ((d - 250.0) / 500.0)
	return SEA_LEVEL - 18.0 - minf((d - 750.0) * 0.012, 12.0)


static func build_network() -> RoadNetwork:
	var net := RoadNetwork.new()
	# --- Knoten ---------------------------------------------------------------------------
	# Parkring
	var pnw := net.add_node(-50, -50)
	var pn := net.add_node(0, -50)
	var pne := net.add_node(50, -50)
	var pe := net.add_node(50, 0)
	var pse := net.add_node(50, 50)
	var ps := net.add_node(0, 50)
	var psw := net.add_node(-50, 50)
	var pw := net.add_node(-50, 0)
	# Innenstadt
	var dn1 := net.add_node(-130, -50)
	var dm1 := net.add_node(-130, 0)
	var ds1 := net.add_node(-130, 50)
	var dn2 := net.add_node(-210, -50)
	var dm2 := net.add_node(-210, 0)
	var ds2 := net.add_node(-210, 50)
	# Norden / Sonnenberg
	var dnn := net.add_node(-130, -115)
	var ht := net.add_node(0, -228)
	var look := net.add_node(-48, -252)
	# Osten
	var en := net.add_node(175, -55)
	var em := net.add_node(175, 2)
	var es := net.add_node(175, 62)
	var cul := net.add_node(252, 4)
	# Süden
	var sm := net.add_node(0, 158)
	var sw := net.add_node(-130, 152)
	var rse := net.add_node(130, 158)
	# Strandviertel "Sonnenstrand": Flamingoallee (a*) und Ozean-Boulevard (b*)
	var a_w := net.add_node(-235, AVENUE_Z)
	var a1 := net.add_node(-130, AVENUE_Z)
	var a0 := net.add_node(0, AVENUE_Z)
	var a2 := net.add_node(130, AVENUE_Z)
	var a_e := net.add_node(245, AVENUE_Z)
	var b_w := net.add_node(-235, BOULEVARD_Z)
	var b1 := net.add_node(-130, BOULEVARD_Z)
	var b0 := net.add_node(0, BOULEVARD_Z)
	var b2 := net.add_node(130, BOULEVARD_Z)
	var b_e := net.add_node(245, BOULEVARD_Z)

	net.nodes[ht].name = "Sonnenberg"
	net.nodes[look].turnaround = 13.0
	net.nodes[cul].turnaround = 12.0
	for id: int in [dn1, dm1, ds1, dn2, dm2, ds2, pnw, pw, psw]:
		net.nodes[id].corner_radius = 5.0
	for id: int in [a1, a0, a2, b1, b0, b2]:
		net.nodes[id].corner_radius = 6.5
	for id: int in [a_w, a_e, b_w, b_e]:
		net.nodes[id].corner_radius = 9.0

	# --- Straßen ---------------------------------------------------------------------------
	# Parkring (Innenseite = Park)
	_e(net, pnw, pn, [], MAIN, "Parkring", "apt", "park")
	_e(net, pn, pne, [], MAIN, "Parkring", "apt", "park")
	_e(net, pne, pe, [], MAIN, "Parkring", "house", "park")
	_e(net, pe, pse, [], MAIN, "Parkring", "house", "park")
	_e(net, pse, ps, [], MAIN, "Parkring", "apt", "park")
	_e(net, ps, psw, [], MAIN, "Parkring", "apt", "park")
	_e(net, psw, pw, [], MAIN, "Parkring", "shop", "park")
	_e(net, pw, pnw, [], MAIN, "Parkring", "shop", "park")
	# Innenstadt Ost-West
	_e(net, pnw, dn1, [], MAIN, "Bahnhofstraße", "shop", "apt")
	_e(net, dn1, dn2, [], MAIN, "Bahnhofstraße", "shop", "apt")
	_e(net, pw, dm1, [], MAIN, "Marktstraße", "shop", "shop")
	_e(net, dm1, dm2, [], MAIN, "Marktstraße", "shop", "shop")
	_e(net, psw, ds1, [], MAIN, "Lindenallee", "apt", "shop")
	_e(net, ds1, ds2, [], MAIN, "Lindenallee", "", "shop")
	# Innenstadt Nord-Süd
	_e(net, dn1, dm1, [], MAIN, "Kirchgasse", "shop", "shop")
	_e(net, dm1, ds1, [], MAIN, "Kirchgasse", "shop", "shop")
	_e(net, dn2, dm2, [], MAIN, "Westallee", "shop", "house")
	_e(net, dm2, ds2, [], MAIN, "Westallee", "shop", "house")
	_e(net, dn1, dnn, [], MAIN, "Kirchgasse", "apt", "apt")
	_e(net, ds1, sw, [], MAIN, "Kirchgasse", "apt", "")
	# Ringstraße mit Bergstrecke
	_e(net, dn2, dnn, [Vector2(-218, -76), Vector2(-204, -101), Vector2(-170, -115)], RING, "Ringstraße", "", "apt")
	_e(net, dnn, ht, [Vector2(-140, -140), Vector2(-142, -170), Vector2(-112, -204), Vector2(-70, -224), Vector2(-30, -230)],
			RING, "Ringstraße", "villa", "villa")
	_e(net, ht, en, [Vector2(30, -229), Vector2(70, -221), Vector2(115, -195), Vector2(150, -160), Vector2(172, -120), Vector2(178, -85)],
			RING, "Ringstraße", "villa", "house")
	_e(net, en, em, [Vector2(181, -27)], RING, "Ringstraße", "house", "house")
	_e(net, em, es, [Vector2(171, 32)], RING, "Ringstraße", "house", "house")
	_e(net, es, rse, [Vector2(183, 100), Vector2(170, 136)], RING, "Ringstraße", "", "house")
	_e(net, rse, sm, [Vector2(60, 164)], RING, "Ringstraße", "", "house")
	_e(net, sm, sw, [Vector2(-65, 155)], RING, "Ringstraße", "", "apt")
	_e(net, sw, ds2, [Vector2(-180, 150), Vector2(-207, 129), Vector2(-215, 90)], RING, "Ringstraße", "", "")
	# Wohngebiet Ost
	_e(net, pne, en, [Vector2(95, -57), Vector2(135, -49)], RES, "Ahornstraße", "house", "house")
	_e(net, pe, em, [Vector2(85, 7), Vector2(115, -6), Vector2(145, 6)], RES, "Lindenweg", "house", "house")
	_e(net, pse, es, [Vector2(90, 57), Vector2(135, 69)], RES, "Birkenweg", "house", "house")
	_e(net, em, cul, [Vector2(205, -6), Vector2(232, 9)], RES, "Am Weiher", "house", "house")
	# Süden
	_e(net, ps, sm, [], MAIN, "Südstraße", "house", "apt")
	# Bergstraße (Serpentinen auf den Sonnenberg)
	_e(net, pn, ht, [
		Vector2(0, -80), Vector2(14, -101), Vector2(45, -115), Vector2(66, -123), Vector2(74, -135),
		Vector2(62, -146), Vector2(20, -152), Vector2(-30, -160), Vector2(-55, -167), Vector2(-64, -179),
		Vector2(-52, -189), Vector2(-22, -193), Vector2(-3, -203)], HILL, "Bergstraße", "villa", "villa")
	_e(net, ht, look, [Vector2(-22, -246)], HILL, "Aussichtsweg", "", "")
	# --- Strandviertel (am Ende, damit die übrige Stadt unverändert bleibt; Hauptstraßen zuerst) ---
	# Flamingoallee (Richtung Osten: links = Norden, rechts = Süden)
	_e(net, a_w, a1, [], BLVD, "Flamingoallee", "tower", "tower")
	_e(net, a1, a0, [], BLVD, "Flamingoallee", "tower", "tower")
	_e(net, a0, a2, [], BLVD, "Flamingoallee", "tower", "")
	_e(net, a2, a_e, [], BLVD, "Flamingoallee", "tower", "tower")
	# Ozean-Boulevard (Hotels im Art-déco-Stil auf der Nordseite, Strand im Süden)
	_e(net, b_w, b1, [], BLVD, "Ozean-Boulevard", "deco", "")
	_e(net, b1, b0, [], BLVD, "Ozean-Boulevard", "deco", "")
	_e(net, b0, b2, [], BLVD, "Ozean-Boulevard", "", "")
	_e(net, b2, b_e, [], BLVD, "Ozean-Boulevard", "deco", "")
	# Nord-Süd-Straßen (Richtung Süden: links = Osten, rechts = Westen)
	_e(net, sw, a1, [Vector2(-131, 220)], MAIN, "Korallenweg", "coast_house", "coast_house")
	_e(net, a1, b1, [], MAIN, "Korallenweg", "deco_shop", "deco_shop")
	_e(net, sm, a0, [], MAIN, "Strandallee", "coast_house", "coast_house")
	_e(net, a0, b0, [], MAIN, "Strandallee", "", "deco_shop")
	_e(net, rse, a2, [Vector2(131, 220)], MAIN, "Delfinweg", "coast_house", "coast_house")
	_e(net, a2, b2, [], MAIN, "Delfinweg", "deco_shop", "")
	_e(net, a_w, b_w, [], MAIN, "Hafenstraße", "deco_shop", "")
	_e(net, a_e, b_e, [], MAIN, "Leuchtturmweg", "", "deco_shop")
	return net


static func _e(net: RoadNetwork, a: int, b: int, mids: Array, kind: Array, road_name: String, zl := "", zr := "") -> int:
	return net.add_edge(a, b, mids, kind[0], kind[1], kind[2], road_name, zl, zr)


## Sonderbauten mit fester Lage. Jede Angabe: Typ, Mittelpunkt (x, z), Größe (Breite x Tiefe),
## Blickrichtung (Grad, 0 = Front nach Süden/+z).
static func special_sites() -> Array:
	return [
		{"type": "garage", "pos": Vector2(-170, -25), "size": Vector2(44, 28), "yaw": 180.0},
		{"type": "supermarket", "pos": Vector2(-170, 128), "size": Vector2(36, 22), "yaw": 180.0},
		{"type": "parking", "pos": Vector2(-170, 82), "size": Vector2(60, 46), "yaw": 0.0},
		{"type": "lookout", "pos": Vector2(18, -248), "size": Vector2(16, 11), "yaw": 0.0},
		{"type": "fastfood", "pos": FastFoodLayout.SITE_POS, "size": FastFoodLayout.SITE_SIZE, "yaw": FastFoodLayout.SITE_YAW},
		# Strandviertel
		{"type": "promenade", "pos": Vector2((MALL_X0 + MALL_X1) * 0.5, (MALL_Z0 + MALL_Z1) * 0.5),
			"size": Vector2(MALL_X1 - MALL_X0, MALL_Z1 - MALL_Z0), "yaw": 0.0},
		{"type": "harbor", "pos": Vector2(-225.0, 429.0), "size": Vector2(146.0, 58.0), "yaw": 0.0},
		{"type": "parking", "pos": Vector2(-62.0, 337.0), "size": Vector2(64, 40), "yaw": 0.0},
	]
