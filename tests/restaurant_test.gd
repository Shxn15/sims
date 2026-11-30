extends Node
## Test des Fastfood-Jobs mit simulierten Tastendrücken: Job annehmen, einstempeln, Bestellung
## aufnehmen, alles zubereiten (Grill, Burger, Getränk, Pommes, Eis), Tablett servieren,
## Gäste essen und bringen das Tablett weg, Geld am Tisch abholen, ausstempeln.
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/restaurant_test.tscn

const L = preload("res://scripts/restaurant/fastfood_layout.gd")

var world: GameWorld
var player: Player
var rest: FastFoodRestaurant
var results: Array = []


func _ready() -> void:
	Game.save_path = "user://test_restaurant.json"
	Game.default_household(Game.Gender.MALE)
	world = GameWorld.new()
	world.autosave_enabled = false
	add_child(world)
	player = world.player
	rest = world.restaurant
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _secs(s: float) -> void:
	await _frames(int(s * 60.0))


func _check(test_name: String, ok: bool, info := "") -> void:
	results.append([test_name, ok])
	print(("PASS  " if ok else "FAIL  ") + test_name + ("   (" + info + ")" if info != "" else ""))


func _tap(action: String) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)
	await _frames(2)


## Für Knoten, die auf Eingabe-Ereignisse reagieren (Handy): echtes Ereignis senden.
func _event(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().process_frame


func _go(local: Vector3) -> void:
	player.teleport(rest.to_global(local + Vector3(0, 0.05, 0)), rest.work_yaw())
	await _frames(20)


func _hint() -> String:
	var r := player.best_interaction()
	return r.get("text", "")


func _run() -> void:
	await _frames(20)
	_check("Restaurant existiert in der Stadt", rest != null)
	if rest == null:
		_finish()
		return
	# Ohne Job: Stempeluhr verweigert
	await _go(Vector3(L.CLOCK_POS.x, L.FLOOR_Y, -0.5))
	_check("Ohne Job kein Einstempeln", not _hint().contains("Einstempeln"), _hint())
	# Job über das Handy annehmen
	await _event("phone_up")
	_check("Pfeil hoch öffnet das Handy", world.phone.is_open)
	await _event("phone_select")
	_check("Enter öffnet die Job-App", world.phone.page == "jobs")
	await _event("phone_select")
	_check("Job annehmen", player.data.job == Jobs.FASTFOOD, player.data.job)
	_check("Route zum Arbeitsplatz gesetzt", world.nav.has_waypoint)
	await _event("phone_back")
	await _event("phone_down")
	await _frames(30)
	_check("Handy wird weggelegt", not world.phone.is_open)
	# Einstempeln
	_check("Hinweis Einstempeln", _hint().contains("Einstempeln"), _hint())
	await _tap("interact")
	_check("Eingestempelt (Uniform)", rest.is_working(player) and player.on_shift and player.model.is_in_uniform())
	# Gast kommt
	rest.spawn_group(1)
	var gr: FastFoodRestaurant.CustomerGroup = rest.groups[rest.groups.size() - 1]
	for i in range(1500):
		if gr.state == FastFoodRestaurant.G.ORDERING:
			break
		await get_tree().physics_frame
	_check("Gast stellt sich an der Kasse an", gr.state == FastFoodRestaurant.G.ORDERING)
	await _go(Vector3(L.REGISTER_X, L.FLOOR_Y, L.STAFF_Z))
	_check("Hinweis Bestellung aufnehmen", _hint().contains("Bestellung aufnehmen"), _hint())
	await _tap("interact")
	_check("Bestellung aufgenommen", rest.orders.size() == 1 and gr.order != null)
	if gr.order == null:
		_finish()
		return
	var order: FastFoodRestaurant.Order = gr.order
	var names: Array[String] = []
	for e in order.items:
		names.append(Food.item_name(e["kind"], e["variant"]))
	print("      Bestellung: ", ", ".join(names))
	# Zusätzlich alle Stationen testen: diese Bestellung um Pommes und Eis erweitern
	order.items.append(rest._entry("fries", ""))
	order.items.append(rest._entry("ice", "choco"))
	for e in order.items.duplicate():
		match String(e["kind"]):
			"burger":
				await _make_burger(String(e["variant"]))
			"drink":
				await _make_fill("drink", String(e["variant"]))
			"fries":
				await _make_fries()
			"ice":
				await _make_fill("ice", String(e["variant"]))
		await _put_on_tray()
	_check("Tablett ist komplett", order.complete(), "%d/%d" % [order.done_count(), order.items.size()])
	_check("Alles richtig zubereitet", order.quality() >= 0.99, "Qualität %.2f" % order.quality())
	# Tablett nehmen und servieren
	await _go(Vector3(L.TRAY_SLOTS[0], L.FLOOR_Y, L.STAFF_Z))
	await _tap("interact")
	_check("Tablett aufgenommen", player.carrying != null and player.carrying_kind == "tray")
	for i in range(900):
		if gr.state == FastFoodRestaurant.G.WAITING:
			break
		await get_tree().physics_frame
	_check("Gast sitzt am Tisch und wartet", gr.state == FastFoodRestaurant.G.WAITING)
	var tp := L.TABLES[order.table]
	await _go(Vector3(tp.x + 0.9, L.FLOOR_Y, tp.y))
	_check("Hinweis Servieren", _hint().contains("servieren"), _hint())
	await _tap("interact")
	_check("Serviert, Gast isst", gr.state == FastFoodRestaurant.G.EATING and player.carrying == null)
	for i in range(60 * 35):
		if gr.state == FastFoodRestaurant.G.CLEARING or gr.state == FastFoodRestaurant.G.LEAVING:
			break
		await get_tree().physics_frame
	_check("Gast hat aufgegessen und räumt ab", gr.state == FastFoodRestaurant.G.CLEARING or gr.state == FastFoodRestaurant.G.LEAVING)
	var lead: RestaurantCustomer = gr.members[0] if not gr.members.is_empty() else null
	_check("Gast trägt das Tablett zur Rückgabe", lead != null and lead.tray != null)
	for i in range(60 * 20):
		if gr.state == FastFoodRestaurant.G.LEAVING or gr.state == FastFoodRestaurant.G.GONE:
			break
		await get_tree().physics_frame
	_check("Tablett zurückgegeben, Gast geht", gr.state == FastFoodRestaurant.G.LEAVING or gr.state == FastFoodRestaurant.G.GONE)
	var money_before := player.data.money
	var on_table := rest.table_money[order.table]
	_check("Geld liegt auf dem Tisch", on_table > 0, SimData.format_money(on_table))
	await _go(Vector3(tp.x + 0.9, L.FLOOR_Y, tp.y))
	_check("Hinweis Geld nehmen", _hint().contains("Geld nehmen"), _hint())
	await _tap("interact")
	_check("Geld landet auf dem Konto", player.data.money == money_before + on_table, "%s -> %s" % [SimData.format_money(money_before), player.data.money_text()])
	# Falscher Burger wird erkannt
	_check("Rezept-Erkennung", Food.recipe_for_stack(["bun_bottom", "patty", "cheese", "bun_top"]) == "cheeseburger" and Food.recipe_for_stack(["bun_bottom", "bun_top"]) == "")
	_check("Zapfen: grüner Bereich", FastFoodRestaurant.fill_quality(0.85) == 1.0 and FastFoodRestaurant.fill_quality(1.05) < 0.5)
	# Ausstempeln
	await _go(Vector3(L.CLOCK_POS.x, L.FLOOR_Y, -0.5))
	await _tap("interact")
	_check("Ausgestempelt", not rest.is_working(player) and not player.on_shift and player.data.shifts == 1)
	_finish()


func _make_burger(recipe: String) -> void:
	var stack: Array = Food.RECIPES[recipe]["stack"]
	var patties := stack.count("patty")
	# Pattys grillen
	await _go(Vector3(L.GRILL_X, L.FLOOR_Y, L.STATION_Z))
	while rest.warm_patties < patties:
		for k in range(patties):
			await _tap("interact")
		await _secs(FastFoodRestaurant.GRILL_READY + 0.4)
		await _tap("interact")
	# belegen
	await _go(Vector3(L.BURGER_X, L.FLOOR_Y, L.STATION_Z))
	await _tap("interact")
	for ing in stack:
		await _tap("choice_%d" % (Food.INGREDIENTS.find(ing) + 1))
	_check("Burger gebaut: " + Food.RECIPES[recipe]["name"], player.carrying != null and player.carrying.get_meta("variant") == recipe)


func _make_fill(kind: String, variant: String) -> void:
	var drink := kind == "drink"
	await _go(Vector3(L.DRINK_X if drink else L.ICE_X, L.FLOOR_Y, L.STATION_Z))
	await _tap("interact")
	var ids: Array[String] = Food.DRINK_IDS if drink else Food.ICE_IDS
	await _tap("choice_%d" % (ids.find(variant) + 1))
	# E halten bis ~88 %
	Input.action_press("interact")
	var frames := int(0.88 / FastFoodRestaurant.FILL_RATE * 60.0)
	await _frames(frames)
	Input.action_release("interact")
	await _frames(3)
	var q: float = player.carrying.get_meta("quality", 0.0) if player.carrying else 0.0
	var ok_kind: bool = player.carrying != null and player.carrying.get_meta("kind") == kind and player.carrying.get_meta("variant") == variant
	_check(("Getränk gezapft: " if drink else "Eis gezapft: ") + variant, ok_kind and q >= 1.0, "Qualität %.2f" % q)


func _make_fries() -> void:
	await _go(Vector3(L.FRYER_X, L.FLOOR_Y, L.STATION_Z))
	await _tap("interact")
	await _secs(FastFoodRestaurant.FRY_READY + 0.5)
	await _tap("interact")
	_check("Pommes frittiert", player.carrying != null and player.carrying.get_meta("kind") == "fries")


func _put_on_tray() -> void:
	await _go(Vector3(L.TRAY_SLOTS[0], L.FLOOR_Y, L.STAFF_Z))
	await _tap("interact")


func _finish() -> void:
	var failed := 0
	for r in results:
		if not r[1]:
			failed += 1
	print("\n==== Restaurant: %d/%d Tests bestanden ====" % [results.size() - failed, results.size()])
	Game.delete_save()
	get_tree().quit(1 if failed > 0 else 0)
