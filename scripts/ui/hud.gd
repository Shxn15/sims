class_name HUD
extends CanvasLayer
## Spieler-HUD: Name, Kontostand, Leben & Ausdauer (oben links), Haushalt (Figurenliste),
## Uhrzeit (oben rechts), Kontext-Hinweise, Hilfe-Overlay (F1), Meldungen, Speicher-Symbol,
## Schadens-Vignette und Ohnmacht-Bildschirm.

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float intensity = 0.0;
uniform vec4 tint : source_color = vec4(0.85, 0.08, 0.06, 1.0);
void fragment() {
	float d = length((UV - 0.5) * vec2(1.6, 1.0));
	COLOR = vec4(tint.rgb, smoothstep(0.35, 1.05, d) * intensity);
}
"""

var player: Player
var cycle: DayNightCycle
var world: Node

var root: Control
var health_bar: StatBar
var stamina_bar: StatBar
var clock_label: Label
var day_label: Label
var clock_icon: ClockIcon
var hint_box: PanelContainer
var hint_row: HBoxContainer
var help_panel: PanelContainer
var fps_label: Label
var toast_box: VBoxContainer
var vignette: ColorRect
var faint: ColorRect
var faint_label: Label
var speedometer: Speedometer
var minimap: Minimap
var name_label: Label
var money_label: Label
var job_label: Label
var household_box: VBoxContainer
var save_label: Label
var _household_timer := 0.0
var _money_shown := -1

var _help_timer := 14.0
var _vignette_amount := 0.0


func _ready() -> void:
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_vignette()
	_build_status()
	_build_clock()
	_build_hint()
	_build_help()
	_build_misc()


func setup(p: Player, c: DayNightCycle) -> void:
	cycle = c
	set_player(p)


## Gesteuerte Figur wechseln (Signale umhängen).
func set_player(p: Player) -> void:
	if player and is_instance_valid(player):
		if player.damaged.is_connected(_on_damaged):
			player.damaged.disconnect(_on_damaged)
			player.died.disconnect(_on_died)
			player.respawned.disconnect(_on_respawned)
			player.hint_changed.disconnect(_on_hint)
	player = p
	minimap.player = p
	player.damaged.connect(_on_damaged)
	player.died.connect(_on_died)
	player.respawned.connect(_on_respawned)
	player.hint_changed.connect(_on_hint)
	_on_hint(player.hint)
	_money_shown = -1
	_household_timer = 0.0


# --------------------------------------------------------------------------------------------

func _build_vignette() -> void:
	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	mat.shader = sh
	vignette.material = mat
	root.add_child(vignette)


func _build_status() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel(22, UiStyle.BG, 16))
	panel.position = Vector2(28, 26)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	vb.add_child(top)
	name_label = UiStyle.label("", 24, Game.font_black)
	top.add_child(name_label)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sp)
	money_label = UiStyle.label("", 24, Game.font_black, Color(0.6, 1.0, 0.65))
	top.add_child(money_label)
	job_label = UiStyle.label("", 15, Game.font_semibold, UiStyle.TEXT_DIM)
	vb.add_child(job_label)
	health_bar = StatBar.new()
	health_bar.icon = StatBar.Icon.HEART
	health_bar.color_full = Color(0.4, 0.86, 0.45)
	health_bar.color_low = Color(0.96, 0.33, 0.3)
	vb.add_child(health_bar)
	stamina_bar = StatBar.new()
	stamina_bar.icon = StatBar.Icon.BOLT
	stamina_bar.color_full = Color(1.0, 0.8, 0.28)
	stamina_bar.color_low = Color(1.0, 0.55, 0.25)
	stamina_bar.custom_minimum_size = Vector2(330, 32)
	vb.add_child(stamina_bar)
	# Haushalt: alle Figuren mit Geld und Tätigkeit (nur bei mehreren Figuren)
	household_box = VBoxContainer.new()
	household_box.add_theme_constant_override("separation", 2)
	household_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(household_box)


func _build_clock() -> void:
	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(anchor)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel(22, UiStyle.BG, 14))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.add_child(panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	panel.add_child(hb)
	clock_icon = ClockIcon.new()
	hb.add_child(clock_icon)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -6)
	hb.add_child(vb)
	clock_label = UiStyle.label("09:00", 40, Game.font_black, UiStyle.TEXT)
	vb.add_child(clock_label)
	day_label = UiStyle.label("Tag 1 · Vormittag", 17, Game.font_semibold, UiStyle.TEXT_DIM)
	vb.add_child(day_label)
	panel.custom_minimum_size = Vector2(230, 0)
	panel.position = Vector2(-258, 26)


func _build_hint() -> void:
	var anchor := Control.new()
	anchor.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(anchor)
	hint_box = PanelContainer.new()
	hint_box.add_theme_stylebox_override("panel", UiStyle.panel(20, UiStyle.BG, 12))
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.visible = false
	anchor.add_child(hint_box)
	hint_row = HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 8)
	hint_box.add_child(hint_row)


func _build_help() -> void:
	help_panel = PanelContainer.new()
	help_panel.add_theme_stylebox_override("panel", UiStyle.panel(22, UiStyle.BG, 18))
	help_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	help_panel.position = Vector2(28, 300)
	root.add_child(help_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	help_panel.add_child(vb)
	vb.add_child(UiStyle.label("Steuerung", 22, Game.font_black))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)
	var rows := [
		["W A S D", "Laufen / Fahren"],
		["Shift", "Sprinten (kostet Ausdauer)"],
		["Leertaste", "Springen / Klettern / Handbremse"],
		["C", "Ducken an/aus"],
		["F", "Ein-/Aussteigen: Auto, Yacht, Jetski"],
		["E", "Tür / Interaktion / Kofferraum (am Heck)"],
		["Werkstatt", "Mit dem Auto hineinfahren und anhalten"],
		["Pfeil hoch", "Smartphone (Jobs, Kontakte, Auto)"],
		["Tab", "Figur wechseln"],
		["F5", "Spiel speichern"],
		["H · L", "Hupe · Autolicht"],
		["M", "Karte (Klick = Wegpunkt)"],
		["Maus ziehen", "Kamera drehen"],
		["Mausrad", "Zoom"],
		["T", "Zeit +1 Stunde"],
		["R", "Zurück nach Hause"],
		["F11 · Esc", "Vollbild · Menü"],
	]
	for r in rows:
		var key := UiStyle.label(r[0], 17, Game.font_black, Color(1.0, 0.86, 0.45))
		grid.add_child(key)
		grid.add_child(UiStyle.label(r[1], 17, Game.font_semibold, UiStyle.TEXT))
	vb.add_child(UiStyle.label("F1 blendet diese Hilfe ein/aus", 14, Game.font_semibold, UiStyle.TEXT_DIM))


func _build_misc() -> void:
	var corner := UiStyle.label("F1 Hilfe  ·  M Karte  ·  Esc Menü", 16, Game.font_semibold, Color(1, 1, 1, 0.7), 4)
	corner.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	corner.position = Vector2(-330, -40)
	root.add_child(corner)

	var mm_anchor := Control.new()
	mm_anchor.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	mm_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(mm_anchor)
	minimap = Minimap.new()
	minimap.position = Vector2(28, -280)
	minimap.size = Vector2(380, 250)
	mm_anchor.add_child(minimap)

	var sp_anchor := Control.new()
	sp_anchor.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	sp_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sp_anchor)
	speedometer = Speedometer.new()
	speedometer.position = Vector2(-290, -320)
	speedometer.size = Vector2(250, 250)
	speedometer.visible = false
	sp_anchor.add_child(speedometer)

	fps_label = UiStyle.label("", 16, Game.font_bold, Color(1, 1, 1, 0.85), 4)
	fps_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	fps_label.position = Vector2(-40, 12)
	root.add_child(fps_label)

	var toast_anchor := Control.new()
	toast_anchor.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_anchor)
	toast_box = VBoxContainer.new()
	toast_box.add_theme_constant_override("separation", 8)
	toast_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	toast_box.position = Vector2(-330, 40)
	toast_box.custom_minimum_size = Vector2(660, 0)
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_anchor.add_child(toast_box)

	faint = ColorRect.new()
	faint.set_anchors_preset(Control.PRESET_FULL_RECT)
	faint.color = Color(0.02, 0.02, 0.05, 0.0)
	faint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(faint)
	faint_label = UiStyle.label("Du bist ohnmächtig geworden …", 44, Game.font_black, UiStyle.TEXT, 8)
	faint_label.set_anchors_preset(Control.PRESET_CENTER)
	faint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	faint_label.position = Vector2(-360, -40)
	faint_label.custom_minimum_size = Vector2(720, 0)
	faint_label.modulate.a = 0.0
	root.add_child(faint_label)


# --------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if player:
		health_bar.set_value(player.health / player.max_health)
		health_bar.text = str(int(ceil(player.health)))
		stamina_bar.set_value(player.stamina / player.max_stamina)
		stamina_bar.warning = player.exhausted
		stamina_bar.text = ""
	if player and player.data:
		name_label.text = player.data.sim_name
		if player.data.money != _money_shown:
			if _money_shown >= 0 and player.data.money > _money_shown:
				_pulse_money()
			_money_shown = player.data.money
			money_label.text = player.data.money_text()
		job_label.text = player.data.job_title() + ("  ·  im Dienst" if player.on_shift else "")
	_household_timer -= delta
	if _household_timer <= 0.0:
		_household_timer = 0.5
		_refresh_household()
	if player:
		var driving := player.is_driving()
		speedometer.visible = driving
		if driving:
			speedometer.speed_kmh = player.vehicle.speed_kmh()
			speedometer.rpm = player.vehicle.rpm
			speedometer.gear = player.vehicle.gear_name()
			speedometer.max_kmh = player.vehicle.max_kmh()
	if cycle:
		clock_label.text = cycle.get_time_string()
		day_label.text = "Tag %d · %s" % [cycle.day, cycle.get_daytime_name()]
		if cycle.time_scale > 1.0:
			day_label.text += "  (Zeitraffer)"
		clock_icon.sun_altitude = cycle.sun_altitude
	# Hilfe nach einigen Sekunden ausblenden
	if _help_timer > 0.0:
		_help_timer -= delta
		if _help_timer <= 0.0:
			var tw := create_tween()
			tw.tween_property(help_panel, "modulate:a", 0.0, 0.8)
			tw.tween_callback(func() -> void: help_panel.visible = false)
	fps_label.visible = Game.show_fps
	if Game.show_fps:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	_vignette_amount = move_toward(_vignette_amount, 0.0, delta * 1.2)
	var low := 0.0
	if player and player.state != Player.State.DEAD:
		low = (1.0 - smoothstep(0.15, 0.35, player.health / player.max_health)) * (0.35 + 0.15 * sin(Time.get_ticks_msec() * 0.006))
	(vignette.material as ShaderMaterial).set_shader_parameter("intensity", maxf(_vignette_amount, low))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_help"):
		_help_timer = 0.0
		help_panel.visible = not help_panel.visible or help_panel.modulate.a < 0.99
		help_panel.modulate.a = 1.0
		get_viewport().set_input_as_handled()


func toast(text: String, color := Color(1, 1, 1)) -> void:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiStyle.panel(18, UiStyle.BG_SOLID, 12))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiStyle.label(text, 22, Game.font_bold, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(630, 0)
	pc.add_child(l)
	toast_box.add_child(pc)
	pc.modulate.a = 0.0
	var tw := pc.create_tween()
	tw.tween_property(pc, "modulate:a", 1.0, 0.2)
	tw.tween_interval(2.4)
	tw.tween_property(pc, "modulate:a", 0.0, 0.5)
	tw.tween_callback(pc.queue_free)
	while toast_box.get_child_count() > 3:
		toast_box.get_child(0).queue_free()
		break


func _on_hint(text: String) -> void:
	for c in hint_row.get_children():
		c.queue_free()
	hint_box.visible = text != ""
	if text == "":
		return
	# "[Taste] Text" -> Tastenkappen + Text
	var regex := RegEx.new()
	regex.compile("\\[([^\\]]+)\\]\\s*([^\\[]*)")
	for m in regex.search_all(text):
		hint_row.add_child(UiStyle.key_cap(m.get_string(1), 18))
		var desc := m.get_string(2).strip_edges()
		if desc != "":
			hint_row.add_child(UiStyle.label(desc + "   ", 20, Game.font_bold, UiStyle.TEXT))
	await get_tree().process_frame
	hint_box.reset_size()
	hint_box.position = Vector2(-hint_box.size.x * 0.5, -150)


func _on_damaged(amount: float, reason: String) -> void:
	_vignette_amount = clampf(0.35 + amount / 60.0, 0.0, 0.9)
	var msg := "Autsch! -%d Leben" % int(round(amount))
	if reason == "Sturz":
		msg = "Autsch, harter Sturz! -%d Leben" % int(round(amount))
	toast(msg, Color(1.0, 0.75, 0.7))


func _on_died() -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(faint, "color:a", 0.88, 1.2)
	tw.tween_property(faint_label, "modulate:a", 1.0, 1.2).set_delay(0.4)


func _on_respawned() -> void:
	var tw := create_tween().set_parallel(true)
	tw.tween_property(faint, "color:a", 0.0, 0.8)
	tw.tween_property(faint_label, "modulate:a", 0.0, 0.5)


func _pulse_money() -> void:
	money_label.pivot_offset = money_label.size * 0.5
	var tw := create_tween()
	tw.tween_property(money_label, "scale", Vector2(1.25, 1.25), 0.12)
	tw.tween_property(money_label, "scale", Vector2.ONE, 0.25)


func _refresh_household() -> void:
	if world == null:
		return
	var sims: Array = world.sims
	var meet: Meeting = world.meeting
	var meeting_text := ("Treffen mit: %s" % meet.names()) if meet and not meet.members.is_empty() else ""
	household_box.visible = sims.size() > 1 or meeting_text != ""
	if not household_box.visible:
		return
	if sims.size() <= 1:
		while household_box.get_child_count() > 1:
			var c := household_box.get_child(household_box.get_child_count() - 1)
			household_box.remove_child(c)
			c.queue_free()
		if household_box.get_child_count() == 0:
			household_box.add_child(UiStyle.label("", 15, Game.font_semibold, UiStyle.TEXT_DIM))
		(household_box.get_child(0) as Label).text = meeting_text
		(household_box.get_child(0) as Label).add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
		return
	while household_box.get_child_count() < sims.size() + 1:
		var l := UiStyle.label("", 15, Game.font_semibold, UiStyle.TEXT_DIM)
		household_box.add_child(l)
	(household_box.get_child(0) as Label).text = "Haushalt  (Tab = wechseln)" + ("\n" + meeting_text if meeting_text != "" else "")
	(household_box.get_child(0) as Label).add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	for i in range(sims.size()):
		var s: Player = sims[i]
		var l := household_box.get_child(i + 1) as Label
		var me := s == player
		l.text = "%s %s · %s · %s" % [">" if me else " ", s.display_name(), s.data.money_text() if s.data else "", world.activity_of(s)]
		l.add_theme_color_override("font_color", Color(1, 1, 1) if me else UiStyle.TEXT_DIM)
	for i in range(sims.size() + 1, household_box.get_child_count()):
		household_box.get_child(i).queue_free()


## Kurzes "Gespeichert"-Symbol unten rechts.
func show_save_icon() -> void:
	if save_label == null:
		save_label = UiStyle.label("Gespeichert", 18, Game.font_black, Color(0.7, 1.0, 0.75), 6)
		save_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		save_label.position = Vector2(-170, -78)
		save_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(save_label)
	save_label.modulate.a = 1.0
	var tw := save_label.create_tween()
	tw.tween_interval(1.5)
	tw.tween_property(save_label, "modulate:a", 0.0, 0.8)

