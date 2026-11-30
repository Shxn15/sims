class_name StreetLamp
extends Node3D
## Straßenlaterne, die vom Tag/Nacht-Zyklus ein- und ausgeschaltet wird.

const LIGHT_COLOR := Color(1.0, 0.78, 0.5)

var light: OmniLight3D
var glass_material: StandardMaterial3D
var max_energy := 2.4


func build(height := 3.3, cast_shadow := false) -> void:
	var metal := MeshFactory.material(Color(0.16, 0.18, 0.22), 0.45, 0.6)
	var base := MeshInstance3D.new()
	base.mesh = MeshFactory.cylinder(0.16, 0.12, 0.35, 14, 0.03)
	base.material_override = metal
	add_child(base)
	var pole := MeshInstance3D.new()
	pole.mesh = MeshFactory.cylinder(0.055, 0.045, height, 10, 0.01)
	pole.material_override = metal
	add_child(pole)
	var cap := MeshInstance3D.new()
	cap.mesh = MeshFactory.cylinder(0.2, 0.05, 0.16, 14, 0.02)
	cap.material_override = metal
	cap.position.y = height + 0.36
	add_child(cap)
	var frame := MeshInstance3D.new()
	frame.mesh = MeshFactory.rounded_box(Vector3(0.3, 0.06, 0.3), 0.02, 2)
	frame.material_override = metal
	frame.position.y = height - 0.02
	add_child(frame)

	glass_material = StandardMaterial3D.new()
	glass_material.albedo_color = Color(1.0, 0.95, 0.85)
	glass_material.roughness = 0.2
	glass_material.emission_enabled = true
	glass_material.emission = LIGHT_COLOR
	glass_material.emission_energy_multiplier = 0.0
	var glass := MeshInstance3D.new()
	glass.mesh = MeshFactory.rounded_box(Vector3(0.24, 0.36, 0.24), 0.05, 2)
	glass.material_override = glass_material
	glass.position.y = height + 0.18
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass)

	light = OmniLight3D.new()
	light.light_color = LIGHT_COLOR
	light.omni_range = 11.0
	light.omni_attenuation = 1.3
	light.light_energy = 0.0
	light.light_size = 0.15
	light.shadow_enabled = cast_shadow
	light.shadow_bias = 0.06
	light.position.y = height + 0.1
	light.visible = false
	add_child(light)

	var body := StaticBody3D.new()
	body.collision_layer = Game.LAYER_PROPS
	body.collision_mask = 0
	var col := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.12
	shape.height = height
	col.shape = shape
	col.position.y = height * 0.5
	body.add_child(col)
	add_child(body)


func set_lit(level: float) -> void:
	if light == null:
		return
	light.light_energy = max_energy * level
	light.visible = level > 0.01
	glass_material.emission_energy_multiplier = 6.0 * level
