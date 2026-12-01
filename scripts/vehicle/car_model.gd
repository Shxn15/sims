class_name CarModel
extends Node3D
## Detailliertes, prozedurales Automodell (v0.4) in fünf Varianten: Kleinwagen ("compact"), Sportwagen
## ("sports", GT-Coupé), Supersportwagen ("super", Keil mit Scherentüren), Pickup-Truck ("pickup") und
## Familienvan ("family"). Ursprung = Boden in der Mitte, vorne = -Z, rechts = +X.
##
## Aufbau:
##  - "Body" schwenkt bei Kurven/Bremsen leicht mit: Karosserie, Glas, Innenraum, Sitze, Türen (mit
##    Fenstern und Spiegeln), Motorhaube, Kofferraum/Heckklappe/Ladeklappe, Stoßstangen, Anbauteile.
##  - 4 Räder (federn, drehen, vordere lenken) mit Reifen, Felge, Bremsscheibe und Bremssattel.
##  - Für entfernte Autos ein einziges zusammengefügtes Mesh (1 Draw-Call).
## Die Optik kommt aus einer CarTuning-Konfiguration (Lack, Lackart, Felgen, Anbauteile, Innenraum, Licht,
## Neon, Tönung). Schäden: Beulen (Verformung der Meshes), Kratzer (Shader), abfallende Teile.

const DOOR_OPEN := 1.2                               ## Öffnungswinkel (rad)

## Spielrelevante Maße je Autotyp (Sitze: Hüftpunkt, Tür; Türen: Scharnier, Länge)
const SPECS := {
	"compact": {
		"name": "Kleinwagen", "wheel_r": 0.35, "wheel_w": 0.23, "half_w": 0.9, "half_l": 2.02, "pivot": Vector3(0, 0.55, 0),
		"wheels": [Vector3(-0.76, 0.0, -1.27), Vector3(0.76, 0.0, -1.27), Vector3(-0.76, 0.0, 1.25), Vector3(0.76, 0.0, 1.25)],
		"doors": [[Vector3(-0.86, 0.3, -0.62), 1.12], [Vector3(0.86, 0.3, -0.62), 1.12]],
		"seats": [[Vector3(-0.38, 0.66, 0.24), 0], [Vector3(0.38, 0.66, 0.24), 1], [Vector3(-0.36, 0.69, 0.98), 0], [Vector3(0.36, 0.69, 0.98), 1]],
		"steer": Vector3(-0.38, 1.0, -0.3), "steer_tilt": 0.42, "lights_z": -1.98, "lights_y": 0.8, "lights_x": 0.58,
		"col": [[Vector3(0, 0.66, 0), Vector3(1.76, 0.78, 3.98)], [Vector3(0, 1.3, 0.32), Vector3(1.36, 0.62, 1.7)]],
		"max_kmh": 180.0,
	},
	"sports": {
		"name": "Sportwagen", "wheel_r": 0.36, "wheel_w": 0.3, "half_w": 1.02, "half_l": 2.27, "pivot": Vector3(0, 0.5, 0),
		"wheels": [Vector3(-0.85, 0.0, -1.4), Vector3(0.85, 0.0, -1.4), Vector3(-0.87, 0.0, 1.36), Vector3(0.87, 0.0, 1.36)],
		"doors": [[Vector3(-0.95, 0.24, -0.6), 1.28], [Vector3(0.95, 0.24, -0.6), 1.28]],
		"seats": [[Vector3(-0.4, 0.47, 0.34), 0], [Vector3(0.4, 0.47, 0.34), 1]],
		"steer": Vector3(-0.4, 0.82, -0.22), "steer_tilt": 0.55, "lights_z": -2.18, "lights_y": 0.62, "lights_x": 0.62,
		"col": [[Vector3(0, 0.53, 0), Vector3(1.96, 0.62, 4.5)], [Vector3(0, 1.0, 0.4), Vector3(1.28, 0.45, 1.5)]],
		"max_kmh": 280.0,
	},
	"super": {
		"name": "Supersportwagen", "wheel_r": 0.37, "wheel_w": 0.32, "half_w": 1.05, "half_l": 2.32, "pivot": Vector3(0, 0.45, 0),
		"wheels": [Vector3(-0.87, 0.0, -1.42), Vector3(0.87, 0.0, -1.42), Vector3(-0.9, 0.0, 1.38), Vector3(0.9, 0.0, 1.38)],
		"doors": [[Vector3(-0.96, 0.22, -0.78), 1.4], [Vector3(0.96, 0.22, -0.78), 1.4]],
		"seats": [[Vector3(-0.42, 0.4, 0.3), 0], [Vector3(0.42, 0.4, 0.3), 1]],
		"steer": Vector3(-0.42, 0.74, -0.28), "steer_tilt": 0.62, "lights_z": -2.22, "lights_y": 0.5, "lights_x": 0.66,
		"col": [[Vector3(0, 0.48, 0), Vector3(2.0, 0.6, 4.58)], [Vector3(0, 0.95, 0.4), Vector3(1.28, 0.42, 1.6)]],
		"max_kmh": 340.0,
	},
	"pickup": {
		"name": "Pickup-Truck", "wheel_r": 0.47, "wheel_w": 0.33, "half_w": 1.07, "half_l": 2.9, "pivot": Vector3(0, 0.95, 0),
		"wheels": [Vector3(-0.88, 0.0, -1.72), Vector3(0.88, 0.0, -1.72), Vector3(-0.88, 0.0, 1.74), Vector3(0.88, 0.0, 1.74)],
		"doors": [[Vector3(-1.02, 0.62, -1.12), 1.04], [Vector3(1.02, 0.62, -1.12), 1.04], [Vector3(-1.02, 0.62, -0.06), 0.98], [Vector3(1.02, 0.62, -0.06), 0.98]],
		"seats": [[Vector3(-0.45, 1.14, -0.42), 0], [Vector3(0.45, 1.14, -0.42), 1], [Vector3(-0.45, 1.16, 0.5), 2], [Vector3(0.45, 1.16, 0.5), 3]],
		"steer": Vector3(-0.45, 1.5, -0.96), "steer_tilt": 0.55, "lights_z": -2.84, "lights_y": 1.14, "lights_x": 0.74,
		"col": [[Vector3(0, 1.0, 0), Vector3(2.04, 0.9, 5.8)], [Vector3(0, 1.72, -0.14), Vector3(1.8, 0.6, 2.1)]],
		"max_kmh": 190.0,
	},
	"family": {
		"name": "Familienvan", "wheel_r": 0.39, "wheel_w": 0.26, "half_w": 0.98, "half_l": 2.47, "pivot": Vector3(0, 0.75, 0),
		"wheels": [Vector3(-0.84, 0.0, -1.5), Vector3(0.84, 0.0, -1.5), Vector3(-0.84, 0.0, 1.5), Vector3(0.84, 0.0, 1.5)],
		"doors": [[Vector3(-0.95, 0.42, -1.38), 1.08], [Vector3(0.95, 0.42, -1.38), 1.08], [Vector3(-0.95, 0.42, -0.24), 1.12], [Vector3(0.95, 0.42, -0.24), 1.12]],
		"seats": [[Vector3(-0.43, 0.84, -0.52), 0], [Vector3(0.43, 0.84, -0.52), 1], [Vector3(-0.5, 0.86, 0.62), 2], [Vector3(0.5, 0.86, 0.62), 3], [Vector3(0.0, 0.86, 0.62), 3]],
		"steer": Vector3(-0.43, 1.22, -1.05), "steer_tilt": 0.62, "lights_z": -2.44, "lights_y": 0.94, "lights_x": 0.64,
		"col": [[Vector3(0, 0.78, 0), Vector3(1.92, 0.78, 4.94)], [Vector3(0, 1.5, 0.4), Vector3(1.72, 0.76, 3.6)]],
		"max_kmh": 190.0,
	},
}

## Teile, die abfallen können -> Knotenname
const DETACH_NODES := {"bumper_f": "BumperF", "bumper_r": "BumperR", "hood": "Hood", "trunk": "Trunk", "mirror_l": "MirrorL",
	"mirror_r": "MirrorR", "spoiler": "Spoiler", "door_0": "Door0", "door_1": "Door1"}

var kind := "compact"
var spec: Dictionary = SPECS["compact"]
var tuning: CarTuning
var paint := Color(0.9, 0.35, 0.3)
var body_root: Node3D          ## schwenkt
var body: Node3D               ## Inhalt (um den Drehpunkt verschoben)
var seat: Node3D               ## Fahrersitz (Kompatibilität)
var seat_nodes: Array[Node3D] = []
var doors: Array[Node3D] = []
var door_angles: Array[float] = []
var steering: Node3D
var wheel_nodes: Array[Node3D] = []
var wheel_spin_nodes: Array[Node3D] = []
var lod: MeshInstance3D
var dynamic_root: Node3D
var detailed := true
var head_lights: Array[SpotLight3D] = []
var wheel_r := 0.36
var wheels: Array[Vector3] = []
var trunk_open := 0.0          ## 0 = zu, 1 = offen (Kofferraum / Heckklappe / Ladeklappe)
var hood_open := 0.0           ## Motorhaube (nur in der Werkstatt)
var ride_drop := 0.0           ## Tieferlegung (m) – Räder sitzen höher im Radkasten

## Öffnung der Fahrertür (0 = zu, 1 = offen) – Kurzform für door_angles[0]
var door_angle: float:
	get:
		return door_angles[0] if not door_angles.is_empty() else 0.0
	set(v):
		if not door_angles.is_empty():
			door_angles[0] = v
var steer_visual := 0.0        ## rad, Vorderräder
var wheel_heights: Array[float] = [0.36, 0.36, 0.36, 0.36]
var wheel_spin: Array[float] = [0.0, 0.0, 0.0, 0.0]

var hood_node: Node3D
var trunk_node: Node3D
var bumper_f: Node3D
var bumper_r: Node3D
var neon_root: Node3D
var _neon_light: OmniLight3D
var _roll := 0.0
var _roll_v := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _geoms: Array[GeometryInstance3D] = []
var _glass: Array[GeometryInstance3D] = []
var _deformable: Array[MeshInstance3D] = []
var _variant_nodes: Array[Node] = []
var _calipers: Array[MeshInstance3D] = []
var _discs: Array[MeshInstance3D] = []
var _tires: Array[MeshInstance3D] = []
var _rims: Array[MeshInstance3D] = []
var _plates: Array[Label3D] = []
var _lights := Vector4.ZERO
var _lost := {}
var _last_steer := 0.0
var _mat: ShaderMaterial              ## eigenes Material je Auto (Lack, Licht, Schaden)
var _gmat: ShaderMaterial             ## eigenes Glasmaterial je Auto (Tönung, Risse)

static var _gens := {}         ## Typ -> CarBodyGen
static var _meshes := {}       ## Typ -> {Name -> Mesh}
static var _variant_meshes := {}
static var _material: ShaderMaterial
static var _glass_material: ShaderMaterial


static func car_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/car.gdshader")
	return _material


static func glass_material() -> ShaderMaterial:
	if _glass_material == null:
		_glass_material = ShaderMaterial.new()
		_glass_material.shader = load("res://shaders/car_glass.gdshader")
	return _glass_material


static func type_name(k: String) -> String:
	return SPECS.get(k, SPECS["compact"])["name"]


static func generator(k: String) -> CarBodyGen:
	_ensure_meshes(k)
	return _gens[k]


static func _ensure_meshes(k: String) -> Dictionary:
	if _meshes.has(k):
		return _meshes[k]
	var g := CarBodyGen.new(k)
	g.build()
	var lodm := g.build_lod()
	# Rahmen der Spiegel merken, bevor commit_all die Builder umrechnet
	var out := g.commit_all()
	out["lod"] = lodm
	_gens[k] = g
	_meshes[k] = out
	return out


## Variante als Mesh (gecacht): key z. B. "hood_2"
static func variant_mesh(k: String, key: String, frame_name: String, maker: Callable) -> Mesh:
	var full := "%s/%s/%s" % [k, key, frame_name]
	if _variant_meshes.has(full):
		return _variant_meshes[full]
	var g := generator(k)
	var b: MeshBuilder = maker.call(g)
	var m: Mesh = null
	if b != null and not b.is_empty():
		CarBodyGen.finish_builder(b, g.frames.get(frame_name, Transform3D()))
		m = b.commit()
	_variant_meshes[full] = m
	return m


## Carbon-Haube: Kopie der Serienhaube mit Carbon-Material
static func carbon_hood(k: String) -> Mesh:
	var full := "%s/hood_carbon" % k
	if _variant_meshes.has(full):
		return _variant_meshes[full]
	var src: Mesh = _ensure_meshes(k)["hood"]
	var arrays := src.surface_get_arrays(0)
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for i in range(uv2.size()):
		if int(uv2[i].x + 0.5) == CarBodyGen.PAINT:
			uv2[i].x = CarBodyGen.CARBON
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_variant_meshes[full] = m
	return m


# ============================================================================================
# Aufbau
# ============================================================================================

## Kompatibilität: Auto mit Serien-Optik in einer Farbe
func build(color: Color, car_kind := "compact") -> void:
	build_tuned(CarTuning.create(car_kind, color))


func build_tuned(t: CarTuning) -> void:
	tuning = t
	kind = t.kind if SPECS.has(t.kind) else "compact"
	spec = SPECS[kind]
	paint = t.paint
	wheel_r = spec["wheel_r"]
	wheels.clear()
	for w in spec["wheels"]:
		wheels.append(w)
	wheel_heights = [wheel_r, wheel_r, wheel_r, wheel_r]
	var meshes := _ensure_meshes(kind)
	var g := generator(kind)
	_mat = car_material().duplicate() as ShaderMaterial
	_gmat = glass_material().duplicate() as ShaderMaterial
	var mat := _mat
	lod = MeshInstance3D.new()
	lod.name = "LOD"
	lod.mesh = meshes["lod"]
	lod.material_override = mat
	add_child(lod)
	_geoms.append(lod)
	dynamic_root = Node3D.new()
	dynamic_root.name = "Detail"
	add_child(dynamic_root)
	var pivot: Vector3 = spec["pivot"]
	body_root = Node3D.new()
	body_root.name = "Body"
	body_root.position = pivot
	dynamic_root.add_child(body_root)
	body = Node3D.new()
	body.position = -pivot
	body_root.add_child(body)
	_part(body, meshes["body"], mat, true)
	_part(body, meshes["interior"], mat).visibility_range_end = 45.0
	if meshes.has("under"):
		_part(body, meshes["under"], mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if meshes.has("glass"):
		_glass_part(body, meshes["glass"])
	# Türen
	for di in range(spec["doors"].size()):
		var door := Node3D.new()
		door.name = "Door%d" % di
		door.transform = g.frames.get("door_%d" % di, Transform3D())
		body.add_child(door)
		if meshes.has("door_%d" % di):
			_part(door, meshes["door_%d" % di], mat, true)
		if meshes.has("door_glass_%d" % di):
			_glass_part(door, meshes["door_glass_%d" % di])
		doors.append(door)
		door_angles.append(0.0)
	# Spiegel an den Vordertüren
	for mn: String in ["mirror_l", "mirror_r"]:
		if not meshes.has(mn):
			continue
		var di: int = g.mirror_door.get(mn, 0)
		var holder := Node3D.new()
		holder.name = "MirrorL" if mn == "mirror_l" else "MirrorR"
		var mf: Transform3D = g.frames[mn]
		var parent := doors[di] if di < doors.size() else body
		holder.transform = (parent.transform.affine_inverse() if parent != body else Transform3D()) * mf
		parent.add_child(holder)
		_part(holder, meshes[mn], mat, true)
	# Haube, Kofferraum, Stoßstangen
	hood_node = _part_node("Hood", "hood", meshes, g)
	trunk_node = _part_node("Trunk", "trunk", meshes, g)
	if meshes.has("trunk_glass"):
		_glass_part(trunk_node, meshes["trunk_glass"])
	bumper_f = _part_node("BumperF", "bumper_f", meshes, g)
	bumper_r = _part_node("BumperR", "bumper_r", meshes, g)
	# Lenkrad und Sitzpunkte
	steering = Node3D.new()
	steering.name = "Steering"
	steering.position = spec["steer"]
	steering.rotation.x = spec["steer_tilt"]
	body.add_child(steering)
	_part(steering, CarPartsGen.steering_mesh(), mat)
	var si := 0
	for st in spec["seats"]:
		var sn := Node3D.new()
		sn.name = "Seat%d" % si
		sn.position = st[0]
		body.add_child(sn)
		seat_nodes.append(sn)
		si += 1
	seat = seat_nodes[0]
	# Räder
	for i in range(4):
		var pv := Node3D.new()
		pv.name = "Wheel%d" % i
		pv.position = wheels[i] + Vector3(0, wheel_r, 0)
		dynamic_root.add_child(pv)
		var spin := Node3D.new()
		pv.add_child(spin)
		wheel_nodes.append(pv)
		wheel_spin_nodes.append(spin)
	neon_root = Node3D.new()
	neon_root.name = "Neon"
	dynamic_root.add_child(neon_root)
	_build_variants()
	_apply_params()
	set_detailed(false)


func _part_node(node_name: String, part: String, meshes: Dictionary, g: CarBodyGen) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	n.transform = g.frames.get(part, Transform3D())
	body.add_child(n)
	if meshes.has(part):
		_part(n, meshes[part], _mat, true)
	return n


func _part(parent: Node3D, mesh: Mesh, mat: Material, deformable := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	if deformable:
		_deformable.append(mi)
	return mi


func _glass_part(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _gmat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Tuning-abhängige Teile (neu) aufbauen: Felgen, Bremsen, Haube, Schürzen, Spoiler, Schweller, Sitze, Neon
func _build_variants() -> void:
	for n in _variant_nodes:
		if is_instance_valid(n):
			if n is GeometryInstance3D:
				_geoms.erase(n)
			if n is MeshInstance3D:
				_deformable.erase(n)
			n.queue_free()
	_variant_nodes.clear()
	_calipers.clear()
	_discs.clear()
	_tires.clear()
	_rims.clear()
	for p in _plates:
		if is_instance_valid(p):
			p.queue_free()
	_plates.clear()
	var t := tuning
	var mat := _mat
	var g := generator(kind)
	var k := kind
	# Räder
	var rr := wheel_r * CarPartsGen.rim_ratio(kind)
	var ww: float = spec["wheel_w"]
	for i in range(4):
		var spin := wheel_spin_nodes[i]
		var flip := wheels[i].x < 0.0
		var holder := Node3D.new()
		holder.rotation.y = PI if flip else 0.0
		spin.add_child(holder)
		_variant_nodes.append(holder)
		_tires.append(_vpart(holder, CarPartsGen.tire_mesh(wheel_r, ww, rr), mat))
		_rims.append(_vpart(holder, CarPartsGen.rim_mesh(t.rims, rr, ww), mat))
		var disc := _vpart(holder, CarPartsGen.disc_mesh(rr, t.level("brakes")), mat)
		disc.position.x = -0.03
		_discs.append(disc)
		var ch := Node3D.new()
		ch.rotation.y = PI if flip else 0.0
		wheel_nodes[i].add_child(ch)
		_variant_nodes.append(ch)
		var cal := _vpart(ch, CarPartsGen.caliper_mesh(rr, t.level("brakes")), mat)
		cal.position.x = -0.03
		if i >= 2:
			cal.rotation.x = PI * 0.6
		_calipers.append(cal)
	# Sitze (Stil)
	var seats_m := variant_mesh(k, "seats_%d" % t.interior_style, "interior", func(gg: CarBodyGen) -> MeshBuilder:
		return CarPartsGen.seats_builder(gg.kind, t.interior_style))
	if seats_m:
		var sm := _vpart(body, seats_m, mat)
		sm.visibility_range_end = 45.0
	# Motorhaube
	if t.hood == 4:
		(hood_node.get_child(0) as MeshInstance3D).mesh = carbon_hood(k)
	else:
		(hood_node.get_child(0) as MeshInstance3D).mesh = _ensure_meshes(k)["hood"]
		if t.hood > 0:
			var hv := t.hood
			var hm := variant_mesh(k, "hood_%d" % hv, "hood", func(gg: CarBodyGen) -> MeshBuilder: return CarPartsGen.hood_variant(gg, hv))
			if hm:
				_vpart(hood_node, hm, mat, true)
	# Frontschürze
	if t.front > 0:
		var fv := t.front
		var fm := variant_mesh(k, "front_%d" % fv, "bumper_f", func(gg: CarBodyGen) -> MeshBuilder: return CarPartsGen.front_variant(gg, fv))
		if fm:
			_vpart(bumper_f, fm, mat, true)
	# Heckschürze + Auspuff
	var rv := t.rear
	var rm := variant_mesh(k, "rear_%d" % rv, "bumper_r", func(gg: CarBodyGen) -> MeshBuilder: return CarPartsGen.rear_variant(gg, rv))
	if rm:
		_vpart(bumper_r, rm, mat, true)
	# Spoiler
	if t.spoiler > 0:
		var sv := t.spoiler
		var an := CarPartsGen.spoiler_anchor(g, sv)
		var on_trunk: bool = an[0] == "trunk"
		var holder := Node3D.new()
		holder.name = "Spoiler"
		(trunk_node if on_trunk else body).add_child(holder)
		_variant_nodes.append(holder)
		var spm := variant_mesh(k, "spoiler_%d" % sv, "trunk" if on_trunk else "body",
				func(gg: CarBodyGen) -> MeshBuilder: return CarPartsGen.spoiler_variant(gg, sv))
		if spm:
			_vpart(holder, spm, mat, true)
		holder.visible = not _lost.has("spoiler")
	# Seitenschweller
	if t.skirts > 0:
		var skv := t.skirts
		var skm := variant_mesh(k, "skirts_%d" % skv, "body", func(gg: CarBodyGen) -> MeshBuilder: return CarPartsGen.skirts_variant(gg, skv))
		if skm:
			_vpart(body, skm, mat, true)
	# Neon
	if t.neon >= 0:
		var nm := variant_mesh(k, "neon", "body", func(gg: CarBodyGen) -> MeshBuilder: return CarPartsGen.neon_builder(gg))
		if nm:
			var ni := _vpart(neon_root, nm, mat)
			ni.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _neon_light == null:
			_neon_light = OmniLight3D.new()
			_neon_light.omni_range = 3.4
			_neon_light.omni_attenuation = 1.4
			_neon_light.light_energy = 2.2
			_neon_light.shadow_enabled = false
			_neon_light.position = Vector3(0, 0.12, 0)
			neon_root.add_child(_neon_light)
		_neon_light.light_color = t.neon_color()
		_neon_light.visible = true
	elif _neon_light:
		_neon_light.visible = false
	# Kennzeichen-Schrift
	if t.plate != "":
		_add_plate_label(bumper_f, g.plate_front, g.frames["bumper_f"])
		var rp := trunk_node if g.plate_rear_part == "trunk" else bumper_r
		_add_plate_label(rp, g.plate_rear, g.frames[g.plate_rear_part])
	ride_drop = float(CarTuning.perf_value("suspension", "drop", t.level("suspension")))


func _vpart(parent: Node3D, mesh: Mesh, mat: Material, deformable := false) -> MeshInstance3D:
	var mi := _part(parent, mesh, mat, deformable)
	_variant_nodes.append(mi)
	return mi


func _add_plate_label(parent: Node3D, frame: Transform3D, part_frame: Transform3D) -> void:
	var l := Label3D.new()
	l.text = tuning.plate
	l.font = Game.font_black if Game.font_black else null
	l.font_size = 48
	l.pixel_size = 0.0019
	l.modulate = Color(0.08, 0.08, 0.1)
	l.outline_size = 0
	l.double_sided = false
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	var local := part_frame.affine_inverse() * frame
	l.transform = Transform3D(local.basis, local * Vector3(0.025, 0, 0.022))
	parent.add_child(l)
	_plates.append(l)


## Neue Optik übernehmen (Werkstatt-Vorschau / Kauf)
func apply_tuning(t: CarTuning) -> void:
	tuning = t
	paint = t.paint
	_build_variants()
	_apply_params()


func _apply_params() -> void:
	var t := tuning
	var fx := 0
	for i in range(CarTuning.FINISHES.size()):
		if CarTuning.FINISHES[i][0] == t.finish:
			fx = i
	var hl := t.headlight_color()
	var interior := t.interior_rgb()
	var inter := Vector4(interior.r, interior.g, interior.b, float(t.interior_mat + 4 * t.interior_style))
	var rim := t.rim_rgb()
	var cal := t.caliper_rgb()
	var tire_kind := 0
	match t.level("tires"):
		2:
			tire_kind = 1
		3:
			tire_kind = 3
	var dmg := Vector4(float(t.damage["front"]), float(t.damage["rear"]), float(t.damage["left"]), float(t.damage["right"]))
	var dims := Vector2(float(spec["half_w"]), float(spec["half_l"]))
	var nc := t.neon_color()
	var m := _mat
	m.set_shader_parameter("paint", Vector3(t.paint.r, t.paint.g, t.paint.b))
	m.set_shader_parameter("paint2_fx", Vector4(t.paint2.r, t.paint2.g, t.paint2.b, float(fx)))
	m.set_shader_parameter("head_color", Vector3(hl.r, hl.g, hl.b))
	m.set_shader_parameter("interior", inter)
	m.set_shader_parameter("rim", Vector4(rim.r, rim.g, rim.b, float(t.rim_finish())))
	m.set_shader_parameter("caliper_neon", Vector4(cal.r, cal.g, cal.b, float(tire_kind)))
	m.set_shader_parameter("neon_color", Vector3(nc.r, nc.g, nc.b))
	m.set_shader_parameter("damage", dmg)
	m.set_shader_parameter("dims", dims)
	m.set_shader_parameter("lights", _lights)
	_gmat.set_shader_parameter("tint", t.tint_amount())
	_gmat.set_shader_parameter("damage", dmg)
	_gmat.set_shader_parameter("dims", dims)
	_update_lights_param()


func set_detailed(on: bool) -> void:
	detailed = on
	dynamic_root.visible = on
	lod.visible = not on


## Lackfarbe nachträglich ändern (Kompatibilität)
func set_paint(c: Color) -> void:
	paint = c
	if tuning:
		tuning.paint = c
	_mat.set_shader_parameter("paint", Vector3(c.r, c.g, c.b))


func set_lights(head: float, brake: float, reverse: float) -> void:
	var neon_on := 1.0 if tuning and tuning.neon >= 0 else 0.0
	var l := Vector4(head, brake, reverse, neon_on)
	if l.is_equal_approx(_lights):
		return
	_lights = l
	_mat.set_shader_parameter("lights", l)
	_update_lights_param()


func _update_lights_param() -> void:
	var head := _lights.x
	if head > 0.5 and head_lights.is_empty():
		var lx: float = spec["lights_x"]
		for sx: float in [-lx, lx]:
			var l := SpotLight3D.new()
			l.light_energy = 6.0
			l.spot_range = 32.0
			l.spot_angle = 28.0
			l.spot_attenuation = 0.8
			l.shadow_enabled = false
			l.position = Vector3(sx, float(spec["lights_y"]), float(spec["lights_z"])) - (spec["pivot"] as Vector3)
			l.rotation.x = -0.08
			body.add_child(l)
			head_lights.append(l)
	var hc := tuning.headlight_color() if tuning else Color(1.0, 0.95, 0.82)
	for i in range(head_lights.size()):
		var l := head_lights[i]
		l.light_color = hc
		# kaputter Scheinwerfer bei schwerem Frontschaden
		var broken := tuning != null and float(tuning.damage["front"]) > 0.85 and i == 0
		l.visible = head > 0.5 and not broken


## Visuelles Nachschwingen der Karosserie (lateral/longitudinal in m/s²).
func update_sway(lat_accel: float, long_accel: float, steer_in: float, delta: float) -> void:
	if not detailed:
		return
	var roll_target := clampf(-lat_accel * 0.011 + steer_in * 0.012, -0.1, 0.1)
	var pitch_target := clampf(long_accel * 0.0075, -0.06, 0.06)
	_roll_v += ((roll_target - _roll) * 70.0 - _roll_v * 9.0) * delta
	_roll += _roll_v * delta
	_pitch_v += ((pitch_target - _pitch) * 60.0 - _pitch_v * 8.5) * delta
	_pitch += _pitch_v * delta
	var r := Vector3(_pitch, 0.0, _roll)
	if not r.is_equal_approx(body_root.rotation):
		body_root.rotation = r


func update_parts(_delta: float) -> void:
	if not detailed:
		return
	for i in range(4):
		var pv := wheel_nodes[i]
		if pv.position.y != wheel_heights[i]:
			pv.position.y = wheel_heights[i]
		var sy := steer_visual if i < 2 else 0.0
		if pv.rotation.y != sy:
			pv.rotation.y = sy
		if wheel_spin_nodes[i].rotation.x != wheel_spin[i]:
			wheel_spin_nodes[i].rotation.x = wheel_spin[i]
	var scissor: bool = CarShapes.PROFILES[kind].get("door_type", "") == "scissor"
	for i in range(doors.size()):
		var side := -1.0 if doors[i].position.x < 0.0 else 1.0
		var t := smoothstep(0.0, 1.0, door_angles[i])
		var r := Vector3(-1.25 * t, side * 0.18 * t, 0.0) if scissor else Vector3(0.0, side * DOOR_OPEN * t, 0.0)
		if doors[i].rotation != r:
			doors[i].rotation = r
	var tt := smoothstep(0.0, 1.0, trunk_open)
	var trx := PI * 0.5 * tt if String(CarShapes.PROFILES[kind]["trunk"]) == "tailgate" else -1.15 * tt
	if trunk_node.rotation.x != trx:
		trunk_node.rotation.x = trx
	var hrx := 1.05 * smoothstep(0.0, 1.0, hood_open)
	if hood_node.rotation.x != hrx:
		hood_node.rotation.x = hrx
	if steer_visual != _last_steer:
		_last_steer = steer_visual
		var tilt: float = spec["steer_tilt"]
		steering.rotation = Vector3(tilt, 0.0, 0.0)
		steering.rotate_object_local(Vector3.BACK, steer_visual * 7.0)


## Griffpunkte der Hände am Lenkrad (Weltkoordinaten).
func steering_grips() -> Array[Vector3]:
	var xf := steering.global_transform
	return [xf * Vector3(-0.17, 0.02, 0.02), xf * Vector3(0.17, 0.02, 0.02)]


func door_handle(door_i := 0) -> Vector3:
	var d := doors[clampi(door_i, 0, doors.size() - 1)]
	var length: float = spec["doors"][clampi(door_i, 0, doors.size() - 1)][1]
	var side := -1.0 if d.position.x < 0.0 else 1.0
	return d.global_transform * Vector3(side * 0.06, 0.5, length - 0.22)


# ============================================================================================
# Schaden: Beulen und abfallende Teile
# ============================================================================================

## Verformt alle Blechteile in der Nähe eines Aufprallpunkts.
## p, dir: Auto-Koordinaten (dir zeigt ins Auto hinein), depth in m, radius in m.
func deform(p: Vector3, dir: Vector3, depth: float, radius: float) -> void:
	var inv_root := global_transform.affine_inverse()
	for mi in _deformable:
		if not is_instance_valid(mi) or mi.mesh == null:
			continue
		var xf := inv_root * mi.global_transform
		var ixf := xf.affine_inverse()
		var lp := ixf * p
		var ld := (ixf.basis * dir).normalized()
		if not mi.mesh.get_aabb().grow(radius).has_point(lp):
			continue
		_deform_mesh(mi, lp, ld, depth, radius)


func _deform_mesh(mi: MeshInstance3D, lp: Vector3, ld: Vector3, depth: float, radius: float) -> void:
	var m: ArrayMesh
	if not mi.has_meta("orig_mesh"):
		mi.set_meta("orig_mesh", mi.mesh)
		m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mi.mesh.surface_get_arrays(0))
		mi.mesh = m
	else:
		m = mi.mesh as ArrayMesh
	var arrays := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var moved := PackedByteArray()
	moved.resize(verts.size())
	var r2 := radius * radius
	var any := false
	for i in range(verts.size()):
		var v := verts[i]
		var d2 := v.distance_squared_to(lp)
		if d2 >= r2:
			continue
		var f := 1.0 - sqrt(d2) / radius
		f = f * f * (3.0 - 2.0 * f)
		# leichte, positionsabhängige Unruhe (zerknittertes Blech)
		var h := sin(v.x * 37.0 + v.y * 23.0) * cos(v.z * 31.0 - v.y * 17.0)
		verts[i] = v + ld * depth * f * (0.85 + 0.3 * h)
		moved[i] = 1
		any = true
	if not any:
		return
	# Normalen der betroffenen Dreiecke neu berechnen
	var affected := PackedByteArray()
	affected.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		if moved[a] or moved[b] or moved[c]:
			affected[a] = 1
			affected[b] = 1
			affected[c] = 1
	for i in range(verts.size()):
		if affected[i]:
			normals[i] = Vector3.ZERO
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		if affected[a] or affected[b] or affected[c]:
			var fn := (verts[c] - verts[a]).cross(verts[b] - verts[a])
			if affected[a]:
				normals[a] += fn
			if affected[b]:
				normals[b] += fn
			if affected[c]:
				normals[c] += fn
	for i in range(verts.size()):
		if affected[i]:
			normals[i] = normals[i].normalized() if normals[i].length_squared() > 1e-16 else Vector3.UP
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	m.clear_surfaces()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## Teil-Knoten für ein abfallbares Teil (oder null)
func part_node(part: String) -> Node3D:
	match part:
		"bumper_f":
			return bumper_f
		"bumper_r":
			return bumper_r
		"hood":
			return hood_node
		"trunk":
			return trunk_node
	var nn: String = DETACH_NODES.get(part, "")
	if nn == "":
		return null
	return body.find_child(nn, true, false) as Node3D


func is_part_lost(part: String) -> bool:
	return _lost.has(part)


## Teil ausblenden (abgefallen) bzw. wieder zeigen
func set_part_lost(part: String, lost: bool) -> void:
	var n := part_node(part)
	if lost:
		_lost[part] = true
	else:
		_lost.erase(part)
	if n:
		n.visible = not lost


## Alle Verformungen zurücksetzen und Teile wieder anbringen (Reparatur)
func restore() -> void:
	for mi in _deformable:
		if is_instance_valid(mi) and mi.has_meta("orig_mesh"):
			mi.mesh = mi.get_meta("orig_mesh")
			mi.remove_meta("orig_mesh")
	for part in _lost.keys():
		set_part_lost(part, false)
	_lost.clear()
	if tuning:
		_apply_params()


## Meshes eines Teils (für Trümmer) mit Transform relativ zum Teil-Knoten
func part_meshes(part: String) -> Array:
	var n := part_node(part)
	var out: Array = []
	if n == null:
		return out
	_collect_meshes(n, n.global_transform.affine_inverse(), out)
	return out


func _collect_meshes(n: Node, inv: Transform3D, out: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).visible:
		var mi := n as MeshInstance3D
		out.append([mi.mesh, inv * mi.global_transform, mi.material_override])
	for c in n.get_children():
		if c is Node3D and (c as Node3D).visible:
			_collect_meshes(c, inv, out)


func geometry_instances() -> Array[GeometryInstance3D]:
	return _geoms


## Material des Autos auf ein fremdes Mesh übertragen (z. B. Trümmer)
func copy_params_to(gi: GeometryInstance3D) -> void:
	gi.material_override = _mat


func glass_mat() -> ShaderMaterial:
	return _gmat
