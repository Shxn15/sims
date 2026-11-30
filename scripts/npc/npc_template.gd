class_name NpcTemplate
extends RefCounted
## Baut aus dem Spielercharakter (CharacterModel) ein einziges geskinntes Mesh pro Geschlecht.
## Alle Fußgänger teilen sich dieses Mesh (+ Skin); jeder hat nur ein eigenes Skeleton3D.
## Farben (Haut, Kleidung, Haare) kommen als Instanz-Parameter in den Shader (npc.gdshader).

const BONES: Array[String] = [
	"hips", "spine", "chest", "neck", "head",
	"shoulder_l", "elbow_l", "wrist_l", "fingers_l",
	"shoulder_r", "elbow_r", "wrist_r", "fingers_r",
	"hip_l", "knee_l", "ankle_l", "hip_r", "knee_r", "ankle_r",
]
const PARENTS: Array[int] = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 0, 16, 17]

static var _cache := {}
static var _material: ShaderMaterial


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/npc.gdshader")
	return _material


## {"mesh": ArrayMesh, "skin": Skin, "rests": Array[Transform3D], "dims": Dictionary}
static func get_template(gender: int) -> Dictionary:
	if _cache.has(gender):
		return _cache[gender]
	var cm := CharacterModel.new()
	cm.build(gender)
	var bone_nodes: Array[Node3D] = [cm.hips, cm.spine, cm.chest, cm.neck, cm.head,
		cm.shoulder[0], cm.elbow[0], cm.wrist[0], cm.fingers[0],
		cm.shoulder[1], cm.elbow[1], cm.wrist[1], cm.fingers[1],
		cm.hip[0], cm.knee[0], cm.ankle[0], cm.hip[1], cm.knee[1], cm.ankle[1]]
	var index_of := {}
	for i in range(bone_nodes.size()):
		index_of[bone_nodes[i]] = i
	# Ruhelage der Knochen (lokal und global)
	var rests: Array[Transform3D] = []
	var globals: Array[Transform3D] = []
	for i in range(bone_nodes.size()):
		var local := Transform3D(Basis(), bone_nodes[i].position)
		rests.append(local)
		globals.append(local if PARENTS[i] < 0 else globals[PARENTS[i]] * local)
	var colors: Dictionary = cm.dims["colors"]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	var uv2 := PackedVector2Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var parts: Array = []
	_collect_parts(cm, parts)
	for mi: MeshInstance3D in parts:
		var bone := -1
		var n: Node = mi.get_parent()
		while n != null and n != cm:
			if index_of.has(n):
				bone = index_of[n]
				break
			n = n.get_parent()
		var xf: Transform3D
		if bone >= 0:
			xf = globals[bone] * _chain(mi, bone_nodes[bone])
		else:
			# Pferdeschwanz-Segment (im Spiel frei schwingend) -> statisch am Kopf
			bone = 4
			xf = globals[4] * _ponytail_xf(cm, mi)
		var mat := mi.material_override as StandardMaterial3D
		var base := mat.albedo_color if mat else Color(1, 1, 1)
		var slot := _slot(base, colors)
		var arr := mi.mesh.surface_get_arrays(0)
		var sv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var sn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var si: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var nb := xf.basis.inverse().transposed()
		var off := verts.size()
		for k in range(sv.size()):
			verts.append(xf * sv[k])
			normals.append((nb * sn[k]).normalized())
			cols.append(base)
			uv2.append(Vector2(slot, 0))
			bones.append_array([bone, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
		for k in range(si.size()):
			indices.append(off + si[k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Automatische Detailstufen (LOD): entfernte Figuren (Fußgänger, Badegäste) mit viel weniger Dreiecken
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, null, "", mesh.surface_get_format(0))
	im.generate_lods(25.0, 60.0, [])
	if im.get_surface_lod_count(0) > 0:
		mesh = im.get_mesh()
	var skin := Skin.new()
	for i in range(globals.size()):
		skin.add_bind(i, globals[i].affine_inverse())
	var tpl := {"mesh": mesh, "skin": skin, "rests": rests, "dims": cm.dims, "vertex_count": verts.size()}
	cm.free()
	_cache[gender] = tpl
	return tpl


static func _collect_parts(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			out.append(c)
		_collect_parts(c, out)


static func _chain(node: Node3D, stop: Node3D) -> Transform3D:
	var xf := Transform3D()
	var n: Node = node
	while n != null and n != stop:
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


static func _ponytail_xf(cm: CharacterModel, part: MeshInstance3D) -> Transform3D:
	var seg_node := part.get_parent() as Node3D
	var i := cm._ponytail.find(seg_node)
	var dir := Vector3(0, -0.8, 0.6).normalized()
	var a := cm._pony_anchor_local + dir * cm._pony_seg * i
	var y_axis := -dir
	var x_axis := Vector3.RIGHT
	var z_axis := x_axis.cross(y_axis).normalized()
	x_axis = y_axis.cross(z_axis).normalized()
	return Transform3D(Basis(x_axis, y_axis, z_axis), a) * part.transform


static func _slot(c: Color, colors: Dictionary) -> int:
	if c.is_equal_approx(colors["skin"]):
		return 1
	if c.is_equal_approx(colors["shirt"]):
		return 2
	if c.is_equal_approx(colors["pants"]):
		return 3
	if c.is_equal_approx(colors["hair"]):
		return 4
	if c.is_equal_approx((colors["hair"] as Color).darkened(0.25)):
		return 7
	if c.is_equal_approx(Color(0.96, 0.96, 0.95)):
		return 5
	if c.is_equal_approx(colors["accent"]):
		return 6
	return 0
