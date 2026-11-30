class_name Food
extends RefCounted
## Speisekarte des Sonnen-Burgers (Rezepte, Preise) und die kleinen 3D-Modelle der Speisen
## (Burger, Pommes, Getränke, Eis, Tablett, Geld). Meshes werden zwischengespeichert.

const M = preload("res://scripts/city/mesh_builder.gd")

const RECIPE_IDS: Array[String] = ["hamburger", "cheeseburger", "bacon", "double"]
const RECIPES := {
	"hamburger": {"name": "Hamburger", "stack": ["bun_bottom", "patty", "salad", "tomato", "bun_top"], "price": 450},
	"cheeseburger": {"name": "Cheeseburger", "stack": ["bun_bottom", "patty", "cheese", "bun_top"], "price": 500},
	"bacon": {"name": "Bacon-Burger", "stack": ["bun_bottom", "patty", "bacon", "cheese", "salad", "bun_top"], "price": 650},
	"double": {"name": "Doppel-Burger", "stack": ["bun_bottom", "patty", "cheese", "patty", "cheese", "bun_top"], "price": 700},
}
## Zutaten in Tasten-Reihenfolge [1] bis [7]
const INGREDIENTS: Array[String] = ["bun_bottom", "patty", "cheese", "salad", "tomato", "bacon", "bun_top"]
const INGREDIENT_NAMES := {
	"bun_bottom": "Brötchen unten", "patty": "Patty", "cheese": "Käse", "salad": "Salat",
	"tomato": "Tomate", "bacon": "Bacon", "bun_top": "Brötchen oben",
}
const INGREDIENT_COLORS := {
	"bun_bottom": Color(0.9, 0.66, 0.36), "patty": Color(0.42, 0.24, 0.14), "cheese": Color(1.0, 0.8, 0.22),
	"salad": Color(0.42, 0.78, 0.28), "tomato": Color(0.92, 0.25, 0.2), "bacon": Color(0.82, 0.38, 0.32),
	"bun_top": Color(0.93, 0.68, 0.36),
}
const DRINK_IDS: Array[String] = ["cola", "orange", "water"]
const DRINK_NAMES := {"cola": "Cola", "orange": "Orangenlimo", "water": "Wasser"}
const DRINK_COLORS := {"cola": Color(0.28, 0.14, 0.08), "orange": Color(1.0, 0.56, 0.12), "water": Color(0.62, 0.84, 0.98)}
const ICE_IDS: Array[String] = ["vanilla", "choco", "strawberry"]
const ICE_NAMES := {"vanilla": "Vanille-Eis", "choco": "Schoko-Eis", "strawberry": "Erdbeer-Eis"}
const ICE_COLORS := {"vanilla": Color(0.99, 0.94, 0.78), "choco": Color(0.46, 0.27, 0.16), "strawberry": Color(0.98, 0.62, 0.72)}
const PRICE_FRIES := 280
const PRICE_DRINK := 220
const PRICE_ICE := 250

static var _cache := {}


static func material() -> Material:
	return CityProps.prop_material()


static func item_name(kind: String, variant: String) -> String:
	match kind:
		"burger":
			return RECIPES[variant]["name"] if RECIPES.has(variant) else "Burger"
		"fries":
			return "Pommes"
		"drink":
			return DRINK_NAMES.get(variant, "Getränk")
		"ice":
			return ICE_NAMES.get(variant, "Eis")
	return kind


static func item_price(kind: String, variant: String) -> int:
	match kind:
		"burger":
			return int(RECIPES[variant]["price"]) if RECIPES.has(variant) else 500
		"fries":
			return PRICE_FRIES
		"drink":
			return PRICE_DRINK
		"ice":
			return PRICE_ICE
	return 0


## Zu welchem Rezept passt ein gebauter Burger? "" = zu keinem.
static func recipe_for_stack(stack: Array) -> String:
	for id in RECIPE_IDS:
		if RECIPES[id]["stack"] == stack:
			return id
	return ""


# ============================================================================================
# Meshes
# ============================================================================================

static func _mesh(key: String, maker: Callable) -> Mesh:
	if not _cache.has(key):
		_cache[key] = maker.call()
	return _cache[key]


static func _dome(mb: MeshBuilder, center: Vector3, r: float, h: float, col: Color) -> void:
	var arrays := MeshFactory.ellipsoid(Vector3(r, h, r), 16, 6, 0.5).surface_get_arrays(0)
	mb.add_arrays(arrays, Transform3D(Basis(), center), col, M.MAT_GLOSSY)


## Burger aus Zutaten (unten nach oben). Ursprung = Unterseite.
static func burger_mesh(stack: Array) -> Mesh:
	var key := "burger_" + ",".join(PackedStringArray(stack))
	return _mesh(key, func() -> Mesh:
		var mb := MeshBuilder.new()
		var y := 0.0
		for ing in stack:
			var c: Color = INGREDIENT_COLORS.get(ing, Color(1, 1, 1))
			match String(ing):
				"bun_bottom":
					mb.add_cylinder(Transform3D(Basis(), Vector3(0, y, 0)), 0.052, 0.056, 0.024, 16, c, M.MAT_PLAIN)
					y += 0.024
				"patty":
					mb.add_cylinder(Transform3D(Basis(), Vector3(0, y, 0)), 0.058, 0.057, 0.017, 16, c, M.MAT_PLAIN)
					y += 0.017
				"cheese":
					mb.add_box(Transform3D(Basis(Vector3.UP, 0.78), Vector3(0, y + 0.003, 0)), Vector3(0.095, 0.006, 0.095), c, M.MAT_GLOSSY)
					y += 0.006
				"salad":
					mb.add_cylinder(Transform3D(Basis(), Vector3(0, y, 0)), 0.063, 0.061, 0.008, 9, c, M.MAT_PLAIN)
					y += 0.008
				"tomato":
					for k in range(2):
						var a := k * PI
						mb.add_cylinder(Transform3D(Basis(), Vector3(cos(a) * 0.022, y, sin(a) * 0.022)), 0.03, 0.03, 0.009, 12, c, M.MAT_GLOSSY)
					y += 0.009
				"bacon":
					for k in range(2):
						mb.add_box(Transform3D(Basis(Vector3.UP, 0.3 + k * 1.2), Vector3(0, y + 0.003, 0)), Vector3(0.12, 0.006, 0.026), c, M.MAT_PLAIN)
					y += 0.007
				"bun_top":
					_dome(mb, Vector3(0, y, 0), 0.057, 0.042, c)
					for k in range(7):
						var a := k * 2.4
						var r := 0.02 + 0.012 * (k % 3)
						var p := Vector3(cos(a) * r, y + 0.036 - r * 0.25, sin(a) * r)
						mb.add_box(Transform3D(Basis(Vector3.UP, a), p), Vector3(0.008, 0.004, 0.004), Color(0.99, 0.96, 0.85), M.MAT_PLAIN)
					y += 0.042
		return mb.commit())


static func fries_mesh(burnt := false) -> Mesh:
	return _mesh("fries_%s" % burnt, func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_cylinder(Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3.ZERO), 0.032, 0.045, 0.075, 4, Color(0.9, 0.18, 0.12), M.MAT_GLOSSY)
		mb.add_cylinder(Transform3D(Basis(Vector3.UP, PI * 0.25), Vector3(0, 0.03, 0)), 0.038, 0.042, 0.012, 4, Color(1.0, 0.8, 0.25), M.MAT_GLOSSY)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var fc := Color(0.2, 0.13, 0.07) if burnt else Color(1.0, 0.82, 0.35)
		for k in range(14):
			var p := Vector3(rng.randf_range(-0.024, 0.024), 0.06 + rng.randf_range(0.0, 0.03), rng.randf_range(-0.02, 0.02))
			var b := Basis(Vector3(1, 0, 0), rng.randf_range(-0.25, 0.25)) * Basis(Vector3(0, 0, 1), rng.randf_range(-0.25, 0.25))
			mb.add_box(Transform3D(b, p), Vector3(0.009, 0.07, 0.009), fc.lerp(fc.darkened(0.2), rng.randf()), M.MAT_PLAIN)
		return mb.commit())


## Becher (offen, ohne Deckel) – für die Zapfanlage.
static func cup_mesh() -> Mesh:
	return _mesh("cup", func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_cylinder(Transform3D(), 0.034, 0.044, 0.13, 16, Color(0.98, 0.98, 0.96), M.MAT_GLOSSY, 0.0, false, true)
		mb.add_cylinder(Transform3D(Basis(), Vector3(0, 0.045, 0)), 0.0385, 0.0405, 0.035, 16, Color(0.9, 0.2, 0.15), M.MAT_GLOSSY, 0.0, false, false)
		return mb.commit())


## Fertiges Getränk mit Deckel und Strohhalm.
static func drink_mesh(variant: String) -> Mesh:
	return _mesh("drink_" + variant, func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_cylinder(Transform3D(), 0.034, 0.044, 0.13, 16, Color(0.98, 0.98, 0.96), M.MAT_GLOSSY)
		mb.add_cylinder(Transform3D(Basis(), Vector3(0, 0.045, 0)), 0.0385, 0.0405, 0.035, 16, DRINK_COLORS.get(variant, Color(1, 1, 1)), M.MAT_GLOSSY)
		mb.add_cylinder(Transform3D(Basis(), Vector3(0, 0.13, 0)), 0.047, 0.045, 0.01, 16, Color(0.92, 0.92, 0.94), M.MAT_GLOSSY)
		mb.add_cylinder(Transform3D(Basis(Vector3(0, 0, 1), 0.18), Vector3(0.008, 0.12, 0)), 0.004, 0.004, 0.09, 6, Color(0.95, 0.3, 0.3), M.MAT_GLOSSY)
		return mb.commit())


## Flüssigkeit im Becher (wird in der Höhe skaliert).
static func liquid_mesh() -> Mesh:
	return _mesh("liquid", func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_cylinder(Transform3D(), 0.032, 0.042, 0.125, 14, Color(1, 1, 1), M.MAT_GLOSSY)
		return mb.commit())


## Softeis im Becher. amount 0..1.2 = Menge der Eis-Spirale.
static func ice_mesh(variant: String, amount := 1.0) -> Mesh:
	var a := snappedf(clampf(amount, 0.0, 1.3), 0.1)
	return _mesh("ice_%s_%.1f" % [variant, a], func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_cylinder(Transform3D(), 0.03, 0.04, 0.055, 14, Color(0.98, 0.98, 0.95), M.MAT_GLOSSY)
		mb.add_cylinder(Transform3D(Basis(), Vector3(0, 0.02, 0)), 0.0345, 0.037, 0.02, 14, Color(0.4, 0.65, 0.95), M.MAT_GLOSSY)
		var c: Color = ICE_COLORS.get(variant, Color(1, 1, 1))
		var y := 0.05
		var steps := int(round(a * 4.0))
		for k in range(steps):
			var r := 0.042 - k * 0.0075
			if r <= 0.008:
				break
			var arrays := MeshFactory.ellipsoid(Vector3(r, 0.017, r), 14, 8).surface_get_arrays(0)
			mb.add_arrays(arrays, Transform3D(Basis(), Vector3(0.002 * (k % 2), y + 0.012, 0)), c, M.MAT_GLOSSY)
			y += 0.019
		if steps >= 4:
			var tip := MeshFactory.ellipsoid(Vector3(0.008, 0.016, 0.008), 8, 6).surface_get_arrays(0)
			mb.add_arrays(tip, Transform3D(Basis(Vector3(0, 0, 1), 0.4), Vector3(0.004, y + 0.012, 0)), c, M.MAT_GLOSSY)
		return mb.commit())


static func tray_mesh() -> Mesh:
	return _mesh("tray", func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_rounded_box(Transform3D(Basis(), Vector3(0, 0.012, 0)), Vector3(0.5, 0.024, 0.37), 0.01, Color(0.78, 0.2, 0.14), M.MAT_GLOSSY)
		mb.add_box(Transform3D(Basis(), Vector3(0, 0.0255, 0)), Vector3(0.44, 0.003, 0.31), Color(0.99, 0.95, 0.84), M.MAT_PLAIN)
		mb.add_box(Transform3D(Basis(), Vector3(0, 0.0275, 0)), Vector3(0.16, 0.002, 0.16), Color(1.0, 0.8, 0.25), M.MAT_PLAIN)
		return mb.commit())


static func money_mesh() -> Mesh:
	return _mesh("money", func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_box(Transform3D(Basis(Vector3.UP, 0.3), Vector3(0, 0.002, 0)), Vector3(0.13, 0.003, 0.065), Color(0.45, 0.7, 0.45), M.MAT_PLAIN)
		mb.add_box(Transform3D(Basis(Vector3.UP, -0.2), Vector3(0.02, 0.005, 0.01)), Vector3(0.13, 0.003, 0.065), Color(0.55, 0.62, 0.85), M.MAT_PLAIN)
		for k in range(4):
			var a := k * 1.7
			mb.add_cylinder(Transform3D(Basis(), Vector3(0.09 + cos(a) * 0.025, 0.0, sin(a) * 0.025 + 0.03)), 0.012, 0.012, 0.004 + k * 0.003,
					12, Color(0.95, 0.78, 0.3) if k % 2 == 0 else Color(0.8, 0.8, 0.82), M.MAT_METAL)
		return mb.commit())


static func patty_mesh() -> Mesh:
	return _mesh("patty_raw", func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_cylinder(Transform3D(), 0.058, 0.056, 0.016, 14, Color(1, 1, 1), M.MAT_PLAIN)
		return mb.commit())


static func fries_basket_mesh() -> Mesh:
	return _mesh("basket", func() -> Mesh:
		var mb := MeshBuilder.new()
		mb.add_box(Transform3D(Basis(), Vector3(0, 0.06, 0)), Vector3(0.34, 0.12, 0.3), Color(0.75, 0.77, 0.8), M.MAT_METAL, 0.0, M.FACES_ALL & ~M.FACE_PY)
		mb.add_box(Transform3D(Basis(), Vector3(0, 0.14, -0.27)), Vector3(0.03, 0.03, 0.3), Color(0.15, 0.15, 0.17), M.MAT_PLAIN)
		return mb.commit())


static func fries_pile_mesh() -> Mesh:
	return _mesh("fries_pile", func() -> Mesh:
		var mb := MeshBuilder.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		for k in range(26):
			var p := Vector3(rng.randf_range(-0.13, 0.13), 0.04 + rng.randf_range(0.0, 0.06), rng.randf_range(-0.11, 0.11))
			var b := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, PI * 0.5 + rng.randf_range(-0.3, 0.3))
			mb.add_box(Transform3D(b, p), Vector3(0.012, 0.08, 0.012), Color(1, 1, 1), M.MAT_PLAIN)
		return mb.commit())


## Ein Mesh für einen Gegenstand (Art + Variante), z. B. für Tablett oder Hand.
static func item_mesh(kind: String, variant: String, stack: Array = []) -> Mesh:
	match kind:
		"burger":
			var s: Array = stack if not stack.is_empty() else RECIPES.get(variant, RECIPES["cheeseburger"])["stack"]
			return burger_mesh(s)
		"fries":
			return fries_mesh(false)
		"drink":
			return drink_mesh(variant)
		"ice":
			return ice_mesh(variant, 1.0)
	return tray_mesh()


static func make_node(kind: String, variant: String, stack: Array = []) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = item_mesh(kind, variant, stack)
	mi.material_override = material()
	mi.set_meta("kind", kind)
	mi.set_meta("variant", variant)
	return mi
