class_name Appearance
extends RefCounted
## Aussehen einer Figur (wie im Sims-Editor): Körperform, Größe, Statur, Muskeln, Hautfarbe,
## Frisur, Haar-/Augenfarbe, Bart, Brille und Kleidung. Reine Daten (Dictionary) – das
## CharacterModel baut daraus die Figur. Farben werden im Spielstand als HTML-Strings gespeichert.

const HAIR_NAMES: Array[String] = ["Kurz", "Pferdeschwanz", "Bob", "Lang", "Locken", "Dutt", "Glatze", "Stoppeln"]
const TOP_NAMES: Array[String] = ["T-Shirt", "Langarm", "Top", "Hemd", "Kleid"]
const BOTTOM_NAMES: Array[String] = ["Lange Hose", "Shorts", "Rock"]
const BEARD_NAMES: Array[String] = ["Kein Bart", "Schnurrbart", "Vollbart"]
const GLASSES_NAMES: Array[String] = ["Keine Brille", "Brille"]
const BODY_NAMES: Array[String] = ["Maskulin", "Feminin"]

const TOP_DRESS := 4

const SKIN_TONES: Array[Color] = [
	Color(0.99, 0.87, 0.77), Color(0.95, 0.79, 0.68), Color(0.9, 0.71, 0.59), Color(0.84, 0.63, 0.49),
	Color(0.76, 0.55, 0.4), Color(0.62, 0.42, 0.29), Color(0.48, 0.32, 0.22), Color(0.36, 0.24, 0.17),
]
const HAIR_COLORS: Array[Color] = [
	Color(0.08, 0.07, 0.07), Color(0.18, 0.12, 0.09), Color(0.29, 0.2, 0.15), Color(0.45, 0.28, 0.16),
	Color(0.55, 0.29, 0.17), Color(0.72, 0.32, 0.16), Color(0.82, 0.62, 0.34), Color(0.95, 0.84, 0.58),
	Color(0.62, 0.62, 0.64), Color(0.94, 0.93, 0.9), Color(0.35, 0.45, 0.85), Color(0.92, 0.45, 0.65),
]
const EYE_COLORS: Array[Color] = [
	Color(0.32, 0.2, 0.1), Color(0.55, 0.36, 0.17), Color(0.45, 0.5, 0.2), Color(0.25, 0.55, 0.3),
	Color(0.2, 0.62, 0.56), Color(0.25, 0.45, 0.8), Color(0.45, 0.55, 0.62), Color(0.5, 0.3, 0.7),
]
const CLOTH_COLORS: Array[Color] = [
	Color(0.94, 0.49, 0.42), Color(0.95, 0.3, 0.3), Color(0.98, 0.6, 0.3), Color(0.98, 0.82, 0.35),
	Color(0.55, 0.82, 0.45), Color(0.3, 0.65, 0.4), Color(0.3, 0.72, 0.74), Color(0.45, 0.62, 0.95),
	Color(0.25, 0.35, 0.54), Color(0.7, 0.55, 0.92), Color(0.95, 0.6, 0.78), Color(0.97, 0.96, 0.93),
	Color(0.45, 0.47, 0.52), Color(0.2, 0.2, 0.24), Color(0.55, 0.42, 0.32), Color(0.49, 0.62, 0.78),
]

## Neue Regler für die organische Figur (HumanFigure, Prototyp). 0..1, 0.5 = neutral.
const SHAPE_SLIDERS: Array[String] = ["shoulders", "hips", "waist", "bust", "face_width", "jaw", "chin", "cheeks", "nose", "lips", "eye_size"]
const PATTERN_NAMES: Array[String] = ["Einfarbig", "Streifen", "Karo", "Punkte", "Camouflage"]

## Schlüssel mit Farbwerten (werden beim Speichern zu HTML-Strings).
const COLOR_KEYS: Array[String] = ["skin", "hair_color", "eye_color", "top_color", "bottom_color", "shoe_color", "accent"]


## Standard-Aussehen (entspricht den Figuren aus Version 0.1).
static func default_for(body: int) -> Dictionary:
	var a := _default_base(body)
	# Felder der neuen Figur (HumanFigure): stufenloses Geschlecht, Körper-/Gesichtsform, Haut-Details
	a["masculine"] = 1.0 if body == 0 else 0.0
	for k in SHAPE_SLIDERS:
		a[k] = 0.5
	a["freckles"] = 0.0
	a["blush"] = 0.3
	a["top_pattern"] = 0
	return a


static func _default_base(body: int) -> Dictionary:
	if body == 1:
		return {
			"body": 1, "height": 0.5, "weight": 0.5, "muscle": 0.3,
			"skin": Color(0.95, 0.79, 0.68), "hair": 1, "hair_color": Color(0.55, 0.29, 0.17),
			"eye_color": Color(0.2, 0.62, 0.56), "beard": 0, "glasses": 0,
			"top": 0, "top_color": Color(0.94, 0.49, 0.42), "bottom": 0, "bottom_color": Color(0.25, 0.35, 0.54),
			"shoe_color": Color(0.96, 0.96, 0.95), "accent": Color(0.95, 0.5, 0.62),
		}
	return {
		"body": 0, "height": 0.5, "weight": 0.5, "muscle": 0.3,
		"skin": Color(0.9, 0.71, 0.59), "hair": 0, "hair_color": Color(0.29, 0.2, 0.15),
		"eye_color": Color(0.55, 0.36, 0.17), "beard": 0, "glasses": 0,
		"top": 0, "top_color": Color(0.45, 0.47, 0.52), "bottom": 0, "bottom_color": Color(0.49, 0.62, 0.78),
		"shoe_color": Color(0.96, 0.96, 0.95), "accent": Color(0.3, 0.55, 0.85),
	}


## Zufälliges Aussehen. body = -1: Körperform zufällig. quantize: Schieberegler in Stufen
## (für NPCs/Kunden, damit sich Körper-Meshes im Cache wiederverwenden lassen).
static func random(rng: RandomNumberGenerator, body := -1, quantize := false) -> Dictionary:
	var b := body if body >= 0 else (1 if rng.randf() < 0.5 else 0)
	var a := default_for(b)
	a["height"] = rng.randf_range(0.15, 0.85)
	a["weight"] = clampf(rng.randfn(0.5, 0.2), 0.05, 0.98)
	a["muscle"] = clampf(rng.randfn(0.35, 0.18), 0.0, 1.0)
	if quantize:
		for k in ["height", "weight", "muscle"]:
			a[k] = snappedf(float(a[k]), 0.25)
	a["skin"] = SKIN_TONES[rng.randi() % SKIN_TONES.size()]
	var hair_pool: Array = [0, 0, 4, 6, 7, 2] if b == 0 else [1, 1, 2, 3, 3, 4, 5]
	a["hair"] = hair_pool[rng.randi() % hair_pool.size()]
	# Natürliche Haarfarben sind häufiger als bunte
	a["hair_color"] = HAIR_COLORS[rng.randi() % (HAIR_COLORS.size() - 2 if rng.randf() < 0.9 else HAIR_COLORS.size())]
	a["eye_color"] = EYE_COLORS[rng.randi() % EYE_COLORS.size()]
	a["beard"] = (rng.randi() % 3 if rng.randf() < 0.4 else 0) if b == 0 else 0
	a["glasses"] = 1 if rng.randf() < 0.2 else 0
	var tops: Array = [0, 0, 1, 2, 3] if b == 0 else [0, 0, 1, 2, 3, 4]
	a["top"] = tops[rng.randi() % tops.size()]
	var bottoms: Array = [0, 0, 1] if b == 0 else [0, 1, 2]
	a["bottom"] = bottoms[rng.randi() % bottoms.size()]
	a["top_color"] = CLOTH_COLORS[rng.randi() % CLOTH_COLORS.size()]
	a["bottom_color"] = CLOTH_COLORS[rng.randi() % CLOTH_COLORS.size()]
	a["shoe_color"] = [Color(0.96, 0.96, 0.95), Color(0.2, 0.2, 0.22), Color(0.55, 0.35, 0.22), Color(0.9, 0.3, 0.3), Color(0.3, 0.45, 0.8)][rng.randi() % 5]
	a["accent"] = CLOTH_COLORS[rng.randi() % CLOTH_COLORS.size()]
	return a


## Ergänzt fehlende Werte, begrenzt Bereiche und wandelt Farb-Strings um (z. B. nach dem Laden).
static func sanitize(src: Dictionary) -> Dictionary:
	var body := clampi(int(src.get("body", 0)), 0, 1)
	var a := default_for(body)
	for k in src:
		if a.has(k):
			a[k] = src[k]
	for k in COLOR_KEYS:
		a[k] = _to_color(a[k], default_for(body)[k])
	a["body"] = body
	for k in ["height", "weight", "muscle", "masculine", "freckles", "blush"] + Array(SHAPE_SLIDERS):
		a[k] = clampf(float(a[k]), 0.0, 1.0)
	a["top_pattern"] = clampi(int(a["top_pattern"]), 0, PATTERN_NAMES.size() - 1)
	a["hair"] = clampi(int(a["hair"]), 0, HAIR_NAMES.size() - 1)
	a["top"] = clampi(int(a["top"]), 0, TOP_NAMES.size() - 1)
	a["bottom"] = clampi(int(a["bottom"]), 0, BOTTOM_NAMES.size() - 1)
	a["beard"] = clampi(int(a["beard"]), 0, BEARD_NAMES.size() - 1)
	a["glasses"] = clampi(int(a["glasses"]), 0, GLASSES_NAMES.size() - 1)
	return a


static func _to_color(v: Variant, fallback: Color) -> Color:
	if v is Color:
		return v
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	return fallback


## Für den Spielstand (JSON): Farben als HTML-Strings.
static func to_save(a: Dictionary) -> Dictionary:
	var out := {}
	for k in a:
		var v: Variant = a[k]
		out[k] = (v as Color).to_html(false) if v is Color else v
	return out


## Körpergröße in Metern (für Anzeigen im Editor).
static func height_meters(a: Dictionary) -> float:
	var base := 1.8 if int(a.get("body", 0)) == 0 else 1.7
	var hf := lerpf(0.9, 1.1, float(a.get("height", 0.5)))
	return base + (base - 0.3) * (hf - 1.0)


## Typische Vornamen für den Zufallsknopf im Editor.
static func random_name(rng: RandomNumberGenerator, body: int) -> String:
	var m := ["Max", "Leon", "Paul", "Ben", "Jonas", "Elias", "Noah", "Tim", "Felix", "Luis", "Emil", "Theo", "Karl", "Finn", "Moritz"]
	var f := ["Lea", "Mia", "Emma", "Hanna", "Lina", "Sophie", "Marie", "Clara", "Lena", "Ida", "Nele", "Frieda", "Ella", "Paula", "Greta"]
	var pool: Array = m if body == 0 else f
	return pool[rng.randi() % pool.size()]
