class_name GameWorld
extends Node3D
## Die eigentliche Spielszene: Stadt, Tag/Nacht-Zyklus, alle Figuren des Haushalts (eine davon
## gesteuert, die anderen per KI), Kamera, HUD, Smartphone, Fastfood-Job, Pausemenü, Speichern.

signal back_to_menu
signal edit_household

const AUTOSAVE_INTERVAL := 120.0

var start_hour := 9.0
var start_day := 1
## Optional vorab (z. B. im Hintergrund) erzeugte Stadtdaten
var city_plan: CityPlan
var city_geometry: CityGeometry
var city: CityBuilder
var ocean: Ocean
var cycle: DayNightCycle
var sims: Array[Player] = []
var neighbors: Array[Player] = []   ## Familie Sommer (Kontakte-App, nicht steuerbar)
var player: Player                  ## die gerade gesteuerte Figur
var meeting: Meeting
var beach: BeachLife
var camera_rig: CameraRig
var vehicles: VehicleManager
var npcs: NpcManager
var nav: Navigation
var world_map: WorldMap
var _map_renderer: MapRenderer
var hud: HUD
var pause_menu: PauseMenu
var phone: Phone
var restaurant: FastFoodRestaurant
var restaurant_hud: RestaurantHud
var workshop_menu: WorkshopMenu
var autosave_enabled := true
var _time_lapse := false
var _autosave_timer := AUTOSAVE_INTERVAL


func _ready() -> void:
	if Game.household.is_empty():
		Game.default_household(Game.selected_gender)
	city = CityBuilder.new()
	city.name = "Stadt"
	city.plan = city_plan
	city.geo = city_geometry
	add_child(city)
	ocean = Ocean.new()
	ocean.name = "Meer"
	add_child(ocean)

	cycle = DayNightCycle.new()
	cycle.name = "DayNightCycle"
	cycle.start_hour = start_hour
	add_child(cycle)
	cycle.day = start_day
	city.register_lamps(cycle)

	_spawn_sims()
	_spawn_neighbors()
	player = sims[clampi(Game.active_sim, 0, sims.size() - 1)]
	city.player = player
	if city.breakables:
		city.breakables.player = player

	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	for s in sims:
		s.camera_rig = camera_rig
	for nb in neighbors:
		nb.camera_rig = camera_rig
	camera_rig.set_target(player)
	cycle.character_fill = camera_rig.fill_light

	vehicles = VehicleManager.new()
	vehicles.name = "Autos"
	vehicles.player = player
	vehicles.camera_rig = camera_rig
	add_child(vehicles)
	vehicles.spawn_from_plan(city.plan)

	npcs = NpcManager.new()
	npcs.name = "Fussgaenger"
	npcs.player = player
	npcs.camera_rig = camera_rig
	add_child(npcs)
	npcs.setup(city.plan.net, 64, city.plan.extra_ped_paths)

	meeting = Meeting.new()
	meeting.name = "Treffen"
	meeting.world = self
	add_child(meeting)

	beach = BeachLife.new()
	beach.name = "Badegaeste"
	beach.camera_rig = camera_rig
	add_child(beach)
	beach.setup(city.plan)

	restaurant = city.restaurant
	if restaurant:
		restaurant.world = self

	hud = HUD.new()
	add_child(hud)
	hud.world = self
	hud.setup(player, cycle)
	vehicles.home_car_delivered.connect(func(text: String) -> void: hud.toast(text, Color(0.7, 0.95, 1.0)))
	meeting.changed.connect(func() -> void: hud._household_timer = 0.0)
	if restaurant:
		restaurant_hud = RestaurantHud.new()
		hud.root.add_child(restaurant_hud)
		restaurant_hud.setup(restaurant, self)
		restaurant.feedback.connect(func(text: String, good: bool) -> void:
			hud.toast(text, Color(0.75, 1.0, 0.78) if good else Color(1.0, 0.85, 0.7)))

	pause_menu = PauseMenu.new()
	pause_menu.camera_rig = camera_rig
	pause_menu.world = self
	add_child(pause_menu)
	pause_menu.quit_to_menu.connect(func() -> void: back_to_menu.emit())
	pause_menu.edit_household.connect(func() -> void: edit_household.emit())

	# Navigation, Karte und Minimap
	nav = Navigation.new()
	nav.name = "Navigation"
	nav.net = city.plan.net
	nav.plan = city.plan
	nav.player = player
	add_child(nav)
	nav.arrived.connect(func() -> void: hud.toast("Ziel erreicht!", Color(0.7, 1.0, 0.75)))
	var home_pos: Vector3 = city.plan.home.get("pos", Vector3.ZERO)
	hud.minimap.nav = nav
	hud.minimap.camera_rig = camera_rig
	hud.minimap.home_pos = home_pos
	hud.minimap.world = self
	world_map = WorldMap.new()
	world_map.nav = nav
	world_map.player = player
	world_map.camera_rig = camera_rig
	world_map.home_pos = home_pos
	world_map.world = self
	add_child(world_map)
	_map_renderer = MapRenderer.new()
	_map_renderer.name = "KartenRenderer"
	add_child(_map_renderer)
	_map_renderer.map_ready.connect(_on_map_ready)
	_map_renderer.setup(city.plan)

	# Smartphone (nach dem Pausemenü einhängen, damit es Esc zuerst bekommt)
	phone = Phone.new()
	phone.name = "Handy"
	phone.world = self
	add_child(phone)

	# Werkstätten: Menü öffnet sich, wenn man mit dem Auto hineinfährt
	workshop_menu = WorkshopMenu.new()
	workshop_menu.name = "WerkstattMenue"
	workshop_menu.world = self
	add_child(workshop_menu)
	for ws in city.workshops:
		ws.player = player
		ws.car_ready.connect(func(w: Workshop, c: Car) -> void: workshop_menu.open(w, c))
	for c in vehicles.cars:
		c.damaged.connect(_on_car_damaged.bind(c))
	_welcome.call_deferred()


func _welcome() -> void:
	await get_tree().create_timer(1.2).timeout
	if not is_inside_tree() or player == null or player.data == null:
		return
	if player.data.job == "":
		hud.toast("Willkommen in Sonnental, %s! Öffne dein Handy (Pfeiltaste hoch) und such dir einen Job." % player.data.sim_name,
				Color(1.0, 0.92, 0.6))
	else:
		hud.toast("Willkommen zurück, %s!" % player.data.sim_name, Color(1.0, 0.92, 0.6))


## Alle Figuren des Haushalts erzeugen (gespeicherte Position oder vor dem Haus).
func _spawn_sims() -> void:
	var home_pos := city.spawn_position
	var home_yaw := city.spawn_yaw
	var right := Vector3(cos(home_yaw), 0.0, -sin(home_yaw))
	var n := Game.household.size()
	for i in range(n):
		var d: SimData = Game.household[i]
		var p := Player.new()
		p.name = "Figur_%d" % d.id
		p.data = d
		p.appearance = d.appearance
		p.controlled = i == Game.active_sim
		var offset := right * (float(i) - float(n - 1) * 0.5) * 1.15
		var pos := d.pos if d.has_pos else home_pos + offset
		var yaw := d.yaw if d.has_pos else home_yaw
		p.spawn_position = home_pos + offset
		p.spawn_yaw = home_yaw
		p.position = pos
		p.facing_yaw = yaw
		var brain := SimBrain.new()
		brain.name = "KI"
		brain.player = p
		brain.world = self
		p.brain = brain
		add_child(p)
		p.add_child(brain)
		sims.append(p)


## Nachbarsfamilie (Familie Sommer) vor ihrem Haus im Strandviertel erzeugen.
func _spawn_neighbors() -> void:
	if Game.neighbors.is_empty():
		Game.neighbors = Game.default_neighbors()
	var base := city.plan.neighbor_spawn
	var yaw := city.plan.neighbor_spawn_yaw
	if base == Vector3.ZERO:
		return
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var n := Game.neighbors.size()
	for i in range(n):
		var d: SimData = Game.neighbors[i]
		var p := Player.new()
		p.name = "Nachbar_%d" % d.id
		p.data = d
		p.appearance = d.appearance
		p.controlled = false
		var offset := right * (float(i) - float(n - 1) * 0.5) * 1.15
		p.spawn_position = base + offset
		p.spawn_yaw = yaw
		p.position = d.pos if d.has_pos else base + offset
		p.facing_yaw = d.yaw if d.has_pos else yaw
		var brain := SimBrain.new()
		brain.name = "KI"
		brain.player = p
		brain.world = self
		brain.neighbor = true
		p.brain = brain
		add_child(p)
		p.add_child(brain)
		p.camera_rig = camera_rig if camera_rig else null
		neighbors.append(p)


## Alle Personen, die in der Kontakte-App stehen (ohne die gesteuerte Figur).
func contacts() -> Array[Player]:
	var out: Array[Player] = []
	for s in sims:
		if s != player:
			out.append(s)
	out.append_array(neighbors)
	return out


func _on_map_ready(tex: Texture2D) -> void:
	hud.minimap.map_texture = tex
	world_map.map_texture = tex
	_map_renderer.queue_free()
	_map_renderer = null


func _process(delta: float) -> void:
	if not autosave_enabled or get_tree().paused:
		return
	_autosave_timer -= delta
	if _autosave_timer <= 0.0:
		_autosave_timer = AUTOSAVE_INTERVAL
		if Game.save_game(self):
			hud.show_save_icon()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("time_skip"):
		if Input.is_key_pressed(KEY_SHIFT):
			_time_lapse = not _time_lapse
			cycle.time_scale = 30.0 if _time_lapse else 1.0
			hud.toast("Zeitraffer %s" % ("an" if _time_lapse else "aus"))
		else:
			cycle.skip_hours(1.0)
			hud.toast("Zeit vorgespult: %s Uhr" % cycle.get_time_string())
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("respawn"):
		player.respawn()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("switch_character"):
		switch_next()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_save"):
		if Game.save_game(self):
			hud.toast("Spiel gespeichert", Color(0.75, 1.0, 0.78))
			hud.show_save_icon()
		get_viewport().set_input_as_handled()


## Nächste Figur steuern (Tab).
func switch_next() -> void:
	if sims.size() <= 1:
		hud.toast("Nur eine Figur im Haushalt – weitere im Menü (Esc) unter \"Haushalt bearbeiten\" erstellen.")
		return
	switch_to((sims.find(player) + 1) % sims.size())


func switch_to(index: int) -> void:
	if index < 0 or index >= sims.size() or sims[index] == player:
		return
	var old := player
	if restaurant:
		restaurant.on_active_sim_changing(old)
	if phone:
		phone.close()
	old.busy = false
	old.hint_override = ""
	old.set_controlled(false)
	Game.active_sim = index
	player = sims[index]
	player.set_controlled(true)
	_retarget(player)
	if meeting:
		meeting.set_leader(player)
	hud.toast("Du spielst jetzt: %s" % player.display_name(), Color(1.0, 0.92, 0.6))


func _on_car_damaged(zone: String, amount: float, car: Car) -> void:
	if car != _driven_car() or hud == null:
		return
	if amount > 0.25:
		var names := {"front": "vorne", "rear": "hinten", "left": "links", "right": "rechts"}
		hud.toast("Unfall! Dein Auto ist %s stark beschädigt – ab in die Werkstatt." % names.get(zone, ""), Color(1.0, 0.7, 0.55))


func _driven_car() -> Car:
	return player.vehicle as Car if player and player.is_driving() else null


func _retarget(p: Player) -> void:
	camera_rig.set_target(p)
	if city:
		for ws in city.workshops:
			ws.player = p
	vehicles.player = p
	npcs.player = p
	nav.player = p
	city.player = p
	if city.breakables:
		city.breakables.player = p
	world_map.player = p
	hud.set_player(p)


## Positionen, Uhrzeit und Tag in die Spielstand-Daten übernehmen.
func sync_to_data() -> void:
	if vehicles and vehicles.home_car and is_instance_valid(vehicles.home_car):
		Game.store_home_car(vehicles.home_car)
	for s in sims + neighbors:
		if s.data == null:
			continue
		var pos := s.global_position
		if s.state == Player.State.VEHICLE and s.vehicle:
			pos = s.vehicle.stand_point()
		s.data.pos = pos
		s.data.yaw = s.facing_yaw
		s.data.has_pos = true
	Game.active_sim = maxi(0, sims.find(player))
	if cycle:
		Game.world_time = cycle.time_of_day
		Game.world_day = cycle.day


## Aktivität einer Figur für Anzeigen (HUD, Karte).
func activity_of(p: Player) -> String:
	if p == player:
		if restaurant and restaurant.is_working(p):
			return "Arbeitet beim Sonnen-Burger"
		if p.is_driving():
			return "Fährt %s" % p.vehicle.vehicle_title()
		if p.is_swimming():
			return "Schwimmt"
		return "Wird von dir gesteuert"
	if p.brain:
		return p.brain.activity
	return ""


## Entfernung zur gesteuerten Figur als Text ("25 m", "1,2 km").
func distance_text(p: Player) -> String:
	if player == null:
		return ""
	var d := player.global_position.distance_to(p.global_position)
	return "bei dir" if d < 12.0 else Navigation.format_distance(d) + " entfernt"
