class_name HumanFigure
extends Node3D
## Prototyp der neuen, organischen Spielfigur (MPFB/MakeHuman-Basis, siehe tools/blender/).
## Lädt assets/characters/human.glb und stellt sie aus einem Aussehen-Dictionary (Appearance) ein:
## Körper-/Gesichts-Regler -> Blend Shapes (live), Knochen folgen den Morphs, Hautton stufenlos,
## Kleidung/Frisur/Farben/Muster per Shader, Mimik (Blinzeln, Lächeln, Reden).
## Noch NICHT im Spiel verbaut – nur Vorschau (tests/human_preview.tscn). Ziel-API für später:
## build_from(app), set_value(key, v), animate(delta) – analog zu CharacterModel.

const SCENE_PATH := "res://assets/characters/human.glb"
const HAIR_SCENE_PATH := "res://assets/characters/human_hair.glb"
const META_PATH := "res://assets/characters/human_morphs.json"
const TEX := "res://assets/characters/textures/"

## Regler mit Gegen-Keys (Wert 0..1, 0.5 = neutral)
const BIPOLAR := {
	"shoulders": "shoulders", "hips": "hips", "waist": "waist",
	"face_width": "face_width", "jaw": "jaw", "chin": "chin", "cheeks": "cheeks",
	"nose": "nose", "lips": "lips", "eye_size": "eyes",
}
## Kleidungsteile im glb -> Bit in der Körper-Verdeckungsmaske (siehe hb_garments.body_hide_masks)
const HIDE_BITS := {"Shirt": 1, "Jeans": 2, "Dress": 4, "Sneakers": 8}

static var _meta: Dictionary = {}
static var _scene: PackedScene
static var _hair_scene: PackedScene

var appearance := {}
var skeleton: Skeleton3D
var parts := {}                  ## Name -> MeshInstance3D
var mats := {}                   ## Name -> ShaderMaterial
var weights := {}                ## Blend-Shape-Name -> Gewicht (Körperform, ohne Mimik)
var expression := {"blink": 0.0, "smile": 0.0, "mouth_open": 0.0, "mouth_o": 0.0}
var talking := false
var smile_target := 0.0
var pose_arms := true
var camera_height := 1.45
var stand_height := 1.7

var _rest0: Array[Transform3D] = []     ## globale Ruhe-Transformationen aus dem Import
var _bind0 := {}                        ## MeshInstance3D -> Array[Transform3D] (Original-Bind-Posen)
var _shape_idx := {}                    ## MeshInstance3D -> {Name: Index}
var _t := 0.0
var _blink_timer := 2.0
var _blink_t := -1.0
var _rng := RandomNumberGenerator.new()


static func meta() -> Dictionary:
	if _meta.is_empty():
		var f := FileAccess.open(META_PATH, FileAccess.READ)
		_meta = JSON.parse_string(f.get_as_text())
	return _meta


func _ensure_loaded() -> void:
	if skeleton != null:
		return
	if _scene == null:
		_scene = load(SCENE_PATH)
	var inst := _scene.instantiate()
	inst.name = "Rig"
	add_child(inst)
	skeleton = inst.find_children("*", "Skeleton3D", true, false)[0]
	# Frisuren liegen in einer eigenen Datei (ohne Morph-Normalen) -> ans Hauptskelett hängen
	if _hair_scene == null:
		_hair_scene = load(HAIR_SCENE_PATH)
	var hair_inst := _hair_scene.instantiate()
	for hm in hair_inst.find_children("*", "MeshInstance3D", true, false):
		hm.get_parent().remove_child(hm)
		hm.owner = null
		skeleton.add_child(hm)
		hm.skeleton = NodePath("..")
	hair_inst.free()
	for mi in skeleton.find_children("*", "MeshInstance3D", true, false):
		var key := _part_name(mi)
		parts[key] = mi
		# Import-AABB stammt von der Basisfigur (1,59 m); Morphs/Knochen machen sie größer -> sonst
		# wird die Figur in Nahaufnahmen fälschlich weggeschnitten (Frustum-Culling)
		mi.custom_aabb = AABB(Vector3(-1.2, -0.2, -0.8), Vector3(2.4, 2.8, 1.6))
		if mi.skin != null:
			mi.skin = mi.skin.duplicate()
			var binds: Array[Transform3D] = []
			for i in mi.skin.get_bind_count():
				binds.append(mi.skin.get_bind_pose(i))
			_bind0[mi] = binds
		var idx := {}
		for i in mi.mesh.get_blend_shape_count():
			idx[mi.mesh.get_blend_shape_name(i)] = i
		_shape_idx[mi] = idx
	for i in skeleton.get_bone_count():
		_rest0.append(skeleton.get_bone_global_rest(i))
	_rng.randomize()
	_make_materials()


func _part_name(mi: MeshInstance3D) -> String:
	var n := String(mi.name)
	for k in ["HairLong", "HairMiddle", "Sneakers", "Shirt", "Jeans", "Dress", "Body", "Eyes", "Brows", "Lashes", "Teeth", "Tongue"]:
		if n.begins_with(k):
			return k
	return n


# ------------------------------------------------------------------ Materialien
func _tex(name: String) -> Texture2D:
	return load(TEX + name)


func _make_materials() -> void:
	var skin := ShaderMaterial.new()
	skin.shader = load("res://shaders/human/skin.gdshader")
	skin.set_shader_parameter("detail_tex", _tex("skin_detail.png"))
	mats["Body"] = skin
	# Textur, Kacheln je Meter, Kontrast, mittlere Helligkeit (sRGB, gemessen)
	var fabrics := {"Shirt": ["cotton_jersey", 9.0, 2.5, 0.691], "Jeans": ["denim_fabric", 7.0, 0.75, 0.415],
		"Dress": ["crepe_satin", 6.0, 2.0, 0.706], "Sneakers": ["leather_white", 9.0, 0.6, 0.57]}
	for part in fabrics:
		var f: Array = fabrics[part]
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/human/cloth.gdshader")
		m.set_shader_parameter("albedo_tex", _tex(f[0] + "_diff.jpg"))
		m.set_shader_parameter("normal_tex", _tex(f[0] + "_nor.jpg"))
		m.set_shader_parameter("rough_tex", _tex(f[0] + "_rough.jpg"))
		m.set_shader_parameter("tiles_per_meter", f[1])
		m.set_shader_parameter("tex_contrast", f[2])
		m.set_shader_parameter("tex_avg", f[3])
		m.set_shader_parameter("is_shoe", part == "Sneakers")
		mats[part] = m
	mats["Jeans"].set_shader_parameter("thread_color", Color(0.85, 0.6, 0.3))
	mats["Dress"].set_shader_parameter("sheen", 0.6)
	mats["Sneakers"].set_shader_parameter("stitch", 0.0)
	var hair := ShaderMaterial.new()
	hair.shader = load("res://shaders/human/hair.gdshader")
	hair.set_shader_parameter("paint_tex", _tex("hair_paint.png"))
	mats["HairLong"] = hair
	mats["HairMiddle"] = hair
	var eye := ShaderMaterial.new()
	eye.shader = load("res://shaders/human/eye.gdshader")
	eye.set_shader_parameter("eye_tex", _tex("eye_base.png"))
	mats["Eyes"] = eye
	for p in ["Brows", "Lashes"]:
		var l := ShaderMaterial.new()
		l.shader = load("res://shaders/human/lash.gdshader")
		l.set_shader_parameter("tex", _tex("brows.png" if p == "Brows" else "lashes.png"))
		mats[p] = l
	var teeth := StandardMaterial3D.new()
	teeth.albedo_color = Color(0.93, 0.9, 0.84)
	teeth.roughness = 0.3
	mats["Teeth"] = teeth
	var tongue := StandardMaterial3D.new()
	tongue.albedo_color = Color(0.62, 0.28, 0.3)
	tongue.roughness = 0.5
	mats["Tongue"] = tongue
	for k in parts:
		if mats.has(k):
			parts[k].material_override = mats[k]


# ------------------------------------------------------------------ Aussehen
## Baut/aktualisiert die Figur aus einem Appearance-Dictionary (fehlende Felder = Standard).
func build_from(app: Dictionary) -> void:
	_ensure_loaded()
	appearance = Appearance.sanitize(app)
	_apply_outfit()
	_apply_colors()
	apply_morphs()


## Einzelnen Regler live ändern (z. B. aus dem Charakter-Editor).
func set_value(key: String, value: Variant) -> void:
	appearance[key] = value
	if key in ["top", "bottom", "hair", "top_pattern"]:
		_apply_outfit()
	_apply_colors()
	apply_morphs()


func _apply_outfit() -> void:
	var a := appearance
	var dress := int(a["top"]) == Appearance.TOP_DRESS
	var hair_style := int(a["hair"])
	var long := hair_style in [1, 2, 3, 4, 5]   # lange/mittlere Frisuren -> Lang (Prototyp hat 2 Frisuren)
	var bald := hair_style == 6
	_show("Shirt", not dress)
	_show("Dress", dress)
	_show("Jeans", not dress)
	_show("Sneakers", true)
	_show("HairLong", long and not bald)
	_show("HairMiddle", not long and not bald)
	var mask := 0
	for k in HIDE_BITS:
		if parts.has(k) and parts[k].visible:
			mask |= int(HIDE_BITS[k])
	mats["Body"].set_shader_parameter("hide_mask", mask)


func _show(part: String, on: bool) -> void:
	if parts.has(part):
		parts[part].visible = on


func _apply_colors() -> void:
	var a := appearance
	var skin: ShaderMaterial = mats["Body"]
	skin.set_shader_parameter("skin_tone", a["skin"])
	skin.set_shader_parameter("freckles", float(a.get("freckles", 0.0)))
	skin.set_shader_parameter("blush", 0.25 + 0.5 * float(a.get("blush", 0.3)))
	var hc: Color = a["hair_color"]
	mats["HairLong"].set_shader_parameter("hair_color", hc)
	mats["Brows"].set_shader_parameter("tint", hc.darkened(0.35 if hc.get_luminance() > 0.35 else 0.15))
	mats["Lashes"].set_shader_parameter("tint", Color(0.03, 0.025, 0.025))
	var masc := float(a.get("masculine", 0.0))
	skin.set_shader_parameter("stubble", [0.0, 0.55, 1.0][int(a["beard"])] * masc)
	skin.set_shader_parameter("stubble_color", hc.darkened(0.3))
	mats["Lashes"].set_shader_parameter("male", masc)
	mats["Brows"].set_shader_parameter("male", masc)
	mats["Brows"].set_shader_parameter("opacity", lerpf(0.8, 0.9, masc))
	skin.set_shader_parameter("lip_amount", lerpf(0.3, 0.0, masc))
	skin.set_shader_parameter("lip_strength", lerpf(0.75, 0.3, masc))
	skin.set_shader_parameter("lip_gloss", lerpf(0.8, 0.1, masc))
	mats["Eyes"].set_shader_parameter("iris_color", a["eye_color"])
	var top_part := "Dress" if int(a["top"]) == Appearance.TOP_DRESS else "Shirt"
	var tm: ShaderMaterial = mats[top_part]
	tm.set_shader_parameter("color_a", a["top_color"])
	tm.set_shader_parameter("color_b", a["accent"])
	tm.set_shader_parameter("pattern", int(a.get("top_pattern", 0)))
	mats["Jeans"].set_shader_parameter("color_a", a["bottom_color"])
	var shoe: Color = a["shoe_color"]
	mats["Sneakers"].set_shader_parameter("color_a", shoe)
	mats["Sneakers"].set_shader_parameter("accent_color", a["accent"] if shoe.get_luminance() > 0.7 else shoe.darkened(0.3))
	mats["Sneakers"].set_shader_parameter("lace_color", Color(0.97, 0.97, 0.96) if shoe.get_luminance() < 0.7 else shoe.lightened(0.3))


## Körper-/Gesichtsregler -> Blend-Shape-Gewichte + Knochen.
func apply_morphs() -> void:
	var a := appearance
	var md := meta()
	var m := clampf(float(a.get("masculine", 1.0 if int(a["body"]) == 0 else 0.0)), 0.0, 1.0)
	weights.clear()
	weights["male"] = m
	for k in ["weight", "muscle"]:
		var v := float(a[k])
		var hi := maxf(0.0, (v - 0.5) * 2.0) * 0.9
		var lo := maxf(0.0, (0.5 - v) * 2.0) * 0.8
		weights["f_%s_hi" % k] = hi * (1.0 - m)
		weights["m_%s_hi" % k] = hi * m
		weights["f_%s_lo" % k] = lo * (1.0 - m)
		weights["m_%s_lo" % k] = lo * m
	var bust := float(a.get("bust", 0.5))
	weights["f_bust_hi"] = maxf(0.0, (bust - 0.5) * 2.0) * (1.0 - m)
	weights["f_bust_lo"] = maxf(0.0, (0.5 - bust) * 2.0) * (1.0 - m)
	# Größe: Zielhöhe in Metern (wie Appearance.height_meters, aber stufenlos zwischen den Geschlechtern)
	var dh: Dictionary = md["height_delta"]
	var h0 := float(md["height_base_f"]) + m * float(dh["male"])
	var target := lerpf(1.68, 1.8, m) + (float(a["height"]) - 0.5) * 0.28
	var up := (1.0 - m) * float(dh["f_height_hi"]) + m * float(dh["m_height_hi"])
	var down := -((1.0 - m) * float(dh["f_height_lo"]) + m * float(dh["m_height_lo"]))
	var wh := maxf(0.0, (target - h0) / up)
	var wl := maxf(0.0, (h0 - target) / down)
	weights["f_height_hi"] = wh * (1.0 - m)
	weights["m_height_hi"] = wh * m
	weights["f_height_lo"] = wl * (1.0 - m)
	weights["m_height_lo"] = wl * m
	for field in BIPOLAR:
		var v := float(a.get(field, 0.5))
		weights[BIPOLAR[field] + "_pos"] = maxf(0.0, (v - 0.5) * 2.0)
		weights[BIPOLAR[field] + "_neg"] = maxf(0.0, (0.5 - v) * 2.0)
	stand_height = target
	camera_height = target * 0.86
	_push_shapes()
	_apply_bones()


func _push_shapes() -> void:
	for mi in _shape_idx:
		if not mi.visible:
			continue
		var idx: Dictionary = _shape_idx[mi]
		for k in weights:
			if idx.has(k):
				mi.set_blend_shape_value(idx[k], weights[k])
		for k in expression:
			if idx.has(k):
				mi.set_blend_shape_value(idx[k], expression[k])


func _apply_bones() -> void:
	var deltas: Dictionary = meta()["bone_deltas"]
	var n := skeleton.get_bone_count()
	var glob: Array[Transform3D] = []
	for i in n:
		var off := Vector3.ZERO
		var bname := skeleton.get_bone_name(i)
		for k in weights:
			var w: float = weights[k]
			if w == 0.0 or not deltas.has(k):
				continue
			var d: Dictionary = deltas[k]
			if d.has(bname):
				var v: Array = d[bname]
				off += Vector3(v[0], v[1], v[2]) * w
		var t := _rest0[i]
		t.origin += off
		glob.append(t)
	for i in n:
		var p := skeleton.get_bone_parent(i)
		var local := glob[i] if p < 0 else glob[p].affine_inverse() * glob[i]
		skeleton.set_bone_rest(i, local)
	skeleton.reset_bone_poses()
	for mi in _bind0:
		if _part_name(mi).begins_with("Hair"):
			continue   # Haare folgen dem verschobenen Kopf-Knochen direkt (siehe hb_hair.head_shift)
		var skin: Skin = mi.skin
		var b0: Array = _bind0[mi]
		for j in skin.get_bind_count():
			var bi := skin.get_bind_bone(j)
			if bi < 0:
				bi = skeleton.find_bone(skin.get_bind_name(j))
			if bi < 0:
				continue
			skin.set_bind_pose(j, glob[bi].affine_inverse() * _rest0[bi] * b0[j])
	if pose_arms:
		_pose_relaxed(glob)


## Entspannte Standpose statt der A-Pose des Basismeshes: Arme seitlich am Körper, leicht gebeugt.
func _pose_relaxed(glob: Array[Transform3D]) -> void:
	for s in ["l", "r"]:
		var sign := 1.0 if s == "l" else -1.0
		_rotate_global(glob, "upperarm_" + s, Vector3(0, 0, 1), -sign * 0.74)
		_rotate_global(glob, "lowerarm_" + s, Vector3(0, 0, 1), sign * 0.06)
		_rotate_global(glob, "lowerarm_" + s, Vector3(1, 0, 0), -0.2)
		_rotate_global(glob, "hand_" + s, Vector3(0, 1, 0), sign * 0.25)


func _rotate_global(glob: Array[Transform3D], bone: String, axis: Vector3, angle: float) -> void:
	var i := skeleton.find_bone(bone)
	if i < 0:
		return
	var p := skeleton.get_bone_parent(i)
	var pb := Basis() if p < 0 else glob[p].basis
	var cur := skeleton.get_bone_pose_rotation(i)
	var local_axis := (pb.inverse() * axis).normalized()
	skeleton.set_bone_pose_rotation(i, (Quaternion(local_axis, angle) * cur).normalized())


# ------------------------------------------------------------------ Mimik / Leerlauf
func animate(delta: float) -> void:
	_t += delta
	# Blinzeln
	_blink_timer -= delta
	if _blink_timer <= 0.0 and _blink_t < 0.0:
		_blink_t = 0.0
		_blink_timer = _rng.randf_range(2.0, 5.0)
	var blink := 0.0
	if _blink_t >= 0.0:
		_blink_t += delta
		blink = sin(clampf(_blink_t / 0.16, 0.0, 1.0) * PI)
		if _blink_t > 0.16:
			_blink_t = -1.0
	expression["blink"] = blink
	expression["smile"] = move_toward(expression["smile"], smile_target, delta * 3.0)
	if talking:
		var o := 0.5 + 0.5 * sin(_t * 13.0) * sin(_t * 5.3 + 1.0)
		expression["mouth_open"] = clampf(o, 0.0, 1.0) * 0.55
		expression["mouth_o"] = clampf(0.5 + 0.5 * sin(_t * 7.1), 0.0, 1.0) * 0.4
	else:
		expression["mouth_open"] = move_toward(expression["mouth_open"], 0.0, delta * 4.0)
		expression["mouth_o"] = move_toward(expression["mouth_o"], 0.0, delta * 4.0)
	_push_expression()


func _push_expression() -> void:
	for mi in _shape_idx:
		if not mi.visible:
			continue
		var idx: Dictionary = _shape_idx[mi]
		for k in expression:
			if idx.has(k):
				mi.set_blend_shape_value(idx[k], expression[k])


## Feste Mimik setzen (für Vorschaubilder).
func set_expression(blink: float, smile: float, mouth_open: float, mouth_o := 0.0) -> void:
	expression = {"blink": blink, "smile": smile, "mouth_open": mouth_open, "mouth_o": mouth_o}
	smile_target = smile
	_push_expression()
