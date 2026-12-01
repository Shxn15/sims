class_name CarTuning
extends RefCounted
## Konfiguration eines Autos: Leistungsteile (Stufen), Optik (Lack, Felgen, Anbauteile, Innenraum,
## Licht, Neon) und Schaden. Enthält den Katalog der Werkstatt mit Preisen (in Cent) und berechnet
## die Fahrwerte und die angezeigten Werte (Geschwindigkeit, Beschleunigung, Handling, Bremsen,
## Robustheit). Wird im Spielstand gespeichert (to_dict / from_dict).

const KINDS: Array[String] = ["compact", "sports", "super", "pickup", "family"]

## Grund-Fahrwerte je Typ (Serienzustand)
const BASE := {
	"compact": {"mass": 1150.0, "mount_height": 0.8, "spring_k": 35200.0, "damper": 2900.0, "anti_roll": 15000.0,
		"tire_grip": 1.28, "tire_grip_long": 1.32, "max_torque": 262.0, "final_drive": 3.6, "gear_ratios": [3.3, 2.05, 1.45, 1.12, 0.9],
		"top_speed": 46.0, "brake_force": 12500.0, "max_steer": 0.62, "steer_speed": 3.2, "com": Vector3(0.0, 0.46, 0.05),
		"inertia": Vector3(1750.0, 2100.0, 520.0), "shift_time": 0.28, "robust": 34.0, "downforce": 0.35},
	"sports": {"mass": 1320.0, "mount_height": 0.66, "spring_k": 52000.0, "damper": 4300.0, "anti_roll": 26000.0,
		"tire_grip": 1.6, "tire_grip_long": 1.62, "max_torque": 560.0, "final_drive": 3.3, "gear_ratios": [3.1, 2.15, 1.6, 1.25, 1.0, 0.82],
		"top_speed": 76.0, "brake_force": 17500.0, "max_steer": 0.56, "steer_speed": 3.8, "com": Vector3(0.0, 0.36, 0.1),
		"inertia": Vector3(1900.0, 2500.0, 560.0), "shift_time": 0.22, "robust": 28.0, "downforce": 0.5},
	"super": {"mass": 1450.0, "mount_height": 0.62, "spring_k": 58000.0, "damper": 4700.0, "anti_roll": 30000.0,
		"tire_grip": 1.7, "tire_grip_long": 1.72, "max_torque": 700.0, "final_drive": 3.25, "gear_ratios": [3.05, 2.15, 1.62, 1.3, 1.07, 0.9, 0.77],
		"top_speed": 90.0, "brake_force": 20000.0, "max_steer": 0.54, "steer_speed": 4.0, "com": Vector3(0.0, 0.34, 0.18),
		"inertia": Vector3(2000.0, 2750.0, 600.0), "shift_time": 0.16, "robust": 22.0, "downforce": 0.62},
	"pickup": {"mass": 2150.0, "mount_height": 1.02, "spring_k": 64000.0, "damper": 5600.0, "anti_roll": 26000.0,
		"tire_grip": 1.18, "tire_grip_long": 1.25, "max_torque": 560.0, "final_drive": 3.7, "gear_ratios": [3.4, 2.2, 1.5, 1.14, 0.9],
		"top_speed": 52.0, "brake_force": 21000.0, "max_steer": 0.6, "steer_speed": 2.9, "com": Vector3(0.0, 0.78, -0.2),
		"inertia": Vector3(3600.0, 4300.0, 1100.0), "shift_time": 0.3, "robust": 72.0, "downforce": 0.3},
	"family": {"mass": 1750.0, "mount_height": 0.9, "spring_k": 50000.0, "damper": 4100.0, "anti_roll": 20000.0,
		"tire_grip": 1.24, "tire_grip_long": 1.3, "max_torque": 340.0, "final_drive": 3.7, "gear_ratios": [3.3, 2.05, 1.45, 1.12, 0.9],
		"top_speed": 52.0, "brake_force": 16500.0, "max_steer": 0.6, "steer_speed": 3.1, "com": Vector3(0.0, 0.62, 0.05),
		"inertia": Vector3(2700.0, 3200.0, 800.0), "shift_time": 0.28, "robust": 50.0, "downforce": 0.32},
}

# ============================================================================================
# Katalog: Leistungsteile
# ============================================================================================

const PERF_ORDER: Array[String] = ["engine", "turbo", "transmission", "brakes", "suspension", "tires", "armor"]
const PERF := {
	"engine": {"title": "Motor", "levels": [
		["Serienmotor", 0, "Werkszustand"],
		["Stufe 1: Sport-Steuergerät", 35000, "+12 % Drehmoment, mehr Drehfreude"],
		["Stufe 2: Nockenwelle & Ansaugung", 80000, "+25 % Drehmoment"],
		["Stufe 3: Rennmotor", 160000, "+40 % Drehmoment, höhere Endgeschwindigkeit"],
		["Stufe 4: Hochleistungsmotor", 290000, "+60 % Drehmoment – das Maximum"]],
		"torque": [1.0, 1.12, 1.25, 1.4, 1.6], "top": [1.0, 1.03, 1.06, 1.1, 1.14]},
	"turbo": {"title": "Turbo", "levels": [
		["Kein Turbo", 0, "Saugmotor"],
		["Turbolader", 120000, "+16 % Drehmoment, Abblasventil"],
		["Doppelturbo", 240000, "+30 % Drehmoment, +8 % Höchstgeschwindigkeit"]],
		"torque": [1.0, 1.16, 1.3], "top": [1.0, 1.04, 1.08]},
	"transmission": {"title": "Getriebe", "levels": [
		["Seriengetriebe", 0, "Werkszustand"],
		["Sportgetriebe", 45000, "Schnellere Gangwechsel"],
		["Renngetriebe", 95000, "Sehr schnelle Gangwechsel, längere Übersetzung"],
		["Sequenzielles Getriebe", 170000, "Blitzschnell schalten, +9 % Höchstgeschwindigkeit"]],
		"shift": [1.0, 0.7, 0.48, 0.3], "top": [1.0, 1.03, 1.06, 1.09]},
	"brakes": {"title": "Bremsen", "levels": [
		["Serienbremsen", 0, "Werkszustand"],
		["Sportbremsen", 25000, "+20 % Bremskraft, größere Scheiben"],
		["Rennbremsen", 60000, "+42 % Bremskraft, gelochte Scheiben"],
		["Keramikbremsen", 130000, "+68 % Bremskraft – kaum Fading"]],
		"force": [1.0, 1.2, 1.42, 1.68]},
	"suspension": {"title": "Fahrwerk", "levels": [
		["Serienfahrwerk", 0, "Komfortabel"],
		["Sportfahrwerk", 30000, "3 cm tiefer, weniger Seitenneigung"],
		["Gewindefahrwerk", 70000, "5 cm tiefer, sehr direkte Lenkung"],
		["Rennfahrwerk", 140000, "7 cm tiefer, liegt wie ein Brett"]],
		"drop": [0.0, 0.03, 0.05, 0.07], "roll": [1.0, 1.4, 1.8, 2.3], "spring": [1.0, 1.15, 1.3, 1.45], "steer": [1.0, 1.12, 1.25, 1.38],
		"stability": [0.0, 0.35, 0.65, 1.0]},
	"tires": {"title": "Reifen", "levels": [
		["Serienreifen", 0, "Allround"],
		["Sportreifen", 20000, "+10 % Grip"],
		["Semi-Slicks", 50000, "+22 % Grip"],
		["Rennslicks", 110000, "+36 % Grip – klebt auf der Straße"]],
		"grip": [1.0, 1.1, 1.22, 1.36]},
	"armor": {"title": "Karosserie", "levels": [
		["Serienkarosserie", 0, "Werkszustand"],
		["Verstärkt", 40000, "20 % weniger Schaden"],
		["Schwer verstärkt", 100000, "45 % weniger Schaden"],
		["Panzerung", 220000, "70 % weniger Schaden, etwas schwerer"]],
		"protect": [0.0, 0.2, 0.45, 0.7], "mass": [1.0, 1.02, 1.05, 1.09]},
}

# ============================================================================================
# Katalog: Optik
# ============================================================================================

## Lackfarben (Name, Farbe)
const PALETTE: Array = [
	["Feuerrot", Color(0.86, 0.1, 0.08)], ["Kirschrot", Color(0.6, 0.04, 0.09)], ["Weinrot", Color(0.36, 0.05, 0.08)],
	["Korallenrot", Color(0.95, 0.38, 0.32)], ["Orange", Color(0.97, 0.42, 0.06)], ["Mandarine", Color(0.98, 0.58, 0.22)],
	["Sonnengelb", Color(0.98, 0.78, 0.1)], ["Zitronengelb", Color(0.95, 0.9, 0.25)], ["Gold", Color(0.78, 0.6, 0.22)],
	["Limette", Color(0.55, 0.85, 0.15)], ["Grasgrün", Color(0.2, 0.62, 0.2)], ["Racinggrün", Color(0.04, 0.26, 0.14)],
	["Mintgrün", Color(0.55, 0.88, 0.7)], ["Türkis", Color(0.1, 0.72, 0.74)], ["Petrol", Color(0.04, 0.34, 0.4)],
	["Himmelblau", Color(0.45, 0.72, 0.96)], ["Signalblau", Color(0.12, 0.38, 0.88)], ["Königsblau", Color(0.1, 0.18, 0.62)],
	["Nachtblau", Color(0.04, 0.07, 0.22)], ["Lavendel", Color(0.7, 0.6, 0.92)], ["Violett", Color(0.42, 0.16, 0.66)],
	["Pink", Color(0.95, 0.32, 0.62)], ["Rosé", Color(0.96, 0.7, 0.76)], ["Magenta", Color(0.75, 0.06, 0.48)],
	["Schneeweiß", Color(0.95, 0.95, 0.94)], ["Perlweiß", Color(0.9, 0.88, 0.82)], ["Silber", Color(0.68, 0.7, 0.72)],
	["Titangrau", Color(0.42, 0.44, 0.47)], ["Anthrazit", Color(0.2, 0.21, 0.23)], ["Tiefschwarz", Color(0.03, 0.03, 0.035)],
	["Sand", Color(0.82, 0.72, 0.55)], ["Bronze", Color(0.55, 0.36, 0.2)], ["Schokobraun", Color(0.27, 0.16, 0.1)],
	["Olivgrün", Color(0.36, 0.4, 0.2)], ["Babyblau", Color(0.62, 0.84, 0.94)], ["Neongrün", Color(0.3, 1.0, 0.2)],
	["Neonorange", Color(1.0, 0.36, 0.0)], ["Cyan", Color(0.0, 0.85, 0.95)], ["Pflaume", Color(0.32, 0.1, 0.26)],
	["Kupfer", Color(0.72, 0.4, 0.26)],
]
## Lackarten: id, Name, Preis, Beschreibung
const FINISHES: Array = [
	["gloss", "Glanz", 9000, "Klassischer Hochglanzlack mit Klarlack"],
	["metallic", "Metallic", 16000, "Funkelnde Metallic-Partikel"],
	["pearl", "Perlmutt", 26000, "Schimmert je nach Blickwinkel in der Effektfarbe"],
	["matte", "Matt", 19000, "Edel matt, ohne Glanz"],
	["satin", "Seidenmatt", 17000, "Seidiger Halbglanz"],
	["chrome", "Chrom", 65000, "Spiegelnder Chromlack"],
	["candy", "Candy", 30000, "Tiefer, leuchtender Bonbonlack"],
]
const PAINT_PRICE := 12000            ## Umlackieren (Farbe)
const PEARL_PRICE := 9000             ## Effektfarbe des Perlmuttlacks

const RIMS: Array = [
	["Serie", 0], ["Fünfstern", 18000], ["Vielspeiche", 22000], ["Kreuzspeiche", 26000], ["Turbine", 24000],
	["Tiefbett", 30000], ["Monoblock", 34000], ["Offroad", 28000], ["Stahlfelge", 9000], ["Y-Speiche", 27000],
]
## Felgenfarben: Name, Farbe, Oberfläche (0 = Lack glänzend, 1 = Chrom, 2 = matt)
const RIM_COLORS: Array = [
	["Silber", Color(0.78, 0.79, 0.8), 0], ["Chrom", Color(0.95, 0.95, 0.96), 1], ["Schwarz glänzend", Color(0.04, 0.04, 0.045), 0],
	["Schwarz matt", Color(0.06, 0.06, 0.065), 2], ["Gunmetal", Color(0.26, 0.27, 0.29), 0], ["Gold", Color(0.85, 0.66, 0.25), 1],
	["Weiß", Color(0.94, 0.94, 0.93), 0], ["Rot", Color(0.8, 0.08, 0.07), 0], ["Blau", Color(0.12, 0.35, 0.85), 0],
	["Bronze", Color(0.58, 0.42, 0.22), 2], ["Kupfer", Color(0.75, 0.42, 0.26), 1], ["Neongrün", Color(0.4, 0.95, 0.15), 0],
	["Pink", Color(0.95, 0.35, 0.65), 0], ["Orange", Color(0.97, 0.45, 0.08), 0],
]
const RIM_COLOR_PRICE := 7000
const HOODS: Array = [["Serie", 0], ["Lüftungsschlitze", 15000], ["Lufthutze", 22000], ["Power-Dome", 26000], ["Carbon-Haube", 40000]]
const FRONTS: Array = [["Serie", 0], ["Sport-Lippe", 18000], ["Rennsport-Splitter", 32000], ["Offroad-Rammschutz", 26000]]
const REARS: Array = [["Serie", 0], ["Sport-Diffusor", 18000], ["Rennsport-Diffusor", 30000], ["Offroad-Heck", 20000]]
const SPOILERS: Array = [["Ohne", 0], ["Abrisskante", 12000], ["Entenbürzel", 18000], ["GT-Flügel", 35000], ["Dachspoiler", 15000]]
const SKIRTS: Array = [["Serie", 0], ["Sport-Schweller", 14000], ["Carbon-Schweller", 26000]]
const INTERIOR_COLORS: Array = [
	["Schwarz", Color(0.07, 0.07, 0.08)], ["Anthrazit", Color(0.2, 0.2, 0.22)], ["Grau", Color(0.45, 0.46, 0.48)],
	["Creme", Color(0.86, 0.8, 0.68)], ["Cognac", Color(0.55, 0.3, 0.14)], ["Schokobraun", Color(0.28, 0.16, 0.1)],
	["Rot", Color(0.62, 0.07, 0.07)], ["Weiß", Color(0.92, 0.91, 0.88)], ["Blau", Color(0.12, 0.22, 0.5)],
	["Grün", Color(0.12, 0.35, 0.2)], ["Orange", Color(0.9, 0.42, 0.1)], ["Violett", Color(0.35, 0.15, 0.48)],
	["Türkis", Color(0.1, 0.55, 0.58)], ["Gelb", Color(0.92, 0.75, 0.15)],
]
const INTERIOR_COLOR_PRICE := 8000
const INTERIOR_MATS: Array = [["Stoff", 0], ["Leder", 20000], ["Alcantara", 26000], ["Carbon & Leder", 34000]]
const INTERIOR_STYLES: Array = [["Standardsitze", 0], ["Sportsitze", 24000], ["Luxus (gesteppt)", 32000]]
const HEADLIGHTS: Array = [
	["Halogen (warmweiß)", Color(1.0, 0.86, 0.62), 0], ["Xenon (kaltweiß)", Color(0.85, 0.92, 1.0), 9000],
	["Eisblau", Color(0.45, 0.7, 1.0), 12000], ["Gelb", Color(1.0, 0.8, 0.2), 9000], ["Lila", Color(0.72, 0.4, 1.0), 12000],
	["Grün", Color(0.4, 1.0, 0.5), 12000], ["Pink", Color(1.0, 0.45, 0.78), 12000],
]
const NEONS: Array = [
	["Neonblau", Color(0.15, 0.45, 1.0)], ["Pink", Color(1.0, 0.2, 0.7)], ["Grün", Color(0.2, 1.0, 0.35)],
	["Rot", Color(1.0, 0.12, 0.1)], ["Lila", Color(0.6, 0.2, 1.0)], ["Gelb", Color(1.0, 0.85, 0.15)],
	["Weiß", Color(0.95, 0.97, 1.0)], ["Orange", Color(1.0, 0.45, 0.05)], ["Türkis", Color(0.1, 0.95, 0.85)],
]
const NEON_PRICE := 15000
const TINTS: Array = [["Keine Tönung", 0.0, 0], ["Leicht getönt", 0.35, 6000], ["Dunkel getönt", 0.65, 9000], ["Limousine", 0.9, 12000]]
const CALIPERS: Array = [
	["Grau (Serie)", Color(0.32, 0.33, 0.35)], ["Rot", Color(0.8, 0.07, 0.06)], ["Gelb", Color(0.95, 0.76, 0.1)],
	["Blau", Color(0.12, 0.35, 0.85)], ["Grün", Color(0.18, 0.7, 0.25)], ["Schwarz", Color(0.05, 0.05, 0.06)],
	["Orange", Color(0.97, 0.45, 0.08)], ["Silber", Color(0.78, 0.79, 0.8)],
]
const CALIPER_PRICE := 6000

## Schadenszonen
const ZONES: Array[String] = ["front", "rear", "left", "right"]
## Abfallbare Teile -> Zone
const DETACHABLE := {"bumper_f": "front", "bumper_r": "rear", "hood": "front", "trunk": "rear", "mirror_l": "left", "mirror_r": "right",
	"spoiler": "rear", "door_0": "left", "door_1": "right"}

# ============================================================================================
# Zustand
# ============================================================================================

var kind := "compact"
var perf := {"engine": 0, "turbo": 0, "transmission": 0, "brakes": 0, "suspension": 0, "tires": 0, "armor": 0}
var paint := Color(0.18, 0.78, 0.86)
var paint2 := Color(0.95, 0.6, 0.9)        ## Effektfarbe (Perlmutt)
var finish := "gloss"
var rims := 0
var rim_color := 0
var hood := 0
var front := 0
var rear := 0
var spoiler := 0
var skirts := 0
var interior_color := 0
var interior_mat := 0
var interior_style := 0
var headlight := 0
var neon := -1                              ## -1 = aus, sonst Index in NEONS
var tint := 0
var caliper := 0
var plate := ""
## Schaden 0..1 je Zone, Motorschaden 0..1, abgefallene Teile
var damage := {"front": 0.0, "rear": 0.0, "left": 0.0, "right": 0.0}
var engine_damage := 0.0
var lost_parts: Array[String] = []


static func create(k: String, color: Color) -> CarTuning:
	var t := CarTuning.new()
	t.kind = k if BASE.has(k) else "compact"
	t.paint = color
	if t.kind == "sports" or t.kind == "super":
		t.rims = 1 if t.kind == "sports" else 6
		t.rim_color = 4 if t.kind == "sports" else 2
		t.interior_color = 0
		t.interior_mat = 1
		t.finish = "metallic"
	elif t.kind == "pickup":
		t.rims = 5
		t.rim_color = 1
		t.interior_color = 1
	elif t.kind == "family":
		t.interior_color = 3
	return t


func duplicate_tuning() -> CarTuning:
	var t := CarTuning.from_dict(to_dict())
	t.paint = paint
	t.paint2 = paint2
	return t


func copy_from(o: CarTuning) -> void:
	_apply_dict(o.to_dict())
	paint = o.paint
	paint2 = o.paint2


## Zufällige, aber stimmige Optik für geparkte Autos (fancy = auch auffällige Teile).
func randomize_visual(rng: RandomNumberGenerator, fancy := false) -> void:
	var f := rng.randf()
	if kind == "super" or kind == "sports":
		finish = ["metallic", "pearl", "gloss", "matte", "candy"][rng.randi() % 5] if f < 0.85 else "satin"
	else:
		finish = "metallic" if f < 0.45 else ("gloss" if f < 0.92 else "pearl")
	paint2 = (PALETTE[rng.randi() % PALETTE.size()][1] as Color)
	var r := rng.randf()
	if r < 0.55:
		rims = {"compact": 0, "sports": 1, "super": 6, "pickup": 5, "family": 0}[kind]
	else:
		rims = rng.randi() % RIMS.size()
	rim_color = [0, 0, 0, 2, 4, 1][rng.randi() % 6]
	interior_color = rng.randi() % 6
	interior_mat = 1 if rng.randf() < 0.35 else 0
	headlight = 1 if rng.randf() < 0.3 else 0
	if fancy or rng.randf() < 0.12:
		spoiler = [0, 1, 2, 3, 4][rng.randi() % 5]
		front = rng.randi() % 3
		rear = rng.randi() % 3
		skirts = rng.randi() % 3
		hood = rng.randi() % HOODS.size()
		tint = rng.randi() % TINTS.size()
		caliper = rng.randi() % CALIPERS.size()
		if fancy and rng.randf() < 0.5:
			neon = rng.randi() % NEONS.size()
	if kind == "pickup" and rng.randf() < 0.3:
		front = 3
		rear = 3
	plate = random_plate(rng)


static func random_plate(rng: RandomNumberGenerator) -> String:
	const L := "ABCDEFGHJKLMNPRSTUVWXYZ"
	return "SO-%s%s %d" % [L[rng.randi() % L.length()], L[rng.randi() % L.length()], rng.randi_range(1, 9999)]


# ============================================================================================
# Fahrwerte
# ============================================================================================

static func perf_value(part: String, key: String, level: int) -> float:
	var arr: Array = PERF[part].get(key, [1.0])
	return float(arr[clampi(level, 0, arr.size() - 1)])


func level(part: String) -> int:
	return int(perf.get(part, 0))


func max_level(part: String) -> int:
	return (PERF[part]["levels"] as Array).size() - 1


## Wirksame Fahrwerte (Basis des Typs + Teile + Schaden).
func physics() -> Dictionary:
	var b: Dictionary = BASE.get(kind, BASE["compact"])
	var p := b.duplicate(true)
	p["wheel_r"] = float(CarModel.SPECS[kind]["wheel_r"])
	var torque := perf_value("engine", "torque", level("engine")) * perf_value("turbo", "torque", level("turbo"))
	torque *= 1.0 - 0.45 * clampf(engine_damage, 0.0, 1.0)
	p["max_torque"] = float(b["max_torque"]) * torque
	var top := perf_value("engine", "top", level("engine")) * perf_value("turbo", "top", level("turbo")) * perf_value("transmission", "top", level("transmission"))
	p["top_speed"] = float(b["top_speed"]) * top * (1.0 - 0.25 * clampf(engine_damage, 0.0, 1.0))
	# längere Übersetzung für höhere Endgeschwindigkeit
	p["final_drive"] = float(b["final_drive"]) / sqrt(perf_value("transmission", "top", level("transmission")))
	p["shift_time"] = float(b["shift_time"]) * perf_value("transmission", "shift", level("transmission"))
	p["brake_force"] = float(b["brake_force"]) * perf_value("brakes", "force", level("brakes"))
	var sus := level("suspension")
	p["anti_roll"] = float(b["anti_roll"]) * perf_value("suspension", "roll", sus)
	p["spring_k"] = float(b["spring_k"]) * perf_value("suspension", "spring", sus)
	p["damper"] = float(b["damper"]) * perf_value("suspension", "spring", sus) * 1.05
	p["steer_speed"] = float(b["steer_speed"]) * perf_value("suspension", "steer", sus)
	p["drop"] = perf_value("suspension", "drop", sus)
	p["stability"] = perf_value("suspension", "stability", sus)
	var grip := perf_value("tires", "grip", level("tires"))
	p["tire_grip"] = float(b["tire_grip"]) * grip
	p["tire_grip_long"] = float(b["tire_grip_long"]) * grip
	p["mass"] = float(b["mass"]) * perf_value("armor", "mass", level("armor"))
	p["protect"] = perf_value("armor", "protect", level("armor"))
	var down := float(b["downforce"])
	match spoiler:
		1:
			down += 0.06
		2:
			down += 0.1
		3:
			down += 0.28
		4:
			down += 0.08
	if front == 2:
		down += 0.1
	if rear == 2:
		down += 0.08
	p["downforce"] = down
	# Achsgeometrie verzogen bei starkem Seitenschaden: Auto zieht leicht
	p["pull"] = (float(damage["left"]) - float(damage["right"])) * 0.035
	return p


## Werte 0..100 für die Anzeige (+ Klartext). Ohne Schaden (Werkstatt-Vorschau zeigt Teile).
func stats(with_damage := false) -> Dictionary:
	var saved_e := engine_damage
	if not with_damage:
		engine_damage = 0.0
	var p := physics()
	engine_damage = saved_e
	var top_kmh := float(p["top_speed"]) * 3.6
	var t100 := accel_time(p)
	var decel := minf(float(p["brake_force"]) / float(p["mass"]), float(p["tire_grip_long"]) * 9.81)
	var handling := (float(p["tire_grip"]) - 1.0) * 95.0 + float(p["stability"]) * 18.0 + (float(p["steer_speed"]) - 2.8) * 6.0 \
			+ (float(p["downforce"]) - 0.3) * 30.0 + (float(p["anti_roll"]) / float(p["mass"]) - 10.0) * 0.9
	var robust := float(BASE[kind]["robust"]) + float(p["protect"]) * 62.0
	return {
		"speed": clampf((top_kmh - 100.0) / 280.0 * 100.0, 3.0, 100.0),
		"accel": clampf((15.0 - t100) / 12.5 * 100.0, 3.0, 100.0),
		"handling": clampf(handling, 3.0, 100.0),
		"brakes": clampf((decel - 7.0) / 11.0 * 100.0, 3.0, 100.0),
		"robust": clampf(robust, 3.0, 100.0),
		"top_kmh": top_kmh, "t100": t100,
	}


const STAT_NAMES := {"speed": "Höchstgeschwindigkeit", "accel": "Beschleunigung", "handling": "Handling", "brakes": "Bremsen", "robust": "Robustheit"}
const STAT_ORDER: Array[String] = ["speed", "accel", "handling", "brakes", "robust"]


## Vereinfachte Längsdynamik (gleiche Drehmomentkurve, Gänge, Schaltzeit, Luftwiderstand) -> 0-100 km/h in s.
static func accel_time(p: Dictionary) -> float:
	var mass := float(p["mass"])
	var gears: Array = p["gear_ratios"]
	var fd := float(p["final_drive"])
	var wheel_r := float(p.get("wheel_r", 0.36))
	var v := 0.0
	var t := 0.0
	var g := 0
	var shift := 0.0
	var grip_f := float(p["tire_grip_long"]) * mass * 9.81 * 0.55
	while v < 27.78 and t < 30.0:
		var dt := 0.02
		t += dt
		if shift > 0.0:
			shift -= dt
			v -= (v * v * 0.42 / mass) * dt
			continue
		var ratio := float(gears[g]) * fd
		var rpm := maxf(v / wheel_r * 60.0 / TAU * ratio, 850.0 + 2600.0 if g == 0 else 850.0)
		if rpm > 5900.0 and g < gears.size() - 1:
			g += 1
			shift = float(p["shift_time"])
			continue
		var x := clampf(rpm / 6800.0, 0.0, 1.0)
		var torque := float(p["max_torque"]) * (0.62 + 0.38 * sin(clampf(x * 1.25, 0.0, 1.0) * PI * 0.92))
		var f := minf(torque * ratio * 0.9 / wheel_r, grip_f)
		v += (f - v * v * 0.42) / mass * dt
	return t


# ============================================================================================
# Preise
# ============================================================================================

## Gesamtschaden 0..1 (Durchschnitt der Zonen, abgefallene Teile zählen mit)
func damage_total() -> float:
	var s := 0.0
	for z in ZONES:
		s += float(damage[z])
	return clampf(s / 4.0 + lost_parts.size() * 0.04 + engine_damage * 0.2, 0.0, 1.0)


func is_damaged() -> bool:
	return damage_total() > 0.005 or not lost_parts.is_empty()


func repair_cost() -> int:
	if not is_damaged():
		return 0
	var base := {"compact": 30000, "sports": 52000, "super": 80000, "pickup": 42000, "family": 36000}[kind] as int
	var cost := float(base) * damage_total() + lost_parts.size() * 4500.0 + engine_damage * float(base) * 0.4
	return int(maxf(round(cost / 500.0) * 500.0, 2500.0))


func repair() -> void:
	for z in ZONES:
		damage[z] = 0.0
	engine_damage = 0.0
	lost_parts.clear()


# ============================================================================================
# Speichern
# ============================================================================================

func to_dict() -> Dictionary:
	return {
		"kind": kind, "perf": perf.duplicate(), "paint": paint.to_html(false), "paint2": paint2.to_html(false), "finish": finish,
		"rims": rims, "rim_color": rim_color, "hood": hood, "front": front, "rear": rear, "spoiler": spoiler, "skirts": skirts,
		"interior_color": interior_color, "interior_mat": interior_mat, "interior_style": interior_style,
		"headlight": headlight, "neon": neon, "tint": tint, "caliper": caliper, "plate": plate,
		"damage": damage.duplicate(), "engine_damage": engine_damage, "lost_parts": Array(lost_parts),
	}


static func from_dict(d: Dictionary) -> CarTuning:
	var t := CarTuning.new()
	t._apply_dict(d)
	return t


func _apply_dict(d: Dictionary) -> void:
	var k := str(d.get("kind", kind))
	kind = k if BASE.has(k) else "compact"
	var pf: Variant = d.get("perf", {})
	for part in PERF_ORDER:
		perf[part] = 0
		if pf is Dictionary:
			perf[part] = clampi(int((pf as Dictionary).get(part, 0)), 0, max_level(part))
	var pc := str(d.get("paint", ""))
	if Color.html_is_valid(pc):
		paint = Color.html(pc)
	var pc2 := str(d.get("paint2", ""))
	if Color.html_is_valid(pc2):
		paint2 = Color.html(pc2)
	var fin := str(d.get("finish", "gloss"))
	finish = "gloss"
	for f in FINISHES:
		if f[0] == fin:
			finish = fin
	rims = clampi(int(d.get("rims", 0)), 0, RIMS.size() - 1)
	rim_color = clampi(int(d.get("rim_color", 0)), 0, RIM_COLORS.size() - 1)
	hood = clampi(int(d.get("hood", 0)), 0, HOODS.size() - 1)
	front = clampi(int(d.get("front", 0)), 0, FRONTS.size() - 1)
	rear = clampi(int(d.get("rear", 0)), 0, REARS.size() - 1)
	spoiler = clampi(int(d.get("spoiler", 0)), 0, SPOILERS.size() - 1)
	skirts = clampi(int(d.get("skirts", 0)), 0, SKIRTS.size() - 1)
	interior_color = clampi(int(d.get("interior_color", 0)), 0, INTERIOR_COLORS.size() - 1)
	interior_mat = clampi(int(d.get("interior_mat", 0)), 0, INTERIOR_MATS.size() - 1)
	interior_style = clampi(int(d.get("interior_style", 0)), 0, INTERIOR_STYLES.size() - 1)
	headlight = clampi(int(d.get("headlight", 0)), 0, HEADLIGHTS.size() - 1)
	neon = clampi(int(d.get("neon", -1)), -1, NEONS.size() - 1)
	tint = clampi(int(d.get("tint", 0)), 0, TINTS.size() - 1)
	caliper = clampi(int(d.get("caliper", 0)), 0, CALIPERS.size() - 1)
	plate = str(d.get("plate", plate))
	var dm: Variant = d.get("damage", {})
	for z in ZONES:
		damage[z] = clampf(float((dm as Dictionary).get(z, 0.0)) if dm is Dictionary else 0.0, 0.0, 1.0)
	engine_damage = clampf(float(d.get("engine_damage", 0.0)), 0.0, 1.0)
	lost_parts.clear()
	var lp: Variant = d.get("lost_parts", [])
	if lp is Array:
		for n in lp:
			if DETACHABLE.has(str(n)):
				lost_parts.append(str(n))


# ============================================================================================
# Anzeige-Hilfen
# ============================================================================================

func finish_name() -> String:
	for f in FINISHES:
		if f[0] == finish:
			return f[1]
	return "Glanz"


func paint_name() -> String:
	return color_name(paint)


static func color_name(c: Color) -> String:
	var best := ""
	var best_d := INF
	for p in PALETTE:
		var pc: Color = p[1]
		var d := Vector3(pc.r - c.r, pc.g - c.g, pc.b - c.b).length()
		if d < best_d:
			best_d = d
			best = p[0]
	return best if best_d < 0.03 else "Eigene Farbe"


func headlight_color() -> Color:
	return HEADLIGHTS[headlight][1]


func neon_color() -> Color:
	return NEONS[neon][1] if neon >= 0 else Color.BLACK


func rim_rgb() -> Color:
	return RIM_COLORS[rim_color][1]


func rim_finish() -> int:
	return int(RIM_COLORS[rim_color][2])


func interior_rgb() -> Color:
	return INTERIOR_COLORS[interior_color][1]


func caliper_rgb() -> Color:
	if caliper == 0 and level("brakes") >= 2:
		return Color(0.8, 0.07, 0.06)    # Rennbremsen: rote Sättel ab Werk
	return CALIPERS[caliper][1]


func tint_amount() -> float:
	return float(TINTS[tint][1])
