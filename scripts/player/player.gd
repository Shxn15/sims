class_name Player
extends CharacterBody3D
## Steuerbarer Charakter: Laufen, Sprinten (Ausdauer), Springen, Ducken, Klettern.
## Bewegung ist kamerarelativ. Die Optik (CharacterModel) wird pro Physik-Tick animiert.

signal damaged(amount: float, reason: String)
signal died
signal respawned
signal landed(impact_speed: float)
signal hint_changed(text: String)

enum State { NORMAL, JUMP_GRAB, HANG, CLIMB_UP, MANTLE, DEAD }

@export_group("Bewegung")
@export var walk_speed := 2.7
@export var sprint_speed := 6.6
@export var crouch_speed := 1.45
@export var ground_accel := 15.0
@export var ground_decel := 18.0
@export var air_accel := 5.0
@export var turn_speed := 11.0
@export var gravity := 18.0
@export var jump_height := 1.05
@export var crouch_toggle := true
@export var step_height := 0.36

@export_group("Klettern")
@export var shimmy_speed := 1.1
@export var mantle_max_height := 1.3
@export var hang_wall_offset := 0.24

@export_group("Ausdauer & Leben")
@export var max_stamina := 100.0
@export var sprint_cost := 20.0
@export var stamina_regen := 17.0
@export var stamina_regen_delay := 0.9
@export var exhausted_threshold := 30.0
@export var max_health := 100.0
@export var health_regen := 2.5
@export var health_regen_delay := 6.0
@export var fall_damage_speed := 13.5
@export var fall_damage_factor := 9.0

const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.15

var gender: int = Game.Gender.MALE
var model: CharacterModel
var camera_rig: CameraRig
var state: int = State.NORMAL
var health := 100.0
var stamina := 100.0
var exhausted := false
var sprinting := false
var crouching := false
var facing_yaw := 0.0
var spawn_position := Vector3.ZERO
var spawn_yaw := 0.0
var hint := ""
var radius := 0.32

var _capsule: CapsuleShape3D
var _collider: CollisionShape3D
var _want_crouch := false
var _coyote := 0.0
var _jump_buffer := 0.0
var _stamina_delay := 0.0
var _health_delay := 0.0
var _regrab_timer := 0.0
var _turn_rate := 0.0
var _step_offset := 0.0
var _step_grace := 0.0
var _hint_timer := 0.0
var _dead_timer := 0.0
var _land_slow := 0.0

# Klettern
var _ledge := {}
var _state_t := 0.0
var _grab_from := Vector3.ZERO
var _grab_to := Vector3.ZERO
var _grab_duration := 0.25
var _hang_auto := false
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO
var _climb_duration := 1.0
var _climb_crouch_end := false
var _shimmy_input := 0.0
var _grip := [Vector3.ZERO, Vector3.ZERO]
var _grip_moving := [-1.0, -1.0]
var _grip_from := [Vector3.ZERO, Vector3.ZERO]


func _ready() -> void:
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.LAYER_WORLD | Game.LAYER_PROPS
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.45
	floor_constant_speed = true
	floor_stop_on_slope = true
	safe_margin = 0.01

	model = CharacterModel.new()
	model.name = "Model"
	add_child(model)
	model.build(gender)

	_capsule = CapsuleShape3D.new()
	_capsule.radius = radius
	_collider = CollisionShape3D.new()
	_collider.name = "Collider"
	_collider.shape = _capsule
	add_child(_collider)
	_apply_capsule()

	health = max_health
	stamina = max_stamina
	model.rotation.y = facing_yaw
	model.reset_secondary()


# ============================================================================================
# Hauptschleife
# ============================================================================================

func _physics_process(delta: float) -> void:
	_regrab_timer = maxf(_regrab_timer - delta, 0.0)
	_land_slow = maxf(_land_slow - delta, 0.0)
	match state:
		State.NORMAL:
			_physics_normal(delta)
		State.JUMP_GRAB:
			_physics_jump_grab(delta)
		State.HANG:
			_physics_hang(delta)
		State.CLIMB_UP:
			_physics_climb_up(delta)
		State.MANTLE:
			_physics_mantle(delta)
		State.DEAD:
			_physics_dead(delta)
	_update_stamina(delta)
	_update_health(delta)
	_update_grips(delta)
	_update_model(delta)
	_update_hint(delta)
	if global_position.y < -40.0 and state != State.DEAD:
		respawn()


func _physics_normal(delta: float) -> void:
	var on_floor := is_on_floor() or _step_grace > 0.0
	var dir := get_move_direction()
	var moving := dir.length() > 0.15

	_update_crouch_input(on_floor)
	var want_sprint := Input.is_action_pressed("sprint") and moving and not crouching
	sprinting = want_sprint and not exhausted and stamina > 0.0

	# Blickrichtung
	var target_yaw := facing_yaw
	if moving:
		target_yaw = atan2(-dir.x, -dir.z)
	elif camera_rig and camera_rig.is_steering():
		target_yaw = camera_rig.yaw
	_turn_towards(target_yaw, turn_speed, delta)

	# Springen / Klettern
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = JUMP_BUFFER
	else:
		_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_coyote = COYOTE_TIME if on_floor else maxf(_coyote - delta, 0.0)
	if _jump_buffer > 0.0:
		if on_floor and _try_climb_from_ground(dir):
			return
		if _coyote > 0.0:
			var can_jump := true
			if crouching:
				can_jump = _can_stand()
				if can_jump:
					crouching = false
					_want_crouch = false
					_apply_capsule()
			if can_jump:
				velocity.y = sqrt(2.0 * gravity * jump_height)
				_jump_buffer = 0.0
				_coyote = 0.0
				on_floor = false

	# Horizontale Bewegung
	var target_speed := walk_speed
	if crouching:
		target_speed = crouch_speed
	elif sprinting:
		target_speed = sprint_speed
	if _land_slow > 0.0:
		target_speed *= 0.45
	var h := Vector3(velocity.x, 0.0, velocity.z)
	var target := dir * target_speed
	if on_floor:
		var accel := ground_accel if moving else ground_decel
		h = h.move_toward(target, accel * delta * (1.0 + target_speed * 0.12))
	elif moving:
		h = h.move_toward(target, air_accel * delta * (1.0 + target_speed * 0.1))
	velocity.x = h.x
	velocity.z = h.z

	# Schwerkraft
	if not on_floor:
		velocity.y = maxf(velocity.y - gravity * delta, -45.0)

	if on_floor and velocity.y <= 0.0 and h.length() > 0.2:
		_try_step_up(delta)
	if _step_grace > 0.0:
		_step_grace -= delta
		velocity.y = 0.0
		floor_snap_length = 0.0
	else:
		floor_snap_length = 0.45

	var vy_before := velocity.y
	move_and_slide()
	if _step_grace > 0.0 and is_on_floor():
		_step_grace = 0.0
	if is_on_floor() and not on_floor:
		_on_landed(-vy_before)

	if not is_on_floor() and _regrab_timer <= 0.0 and velocity.y < 2.5:
		_try_air_grab(dir)


# ============================================================================================
# Eingabe & Hilfsfunktionen
# ============================================================================================

## Kamerarelative Bewegungsrichtung (Welt), Länge 0..1.
func get_move_direction() -> Vector3:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if camera_rig and camera_rig.both_buttons_held():
		input.y = -1.0
	if input.length() > 1.0:
		input = input.normalized()
	var yaw := camera_rig.get_move_yaw() if camera_rig else 0.0
	return Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, yaw)


func facing_vector() -> Vector3:
	return Vector3(-sin(facing_yaw), 0.0, -cos(facing_yaw))


func _turn_towards(target_yaw: float, rate: float, delta: float) -> void:
	var prev := facing_yaw
	facing_yaw = lerp_angle(facing_yaw, target_yaw, 1.0 - exp(-rate * delta))
	_turn_rate = wrapf(facing_yaw - prev, -PI, PI) / maxf(delta, 0.0001)


func _update_crouch_input(on_floor: bool) -> void:
	if crouch_toggle:
		if Input.is_action_just_pressed("crouch"):
			_want_crouch = not _want_crouch
	else:
		_want_crouch = Input.is_action_pressed("crouch")
	if Input.is_action_just_pressed("sprint") and _want_crouch:
		_want_crouch = false
	if _want_crouch and not crouching and on_floor:
		crouching = true
		_apply_capsule()
	elif not _want_crouch and crouching and _can_stand():
		crouching = false
		_apply_capsule()


func _apply_capsule() -> void:
	var h := model.crouch_height if crouching else model.stand_height
	_capsule.height = h
	_collider.position = Vector3(0.0, h * 0.5, 0.0)


func _can_stand() -> bool:
	return _capsule_free(global_position, model.stand_height)


func _capsule_free(feet: Vector3, height: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = radius - 0.03
	cap.height = maxf(height - 0.08, cap.radius * 2.0 + 0.01)
	q.shape = cap
	q.transform = Transform3D(Basis(), feet + Vector3(0.0, height * 0.5 + 0.04, 0.0))
	q.collision_mask = Game.LAYER_WORLD | Game.LAYER_PROPS
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _ray(from: Vector3, to: Vector3, mask := Game.LAYER_WORLD) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)


func _ground_height_below(pos: Vector3, max_dist: float) -> float:
	var hit := _ray(pos, pos + Vector3.DOWN * max_dist, Game.LAYER_WORLD | Game.LAYER_PROPS)
	return (hit["position"] as Vector3).y if not hit.is_empty() else -INF


## Treppenstufen bis step_height automatisch hochsteigen.
## Die Stufenhöhe wird per Strahl direkt hinter dem Kontaktpunkt gemessen; danach wird die Figur
## um die volle Höhe angehoben und Schwerkraft/Boden-Snapping kurz ausgesetzt, bis sie auf der Stufe steht.
func _try_step_up(delta: float) -> bool:
	var motion := Vector3(velocity.x, 0.0, velocity.z) * delta
	if motion.length() < 0.0005:
		return false
	var dir := motion.normalized()
	var xf := global_transform
	var col := KinematicCollision3D.new()
	if not test_move(xf, dir * maxf(motion.length(), 0.06), col):
		return false
	if col.get_normal().y > 0.7:
		return false
	if test_move(xf, Vector3.UP * step_height):
		return false
	var contact := col.get_position()
	var probe := Vector3(contact.x, xf.origin.y, contact.z) + dir * 0.06
	var hit := _ray(probe + Vector3.UP * (step_height + 0.05), probe + Vector3.UP * 0.02, Game.LAYER_WORLD | Game.LAYER_PROPS)
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.8:
		return false
	var step_h: float = (hit["position"] as Vector3).y - xf.origin.y
	if step_h < 0.03 or step_h > step_height:
		return false
	var lift := step_h + 0.01
	var raised := xf
	raised.origin.y += lift
	if test_move(raised, Vector3.ZERO):
		return false
	global_position.y += lift
	_step_offset -= lift
	_step_grace = 0.2
	velocity.y = 0.0
	return true


func _on_landed(impact: float) -> void:
	model.trigger_land(impact)
	landed.emit(impact)
	if impact > 11.0:
		_land_slow = 0.25
	if impact > fall_damage_speed:
		take_damage((impact - fall_damage_speed) * fall_damage_factor, "Sturz")


# ============================================================================================
# Klettern
# ============================================================================================

## Sucht eine greifbare Kante vor 'feet' in Richtung 'fwd'.
## Rückgabe {} oder {top_y, edge, normal, height, stand_pos}.
func find_ledge(feet: Vector3, fwd: Vector3, min_h: float, max_h: float, require_space := true) -> Dictionary:
	var f := Vector3(fwd.x, 0.0, fwd.z)
	if f.length_squared() < 0.0001:
		return {}
	f = f.normalized()
	for dist: float in [radius + 0.16, radius + 0.36, radius + 0.58]:
		var top := feet + f * dist + Vector3.UP * (max_h + 0.05)
		var bottom := feet + f * dist + Vector3.UP * (min_h - 0.05)
		var hit := _ray(top, bottom)
		if hit.is_empty():
			continue
		var hit_n: Vector3 = hit["normal"]
		if hit_n.y < 0.75:
			continue
		var top_y: float = (hit["position"] as Vector3).y
		var h := top_y - feet.y
		if h < min_h or h > max_h:
			continue
		# Wandfläche direkt unter der Kante
		var wall_origin := Vector3(feet.x, top_y - 0.1, feet.z) - f * 0.1
		var wall_hit := _ray(wall_origin, wall_origin + f * (dist + 0.6))
		if wall_hit.is_empty():
			continue
		var n: Vector3 = wall_hit["normal"]
		if absf(n.y) > 0.45:
			continue
		n.y = 0.0
		n = n.normalized()
		if f.dot(-n) < 0.5:
			continue
		var wall_pos: Vector3 = wall_hit["position"]
		# Über der Kante muss Platz sein
		var flat_dist := Vector2(wall_pos.x - feet.x, wall_pos.z - feet.z).length()
		var above := Vector3(feet.x, top_y + 0.18, feet.z)
		if not _ray(above, above - n * (flat_dist + 0.35)).is_empty():
			continue
		var edge := Vector3(wall_pos.x, top_y, wall_pos.z)
		var stand := edge - n * (radius + 0.14)
		stand.y = top_y
		if require_space and not _capsule_free(stand, model.crouch_height):
			continue
		return {"top_y": top_y, "edge": edge, "normal": n, "height": h, "stand_pos": stand}
	return {}


func _try_climb_from_ground(dir: Vector3) -> bool:
	var fwd := dir.normalized() if dir.length() > 0.2 else facing_vector()
	var ledge := find_ledge(global_position, fwd, 0.45, model.hang_reach + 0.85)
	if ledge.is_empty():
		return false
	_jump_buffer = 0.0
	if ledge["height"] <= mantle_max_height * model.stand_height / 1.8:
		return _start_mantle(ledge)
	_start_jump_grab(ledge)
	return true


func _try_air_grab(dir: Vector3) -> void:
	var fwd := facing_vector()
	var hvel := Vector3(velocity.x, 0.0, velocity.z)
	var pushing := dir.length() > 0.3 and dir.normalized().dot(fwd) > 0.3
	var moving := hvel.length() > 1.0 and hvel.normalized().dot(fwd) > 0.5
	if not (pushing or moving):
		return
	var reach := model.hang_reach
	var ledge := find_ledge(global_position, fwd, reach - 0.6, reach + 0.25)
	if not ledge.is_empty():
		_start_jump_grab(ledge)


func _hang_position(ledge: Dictionary) -> Vector3:
	var n: Vector3 = ledge["normal"]
	var edge: Vector3 = ledge["edge"]
	var p := edge + n * hang_wall_offset
	p.y = edge.y - model.hang_reach * 0.97
	return p


func _ideal_grips(ledge: Dictionary) -> Array:
	var n: Vector3 = ledge["normal"]
	var right := (-n).cross(Vector3.UP).normalized()
	var base: Vector3 = ledge["edge"] + n * 0.04 - Vector3.UP * 0.035
	return [base - right * model.grip_half_width, base + right * model.grip_half_width]


func _start_jump_grab(ledge: Dictionary) -> void:
	_ledge = ledge
	var hang := _hang_position(ledge)
	var ground_y := _ground_height_below(hang + Vector3.UP * 0.6, 5.0)
	_hang_auto = false
	if hang.y < ground_y + 0.3:
		hang.y = maxf(hang.y, ground_y)
		_hang_auto = true
	_grab_from = global_position
	_grab_to = hang
	_grab_duration = clampf(0.14 + _grab_from.distance_to(_grab_to) * 0.2, 0.16, 0.4)
	_state_t = 0.0
	state = State.JUMP_GRAB
	velocity = Vector3.ZERO
	sprinting = false
	var grips := _ideal_grips(ledge)
	_grip = [grips[0], grips[1]]
	_grip_moving = [-1.0, -1.0]
	if crouching:
		crouching = false
		_want_crouch = false
		_apply_capsule()


func _physics_jump_grab(delta: float) -> void:
	_state_t += delta / _grab_duration
	var t := clampf(_state_t, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - t, 3.0)
	var pos := _grab_from.lerp(_grab_to, e)
	if _grab_to.y > _grab_from.y:
		pos.y += sin(t * PI) * 0.12
	global_position = pos
	var n: Vector3 = _ledge["normal"]
	_turn_towards(atan2(n.x, n.z), 18.0, delta)
	if t >= 1.0:
		state = State.HANG
		_state_t = 0.0


func _physics_hang(delta: float) -> void:
	_state_t += delta
	velocity = Vector3.ZERO
	var n: Vector3 = _ledge["normal"]
	_turn_towards(atan2(n.x, n.z), 18.0, delta)
	var dir := get_move_direction()
	var toward := dir.dot(-n)
	var right := (-n).cross(Vector3.UP).normalized()
	var side := dir.dot(right)
	_shimmy_input = 0.0
	if _hang_auto and _state_t > 0.1:
		_start_climb_up()
		return
	if _state_t > 0.15 and (Input.is_action_just_pressed("jump") or toward > 0.6):
		_start_climb_up()
		return
	if _state_t > 0.1 and (Input.is_action_just_pressed("crouch") or toward < -0.6):
		_drop_from_hang()
		return
	if absf(side) > 0.4:
		_shimmy(signf(side), delta)


func _shimmy(dir_sign: float, delta: float) -> void:
	var n: Vector3 = _ledge["normal"]
	var right := (-n).cross(Vector3.UP).normalized()
	var chest_pos := global_position + Vector3.UP * (model.hang_reach * 0.62)
	if not _ray(chest_pos, chest_pos + right * dir_sign * (radius + 0.15), Game.LAYER_WORLD | Game.LAYER_PROPS).is_empty():
		return
	var new_pos := global_position + right * dir_sign * shimmy_speed * delta
	var reach := model.hang_reach * 0.97
	var ledge := find_ledge(new_pos, -n, reach - 0.3, reach + 0.3, false)
	if ledge.is_empty() or absf(float(ledge["top_y"]) - float(_ledge["top_y"])) > 0.25:
		return
	if (ledge["normal"] as Vector3).dot(n) < 0.85:
		return
	_ledge = ledge
	var hang := _hang_position(ledge)
	global_position = hang
	_shimmy_input = dir_sign


## Hände greifen beim Hangeln abwechselnd um.
func _update_grips(delta: float) -> void:
	if state != State.HANG and state != State.JUMP_GRAB and state != State.CLIMB_UP:
		return
	if _ledge.is_empty():
		return
	var ideal := _ideal_grips(_ledge)
	for i in range(2):
		var other := 1 - i
		if _grip_moving[i] >= 0.0:
			_grip_moving[i] += delta / 0.16
			var t: float = minf(_grip_moving[i], 1.0)
			var p: Vector3 = (_grip_from[i] as Vector3).lerp(ideal[i], t)
			p += Vector3.UP * sin(t * PI) * 0.06
			_grip[i] = p
			if t >= 1.0:
				_grip_moving[i] = -1.0
		elif (_grip[i] as Vector3).distance_to(ideal[i]) > 0.11 and _grip_moving[other] < 0.0:
			_grip_from[i] = _grip[i]
			_grip_moving[i] = 0.0
		elif state != State.HANG:
			_grip[i] = ideal[i]


func _drop_from_hang() -> void:
	var n: Vector3 = _ledge["normal"]
	global_position += n * (radius - hang_wall_offset + 0.07)
	velocity = n * 1.2 + Vector3.DOWN * 0.5
	state = State.NORMAL
	_regrab_timer = 0.5


func _start_climb_up() -> void:
	var stand: Vector3 = _ledge["stand_pos"]
	var can_stand := _capsule_free(stand, model.stand_height)
	if not can_stand and not _capsule_free(stand, model.crouch_height):
		return
	_climb_crouch_end = not can_stand
	state = State.CLIMB_UP
	_state_t = 0.0
	_climb_from = global_position
	_climb_to = stand
	_climb_duration = clampf(0.55 + (_climb_to.y - _climb_from.y) * 0.3, 0.8, 1.35)


func _physics_climb_up(delta: float) -> void:
	_state_t += delta / _climb_duration
	var t := clampf(_state_t, 0.0, 1.0)
	var top := _climb_to.y
	var key_t := [0.0, 0.42, 0.72, 1.0]
	var key_y := [_climb_from.y, maxf(top - model.stand_height * 0.5, _climb_from.y), top - 0.38, top]
	var key_h := [0.0, 0.06, 0.6, 1.0]
	global_position = _path(t, key_t, key_y, key_h)
	var n: Vector3 = _ledge["normal"]
	_turn_towards(atan2(n.x, n.z), 18.0, delta)
	if t >= 1.0:
		_finish_climb()


func _start_mantle(ledge: Dictionary) -> bool:
	var stand: Vector3 = ledge["stand_pos"]
	var can_stand := _capsule_free(stand, model.stand_height)
	if not can_stand and not _capsule_free(stand, model.crouch_height):
		return false
	_ledge = ledge
	_climb_crouch_end = not can_stand
	state = State.MANTLE
	_state_t = 0.0
	_climb_from = global_position
	_climb_to = stand
	_climb_duration = clampf(0.42 + float(ledge["height"]) * 0.26, 0.5, 0.8)
	sprinting = false
	var n: Vector3 = ledge["normal"]
	var right := (-n).cross(Vector3.UP).normalized()
	var base: Vector3 = ledge["edge"] - n * 0.1 + Vector3.UP * 0.02
	_grip = [base - right * model.grip_half_width * 0.9, base + right * model.grip_half_width * 0.9]
	return true


func _physics_mantle(delta: float) -> void:
	_state_t += delta / _climb_duration
	var t := clampf(_state_t, 0.0, 1.0)
	var top := _climb_to.y
	var rise := top - _climb_from.y
	var key_t := [0.0, 0.3, 0.68, 1.0]
	var key_y := [_climb_from.y, _climb_from.y + rise * 0.3, top + 0.06, top]
	var key_h := [0.0, 0.12, 0.66, 1.0]
	global_position = _path(t, key_t, key_y, key_h)
	var n: Vector3 = _ledge["normal"]
	_turn_towards(atan2(n.x, n.z), 20.0, delta)
	if t >= 1.0:
		_finish_climb()


## Stückweise geglätteter Pfad zwischen Start (_climb_from) und Ziel (_climb_to).
func _path(t: float, key_t: Array, key_y: Array, key_h: Array) -> Vector3:
	var i := 0
	while i < key_t.size() - 2 and t > key_t[i + 1]:
		i += 1
	var span: float = key_t[i + 1] - key_t[i]
	var s := smoothstep(0.0, 1.0, clampf((t - key_t[i]) / span, 0.0, 1.0))
	var y: float = lerpf(key_y[i], key_y[i + 1], s)
	var hfrac: float = lerpf(key_h[i], key_h[i + 1], s)
	var flat_to := Vector3(_climb_to.x, _climb_from.y, _climb_to.z)
	var pos := _climb_from.lerp(flat_to, hfrac)
	pos.y = y
	return pos


func _finish_climb() -> void:
	state = State.NORMAL
	velocity = Vector3.ZERO
	global_position = _climb_to
	crouching = _climb_crouch_end
	_want_crouch = crouching
	_apply_capsule()
	_regrab_timer = 0.35


# ============================================================================================
# Ausdauer, Leben, Tod
# ============================================================================================

func _update_stamina(delta: float) -> void:
	var hspeed := Vector3(velocity.x, 0.0, velocity.z).length()
	if sprinting and state == State.NORMAL and hspeed > 1.0:
		stamina = maxf(stamina - sprint_cost * delta, 0.0)
		_stamina_delay = stamina_regen_delay
		if stamina <= 0.0:
			exhausted = true
			sprinting = false
	else:
		if _stamina_delay > 0.0:
			_stamina_delay -= delta
		else:
			var bonus := 1.35 if hspeed < 0.3 else 1.0
			stamina = minf(stamina + stamina_regen * bonus * delta, max_stamina)
	if exhausted and stamina >= exhausted_threshold:
		exhausted = false


func _update_health(delta: float) -> void:
	if state == State.DEAD:
		return
	if _health_delay > 0.0:
		_health_delay -= delta
	elif health < max_health:
		health = minf(health + health_regen * delta, max_health)


func take_damage(amount: float, reason := "") -> void:
	if state == State.DEAD or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	_health_delay = health_regen_delay
	damaged.emit(amount, reason)
	if health <= 0.0:
		_die()


func _die() -> void:
	state = State.DEAD
	sprinting = false
	_dead_timer = 0.0
	died.emit()


func _physics_dead(delta: float) -> void:
	_dead_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, delta * 10.0)
	velocity.z = move_toward(velocity.z, 0.0, delta * 10.0)
	if not is_on_floor():
		velocity.y -= gravity * delta
	move_and_slide()
	if _dead_timer > 3.0:
		respawn()


func respawn() -> void:
	teleport(spawn_position, spawn_yaw)
	health = max_health
	stamina = max_stamina
	exhausted = false
	respawned.emit()


func teleport(pos: Vector3, yaw: float) -> void:
	state = State.NORMAL
	velocity = Vector3.ZERO
	crouching = false
	_want_crouch = false
	_apply_capsule()
	global_position = pos
	facing_yaw = yaw
	model.rotation.y = yaw
	reset_physics_interpolation()
	model.reset_secondary()
	if camera_rig:
		camera_rig.snap_behind(yaw)


# ============================================================================================
# Optik & HUD-Hinweise
# ============================================================================================

func _update_model(delta: float) -> void:
	_step_offset = lerpf(_step_offset, 0.0, 1.0 - exp(-14.0 * delta))
	model.position.y = _step_offset
	model.rotation.y = facing_yaw
	var hspeed := Vector3(velocity.x, 0.0, velocity.z).length()
	model.speed = hspeed if state == State.NORMAL else 0.0
	model.on_floor = is_grounded() or state != State.NORMAL
	model.vertical_speed = velocity.y
	model.crouch_target = 1.0 if crouching else 0.0
	model.turn_rate = _turn_rate if state == State.NORMAL else 0.0
	model.exhaustion = 1.0 - stamina / max_stamina
	model.shimmy_velocity = lerpf(model.shimmy_velocity, _shimmy_input, 1.0 - exp(-10.0 * delta))
	model.hand_target_l = _grip[0]
	model.hand_target_r = _grip[1]
	match state:
		State.JUMP_GRAB:
			model.mode = CharacterModel.Mode.JUMP_GRAB
			model.ik_target_weight = 1.0
		State.HANG:
			model.mode = CharacterModel.Mode.HANG
			model.ik_target_weight = 1.0
		State.CLIMB_UP:
			model.mode = CharacterModel.Mode.CLIMB_UP
			model.climb_progress = clampf(_state_t, 0.0, 1.0)
			model.ik_target_weight = 1.0 if _state_t < 0.8 else 0.0
		State.MANTLE:
			model.mode = CharacterModel.Mode.MANTLE
			model.climb_progress = clampf(_state_t, 0.0, 1.0)
			model.ik_target_weight = smoothstep(0.0, 0.12, _state_t) if _state_t < 0.55 else 0.0
		_:
			model.mode = CharacterModel.Mode.LOCOMOTION
			model.ik_target_weight = 0.0
	model.animate(delta)


func _update_hint(delta: float) -> void:
	_hint_timer -= delta
	if _hint_timer > 0.0:
		return
	_hint_timer = 0.12
	var text := ""
	match state:
		State.HANG:
			text = "[W] Hochziehen    [A] [D] Hangeln    [S] Loslassen"
		State.NORMAL:
			if is_grounded():
				var ledge := find_ledge(global_position, facing_vector(), 0.45, model.hang_reach + 0.85)
				if not ledge.is_empty():
					text = "[Leertaste] Klettern"
		State.DEAD:
			text = ""
	if text != hint:
		hint = text
		hint_changed.emit(hint)


## Am Boden (inkl. kurzer Schwebephase beim Treppensteigen).
func is_grounded() -> bool:
	return is_on_floor() or _step_grace > 0.0


func get_camera_pivot_height() -> float:
	var h := model.camera_height
	if crouching:
		h -= float(model.dims["crouch_drop"]) * 0.85
	return h


func get_state_name() -> String:
	return State.keys()[state]
