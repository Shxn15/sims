class_name Npc
extends Node3D
## Ein Fußgänger: geskinntes Mesh mit eigenem Skeleton3D und kleiner prozeduraler Animation
## (Gehen, Stehen, Winken, zur Seite springen, umfallen und aufstehen).
## Die Bewegung entlang der Gehwege steuert der NpcManager.

enum S { WALK, IDLE, WAVE, DODGE, KNOCKED, GETUP }

var gender := 0
var state: int = S.WALK
var state_t := 0.0
var speed := 1.3
var phase := 0.0
var look := 0.0
var look_target := 0.0
var look_timer := 2.0
var facing := 0.0
var offset := Vector3.ZERO          ## Abweichung vom Weg (Ausweichen/Umfallen)
var offset_vel := Vector3.ZERO
var wave_cooldown := 0.0
var path := 0
var s := 0.0
var dir := 1
var lateral := 0.4
var idle_left := 0.0
var detail := 2                      ## 2 = jedes Bild animieren, 1 = seltener, 0 = unsichtbar
var _anim_skip := 0
var _t := 0.0
var _move_spd := 0.0
var _knock_dir := Vector3.ZERO

var skel: Skeleton3D
var mesh: MeshInstance3D
var _rests: Array[Transform3D] = []
var _leg_len := 0.85


func setup(g: int, colors: Dictionary, rng: RandomNumberGenerator) -> void:
	gender = g
	var tpl := NpcTemplate.get_template(g)
	_rests = tpl["rests"]
	var dims: Dictionary = tpl["dims"]
	_leg_len = float(dims["thigh"]) + float(dims["shin"])
	skel = Skeleton3D.new()
	for i in range(NpcTemplate.BONES.size()):
		skel.add_bone(NpcTemplate.BONES[i])
	for i in range(NpcTemplate.BONES.size()):
		skel.set_bone_parent(i, NpcTemplate.PARENTS[i])
		skel.set_bone_rest(i, _rests[i])
	skel.reset_bone_poses()
	add_child(skel)
	mesh = MeshInstance3D.new()
	mesh.mesh = tpl["mesh"]
	mesh.skin = tpl["skin"]
	mesh.material_override = NpcTemplate.material()
	mesh.layers = 1 | 2
	skel.add_child(mesh)
	mesh.skeleton = NodePath("..")
	for key in colors:
		mesh.set_instance_shader_parameter(key, colors[key])
	var sc := rng.randf_range(0.93, 1.05)
	skel.scale = Vector3.ONE * sc
	speed = rng.randf_range(1.05, 1.5)
	phase = rng.randf() * TAU
	_t = rng.randf() * 10.0


func set_detail(level: int) -> void:
	if level == detail:
		return
	detail = level
	visible = level > 0
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if level >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func knock(from_dir: Vector3, strength: float) -> void:
	if state == S.KNOCKED or state == S.GETUP:
		return
	state = S.KNOCKED
	state_t = 0.0
	_knock_dir = Vector3(from_dir.x, 0, from_dir.z).normalized()
	offset_vel = _knock_dir * clampf(strength * 0.45, 2.0, 9.0) + Vector3.UP * 2.5


func dodge(side_dir: Vector3) -> void:
	if state == S.DODGE or state == S.KNOCKED or state == S.GETUP:
		return
	state = S.DODGE
	state_t = 0.0
	offset_vel = Vector3(side_dir.x, 0, side_dir.z).normalized() * 4.5 + Vector3.UP * 3.2


## Bewegt Ausweich-/Sturz-Versatz (Physik light). Gibt true zurück, solange der NPC "beschäftigt" ist.
func update_offset(delta: float) -> bool:
	state_t += delta
	match state:
		S.DODGE:
			offset += offset_vel * delta
			offset_vel.y -= 14.0 * delta
			offset_vel.x = move_toward(offset_vel.x, 0.0, delta * 6.0)
			offset_vel.z = move_toward(offset_vel.z, 0.0, delta * 6.0)
			if offset.y <= 0.0 and state_t > 0.2:
				offset.y = 0.0
				offset_vel = Vector3.ZERO
				state = S.IDLE
				idle_left = 1.2
			return true
		S.KNOCKED:
			offset += offset_vel * delta
			offset_vel.y -= 14.0 * delta
			if offset.y <= 0.0:
				offset.y = 0.0
				offset_vel.y = 0.0
				offset_vel.x = move_toward(offset_vel.x, 0.0, delta * 9.0)
				offset_vel.z = move_toward(offset_vel.z, 0.0, delta * 9.0)
			if state_t > 2.6:
				state = S.GETUP
				state_t = 0.0
			return true
		S.GETUP:
			if state_t > 1.0:
				state = S.IDLE
				idle_left = 0.6
			return true
	# zurück zum Weg
	if offset.length_squared() > 0.0001 and state == S.WALK:
		offset = offset.move_toward(Vector3.ZERO, delta * 0.9)
	return false


func animate(delta: float, move_speed: float) -> void:
	_t += delta
	_move_spd = lerpf(_move_spd, move_speed, 1.0 - exp(-8.0 * delta))
	var stride := 1.45 * _leg_len / 0.855
	phase = fposmod(phase + _move_spd * delta / stride * TAU, TAU)
	look_timer -= delta
	if look_timer <= 0.0:
		look_timer = randf_range(2.0, 5.0)
		look_target = randf_range(-0.6, 0.6) if randf() < 0.55 else 0.0
	look = lerpf(look, look_target, 1.0 - exp(-3.0 * delta))
	if detail == 0:
		return
	if detail == 1:
		_anim_skip += 1
		if _anim_skip % 3 != 0:
			return
	_apply_pose()


func _rot(bone: int, rot: Vector3) -> void:
	skel.set_bone_pose_rotation(bone, Quaternion.from_euler(rot))


func _apply_pose() -> void:
	var walk := clampf(_move_spd / 1.1, 0.0, 1.0)
	var ph := phase
	var breath := sin(_t * 1.7)
	var hips_drop := 0.026 * (0.5 - 0.5 * cos(2.0 * ph)) * walk
	var root_tilt := 0.0
	var arms_up := 0.0
	var wave := 0.0
	var air := 0.0
	match state:
		S.KNOCKED:
			root_tilt = smoothstep(0.0, 0.35, state_t)
		S.GETUP:
			root_tilt = 1.0 - smoothstep(0.0, 1.0, state_t)
		S.WAVE:
			wave = smoothstep(0.0, 0.25, state_t) * (1.0 - smoothstep(1.9, 2.2, state_t))
		S.DODGE:
			air = 1.0 - smoothstep(0.35, 0.6, state_t)
			arms_up = air
	# Ganzkörper (Liegen beim Umfallen): Drehung um die Füße
	if root_tilt > 0.0:
		skel.rotation = Vector3(-PI * 0.47 * root_tilt, 0, 0)
		skel.position.y = 0.12 * root_tilt
	elif skel.rotation.x != 0.0:
		skel.rotation = Vector3.ZERO
		skel.position.y = 0.0
	var hips_pos := _rests[0].origin + Vector3(0, -hips_drop - 0.08 * air, 0)
	skel.set_bone_pose_position(0, hips_pos)
	_rot(0, Vector3(0, -0.09 * sin(ph) * walk, 0))
	var lean := 0.035 * walk
	_rot(1, Vector3(-lean * 0.6 - 0.1 * air, 0, 0))
	_rot(2, Vector3(-lean * 0.4 + breath * 0.012, 0.15 * sin(ph) * walk, 0))
	_rot(3, Vector3.ZERO)
	_rot(4, Vector3(lean * 0.72 - breath * 0.008 + 0.25 * root_tilt, -0.06 * sin(ph) * walk + look * (1.0 - walk * 0.6), 0))
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		var lph := ph + (0.0 if side == 0 else PI)
		var sw := sin(lph)
		var swing := pow(maxf(0.0, cos(lph + 0.35)), 1.4)
		var hip_a := sw * 0.36 * walk + 0.7 * air * (1.0 if side == 0 else 0.3)
		var knee_a := -(swing * 0.78 + 0.05) * walk - 1.2 * air
		var ankle_a := -(hip_a + knee_a) * lerpf(0.85, 0.45, swing) + sin(lph - 0.9) * 0.18 * walk
		var b := 13 if side == 0 else 16
		_rot(b, Vector3(hip_a + 0.25 * root_tilt, 0, sg * 0.02))
		_rot(b + 1, Vector3(knee_a - 0.4 * root_tilt, 0, 0))
		_rot(b + 2, Vector3(ankle_a, 0, -sg * 0.02))
		var arm_sw := -sw * 0.3 * walk
		var sh := 5 if side == 0 else 9
		var shoulder := Vector3(0.05 + arm_sw, 0, sg * (0.13 + 1.3 * arms_up + 1.1 * root_tilt))
		var elbow := Vector3(0.18 + maxf(0.0, arm_sw) * 0.5 + 0.4 * arms_up, 0, 0)
		if side == 1 and wave > 0.0:
			shoulder = shoulder.lerp(Vector3(0.3, 0, 2.55), wave)
			elbow = elbow.lerp(Vector3(0.35 + sin(_t * 9.0) * 0.45, 0, 0), wave)
		_rot(sh, shoulder)
		_rot(sh + 1, elbow)
		_rot(sh + 2, Vector3(0, -0.9 * wave if side == 1 else 0.0, -sg * 0.1))
		_rot(sh + 3, Vector3(0, 0, -sg * 0.4))
