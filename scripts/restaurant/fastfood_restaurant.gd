class_name FastFoodRestaurant
extends Node3D
## Spiellogik des Sonnen-Burgers (Job "Servicekraft"):
##  1. Einstempeln an der Stempeluhr (nur mit angenommenem Job aus der Job-App)
##  2. Gäste kommen herein und stellen sich an der Kasse an -> [E] Bestellung aufnehmen
##  3. In der Küche zubereiten: Getränke zapfen (im grünen Bereich loslassen), Pattys grillen,
##     Burger aus Zutaten zusammensetzen, Pommes frittieren, Softeis zapfen
##  4. Alles auf das Tablett der Bestellung legen, Tablett zum Tisch der Gäste bringen
##  5. Gäste essen, bringen das Tablett zur Rückgabe und lassen Geld auf dem Tisch liegen
##  6. Geld am Tisch abholen -> landet auf dem Konto der Figur
## Koordinaten: siehe FastFoodLayout (dieser Knoten sitzt im Gebäude-Ursprung).

const L = preload("res://scripts/restaurant/fastfood_layout.gd")

signal shift_changed(working: bool)
signal orders_changed
signal order_served(order_id: int)
signal money_collected(cents: int)
signal feedback(text: String, good: bool)

const QUEUE_PATIENCE := 85.0          ## Sekunden Geduld in der Schlange
const FOOD_PATIENCE := 160.0          ## Sekunden Geduld am Tisch, bis das Essen kommt
const EAT_TIME := Vector2(16.0, 26.0)
const FRY_READY := 7.0
const FRY_OVER := 12.0
const FRY_BURN := 17.0
const GRILL_READY := 8.0
const GRILL_BURN := 19.0
const WARM_MAX := 8
const FILL_RATE := 0.42
const SPAWN_INTERVAL := Vector2(16.0, 30.0)
const POOL_SIZE := 10
const TRAY_POS: Array[Vector3] = [
	Vector3(-0.15, 0.028, -0.075), Vector3(0.0, 0.028, -0.075), Vector3(0.15, 0.028, -0.075),
	Vector3(-0.15, 0.028, 0.08), Vector3(0.0, 0.028, 0.08), Vector3(0.15, 0.028, 0.08),
]

enum G { ENTER, ORDERING, TO_TABLE, WAITING, EATING, CLEARING, LEAVING, GONE }


class Order extends RefCounted:
	var id := 0
	var table := -1
	var items: Array = []          ## {"kind", "variant", "done", "wrong", "quality", "node"}
	var group: RefCounted
	var slot := -1
	var tray: Node3D
	var label: Label3D
	var time_ordered := 0.0
	var carried := false

	func price() -> int:
		var p := 0
		for e in items:
			p += Food.item_price(e["kind"], e["variant"])
		return p

	func done_count() -> int:
		var n := 0
		for e in items:
			if e["done"]:
				n += 1
		return n

	func complete() -> bool:
		return done_count() == items.size()

	func quality() -> float:
		if items.is_empty():
			return 1.0
		var q := 0.0
		for e in items:
			q += float(e["quality"])
		return q / items.size()


class CustomerGroup extends RefCounted:
	var members: Array = []        ## RestaurantCustomer
	var state := 0
	var table := -1
	var order: Order
	var patience := 1.0
	var eat_t := 0.0
	var eat_total := 20.0
	var wait_t := 0.0
	var state_t := 0.0
	var angry := false
	var served := false

	func leader() -> RestaurantCustomer:
		return members[0]


var world: Node
var worker: Player
var shift_earned := 0
var shift_orders := 0
var groups: Array = []
var queue: Array = []                  ## RestaurantCustomer in Reihenfolge (vorne = 0)
var orders: Array = []                 ## offene Bestellungen (noch nicht serviert)
var slots: Array = [null, null, null, null]
var table_group: Array = []
var table_money := PackedInt32Array()
var table_money_nodes: Array = []
var table_tray_nodes: Array = []
var fryer: Array = [{"state": "empty", "t": 0.0}, {"state": "empty", "t": 0.0}]
var grill: Array = []
var warm_patties := 0
var minigame := ""                         ## "", "drink_choose", "drink_fill", "ice_choose", "ice_fill", "burger"
var mini_variant := ""
var mini_fill := 0.0
var burger_stack: Array[String] = []

var _rng := RandomNumberGenerator.new()
var _next_order := 1
var _spawn_timer := 0.0
var _orders_in_shift := 0
var _pool: Array[CharacterModel] = []
var _pool_building := false
var _fill_held := false
var _label_timer := 0.0
var _time := 0.0
# Optik
var _door_l: Node3D
var _door_r: Node3D
var _door_open := 0.0
var _screen: Label3D
var _register_label: Label3D
var _baskets: Array[Node3D] = []
var _basket_fries: Array[MeshInstance3D] = []
var _patties: Array[MeshInstance3D] = []
var _warm_nodes: Array[MeshInstance3D] = []
var _board: MeshInstance3D
var _mini_cup: Node3D
var _mini_liquid: MeshInstance3D
var _mini_ice: MeshInstance3D
var _table_marker: Label3D
var _steam_grill: CPUParticles3D
var _steam_fryer: CPUParticles3D


func _ready() -> void:
	_rng.randomize()
	add_to_group("interaction_providers")
	for i in range(L.TABLES.size()):
		table_group.append(null)
		table_money.append(0)
		table_money_nodes.append(null)
		table_tray_nodes.append(null)
	for i in range(4):
		grill.append({"state": "empty", "t": 0.0})
	_build_dynamic_props()


# ============================================================================================
# Aufbau der beweglichen Teile
# ============================================================================================

func _mat(col: Color, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


func _build_dynamic_props() -> void:
	var fy := L.FLOOR_Y
	# Schiebetür
	var panel := Door._panel_mesh(1.12, 2.5, 0.05, Color(0.7, 0.72, 0.76), true)
	_door_l = MeshInstance3D.new()
	(_door_l as MeshInstance3D).mesh = panel
	(_door_l as MeshInstance3D).material_override = CityProps.prop_material()
	add_child(_door_l)
	_door_r = MeshInstance3D.new()
	(_door_r as MeshInstance3D).mesh = panel
	(_door_r as MeshInstance3D).material_override = CityProps.prop_material()
	add_child(_door_r)
	_update_door(0.0)
	# Bestell-Bildschirm in der Küche und Kassen-Display
	_screen = _make_label(Vector3(0.6, fy + 2.72, -2.925), 0.0, 30, 0.0042, Color(1.0, 0.92, 0.6))
	_screen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_screen.text = "Sonnen-Burger"
	_register_label = _make_label(Vector3(L.REGISTER_X, fy + L.COUNTER_H + 0.42, 0.43), 0.0, 32, 0.0026, Color(1, 1, 1))
	_register_label.rotation.x = -0.35
	_register_label.text = "Willkommen!"
	# Fritteuse: zwei Körbe mit Pommes
	var top := fy + L.ISLAND_H
	var zc := (L.ISLAND_Z0 + L.ISLAND_Z1) * 0.5 + 0.02
	for k in range(2):
		var b := Node3D.new()
		b.position = Vector3(L.FRYER_X - 0.28 + k * 0.56, top + 0.26, zc)
		add_child(b)
		var basket := MeshInstance3D.new()
		basket.mesh = Food.fries_basket_mesh()
		basket.material_override = CityProps.prop_material()
		basket.scale = Vector3(0.95, 1.0, 0.95)
		b.add_child(basket)
		var fries := MeshInstance3D.new()
		fries.mesh = Food.fries_pile_mesh()
		fries.material_override = _mat(Color(1.0, 0.92, 0.6))
		fries.visible = false
		b.add_child(fries)
		_baskets.append(b)
		_basket_fries.append(fries)
	# Grill: vier Pattys
	for k in range(4):
		var p := MeshInstance3D.new()
		p.mesh = Food.patty_mesh()
		p.material_override = _mat(Color(0.86, 0.46, 0.46), 0.8)
		p.position = Vector3(L.GRILL_X - 0.45 + k * 0.3, top + 0.115, zc + 0.05)
		p.visible = false
		add_child(p)
		_patties.append(p)
	# Warmhaltefach
	for k in range(WARM_MAX):
		var p := MeshInstance3D.new()
		p.mesh = Food.patty_mesh()
		p.material_override = _mat(Color(0.42, 0.24, 0.14), 0.8)
		p.position = Vector3(L.GRILL_X + 0.95 + (k % 2) * 0.16, top + 0.14 + (k / 2) * 0.018, L.ISLAND_Z0 + 0.38)
		p.scale = Vector3(0.65, 1.0, 0.65)
		p.visible = false
		add_child(p)
		_warm_nodes.append(p)
	# Burger-Brett (Stapel wird beim Belegen angezeigt)
	_board = MeshInstance3D.new()
	_board.material_override = Food.material()
	_board.position = Vector3(L.BURGER_X, top + 0.03, L.ISLAND_Z1 - 0.28)
	_board.scale = Vector3.ONE * 1.6
	add_child(_board)
	# Dampf über Grill und Fritteuse
	_steam_grill = _make_steam(Vector3(L.GRILL_X, top + 0.2, zc))
	_steam_fryer = _make_steam(Vector3(L.FRYER_X, top + 0.25, zc))
	# Markierung über dem Zieltisch beim Tablett-Tragen
	_table_marker = _make_label(Vector3.ZERO, 0.0, 64, 0.006, Color(1.0, 0.85, 0.3))
	_table_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_table_marker.outline_size = 18
	_table_marker.visible = false


func _make_label(pos: Vector3, yaw: float, size: int, px: float, col: Color) -> Label3D:
	var l := Label3D.new()
	l.font = Game.font_black
	l.font_size = size
	l.pixel_size = px
	l.modulate = col
	l.outline_size = 8
	l.outline_modulate = Color(0.05, 0.05, 0.08, 0.9)
	l.position = pos
	l.rotation.y = yaw
	l.double_sided = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(l)
	return l


func _make_steam(pos: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = 14
	p.lifetime = 1.6
	p.emitting = false
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.55
	p.gravity = Vector3(0, 0.05, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.45, 0.02, 0.25)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var mesh := SphereMesh.new()
	mesh.radius = 0.06
	mesh.height = 0.12
	mesh.radial_segments = 6
	mesh.rings = 4
	p.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 0.22)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	p.material_override = m
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	add_child(p)
	return p


## Gäste-Modelle vorab bauen (verteilt über mehrere Bilder, damit nichts ruckelt).
func _build_pool() -> void:
	if _pool_building:
		return
	_pool_building = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 2611
	for i in range(POOL_SIZE):
		if not is_inside_tree():
			return
		var m := CharacterModel.new()
		m.build_from(Appearance.random(rng, -1, true))
		_pool.append(m)
		await get_tree().create_timer(0.12).timeout


func _take_model() -> CharacterModel:
	if _pool.is_empty():
		var m := CharacterModel.new()
		m.build_from(Appearance.random(_rng, -1, true))
		return m
	var i := _rng.randi() % _pool.size()
	var m := _pool[i]
	_pool.remove_at(i)
	return m


func _return_model(m: CharacterModel) -> void:
	if m == null:
		return
	m.mode = CharacterModel.Mode.LOCOMOTION
	m.position = Vector3.ZERO
	m.carry = 0.0
	m.eat = 0.0
	m.talk = 0.0
	_pool.append(m)


func _exit_tree() -> void:
	for m in _pool:
		if is_instance_valid(m) and m.get_parent() == null:
			m.free()
	_pool.clear()


# ============================================================================================
# Schicht
# ============================================================================================

func is_working(p: Player) -> bool:
	return worker != null and worker == p


func clock_in(p: Player) -> void:
	if p == null or p.data == null or p.data.job != Jobs.FASTFOOD:
		return
	if worker == p:
		return
	if worker != null:
		clock_out()
	worker = p
	p.set_on_shift(true)
	_build_pool()          # Gäste-Modelle im Hintergrund vorbereiten (nur beim ersten Mal)
	shift_earned = 0
	shift_orders = 0
	_orders_in_shift = 0
	warm_patties = maxi(warm_patties, 2)
	_spawn_timer = 3.0
	shift_changed.emit(true)
	feedback.emit("Schicht begonnen – gleich kommen die ersten Gäste!", true)


## Schicht beenden. Liegengebliebenes Geld wird eingesammelt, Gäste gehen nach Hause.
func clock_out() -> void:
	if worker == null:
		return
	var p := worker
	_abort_mini()
	# Getragenes wegräumen
	if p.carrying:
		var item := p.drop_carry()
		if item:
			item.queue_free()
	var leftover := 0
	for t in range(table_money.size()):
		leftover += table_money[t]
		_clear_table_money(t)
	if leftover > 0:
		_pay(p, leftover)
	for gr in groups.duplicate():
		_send_away(gr, false)
	for o in orders.duplicate():
		_remove_order(o)
	orders.clear()
	p.data.shifts += 1
	p.set_on_shift(false)
	worker = null
	shift_changed.emit(false)
	orders_changed.emit()
	feedback.emit("Schicht beendet: %d Bestellungen, %s verdient." % [shift_orders, SimData.format_money(shift_earned)], true)


## Die gesteuerte Figur wechselt (Tab): laufende Schicht der alten Figur sauber beenden.
func on_active_sim_changing(old: Player) -> void:
	if worker == old:
		clock_out()


func _pay(p: Player, cents: int) -> void:
	if p == null or p.data == null or cents <= 0:
		return
	p.data.add_money(cents)
	p.data.earned += cents
	shift_earned += cents
	money_collected.emit(cents)


# ============================================================================================
# Hauptschleife
# ============================================================================================

func _physics_process(delta: float) -> void:
	_time += delta
	_update_door(delta)
	_update_kitchen(delta)
	if worker != null:
		if not is_instance_valid(worker) or not worker.controlled or not worker.on_shift:
			clock_out()
		elif to_local(worker.global_position).length() > 45.0:
			feedback.emit("Du hast deinen Arbeitsplatz verlassen.", false)
			clock_out()
		else:
			_update_spawning(delta)
			_update_mini(delta)
	for gr in groups.duplicate():
		_update_group(gr, delta)
	for gr in groups:
		for c in gr.members:
			(c as RestaurantCustomer).step(delta)
	_label_timer -= delta
	if _label_timer <= 0.0:
		_label_timer = 0.25
		_update_labels()


func _update_door(delta: float) -> void:
	var door_c := Vector3(0.0, L.FLOOR_Y, L.HZ)
	var want := false
	if world:
		for s in world.sims:
			var lp := to_local((s as Player).global_position)
			if Vector2(lp.x - door_c.x, lp.z - door_c.z).length() < 2.6:
				want = true
				break
	if not want:
		for gr in groups:
			for c in gr.members:
				var cp: Vector3 = (c as Node3D).position
				if Vector2(cp.x, cp.z - door_c.z).length() < 2.3:
					want = true
	_door_open = move_toward(_door_open, 1.0 if want else 0.0, delta * 2.8)
	var e := smoothstep(0.0, 1.0, _door_open)
	_door_l.position = Vector3(-1.12 - e * 1.02, L.FLOOR_Y, L.HZ - 0.13)
	_door_r.position = Vector3(0.0 + e * 1.02, L.FLOOR_Y, L.HZ - 0.13)


# ------------------------------------------------------------------ Küche

func _update_kitchen(delta: float) -> void:
	var frying := false
	for k in range(2):
		var b: Dictionary = fryer[k]
		if b["state"] == "frying":
			b["t"] = float(b["t"]) + delta
			frying = true
		var fries := _basket_fries[k]
		fries.visible = b["state"] != "empty"
		var t: float = b["t"]
		var col := Color(1.0, 0.94, 0.66).lerp(Color(1.0, 0.8, 0.3), smoothstep(0.0, FRY_READY, t))
		col = col.lerp(Color(0.62, 0.38, 0.14), smoothstep(FRY_OVER, FRY_BURN, t))
		col = col.lerp(Color(0.12, 0.08, 0.05), smoothstep(FRY_BURN - 0.5, FRY_BURN + 1.5, t))
		(fries.material_override as StandardMaterial3D).albedo_color = col
		var y := L.FLOOR_Y + L.ISLAND_H + (0.02 if b["state"] == "frying" else 0.26)
		_baskets[k].position.y = move_toward(_baskets[k].position.y, y, delta * 1.2)
		if b["state"] == "frying" and t >= FRY_BURN:
			b["state"] = "frying"   # bleibt im Fett, bis es weggeworfen wird
	_steam_fryer.emitting = frying
	var grilling := false
	for k in range(4):
		var s: Dictionary = grill[k]
		var p := _patties[k]
		p.visible = s["state"] != "empty"
		if s["state"] == "cooking":
			s["t"] = float(s["t"]) + delta
			grilling = true
			var t: float = s["t"]
			var col := Color(0.86, 0.46, 0.46).lerp(Color(0.45, 0.26, 0.15), smoothstep(1.0, GRILL_READY, t))
			col = col.lerp(Color(0.12, 0.08, 0.06), smoothstep(GRILL_BURN - 2.0, GRILL_BURN + 1.0, t))
			(p.material_override as StandardMaterial3D).albedo_color = col
	_steam_grill.emitting = grilling
	for k in range(_warm_nodes.size()):
		_warm_nodes[k].visible = k < warm_patties


func fryer_state(k: int) -> String:
	var b: Dictionary = fryer[k]
	if b["state"] == "empty":
		return "empty"
	var t: float = b["t"]
	if t < FRY_READY:
		return "frying"
	if t < FRY_BURN:
		return "ready"
	return "burnt"


func grill_state(k: int) -> String:
	var s: Dictionary = grill[k]
	if s["state"] == "empty":
		return "empty"
	var t: float = s["t"]
	if t < GRILL_READY:
		return "cooking"
	if t < GRILL_BURN:
		return "done"
	return "burnt"


# ------------------------------------------------------------------ Gäste

func _update_spawning(delta: float) -> void:
	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	_spawn_timer = _rng.randf_range(SPAWN_INTERVAL.x, SPAWN_INTERVAL.y)
	# mehr Betrieb zu den Essenszeiten
	if world and world.cycle:
		var h: float = world.cycle.time_of_day
		if (h > 11.5 and h < 14.0) or (h > 17.5 and h < 20.0):
			_spawn_timer *= 0.7
	spawn_group()


## Neue Gästegruppe (1–2 Personen). Gibt false zurück, wenn kein Tisch frei / Schlange voll.
func spawn_group(size := 0) -> bool:
	var table := _free_table()
	if table < 0:
		return false
	var n := size if size > 0 else (2 if _rng.randf() < 0.3 else 1)
	if queue.size() + n > L.QUEUE_MAX:
		return false
	var gr := CustomerGroup.new()
	gr.table = table
	table_group[table] = gr
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	for i in range(n):
		var c := RestaurantCustomer.new()
		c.name = "Gast"
		add_child(c)
		c.setup(_take_model())
		c.group = gr
		c.leader = i == 0
		c.speed = _rng.randf_range(1.15, 1.4)
		c.position = Vector3(side * _rng.randf_range(5.0, 8.0) + i * 0.5, 0.0, 14.0 + i * 0.6)
		gr.members.append(c)
		queue.append(c)
	gr.state = G.ENTER
	groups.append(gr)
	_refresh_queue(true)
	return true


func _free_table() -> int:
	var free: Array[int] = []
	for t in range(table_group.size()):
		if table_group[t] == null and table_money[t] == 0 and table_tray_nodes[t] == null:
			free.append(t)
	if free.is_empty():
		return -1
	return free[_rng.randi() % free.size()]


func _queue_pos(k: int) -> Vector3:
	return Vector3(L.REGISTER_X, L.FLOOR_Y, L.CUSTOMER_Z + k * L.QUEUE_STEP)


## Schlange neu ordnen: jeder geht zu seinem Platz (neue Gäste über die Tür).
func _refresh_queue(new_arrivals := false) -> void:
	for k in range(queue.size()):
		var c: RestaurantCustomer = queue[k]
		var target := _queue_pos(k)
		var end := c.path[c.path.size() - 1] if c.path.size() > 0 else c.position
		if end.distance_to(target) < 0.05 and c.path.size() > 0:
			continue
		var pts := PackedVector3Array()
		var lp := c.position
		if lp.z > L.HZ - 0.2:
			# noch draußen: durch die Tür
			pts.append(L.OUTSIDE_DOOR)
			pts.append(L.INSIDE_DOOR)
			pts.append(Vector3(1.6, L.FLOOR_Y, maxf(target.z + 0.6, 4.6)))
		pts.append(target)
		c.walk(pts)


func _update_group(gr: CustomerGroup, delta: float) -> void:
	gr.state_t += delta
	var lead := gr.leader()
	match gr.state:
		G.ENTER, G.ORDERING:
			gr.patience -= delta / QUEUE_PATIENCE
			var front: bool = queue.size() > 0 and queue[0] == lead and lead.arrived()
			if front and gr.state == G.ENTER:
				gr.state = G.ORDERING
				gr.state_t = 0.0
			if gr.state == G.ORDERING:
				lead.face_dir(Vector3(0, 0, -1))
				lead.model.talk = 0.6 + 0.4 * sin(_time * 1.3)
				lead.set_bubble("Bestellung, bitte!", Color(1.0, 0.95, 0.75))
			else:
				lead.set_bubble("")
			for c in gr.members:
				(c as RestaurantCustomer).set_bar(gr.patience if gr.patience < 0.75 else -1.0)
			if gr.patience <= 0.0:
				_angry_leave(gr, "Zu lange gewartet!")
		G.TO_TABLE:
			gr.patience -= delta / FOOD_PATIENCE
			var all_seated := true
			for i in range(gr.members.size()):
				var c: RestaurantCustomer = gr.members[i]
				if not c.seated:
					if c.arrived():
						c.sit(gr.table, i % 2)
					else:
						all_seated = false
			if all_seated:
				gr.state = G.EATING if gr.served else G.WAITING
				gr.state_t = 0.0
				if gr.served:
					_start_eating(gr)
		G.WAITING:
			gr.patience -= delta / FOOD_PATIENCE
			lead.set_bubble("#%d" % gr.order.id if gr.order else "", Color(1.0, 0.95, 0.75))
			for c in gr.members:
				(c as RestaurantCustomer).set_bar(gr.patience)
			if gr.patience <= 0.0:
				_angry_leave(gr, "Wo bleibt mein Essen?!")
		G.EATING:
			gr.eat_t += delta
			var frac := gr.eat_t / gr.eat_total
			var tray: Node3D = table_tray_nodes[gr.table]
			if tray:
				var items := tray.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.has_meta("kind"))
				var hide := int(floor(frac * (items.size() + 0.5)))
				for i in range(items.size()):
					(items[i] as Node3D).visible = i >= hide
			if frac >= 1.0:
				_finish_eating(gr)
		G.CLEARING:
			# Tablett zur Rückgabe tragen, dann gehen
			if lead.arrived():
				if lead.tray:
					if gr.state_t > 0.8:
						var t := lead.drop_tray()
						if t:
							t.queue_free()
						lead.model.carry = 0.0
						lead.walk(_exit_path(lead.position))
						gr.state = G.LEAVING
						gr.state_t = 0.0
				else:
					gr.state = G.LEAVING
			else:
				gr.state_t = 0.0
		G.LEAVING:
			var all_out := true
			for c in gr.members:
				if not (c as RestaurantCustomer).arrived():
					all_out = false
			if all_out:
				_remove_group(gr)


func _angry_leave(gr: CustomerGroup, text: String) -> void:
	if gr.angry:
		return
	gr.angry = true
	for c in gr.members:
		(c as RestaurantCustomer).set_bubble("Grrr!", Color(1.0, 0.45, 0.4))
	feedback.emit("Ein Gast ist verärgert gegangen: \"%s\"" % text, false)
	_send_away(gr, true)


## Gruppe verlässt das Restaurant (ohne zu bezahlen).
func _send_away(gr: CustomerGroup, keep_bubble: bool) -> void:
	if gr.order:
		_remove_order(gr.order)
		gr.order = null
	if gr.table >= 0 and table_group[gr.table] == gr:
		table_group[gr.table] = null
		if table_tray_nodes[gr.table]:
			(table_tray_nodes[gr.table] as Node3D).queue_free()
			table_tray_nodes[gr.table] = null
	for c in gr.members:
		var cc := c as RestaurantCustomer
		queue.erase(cc)
		cc.model.talk = 0.0
		cc.set_bar(-1.0)
		if not keep_bubble:
			cc.set_bubble("")
		cc.walk(_exit_path(cc.position))
	gr.state = G.LEAVING
	_refresh_queue()
	orders_changed.emit()


func _remove_group(gr: CustomerGroup) -> void:
	for c in gr.members:
		var cc := c as RestaurantCustomer
		_return_model(cc.release_model())
		cc.queue_free()
	gr.members.clear()
	gr.state = G.GONE
	groups.erase(gr)
	if gr.table >= 0 and table_group[gr.table] == gr:
		table_group[gr.table] = null


## Weg von einer Stelle im Restaurant zur Straße.
func _exit_path(from: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var aisle_z := clampf(from.z, 1.7, 5.2)
	if from.z < L.COUNTER_Z1 + 0.2 and absf(from.x) < L.HX:
		pts.append(Vector3(clampf(from.x, L.FLAP.x + 0.2, L.FLAP.y - 0.2), L.FLOOR_Y, -1.0))
	elif from.z > 5.6 or from.z > L.HZ:
		pass   # schon vorne bei der Tür / draußen
	elif absf(from.x - L.AISLE_X) > 1.5:
		# erst in den Gang zwischen den Tischreihen
		var lane_z := 4.35
		var side_x := from.x + (0.85 if from.x < 0.0 else -0.85)
		pts.append(Vector3(side_x, L.FLOOR_Y, from.z))
		pts.append(Vector3(side_x, L.FLOOR_Y, lane_z))
		aisle_z = lane_z
	if from.z <= L.HZ:
		pts.append(Vector3(L.AISLE_X, L.FLOOR_Y, aisle_z))
		pts.append(L.INSIDE_DOOR)
	pts.append(L.OUTSIDE_DOOR)
	var side := -1.0 if _rng.randf() < 0.5 else 1.0
	pts.append(Vector3(side * _rng.randf_range(5.0, 9.0), 0.0, 14.2))
	return pts


## Weg von der Kasse zu einem Sitzplatz.
func _seat_path(from: Vector3, table: int, seat: int) -> PackedVector3Array:
	var t := L.TABLES[table]
	var st: Array = L.seats(table)[seat]
	var sp: Vector3 = st[0]
	var app_x := t.x + (0.85 if t.x < 0.0 else -0.85)
	var pts := PackedVector3Array()
	pts.append(Vector3(from.x, L.FLOOR_Y, 1.6))
	pts.append(Vector3(app_x, L.FLOOR_Y, 1.6))
	pts.append(Vector3(app_x, L.FLOOR_Y, sp.z))
	pts.append(Vector3(t.x, L.FLOOR_Y, sp.z))
	return pts


# ------------------------------------------------------------------ Bestellung

## Bestellung des vordersten Gastes aufnehmen (an der Kasse).
func take_order() -> bool:
	var gr := _ordering_group()
	if gr == null:
		return false
	var slot := slots.find(null)
	if slot < 0:
		feedback.emit("Alle Tablett-Ablagen sind voll – erst Tabletts servieren!", false)
		return false
	var o := Order.new()
	o.id = _next_order
	_next_order += 1
	o.table = gr.table
	o.group = gr
	o.time_ordered = _time
	_orders_in_shift += 1
	o.items = _generate_items(gr.members.size())
	gr.order = o
	gr.patience = 1.0
	gr.state = G.TO_TABLE
	gr.state_t = 0.0
	# Tablett auf die Ablage
	o.slot = slot
	slots[slot] = o
	o.tray = _make_tray()
	add_child(o.tray)
	o.tray.position = Vector3(L.TRAY_SLOTS[slot], L.FLOOR_Y + L.COUNTER_H + 0.004, 0.4)
	o.label = Label3D.new()
	o.label.font = Game.font_black
	o.label.font_size = 40
	o.label.pixel_size = 0.004
	o.label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	o.label.outline_size = 10
	o.label.outline_modulate = Color(0.05, 0.05, 0.08, 0.9)
	o.label.position = Vector3(0, 0.32, 0)
	o.tray.add_child(o.label)
	orders.append(o)
	for i in range(gr.members.size()):
		var c: RestaurantCustomer = gr.members[i]
		queue.erase(c)
		c.model.talk = 0.0
		c.set_bubble("Tisch %d" % (gr.table + 1), Color(1.0, 0.95, 0.75))
		c.walk(_seat_path(c.position, gr.table, i % 2))
	_refresh_queue()
	_register_label.text = "#%d  %s" % [o.id, SimData.format_money(o.price())]
	orders_changed.emit()
	Game.play_sfx("waypoint", global_position + global_transform.basis * Vector3(L.REGISTER_X, 1.2, 0.4), -10.0, 1.3)
	return true


func _ordering_group() -> CustomerGroup:
	for gr in groups:
		if gr.state == G.ORDERING:
			return gr
	return null


func _generate_items(people: int) -> Array:
	var items: Array = []
	if _orders_in_shift == 1:
		# erste Bestellung der Schicht: einfach zum Reinkommen
		items.append(_entry("burger", "cheeseburger"))
		items.append(_entry("drink", "cola"))
		return items
	for p in range(people):
		var before := items.size()
		if _rng.randf() < 0.85:
			var r := _rng.randf()
			var recipe := "hamburger" if r < 0.3 else ("cheeseburger" if r < 0.65 else ("bacon" if r < 0.85 else "double"))
			items.append(_entry("burger", recipe))
		if _rng.randf() < 0.55:
			items.append(_entry("fries", ""))
		if _rng.randf() < 0.75:
			items.append(_entry("drink", Food.DRINK_IDS[_rng.randi() % Food.DRINK_IDS.size()]))
		if _rng.randf() < 0.3:
			items.append(_entry("ice", Food.ICE_IDS[_rng.randi() % Food.ICE_IDS.size()]))
		if items.size() == before:
			items.append(_entry("drink", Food.DRINK_IDS[_rng.randi() % Food.DRINK_IDS.size()]))
	while items.size() > TRAY_POS.size():
		items.pop_back()
	return items


func _entry(kind: String, variant: String) -> Dictionary:
	return {"kind": kind, "variant": variant, "done": false, "wrong": false, "quality": 0.0, "node": null}


func _make_tray() -> Node3D:
	var t := MeshInstance3D.new()
	t.mesh = Food.tray_mesh()
	t.material_override = Food.material()
	return t


func _remove_order(o: Order) -> void:
	orders.erase(o)
	if o.slot >= 0 and o.slot < slots.size() and slots[o.slot] == o:
		slots[o.slot] = null
	o.slot = -1
	if o.carried and worker and worker.carrying == o.tray:
		worker.drop_carry()
	if o.tray and is_instance_valid(o.tray):
		o.tray.queue_free()
	o.tray = null


## Gegenstand aus der Hand auf das passende Tablett legen. Ältere Bestellungen zuerst.
func place_on_tray(item: Node3D) -> Dictionary:
	var kind: String = item.get_meta("kind", "")
	var variant: String = item.get_meta("variant", "")
	var target_o: Order = null
	var target_e: Dictionary = {}
	var wrong := false
	for pass_i in range(2):
		for o: Order in orders:
			if o.slot < 0:
				continue
			for e in o.items:
				if e["done"] or e["kind"] != kind:
					continue
				if pass_i == 0 and e["variant"] != variant:
					continue
				target_o = o
				target_e = e
				wrong = pass_i == 1
				break
			if target_o:
				break
		if target_o:
			break
	if target_o == null:
		return {}
	var idx := target_o.items.find(target_e)
	target_e["done"] = true
	target_e["wrong"] = wrong
	var q := float(item.get_meta("quality", 1.0))
	target_e["quality"] = q * (0.35 if wrong else 1.0)
	target_e["node"] = item
	if item.get_parent():
		item.get_parent().remove_child(item)
	target_o.tray.add_child(item)
	item.position = TRAY_POS[idx]
	item.rotation = Vector3(0, _rng.randf_range(-0.4, 0.4), 0)
	item.scale = Vector3.ONE
	orders_changed.emit()
	return {"order": target_o, "wrong": wrong}


func serve(o: Order) -> void:
	var gr: CustomerGroup = o.group
	if worker and worker.carrying == o.tray:
		worker.drop_carry()
	o.carried = false
	if o.slot >= 0 and slots[o.slot] == o:
		slots[o.slot] = null
	o.slot = -1
	var t := o.table
	if o.tray.get_parent():
		o.tray.get_parent().remove_child(o.tray)
	add_child(o.tray)
	var tp := L.TABLES[t]
	o.tray.position = Vector3(tp.x, L.FLOOR_Y + L.TABLE_H + 0.002, tp.y)
	o.tray.rotation = Vector3.ZERO
	if o.label:
		o.label.queue_free()
		o.label = null
	table_tray_nodes[t] = o.tray
	orders.erase(o)
	shift_orders += 1
	if worker and worker.data:
		worker.data.orders_served += 1
	gr.served = true
	gr.wait_t = _time - o.time_ordered
	if gr.state == G.WAITING:
		_start_eating(gr)
	order_served.emit(o.id)
	orders_changed.emit()
	var q := o.quality()
	if q >= 0.95:
		feedback.emit("Bestellung #%d serviert – perfekt!" % o.id, true)
	elif q >= 0.7:
		feedback.emit("Bestellung #%d serviert." % o.id, true)
	else:
		feedback.emit("Bestellung #%d serviert – die Gäste sind nicht ganz zufrieden." % o.id, false)


func _start_eating(gr: CustomerGroup) -> void:
	gr.state = G.EATING
	gr.state_t = 0.0
	gr.eat_t = 0.0
	gr.eat_total = _rng.randf_range(EAT_TIME.x, EAT_TIME.y)
	var burger_mesh: Mesh = Food.burger_mesh(Food.RECIPES["cheeseburger"]["stack"])
	if gr.order:
		for e in gr.order.items:
			if e["kind"] == "burger":
				var st: Array = Food.RECIPES.get(e["variant"], Food.RECIPES["cheeseburger"])["stack"]
				burger_mesh = Food.burger_mesh(st)
				break
	var q := gr.order.quality() if gr.order else 1.0
	for c in gr.members:
		var cc := c as RestaurantCustomer
		cc.model.eat = 1.0
		cc.hold_food(burger_mesh)
		cc.set_bar(-1.0)
		cc.set_bubble("Lecker!" if q >= 0.85 else "Hmm …", Color(0.7, 1.0, 0.7) if q >= 0.85 else Color(1.0, 0.85, 0.6))


func _finish_eating(gr: CustomerGroup) -> void:
	var o := gr.order
	var amount := 0
	if o:
		var q := o.quality()
		var speed := clampf(1.3 - gr.wait_t / 150.0, 0.9, 1.3)
		amount = int(round(o.price() * clampf(q, 0.3, 1.0) * speed / 10.0)) * 10
	var t := gr.table
	if amount > 0:
		table_money[t] = amount
		var money := MeshInstance3D.new()
		money.mesh = Food.money_mesh()
		money.material_override = Food.material()
		var tp := L.TABLES[t]
		add_child(money)
		money.position = Vector3(tp.x - 0.3, L.FLOOR_Y + L.TABLE_H + 0.002, tp.y + 0.15)
		table_money_nodes[t] = money
	# Leiter nimmt das Tablett mit zur Rückgabe, die anderen gehen schon
	var lead := gr.leader()
	for i in range(gr.members.size()):
		var c: RestaurantCustomer = gr.members[i]
		c.stand_up()
		c.set_bubble("Danke!" if amount > 0 else "", Color(1.0, 0.95, 0.75))
		if i == 0:
			var tray: Node3D = table_tray_nodes[t]
			if tray:
				for child in tray.get_children():
					if child is MeshInstance3D and child.has_meta("kind"):
						child.queue_free()
				c.take_tray(tray)
				table_tray_nodes[t] = null
			c.walk(_return_path(c.position))
		else:
			c.walk(_exit_path(c.position))
	gr.state = G.CLEARING
	gr.state_t = 0.0
	gr.order = null
	if table_group[t] == gr:
		table_group[t] = null
	lead.model.eat = 0.0


func _return_path(from: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var rp := L.RETURN_POS
	var lane_z := 4.35
	if from.x < 0.0:
		pts.append(Vector3(from.x + 0.85, L.FLOOR_Y, from.z))
		pts.append(Vector3(from.x + 0.85, L.FLOOR_Y, lane_z))
	else:
		pts.append(Vector3(from.x - 0.85, L.FLOOR_Y, from.z))
		pts.append(Vector3(from.x - 0.85, L.FLOOR_Y, lane_z))
		pts.append(Vector3(1.0, L.FLOOR_Y, lane_z))
	pts.append(Vector3(rp.x, L.FLOOR_Y, rp.y - 0.65))
	return pts


func take_table_money(t: int) -> int:
	var amount := table_money[t]
	if amount <= 0:
		return 0
	_clear_table_money(t)
	_pay(worker, amount)
	feedback.emit("+%s eingesammelt (Tisch %d)" % [SimData.format_money(amount), t + 1], true)
	Game.play_sfx("goal_reached", global_position + global_transform.basis * Vector3(L.TABLES[t].x, 1.0, L.TABLES[t].y), -8.0, 1.4)
	return amount


func _clear_table_money(t: int) -> void:
	table_money[t] = 0
	if table_money_nodes[t]:
		(table_money_nodes[t] as Node3D).queue_free()
		table_money_nodes[t] = null


# ============================================================================================
# Interaktionen ([E]) – siehe Player.best_interaction()
# ============================================================================================

func _consider(best: Dictionary, lp: Vector3, spot: Vector2, radius: float, text: String, action: Callable) -> void:
	var d := Vector2(lp.x - spot.x, lp.z - spot.y).length()
	if d > radius:
		return
	if best.is_empty() or d < float(best["dist"]):
		best["dist"] = d
		best["text"] = text
		best["action"] = action


func query_interaction(p: Player) -> Dictionary:
	if world == null or p != world.player or not p.controlled or p.busy:
		return {}
	var lp := to_local(p.global_position)
	if absf(lp.x) > L.HX + 1.0 or absf(lp.z) > L.HZ + 1.0 or absf(lp.y - L.FLOOR_Y) > 1.2:
		return {}
	var best := {}
	var has_job: bool = p.data != null and p.data.job == Jobs.FASTFOOD
	var working := is_working(p)
	# Stempeluhr
	var clock := Vector2(L.CLOCK_POS.x, -0.5)
	if working:
		_consider(best, lp, clock, 1.0, "[E] Ausstempeln (Schicht beenden)", clock_out)
	elif has_job:
		_consider(best, lp, clock, 1.0, "[E] Einstempeln (Schicht beginnen)", clock_in.bind(p))
	else:
		_consider(best, lp, clock, 1.0, "[E] Stempeluhr", func() -> void:
			feedback.emit("Du arbeitest hier noch nicht. Nimm den Job in der Job-App an (Pfeiltaste hoch = Handy).", false))
	if not working:
		if has_job:
			for x in [L.FRYER_X, L.GRILL_X, L.BURGER_X, L.DRINK_X, L.ICE_X, L.REGISTER_X]:
				var z: float = L.STAFF_Z if x == L.REGISTER_X else L.STATION_Z
				_consider(best, lp, Vector2(x, z), 1.0, "Erst an der Stempeluhr einstempeln (neben dem Durchgang)", func() -> void: pass)
		return best
	var carrying := p.carrying
	var kind := p.carrying_kind
	# Kasse
	var gr := _ordering_group()
	if gr != null and carrying == null:
		_consider(best, lp, Vector2(L.REGISTER_X, L.STAFF_Z), 1.1, "[E] Bestellung aufnehmen", func() -> void: take_order())
	# Tablett-Ablage
	var near_slot := -1
	var slot_d := 1.1
	for i in range(L.TRAY_SLOTS.size()):
		var d := Vector2(lp.x - L.TRAY_SLOTS[i], lp.z - L.STAFF_Z).length()
		if d < slot_d:
			slot_d = d
			near_slot = i
	if near_slot >= 0:
		var spot := Vector2(L.TRAY_SLOTS[near_slot], L.STAFF_Z)
		if carrying != null and kind != "tray":
			_consider(best, lp, spot, 1.2, "[E] Auf das Tablett legen", _action_place)
		elif kind == "tray":
			_consider(best, lp, spot, 1.2, "[E] Tablett abstellen", _action_tray_back)
		else:
			var o: Order = slots[near_slot]
			if o == null:
				for oo in slots:
					if oo != null:
						o = oo
						break
			if o != null:
				if o.complete():
					_consider(best, lp, spot, 1.2, "[E] Tablett #%d nehmen (Tisch %d)" % [o.id, o.table + 1], _action_take_tray.bind(o))
				else:
					_consider(best, lp, spot, 1.2, "Tablett #%d: noch %d von %d Sachen" % [o.id, o.items.size() - o.done_count(), o.items.size()], func() -> void: pass)
	# Küchenstationen
	if carrying == null:
		_consider(best, lp, Vector2(L.FRYER_X, L.STATION_Z), 1.0, _fryer_text(), _action_fryer)
		_consider(best, lp, Vector2(L.GRILL_X, L.STATION_Z), 1.0, _grill_text(), _action_grill)
		_consider(best, lp, Vector2(L.BURGER_X, L.STATION_Z), 1.0, "[E] Burger belegen", _action_burger)
		_consider(best, lp, Vector2(L.DRINK_X, L.STATION_Z), 1.0, "[E] Getränk zapfen", _action_drink)
		_consider(best, lp, Vector2(L.ICE_X, L.STATION_Z), 1.0, "[E] Softeis zapfen", _action_ice)
	elif kind != "tray":
		_consider(best, lp, Vector2(L.TRASH_POS.x, L.TRASH_POS.y + 0.75), 1.1, "[E] Wegwerfen", _action_trash)
	# Tische: servieren / Geld nehmen
	for t in range(L.TABLES.size()):
		var tp := L.TABLES[t]
		var spot := tp
		if kind == "tray":
			var o := _carried_order()
			if o and o.table == t:
				_consider(best, lp, spot, 1.7, "[E] Bestellung #%d servieren" % o.id, serve.bind(o))
			elif o:
				_consider(best, lp, spot, 1.3, "Falscher Tisch – #%d gehört an Tisch %d" % [o.id, o.table + 1], func() -> void: pass)
		elif table_money[t] > 0 and carrying == null:
			_consider(best, lp, spot, 1.7, "[E] Geld nehmen (%s)" % SimData.format_money(table_money[t]), func() -> void: take_table_money(t))
	return best


func _carried_order() -> Order:
	if worker == null or worker.carrying == null:
		return null
	for o: Order in orders:
		if o.carried and o.tray == worker.carrying:
			return o
	return null


func _fryer_text() -> String:
	for k in range(2):
		if fryer_state(k) == "ready":
			return "[E] Pommes abfüllen"
	for k in range(2):
		if fryer_state(k) == "burnt":
			return "[E] Verbrannte Pommes wegwerfen"
	for k in range(2):
		if fryer_state(k) == "empty":
			return "[E] Pommes ins Fett"
	var t := maxf(FRY_READY - float(fryer[0]["t"]), FRY_READY - float(fryer[1]["t"]))
	return "Pommes brutzeln … (noch %d s)" % int(ceil(maxf(t, 0.0)))


func _grill_text() -> String:
	var states: Array[String] = []
	for k in range(4):
		states.append(grill_state(k))
	if "burnt" in states:
		return "[E] Verbranntes Patty wegwerfen"
	if "done" in states:
		return "[E] Fertige Pattys ins Warmhaltefach (%d drin)" % warm_patties
	if "empty" in states:
		return "[E] Patty auf den Grill legen (Warmhaltefach: %d)" % warm_patties
	return "Pattys brutzeln … (Warmhaltefach: %d)" % warm_patties


# ------------------------------------------------------------------ Aktionen

func _action_place() -> void:
	var p := worker
	if p == null or p.carrying == null:
		return
	var item := p.carrying
	var res := place_on_tray(item)
	if res.is_empty():
		feedback.emit("Das braucht gerade keine Bestellung. (Mülleimer: [E] Wegwerfen)", false)
		return
	p.drop_carry()
	# Hinweis: drop_carry hat das Item schon aus dem Modell genommen – place_on_tray hängt es ans Tablett
	var o: Order = res["order"]
	if res["wrong"]:
		feedback.emit("Hmm, das war so nicht bestellt (Bestellung #%d)." % o.id, false)
	elif o.complete():
		feedback.emit("Bestellung #%d ist komplett – Tablett zu Tisch %d bringen!" % [o.id, o.table + 1], true)


func _action_take_tray(o: Order) -> void:
	var p := worker
	if p == null or p.carrying != null or not o.complete():
		return
	slots[o.slot] = null
	o.slot = -1
	o.carried = true
	if o.label:
		o.label.visible = false
	p.carry_item(o.tray, "tray", true)
	orders_changed.emit()


func _action_tray_back() -> void:
	var o := _carried_order()
	var slot := slots.find(null)
	if o == null or slot < 0:
		return
	worker.drop_carry()
	o.carried = false
	o.slot = slot
	slots[slot] = o
	add_child(o.tray)
	o.tray.position = Vector3(L.TRAY_SLOTS[slot], L.FLOOR_Y + L.COUNTER_H + 0.004, 0.4)
	o.tray.rotation = Vector3.ZERO
	if o.label:
		o.label.visible = true
	orders_changed.emit()


func _action_trash() -> void:
	var p := worker
	if p == null or p.carrying == null or p.carrying_kind == "tray":
		return
	var item := p.drop_carry()
	if item:
		item.queue_free()
	feedback.emit("Weggeworfen.", false)


func _give(item: MeshInstance3D, kind: String, variant: String, quality: float) -> void:
	item.set_meta("kind", kind)
	item.set_meta("variant", variant)
	item.set_meta("quality", quality)
	worker.carry_item(item, kind + (":" + variant if variant != "" else ""), false)


func _action_fryer() -> void:
	for k in range(2):
		if fryer_state(k) == "ready":
			var t: float = fryer[k]["t"]
			fryer[k] = {"state": "empty", "t": 0.0}
			var q := 1.0 if t < FRY_OVER else 0.75
			_give(Food.make_node("fries", ""), "fries", "", q)
			feedback.emit("Pommes goldbraun!" if q >= 1.0 else "Pommes etwas dunkel …", q >= 1.0)
			return
	for k in range(2):
		if fryer_state(k) == "burnt":
			fryer[k] = {"state": "empty", "t": 0.0}
			feedback.emit("Verbrannte Pommes entsorgt.", false)
			return
	for k in range(2):
		if fryer_state(k) == "empty":
			fryer[k] = {"state": "frying", "t": 0.0}
			return


func _action_grill() -> void:
	var states: Array[String] = []
	for k in range(4):
		states.append(grill_state(k))
	if "burnt" in states:
		for k in range(4):
			if states[k] == "burnt":
				grill[k] = {"state": "empty", "t": 0.0}
		feedback.emit("Verbrannte Pattys entsorgt.", false)
		return
	if "done" in states:
		var moved := 0
		for k in range(4):
			if states[k] == "done" and warm_patties < WARM_MAX:
				grill[k] = {"state": "empty", "t": 0.0}
				warm_patties += 1
				moved += 1
		if moved == 0:
			feedback.emit("Das Warmhaltefach ist voll.", false)
		return
	for k in range(4):
		if states[k] == "empty":
			grill[k] = {"state": "cooking", "t": 0.0}
			return


# ------------------------------------------------------------------ Minispiele

func _start_mini(kind: String, station_x: float) -> void:
	minigame = kind
	mini_variant = ""
	mini_fill = 0.0
	_fill_held = false
	burger_stack.clear()
	worker.busy = true
	worker.busy_yaw = _world_yaw(Vector3(0, 0, -1))
	worker.global_position = to_global(Vector3(station_x, L.FLOOR_Y + 0.02, L.STATION_Z))
	_update_mini_hint()


func _action_drink() -> void:
	_start_mini("drink_choose", L.DRINK_X)


func _action_ice() -> void:
	_start_mini("ice_choose", L.ICE_X)


func _action_burger() -> void:
	_start_mini("burger", L.BURGER_X)
	_board.mesh = null


func _abort_mini() -> void:
	if minigame == "burger":
		warm_patties = mini(warm_patties + burger_stack.count("patty"), WARM_MAX)
	minigame = ""
	burger_stack.clear()
	_board.mesh = null
	_clear_mini_cup()
	if worker:
		worker.busy = false
		worker.busy_yaw = NAN
		worker.hint_override = ""


func _end_mini() -> void:
	minigame = ""
	if worker:
		worker.busy = false
		worker.busy_yaw = NAN
		worker.hint_override = ""


func _update_mini_hint() -> void:
	if worker == null:
		return
	match minigame:
		"drink_choose":
			worker.hint_override = "[1] Cola  [2] Orangenlimo  [3] Wasser    [Rücktaste] Abbrechen"
		"ice_choose":
			worker.hint_override = "[1] Vanille  [2] Schoko  [3] Erdbeer    [Rücktaste] Abbrechen"
		"drink_fill", "ice_fill":
			worker.hint_override = "[E] gedrückt halten – im grünen Bereich loslassen!"
		"burger":
			worker.hint_override = "[1–7] Zutat auflegen  (mit [7] Brötchen oben fertig)    [Rücktaste] Abbrechen"
		_:
			worker.hint_override = ""


func _choice_pressed() -> int:
	for k in range(1, 8):
		if Input.is_action_just_pressed("choice_%d" % k):
			return k
	return 0


func _update_mini(delta: float) -> void:
	if minigame == "":
		return
	if world and world.phone and world.phone.is_open:
		return
	if Input.is_action_just_pressed("phone_back") and minigame != "drink_fill" and minigame != "ice_fill":
		_abort_mini()
		feedback.emit("Abgebrochen.", false)
		return
	var choice := _choice_pressed()
	match minigame:
		"drink_choose", "ice_choose":
			if choice >= 1 and choice <= 3:
				var drink := minigame == "drink_choose"
				mini_variant = (Food.DRINK_IDS if drink else Food.ICE_IDS)[choice - 1]
				minigame = "drink_fill" if drink else "ice_fill"
				mini_fill = 0.0
				_fill_held = false
				_spawn_mini_cup(drink, choice - 1)
				_update_mini_hint()
		"drink_fill", "ice_fill":
			if Input.is_action_pressed("interact"):
				_fill_held = true
				mini_fill += FILL_RATE * delta
				_update_mini_cup()
				if mini_fill >= 1.12:
					_finish_fill()
			elif _fill_held:
				_finish_fill()
		"burger":
			if choice >= 1 and choice <= 7:
				_add_ingredient(Food.INGREDIENTS[choice - 1])


## Zutat auf den Burger legen (auch per Mausklick im HUD).
func add_ingredient_from_ui(index: int) -> void:
	if minigame == "burger" and index >= 0 and index < Food.INGREDIENTS.size():
		_add_ingredient(Food.INGREDIENTS[index])


func _add_ingredient(ing: String) -> void:
	if burger_stack.is_empty() and ing != "bun_bottom":
		feedback.emit("Zuerst das untere Brötchen!", false)
		return
	if ing == "bun_bottom" and not burger_stack.is_empty():
		feedback.emit("Das untere Brötchen liegt schon.", false)
		return
	if ing == "patty":
		if warm_patties <= 0:
			feedback.emit("Keine Pattys im Warmhaltefach – erst grillen!", false)
			return
		warm_patties -= 1
	burger_stack.append(ing)
	_board.mesh = Food.burger_mesh(burger_stack)
	if ing == "bun_top":
		var stack := burger_stack.duplicate()
		var recipe := Food.recipe_for_stack(stack)
		var node := MeshInstance3D.new()
		node.mesh = Food.burger_mesh(stack)
		node.material_override = Food.material()
		node.set_meta("stack", stack)
		burger_stack.clear()
		_board.mesh = null
		_end_mini()
		if recipe != "":
			_give(node, "burger", recipe, 1.0)
			feedback.emit("%s fertig!" % Food.RECIPES[recipe]["name"], true)
		else:
			_give(node, "burger", "custom", 1.0)
			feedback.emit("Diesen Burger gibt es nicht auf der Karte …", false)


func _spawn_mini_cup(drink: bool, idx: int) -> void:
	_clear_mini_cup()
	_mini_cup = Node3D.new()
	add_child(_mini_cup)
	var top := L.FLOOR_Y + L.ISLAND_H + 0.03
	var x := (L.DRINK_X if drink else L.ICE_X) - 0.3 + idx * 0.3
	_mini_cup.position = Vector3(x, top, L.ISLAND_Z0 + 0.62)
	_mini_cup.scale = Vector3.ONE * 1.4
	if drink:
		var cup := MeshInstance3D.new()
		cup.mesh = Food.cup_mesh()
		cup.material_override = Food.material()
		_mini_cup.add_child(cup)
		_mini_liquid = MeshInstance3D.new()
		_mini_liquid.mesh = Food.liquid_mesh()
		var m := StandardMaterial3D.new()
		m.albedo_color = Food.DRINK_COLORS[mini_variant]
		m.roughness = 0.15
		_mini_liquid.material_override = m
		_mini_liquid.position.y = 0.004
		_mini_liquid.scale = Vector3(0.96, 0.001, 0.96)
		_mini_cup.add_child(_mini_liquid)
	else:
		_mini_ice = MeshInstance3D.new()
		_mini_ice.material_override = Food.material()
		_mini_ice.mesh = Food.ice_mesh(mini_variant, 0.0)
		_mini_cup.add_child(_mini_ice)


func _update_mini_cup() -> void:
	if _mini_liquid:
		_mini_liquid.scale.y = clampf(mini_fill, 0.001, 1.04)
	if _mini_ice:
		_mini_ice.mesh = Food.ice_mesh(mini_variant, mini_fill)


func _clear_mini_cup() -> void:
	if _mini_cup:
		_mini_cup.queue_free()
	_mini_cup = null
	_mini_liquid = null
	_mini_ice = null


## Bewertung des Zapfens: grüner Bereich 78–97 %.
static func fill_quality(fill: float) -> float:
	if fill > 1.0:
		return 0.4
	if fill >= 0.78 and fill <= 0.97:
		return 1.0
	if fill >= 0.62:
		return 0.75
	return 0.45


func _finish_fill() -> void:
	var drink := minigame == "drink_fill"
	var q := fill_quality(mini_fill)
	var variant := mini_variant
	_clear_mini_cup()
	_end_mini()
	var node := Food.make_node("drink" if drink else "ice", variant)
	_give(node, "drink" if drink else "ice", variant, q)
	var what := "gezapft" if drink else "gezapft"
	if q >= 1.0:
		feedback.emit("Perfekt %s!" % what, true)
	elif mini_fill > 1.0:
		feedback.emit("Übergelaufen! So eine Sauerei …", false)
	elif q >= 0.75:
		feedback.emit("Etwas zu wenig – geht aber noch.", false)
	else:
		feedback.emit("Viel zu wenig!", false)


# ============================================================================================
# Anzeigen
# ============================================================================================

func _update_labels() -> void:
	var lines: Array[String] = []
	for o: Order in orders:
		var names: Array[String] = []
		for e in o.items:
			names.append(("" if not e["done"] else "+") + Food.item_name(e["kind"], e["variant"]))
		lines.append("#%d Tisch %d:  %s" % [o.id, o.table + 1, ", ".join(names)])
		if o.label:
			o.label.text = "#%d · Tisch %d  (%d/%d)" % [o.id, o.table + 1, o.done_count(), o.items.size()]
			o.label.modulate = Color(0.6, 1.0, 0.6) if o.complete() else Color(1.0, 0.95, 0.75)
	if worker == null:
		_screen.text = "Sonnen-Burger\nKüche geschlossen"
	elif lines.is_empty():
		_screen.text = "Keine offenen Bestellungen"
	else:
		_screen.text = "\n".join(lines.slice(0, 4))
	# Zieltisch markieren, wenn ein Tablett getragen wird
	var o := _carried_order()
	if o:
		var tp := L.TABLES[o.table]
		_table_marker.visible = true
		_table_marker.text = "Tisch %d" % (o.table + 1)
		_table_marker.position = Vector3(tp.x, L.FLOOR_Y + 1.9 + 0.08 * sin(_time * 4.0), tp.y)
	else:
		_table_marker.visible = false


# ============================================================================================
# Für die KI-Figuren (SimBrain) und Hilfen
# ============================================================================================

func contains(world_pos: Vector3) -> bool:
	var lp := to_local(world_pos)
	return absf(lp.x) < L.HX and absf(lp.z) < L.HZ and lp.y > -1.0 and lp.y < 5.0


func front_point() -> Vector3:
	return to_global(Vector3(0.3, 0.0, 10.4))


func _world_yaw(local_dir: Vector3) -> float:
	var d := global_transform.basis * local_dir
	return atan2(-d.x, -d.z)


## Blickrichtung (Welt) beim Arbeiten an der Küchenzeile.
func work_yaw() -> float:
	return _world_yaw(Vector3(0, 0, -1))


func work_spot_ai(p: Player) -> Transform3D:
	var idx := 0
	if world:
		idx = maxi(0, world.sims.find(p))
	var xs: Array[float] = [L.GRILL_X, L.FRYER_X, L.DRINK_X, L.ICE_X, L.BURGER_X, 6.0]
	var x: float = xs[idx % xs.size()]
	return Transform3D(Basis(Vector3.UP, work_yaw()), to_global(Vector3(x, L.FLOOR_Y + 0.02, L.STATION_Z)))


## Weg von draußen (front_point) bis zum Arbeitsplatz in der Küche.
func ai_enter_path(p: Player) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for lp in [Vector3(0.3, 0.0, 10.4), L.OUTSIDE_DOOR, L.INSIDE_DOOR, Vector3(1.1, L.FLOOR_Y, 2.4),
			Vector3(1.1, L.FLOOR_Y, 0.4), Vector3(1.1, L.FLOOR_Y, -1.3)]:
		pts.append(to_global(lp))
	pts.append(work_spot_ai(p).origin)
	return pts


## Weg von einer Stelle im Restaurant nach draußen (front_point).
func ai_exit_path(from_world: Vector3) -> PackedVector3Array:
	var lp := to_local(from_world)
	var pts := PackedVector3Array()
	var local: Array[Vector3] = []
	if lp.z < L.COUNTER_Z1:
		local.append(Vector3(clampf(lp.x, -6.5, 6.0), L.FLOOR_Y, -1.3))
		local.append(Vector3(1.1, L.FLOOR_Y, -1.3))
		local.append(Vector3(1.1, L.FLOOR_Y, 0.4))
		local.append(Vector3(1.1, L.FLOOR_Y, 2.4))
	else:
		local.append(Vector3(L.AISLE_X, L.FLOOR_Y, clampf(lp.z, 1.7, 5.5)))
	local.append(L.INSIDE_DOOR)
	local.append(L.OUTSIDE_DOOR)
	local.append(Vector3(0.3, 0.0, 10.4))
	for v in local:
		pts.append(to_global(v))
	return pts


## Kurzinfo für die Job-App.
func status_text(p: Player) -> String:
	if is_working(p):
		return "Im Dienst · %d Bestellungen · %s verdient" % [shift_orders, SimData.format_money(shift_earned)]
	if worker != null:
		return "%s arbeitet gerade" % worker.display_name()
	return "Nicht im Dienst – einstempeln an der Stempeluhr"
