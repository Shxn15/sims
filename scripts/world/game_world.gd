class_name GameWorld
extends Node3D
## Die eigentliche Spielszene: Testwelt, Tag/Nacht-Zyklus, Spieler, Kamera, HUD, Pausemenü.

signal back_to_menu

var start_hour := 9.0
var level: TestLevel
var cycle: DayNightCycle
var player: Player
var camera_rig: CameraRig
var hud: HUD
var pause_menu: PauseMenu
var _time_lapse := false


func _ready() -> void:
	level = TestLevel.new()
	level.name = "TestLevel"
	add_child(level)

	cycle = DayNightCycle.new()
	cycle.name = "DayNightCycle"
	cycle.start_hour = start_hour
	add_child(cycle)
	level.register_lamps(cycle)

	player = Player.new()
	player.name = "Player"
	player.gender = Game.selected_gender
	player.spawn_position = level.spawn_position
	player.spawn_yaw = level.spawn_yaw
	player.position = level.spawn_position
	player.facing_yaw = level.spawn_yaw
	add_child(player)

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	player.camera_rig = camera_rig
	camera_rig.set_target(player)
	cycle.character_fill = camera_rig.fill_light

	hud = HUD.new()
	add_child(hud)
	hud.setup(player, cycle)

	pause_menu = PauseMenu.new()
	pause_menu.camera_rig = camera_rig
	add_child(pause_menu)
	pause_menu.quit_to_menu.connect(func() -> void: back_to_menu.emit())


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
