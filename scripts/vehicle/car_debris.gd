class_name CarDebris
extends RigidBody3D
## Abgefallenes Autoteil (Stoßstange, Haube, Spiegel, Spoiler ...): fällt physikalisch zu Boden und
## verschwindet nach einer Weile bzw. wenn das Auto in der Werkstatt repariert wird.

const LIFETIME := 45.0

var _life := LIFETIME


static func spawn(car: Car, part: String) -> CarDebris:
	var model := car.model
	if model == null:
		return null
	var node := model.part_node(part)
	if node == null or not node.visible:
		return null
	var meshes := model.part_meshes(part)
	if meshes.is_empty():
		return null
	var d := CarDebris.new()
	d.name = "Truemmer_%s" % part
	d.add_to_group("car_debris")
	d.set_meta("car_id", car.get_instance_id())
	d.collision_layer = 0
	d.collision_mask = Game.LAYER_WORLD
	d.mass = 14.0 if part.begins_with("mirror") else 28.0
	d.physics_material_override = PhysicsMaterial.new()
	d.physics_material_override.bounce = 0.25
	d.physics_material_override.friction = 0.7
	var aabb := AABB()
	var first := true
	for m in meshes:
		var mesh: Mesh = m[0]
		var xf: Transform3D = m[1]
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.transform = xf
		mi.material_override = m[2]
		d.add_child(mi)
		if m[2] == model.glass_mat():
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := xf * mesh.get_aabb()
		aabb = a if first else aabb.merge(a)
		first = false
	var shape := BoxShape3D.new()
	shape.size = (aabb.size * 0.85).max(Vector3(0.05, 0.05, 0.05))
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = aabb.get_center()
	d.add_child(col)
	car.get_parent().add_child(d)
	d.global_transform = node.global_transform
	var away := (node.global_transform.origin - car.global_position)
	away.y = 0.0
	d.linear_velocity = car.linear_velocity * 0.65 + away.normalized() * randf_range(1.0, 2.5) + Vector3.UP * randf_range(1.0, 2.5)
	d.angular_velocity = Vector3(randf_range(-4, 4), randf_range(-3, 3), randf_range(-4, 4))
	d.reset_physics_interpolation()
	return d


func _physics_process(delta: float) -> void:
	_life -= delta
	if _life <= 0.0 or global_position.y < -40.0:
		queue_free()
