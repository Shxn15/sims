class_name SimBrain
extends Node
## KI für Figuren, die gerade nicht gesteuert werden ("autonom" wie in Sims): Haushaltsmitglieder und die
## Nachbarsfamilie. Sie gehen zur Arbeit (Sonnen-Burger, verdienen dort Geld), spazieren durch den Park,
## die Innenstadt oder über die Palmenpromenade, liegen am Strand, gehen abends nach Hause und schlafen.
## Normale Bewegung kinematisch entlang der Gehwege (PedGraph), Höhe per Strahl auf den Boden.
##
## Treffen (Kontakte-App): Die Figur folgt dem Anführer mit echter Physik (läuft, rennt, schwimmt),
## steigt als Beifahrer mit ins Auto, auf die Yacht oder hinten auf den Jetski und wieder aus.

enum Task { IDLE, WALK, WORK, HOME, FOLLOW, COMING, BOARDING, RIDE, WAIT }

const WALK_SPEED := 1.35
const WORK_PAY_PER_HOUR := 900         ## 9,00 € pro Spielstunde beim autonomen Arbeiten
const FOLLOW_NEAR := 2.2               ## so nah bleibt die Figur beim Anführer stehen
const FOLLOW_RUN := 7.0                ## ab diesem Abstand rennt sie

var player: Player
var world: Node                         ## GameWorld
var task: int = Task.IDLE
var activity := "Steht herum"
var neighbor := false                   ## gehört zur Nachbarsfamilie (eigenes Zuhause, kein Job)
var leader: Player                      ## Anführer beim Treffen
var follow_slot := 0                    ## Position in der Gruppe (für versetztes Folgen)
var _goal := ""
var _path := PackedVector3Array()
var _path_i := 0
var _wait := 1.5
var _work_left := 0.0                   ## verbleibende Arbeitszeit (Spielstunden)
var _pay_acc := 0.0
var _rng := RandomNumberGenerator.new()
var _door: Door
var _door_close_timer := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
# Treffen
var _coming_t := 0.0
var _stuck_t := 0.0
var _last_dist := 0.0
var _board_vehicle: Vehicle
var _board_seat := -1
var _board_t := 0.0


func _ready() -> void:
	_rng.randomize()
	_ray.collision_mask = Game.LAYER_WORLD
	_ray.hit_back_faces = false


## Bewegt sich die Figur gerade mit echter Physik (statt kinematisch)?
func uses_physics() -> bool:
	return task == Task.FOLLOW or task == Task.BOARDING or task == Task.WAIT


func in_meeting() -> bool:
	return leader != null and task in [Task.FOLLOW, Task.COMING, Task.BOARDING, Task.RIDE, Task.WAIT]


func on_control_changed(controlled: bool) -> void:
	if controlled:
		# Spieler übernimmt. War die Figur gerade bei der Arbeit, bleibt sie eingestempelt.
		var was_working := task == Task.WORK
		leader = null
		task = Task.IDLE
		_path.clear()
		player.velocity = Vector3.ZERO
		if was_working and world.restaurant and world.restaurant.contains(player.global_position):
			world.restaurant.call_deferred("clock_in", player)
		elif player.on_shift:
			player.set_on_shift(false)
		if player.in_vehicle() and not player.is_driver():
			player.request_vehicle_exit()
	else:
		task = Task.IDLE
		_wait = _rng.randf_range(2.0, 5.0)
		activity = "Steht herum"
		if player.carrying:
			var item := player.drop_carry()
			item.queue_free()


func _hour() -> float:
	return world.cycle.time_of_day if world and world.cycle else 12.0


func _work_time() -> bool:
	var h := _hour()
	return h >= 8.0 and h < 20.0


func _night() -> bool:
	var h := _hour()
	return h >= 22.0 or h < 6.5


func physics_step(delta: float) -> void:
	if _door_close_timer > 0.0:
		_door_close_timer -= delta
		if _door_close_timer <= 0.0 and _door and is_instance_valid(_door):
			_door.set_open(false)
			_door = null
	player.ai_move = Vector3.ZERO
	player.ai_sprint = false
	match task:
		Task.IDLE:
			player.velocity = Vector3.ZERO
			_wait -= delta
			if _wait <= 0.0:
				_decide()
		Task.WALK:
			_follow_path(delta)
		Task.WORK:
			player.velocity = Vector3.ZERO
			_face(world.restaurant.work_yaw(), delta)
			var hours: float = delta * world.cycle.time_scale * 24.0 / world.cycle.day_length_seconds
			_work_left -= hours
			_pay_acc += hours * WORK_PAY_PER_HOUR
			if _pay_acc >= 1.0:
				var cents := int(_pay_acc)
				_pay_acc -= cents
				player.data.add_money(cents)
				player.data.earned += cents
			if _work_left <= 0.0 or not _work_time():
				player.data.shifts += 1
				player.set_on_shift(false)
				_go_somewhere()
		Task.HOME:
			player.velocity = Vector3.ZERO
			var h := _hour()
			if h >= 7.0 and h < 21.5 and _rng.randf() < delta * 0.05:
				_go_somewhere()
		Task.FOLLOW:
			_step_follow(delta)
		Task.COMING:
			player.velocity = Vector3.ZERO
			_coming_t -= delta
			if _coming_t <= 0.0 and leader:
				if leader.in_vehicle():
					_coming_t = 1.0        # warten, bis der Anführer wieder zu Fuß ist
				else:
					_arrive_near_leader()
		Task.BOARDING:
			_step_boarding(delta)
		Task.RIDE:
			_step_ride()
		Task.WAIT:
			_step_wait(delta)


## Nächstes Ziel aussuchen.
func _decide() -> void:
	var d := player.data
	var rest: Node = world.restaurant
	var near_work: bool = rest != null and player.global_position.distance_to(rest.front_point()) < 40.0
	if not neighbor and d and d.job == Jobs.FASTFOOD and rest and _work_time() and (near_work or _rng.randf() < 0.8):
		if rest.contains(player.global_position):
			_start_work()
		else:
			_start_walk("work", Vector3.ZERO, "Geht zur Arbeit")
		return
	_go_somewhere()


func _go_somewhere() -> void:
	if _night():
		if _in_home():
			_start_home()
		else:
			_start_walk("home", Vector3.ZERO, "Geht nach Hause")
		return
	var roll := _rng.randf()
	var graph: PedGraph = world.npcs.graph
	var rest: Node = world.restaurant
	if neighbor:
		# Familie Sommer bleibt meist im Strandviertel
		if roll < 0.45:
			_start_walk("beach", _beach_target(), "Geht an den Strand")
		elif roll < 0.75:
			_start_walk("promenade", _promenade_target(), "Bummelt über die Palmenpromenade")
		elif roll < 0.88:
			_start_walk("town", graph.random_point_in(_rng, Rect2(-235, 250, 480, 140)), "Spaziert durchs Strandviertel")
		elif _in_home():
			_start_home()
		else:
			_start_walk("home", Vector3.ZERO, "Geht nach Hause")
		return
	if roll < 0.3:
		var target := Vector3(_rng.randf_range(-22.0, 22.0), 0.05, _rng.randf_range(-22.0, 22.0))
		_start_walk("park", target, "Spaziert im Park")
	elif roll < 0.5:
		_start_walk("town", graph.random_point_in(_rng, Rect2(-230, -60, 160, 120)), "Bummelt durch die Innenstadt")
	elif roll < 0.62:
		_start_walk("beach", _beach_target(), "Geht an den Strand")
	elif roll < 0.72:
		_start_walk("promenade", _promenade_target(), "Bummelt über die Palmenpromenade")
	elif roll < 0.84 and rest:
		_start_walk("visit", rest.front_point(), "Schaut beim Sonnen-Burger vorbei")
	elif _in_home():
		_start_home()
	else:
		_start_walk("home", Vector3.ZERO, "Geht nach Hause")


func _beach_target() -> Vector3:
	var x := _rng.randf_range(-120.0, 270.0)
	var z := _rng.randf_range(416.0, 452.0)
	return Vector3(x, world.city.plan.height_at(x, z), z)


func _promenade_target() -> Vector3:
	var x := _rng.randf_range(CityLayout.MALL_X0 + 6.0, CityLayout.MALL_X1 - 6.0)
	var z := (CityLayout.MALL_Z0 + CityLayout.MALL_Z1) * 0.5 + (_rng.randf_range(-11.0, -4.0) if _rng.randf() < 0.5 else _rng.randf_range(4.0, 11.0))
	return Vector3(x, world.city.plan.height_at(x, z) + 0.1, z)


func _start_walk(goal: String, target: Vector3, text: String) -> void:
	_path = _plan_path(goal, target)
	_path_i = 0
	_goal = goal
	activity = text
	task = Task.WALK
	if player.on_shift and goal != "work":
		player.set_on_shift(false)


## Weg zum Ziel: erst aus Gebäuden heraus (durch die Tür), dann über die Gehwege, dann hinein.
func _plan_path(goal: String, target: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var start := player.global_position
	var rest: Node = world.restaurant
	var graph: PedGraph = world.npcs.graph
	if rest and rest.contains(start):
		if goal == "work":
			pts.append(rest.work_spot_ai(player).origin)
			return pts
		pts.append_array(rest.ai_exit_path(start))
	elif _in_home():
		if goal == "home":
			pts.append(_home_inside_point())
			return pts
		pts.append_array(_home_exit_path())
	var from := pts[pts.size() - 1] if not pts.is_empty() else start
	match goal:
		"work":
			pts.append_array(graph.route(from, rest.front_point()))
			pts.append_array(rest.ai_enter_path(player))
		"home":
			pts.append_array(graph.route(from, _home_door_outside()))
			pts.append_array(_home_enter_tail())
		_:
			pts.append_array(graph.route(from, target))
	return pts


func _follow_path(delta: float) -> void:
	if _path_i >= _path.size():
		_arrive()
		return
	var pos := player.global_position
	var target := _path[_path_i]
	var to := Vector3(target.x - pos.x, 0.0, target.z - pos.z)
	var dist := to.length()
	var step := WALK_SPEED * delta
	if dist <= step:
		pos.x = target.x
		pos.z = target.z
		_path_i += 1
	else:
		var dir := to / dist
		pos.x += dir.x * step
		pos.z += dir.z * step
		_face(atan2(-dir.x, -dir.z), delta)
		player.velocity = Vector3(dir.x, 0.0, dir.z) * WALK_SPEED
	pos.y = _ground_y(pos, target.y)
	player.global_position = pos
	_open_doors_nearby(pos)


func _face(yaw: float, delta: float) -> void:
	player.facing_yaw = lerp_angle(player.facing_yaw, yaw, 1.0 - exp(-8.0 * delta))


func _ground_y(pos: Vector3, fallback: float) -> float:
	var space := player.get_world_3d().direct_space_state
	_ray.from = Vector3(pos.x, maxf(pos.y, fallback) + 0.9, pos.z)
	_ray.to = Vector3(pos.x, minf(pos.y, fallback) - 1.6, pos.z)
	var hit := space.intersect_ray(_ray)
	if hit.is_empty():
		return lerpf(pos.y, fallback, 0.2)
	return (hit["position"] as Vector3).y


func _arrive() -> void:
	player.velocity = Vector3.ZERO
	match _goal:
		"work":
			_start_work()
		"home":
			_start_home()
		"park":
			activity = "Genießt den Park"
			task = Task.IDLE
			_wait = _rng.randf_range(8.0, 20.0)
		"town":
			activity = "Schaut sich Schaufenster an"
			task = Task.IDLE
			_wait = _rng.randf_range(6.0, 14.0)
		"visit":
			activity = "Steht vor dem Sonnen-Burger"
			task = Task.IDLE
			_wait = _rng.randf_range(4.0, 9.0)
		"beach":
			activity = "Genießt die Sonne am Strand"
			task = Task.IDLE
			_wait = _rng.randf_range(20.0, 45.0)
			player.facing_yaw = PI      # Blick aufs Meer
		"promenade":
			activity = "Bummelt über die Palmenpromenade"
			task = Task.IDLE
			_wait = _rng.randf_range(8.0, 18.0)
		_:
			activity = "Steht herum"
			task = Task.IDLE
			_wait = _rng.randf_range(1.0, 3.0)


func _start_work() -> void:
	task = Task.WORK
	activity = "Arbeitet beim Sonnen-Burger"
	_work_left = _rng.randf_range(4.0, 7.0)
	var spot: Transform3D = world.restaurant.work_spot_ai(player)
	player.global_position = spot.origin
	player.set_on_shift(true)


func _start_home() -> void:
	task = Task.HOME
	activity = "Schläft zu Hause" if _night() else "Zu Hause"


# ------------------------------------------------------------------ Zuhause

func _home() -> Dictionary:
	var plan: CityPlan = world.city.plan
	return plan.neighbor_home if neighbor else plan.home


func _home_building_index() -> int:
	var plan: CityPlan = world.city.plan
	return plan.buildings.find(_home())


func _in_home() -> bool:
	var idx := _home_building_index()
	return idx >= 0 and world.city.building_at(player.global_position) == idx


func _home_az() -> Vector3:
	var yaw: float = _home()["yaw"]
	return Vector3(sin(yaw), 0, cos(yaw))


func _home_door_outside() -> Vector3:
	return world.city.plan.neighbor_spawn if neighbor else world.city.spawn_position


func _home_inside_point() -> Vector3:
	var h := _home()
	var pos: Vector3 = h["pos"]
	return pos + _home_az() * (float(h["d"]) * 0.22) + Vector3(0, 0.36, 0)


func _home_enter_tail() -> PackedVector3Array:
	var out := PackedVector3Array()
	var door := _home_door()
	if door:
		var c := door.opening_center()
		var az := _home_az()
		var base := Vector3(c.x, c.y - 1.0, c.z)
		out.append(base + az * 0.9)
		out.append(base - az * 1.0)
	out.append(_home_inside_point())
	return out


func _home_exit_path() -> PackedVector3Array:
	var tail := _home_enter_tail()
	var out := PackedVector3Array()
	for i in range(tail.size() - 2, -1, -1):
		out.append(tail[i])
	out.append(_home_door_outside())
	return out


func _home_door() -> Door:
	var idx := _home_building_index()
	for n in get_tree().get_nodes_in_group("doors"):
		var d := n as Door
		if d.building == idx:
			return d
	return null


## Türen beim Durchgehen öffnen und kurz danach wieder schließen.
func _open_doors_nearby(pos: Vector3) -> void:
	if _door_close_timer > 0.0:
		return
	for n in get_tree().get_nodes_in_group("doors"):
		var d := n as Door
		if d.opening_center().distance_to(pos + Vector3.UP) < 1.6:
			if not d.is_open:
				d.set_open(true)
				_door = d
				_door_close_timer = 3.0
			return


# ============================================================================================
# Treffen: folgen, kommen, einsteigen, mitfahren, warten
# ============================================================================================

## Einladung zum Treffen annehmen. Weit weg -> "kommt" (erscheint nach kurzer Zeit in der Nähe).
func join_meeting(p: Player, slot: int) -> void:
	leader = p
	follow_slot = slot
	_path.clear()
	if player.on_shift:
		player.set_on_shift(false)
	if player.carrying:
		var item := player.drop_carry()
		item.queue_free()
	var d := player.global_position.distance_to(p.global_position)
	if d > 70.0 or (_in_home() and d > 25.0):
		task = Task.COMING
		_coming_t = clampf(d / 60.0, 3.0, 9.0)
		activity = "Ist auf dem Weg zu %s" % p.display_name()
	else:
		_start_follow()


func leave_meeting() -> void:
	if player.in_vehicle():
		player.request_vehicle_exit()
	_release_board()
	leader = null
	task = Task.IDLE
	_wait = _rng.randf_range(1.0, 3.0)
	activity = "Verabschiedet sich"
	player.ai_move = Vector3.ZERO
	player.refresh_collider()


func _start_follow() -> void:
	task = Task.FOLLOW
	activity = "Ist mit %s unterwegs" % leader.display_name()
	_stuck_t = 0.0
	_last_dist = INF
	player.refresh_collider()


## Versetzter Platz hinter dem Anführer (je Mitglied etwas anders).
func _follow_target() -> Vector3:
	var back := -leader.facing_vector()
	var side := Vector3(-back.z, 0.0, back.x)
	var lateral := (0.9 if follow_slot % 2 == 0 else -0.9) * (1.0 + float(follow_slot / 2) * 0.6)
	return leader.global_position + back * (1.3 + float(follow_slot / 2) * 0.9) + side * lateral


func _step_follow(delta: float) -> void:
	if leader == null or not is_instance_valid(leader):
		leave_meeting()
		return
	# Anführer steigt in ein Fahrzeug -> mit einsteigen
	if leader.in_vehicle() and leader.is_driver() and leader.vphase >= Player.VPhase.APPROACH:
		_try_board(leader.vehicle)
		return
	var target := _follow_target()
	var to := target - player.global_position
	to.y = 0.0
	var dist := to.length()
	var d_leader := Vector2(leader.global_position.x - player.global_position.x, leader.global_position.z - player.global_position.z).length()
	if d_leader > 70.0:
		# Zu weit weg (z. B. Anführer ist weggefahren/teleportiert) -> nachkommen
		task = Task.COMING
		_coming_t = 2.5
		return
	if dist > FOLLOW_NEAR * 0.6 and d_leader > FOLLOW_NEAR:
		player.ai_move = to / dist
		player.ai_sprint = d_leader > FOLLOW_RUN or leader.sprinting
		# Festgefahren? (kein Fortschritt) -> neben den Anführer stellen
		if dist > _last_dist - 0.02 and player.state == Player.State.NORMAL:
			_stuck_t += delta
		else:
			_stuck_t = maxf(_stuck_t - delta * 2.0, 0.0)
		if _stuck_t > 2.5 and d_leader > 4.0:
			_stuck_t = 0.0
			_arrive_near_leader()
	else:
		player.ai_move = Vector3.ZERO
		var tl := leader.global_position - player.global_position
		if tl.length() > 0.3:
			_face(atan2(-tl.x, -tl.z), delta)
		_stuck_t = 0.0
	_last_dist = dist
	if player.state == Player.State.NORMAL:
		_open_doors_nearby(player.global_position)


## In der Nähe des Anführers auftauchen (auf begehbarem Boden, nicht im Wasser, nicht im Fahrzeug).
func _arrive_near_leader() -> void:
	if leader == null:
		return
	var base := leader.global_position
	var back := -leader.facing_vector()
	var side := Vector3(-back.z, 0.0, back.x)
	var space := player.get_world_3d().direct_space_state
	var best := Vector3.INF
	for c: Vector3 in [back * 3.0 + side * 1.2, back * 3.0 - side * 1.2, side * 2.5, -side * 2.5, back * 5.0, -back * 3.0]:
		var p := base + c
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 6.0, Game.LAYER_WORLD)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var gp: Vector3 = hit["position"]
		if gp.z > CityLayout.QUAY_Z - 8.0 and gp.y < OceanWaves.height(gp.x, gp.z) - 0.6:
			continue
		if absf(gp.y - base.y) > 2.0:
			continue
		best = gp
		break
	if best == Vector3.INF:
		best = base + back * 1.5
	player.teleport(best + Vector3.UP * 0.05, leader.facing_yaw)
	_start_follow()


func _try_board(v: Vehicle) -> void:
	if v == null or not is_instance_valid(v):
		return
	var seat := v.free_passenger_seat()
	if seat < 0:
		task = Task.WAIT
		activity = "Wartet (kein Platz mehr)"
		if world and world.hud:
			world.hud.toast("Kein Platz mehr im Fahrzeug – %s wartet hier." % player.display_name(), Color(1.0, 0.9, 0.7))
		return
	v.occupy(seat, player)       # Platz reservieren
	_board_vehicle = v
	_board_seat = seat
	_board_t = 0.0
	_stuck_t = 0.0
	_last_dist = INF
	task = Task.BOARDING
	activity = "Steigt bei %s ein" % leader.display_name()
	player.refresh_collider()


func _release_board() -> void:
	if _board_vehicle and is_instance_valid(_board_vehicle) and not player.in_vehicle():
		_board_vehicle.vacate(player)
	_board_vehicle = null
	_board_seat = -1


func _step_boarding(delta: float) -> void:
	var v := _board_vehicle
	_board_t += delta
	if v == null or not is_instance_valid(v) or leader == null:
		_release_board()
		if leader:
			_start_follow()
		else:
			leave_meeting()
		return
	# Anführer ist wieder ausgestiegen oder schon losgefahren -> abbrechen
	if not leader.in_vehicle() or leader.vehicle != v or absf(v.forward_speed) > 4.0:
		_release_board()
		if leader.in_vehicle():
			task = Task.WAIT
			activity = "Ist zurückgeblieben"
		else:
			_start_follow()
		return
	var target := v.seat_stand_point(_board_seat)
	if v is Boat:
		(v as Boat).boarding_from = player.global_position
		target = v.seat_stand_point(_board_seat)
	var to := target - player.global_position
	to.y = 0.0
	var dist := to.length()
	# kein Fortschritt (z. B. Fahrzeug im Weg) -> trotzdem einsteigen
	if dist > _last_dist - 0.01:
		_stuck_t += delta
	else:
		_stuck_t = 0.0
	_last_dist = dist
	if dist < 2.6 or _board_t > 7.0 or _stuck_t > 1.0 or (v is Boat and dist < 4.5):
		player.ai_move = Vector3.ZERO
		player.enter_vehicle(v, _board_seat, true)
		_board_vehicle = null
		task = Task.RIDE
		activity = "Fährt mit %s mit" % leader.display_name()
		return
	player.ai_move = to / maxf(dist, 0.001)
	player.ai_sprint = dist > 5.0


func _step_ride() -> void:
	if not player.in_vehicle():
		# ausgestiegen -> weiter folgen
		if leader:
			_start_follow()
		else:
			task = Task.IDLE
		return
	if leader == null or not is_instance_valid(leader) or not leader.in_vehicle() or leader.vehicle != player.vehicle or leader.wants_exit():
		if player.vphase == Player.VPhase.DRIVE:
			player.request_vehicle_exit()


func _step_wait(delta: float) -> void:
	if leader == null or not is_instance_valid(leader):
		leave_meeting()
		return
	player.ai_move = Vector3.ZERO
	if not leader.in_vehicle():
		var d := leader.global_position.distance_to(player.global_position)
		if d < 40.0:
			_start_follow()
		else:
			task = Task.COMING
			_coming_t = clampf(d / 60.0, 2.0, 8.0)
			activity = "Ist auf dem Weg zu %s" % leader.display_name()
	elif leader.is_driver() and absf(leader.vehicle.forward_speed) < 0.5 and leader.vehicle.free_passenger_seat() >= 0 \
			and leader.vehicle.global_position.distance_to(player.global_position) < 25.0:
		_try_board(leader.vehicle)
