class_name RestaurantCustomer
extends Node3D
## Ein Gast im Sonnen-Burger: läuft (kinematisch) Wegpunkte im Restaurant ab, steht in der
## Schlange, sitzt am Tisch, isst, trägt das Tablett zur Rückgabe. Koordinaten = Restaurant-lokal.
## Über dem Kopf: Sprechblase (Text) und Geduldsbalken.

const L = preload("res://scripts/restaurant/fastfood_layout.gd")
const BAR_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
instance uniform float progress = 1.0;
instance uniform vec4 fill_color : source_color = vec4(0.4, 0.9, 0.4, 1.0);
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float inner = step(0.12, UV.y) * step(UV.y, 0.88) * step(0.02, UV.x) * step(UV.x, 0.98);
	vec3 col = UV.x < progress ? fill_color.rgb : vec3(0.12, 0.12, 0.16);
	ALBEDO = mix(vec3(1.0), col, inner);
}
"""

static var _bar_material: ShaderMaterial

var model: CharacterModel
var group: RefCounted          ## FastFoodRestaurant.CustomerGroup
var leader := false
var speed := 1.25
var facing := 0.0
var path := PackedVector3Array()
var path_i := 0
var seated := false
var seat_table := -1
var seat_index := -1
var tray: Node3D               ## getragenes Tablett (zur Rückgabe)
var food_in_hand: Node3D
var _bubble: Label3D
var _bar: MeshInstance3D
var _bubble_t := 0.0
var _moving_speed := 0.0


func setup(m: CharacterModel) -> void:
	model = m
	add_child(m)
	m.position = Vector3.ZERO
	m.rotation = Vector3.ZERO
	m.mode = CharacterModel.Mode.LOCOMOTION
	m.carry = 0.0
	m.eat = 0.0
	m.talk = 0.0
	m.wave_target = 0.0
	m.idle_look_around = true
	m.reset_secondary()
	_bubble = Label3D.new()
	_bubble.font = Game.font_black
	_bubble.font_size = 48
	_bubble.pixel_size = 0.0045
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.outline_size = 14
	_bubble.outline_modulate = Color(0.08, 0.1, 0.16, 0.9)
	_bubble.position = Vector3(0, m.stand_height + 0.42, 0)
	_bubble.visible = false
	_bubble.no_depth_test = false
	add_child(_bubble)
	if _bar_material == null:
		var sh := Shader.new()
		sh.code = BAR_SHADER
		_bar_material = ShaderMaterial.new()
		_bar_material.shader = sh
	_bar = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.46, 0.07)
	_bar.mesh = q
	_bar.material_override = _bar_material
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar.position = Vector3(0, m.stand_height + 0.26, 0)
	_bar.visible = false
	add_child(_bar)


## Gibt das Modell zurück (für den Pool) und entfernt alle Anhängsel.
func release_model() -> CharacterModel:
	var m := model
	if food_in_hand:
		food_in_hand.queue_free()
		food_in_hand = null
	if tray:
		tray.queue_free()
		tray = null
	if m and m.get_parent() == self:
		remove_child(m)
	model = null
	return m


func walk(points: PackedVector3Array) -> void:
	path = points
	path_i = 0
	if seated:
		stand_up()


func arrived() -> bool:
	return path_i >= path.size()


func set_bubble(text: String, col := Color(1, 1, 1)) -> void:
	_bubble.visible = text != ""
	_bubble.text = text
	_bubble.modulate = col


func set_bar(progress: float) -> void:
	if progress < 0.0:
		_bar.visible = false
		return
	_bar.visible = true
	var p := clampf(progress, 0.0, 1.0)
	_bar.set_instance_shader_parameter("progress", p)
	var c := Color(0.95, 0.3, 0.25).lerp(Color(1.0, 0.8, 0.25), smoothstep(0.1, 0.45, p)).lerp(Color(0.4, 0.88, 0.45), smoothstep(0.45, 0.8, p))
	_bar.set_instance_shader_parameter("fill_color", c)


func face_dir(d: Vector3) -> void:
	if d.length_squared() > 1e-6:
		facing = atan2(-d.x, -d.z)


func sit(table: int, seat: int) -> void:
	var st: Array = L.seats(table)[seat]
	var sp: Vector3 = st[0]
	var face: Vector3 = st[1]
	position = sp
	face_dir(face)
	rotation.y = facing
	seated = true
	seat_table = table
	seat_index = seat
	model.mode = CharacterModel.Mode.CHAIR
	model.position = model.sit_offset(L.SEAT_H)
	path.clear()
	path_i = 0


func stand_up() -> void:
	if not seated:
		return
	seated = false
	model.mode = CharacterModel.Mode.LOCOMOTION
	model.position = Vector3.ZERO
	model.eat = 0.0
	if food_in_hand:
		food_in_hand.queue_free()
		food_in_hand = null
	# einen Schritt vom Tisch weg
	var st: Array = L.seats(seat_table)[seat_index]
	var face: Vector3 = st[1]
	position = (st[0] as Vector3) - face * 0.45


func take_tray(t: Node3D) -> void:
	tray = t
	if t.get_parent():
		t.get_parent().remove_child(t)
	model.add_child(t)
	t.position = model.carry_point() + Vector3(0, -0.04, -0.06)
	t.rotation = Vector3.ZERO
	model.carry = 1.0
	model.carry_wide = 1.0


func drop_tray() -> Node3D:
	var t := tray
	tray = null
	model.carry = 0.0
	if t and t.get_parent() == model:
		model.remove_child(t)
	return t


func hold_food(mesh: Mesh) -> void:
	if food_in_hand == null and model.held_slot:
		food_in_hand = MeshInstance3D.new()
		food_in_hand.material_override = Food.material()
		model.held_slot.add_child(food_in_hand)
		food_in_hand.rotation = Vector3(PI * 0.5, 0, 0)
		food_in_hand.scale = Vector3.ONE * 0.85
	if food_in_hand:
		(food_in_hand as MeshInstance3D).mesh = mesh


func step(delta: float) -> void:
	var move := 0.0
	if not seated and path_i < path.size():
		var target := path[path_i]
		var to := Vector3(target.x - position.x, 0.0, target.z - position.z)
		var dist := to.length()
		var st := speed * delta
		if dist <= st:
			position.x = target.x
			position.z = target.z
			path_i += 1
		else:
			var dir := to / dist
			position.x += dir.x * st
			position.z += dir.z * st
			face_dir(dir)
			move = speed
		position.y = move_toward(position.y, L.floor_y(position.x, position.z), delta * 1.5)
	_moving_speed = lerpf(_moving_speed, move, 1.0 - exp(-10.0 * delta))
	rotation.y = lerp_angle(rotation.y, facing, 1.0 - exp(-10.0 * delta))
	model.speed = _moving_speed
	model.on_floor = true
	model.animate(delta)
	if _bubble.visible:
		_bubble_t += delta
		_bubble.position.y = model.stand_height + 0.42 + sin(_bubble_t * 3.0) * 0.03 - (0.45 if seated else 0.0)
	_bar.position.y = model.stand_height + 0.26 - (0.45 if seated else 0.0)
