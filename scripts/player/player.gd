class_name Player
extends CharacterBody3D
## Eine Figur des Haushalts: Laufen, Sprinten (Ausdauer), Springen, Ducken, Klettern, Autofahren,
## Interaktionen (Türen, Restaurant ...), Tragen. Gesteuert wird immer nur eine Figur (controlled);
## die anderen bewegt ihre KI (SimBrain). Die Optik (CharacterModel) wird pro Physik-Tick animiert.

signal damaged(amount: float, reason: String)
signal died
signal respawned
signal landed(impact_speed: float)
signal hint_changed(text: String)

enum State { NORMAL, JUMP_GRAB, HANG, CLIMB_UP, MANTLE, DEAD, VEHICLE, SWIM }
## Phasen im Auto: hingehen, Tür auf, einsteigen, Tür zu, fahren, Tür auf, aussteigen, Tür zu
enum VPhase { NONE, APPROACH, OPEN, GET_IN, CLOSE, DRIVE, EXIT_OPEN, GET_OUT, EXIT_CLOSE }

signal vehicle_entered(v: Vehicle)
signal vehicle_exited(v: Vehicle)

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
@export var stamina_regen := 34.0
@export var stamina_regen_delay := 0.45
@export var exhausted_threshold := 25.0
@export var max_health := 100.0
@export var health_regen := 2.5
@export var health_regen_delay := 6.0
@export var fall_damage_speed := 13.5
@export var fall_damage_factor := 9.0

const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.15
const SWIM_DEPTH := 1.28            ## Füße beim Schwimmen so weit unter der Wasseroberfläche
const SWIM_SPEED := 1.7
const SWIM_SPRINT := 2.9

var gender: int = Game.Gender.MALE
var appearance: Dictionary = {}
var data: SimData                   ## Name, Geld, Job dieser Figur
var controlled := true              ## vom Spieler gesteuert (sonst KI)
var brain: Node                     ## SimBrain für nicht gesteuerte Figuren
var busy := false                   ## z. B. im Küchen-Minispiel: keine Bewegung/Sprünge
var busy_yaw := NAN                 ## Blickrichtung während busy
var carrying: Node3D                ## getragener Gegenstand (Tablett, Becher ...)
var carrying_kind := ""
var on_shift := false               ## arbeitet gerade (Uniform, Kasse ...)
var ai_move := Vector3.ZERO         ## Bewegungsrichtung der KI (Welt), Länge 0..1
var ai_sprint := false
var hint_override := ""             ## Hinweis, den z. B. ein Minispiel vorgibt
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

# Auto
var vehicle: Vehicle
var vseat := 0                       ## Sitz im Fahrzeug (0 = Fahrer)
var vphase: int = VPhase.NONE
var _vt := 0.0
var _v_from := Vector3.ZERO
var _v_yaw_from := 0.0
var _v_dur := 0.4
var _v_local_from := Transform3D()
var _v_local_to := Transform3D()
var _v_exit_point := Vector3.ZERO
var _v_exit_swim := false
var _v_engine_timer := -1.0
var _interact_timer := 0.0
var _interaction := {}
var _name_label: Label3D


func _ready() -> void:
	collision_layer = Game.LAYER_PLAYER
	collision_mask = Game.LAYER_WORLD | Game.LAYER_PROPS | Game.LAYER_VEHICLE | Game.LAYER_ROOF
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.45
	floor_constant_speed = true
	floor_stop_on_slope = true
	safe_margin = 0.01

	model = CharacterModel.new()
	model.name = "Model"
	add_child(model)
	if appearance.is_empty():
		appearance = data.appearance if data != null else Appearance.default_for(gender)
	model.build_from(appearance)
	gender = model.gender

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
	_name_label = Label3D.new()
	_name_label.name = "Namensschild"
	_name_label.font = Game.font_black
	_name_label.font_size = 56
	_name_label.pixel_size = 0.005
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.outline_size = 14
	_name_label.outline_modulate = Color(0.08, 0.1, 0.16, 0.85)
	_name_label.modulate = Color(1.0, 0.95, 0.7)
	_name_label.no_depth_test = false
	_name_label.position = Vector3(0, model.stand_height + 0.32, 0)
	_name_label.visible = false
	_name_label.text = data.sim_name if data else ""
	add_child(_name_label)
	set_controlled(controlled)


## Steuerung übernehmen (true) oder an die KI abgeben (false).
func set_controlled(on: bool) -> void:
	controlled = on
	ai_move = Vector3.ZERO
	ai_sprint = false
	if _collider:
		_collider.disabled = (not on and not _ai_physics()) or state == State.VEHICLE
	if _name_label:
		_name_label.visible = not on
	if brain and brain.has_method("on_control_changed"):
		brain.on_control_changed(on)


func display_name() -> String:
	return data.sim_name if data else "Sim"


## Eingaben nur für die gesteuerte Figur (und nicht während eines Minispiels).
func _act_pressed(action: String) -> bool:
	return controlled and not busy and Input.is_action_pressed(action)


func _act_just(action: String) -> bool:
	return controlled and not busy and Input.is_action_just_pressed(action)


func _act_strength(action: String) -> float:
	return Input.get_action_strength(action) if controlled and not busy else 0.0


# ============================================================================================
# Hauptschleife
# ============================================================================================

func _physics_process(delta: float) -> void:
	_regrab_timer = maxf(_regrab_timer - delta, 0.0)
	_land_slow = maxf(_land_slow - delta, 0.0)
	if not controlled and brain and state != State.DEAD:
		brain.physics_step(delta)
		if state != State.VEHICLE and not _ai_physics() and state != State.SWIM and state == State.NORMAL:
			# KI-Figur: bewegt sich kinematisch entlang ihrer Wege (siehe SimBrain)
			_update_stamina(delta)
			_update_model(delta)
			return
		# sonst (z. B. beim Treffen): echte Physik mit ai_move wie eine gesteuerte Figur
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
		State.VEHICLE:
			_physics_vehicle(delta)
		State.SWIM:
			_physics_swim(delta)
	_interact_timer = maxf(_interact_timer - delta, 0.0)
	if controlled and state == State.NORMAL and is_grounded():
		_check_interactions()
	elif controlled and state == State.SWIM and _interact_timer <= 0.0 and Input.is_action_just_pressed("vehicle_enter"):
		# Vom Wasser aus auf ein Boot/einen Jetski steigen
		var bv := nearest_vehicle(3.2)
		if bv != null and bv.is_boat():
			enter_vehicle(bv, 0)
			_interact_timer = 0.3
	_update_stamina(delta)
	_update_health(delta)
	_update_grips(delta)
	_update_model(delta)
	_update_hint(delta)
	if global_position.y < -40.0 and state != State.DEAD and state != State.VEHICLE:
		respawn()


## Kollision der Kapsel passend zum Zustand (gesteuert oder KI mit Physik: an, sonst aus).
func refresh_collider() -> void:
	if _collider:
		_collider.disabled = ((not controlled) and not _ai_physics()) or state == State.VEHICLE


## KI-Figur bewegt sich gerade mit echter Physik (z. B. folgt beim Treffen), statt kinematisch.
func _ai_physics() -> bool:
	return not controlled and brain != null and brain.has_method("uses_physics") and brain.uses_physics()


func _physics_normal(delta: float) -> void:
	var on_floor := is_on_floor() or _step_grace > 0.0
	var dir := get_move_direction()
	var moving := dir.length() > 0.15

	_update_crouch_input(on_floor)
	var want_sprint := (_act_pressed("sprint") or (not controlled and ai_sprint)) and moving and not crouching and carrying == null
	sprinting = want_sprint and not exhausted and stamina > 0.0

	# Blickrichtung
	var target_yaw := facing_yaw
	if moving:
		target_yaw = atan2(-dir.x, -dir.z)
	elif busy and not is_nan(busy_yaw):
		target_yaw = busy_yaw
	elif controlled and camera_rig and camera_rig.is_steering():
		target_yaw = camera_rig.yaw
	_turn_towards(target_yaw, turn_speed, delta)

	# Springen / Klettern (nicht mit vollen Händen)
	if _act_just("jump"):
		_jump_buffer = JUMP_BUFFER
	else:
		_jump_buffer = maxf(_jump_buffer - delta, 0.0)
	_coyote = COYOTE_TIME if on_floor else maxf(_coyote - delta, 0.0)
	if _jump_buffer > 0.0:
		if on_floor and carrying == null and _try_climb_from_ground(dir):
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

	if not is_on_floor() and _regrab_timer <= 0.0 and velocity.y < 2.5 and carrying == null:
		_try_air_grab(dir)
	# Ins tiefe Wasser gelaufen/gefallen -> schwimmen
	if global_position.z > CityLayout.QUAY_Z - 8.0:
		var wh := OceanWaves.height(global_position.x, global_position.z)
		if global_position.y < wh - SWIM_DEPTH + 0.05:
			_start_swim()


# ============================================================================================
# Schwimmen
# ============================================================================================

func _start_swim() -> void:
	if state == State.SWIM:
		return
	state = State.SWIM
	sprinting = false
	crouching = false
	_want_crouch = false
	_apply_capsule()
	if carrying:
		var item := drop_carry()
		item.queue_free()
	velocity.y = 0.0
	if velocity.length() > 2.0:
		Game.play_sfx("splash", global_position + Vector3.UP, -4.0)


func is_swimming() -> bool:
	return state == State.SWIM


func _physics_swim(delta: float) -> void:
	var dir := get_move_direction()
	var moving := dir.length() > 0.15
	var want_fast := (_act_pressed("sprint") or (not controlled and ai_sprint)) and moving
	sprinting = want_fast and not exhausted and stamina > 0.0
	var target_speed := SWIM_SPRINT if sprinting else SWIM_SPEED
	var h := Vector3(velocity.x, 0.0, velocity.z)
	h = h.move_toward(dir * target_speed, delta * (3.0 if moving else 2.0))
	if moving:
		_turn_towards(atan2(-dir.x, -dir.z), 4.0, delta)
	# An der Wasseroberfläche treiben (leicht schaukeln)
	var wh := OceanWaves.height(global_position.x, global_position.z)
	var target_y := wh - SWIM_DEPTH + sin(Time.get_ticks_msec() * 0.0021) * 0.03
	velocity = Vector3(h.x, clampf((target_y - global_position.y) * 6.0, -3.0, 3.0), h.z)
	move_and_slide()
	# Aus dem Wasser klettern (Steg, Kaimauer, Boot)
	if _act_just("jump") and _regrab_timer <= 0.0:
		var fwd := dir.normalized() if moving else facing_vector()
		var ledge := find_ledge(global_position, fwd, 0.4, model.hang_reach + 0.6)
		if not ledge.is_empty():
			state = State.NORMAL
			if ledge["height"] <= mantle_max_height * model.stand_height / 1.8:
				if not _start_mantle(ledge):
					state = State.SWIM
			else:
				_start_jump_grab(ledge)
			return
	# Wieder Boden unter den Füßen -> gehen
	var ground := _ground_height_below(global_position + Vector3.UP * 1.0, 3.0)
	if ground > wh - SWIM_DEPTH + 0.2:
		state = State.NORMAL
		velocity.y = 0.0
	# Weltgrenze im Meer
	if global_position.y < -40.0:
		respawn()


# ============================================================================================
# Eingabe & Hilfsfunktionen
# ============================================================================================

## Kamerarelative Bewegungsrichtung (Welt), Länge 0..1.
func get_move_direction() -> Vector3:
	if not controlled:
		return ai_move.limit_length(1.0)
	if busy:
		return Vector3.ZERO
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
		if _act_just("crouch"):
			_want_crouch = not _want_crouch
	else:
		_want_crouch = _act_pressed("crouch")
	if _act_just("sprint") and _want_crouch:
		_want_crouch = false
	if carrying != null:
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
	if _state_t > 0.15 and (_act_just("jump") or toward > 0.6):
		_start_climb_up()
		return
	if _state_t > 0.1 and (_act_just("crouch") or toward < -0.6):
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
	if sprinting and (state == State.NORMAL or state == State.SWIM) and hspeed > 1.0:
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
	if state == State.VEHICLE:
		_leave_vehicle_now()
	state = State.NORMAL
	_v_exit_swim = false
	velocity = Vector3.ZERO
	crouching = false
	_want_crouch = false
	_apply_capsule()
	global_position = pos
	facing_yaw = yaw
	model.rotation.y = yaw
	reset_physics_interpolation()
	model.reset_secondary()
	if camera_rig and controlled:
		camera_rig.snap_behind(yaw)


# ============================================================================================
# Optik & HUD-Hinweise
# ============================================================================================

func _update_model(delta: float) -> void:
	if state == State.VEHICLE:
		_update_model_vehicle(delta)
		return
	_step_offset = lerpf(_step_offset, 0.0, 1.0 - exp(-14.0 * delta))
	model.position.y = _step_offset
	model.rotation.y = facing_yaw
	var hspeed := Vector3(velocity.x, 0.0, velocity.z).length()
	model.speed = hspeed if state == State.NORMAL or state == State.SWIM else 0.0
	# KI-Figuren bewegen sich kinematisch (kein move_and_slide) und stehen immer auf dem Boden
	model.on_floor = is_grounded() or state != State.NORMAL or (not controlled and brain != null)
	model.vertical_speed = velocity.y if controlled else 0.0
	model.crouch_target = 1.0 if crouching else 0.0
	model.turn_rate = _turn_rate if state == State.NORMAL else 0.0
	model.exhaustion = 1.0 - stamina / max_stamina
	model.shimmy_velocity = lerpf(model.shimmy_velocity, _shimmy_input, 1.0 - exp(-10.0 * delta))
	model.hand_target_l = _grip[0]
	model.hand_target_r = _grip[1]
	model.carry = 1.0 if carrying != null else 0.0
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
		State.SWIM:
			model.mode = CharacterModel.Mode.SWIM
			model.on_floor = true
			model.ik_target_weight = 0.0
		_:
			model.mode = CharacterModel.Mode.LOCOMOTION
			model.ik_target_weight = 0.0
	model.animate(delta)


func _update_hint(delta: float) -> void:
	_hint_timer -= delta
	if _hint_timer > 0.0:
		return
	_hint_timer = 0.12
	_update_name_label()
	var text := ""
	if not controlled:
		text = ""
	elif hint_override != "":
		text = hint_override
	else:
		text = _state_hint()
	if text != hint:
		hint = text
		hint_changed.emit(hint)


func _state_hint() -> String:
	var text := ""
	match state:
		State.HANG:
			text = "[W] Hochziehen    [A] [D] Hangeln    [S] Loslassen"
		State.VEHICLE:
			if vphase == VPhase.DRIVE and vseat == 0:
				if vehicle and vehicle.is_boat():
					text = "[W] [S] Gas/Rückwärts    [A] [D] Lenken    [F] Aussteigen    [H] Hupe"
				else:
					text = "[F] Aussteigen    [Leertaste] Handbremse    [H] Hupe    [L] Licht"
		State.SWIM:
			var ledge := find_ledge(global_position, facing_vector(), 0.4, model.hang_reach + 0.6)
			text = "[Leertaste] Hochklettern" if not ledge.is_empty() else "[Shift] Schneller schwimmen"
			var bv := nearest_vehicle(3.2)
			if bv != null and bv.is_boat():
				text += "    [F] %s" % bv.enter_hint()
		State.NORMAL:
			if is_grounded():
				var inter := best_interaction()
				var car := nearest_vehicle() if carrying == null else null
				var door := nearest_door() if car == null else null
				if not inter.is_empty() and (door == null or float(inter["dist"]) < door.opening_center().distance_to(global_position + Vector3.UP)):
					text = inter["text"]
					if car != null:
						text += "    [F] %s" % car.enter_hint()
				elif car != null:
					text = "[F] %s" % car.enter_hint()
				elif door != null:
					text = "[E] Tür schließen" if door.is_open else "[E] Tür öffnen"
				elif carrying == null:
					var ledge := find_ledge(global_position, facing_vector(), 0.45, model.hang_reach + 0.85)
					if not ledge.is_empty():
						text = "[Leertaste] Klettern"
		State.DEAD:
			text = ""
	return text


## Namensschild: nur für nicht gesteuerte Figuren; Begleiter beim Treffen in der Nähe ohne Schild
## (sie stehen ja im HUD) – sonst überdecken die Schilder das Bild.
func _update_name_label() -> void:
	if _name_label == null:
		return
	var show := not controlled
	if show and brain and brain.has_method("in_meeting") and brain.in_meeting():
		var l: Player = brain.leader
		show = l == null or l.global_position.distance_to(global_position) > 12.0
	if show and state == State.VEHICLE:
		show = false
	_name_label.visible = show


## Am Boden (inkl. kurzer Schwebephase beim Treppensteigen).
func is_grounded() -> bool:
	return is_on_floor() or _step_grace > 0.0


func get_camera_pivot_height() -> float:
	if state == State.SWIM:
		return SWIM_DEPTH + 0.35
	var h := model.camera_height
	if crouching:
		h -= float(model.dims["crouch_drop"]) * 0.85
	return h


func get_state_name() -> String:
	return State.keys()[state]


# ============================================================================================
# Türen & Autos
# ============================================================================================

func nearest_door(max_dist := 1.9) -> Door:
	var best: Door = null
	var best_d := max_dist
	var chest := global_position + Vector3.UP * 1.0
	for n in get_tree().get_nodes_in_group("doors"):
		var d := n as Door
		var c := d.opening_center()
		var dist := chest.distance_to(c)
		if dist >= best_d:
			continue
		var to := c - global_position
		to.y = 0.0
		if to.length() > 0.35 and to.normalized().dot(facing_vector()) < -0.1:
			continue
		best_d = dist
		best = d
	return best


## Nächstes Fahrzeug, in das man einsteigen kann (Fahrersitz frei, steht fast still).
func nearest_vehicle(max_dist := 2.6) -> Vehicle:
	var best: Vehicle = null
	var best_d := max_dist
	for n in get_tree().get_nodes_in_group("vehicles"):
		var v := n as Vehicle
		if v.has_driver() or absf(v.forward_speed) > 2.0 or not v.is_seat_free(0):
			continue
		var d1 := global_position.distance_to(v.seat_stand_point(0))
		var local := v.global_transform.affine_inverse() * global_position
		var fp := v.footprint()
		# Abstand zur Karosserie/zum Rumpf (Rechteck um das Fahrzeug)
		var dx := maxf(absf(local.x) - fp.x, 0.0)
		var dz := maxf(absf(local.z) - fp.y, 0.0)
		var d2 := Vector2(dx, dz).length() + (0.6 if not v.is_boat() else -0.9)
		var d := minf(d1, d2)
		var dy_ok := absf(local.y) < (1.5 if not v.is_boat() else 3.0)
		if d < best_d and dy_ok:
			best_d = d
			best = v
	return best


## Kompatibilität (Tests): nächstes Auto
func nearest_car(max_dist := 2.6) -> Car:
	var v := nearest_vehicle(max_dist)
	return v as Car


func _check_interactions() -> void:
	if _interact_timer > 0.0 or busy:
		return
	if Input.is_action_just_pressed("vehicle_enter") and carrying == null:
		var car := nearest_vehicle()
		if car != null:
			enter_vehicle(car, 0)
			_interact_timer = 0.3
			return
	if Input.is_action_just_pressed("interact"):
		var inter := best_interaction()
		var door := nearest_door()
		if not inter.is_empty() and (door == null or float(inter["dist"]) < door.opening_center().distance_to(global_position + Vector3.UP)):
			(inter["action"] as Callable).call()
			_interact_timer = 0.25
			_hint_timer = 0.0
			return
		if door != null:
			door.toggle()
			_interact_timer = 0.25


## Beste Interaktion in der Nähe (Restaurant-Stationen, Tische, Stempeluhr ...).
## Anbieter sind Knoten in der Gruppe "interaction_providers" mit query_interaction(player) ->
## {"text": "[E] ...", "dist": float, "action": Callable} oder {}.
func best_interaction() -> Dictionary:
	var best := {}
	var best_d := INF
	for n in get_tree().get_nodes_in_group("interaction_providers"):
		var r: Dictionary = n.query_interaction(self)
		if r.is_empty():
			continue
		var d := float(r.get("dist", 99.0))
		if d < best_d:
			best_d = d
			best = r
	return best


# ============================================================================================
# Tragen (Tablett, Becher, Burger ...)
# ============================================================================================

## Nimmt einen Gegenstand in beide Hände (wide = breit wie ein Tablett).
func carry_item(item: Node3D, kind: String, wide := false) -> void:
	if carrying != null:
		return
	carrying = item
	carrying_kind = kind
	if item.get_parent():
		item.get_parent().remove_child(item)
	model.add_child(item)
	item.position = model.carry_point() + (Vector3(0, -0.04, -0.06) if wide else Vector3.ZERO)
	item.rotation = Vector3.ZERO
	model.carry_wide = 1.0 if wide else 0.0
	_hint_timer = 0.0


## Legt den getragenen Gegenstand ab und gibt ihn zurück (der Aufrufer hängt ihn neu ein).
func drop_carry() -> Node3D:
	var item := carrying
	carrying = null
	carrying_kind = ""
	if item and item.get_parent() == model:
		model.remove_child(item)
	_hint_timer = 0.0
	return item


## Uniform an/aus (Schichtbeginn/-ende).
func set_on_shift(on: bool) -> void:
	on_shift = on
	model.set_uniform(on)


## In ein Fahrzeug einsteigen (Sitz 0 = Fahrer, sonst Mitfahrer).
func enter_vehicle(v: Vehicle, seat := 0, reserved := false) -> void:
	if v == null:
		return
	if not v.is_seat_free(seat) and not (reserved and v.occupants[seat] == self):
		return
	if state == State.SWIM:
		state = State.NORMAL
	vehicle = v
	vseat = seat
	v.occupy(seat, self)
	if v is Boat:
		(v as Boat).boarding_from = global_position
	state = State.VEHICLE
	vphase = VPhase.APPROACH
	_vt = 0.0
	_v_from = global_position
	_v_yaw_from = facing_yaw
	var target := v.seat_stand_point(seat)
	_v_dur = clampf(_v_from.distance_to(target) / 2.4, 0.15, 1.6 if not controlled else 0.7)
	velocity = Vector3.ZERO
	sprinting = false
	crouching = false
	_want_crouch = false
	_apply_capsule()
	_collider.disabled = true
	_v_exit_point = Vector3.ZERO
	_v_exit_swim = false
	vehicle_entered.emit(v)


func is_driver() -> bool:
	return vehicle != null and vseat == 0


## Will gerade aussteigen (oder steigt schon aus).
func wants_exit() -> bool:
	return in_vehicle() and (_v_exit_point != Vector3.ZERO or _v_exit_swim or vphase >= VPhase.EXIT_OPEN)


## Sitzt (oder steigt gerade) in einem Fahrzeug.
func in_vehicle() -> bool:
	return state == State.VEHICLE and vehicle != null


func _vehicle_side_yaw() -> float:
	# Blick zum Fahrzeug (vom Einstiegspunkt zur Sitzmitte)
	var seat_pos := vehicle.seat_node(vseat).global_position if vehicle.seat_node(vseat) else vehicle.global_position
	var dir := seat_pos - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.01:
		dir = vehicle.global_transform.basis.x
	dir = dir.normalized()
	return atan2(-dir.x, -dir.z)


func _physics_vehicle(delta: float) -> void:
	var v := vehicle
	if v == null or not is_instance_valid(v):
		_leave_vehicle_now()
		return
	_vt += delta
	var door := v.seat_door(vseat)
	match vphase:
		VPhase.APPROACH:
			var t := clampf(_vt / _v_dur, 0.0, 1.0)
			var target := v.seat_stand_point(vseat)
			var p := _v_from.lerp(target, smoothstep(0.0, 1.0, t))
			if v is Boat:
				p.y += sin(t * PI) * 0.25
			global_position = p
			_turn_towards(_vehicle_side_yaw(), 12.0, delta)
			if t >= 1.0:
				if door >= 0:
					_next_vphase(VPhase.OPEN)
					Game.play_sfx("car_door_open", v.door_handle(door), -2.0)
				else:
					_begin_get_in()
		VPhase.OPEN:
			var t := clampf(_vt / 0.42, 0.0, 1.0)
			v.set_door_open(door, maxf(v.door_open_amount(door), t))
			global_position = v.seat_stand_point(vseat)
			_turn_towards(_vehicle_side_yaw(), 14.0, delta)
			if t >= 1.0:
				_begin_get_in()
		VPhase.GET_IN:
			global_position = v.global_position
			if _vt >= v.get_in_time(vseat):
				if door >= 0:
					_next_vphase(VPhase.CLOSE)
				else:
					_seated()
				if vseat == 0:
					Game.play_sfx("engine_start" if not v.is_boat() else "boat_start", v.global_position, -3.0)
					_v_engine_timer = 0.85 if door >= 0 else 0.5
		VPhase.CLOSE:
			global_position = v.global_position
			var t := clampf(_vt / 0.38, 0.0, 1.0)
			v.set_door_open(door, 1.0 - t)
			if t >= 1.0:
				Game.play_sfx("car_door_close", v.door_handle(door), 0.0)
				_seated()
		VPhase.DRIVE:
			global_position = v.global_position
			if vseat == 0:
				_drive_inputs(v)
			if _v_exit_point != Vector3.ZERO or _v_exit_swim:
				if vseat == 0:
					# langsam werden (vorwärts wie rückwärts), dann aussteigen
					v.throttle_in = 0.0
					v.brake_in = 0.0
					v.full_stop = true
					v.handbrake_in = absf(v.forward_speed) < 3.0
					v.horn_in = false
				if absf(v.forward_speed) < (1.2 if not v.is_boat() else 1.4) or (v is Car and (v as Car).sunk):
					# Ausstiegspunkt neu bestimmen: das Fahrzeug ist beim Abbremsen weitergerollt
					_find_exit_point(v)
					if door >= 0:
						_next_vphase(VPhase.EXIT_OPEN)
						Game.play_sfx("car_door_open", v.door_handle(door), -2.0)
					else:
						_begin_get_out()
		VPhase.EXIT_OPEN:
			global_position = v.global_position
			if vseat == 0:
				v.throttle_in = 0.0
				v.brake_in = 0.0
				v.handbrake_in = true
			var t := clampf(_vt / 0.38, 0.0, 1.0)
			v.set_door_open(door, maxf(v.door_open_amount(door), t))
			if t >= 1.0:
				_begin_get_out()
		VPhase.GET_OUT:
			global_position = v.global_position
			if _vt >= v.get_in_time(vseat) * 0.94:
				_finish_exit()
		VPhase.EXIT_CLOSE:
			var t := clampf(_vt / 0.36, 0.0, 1.0)
			if door >= 0:
				# Nur schließen, wenn niemand sonst diese Tür gerade benutzt
				if not _door_in_use_by_other(v, door):
					v.set_door_open(door, 1.0 - t)
			if t >= 1.0:
				if door >= 0:
					Game.play_sfx("car_door_close", v.door_handle(door), 0.0)
				vehicle = null
				vphase = VPhase.NONE
				state = State.NORMAL if not _v_exit_swim else State.SWIM
				_v_exit_swim = false
				_regrab_timer = 0.3
	if _v_engine_timer > 0.0:
		_v_engine_timer -= delta
		if _v_engine_timer <= 0.0 and vehicle != null and vseat == 0 and vphase >= VPhase.GET_IN and vphase <= VPhase.DRIVE:
			vehicle.set_engine(true)
	velocity = Vector3.ZERO


func _door_in_use_by_other(v: Vehicle, door: int) -> bool:
	for o in v.occupants:
		if o != null and o != self and o is Player:
			var op := o as Player
			if op.vehicle == v and v.seat_door(op.vseat) == door and (op.vphase == VPhase.OPEN or op.vphase == VPhase.GET_IN or op.vphase == VPhase.EXIT_OPEN or op.vphase == VPhase.GET_OUT):
				return true
	return false


func _drive_inputs(v: Vehicle) -> void:
	if controlled and busy:
		# z. B. im Werkstatt-Menü: Auto steht
		v.throttle_in = 0.0
		v.brake_in = 0.0
		v.steer_in = 0.0
		v.handbrake_in = true
		v.horn_in = false
		return
	if controlled:
		v.throttle_in = Input.get_action_strength("move_forward")
		v.brake_in = Input.get_action_strength("move_back")
		v.steer_in = Input.get_axis("move_right", "move_left")
		v.handbrake_in = Input.is_action_pressed("handbrake")
		v.horn_in = Input.is_action_pressed("horn")
		if Input.is_action_just_pressed("headlights"):
			v.headlights = not v.headlights
		if Input.is_action_just_pressed("vehicle_enter") and _vt > 0.3:
			request_vehicle_exit()
		# Im Meer versunkenes Auto: sofort raus (schwimmen)
		if v is Car and (v as Car).sunk and _v_exit_point == Vector3.ZERO and not _v_exit_swim:
			request_vehicle_exit()
	else:
		# Nicht mehr gesteuert: anhalten und aussteigen
		v.throttle_in = 0.0
		v.steer_in = 0.0
		v.horn_in = false
		if _v_exit_point == Vector3.ZERO and not _v_exit_swim:
			request_vehicle_exit()


func _next_vphase(p: int) -> void:
	vphase = p
	_vt = 0.0


func _seated() -> void:
	_next_vphase(VPhase.DRIVE)
	if vseat == 0:
		vehicle.set_active(true)


## Modell auf den Sitz umhängen und den Weg dorthin vorbereiten.
func _begin_get_in() -> void:
	var sn := vehicle.seat_node(vseat)
	model.reparent(sn, true)
	_v_local_from = model.transform
	_v_local_to = _seat_local_transform()
	_next_vphase(VPhase.GET_IN)


## Lage des Modells relativ zum Sitzknoten (Hüfte auf dem Sitzpunkt).
func _seat_local_transform() -> Transform3D:
	var hips: float = model.dims["hips_y"]
	match vehicle.seat_mode(vseat):
		CharacterModel.Mode.CHAIR:
			return Transform3D(Basis(), Vector3(0.0, -hips + 0.04, 0.06))
		CharacterModel.Mode.LOUNGE:
			return Transform3D(Basis(), Vector3(0.0, -hips + 0.02, 0.0))
		CharacterModel.Mode.STRADDLE:
			return Transform3D(Basis(), Vector3(0.0, -hips + 0.02, 0.0))
	return Transform3D(Basis(), Vector3(0.0, -hips, 0.0))


## Aussteigen anfordern (Fahrer per F, Mitfahrer durch ihre KI). Sucht einen freien Platz daneben;
## auf dem Wasser ohne Steg in der Nähe geht es schwimmend weiter.
func request_vehicle_exit() -> void:
	var v := vehicle
	if v == null or vphase != VPhase.DRIVE:
		return
	_find_exit_point(v)


func _find_exit_point(v: Vehicle) -> void:
	_v_exit_swim = false
	for p in v.exit_points(vseat):
		var pos: Vector3 = p
		var ground := _ground_height_below(pos + Vector3.UP * 2.5, 6.0)
		if ground == -INF:
			continue
		if v.is_boat() or pos.z > CityLayout.QUAY_Z - 8.0:
			# Steg/Kai/Strand nur, wenn der Boden über dem Wasser liegt
			if ground < OceanWaves.height(pos.x, pos.z) - 0.6:
				continue
		pos.y = ground
		if _capsule_free(pos, model.stand_height):
			_v_exit_point = pos
			return
	# Kein Land in der Nähe: ins Wasser (Boot) bzw. neben/über das Auto
	if v.is_boat() or _over_sea(v.global_position):
		var side := v.global_transform.basis.x * (-1.0 if vseat % 2 == 0 else 1.0)
		_v_exit_point = v.global_position + side * (2.0 if v.kind == "jetski" else 3.2)
		_v_exit_swim = true
		return
	_v_exit_point = v.global_position + Vector3.UP * 2.4


func _over_sea(p: Vector3) -> bool:
	return p.z > CityLayout.QUAY_Z - 8.0 and _ground_height_below(p + Vector3.UP * 2.0, 40.0) < OceanWaves.height(p.x, p.z) - 0.8


func _begin_get_out() -> void:
	var sn := vehicle.seat_node(vseat)
	_v_local_from = model.transform
	var seat_xf := sn.global_transform
	var target := _v_exit_point
	if _v_exit_swim:
		target = Vector3(_v_exit_point.x, OceanWaves.height(_v_exit_point.x, _v_exit_point.z) - SWIM_DEPTH, _v_exit_point.z)
	var stand_local := seat_xf.affine_inverse() * target
	var away := target - sn.global_position
	away.y = 0.0
	var yaw_world := atan2(-away.x, -away.z) if away.length() > 0.1 else facing_yaw
	var basis_local := seat_xf.basis.inverse() * Basis(Vector3.UP, yaw_world)
	_v_local_to = Transform3D(basis_local.orthonormalized(), stand_local)
	_next_vphase(VPhase.GET_OUT)


func _finish_exit() -> void:
	var v := vehicle
	model.reparent(self, false)
	model.transform = Transform3D()
	var exit := _v_exit_point
	if _v_exit_swim:
		exit.y = OceanWaves.height(exit.x, exit.z) - SWIM_DEPTH
	_v_exit_point = Vector3.ZERO
	global_position = exit
	var away := exit - v.global_position
	away.y = 0.0
	if away.length() > 0.1:
		away = away.normalized()
		facing_yaw = atan2(-away.x, -away.z)
	reset_physics_interpolation()
	model.reset_secondary()
	_collider.disabled = not controlled and not _ai_physics()
	if vseat == 0:
		v.set_engine(false)
		v.throttle_in = 0.0
		v.brake_in = 0.0
		v.steer_in = 0.0
		v.horn_in = false
		v.full_stop = false
	v.vacate(self)
	if camera_rig and controlled:
		camera_rig.snap_behind(facing_yaw)
	vehicle_exited.emit(v)
	_next_vphase(VPhase.EXIT_CLOSE)


## Sofort aussteigen (z. B. beim Zurücksetzen mit R).
func _leave_vehicle_now() -> void:
	if vehicle and is_instance_valid(vehicle):
		var d := vehicle.seat_door(vseat)
		if d >= 0:
			vehicle.set_door_open(d, 0.0)
		if vseat == 0:
			vehicle.set_engine(false)
			vehicle.full_stop = false
		vehicle.vacate(self)
		vehicle_exited.emit(vehicle)
	if model.get_parent() != self:
		model.reparent(self, false)
	model.transform = Transform3D()
	_collider.disabled = not controlled and not _ai_physics()
	_v_exit_point = Vector3.ZERO
	_v_exit_swim = false
	vehicle = null
	vphase = VPhase.NONE
	state = State.NORMAL


## Fährt gerade selbst ein Fahrzeug (Fahrersitz).
func is_driving() -> bool:
	return state == State.VEHICLE and vehicle != null and vseat == 0 and vphase >= VPhase.GET_IN and vphase <= VPhase.GET_OUT


func _update_model_vehicle(delta: float) -> void:
	var v := vehicle
	model.speed = 0.0
	model.on_floor = true
	model.vertical_speed = 0.0
	model.turn_rate = 0.0
	model.crouch_target = 0.0
	model.exhaustion = 1.0 - stamina / max_stamina
	var seat_mode: int = v.seat_mode(vseat) if v else CharacterModel.Mode.SIT
	var grips: Array[Vector3] = []
	if v:
		grips = v.driver_grips() if vseat == 0 else v.passenger_grips(vseat)
	match vphase:
		VPhase.APPROACH:
			model.position = Vector3.ZERO
			model.rotation.y = facing_yaw
			model.mode = CharacterModel.Mode.LOCOMOTION
			model.speed = 2.0 if _vt < _v_dur else 0.0
			model.ik_target_weight = 0.0
		VPhase.OPEN:
			model.position = Vector3.ZERO
			model.rotation.y = facing_yaw
			model.mode = CharacterModel.Mode.LOCOMOTION
			if v:
				var dh := v.door_handle(v.seat_door(vseat))
				model.hand_target_r = dh
				model.hand_target_l = dh
			model.ik_target_weight = 0.0
		VPhase.GET_IN, VPhase.GET_OUT:
			var dur := v.get_in_time(vseat) if v else 0.85
			var t := clampf(_vt / dur if vphase == VPhase.GET_IN else _vt / (dur * 0.94), 0.0, 1.0)
			var e := smoothstep(0.0, 1.0, t)
			var from := _v_local_from
			var to := _v_local_to
			var pos := from.origin.lerp(to.origin, e)
			# kleiner Bogen nach oben beim Ein-/Aussteigen (bei Booten ein Hüpfer)
			pos.y += sin(t * PI) * (0.12 if v == null or not v.is_boat() else 0.45)
			model.transform = Transform3D(from.basis.slerp(to.basis, smoothstep(0.1, 0.9, t)), pos)
			model.mode = CharacterModel.Mode.CAR_ENTER if seat_mode == CharacterModel.Mode.SIT else seat_mode
			model.climb_progress = t if vphase == VPhase.GET_IN else 1.0 - t
			if vphase == VPhase.GET_OUT and seat_mode != CharacterModel.Mode.SIT:
				model.mode = CharacterModel.Mode.LOCOMOTION if t > 0.6 else seat_mode
			if grips.size() == 2:
				model.hand_target_l = grips[0]
				model.hand_target_r = grips[1]
			var hold := smoothstep(0.65, 1.0, t) if vphase == VPhase.GET_IN else 1.0 - smoothstep(0.0, 0.3, t)
			model.ik_target_weight = hold if grips.size() == 2 else 0.0
		VPhase.CLOSE, VPhase.DRIVE, VPhase.EXIT_OPEN:
			if vphase != VPhase.EXIT_OPEN:
				model.transform = _v_local_to
			model.mode = seat_mode
			if grips.size() == 2:
				model.hand_target_l = grips[0]
				model.hand_target_r = grips[1]
				model.ik_target_weight = 1.0 if vphase != VPhase.EXIT_OPEN else 1.0 - clampf(_vt / 0.3, 0.0, 1.0)
			else:
				model.ik_target_weight = 0.0
		VPhase.EXIT_CLOSE:
			model.position = Vector3.ZERO
			model.rotation.y = facing_yaw
			model.mode = CharacterModel.Mode.LOCOMOTION if not _v_exit_swim else CharacterModel.Mode.SWIM
			model.ik_target_weight = 0.0
	model.animate(delta)
