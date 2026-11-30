extends SceneTree
## Schreibt die Eingabe-Aktionen (Input Map), Physik-Ebenen-Namen und globale Shader-Werte in project.godot.
## Aufruf:  godot --headless --path . --script res://tools/setup_input.gd

const ACTIONS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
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
	var err := ProjectSettings.save()
	print("Projekteinstellungen gespeichert: ", error_string(err))
	quit()
