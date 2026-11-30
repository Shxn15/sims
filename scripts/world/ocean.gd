class_name Ocean
extends Node3D
## Das Meer südlich des Strandviertels: ein Wasser-Mesh, das der Kamera folgt (dichtes Gitter in der
## Mitte für die Wellen, große flache Ränder bis zum Horizont) und die gemeinsame Wellenzeit für den
## Wasser-Shader und die Bootsphysik (OceanWaves). Dazu Meeresrauschen in Strandnähe.

const GRID := 160
const CELL := 3.2
const FAR := 7000.0
## Weit weg von der Küste (Stadt, Sonnenberg) reicht ein grobes Gitter: Wellen sind von dort nicht zu sehen.
const COARSE_GRID := 32
const COARSE_FROM := 240.0

var _mi: MeshInstance3D
var _dense: ArrayMesh
var _coarse: ArrayMesh
var _mat: ShaderMaterial
var _surf: AudioStreamPlayer3D


func _ready() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/water.gdshader")
	_mat.set_shader_parameter("sea_level", CityLayout.SEA_LEVEL)
	_mat.set_shader_parameter("shore_z", CityLayout.SHORE_Z)
	_mat.set_shader_parameter("quay_z", CityLayout.QUAY_Z)
	_mat.set_shader_parameter("harbor_x1", CityLayout.HARBOR_X1)
	_mat.set_shader_parameter("clip_z", CityLayout.QUAY_Z - 6.0)
	var half := GRID * CELL * 0.5
	_mat.set_shader_parameter("wave_fade_begin", half - 70.0)
	_mat.set_shader_parameter("wave_fade_end", half - 12.0)
	_mi = MeshInstance3D.new()
	_mi.name = "Wasser"
	_dense = _build_mesh(GRID)
	_coarse = _build_mesh(COARSE_GRID)
	_mi.mesh = _dense
	_mi.material_override = _mat
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-FAR, -4.0, -FAR), Vector3(FAR * 2.0, 8.0, FAR * 2.0))
	add_child(_mi)
	# Meeresrauschen (folgt dem Spieler am Strand entlang)
	var stream := Game.sound("surf")
	if stream:
		_surf = AudioStreamPlayer3D.new()
		_surf.stream = CarAudio.loop_stream("surf")
		_surf.unit_size = 22.0
		_surf.max_distance = 140.0
		_surf.volume_db = -6.0
		add_child(_surf)
		_surf.play()


func _build_mesh(grid: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var half := GRID * CELL * 0.5
	var cell := half * 2.0 / grid
	var row := grid + 1
	for j in range(row):
		for i in range(row):
			verts.append(Vector3(-half + i * cell, 0.0, -half + j * cell))
			normals.append(Vector3.UP)
	for j in range(grid):
		for i in range(grid):
			var a := j * row + i
			indices.append_array([a, a + 1, a + row + 1, a, a + row + 1, a + row])
	# Ränder bis zum Horizont (flach)
	var rects := [
		[Vector2(-FAR, -FAR), Vector2(FAR, -half)],
		[Vector2(-FAR, half), Vector2(FAR, FAR)],
		[Vector2(-FAR, -half), Vector2(-half, half)],
		[Vector2(half, -half), Vector2(FAR, half)],
	]
	for r in rects:
		var lo: Vector2 = r[0]
		var hi: Vector2 = r[1]
		var b := verts.size()
		verts.append_array([Vector3(lo.x, 0, lo.y), Vector3(hi.x, 0, lo.y), Vector3(hi.x, 0, hi.y), Vector3(lo.x, 0, hi.y)])
		normals.append_array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
		indices.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _process(delta: float) -> void:
	OceanWaves.time += delta
	RenderingServer.global_shader_parameter_set("ocean_time", OceanWaves.time)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var c := cam.global_position
	var half := GRID * CELL * 0.5
	var coarse := CityLayout.QUAY_Z - 8.0 - c.z > COARSE_FROM
	var want := _coarse if coarse else _dense
	if _mi.mesh != want:
		_mi.mesh = want
	# auf Gitterweite einrasten (sonst "wandern" die Wellen mit der Kamera)
	var snap := half * 2.0 / COARSE_GRID if coarse else CELL * 2.0
	var cz := maxf(snappedf(c.z, snap), CityLayout.QUAY_Z - 8.0 + half - 40.0)
	_mi.global_position = Vector3(snappedf(c.x, snap), 0.0, cz)
	if _surf:
		_surf.global_position = Vector3(clampf(c.x, -300.0, 300.0), CityLayout.SEA_LEVEL + 0.5, CityLayout.SHORE_Z + 4.0)
