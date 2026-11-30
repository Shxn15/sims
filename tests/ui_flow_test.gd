extends Node
## Testet den UI-Ablauf: Menü -> Auswahl -> Spiel -> Pause -> Grafikstufe -> zurück ins Menü.
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/ui_flow_test.tscn

var main: Node
var failures := 0


func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run.call_deferred()


func _check(test_name: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + test_name)
	if not ok:
		failures += 1


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true).timeout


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
	await _wait(0.5)
	var menu := main.get_node_or_null("CharacterSelect") as CharacterSelect
	_check("Menü wird angezeigt", menu != null)
	if menu == null:
		get_tree().quit(1)
		return
	menu._choose(1)
	await _wait(2.0)
	var world := main.get_node_or_null("GameWorld") as GameWorld
	_check("Nach Auswahl startet das Spiel", world != null)
	_check("Gewählte Figur ist die Frau", world != null and world.player.gender == Game.Gender.FEMALE)
	await _press_action("pause")
	_check("Esc öffnet das Pausemenü", get_tree().paused and world.pause_menu.is_open)
	var q := Game.quality
	Game.cycle_quality()
	_check("Grafikstufe wechselt", Game.quality != q)
	Game.set_quality(q)
	await _press_action("pause")
	_check("Esc schließt das Pausemenü", not get_tree().paused)
	var help_before := world.hud.help_panel.visible
	await _press_action("toggle_help")
	var help_after := world.hud.help_panel.visible
	await _press_action("toggle_help")
	_check("F1 schaltet Hilfe um (aus/an)", help_after != help_before and world.hud.help_panel.visible == help_before)
	await _press_action("time_skip")
	_check("T spult die Zeit vor", world.cycle.time_of_day > 9.9)
	world.pause_menu.quit_to_menu.emit()
	await _wait(1.5)
	_check("Charakter wechseln führt zurück ins Menü", main.get_node_or_null("CharacterSelect") != null and main.get_node_or_null("GameWorld") == null)
	print("\n==== UI-Ablauf: %s ====" % ("OK" if failures == 0 else "%d Fehler" % failures))
	get_tree().quit(1 if failures > 0 else 0)
