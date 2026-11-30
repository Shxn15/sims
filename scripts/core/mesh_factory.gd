class_name MeshFactory
extends RefCounted
## Prozedurale Mesh-Erzeugung für den Cartoon-Look (runde, weiche Formen).
##
## Konvention: Godot rendert Dreiecke im Uhrzeigersinn (von außen gesehen) als Vorderseite.
## Alle parametrischen Flächen hier sind so aufgebaut, dass  dP/du x dP/dv  nach AUSSEN zeigt
## (u läuft um das Objekt herum, v von oben nach unten).


## Baut ein Mesh aus einer parametrischen Fläche f(u, v) -> Vector3, u,v in [0, 1].
## Normalen werden numerisch über die Tangenten bestimmt (funktioniert auch für verformte Flächen).
static func param_surface(f: Callable, nu: int, nv: int, color_f: Callable = Callable()) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var use_colors := color_f.is_valid()
	var e := 0.0015
	for iv in range(nv + 1):
		var v := float(iv) / nv
		for iu in range(nu + 1):
			var u := float(iu) / nu
			var p: Vector3 = f.call(u, v)
			# An den Polen (v = 0 / 1) Tangenten knapp daneben auswerten.
			var vn := clampf(v, e * 2.0, 1.0 - e * 2.0)
			var tu: Vector3 = f.call(u + e, vn) - f.call(u - e, vn)
			var tv: Vector3 = f.call(u, vn + e) - f.call(u, vn - e)
			var n := tu.cross(tv)
			if n.length_squared() < 1e-14:
				n = Vector3.UP if v < 0.5 else Vector3.DOWN
			verts.append(p)
			normals.append(n.normalized())
			uvs.append(Vector2(u, v))
			if use_colors:
				colors.append(color_f.call(u, v, p))
	var indices := PackedInt32Array()
	var row := nu + 1
	for iv in range(nv):
		for iu in range(nu):
			var i00 := iv * row + iu
			var i10 := i00 + 1
			var i01 := i00 + row
			var i11 := i01 + 1
			indices.append_array([i00, i01, i11, i00, i11, i10])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	if use_colors:
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Punkt auf der Einheitskugel: u = Winkel um Y (0 = +X, 0.25 = +Z/hinten, 0.75 = -Z/vorne),
## v = 0 oben (Nordpol) bis 1 unten.
static func sphere_dir(u: float, v: float) -> Vector3:
	var th := u * TAU
	var ph := v * PI
	return Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))


## Ellipsoid um den Ursprung. v_end < 1 schneidet unten ab (offene Kappe).
static func ellipsoid(radii: Vector3, nu := 24, nv := 16, v_end := 1.0) -> ArrayMesh:
	var f := func(u: float, v: float) -> Vector3:
		return sphere_dir(u, v * v_end) * radii
	return param_surface(f, nu, nv)


## Verformte Kugel (Baumkronen, Büsche, Steine). Radius wird mit 3D-Rauschen moduliert.
static func blob(radius: float, noise_amp: float, noise_seed: int, squash := Vector3.ONE, nu := 28, nv := 18, frequency := 1.6) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.frequency = frequency
	noise.fractal_octaves = 3
	var f := func(u: float, v: float) -> Vector3:
		var d := sphere_dir(u, v)
		var r := radius * (1.0 + noise_amp * noise.get_noise_3dv(d * 1.0))
		return d * r * squash
	return param_surface(f, nu, nv)


## Haar-Kappe: Teil eines Ellipsoids, dessen unterer Rand einer Haarlinie folgt.
## hairline(dir_xz: Vector2) -> Polwinkel (Radiant) des Randes; dir_xz.y = -1 ist vorne (Stirn).
## tuft(u, v) -> radialer Zusatz (für Strähnen/Wellen).
static func hair_cap(radii: Vector3, hairline: Callable, tuft: Callable, nu := 40, nv := 14) -> ArrayMesh:
	var f := func(u: float, v: float) -> Vector3:
		var th := u * TAU
		var dir_xz := Vector2(cos(th), sin(th))
		var ph_end: float = hairline.call(dir_xz)
		var ph := v * ph_end
		var d := Vector3(sin(ph) * cos(th), cos(ph), sin(ph) * sin(th))
		var extra: float = tuft.call(u, v)
		return d * radii * (1.0 + extra)
	return param_surface(f, nu, nv)


## Catmull-Rom-Unterteilung eines Profils (Array von Vector4: y, rx, rz, z_offset).
static func _subdivide_profile(profile: Array, times: int) -> Array:
	var p := profile
	for _t in range(times):
		var out: Array = []
		var n := p.size()
		for i in range(n - 1):
			var a: Vector4 = p[max(i - 1, 0)]
			var b: Vector4 = p[i]
			var c: Vector4 = p[i + 1]
			var d: Vector4 = p[min(i + 2, n - 1)]
			out.append(b)
			# Catmull-Rom bei t = 0.5
			out.append((b + c) * 0.5625 - (a + d) * 0.0625)
		out.append(p[n - 1])
		p = out
	return p


## Loft-Körper entlang Y: profile = Array von Vector4(y, rx, rz, z_offset), von OBEN nach UNTEN.
## power = Exponent der Superellipse (2 = Ellipse, größer = eckiger).
## cap_top / cap_bottom = Höhe der gewölbten Abschlusskappen (0 = Spitze direkt am Ring).
static func loft(profile: Array, nu := 22, power := 2.0, cap_top := 0.0, cap_bottom := 0.0, cap_seg := 5, subdivide := 1) -> ArrayMesh:
	var rings := _subdivide_profile(profile, subdivide)
	var full: Array = []
	var first: Vector4 = rings[0]
	for k in range(cap_seg, 0, -1):
		var a := float(k) / cap_seg * PI * 0.5
		full.append(Vector4(first.x + cap_top * sin(a), first.y * cos(a), first.z * cos(a), first.w))
	full.append_array(rings)
	var last: Vector4 = rings[rings.size() - 1]
	for k in range(1, cap_seg + 1):
		var a := float(k) / cap_seg * PI * 0.5
		full.append(Vector4(last.x - cap_bottom * sin(a), last.y * cos(a), last.z * cos(a), last.w))
	var count := full.size()
	var ex := 2.0 / power
	var f := func(u: float, v: float) -> Vector3:
		var t := clampf(v, 0.0, 1.0) * (count - 1)
		var i0 := clampi(int(floor(t)), 0, count - 2)
		var r: Vector4 = full[i0].lerp(full[i0 + 1], t - i0)
		# Ränder für die numerischen Tangenten linear fortsetzen
		if v < 0.0:
			r = full[0]
		elif v > 1.0:
			r = full[count - 1]
		var th := u * TAU
		var c := cos(th)
		var s := sin(th)
		var cx := signf(c) * pow(absf(c), ex)
		var sz := signf(s) * pow(absf(s), ex)
		return Vector3(r.y * cx, r.x, r.w + r.z * sz)
	return param_surface(f, nu, (count - 1) * 2)


## Gliedmaße als verjüngte Kapsel von y=0 (Gelenk oben, Radius r_top) bis y=-length (r_bottom).
## Die Halbkugeln sind exakt um die Gelenkpunkte zentriert -> nahtlose Gelenke beim Drehen.
## bulge: Muskel-Wölbung (relativ), bulge_at: Position (0..1), back_bias: Wölbung nach hinten (+Z).
static func limb(length: float, r_top: float, r_bottom: float, nu := 16, bulge := 0.0, bulge_at := 0.35, back_bias := 0.0, flat := 1.0) -> ArrayMesh:
	var mid_r := lerpf(r_top, r_bottom, bulge_at) * (1.0 + bulge)
	var profile: Array = [
		Vector4(0.0, r_top, r_top * flat, 0.0),
		Vector4(-length * bulge_at, mid_r, mid_r * flat, mid_r * back_bias),
		Vector4(-length, r_bottom, r_bottom * flat, 0.0),
	]
	return loft(profile, nu, 2.0, r_top, r_bottom, 5, 2)


## Torus-Bogen in der XY-Ebene (z.B. Mund). Bogenmitte unten (Lächeln), Öffnung nach oben.
static func torus_arc(major_r: float, minor_r: float, arc: float, nu := 14, nv := 8) -> ArrayMesh:
	var f := func(u: float, v: float) -> Vector3:
		var a := lerpf(-arc * 0.5, arc * 0.5, u)
		var b := v * TAU
		var radial := Vector3(sin(a), -cos(a), 0.0)
		var center := radial * major_r
		# Enden etwas dünner (weiche Mundwinkel)
		var taper := 0.55 + 0.45 * sin(clampf(u, 0.0, 1.0) * PI)
		return center + (radial * cos(b) + Vector3(0, 0, 1) * sin(b)) * minor_r * taper
	return param_surface(f, nu, nv)


## Zylinder/Kegelstumpf entlang Y von 0 bis height mit optional abgerundeten Kanten.
static func cylinder(r_bottom: float, r_top: float, height: float, nu := 16, round_r := 0.0) -> ArrayMesh:
	var rr := maxf(round_r, 0.001)
	var profile: Array = [
		Vector4(height, r_top - rr, r_top - rr, 0.0),
		Vector4(height - rr * 0.3, r_top - rr * 0.05, r_top - rr * 0.05, 0.0),
		Vector4(height - rr, r_top, r_top, 0.0),
		Vector4(rr, r_bottom, r_bottom, 0.0),
		Vector4(rr * 0.3, r_bottom - rr * 0.05, r_bottom - rr * 0.05, 0.0),
		Vector4(0.0, r_bottom - rr, r_bottom - rr, 0.0),
	]
	return loft(profile, nu, 2.0, 0.0, 0.0, 3, 0)


## Abgerundete Box (zentriert). radius = Kantenradius.
static func rounded_box(size: Vector3, radius: float, seg := 3) -> ArrayMesh:
	var h := size * 0.5
	var r := minf(radius, minf(h.x, minf(h.y, h.z)))
	var inner := h - Vector3(r, r, r)
	var faces := [
		[Vector3.RIGHT, Vector3.FORWARD, Vector3.UP],
		[Vector3.LEFT, Vector3.BACK, Vector3.UP],
		[Vector3.BACK, Vector3.RIGHT, Vector3.UP],
		[Vector3.FORWARD, Vector3.LEFT, Vector3.UP],
		[Vector3.UP, Vector3.RIGHT, Vector3.FORWARD],
		[Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
	]
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for face in faces:
		var n_axis: Vector3 = face[0]
		var u_axis: Vector3 = face[1]
		var v_axis: Vector3 = face[2]
		var hu: float = absf(u_axis.dot(h))
		var hv: float = absf(v_axis.dot(h))
		var hn: float = absf(n_axis.dot(h))
		var cu := _box_coords(hu, r, seg)
		var cv := _box_coords(hv, r, seg)
		var base := verts.size()
		for b in cv:
			for a in cu:
				var p: Vector3 = n_axis * hn + u_axis * a + v_axis * b
				var q := p.clamp(-inner, inner)
				var d := p - q
				var n := n_axis if d.length_squared() < 1e-12 else d.normalized()
				verts.append(q + n * r)
				normals.append(n)
				uvs.append(Vector2(a / (2.0 * hu) + 0.5, 0.5 - b / (2.0 * hv)))
		var row := cu.size()
		for j in range(cv.size() - 1):
			for i in range(row - 1):
				var i00 := base + j * row + i
				var i10 := i00 + 1
				var i01 := i00 + row
				var i11 := i01 + 1
				indices.append_array([i00, i01, i11, i00, i11, i10])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _box_coords(h: float, r: float, seg: int) -> PackedFloat32Array:
	var c := PackedFloat32Array()
	var flat := h - r
	for k in range(seg, 0, -1):
		c.append(-flat - r * tan(PI * 0.25 * k / seg))
	c.append(-flat)
	if flat > 0.0005:
		c.append(flat)
	for k in range(1, seg + 1):
		c.append(flat + r * tan(PI * 0.25 * k / seg))
	return c


## Höhenfeld-Gitter (Gelände) zentriert um den Ursprung. height_f(x, z) -> y.
## Gibt [mesh, faces] zurück; faces eignet sich direkt für ConcavePolygonShape3D.
static func terrain(size: float, cells: int, height_f: Callable) -> Array:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var step := size / cells
	var half := size * 0.5
	for iz in range(cells + 1):
		for ix in range(cells + 1):
			var x := -half + ix * step
			var z := -half + iz * step
			var y: float = height_f.call(x, z)
			var e := step * 0.5
			var dx: float = (height_f.call(x + e, z) - height_f.call(x - e, z)) / (2.0 * e)
			var dz: float = (height_f.call(x, z + e) - height_f.call(x, z - e)) / (2.0 * e)
			verts.append(Vector3(x, y, z))
			normals.append(Vector3(-dx, 1.0, -dz).normalized())
			uvs.append(Vector2(float(ix) / cells, float(iz) / cells))
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	var row := cells + 1
	for iz in range(cells):
		for ix in range(cells):
			var i00 := iz * row + ix
			var i10 := i00 + 1
			var i01 := i00 + row
			var i11 := i01 + 1
			# Von oben gesehen im Uhrzeigersinn (Oberseite = Vorderseite)
			indices.append_array([i00, i10, i11, i00, i11, i01])
			faces.append_array([verts[i00], verts[i10], verts[i11], verts[i00], verts[i11], verts[i01]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return [mesh, faces]


## Fügt mehrere Meshes (je [ArrayMesh, Transform3D]) zu einem Mesh mit einer Oberfläche zusammen.
static func merge(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for part in parts:
		var mesh: ArrayMesh = part[0]
		var xf: Transform3D = part[1]
		var arr := mesh.surface_get_arrays(0)
		var base := verts.size()
		var nb := xf.basis.inverse().transposed()
		for v in arr[Mesh.ARRAY_VERTEX]:
			verts.append(xf * v)
		for n in arr[Mesh.ARRAY_NORMAL]:
			normals.append((nb * n).normalized())
		uvs.append_array(arr[Mesh.ARRAY_TEX_UV])
		for i in arr[Mesh.ARRAY_INDEX]:
			indices.append(base + i)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## Keil/Rampe (flach schattiert): steigt entlang -Z von Höhe 0 (z = +length/2) bis height (z = -length/2).
static func wedge(width: float, length: float, height: float) -> ArrayMesh:
	var hw := width * 0.5
	var hl := length * 0.5
	var a := Vector3(-hw, 0, hl)      # vorne unten links
	var b := Vector3(hw, 0, hl)       # vorne unten rechts
	var c := Vector3(hw, 0, -hl)      # hinten unten rechts
	var d := Vector3(-hw, 0, -hl)     # hinten unten links
	var e := Vector3(hw, height, -hl) # hinten oben rechts
	var f := Vector3(-hw, height, -hl) # hinten oben links
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tris := [
		[a, f, e], [a, e, b],   # Schräge
		[d, c, e], [d, e, f],   # Rückwand
		[a, b, c], [a, c, d],   # Boden
		[b, e, c],              # rechte Seite
		[a, d, f],              # linke Seite
	]
	for t in tris:
		for v in t:
			st.set_uv(Vector2(v.x, v.z))
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Hilfsfunktion: einfaches Material.
static func material(color: Color, roughness := 0.75, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m
