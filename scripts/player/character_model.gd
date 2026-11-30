class_name CharacterModel
extends Node3D
## Prozedural gebauter Cartoon-Charakter (Mann oder Frau) mit prozeduralen Animationen.
## Ursprung = Fußpunkt, Blickrichtung = -Z, rechts = +X.
##
## Der Besitzer (Player oder Menü) setzt pro Physik-Tick die Eingangswerte (speed, on_floor, ...)
## und ruft animate(delta) auf. Dadurch läuft die Animation synchron zur Physik und wird von der
## Physik-Interpolation geglättet.

enum Mode { LOCOMOTION, JUMP_GRAB, HANG, CLIMB_UP, MANTLE, SIT, CAR_ENTER }

const JOINTS: Array[String] = [
	"hips", "spine", "chest", "neck", "head",
	"shoulder_l", "elbow_l", "wrist_l", "fingers_l",
	"shoulder_r", "elbow_r", "wrist_r", "fingers_r",
	"hip_l", "knee_l", "ankle_l", "hip_r", "knee_r", "ankle_r",
]

# ---------------- Eingänge (vom Besitzer gesetzt) ----------------
var speed := 0.0
var on_floor := true
var vertical_speed := 0.0
var crouch_target := 0.0
var mode: int = Mode.LOCOMOTION
var climb_progress := 0.0
var hand_target_l := Vector3.ZERO
var hand_target_r := Vector3.ZERO
var ik_target_weight := 0.0
var shimmy_velocity := 0.0
var exhaustion := 0.0
var turn_rate := 0.0
var wave_target := 0.0
var idle_look_around := true

# ---------------- Proportionen ----------------
var gender := 0
var dims := {}
var hang_reach := 2.0          ## Fuß -> Griffpunkt bei gestreckten Armen über dem Kopf
var stand_height := 1.78
var crouch_height := 1.2
var camera_height := 1.45
var grip_half_width := 0.2

# ---------------- Knochen ----------------
var hips: Node3D
var spine: Node3D
var chest: Node3D
var neck: Node3D
var head: Node3D
var shoulder: Array[Node3D] = [null, null]
var elbow: Array[Node3D] = [null, null]
var wrist: Array[Node3D] = [null, null]
var fingers: Array[Node3D] = [null, null]
var hip: Array[Node3D] = [null, null]
var knee: Array[Node3D] = [null, null]
var ankle: Array[Node3D] = [null, null]
var eyes: Array[Node3D] = []
var brows: Array[Node3D] = []
var mouth: MeshInstance3D
var _hips_rest := Vector3.ZERO
var _ponytail: Array[Node3D] = []
var _pony_anchor_local := Vector3.ZERO
var _pony_points: Array[Vector3] = []
var _pony_prev: Array[Vector3] = []
var _pony_seg := 0.075

# ---------------- interner Animationszustand ----------------
var _t := 0.0
var _phase := 0.0
var _spd := 0.0
var _run := 0.0
var _crouch := 0.0
var _air := 0.0
var _land := 0.0
var _ik_w := 0.0
var _lean := 0.0
var _wave := 0.0
var _blink_timer := 2.5
var _blink_t := -1.0
var _look_yaw := 0.0
var _look_target := 0.0
var _look_timer := 3.0
var _last_mode := Mode.LOCOMOTION
var _blend_t := 1.0
var _snapshot := {}
var _current := {}
var _rng := RandomNumberGenerator.new()


# ============================================================================================
# Aufbau
# ============================================================================================

func build(g: int) -> void:
	gender = g
	_rng.randomize()
	for c in get_children():
		c.queue_free()
	dims = _male_dims() if g == Game.Gender.MALE else _female_dims()
	var col: Dictionary = dims["colors"]
	var mats := _make_materials(col)

	_hips_rest = Vector3(0, dims["hips_y"], 0)
	hips = _bone(self, "Hips", _hips_rest)
	spine = _bone(hips, "Spine", Vector3(0, dims["spine_len"], 0))
	chest = _bone(spine, "Chest", Vector3(0, dims["chest_len"], 0))
	neck = _bone(chest, "Neck", Vector3(0, dims["neck_len"], 0))
	head = _bone(neck, "Head", Vector3(0, dims["head_len"], 0))

	# Rumpf
	_part(chest, MeshFactory.loft(dims["torso"], 28, 2.25, 0.012, 0.015, 4, 1), mats["shirt"])
	_part(hips, MeshFactory.loft(dims["pelvis"], 28, 2.25, 0.01, 0.035, 5, 1), mats["pants"])
	var nr: float = dims["neck_r"]
	_part(neck, MeshFactory.limb(0.15, nr, nr * 1.12, 14), mats["skin"], Vector3(0, 0.1, 0.004))

	_build_head(mats)

	# Arme
	var sh: Vector3 = dims["shoulder"]
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		shoulder[side] = _bone(chest, "Shoulder" + _sfx(side), Vector3(sh.x * sg, sh.y, sh.z))
		var ua: Vector2 = dims["upper_arm_r"]
		var fa: Vector2 = dims["forearm_r"]
		_part(shoulder[side], MeshFactory.limb(dims["upper_arm"], ua.x, ua.y, 14, 0.06, 0.3), mats["skin"])
		var sl: float = dims["sleeve"]
		var sleeve_profile: Array = [Vector4(0.0, ua.x + 0.012, ua.x + 0.012, 0.0), Vector4(-sl, ua.x + 0.008, ua.x + 0.008, 0.0)]
		_part(shoulder[side], MeshFactory.loft(sleeve_profile, 18, 2.0, ua.x + 0.012, 0.003, 5, 1), mats["shirt"])
		elbow[side] = _bone(shoulder[side], "Elbow" + _sfx(side), Vector3(0, -dims["upper_arm"], 0))
		_part(elbow[side], MeshFactory.limb(dims["forearm"], fa.x, fa.y, 14, 0.08, 0.25), mats["skin"])
		wrist[side] = _bone(elbow[side], "Wrist" + _sfx(side), Vector3(0, -dims["forearm"], 0))
		var hs: float = dims["hand_scale"]
		_part(wrist[side], MeshFactory.ellipsoid(Vector3(0.02, 0.04, 0.033) * hs, 14, 10), mats["skin"], Vector3(0, -0.036 * hs, 0))
		var thumb := _part(wrist[side], MeshFactory.limb(0.042 * hs, 0.0105 * hs, 0.0085 * hs, 8), mats["skin"],
				Vector3(0.004 * -sg, -0.018 * hs, -0.026 * hs))
		thumb.rotation = Vector3(-0.75, 0.0, sg * 0.25)
		fingers[side] = _bone(wrist[side], "Fingers" + _sfx(side), Vector3(0, -0.068 * hs, 0))
		_part(fingers[side], MeshFactory.limb(0.056 * hs, 0.0125 * hs, 0.0105 * hs, 10, 0.0, 0.35, 0.0, 1.65), mats["skin"])

	# Beine
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		hip[side] = _bone(hips, "Hip" + _sfx(side), Vector3(dims["hip_x"] * sg, -dims["hip_drop"], 0))
		var th: Vector2 = dims["thigh_r"]
		var sn: Vector2 = dims["shin_r"]
		_part(hip[side], MeshFactory.limb(dims["thigh"], th.x, th.y, 16, 0.04, 0.3), mats["pants"])
		knee[side] = _bone(hip[side], "Knee" + _sfx(side), Vector3(0, -dims["thigh"], 0))
		_part(knee[side], MeshFactory.limb(dims["shin"], sn.x, sn.y, 16, 0.1, 0.3, 0.3), mats["pants"])
		ankle[side] = _bone(knee[side], "Ankle" + _sfx(side), Vector3(0, -dims["shin"], 0))
		var shoe: Vector3 = dims["shoe"]
		var ah: float = dims["ankle_h"]
		_part(ankle[side], MeshFactory.rounded_box(shoe, 0.034, 3), mats["shoe"], Vector3(0, -ah + 0.012 + shoe.y * 0.5, -shoe.z * 0.24))
		_part(ankle[side], MeshFactory.rounded_box(Vector3(shoe.x + 0.008, 0.024, shoe.z + 0.012), 0.011, 2), mats["sole"],
				Vector3(0, -ah + 0.012, -shoe.z * 0.24))
		_part(ankle[side], MeshFactory.rounded_box(Vector3(shoe.x + 0.002, 0.014, shoe.z * 0.5), 0.006, 2), mats["accent"],
				Vector3(0, -ah + 0.03, -shoe.z * 0.18))

	# Abgeleitete Maße für den Controller
	var shoulder_y: float = dims["hips_y"] + dims["spine_len"] + dims["chest_len"] + sh.y
	hang_reach = shoulder_y + dims["upper_arm"] + dims["forearm"] + 0.075
	stand_height = dims["height"]
	crouch_height = stand_height * 0.66
	camera_height = shoulder_y + 0.06
	grip_half_width = sh.x + 0.03
	_current = _zero_pose()
	_snapshot = _zero_pose()
	reset_secondary()


func _sfx(side: int) -> String:
	return "L" if side == 0 else "R"


func _bone(parent: Node3D, bone_name: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = bone_name
	n.position = pos
	parent.add_child(n)
	return n


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.layers = 1 | 2   # Ebene 2: Charakter-Fülllicht
	parent.add_child(mi)
	return mi


func _make_materials(col: Dictionary) -> Dictionary:
	var m := {}
	var skin := StandardMaterial3D.new()
	skin.albedo_color = col["skin"]
	skin.roughness = 0.58
	skin.rim_enabled = true
	skin.rim = 0.28
	skin.rim_tint = 0.55
	# Kein Subsurface-Scattering (kostet einen eigenen Bildschirm-Pass) – weiches Licht über Rim/Backlight
	skin.backlight_enabled = true
	skin.backlight = Color(0.32, 0.16, 0.12)
	m["skin"] = skin
	var skin_flat := skin.duplicate() as StandardMaterial3D
	skin_flat.backlight_enabled = false
	m["skin_flat"] = skin_flat
	var shirt := MeshFactory.material(col["shirt"], 0.9)
	shirt.rim_enabled = true
	shirt.rim = 0.18
	shirt.rim_tint = 0.6
	m["shirt"] = shirt
	var pants := MeshFactory.material(col["pants"], 0.82)
	pants.rim_enabled = true
	pants.rim = 0.15
	pants.rim_tint = 0.6
	m["pants"] = pants
	m["shoe"] = MeshFactory.material(Color(0.96, 0.96, 0.95), 0.55)
	m["sole"] = MeshFactory.material(Color(0.82, 0.82, 0.86), 0.7)
	m["accent"] = MeshFactory.material(col["accent"], 0.6)
	var hair := MeshFactory.material(col["hair"], 0.48)
	hair.cull_mode = BaseMaterial3D.CULL_DISABLED
	hair.rim_enabled = true
	hair.rim = 0.3
	hair.rim_tint = 0.4
	m["hair"] = hair
	m["brow"] = MeshFactory.material((col["hair"] as Color).darkened(0.25), 0.6)
	m["eye_white"] = MeshFactory.material(Color(0.97, 0.96, 0.94), 0.18)
	m["iris"] = MeshFactory.material(col["iris"], 0.25)
	m["pupil"] = MeshFactory.material(Color(0.03, 0.03, 0.05), 0.1)
	var hl := StandardMaterial3D.new()
	hl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hl.albedo_color = Color(1, 1, 1)
	m["highlight"] = hl
	m["lip"] = MeshFactory.material(col["lip"], 0.45)
	m["tie"] = MeshFactory.material(col["accent"], 0.5)
	return m


func _build_head(mats: Dictionary) -> void:
	var skull: Vector3 = dims["skull"]
	var cy: float = dims["skull_cy"]
	_part(head, MeshFactory.ellipsoid(skull, 30, 20), mats["skin"], Vector3(0, cy, 0))
	var jaw: Vector3 = dims["jaw"]
	_part(head, MeshFactory.ellipsoid(jaw, 24, 16), mats["skin"], Vector3(0, cy - 0.055, -0.024))
	for sg in [-1.0, 1.0]:
		var ear := _part(head, MeshFactory.ellipsoid(Vector3(0.016, 0.03, 0.021), 12, 8), mats["skin_flat"],
				Vector3(sg * (skull.x - 0.004), cy - 0.012, 0.008))
		ear.rotation.y = sg * 0.3
	var nose: Vector3 = dims["nose"]
	var nz := -skull.z + 0.006
	_part(head, MeshFactory.ellipsoid(nose, 12, 10), mats["skin_flat"], Vector3(0, cy - 0.022, nz - nose.z * 0.2))

	# Augen (Pivot für Blinzeln)
	var es: Vector3 = dims["eye"]
	var ex: float = dims["eye_x"]
	var eye_y := cy - 0.004
	var surf_z := -skull.z * sqrt(maxf(0.0, 1.0 - pow(ex / skull.x, 2.0) - pow(0.004 / skull.y, 2.0)))
	var ez := surf_z + es.z - 0.0045
	for sg in [-1.0, 1.0]:
		var pivot := _bone(head, "Eye", Vector3(sg * ex, eye_y, ez))
		pivot.rotation.y = -sg * 0.18
		_part(pivot, MeshFactory.ellipsoid(es, 16, 12), mats["eye_white"])
		# Oberlid (Hautfarbe) für einen entspannten, freundlichen Blick
		_part(pivot, MeshFactory.ellipsoid(es * Vector3(1.1, 1.08, 1.2), 18, 8, 0.29), mats["skin_flat"], Vector3(0, 0.0005, 0.0))
		_part(pivot, MeshFactory.ellipsoid(Vector3(es.x * 0.64, es.y * 0.64, 0.005), 14, 8), mats["iris"], Vector3(0, -0.001, -es.z + 0.0035))
		_part(pivot, MeshFactory.ellipsoid(Vector3(es.x * 0.3, es.y * 0.31, 0.004), 10, 6), mats["pupil"], Vector3(0, -0.001, -es.z + 0.001))
		var hl := _part(pivot, MeshFactory.ellipsoid(Vector3(0.0048, 0.0048, 0.002), 8, 6), mats["highlight"],
				Vector3(es.x * 0.22, es.y * 0.25, -es.z - 0.0005))
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eyes.append(pivot)
		# Augenbraue
		var brow_pivot := _bone(head, "Brow", Vector3(sg * (ex + 0.002), eye_y + es.y + 0.015, ez - 0.003))
		var brow := _part(brow_pivot, MeshFactory.limb(0.036, 0.0078, 0.0055, 8), mats["brow"], Vector3(-sg * 0.018, 0, 0))
		brow.rotation.z = sg * (PI * 0.5 + 0.03)
		# Wimpernlinie definiert die Augen (bei der Frau kräftiger)
		var lash_r := 0.0036 if gender == Game.Gender.FEMALE else 0.0026
		var lash_line := _part(head, MeshFactory.torus_arc(es.x * 1.0, lash_r, 2.3, 14, 6), mats["pupil"],
				Vector3(sg * ex, eye_y + es.y * 0.55, ez - es.z * 0.66))
		lash_line.rotation = Vector3(-0.25, -sg * 0.18, PI)
		brows.append(brow_pivot)
		if gender == Game.Gender.FEMALE:
			var lash := _part(head, MeshFactory.limb(0.012, 0.0028, 0.0012, 6), mats["pupil"],
					Vector3(sg * (ex + es.x * 0.95), eye_y + es.y * 0.55, ez - es.z * 0.3))
			lash.rotation = Vector3(0.0, 0.0, sg * 2.3)

	# Mund
	var mouth_y := cy - 0.054
	var jz := -0.024 - jaw.z
	mouth = _part(head, MeshFactory.torus_arc(0.024, dims["lip_r"], 1.45, 14, 8), mats["lip"], Vector3(0, mouth_y, jz + 0.0025))
	mouth.rotation.x = -0.12

	# Haare
	var hr: Vector3 = skull * dims["hair_scale"]
	var hair_center := Vector3(0, cy + 0.006, 0.004)
	if gender == Game.Gender.MALE:
		var hairline := func(d: Vector2) -> float:
			var z := d.y
			var fringe := 0.07 * sin(atan2(d.y, d.x) * 11.0) * smoothstep(0.1, -0.7, z)
			var sideburn := 0.3 * exp(-pow((z + 0.25) / 0.16, 2.0)) * smoothstep(0.75, 0.98, absf(d.x))
			return 1.62 + 0.52 * z + fringe + sideburn - 0.1 * smoothstep(-0.3, -0.95, z)
		var tuft := func(u: float, v: float) -> float:
			var front := maxf(0.0, -sin(u * TAU))
			var quiff := 0.15 * pow(front, 1.4) * sin(clampf(v * 1.15, 0.0, 1.0) * PI)
			return quiff + 0.025 * sin(u * TAU * 9.0) * sin(v * PI * 2.0) * v + 0.012 * sin(u * TAU * 23.0) * v + 0.008
		_part(head, MeshFactory.hair_cap(hr, hairline, tuft, 48, 16), mats["hair"], hair_center)
	else:
		var hairline_f := func(d: Vector2) -> float:
			var z := d.y
			var side_fringe := 0.42 * smoothstep(-0.15, -0.9, z) * smoothstep(-0.25, 0.7, d.x)
			var temple := 0.35 * exp(-pow((z + 0.2) / 0.22, 2.0)) * smoothstep(0.7, 0.98, absf(d.x))
			return 1.62 + 0.62 * z + side_fringe + temple
		var tuft_f := func(u: float, v: float) -> float:
			var front := maxf(0.0, -sin(u * TAU))
			return 0.012 * sin(u * TAU * 14.0) * v + 0.025 + 0.035 * front * sin(clampf(v, 0.0, 1.0) * PI)
		_part(head, MeshFactory.hair_cap(hr, hairline_f, tuft_f, 48, 16), mats["hair"], hair_center)
		# Seitliche Strähnen
		for sg in [-1.0, 1.0]:
			var strand := _part(head, MeshFactory.limb(0.095, 0.011, 0.006, 8), mats["hair"],
					Vector3(sg * (skull.x * 0.93), cy + 0.01, -skull.z * 0.42))
			strand.rotation = Vector3(0.1, 0.0, sg * 0.1)
		# Pferdeschwanz mit Haargummi
		_pony_anchor_local = Vector3(0, cy + skull.y * 0.62, skull.z * 0.88)
		var tie := _part(head, MeshFactory.ellipsoid(Vector3(0.024, 0.017, 0.024), 12, 8), mats["tie"], _pony_anchor_local)
		tie.rotation.x = 0.9
		var radii := [0.044, 0.05, 0.043, 0.03]
		for i in radii.size():
			var seg := Node3D.new()
			seg.name = "Pony%d" % i
			add_child(seg)
			seg.top_level = true
			var r: float = radii[i]
			_part(seg, MeshFactory.ellipsoid(Vector3(r, _pony_seg * 0.72, r * 0.9), 14, 10), mats["hair"], Vector3(0, -_pony_seg * 0.5, 0))
			_ponytail.append(seg)


func _male_dims() -> Dictionary:
	return {
		"height": 1.8, "hips_y": 0.97, "hip_x": 0.094, "hip_drop": 0.035,
		"thigh": 0.43, "shin": 0.425, "ankle_h": 0.08,
		"spine_len": 0.1, "chest_len": 0.17, "neck_len": 0.21, "head_len": 0.065,
		"shoulder": Vector3(0.172, 0.132, 0.01),
		"upper_arm": 0.26, "forearm": 0.24, "sleeve": 0.125, "hand_scale": 1.3,
		"upper_arm_r": Vector2(0.056, 0.046), "forearm_r": Vector2(0.047, 0.035),
		"thigh_r": Vector2(0.085, 0.058), "shin_r": Vector2(0.056, 0.043),
		"neck_r": 0.052,
		"skull": Vector3(0.106, 0.124, 0.116), "skull_cy": 0.12,
		"jaw": Vector3(0.084, 0.07, 0.088), "nose": Vector3(0.011, 0.015, 0.012),
		"eye": Vector3(0.026, 0.029, 0.016), "eye_x": 0.043, "lip_r": 0.0046,
		"hair_scale": Vector3(1.075, 1.07, 1.075),
		"shoe": Vector3(0.1, 0.075, 0.25),
		"crouch_drop": 0.4,
		"torso": [
			Vector4(0.215, 0.062, 0.058, 0.004),
			Vector4(0.198, 0.125, 0.085, 0.004),
			Vector4(0.17, 0.188, 0.104, 0.002),
			Vector4(0.125, 0.2, 0.116, -0.006),
			Vector4(0.05, 0.19, 0.12, -0.012),
			Vector4(-0.03, 0.176, 0.112, -0.006),
			Vector4(-0.11, 0.164, 0.104, 0.0),
			Vector4(-0.19, 0.183, 0.116, 0.0),
			Vector4(-0.232, 0.187, 0.119, 0.0),
		],
		"pelvis": [
			Vector4(0.13, 0.15, 0.094, 0.0),
			Vector4(0.06, 0.165, 0.104, 0.0),
			Vector4(-0.02, 0.172, 0.11, 0.004),
			Vector4(-0.07, 0.14, 0.096, 0.004),
		],
		"colors": {
			"skin": Color(0.9, 0.71, 0.59), "shirt": Color(0.45, 0.47, 0.52), "pants": Color(0.49, 0.62, 0.78),
			"hair": Color(0.29, 0.2, 0.15), "iris": Color(0.55, 0.36, 0.17), "lip": Color(0.66, 0.38, 0.35),
			"accent": Color(0.3, 0.55, 0.85),
		},
	}


func _female_dims() -> Dictionary:
	return {
		"height": 1.7, "hips_y": 0.92, "hip_x": 0.1, "hip_drop": 0.035,
		"thigh": 0.41, "shin": 0.4, "ankle_h": 0.075,
		"spine_len": 0.095, "chest_len": 0.16, "neck_len": 0.195, "head_len": 0.06,
		"shoulder": Vector3(0.152, 0.124, 0.01),
		"upper_arm": 0.245, "forearm": 0.225, "sleeve": 0.085, "hand_scale": 1.2,
		"upper_arm_r": Vector2(0.048, 0.039), "forearm_r": Vector2(0.04, 0.03),
		"thigh_r": Vector2(0.088, 0.055), "shin_r": Vector2(0.052, 0.039),
		"neck_r": 0.044,
		"skull": Vector3(0.101, 0.119, 0.111), "skull_cy": 0.115,
		"jaw": Vector3(0.074, 0.062, 0.082), "nose": Vector3(0.0095, 0.013, 0.011),
		"eye": Vector3(0.028, 0.032, 0.017), "eye_x": 0.041, "lip_r": 0.0056,
		"hair_scale": Vector3(1.07, 1.065, 1.075),
		"shoe": Vector3(0.09, 0.068, 0.225),
		"crouch_drop": 0.37,
		"torso": [
			Vector4(0.2, 0.052, 0.05, 0.004),
			Vector4(0.183, 0.108, 0.074, 0.004),
			Vector4(0.155, 0.16, 0.093, 0.0),
			Vector4(0.112, 0.162, 0.106, -0.01),
			Vector4(0.06, 0.15, 0.118, -0.022),
			Vector4(0.01, 0.135, 0.105, -0.012),
			Vector4(-0.07, 0.122, 0.09, 0.0),
			Vector4(-0.15, 0.16, 0.104, 0.0),
			Vector4(-0.19, 0.167, 0.109, 0.0),
		],
		"pelvis": [
			Vector4(0.12, 0.128, 0.086, 0.0),
			Vector4(0.05, 0.158, 0.1, 0.0),
			Vector4(-0.02, 0.176, 0.112, 0.006),
			Vector4(-0.065, 0.145, 0.098, 0.006),
		],
		"colors": {
			"skin": Color(0.95, 0.79, 0.68), "shirt": Color(0.94, 0.49, 0.42), "pants": Color(0.25, 0.35, 0.54),
			"hair": Color(0.55, 0.29, 0.17), "iris": Color(0.2, 0.62, 0.56), "lip": Color(0.86, 0.42, 0.46),
			"accent": Color(0.95, 0.5, 0.62),
		},
	}


# ============================================================================================
# Animation
# ============================================================================================

func trigger_land(impact_speed: float) -> void:
	_land = maxf(_land, clampf((impact_speed - 2.0) / 9.0, 0.0, 1.0))


func reset_secondary() -> void:
	_pony_points.clear()
	_pony_prev.clear()
	if _ponytail.is_empty() or head == null or not is_inside_tree():
		return
	var anchor := head.global_transform * _pony_anchor_local
	var down := (head.global_transform.basis * Vector3(0, -0.75, 0.66)).normalized()
	for i in range(_ponytail.size() + 1):
		var p := anchor + down * _pony_seg * i
		_pony_points.append(p)
		_pony_prev.append(p)


func animate(delta: float) -> void:
	if hips == null or delta <= 0.0:
		return
	_t += delta
	_update_blends(delta)

	# Moduswechsel weich überblenden
	if mode != _last_mode:
		_snapshot = _current.duplicate()
		_blend_t = 0.0
		_last_mode = mode
	_blend_t = minf(_blend_t + delta / 0.2, 1.0)

	var pose: Dictionary
	match mode:
		Mode.HANG:
			pose = _pose_hang()
		Mode.JUMP_GRAB:
			pose = _pose_jump_grab()
		Mode.CLIMB_UP:
			pose = _pose_climb(climb_progress)
		Mode.MANTLE:
			pose = _pose_mantle(climb_progress)
		Mode.SIT:
			pose = _pose_sit()
		Mode.CAR_ENTER:
			pose = _pose_car_enter(climb_progress)
		_:
			pose = _pose_locomotion()
	if _blend_t < 1.0:
		pose = _blend(_snapshot, pose, smoothstep(0.0, 1.0, _blend_t))
	_current = pose
	_apply_pose(pose)
	_apply_ik()
	_update_face(delta)
	_update_ponytail(delta)


func _update_blends(delta: float) -> void:
	var k_fast := 1.0 - exp(-12.0 * delta)
	_spd = lerpf(_spd, speed, k_fast)
	_run = lerpf(_run, smoothstep(3.3, 5.8, speed), 1.0 - exp(-6.0 * delta))
	_crouch = move_toward(_crouch, crouch_target, delta * 5.0)
	var air_target := 0.0 if on_floor else 1.0
	_air = move_toward(_air, air_target, delta * (9.0 if on_floor else 5.0))
	_land = move_toward(_land, 0.0, delta * 3.5)
	_ik_w = move_toward(_ik_w, ik_target_weight, delta * 7.0)
	_wave = move_toward(_wave, wave_target, delta * 4.0)
	var lean_target := clampf(-turn_rate * _spd * 0.035, -0.22, 0.22)
	_lean = lerpf(_lean, lean_target, 1.0 - exp(-6.0 * delta))
	# Schrittphase: an zurückgelegte Strecke gekoppelt -> keine rutschenden Füße
	var leg_len: float = dims["thigh"] + dims["shin"]
	var stride := lerpf(lerpf(1.45, 2.85, _run), 1.15, _crouch) * leg_len / 0.855
	if on_floor:
		_phase = fposmod(_phase + _spd * delta / stride * TAU, TAU)


func _zero_pose() -> Dictionary:
	var p := {"hips_pos": Vector3.ZERO}
	for j in JOINTS:
		p[j] = Vector3.ZERO
	return p


func _blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	var out := {}
	for k in b:
		var va: Vector3 = a.get(k, Vector3.ZERO)
		var vb: Vector3 = b[k]
		out[k] = va.lerp(vb, w)
	return out


func _add(p: Dictionary, key: String, v: Vector3) -> void:
	p[key] = (p[key] as Vector3) + v


func _j(base: String, side: int) -> String:
	return base + ("_l" if side == 0 else "_r")


## Beinbeugung, damit die Füße trotz abgesenkter Hüfte am Boden bleiben.
## Gibt (Hüfte, Knie, Knöchel)-Winkel zurück.
func _leg_bend_for_drop(drop: float) -> Vector3:
	var t: float = dims["thigh"]
	var s: float = dims["shin"]
	var full := t + s
	var d := clampf(full - drop, full * 0.32, full - 0.0001)
	var knee_inner := acos(clampf((t * t + s * s - d * d) / (2.0 * t * s), -1.0, 1.0))
	var hip_a := acos(clampf((t * t + d * d - s * s) / (2.0 * t * d), -1.0, 1.0))
	var knee_bend := PI - knee_inner
	return Vector3(hip_a, -knee_bend, knee_bend - hip_a)


func _pose_locomotion() -> Dictionary:
	var p := _zero_pose()
	var walk := clampf(_spd / 1.1, 0.0, 1.0)
	var run := _run * walk
	var cr := _crouch
	var ph := _phase
	var idle := 1.0 - walk

	# --- Leerlauf: Atmen, Gewichtsverlagerung, Umschauen ---
	var breath := sin(_t * (1.6 + exhaustion * 3.0))
	var sway := sin(_t * 0.42)
	_add(p, "hips_pos", Vector3(sway * 0.01 * idle, 0, 0))
	_add(p, "hips", Vector3(0, 0, sway * 0.025 * idle))
	_add(p, "spine", Vector3(0, 0, -sway * 0.02 * idle))
	_add(p, "chest", Vector3(breath * (0.012 + exhaustion * 0.035), 0, 0))
	_add(p, "head", Vector3(-breath * 0.008 + exhaustion * 0.08 * idle, _look_yaw * idle, 0))

	# --- Rumpf ---
	var lean := 0.035 * walk + 0.2 * run + cr * 0.34
	_add(p, "spine", Vector3(-lean * 0.6, 0, 0))
	_add(p, "chest", Vector3(-lean * 0.4, 0.15 * sin(ph) * walk * (1.0 + 0.4 * run), 0))
	_add(p, "hips", Vector3(0, -0.09 * sin(ph) * walk, _lean))
	_add(p, "head", Vector3(lean * 0.72, -0.06 * sin(ph) * walk, -_lean * 0.6))

	# --- Hüfthöhe: Wippen beim Gehen/Laufen, Ducken, Landung ---
	var walk_drop := 0.028 * (0.5 - 0.5 * cos(2.0 * ph))
	var run_drop := 0.05 * (0.5 + 0.5 * cos(2.0 * ph)) + 0.035
	var bob := lerpf(walk_drop, run_drop, _run) * walk
	var drop := bob + cr * float(dims["crouch_drop"]) + _land * 0.17
	_add(p, "hips_pos", Vector3(0, -drop, 0))
	var comp := _leg_bend_for_drop(drop)

	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		var lph := ph + (0.0 if side == 0 else PI)
		var sw := sin(lph)
		var swing := pow(maxf(0.0, cos(lph + 0.35)), 1.4)
		var stance := maxf(0.0, -cos(lph))
		# Beine
		var hip_amp := lerpf(0.36, 0.64, _run) * lerpf(1.0, 0.72, cr)
		var hip_a := sw * hip_amp * walk + 0.1 * run
		var knee_a := -(swing * lerpf(0.78, 1.6, _run) * lerpf(1.0, 0.7, cr) + stance * 0.3 * run + 0.05) * walk
		var ankle_a := -(hip_a + knee_a) * lerpf(0.85, 0.45, swing) + sin(lph - 0.9) * 0.18 * walk
		_add(p, _j("hip", side), Vector3(hip_a + comp.x, 0, sg * 0.02))
		_add(p, _j("knee", side), Vector3(knee_a + comp.y, 0, 0))
		_add(p, _j("ankle", side), Vector3(ankle_a + comp.z, 0, -sg * 0.02))
		# Arme (gegengleich zum Bein derselben Seite)
		var arm_sw := -sw * lerpf(0.3, 0.85, _run) * walk
		_add(p, _j("shoulder", side), Vector3(0.05 + arm_sw + 0.12 * run + 0.35 * cr, 0, sg * (0.13 + 0.06 * run - 0.04 * cr)))
		_add(p, _j("elbow", side), Vector3(0.18 + lerpf(0.0, 1.1, run) + maxf(0.0, arm_sw) * 0.5 + 0.6 * cr, 0, 0))
		_add(p, _j("wrist", side), Vector3(0, 0, -sg * 0.1))
		_add(p, _j("fingers", side), Vector3(0, 0, -sg * lerpf(0.35, 1.2, run)))

	# --- Winken (Menü) ---
	if _wave > 0.001:
		var w := _wave
		_add(p, "shoulder_r", Vector3(0.3 * w, 0, 2.55 * w))
		_add(p, "elbow_r", Vector3(0.0, 0.0, 0.0))
		p["elbow_r"] = (p["elbow_r"] as Vector3).lerp(Vector3(0.35 + sin(_t * 9.0) * 0.45, 0, 0), w)
		_add(p, "wrist_r", Vector3(0, -0.9 * w, 0))
		_add(p, "fingers_r", Vector3(0, 0, 0.3 * w))
		_add(p, "head", Vector3(0.05 * w, 0, -0.1 * w))
		_add(p, "spine", Vector3(0, 0, -0.05 * w))

	# --- Luft: Sprung / Fall ---
	if _air > 0.001:
		p = _blend(p, _pose_air(), smoothstep(0.0, 1.0, _air))
	return p


func _pose_air() -> Dictionary:
	var p := _zero_pose()
	var rise := smoothstep(-3.0, 3.5, vertical_speed)
	var fast_fall := smoothstep(-7.0, -15.0, vertical_speed)
	p["spine"] = Vector3(-0.08 * rise + 0.05, 0, 0)
	p["head"] = Vector3(0.1 - 0.3 * fast_fall, 0, 0)
	p["hip_l"] = Vector3(lerpf(0.12, 0.85, rise), 0, -0.05)
	p["knee_l"] = Vector3(lerpf(-0.32, -1.45, rise), 0, 0)
	p["ankle_l"] = Vector3(lerpf(0.12, 0.45, rise), 0, 0)
	p["hip_r"] = Vector3(lerpf(-0.08, 0.2, rise), 0, 0.05)
	p["knee_r"] = Vector3(lerpf(-0.18, -0.55, rise), 0, 0)
	p["ankle_r"] = Vector3(0.12, 0, 0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		var flail := sin(_t * 10.0 + side * 2.4) * 0.45 * fast_fall
		p[_j("shoulder", side)] = Vector3(lerpf(0.25, 0.55, rise) + flail, 0, sg * lerpf(1.05, 0.5, rise))
		p[_j("elbow", side)] = Vector3(lerpf(0.45, 0.8, rise), 0, 0)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * 0.3)
	return p


func _pose_hang() -> Dictionary:
	var p := _zero_pose()
	var sh := clampf(shimmy_velocity, -1.0, 1.0)
	var sw := sin(_t * 2.2) * 0.07 * (1.0 - absf(sh))
	var step := sin(_t * 9.0) * absf(sh)
	p["spine"] = Vector3(-0.06, 0, sh * 0.06)
	p["chest"] = Vector3(-0.04, 0, 0)
	p["head"] = Vector3(0.28, sh * 0.25, 0)
	p["hip_l"] = Vector3(0.28 + sw + step * 0.15, 0, -0.05 - sh * 0.18)
	p["knee_l"] = Vector3(-0.6 - sw, 0, 0)
	p["ankle_l"] = Vector3(0.35, 0, 0)
	p["hip_r"] = Vector3(0.14 - sw - step * 0.15, 0, 0.05 - sh * 0.18)
	p["knee_r"] = Vector3(-0.4 + sw, 0, 0)
	p["ankle_r"] = Vector3(0.3, 0, 0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		p[_j("shoulder", side)] = Vector3(2.8, 0, sg * 0.2)
		p[_j("elbow", side)] = Vector3(0.25, 0, 0)
		p[_j("wrist", side)] = Vector3(0, 0, -sg * 0.75)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * 1.35)
	return p


func _pose_jump_grab() -> Dictionary:
	var p := _pose_hang()
	p["hip_l"] = Vector3(0.15, 0, -0.04)
	p["knee_l"] = Vector3(-0.35, 0, 0)
	p["hip_r"] = Vector3(0.05, 0, 0.04)
	p["knee_r"] = Vector3(-0.2, 0, 0)
	p["head"] = Vector3(0.35, 0, 0)
	return p


func _pose_climb(pr: float) -> Dictionary:
	var p := _pose_hang()
	var a := smoothstep(0.0, 0.42, pr)
	var b := smoothstep(0.4, 0.72, pr)
	var c := smoothstep(0.72, 1.0, pr)
	var keep := 1.0 - c
	var kick := sin(pr * 16.0) * 0.18 * (1.0 - b)
	p["spine"] = Vector3(lerpf(lerpf(-0.06, -0.32, a), -0.6, b) * keep, 0, 0)
	p["chest"] = Vector3(lerpf(-0.04, -0.28, b) * keep, 0, 0)
	p["head"] = Vector3((lerpf(0.28, 0.05, a) + 0.35 * b) * keep, 0, 0)
	p["hip_r"] = Vector3(lerpf(lerpf(0.2, 0.65, a), 1.8, b) * keep, 0, 0.04 * keep)
	p["knee_r"] = Vector3(lerpf(lerpf(-0.45, -1.15, a), -2.15, b) * keep, 0, 0)
	p["ankle_r"] = Vector3(lerpf(0.25, 0.55, b) * keep, 0, 0)
	p["hip_l"] = Vector3((lerpf(0.1, 0.4, a) + kick - 0.35 * b) * keep, 0, -0.04 * keep)
	p["knee_l"] = Vector3((lerpf(-0.35, -0.95, a) - kick + 0.25 * b) * keep, 0, 0)
	p["ankle_l"] = Vector3(0.3 * keep, 0, 0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		p[_j("shoulder", side)] = Vector3(lerpf(2.8, 0.3, b) * keep + 0.05 * c, 0, sg * lerpf(0.2, 0.35, b) * keep + sg * 0.13 * c)
		p[_j("elbow", side)] = Vector3(lerpf(0.25, 1.2, a) * keep + 0.18 * c, 0, 0)
		p[_j("wrist", side)] = Vector3(0, 0, -sg * 0.75 * keep)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * (1.35 * keep + 0.35 * c))
	return p


func _pose_mantle(pr: float) -> Dictionary:
	var p := _zero_pose()
	var a := smoothstep(0.0, 0.3, pr)
	var b := smoothstep(0.25, 0.65, pr)
	var c := smoothstep(0.68, 1.0, pr)
	var keep := 1.0 - c
	p["spine"] = Vector3(-0.5 * a * keep, 0, 0)
	p["chest"] = Vector3(-0.22 * a * keep, 0, 0)
	p["head"] = Vector3(0.35 * a * keep, 0, 0)
	var drop := 0.16 * a * (1.0 - b)
	p["hips_pos"] = Vector3(0, -drop, 0)
	var comp := _leg_bend_for_drop(drop)
	p["hip_l"] = Vector3(comp.x + 1.25 * b * keep, 0, -0.05 * b)
	p["knee_l"] = Vector3(comp.y - 2.0 * b * keep, 0, 0)
	p["ankle_l"] = Vector3(comp.z + 0.5 * b * keep, 0, 0)
	p["hip_r"] = Vector3(comp.x + 1.55 * b * keep, 0, 0.05 * b)
	p["knee_r"] = Vector3(comp.y - 2.2 * b * keep, 0, 0)
	p["ankle_r"] = Vector3(comp.z + 0.5 * b * keep, 0, 0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		p[_j("shoulder", side)] = Vector3(lerpf(0.05, 0.9, a) * keep + 0.05 * c, 0, sg * 0.15)
		p[_j("elbow", side)] = Vector3(0.4 * keep + 0.18 * c, 0, 0)
		p[_j("wrist", side)] = Vector3(0, 0, -sg * 0.6 * keep)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * 0.5)
	return p


## Sitzen im Auto: Oberkörper leicht zurückgelehnt, Beine nach vorne in den Fußraum.
## Die Hände greifen per IK das Lenkrad (hand_target_l/r, ik_target_weight).
func _pose_sit() -> Dictionary:
	var p := _zero_pose()
	var breath := sin(_t * 1.5)
	p["spine"] = Vector3(0.16, 0, 0)
	p["chest"] = Vector3(0.02 + breath * 0.01, 0, 0)
	p["head"] = Vector3(-0.16, _look_yaw * 0.4, 0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		p[_j("hip", side)] = Vector3(1.5, 0, sg * 0.1)
		p[_j("knee", side)] = Vector3(-0.72, 0, 0)
		p[_j("ankle", side)] = Vector3(-0.62, 0, -sg * 0.05)
		p[_j("shoulder", side)] = Vector3(1.0, 0, sg * 0.2)
		p[_j("elbow", side)] = Vector3(0.7, 0, 0)
		p[_j("wrist", side)] = Vector3(0, 0, -sg * 0.3)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * 1.1)
	return p


## Ein-/Aussteigen: weicher Übergang Stehen -> Sitzen mit Ducken und Bein-Anheben.
func _pose_car_enter(s: float) -> Dictionary:
	var stand := _pose_locomotion()
	var sit := _pose_sit()
	var k := smoothstep(0.2, 0.95, s)
	var p := _blend(stand, sit, k)
	var duck := sin(clampf(s, 0.0, 1.0) * PI)
	_add(p, "spine", Vector3(-0.42 * duck, 0, 0))
	_add(p, "head", Vector3(0.25 * duck, 0, 0))
	var lift := sin(clampf((s - 0.15) / 0.55, 0.0, 1.0) * PI)
	_add(p, "hip_l", Vector3(0.9 * lift, 0, -0.1 * lift))
	_add(p, "knee_l", Vector3(-1.1 * lift, 0, 0))
	var drop := 0.12 * duck
	_add(p, "hips_pos", Vector3(0, -drop * (1.0 - k), 0))
	return p


func _apply_pose(p: Dictionary) -> void:
	hips.position = _hips_rest + (p["hips_pos"] as Vector3)
	hips.rotation = p["hips"]
	spine.rotation = p["spine"]
	chest.rotation = p["chest"]
	neck.rotation = p["neck"]
	head.rotation = p["head"]
	for side in range(2):
		shoulder[side].rotation = p[_j("shoulder", side)]
		elbow[side].rotation = p[_j("elbow", side)]
		wrist[side].rotation = p[_j("wrist", side)]
		fingers[side].rotation = p[_j("fingers", side)]
		hip[side].rotation = p[_j("hip", side)]
		knee[side].rotation = p[_j("knee", side)]
		ankle[side].rotation = p[_j("ankle", side)]


# ============================================================================================
# Arm-IK (zwei Knochen, analytisch)
# ============================================================================================

func _apply_ik() -> void:
	if _ik_w <= 0.001:
		return
	var push := 0.0
	if mode == Mode.CLIMB_UP:
		push = smoothstep(0.25, 0.55, climb_progress)
	elif mode == Mode.MANTLE:
		push = 1.0
	var seated := mode == Mode.SIT or mode == Mode.CAR_ENTER
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		var pole := Vector3(sg * 1.0, -0.4, 0.5).lerp(Vector3(sg * 0.55, -0.15, 1.0), push).normalized()
		if seated:
			pole = Vector3(sg * 0.9, -0.8, 0.3).normalized()
		var target := hand_target_l if side == 0 else hand_target_r
		var res := _solve_arm(side, target, pole)
		var q_fk := shoulder[side].quaternion
		shoulder[side].quaternion = q_fk.slerp(res[0], _ik_w)
		var e: Vector3 = elbow[side].rotation
		elbow[side].rotation = Vector3(lerpf(e.x, res[1], _ik_w), e.y * (1.0 - _ik_w), e.z * (1.0 - _ik_w))


## Löst die Armkette so, dass das Handgelenk den Zielpunkt (Welt) erreicht.
## Rückgabe: [Quaternion Schulter (lokal zur Brust), float Ellbogenwinkel]
func _solve_arm(side: int, target_world: Vector3, pole: Vector3) -> Array:
	var l1: float = dims["upper_arm"]
	var l2: float = dims["forearm"]
	var chest_xf := chest.global_transform
	var t_local := chest_xf.affine_inverse() * target_world
	var s := shoulder[side].position
	var d := t_local - s
	var dist := clampf(d.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.002)
	var n := d.normalized() if d.length_squared() > 1e-8 else Vector3.DOWN
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var a := acos(cos_a)
	var cos_b := clampf((l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2), -1.0, 1.0)
	var elbow_bend := PI - acos(cos_b)
	var p_perp := pole - n * pole.dot(n)
	if p_perp.length_squared() < 1e-6:
		p_perp = Vector3.BACK - n * n.z
	p_perp = p_perp.normalized()
	var u := (n * cos(a) + p_perp * sin(a)).normalized()
	var elbow_pos := s + u * l1
	var f := ((s + n * dist) - elbow_pos).normalized()
	var y_axis := -u
	var fz := f - u * f.dot(u)
	var z_axis: Vector3
	if fz.length_squared() < 1e-6:
		z_axis = (p_perp - u * p_perp.dot(u)).normalized()
	else:
		z_axis = -fz.normalized()
	var x_axis := y_axis.cross(z_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis).orthonormalized()
	return [basis.get_rotation_quaternion(), elbow_bend]


# ============================================================================================
# Gesicht & Sekundärbewegung
# ============================================================================================

func _update_face(delta: float) -> void:
	# Blinzeln
	_blink_timer -= delta
	if _blink_timer <= 0.0 and _blink_t < 0.0:
		_blink_t = 0.0
		_blink_timer = _rng.randf_range(2.0, 5.5)
		if _rng.randf() < 0.18:
			_blink_timer = 0.25
	var lid := 0.0
	if _blink_t >= 0.0:
		_blink_t += delta
		lid = sin(clampf(_blink_t / 0.16, 0.0, 1.0) * PI)
		if _blink_t >= 0.16:
			_blink_t = -1.0
	for e in eyes:
		e.scale = Vector3(1.0, maxf(1.0 - lid * 0.92, 0.08), 1.0)
	# Umschauen im Stand
	_look_timer -= delta
	if _look_timer <= 0.0:
		_look_timer = _rng.randf_range(2.5, 6.0)
		_look_target = _rng.randf_range(-0.55, 0.55) if (idle_look_around and _rng.randf() < 0.6) else 0.0
	var moving := _spd > 0.4 or mode != Mode.LOCOMOTION
	_look_yaw = lerpf(_look_yaw, 0.0 if moving else _look_target, 1.0 - exp(-3.0 * delta))
	# Erschöpfung: Mund öffnet sich, Brauen heben sich
	var tired := smoothstep(0.55, 1.0, exhaustion)
	mouth.scale = Vector3(1.0 - tired * 0.25, 1.0 + tired * 1.6, 1.0)
	for i in brows.size():
		brows[i].rotation.z = (-1.0 if i == 0 else 1.0) * tired * -0.25


func _update_ponytail(delta: float) -> void:
	if _ponytail.is_empty():
		return
	if _pony_points.size() != _ponytail.size() + 1:
		reset_secondary()
		if _pony_points.is_empty():
			return
	var head_xf := head.global_transform
	var anchor := head_xf * _pony_anchor_local
	var rest_dir := (head_xf.basis * Vector3(0, -0.72, 0.7)).normalized()
	var head_center := head_xf * Vector3(0, float(dims["skull_cy"]), 0)
	var head_r: float = (dims["skull"] as Vector3).y * 1.12
	_pony_points[0] = anchor
	_pony_prev[0] = anchor
	var g := Vector3(0, -9.8, 0) * delta * delta
	for i in range(1, _pony_points.size()):
		var vel := (_pony_points[i] - _pony_prev[i]) * 0.9
		_pony_prev[i] = _pony_points[i]
		_pony_points[i] += vel + g
	for _iter in range(3):
		for i in range(1, _pony_points.size()):
			var prev := _pony_points[i - 1]
			var desired := prev + rest_dir * _pony_seg
			var p := _pony_points[i].lerp(desired, 0.12)
			var dir := p - prev
			if dir.length_squared() < 1e-8:
				dir = rest_dir
			p = prev + dir.normalized() * _pony_seg
			var to_c := p - head_center
			if to_c.length() < head_r:
				p = head_center + to_c.normalized() * head_r
			_pony_points[i] = p
	for i in range(_ponytail.size()):
		var a := _pony_points[i]
		var b := _pony_points[i + 1]
		var y_axis := (a - b).normalized()
		var ref := head_xf.basis.x
		var z_axis := ref.cross(y_axis).normalized()
		if z_axis.length_squared() < 1e-6:
			z_axis = Vector3.BACK
		var x_axis := y_axis.cross(z_axis).normalized()
		_ponytail[i].global_transform = Transform3D(Basis(x_axis, y_axis, z_axis), a)
