extends Node
## Erstellt Screenshots typischer Spielsituationen (nur für Entwicklung, braucht Rendering).
## Aufruf: xvfb-run godot --path . --fixed-fps 30 res://tests/showcase.tscn -- --out=DIR [--female] [--only=a,b]

var out_dir := "res://tests/output"
var only: PackedStringArray = []
var world: GameWorld
var player: Player
var rig: CameraRig


func _ready() -> void:
	var female := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.substr(6)
		elif arg == "--female":
			female = true
		elif arg.begins_with("--only="):
			only = arg.substr(7).split(",")
	DirAccess.make_dir_recursive_absolute(out_dir)
	Engine.physics_ticks_per_second = 120
	Engine.max_physics_steps_per_frame = 16
	Game.selected_gender = Game.Gender.FEMALE if female else Game.Gender.MALE
	if _want("menu"):
		await _menu_shot()
	world = GameWorld.new()
	world.start_hour = 10.0
	add_child(world)
	player = world.player
	rig = world.camera_rig
	world.cycle.time_scale = 0.0
	world.hud._help_timer = 0.01
	_run.call_deferred()


func _want(shot: String) -> bool:
	return only.is_empty() or shot in only


func _sim(seconds: float) -> void:
	var frames := int(ceil(seconds * Engine.physics_ticks_per_second))
	for i in range(frames):
		await get_tree().physics_frame


func _shot(shot_name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var suffix := "_f" if Game.selected_gender == Game.Gender.FEMALE else "_m"
	var path := "%s/%s%s.png" % [out_dir, shot_name, suffix]
	img.save_png(path)
	print("saved ", path)


func _cam(yaw_offset: float, pitch_deg: float, dist: float) -> void:
	rig.yaw = player.facing_yaw + yaw_offset
	rig.pitch = deg_to_rad(pitch_deg)
	rig._zoom = dist
	rig._zoom_smooth = dist
	rig._cam_dist = dist


func _place(pos: Vector3, yaw: float) -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "jump", "crouch", "sprint"]:
		Input.action_release(a)
	player.teleport(pos, yaw)
	await _sim(0.3)


func _menu_shot() -> void:
	var menu := CharacterSelect.new()
	add_child(menu)
	menu.hovered = 1 if Game.selected_gender == Game.Gender.FEMALE else 0
	for i in range(40):
		await get_tree().physics_frame
	await _shot("menu")
	menu.queue_free()
	await get_tree().process_frame


func _run() -> void:
	await _sim(0.5)
	if _want("spawn"):
		await _place(Vector3(0, 0, 14), 0.0)
		rig.snap_behind(0.0)
		await _sim(0.6)
		await _shot("spawn")
	if _want("face"):
		await _place(Vector3(3, 0, 20), 0.0)
		_cam(PI, -4.0, 1.5)
		await _sim(0.8)
		await _shot("face")
	if _want("walk"):
		await _place(Vector3(0, 0, 22), PI * 0.5)
		Input.action_press("move_forward")
		await _sim(1.2)
		_cam(-PI * 0.5 + 0.35, -6.0, 3.2)
		await _sim(0.05)
		await _shot("walk")
		Input.action_press("sprint")
		await _sim(1.0)
		_cam(-PI * 0.5 + 0.35, -6.0, 3.6)
		await _sim(0.05)
		await _shot("sprint")
		Input.action_release("sprint")
		Input.action_release("move_forward")
	if _want("crouch"):
		await _place(Vector3(0, 0, 22), PI * 0.5)
		Input.action_press("crouch")
		await _sim(0.1)
		Input.action_release("crouch")
		Input.action_press("move_forward")
		await _sim(1.0)
		_cam(-PI * 0.5 + 0.4, -8.0, 3.0)
		await _sim(0.05)
		await _shot("crouch")
		Input.action_release("move_forward")
		Input.action_press("crouch")
		await _sim(0.1)
		Input.action_release("crouch")
	if _want("jump"):
		await _place(Vector3(0, 0, 22), PI * 0.5)
		Input.action_press("move_forward")
		await _sim(0.6)
		Input.action_press("jump")
		await _sim(0.22)
		Input.action_release("jump")
		_cam(-PI * 0.5 + 0.3, -4.0, 3.4)
		await _sim(0.02)
		await _shot("jump")
		Input.action_release("move_forward")
	if _want("hang"):
		await _place(Vector3(9, 0, -15.95), 0.0)
		Input.action_press("jump")
		await _sim(0.1)
		Input.action_release("jump")
		await _sim(0.8)
		_cam(0.75, -2.0, 3.2)
		await _sim(0.1)
		await _shot("hang")
		Input.action_press("move_forward")
		await _sim(0.15 + 0.45 * 0.62 * 1.0)
		_cam(1.0, -6.0, 3.2)
		await _sim(0.02)
		await _shot("climb")
		await _sim(0.25)
		await _shot("climb2")
		Input.action_release("move_forward")
	if _want("mantle"):
		await _place(Vector3(-6, 0, -2.25), 0.0)
		Input.action_press("jump")
		await _sim(0.05)
		Input.action_release("jump")
		await _sim(0.2)
		_cam(1.2, -5.0, 3.0)
		await _sim(0.01)
		await _shot("mantle")
	if _want("sunset"):
		world.cycle.time_of_day = 18.9
		world.cycle.skip_hours(0.0)
		await _place(Vector3(2, 0, 16), 0.15)
		rig.snap_behind(0.15)
		_cam(0.0, -12.0, 4.5)
		await _sim(1.0)
		await _shot("sunset")
	if _want("night"):
		world.cycle.time_of_day = 22.0
		world.cycle.skip_hours(0.0)
		await _place(Vector3(-2.5, 0, 9.5), 2.4)
		_cam(PI + 0.4, -10.0, 3.8)
		await _sim(1.2)
		await _shot("night")
	get_tree().quit()
