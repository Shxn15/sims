extends Node
## Einstiegspunkt: zeigt die Charakterauswahl und startet danach das Spiel.
## Kommandozeile (nach "--"):  --start=male|female  --hour=18.5   (überspringt das Menü)

var _current: Node
var _fade_layer: CanvasLayer
var _fade: ColorRect
var _start_hour := 9.0


func _ready() -> void:
	_fade_layer = CanvasLayer.new()
	_fade_layer.layer = 100
	add_child(_fade_layer)
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0.03, 0.04, 0.08, 1.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade)

	var skip_to := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--start="):
			skip_to = arg.substr(8)
		elif arg.begins_with("--hour="):
			_start_hour = float(arg.substr(7))
	if skip_to != "":
		Game.selected_gender = Game.Gender.FEMALE if skip_to == "female" else Game.Gender.MALE
		_start_game()
	else:
		_show_menu()
	_fade_to(0.0, 0.8)


func _swap(node: Node) -> void:
	if _current:
		remove_child(_current)
		_current.queue_free()
	_current = node
	add_child(node)


func _show_menu() -> void:
	var menu := CharacterSelect.new()
	menu.name = "CharacterSelect"
	menu.character_chosen.connect(_on_character_chosen)
	_swap(menu)


func _start_game() -> void:
	var world := GameWorld.new()
	world.name = "GameWorld"
	world.start_hour = _start_hour
	world.back_to_menu.connect(_on_back_to_menu)
	_swap(world)


func _on_character_chosen(gender: int) -> void:
	Game.selected_gender = gender
	await get_tree().create_timer(0.6).timeout
	await _fade_to(1.0, 0.5)
	_start_game()
	await get_tree().process_frame
	_fade_to(0.0, 0.9)


func _on_back_to_menu() -> void:
	get_tree().paused = false
	await _fade_to(1.0, 0.4)
	_show_menu()
	await get_tree().process_frame
	_fade_to(0.0, 0.6)


func _fade_to(alpha: float, duration: float) -> Signal:
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, duration)
	return tw.finished
