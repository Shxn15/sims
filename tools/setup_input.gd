extends SceneTree
## Schreibt die Eingabe-Aktionen (Input Map), Physik-Ebenen-Namen und globale Shader-Werte in project.godot.
## Aufruf:  godot --headless --path . --script res://tools/setup_input.gd
##
## Laufen und Fahren nur mit W A S D – die Pfeiltasten gehören dem Smartphone
## (Pfeil hoch = Handy öffnen, Pfeiltasten = Apps/Einträge wechseln).

const ACTIONS := {
	"move_forward": [KEY_W],
	"move_back": [KEY_S],
	"move_left": [KEY_A],
	"move_right": [KEY_D],
	"jump": [KEY_SPACE],
	"crouch": [KEY_C],
	"sprint": [KEY_SHIFT],
	"interact": [KEY_E],
	"vehicle_enter": [KEY_F],
	"handbrake": [KEY_SPACE],
	"horn": [KEY_H],
	"headlights": [KEY_L],
	"map": [KEY_M],
	"pause": [KEY_ESCAPE],
	"toggle_fullscreen": [KEY_F11],
	"toggle_help": [KEY_F1],
	"toggle_fps": [KEY_F3],
	"respawn": [KEY_R],
	"time_skip": [KEY_T],
	# Smartphone
	"phone_up": [KEY_UP],
	"phone_down": [KEY_DOWN],
	"phone_left": [KEY_LEFT],
	"phone_right": [KEY_RIGHT],
	"phone_select": [KEY_ENTER, KEY_KP_ENTER],
	"phone_back": [KEY_BACKSPACE],
	# Figuren wechseln, Schnellspeichern
	"switch_character": [KEY_TAB],
	"quick_save": [KEY_F5],
	# Auswahl in Küchen-Minispielen (Getränk, Eissorte, Burger-Zutaten)
	"choice_1": [KEY_1, KEY_KP_1],
	"choice_2": [KEY_2, KEY_KP_2],
	"choice_3": [KEY_3, KEY_KP_3],
	"choice_4": [KEY_4, KEY_KP_4],
	"choice_5": [KEY_5, KEY_KP_5],
	"choice_6": [KEY_6, KEY_KP_6],
	"choice_7": [KEY_7, KEY_KP_7],
}

const LAYERS := {
	1: "Welt",
	2: "Spieler",
	3: "Deko",
	4: "Fahrzeuge",
	5: "Daecher",
}


func _init() -> void:
	for action_name in ACTIONS:
		var events: Array = []
		for keycode in ACTIONS[action_name]:
			var ev := InputEventKey.new()
			ev.device = -1
			ev.physical_keycode = keycode
			events.append(ev)
		ProjectSettings.set_setting("input/" + action_name, {"deadzone": 0.2, "events": events})
	for layer in LAYERS:
		ProjectSettings.set_setting("layer_names/3d_physics/layer_%d" % layer, LAYERS[layer])
	ProjectSettings.set_setting("shader_globals/city_night", {"type": "float", "value": 0.0})
	ProjectSettings.set_setting("shader_globals/ocean_time", {"type": "float", "value": 0.0})
	# Spielstände & Einstellungen unter %APPDATA%/ProjektLeben (Windows) bzw. ~/.local/share/ProjektLeben
	ProjectSettings.set_setting("application/config/use_custom_user_dir", true)
	ProjectSettings.set_setting("application/config/custom_user_dir_name", "ProjektLeben")
	ProjectSettings.set_setting("application/config/version", "0.3.0")
	ProjectSettings.set_setting("application/config/description", "Lebenssimulation im Cartoon-Stil – Prototyp")
	var err := ProjectSettings.save()
	print("Projekteinstellungen gespeichert: ", error_string(err))
	quit()
