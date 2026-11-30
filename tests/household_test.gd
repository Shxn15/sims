extends Node
## Test des Haushalts: KI-Figuren laufen selbstständig durch die Stadt, gehen zur Arbeit
## (verdienen dabei Geld), Wechsel auf eine arbeitende Figur stempelt sie direkt ein.
## Aufruf: godot --headless --path . --fixed-fps 60 res://tests/household_test.tscn

var world: GameWorld
var results: Array = []


func _ready() -> void:
	Game.save_path = "user://test_household.json"
	var a := SimData.create("Mia", Appearance.default_for(1))
	var b := SimData.create("Tom", Appearance.default_for(0))
	var c := SimData.create("Ole", Appearance.random(RandomNumberGenerator.new(), 0))
	var list: Array[SimData] = [a, b, c]
	Game.new_household(list)
	world = GameWorld.new()
	world.autosave_enabled = false
	world.start_hour = 10.0
	add_child(world)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame


func _check(test_name: String, ok: bool, info := "") -> void:
	results.append([test_name, ok])
	print(("PASS  " if ok else "FAIL  ") + test_name + ("   (" + info + ")" if info != "" else ""))


func _run() -> void:
	await _frames(20)
	var tom: Player = world.sims[1]
	var ole: Player = world.sims[2]
	_check("Drei Figuren, eine gesteuert", world.sims.size() == 3 and world.player == world.sims[0] and not tom.controlled and not ole.controlled)
	var start := ole.global_position
	await _frames(60 * 20)
	var moved := ole.global_position.distance_to(start)
	_check("KI-Figur läuft selbstständig los", moved > 2.0, "%.1f m · %s" % [moved, ole.brain.activity])
	# Tom bekommt den Job und steht vor dem Restaurant
	tom.data.job = Jobs.FASTFOOD
	tom.global_position = world.restaurant.front_point()
	tom.brain.task = SimBrain.Task.IDLE
	tom.brain._wait = 0.0
	var money0 := tom.data.money
	var working := false
	for i in range(60 * 40):
		if tom.brain.task == SimBrain.Task.WORK:
			working = true
			break
		await get_tree().physics_frame
	_check("KI-Figur mit Job geht zur Arbeit", working, tom.brain.activity)
	_check("Arbeitet in Uniform im Restaurant", world.restaurant.contains(tom.global_position) and tom.on_shift)
	await _frames(60 * 30)
	_check("Verdient beim Arbeiten Geld", tom.data.money > money0, "%s -> %s" % [SimData.format_money(money0), tom.data.money_text()])
	_check("Geld der anderen bleibt unverändert", world.sims[0].data.money == Game.START_MONEY)
	# Wechsel auf Tom: direkt eingestempelt
	world.switch_to(1)
	await _frames(10)
	_check("Wechsel auf arbeitende Figur: eingestempelt", world.player == tom and world.restaurant.is_working(tom))
	# Zurück zu Mia: Toms Schicht endet sauber
	world.switch_to(0)
	await _frames(10)
	_check("Wechsel weg: Schicht beendet", not world.restaurant.is_working(tom) and not tom.controlled)
	# Abends gehen die KI-Figuren nach Hause
	world.cycle.time_of_day = 22.5
	world.cycle.skip_hours(0.0)
	ole.brain.task = SimBrain.Task.IDLE
	ole.brain._wait = 0.0
	await _frames(10)
	_check("Nachts geht die KI nach Hause", ole.brain._goal == "home" or ole.brain.task == SimBrain.Task.HOME, ole.brain.activity)
	var failed := 0
	for r in results:
		if not r[1]:
			failed += 1
	print("\n==== Haushalt: %d/%d Tests bestanden ====" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)
