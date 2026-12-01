class_name WorkshopMenu
extends CanvasLayer
## Werkstatt-Menü: öffnet sich, wenn man mit dem Auto in eine Werkstatt fährt und anhält.
## Links die Kategorien (Service, Leistung, Lack, Räder, Anbauteile, Innenraum, Licht & Glas),
## in der Mitte die Teile/Farben mit Preis (Auswahl wird sofort am Auto gezeigt), rechts die Werte
## des Autos (aktuell und mit dem gewählten Teil). Die Kamera fährt passend zum Teil um das Auto.
##
## Steuerung: Pfeiltasten / Maus · Enter = Kaufen · Rücktaste = zurück · Esc = Werkstatt verlassen
## T = Türen, K = Kofferraum, H = Motorhaube · Maus ziehen = Kamera drehen, Mausrad = Zoom

signal closed

const CATS := [
	{"id": "repair", "title": "Reparatur", "group": "Service", "focus": "overview"},
	{"id": "engine", "title": "Motor", "group": "Leistung", "focus": "engine"},
	{"id": "turbo", "title": "Turbo", "group": "Leistung", "focus": "engine"},
	{"id": "transmission", "title": "Getriebe", "group": "Leistung", "focus": "overview"},
	{"id": "brakes", "title": "Bremsen", "group": "Leistung", "focus": "wheel"},
	{"id": "suspension", "title": "Fahrwerk", "group": "Leistung", "focus": "side"},
	{"id": "tires", "title": "Reifen", "group": "Leistung", "focus": "wheel"},
	{"id": "armor", "title": "Karosserie-Verstärkung", "group": "Leistung", "focus": "overview"},
	{"id": "paint", "title": "Lackfarbe", "group": "Lack", "focus": "overview"},
	{"id": "finish", "title": "Lackart", "group": "Lack", "focus": "overview"},
	{"id": "paint2", "title": "Perlmutt-Effektfarbe", "group": "Lack", "focus": "overview"},
	{"id": "rims", "title": "Felgen", "group": "Räder", "focus": "wheel"},
	{"id": "rim_color", "title": "Felgenfarbe", "group": "Räder", "focus": "wheel"},
	{"id": "caliper", "title": "Bremssättel", "group": "Räder", "focus": "wheel"},
	{"id": "hood", "title": "Motorhaube", "group": "Anbauteile", "focus": "front_high"},
	{"id": "front", "title": "Frontschürze", "group": "Anbauteile", "focus": "front"},
	{"id": "rear", "title": "Heckschürze & Auspuff", "group": "Anbauteile", "focus": "rear"},
	{"id": "spoiler", "title": "Spoiler", "group": "Anbauteile", "focus": "rear_high"},
	{"id": "skirts", "title": "Seitenschweller", "group": "Anbauteile", "focus": "side"},
	{"id": "interior_color", "title": "Innenraum-Farbe", "group": "Innenraum", "focus": "interior"},
	{"id": "interior_mat", "title": "Bezug", "group": "Innenraum", "focus": "interior"},
	{"id": "interior_style", "title": "Sitze", "group": "Innenraum", "focus": "interior"},
	{"id": "headlight", "title": "Scheinwerfer", "group": "Licht & Glas", "focus": "front"},
	{"id": "neon", "title": "Unterbodenbeleuchtung", "group": "Licht & Glas", "focus": "low"},
	{"id": "tint", "title": "Scheibentönung", "group": "Licht & Glas", "focus": "side"},
]
const SWATCH_CATS := ["paint", "paint2", "rim_color", "caliper", "interior_color", "neon"]
const GRID_COLS := 7
const ACCENT := Color(1.0, 0.72, 0.2)

var world: GameWorld
var workshop: Workshop
var car: Car
var actual: CarTuning
var preview: CarTuning
var is_open := false

var _cat := 0
var _item := 0
var _focus := "cats"
var _items: Array = []
var _cat_buttons: Array[Button] = []
var _item_buttons: Array[Control] = []
var _root: Control
var _cats_box: VBoxContainer
var _items_box: VBoxContainer
var _cat_title: Label
var _cat_desc: Label
var _items_scroll: ScrollContainer
var _cats_scroll: ScrollContainer
var _grid: GridContainer
var _hsv: VBoxContainer
var _sliders: Array[HSlider] = []
var _stats: StatView
var _money: Label
var _car_title: Label
var _info: Label
var _buy_btn: Button
var _msg: Label
var _msg_t := 0.0
var _fade: ColorRect
var _cam: Camera3D
var _cam_yaw := 0.6
var _cam_pitch := -0.2
var _cam_dist := 6.5
var _cam_target := Vector3.ZERO
var _user_yaw := 0.0
var _user_pitch := 0.0
var _user_zoom := 1.0
var _dragging := false
var _doors := false
var _trunk := false
var _hood := false
var _neon_preview := false
var _ignore_slider := false


func _ready() -> void:
	layer = 20
	visible = false
	_build_ui()


# ============================================================================================
# Öffnen / Schließen
# ============================================================================================

func open(ws: Workshop, c: Car) -> void:
	if is_open or c == null:
		return
	workshop = ws
	car = c
	ws.menu_open = true
	actual = c.tuning
	preview = actual.duplicate_tuning()
	is_open = true
	visible = true
	_cat = 0 if actual.is_damaged() else 8
	_item = 0
	_focus = "items"
	_doors = false
	_trunk = false
	_hood = false
	_user_yaw = 0.0
	_user_pitch = 0.0
	_user_zoom = 1.0
	var p := world.player
	p.busy = true
	if world.phone:
		world.phone.close()
	world.hud.visible = false
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 58.0
		_cam.near = 0.05
		world.add_child(_cam)
	_apply_focus(true)
	_cam.make_current()
	_car_title.text = "%s · %s" % [car.vehicle_title(), "dein Auto" if car == world.vehicles.home_car else "fremdes Auto"]
	_rebuild_cats()
	_select_cat(_cat)
	_fade.color.a = 1.0
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.45)


func close() -> void:
	if not is_open:
		return
	is_open = false
	# Vorschau verwerfen
	if car and is_instance_valid(car):
		car.model.apply_tuning(actual)
		_set_openings(false, false, false)
	_fade.color.a = 1.0
	visible = true
	await get_tree().create_timer(0.05).timeout
	if workshop:
		workshop.release_car(car)
	if world.camera_rig:
		world.camera_rig.camera.make_current()
		if car:
			world.camera_rig.snap_behind(car.global_rotation.y)
	world.hud.visible = true
	world.player.busy = false
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.4)
	tw.tween_callback(func() -> void: visible = false)
	if world.hud:
		world.hud.toast("Gute Fahrt! Die Werkstatt hat dein Auto rausgestellt.", Color(1.0, 0.9, 0.6))
	closed.emit()


func _money_cents() -> int:
	return world.player.data.money if world.player and world.player.data else 0


# ============================================================================================
# Einträge je Kategorie
# ============================================================================================

func _cat_id() -> String:
	return CATS[_cat]["id"]


## Eintrag: {name, price, set: Callable(CarTuning), is: bool, desc, swatch?}
func _make_items(id: String) -> Array:
	var out: Array = []
	var a := actual
	match id:
		"repair":
			var cost := a.repair_cost()
			out.append({"name": "Komplett reparieren", "price": cost, "is": not a.is_damaged(), "repair": true,
				"desc": "Beulen ausbeulen, Kratzer lackieren, abgefallene Teile neu anbauen, Motor instand setzen." if a.is_damaged()
					else "Dein Auto ist in einwandfreiem Zustand.", "set": func(_t: CarTuning) -> void: pass})
		"engine", "turbo", "transmission", "brakes", "suspension", "tires", "armor":
			var levels: Array = CarTuning.PERF[id]["levels"]
			for i in range(levels.size()):
				var lv: Array = levels[i]
				var cur := a.level(id)
				var price := int(lv[1]) if i > cur else 0
				var li := i
				out.append({"name": lv[0], "price": price, "is": i == cur, "desc": lv[2] + ("" if i >= cur else " (Ausbau kostenlos)"),
					"set": func(t: CarTuning) -> void: t.perf[id] = li})
		"paint":
			for c in CarTuning.PALETTE:
				var col: Color = c[1]
				out.append({"name": c[0], "price": CarTuning.PAINT_PRICE, "is": a.paint.is_equal_approx(col), "swatch": col,
					"desc": "Neu lackieren", "set": func(t: CarTuning) -> void: t.paint = col})
		"paint2":
			for c in CarTuning.PALETTE:
				var col: Color = c[1]
				out.append({"name": c[0], "price": CarTuning.PEARL_PRICE, "is": a.paint2.is_equal_approx(col), "swatch": col,
					"desc": "Schimmerfarbe des Perlmuttlacks (sieht man nur bei Lackart Perlmutt)",
					"set": func(t: CarTuning) -> void:
						t.paint2 = col
						if t.finish != "pearl":
							t.finish = "pearl"})
		"finish":
			for f in CarTuning.FINISHES:
				var fid: String = f[0]
				out.append({"name": f[1], "price": int(f[2]), "is": a.finish == fid, "desc": f[3], "set": func(t: CarTuning) -> void: t.finish = fid})
		"rims":
			for i in range(CarTuning.RIMS.size()):
				var r: Array = CarTuning.RIMS[i]
				var ri := i
				out.append({"name": r[0], "price": int(r[1]), "is": a.rims == i, "desc": "Felgendesign", "set": func(t: CarTuning) -> void: t.rims = ri})
		"rim_color":
			for i in range(CarTuning.RIM_COLORS.size()):
				var r: Array = CarTuning.RIM_COLORS[i]
				var ri := i
				out.append({"name": r[0], "price": CarTuning.RIM_COLOR_PRICE, "is": a.rim_color == i, "swatch": r[1],
					"desc": ["Glanzlack", "Chrom", "Matt"][int(r[2])], "set": func(t: CarTuning) -> void: t.rim_color = ri})
		"caliper":
			for i in range(CarTuning.CALIPERS.size()):
				var r: Array = CarTuning.CALIPERS[i]
				var ri := i
				out.append({"name": r[0], "price": 0 if i == 0 else CarTuning.CALIPER_PRICE, "is": a.caliper == i, "swatch": r[1],
					"desc": "Farbe der Bremssättel", "set": func(t: CarTuning) -> void: t.caliper = ri})
		"hood", "front", "rear", "spoiler", "skirts":
			var lists := {"hood": CarTuning.HOODS, "front": CarTuning.FRONTS, "rear": CarTuning.REARS, "spoiler": CarTuning.SPOILERS, "skirts": CarTuning.SKIRTS}
			var list: Array = lists[id]
			var cur := int(a.get(id))
			for i in range(list.size()):
				var e: Array = list[i]
				var ei := i
				out.append({"name": e[0], "price": int(e[1]), "is": cur == i, "desc": "Anbauteil", "set": func(t: CarTuning) -> void: t.set(id, ei)})
		"interior_color":
			for i in range(CarTuning.INTERIOR_COLORS.size()):
				var r: Array = CarTuning.INTERIOR_COLORS[i]
				var ri := i
				out.append({"name": r[0], "price": CarTuning.INTERIOR_COLOR_PRICE, "is": a.interior_color == i, "swatch": r[1],
					"desc": "Farbe von Sitzen und Verkleidung", "set": func(t: CarTuning) -> void: t.interior_color = ri})
		"interior_mat":
			for i in range(CarTuning.INTERIOR_MATS.size()):
				var r: Array = CarTuning.INTERIOR_MATS[i]
				var ri := i
				out.append({"name": r[0], "price": int(r[1]), "is": a.interior_mat == i, "desc": "Material der Sitzbezüge",
					"set": func(t: CarTuning) -> void: t.interior_mat = ri})
		"interior_style":
			for i in range(CarTuning.INTERIOR_STYLES.size()):
				var r: Array = CarTuning.INTERIOR_STYLES[i]
				var ri := i
				out.append({"name": r[0], "price": int(r[1]), "is": a.interior_style == i, "desc": "Form der Sitze",
					"set": func(t: CarTuning) -> void: t.interior_style = ri})
		"headlight":
			for i in range(CarTuning.HEADLIGHTS.size()):
				var r: Array = CarTuning.HEADLIGHTS[i]
				var ri := i
				out.append({"name": r[0], "price": int(r[2]), "is": a.headlight == i, "swatch": r[1], "desc": "Lichtfarbe der Scheinwerfer",
					"set": func(t: CarTuning) -> void: t.headlight = ri})
		"neon":
			out.append({"name": "Aus", "price": 0, "is": a.neon < 0, "swatch": Color(0.15, 0.15, 0.17), "desc": "Keine Unterbodenbeleuchtung",
				"set": func(t: CarTuning) -> void: t.neon = -1})
			for i in range(CarTuning.NEONS.size()):
				var r: Array = CarTuning.NEONS[i]
				var ri := i
				out.append({"name": r[0], "price": CarTuning.NEON_PRICE, "is": a.neon == i, "swatch": r[1], "desc": "Neon unter dem Auto",
					"set": func(t: CarTuning) -> void: t.neon = ri})
		"tint":
			for i in range(CarTuning.TINTS.size()):
				var r: Array = CarTuning.TINTS[i]
				var ri := i
				out.append({"name": r[0], "price": int(r[2]), "is": a.tint == i, "desc": "Tönungsfolie für die Scheiben",
					"set": func(t: CarTuning) -> void: t.tint = ri})
	return out


# ============================================================================================
# Auswahl & Vorschau
# ============================================================================================

func _select_cat(i: int) -> void:
	_cat = clampi(i, 0, CATS.size() - 1)
	for k in range(_cat_buttons.size()):
		_style_row(_cat_buttons[k], k == _cat, false)
	var cat: Dictionary = CATS[_cat]
	_cat_title.text = cat["title"]
	_items = _make_items(cat["id"])
	# Startauswahl: das eingebaute Teil
	_item = 0
	for k in range(_items.size()):
		if _items[k]["is"]:
			_item = k
	_rebuild_items()
	_cats_scroll.ensure_control_visible(_cat_buttons[_cat])
	_apply_focus(false)
	_preview_item()


func _select_item(i: int) -> void:
	if _items.is_empty():
		return
	_item = clampi(i, 0, _items.size() - 1)
	for k in range(_item_buttons.size()):
		_style_row(_item_buttons[k], k == _item, _items[k]["is"])
	if _item < _item_buttons.size():
		_items_scroll.ensure_control_visible(_item_buttons[_item])
	_preview_item()


func _preview_item() -> void:
	preview = actual.duplicate_tuning()
	if not _items.is_empty():
		var it: Dictionary = _items[_item]
		(it["set"] as Callable).call(preview)
		_cat_desc.text = it.get("desc", "")
		var price := int(it["price"])
		if it["is"]:
			_buy_btn.text = "Eingebaut" if not it.has("repair") else "Kein Schaden"
			_buy_btn.disabled = true
		else:
			_buy_btn.text = ("Reparieren  " if it.has("repair") else "Kaufen  ") + SimData.format_money(price)
			_buy_btn.disabled = false
		if price > _money_cents() and not it["is"]:
			_buy_btn.text += "  (zu wenig Geld)"
	if car and is_instance_valid(car):
		car.model.apply_tuning(preview)
	_neon_preview = _cat_id() == "neon"
	_update_stats()


func _update_stats() -> void:
	_stats.current = actual.stats(true)
	_stats.preview = preview.stats(true)
	_stats.queue_redraw()
	_money.text = "Kontostand: " + SimData.format_money(_money_cents())
	var dmg := actual.damage_total()
	_info.text = "Zustand: %s" % ("einwandfrei" if not actual.is_damaged() else "%d %% beschädigt%s" % [int(round(dmg * 100.0)),
			" · Motorschaden" if actual.engine_damage > 0.4 else ""])
	_info.add_theme_color_override("font_color", Color(0.7, 1.0, 0.75) if not actual.is_damaged() else Color(1.0, 0.7, 0.55))


func _buy() -> void:
	if _items.is_empty():
		return
	var it: Dictionary = _items[_item]
	if it["is"]:
		_flash("Ist schon eingebaut.", Color(0.85, 0.9, 1.0))
		return
	var price := int(it["price"])
	var data := world.player.data
	if data.money < price:
		_flash("Zu wenig Geld! Dir fehlen %s." % SimData.format_money(price - data.money), Color(1.0, 0.5, 0.45))
		return
	data.money -= price
	var id := _cat_id()
	if it.has("repair"):
		car.repair()
		actual = car.tuning
		Game.play_sfx("wrench", car.global_position, -2.0)
		_flash("Repariert – wie neu!", Color(0.7, 1.0, 0.75))
	else:
		var t := actual.duplicate_tuning()
		(it["set"] as Callable).call(t)
		actual = t
		car.apply_tuning(actual)
		var paint_cats := ["paint", "paint2", "finish", "rim_color", "caliper"]
		Game.play_sfx("spray" if id in paint_cats else "wrench", car.global_position, -3.0)
		_flash("%s eingebaut%s" % [it["name"], "" if price == 0 else " (−%s)" % SimData.format_money(price)], Color(0.7, 1.0, 0.75))
	if price > 0:
		Game.play_sfx("cash", car.global_position, -6.0)
	# Ein Auto, in das man investiert, wird zum eigenen Auto (Auto-App)
	if car != world.vehicles.home_car:
		world.vehicles.set_home_car(car)
		_car_title.text = "%s · dein Auto" % car.vehicle_title()
		if world.hud:
			world.hud.toast("Dieses Auto ist jetzt dein Auto (Auto-App).", Color(0.7, 0.95, 1.0))
	Game.store_home_car(car)
	var keep := _item
	_items = _make_items(id)
	_rebuild_items()
	_select_item(keep)


func _flash(text: String, col: Color) -> void:
	_msg.text = text
	_msg.add_theme_color_override("font_color", col)
	_msg_t = 3.0
	_msg.visible = true


# ============================================================================================
# Kamera
# ============================================================================================

## [Ziel (Auto-Koordinaten), Gierwinkel (0 = vorne, + = rechte Seite), Neigung, Abstand]
func _focus_params() -> Array:
	var sp: Dictionary = CarModel.SPECS[car.kind]
	var hl: float = sp["half_l"]
	var h: float = sp["pivot"].y
	match String(CATS[_cat]["focus"]):
		"engine":
			return [Vector3(0, h + 0.2, -hl * 0.55), 0.55, -0.55, 3.4]
		"front":
			return [Vector3(0, h * 0.65, -hl * 0.85), 0.4, -0.12, 3.3]
		"front_high":
			return [Vector3(0, h + 0.1, -hl * 0.55), 0.5, -0.5, 3.4]
		"rear":
			return [Vector3(0, h * 0.65, hl * 0.85), PI - 0.45, -0.14, 3.3]
		"rear_high":
			return [Vector3(0, h + 0.15, hl * 0.6), PI - 0.6, -0.4, 3.8]
		"wheel":
			var w: Vector3 = sp["wheels"][0]
			return [Vector3(w.x, float(sp["wheel_r"]) + 0.05, w.z), -1.05, -0.12, 1.9 + float(sp["wheel_r"])]
		"side":
			return [Vector3(0, h * 0.75, 0), -PI * 0.5, -0.1, 4.6]
		"interior":
			var st: Vector3 = sp["seats"][0][0]
			return [Vector3(st.x * 0.4, st.y + 0.2, st.z - 0.15), -2.05, -0.45, 2.7]
		"low":
			return [Vector3(0, 0.35, 0), -0.75, -0.02, 4.4]
	return [Vector3(0, h * 0.8, 0), 0.8, -0.22, 4.6 + hl * 0.25]


func _apply_focus(snap: bool) -> void:
	if car == null:
		return
	var f := _focus_params()
	_user_yaw = 0.0
	_user_pitch = 0.0
	_user_zoom = 1.0
	var focus := String(CATS[_cat]["focus"])
	_set_openings(focus == "interior" or _doors, _trunk, focus == "engine" or _hood)
	if snap:
		_cam_target = f[0]
		_cam_yaw = f[1]
		_cam_pitch = f[2]
		_cam_dist = f[3]
		_update_cam(1.0)


func _set_openings(doors: bool, trunk: bool, hood: bool) -> void:
	if car == null or car.model == null:
		return
	for i in range(car.model.door_angles.size()):
		car.model.door_angles[i] = 1.0 if doors and i < 2 else 0.0
	car.trunk_target = 1.0 if trunk else 0.0
	car.hood_target = 1.0 if hood else 0.0


func _update_cam(t: float) -> void:
	var f := _focus_params()
	_cam_target = _cam_target.lerp(f[0], t)
	_cam_yaw = lerp_angle(_cam_yaw, float(f[1]) + _user_yaw, t)
	_cam_pitch = lerpf(_cam_pitch, clampf(float(f[2]) + _user_pitch, -1.2, 0.15), t)
	_cam_dist = lerpf(_cam_dist, float(f[3]) * _user_zoom, t)
	var dir := Vector3(sin(_cam_yaw) * cos(_cam_pitch), -sin(_cam_pitch), -cos(_cam_yaw) * cos(_cam_pitch))
	var xf := car.global_transform
	var target := xf * _cam_target
	var wdir := (xf.basis * dir).normalized()
	var dist := _cam_dist
	# in der Halle bleiben: Strahl vom Ziel bis zur Wand begrenzen (Richtung bleibt erhalten)
	if workshop:
		var lt := workshop.to_local_point(target)
		var ld := workshop.global_transform.basis.inverse() * wdir
		var lo := Vector3(-4.3, 0.25, -5.3)
		var hi := Vector3(4.3, Workshop.HEIGHT - 0.45, 5.4)
		var tmax := dist
		for a in range(3):
			if absf(ld[a]) > 1e-4:
				var bound: float = hi[a] if ld[a] > 0.0 else lo[a]
				tmax = minf(tmax, (bound - lt[a]) / ld[a])
		dist = maxf(tmax * 0.97, 1.0)
	var pos := target + wdir * dist
	_cam.global_position = pos
	if pos.distance_to(target) > 0.05:
		_cam.look_at(target, Vector3.UP)
	# Auto in den freien Bildbereich zwischen den Panels schieben
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var half_w := dist * tan(deg_to_rad(_cam.fov) * 0.5) * aspect
	_cam.h_offset = -0.236 * half_w
	_cam.v_offset = 0.0


func _process(delta: float) -> void:
	if not is_open or car == null or not is_instance_valid(car):
		return
	_update_cam(1.0 - exp(-5.0 * delta))
	# Auto steht still (Handbremse), Neon in der Vorschau sichtbar
	car.throttle_in = 0.0
	car.brake_in = 0.0
	car.handbrake_in = true
	car.model.set_lights(1.0 if _cat_id() == "headlight" else 0.0, 0.0, 0.0)
	if _msg_t > 0.0:
		_msg_t -= delta
		if _msg_t <= 0.0:
			_msg.visible = false


# ============================================================================================
# Eingaben
# ============================================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		match k:
			KEY_ESCAPE:
				close()
			KEY_UP:
				_move(-1, true)
			KEY_DOWN:
				_move(1, true)
			KEY_LEFT:
				if _focus == "items" and _is_grid():
					_select_item(_item - 1)
				else:
					_focus = "cats"
					_highlight_focus()
			KEY_RIGHT:
				if _focus == "items" and _is_grid():
					_select_item(_item + 1)
				else:
					_focus = "items"
					_highlight_focus()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if _focus == "cats":
					_focus = "items"
					_highlight_focus()
				else:
					_buy()
			KEY_BACKSPACE:
				_focus = "cats"
				_highlight_focus()
			KEY_T:
				_doors = not _doors
				_set_openings(_doors or String(CATS[_cat]["focus"]) == "interior", _trunk, _hood)
			KEY_K:
				_trunk = not _trunk
				_set_openings(_doors, _trunk, _hood)
			KEY_H:
				_hood = not _hood
				_set_openings(_doors, _trunk, _hood or String(CATS[_cat]["focus"]) == "engine")
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	# Tastenwiederholung für die Pfeiltasten (lange drücken)
	if not is_open:
		return
	if event is InputEventKey and event.pressed and event.echo:
		var k := (event as InputEventKey).physical_keycode
		if k == KEY_UP or k == KEY_DOWN:
			_move(-1 if k == KEY_UP else 1, true)
			get_viewport().set_input_as_handled()


func _is_grid() -> bool:
	return _cat_id() in SWATCH_CATS


func _move(d: int, _key: bool) -> void:
	if _focus == "cats":
		_select_cat(posmod(_cat + d, CATS.size()))
	else:
		var step := GRID_COLS if _is_grid() else 1
		_select_item(clampi(_item + d * step, 0, _items.size() - 1))


func _highlight_focus() -> void:
	for k in range(_cat_buttons.size()):
		_style_row(_cat_buttons[k], k == _cat, false)
	_select_item(_item)


func _on_drag_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_user_zoom = clampf(_user_zoom * 0.9, 0.45, 1.6)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_user_zoom = clampf(_user_zoom * 1.1, 0.45, 1.6)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_user_yaw += mm.relative.x * 0.008
		_user_pitch = clampf(_user_pitch - mm.relative.y * 0.006, -0.9, 0.5)


# ============================================================================================
# Oberfläche
# ============================================================================================

func _panel(pos: Vector2, size: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = pos
	p.size = size
	p.add_theme_stylebox_override("panel", UiStyle.panel(22, Color(0.07, 0.08, 0.13, 0.86), 18))
	_root.add_child(p)
	return p


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# Fläche zum Drehen der Kamera (hinter allen Panels)
	var drag := Control.new()
	drag.set_anchors_preset(Control.PRESET_FULL_RECT)
	drag.mouse_filter = Control.MOUSE_FILTER_STOP
	drag.gui_input.connect(_on_drag_input)
	_root.add_child(drag)
	# Kopfzeile
	var head := _panel(Vector2(24, 20), Vector2(802, 76))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	head.add_child(hb)
	var icon := WrenchIcon.new()
	icon.custom_minimum_size = Vector2(56, 56)
	hb.add_child(icon)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", -4)
	hb.add_child(hv)
	hv.add_child(UiStyle.label("WERKSTATT", 30, Game.font_black, ACCENT))
	_car_title = UiStyle.label("", 20, Game.font_semibold, UiStyle.TEXT_DIM)
	hv.add_child(_car_title)
	# Kategorien
	var cp := _panel(Vector2(24, 108), Vector2(330, 820))
	_cats_scroll = ScrollContainer.new()
	_cats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_cats_scroll.custom_minimum_size = Vector2(294, 784)
	cp.add_child(_cats_scroll)
	_cats_box = VBoxContainer.new()
	_cats_box.add_theme_constant_override("separation", 4)
	_cats_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cats_scroll.add_child(_cats_box)
	# Teile
	var ip := _panel(Vector2(366, 108), Vector2(460, 820))
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 8)
	ip.add_child(iv)
	_cat_title = UiStyle.label("", 30, Game.font_black)
	iv.add_child(_cat_title)
	_cat_desc = UiStyle.label("", 18, Game.font_semibold, UiStyle.TEXT_DIM)
	_cat_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cat_desc.custom_minimum_size = Vector2(424, 50)
	iv.add_child(_cat_desc)
	_items_scroll = ScrollContainer.new()
	_items_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_items_scroll.custom_minimum_size = Vector2(424, 580)
	iv.add_child(_items_scroll)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_items_scroll.add_child(inner)
	_items_box = VBoxContainer.new()
	_items_box.add_theme_constant_override("separation", 5)
	_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(_items_box)
	_grid = GridContainer.new()
	_grid.columns = GRID_COLS
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	inner.add_child(_grid)
	_hsv = VBoxContainer.new()
	_hsv.add_theme_constant_override("separation", 4)
	inner.add_child(_hsv)
	_hsv.add_child(UiStyle.label("Eigene Farbe mischen:", 18, Game.font_bold, UiStyle.TEXT_DIM))
	for nm in ["Farbton", "Sättigung", "Helligkeit"]:
		var row := HBoxContainer.new()
		var l := UiStyle.label(nm, 17, Game.font_semibold)
		l.custom_minimum_size = Vector2(120, 0)
		row.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.005
		sl.custom_minimum_size = Vector2(290, 28)
		sl.focus_mode = Control.FOCUS_NONE
		sl.value_changed.connect(_on_hsv_changed)
		row.add_child(sl)
		_hsv.add_child(row)
		_sliders.append(sl)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	iv.add_child(bottom)
	_buy_btn = UiStyle.button("Kaufen", 22, 270.0)
	_buy_btn.focus_mode = Control.FOCUS_NONE
	_buy_btn.pressed.connect(_buy)
	bottom.add_child(_buy_btn)
	var close_btn := UiStyle.button("Verlassen", 20, 140.0)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(close)
	bottom.add_child(close_btn)
	# Werte
	var sp := _panel(Vector2(1556, 108), Vector2(340, 560))
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 10)
	sp.add_child(sv)
	sv.add_child(UiStyle.label("Werte", 28, Game.font_black))
	_stats = StatView.new()
	_stats.custom_minimum_size = Vector2(304, 380)
	sv.add_child(_stats)
	_info = UiStyle.label("", 18, Game.font_bold)
	sv.add_child(_info)
	_money = UiStyle.label("", 22, Game.font_black, Color(0.7, 1.0, 0.75))
	sv.add_child(_money)
	# Hinweise unten
	var keys := _panel(Vector2(838, 984), Vector2(1058, 56))
	var kl := UiStyle.label("Pfeiltasten Auswahl · Enter Kaufen · Rücktaste Kategorien · T Türen · K Kofferraum · H Haube · Maus ziehen Kamera · Esc Verlassen",
			16, Game.font_semibold, UiStyle.TEXT_DIM)
	kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kl.custom_minimum_size = Vector2(1020, 0)
	keys.add_child(kl)
	_msg = UiStyle.label("", 26, Game.font_black, Color(0.7, 1.0, 0.75), 8)
	_msg.position = Vector2(850, 930)
	_msg.visible = false
	_root.add_child(_msg)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fade)


func _rebuild_cats() -> void:
	for c in _cats_box.get_children():
		c.queue_free()
	_cat_buttons.clear()
	var group := ""
	for i in range(CATS.size()):
		var cat: Dictionary = CATS[i]
		if cat["group"] != group:
			group = cat["group"]
			var gl := UiStyle.label(group.to_upper(), 15, Game.font_black, ACCENT)
			_cats_box.add_child(gl)
		var b := Button.new()
		b.text = "   " + String(cat["title"])
		if cat["id"] == "repair" and actual.is_damaged():
			b.text += "  (!)"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", Game.font_bold)
		b.add_theme_font_size_override("font_size", 18)
		b.custom_minimum_size = Vector2(286, 34)
		var ci := i
		b.pressed.connect(func() -> void:
			_focus = "items"
			_select_cat(ci))
		_cats_box.add_child(b)
		_cat_buttons.append(b)


func _rebuild_items() -> void:
	for c in _items_box.get_children():
		c.queue_free()
	for c in _grid.get_children():
		c.queue_free()
	_item_buttons.clear()
	var grid := _is_grid()
	_grid.visible = grid
	_items_box.visible = not grid
	_hsv.visible = _cat_id() == "paint"
	for i in range(_items.size()):
		var it: Dictionary = _items[i]
		var ii := i
		if grid:
			var sw := Button.new()
			sw.custom_minimum_size = Vector2(52, 52)
			sw.focus_mode = Control.FOCUS_NONE
			sw.tooltip_text = "%s – %s" % [it["name"], "eingebaut" if it["is"] else SimData.format_money(int(it["price"]))]
			sw.set_meta("swatch", it.get("swatch", Color.GRAY))
			sw.pressed.connect(func() -> void:
				if _item == ii and _focus == "items":
					_buy()
				else:
					_focus = "items"
					_select_item(ii))
			_grid.add_child(sw)
			_item_buttons.append(sw)
		else:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(416, 48)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.text = "   " + String(it["name"])
			b.add_theme_font_override("font", Game.font_bold)
			b.add_theme_font_size_override("font_size", 19)
			var pl := UiStyle.label("eingebaut" if it["is"] else (SimData.format_money(int(it["price"])) if int(it["price"]) > 0 else "kostenlos"),
					19, Game.font_black, Color(0.6, 1.0, 0.7) if it["is"] else ACCENT)
			pl.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
			pl.position = Vector2(250, 10)
			pl.size = Vector2(150, 28)
			pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			pl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(pl)
			b.pressed.connect(func() -> void:
				if _item == ii and _focus == "items":
					_buy()
				else:
					_focus = "items"
					_select_item(ii))
			_items_box.add_child(b)
			_item_buttons.append(b)
	if _cat_id() == "paint":
		var c := actual.paint
		_ignore_slider = true
		_sliders[0].value = c.h
		_sliders[1].value = c.s
		_sliders[2].value = c.v
		_ignore_slider = false
	_select_item(_item)


func _on_hsv_changed(_v: float) -> void:
	if _ignore_slider or _cat_id() != "paint":
		return
	var col := Color.from_hsv(_sliders[0].value, _sliders[1].value, _sliders[2].value)
	# eigener Eintrag am Ende der Farbliste
	var custom := {"name": "Eigene Farbe", "price": CarTuning.PAINT_PRICE, "is": false, "swatch": col, "desc": "Selbst gemischte Lackfarbe",
		"set": func(t: CarTuning) -> void: t.paint = col}
	if _items.size() > CarTuning.PALETTE.size():
		_items[_items.size() - 1] = custom
		var sw := _item_buttons[_item_buttons.size() - 1]
		sw.set_meta("swatch", col)
		_style_row(sw, true, false)
		_item = _items.size() - 1
		_select_item(_item)
	else:
		_items.append(custom)
		_rebuild_items_keep_sliders()
		_select_item(_items.size() - 1)


func _rebuild_items_keep_sliders() -> void:
	var v := [_sliders[0].value, _sliders[1].value, _sliders[2].value]
	_rebuild_items()
	_ignore_slider = true
	for k in range(3):
		_sliders[k].value = v[k]
	_ignore_slider = false


func _style_row(b: Control, selected: bool, installed: bool) -> void:
	if b.has_meta("swatch"):
		var col: Color = b.get_meta("swatch")
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(12)
		sb.anti_aliasing = true
		sb.border_color = Color(1, 1, 1) if selected else (Color(0.6, 1.0, 0.7) if installed else Color(1, 1, 1, 0.15))
		sb.set_border_width_all(5 if selected else (3 if installed else 1))
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(st, sb)
		return
	var bg := Color(1, 1, 1, 0.06)
	if selected:
		bg = ACCENT if (_focus == "items" and b in _item_buttons) or (_focus == "cats" and b in _cat_buttons) else Color(1, 1, 1, 0.22)
	var sbn := UiStyle.panel(12, bg, 6, false)
	if installed and not selected:
		sbn.border_color = Color(0.6, 1.0, 0.7, 0.8)
		sbn.set_border_width_all(2)
	var hover := UiStyle.panel(12, bg.lerp(Color(1, 1, 1, 0.3), 0.4) if not selected else bg, 6, false)
	for st in ["normal", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, sbn)
	b.add_theme_stylebox_override("hover", hover)
	var fc := Color(0.08, 0.08, 0.1) if selected and bg == ACCENT else Color(1, 1, 1)
	b.add_theme_color_override("font_color", fc)
	b.add_theme_color_override("font_hover_color", fc)
	b.add_theme_color_override("font_pressed_color", fc)


## Werte-Balken: aktuell (weiß) und Vorschau (grün = besser, rot = schlechter)
class StatView:
	extends Control
	var current := {}
	var preview := {}

	func _draw() -> void:
		if current.is_empty():
			return
		var y := 6.0
		var font: Font = Game.font_bold
		for key in CarTuning.STAT_ORDER:
			var name: String = CarTuning.STAT_NAMES[key]
			var a := float(current[key]) / 100.0
			var b := float(preview.get(key, current[key])) / 100.0
			draw_string(font, Vector2(0, y + 18), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1))
			var r := Rect2(0, y + 28, size.x, 16)
			draw_rect(r, Color(1, 1, 1, 0.12))
			var lo := minf(a, b)
			draw_rect(Rect2(r.position, Vector2(r.size.x * lo, r.size.y)), Color(0.92, 0.94, 0.98))
			if b > a + 0.002:
				draw_rect(Rect2(r.position + Vector2(r.size.x * a, 0), Vector2(r.size.x * (b - a), r.size.y)), Color(0.35, 0.95, 0.45))
			elif b < a - 0.002:
				draw_rect(Rect2(r.position + Vector2(r.size.x * b, 0), Vector2(r.size.x * (a - b), r.size.y)), Color(0.95, 0.35, 0.3))
			for k in range(1, 10):
				draw_line(r.position + Vector2(r.size.x * k / 10.0, 0), r.position + Vector2(r.size.x * k / 10.0, r.size.y), Color(0, 0, 0, 0.35), 2.0)
			y += 62.0
		var t1 := "Höchstgeschwindigkeit: %d km/h" % int(round(float(preview.get("top_kmh", current["top_kmh"]))))
		var t2 := "0–100 km/h: %.1f s" % float(preview.get("t100", current["t100"]))
		draw_string(font, Vector2(0, y + 14), t1, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.85, 0.9, 1.0))
		draw_string(font, Vector2(0, y + 40), t2, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.85, 0.9, 1.0))


## Schraubenschlüssel-Symbol (gezeichnet, unabhängig von der Schrift)
class WrenchIcon:
	extends Control

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, size.x * 0.48, Color(1.0, 0.72, 0.2))
		var col := Color(0.1, 0.1, 0.14)
		var a := Vector2(-0.6, 0.6).normalized()
		var p0 := c + a * size.x * 0.26
		var p1 := c - a * size.x * 0.22
		draw_line(p0, p1, col, size.x * 0.13, true)
		draw_circle(p1, size.x * 0.14, col)
		draw_circle(p1 - a * size.x * 0.06, size.x * 0.07, Color(1.0, 0.72, 0.2))
		draw_circle(p0, size.x * 0.08, col)
