extends Node
## Automatisierte Spielmechanik-Tests (simulierte Eingaben).
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn [-- --female]

var world: GameWorld
var player: Player
var rig: CameraRig
var results: Array = []
var _all_actions := ["move_forward", "move_back", "move_left", "move_right", "jump", "crouch", "sprint"]


func _ready() -> void:
	Game.selected_gender = Game.Gender.FEMALE if "--female" in OS.get_cmdline_user_args() else Game.Gender.MALE
	world = GameWorld.new()
	add_child(world)
	player = world.player
	rig = world.camera_rig
	_run.call_deferred()


func _run() -> void:
	await _frames(10)
	await test_walk()
	await test_sprint_stamina()
	await test_jump()
	await test_crouch()
	await test_mantle()
	await test_jump_grab_auto_climb()
	await test_high_hang_climb()
	await test_hang_shimmy_drop()
	await test_stairs()
	await test_slopes()
	await test_fall_damage()
	await test_camera_buttons()
	await test_day_night()
	var failed := 0
	for r in results:
		if not r[1]:
			failed += 1
	print("\n==== %d/%d Tests bestanden ====" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)


# ------------------------------------------------------------------ Hilfen

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _release_all() -> void:
	for a in _all_actions:
		Input.action_release(a)


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _check(test_name: String, ok: bool, info := "") -> void:
	results.append([test_name, ok, info])
	print(("PASS  " if ok else "FAIL  ") + test_name + ("   (" + info + ")" if info != "" else ""))


func _reset(pos: Vector3, yaw := 0.0) -> void:
	_release_all()
	player.teleport(pos, yaw)
	player.health = player.max_health
	player.stamina = player.max_stamina
	await _frames(8)


func _wait_state(state: int, max_frames: int) -> bool:
	for i in range(max_frames):
		if player.state == state:
			return true
		await get_tree().physics_frame
	return player.state == state


func _fmt(v: Vector3) -> String:
	return "(%.2f, %.2f, %.2f)" % [v.x, v.y, v.z]


# ------------------------------------------------------------------ Tests

func test_walk() -> void:
	await _reset(Vector3(0, 0, 14))
	var start := player.global_position
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	var moved := start.z - player.global_position.z
	_check("Laufen vorwärts (W)", moved > 2.0 and player.is_on_floor(), "%.2f m in 1 s" % moved)
	await _reset(Vector3(0, 0, 14))
	Input.action_press("move_right")
	await _frames(40)
	Input.action_release("move_right")
	var yaw_ok := absf(wrapf(player.facing_yaw + PI * 0.5, -PI, PI)) < 0.3
	_check("Seitwärts (D) dreht Figur nach rechts", player.global_position.x > 1.0 and yaw_ok, "x=%.2f yaw=%.2f" % [player.global_position.x, player.facing_yaw])


func test_sprint_stamina() -> void:
	await _reset(Vector3(0, 0, 20), PI * 0.5)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _frames(90)
	var speed := Vector3(player.velocity.x, 0, player.velocity.z).length()
	var st := player.stamina
	_check("Sprinten ist schneller", speed > 6.0, "%.2f m/s" % speed)
	_check("Ausdauer sinkt beim Sprinten", st < 80.0, "Ausdauer %.1f" % st)
	await _frames(240)
	_check("Erschöpft bei 0 Ausdauer", player.exhausted and not player.sprinting, "Ausdauer %.1f" % player.stamina)
	_release_all()
	await _frames(180)
	_check("Ausdauer lädt sich wieder auf", player.stamina > 40.0 and not player.exhausted, "Ausdauer %.1f" % player.stamina)


func test_jump() -> void:
	await _reset(Vector3(0, 0, 14))
	var y0 := player.global_position.y
	var max_y := y0
	await _tap("jump")
	for i in range(70):
		max_y = maxf(max_y, player.global_position.y)
		await get_tree().physics_frame
	_check("Springen (Leertaste)", max_y - y0 > 0.8, "Sprunghöhe %.2f m" % (max_y - y0))
	_check("Landet wieder am Boden", player.is_on_floor())


func test_crouch() -> void:
	await _reset(Vector3(0, 0, 14))
	await _tap("crouch")
	await _frames(20)
	var h := (player.get_node("Collider").shape as CapsuleShape3D).height
	_check("Ducken (C) verkleinert Kollision", player.crouching and h < 1.3, "Höhe %.2f" % h)
	Input.action_press("move_forward")
	await _frames(60)
	Input.action_release("move_forward")
	var spd := player.global_position.z
	_check("Geduckt laufen ist langsam", spd > 12.0, "z=%.2f" % spd)
	await _tap("crouch")
	await _frames(20)
	_check("Aufstehen (C erneut)", not player.crouching)


func test_mantle() -> void:
	# 1,0-m-Kiste bei x=-6, Vorderseite z=-2.8
	await _reset(Vector3(-6, 0, -2.25))
	await _tap("jump")
	var started := player.state == Player.State.MANTLE or await _wait_state(Player.State.MANTLE, 5)
	await _wait_state(Player.State.NORMAL, 90)
	await _frames(10)
	var p := player.global_position
	_check("Überklettern 1,0 m (Mantle)", started and absf(p.y - 1.0) < 0.08 and p.z < -2.8, "Pos " + _fmt(p))


func test_jump_grab_auto_climb() -> void:
	# 2,0-m-Kiste bei x=2
	await _reset(Vector3(2, 0, -2.2))
	await _tap("jump")
	var grabbed := await _wait_state(Player.State.JUMP_GRAB, 4)
	var climbed := await _wait_state(Player.State.CLIMB_UP, 60)
	await _wait_state(Player.State.NORMAL, 120)
	await _frames(10)
	var p := player.global_position
	_check("Kante greifen + hochziehen 2,0 m", grabbed and climbed and absf(p.y - 2.0) < 0.08, "Pos " + _fmt(p))


func test_high_hang_climb() -> void:
	# 2,5-m-Kiste bei x=6: echtes Hängen, dann mit W hochziehen
	await _reset(Vector3(6, 0, -2.2))
	await _tap("jump")
	var hanging := await _wait_state(Player.State.HANG, 40)
	await _frames(20)
	var feet_y := player.global_position.y
	_check("Hängt an 2,5-m-Kante (Füße in der Luft)", hanging and feet_y > 0.3, "Füße bei %.2f m" % feet_y)
	Input.action_press("move_forward")
	var climbing := await _wait_state(Player.State.CLIMB_UP, 30)
	await _wait_state(Player.State.NORMAL, 120)
	Input.action_release("move_forward")
	await _frames(5)
	var p := player.global_position
	_check("Hochziehen mit W (2,5 m)", climbing and absf(p.y - 2.5) < 0.1, "Pos " + _fmt(p))


func test_hang_shimmy_drop() -> void:
	# Hangelwand: Vorderseite z=-16.55, Oberkante 2.6 m, x von 3 bis 15
	await _reset(Vector3(9, 0, -15.95))
	await _tap("jump")
	var hanging := await _wait_state(Player.State.HANG, 40)
	await _frames(15)
	_check("Hängt an der Hangelwand", hanging, "Zustand " + player.get_state_name())
	var x0 := player.global_position.x
	Input.action_press("move_right")
	await _frames(70)
	Input.action_release("move_right")
	var dx := player.global_position.x - x0
	_check("Hangeln nach rechts (D)", dx > 0.8 and player.state == Player.State.HANG, "dx=%.2f" % dx)
	Input.action_press("move_left")
	await _frames(40)
	Input.action_release("move_left")
	_check("Hangeln nach links (A)", player.global_position.x < x0 + dx - 0.4, "x=%.2f" % player.global_position.x)
	await _tap("crouch")
	await _frames(60)
	_check("Loslassen (C/S) und landen", player.state == Player.State.NORMAL and player.is_on_floor(), "Zustand " + player.get_state_name())
	player.crouching = false
	# Hangeln bis ans Ende: muss stoppen
	await _reset(Vector3(14.2, 0, -15.95))
	await _tap("jump")
	await _wait_state(Player.State.HANG, 40)
	Input.action_press("move_right")
	await _frames(150)
	Input.action_release("move_right")
	_check("Hangeln stoppt am Wandende", player.state == Player.State.HANG and player.global_position.x < 15.2, "x=%.2f" % player.global_position.x)
	Input.action_press("move_forward")
	await _wait_state(Player.State.NORMAL, 150)
	Input.action_release("move_forward")
	await _frames(5)
	_check("Auf die Wand hochziehen", absf(player.global_position.y - 2.6) < 0.1, "Pos " + _fmt(player.global_position))


func test_stairs() -> void:
	await _reset(Vector3(12.6, 0, 0), -PI * 0.5)
	Input.action_press("move_forward")
	await _frames(170)
	Input.action_release("move_forward")
	await _frames(10)
	var p := player.global_position
	_check("Treppe hochlaufen (10 Stufen)", p.y > 1.9 and p.x > 18.0, "Pos " + _fmt(p))
	# weiter über die Rampe nach unten
	Input.action_press("move_forward")
	await _frames(220)
	Input.action_release("move_forward")
	await _frames(10)
	p = player.global_position
	_check("Rampe hinunterlaufen", p.y < 0.2 and p.x > 26.0, "Pos " + _fmt(p))


func test_slopes() -> void:
	# 30°-Rampe bei x=-23 (steigt nach -Z), 50°-Rampe bei x=-27
	await _reset(Vector3(-23, 0, 9.0))
	Input.action_press("move_forward")
	await _frames(150)
	Input.action_release("move_forward")
	var y30 := player.global_position.y
	_check("30°-Schräge begehbar", y30 > 2.0, "Höhe %.2f" % y30)
	await _reset(Vector3(-27, 0, 8.2))
	Input.action_press("move_forward")
	await _frames(150)
	Input.action_release("move_forward")
	await _frames(30)
	var y50 := player.global_position.y
	_check("50°-Schräge zu steil (rutscht ab)", y50 < 1.5, "Höhe %.2f" % y50)


func test_fall_damage() -> void:
	await _reset(Vector3(0, 9.5, 10))
	await _frames(90)
	var hp := player.health
	_check("Fallschaden aus 9,5 m", hp < 75.0 and hp > 0.0, "Leben %.1f" % hp)
	await _frames(60)
	await _reset(Vector3(0, 0, 14))
	player.health = 30.0
	await _frames(int(60 * 7.5))
	_check("Leben regeneriert langsam", player.health > 30.0, "Leben %.1f" % player.health)
	player.take_damage(500.0)
	_check("Ohnmacht bei 0 Leben", player.state == Player.State.DEAD)
	await _frames(200)
	_check("Respawn mit vollem Leben", player.state == Player.State.NORMAL and player.health == player.max_health)


func test_camera_buttons() -> void:
	await _reset(Vector3(0, 0, 14))
	var move0 := rig.get_move_yaw()
	rig.set_button(true, true)
	rig.rotate_by(Vector2(400, 0))
	var yaw_after := rig.yaw
	_check("Linksklick: Kamera dreht", absf(wrapf(yaw_after - move0, -PI, PI)) > 0.5, "yaw %.2f" % yaw_after)
	_check("Linksklick: Laufrichtung bleibt", absf(wrapf(rig.get_move_yaw() - move0, -PI, PI)) < 0.01)
	rig.set_button(true, false)
	await _frames(2)
	_check("Linksklick losgelassen (Stand): Richtung = Kamera", absf(wrapf(rig.get_move_yaw() - rig.yaw, -PI, PI)) < 0.01)
	rig.set_button(false, true)
	rig.rotate_by(Vector2(-300, 0))
	_check("Rechtsklick: Laufrichtung folgt Kamera", absf(wrapf(rig.get_move_yaw() - rig.yaw, -PI, PI)) < 0.01)
	await _frames(30)
	_check("Rechtsklick: Figur dreht sich zur Kamerarichtung", absf(wrapf(player.facing_yaw - rig.yaw, -PI, PI)) < 0.15, "facing %.2f cam %.2f" % [player.facing_yaw, rig.yaw])
	rig.set_button(false, false)
	# Laufen mit Linksklick-Orbit: Richtung bleibt, danach schwenkt die Kamera zurück
	var dir_yaw := rig.get_move_yaw()
	Input.action_press("move_forward")
	rig.set_button(true, true)
	rig.rotate_by(Vector2(500, 0))
	await _frames(30)
	_check("Laufen + Linksklick: Laufrichtung unverändert", absf(wrapf(rig.get_move_yaw() - dir_yaw, -PI, PI)) < 0.01)
	rig.set_button(true, false)
	await _frames(60)
	Input.action_release("move_forward")
	_check("Kamera schwenkt hinter die Laufrichtung zurück", absf(wrapf(rig.yaw - dir_yaw, -PI, PI)) < 0.05, "yaw %.2f soll %.2f" % [rig.yaw, dir_yaw])
	rig.release_mouse()


func test_day_night() -> void:
	var c := world.cycle
	var t0 := c.time_of_day
	await _frames(60)
	var per_sec := c.time_of_day - t0
	_check("Tag dauert 10 Minuten (2,4 h pro Minute)", absf(per_sec - 24.0 / 600.0) < 0.004, "%.4f h/s" % per_sec)
	c.time_of_day = 23.0
	c.skip_hours(0.0)
	await _frames(2)
	_check("Nachts: Mondlicht an, Sonne aus", c.moon.visible and not c.sun.visible and c.lamp_level > 0.9)
	c.time_of_day = 12.0
	c.skip_hours(0.0)
	await _frames(2)
	_check("Mittags: Sonne hoch, Uhrzeit-Text", c.sun_altitude > 50.0 and c.get_time_string() == "12:00", c.get_time_string())
