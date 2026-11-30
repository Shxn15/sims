extends SceneTree
## Entwickler-Werkzeug: schreibt die erzeugte Stadtgeometrie als JSON (für tools/plot_city.py).
## Aufruf: godot --headless --path . --script res://tools/dump_city.gd -- --out=/pfad/city.json


func _init() -> void:
	var out_path := "user://city.json"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_path = arg.substr(6)
	var t0 := Time.get_ticks_msec()
	var plan := CityPlan.new()
	plan.generate()
	var t1 := Time.get_ticks_msec()
	print("Stadtplan erzeugt in %d ms" % (t1 - t0))
	var data := {"edges": [], "nodes": [], "buildings": [], "max_grade": []}
	for e in plan.net.edges:
		var pts := []
		for p in e.pts:
			pts.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)])
		var grade := 0.0
		for i in range(1, e.pts.size()):
			var dy := absf(e.pts[i].y - e.pts[i - 1].y)
			var dxz := Vector2(e.pts[i].x - e.pts[i - 1].x, e.pts[i].z - e.pts[i - 1].z).length()
			grade = maxf(grade, dy / maxf(dxz, 0.01))
		data["edges"].append({"name": e.name, "w": e.half_width, "sw": e.sidewalk, "pts": pts,
				"trim_a": e.trim_a, "trim_b": e.trim_b, "len": e.length, "grade": grade})
	for n in plan.net.nodes:
		var poly := []
		for p in n.polygon:
			poly.append([snappedf(p.x, 0.01), snappedf(p.z, 0.01)])
		var curbs := []
		for c in n.curbs:
			var cp := []
			var pts: PackedVector3Array = c[0]
			var nr: PackedVector3Array = c[1]
			var wd: PackedFloat32Array = c[2]
			for i in range(pts.size()):
				cp.append([pts[i].x, pts[i].z, nr[i].x, nr[i].z, wd[i]])
			curbs.append(cp)
		data["nodes"].append({"pos": [n.pos.x, n.pos.y, n.pos.z], "poly": poly, "curbs": curbs})
	for b in plan.buildings:
		var corners := []
		for c in plan.footprint_corners(b):
			corners.append([c.x, c.y])
		data["buildings"].append({"type": b["type"], "corners": corners, "y": b["y"]})
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("geschrieben: ", out_path)
	quit()
