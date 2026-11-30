class_name Vehicle
extends RigidBody3D
## Gemeinsame Basis aller fahrbaren Fahrzeuge (Autos, Yachten, Jetskis):
## Sitzplätze mit Insassen (Sitz 0 = Fahrer), Türen, Motor, Tacho-Werte und Fahrer-Eingaben.
## Figuren (Player) steigen über enter_vehicle() ein; Mitfahrer bekommen einen freien Sitz.

signal impact(strength: float)

var kind := "compact"
var paint := Color(0.9, 0.35, 0.3)
var driver: Node = null
var occupants: Array = []                ## Player je Sitz (null = frei)
var is_home_car := false
var engine_on := false
var headlights := false
var active := false

# Eingaben (vom Fahrer gesetzt)
var throttle_in := 0.0
var brake_in := 0.0
var steer_in := 0.0                      ## +1 = links
var handbrake_in := false
var horn_in := false
var full_stop := false                   ## beim Aussteigen: in jeder Fahrtrichtung voll bremsen

# Zustand für HUD/Kamera
var forward_speed := 0.0                 ## m/s, negativ = rückwärts
var rpm := 0.0
var gear := 1


func is_boat() -> bool:
	return false


## Anzeigename ("Sportwagen", "Jetski" ...)
func vehicle_title() -> String:
	return "Fahrzeug"


func max_kmh() -> float:
	return 180.0


func has_driver() -> bool:
	return driver != null


func speed_kmh() -> float:
	return absf(forward_speed) * 3.6


func gear_name() -> String:
	if gear < 0:
		return "R"
	if gear == 0:
		return "N"
	return str(gear)


func set_engine(on: bool) -> void:
	engine_on = on


func set_active(on: bool) -> void:
	active = on


func rest_time() -> float:
	return 0.0


## Modell mit set_detailed(bool) für die Detailstufe (oder null).
func detail_model() -> Node:
	return null


## Halbe Breite/Länge des Fahrzeugs (für die Einsteige-Reichweite)
func footprint() -> Vector2:
	return Vector2(1.0, 2.0)


## Hinweistext zum Einsteigen ("[F] Einsteigen")
func enter_hint() -> String:
	return "Einsteigen"


# ============================================================================================
# Sitze
# ============================================================================================

func seat_count() -> int:
	return 1


func seat_node(_i: int) -> Node3D:
	return null


## Pose auf dem Sitz (CharacterModel.Mode.SIT / STRADDLE / CHAIR)
func seat_mode(_i: int) -> int:
	return CharacterModel.Mode.SIT


## Tür, durch die man den Sitz erreicht (-1 = keine Tür)
func seat_door(_i: int) -> int:
	return -1


## Hier steht man zum Einsteigen (Welt).
func seat_stand_point(_i: int) -> Vector3:
	return global_position


## Kurzform für den Fahrersitz (Kompatibilität)
func stand_point() -> Vector3:
	return seat_stand_point(0)


## Mögliche Ausstiegspunkte für einen Sitz (Welt), in Reihenfolge der Vorliebe.
func exit_points(i: int) -> Array[Vector3]:
	return [seat_stand_point(i)]


## Dauer der Ein-/Aussteige-Bewegung (s)
func get_in_time(_i: int) -> float:
	return 0.85


func set_door_open(_door: int, _t: float) -> void:
	pass


func door_open_amount(_door: int) -> float:
	return 0.0


func door_handle(_door: int) -> Vector3:
	return global_position


## Griffpunkte der Hände (Lenkrad/Lenker) für den Fahrer, Welt.
func driver_grips() -> Array[Vector3]:
	return []


## Griffpunkte für Mitfahrer (z. B. am Fahrer festhalten auf dem Jetski). Leer = Hände im Schoß.
func passenger_grips(_i: int) -> Array[Vector3]:
	return []


func is_seat_free(i: int) -> bool:
	_ensure_occupants()
	return i >= 0 and i < occupants.size() and occupants[i] == null


## Freier Mitfahrer-Sitz (ohne Fahrersitz), -1 wenn voll.
func free_passenger_seat() -> int:
	_ensure_occupants()
	for i in range(1, occupants.size()):
		if occupants[i] == null:
			return i
	return -1


func occupy(i: int, who: Node) -> void:
	_ensure_occupants()
	if i >= 0 and i < occupants.size():
		occupants[i] = who
	if i == 0:
		driver = who


func vacate(who: Node) -> void:
	_ensure_occupants()
	for i in range(occupants.size()):
		if occupants[i] == who:
			occupants[i] = null
	if driver == who:
		driver = null


func passengers() -> Array:
	_ensure_occupants()
	var out: Array = []
	for i in range(1, occupants.size()):
		if occupants[i] != null:
			out.append(occupants[i])
	return out


func _ensure_occupants() -> void:
	if occupants.size() != seat_count():
		occupants.resize(seat_count())


## Setzt das Fahrzeug aufrecht an eine Stelle (z. B. nach dem Spawnen).
func place(pos: Vector3, yaw: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	reset_physics_interpolation()
