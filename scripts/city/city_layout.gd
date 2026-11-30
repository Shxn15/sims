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

const HALF := 300.0                 ## halbe Kantenlänge des bebaubaren Geländes
const WORLD_LIMIT := 292.0          ## unsichtbare Weltgrenze

# Straßentypen: [halbe Breite, Gehwegbreite, Stil]
const MAIN := [4.5, 3.0, 1]
const RING := [4.25, 2.5, 1]
const RES := [3.5, 2.5, 2]
const HILL := [3.75, 2.0, 2]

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
	return hill + wave + mountains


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

	net.nodes[ht].name = "Sonnenberg"
	net.nodes[look].turnaround = 13.0
	net.nodes[cul].turnaround = 12.0
	for id: int in [dn1, dm1, ds1, dn2, dm2, ds2, pnw, pw, psw]:
		net.nodes[id].corner_radius = 5.0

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
	_e(net, es, sm, [Vector2(183, 100), Vector2(170, 136), Vector2(130, 158), Vector2(60, 164)], RING, "Ringstraße", "", "house")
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
	]
