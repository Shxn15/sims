class_name CharacterModel
extends Node3D
## Prozedural gebauter Cartoon-Charakter mit prozeduralen Animationen. Das Aussehen (Körperform,
## Größe, Statur, Muskeln, Frisur, Kleidung, Farben, Bart, Brille) kommt aus einem Appearance-Dictionary.
## Ursprung = Fußpunkt, Blickrichtung = -Z, rechts = +X.
##
## Der Besitzer (Player, Menü, Kunde) setzt pro Physik-Tick die Eingangswerte (speed, on_floor, ...)
## und ruft animate(delta) auf. Dadurch läuft die Animation synchron zur Physik und wird von der
## Physik-Interpolation geglättet.

enum Mode { LOCOMOTION, JUMP_GRAB, HANG, CLIMB_UP, MANTLE, SIT, CAR_ENTER, CHAIR, SWIM, STRADDLE, LOUNGE }

## Armhaltung beim Tragen (Schulter nach vorne, Ellbogen gebeugt)
const CARRY_SHOULDER := 0.42
const CARRY_ELBOW := 1.3

static var _mesh_cache := {}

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
var carry := 0.0               ## 1 = trägt etwas mit beiden Händen vor dem Körper
var carry_wide := 1.0          ## 1 = breit (Tablett), 0 = eng (Becher, Tüte)
var eat := 0.0                 ## 1 = isst im Sitzen (Hand zum Mund)
var talk := 0.0                ## 1 = gestikuliert beim Bestellen

# ---------------- Aussehen & Proportionen ----------------
var appearance := {}
var mats := {}
var gender := 0
var dims := {}
var held_slot: Node3D          ## Halterung in der rechten Hand
var _cap: Node3D
var _uniform := false
var _saved_shirt := Color.WHITE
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
var _carry := 0.0
var _eat := 0.0
var _talk := 0.0


# ============================================================================================
# Aufbau
# ============================================================================================

## Baut die Standardfigur (0 = Mann, 1 = Frau), wie in Version 0.1.
func build(g: int) -> void:
	build_from(Appearance.default_for(g))


## Baut die Figur aus einem Aussehen (siehe Appearance): Körper, Frisur, Kleidung, Farben.
func build_from(app: Dictionary) -> void:
	appearance = Appearance.sanitize(app)
	gender = int(appearance["body"])
	_rng.randomize()
	for c in get_children():
		remove_child(c)
		c.queue_free()
	eyes.clear()
	brows.clear()
	_ponytail.clear()
	_pony_points.clear()
	_pony_prev.clear()
	_cap = null
	_uniform = false
	held_slot = null
	dims = _make_dims(appearance)
	var col: Dictionary = dims["colors"]
	mats = _make_materials(col)
	var top: int = appearance["top"]
	var bottom: int = appearance["bottom"]
	var dress := top == Appearance.TOP_DRESS
	var skirt := dress or bottom == 2
	var shorts := not dress and bottom == 1
	var long_pants := not skirt and not shorts

	_hips_rest = Vector3(0, dims["hips_y"], 0)
	hips = _bone(self, "Hips", _hips_rest)
	spine = _bone(hips, "Spine", Vector3(0, dims["spine_len"], 0))
	chest = _bone(spine, "Chest", Vector3(0, dims["chest_len"], 0))
	neck = _bone(chest, "Neck", Vector3(0, dims["neck_len"], 0))
	head = _bone(neck, "Head", Vector3(0, dims["head_len"], 0))

	# Rumpf
	var torso: Array = dims["torso"]
	var pelvis: Array = dims["pelvis"]
	_part(chest, _cached("torso" + _key_profile(torso), func() -> Mesh: return MeshFactory.loft(torso, 28, 2.25, 0.012, 0.015, 4, 1)), mats["shirt"])
	_part(hips, _cached("pelvis" + _key_profile(pelvis), func() -> Mesh: return MeshFactory.loft(pelvis, 28, 2.25, 0.01, 0.035, 5, 1)),
			mats["shirt"] if dress else mats["pants"])
	var nr: float = dims["neck_r"]
	_part(neck, _cached("neck" + _key([nr]), func() -> Mesh: return MeshFactory.limb(0.15, nr, nr * 1.12, 14)), mats["skin"], Vector3(0, 0.1, 0.004))
	if top == 3:
		_build_shirt_details()
	if skirt:
		_build_skirt(mats["shirt"] if dress else mats["pants"])

	_build_head()

	# Arme
	var sh: Vector3 = dims["shoulder"]
	var ua: Vector2 = dims["upper_arm_r"]
	var fa: Vector2 = dims["forearm_r"]
	var ual: float = dims["upper_arm"]
	var fal: float = dims["forearm"]
	var hs: float = dims["hand_scale"]
	var upper_mesh := _cached("ua" + _key([ual, ua.x, ua.y]), func() -> Mesh: return MeshFactory.limb(ual, ua.x, ua.y, 14, 0.06, 0.3))
	var fore_mesh := _cached("fa" + _key([fal, fa.x, fa.y]), func() -> Mesh: return MeshFactory.limb(fal, fa.x, fa.y, 14, 0.08, 0.25))
	var long_sleeves := top == 1 or top == 3
	var sleeve_len := 0.0
	match top:
		0:
			sleeve_len = dims["sleeve"]
		1, 3:
			sleeve_len = ual + 0.015
		4:
			sleeve_len = float(dims["sleeve"]) * 0.65
	var sleeve_mesh: Mesh = null
	if sleeve_len > 0.0:
		var r0 := ua.x + 0.012
		var r1 := lerpf(ua.x, ua.y, clampf(sleeve_len / ual, 0.0, 1.0)) + (0.01 if long_sleeves else 0.008)
		var sl := sleeve_len
		sleeve_mesh = _cached("sleeve" + _key([sl, r0, r1]), func() -> Mesh:
			var prof: Array = [Vector4(0.0, r0, r0, 0.0), Vector4(-sl, r1, r1, 0.0)]
			return MeshFactory.loft(prof, 18, 2.0, r0, 0.003, 5, 1))
	var cuff_mesh: Mesh = null
	var elbow_cap: Mesh = null
	if long_sleeves:
		var c0 := fa.x + 0.011
		var c1 := fa.y + 0.009
		var cl := fal * 0.94
		cuff_mesh = _cached("cuff" + _key([cl, c0, c1]), func() -> Mesh:
			var prof: Array = [Vector4(0.0, c0, c0, 0.0), Vector4(-cl, c1, c1, 0.0)]
			return MeshFactory.loft(prof, 16, 2.0, 0.004, 0.003, 3, 1))
		var er := ua.y + 0.011
		elbow_cap = _cached("elbowcap" + _key([er]), func() -> Mesh: return MeshFactory.ellipsoid(Vector3(er, er, er), 14, 10))
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		shoulder[side] = _bone(chest, "Shoulder" + _sfx(side), Vector3(sh.x * sg, sh.y, sh.z))
		_part(shoulder[side], upper_mesh, mats["skin"])
		if sleeve_mesh:
			_part(shoulder[side], sleeve_mesh, mats["shirt"])
		elbow[side] = _bone(shoulder[side], "Elbow" + _sfx(side), Vector3(0, -ual, 0))
		_part(elbow[side], fore_mesh, mats["skin"])
		if cuff_mesh:
			_part(elbow[side], cuff_mesh, mats["shirt"])
			_part(elbow[side], elbow_cap, mats["shirt"])
		wrist[side] = _bone(elbow[side], "Wrist" + _sfx(side), Vector3(0, -fal, 0))
		_part(wrist[side], _cached("palm" + _key([hs]), func() -> Mesh: return MeshFactory.ellipsoid(Vector3(0.02, 0.04, 0.033) * hs, 14, 10)),
				mats["skin"], Vector3(0, -0.036 * hs, 0))
		var thumb := _part(wrist[side], _cached("thumb" + _key([hs]), func() -> Mesh: return MeshFactory.limb(0.042 * hs, 0.0105 * hs, 0.0085 * hs, 8)),
				mats["skin"], Vector3(0.004 * -sg, -0.018 * hs, -0.026 * hs))
		thumb.rotation = Vector3(-0.75, 0.0, sg * 0.25)
		fingers[side] = _bone(wrist[side], "Fingers" + _sfx(side), Vector3(0, -0.068 * hs, 0))
		_part(fingers[side], _cached("fingers" + _key([hs]), func() -> Mesh: return MeshFactory.limb(0.056 * hs, 0.0125 * hs, 0.0105 * hs, 10, 0.0, 0.35, 0.0, 1.65)),
				mats["skin"])
	# Halterung für Gegenstände in der rechten Hand (z. B. Burger beim Essen)
	held_slot = _bone(wrist[1], "HeldSlot", Vector3(0.0, -0.075 * hs, -0.03))

	# Beine
	var th: Vector2 = dims["thigh_r"]
	var sn: Vector2 = dims["shin_r"]
	var tl: float = dims["thigh"]
	var snl: float = dims["shin"]
	var thigh_mesh := _cached("thigh" + _key([tl, th.x, th.y]), func() -> Mesh: return MeshFactory.limb(tl, th.x, th.y, 16, 0.04, 0.3))
	var shin_mesh := _cached("shin" + _key([snl, sn.x, sn.y]), func() -> Mesh: return MeshFactory.limb(snl, sn.x, sn.y, 16, 0.1, 0.3, 0.3))
	var shorts_mesh: Mesh = null
	if shorts:
		var s0 := th.x + 0.014
		var s1 := lerpf(th.x, th.y, 0.62) + 0.012
		var sl2 := tl * 0.62
		shorts_mesh = _cached("shorts" + _key([sl2, s0, s1]), func() -> Mesh:
			var prof: Array = [Vector4(0.0, s0, s0, 0.0), Vector4(-sl2, s1, s1, 0.0)]
			return MeshFactory.loft(prof, 18, 2.0, s0, 0.003, 5, 1))
	var shoe: Vector3 = dims["shoe"]
	var ah: float = dims["ankle_h"]
	var shoe_mesh := _cached("shoe" + _key([shoe.x, shoe.y, shoe.z]), func() -> Mesh: return MeshFactory.rounded_box(shoe, 0.034, 3))
	var sole_mesh := _cached("sole" + _key([shoe.x, shoe.z]), func() -> Mesh: return MeshFactory.rounded_box(Vector3(shoe.x + 0.008, 0.024, shoe.z + 0.012), 0.011, 2))
	var stripe_mesh := _cached("stripe" + _key([shoe.x, shoe.z]), func() -> Mesh: return MeshFactory.rounded_box(Vector3(shoe.x + 0.002, 0.014, shoe.z * 0.5), 0.006, 2))
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		hip[side] = _bone(hips, "Hip" + _sfx(side), Vector3(dims["hip_x"] * sg, -dims["hip_drop"], 0))
		_part(hip[side], thigh_mesh, mats["pants"] if long_pants else mats["skin"])
		if shorts_mesh:
			_part(hip[side], shorts_mesh, mats["pants"])
		knee[side] = _bone(hip[side], "Knee" + _sfx(side), Vector3(0, -tl, 0))
		_part(knee[side], shin_mesh, mats["pants"] if long_pants else mats["skin"])
		ankle[side] = _bone(knee[side], "Ankle" + _sfx(side), Vector3(0, -snl, 0))
		_part(ankle[side], shoe_mesh, mats["shoe"], Vector3(0, -ah + 0.012 + shoe.y * 0.5, -shoe.z * 0.24))
		_part(ankle[side], sole_mesh, mats["sole"], Vector3(0, -ah + 0.012, -shoe.z * 0.24))
		_part(ankle[side], stripe_mesh, mats["accent"], Vector3(0, -ah + 0.03, -shoe.z * 0.18))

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


## Meshes werden nach ihren Parametern zwischengespeichert: gleiche Körperteile (Augen, Hände,
## Frisuren ...) werden nur einmal erzeugt – wichtig für den Editor und viele Kunden.
static func _cached(key: String, maker: Callable) -> Mesh:
	var m: Mesh = _mesh_cache.get(key)
	if m == null:
		m = maker.call()
		_mesh_cache[key] = m
	return m


static func _key(values: Array) -> String:
	var s := ""
	for v in values:
		s += "_%.4f" % float(v)
	return s


static func _key_profile(profile: Array) -> String:
	var s := ""
	for r: Vector4 in profile:
		s += "_%.4f,%.4f,%.4f,%.4f" % [r.x, r.y, r.z, r.w]
	return s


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
	m["shoe"] = MeshFactory.material(col["shoe"], 0.55)
	m["sole"] = MeshFactory.material(Color(0.82, 0.82, 0.86), 0.7)
	m["accent"] = MeshFactory.material(col["accent"], 0.6)
	var hair := MeshFactory.material(col["hair"], 0.48)
	hair.cull_mode = BaseMaterial3D.CULL_DISABLED
	hair.rim_enabled = true
	hair.rim = 0.3
	hair.rim_tint = 0.4
	m["hair"] = hair
	m["brow"] = MeshFactory.material((col["hair"] as Color).darkened(0.25), 0.6)
	var beard := MeshFactory.material((col["hair"] as Color).darkened(0.12), 0.62)
	beard.cull_mode = BaseMaterial3D.CULL_DISABLED
	m["beard"] = beard
	m["eye_white"] = MeshFactory.material(Color(0.97, 0.96, 0.94), 0.18)
	m["iris"] = MeshFactory.material(col["iris"], 0.25)
	m["pupil"] = MeshFactory.material(Color(0.03, 0.03, 0.05), 0.1)
	var hl := StandardMaterial3D.new()
	hl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hl.albedo_color = Color(1, 1, 1)
	m["highlight"] = hl
	m["lip"] = MeshFactory.material(col["lip"], 0.45)
	m["tie"] = MeshFactory.material(col["accent"], 0.5)
	m["glasses"] = MeshFactory.material(Color(0.13, 0.13, 0.16), 0.35, 0.2)
	return m


func _build_head() -> void:
	var skull: Vector3 = dims["skull"]
	var cy: float = dims["skull_cy"]
	var g := gender
	var hair_style: int = appearance["hair"]
	_part(head, _cached("skull_%d" % g, func() -> Mesh: return MeshFactory.ellipsoid(skull, 30, 20)), mats["skin"], Vector3(0, cy, 0))
	var jaw: Vector3 = dims["jaw"]
	_part(head, _cached("jaw" + _key([jaw.x, jaw.y, jaw.z]), func() -> Mesh: return MeshFactory.ellipsoid(jaw, 24, 16)), mats["skin"], Vector3(0, cy - 0.055, -0.024))
	# Ohren (bei Bob/langen Haaren unter den Haaren versteckt)
	if hair_style != 2 and hair_style != 3:
		var ear_mesh := _cached("ear", func() -> Mesh: return MeshFactory.ellipsoid(Vector3(0.016, 0.03, 0.021), 12, 8))
		for sg in [-1.0, 1.0]:
			var ear := _part(head, ear_mesh, mats["skin_flat"], Vector3(sg * (skull.x - 0.004), cy - 0.012, 0.008))
			ear.rotation.y = sg * 0.3
	var nose: Vector3 = dims["nose"]
	var nz := -skull.z + 0.006
	_part(head, _cached("nose_%d" % g, func() -> Mesh: return MeshFactory.ellipsoid(nose, 12, 10)), mats["skin_flat"], Vector3(0, cy - 0.022, nz - nose.z * 0.2))

	# Augen (Pivot für Blinzeln)
	var es: Vector3 = dims["eye"]
	var ex: float = dims["eye_x"]
	var eye_y := cy - 0.004
	var surf_z := -skull.z * sqrt(maxf(0.0, 1.0 - pow(ex / skull.x, 2.0) - pow(0.004 / skull.y, 2.0)))
	var ez := surf_z + es.z - 0.0045
	var white_mesh := _cached("eyewhite_%d" % g, func() -> Mesh: return MeshFactory.ellipsoid(es, 16, 12))
	var lid_mesh := _cached("eyelid_%d" % g, func() -> Mesh: return MeshFactory.ellipsoid(es * Vector3(1.1, 1.08, 1.2), 18, 8, 0.29))
	var iris_mesh := _cached("iris_%d" % g, func() -> Mesh: return MeshFactory.ellipsoid(Vector3(es.x * 0.64, es.y * 0.64, 0.005), 14, 8))
	var pupil_mesh := _cached("pupil_%d" % g, func() -> Mesh: return MeshFactory.ellipsoid(Vector3(es.x * 0.3, es.y * 0.31, 0.004), 10, 6))
	var hl_mesh := _cached("eyehl", func() -> Mesh: return MeshFactory.ellipsoid(Vector3(0.0048, 0.0048, 0.002), 8, 6))
	var brow_mesh := _cached("brow", func() -> Mesh: return MeshFactory.limb(0.036, 0.0078, 0.0055, 8))
	var lash_r := 0.0036 if g == Game.Gender.FEMALE else 0.0026
	var lash_line_mesh := _cached("lashline_%d" % g, func() -> Mesh: return MeshFactory.torus_arc(es.x * 1.0, lash_r, 2.3, 14, 6))
	for sg in [-1.0, 1.0]:
		var pivot := _bone(head, "Eye", Vector3(sg * ex, eye_y, ez))
		pivot.rotation.y = -sg * 0.18
		_part(pivot, white_mesh, mats["eye_white"])
		# Oberlid (Hautfarbe) für einen entspannten, freundlichen Blick
		_part(pivot, lid_mesh, mats["skin_flat"], Vector3(0, 0.0005, 0.0))
		_part(pivot, iris_mesh, mats["iris"], Vector3(0, -0.001, -es.z + 0.0035))
		_part(pivot, pupil_mesh, mats["pupil"], Vector3(0, -0.001, -es.z + 0.001))
		var hl := _part(pivot, hl_mesh, mats["highlight"], Vector3(es.x * 0.22, es.y * 0.25, -es.z - 0.0005))
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		eyes.append(pivot)
		# Augenbraue
		var brow_pivot := _bone(head, "Brow", Vector3(sg * (ex + 0.002), eye_y + es.y + 0.015, ez - 0.003))
		var brow := _part(brow_pivot, brow_mesh, mats["brow"], Vector3(-sg * 0.018, 0, 0))
		brow.rotation.z = sg * (PI * 0.5 + 0.03)
		# Wimpernlinie definiert die Augen (bei der Frau kräftiger)
		var lash_line := _part(head, lash_line_mesh, mats["pupil"], Vector3(sg * ex, eye_y + es.y * 0.55, ez - es.z * 0.66))
		lash_line.rotation = Vector3(-0.25, -sg * 0.18, PI)
		brows.append(brow_pivot)
		if g == Game.Gender.FEMALE:
			var lash := _part(head, _cached("lash", func() -> Mesh: return MeshFactory.limb(0.012, 0.0028, 0.0012, 6)), mats["pupil"],
					Vector3(sg * (ex + es.x * 0.95), eye_y + es.y * 0.55, ez - es.z * 0.3))
			lash.rotation = Vector3(0.0, 0.0, sg * 2.3)

	# Mund
	var mouth_y := cy - 0.054
	var jz := -0.024 - jaw.z
	var lip_r: float = dims["lip_r"]
	mouth = _part(head, _cached("mouth_%d" % g, func() -> Mesh: return MeshFactory.torus_arc(0.024, lip_r, 1.45, 14, 8)), mats["lip"], Vector3(0, mouth_y, jz + 0.0025))
	mouth.rotation.x = -0.12

	# Bart
	var beard: int = appearance["beard"]
	if beard >= 1:
		var mus := _part(head, _cached("mustache", func() -> Mesh: return MeshFactory.torus_arc(0.03, 0.0088, 1.75, 14, 8)), mats["beard"],
				Vector3(0, mouth_y - 0.036, jz + 0.0035))
		mus.rotation = Vector3(0.1, 0.0, PI)
	if beard == 2:
		_part(head, _cached("beard" + _key([jaw.x, jaw.y, jaw.z]), func() -> Mesh: return _mesh_beard(jaw)), mats["beard"], Vector3(0, cy - 0.055, -0.024))

	# Brille
	if int(appearance["glasses"]) == 1:
		var ring := _cached("glass_ring", func() -> Mesh: return MeshFactory.torus_arc(0.028, 0.0034, TAU, 24, 6))
		var gz := ez - es.z - 0.007
		for sg in [-1.0, 1.0]:
			_part(head, ring, mats["glasses"], Vector3(sg * ex, eye_y + 0.002, gz))
			var a := Vector3(sg * (ex + 0.029), eye_y + 0.006, gz + 0.004)
			var b := Vector3(sg * (skull.x + 0.004), eye_y + 0.01, 0.012)
			var arm_len := a.distance_to(b)
			var arm := _part(head, _cached("glass_arm" + _key([arm_len]), func() -> Mesh: return MeshFactory.rounded_box(Vector3(0.004, 0.006, arm_len), 0.0018, 1)),
					mats["glasses"], (a + b) * 0.5)
			arm.basis = Basis.looking_at(b - a, Vector3.UP)
		var bridge_w := ex * 2.0 - 0.056
		_part(head, _cached("glass_bridge" + _key([bridge_w]), func() -> Mesh: return MeshFactory.rounded_box(Vector3(bridge_w, 0.005, 0.005), 0.002, 1)),
				mats["glasses"], Vector3(0, eye_y + 0.008, gz - 0.002))

	_build_hair()


## Frisuren. Alle Haar-Meshes hängen am Kopf-Knochen.
func _build_hair() -> void:
	var skull: Vector3 = dims["skull"]
	var cy: float = dims["skull_cy"]
	var style: int = appearance["hair"]
	var hr: Vector3 = skull * (dims["hair_scale"] as Vector3)
	var hair_center := Vector3(0, cy + 0.006, 0.004)
	var key := "hair_%d_%d" % [gender, style]
	match style:
		0:
			_part(head, _cached(key, func() -> Mesh: return _mesh_hair_short(hr)), mats["hair"], hair_center)
		1:
			_part(head, _cached(key, func() -> Mesh: return _mesh_hair_back(hr, true)), mats["hair"], hair_center)
			# Seitliche Strähnen
			var strand_mesh := _cached("strand", func() -> Mesh: return MeshFactory.limb(0.095, 0.011, 0.006, 8))
			for sg in [-1.0, 1.0]:
				var strand := _part(head, strand_mesh, mats["hair"], Vector3(sg * (skull.x * 0.93), cy + 0.01, -skull.z * 0.42))
				strand.rotation = Vector3(0.1, 0.0, sg * 0.1)
			# Pferdeschwanz mit Haargummi (schwingt mit, siehe _update_ponytail)
			_pony_anchor_local = Vector3(0, cy + skull.y * 0.62, skull.z * 0.88)
			var tie := _part(head, _cached("hairtie", func() -> Mesh: return MeshFactory.ellipsoid(Vector3(0.024, 0.017, 0.024), 12, 8)), mats["tie"], _pony_anchor_local)
			tie.rotation.x = 0.9
			var radii := [0.044, 0.05, 0.043, 0.03]
			for i in radii.size():
				var seg := Node3D.new()
				seg.name = "Pony%d" % i
				add_child(seg)
				seg.top_level = true
				var r: float = radii[i]
				var ps := _pony_seg
				_part(seg, _cached("pony%d" % i, func() -> Mesh: return MeshFactory.ellipsoid(Vector3(r, ps * 0.72, r * 0.9), 14, 10)), mats["hair"], Vector3(0, -_pony_seg * 0.5, 0))
				_ponytail.append(seg)
		2:
			_part(head, _cached(key, func() -> Mesh: return _mesh_hair_hanging(hr, 0.5, 0.58)), mats["hair"], hair_center)
		3:
			_part(head, _cached(key, func() -> Mesh: return _mesh_hair_hanging(hr, 1.15, 1.75)), mats["hair"], hair_center)
		4:
			_part(head, _cached(key, func() -> Mesh: return _mesh_hair_curly(hr)), mats["hair"], hair_center)
		5:
			_part(head, _cached(key, func() -> Mesh: return _mesh_hair_back(hr, false)), mats["hair"], hair_center)
			var bun_pos := Vector3(0, cy + skull.y * 0.74, skull.z * 0.55)
			_part(head, _cached("bun", func() -> Mesh: return MeshFactory.blob(0.06, 0.1, 77, Vector3(1.0, 0.85, 1.0), 18, 12, 3.0)), mats["hair"], bun_pos)
			var tie2 := _part(head, _cached("buntie", func() -> Mesh: return MeshFactory.torus_arc(0.04, 0.007, TAU, 18, 6)), mats["tie"],
					bun_pos + Vector3(0, -0.03, -0.012))
			tie2.rotation.x = PI * 0.5 - 0.6
		7:
			var buzz := skull * Vector3(1.025, 1.022, 1.025)
			_part(head, _cached("hair_buzz_%d" % gender, func() -> Mesh: return _mesh_hair_buzz(buzz)), mats["hair"], Vector3(0, cy + 0.002, 0.002))
		_:
			pass   # Glatze


static func _hairline_short(d: Vector2) -> float:
	var z := d.y
	var fringe := 0.07 * sin(atan2(d.y, d.x) * 11.0) * smoothstep(0.1, -0.7, z)
	var sideburn := 0.3 * exp(-pow((z + 0.25) / 0.16, 2.0)) * smoothstep(0.75, 0.98, absf(d.x))
	return 1.62 + 0.52 * z + fringe + sideburn - 0.1 * smoothstep(-0.3, -0.95, z)


## Kurzhaar mit Tolle (Standard Mann).
static func _mesh_hair_short(hr: Vector3) -> Mesh:
	var tuft := func(u: float, v: float) -> float:
		var front := maxf(0.0, -sin(u * TAU))
		var quiff := 0.15 * pow(front, 1.4) * sin(clampf(v * 1.15, 0.0, 1.0) * PI)
		return quiff + 0.025 * sin(u * TAU * 9.0) * sin(v * PI * 2.0) * v + 0.012 * sin(u * TAU * 23.0) * v + 0.008
	return MeshFactory.hair_cap(hr, _hairline_short, tuft, 48, 16)


## Zurückgekämmtes Haar (für Pferdeschwanz mit Seitenpony, für den Dutt ohne).
static func _mesh_hair_back(hr: Vector3, side_fringe: bool) -> Mesh:
	var hairline := func(d: Vector2) -> float:
		var z := d.y
		var fringe := 0.42 * smoothstep(-0.15, -0.9, z) * smoothstep(-0.25, 0.7, d.x) if side_fringe else 0.0
		var temple := 0.35 * exp(-pow((z + 0.2) / 0.22, 2.0)) * smoothstep(0.7, 0.98, absf(d.x))
		return 1.62 + 0.62 * z + fringe + temple
	var tuft := func(u: float, v: float) -> float:
		var front := maxf(0.0, -sin(u * TAU))
		return 0.012 * sin(u * TAU * 14.0) * v + 0.025 + 0.035 * front * sin(clampf(v, 0.0, 1.0) * PI)
	return MeshFactory.hair_cap(hr, hairline, tuft, 48, 16)


## Haare, die unterhalb der Kopfmitte gerade herabfallen (Bob, lange Haare).
## side/back: Länge unterhalb der Kopfmitte (in Kopfradien) an den Seiten / hinten.
static func _mesh_hair_hanging(hr: Vector3, side: float, back: float) -> Mesh:
	var hang_side := PI * 0.5 + side
	var hang_back := PI * 0.5 + back
	var f := func(u: float, v: float) -> Vector3:
		var th := u * TAU
		var dir := Vector2(cos(th), sin(th))
		var ph_end: float
		if dir.y >= 0.0:
			ph_end = lerpf(hang_side, hang_back, dir.y)
		else:
			# vorne: Pony über der Stirn, Gesicht bleibt frei
			var bangs := 1.2 + 0.05 * sin(th * 9.0)
			ph_end = lerpf(bangs, hang_side, smoothstep(0.6, 0.9, absf(dir.x)))
		var ph := v * ph_end
		var p: Vector3
		if ph <= PI * 0.5:
			p = Vector3(sin(ph) * dir.x, cos(ph), sin(ph) * dir.y) * hr
		else:
			var hang := ph - PI * 0.5
			var flare := 1.0 + 0.12 * hang
			p = Vector3(dir.x * hr.x * flare, -hang * hr.y, dir.y * hr.z * flare)
			p.z += hang * hr.y * 0.3 * maxf(dir.y, 0.0)
		return p * (1.0 + 0.02 + 0.01 * sin(th * 16.0) * v)
	return MeshFactory.param_surface(f, 52, 24)


## Lockenkopf: voluminös mit vielen kleinen Wellen.
static func _mesh_hair_curly(hr: Vector3) -> Mesh:
	var hairline := func(d: Vector2) -> float:
		var z := d.y
		return 1.58 + 0.56 * z - 0.06 * smoothstep(-0.3, -0.95, z)
	var tuft := func(u: float, v: float) -> float:
		var curls := 0.05 * sin(u * TAU * 12.0 + v * 8.0) * sin(v * PI * 6.0) * v
		return 0.15 * sin(clampf(v * 1.05, 0.0, 1.0) * PI * 0.5 + 0.5) + curls + 0.02
	return MeshFactory.hair_cap(hr * 1.03, hairline, tuft, 60, 22)


## Sehr kurz geschoren.
static func _mesh_hair_buzz(r: Vector3) -> Mesh:
	var hairline := func(d: Vector2) -> float:
		var z := d.y
		var sideburn := 0.25 * exp(-pow((z + 0.25) / 0.16, 2.0)) * smoothstep(0.75, 0.98, absf(d.x))
		return 1.6 + 0.5 * z + sideburn - 0.08 * smoothstep(-0.3, -0.95, z)
	var tuft := func(_u: float, _v: float) -> float:
		return 0.004
	return MeshFactory.hair_cap(r, hairline, tuft, 40, 12)


## Vollbart: Schale um Kinn und Wangen (lässt den Mund frei).
static func _mesh_beard(jaw: Vector3) -> Mesh:
	var r := jaw * Vector3(1.13, 1.1, 1.13)
	var f := func(u: float, v: float) -> Vector3:
		var th := lerpf(PI * 1.5 - 1.8, PI * 1.5 + 1.8, u)
		var side := absf(th - PI * 1.5) / 1.8
		var ph0 := lerpf(2.0, 1.02, smoothstep(0.3, 0.95, side))
		var ph := lerpf(ph0, PI * 0.95, v)
		return Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th)) * r
	return MeshFactory.param_surface(f, 26, 10)


## Hemdkragen und Knopfleiste (Oberteil "Hemd").
func _build_shirt_details() -> void:
	var torso: Array = dims["torso"]
	var top_row: Vector4 = torso[0]
	var nr: float = dims["neck_r"]
	var collar_mat := MeshFactory.material((dims["colors"]["shirt"] as Color).lightened(0.25), 0.85)
	var collar := _part(chest, _cached("collar" + _key([nr]), func() -> Mesh: return MeshFactory.torus_arc(nr + 0.014, 0.012, TAU * 0.8, 22, 6)),
			collar_mat, Vector3(0, top_row.x + 0.006, top_row.w + 0.006))
	# Bogenmitte nach hinten (Öffnung vorne), leicht nach vorne geneigt
	collar.basis = Basis(Vector3.RIGHT, -PI * 0.5 + 0.18)
	var button_mesh := _cached("button", func() -> Mesh: return MeshFactory.ellipsoid(Vector3(0.007, 0.007, 0.004), 8, 6))
	var button_mat := MeshFactory.material(Color(0.95, 0.95, 0.92), 0.4)
	for k in range(4):
		var y := top_row.x - 0.07 - k * 0.075
		var front_z := _profile_front_z(torso, y)
		_part(chest, button_mesh, button_mat, Vector3(0, y, front_z - 0.004))


## Vorderkante (z, negativ = vorne) eines Rumpfprofils auf Höhe y.
static func _profile_front_z(profile: Array, y: float) -> float:
	for i in range(profile.size() - 1):
		var a: Vector4 = profile[i]
		var b: Vector4 = profile[i + 1]
		if y <= a.x and y >= b.x:
			var t := (a.x - y) / maxf(a.x - b.x, 0.0001)
			return -lerpf(a.z, b.z, t) + lerpf(a.w, b.w, t)
	var last: Vector4 = profile[profile.size() - 1]
	return -last.z + last.w


## Rock bzw. Kleid-Rockteil: Glocke von der Taille bis über die Knie.
func _build_skirt(mat: Material) -> void:
	var pelvis: Array = dims["pelvis"]
	var top_row: Vector4 = pelvis[0]
	var th: Vector2 = dims["thigh_r"]
	var hx: float = dims["hip_x"]
	var tl: float = dims["thigh"]
	var y0 := top_row.x * 0.35
	var y1 := -float(dims["hip_drop"]) - tl * 0.78
	var rx0 := top_row.y * 1.06
	var rz0 := top_row.z * 1.08
	var rx1 := hx + th.x + 0.085
	var rz1 := th.x + 0.11
	var prof: Array = [
		Vector4(y0, rx0, rz0, 0.0),
		Vector4(lerpf(y0, y1, 0.35), lerpf(rx0, rx1, 0.55) + 0.01, lerpf(rz0, rz1, 0.5) + 0.01, 0.004),
		Vector4(y1, rx1, rz1, 0.012),
	]
	_part(hips, _cached("skirt" + _key_profile(prof), func() -> Mesh: return MeshFactory.loft(prof, 30, 2.4, 0.01, 0.0, 3, 2)), mat)


## Arbeitskleidung (Fastfood-Uniform): Oberteil in Firmenfarbe + Schirmmütze.
func set_uniform(enabled: bool, shirt_col := Color(0.88, 0.22, 0.18), cap_col := Color(0.98, 0.78, 0.22)) -> void:
	if enabled == _uniform or mats.is_empty():
		return
	_uniform = enabled
	var shirt := mats["shirt"] as StandardMaterial3D
	if enabled:
		_saved_shirt = shirt.albedo_color
		shirt.albedo_color = shirt_col
		if _cap == null:
			_cap = _build_cap(cap_col)
		_cap.visible = true
	else:
		shirt.albedo_color = _saved_shirt
		if _cap:
			_cap.visible = false


func is_in_uniform() -> bool:
	return _uniform


func _build_cap(col: Color) -> Node3D:
	var skull: Vector3 = dims["skull"]
	var cy: float = dims["skull_cy"]
	var style: int = appearance["hair"]
	var scale_k := 1.0
	match style:
		6, 7:
			scale_k = 0.96
		4:
			scale_k = 1.16
	var r := skull * Vector3(1.1, 0.95, 1.1) * scale_k
	var root := Node3D.new()
	root.name = "Muetze"
	head.add_child(root)
	root.position = Vector3(0, cy + 0.02 * scale_k, 0.004)
	root.rotation.x = -0.12
	var mat := MeshFactory.material(col, 0.7)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_part(root, _cached("capdome" + _key([r.x, r.y, r.z]), func() -> Mesh: return MeshFactory.ellipsoid(r, 24, 10, 0.5)), mat)
	var brim := _part(root, _cached("capbrim" + _key([r.x]), func() -> Mesh: return MeshFactory.rounded_box(Vector3(r.x * 1.45, 0.012, r.z * 0.85), 0.006, 2)),
			mat, Vector3(0, 0.002, -r.z * 1.15))
	brim.rotation.x = 0.12
	var band := MeshFactory.material(Color(0.88, 0.22, 0.18), 0.6)
	var b := _part(root, _cached("capband" + _key([r.x]), func() -> Mesh: return MeshFactory.torus_arc(r.x * 0.995, 0.009, TAU, 26, 6)), band, Vector3(0, 0.008, 0))
	b.rotation.x = PI * 0.5
	b.scale = Vector3(1.0, r.z / r.x, 1.0)
	return root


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
	}


## Maße aus dem Aussehen: Grundkörper (maskulin/feminin) + Größe, Statur und Muskeln.
## Bei den Standardwerten (Größe 0.5, Statur 0.5, Muskeln 0.3) bleiben alle Maße unverändert.
func _make_dims(app: Dictionary) -> Dictionary:
	var body := int(app["body"])
	var d := _male_dims() if body == 0 else _female_dims()
	var hf := lerpf(0.9, 1.1, float(app["height"]))
	var w := float(app["weight"])
	var wf := 1.0 + (w - 0.5) * (0.4 if w < 0.5 else 0.7)
	var mf := 1.0 + (float(app["muscle"]) - 0.3) * 0.45
	var base_h: float = d["height"]
	for k in ["hips_y", "thigh", "shin", "spine_len", "chest_len", "upper_arm", "forearm", "sleeve", "crouch_drop"]:
		d[k] = float(d[k]) * hf
	d["neck_len"] = float(d["neck_len"]) * lerpf(1.0, hf, 0.5)
	d["height"] = base_h + (base_h - 0.3) * (hf - 1.0)
	var sh: Vector3 = d["shoulder"]
	d["shoulder"] = Vector3(sh.x * lerpf(1.0, wf, 0.3) * lerpf(1.0, mf, 0.55), sh.y * hf, sh.z)
	d["hip_x"] = float(d["hip_x"]) * lerpf(1.0, wf, 0.75)
	var torso: Array = []
	for r: Vector4 in d["torso"]:
		var y := r.x
		var upper := smoothstep(-0.02, 0.12, y)
		var belly := 1.0 - absf(clampf((y + 0.1) / 0.12, -1.0, 1.0))
		var rx := r.y * lerpf(1.0, wf, 0.75 + 0.35 * belly) * lerpf(1.0, mf, 0.6 * upper)
		var rz := r.z * lerpf(1.0, wf, 0.7 + 0.9 * belly) * lerpf(1.0, mf, 0.35 * upper)
		var zo := r.w - (wf - 1.0) * 0.035 * belly
		torso.append(Vector4(y * hf, rx, rz, zo))
	d["torso"] = torso
	var pelvis: Array = []
	for r: Vector4 in d["pelvis"]:
		pelvis.append(Vector4(r.x * hf, r.y * lerpf(1.0, wf, 0.85), r.z * lerpf(1.0, wf, 0.85), r.w))
	d["pelvis"] = pelvis
	d["upper_arm_r"] = (d["upper_arm_r"] as Vector2) * lerpf(1.0, wf, 0.6) * mf
	d["forearm_r"] = (d["forearm_r"] as Vector2) * lerpf(1.0, wf, 0.5) * lerpf(1.0, mf, 0.6)
	d["thigh_r"] = (d["thigh_r"] as Vector2) * lerpf(1.0, wf, 0.85) * lerpf(1.0, mf, 0.35)
	d["shin_r"] = (d["shin_r"] as Vector2) * lerpf(1.0, wf, 0.55) * lerpf(1.0, mf, 0.25)
	d["neck_r"] = float(d["neck_r"]) * lerpf(1.0, wf, 0.45) * lerpf(1.0, mf, 0.3)
	var jaw: Vector3 = d["jaw"]
	d["jaw"] = Vector3(jaw.x * lerpf(1.0, wf, 0.3), jaw.y, jaw.z * lerpf(1.0, wf, 0.25))
	var shoe: Vector3 = d["shoe"]
	d["shoe"] = Vector3(shoe.x, shoe.y, shoe.z * lerpf(1.0, hf, 0.6))
	var skin: Color = app["skin"]
	var lip := skin.lerp(Color(0.55, 0.24, 0.24), 0.42) if body == 0 else skin.lerp(Color(0.84, 0.28, 0.36), 0.6)
	d["colors"] = {
		"skin": skin, "shirt": app["top_color"], "pants": app["bottom_color"], "hair": app["hair_color"],
		"iris": app["eye_color"], "lip": lip, "accent": app["accent"], "shoe": app["shoe_color"],
	}
	return d


## Punkt vor dem Körper, an dem getragene Dinge (Tablett, Becher) liegen – lokal zum Modell.
func carry_point() -> Vector3:
	var sh: Vector3 = dims["shoulder"]
	var shoulder_y: float = dims["hips_y"] + dims["spine_len"] + dims["chest_len"] + sh.y
	var ua: float = dims["upper_arm"]
	var fa: float = dims["forearm"]
	var y := shoulder_y - ua * cos(CARRY_SHOULDER) - fa * cos(CARRY_SHOULDER + CARRY_ELBOW) - 0.06
	var z := -(ua * sin(CARRY_SHOULDER) + fa * sin(CARRY_SHOULDER + CARRY_ELBOW)) - 0.05
	return Vector3(0, y, z)


## Hüftgelenk-Höhe über dem Boden im Sitzen auf einem Stuhl mit Sitzhöhe seat_h.
func sit_offset(seat_h: float) -> Vector3:
	# Modell-Ursprung so, dass das Hüftgelenk knapp über der Sitzfläche und etwas hinten liegt
	return Vector3(0, seat_h + 0.075 - float(dims["hips_y"]), 0.1)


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
		Mode.CHAIR:
			pose = _pose_chair()
		Mode.SWIM:
			pose = _pose_swim()
		Mode.STRADDLE:
			pose = _pose_straddle()
		Mode.LOUNGE:
			pose = _pose_lounge()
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
	_carry = move_toward(_carry, carry, delta * 5.0)
	_eat = move_toward(_eat, eat, delta * 2.0)
	_talk = move_toward(_talk, talk, delta * 3.0)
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

	# --- Gestikulieren (beim Bestellen) ---
	if _talk > 0.001:
		var g := sin(_t * 4.2)
		_add(p, "shoulder_r", Vector3(0.45 * _talk + 0.12 * g * _talk, 0, 0.12 * _talk))
		_add(p, "elbow_r", Vector3(0.9 * _talk + 0.25 * sin(_t * 5.3) * _talk, 0, 0))
		_add(p, "wrist_r", Vector3(0, 0.6 * _talk, 0))
		_add(p, "head", Vector3(0.04 * sin(_t * 3.1) * _talk, 0, 0.05 * g * _talk))

	# --- Tragen (Tablett, Becher): beide Hände vor dem Körper ---
	if _carry > 0.001:
		for side in range(2):
			var sg := -1.0 if side == 0 else 1.0
			var spread := lerpf(-0.1, 0.16, carry_wide)
			p[_j("shoulder", side)] = (p[_j("shoulder", side)] as Vector3).lerp(Vector3(CARRY_SHOULDER, 0.0, sg * spread), _carry)
			p[_j("elbow", side)] = (p[_j("elbow", side)] as Vector3).lerp(Vector3(CARRY_ELBOW, sg * lerpf(-0.35, 0.0, carry_wide), 0.0), _carry)
			p[_j("wrist", side)] = (p[_j("wrist", side)] as Vector3).lerp(Vector3(0.0, 0.0, -sg * lerpf(0.9, 0.35, carry_wide)), _carry)
			p[_j("fingers", side)] = (p[_j("fingers", side)] as Vector3).lerp(Vector3(0.0, 0.0, -sg * 0.6), _carry)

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


## Sitzen auf einem Stuhl (Restaurant): Oberschenkel waagrecht, Unterschenkel senkrecht.
## Mit eat > 0 führt die rechte Hand immer wieder Essen zum Mund.
func _pose_chair() -> Dictionary:
	var p := _zero_pose()
	var breath := sin(_t * 1.5)
	p["spine"] = Vector3(0.04, 0, 0)
	p["chest"] = Vector3(0.02 + breath * 0.01, 0, 0)
	p["head"] = Vector3(0.06, _look_yaw * 0.6, 0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		p[_j("hip", side)] = Vector3(1.5, 0, sg * 0.07)
		p[_j("knee", side)] = Vector3(-1.48, 0, 0)
		p[_j("ankle", side)] = Vector3(-0.02, 0, -sg * 0.03)
		p[_j("shoulder", side)] = Vector3(0.42, 0, sg * 0.1)
		p[_j("elbow", side)] = Vector3(1.05, 0, 0)
		p[_j("wrist", side)] = Vector3(0, 0, -sg * 0.3)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * 0.7)
	if _eat > 0.001:
		# Biss-Zyklus: Hand hoch zum Mund, kurz halten, wieder runter
		var cyc := fposmod(_t * 0.55, 1.0)
		var bite := smoothstep(0.0, 0.25, cyc) * (1.0 - smoothstep(0.55, 0.8, cyc)) * _eat
		_add(p, "shoulder_r", Vector3(0.55 * bite, 0, -0.18 * bite))
		_add(p, "elbow_r", Vector3(1.25 * bite, 0, 0))
		_add(p, "wrist_r", Vector3(-0.3 * bite, 0, 0.2 * bite))
		_add(p, "head", Vector3(0.1 * bite, 0, 0))
	return p


## Schwimmen: in Bewegung Kraulen (Körper fast waagrecht, Kopf über Wasser), sonst Wassertreten.
## Der Ursprung liegt dabei SWIM_DEPTH unter der Wasseroberfläche (siehe Player).
func _pose_swim() -> Dictionary:
	var p := _zero_pose()
	var m := clampf(_spd / 1.2, 0.0, 1.0)
	var ph := _t * (2.2 + m * 1.6)
	var breath := sin(_t * 1.5)
	# Körperneigung und Höhe der Hüfte (Wassertreten tiefer, Kraulen flach an der Oberfläche)
	p["hips_pos"] = Vector3(0.0, lerpf(-0.26, 0.12, m), 0.0)
	p["hips"] = Vector3(-1.12 * m, 0.0, sin(ph) * 0.12 * m)
	p["spine"] = Vector3(0.06 * m, 0.0, 0.0)
	p["chest"] = Vector3(breath * 0.02, sin(ph) * 0.18 * m, 0.0)
	p["head"] = Vector3(0.95 * m - 0.05, _look_yaw * (1.0 - m) * 0.6, 0.0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		var aph := ph + (0.0 if side == 0 else PI)
		# Kraulen: Arme kreisen abwechselnd über den Kopf nach vorne
		var crawl_sh := Vector3(1.55 + 1.55 * sin(aph), 0.0, sg * (0.18 + 0.12 * maxf(0.0, cos(aph))))
		var crawl_el := 0.25 + 0.5 * maxf(0.0, -sin(aph))
		# Wassertreten: Arme seitlich, kleine Paddelbewegungen
		var tread_sh := Vector3(0.45 + sin(_t * 2.4 + side) * 0.18, 0.0, sg * (0.95 + sin(_t * 2.4) * 0.12))
		var tread_el := 0.55 + sin(_t * 2.4 + 0.6) * 0.15
		p[_j("shoulder", side)] = tread_sh.lerp(crawl_sh, m)
		p[_j("elbow", side)] = Vector3(lerpf(tread_el, crawl_el, m), 0, 0)
		p[_j("wrist", side)] = Vector3(0, 0, -sg * 0.3)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * 0.2)
		# Beine: Kraul-Beinschlag bzw. Radfahren
		var kick := sin(ph * 2.0 + (0.0 if side == 0 else PI))
		var cyc := sin(_t * 2.6 + (0.0 if side == 0 else PI))
		p[_j("hip", side)] = Vector3(lerpf(0.45 + cyc * 0.35, kick * 0.28, m), 0, sg * lerpf(0.12, 0.05, m))
		p[_j("knee", side)] = Vector3(lerpf(-0.7 - cyc * 0.45, -0.15 - maxf(0.0, kick) * 0.3, m), 0, 0)
		p[_j("ankle", side)] = Vector3(lerpf(0.1, 0.55, m), 0, 0)
	return p


## Rittlings sitzen (Jetski): Beine gespreizt, Knie gebeugt, Füße in den Fußrasten,
## Oberkörper leicht nach vorne. Hände per IK am Lenker bzw. am Fahrer.
func _pose_straddle() -> Dictionary:
	var p := _zero_pose()
	var breath := sin(_t * 1.6)
	p["spine"] = Vector3(-0.16, 0, 0)
	p["chest"] = Vector3(-0.05 + breath * 0.01, 0, 0)
	p["head"] = Vector3(0.12, _look_yaw * 0.3, 0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		p[_j("hip", side)] = Vector3(1.05, 0, sg * 0.42)
		p[_j("knee", side)] = Vector3(-1.45, 0, 0)
		p[_j("ankle", side)] = Vector3(0.25, 0, -sg * 0.1)
		p[_j("shoulder", side)] = Vector3(0.95, 0, sg * 0.25)
		p[_j("elbow", side)] = Vector3(0.6, 0, 0)
		p[_j("wrist", side)] = Vector3(0, 0, -sg * 0.3)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * 0.9)
	return p


## Zurückgelehnt liegen (Sonnenliege, Sonnendeck der Yacht): Beine lang, Oberkörper schräg.
func _pose_lounge() -> Dictionary:
	var p := _zero_pose()
	var breath := sin(_t * 1.2)
	p["spine"] = Vector3(0.95, 0, 0)
	p["chest"] = Vector3(0.05 + breath * 0.015, 0, 0)
	p["head"] = Vector3(-0.55, _look_yaw * 0.4, 0)
	for side in range(2):
		var sg := -1.0 if side == 0 else 1.0
		p[_j("hip", side)] = Vector3(1.5, 0, sg * 0.08)
		p[_j("knee", side)] = Vector3(-0.08 - (0.35 if side == 1 else 0.0), 0, 0)
		p[_j("ankle", side)] = Vector3(-0.4, 0, -sg * 0.1)
		p[_j("shoulder", side)] = Vector3(-0.2, 0, sg * 0.35)
		p[_j("elbow", side)] = Vector3(0.35, 0, 0)
		p[_j("wrist", side)] = Vector3(0, 0, -sg * 0.2)
		p[_j("fingers", side)] = Vector3(0, 0, -sg * 0.5)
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
	var seated := mode == Mode.SIT or mode == Mode.CAR_ENTER or mode == Mode.STRADDLE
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
	var moving := _spd > 0.4 or (mode != Mode.LOCOMOTION and mode != Mode.CHAIR)
	_look_yaw = lerpf(_look_yaw, 0.0 if moving else _look_target, 1.0 - exp(-3.0 * delta))
	# Erschöpfung: Mund öffnet sich, Brauen heben sich
	var tired := smoothstep(0.55, 1.0, exhaustion)
	var chew := 0.0
	if mode == Mode.CHAIR and _eat > 0.001:
		chew = _eat * maxf(0.0, sin(_t * 13.0)) * 0.9
	mouth.scale = Vector3(1.0 - tired * 0.25, 1.0 + tired * 1.6 + chew, 1.0)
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
