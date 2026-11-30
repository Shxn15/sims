class_name Jobs
extends RefCounted
## Jobangebote für die Job-App des Smartphones.

const FASTFOOD := "fastfood"

const LIST: Array[Dictionary] = [
	{
		"id": "fastfood", "title": "Servicekraft", "company": "Sonnen-Burger",
		"place": "Parkring / Ecke Südstraße", "hours": "Rund um die Uhr geöffnet",
		"pay": "Rechnung + Trinkgeld der Gäste (bar am Tisch)",
		"desc": "Bestellungen an der Kasse aufnehmen, Getränke zapfen, Burger belegen, Pommes frittieren, Eis zubereiten und alles auf dem Tablett zum Tisch bringen.",
		"open": true, "color": Color(0.95, 0.42, 0.22),
	},
	{
		"id": "supermarket", "title": "Kassierer/in", "company": "Supermarkt Sonnental",
		"place": "Innenstadt, Lindenallee", "hours": "8 – 20 Uhr", "pay": "-",
		"desc": "Waren scannen, Regale einräumen. Diese Stelle ist bald verfügbar.",
		"open": false, "color": Color(0.3, 0.62, 0.45),
	},
	{
		"id": "cafe", "title": "Barista", "company": "Café Sonne",
		"place": "Innenstadt", "hours": "7 – 18 Uhr", "pay": "-",
		"desc": "Kaffee kochen, Kuchen verkaufen. Diese Stelle ist bald verfügbar.",
		"open": false, "color": Color(0.62, 0.42, 0.3),
	},
]


static func get_job(id: String) -> Dictionary:
	for j in LIST:
		if j["id"] == id:
			return j
	return {}


static func title(id: String) -> String:
	var j := get_job(id)
	if j.is_empty():
		return "Kein Job"
	return "%s bei %s" % [j["title"], j["company"]]
