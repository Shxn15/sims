class_name BeachLife
extends Node3D
## Badegäste am Sonnenstrand: liegen auf Handtüchern (Rücken/Bauch), sitzen, liegen auf Sonnenliegen,
## stehen in Grüppchen, spazieren an der Wasserlinie entlang, waten und schwimmen im Meer und spielen
## Beachvolleyball. Sie nutzen das gemeinsame Fußgänger-Mesh (NpcTemplate) mit Badekleidung.
## Ruhende Posen werden einmal gesetzt; bewegte Gäste werden nur in Kameranähe animiert.

const SWIM_COLORS: Array[Color] = [
	Color(0.95, 0.25, 0.3), Color(0.2, 0.5, 0.95), Color(0.98, 0.8, 0.2), Color(0.25, 0.75, 0.5),
	Color(0.95, 0.45, 0.75), Color(0.15, 0.15, 0.2), Color(0.98, 0.55, 0.2), Color(0.3, 0.8, 0.85),
]
const B_HIPS := 0
const B_SPINE := 1
const B_CHEST := 2
const B_HEAD := 4
const B_SH_L := 5
const B_EL_L := 6
const B_SH_R := 9
const B_EL_R := 10
const B_HIP_L := 13
const B_KNEE_L := 14
const B_ANKLE_L := 15
const B_HIP_R := 16
const B_KNEE_R := 17
const B_ANKLE_R := 18

class Guest extends Node3D:
	var pose := "stand"
	var skel: Skeleton3D
	var mesh: MeshInstance3D
	var rests: Array[Transform3D] = []
	var leg_len := 0.85
	var hips_y := 0.95
	var t := 0.0
	var phase := 0.0
	var x0 := 0.0
	var x1 := 0.0
	var dir := 1.0
	var speed := 1.0
	var base := Vector3.ZERO
	var animated := false
	var detail := 2


var guests: Array[Guest] = []
var camera_rig: CameraRig
var _plan: CityPlan
var _rng := RandomNumberGenerator.new()
var _lod_timer := 0.0


func setup(plan: CityPlan) -> void:
	_plan = plan
	_rng.seed = 1977
	for g in plan.beach_guests:
		_spawn(g)


func _spawn(spec: Dictionary) -> void:
	var gender := 0 if _rng.randf() < 0.5 else 1
	var tpl := NpcTemplate.get_template(gender)
	var g := Guest.new()
	g.pose = spec["pose"]
	g.rests = tpl["rests"]
	var dims: Dictionary = tpl["dims"]
	g.leg_len = float(dims["thigh"]) + float(dims["shin"])
	g.hips_y = float(dims["hips_y"])
	g.skel = Skeleton3D.new()
	for i in range(NpcTemplate.BONES.size()):
		g.skel.add_bone(NpcTemplate.BONES[i])
	for i in range(NpcTemplate.BONES.size()):
		g.skel.set_bone_parent(i, NpcTemplate.PARENTS[i])
		g.skel.set_bone_rest(i, g.rests[i])
	g.skel.reset_bone_poses()
	g.add_child(g.skel)
	g.mesh = MeshInstance3D.new()
	g.mesh.mesh = tpl["mesh"]
	g.mesh.skin = tpl["skin"]
	g.mesh.material_override = NpcTemplate.material()
	g.mesh.layers = 1 | 2
	g.mesh.visibility_range_end = 85.0
	g.mesh.visibility_range_end_margin = 8.0
	g.skel.add_child(g.mesh)
	g.mesh.skeleton = NodePath("..")
	# Badekleidung: Männer oft oben ohne, Frauen Badeanzug; barfuß
	var skin: Color = NpcManager.SKIN[_rng.randi() % NpcManager.SKIN.size()]
	var suit: Color = SWIM_COLORS[_rng.randi() % SWIM_COLORS.size()]
	var top := skin if (gender == 0 and _rng.randf() < 0.75) else suit
	g.mesh.set_instance_shader_parameter("skin_col", skin)
	g.mesh.set_instance_shader_parameter("shirt_col", top)
	g.mesh.set_instance_shader_parameter("pants_col", suit if gender == 1 else SWIM_COLORS[_rng.randi() % SWIM_COLORS.size()])
	g.mesh.set_instance_shader_parameter("hair_col", NpcManager.HAIR[_rng.randi() % NpcManager.HAIR.size()])
	g.mesh.set_instance_shader_parameter("shoe_col", skin)
	g.mesh.set_instance_shader_parameter("accent_col", SWIM_COLORS[_rng.randi() % SWIM_COLORS.size()])
	g.skel.scale = Vector3.ONE * _rng.randf_range(0.9, 1.04)
	add_child(g)
	var pos: Vector3 = spec["pos"]
	var yaw: float = spec["yaw"]
	g.base = pos
	g.t = _rng.randf() * 10.0
	g.phase = _rng.randf() * TAU
	g.speed = _rng.randf_range(0.9, 1.25)
	g.position = pos
	g.rotation.y = yaw
	match g.pose:
		"walk":
			g.x0 = float(spec.get("x0", pos.x - 30.0))
			g.x1 = float(spec.get("x1", pos.x + 30.0))
			g.dir = 1.0 if _rng.randf() < 0.5 else -1.0
			g.animated = true
		"swim", "wade", "volley", "stand":
			g.animated = true
	_static_pose(g)
	guests.append(g)


func _rot(g: Guest, bone: int, rot: Vector3) -> void:
	g.skel.set_bone_pose_rotation(bone, Quaternion.from_euler(rot))


func _reset(g: Guest) -> void:
	for i in range(g.rests.size()):
		g.skel.set_bone_pose_rotation(i, Quaternion.IDENTITY)
	g.skel.set_bone_pose_position(0, g.rests[0].origin)
	g.skel.rotation = Vector3.ZERO
	g.skel.position = Vector3.ZERO


## Ruhende Posen (einmalig gesetzt).
func _static_pose(g: Guest) -> void:
	_reset(g)
	var sc := g.skel.scale.x
	match g.pose:
		"towel_back":
			# Auf dem Rücken: Körper liegt entlang +z (Kopf), Füße am Handtuchende
			g.skel.rotation = Vector3(PI * 0.5, 0, 0)
			g.skel.position = Vector3(0, 0.13, -0.82)
			_rot(g, B_HEAD, Vector3(0.15, _rng.randf_range(-0.4, 0.4), 0))
			var behind := _rng.randf() < 0.5
			for side in range(2):
				var sg := -1.0 if side == 0 else 1.0
				if behind:
					_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(0, 0, sg * 2.7))
					_rot(g, B_EL_L if side == 0 else B_EL_R, Vector3(1.9, 0, 0))
				else:
					_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(0, 0, sg * 0.25))
				_rot(g, B_HIP_L if side == 0 else B_HIP_R, Vector3(0.0, 0, sg * 0.06))
			if _rng.randf() < 0.4:
				_rot(g, B_HIP_R, Vector3(0.7, 0, 0.05))
				_rot(g, B_KNEE_R, Vector3(-1.3, 0, 0))
		"towel_front":
			g.skel.rotation = Vector3(-PI * 0.5, 0, 0)
			g.skel.position = Vector3(0, 0.13, 0.82)
			_rot(g, B_HEAD, Vector3(-0.5, _rng.randf_range(-0.8, 0.8), 0))
			for side in range(2):
				var sg := -1.0 if side == 0 else 1.0
				_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(0, 0, sg * 2.5))
				_rot(g, B_EL_L if side == 0 else B_EL_R, Vector3(1.5, 0, 0))
			_rot(g, B_KNEE_L, Vector3(-0.4 if _rng.randf() < 0.5 else 0.0, 0, 0))
		"towel_sit":
			# Sitzt auf dem Handtuch, Beine nach vorne, stützt sich hinten ab
			g.skel.position = Vector3(0, -(g.hips_y - 0.13) * sc, 0.25)
			_rot(g, B_SPINE, Vector3(0.28, 0, 0))
			_rot(g, B_HEAD, Vector3(-0.15, _rng.randf_range(-0.5, 0.5), 0))
			var knees_up := _rng.randf() < 0.5
			for side in range(2):
				var sg := -1.0 if side == 0 else 1.0
				if knees_up:
					_rot(g, B_HIP_L if side == 0 else B_HIP_R, Vector3(2.2, 0, sg * 0.15))
					_rot(g, B_KNEE_L if side == 0 else B_KNEE_R, Vector3(-2.0, 0, 0))
				else:
					_rot(g, B_HIP_L if side == 0 else B_HIP_R, Vector3(1.55, 0, sg * 0.08))
				_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(-0.7, 0, sg * 0.3))
		"lounger_lie", "lounger_sit":
			# Auf der Liege (Kopfende +z, Lehne hochgestellt): Beine waagrecht nach -z, Oberkörper zurückgelehnt
			var lie := g.pose == "lounger_lie"
			g.skel.position = Vector3(0, (0.42 - g.hips_y) * sc, 0.05)
			_rot(g, B_SPINE, Vector3(0.85 if lie else 0.25, 0, 0))
			_rot(g, B_HEAD, Vector3(-0.5 if lie else -0.1, _rng.randf_range(-0.3, 0.3), 0))
			for side in range(2):
				var sg := -1.0 if side == 0 else 1.0
				_rot(g, B_HIP_L if side == 0 else B_HIP_R, Vector3(1.55, 0, sg * 0.06))
				_rot(g, B_KNEE_L if side == 0 else B_KNEE_R, Vector3(-0.05 if lie else -0.3, 0, 0))
				_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(0.2, 0, sg * 0.35) if not lie or side == 0 else Vector3(0, 0, sg * 2.6))
				_rot(g, B_EL_L if side == 0 else B_EL_R, Vector3(0.4 if side == 0 or not lie else 1.8, 0, 0))
		_:
			pass


func _process(delta: float) -> void:
	var cam3d := get_viewport().get_camera_3d()
	if cam3d == null:
		return
	var cam := cam3d.global_position
	_lod_timer -= delta
	if _lod_timer <= 0.0:
		_lod_timer = 0.4
		for g in guests:
			var d := g.global_position.distance_to(cam)
			var lvl := 2 if d < 35.0 else (1 if d < 85.0 else 0)
			if lvl != g.detail:
				g.detail = lvl
				g.visible = lvl > 0
				g.mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lvl >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for g in guests:
		if not g.animated or g.detail == 0:
			continue
		g.t += delta
		match g.pose:
			"walk":
				_walk(g, delta)
			"swim":
				_swim(g, delta)
			"wade":
				_idle(g, delta, true)
			"volley":
				_volley(g, delta)
			_:
				_idle(g, delta, false)


func _walk(g: Guest, delta: float) -> void:
	var p := g.position
	p.x += g.dir * g.speed * delta
	if p.x > g.x1:
		g.dir = -1.0
	elif p.x < g.x0:
		g.dir = 1.0
	p.y = _plan.height_at(p.x, p.z)
	g.position = p
	g.rotation.y = lerp_angle(g.rotation.y, -PI * 0.5 if g.dir > 0.0 else PI * 0.5, 1.0 - exp(-4.0 * delta))
	var stride := 1.45 * g.leg_len / 0.855
	g.phase = fposmod(g.phase + g.speed * delta / stride * TAU, TAU)
	if g.detail < 2 and int(g.t * 20.0) % 3 != 0:
		return
	var ph := g.phase
	g.skel.set_bone_pose_position(0, g.rests[0].origin + Vector3(0, -0.026 * (0.5 - 0.5 * cos(2.0 * ph)), 0))
	_rot(g, B_HIPS, Vector3(0, -0.09 * sin(ph), 0))
	_rot(g, B_CHEST, Vector3(0, 0.15 * sin(ph), 0))
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		var lph := ph + (0.0 if side == 0 else PI)
		var sw := sin(lph)
		var swing := pow(maxf(0.0, cos(lph + 0.35)), 1.4)
		var hip_a := sw * 0.36
		var knee_a := -(swing * 0.78 + 0.05)
		_rot(g, B_HIP_L if side == 0 else B_HIP_R, Vector3(hip_a, 0, sg * 0.02))
		_rot(g, B_KNEE_L if side == 0 else B_KNEE_R, Vector3(knee_a, 0, 0))
		_rot(g, B_ANKLE_L if side == 0 else B_ANKLE_R, Vector3(-(hip_a + knee_a) * lerpf(0.85, 0.45, swing), 0, 0))
		_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(0.05 - sw * 0.3, 0, sg * 0.13))
		_rot(g, B_EL_L if side == 0 else B_EL_R, Vector3(0.2, 0, 0))


func _idle(g: Guest, delta: float, wading: bool) -> void:
	if int(g.t * 20.0) % (2 if g.detail >= 2 else 6) != 0:
		return
	var br := sin(g.t * 1.6)
	_rot(g, B_CHEST, Vector3(br * 0.015, sin(g.t * 0.3) * 0.2, 0))
	_rot(g, B_HEAD, Vector3(0.0, sin(g.t * 0.37 + g.phase) * 0.5, 0))
	if wading:
		var p := g.base
		p.y = _plan.height_at(p.x, p.z)
		g.position = p
		for side in range(2):
			var sg := -1.0 if side == 0 else 1.0
			_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(0.3, 0, sg * (0.5 + 0.1 * sin(g.t * 2.0 + side))))
			_rot(g, B_EL_L if side == 0 else B_EL_R, Vector3(0.6, 0, 0))
	else:
		for side in range(2):
			var sg := -1.0 if side == 0 else 1.0
			_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(0.05, 0, sg * 0.15))


func _swim(g: Guest, delta: float) -> void:
	var p := g.base
	var ang := g.t * 0.08 * g.speed + g.phase
	p.x += cos(ang) * 6.0
	p.z += sin(ang) * 3.0
	var wh := OceanWaves.height(p.x, p.z)
	p.y = wh - 0.32
	g.position = p
	var heading := Vector3(-sin(ang), 0, cos(ang))
	g.rotation.y = atan2(-heading.x, -heading.z)
	g.skel.rotation = Vector3(-1.15, 0, 0)
	g.skel.position = Vector3(0, -0.55, 0.45)
	if int(g.t * 20.0) % (2 if g.detail >= 2 else 5) != 0:
		return
	var ph := g.t * 3.2
	_rot(g, B_HEAD, Vector3(0.95, 0, 0))
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		var aph := ph + (0.0 if side == 0 else PI)
		_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(1.55 + 1.5 * sin(aph), 0, sg * 0.2))
		_rot(g, B_EL_L if side == 0 else B_EL_R, Vector3(0.3 + 0.4 * maxf(0.0, -sin(aph)), 0, 0))
		_rot(g, B_HIP_L if side == 0 else B_HIP_R, Vector3(0.25 * sin(ph * 2.0 + (0.0 if side == 0 else PI)), 0, 0))


func _volley(g: Guest, delta: float) -> void:
	var cyc := fposmod(g.t * 0.45 + g.phase, 1.0)
	var jump := sin(clampf((cyc - 0.8) / 0.2, 0.0, 1.0) * PI) * 0.45
	var p := g.base
	p.x += sin(g.t * 0.7 + g.phase) * 1.2
	p.y = _plan.height_at(p.x, p.z) + jump
	g.position = p
	if int(g.t * 20.0) % 2 != 0:
		return
	var ready := 1.0 - smoothstep(0.75, 0.82, cyc)
	g.skel.set_bone_pose_position(0, g.rests[0].origin + Vector3(0, -0.12 * ready, 0))
	_rot(g, B_SPINE, Vector3(-0.25 * ready, 0, 0))
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		_rot(g, B_HIP_L if side == 0 else B_HIP_R, Vector3(0.45 * ready, 0, sg * 0.1))
		_rot(g, B_KNEE_L if side == 0 else B_KNEE_R, Vector3(-0.8 * ready, 0, 0))
		var up := (1.0 - ready)
		_rot(g, B_SH_L if side == 0 else B_SH_R, Vector3(0.9 * ready, 0, sg * (0.3 + 2.4 * up)))
		_rot(g, B_EL_L if side == 0 else B_EL_R, Vector3(0.3, 0, 0))
