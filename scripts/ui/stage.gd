class_name Stage
extends RefCounted
## Gemeinsame Bühne für Hauptmenü und Charakter-Editor (Wiese, runde Bühne, Bäume, Büsche).


static func build(parent: Node3D) -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	plane.subdivide_width = 4
	plane.subdivide_depth = 4
	ground.mesh = plane
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://shaders/ground.gdshader")
	gmat.set_shader_parameter("plaza_half", -5.0)
	ground.material_override = gmat
	parent.add_child(ground)

	var stage := MeshInstance3D.new()
	stage.mesh = MeshFactory.cylinder(2.5, 2.45, 0.18, 48, 0.05)
	stage.material_override = MeshFactory.material(Color(0.96, 0.93, 0.87), 0.55)
	parent.add_child(stage)
	var inlay := MeshInstance3D.new()
	inlay.mesh = MeshFactory.cylinder(2.15, 2.15, 0.012, 48, 0.004)
	inlay.material_override = MeshFactory.material(Color(0.55, 0.82, 0.72), 0.5)
	inlay.position.y = 0.175
	parent.add_child(inlay)

	var foliage := ShaderMaterial.new()
	foliage.shader = load("res://shaders/foliage.gdshader")
	var trunk_mat := MeshFactory.material(Color(0.47, 0.32, 0.22), 0.9)
	var spots := [Vector3(-5.5, 0, -7), Vector3(4.8, 0, -8.5), Vector3(-10, 0, -14), Vector3(9.5, 0, -13), Vector3(1.5, 0, -18),
		Vector3(-3.2, 0, -12.5), Vector3(14, 0, -20), Vector3(-15, 0, -22)]
	for i in spots.size():
		var root := Node3D.new()
		root.position = spots[i]
		root.scale = Vector3.ONE * (1.0 + 0.15 * (i % 3))
		parent.add_child(root)
		var trunk := MeshInstance3D.new()
		trunk.mesh = MeshFactory.cylinder(0.22, 0.14, 2.6, 10, 0.05)
		trunk.material_override = trunk_mat
		root.add_child(trunk)
		var crown := MeshInstance3D.new()
		crown.mesh = MeshFactory.blob(1.5, 0.18, 40 + i, Vector3(1, 0.9, 1), 24, 16)
		crown.material_override = foliage
		crown.position.y = 3.2
		root.add_child(crown)
	for i in range(7):
		var bush := MeshInstance3D.new()
		bush.mesh = MeshFactory.blob(0.7, 0.2, 70 + i, Vector3(1, 0.7, 1), 18, 12)
		bush.material_override = foliage
		bush.position = Vector3(-6.0 + i * 2.1, 0.2, -4.5 - (i % 2) * 1.3)
		parent.add_child(bush)
