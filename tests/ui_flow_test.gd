extends Node
## Testet den Ablauf: Hauptmenü -> Neues Spiel -> Charakter-Editor (2 Figuren) -> Spiel ->
## Figur wechseln (Tab) -> Handy -> Pause/Hilfe/Zeit -> Speichern -> Hauptmenü -> Weiterspielen.
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/ui_flow_test.tscn

var main: Node
var failures := 0
var checks := 0


func _ready() -> void:
	Game.save_path = "user://test_ui_flow.json"
	Game.delete_save()
	Game.household.clear()
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	_run.call_deferred()


func _check(test_name: String, ok: bool, info := "") -> void:
	checks += 1
	print(("PASS  " if ok else "FAIL  ") + test_name + ("   (" + info + ")" if info != "" else ""))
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
	var menu := main.get_node_or_null("MainMenu") as MainMenu
	_check("Hauptmenü wird angezeigt", menu != null)
	if menu == null:
		_end()
		return
	_check("Ohne Spielstand kein 'Weiterspielen'", menu._continue_button == null)
	menu.new_game.emit()
	await _wait(1.0)
	var creator := main.get_node_or_null("CharacterCreator") as CharacterCreator
	_check("Neues Spiel öffnet den Charakter-Editor", creator != null)
	if creator == null:
		_end()
		return
	# Erste Figur anpassen
	creator._name_edit.text = "Anna"
	creator._on_name_changed("Anna")
	creator._set_value("body", 1)
	creator._set_value("height", 0.8)
	creator._set_value("hair", 3)
	creator._set_value("top", 4)
	creator._set_value("hair_color", Appearance.HAIR_COLORS[7])
	creator._set_value("eye_color", Appearance.EYE_COLORS[5])
	await _wait(0.3)
	_check("Editor: Aussehen geändert", int(creator.sims[0].appearance["hair"]) == 3 and int(creator.sims[0].appearance["top"]) == 4)
	_check("Editor: Vorschau neu gebaut (Größe)", creator.preview.stand_height > 1.75, "%.2f m" % creator.preview.stand_height)
	# Zweite Figur
	creator._add_sim()
	creator._name_edit.text = "Ben"
	creator._on_name_changed("Ben")
	creator._set_value("weight", 0.9)
	creator._set_value("beard", 2)
	_check("Editor: zweite Figur angelegt", creator.sims.size() == 2 and creator.current == 1)
	creator._finish()
	await _wait(2.5)
	var world := main.get_node_or_null("GameWorld") as GameWorld
	_check("Nach 'Spiel starten' läuft die Welt", world != null)
	if world == null:
		_end()
		return
	_check("Zwei Figuren in der Welt", world.sims.size() == 2)
	_check("Erste Figur wird gesteuert", world.player.display_name() == "Anna" and world.player.controlled)
	_check("Zweite Figur läuft per KI", not world.sims[1].controlled and world.sims[1].brain != null)
	_check("Spielstand angelegt", Game.has_save())
	# Figur wechseln
	await _press_action("switch_character")
	await _wait(0.2)
	_check("Tab wechselt zur zweiten Figur", world.player.display_name() == "Ben" and world.player.controlled and not world.sims[0].controlled)
	_check("Kamera folgt der neuen Figur", world.camera_rig.target == world.player)
	await _press_action("switch_character")
	await _wait(0.2)
	_check("Tab wechselt zurück", world.player.display_name() == "Anna")
	# Eigenes Geld: nur Anna bekommt Geld
	world.player.data.add_money(1234)
	_check("Jede Figur hat ihr eigenes Geld", world.sims[0].data.money == Game.START_MONEY + 1234 and world.sims[1].data.money == Game.START_MONEY)
	# Handy
	await _press_action("phone_up")
	_check("Pfeil hoch öffnet das Handy", world.phone.is_open)
	await _press_action("phone_right")
	_check("Pfeil rechts wählt nächste App", world.phone._sel == 1)
	await _press_action("phone_left")
	await _press_action("phone_select")
	_check("Job-App öffnet sich", world.phone.page == "jobs")
	await _press_action("phone_select")
	_check("Job angenommen (nur für Anna)", world.sims[0].data.job == Jobs.FASTFOOD and world.sims[1].data.job == "")
	await _press_action("pause")
	_check("Esc legt das Handy weg (statt Pause)", not world.phone.is_open and not get_tree().paused)
	# Pause, Grafik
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
	var t0 := world.cycle.time_of_day
	await _press_action("time_skip")
	_check("T spult die Zeit vor", world.cycle.time_of_day > t0 + 0.9)
	# Speichern
	await _press_action("quick_save")
	var info := Game.read_save_info()
	_check("F5 speichert (2 Figuren, Job, Geld)", (info.get("sims", []) as Array).size() == 2
			and str(info["sims"][0]["job"]) == Jobs.FASTFOOD and int(info["sims"][0]["money"]) == Game.START_MONEY + 1234)
	var saved_pos: Vector3 = world.sims[1].global_position
	world.pause_menu.quit_to_menu.emit()
	await _wait(1.5)
	menu = main.get_node_or_null("MainMenu") as MainMenu
	_check("Zurück im Hauptmenü", menu != null and main.get_node_or_null("GameWorld") == null)
	_check("Hauptmenü bietet 'Weiterspielen'", menu != null and menu._continue_button != null)
	# Weiterspielen
	Game.household.clear()
	menu.continue_game.emit()
	await _wait(2.5)
	world = main.get_node_or_null("GameWorld") as GameWorld
	_check("Weiterspielen lädt die Welt", world != null)
	if world:
		_check("Haushalt geladen (Namen, Job, Geld)", world.sims.size() == 2 and world.sims[0].data.sim_name == "Anna"
				and world.sims[0].data.job == Jobs.FASTFOOD and world.sims[0].data.money == Game.START_MONEY + 1234)
		_check("Aussehen geladen", int(world.sims[0].appearance["hair"]) == 3 and int(world.sims[1].appearance["beard"]) == 2)
		_check("Position der KI-Figur geladen", world.sims[1].global_position.distance_to(saved_pos) < 3.0,
				"%.1f m" % world.sims[1].global_position.distance_to(saved_pos))
		# Haushalt bearbeiten: dritte Figur hinzufügen
		world.edit_household.emit()
		await _wait(1.5)
		var ed := main.get_node_or_null("CharacterCreator") as CharacterCreator
		_check("'Haushalt bearbeiten' öffnet den Editor mit 2 Figuren", ed != null and ed.edit_mode and ed.sims.size() == 2)
		if ed:
			ed._add_sim()
			ed._finish()
			await _wait(2.5)
			world = main.get_node_or_null("GameWorld") as GameWorld
			_check("Neue Figur im Haushalt, alte behalten Geld und Job", world != null and world.sims.size() == 3
					and world.sims[0].data.money == Game.START_MONEY + 1234 and world.sims[0].data.job == Jobs.FASTFOOD
					and world.sims[2].data.money == Game.START_MONEY)
	_end()


func _end() -> void:
	print("\n==== UI-Ablauf: %s (%d Prüfungen) ====" % ["OK" if failures == 0 else "%d Fehler" % failures, checks])
	Game.delete_save()
	get_tree().quit(1 if failures > 0 else 0)
