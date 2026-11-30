class_name SimBrain
extends Node
## KI für Figuren des Haushalts, die gerade nicht gesteuert werden ("autonom" wie in Sims):
## Sie gehen zur Arbeit (Sonnen-Burger, verdienen dort Geld), spazieren durch den Park oder die
## Innenstadt, gehen abends nach Hause und schlafen. Man kann sie in der Stadt treffen.
## Bewegung kinematisch entlang der Gehwege (PedGraph), Höhe per Strahl auf den Boden.

enum Task { IDLE, WALK, WORK, HOME }

const WALK_SPEED := 1.35
const WORK_PAY_PER_HOUR := 900         ## 9,00 € pro Spielstunde beim autonomen Arbeiten

var player: Player
var world: Node                         ## GameWorld
var task: int = Task.IDLE
var activity := "Steht herum"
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


func _ready() -> void:
	_rng.randomize()
	_ray.collision_mask = Game.LAYER_WORLD
	_ray.hit_back_faces = false


func on_control_changed(controlled: bool) -> void:
	if controlled:
		# Spieler übernimmt. War die Figur gerade bei der Arbeit, bleibt sie eingestempelt.
		var was_working := task == Task.WORK
		task = Task.IDLE
		_path.clear()
		player.velocity = Vector3.ZERO
		if was_working and world.restaurant and world.restaurant.contains(player.global_position):
			world.restaurant.call_deferred("clock_in", player)
		elif player.on_shift:
			player.set_on_shift(false)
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
	match task:
		Task.IDLE:
			player.velocity = Vector3.ZERO
			_wait -= delta
			if _wait <= 0.0:
				_decide()
		Task.WALK:
			_follow(delta)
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


## Nächstes Ziel aussuchen.
func _decide() -> void:
	var d := player.data
	var rest: Node = world.restaurant
	if d and d.job == Jobs.FASTFOOD and rest and _work_time() and _rng.randf() < 0.75:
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
	if roll < 0.4:
		var target := Vector3(_rng.randf_range(-22.0, 22.0), 0.05, _rng.randf_range(-22.0, 22.0))
		_start_walk("park", target, "Spaziert im Park")
	elif roll < 0.68:
		_start_walk("town", graph.random_point_in(_rng, Rect2(-230, -60, 160, 120)), "Bummelt durch die Innenstadt")
	elif roll < 0.82 and rest:
		_start_walk("visit", rest.front_point(), "Schaut beim Sonnen-Burger vorbei")
	elif _in_home():
		_start_home()
	else:
		_start_walk("home", Vector3.ZERO, "Geht nach Hause")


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


func _follow(delta: float) -> void:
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

func _home_building_index() -> int:
	var plan: CityPlan = world.city.plan
	return plan.buildings.find(plan.home)


func _in_home() -> bool:
	var idx := _home_building_index()
	return idx >= 0 and world.city.building_at(player.global_position) == idx


func _home_az() -> Vector3:
	var yaw: float = world.city.plan.home["yaw"]
	return Vector3(sin(yaw), 0, cos(yaw))


func _home_door_outside() -> Vector3:
	return world.city.spawn_position


func _home_inside_point() -> Vector3:
	var h: Dictionary = world.city.plan.home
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
