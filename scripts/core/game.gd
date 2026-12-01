extends Node
## Globaler Spielzustand (Autoload "Game").
## Hält den Haushalt (alle spielbaren Figuren), den Spielstand (lokal gespeichert),
## Grafikeinstellungen und gemeinsame Ressourcen (Schriften, Klänge).

signal quality_changed(level: int)

enum Gender { MALE, FEMALE }
enum Quality { LOW, MEDIUM, HIGH, ULTRA }

const GAME_TITLE := "Projekt Leben"
const GAME_VERSION := "v0.4"
const QUALITY_NAMES: Array[String] = ["Niedrig", "Mittel", "Hoch", "Ultra"]
const SETTINGS_PATH := "user://einstellungen.cfg"
const SAVE_PATH := "user://spielstand.json"
const SAVE_VERSION := 4
const MAX_SIMS := 6
const START_MONEY := 25000          ## 250,00 € Startkapital pro Figur

## Physik-Ebenen (siehe Projekteinstellungen > Layer Names).
const LAYER_WORLD := 1      # Boden, Straßen, Wände, Parcours – kletterbar
const LAYER_PLAYER := 2
const LAYER_PROPS := 4      # Bäume, Laternen, Weltgrenze – nicht kletterbar
const LAYER_VEHICLE := 8    # Autos
const LAYER_ROOF := 16      # Hausdächer (die Kamera ignoriert sie, damit man in Häuser schauen kann)

var selected_gender: int = Gender.MALE
var quality: int = Quality.HIGH

## Haushalt: alle spielbaren Figuren und welche gerade gesteuert wird
var household: Array[SimData] = []
var active_sim := 0
## Nachbarsfamilie im Strandviertel (Kontakte-App), wird beim ersten Spielstart erzeugt
var neighbors: Array[SimData] = []
## Standardauto des Haushalts (Auto-App)
var home_car_kind := "compact"
var home_car_paint := Color(0.18, 0.78, 0.86)
var home_car_tuning: Dictionary = {}     ## Tuning/Optik/Schaden des Standardautos (CarTuning.to_dict)
## Weltzustand, mit dem das nächste Spiel startet (aus dem Spielstand)
var world_time := 9.0
var world_day := 1
var save_path := SAVE_PATH
var last_save_unix := 0
var show_fps := false
var mouse_sensitivity := 1.0

var font_regular: Font
var font_semibold: FontVariation
var font_bold: FontVariation
var font_black: FontVariation

var _sounds := {}
var _sfx_pool: Array[AudioStreamPlayer3D] = []
var _sfx_next := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	font_regular = load("res://assets/fonts/Nunito.ttf")
	font_semibold = _make_weight(600)
	font_bold = _make_weight(800)
	font_black = _make_weight(950)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save="):
			save_path = arg.substr(7)
	_load_settings()
	apply_viewport_quality()
	for i in range(10):
		var p := AudioStreamPlayer3D.new()
		p.bus = "Master"
		p.unit_size = 6.0
		p.max_distance = 60.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_sfx_pool.append(p)


## Lädt einen Klang aus assets/sounds (gecacht). Schleifen werden automatisch als Loop markiert.
func sound(sound_name: String) -> AudioStream:
	if _sounds.has(sound_name):
		return _sounds[sound_name]
	var path := "res://assets/sounds/%s.wav" % sound_name
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path)
	_sounds[sound_name] = stream
	return stream


## Spielt einen kurzen Klang an einer Position in der Welt.
func play_sfx(sound_name: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := sound(sound_name)
	if stream == null or _sfx_pool.is_empty():
		return
	var p := _sfx_pool[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_pool.size()
	p.stop()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.global_position = pos
	p.play()


func _make_weight(weight: int) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = font_regular
	# Achtung: In Godot 4.7 muss der numerische OpenType-Tag verwendet werden.
	fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return fv


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_fps"):
		show_fps = not show_fps
		get_viewport().set_input_as_handled()


func is_fullscreen() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


func toggle_fullscreen() -> void:
	set_fullscreen(not is_fullscreen())


func set_fullscreen(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if enabled:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	_save_settings()


func set_quality(level: int) -> void:
	quality = clampi(level, Quality.LOW, Quality.ULTRA)
	apply_viewport_quality()
	quality_changed.emit(quality)
	_save_settings()


func cycle_quality() -> void:
	set_quality((quality + 1) % QUALITY_NAMES.size())


## Viewport-Einstellungen (Kantenglättung, Schattenauflösung) je nach Qualitätsstufe.
## Die Environment-Effekte (SSAO, SSIL, ...) setzt die Welt selbst (DayNightCycle).
func apply_viewport_quality() -> void:
	var vp := get_viewport()
	# Niedrig: 3D in 75 % Auflösung rendern und per FSR hochskalieren (spart viel Leistung)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if quality == Quality.LOW else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 0.75 if quality == Quality.LOW else 1.0
	match quality:
		Quality.LOW:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		Quality.MEDIUM:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		Quality.HIGH:
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
		Quality.ULTRA:
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			RenderingServer.directional_shadow_atlas_set_size(8192, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	quality = clampi(int(cfg.get_value("grafik", "qualitaet", quality)), 0, 3)
	mouse_sensitivity = float(cfg.get_value("steuerung", "maus_empfindlichkeit", mouse_sensitivity))
	var fullscreen: bool = cfg.get_value("grafik", "vollbild", true)
	if not fullscreen and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("grafik", "qualitaet", quality)
	cfg.set_value("grafik", "vollbild", is_fullscreen())
	cfg.set_value("steuerung", "maus_empfindlichkeit", mouse_sensitivity)
	cfg.save(SETTINGS_PATH)


# ============================================================================================
# Haushalt & Spielstand
# ============================================================================================

## Neuer Haushalt (z. B. aus dem Charakter-Editor). Startet morgens an Tag 1.
func new_household(sims: Array[SimData]) -> void:
	household = sims
	for i in range(household.size()):
		household[i].id = i + 1
		household[i].has_pos = false
	active_sim = 0
	world_time = 9.0
	world_day = 1
	neighbors = default_neighbors()
	home_car_kind = "compact"
	home_car_paint = Color(0.18, 0.78, 0.86)
	home_car_tuning = {}


## Standardauto übernehmen (Typ, Farbe, Tuning)
func store_home_car(car: Node) -> void:
	if car == null or not "tuning" in car or car.tuning == null:
		return
	home_car_kind = car.kind
	home_car_paint = car.tuning.paint
	home_car_tuning = car.tuning.to_dict()


## Konfiguration für das Standardauto (aus dem Spielstand oder Serie)
func home_tuning() -> CarTuning:
	if not home_car_tuning.is_empty() and str(home_car_tuning.get("kind", "")) == home_car_kind:
		var t := CarTuning.from_dict(home_car_tuning)
		t.paint = home_car_paint
		return t
	var t2 := CarTuning.create(home_car_kind, home_car_paint)
	t2.plate = "SO-NN %d" % (100 + randi() % 900)
	return t2


## Familie Sommer: drei Nachbarn im Strandviertel (immer gleich aussehend).
static func default_neighbors() -> Array[SimData]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7302
	var out: Array[SimData] = []
	var names := [["Sophie Sommer", 1], ["Jonas Sommer", 0], ["Luca Sommer", 0]]
	for i in range(names.size()):
		var app := Appearance.random(rng, int(names[i][1]))
		var s := SimData.create(String(names[i][0]), app)
		s.id = 100 + i
		out.append(s)
	# etwas Persönlichkeit: Sophie mit Sonnenbrille-Look (Brille), Luca jünger/kleiner
	out[0].appearance["glasses"] = 1
	out[0].appearance["top_color"] = Appearance.CLOTH_COLORS[10]
	out[2].appearance["height"] = 0.15
	out[2].appearance["top"] = 0
	out[2].appearance["top_color"] = Appearance.CLOTH_COLORS[3]
	out[2].appearance["bottom"] = 1
	return out


## Standard-Haushalt mit einer Figur (Schnellstart / Tests).
func default_household(gender: int) -> void:
	var s := SimData.create("Max" if gender == Gender.MALE else "Lea", Appearance.default_for(gender))
	var list: Array[SimData] = [s]
	new_household(list)


func active_data() -> SimData:
	if household.is_empty():
		return null
	return household[clampi(active_sim, 0, household.size() - 1)]


func has_save() -> bool:
	return FileAccess.file_exists(save_path)


## Speichert den Haushalt und die Uhrzeit. Mit world werden vorher Positionen übernommen.
func save_game(world: Node = null) -> bool:
	if household.is_empty():
		return false
	if world != null and world.has_method("sync_to_data"):
		world.sync_to_data()
	var sims := []
	for s in household:
		sims.append(s.to_dict())
	var nb := []
	for s in neighbors:
		nb.append(s.to_dict())
	var data := {
		"version": SAVE_VERSION, "game": GAME_VERSION, "saved_at": Time.get_unix_time_from_system(),
		"day": world_day, "time": world_time, "active": active_sim, "sims": sims, "neighbors": nb,
		"home_car": {"kind": home_car_kind, "paint": home_car_paint.to_html(false), "tuning": home_car_tuning},
	}
	var dir := save_path.get_base_dir()
	if dir != "" and not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	# Erst in eine Temp-Datei schreiben, dann umbenennen (kein kaputter Spielstand bei Absturz)
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("Spielstand konnte nicht geschrieben werden: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	var err := DirAccess.rename_absolute(tmp, save_path)
	if err != OK:
		push_warning("Spielstand umbenennen fehlgeschlagen: %s" % error_string(err))
		return false
	last_save_unix = int(Time.get_unix_time_from_system())
	return true


## Lädt den Spielstand. Gibt false zurück, wenn keiner da oder er beschädigt ist.
func load_game() -> bool:
	var info := read_save_info()
	if info.is_empty():
		return false
	var list: Array[SimData] = []
	for d in info.get("sims", []):
		if d is Dictionary:
			list.append(SimData.from_dict(d))
	if list.is_empty():
		return false
	for i in range(list.size()):
		if list[i].id <= 0:
			list[i].id = i + 1
	# Spielstand aus einer älteren Version: die Stadt hat sich verändert -> alle starten zu Hause
	if str(info.get("game", "")) != GAME_VERSION:
		for s in list:
			s.has_pos = false
	household = list
	active_sim = clampi(int(info.get("active", 0)), 0, list.size() - 1)
	world_time = fposmod(float(info.get("time", 9.0)), 24.0)
	world_day = maxi(1, int(info.get("day", 1)))
	var nb: Array[SimData] = []
	for d in info.get("neighbors", []):
		if d is Dictionary:
			nb.append(SimData.from_dict(d))
	neighbors = nb if nb.size() > 0 else default_neighbors()
	if str(info.get("game", "")) != GAME_VERSION:
		for s in neighbors:
			s.has_pos = false
	var hc: Variant = info.get("home_car", {})
	home_car_kind = "compact"
	home_car_paint = Color(0.18, 0.78, 0.86)
	home_car_tuning = {}
	if hc is Dictionary:
		var k := str((hc as Dictionary).get("kind", "compact"))
		if CarModel.SPECS.has(k):
			home_car_kind = k
		var pc := str((hc as Dictionary).get("paint", ""))
		if Color.html_is_valid(pc):
			home_car_paint = Color.html(pc)
		var tu: Variant = (hc as Dictionary).get("tuning", {})
		home_car_tuning = tu if tu is Dictionary else {}
	return true


## Liest den Spielstand nur (für das Hauptmenü: Namen, Tag, Geld).
func read_save_info() -> Dictionary:
	if not has_save():
		return {}
	var text := FileAccess.get_file_as_string(save_path)
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_warning("Spielstand ist beschädigt: " + save_path)
		return {}
	return parsed


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(save_path)


## Ordner, in dem Spielstand und Einstellungen liegen (für die Anzeige im Menü).
func save_folder() -> String:
	return ProjectSettings.globalize_path(save_path.get_base_dir())

