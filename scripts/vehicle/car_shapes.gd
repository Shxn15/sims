class_name CarShapes
extends RefCounted
## Formdaten der Autotypen für den Karosserie-Generator (CarBodyGen).
##
## Die Karosserie entsteht aus Querschnitten entlang der Längsachse (vorne = -Z):
##  - Unterbau: Oberkante "top", Unterkante "bot", halbe Breite "hw", Wölbung "crown" (negativ = Kotflügel
##    höher als die Haubenmitte) – jeweils Stützstellen [z, Wert], weich interpoliert.
##  - Radläufe werden automatisch aus den Radpositionen ausgeschnitten (und leicht ausgestellt: "flare").
##  - Kabine ("cab"): Scheibenfuß vorne z0, Dachbeginn z1, Dachende z2, Fuß der Heckscheibe z3,
##    Dachhöhe "roof", halbe Dachbreite "rw" (Stützstellen), Eckradius "rr".
##  - Seitenfenster "windows" und schwarze Säulen "trims" als z-Bereiche, Türen als z-Bereiche je Seite.
##  - Haube, Kofferraum/Heckklappe/Ladeklappe, Stoßstangen (z-Grenze und Höhe).

const PROFILES := {
	# ------------------------------------------------------------------------------------------
	# Kleinwagen: runder, freundlicher Fünftürer-Look (Schrägheck mit Heckklappe)
	# ------------------------------------------------------------------------------------------
	"compact": {
		"len": [-2.02, 2.02],
		"top": [[-2.02, 0.6], [-1.99, 0.71], [-1.93, 0.79], [-1.78, 0.85], [-1.4, 0.9], [-0.95, 0.97], [-0.7, 1.0], [0.4, 1.02],
			[1.6, 1.04], [1.84, 1.03], [1.96, 0.98], [2.02, 0.84]],
		"bot": [[-2.02, 0.42], [-1.97, 0.31], [-1.86, 0.25], [1.84, 0.25], [1.96, 0.3], [2.02, 0.44]],
		"hw": [[-2.02, 0.68], [-1.98, 0.77], [-1.9, 0.83], [-1.72, 0.87], [-1.3, 0.885], [1.3, 0.885], [1.74, 0.87], [1.93, 0.83],
			[2.0, 0.77], [2.02, 0.7]],
		"crown": [[-2.0, 0.03], [-1.3, 0.0], [-0.95, 0.03], [1.8, 0.04]],
		"rocker_y": 0.34, "line_y": 0.6, "flare": 0.022, "arch_extra": 0.08,
		"cab": {"z": [-0.92, -0.2, 1.46, 1.84], "roof": [[-0.2, 1.6], [0.5, 1.62], [1.46, 1.58]], "rw": [[-0.2, 0.66], [1.46, 0.63]],
			"rr": 0.11, "crown": 0.035, "inset": 0.035, "ws_pow": 0.85, "rear_pow": 0.9},
		"windows": [[-0.95, 0.5], [0.58, 1.1]], "trims": [[0.5, 0.58]],
		"doors": [[-0.62, 0.5]],
		"hood": [-1.82, -0.92],
		"trunk": "hatch",
		"bumper_f": [-1.86, 0.6], "bumper_r": [1.87, 0.6],
		"floor_y": 0.3, "dash_z": -0.62, "seat_rows": [0.24, 0.98], "cladding": false,
	},
	# ------------------------------------------------------------------------------------------
	# Sportwagen: geschwungenes GT-Coupé mit langer Haube, ausgestellten Kotflügeln und Fließheck
	# ------------------------------------------------------------------------------------------
	"sports": {
		"len": [-2.27, 2.27],
		"top": [[-2.27, 0.46], [-2.23, 0.56], [-2.14, 0.64], [-1.85, 0.7], [-1.4, 0.73], [-0.62, 0.8], [0.3, 0.84], [1.3, 0.88],
			[1.95, 0.9], [2.15, 0.86], [2.27, 0.74]],
		"bot": [[-2.27, 0.3], [-2.2, 0.19], [-2.05, 0.16], [2.02, 0.17], [2.2, 0.24], [2.27, 0.36]],
		"hw": [[-2.27, 0.76], [-2.22, 0.86], [-2.05, 0.93], [-1.4, 0.985], [-0.75, 0.94], [0.15, 0.93], [1.3, 0.99], [1.95, 0.96],
			[2.2, 0.88], [2.27, 0.8]],
		"crown": [[-2.2, -0.01], [-1.4, -0.085], [-0.8, -0.02], [0.2, 0.0], [1.36, -0.06], [2.1, 0.0]],
		"rocker_y": 0.24, "line_y": 0.5, "flare": 0.035, "arch_extra": 0.07,
		"cab": {"z": [-0.64, 0.08, 0.62, 1.98], "roof": [[0.08, 1.23], [0.35, 1.245], [0.62, 1.23]], "rw": [[0.08, 0.6], [0.62, 0.58]],
			"rr": 0.09, "crown": 0.03, "inset": 0.06, "ws_pow": 0.8, "rear_pow": 0.62},
		"windows": [[-0.66, 0.7], [0.7, 1.05]], "trims": [[0.68, 0.71]],
		"doors": [[-0.6, 0.68]],
		"hood": [-2.12, -0.64],
		"trunk": "deck", "deck_z": 1.98,
		"bumper_f": [-2.1, 0.46], "bumper_r": [2.12, 0.55],
		"floor_y": 0.2, "dash_z": -0.4, "seat_rows": [0.34], "cladding": false,
	},
	# ------------------------------------------------------------------------------------------
	# Supersportwagen: flacher Keil mit Mittelmotor, kantige Lufteinlässe, Scherentüren
	# ------------------------------------------------------------------------------------------
	"super": {
		"len": [-2.32, 2.3],
		"top": [[-2.32, 0.4], [-2.27, 0.5], [-2.05, 0.58], [-1.42, 0.66], [-0.98, 0.7], [-0.5, 0.74], [0.6, 0.86], [1.4, 0.92],
			[2.0, 0.9], [2.2, 0.86], [2.3, 0.76]],
		"bot": [[-2.32, 0.22], [-2.22, 0.14], [2.12, 0.15], [2.3, 0.28]],
		"hw": [[-2.32, 0.8], [-2.25, 0.9], [-1.95, 0.97], [-1.42, 1.0], [-0.7, 0.96], [0.4, 0.97], [1.38, 1.04], [2.05, 1.01],
			[2.26, 0.95], [2.3, 0.9]],
		"crown": [[-2.2, -0.01], [-1.42, -0.1], [-0.8, -0.02], [0.6, 0.0], [1.38, -0.05], [2.2, 0.0]],
		"rocker_y": 0.22, "line_y": 0.46, "flare": 0.03, "arch_extra": 0.07, "sharp": true,
		"cab": {"z": [-1.0, 0.12, 0.56, 2.08], "roof": [[0.12, 1.15], [0.34, 1.16], [0.56, 1.15]], "rw": [[0.12, 0.6], [0.56, 0.62]],
			"rr": 0.06, "crown": 0.02, "inset": 0.07, "ws_pow": 0.95, "rear_pow": 0.85},
		"windows": [[-1.02, 0.62]], "trims": [],
		"doors": [[-0.78, 0.62]], "door_type": "scissor",
		"hood": [-2.15, -1.0],
		"trunk": "hatch",
		"bumper_f": [-2.14, 0.4], "bumper_r": [2.14, 0.6],
		"floor_y": 0.18, "dash_z": -0.62, "seat_rows": [0.3], "cladding": false,
	},
	# ------------------------------------------------------------------------------------------
	# Pickup-Truck: großer US-Pickup mit hoher Haube, Doppelkabine, Ladefläche und Chrom
	# ------------------------------------------------------------------------------------------
	"pickup": {
		"len": [-2.9, 2.9],
		"top": [[-2.9, 1.0], [-2.87, 1.17], [-2.78, 1.27], [-2.4, 1.31], [-1.6, 1.36], [-1.22, 1.4], [0.9, 1.42], [2.86, 1.4], [2.9, 1.36]],
		"bot": [[-2.9, 0.62], [-2.84, 0.52], [-2.6, 0.5], [2.6, 0.52], [2.84, 0.55], [2.9, 0.64]],
		"hw": [[-2.9, 0.92], [-2.86, 0.98], [-2.7, 1.01], [2.82, 1.01], [2.9, 0.99]],
		"crown": [[-2.8, 0.05], [-1.3, 0.03], [-1.1, 0.02], [2.9, 0.01]],
		"rocker_y": 0.62, "line_y": 1.0, "flare": 0.05, "arch_extra": 0.1,
		"cab": {"z": [-1.24, -0.78, 0.86, 0.96], "roof": [[-0.78, 2.0], [0.0, 2.02], [0.86, 2.0]], "rw": [[-0.78, 0.86], [0.86, 0.87]],
			"rr": 0.12, "crown": 0.03, "inset": 0.05, "ws_pow": 0.92, "rear_pow": 1.0},
		"windows": [[-1.25, -0.11], [-0.04, 0.84]], "trims": [[-0.11, -0.04], [0.84, 0.96]],
		"doors": [[-1.12, -0.08], [-0.06, 0.92]],
		"hood": [-2.74, -1.24],
		"trunk": "tailgate", "bed": [1.02, 2.82], "bed_floor": 0.98,
		"bumper_f": [-2.76, 0.86], "bumper_r": [2.82, 0.84], "chrome_bumpers": true,
		"floor_y": 0.68, "dash_z": -1.0, "seat_rows": [-0.42, 0.5], "cladding": false,
	},
	# ------------------------------------------------------------------------------------------
	# Familienvan: hoher Van mit großer Glasfläche, vier Türen, Heckklappe und Dachreling
	# ------------------------------------------------------------------------------------------
	"family": {
		"len": [-2.47, 2.47],
		"top": [[-2.47, 0.72], [-2.43, 0.84], [-2.32, 0.93], [-2.05, 1.01], [-1.7, 1.08], [-1.4, 1.13], [2.2, 1.16], [2.4, 1.14],
			[2.47, 1.02]],
		"bot": [[-2.47, 0.46], [-2.4, 0.36], [-2.2, 0.33], [2.2, 0.34], [2.4, 0.38], [2.47, 0.48]],
		"hw": [[-2.47, 0.8], [-2.42, 0.88], [-2.25, 0.93], [-1.8, 0.96], [2.2, 0.96], [2.42, 0.92], [2.47, 0.86]],
		"crown": [[-2.4, 0.04], [-1.5, 0.03], [2.4, 0.03]],
		"rocker_y": 0.45, "line_y": 0.75, "flare": 0.02, "arch_extra": 0.09,
		"cab": {"z": [-1.48, -0.7, 2.24, 2.4], "roof": [[-0.7, 1.86], [0.8, 1.9], [2.24, 1.86]], "rw": [[-0.7, 0.8], [2.24, 0.8]],
			"rr": 0.13, "crown": 0.035, "inset": 0.04, "ws_pow": 0.82, "rear_pow": 1.0},
		"windows": [[-1.5, -0.31], [-0.22, 0.88], [0.98, 2.02]], "trims": [[-0.31, -0.22], [0.88, 0.98]],
		"doors": [[-1.38, -0.3], [-0.24, 0.88]],
		"hood": [-2.3, -1.48],
		"trunk": "hatch",
		"bumper_f": [-2.32, 0.66], "bumper_r": [2.38, 0.68],
		"floor_y": 0.42, "dash_z": -1.1, "seat_rows": [-0.52, 0.62], "cladding": true,
	},
}


## Weich interpolierte Kurve aus Stützstellen [[z, Wert], ...] (monotone kubische Hermite-Spline).
static func curve(pts: Array, z: float) -> float:
	var n := pts.size()
	if n == 0:
		return 0.0
	if z <= float(pts[0][0]):
		return float(pts[0][1])
	if z >= float(pts[n - 1][0]):
		return float(pts[n - 1][1])
	var i := 0
	while i < n - 2 and z > float(pts[i + 1][0]):
		i += 1
	var x0 := float(pts[i][0])
	var x1 := float(pts[i + 1][0])
	var y0 := float(pts[i][1])
	var y1 := float(pts[i + 1][1])
	var h := x1 - x0
	var t := (z - x0) / h
	var d := (y1 - y0) / h
	var m0 := _tangent(pts, i, d)
	var m1 := _tangent(pts, i + 1, d)
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * y0 + (t3 - 2.0 * t2 + t) * h * m0 + (-2.0 * t3 + 3.0 * t2) * y1 + (t3 - t2) * h * m1


static func _tangent(pts: Array, i: int, _d: float) -> float:
	var n := pts.size()
	var dl := 0.0
	var dr := 0.0
	var has_l := i > 0
	var has_r := i < n - 1
	if has_l:
		dl = (float(pts[i][1]) - float(pts[i - 1][1])) / (float(pts[i][0]) - float(pts[i - 1][0]))
	if has_r:
		dr = (float(pts[i + 1][1]) - float(pts[i][1])) / (float(pts[i + 1][0]) - float(pts[i][0]))
	if not has_l:
		return dr
	if not has_r:
		return dl
	if dl * dr <= 0.0:
		return 0.0
	# harmonisches Mittel (Fritsch-Carlson) -> kein Überschwingen
	return 2.0 * dl * dr / (dl + dr)
