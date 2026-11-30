class_name RestaurantHud
extends Control
## HUD-Teil für den Job im Sonnen-Burger: Bestellzettel (rechts), Schicht-Verdienst und die
## Minispiel-Anzeigen (Zapf-Balken mit grünem Bereich, Burger-Baukasten mit Zutaten-Knöpfen).

var restaurant: FastFoodRestaurant
var world: Node

var _tickets: VBoxContainer
var _shift_panel: PanelContainer
var _shift_label: Label
var _gauge: Control
var _builder: PanelContainer
var _builder_title: Label
var _builder_stack: Label
var _builder_target: Label
var _ing_buttons: Array[Button] = []
var _dirty := true
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Bestellzettel rechts unter der Uhr
	var right := Control.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right)
	var col := VBoxContainer.new()
	col.position = Vector2(-318, 128)
	col.custom_minimum_size = Vector2(290, 0)
	col.add_theme_constant_override("separation", 8)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(col)
	_shift_panel = PanelContainer.new()
	_shift_panel.add_theme_stylebox_override("panel", UiStyle.panel(16, Color(0.75, 0.2, 0.14, 0.88), 10))
	_shift_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_shift_panel)
	_shift_label = UiStyle.label("", 17, Game.font_bold, Color(1, 1, 1))
	_shift_panel.add_child(_shift_label)
	_tickets = VBoxContainer.new()
	_tickets.add_theme_constant_override("separation", 6)
	_tickets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_tickets)
	# Zapf-Anzeige (Mitte unten)
	var bottom := Control.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bottom)
	_gauge = Control.new()
	_gauge.custom_minimum_size = Vector2(420, 70)
	_gauge.size = Vector2(420, 70)
	_gauge.position = Vector2(-210, -270)
	_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gauge.draw.connect(_draw_gauge)
	bottom.add_child(_gauge)
	# Burger-Baukasten
	_builder = PanelContainer.new()
	_builder.add_theme_stylebox_override("panel", UiStyle.panel(20, UiStyle.BG_SOLID, 16))
	_builder.position = Vector2(-430, -420)
	_builder.custom_minimum_size = Vector2(860, 0)
	bottom.add_child(_builder)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_builder.add_child(vb)
	_builder_title = UiStyle.label("Burger belegen", 24, Game.font_black)
	vb.add_child(_builder_title)
	_builder_target = UiStyle.label("", 18, Game.font_bold, Color(1.0, 0.86, 0.45))
	vb.add_child(_builder_target)
	_builder_stack = UiStyle.label("", 18, Game.font_semibold, UiStyle.TEXT_DIM)
	_builder_stack.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_builder_stack)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	vb.add_child(row)
	for i in range(Food.INGREDIENTS.size()):
		var ing: String = Food.INGREDIENTS[i]
		var b := UiStyle.button("%d  %s" % [i + 1, Food.INGREDIENT_NAMES[ing]], 15, 112)
		b.custom_minimum_size = Vector2(112, 48)
		b.focus_mode = Control.FOCUS_NONE
		var c: Color = Food.INGREDIENT_COLORS[ing]
		var sb := UiStyle.panel(12, c.darkened(0.35), 8, false)
		b.add_theme_stylebox_override("normal", sb)
		b.pressed.connect(func() -> void:
			if restaurant:
				restaurant.add_ingredient_from_ui(i))
		row.add_child(b)
		_ing_buttons.append(b)
	_builder.visible = false
	_gauge.visible = false


func setup(r: FastFoodRestaurant, w: Node) -> void:
	restaurant = r
	world = w
	r.orders_changed.connect(func() -> void: _dirty = true)
	r.shift_changed.connect(func(_on: bool) -> void: _dirty = true)


func _process(delta: float) -> void:
	_t += delta
	if restaurant == null or world == null:
		visible = false
		return
	var me: Player = world.player
	var working := restaurant.is_working(me)
	visible = working
	if not working:
		return
	_shift_label.text = "Schicht: %d serviert · %s" % [restaurant.shift_orders, SimData.format_money(restaurant.shift_earned)]
	if _dirty:
		_dirty = false
		_rebuild_tickets()
	else:
		_update_ticket_timers()
	var m := restaurant.minigame
	_gauge.visible = m == "drink_fill" or m == "ice_fill"
	if _gauge.visible:
		_gauge.queue_redraw()
	_builder.visible = m == "burger"
	if _builder.visible:
		_update_builder()


func _rebuild_tickets() -> void:
	for c in _tickets.get_children():
		c.queue_free()
	for o in restaurant.orders:
		var pc := PanelContainer.new()
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var done: bool = o.complete()
		var bg := Color(0.98, 0.96, 0.88, 0.95) if not done else Color(0.82, 0.96, 0.8, 0.95)
		pc.add_theme_stylebox_override("panel", UiStyle.panel(12, bg, 10))
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 1)
		pc.add_child(vb)
		var head := "Bestellung #%d · Tisch %d" % [o.id, o.table + 1]
		if o.carried:
			head += "  (unterwegs)"
		vb.add_child(UiStyle.label(head, 17, Game.font_black, Color(0.35, 0.12, 0.08)))
		for e in o.items:
			var name := Food.item_name(e["kind"], e["variant"])
			var mark := "[x] " if e["done"] else "[  ] "
			var col := Color(0.2, 0.5, 0.25) if e["done"] and not e["wrong"] else (Color(0.8, 0.35, 0.2) if e["done"] else Color(0.25, 0.25, 0.3))
			vb.add_child(UiStyle.label(mark + name + (" (falsch)" if e["wrong"] else ""), 16, Game.font_bold, col))
		if done and not o.carried:
			vb.add_child(UiStyle.label("Fertig – Tablett an der Ausgabe nehmen!", 14, Game.font_bold, Color(0.2, 0.5, 0.25)))
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 6)
		bar.max_value = 1.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.set_meta("group", o.group)
		vb.add_child(bar)
		_tickets.add_child(pc)
	_update_ticket_timers()


func _update_ticket_timers() -> void:
	for pc in _tickets.get_children():
		var vb := pc.get_child(0)
		var bar := vb.get_child(vb.get_child_count() - 1) as ProgressBar
		if bar and bar.has_meta("group"):
			var gr: RefCounted = bar.get_meta("group")
			var p: float = gr.patience if gr else 1.0
			bar.value = p
			var c := Color(0.95, 0.3, 0.25).lerp(Color(0.4, 0.8, 0.4), smoothstep(0.2, 0.7, p))
			var sb := StyleBoxFlat.new()
			sb.bg_color = c
			sb.set_corner_radius_all(3)
			bar.add_theme_stylebox_override("fill", sb)


func _draw_gauge() -> void:
	var g := _gauge
	var w := g.size.x
	var h := 26.0
	var y := 34.0
	var fill := restaurant.mini_fill
	var drink := restaurant.minigame == "drink_fill"
	var title := ("%s zapfen" % Food.DRINK_NAMES.get(restaurant.mini_variant, "")) if drink else ("%s" % Food.ICE_NAMES.get(restaurant.mini_variant, ""))
	g.draw_string(Game.font_black, Vector2(0, 22), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1))
	var r := Rect2(0, y, w, h)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.1, 0.16, 0.85)
	sb.set_corner_radius_all(8)
	g.draw_style_box(sb, r.grow(4))
	var scale_w := w / 1.12
	# Zonen
	g.draw_rect(Rect2(0.62 * scale_w, y, (0.78 - 0.62) * scale_w, h), Color(1.0, 0.8, 0.3, 0.35))
	g.draw_rect(Rect2(0.78 * scale_w, y, (0.97 - 0.78) * scale_w, h), Color(0.35, 0.9, 0.4, 0.55))
	g.draw_rect(Rect2(1.0 * scale_w, y, (1.12 - 1.0) * scale_w, h), Color(0.95, 0.3, 0.25, 0.45))
	var fc: Color = Food.DRINK_COLORS.get(restaurant.mini_variant, Color(1, 1, 1)) if drink else Food.ICE_COLORS.get(restaurant.mini_variant, Color(1, 1, 1))
	g.draw_rect(Rect2(0, y + 5, clampf(fill, 0.0, 1.12) * scale_w, h - 10), fc.lightened(0.1))
	g.draw_line(Vector2(clampf(fill, 0.0, 1.12) * scale_w, y - 4), Vector2(clampf(fill, 0.0, 1.12) * scale_w, y + h + 4), Color(1, 1, 1), 3.0)
	g.draw_string(Game.font_bold, Vector2(1.0 * scale_w - 10, y + h + 18), "voll", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.8))


func _update_builder() -> void:
	var stack := restaurant.burger_stack
	var names: Array[String] = []
	for ing in stack:
		names.append(Food.INGREDIENT_NAMES[ing])
	_builder_stack.text = "Auf dem Brett: " + (" > ".join(names) if not names.is_empty() else "(leer)") + "      Pattys im Warmhaltefach: %d" % restaurant.warm_patties
	# Gesuchter Burger (älteste Bestellung, die noch einen Burger braucht)
	var target := ""
	for o in restaurant.orders:
		if o.slot < 0:
			continue
		for e in o.items:
			if e["kind"] == "burger" and not e["done"]:
				var rec: Dictionary = Food.RECIPES.get(e["variant"], {})
				if not rec.is_empty():
					var parts: Array[String] = []
					for ing in rec["stack"]:
						parts.append(Food.INGREDIENT_NAMES[ing])
					target = "Bestellung #%d braucht: %s  =  %s" % [o.id, rec["name"], " > ".join(parts)]
				break
		if target != "":
			break
	_builder_target.text = target if target != "" else "Gerade wird kein Burger gebraucht."
