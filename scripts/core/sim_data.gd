class_name SimData
extends RefCounted
## Daten einer spielbaren Figur des Haushalts: Name, Aussehen, Kontostand, Job, Position.
## Wird im Spielstand gespeichert (to_dict / from_dict).

var id := 0
var sim_name := "Sim"
var appearance: Dictionary = {}
var money := 25000                  ## Kontostand in Cent
var job := ""                       ## "" = arbeitslos, "fastfood" = Sonnen-Burger
var job_day := 0                    ## Spieltag, an dem der Job angenommen wurde
var shifts := 0                     ## abgeschlossene Schichten
var earned := 0                     ## insgesamt im Job verdient (Cent)
var orders_served := 0
var has_pos := false
var pos := Vector3.ZERO
var yaw := 0.0


static func create(n: String, app: Dictionary) -> SimData:
	var s := SimData.new()
	s.sim_name = n
	s.appearance = Appearance.sanitize(app)
	return s


func to_dict() -> Dictionary:
	return {
		"id": id, "name": sim_name, "appearance": Appearance.to_save(appearance),
		"money": money, "job": job, "job_day": job_day, "shifts": shifts, "earned": earned,
		"orders_served": orders_served,
		"has_pos": has_pos, "pos": [pos.x, pos.y, pos.z], "yaw": yaw,
	}


static func from_dict(d: Dictionary) -> SimData:
	var s := SimData.new()
	s.id = int(d.get("id", 0))
	s.sim_name = str(d.get("name", "Sim")).strip_edges()
	if s.sim_name == "":
		s.sim_name = "Sim"
	var app: Variant = d.get("appearance", {})
	s.appearance = Appearance.sanitize(app if app is Dictionary else {})
	s.money = int(d.get("money", 25000))
	s.job = str(d.get("job", ""))
	s.job_day = int(d.get("job_day", 0))
	s.shifts = int(d.get("shifts", 0))
	s.earned = int(d.get("earned", 0))
	s.orders_served = int(d.get("orders_served", 0))
	s.has_pos = bool(d.get("has_pos", false))
	var p: Variant = d.get("pos", [0, 0, 0])
	if p is Array and (p as Array).size() == 3:
		s.pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
	else:
		s.has_pos = false
	s.yaw = float(d.get("yaw", 0.0))
	return s


func add_money(cents: int) -> void:
	money += cents


func money_text() -> String:
	return format_money(money)


func job_title() -> String:
	return Jobs.title(job) if job != "" else "Kein Job"


## 123456 -> "1.234,56 €"
static func format_money(cents: int) -> String:
	var neg := cents < 0
	var c := absi(cents)
	var euros := c / 100
	var rest := c % 100
	var digits := str(euros)
	var grouped := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		grouped = digits[i] + grouped
		count += 1
		if count % 3 == 0 and i > 0:
			grouped = "." + grouped
	return "%s%s,%02d €" % ["-" if neg else "", grouped, rest]
