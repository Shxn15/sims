extends Node
## Tests für Karte, Wegpunkt und Routenführung.
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/map_test.tscn

var world: GameWorld
var player: Player
var results: Array = []
var _arrived := false


func _ready() -> void:
	world = GameWorld.new()
	add_child(world)
	player = world.player
	world.nav.arrived.connect(func() -> void: _arrived = true)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func _check(test_name: String, ok: bool, info := "") -> void:
	results.append([test_name, ok])
	print(("PASS  " if ok else "FAIL  ") + test_name + ("   (" + info + ")" if info != "" else ""))


func _press_action(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame


func _run() -> void:
	await _frames(10)
	var nav := world.nav
	var plan := world.city.plan
	# Karte öffnen/schließen
	await _press_action("map")
	_check("M öffnet die Karte (Spiel pausiert)", world.world_map.is_open and get_tree().paused)
	world.world_map.place_waypoint(Vector2(-170, 82))
	_check("Linksklick setzt Wegpunkt", nav.has_waypoint)
	await _press_action("map")
	_check("M schließt die Karte", not world.world_map.is_open and not get_tree().paused)
	await _frames(5)
	# Route
	var start := player.global_position
	var straight := Vector2(start.x + 170, start.z - 82).length()
	_check("Route berechnet", nav.route.size() > 10, "%d Punkte" % nav.route.size())
	_check("Route folgt Straßen (länger als Luftlinie)", nav.remaining > straight * 1.05, "%.0f m statt %.0f m Luftlinie" % [nav.remaining, straight])
	var on_road := 0
	for i in range(1, nav.route.size() - 1):
		if plan.road_clearance(nav.route[i].x, nav.route[i].z) < 0.0:
			on_road += 1
	_check("Routenpunkte liegen auf Straßen", on_road >= nav.route.size() - 4, "%d/%d" % [on_road, nav.route.size() - 2])
	_check("Route endet am Wegpunkt", nav.route[nav.route.size() - 1].distance_to(nav.waypoint) < 0.1)
	_check("Nächste Abbiegung erkannt", nav.next_turn_dir != 0 and nav.next_turn_dist > 0.0, "%s in %.0f m" % ["rechts" if nav.next_turn_dir > 0 else "links", nav.next_turn_dist])
	# Neuberechnung nach Ortswechsel
	var first_len := nav.remaining
	player.teleport(Vector3(0, 0.2, 14), 0.0)
	await _frames(40)
	_check("Route wird neu berechnet", absf(nav.remaining - first_len) > 20.0 and nav.route[0].distance_to(player.global_position) < 1.0,
			"%.0f m -> %.0f m" % [first_len, nav.remaining])
	# Ankunft
	player.teleport(nav.waypoint + Vector3(3, 0.3, 0), 0.0)
	await _frames(20)
	_check("Ziel erreicht -> Wegpunkt entfernt", _arrived and not nav.has_waypoint)
	# Rechtsklick entfernt
	world.world_map.place_waypoint(Vector2(150, 100))
	world.world_map.remove_waypoint()
	_check("Rechtsklick entfernt Wegpunkt", not nav.has_waypoint)
	_check("Minimap vorhanden (unten links)", world.hud.minimap != null and world.hud.minimap.size.x > 300.0)
	var failed := 0
	for r in results:
		if not r[1]:
			failed += 1
	print("\n==== Karte/Navi: %d/%d Tests bestanden ====" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)
