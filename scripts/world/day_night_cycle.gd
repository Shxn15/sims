class_name DayNightCycle
extends Node
## Tag/Nacht-Zyklus: bewegt Sonne und Mond, färbt Himmel, Licht, Nebel und Umgebungslicht
## passend zur Uhrzeit. Ein kompletter Tag dauert standardmäßig 10 Minuten.

signal hour_changed(hour: int)

@export var day_length_seconds := 600.0
@export var start_hour := 9.0
@export var latitude_deg := 38.0
@export var declination_deg := 14.0
@export_range(0.0, 1.0) var cloud_coverage := 0.48

var time_of_day := 9.0          ## Stunden, 0..24
var day := 1
var time_scale := 1.0           ## 1 = normal, für Zeitraffer erhöhen
var sun_altitude := 0.0         ## Grad über dem Horizont
var sun_direction := Vector3.UP ## zeigt ZUR Sonne
var lamp_level := 0.0           ## 0 = Laternen aus, 1 = an

var environment: Environment
var world_environment: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_material: ShaderMaterial
var character_fill: DirectionalLight3D   ## optional: Fülllicht der Kamera

var _cloud_time := 0.0
var _last_hour := -1
var _lamps: Array[Node] = []

## Himmels-Keyframes nach Sonnenhöhe (Grad). Farben in sRGB.
const SKY_KEYS: Array[Dictionary] = [
	{"alt": -90.0, "zenith": Color(0.012, 0.02, 0.058), "horizon": Color(0.035, 0.055, 0.12), "glow": 0.0, "glow_col": Color(0.3, 0.2, 0.4),
		"ground": Color(0.02, 0.025, 0.035), "cl": Color(0.10, 0.12, 0.19), "cs": Color(0.04, 0.05, 0.09), "stars": 1.0,
		"amb": Color(0.24, 0.32, 0.58), "amb_e": 0.3, "sky_c": 0.5, "exposure": 1.2, "sat": 0.62},
	{"alt": -13.0, "zenith": Color(0.014, 0.024, 0.07), "horizon": Color(0.05, 0.07, 0.15), "glow": 0.05, "glow_col": Color(0.4, 0.25, 0.45),
		"ground": Color(0.02, 0.025, 0.035), "cl": Color(0.11, 0.13, 0.2), "cs": Color(0.05, 0.06, 0.1), "stars": 1.0,
		"amb": Color(0.24, 0.32, 0.58), "amb_e": 0.3, "sky_c": 0.5, "exposure": 1.2, "sat": 0.66},
	{"alt": -6.0, "zenith": Color(0.07, 0.10, 0.26), "horizon": Color(0.42, 0.28, 0.40), "glow": 0.7, "glow_col": Color(0.88, 0.40, 0.34),
		"ground": Color(0.08, 0.08, 0.1), "cl": Color(0.42, 0.32, 0.42), "cs": Color(0.13, 0.12, 0.22), "stars": 0.45,
		"amb": Color(0.42, 0.40, 0.58), "amb_e": 0.5, "sky_c": 0.75, "exposure": 1.25, "sat": 0.9},
	{"alt": 0.0, "zenith": Color(0.22, 0.32, 0.60), "horizon": Color(1.0, 0.62, 0.40), "glow": 1.0, "glow_col": Color(1.0, 0.47, 0.22),
		"ground": Color(0.22, 0.2, 0.18), "cl": Color(1.0, 0.72, 0.55), "cs": Color(0.44, 0.36, 0.48), "stars": 0.0,
		"amb": Color(0.62, 0.52, 0.52), "amb_e": 0.7, "sky_c": 0.9, "exposure": 1.12, "sat": 1.05},
	{"alt": 7.0, "zenith": Color(0.22, 0.43, 0.82), "horizon": Color(0.93, 0.80, 0.68), "glow": 0.5, "glow_col": Color(1.0, 0.62, 0.34),
		"ground": Color(0.32, 0.36, 0.34), "cl": Color(1.0, 0.9, 0.78), "cs": Color(0.6, 0.6, 0.7), "stars": 0.0,
		"amb": Color(0.7, 0.72, 0.8), "amb_e": 0.85, "sky_c": 0.95, "exposure": 1.02, "sat": 1.12},
	{"alt": 22.0, "zenith": Color(0.16, 0.42, 0.87), "horizon": Color(0.64, 0.82, 0.98), "glow": 0.0, "glow_col": Color(1.0, 0.62, 0.34),
		"ground": Color(0.36, 0.42, 0.40), "cl": Color(1.0, 1.0, 1.0), "cs": Color(0.70, 0.76, 0.88), "stars": 0.0,
		"amb": Color(0.75, 0.82, 0.95), "amb_e": 1.0, "sky_c": 1.0, "exposure": 1.0, "sat": 1.12},
	{"alt": 90.0, "zenith": Color(0.11, 0.37, 0.85), "horizon": Color(0.62, 0.81, 0.98), "glow": 0.0, "glow_col": Color(1.0, 0.62, 0.34),
		"ground": Color(0.36, 0.42, 0.40), "cl": Color(1.0, 1.0, 1.0), "cs": Color(0.72, 0.78, 0.9), "stars": 0.0,
		"amb": Color(0.75, 0.82, 0.95), "amb_e": 1.0, "sky_c": 1.0, "exposure": 1.0, "sat": 1.12},
]


func _ready() -> void:
	time_of_day = fposmod(start_hour, 24.0)
	_build_environment()
	_build_lights()
	Game.quality_changed.connect(apply_quality)
	apply_quality(Game.quality)
	_update(0.0)


func _build_environment() -> void:
	sky_material = ShaderMaterial.new()
	sky_material.shader = load("res://shaders/sky.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_white = 6.0
	environment.tonemap_exposure = 1.0
	# Kontaktschatten
	environment.ssao_radius = 1.4
	environment.ssao_intensity = 2.2
	environment.ssao_power = 1.6
	environment.ssao_detail = 0.6
	environment.ssao_horizon = 0.06
	environment.ssao_light_affect = 0.15
	environment.ssil_radius = 6.0
	environment.ssil_intensity = 1.1
	environment.sdfgi_use_occlusion = true
	environment.sdfgi_cascades = 4
	environment.sdfgi_min_cell_size = 0.25
	# Leuchten (Bloom)
	environment.glow_enabled = true
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	environment.glow_intensity = 0.32
	environment.glow_strength = 0.95
	environment.glow_bloom = 0.04
	environment.glow_hdr_threshold = 1.05
	# Luftperspektive: Ferne verblasst in die Himmelsfarbe
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	environment.fog_density = 0.0007
	environment.fog_aerial_perspective = 0.4
	environment.fog_sky_affect = 0.0
	environment.fog_sun_scatter = 0.18
	# Etwas kräftigere Cartoon-Farben
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.12
	environment.adjustment_contrast = 1.04

	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)


func _build_lights() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sonne"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = false
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.2
	sun.light_angular_distance = 0.0
	sun.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(sun)

	moon = DirectionalLight3D.new()
	moon.name = "Mond"
	moon.light_color = Color(0.55, 0.66, 1.0)
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.shadow_bias = 0.04
	moon.shadow_normal_bias = 1.5
	moon.shadow_blur = 2.0
	moon.directional_shadow_max_distance = 60.0
	moon.light_specular = 0.4
	moon.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(moon)


## Grafik-Qualitätsstufe auf die Umgebungseffekte anwenden.
## Teuerste Effekte: SSIL, weiche PCSS-Schatten, SDFGI -> nur noch auf "Ultra".
func apply_quality(level: int) -> void:
	if environment == null:
		return
	environment.ssao_enabled = level >= Game.Quality.HIGH
	environment.ssil_enabled = level >= Game.Quality.ULTRA
	environment.sdfgi_enabled = false
	environment.glow_enabled = level >= Game.Quality.MEDIUM
	sun.directional_shadow_blend_splits = level >= Game.Quality.ULTRA
	sun.light_angular_distance = 0.5 if level >= Game.Quality.ULTRA else 0.0
	match level:
		Game.Quality.LOW:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 55.0
			moon.shadow_enabled = false
		Game.Quality.MEDIUM:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 80.0
			moon.shadow_enabled = false
		Game.Quality.HIGH:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 110.0
			moon.shadow_enabled = true
		_:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 160.0
			moon.shadow_enabled = true


func register_lamp(lamp: Node) -> void:
	_lamps.append(lamp)
	if lamp.has_method("set_lit"):
		lamp.set_lit(lamp_level)


func skip_hours(hours: float) -> void:
	_advance_hours(hours)
	_update(0.0)


func _process(delta: float) -> void:
	_advance_hours(delta * time_scale * 24.0 / day_length_seconds)
	_update(delta)


func _advance_hours(hours: float) -> void:
	time_of_day += hours
	while time_of_day >= 24.0:
		time_of_day -= 24.0
		day += 1
	var h := int(time_of_day)
	if h != _last_hour:
		_last_hour = h
		hour_changed.emit(h)


## Richtung ZUR Sonne für Uhrzeit/Deklination (Osten = +X, Norden = -Z, oben = +Y).
func celestial_direction(hour: float, decl_deg: float) -> Vector3:
	var lat := deg_to_rad(latitude_deg)
	var d := deg_to_rad(decl_deg)
	var h := (hour - 12.0) / 24.0 * TAU
	var east := -cos(d) * sin(h)
	var north := sin(d) * cos(lat) - cos(d) * cos(h) * sin(lat)
	var up := sin(d) * sin(lat) + cos(d) * cos(h) * cos(lat)
	return Vector3(east, up, -north).normalized()


func _sample_keys(alt: float) -> Dictionary:
	var a: Dictionary = SKY_KEYS[0]
	var b: Dictionary = SKY_KEYS[SKY_KEYS.size() - 1]
	for i in range(SKY_KEYS.size() - 1):
		if alt >= SKY_KEYS[i]["alt"] and alt <= SKY_KEYS[i + 1]["alt"]:
			a = SKY_KEYS[i]
			b = SKY_KEYS[i + 1]
			break
	var span: float = b["alt"] - a["alt"]
	var t := 0.0 if span <= 0.0 else clampf((alt - a["alt"]) / span, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var out := {}
	for key in a:
		if key == "alt":
			continue
		var va = a[key]
		var vb = b[key]
		if va is Color:
			out[key] = (va as Color).lerp(vb, t)
		else:
			out[key] = lerpf(va, vb, t)
	return out


func _sun_color(alt: float) -> Color:
	var warm := Color(1.0, 0.45, 0.22)
	var golden := Color(1.0, 0.70, 0.42)
	var soft := Color(1.0, 0.88, 0.72)
	var noon := Color(1.0, 0.965, 0.91)
	if alt < 4.0:
		return warm.lerp(golden, clampf(alt / 4.0, 0.0, 1.0))
	if alt < 14.0:
		return golden.lerp(soft, (alt - 4.0) / 10.0)
	return soft.lerp(noon, clampf((alt - 14.0) / 22.0, 0.0, 1.0))


var _sky_timer := 0.0


func _update(delta: float) -> void:
	_cloud_time += delta
	_sky_timer -= delta
	var update_sky := _sky_timer <= 0.0 or delta == 0.0
	if update_sky:
		_sky_timer = 0.1
	sun_direction = celestial_direction(time_of_day, declination_deg)
	var moon_dir := celestial_direction(time_of_day + 12.4, -declination_deg * 0.6)
	sun_altitude = rad_to_deg(asin(clampf(sun_direction.y, -1.0, 1.0)))
	var moon_alt := rad_to_deg(asin(clampf(moon_dir.y, -1.0, 1.0)))
	var k := _sample_keys(sun_altitude)

	# Sonne
	var sun_vis := smoothstep(-0.5, 3.5, sun_altitude)
	var sun_col := _sun_color(sun_altitude)
	sun.light_color = sun_col
	sun.light_energy = sun_vis * lerpf(0.75, 1.45, smoothstep(2.0, 38.0, sun_altitude))
	sun.visible = sun_vis > 0.002
	if sun.visible:
		sun.basis = _light_basis(_above_horizon(sun_direction))

	# Mond (nur nachts nennenswert)
	var moon_vis := smoothstep(-1.0, -8.0, sun_altitude) * smoothstep(0.0, 10.0, moon_alt)
	moon.light_energy = 0.24 * moon_vis
	moon.visible = moon_vis > 0.002
	if moon.visible:
		moon.basis = _light_basis(_above_horizon(moon_dir))

	# Himmel (gedrosselt, s. o.)
	if update_sky:
		_update_sky_material(k, sun_col, moon_dir, moon_alt)
	_update_environment(k, delta)


func _update_sky_material(k: Dictionary, sun_col: Color, moon_dir: Vector3, moon_alt: float) -> void:
	sky_material.set_shader_parameter("sun_direction", sun_direction)
	sky_material.set_shader_parameter("moon_direction", moon_dir)
	sky_material.set_shader_parameter("zenith_color", k["zenith"])
	sky_material.set_shader_parameter("horizon_color", k["horizon"])
	sky_material.set_shader_parameter("ground_color", k["ground"])
	sky_material.set_shader_parameter("glow_color", k["glow_col"])
	sky_material.set_shader_parameter("glow_amount", k["glow"])
	sky_material.set_shader_parameter("sun_color", sun_col)
	sky_material.set_shader_parameter("sun_energy", smoothstep(-4.0, 1.0, sun_altitude))
	sky_material.set_shader_parameter("moon_energy", smoothstep(-3.0, 5.0, moon_alt) * lerpf(0.35, 1.0, smoothstep(2.0, -8.0, sun_altitude)))
	sky_material.set_shader_parameter("star_energy", k["stars"])
	sky_material.set_shader_parameter("cloud_light", k["cl"])
	sky_material.set_shader_parameter("cloud_shade", k["cs"])
	sky_material.set_shader_parameter("cloud_coverage", cloud_coverage)
	sky_material.set_shader_parameter("cloud_time", _cloud_time)


func _update_environment(k: Dictionary, delta: float) -> void:
	# Umgebung
	environment.ambient_light_color = k["amb"]
	environment.ambient_light_energy = k["amb_e"]
	environment.ambient_light_sky_contribution = k["sky_c"]
	environment.tonemap_exposure = k["exposure"]
	environment.adjustment_saturation = k["sat"]
	environment.fog_light_color = (k["horizon"] as Color).lerp(k["zenith"], 0.25)
	environment.fog_light_energy = lerpf(0.6, 1.0, smoothstep(-8.0, 10.0, sun_altitude))

	if character_fill:
		var day_f := smoothstep(-6.0, 10.0, sun_altitude)
		character_fill.light_energy = lerpf(0.16, 0.32, day_f)
		character_fill.light_color = Color(0.72, 0.8, 1.0).lerp(Color(1.0, 0.95, 0.9), day_f)

	# Laternen weich ein-/ausschalten
	var lamp_target := 1.0 if sun_altitude < 3.5 else 0.0
	var new_level := move_toward(lamp_level, lamp_target, delta * 0.6) if delta > 0.0 else lamp_target
	if not is_equal_approx(new_level, lamp_level) or delta == 0.0:
		lamp_level = new_level
		for lamp in _lamps:
			if is_instance_valid(lamp):
				lamp.set_lit(lamp_level)


## Lichtrichtung nie unter den Horizont (Licht von unten erzeugt Schattenfehler/NaN).
func _above_horizon(dir: Vector3) -> Vector3:
	var min_y := sin(deg_to_rad(2.0))
	if dir.y >= min_y:
		return dir
	var flat := Vector2(dir.x, dir.z)
	if flat.length_squared() < 1e-6:
		flat = Vector2(0.0, 1.0)
	flat = flat.normalized() * cos(asin(min_y))
	return Vector3(flat.x, min_y, flat.y)


func _light_basis(dir_to_light: Vector3) -> Basis:
	var up := Vector3.UP if absf(dir_to_light.y) < 0.995 else Vector3.BACK
	return Basis.looking_at(-dir_to_light, up)


func is_night() -> bool:
	return sun_altitude < -4.0


func get_time_string() -> String:
	var total_minutes := int(time_of_day * 60.0)
	return "%02d:%02d" % [total_minutes / 60 % 24, total_minutes % 60]


func get_daytime_name() -> String:
	var h := time_of_day
	if h < 5.0 or h >= 22.0:
		return "Nacht"
	if h < 9.0:
		return "Morgen"
	if h < 12.0:
		return "Vormittag"
	if h < 14.0:
		return "Mittag"
	if h < 18.0:
		return "Nachmittag"
	return "Abend"
