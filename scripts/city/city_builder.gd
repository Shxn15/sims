class_name CityBuilder
extends Node3D
## Erzeugt die Stadt im Spiel: Meshes je Chunk, Kollisionen direkt über den PhysicsServer
## (ohne tausende Knoten), MultiMesh-Deko, Laternen, Türen, Innenlichter und Dächer, die beim
## Betreten eines Hauses ausgeblendet werden (Sims-Ansicht).

var plan: CityPlan
var geo: CityGeometry
var park: TestLevel
var spawn_position := Vector3(0, 0, 14)
var spawn_yaw := 0.0
var doors: Array[Door] = []
var player: Node3D
var restaurant: FastFoodRestaurant
var breakables: BreakableProps
var workshops: Array[Workshop] = []

var _bodies: Array[RID] = []
var _shapes: Array[RID] = []
var _roofs: Array[Dictionary] = []          ## {"node", "inv": Transform3D, "half": Vector3, "building": int}
var _interiors: Array[Dictionary] = []      ## {"light": OmniLight3D, "kind", "building", "pos"}
var _lamp_lights: Array[OmniLight3D] = []
var _lamp_glass_mat: StandardMaterial3D
var _lamp_level := 0.0
var _neon_labels: Array = []                ## [Label3D, Grundfarbe]
var _check_timer := 0.0
var _inside_building := -1

var road_material: ShaderMaterial
var city_material: ShaderMaterial
var glass_material: ShaderMaterial
var terrain_material: ShaderMaterial


func _ready() -> void:
	if plan == null:
		plan = CityPlan.new()
		plan.generate()
	if geo == null:
		geo = CityGeometry.new()
		geo.build(plan)
	spawn_position = plan.spawn_position
	spawn_yaw = plan.spawn_yaw
	_make_materials()
	_instantiate_chunks()
	_instantiate_far_terrain()
	_instantiate_props()
	_instantiate_lamps()
	_instantiate_doors()
	_instantiate_roofs()
	_instantiate_interior_lights()
	_instantiate_labels()
	_build_world_limits()
	_instantiate_restaurant()
	_instantiate_workshops()
	park = TestLevel.new()
	park.name = "ParkourPark"
	park.park_mode = true
	add_child(park)


func _exit_tree() -> void:
	for b in _bodies:
		PhysicsServer3D.free_rid(b)
	for s in _shapes:
		PhysicsServer3D.free_rid(s)
	_bodies.clear()
	_shapes.clear()


func _make_materials() -> void:
	road_material = ShaderMaterial.new()
	road_material.shader = load("res://shaders/city_road.gdshader")
	city_material = CityProps.prop_material()
	glass_material = ShaderMaterial.new()
	glass_material.shader = load("res://shaders/city_glass.gdshader")
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load("res://shaders/ground.gdshader")
	terrain_material.set_shader_parameter("plaza_half", TestLevel.PLAZA_HALF)
	terrain_material.set_shader_parameter("plaza_corner", TestLevel.PLAZA_CORNER)


# ============================================================================================
# Kollision über den PhysicsServer
# ============================================================================================

func _new_body(layer: int) -> RID:
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	PhysicsServer3D.body_set_collision_layer(body, layer)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D())
	_bodies.append(body)
	return body


func _add_trimesh(body: RID, faces: PackedVector3Array) -> void:
	if faces.size() < 3:
		return
	var shape := PhysicsServer3D.concave_polygon_shape_create()
	PhysicsServer3D.shape_set_data(shape, {"faces": faces, "backface_collision": false})
	PhysicsServer3D.body_add_shape(body, shape, Transform3D())
	_shapes.append(shape)


func _add_box(body: RID, xf: Transform3D, size: Vector3) -> void:
	var shape := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, size * 0.5)
	PhysicsServer3D.body_add_shape(body, shape, xf.orthonormalized())
	_shapes.append(shape)


# ============================================================================================
# Chunks
# ============================================================================================

func _mesh_instance(mesh: Mesh, mat: Material, shadow: bool, inst_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = inst_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Automatische Detailstufen (LOD) für ein Chunk-Mesh: entfernte Gebäude und Hänge werden mit weniger
## Dreiecken gezeichnet (Godot wählt die Stufe nach Bildschirmfehler < 1 Pixel, also ohne sichtbaren Unterschied).
static func with_lods(am: ArrayMesh) -> ArrayMesh:
	if am == null or am.get_surface_count() == 0 or "--no-chunk-lod" in OS.get_cmdline_user_args():
		return am
	var im := ImporterMesh.new()
	for si in range(am.get_surface_count()):
		var arrays := am.surface_get_arrays(si)
		if arrays[Mesh.ARRAY_INDEX] == null or (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() < 600:
			return am
		im.add_surface(am.surface_get_primitive_type(si), arrays, [], {}, null, "", am.surface_get_format(si))
	im.generate_lods(25.0, 60.0, [])
	for si in range(im.get_surface_count()):
		if im.get_surface_lod_count(si) == 0:
			return am
	return im.get_mesh()


func _instantiate_chunks() -> void:
	for key in geo.chunks:
		var ch: Dictionary = geo.chunks[key]
		var tag := "%d_%d" % [key.x, key.y]
		var terrain_arrays: Array = ch["terrain"]
		if not terrain_arrays.is_empty():
			var tm := ArrayMesh.new()
			tm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, terrain_arrays)
			_mesh_instance(with_lods(tm), terrain_material, false, "Gelaende_" + tag)
		var road: MeshBuilder = ch["road"]
		if not road.is_empty():
			_mesh_instance(road.commit(), road_material, false, "Strassen_" + tag)
		var city: MeshBuilder = ch["city"]
		if not city.is_empty():
			_mesh_instance(with_lods(city.commit()), city_material, true, "Stadt_" + tag)
		var inner: MeshBuilder = ch["interior"]
		if not inner.is_empty():
			var mi := _mesh_instance(inner.commit(), city_material, false, "Innen_" + tag)
			mi.visibility_range_end = 70.0
			mi.visibility_range_end_margin = 8.0
		var det: MeshBuilder = ch["detail"]
		if not det.is_empty():
			var di := _mesh_instance(det.commit(), city_material, false, "Details_" + tag)
			di.visibility_range_end = 140.0
			di.visibility_range_end_margin = 10.0
		var gl: MeshBuilder = ch["glass"]
		if not gl.is_empty():
			var gi := _mesh_instance(gl.commit(), glass_material, false, "Glas_" + tag)
			gi.visibility_range_end = 260.0
		# Kollision: Gelände + Straßen + Gehwege (Trimesh), Gebäude (Boxen)
		var body := _new_body(Game.LAYER_WORLD)
		_add_trimesh(body, ch["terrain_faces"])
		_add_trimesh(body, road.faces)
		_add_trimesh(body, city.faces)
		var roof_body := RID()
		for bx in ch["boxes"]:
			if bx.size() > 2:
				if not roof_body.is_valid():
					roof_body = _new_body(Game.LAYER_ROOF)
				_add_box(roof_body, bx[0], bx[1])
			else:
				_add_box(body, bx[0], bx[1])


func _instantiate_far_terrain() -> void:
	var far := ArrayMesh.new()
	far.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, geo.build_far_terrain())
	var mat := ShaderMaterial.new()
	mat.shader = terrain_material.shader
	mat.set_shader_parameter("plaza_half", -5.0)
	_mesh_instance(far, mat, false, "FernesGelaende")


# ============================================================================================
# Deko (MultiMesh je Typ und Chunk)
# ============================================================================================

func _prop_parts(kind: String) -> Array:
	# Gibt [[mesh, material, schatten, sichtweite], ...] zurück
	if kind.begins_with("palm_"):
		var pt: Dictionary = CityProps.palm_types()[int(kind.substr(5))]
		return [[pt["trunk"], pt["trunk_mat"], true, 220.0], [pt["crown"], pt["crown_mat"], true, 150.0],
			[pt["crown_far"], pt["crown_mat"], false, -150.0]]
	if kind.begins_with("tree_"):
		var t: Dictionary = CityProps.tree_types()[int(kind.substr(5))]
		# Nah: detaillierte Krone; fern (ab ~120 m): grobe Krone ohne Stamm-Schatten
		return [[t["trunk"], t["trunk_mat"], true, 160.0], [t["crown"], t["crown_mat"], true, 120.0],
			[t["crown_far"], t["crown_mat"], false, -120.0]]
	match kind:
		"bush":
			return [[CityProps.bush_mesh(), CityProps.bush_material(), true, 110.0]]
		"bench":
			return [[CityProps.bench_mesh()[0], CityProps.prop_material(), false, 80.0]]
		"fence":
			return [[CityProps.small_prop_mesh("fence"), CityProps.prop_material(), false, 75.0]]
		_:
			return [[CityProps.small_prop_mesh(kind), CityProps.prop_material(), false, 70.0]]


func _instantiate_props() -> void:
	breakables = BreakableProps.new()
	breakables.name = "Umfahrbar"
	add_child(breakables)
	var trunk_shape := PhysicsServer3D.cylinder_shape_create()
	PhysicsServer3D.shape_set_data(trunk_shape, {"radius": 0.28, "height": 3.0})
	_shapes.append(trunk_shape)
	var prop_body := _new_body(Game.LAYER_PROPS)
	var shape_count := 0
	for kind in geo.props:
		var k := String(kind)
		var knock_kind := "tree" if k.begins_with("tree_") else ("palm" if k.begins_with("palm_") else "")
		var by_chunk := {}
		for xf: Transform3D in geo.props[kind]:
			var key := geo.chunk_key(xf.origin)
			if not by_chunk.has(key):
				by_chunk[key] = []
			var shape_idx := -1
			if knock_kind != "":
				PhysicsServer3D.body_add_shape(prop_body, trunk_shape, Transform3D(Basis(), xf.origin + Vector3(0, 1.5, 0)))
				shape_idx = shape_count
				shape_count += 1
			by_chunk[key].append([xf, shape_idx])
		var parts := _prop_parts(kind)
		for key in by_chunk:
			var list: Array = by_chunk[key]
			var part_i := 0
			var mms: Array = []
			for part in parts:
				part_i += 1
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = part[0]
				mm.instance_count = list.size()
				for i in range(list.size()):
					mm.set_instance_transform(i, list[i][0])
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "%s_%d_%d_%d" % [kind, part_i, key.x, key.y]
				mmi.multimesh = mm
				mmi.material_override = part[1]
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if part[3] > 0.0:
					mmi.visibility_range_end = part[3]
					mmi.visibility_range_end_margin = 8.0
				elif part[3] < 0.0:
					mmi.visibility_range_begin = -part[3]
					mmi.visibility_range_begin_margin = 8.0
				add_child(mmi)
				mms.append([mm, part])
			if knock_kind != "":
				for i in range(list.size()):
					var pe: Array = []
					for m in mms:
						var part: Array = m[1]
						pe.append([m[0], i, part[0], part[1], part[2], part[3] < 0.0])
					breakables.register(prop_body, list[i][1], knock_kind, list[i][0], pe)


# ============================================================================================
# Straßenlaternen (MultiMesh + Lichter mit Distanz-Ausblendung)
# ============================================================================================

func _instantiate_lamps() -> void:
	_lamp_glass_mat = StandardMaterial3D.new()
	_lamp_glass_mat.albedo_color = Color(1.0, 0.95, 0.85)
	_lamp_glass_mat.roughness = 0.2
	_lamp_glass_mat.emission_enabled = true
	_lamp_glass_mat.emission = StreetLamp.LIGHT_COLOR
	_lamp_glass_mat.emission_energy_multiplier = 0.0
	var by_chunk := {}
	for li in range(geo.lamps.size()):
		var xf := geo.lamps[li]
		var key := geo.chunk_key(xf.origin)
		if not by_chunk.has(key):
			by_chunk[key] = []
		by_chunk[key].append(li)
	var pole_shape := PhysicsServer3D.cylinder_shape_create()
	PhysicsServer3D.shape_set_data(pole_shape, {"radius": 0.13, "height": 4.0})
	_shapes.append(pole_shape)
	var body := _new_body(Game.LAYER_PROPS)
	for xf in geo.lamps:
		PhysicsServer3D.body_add_shape(body, pole_shape, Transform3D(Basis(), xf.origin + Vector3(0, 2.0, 0)))
		var l := OmniLight3D.new()
		l.light_color = StreetLamp.LIGHT_COLOR
		l.omni_range = 12.0
		l.omni_attenuation = 1.2
		l.light_energy = 0.0
		l.light_specular = 0.3
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 55.0
		l.distance_fade_length = 15.0
		l.position = xf.origin + Vector3(0, CityProps.LAMP_LIGHT_HEIGHT, 0)
		l.visible = false
		add_child(l)
		_lamp_lights.append(l)
	for key in by_chunk:
		var list: Array = by_chunk[key]
		var mms: Array = []
		for part in [[CityProps.lamp_pole_mesh(), CityProps.lamp_metal_material(), true], [CityProps.lamp_glass_mesh(), _lamp_glass_mat, false]]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = part[0]
			mm.instance_count = list.size()
			for i in range(list.size()):
				mm.set_instance_transform(i, geo.lamps[list[i]])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = part[1]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[2] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			mms.append([mm, part])
		for i in range(list.size()):
			var li: int = list[i]
			var pe: Array = []
			for m in mms:
				pe.append([m[0], i, m[1][0], m[1][1], m[1][2], false])
			breakables.register(body, li, "lamp", geo.lamps[li], pe, _lamp_lights[li])


## Vom Tag/Nacht-Zyklus aufgerufen (0 = aus, 1 = an).
func set_lit(level: float) -> void:
	_lamp_level = level
	for l in _lamp_lights:
		l.light_energy = 2.4 * level
		l.visible = level > 0.01 and not l.has_meta("broken")
	_lamp_glass_mat.emission_energy_multiplier = 6.0 * level
	RenderingServer.global_shader_parameter_set("city_night", level)
	for nl in _neon_labels:
		var base: Color = nl[1]
		var boost := 1.0 + level * 0.7
		(nl[0] as Label3D).modulate = Color(base.r * boost, base.g * boost, base.b * boost, 1.0)


func register_lamps(cycle: DayNightCycle) -> void:
	cycle.register_lamp(self)
	park.register_lamps(cycle)


# ============================================================================================
# Türen, Dächer, Innenlichter, Schilder, Weltgrenze
# ============================================================================================

func _instantiate_doors() -> void:
	for spec in geo.doors:
		var door := Door.new()
		door.width = spec["w"]
		door.height = spec["h"]
		door.thickness = spec["t"]
		door.color = spec["color"]
		door.glass_door = spec["glass"]
		door.building = spec["building"]
		door.build()
		add_child(door)
		door.setup_transform(spec["xf"])
		doors.append(door)


func _instantiate_roofs() -> void:
	for r in geo.roofs:
		var mb: MeshBuilder = r["builder"]
		if mb.is_empty():
			continue
		var mi := _mesh_instance(mb.commit(), city_material, true, "Dach_%d" % int(r["building"]))
		var xf: Transform3D = r["xf"]
		_roofs.append({"node": mi, "inv": xf.affine_inverse(), "half": r["half"], "building": r["building"]})


func _instantiate_interior_lights() -> void:
	for spec in geo.lights:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.86, 0.66)
		l.light_energy = spec["energy"]
		l.omni_range = spec["range"]
		l.omni_attenuation = 1.1
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 32.0
		l.distance_fade_length = 8.0
		l.position = spec["pos"]
		l.visible = false
		add_child(l)
		_interiors.append({"light": l, "kind": spec["kind"], "building": spec["building"], "pos": spec["pos"]})


func _instantiate_labels() -> void:
	for spec in geo.labels:
		var label := Label3D.new()
		label.text = spec["text"]
		label.font = Game.font_black
		label.font_size = 72
		label.pixel_size = 0.004 * float(spec["size"])
		label.modulate = spec["color"]
		if spec["outline"]:
			label.outline_size = 18
			label.outline_modulate = Color(0.1, 0.12, 0.18, 0.8)
		else:
			label.outline_size = 0
		label.double_sided = false
		label.transform = spec["xf"]
		label.visibility_range_end = 90.0
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(label)
		if spec.get("neon", false):
			# Neon-Schriftzüge im Strandviertel: weiter sichtbar, leuchten nachts (Glow)
			label.visibility_range_end = 220.0
			_neon_labels.append([label, spec["color"]])


## Spiellogik des Fastfood-Restaurants (bewegliche Teile, Gäste, Job) an seinem Grundstück.
func _instantiate_restaurant() -> void:
	for b in plan.buildings:
		if b["type"] == "fastfood":
			restaurant = FastFoodRestaurant.new()
			restaurant.name = "SonnenBurger"
			add_child(restaurant)
			restaurant.global_transform = FastFoodLayout.building_transform(float(b["y"]))
			return


## Werkstattgaragen (eigene Knoten mit Rolltor, Licht und Einfahrt-Erkennung)
func _instantiate_workshops() -> void:
	for b in plan.buildings:
		if b["type"] != "workshop":
			continue
		var ws := Workshop.new()
		ws.title = String(b.get("name", "Werkstatt"))
		ws.name = "Werkstatt_%d" % workshops.size()
		var p: Vector3 = b["pos"]
		ws.transform = Transform3D(Basis(Vector3.UP, float(b["yaw"])), Vector3(p.x, float(b["y"]), p.z))
		add_child(ws)
		workshops.append(ws)


## Unsichtbare Grenzen: an Land die Stadtgrenze, auf dem Meer ein großes Rechteck für Boote.
func _build_world_limits() -> void:
	var body := _new_body(Game.LAYER_PROPS)
	var lim := CityLayout.WORLD_LIMIT
	var coast := 478.0
	var sx := CityLayout.SEA_X_LIMIT
	var sz := CityLayout.SEA_Z_LIMIT
	var walls := [
		# Norden
		[Vector3(0, 100, -lim - 2.0), Vector3(lim * 2.0 + 10.0, 300, 4)],
		# Westen / Osten an Land (bis kurz hinter die Küste)
		[Vector3(-lim - 2.0, 100, (-lim + coast) * 0.5), Vector3(4, 300, coast + lim + 4.0)],
		[Vector3(lim + 2.0, 100, (-lim + coast) * 0.5), Vector3(4, 300, coast + lim + 4.0)],
		# Küste außerhalb der Stadt (Steilküste ohne Kollision)
		[Vector3(-(lim + sx) * 0.5, 100, coast + 2.0), Vector3(sx - lim, 300, 4)],
		[Vector3((lim + sx) * 0.5, 100, coast + 2.0), Vector3(sx - lim, 300, 4)],
		# Meer: Westen, Osten, Süden
		[Vector3(-sx - 2.0, 100, (coast + sz) * 0.5), Vector3(4, 300, sz - coast + 8.0)],
		[Vector3(sx + 2.0, 100, (coast + sz) * 0.5), Vector3(4, 300, sz - coast + 8.0)],
		[Vector3(0, 100, sz + 2.0), Vector3(sx * 2.0 + 8.0, 300, 4)],
	]
	for wl in walls:
		_add_box(body, Transform3D(Basis(), wl[0]), wl[1])


## Index des Gebäudes, in dem sich der Punkt befindet (nur betretbare Häuser mit Dach), sonst -1.
func building_at(pos: Vector3) -> int:
	for r in _roofs:
		var local: Vector3 = (r["inv"] as Transform3D) * pos
		var half: Vector3 = r["half"]
		if absf(local.x) < half.x and absf(local.z) < half.z and local.y > -0.5 and local.y < half.y:
			return r["building"]
	return -1


func _process(delta: float) -> void:
	_check_timer -= delta
	if _check_timer > 0.0 or player == null:
		return
	_check_timer = 0.15
	var p := player.global_position
	var inside := building_at(p)
	if inside != _inside_building:
		_inside_building = inside
		for r in _roofs:
			(r["node"] as MeshInstance3D).visible = int(r["building"]) != inside
	# Innenlichter: nur die nächsten paar einschalten (Läden immer, Häuser nachts oder wenn drin)
	var candidates: Array = []
	for it in _interiors:
		var d := p.distance_to(it["pos"])
		var want := false
		if d < 34.0:
			match String(it["kind"]):
				"shop":
					want = true
				_:
					want = _lamp_level > 0.3 or int(it["building"]) == inside
		if want:
			candidates.append([d, it])
		else:
			(it["light"] as OmniLight3D).visible = false
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in range(candidates.size()):
		(candidates[i][1]["light"] as OmniLight3D).visible = i < 6


func is_inside_building() -> bool:
	return _inside_building >= 0
