class_name PauseMenu
extends CanvasLayer
## Pausemenü (Esc): Weiter, Speichern, Haushalt bearbeiten (Figuren ändern/hinzufügen),
## Grafikqualität, Vollbild, Hauptmenü, Beenden. Speichert beim Verlassen automatisch.

signal quit_to_menu
signal edit_household

var camera_rig: CameraRig
var world: Node
var is_open := false
var _quality_button: Button
var _fullscreen_button: Button
var _first_button: Button
var _save_info: Label


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.04, 0.09, 0.55)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel(30, UiStyle.BG_SOLID, 34))
	center.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	var title := UiStyle.label("Pause", 54, Game.font_black)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)
	var sub := UiStyle.label("%s  %s" % [Game.GAME_TITLE, Game.GAME_VERSION], 18, Game.font_semibold, UiStyle.TEXT_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 6)
	vb.add_child(spacer)

	_first_button = UiStyle.button("Weiter spielen")
	_first_button.pressed.connect(close)
	vb.add_child(_first_button)
	var save := UiStyle.button("Spiel speichern")
	save.pressed.connect(_save)
	vb.add_child(save)
	var household := UiStyle.button("Haushalt bearbeiten")
	household.pressed.connect(func() -> void:
		close()
		edit_household.emit())
	vb.add_child(household)
	_quality_button = UiStyle.button("")
	_quality_button.pressed.connect(func() -> void:
		Game.cycle_quality()
		_refresh())
	vb.add_child(_quality_button)
	_fullscreen_button = UiStyle.button("")
	_fullscreen_button.pressed.connect(func() -> void:
		Game.toggle_fullscreen()
		_refresh.call_deferred())
	vb.add_child(_fullscreen_button)
	var menu := UiStyle.button("Speichern & Hauptmenü")
	menu.pressed.connect(func() -> void:
		close()
		quit_to_menu.emit())
	vb.add_child(menu)
	var quit := UiStyle.button("Speichern & Beenden")
	quit.pressed.connect(func() -> void:
		Game.save_game(world)
		get_tree().quit())
	vb.add_child(quit)
	_save_info = UiStyle.label("", 14, Game.font_semibold, UiStyle.TEXT_DIM)
	_save_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_save_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_save_info.custom_minimum_size = Vector2(340, 0)
	vb.add_child(_save_info)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if is_open:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func open() -> void:
	is_open = true
	visible = true
	if camera_rig:
		camera_rig.release_mouse()
	get_tree().paused = true
	_refresh()
	_first_button.grab_focus()


func close() -> void:
	is_open = false
	visible = false
	get_tree().paused = false


func _save() -> void:
	if Game.save_game(world):
		_save_info.text = "Gespeichert!\n%s" % Game.save_folder()
	else:
		_save_info.text = "Speichern fehlgeschlagen."


func _refresh() -> void:
	_quality_button.text = "Grafik: %s" % Game.QUALITY_NAMES[Game.quality]
	_fullscreen_button.text = "Vollbild: %s" % ("An" if Game.is_fullscreen() else "Aus")
	_save_info.text = "Speicherort: %s" % Game.save_folder()
