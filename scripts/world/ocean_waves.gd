class_name OceanWaves
extends RefCounted
## Wellenfunktion des Meeres – identisch im Wasser-Shader (shaders/water.gdshader) und hier für die
## Bootsphysik (Auftrieb) und das Schwimmen. Summe aus vier Sinus-Wellen, die auf den Strand zulaufen.
## In Ufernähe und im Hafenbecken werden die Wellen flacher.

## [Richtung x, Richtung z, Wellenlänge (m), Amplitude (m), Geschwindigkeit (m/s)]
const WAVES := [
	[0.15, -1.0, 38.0, 0.30, 5.2],
	[-0.5, -1.0, 21.0, 0.15, 3.9],
	[0.7, -0.6, 13.0, 0.075, 3.0],
	[-0.2, -0.9, 7.5, 0.04, 2.3],
]

## Gemeinsame Zeit (vom Ocean-Knoten pro Bild fortgeschrieben und an den Shader übergeben)
static var time := 0.0


## Wellenstärke 0..1 abhängig vom Ort (flach am Strand und im Hafen).
static func amp_factor(x: float, z: float) -> float:
	var shore := smoothstep(CityLayout.SHORE_Z + 1.0, CityLayout.SHORE_Z + 45.0, z)
	var harbor := 1.0 - (1.0 - smoothstep(CityLayout.HARBOR_X1 - 10.0, CityLayout.HARBOR_X1 + 15.0, x)) * (1.0 - smoothstep(CityLayout.QUAY_Z + 70.0, CityLayout.QUAY_Z + 110.0, z)) * 0.8
	return shore * harbor * 0.85 + 0.15 * harbor


## Wasserhöhe (Welt-y) an Position x/z.
static func height(x: float, z: float) -> float:
	var amp := amp_factor(x, z)
	var h := 0.0
	for w in WAVES:
		var d := Vector2(w[0], w[1]).normalized()
		var k := TAU / float(w[2])
		var ph := k * (d.x * x + d.y * z) - k * float(w[4]) * time
		h += float(w[3]) * sin(ph)
	return CityLayout.SEA_LEVEL + h * amp


## Oberflächen-Normale (für das Kippen von Booten).
static func normal(x: float, z: float) -> Vector3:
	var amp := amp_factor(x, z)
	var dx := 0.0
	var dz := 0.0
	for w in WAVES:
		var d := Vector2(w[0], w[1]).normalized()
		var k := TAU / float(w[2])
		var ph := k * (d.x * x + d.y * z) - k * float(w[4]) * time
		var c := float(w[3]) * k * cos(ph) * amp
		dx += c * d.x
		dz += c * d.y
	return Vector3(-dx, 1.0, -dz).normalized()


## Ist hier (laut Gelände) Wasser, das tief genug zum Schwimmen/Fahren ist?
static func depth_at(plan: CityPlan, x: float, z: float) -> float:
	if plan == null:
		return 0.0
	return CityLayout.SEA_LEVEL - plan.height_at(x, z)
