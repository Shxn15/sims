class_name FastFoodLayout
extends RefCounted
## Grundriss des Fastfood-Restaurants "Sonnen-Burger" (gemeinsam für Gebäude-Geometrie und Spiellogik).
##
## Gebäude-Koordinaten: Ursprung = Mitte der Grundfläche auf Grundstückshöhe, +Z = Vorderseite
## (Eingang, zur Straße), +X = rechts (von draußen auf die Front gesehen), Y = oben.
##
##   z=+7.5  ┌──── Glasfront ───[ Schiebetür ]──── Glasfront ────┐
##           │  Tisch 3   Tisch 4                Tisch 6         │
##           │  Tisch 1   Tisch 2   Rückgabe  ▒ Schlange  Tisch 5│
##   z=+0.8  ├─────── Theke (Tabletts) ──┐ ┌── Theke (Kasse) ────┤
##           │  Küche:  Fritteuse Grill Burger Getränke Eis  Müll │
##   z=-7.5  └──────────── Kühlung, Lager, Spüle, Hintertür ──────┘

const SITE_POS := Vector2(28.0, 70.0)        ## Grundstücksmitte (Welt x, z)
const SITE_SIZE := Vector2(38.0, 22.0)       ## Grundstück (Breite x Tiefe)
const SITE_YAW := 180.0                      ## Front zeigt nach Norden (zum Park)
const BUILDING_OFFSET := Vector3(3.0, 0.0, -1.0)   ## Gebäudemitte im Grundstück

const W := 22.0
const D := 15.0
const WALL := 0.25
const WALL_H := 4.0
const FLOOR_Y := 0.12
const HX := W * 0.5
const HZ := D * 0.5
const IX := HX - WALL                        ## Innenkante seitlich
const IZ := HZ - WALL                        ## Innenkante vorne/hinten

# Eingang (Schiebetür in der Glasfront)
const DOOR_X0 := -1.1
const DOOR_X1 := 1.1

# Theke (Kundenseite z = COUNTER_Z1, Küchenseite z = COUNTER_Z0)
const COUNTER_Z0 := 0.0
const COUNTER_Z1 := 0.8
const COUNTER_H := 1.0
const COUNTER_LEFT := Vector2(-7.2, 0.3)     ## x-Bereich linker Thekenteil (Tablett-Ausgabe)
const COUNTER_RIGHT := Vector2(1.9, 7.2)     ## x-Bereich rechter Thekenteil (Kasse)
const FLAP := Vector2(0.3, 1.9)              ## Durchgang Küche <-> Gastraum

const REGISTER_X := 3.2
const STAFF_Z := -0.55                       ## Standplatz hinter der Theke
const CUSTOMER_Z := 1.45                     ## Kunde an der Kasse
const QUEUE_STEP := 0.85
const QUEUE_MAX := 6
const TRAY_SLOTS: Array[float] = [-0.7, -1.6, -2.5, -3.4]

# Küchenzeile (Insel) – Personal steht bei z = STATION_Z und schaut nach -Z
const ISLAND_Z0 := -3.4
const ISLAND_Z1 := -2.5
const ISLAND_X := Vector2(-7.0, 5.4)
const ISLAND_H := 0.95
const STATION_Z := -1.85
const FRYER_X := -5.8
const GRILL_X := -3.4
const BURGER_X := -0.9
const DRINK_X := 1.7
const ICE_X := 4.1
const TRASH_POS := Vector2(6.4, -2.95)
const CLOCK_POS := Vector2(8.6, 0.2)         ## Stempeluhr (an der Trennwand, Küchenseite)

# Tische: Mitte (x, z). Stühle bei z ± CHAIR_DZ, Blick zum Tisch.
const TABLES: Array[Vector2] = [
	Vector2(-8.3, 3.0), Vector2(-4.9, 3.0), Vector2(-8.3, 5.7), Vector2(-4.9, 5.7),
	Vector2(7.9, 3.1), Vector2(7.9, 5.8),
]
const TABLE_SIZE := Vector2(1.15, 0.9)
const TABLE_H := 0.76
const CHAIR_DZ := 0.82
const SEAT_H := 0.46

const RETURN_POS := Vector2(-2.6, 6.75)      ## Tablett-Rückgabe mit Abfall
const AISLE_X := 0.4                         ## Mittelgang
const OUTSIDE_DOOR := Vector3(0.0, 0.0, 9.4)
const INSIDE_DOOR := Vector3(0.0, FLOOR_Y, 6.4)


## Gebäude-Transform in Weltkoordinaten (y = Grundstückshöhe).
static func building_transform(site_y: float) -> Transform3D:
	var site := Transform3D(Basis(Vector3.UP, deg_to_rad(SITE_YAW)), Vector3(SITE_POS.x, site_y, SITE_POS.y))
	return site * Transform3D(Basis(), BUILDING_OFFSET)


## Fußbodenhöhe (lokal) an einer Stelle: innen erhöht, draußen Grundstücksniveau.
static func floor_y(x: float, z: float) -> float:
	return FLOOR_Y if absf(x) < HX and absf(z) < HZ + 0.05 else 0.0


## Sitzplätze eines Tisches: [Position (lokal, Boden), Blickrichtung (lokal)].
static func seats(table: int) -> Array:
	var t := TABLES[table]
	return [
		[Vector3(t.x, FLOOR_Y, t.y - CHAIR_DZ), Vector3(0, 0, 1)],
		[Vector3(t.x, FLOOR_Y, t.y + CHAIR_DZ), Vector3(0, 0, -1)],
	]
