class_name GameWorld
extends Node3D
## Die eigentliche Spielszene: Stadt, Tag/Nacht-Zyklus, Spieler, Kamera, HUD, Pausemenü.

signal back_to_menu

var start_hour := 9.0
## Optional vorab (z. B. im Hintergrund) erzeugte Stadtdaten
var city_plan: CityPlan
var city_geometry: CityGeometry
var city: CityBuilder
var cycle: DayNightCycle
var player: Player
var camera_rig: CameraRig
var vehicles: VehicleManager
var npcs: NpcManager
var nav: Navigation
var world_map: WorldMap
var _map_renderer: MapRenderer
var hud: HUD
var pause_menu: PauseMenu
var _time_lapse := false


func _ready() -> void:
	city = CityBuilder.new()
	city.name = "Stadt"
	city.plan = city_plan
	city.geo = city_geometry
	add_child(city)

	cycle = DayNightCycle.new()
	cycle.name = "DayNightCycle"
	cycle.start_hour = start_hour
	add_child(cycle)
	city.register_lamps(cycle)

	player = Player.new()
	player.name = "Player"
	player.gender = Game.selected_gender
	player.spawn_position = city.spawn_position
	player.spawn_yaw = city.spawn_yaw
	player.position = city.spawn_position
	player.facing_yaw = city.spawn_yaw
	add_child(player)
	city.player = player

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	player.camera_rig = camera_rig
	camera_rig.set_target(player)
	cycle.character_fill = camera_rig.fill_light

	vehicles = VehicleManager.new()
	vehicles.name = "Autos"
	vehicles.player = player
	vehicles.camera_rig = camera_rig
	add_child(vehicles)
	vehicles.spawn_from_plan(city.plan)

	npcs = NpcManager.new()
	npcs.name = "Fussgaenger"
	npcs.player = player
	npcs.camera_rig = camera_rig
	add_child(npcs)
	npcs.setup(city.plan.net, 42)

	hud = HUD.new()
	add_child(hud)
	hud.setup(player, cycle)

	pause_menu = PauseMenu.new()
	pause_menu.camera_rig = camera_rig
	add_child(pause_menu)
	pause_menu.quit_to_menu.connect(func() -> void: back_to_menu.emit())

	# Navigation, Karte und Minimap
	nav = Navigation.new()
	nav.name = "Navigation"
	nav.net = city.plan.net
	nav.plan = city.plan
	nav.player = player
	add_child(nav)
	nav.arrived.connect(func() -> void: hud.toast("Ziel erreicht!", Color(0.7, 1.0, 0.75)))
	var home_pos: Vector3 = city.plan.home.get("pos", Vector3.ZERO)
	hud.minimap.nav = nav
	hud.minimap.camera_rig = camera_rig
	hud.minimap.home_pos = home_pos
	world_map = WorldMap.new()
	world_map.nav = nav
	world_map.player = player
	world_map.camera_rig = camera_rig
	world_map.home_pos = home_pos
	add_child(world_map)
	_map_renderer = MapRenderer.new()
	_map_renderer.name = "KartenRenderer"
	add_child(_map_renderer)
	_map_renderer.map_ready.connect(_on_map_ready)
	_map_renderer.setup(city.plan)


func _on_map_ready(tex: Texture2D) -> void:
	hud.minimap.map_texture = tex
	world_map.map_texture = tex
	_map_renderer.queue_free()
	_map_renderer = null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("time_skip"):
		if Input.is_key_pressed(KEY_SHIFT):
			_time_lapse = not _time_lapse
			cycle.time_scale = 30.0 if _time_lapse else 1.0
			hud.toast("Zeitraffer %s" % ("an" if _time_lapse else "aus"))
		else:
			cycle.skip_hours(1.0)
			hud.toast("Zeit vorgespult: %s Uhr" % cycle.get_time_string())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("respawn"):
		player.respawn()
		get_viewport().set_input_as_handled()
