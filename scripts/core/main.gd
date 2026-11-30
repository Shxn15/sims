extends Node
## Einstiegspunkt: Hauptmenü (Weiterspielen / Neues Spiel) -> Charakter-Editor -> Spielwelt.
## Speichert beim Verlassen der Welt und beim Schließen des Fensters automatisch.
## Kommandozeile (nach "--"):
##   --start=male|female   Schnellstart mit einer Standardfigur (ohne Menü)
##   --continue            direkt den Spielstand laden
##   --hour=18.5           Uhrzeit beim Start
##   --save=PFAD           anderer Speicherort (z. B. für Tests)

var _current: Node
var _fade_layer: CanvasLayer
var _fade: ColorRect
var _hour_override := -1.0


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.03, 0.04, 0.08, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade)

	var skip_to := ""
	var cont := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--start="):
			skip_to = arg.substr(8)
		elif arg.begins_with("--hour="):
			_hour_override = float(arg.substr(7))
		elif arg == "--continue":
			cont = true
	if skip_to != "":
		Game.selected_gender = Game.Gender.FEMALE if skip_to == "female" else Game.Gender.MALE
		Game.default_household(Game.selected_gender)
		_start_game()
	elif cont and Game.load_game():
		_start_game()
	else:
		_show_menu()
	_fade_to(0.0, 0.8)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _current is GameWorld:
			Game.save_game(_current)
		get_tree().quit()


func _swap(node: Node) -> void:
	if _current:
		remove_child(_current)
		_current.queue_free()
	_current = node
	add_child(node)


func _show_menu() -> void:
	var menu := MainMenu.new()
	menu.name = "MainMenu"
	menu.continue_game.connect(_on_continue)
	menu.new_game.connect(_on_new_game)
	_swap(menu)


func _show_creator(edit: bool) -> void:
	var c := CharacterCreator.new()
	c.name = "CharacterCreator"
	c.edit_mode = edit
	if edit:
		c.load_household(Game.household)
	c.finished.connect(_on_creator_finished.bind(edit))
	c.cancelled.connect(_on_creator_cancelled.bind(edit))
	_swap(c)


func _start_game() -> void:
	var world := GameWorld.new()
	world.name = "GameWorld"
	world.start_hour = _hour_override if _hour_override >= 0.0 else Game.world_time
	world.start_day = Game.world_day
	_hour_override = -1.0
	world.back_to_menu.connect(_on_back_to_menu)
	world.edit_household.connect(_on_edit_household)
	_swap(world)


func _transition(target: Callable) -> void:
	get_tree().paused = false
	await _fade_to(1.0, 0.45)
	target.call()
	await get_tree().process_frame
	_fade_to(0.0, 0.7)


func _on_continue() -> void:
	if Game.load_game():
		_transition(_start_game)


func _on_new_game() -> void:
	_transition(_show_creator.bind(false))


func _on_creator_finished(sims: Array[SimData], edit: bool) -> void:
	if edit:
		# Bestehende Figuren behalten Geld/Job/Position, neue starten vor dem Haus
		var max_id := 0
		for s in sims:
			max_id = maxi(max_id, s.id)
		for s in sims:
			if s.id <= 0:
				max_id += 1
				s.id = max_id
		Game.household = sims
		Game.active_sim = clampi(Game.active_sim, 0, sims.size() - 1)
	else:
		Game.new_household(sims)
	Game.save_game()
	_transition(_start_game)


func _on_creator_cancelled(edit: bool) -> void:
	_transition(_start_game if edit else _show_menu)


func _on_back_to_menu() -> void:
	Game.save_game(_current)
	_transition(_show_menu)


func _on_edit_household() -> void:
	Game.save_game(_current)
	_transition(_show_creator.bind(true))


func _fade_to(alpha: float, duration: float) -> Signal:
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_fade, "color:a", alpha, duration)
	return tw.finished
