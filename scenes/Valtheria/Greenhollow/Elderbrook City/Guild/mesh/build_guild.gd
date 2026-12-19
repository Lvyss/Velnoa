@tool
extends EditorScript
## build_guild.gd - Builder Adventurers Guild (Godot 4.x)
## Output: 3 file .res polos (1 surface) + guild_scene.tscn

const OUT := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Guild/"
const PREFIX := "guild_"

var st: SurfaceTool
var tris := 0
var total_tris := 0
var root: Node3D
var place_xf: Transform3D = Transform3D.IDENTITY


# ============================================================
#  ENTRY POINT
# ============================================================
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var m := {}
	m["structure"] = build_structure()
	m["roof"] = build_roof()
	m["furniture"] = build_furniture()
	m["armor"] = build_armor()
	build_scene(m)
	print("== SELESAI. Total %d segitiga ==" % total_tris)
	get_editor_interface().get_resource_filesystem().scan()


# ============================================================
#  PRIMITIF GEOMETRI
# ============================================================
func _begin() -> void:
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	tris = 0
	place_xf = Transform3D.IDENTITY


func _save(fname: String) -> Mesh:
	place_xf = Transform3D.IDENTITY
	var mesh: Mesh = st.commit()
	var path := OUT + PREFIX + fname + ".res"
	var err := ResourceSaver.save(mesh, path)
	if err != OK:
		push_error("Gagal menyimpan %s (error %d)" % [path, err])
	print("%s : %d segitiga" % [PREFIX + fname + ".res", tris])
	total_tris += tris
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)


func _place(pos: Vector3, rot_deg: float = 0.0) -> void:
	place_xf = Transform3D(Basis(Vector3.UP, deg_to_rad(rot_deg)), pos)


func _reset_place() -> void:
	place_xf = Transform3D.IDENTITY


func _uv(p: Vector3, n: Vector3) -> Vector2:
	var a := n.abs()
	if a.y >= a.x and a.y >= a.z:
		return Vector2(p.x, p.z) * 0.25
	if a.x >= a.z:
		return Vector2(p.z, -p.y) * 0.25
	return Vector2(p.x, -p.y) * 0.25


func _face(pts: Array, cen: Vector3) -> void:
	var wpts: Array = []
	var wfc := Vector3.ZERO
	for p in pts:
		var wp: Vector3 = place_xf * (p as Vector3)
		wpts.append(wp)
		wfc += wp
	wfc /= float(wpts.size())
	var wcen: Vector3 = place_xf * cen

	var cr: Vector3 = (wpts[1] - wpts[0]).cross(wpts[2] - wpts[0])
	var nrm: Vector3 = cr.normalized()
	if nrm.dot(wfc - wcen) < 0.0:
		nrm = -nrm

	var order: Array = wpts.duplicate()
	if cr.dot(nrm) > 0.0:
		order.reverse()

	for i in range(1, order.size() - 1):
		var tri: Array = [order[0], order[i], order[i + 1]]
		for p in tri:
			var v: Vector3 = p
			st.set_normal(nrm)
			st.set_uv(_uv(v, nrm))
			st.add_vertex(v)
		tris += 1


func prism(ring: Array, dir: Vector3) -> void:
	var n := ring.size()
	var top: Array = []
	var cen := Vector3.ZERO
	for p in ring:
		var pv: Vector3 = p as Vector3
		top.append(pv + dir)
		cen += pv + (pv + dir)
	cen /= float(n * 2)
	_face(ring, cen)
	_face(top, cen)
	for i in n:
		_face([ring[i], ring[(i + 1) % n], top[(i + 1) % n], top[i]], cen)


func obox(xf: Transform3D, s: Vector3) -> void:
	var h := s / 2.0
	var ring: Array = []
	for c in [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]:
		ring.append(xf * (c as Vector3))
	prism(ring, xf.basis * Vector3(0.0, s.y, 0.0))


func boxb(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var a := Vector3(minf(x0, x1), minf(y0, y1), minf(z0, z1))
	var b := Vector3(maxf(x0, x1), maxf(y0, y1), maxf(z0, z1))
	obox(Transform3D(Basis.IDENTITY, (a + b) / 2.0), b - a)


func epris(c: Vector3, rx: float, rz: float, h: float, n: int = 32) -> void:
	var ring: Array = []
	for i in n:
		var a := TAU * float(i) / float(n)
		ring.append(c + Vector3(rx * cos(a), 0.0, rz * sin(a)))
	prism(ring, Vector3(0.0, h, 0.0))


func vcone(cx: float, cz: float, y0: float, y1: float, r0: float, r1: float, n: int = 12) -> void:
	var y_lo: float = minf(y0, y1)
	var y_hi: float = maxf(y0, y1)
	var r_lo: float = r0 if y0 <= y1 else r1
	var r_hi: float = r1 if y0 <= y1 else r0
	var cen: Vector3 = Vector3(cx, (y_lo + y_hi) * 0.5, cz)
	var ring0: Array = []
	var ring1: Array = []
	for i in n:
		var a := TAU * float(i) / float(n)
		ring0.append(Vector3(cx + r_lo * cos(a), y_lo, cz + r_lo * sin(a)))
		ring1.append(Vector3(cx + r_hi * cos(a), y_hi, cz + r_hi * sin(a)))
	_face(ring0, cen)
	_face(ring1, cen)
	for i in n:
		_face([ring0[i], ring0[(i + 1) % n], ring1[(i + 1) % n], ring1[i]], cen)


func cyl(p0: Vector3, p1: Vector3, r: float, n: int = 8) -> void:
	var d := p1 - p0
	var l := d.length()
	if l <= 0.0001:
		return
	var up := d / l
	var ref: Vector3 = Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD
	var u: Vector3 = ref.cross(up).normalized()
	var v: Vector3 = up.cross(u).normalized()
	var ring: Array = []
	for i in n:
		var a := TAU * float(i) / float(n)
		ring.append(p0 + (u * cos(a) + v * sin(a)) * r)
	prism(ring, d)


func wall(along_x: bool, fixed: float, a: float, b: float, th: float, y0: float, y1: float, ops: Array) -> void:
	ops.sort_custom(func(p, q): return p[0] < q[0])
	var cur := a
	for o in ops:
		var s: float = float(o[0]) - float(o[1]) / 2.0
		var e: float = float(o[0]) + float(o[1]) / 2.0
		if s > cur:
			_seg(along_x, fixed, cur, s, th, y0, y1)
		if float(o[2]) > y0:
			_seg(along_x, fixed, s, e, th, y0, float(o[2]))
		if float(o[2]) + float(o[3]) < y1:
			_seg(along_x, fixed, s, e, th, float(o[2]) + float(o[3]), y1)
		cur = e
	if cur < b:
		_seg(along_x, fixed, cur, b, th, y0, y1)


func _seg(along_x: bool, fixed: float, s: float, e: float, th: float, y0: float, y1: float) -> void:
	if along_x:
		boxb(s, e, y0, y1, fixed - th / 2.0, fixed + th / 2.0)
	else:
		boxb(fixed - th / 2.0, fixed + th / 2.0, y0, y1, s, e)


func rail_line(p0: Vector3, p1: Vector3) -> void:
	var d := p1 - p0
	var l := d.length()
	if l <= 0.001:
		return
	var dirn := d / l
	for y in [1.0, 0.45]:
		var yf: float = float(y)
		var c: Vector3 = (p0 + p1) / 2.0 + Vector3(0.0, yf, 0.0)
		boxb(c.x - maxf(absf(d.x), 0.08) / 2.0, c.x + maxf(absf(d.x), 0.08) / 2.0,
			c.y - 0.04, c.y + 0.04,
			c.z - maxf(absf(d.z), 0.08) / 2.0, c.z + maxf(absf(d.z), 0.08) / 2.0)
	var cnt := maxi(int(l / 0.4), 1)
	for i in cnt + 1:
		var p: Vector3 = p0 + dirn * (l * float(i) / float(cnt))
		boxb(p.x - 0.04, p.x + 0.04, p.y, p.y + 1.0, p.z - 0.04, p.z + 0.04)


func _bez2(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t)


# ============================================================
#  TEMBOK SEKAT LANTAI 2 SAMPAI MENYENTUH ATAP + JENDELA KUPU-KUPU
# ============================================================
func _wall_ext_to_roof_z(x_center: float, th: float, z0: float, z1: float, y_bottom: float) -> void:
	var slope: float = 5.5 / 9.05
	var ridge_y: float = 8.2 + 5.5
	var yt0: float = ridge_y - absf(z0) * slope - 0.14
	var yt1: float = ridge_y - absf(z1) * slope - 0.14
	yt0 = maxf(yt0, y_bottom + 0.05)
	yt1 = maxf(yt1, y_bottom + 0.05)
	var x0: float = x_center - th * 0.5
	var ring: Array = [
		Vector3(x0, y_bottom, z0),
		Vector3(x0, y_bottom, z1),
		Vector3(x0, yt1, z1),
		Vector3(x0, yt0, z0)
	]
	prism(ring, Vector3(th, 0.0, 0.0))


func _mk_window_leaf(lw: float, lh: float, lt: float, border: float) -> void:
	# Panel kayu solid penuh tanpa kaca dan tanpa celah
	boxb(border * 0.4, lw - border * 0.4, border * 0.4, lh - border * 0.4, -lt * 0.36, lt * 0.36)
	# Frame pinggir saja (tanpa frame tengah)
	boxb(0.0, lw, 0.0, border, -lt * 0.5, lt * 0.5)
	boxb(0.0, lw, lh - border, lh, -lt * 0.5, lt * 0.5)
	boxb(0.0, border, border, lh - border, -lt * 0.5, lt * 0.5)
	boxb(lw - border, lw, border, lh - border, -lt * 0.5, lt * 0.5)
	# Engsel atas & bawah di sisi engsel
	boxb(-0.035, border + 0.02, 0.22, 0.42, -lt * 0.55, lt * 0.55)
	boxb(-0.035, border + 0.02, lh - 0.42, lh - 0.22, -lt * 0.55, lt * 0.55)


func _butterfly_window_z(x_center: float, th_wall: float, zc: float, w: float, y0: float, h: float, open_dir_x: float) -> void:
	var z0: float = zc - w * 0.5
	var z1: float = zc + w * 0.5
	var y1: float = y0 + h
	var cw: float = 0.11
	var x_in: float = x_center - th_wall * 0.5
	var x_out: float = x_center + th_wall * 0.5
	var x_c0: float = minf(x_in, x_in + open_dir_x * 0.03)
	var x_c1: float = maxf(x_out, x_out + open_dir_x * 0.03)

	# Kusen luar lubang dinding
	boxb(x_c0, x_c1, y1, y1 + cw, z0 - cw, z1 + cw)
	boxb(x_c0, x_c1, y0 - cw, y0, z0 - cw, z1 + cw)
	boxb(x_c0, x_c1, y0, y1, z0 - cw, z0)
	boxb(x_c0, x_c1, y0, y1, z1, z1 + cw)

	# Ambang bawah menonjol sedikit ke arah void
	var amb_x: float = x_center + open_dir_x * (th_wall * 0.5 + 0.07)
	var x_a0: float = minf(x_c0, amb_x)
	var x_a1: float = maxf(x_c1, amb_x)
	boxb(x_a0, x_a1, y0 - cw - 0.035, y0 - cw, z0 - cw - 0.025, z1 + cw + 0.025)

	# Dua daun jendela kupu-kupu (terbuka lebar 148 derajat, full kayu)
	var lw: float = w * 0.5
	var lh: float = h
	var lt: float = 0.085
	var border: float = 0.13
	var theta: float = deg_to_rad(148.0)
	var x_hinge: float = x_center + open_dir_x * (th_wall * 0.5 + 0.015)

	# Daun kiri (engsel di z0)
	var u_left: Vector3 = Vector3(open_dir_x * sin(theta), 0.0, cos(theta)).normalized()
	var n_left: Vector3 = u_left.cross(Vector3.UP).normalized()
	var basis_left: Basis = Basis(u_left, Vector3.UP, n_left)
	var prev_xf := place_xf
	place_xf = prev_xf * Transform3D(basis_left, Vector3(x_hinge, y0, z0))
	_mk_window_leaf(lw, lh, lt, border)
	place_xf = prev_xf

	# Daun kanan (engsel di z1)
	var u_right: Vector3 = Vector3(open_dir_x * sin(theta), 0.0, -cos(theta)).normalized()
	var n_right: Vector3 = u_right.cross(Vector3.UP).normalized()
	var basis_right: Basis = Basis(u_right, Vector3.UP, n_right)
	place_xf = prev_xf * Transform3D(basis_right, Vector3(x_hinge, y0, z1))
	_mk_window_leaf(lw, lh, lt, border)
	place_xf = prev_xf


# ============================================================
#  PILAR BESAR PENOPANG LANTAI 2
# ============================================================
func _mk_big_pillar(height: float) -> void:
	boxb(-0.52, 0.52, 0.0, 0.16, -0.52, 0.52)
	epris(Vector3(0.0, 0.16, 0.0), 0.50, 0.50, 0.34, 12)
	var shaft_h: float = height - 0.95
	epris(Vector3(0.0, 0.50, 0.0), 0.42, 0.42, shaft_h, 12)
	epris(Vector3(0.0, 0.50 + shaft_h * 0.45, 0.0), 0.47, 0.47, 0.16, 12)
	epris(Vector3(0.0, height - 0.45, 0.0), 0.48, 0.48, 0.22, 12)
	boxb(-0.54, 0.54, height - 0.23, height, -0.54, 0.54)
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		obox(Transform3D(Basis(Vector3.BACK, deg_to_rad(sf * 40.0)), Vector3(sf * 0.48, height - 0.45, 0.0)), Vector3(0.14, 0.55, 0.36))
		obox(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-sf * 40.0)), Vector3(0.0, height - 0.45, sf * 0.48)), Vector3(0.36, 0.55, 0.14))


# ============================================================
#  FRAME KAYU EKSTERIOR
# ============================================================
func _timber_frame_ext() -> void:
	var th := 0.16
	var w_post := 0.22
	var w_beam := 0.24
	var out := 0.08

	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var sxf: float = float(sx)
			var szf: float = float(sz)
			boxb(sxf * 10.15 - 0.18, sxf * 10.15 + 0.18, 0.3, 8.2, szf * 8.15 - 0.18, szf * 8.15 + 0.18)
	boxb(-10.75, 10.75, 4.15, 4.45, 8.42, 8.62)
	boxb(-10.75, 10.75, 4.15, 4.45, -8.62, -8.42)
	boxb(-10.62, -10.42, 4.15, 4.45, -8.5, 8.5)
	boxb(10.42, 10.62, 4.15, 4.45, -8.5, 8.5)

	for sz in [1.0, -1.0]:
		var szf: float = float(sz)
		var zc: float = szf * (8.5 + out)
		boxb(-10.55, 10.55, 4.7, 4.7 + w_beam, zc - th / 2.0, zc + th / 2.0)
		boxb(-10.55, 10.55, 8.2 - w_beam, 8.2, zc - th / 2.0, zc + th / 2.0)
		var posts: Array
		if szf > 0.0:
			posts = [-10.2, -8.55, -5.55, -3.8, -2.1, 2.1, 3.8, 5.55, 8.55, 10.2]
		else:
			posts = [-10.2, -8.55, -5.55, -3.8, -2.1, -1.0, 1.0, 2.1, 3.8, 5.55, 8.55, 10.2]
		for px in posts:
			var pxf: float = float(px)
			boxb(pxf - w_post / 2.0, pxf + w_post / 2.0, 4.7, 8.2, zc - th / 2.0, zc + th / 2.0)
		for sx in [-1.0, 1.0]:
			var sxf: float = float(sx)
			var b := Basis(Vector3.BACK, deg_to_rad(sxf * 35.0))
			var c := Vector3(sxf * 9.3, 5.7, zc)
			obox(Transform3D(b, c), Vector3(0.18, 1.8, th + 0.02))

	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var xc: float = sxf * (10.5 + out)
		boxb(xc - th / 2.0, xc + th / 2.0, 4.7, 4.7 + w_beam, -8.5, 8.5)
		boxb(xc - th / 2.0, xc + th / 2.0, 8.2 - w_beam, 8.2, -8.5, 8.5)
		var sposts: Array = [-8.1, -6.2, -4.4, -1.8, -0.9, 0.9, 1.8, 3.1, 4.3, 6.8, 8.1]
		for pz in sposts:
			var pzf: float = float(pz)
			boxb(xc - th / 2.0, xc + th / 2.0, 4.7, 8.2, pzf - w_post / 2.0, pzf + w_post / 2.0)
		for sz in [-1.0, 1.0]:
			var szf: float = float(sz)
			var b := Basis(Vector3.RIGHT, deg_to_rad(szf * 35.0))
			var c := Vector3(xc, 5.7, szf * 7.3)
			obox(Transform3D(b, c), Vector3(th + 0.02, 1.8, 0.18))

	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var xc: float = sxf * (10.5 + out)
		boxb(xc - th / 2.0, xc + th / 2.0, 8.2, 8.45, -8.5, 8.5)
		boxb(xc - th / 2.0, xc + th / 2.0, 8.2, 13.35, -0.14, 0.14)
		for sz in [-1.0, 1.0]:
			var szf: float = float(sz)
			var p0 := Vector3(xc, 8.2, szf * 8.1)
			var p1 := Vector3(xc, 13.55, 0.0)
			var mid := (p0 + p1) * 0.5
			var dir := (p1 - p0).normalized()
			var b := Basis.looking_at(dir, Vector3(sxf, 0.0, 0.0))
			obox(Transform3D(b, mid), Vector3(th + 0.02, 0.22, p0.distance_to(p1) + 0.1))
			var b2 := Basis(Vector3.RIGHT, deg_to_rad(szf * 40.0))
			var c2 := Vector3(xc, 9.5, szf * 5.2)
			obox(Transform3D(b2, c2), Vector3(th + 0.02, 0.16, 2.2))

# ============================================================
#  BRACE DIAGONAL HELPER (untuk X-brace / silangan)
# ============================================================
func _brace_diag(p0: Vector3, p1: Vector3, normal: Vector3, th: float, w: float = 0.14) -> void:
	var d := p1 - p0
	var len := d.length()
	if len < 0.001:
		return
	var dir_x := d / len
	var perp_w := normal.cross(dir_x).normalized()
	var mid := (p0 + p1) * 0.5
	var b := Basis(dir_x, perp_w, normal)
	obox(Transform3D(b, mid), Vector3(len, w, th))
	
# ============================================================
#  FRAME KAYU EKSTERIOR LANTAI 1 (DENGAN CROSS-BRACE / SILANGAN)
# ============================================================
func _timber_frame_lower() -> void:
	var th := 0.16
	var w_post := 0.22
	var w_beam := 0.24
	var out := 0.08
	var y_bot := 0.3
	var y_top := 4.3
	var brace_th := th + 0.02
	var y_lo := y_bot + w_beam
	var y_hi := y_top - w_beam

	# --- Bottom plate beam (balok bawah) ---
	for sz in [1.0, -1.0]:
		var szf: float = float(sz)
		var zc: float = szf * (8.5 + out)
		boxb(-10.55, 10.55, y_bot, y_bot + w_beam, zc - th / 2.0, zc + th / 2.0)
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var xc: float = sxf * (10.5 + out)
		boxb(xc - th / 2.0, xc + th / 2.0, y_bot, y_bot + w_beam, -8.5, 8.5)

	# --- Top beam (balok atas) ---
	for sz in [1.0, -1.0]:
		var szf: float = float(sz)
		var zc: float = szf * (8.5 + out)
		boxb(-10.55, 10.55, y_top - w_beam, y_top, zc - th / 2.0, zc + th / 2.0)
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var xc: float = sxf * (10.5 + out)
		boxb(xc - th / 2.0, xc + th / 2.0, y_top - w_beam, y_top, -8.5, 8.5)

	# --- Vertical posts (tiang vertikal, posisi sama dengan tembok atas) ---
	for sz in [1.0, -1.0]:
		var szf: float = float(sz)
		var zc: float = szf * (8.5 + out)
		var posts: Array
		if szf > 0.0:
			# Depan: pintu di ±1.3, jendela di -7.15~-5.85 & 5.85~7.15
			posts = [-10.2, -8.55, -5.55, -3.8, -2.1, 2.1, 3.8, 5.55, 8.55, 10.2]
		else:
			# Belakang: jendela di -7.65~-6.35 & 6.35~7.65
			posts = [-10.2, -8.55, -5.55, -3.8, -2.1, -1.0, 1.0, 2.1, 3.8, 5.55, 8.55, 10.2]
		for px in posts:
			var pxf: float = float(px)
			boxb(pxf - w_post / 2.0, pxf + w_post / 2.0, y_lo, y_hi, zc - th / 2.0, zc + th / 2.0)

	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var xc: float = sxf * (10.5 + out)
		var sposts: Array
		if sxf > 0.0:
			# Kanan: jendela di -0.65~0.65 & 3.85~5.15 (skip 4.3)
			sposts = [-8.1, -6.2, -4.4, -1.8, -0.9, 0.9, 1.8, 3.1, 6.8, 8.1]
		else:
			# Kiri: jendela di -6.15~-4.85 & -0.65~0.65
			sposts = [-8.1, -6.2, -4.4, -1.8, -0.9, 0.9, 1.8, 3.1, 4.3, 6.8, 8.1]
		for pz in sposts:
			var pzf: float = float(pz)
			boxb(xc - th / 2.0, xc + th / 2.0, y_lo, y_hi, pzf - w_post / 2.0, pzf + w_post / 2.0)

	# --- Corner knee braces (diagonal sudut, seperti tembok atas) ---
	for sz in [1.0, -1.0]:
		var szf: float = float(sz)
		var zc: float = szf * (8.5 + out)
		for sx in [-1.0, 1.0]:
			var sxf: float = float(sx)
			var b := Basis(Vector3.BACK, deg_to_rad(sxf * 35.0))
			var c := Vector3(sxf * 9.3, 2.0, zc)
			obox(Transform3D(b, c), Vector3(0.18, 1.8, th + 0.02))
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var xc: float = sxf * (10.5 + out)
		for sz in [-1.0, 1.0]:
			var szf: float = float(sz)
			var b := Basis(Vector3.RIGHT, deg_to_rad(szf * 35.0))
			var c := Vector3(xc, 2.0, szf * 7.3)
			obox(Transform3D(b, c), Vector3(th + 0.02, 1.8, 0.18))

	# --- X-BRACES (silangan) di bay-bay solid ---
	var zf: float = 8.5 + out
	var zb: float = -(8.5 + out)
	var xl: float = -(10.5 + out)
	var xr: float = 10.5 + out

	# Depan: hindari pintu (-1.3~1.3) & jendela (-7.15~-5.85, 5.85~7.15)
	for bay in [[-5.55, -3.8], [-3.8, -2.1], [2.1, 3.8]]:
		var x0: float = float(bay[0])
		var x1: float = float(bay[1])
		_brace_diag(Vector3(x0, y_lo, zf), Vector3(x1, y_hi, zf), Vector3(0, 0, 1), brace_th)
		_brace_diag(Vector3(x0, y_hi, zf), Vector3(x1, y_lo, zf), Vector3(0, 0, 1), brace_th)

	# Belakang: hindari jendela (-7.65~-6.35, 6.35~7.65)
	for bay in [[-5.55, -3.8], [3.8, 5.55]]:
		var x0: float = float(bay[0])
		var x1: float = float(bay[1])
		_brace_diag(Vector3(x0, y_lo, zb), Vector3(x1, y_hi, zb), Vector3(0, 0, -1), brace_th)
		_brace_diag(Vector3(x0, y_hi, zb), Vector3(x1, y_lo, zb), Vector3(0, 0, -1), brace_th)

	# Kiri: hindari jendela (-6.15~-4.85, -0.65~0.65)
	for bay in [[-4.4, -1.8], [1.8, 3.1], [4.3, 6.8]]:
		var z0: float = float(bay[0])
		var z1: float = float(bay[1])
		_brace_diag(Vector3(xl, y_lo, z0), Vector3(xl, y_hi, z1), Vector3(-1, 0, 0), brace_th)
		_brace_diag(Vector3(xl, y_hi, z0), Vector3(xl, y_lo, z1), Vector3(-1, 0, 0), brace_th)

	# Kanan: hindari jendela (-0.65~0.65, 3.85~5.15)
	for bay in [[-6.2, -4.4], [-4.4, -1.8], [1.8, 3.1]]:
		var z0: float = float(bay[0])
		var z1: float = float(bay[1])
		_brace_diag(Vector3(xr, y_lo, z0), Vector3(xr, y_hi, z1), Vector3(1, 0, 0), brace_th)
		_brace_diag(Vector3(xr, y_hi, z0), Vector3(xr, y_lo, z1), Vector3(1, 0, 0), brace_th)


# ============================================================
#  1. STRUKTUR
# ============================================================
func build_structure() -> Mesh:
	_begin()
	# Fondasi
	boxb(-10.7, 10.7, 0.0, 0.3, -8.7, 8.7)

	# Dinding lantai 1
	wall(true, 8.25, -10.5, 10.5, 0.5, 0.3, 4.3, [[0.0, 2.6, 0.3, 3.0], [-6.5, 1.3, 1.6, 1.6], [6.5, 1.3, 1.6, 1.6]])
	wall(true, -8.25, -10.5, 10.5, 0.5, 0.3, 4.3, [[-7.0, 1.3, 1.6, 1.6], [7.0, 1.3, 1.6, 1.6]])
	wall(false, -10.25, -8.0, 8.0, 0.5, 0.3, 4.3, [[-5.5, 1.3, 1.6, 1.6], [0.0, 1.3, 1.6, 1.6]])
	wall(false, 10.25, -8.0, 8.0, 0.5, 0.3, 4.3, [[0.0, 1.3, 1.6, 1.6], [4.5, 1.3, 1.6, 1.6]])

	# Pelat lantai 2
	boxb(-10.5, -4.6, 4.3, 4.7, -8.5, 8.5)
	boxb(4.6, 10.5, 4.3, 4.7, -8.5, 8.5)
	boxb(-4.6, 4.6, 4.3, 4.7, -8.5, -6.0)
	boxb(-4.6, 4.6, 4.3, 4.7, 5.5, 8.5)

	# Pilar besar penopang lantai 2 (kiri & kanan)
	var pillar_zs: Array = [-6.4, 0.3, 4.5]
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		for pz in pillar_zs:
			var pzf: float = float(pz)
			_place(Vector3(sf * 4.9, 0.3, pzf), 0.0)
			_mk_big_pillar(4.0)
	_reset_place()

	# Balok girder memanjang & melintang
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		var px: float = sf * 4.9
		boxb(px - 0.22, px + 0.22, 3.95, 4.3, -8.5, 8.5)
		for pz in pillar_zs:
			var pzf: float = float(pz)
			var x_in: float = px
			var x_out: float = sf * 10.25
			boxb(x_in, x_out, 3.96, 4.3, pzf - 0.18, pzf + 0.18)
	boxb(-4.9, 4.9, 3.95, 4.3, 5.32, 5.68)
	boxb(-4.9, 4.9, 3.95, 4.3, -6.18, -5.82)

	# Dinding luar lantai 2
	wall(true, 8.25, -10.5, 10.5, 0.5, 4.7, 8.45, [[-7.0, 1.3, 5.7, 1.5], [7.0, 1.3, 5.7, 1.5]])
	wall(true, -8.25, -10.5, 10.5, 0.5, 4.7, 8.45, [[-7.0, 1.3, 5.7, 1.5], [0.0, 1.3, 5.7, 1.5], [7.0, 1.3, 5.7, 1.5]])
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		wall(false, sf * 10.25, -8.0, 8.0, 0.5, 4.7, 8.2,
			[[-3.0, 1.0, 5.7, 1.5], [0.0, 1.6, 4.7, 2.3], [2.2, 1.0, 5.7, 1.5], [5.8, 1.0, 5.7, 1.5]])

		# Sekat sepanjang Z (x = ±4.6): pintu di z=-7.0 & jendela kupu-kupu lurus pintu balkon (z=0.0)
		wall(false, sf * 4.6, -8.0, 5.0, 0.3, 4.7, 8.2, [
			[-7.0, 1.2, 4.7, 2.2],
			[0.0, 2.8, 5.4, 2.0]
		])
		_butterfly_window_z(sf * 4.6, 0.3, 0.0, 2.8, 5.4, 2.0, -sf)

		# Sekat melintang z = 5.0 (pintu di x = ±7.0)
		var lo: float = minf(sf * 4.75, sf * 10.0)
		var hi: float = maxf(sf * 4.75, sf * 10.0)
		wall(true, 5.0, lo, hi, 0.3, 4.7, 8.2, [[sf * 7.0, 1.2, 4.7, 2.2]])

		# Perpanjangan tembok sekat sampai menyentuh atap
		_wall_ext_to_roof_z(sf * 4.6, 0.3, -8.0, 0.0, 8.2)
		_wall_ext_to_roof_z(sf * 4.6, 0.3, 0.0, 5.0, 8.2)
		boxb(lo, hi, 8.2, 10.52, 4.85, 5.15)

	# Teras depan lantai 2 + tiang
	boxb(-3.7, 3.7, 4.3, 8.2, 8.5, 9.8)
	boxb(-3.7, -3.4, 0.3, 4.3, 9.5, 9.8)
	boxb(3.4, 3.7, 0.3, 4.3, 9.5, 9.8)

	# Pagar void / galeri lantai 2
	rail_line(Vector3(-2.0, 4.7, -6.0), Vector3(2.0, 4.7, -6.0))
	rail_line(Vector3(-4.5, 4.7, 5.5), Vector3(4.5, 4.7, 5.5))
	rail_line(Vector3(-4.5, 4.7, 4.92), Vector3(-4.5, 4.7, 5.5))
	rail_line(Vector3(4.5, 4.7, 4.92), Vector3(4.5, 4.7, 5.5))

	# 2 Balkon (kiri & kanan)
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		boxb(sf * 10.5, sf * 13.5, 4.3, 4.7, -5.0, 5.0)
		for z in [-4.8, 0.0, 4.8]:
			var zf: float = float(z)
			boxb(sf * 13.175, sf * 13.425, 0.3, 7.4, zf - 0.125, zf + 0.125)
		var dx := 3.3
		var dy := 0.6
		var dvec := Vector3(sf * dx, -dy, 0.0).normalized()
		var up := Vector3(sf * dy, dx, 0.0).normalized()
		var c := Vector3(sf * 12.15, 7.7, 0.0)
		obox(Transform3D(Basis(dvec, up, Vector3(0.0, 0.0, 1.0)), c), Vector3(Vector2(dx, dy).length() + 0.2, 0.25, 11.0))
		rail_line(Vector3(sf * 13.35, 4.7, -4.9), Vector3(sf * 13.35, 4.7, 4.9))
		rail_line(Vector3(sf * 10.5, 4.7, -4.9), Vector3(sf * 13.35, 4.7, -4.9))
		rail_line(Vector3(sf * 10.5, 4.7, 4.9), Vector3(sf * 13.35, 4.7, 4.9))

	# Tangga ganda melengkung lebar
	var n := 20
	var rise_total := 4.4
	var rs := rise_total / float(n)
	var stair_w := 1.75
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		var p0: Vector2 = Vector2(sf * 3.15, -1.2)
		var p1: Vector2 = Vector2(sf * 3.95, -3.4)
		var p2: Vector2 = Vector2(sf * 3.35, -5.8)
		for i in n:
			var u: float = (float(i) + 0.5) / float(n)
			var pos2: Vector2 = _bez2(p0, p1, p2, u)
			var pos2_next: Vector2 = _bez2(p0, p1, p2, minf(u + 0.05, 1.0))
			var pos2_prev: Vector2 = _bez2(p0, p1, p2, maxf(u - 0.05, 0.0))
			var tang: Vector2 = (pos2_next - pos2_prev).normalized()
			var dir3: Vector3 = Vector3(tang.x, 0.0, tang.y)
			var rot_y: float = atan2(dir3.x, dir3.z)
			var b: Basis = Basis(Vector3.UP, rot_y)
			var y_top: float = 0.3 + float(i + 1) * rs
			var c: Vector3 = Vector3(pos2.x, y_top / 2.0, pos2.y)
			obox(Transform3D(b, c), Vector3(stair_w, y_top, 0.45))

		for side_off in [-0.78, 0.78]:
			var so: float = float(side_off)
			var prev_top := Vector3.ZERO
			var cnt := 10
			for k in cnt + 1:
				var u: float = float(k) / float(cnt)
				var pos2: Vector2 = _bez2(p0, p1, p2, u)
				var pos2_next: Vector2 = _bez2(p0, p1, p2, minf(u + 0.05, 1.0))
				var pos2_prev: Vector2 = _bez2(p0, p1, p2, maxf(u - 0.05, 0.0))
				var tang: Vector2 = (pos2_next - pos2_prev).normalized()
				var dir3: Vector3 = Vector3(tang.x, 0.0, tang.y)
				var right3: Vector3 = Vector3(dir3.z, 0.0, -dir3.x)
				var edge_p: Vector3 = Vector3(pos2.x, 0.0, pos2.y) + right3 * so
				var y_base: float = 0.3 + u * rise_total
				var post_top: Vector3 = Vector3(edge_p.x, y_base + 1.0, edge_p.z)
				if k % 2 == 0 or k == cnt:
					boxb(edge_p.x - 0.05, edge_p.x + 0.05, y_base - 0.1, y_base + 1.0, edge_p.z - 0.05, edge_p.z + 0.05)
				if k > 0:
					var mid: Vector3 = (prev_top + post_top) * 0.5
					var dvec: Vector3 = post_top - prev_top
					var seg_b: Basis = Basis.looking_at(dvec.normalized(), Vector3.UP)
					obox(Transform3D(seg_b, mid), Vector3(0.08, 0.08, dvec.length() + 0.08))
				prev_top = post_top

	# Frame kayu eksterior
	_timber_frame_ext()
	_timber_frame_lower()

	return _save("structure")


# ============================================================
#  2. ATAP MULUS + CEROBONG TERHUBUNG KE FIREPLACE
# ============================================================
func build_roof() -> Mesh:
	_begin()
	var rise := 5.5
	var half := 9.05
	var th := 0.35
	var ang := atan2(rise, half)
	var slope_len := Vector2(half, rise).length()
	var ridge_y := 8.2 + rise

	for s in [1.0, -1.0]:
		var sf: float = float(s)
		var b := Basis(Vector3.RIGHT, sf * ang)
		var n: Vector3 = b.y
		var mid: Vector3 = Vector3(0.0, ridge_y - rise / 2.0, sf * half / 2.0) - n * (th / 2.0)
		obox(Transform3D(b, mid), Vector3(23.0, th, slope_len + 0.3))

	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var x0: float = sxf * 10.0
		prism([Vector3(x0, 8.2, -8.25), Vector3(x0, 8.2, 8.25), Vector3(x0, ridge_y - 0.4, 0.0)], Vector3(sxf * 0.5, 0.0, 0.0))

	boxb(-11.4, 11.4, ridge_y - 0.1, ridge_y + 0.25, -0.35, 0.35)

	# Cerobong kanan
	boxb(9.1, 10.0, 4.3, 15.0, -5.3, -3.7)
	boxb(8.9, 10.15, 10.6, 11.4, -5.5, -3.5)
	boxb(8.85, 10.15, 15.0, 15.25, -5.55, -3.45)
	boxb(9.25, 9.85, 15.25, 15.65, -5.15, -3.85)

	# Cerobong kiri
	boxb(-10.0, -9.1, 8.0, 15.0, -5.3, -3.7)
	boxb(-10.15, -8.9, 10.6, 11.4, -5.5, -3.5)
	boxb(-10.15, -8.85, 15.0, 15.25, -5.55, -3.45)
	boxb(-9.85, -9.25, 15.25, 15.65, -5.15, -3.85)

	return _save("roof")


# ============================================================
#  BENTUK FURNITUR
# ============================================================
func _mk_reception() -> void:
	var r := 2.4
	var segs := 7
	var a0 := deg_to_rad(-38.0)
	var a1 := deg_to_rad(38.0)
	var da := (a1 - a0) / float(segs)
	for i in segs:
		var a := a0 + da * (float(i) + 0.5)
		var pos := Vector3(r * sin(a), 0.0, r * cos(a))
		var b := Basis(Vector3.UP, a)
		var seg_len := r * da + 0.12
		obox(Transform3D(b, pos + Vector3(0.0, 0.55, 0.0)), Vector3(seg_len, 1.1, 0.8))
		obox(Transform3D(b, pos + Vector3(0.0, 1.14, 0.0)), Vector3(seg_len, 0.08, 1.0))


func _mk_reception_chair() -> void:
	boxb(-0.28, 0.28, 0.42, 0.48, -0.25, 0.25)
	boxb(-0.28, 0.28, 0.48, 0.95, -0.27, -0.20)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var sxf: float = float(sx)
			var szf: float = float(sz)
			boxb(sxf * 0.23 - 0.03, sxf * 0.23 + 0.03, 0.0, 0.42, szf * 0.20 - 0.03, szf * 0.20 + 0.03)


func _mk_lantern() -> void:
	var prev_xf := place_xf
	var sc := 1.28
	place_xf = prev_xf * Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), Vector3.ZERO)

	var cz := 0.24
	boxb(-0.055, 0.055, -0.09, 0.09, 0.0, 0.035)
	boxb(-0.035, 0.035, -0.065, 0.065, 0.035, 0.045)
	boxb(-0.02, 0.02, 0.065, 0.085, 0.035, 0.055)
	boxb(-0.02, 0.02, -0.085, -0.065, 0.035, 0.055)

	cyl(Vector3(0.0, 0.0, 0.04), Vector3(0.0, 0.0, 0.21), 0.018, 8)
	cyl(Vector3(0.0, 0.0, 0.04), Vector3(0.0, 0.0, 0.065), 0.026, 8)
	cyl(Vector3(0.0, 0.0, 0.21), Vector3(0.0, 0.025, 0.24), 0.014, 8)
	cyl(Vector3(0.0, 0.025, 0.24), Vector3(0.0, 0.015, 0.265), 0.014, 8)

	var bail_pts: Array = [
		Vector3(-0.085, -0.145, cz),
		Vector3(-0.085, -0.07, cz),
		Vector3(-0.06, -0.005, cz),
		Vector3(0.0, 0.02, cz),
		Vector3(0.06, -0.005, cz),
		Vector3(0.085, -0.07, cz),
		Vector3(0.085, -0.145, cz)
	]
	for i in range(bail_pts.size() - 1):
		var a: Vector3 = bail_pts[i]
		var b: Vector3 = bail_pts[i + 1]
		cyl(a, b, 0.008, 6)

	vcone(0.0, cz, -0.085, -0.07, 0.018, 0.024, 8)
	vcone(0.0, cz, -0.095, -0.085, 0.028, 0.018, 8)
	vcone(0.0, cz, -0.125, -0.095, 0.058, 0.028, 12)
	vcone(0.0, cz, -0.14, -0.125, 0.068, 0.058, 12)
	vcone(0.0, cz, -0.175, -0.14, 0.05, 0.05, 12)
	vcone(0.0, cz, -0.195, -0.175, 0.072, 0.062, 12)

	vcone(0.0, cz, -0.235, -0.195, 0.068, 0.054, 12)
	vcone(0.0, cz, -0.285, -0.235, 0.074, 0.068, 12)
	vcone(0.0, cz, -0.325, -0.285, 0.058, 0.074, 12)

	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		var tube_pts: Array = [
			Vector3(sf * 0.065, -0.18, cz),
			Vector3(sf * 0.084, -0.215, cz),
			Vector3(sf * 0.088, -0.26, cz),
			Vector3(sf * 0.08, -0.305, cz),
			Vector3(sf * 0.064, -0.34, cz)
		]
		for i in range(tube_pts.size() - 1):
			var a: Vector3 = tube_pts[i]
			var b: Vector3 = tube_pts[i + 1]
			cyl(a, b, 0.012, 8)

	cyl(Vector3(-0.058, -0.205, cz + 0.056), Vector3(0.058, -0.295, cz + 0.052), 0.005, 6)
	cyl(Vector3(0.058, -0.205, cz + 0.056), Vector3(-0.058, -0.295, cz + 0.052), 0.005, 6)

	var ring_n := 10
	var ring_r := 0.076
	for i in ring_n:
		var a0 := TAU * float(i) / float(ring_n)
		var a1 := TAU * float(i + 1) / float(ring_n)
		var p0 := Vector3(cos(a0) * ring_r, -0.26, cz + sin(a0) * ring_r)
		var p1 := Vector3(cos(a1) * ring_r, -0.26, cz + sin(a1) * ring_r)
		cyl(p0, p1, 0.005, 6)

	vcone(0.0, cz, -0.35, -0.325, 0.065, 0.056, 12)
	vcone(0.0, cz, -0.385, -0.35, 0.085, 0.065, 12)
	vcone(0.0, cz, -0.435, -0.385, 0.088, 0.088, 12)
	vcone(0.0, cz, -0.46, -0.435, 0.098, 0.088, 12)
	vcone(0.0, cz, -0.475, -0.46, 0.076, 0.098, 12)

	place_xf = prev_xf


func _mk_quest_board() -> void:
	# Papan quest indoor dengan frame kotak (tanpa atap miring)
	# Panel papan (ukuran tetap 3.2 × 2.2 m)
	boxb(-1.60, 1.60, 0.80, 3.00, 0.08, 0.20)

	# Frame kotak keliling papan (atas, bawah, kiri, kanan)
	boxb(-1.74, 1.74, 3.00, 3.16, 0.02, 0.28)   # frame atas
	boxb(-1.74, 1.74, 0.64, 0.80, 0.02, 0.28)   # frame bawah
	boxb(-1.74, -1.58, 0.80, 3.00, 0.02, 0.28)  # frame kiri
	boxb(1.58, 1.74, 0.80, 3.00, 0.02, 0.28)    # frame kanan

	# Tiang penyangga kiri & kanan
	boxb(-1.90, -1.72, 0.0, 3.35, 0.04, 0.38)
	boxb(1.72, 1.90, 0.0, 3.35, 0.04, 0.38)

	# Rak kecil di bawah papan
	boxb(-1.60, 1.60, 0.54, 0.64, 0.18, 0.48)


func _mk_table() -> void:
	boxb(-1.2, 1.2, 0.78, 0.9, -0.45, 0.45)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var sxf: float = float(sx)
			var szf: float = float(sz)
			boxb(sxf * 1.05 - 0.06, sxf * 1.05 + 0.06, 0.0, 0.78, szf * 0.35 - 0.06, szf * 0.35 + 0.06)


func _mk_balcony_table() -> void:
	# Meja oval balkon: lebar 0.84 m (X), panjang 1.56 m (Z), tinggi 0.80 m
	epris(Vector3(0.0, 0.72, 0.0), 0.42, 0.78, 0.08, 24)
	# Kaki silinder kecil (radius 0.12 m)
	epris(Vector3(0.0, 0.0, 0.0), 0.12, 0.12, 0.72, 16)


func _mk_bench() -> void:
	boxb(-1.1, 1.1, 0.42, 0.5, -0.17, 0.17)
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		boxb(sxf * 0.9 - 0.05, sxf * 0.9 + 0.05, 0.0, 0.42, -0.15, 0.15)


func _mk_chair() -> void:
	boxb(-0.25, 0.25, 0.42, 0.48, -0.25, 0.25)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var sxf: float = float(sx)
			var szf: float = float(sz)
			boxb(sxf * 0.22 - 0.03, sxf * 0.22 + 0.03, 0.0, 0.42, szf * 0.22 - 0.03, szf * 0.22 + 0.03)
	boxb(-0.25, 0.25, 0.48, 1.0, -0.25, -0.19)


func _mk_meeting_table() -> void:
	epris(Vector3(0.0, 0.74, 0.0), 1.2, 3.8, 0.1)
	epris(Vector3(0.0, 0.0, 0.0), 0.7, 2.9, 0.74)


func _mk_gm_desk() -> void:
	boxb(-1.2, 1.2, 0.75, 0.85, -0.55, 0.55)
	boxb(-1.15, -0.45, 0.0, 0.75, -0.5, 0.5)
	boxb(0.45, 1.15, 0.0, 0.75, -0.5, 0.5)


func _mk_bookshelf() -> void:
	# Struktur rak
	boxb(-1.0, 1.0, 0.0, 2.4, 0.0, 0.05)
	boxb(-1.0, -0.95, 0.0, 2.4, 0.0, 0.4)
	boxb(0.95, 1.0, 0.0, 2.4, 0.0, 0.4)
	for y in [0.0, 0.6, 1.15, 1.7, 2.35]:
		var yf: float = float(y)
		boxb(-0.95, 0.95, yf, yf + 0.05, 0.05, 0.4)

	# Simpan transform dasar rak (PENTING: dipakai untuk reset sebelum objek ber-coord lokal)
	var base_xf := place_xf

	# ================= LEVEL 0 (bawah, y = 0.05; tinggi ruang 0.55) =================
	var y0: float = 0.05

	# Kiri: barisan buku berdiri
	var bx0: float = -0.88
	var specs0: Array = [
		[0.22, 0.054, 0.28, -4.0],
		[0.24, 0.050, 0.26, 3.0],
		[0.21, 0.056, 0.29, -2.0],
		[0.25, 0.048, 0.25, 5.0],
		[0.23, 0.054, 0.27, -5.0],
		[0.21, 0.052, 0.26, 2.0],
		[0.24, 0.050, 0.28, -3.0]
	]
	for sp in specs0:
		var dep: float = float(sp[0])
		var thk: float = float(sp[1])
		var hgt: float = float(sp[2])
		var yaw: float = float(sp[3])
		place_xf = base_xf
		_mk_book_upright(bx0, y0, 0.22, dep, thk, hgt, yaw)
		bx0 += thk + 0.006

	# Tengah: tumpukan buku rebah + lembaran kertas di atas
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(6.0)), Vector3(-0.15, y0, 0.22))
	_mk_book(0.25, 0.052, 0.18)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(-5.0)), Vector3(-0.14, y0 + 0.052, 0.21))
	_mk_book(0.23, 0.048, 0.17)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(4.0)), Vector3(-0.16, y0 + 0.100, 0.22))
	_mk_book(0.26, 0.054, 0.18)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(-3.0)), Vector3(-0.15, y0 + 0.154, 0.22))
	_mk_paper_stack(0.30, 0.21, 4)
	place_xf = base_xf

	# Kanan: gulungan kertas HORIZONTAL (memanjang sepanjang Z, ditumpuk piramida)
	var z_s0: float = 0.075
	var z_s1: float = 0.365
	var r_sc: float = 0.038
	# Lapis bawah (3 scroll)
	place_xf = base_xf
	_mk_scroll(Vector3(0.24, y0 + r_sc, z_s0), Vector3(0.24, y0 + r_sc, z_s1), r_sc)
	_mk_scroll(Vector3(0.33, y0 + r_sc, z_s0), Vector3(0.33, y0 + r_sc, z_s1), r_sc)
	_mk_scroll(Vector3(0.42, y0 + r_sc, z_s0), Vector3(0.42, y0 + r_sc, z_s1), r_sc)
	# Lapis tengah (2 scroll, masuk ke celah)
	_mk_scroll(Vector3(0.285, y0 + r_sc + 0.066, z_s0 + 0.01), Vector3(0.285, y0 + r_sc + 0.066, z_s1 - 0.01), r_sc)
	_mk_scroll(Vector3(0.375, y0 + r_sc + 0.066, z_s0 + 0.01), Vector3(0.375, y0 + r_sc + 0.066, z_s1 - 0.01), r_sc)
	# Lapis atas (1 scroll)
	_mk_scroll(Vector3(0.33, y0 + r_sc + 0.132, z_s0 + 0.02), Vector3(0.33, y0 + r_sc + 0.132, z_s1 - 0.02), r_sc)
	# 2 gulungan lagi di sisi kanan (sejajar Z juga)
	_mk_scroll(Vector3(0.56, y0 + r_sc, z_s0), Vector3(0.56, y0 + r_sc, z_s1), r_sc)
	_mk_scroll(Vector3(0.65, y0 + r_sc, z_s0), Vector3(0.65, y0 + r_sc, z_s1), r_sc)
	_mk_scroll(Vector3(0.74, y0 + r_sc, z_s0), Vector3(0.74, y0 + r_sc, z_s1), r_sc)
	_mk_scroll(Vector3(0.605, y0 + r_sc + 0.066, z_s0 + 0.01), Vector3(0.605, y0 + r_sc + 0.066, z_s1 - 0.01), r_sc)
	_mk_scroll(Vector3(0.695, y0 + r_sc + 0.066, z_s0 + 0.01), Vector3(0.695, y0 + r_sc + 0.066, z_s1 - 0.01), r_sc)

	# ================= LEVEL 1 (y = 0.65; tinggi ruang 0.50) =================
	var y1: float = 0.65

	# Kiri: 2 tumpuk lembaran kertas
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(5.0)), Vector3(-0.70, y1, 0.22))
	_mk_paper_stack(0.32, 0.22, 5)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(-7.0)), Vector3(-0.34, y1, 0.21))
	_mk_paper_stack(0.30, 0.21, 4)
	place_xf = base_xf

	# Tengah: barisan buku berdiri
	var bx1: float = -0.08
	var specs1: Array = [
		[0.22, 0.054, 0.28, 3.0],
		[0.24, 0.050, 0.27, -3.0],
		[0.21, 0.056, 0.26, 4.0],
		[0.25, 0.052, 0.28, -4.0],
		[0.22, 0.054, 0.27, 2.0],
		[0.23, 0.050, 0.28, -2.0]
	]
	for sp in specs1:
		var dep1: float = float(sp[0])
		var thk1: float = float(sp[1])
		var hgt1: float = float(sp[2])
		var yaw1: float = float(sp[3])
		place_xf = base_xf
		_mk_book_upright(bx1, y1, 0.22, dep1, thk1, hgt1, yaw1)
		bx1 += thk1 + 0.006

	# Kanan: gulungan kertas HORIZONTAL + 2 buku rebah
	place_xf = base_xf
	var r1: float = 0.036
	_mk_scroll(Vector3(0.40, y1 + r1, z_s0), Vector3(0.40, y1 + r1, z_s1), r1)
	_mk_scroll(Vector3(0.49, y1 + r1, z_s0), Vector3(0.49, y1 + r1, z_s1), r1)
	_mk_scroll(Vector3(0.58, y1 + r1, z_s0), Vector3(0.58, y1 + r1, z_s1), r1)
	_mk_scroll(Vector3(0.445, y1 + r1 + 0.062, z_s0 + 0.01), Vector3(0.445, y1 + r1 + 0.062, z_s1 - 0.01), r1)
	_mk_scroll(Vector3(0.535, y1 + r1 + 0.062, z_s0 + 0.01), Vector3(0.535, y1 + r1 + 0.062, z_s1 - 0.01), r1)
	_mk_scroll(Vector3(0.49, y1 + r1 + 0.124, z_s0 + 0.02), Vector3(0.49, y1 + r1 + 0.124, z_s1 - 0.02), r1)

	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(8.0)), Vector3(0.75, y1, 0.22))
	_mk_book(0.22, 0.048, 0.17)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(-6.0)), Vector3(0.76, y1 + 0.048, 0.21))
	_mk_book(0.20, 0.046, 0.16)
	place_xf = base_xf

	# ================= LEVEL 2 (y = 1.20; tinggi ruang 0.50) =================
	var y2: float = 1.20

	# Kiri: buku rebah + scroll horizontal di atasnya
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(-6.0)), Vector3(-0.68, y2, 0.22))
	_mk_book(0.25, 0.054, 0.18)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(5.0)), Vector3(-0.67, y2 + 0.054, 0.22))
	_mk_book(0.23, 0.050, 0.17)
	place_xf = base_xf
	var r2: float = 0.035
	_mk_scroll(Vector3(-0.82, y2 + 0.104 + r2, z_s0), Vector3(-0.82, y2 + 0.104 + r2, z_s1), r2)
	_mk_scroll(Vector3(-0.72, y2 + 0.104 + r2, z_s0), Vector3(-0.72, y2 + 0.104 + r2, z_s1), r2)

	# Tengah: 3 tumpuk lembaran kertas
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(4.0)), Vector3(-0.26, y2, 0.22))
	_mk_paper_stack(0.32, 0.22, 5)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(-8.0)), Vector3(0.06, y2, 0.21))
	_mk_paper_stack(0.30, 0.20, 4)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(6.0)), Vector3(0.34, y2, 0.22))
	_mk_paper_stack(0.32, 0.22, 5)
	place_xf = base_xf

	# Kanan: barisan buku berdiri
	var bx2: float = 0.48
	var specs2: Array = [
		[0.22, 0.054, 0.27, -3.0],
		[0.20, 0.058, 0.25, 4.0],
		[0.24, 0.050, 0.28, -2.0],
		[0.21, 0.056, 0.26, 3.0],
		[0.23, 0.052, 0.27, -4.0]
	]
	for sp in specs2:
		var dep2: float = float(sp[0])
		var thk2: float = float(sp[1])
		var hgt2: float = float(sp[2])
		var yaw2: float = float(sp[3])
		place_xf = base_xf
		_mk_book_upright(bx2, y2, 0.22, dep2, thk2, hgt2, yaw2)
		bx2 += thk2 + 0.006

	# ================= LEVEL 3 (atas, y = 1.75; tinggi ruang 0.60) =================
	var y3: float = 1.75

	# Kiri: barisan buku berdiri
	var bx3: float = -0.88
	var specs3: Array = [
		[0.22, 0.054, 0.29, 3.0],
		[0.24, 0.050, 0.27, -3.0],
		[0.21, 0.058, 0.30, 4.0],
		[0.23, 0.052, 0.28, -2.0],
		[0.22, 0.056, 0.29, 2.0]
	]
	for sp in specs3:
		var dep3: float = float(sp[0])
		var thk3: float = float(sp[1])
		var hgt3: float = float(sp[2])
		var yaw3: float = float(sp[3])
		place_xf = base_xf
		_mk_book_upright(bx3, y3, 0.22, dep3, thk3, hgt3, yaw3)
		bx3 += thk3 + 0.006

	# Tengah: gulungan kertas HORIZONTAL (piramida)
	place_xf = base_xf
	var r3: float = 0.036
	_mk_scroll(Vector3(-0.26, y3 + r3, z_s0), Vector3(-0.26, y3 + r3, z_s1), r3)
	_mk_scroll(Vector3(-0.16, y3 + r3, z_s0), Vector3(-0.16, y3 + r3, z_s1), r3)
	_mk_scroll(Vector3(-0.06, y3 + r3, z_s0), Vector3(-0.06, y3 + r3, z_s1), r3)
	_mk_scroll(Vector3(-0.21, y3 + r3 + 0.062, z_s0 + 0.01), Vector3(-0.21, y3 + r3 + 0.062, z_s1 - 0.01), r3)
	_mk_scroll(Vector3(-0.11, y3 + r3 + 0.062, z_s0 + 0.01), Vector3(-0.11, y3 + r3 + 0.062, z_s1 - 0.01), r3)
	_mk_scroll(Vector3(-0.16, y3 + r3 + 0.124, z_s0 + 0.02), Vector3(-0.16, y3 + r3 + 0.124, z_s1 - 0.02), r3)
	# Tambahan 2 scroll sejajar di kanannya
	_mk_scroll(Vector3(0.04, y3 + r3, z_s0), Vector3(0.04, y3 + r3, z_s1), r3)
	_mk_scroll(Vector3(0.13, y3 + r3, z_s0), Vector3(0.13, y3 + r3, z_s1), r3)
	_mk_scroll(Vector3(0.085, y3 + r3 + 0.062, z_s0 + 0.01), Vector3(0.085, y3 + r3 + 0.062, z_s1 - 0.01), r3)

	# Kanan: tumpukan lembaran kertas + 2 buku rebah
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(-5.0)), Vector3(0.46, y3, 0.22))
	_mk_paper_stack(0.32, 0.22, 5)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(6.0)), Vector3(0.46, y3 + 0.055, 0.22))
	_mk_book(0.24, 0.052, 0.18)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(-4.0)), Vector3(0.74, y3, 0.22))
	_mk_book(0.22, 0.048, 0.17)
	place_xf = base_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(7.0)), Vector3(0.75, y3 + 0.048, 0.21))
	_mk_book(0.20, 0.046, 0.16)

	# Kembalikan transform ke posisi rak semula
	place_xf = base_xf


func _mk_paper_stack(w: float, d: float, layers: int = 4) -> void:
	# Tumpukan lembaran kertas/plano lokal, alas y=0
	for i in layers:
		var y_off: float = float(i) * 0.011
		var yaw: float = deg_to_rad(-4.0 + float((i * 7) % 11))
		var ox: float = 0.008 * float((i % 3) - 1)
		var oz: float = 0.006 * float(((i + 1) % 3) - 1)
		obox(Transform3D(Basis(Vector3.UP, yaw), Vector3(ox, y_off + 0.006, oz)), Vector3(w, 0.010, d))


func _mk_book_upright(px: float, y_base: float, pz: float, depth_x: float, thick: float, height: float, yaw_deg: float = 0.0) -> void:
	var prev_xf := place_xf
	# X_local -> +Z (tebal buku ke depan/belakang), Y_local -> +X (tebal punggung), Z_local -> +Y (tinggi buku)
	var stand_basis := Basis(Vector3(0.0, 0.0, 1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0))
	var yaw_b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var b := yaw_b * stand_basis
	var pos := Vector3(px, y_base + height * 0.5, pz)
	place_xf = prev_xf * Transform3D(b, pos)
	_mk_book(depth_x, thick, height)
	place_xf = prev_xf
	

func _mk_fireplace(top: float) -> void:
	boxb(-1.5, 1.5, 0.0, 0.35, 0.0, 1.25)
	boxb(-1.3, -0.8, 0.35, 2.7, 0.0, 1.0)
	boxb(0.8, 1.3, 0.35, 2.7, 0.0, 1.0)
	boxb(-0.8, 0.8, 0.35, 2.2, 0.0, 0.25)
	boxb(-1.35, 1.35, 2.2, 2.7, 0.0, 1.1)
	boxb(-0.8, 0.8, 2.7, top, 0.0, 0.9)


func _mk_world_map() -> void:
	boxb(-2.0, 2.0, 1.2, 3.6, 0.0, 0.06)
	boxb(-2.1, 2.1, 1.1, 1.2, 0.0, 0.1)
	boxb(-2.1, 2.1, 3.6, 3.7, 0.0, 0.1)
	boxb(-2.1, -2.0, 1.1, 3.7, 0.0, 0.1)
	boxb(2.0, 2.1, 1.1, 3.7, 0.0, 0.1)


func _mk_emblem() -> void:
	prism([Vector3(-0.7, 0.8, 0.0), Vector3(0.7, 0.8, 0.0), Vector3(0.7, -0.2, 0.0), Vector3(0.0, -1.0, 0.0), Vector3(-0.7, -0.2, 0.0)], Vector3(0.0, 0.0, 0.12))
	obox(Transform3D(Basis(Vector3.BACK, deg_to_rad(45.0)), Vector3(0.0, 0.2, 0.15)), Vector3(0.14, 2.2, 0.08))
	obox(Transform3D(Basis(Vector3.BACK, deg_to_rad(-45.0)), Vector3(0.0, 0.2, 0.15)), Vector3(0.14, 2.2, 0.08))
	boxb(-1.3, 1.3, -1.6, -1.1, 0.0, 0.15)


# ============================================================
#  HELPER CHANDELIER 2 TINGKAT (CINCIN + LILIN + RANTAI)
# ============================================================
func _ch_band(r: float, y0: float, y1: float, th: float, n: int = 24) -> void:
	var yc: float = (y0 + y1) * 0.5
	var h: float = y1 - y0
	for i in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var am: float = (a0 + a1) * 0.5
		var seg_len: float = r * (a1 - a0) * 1.06
		var c: Vector3 = Vector3(cos(am) * r, yc, sin(am) * r)
		var tang: Vector3 = Vector3(-sin(am), 0.0, cos(am))
		var z_in: Vector3 = tang.cross(Vector3.UP)
		var b: Basis = Basis(tang, Vector3.UP, z_in)
		obox(Transform3D(b, c), Vector3(seg_len, h, th))


func _ch_ring_rim(r: float, y: float, tube_r: float, n: int = 24) -> void:
	for i in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var p0 := Vector3(cos(a0) * r, y, sin(a0) * r)
		var p1 := Vector3(cos(a1) * r, y, sin(a1) * r)
		cyl(p0, p1, tube_r, 6)


func _ch_curve3(p0: Vector3, p1: Vector3, p2: Vector3, tube_r: float, segs: int = 5) -> void:
	var prev := p0
	for i in range(1, segs + 1):
		var t: float = float(i) / float(segs)
		var u: float = 1.0 - t
		var pt: Vector3 = p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t)
		cyl(prev, pt, tube_r, 6)
		prev = pt


func _ch_crystal(pos: Vector3, length: float, sc: float = 1.0) -> void:
	var bot: Vector3 = pos + Vector3(0.0, -length, 0.0)
	cyl(pos, bot, 0.008 * sc, 5)
	vcone(bot.x, bot.z, bot.y - 0.06 * sc, bot.y, 0.015 * sc, 0.036 * sc, 6)
	vcone(bot.x, bot.z, bot.y - 0.18 * sc, bot.y - 0.06 * sc, 0.036 * sc, 0.004, 6)


func _ch_candle(ang: float, r: float, y: float, sc: float = 1.0) -> void:
	var px: float = cos(ang) * r
	var pz: float = sin(ang) * r
	vcone(px, pz, y, y + 0.03 * sc, 0.13 * sc, 0.08 * sc, 10)
	vcone(px, pz, y + 0.03 * sc, y + 0.06 * sc, 0.08 * sc, 0.06 * sc, 10)
	vcone(px, pz, y + 0.06 * sc, y + 0.14 * sc, 0.045 * sc, 0.038 * sc, 8)
	vcone(px, pz, y + 0.14 * sc, y + 0.34 * sc, 0.034 * sc, 0.030 * sc, 8)
	vcone(px, pz, y + 0.34 * sc, y + 0.40 * sc, 0.020 * sc, 0.042 * sc, 8)
	vcone(px, pz, y + 0.40 * sc, y + 0.52 * sc, 0.042 * sc, 0.004, 8)


func _ch_chain_link(y_center: float, plane_rot_deg: float, link_h: float, link_w: float, tube_r: float) -> void:
	var rot_b := Basis(Vector3.UP, deg_to_rad(plane_rot_deg))
	var n_seg := 8
	var pts: Array = []
	for i in n_seg:
		var a: float = TAU * float(i) / float(n_seg)
		var lx: float = cos(a) * (link_w * 0.5)
		var ly: float = sin(a) * (link_h * 0.5)
		pts.append(rot_b * Vector3(lx, 0.0, 0.0) + Vector3(0.0, y_center + ly, 0.0))
	for i in n_seg:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[(i + 1) % n_seg]
		cyl(p0, p1, tube_r, 6)


func _ch_tilted_cone(base: Vector3, rot_basis: Basis, y0: float, y1: float, r0: float, r1: float, n: int = 12) -> void:
	var ring: Array = []
	for i in n:
		var a := TAU * float(i) / float(n)
		ring.append(base + rot_basis * Vector3(cos(a) * r0, y0, sin(a) * r0))
	prism(ring, rot_basis * Vector3(0.0, y1 - y0, 0.0))


func _mk_chandelier() -> void:
	var R1 := 1.72
	var R2 := 1.05
	var y_top_hub := 1.08
	var y_bot_hub := -0.68

	# --- 1. TIER ATAS (CINCIN BESAR, 5 LILIN) ---
	_ch_band(R1, -0.085, 0.085, 0.075, 24)
	_ch_ring_rim(R1 + 0.036, 0.085, 0.018, 24)
	_ch_ring_rim(R1 + 0.036, -0.085, 0.018, 24)

	for i in 5:
		var ang: float = TAU * float(i) / 5.0
		var r_cup: float = R1 + 0.16
		var y_cup: float = 0.16
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p0 := dir * R1 + Vector3(0.0, 0.04, 0.0)
		var p2 := dir * r_cup + Vector3(0.0, y_cup - 0.02, 0.0)
		var p1 := dir * ((R1 + r_cup) * 0.5) + Vector3(0.0, 0.10, 0.0)
		_ch_curve3(p0, p1, p2, 0.022, 4)
		_ch_candle(ang, r_cup, y_cup, 1.02)

		var cpos := Vector3(cos(ang) * (r_cup - 0.02), y_cup - 0.05, sin(ang) * (r_cup - 0.02))
		_ch_crystal(cpos, 0.32, 1.05)

		var ang_mid: float = ang + TAU / 10.0
		var dmid := Vector3(cos(ang_mid), 0.0, sin(ang_mid))
		var q0 := dmid * (R1 + 0.02) + Vector3(0.0, 0.09, 0.0)
		var q1 := dmid * (R1 + 0.08) + Vector3(0.0, 0.0, 0.0)
		var q2 := dmid * (R1 + 0.02) + Vector3(0.0, -0.06, 0.0)
		_ch_curve3(q0, q1, q2, 0.014, 3)

	for i in 5:
		var ang: float = TAU * float(i) / 5.0
		var p_hub := Vector3(cos(ang) * 0.10, y_top_hub - 0.04, sin(ang) * 0.10)
		var p_ring := Vector3(cos(ang) * (R1 - 0.02), 0.08, sin(ang) * (R1 - 0.02))
		cyl(p_hub, p_ring, 0.022, 6)
		vcone(p_ring.x, p_ring.z, 0.05, 0.12, 0.032, 0.016, 6)

	# --- 2. TIER BAWAH (CINCIN KECIL, 3 LILIN) ---
	_ch_band(R2, -0.59, -0.45, 0.065, 20)
	_ch_ring_rim(R2 + 0.032, -0.45, 0.016, 20)
	_ch_ring_rim(R2 + 0.032, -0.59, 0.016, 20)

	for i in 3:
		var ang: float = TAU * (float(i) + 0.5) / 3.0
		var r_cup: float = R2 + 0.15
		var y_cup: float = -0.36
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p0 := dir * R2 + Vector3(0.0, -0.48, 0.0)
		var p2 := dir * r_cup + Vector3(0.0, y_cup - 0.02, 0.0)
		var p1 := dir * ((R2 + r_cup) * 0.5) + Vector3(0.0, -0.40, 0.0)
		_ch_curve3(p0, p1, p2, 0.020, 4)
		_ch_candle(ang, r_cup, y_cup, 0.94)

		var cpos := Vector3(cos(ang) * (r_cup - 0.02), y_cup - 0.05, sin(ang) * (r_cup - 0.02))
		_ch_crystal(cpos, 0.26, 0.95)

	for i in 6:
		var ang: float = TAU * float(i) / 6.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var p_hub_b := dir * 0.10 + Vector3(0.0, y_bot_hub, 0.0)
		var p_low := dir * R2 + Vector3(0.0, -0.54, 0.0)
		var p_mid := dir * (R2 * 0.55) + Vector3(0.0, y_bot_hub + 0.18, 0.0)
		_ch_curve3(p_hub_b, p_mid, p_low, 0.022, 4)

	for i in 6:
		var ang: float = TAU * float(i) / 6.0
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var pa := dir * R2 + Vector3(0.0, -0.52, 0.0)
		var pb := dir * (R1 * 0.72) + Vector3(0.0, -0.32, 0.0)
		var pc := dir * R1 + Vector3(0.0, -0.04, 0.0)
		_ch_curve3(pa, pb, pc, 0.018, 4)

	# --- 3. TIANG TENGAH, HUB ATAS & BAWAH, FINIAL ---
	cyl(Vector3(0.0, y_bot_hub, 0.0), Vector3(0.0, y_top_hub, 0.0), 0.045, 10)
	epris(Vector3(0.0, -0.10, 0.0), 0.11, 0.11, 0.06, 10)
	epris(Vector3(0.0, 0.35, 0.0), 0.09, 0.09, 0.05, 10)

	vcone(0.0, 0.0, y_top_hub - 0.08, y_top_hub + 0.04, 0.09, 0.14, 10)
	vcone(0.0, 0.0, y_top_hub + 0.04, y_top_hub + 0.16, 0.14, 0.10, 10)
	vcone(0.0, 0.0, y_top_hub + 0.16, y_top_hub + 0.25, 0.10, 0.045, 8)

	vcone(0.0, 0.0, y_bot_hub - 0.04, y_bot_hub + 0.10, 0.13, 0.13, 10)
	vcone(0.0, 0.0, y_bot_hub - 0.16, y_bot_hub - 0.04, 0.065, 0.13, 10)
	vcone(0.0, 0.0, y_bot_hub - 0.26, y_bot_hub - 0.16, 0.035, 0.065, 8)
	_ch_crystal(Vector3(0.0, y_bot_hub - 0.26, 0.0), 0.24, 1.3)

	# --- 4. RANTAI GANTUNGAN + DUDUKAN MIRING MENEMPEL ATAP ---
	var roof_ang := atan2(5.5, 9.05)
	var roof_under_local := 7.55
	var roof_b := Basis(Vector3.RIGHT, roof_ang)

	_ch_tilted_cone(Vector3(0.0, roof_under_local, 0.0), roof_b, 0.06, -0.02, 0.26, 0.21, 16)
	_ch_tilted_cone(Vector3(0.0, roof_under_local, 0.0), roof_b, -0.02, -0.16, 0.21, 0.055, 16)
	_ch_tilted_cone(Vector3(0.0, roof_under_local, 0.0), roof_b, -0.16, -0.23, 0.075, 0.048, 12)

	cyl(Vector3(0.0, roof_under_local - 0.25, 0.0), Vector3(0.0, roof_under_local + 0.04, 0.0), 0.022, 8)
	_ch_chain_link(roof_under_local - 0.28, 0.0, 0.12, 0.07, 0.012)

	var chain_start_y: float = y_top_hub + 0.25
	var chain_end_y: float = roof_under_local - 0.34
	var link_h: float = 0.26
	var link_w: float = 0.11
	var tube_r: float = 0.015
	var span: float = chain_end_y - chain_start_y
	var links: int = int(ceil(span / 0.19))
	var step_y: float = span / float(links)
	for i in links:
		var yc: float = chain_start_y + (float(i) + 0.5) * step_y
		var rot_deg: float = 0.0 if (i % 2 == 0) else 90.0
		_ch_chain_link(yc, rot_deg, link_h, link_w, tube_r)


func _mk_crate() -> void:
	# Peti penyimpanan terbuka kubus 0.50 x 0.50 x 0.50 m, alas y=0, menghadap +Z
	var hx := 0.25
	var hz := 0.25
	var h_top := 0.50
	var post := 0.036
	var plank := 0.022

	# Dasar peti
	boxb(-hx, hx, 0.0, 0.045, -hz, hz)

	# 4 Tiang sudut
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var sxf: float = float(sx)
			var szf: float = float(sz)
			var cxp: float = sxf * (hx - post * 0.5)
			var czp: float = szf * (hz - post * 0.5)
			boxb(cxp - post * 0.5, cxp + post * 0.5, 0.0, h_top, czp - post * 0.5, czp + post * 0.5)

	# Dinding depan (+Z) & belakang (-Z): 2 papan horizontal + rel atas
	for sz in [-1.0, 1.0]:
		var szf: float = float(sz)
		var zc: float = szf * (hz - post - plank * 0.5)
		boxb(-hx + post, hx - post, 0.045, 0.20, zc - plank * 0.5, zc + plank * 0.5)
		boxb(-hx + post, hx - post, 0.22, 0.38, zc - plank * 0.5, zc + plank * 0.5)
		boxb(-hx, hx, 0.44, h_top, zc - plank * 0.5, zc + plank * 0.5)

	# Diagonal brace di sisi depan (+Z) & belakang (-Z)
	for sz in [-1.0, 1.0]:
		var szf: float = float(sz)
		var zb: float = szf * (hz - post + 0.01)
		var ang: float = deg_to_rad(szf * 28.0)
		obox(Transform3D(Basis(Vector3.BACK, ang), Vector3(0.0, 0.25, zb)), Vector3(0.42, 0.065, 0.03))

	# Dinding samping kiri (-X) & kanan (+X): papan + rel atas dengan celah pegangan
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var xc: float = sxf * (hx - post - plank * 0.5)
		boxb(xc - plank * 0.5, xc + plank * 0.5, 0.045, 0.20, -hz + post, hz - post)
		boxb(xc - plank * 0.5, xc + plank * 0.5, 0.22, 0.38, -hz + post, hz - post)
		boxb(xc - plank * 0.5, xc + plank * 0.5, 0.44, h_top, -hz, -0.09)
		boxb(xc - plank * 0.5, xc + plank * 0.5, 0.44, h_top, 0.09, hz)
		boxb(xc - plank * 0.5, xc + plank * 0.5, 0.38, 0.44, -0.09, 0.09)

	# --- ISI: TUMPUKAN BUKU (kiri-belakang) ---
	var prev_xf := place_xf
	var books: Array = [
		[Vector3(-0.10, 0.045, -0.03), 0.22, 0.042, 0.16, 8.0],
		[Vector3(-0.08, 0.087, -0.02), 0.20, 0.044, 0.15, -6.0],
		[Vector3(-0.11, 0.131, -0.04), 0.21, 0.042, 0.16, 12.0],
		[Vector3(-0.09, 0.173, -0.03), 0.18, 0.046, 0.14, -9.0],
		[Vector3(-0.10, 0.219, -0.03), 0.20, 0.040, 0.15, 5.0]
	]
	for b in books:
		var bp: Vector3 = b[0]
		var bw: float = float(b[1])
		var bt: float = float(b[2])
		var bd: float = float(b[3])
		var br: float = float(b[4])
		place_xf = prev_xf * Transform3D(Basis(Vector3.UP, deg_to_rad(br)), bp)
		_mk_book(bw, bt, bd)

	# Buku berdiri miring di sisi kanan-belakang
	place_xf = prev_xf * Transform3D(Basis(Vector3.BACK, deg_to_rad(-16.0)).rotated(Vector3.UP, deg_to_rad(12.0)), Vector3(0.12, 0.05, -0.10))
	_mk_book(0.20, 0.044, 0.15)
	place_xf = prev_xf * Transform3D(Basis(Vector3.BACK, deg_to_rad(-13.0)).rotated(Vector3.UP, deg_to_rad(-8.0)), Vector3(0.13, 0.07, -0.04))
	_mk_book(0.18, 0.042, 0.14)
	place_xf = prev_xf

	# --- ISI: GULUNGAN KERTAS / SCROLL (sisi depan & kanan) ---
	obox(Transform3D(Basis(Vector3.UP, deg_to_rad(-10.0)), Vector3(0.03, 0.055, 0.06)), Vector3(0.26, 0.010, 0.18))

	_mk_scroll(Vector3(-0.07, 0.090, 0.12), Vector3(0.17, 0.090, 0.12), 0.032)
	_mk_scroll(Vector3(-0.09, 0.086, 0.17), Vector3(0.14, 0.086, 0.16), 0.028)
	_mk_scroll(Vector3(-0.02, 0.150, 0.14), Vector3(0.15, 0.150, 0.12), 0.030)
	_mk_scroll(Vector3(-0.15, 0.088, 0.18), Vector3(-0.01, 0.088, 0.19), 0.027)

	# Gulungan tegak/miring di sudut kiri-depan
	_mk_scroll(Vector3(-0.16, 0.085, 0.12), Vector3(-0.13, 0.36, 0.15), 0.030)
	_mk_scroll(Vector3(-0.13, 0.085, 0.18), Vector3(-0.10, 0.33, 0.19), 0.026)

func _mk_book(w: float, t: float, d: float) -> void:
	# Buku lokal: alas di y=0, punggung buku di sisi -X
	boxb(-w * 0.5, w * 0.5, 0.0, 0.012, -d * 0.5, d * 0.5)                       # cover bawah
	boxb(-w * 0.5 + 0.015, w * 0.5 - 0.015, 0.012, t - 0.012, -d * 0.5 + 0.015, d * 0.5 - 0.015)  # halaman
	boxb(-w * 0.5, w * 0.5, t - 0.012, t, -d * 0.5, d * 0.5)                       # cover atas
	boxb(-w * 0.5, -w * 0.5 + 0.018, 0.0, t, -d * 0.5, d * 0.5)                    # punggung buku


func _mk_scroll(p0: Vector3, p1: Vector3, r: float) -> void:
	# Gulungan kertas/scroll dengan ikatan di tengah dan inti gulungan di kedua ujung
	cyl(p0, p1, r, 10)
	var d: Vector3 = p1 - p0
	var dir: Vector3 = d.normalized()
	# Inti gulungan sedikit menonjol di ujung
	cyl(p0 - dir * 0.012, p0 + dir * 0.015, r * 0.62, 8)
	cyl(p1 - dir * 0.015, p1 + dir * 0.012, r * 0.62, 8)
	# Pita pengikat tengah
	var mid: Vector3 = (p0 + p1) * 0.5
	cyl(mid - dir * 0.018, mid + dir * 0.018, r + 0.005, 10)
	

# ============================================================
#  HELPER WEAPON RACK (VARIAN SENJATA)
# ============================================================
func _wr_shaft(x: float, y0: float, y1: float, r: float = 0.024) -> void:
	cyl(Vector3(x, y0, 0.0), Vector3(x, y1, 0.0), r, 10)


func _wr_band(x: float, y: float, r: float = 0.031) -> void:
	epris(Vector3(x, y - 0.015, 0.0), r, r, 0.030, 12)


func _wr_socket(x: float, y: float, r: float = 0.030, h: float = 0.11) -> void:
	vcone(x, 0.0, y, y + h * 0.55, r, r * 0.90, 12)
	vcone(x, 0.0, y + h * 0.55, y + h, r * 0.90, r * 0.58, 12)


func _wr_leaf(x: float, y: float, h: float, w: float, t: float = 0.028) -> void:
	# Bilah tombak 3D belah ketupat (4 facet) yang meruncing sempurna ke satu titik
	var specs: Array = [
		[0.00, w * 0.16, t * 0.42],   # pangkal di atas socket
		[0.14, w * 0.36, t * 0.78],
		[0.30, w * 0.55, t * 1.00],   # bahu terlebar
		[0.66, w * 0.34, t * 0.60],
		[0.88, w * 0.13, t * 0.22],
		[1.00, 0.001, 0.001]          # ujung runcing sempurna
	]
	var rings: Array = []
	for sp in specs:
		var ty: float = float(sp[0])
		var hw: float = float(sp[1])
		var ht: float = float(sp[2])
		var yy: float = y + h * ty
		rings.append([
			Vector3(x - hw, yy, 0.0),
			Vector3(x, yy, ht),
			Vector3(x + hw, yy, 0.0),
			Vector3(x, yy, -ht)
		])
	var m: int = rings.size()
	for k in range(m - 1):
		var a: Array = rings[k]
		var b: Array = rings[k + 1]
		var cen: Vector3 = Vector3.ZERO
		for i in 4:
			cen += (a[i] as Vector3) + (b[i] as Vector3)
		cen /= 8.0
		for i in 4:
			var j: int = (i + 1) % 4
			_face([a[i], a[j], b[j], b[i]], cen)
	# Tutup pangkal bilah
	_face(rings[0], Vector3(x, y + 0.005, 0.0))


func _wr_axe_blade(x: float, cy: float, h: float, reach: float, t: float = 0.022) -> void:
	# Bilah kapak bentuk D konveks, memanjang ke +X
	var p: Array = [
		[x + 0.025, cy - h * 0.46],
		[x + reach * 0.42, cy - h * 0.40],
		[x + reach * 0.78, cy - h * 0.22],
		[x + reach, cy],
		[x + reach * 0.82, cy + h * 0.26],
		[x + reach * 0.45, cy + h * 0.42],
		[x + 0.025, cy + h * 0.50],
		[x + 0.025, cy - h * 0.46]
	]
	var ring: Array = []
	for i in range(p.size() - 1):
		var a: Array = p[i]
		ring.append(Vector3(float(a[0]), float(a[1]), -t * 0.5))
	prism(ring, Vector3(0.0, 0.0, t))
	# bevel tepi potong (strip tipis)
	boxb(x + reach * 0.78, x + reach + 0.006, cy - h * 0.16, cy + h * 0.16, -t * 0.42, t * 0.42)
	boxb(x + 0.020, x + 0.055, cy - h * 0.50, cy + h * 0.54, -t * 0.6, t * 0.6)



func _rivet(p: Vector3, r: float = 0.010) -> void:
	boxb(p.x - r, p.x + r, p.y - r, p.y + r, p.z - r, p.z + r)

# ============================================================
#  WEAPON RACK (RANGKIR KAYU + 6 SENJATA VARIATIF)
# ============================================================
func _mk_weapon_rack() -> void:
	# --- 1. RANGKA RAK ---
	boxb(-1.10, 1.10, 0.0, 0.10, -0.22, 0.22)
	boxb(-1.14, -0.96, 0.0, 0.14, -0.25, 0.25)
	boxb(0.96, 1.14, 0.0, 0.14, -0.25, 0.25)
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		boxb(sf * 1.03 - 0.055, sf * 1.03 + 0.055, 0.10, 2.34, -0.16, 0.16)
		boxb(sf * 1.03 - 0.075, sf * 1.03 + 0.075, 2.34, 2.40, -0.18, 0.18)
		boxb(sf * 1.03 - 0.065, sf * 1.03 + 0.065, 0.10, 0.17, -0.18, 0.18)
		boxb(sf * 1.03 - 0.065, sf * 1.03 + 0.065, 1.42, 1.58, -0.18, 0.18)
	boxb(-0.97, 0.97, 0.95, 2.20, -0.13, -0.05)
	for gx in [-0.65, -0.32, 0.0, 0.32, 0.65]:
		var gxf: float = float(gx)
		boxb(gxf - 0.004, gxf + 0.004, 0.96, 2.19, -0.052, -0.044)
	boxb(-0.99, 0.99, 2.20, 2.30, -0.15, 0.15)
	boxb(-0.99, 0.99, 2.28, 2.33, -0.17, 0.17)
	boxb(-0.97, 0.97, 1.42, 1.58, -0.02, 0.10)
	boxb(-0.97, 0.97, 1.56, 1.60, -0.04, 0.13)
	for gx in [-0.97, -0.32, 0.32, 0.97]:
		var gxf2: float = float(gx)
		boxb(gxf2 - 0.012, gxf2 + 0.012, 1.44, 1.56, 0.10, 0.125)
		boxb(gxf2 - 0.008, gxf2 + 0.008, 1.492, 1.508, 0.120, 0.136)

	var xs: Array = [-0.80, -0.48, -0.16, 0.16, 0.44, 0.72]
	for xv in xs:
		var xf: float = float(xv)
		epris(Vector3(xf, 0.10, 0.0), 0.050, 0.050, 0.075, 12)
		boxb(xf - 0.052, xf - 0.028, 1.42, 1.58, -0.03, 0.145)
		boxb(xf + 0.028, xf + 0.052, 1.42, 1.58, -0.03, 0.145)
		boxb(xf - 0.052, xf + 0.052, 1.42, 1.45, 0.11, 0.15)

	# --- 2. TOMBAK DAUN 1 (x = -0.80) -> ujung 2.14 ---
	var x1: float = -0.80
	_wr_shaft(x1, 0.12, 1.74, 0.024)
	_wr_band(x1, 0.32)
	_wr_band(x1, 1.26)
	_wr_socket(x1, 1.74)
	_wr_leaf(x1, 1.85, 0.29, 0.120)

	# --- 3. TOMBAK DAUN 2 (x = -0.48) -> ujung 2.14 ---
	var x2: float = -0.48
	_wr_shaft(x2, 0.12, 1.74, 0.023)
	_wr_band(x2, 0.28)
	_wr_band(x2, 1.24)
	_wr_socket(x2, 1.74)
	_wr_leaf(x2, 1.85, 0.29, 0.100)

	# --- 4. HALBERD (x = -0.16) -> ujung 2.13 ---
	var x3: float = -0.16
	_wr_shaft(x3, 0.12, 1.74, 0.025)
	_wr_band(x3, 0.30)
	_wr_band(x3, 1.22)
	_wr_socket(x3, 1.74, 0.032, 0.11)
	_wr_leaf(x3, 1.85, 0.28, 0.092)
	# Kait samping (+X)
	cyl(Vector3(x3 + 0.03, 1.95, 0.0), Vector3(x3 + 0.11, 1.98, 0.0), 0.015, 8)
	cyl(Vector3(x3 + 0.11, 1.98, 0.0), Vector3(x3 + 0.19, 1.94, 0.0), 0.013, 8)
	cyl(Vector3(x3 + 0.19, 1.94, 0.0), Vector3(x3 + 0.22, 1.87, 0.0), 0.010, 8)
	vcone(x3 + 0.22, 0.0, 1.87, 1.80, 0.010, 0.003, 8)
	# Duri belakang (-X)
	boxb(x3 - 0.12, x3 - 0.03, 1.945, 1.975, -0.008, 0.008)
	obox(Transform3D(Basis(Vector3.BACK, deg_to_rad(-14.0)), Vector3(x3 - 0.095, 1.96, 0.0)), Vector3(0.10, 0.024, 0.014))

	# --- 5. TOMBAK BERSAYAP (x = 0.16) -> ujung 2.14 ---
	var x4: float = 0.16
	_wr_shaft(x4, 0.12, 1.74, 0.024)
	_wr_band(x4, 0.31)
	_wr_band(x4, 1.25)
	_wr_socket(x4, 1.74)
	_wr_leaf(x4, 1.85, 0.29, 0.096)
	# Sayap/lugs kiri-kanan
	boxb(x4 - 0.085, x4 - 0.038, 1.875, 1.915, -0.008, 0.008)
	boxb(x4 + 0.038, x4 + 0.085, 1.875, 1.915, -0.008, 0.008)
	vcone(x4 - 0.09, 0.0, 1.895, 1.895, 0.012, 0.004, 6)
	vcone(x4 + 0.09, 0.0, 1.895, 1.895, 0.012, 0.004, 6)

	# --- 6. TONGKAT / POLEARM POLOS (x = 0.44) -> ujung 2.14 ---
	var x5: float = 0.44
	_wr_shaft(x5, 0.12, 2.00, 0.026)
	_wr_band(x5, 0.30, 0.033)
	_wr_band(x5, 1.24, 0.033)
	_wr_band(x5, 1.92, 0.033)
	epris(Vector3(x5, 2.00, 0.0), 0.040, 0.040, 0.045, 12)
	vcone(x5, 0.0, 2.045, 2.14, 0.028, 0.004, 10)

	# --- 7. KAPAK BESAR (x = 0.72) -> puncak 2.14 ---
	var x6: float = 0.72
	_wr_shaft(x6, 0.12, 1.74, 0.026)
	_wr_band(x6, 0.30, 0.033)
	_wr_band(x6, 1.24, 0.033)
	_wr_band(x6, 1.64, 0.033)
	_wr_axe_blade(x6, 1.90, 0.40, 0.235)
	boxb(x6 - 0.026, x6 + 0.026, 1.74, 2.02, -0.018, 0.018)
	vcone(x6, 0.0, 2.02, 2.14, 0.022, 0.004, 8)
	obox(Transform3D(Basis(Vector3.BACK, deg_to_rad(10.0)), Vector3(x6 - 0.10, 1.90, 0.0)), Vector3(0.14, 0.030, 0.018))
	boxb(x6 - 0.038, x6 + 0.038, 1.66, 1.80, -0.014, 0.014)
	boxb(x6 - 0.008, x6 + 0.008, 1.692, 1.708, 0.008, 0.024)
	boxb(x6 - 0.008, x6 + 0.008, 1.752, 1.768, 0.008, 0.024)
	
	

# ============================================================
#  GANTUNGAN BUSUR + QUIVER (dinding belakang armory)
#  Origin lokal = muka dinding, y = tinggi dari lantai,
#  +Z = ke dalam ruangan, +X = kanan player yang menghadap dinding.
# ============================================================
func _mk_bow_quiver_mount() -> void:
	var prev_xf := place_xf

	# ---------- parameter yang boleh digeser ----------
	var bow_x: float = -0.60   # posisi tali busur (atur jarak ke jendela kiri)
	var qv_x: float = 0.10      # posisi dasar quiver (atur jarak ke tembok kanan)

	# ======================================================
	#  1. BUSUR (panjang ~1.6 m, dari y = 1.08 sampai 2.62)
	# ======================================================
	var bow_y0: float = 1.08
	var bow_chord: float = 1.54
	var bow_sag: float = 0.20
	var bow_z0: float = 0.06     # ujung bawah nyaris menempel dinding
	var bow_z1: float = 0.14     # ujung atas di dekat pengait
	var bow_n := 20
	var pts: Array = []
	for i in bow_n + 1:
		var t: float = float(i) / float(bow_n)
		pts.append(Vector3(bow_x + bow_sag * 4.0 * t * (1.0 - t), bow_y0 + bow_chord * t, bow_z0 + (bow_z1 - bow_z0) * t))

	# Lengkung busur: segmen silinder, menipis ke ujung
	for i in bow_n:
		var pa: Vector3 = pts[i]
		var pb: Vector3 = pts[i + 1]
		var tm: float = (float(i) + 0.5) / float(bow_n)
		var rr: float = 0.010 + 0.012 * sin(PI * tm)
		var dd: Vector3 = (pb - pa).normalized()
		cyl(pa, pb + dd * 0.006, rr, 6)

	# Ujung busur (tempat tali)
	var tip0: Vector3 = pts[0]
	var tip1: Vector3 = pts[bow_n]
	var pn0: Vector3 = pts[1]
	var pn1: Vector3 = pts[bow_n - 1]
	cyl(tip0, tip0 + (tip0 - pn0).normalized() * 0.025, 0.012, 6)
	cyl(tip1, tip1 + (tip1 - pn1).normalized() * 0.025, 0.012, 6)

	# Pegangan berlilit kulit di tengah
	var g0: Vector3 = pts[9]
	var g1: Vector3 = pts[11]
	var gd: Vector3 = (g1 - g0).normalized()
	cyl(g0, g1, 0.029, 8)
	cyl(g0 - gd * 0.012, g0 + gd * 0.012, 0.033, 8)
	cyl(g1 - gd * 0.012, g1 + gd * 0.012, 0.033, 8)

	# Tali busur
	cyl(tip0, tip1, 0.0035, 4)

	# Plat kayu + pengait busur (pengait menembus celah antara tali dan lengan atas)
	var bh_t: float = 0.92
	var bh_y: float = bow_y0 + bow_chord * bh_t
	var bh_x: float = bow_x + bow_sag * 2.0 * bh_t * (1.0 - bh_t)
	boxb(bh_x - 0.055, bh_x + 0.055, bh_y - 0.18, bh_y + 0.12, 0.0, 0.03)
	boxb(bh_x - 0.045, bh_x + 0.045, bh_y - 0.17, bh_y + 0.11, 0.03, 0.038)
	_rivet(Vector3(bh_x, bh_y + 0.075, 0.040), 0.011)
	_rivet(Vector3(bh_x, bh_y - 0.11, 0.040), 0.011)
	cyl(Vector3(bh_x, bh_y, 0.02), Vector3(bh_x, bh_y, 0.17), 0.015, 6)
	cyl(Vector3(bh_x, bh_y, 0.17), Vector3(bh_x, bh_y + 0.03, 0.20), 0.015, 6)
	cyl(Vector3(bh_x, bh_y + 0.03, 0.20), Vector3(bh_x, bh_y + 0.14, 0.20), 0.015, 6)

	# ======================================================
	#  2. QUIVER (badan 0.62 m, miring 10 derajat, 8 panah)
	# ======================================================
	var q_len: float = 0.62
	var q_rb: float = 0.080
	var q_rt: float = 0.072
	var q_sl: float = (q_rt - q_rb) / q_len
	var q_tilt: float = 10.0
	var q_pos := Vector3(qv_x, 1.50, 0.13)
	place_xf = prev_xf * Transform3D(Basis(Vector3.BACK, deg_to_rad(-q_tilt)), q_pos)

	# Badan, alas, pita bawah & atas, bibir mulut
	vcone(0.0, 0.0, 0.0, q_len, q_rb, q_rt, 12)
	vcone(0.0, 0.0, -0.012, 0.0, q_rb * 0.90, q_rb + 0.008, 12)
	vcone(0.0, 0.0, 0.0, 0.12, q_rb + 0.008, q_rb + q_sl * 0.12 + 0.008, 12)
	vcone(0.0, 0.0, 0.12, 0.135, q_rb + q_sl * 0.12 + 0.012, q_rb + q_sl * 0.135 + 0.012, 12)
	vcone(0.0, 0.0, q_len - 0.16, q_len - 0.145, q_rb + q_sl * (q_len - 0.16) + 0.012, q_rb + q_sl * (q_len - 0.145) + 0.012, 12)
	vcone(0.0, 0.0, q_len - 0.145, q_len - 0.04, q_rb + q_sl * (q_len - 0.145) + 0.008, q_rb + q_sl * (q_len - 0.04) + 0.008, 12)
	vcone(0.0, 0.0, q_len - 0.04, q_len + 0.005, q_rb + q_sl * (q_len - 0.04) + 0.013, q_rt + 0.016, 12)

	# Tambalan kulit berbentuk perisai di depan
	prism([Vector3(-0.05, 0.48, 0.045), Vector3(0.05, 0.48, 0.045), Vector3(0.05, 0.41, 0.045), Vector3(0.0, 0.355, 0.045), Vector3(-0.05, 0.41, 0.045)], Vector3(0.0, 0.0, 0.037))
	_rivet(Vector3(-0.032, 0.455, 0.083), 0.007)
	_rivet(Vector3(0.032, 0.455, 0.083), 0.007)

	# Paku kuningan di pita atas & bawah
	for sxv in [-0.045, 0.0, 0.045]:
		var sx: float = float(sxv)
		var rb_top: float = q_rb + q_sl * (q_len - 0.09) + 0.008
		var rb_bot: float = q_rb + q_sl * 0.06 + 0.008
		_rivet(Vector3(sx, q_len - 0.09, sqrt(maxf(rb_top * rb_top - sx * sx, 0.0)) + 0.002), 0.007)
		_rivet(Vector3(sx, 0.06, sqrt(maxf(rb_bot * rb_bot - sx * sx, 0.0)) + 0.002), 0.007)

	# 8 panah dengan 3 bulu masing-masing
	for i in 8:
		var rho: float = 0.0
		var ang: float = 0.0
		if i < 7:
			rho = 0.040
			ang = TAU * float(i) / 7.0 + 0.35
		var top_y: float = q_len + 0.20 + 0.015 * float((i * 5) % 4)
		var a0 := Vector3(rho * cos(ang), q_len - 0.22, rho * sin(ang))
		var a1 := Vector3(rho * 1.7 * cos(ang), top_y, rho * 1.7 * sin(ang))
		cyl(a0, a1, 0.0065, 5)
		var adir: Vector3 = (a1 - a0).normalized()
		cyl(a1 - adir * 0.010, a1 + adir * 0.006, 0.009, 5)
		var ab: Basis = Basis.looking_at(adir, Vector3.BACK)
		var v_c: Vector3 = a0.lerp(a1, 0.78)
		var v_l: float = a0.distance_to(a1) * 0.30
		for k in 3:
			var th2: float = TAU * float(k) / 3.0 + float(i) * 0.7
			var t_dir: Vector3 = ab.x * (-sin(th2)) + ab.y * cos(th2)
			var u_dir: Vector3 = ab.x * cos(th2) + ab.y * sin(th2)
			var vb: Basis = Basis(t_dir, u_dir, adir)
			obox(Transform3D(vb, v_c + u_dir * 0.009), Vector3(0.0025, 0.018, v_l))

	# ---------- tali, gesper, plat & pengait quiver (kembali ke frame dinding) ----------
	place_xf = prev_xf
	var qd := Vector3(sin(deg_to_rad(q_tilt)), cos(deg_to_rad(q_tilt)), 0.0)
	var qn := Vector3(-cos(deg_to_rad(q_tilt)), sin(deg_to_rad(q_tilt)), 0.0)
	var p_low: Vector3 = q_pos + qd * 0.10 + qn * (q_rb + q_sl * 0.10)
	var p_up: Vector3 = q_pos + qd * 0.50 + qn * (q_rb + q_sl * 0.50)
	var qh_x: float = (p_low.x + p_up.x) * 0.5
	var qh_y: float = 2.38

	boxb(qh_x - 0.055, qh_x + 0.055, qh_y - 0.18, qh_y + 0.12, 0.0, 0.03)
	boxb(qh_x - 0.045, qh_x + 0.045, qh_y - 0.17, qh_y + 0.11, 0.03, 0.038)
	_rivet(Vector3(qh_x, qh_y + 0.075, 0.040), 0.011)
	_rivet(Vector3(qh_x, qh_y - 0.11, 0.040), 0.011)
	cyl(Vector3(qh_x, qh_y, 0.02), Vector3(qh_x, qh_y, q_pos.z + 0.065), 0.015, 6)
	cyl(Vector3(qh_x, qh_y, q_pos.z + 0.065), Vector3(qh_x, qh_y + 0.03, q_pos.z + 0.085), 0.015, 6)
	cyl(Vector3(qh_x, qh_y + 0.03, q_pos.z + 0.085), Vector3(qh_x, qh_y + 0.14, q_pos.z + 0.085), 0.015, 6)
	boxb(qh_x - 0.020, qh_x + 0.020, qh_y - 0.026, qh_y + 0.026, q_pos.z - 0.022, q_pos.z + 0.022)

	var s_top := Vector3(qh_x, qh_y - 0.03, q_pos.z)
	for target in [p_low, p_up]:
		var tg: Vector3 = target
		var sdir: Vector3 = tg - s_top
		var slen: float = sdir.length()
		var sb: Basis = Basis.looking_at(sdir / slen, Vector3.BACK)
		obox(Transform3D(sb, (s_top + tg) * 0.5), Vector3(0.030, 0.010, slen + 0.01))
		_rivet(tg, 0.011)

	# Gesper + keeper di tali panjang
	var bc: Vector3 = s_top.lerp(p_low, 0.45)
	boxb(bc.x - 0.026, bc.x + 0.026, bc.y + 0.014, bc.y + 0.021, bc.z - 0.008, bc.z + 0.008)
	boxb(bc.x - 0.026, bc.x + 0.026, bc.y - 0.021, bc.y - 0.014, bc.z - 0.008, bc.z + 0.008)
	boxb(bc.x - 0.026, bc.x - 0.019, bc.y - 0.021, bc.y + 0.021, bc.z - 0.008, bc.z + 0.008)
	boxb(bc.x + 0.019, bc.x + 0.026, bc.y - 0.021, bc.y + 0.021, bc.z - 0.008, bc.z + 0.008)
	boxb(bc.x - 0.019, bc.x + 0.019, bc.y - 0.003, bc.y + 0.003, bc.z - 0.007, bc.z + 0.007)
	boxb(bc.x - 0.019, bc.x + 0.019, bc.y - 0.075, bc.y - 0.058, bc.z - 0.0085, bc.z + 0.0085)

	place_xf = prev_xf
	

# ============================================================
#  GANTUNGAN 3 PEDANG v2 (gaya pedang referensi, UJUNG BILAH KE BAWAH)
#  Bilah heksagonal meruncing dengan rusuk tengah, guard melengkung ke arah bilah,
#  grip berlilit, leher, pomel cakram dengan salib, kenop kecil di puncak.
#  Origin lokal = muka dinding, y = tinggi dari lantai,
#  +Z = ke dalam ruangan, +X = kanan player yang menghadap dinding.
#  Pedang tergantung pada guard di atas dua pasak kayu, bilah menggantung di depan dinding.
# ============================================================

# Bilah heksagonal: 7 cincin dari guard (y_top) ke ujung (y_tip, di bawah).
# hw = setengah lebar pangkal, ht = setengah tebal pangkal.
func _sw_blade(cx: float, zc: float, y_top: float, y_tip: float, hw: float, ht: float) -> void:
	var prof: Array = [
		[0.00, 1.00, 1.00],
		[0.12, 0.99, 1.00],
		[0.40, 0.88, 0.92],
		[0.68, 0.68, 0.78],
		[0.86, 0.43, 0.55],
		[0.95, 0.20, 0.35],
		[1.00, 0.03, 0.10]
	]
	var rings: Array = []
	for pr in prof:
		var yy: float = y_top + (y_tip - y_top) * float(pr[0])
		var w: float = hw * float(pr[1])
		var t: float = ht * float(pr[2])
		var rw: float = w * 0.14   # setengah lebar strip rusuk tengah
		rings.append([
			Vector3(cx - w, yy, zc),
			Vector3(cx - rw, yy, zc + t),
			Vector3(cx + rw, yy, zc + t),
			Vector3(cx + w, yy, zc),
			Vector3(cx + rw, yy, zc - t),
			Vector3(cx - rw, yy, zc - t)
		])
	for k in range(rings.size() - 1):
		var a: Array = rings[k]
		var b: Array = rings[k + 1]
		var cen: Vector3 = Vector3.ZERO
		for i in 6:
			cen += (a[i] as Vector3) + (b[i] as Vector3)
		cen /= 12.0
		for i in 6:
			var j: int = (i + 1) % 6
			_face([a[i], a[j], b[j], b[i]], cen)


# Guard: blok tengah + dua lengan melengkung ke arah bilah (ke bawah), ujung sedikit melebar.
func _sw_guard(cx: float, zc: float, gy: float, gw: float, gt: float) -> void:
	var half_w: float = gw * 0.5
	var blk: float = gw * 0.11
	var drop: float = 0.17 * half_w
	boxb(cx - blk, cx + blk, gy - gt * 0.5, gy + gt * 0.5, zc - 0.018, zc + 0.018)
	var n_seg := 5
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		for k in n_seg:
			var u0: float = float(k) / float(n_seg)
			var u1: float = float(k + 1) / float(n_seg)
			var x0: float = blk + (half_w - blk) * u0
			var x1: float = blk + (half_w - blk) * u1
			var y0: float = gy - drop * u0 * u0
			var y1: float = gy - drop * u1 * u1
			var hh: float = gt * (0.75 + 0.30 * (u0 + u1) * 0.5)
			var dx: float = x1 - x0
			var dy: float = y1 - y0
			var seg_len: float = sqrt(dx * dx + dy * dy) + 0.004
			var ang: float = atan2(dy, dx)
			var zd: float = 0.030 - 0.004 * (u0 + u1) * 0.5
			var mid := Vector3(cx + sf * (x0 + x1) * 0.5, (y0 + y1) * 0.5, zc)
			obox(Transform3D(Basis(Vector3.BACK, sf * ang), mid), Vector3(seg_len, hh, zd))


# Salib pattee (4 lengan melebar ke ujung) di muka pomel, menghadap +Z.
func _sw_cross(cx: float, cy: float, zf: float, r: float, th: float) -> void:
	for k in 4:
		var a: float = TAU * float(k) / 4.0
		var d := Vector2(cos(a), sin(a))
		var p := Vector2(-d.y, d.x)
		var wi: float = r * 0.16
		var wo: float = r * 0.36
		var ro: float = r * 0.95
		var pts: Array = []
		for q in [[0.0, wi], [ro, wo], [ro, -wo], [0.0, -wi]]:
			var v: Vector2 = d * float(q[0]) + p * float(q[1])
			pts.append(Vector3(cx + v.x, cy + v.y, zf))
		prism(pts, Vector3(0.0, 0.0, th))


func _mk_sword_rack() -> void:
	var zc: float = 0.06      # bidang tengah pedang (jarak dari dinding)

	# Tiap baris: cx, puncak pomel (y), panjang total, lebar plat, tinggi plat
	var specs: Array = [
		[-0.30, 2.450, 1.50, 0.190, 0.115],
		[0.04, 2.327, 1.25, 0.190, 0.115],
		[0.35, 2.075, 0.70, 0.150, 0.100]
	]

	for sp in specs:
		var cx: float = float(sp[0])
		var top: float = float(sp[1])
		var L: float = float(sp[2])
		var pl_w: float = float(sp[3])
		var pl_h: float = float(sp[4])
		var rel: float = L / 1.5

		# --- proporsi dari gambar referensi (pecahan dari panjang total L) ---
		var knob_h: float = 0.012 * L
		var disc_r: float = 0.039 * L
		var neck_h: float = 0.014 * L
		var grip_h: float = 0.22 * L
		var collar_h: float = 0.016 * L
		var guard_t: float = 0.030 * L
		var guard_w: float = 0.21 * L
		var blade_hw: float = 0.026 * L
		var blade_ht: float = blade_hw * 0.18
		var grip_r: float = 0.0125 * L

		# --- tumpukan dari atas ke bawah ---
		var y_disc_top: float = top - knob_h
		var y_disc_cen: float = y_disc_top - disc_r
		var y_disc_bot: float = y_disc_top - 2.0 * disc_r
		var y_neck_bot: float = y_disc_bot - neck_h
		var y_grip_top: float = y_neck_bot
		var y_grip_bot: float = y_grip_top - grip_h
		var y_collar_bot: float = y_grip_bot - collar_h
		var guard_y: float = y_collar_bot - guard_t * 0.5
		var y_tip: float = top - L

		# --- Kenop kecil di puncak ---
		var kr: float = 0.010 * L
		vcone(cx, zc, y_disc_top, y_disc_top + knob_h * 0.55, kr * 0.7, kr, 8)
		vcone(cx, zc, y_disc_top + knob_h * 0.55, top, kr, kr * 0.35, 8)

		# --- Pomel cakram menghadap +Z + bidang dalam + salib ---
		var th_d: float = 0.019 * L
		var ring: Array = []
		for q in 18:
			var a: float = TAU * float(q) / 18.0
			ring.append(Vector3(cx + disc_r * cos(a), y_disc_cen + disc_r * sin(a), zc - th_d * 0.5))
		prism(ring, Vector3(0.0, 0.0, th_d))
		var ring2: Array = []
		for q in 18:
			var a2: float = TAU * float(q) / 18.0
			ring2.append(Vector3(cx + disc_r * 0.78 * cos(a2), y_disc_cen + disc_r * 0.78 * sin(a2), zc + th_d * 0.5))
		prism(ring2, Vector3(0.0, 0.0, 0.005 * rel))
		_sw_cross(cx, y_disc_cen, zc + th_d * 0.5 + 0.005 * rel, disc_r * 0.62, 0.005 * rel)

		# --- Leher pomel ---
		epris(Vector3(cx, y_neck_bot, zc), grip_r * 1.15, grip_r * 1.15, neck_h, 12)

		# --- Grip kulit (sedikit meruncing ke atas) + pita lilitan ---
		vcone(cx, zc, y_grip_bot, y_grip_top, grip_r * 1.10, grip_r * 0.90, 10)
		var bands: int = maxi(int(grip_h / 0.024), 4)
		for j in bands:
			var fr: float = (float(j) + 0.5) / float(bands)
			var by: float = y_grip_bot + grip_h * fr
			var br: float = grip_r * (1.10 - 0.20 * fr) + 0.0035
			epris(Vector3(cx, by - grip_h / float(bands) * 0.22, zc), br, br, grip_h / float(bands) * 0.44, 10)

		# --- Kerah di bawah grip ---
		epris(Vector3(cx, y_collar_bot, zc), grip_r * 1.32, grip_r * 1.32, collar_h, 12)

		# --- Guard melengkung ke arah bilah ---
		_sw_guard(cx, zc, guard_y, guard_w, guard_t)

		# --- Bilah (ujung ke bawah) ---
		_sw_blade(cx, zc, guard_y, y_tip, blade_hw, blade_ht)

		# --- Plat kayu + dua pasak melengkung penahan guard ---
		var plate_y: float = guard_y - 0.012
		var peg_dx: float = blade_hw + 0.026
		boxb(cx - pl_w * 0.5, cx + pl_w * 0.5, plate_y - pl_h * 0.5, plate_y + pl_h * 0.5, 0.0, 0.03)
		boxb(cx - pl_w * 0.5 + 0.012, cx + pl_w * 0.5 - 0.012, plate_y - pl_h * 0.5 + 0.012, plate_y + pl_h * 0.5 - 0.012, 0.03, 0.036)
		for sg in [-1.0, 1.0]:
			var sgf: float = float(sg)
			var px: float = cx + sgf * peg_dx
			cyl(Vector3(px, guard_y - 0.03, 0.02), Vector3(px, guard_y - 0.03, 0.10), 0.014, 6)
			cyl(Vector3(px, guard_y - 0.03, 0.10), Vector3(px, guard_y, 0.115), 0.014, 6)
			cyl(Vector3(px, guard_y, 0.115), Vector3(px, guard_y + 0.06, 0.098), 0.014, 6)
			_rivet(Vector3(cx + sgf * (pl_w * 0.5 - 0.016), plate_y + pl_h * 0.5 - 0.016, 0.040), 0.007)
			_rivet(Vector3(cx + sgf * (pl_w * 0.5 - 0.016), plate_y - pl_h * 0.5 + 0.016, 0.040), 0.007)



# ============================================================
#  3. FURNITUR & DEKOR
# ============================================================
func build_furniture() -> Mesh:
	_begin()

	# Emblem guild di teras depan
	_place(Vector3(0.0, 6.4, 9.8), 0.0)
	_mk_emblem()

	# --- Lantai 1 ---
	_place(Vector3(0.0, 0.3, -5.6), 0.0)
	_mk_reception()
	_place(Vector3(0.0, 0.3, -4.75), 0.0)
	_mk_reception_chair()

	_place(Vector3(0.0, 0.3, -7.95), 0.0)
	_mk_world_map()

	_place(Vector3(-10.0, 0.3, 4.5), 90.0)
	_mk_quest_board()

	_place(Vector3(10.0, 0.3, -4.5), -90.0)
	_mk_fireplace(4.0)

	# Chandelier 2 tingkat di z = 0.4, ujung rantai menempel ke atap
	_place(Vector3(0.0, 5.5, 0.4), 0.0)
	_mk_chandelier()

	# Area meja & tempat duduk: sisi kiri & kanan, 3 set per sisi
	var row_xs: Array = [-7.5, 7.5]
	var row_zs: Array = [0.0, 3.2, 6.4]
	for rx in row_xs:
		var tx: float = float(rx)
		for rz in row_zs:
			var tz: float = float(rz)
			_place(Vector3(tx, 0.3, tz), 0.0)
			_mk_table()
			_place(Vector3(tx, 0.3, tz - 0.75), 0.0)
			_mk_bench()
			_place(Vector3(tx, 0.3, tz + 0.75), 180.0)
			_mk_bench()

	# Gudang (kiri belakang)
	_place(Vector3(-8.0, 0.3, -8.0), 0.0)
	_mk_bookshelf()
	_place(Vector3(-6.0, 0.3, -8.0), 0.0)
	_mk_bookshelf()
	# Gudang (kiri belakang): 5 peti kubus 0.5 m bertumpuk acak
	# Baris bawah (3 peti)
	_place(Vector3(-9.35, 0.30, -6.35), 6.0)
	_mk_crate()
	_place(Vector3(-8.55, 0.30, -6.55), -11.0)
	_mk_crate()
	_place(Vector3(-9.05, 0.30, -5.55), 17.0)
	_mk_crate()

	# Tumpukan atas (2 peti, offset sedikit agar berkesan berantakan)
	_place(Vector3(-9.22, 0.80, -6.28), -24.0)
	_mk_crate()
	_place(Vector3(-8.45, 0.80, -6.48), 33.0)
	_mk_crate()

	# Rak senjata: dipindah ke samping tangga (kiri/kanan belakang, menghadap ruangan)
	# menghadap ke tengah ruangan (-X)
	_place(Vector3(5.02, 0.3, -4.26), -270.0)
	_mk_weapon_rack()
	_place(Vector3(8.825, 0.3, -8.0), 0.0)
	_mk_bow_quiver_mount()
	#	# Gantungan 3 pedang: dinding kanan, antara perapian (z = -3) dan jendela (z = 0)
	_place(Vector3(10.0, 0.3, -7.0), -90.0)
	_mk_sword_rack()
	_place(ARMOR_FLOOR_POS, ARMOR_ROT)
	_mk_armor_stand()

	# --- Lantai 2 ---
	# Ruang Guild Master (kiri)
	_place(Vector3(-7.0, 4.7, 0.0), 90.0)
	_mk_gm_desk()
	# Kursi Guild Master (sisi barat)
	_place(Vector3(-8.0, 4.7, 0.0), 90.0)
	_mk_chair()
	# Kursi tamu di depan meja (sisi timur, menghadap -X)
	_place(Vector3(-5.9, 4.7, 0.0), -90.0)
	_mk_chair()
	_place(Vector3(-6.8, 4.7, -8.0), 0.0)
	_mk_bookshelf()

	_place(Vector3(-10.0, 4.7, -4.5), 90.0)
	_mk_fireplace(3.5)

	# Ruang Rapat (kanan): center ruangan, tanpa kursi yang menabrak cerobong
	var mt_cx := 7.38
	var mt_cz := -1.58

	_place(Vector3(mt_cx, 4.7, mt_cz), 0.0)
	_mk_meeting_table()
	for dz in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		var dzf: float = float(dz)
		# Kursi sisi barat (aman dari cerobong)
		_place(Vector3(mt_cx - 1.75, 4.7, mt_cz + dzf), 90.0)
		_mk_chair()
		# Kursi sisi timur: lewati baris belakang (dz = -3.0) karena menabrak cerobong
		if dzf > -2.5:
			_place(Vector3(mt_cx + 1.75, 4.7, mt_cz + dzf), -90.0)
			_mk_chair()
	_place(Vector3(mt_cx, 4.7, mt_cz - 4.3), 0.0)
	_mk_chair()
	_place(Vector3(mt_cx, 4.7, mt_cz + 4.3), 180.0)
	_mk_chair()

	# --- Furnitur di 2 Balkon (Kiri & Kanan, permukaan lantai Y = 4.7) ---
	# 2 set meja oval kecil + 2 kursi menghadap keluar per balkon
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		var bx: float = sf * 12.0
		for bz in [-2.5, 2.5]:
			var bzf: float = float(bz)
			# Meja oval kecil mendekat ke arah kursi
			_place(Vector3(bx + sf * 0.15, 4.7, bzf), 0.0)
			_mk_balcony_table()
			# Dua kursi berdampingan sepanjang Z, keduanya menghadap keluar (±X)
			for dz in [-0.8, 0.8]:
				var dzf: float = float(dz)
				_place(Vector3(bx - sf * 0.75, 4.7, bzf + dzf), sf * 90.0)
				_mk_chair()

	# --- LENTERA SUDUT RUANGAN ---
	_place(Vector3(-9.98, 3.2, 7.2), 90.0)
	_mk_lantern()
	_place(Vector3(9.98, 3.2, 7.2), -90.0)
	_mk_lantern()
	_place(Vector3(-9.98, 3.2, -7.2), 90.0)
	_mk_lantern()

	_place(Vector3(-9.98, 7.55, 7.2), 90.0)
	_mk_lantern()
	_place(Vector3(9.98, 7.55, 7.2), -90.0)
	_mk_lantern()
	_place(Vector3(9.98, 7.55, -7.2), -90.0)
	_mk_lantern()

	# Lentera tunggal di tengah dinding depan kosong lantai 2
	_place(Vector3(0.0, 7.55, 7.98), 180.0)
	_mk_lantern()

	# Lentera berhadapan pada pilar besar (menghadap keluar)
	var lantern_pillar_zs: Array = [-6.4, 0.3, 4.5]
	for pz in lantern_pillar_zs:
		var pzf: float = float(pz)
		_place(Vector3(-5.34, 3.2, pzf), -90.0)
		_mk_lantern()
		_place(Vector3(5.34, 3.2, pzf), 90.0)
		_mk_lantern()

	# --- LENTERA BALKON (di antara 2 tonjolan post ±1.8, kiri & kanan) ---
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		for bz in [-1.35, 1.35]:
			var bzf: float = float(bz)
			_place(Vector3(sf * 10.51, 6.8, bzf), sf * 90.0)
			_mk_lantern()

	_reset_place()
	return _save("furniture")


# ============================================================
#  SCENE
# ============================================================
func build_scene(m: Dictionary) -> void:
	root = Node3D.new()
	root.name = "AdventurersGuild"

	var items := [
		["GuildStructure", m["structure"]],
		["GuildRoof", m["roof"]],
		["GuildFurniture", m["furniture"]],
		["GuildArmor", m["armor"]],
	]
	for it in items:
		var mi := MeshInstance3D.new()
		mi.name = it[0]
		mi.mesh = it[1]
		if it[0] == "GuildArmor":
			mi.position = ARMOR_FLOOR_POS + Vector3(0.0, ARMOR_LIFT, 0.0)
			mi.rotation_degrees.y = ARMOR_ROT
		root.add_child(mi)
		mi.owner = root

	var ps := PackedScene.new()
	ps.pack(root)
	var err := ResourceSaver.save(ps, OUT + PREFIX + "scene.tscn")
	if err != OK:
		push_error("Gagal menyimpan scene (error %d)" % err)
	root.free()


# ====================================================================================
#  ZIRAH KSATRIA + DUDUKAN  (digabung dari armor_test_builder.gd v4.1)
#  TEMPEL blok ini di PALING BAWAH build_guild.gd (setelah build_scene).
#  Zirah = mesh ke-4 (guild_armor.res) dengan material logam + atlas sendiri,
#  BUKAN bagian mesh furniture (supaya tidak tertimpa tekstur kayu).
#  Dudukan kayunya masuk ke mesh furniture lewat _mk_armor_stand().
# ====================================================================================

const ARMOR_DIR := OUT + "armor/"                      # PNG atlas/normal/orm + armor_mat.tres
const ARMOR_FLOOR_POS := Vector3(9.5, 0.3, -1.9)       # titik di lantai (x,z dinding kanan; y = permukaan lantai)
const ARMOR_LIFT := 0.70                               # tinggi dasar zirah dari lantai (panjang tiang dudukan)
const ARMOR_ROT := -90.0                               # -90 = zirah menghadap ke dalam ruangan (-X)


# ---------------- DUDUKAN SEDERHANA (kayu, masuk mesh furniture) ----------------
# Origin = lantai (y=0), +Z = depan zirah. Alas silang + tiang bubut + piringan penyangga.
func _mk_armor_stand() -> void:
	var lift: float = ARMOR_LIFT
	# Alas: dua papan bersilang, lapisan atas lebih sempit (profil bertingkat)
	boxb(-0.34, 0.34, 0.0, 0.07, -0.065, 0.065)
	boxb(-0.065, 0.065, 0.0, 0.07, -0.34, 0.34)
	boxb(-0.30, 0.30, 0.07, 0.095, -0.045, 0.045)
	boxb(-0.045, 0.045, 0.07, 0.095, -0.30, 0.30)
	# Kaki bulat di 4 ujung alas
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		epris(Vector3(sf * 0.34, 0.0, 0.0), 0.075, 0.075, 0.09, 12)
		epris(Vector3(0.0, 0.0, sf * 0.34), 0.075, 0.075, 0.09, 12)
	# Penutup tengah alas
	epris(Vector3(0.0, 0.095, 0.0), 0.11, 0.11, 0.05, 16)
	# Tiang: batang + 2 cincin bubut; ujung atas masuk ke dalam dada zirah
	var post_top: float = lift + 0.50
	epris(Vector3(0.0, 0.145, 0.0), 0.045, 0.045, post_top - 0.145, 12)
	epris(Vector3(0.0, 0.28, 0.0), 0.068, 0.068, 0.05, 12)
	epris(Vector3(0.0, lift - 0.16, 0.0), 0.062, 0.062, 0.04, 12)
	# Piringan penyangga tepat di bawah mulut rok mail
	epris(Vector3(0.0, lift - 0.035, 0.0), 0.13, 0.10, 0.065, 16)


# ---------------- BUILDER ZIRAH ----------------
func build_armor() -> Mesh:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ARMOR_DIR))
	_paint_atlas()
	_weather()
	var nrm := _make_normal(NORMAL_STRENGTH)
	_alb.save_png(ProjectSettings.globalize_path(ARMOR_DIR + "armor_atlas.png"))
	_orm.save_png(ProjectSettings.globalize_path(ARMOR_DIR + "armor_orm.png"))
	nrm.save_png(ProjectSettings.globalize_path(ARMOR_DIR + "armor_normal.png"))

	_tris = 0
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_torso()
	_belt_fauld()
	_tassets()
	_gorget()
	_helm()
	for s in [-1.0, 1.0]:
		_pauldron(float(s))
	_st.index()
	_st.generate_tangents()
	var mesh := _st.commit()

	var tex_alb := _load_imported(ARMOR_DIR + "armor_atlas.png")
	var tex_orm := _load_imported(ARMOR_DIR + "armor_orm.png")
	var tex_nrm := _load_imported(ARMOR_DIR + "armor_normal.png")
	if tex_alb == null or tex_orm == null or tex_nrm == null:
		push_warning("PNG zirah belum terimpor. Tunggu import selesai lalu jalankan script sekali lagi.")
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex_alb
	mat.metallic = 1.0
	mat.metallic_texture = tex_orm
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.roughness = 1.0
	mat.roughness_texture = tex_orm
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.normal_enabled = true
	mat.normal_texture = tex_nrm
	mat.normal_scale = 1.0
	ResourceSaver.save(mat, ARMOR_DIR + "armor_mat.tres", ResourceSaver.FLAG_CHANGE_PATH)
	mesh.surface_set_material(0, mat)

	var path := OUT + PREFIX + "armor.res"
	var err := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("Gagal menyimpan %s (error %d)" % [path, err])
	print("%sarmor.res : %d segitiga" % [PREFIX, _tris])
	total_tris += _tris
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)


# ---------------- DATA & KODE ZIRAH (dari armor_test_builder.gd) ----------------
# ring = [y, setengah_lebar, setengah_dalam, geser_depan, rusuk, kotak(superellipse; 2=elips, 3-4=kotak)]  urut ATAS -> BAWAH
const TORSO: Array = [
	[0.665, 0.090, 0.085, 0.000, 0.00, 2.0],
	[0.628, 0.150, 0.118, 0.000, 0.00, 2.4],
	[0.570, 0.182, 0.148, 0.004, 0.08, 2.6],
	[0.480, 0.184, 0.158, 0.010, 0.14, 2.7],
	[0.390, 0.172, 0.142, 0.010, 0.08, 2.6],
]
const WAIST: Array = [
	[0.400, 0.168, 0.140, 0.006, 0.0, 2.5],
	[0.300, 0.152, 0.128, 0.006, 0.0, 2.4],
]
const BELT: Array = [
	[0.318, 0.165, 0.140, 0.004, 0.0, 2.5],
	[0.236, 0.176, 0.150, 0.004, 0.0, 2.5],
]
const FAULD: Array = [
	[0.238, 0.160, 0.130, 0.004, 0.0, 2.5],
	[0.190, 0.176, 0.138, 0.004, 0.0, 2.5],
]
const TASSET_ROWS: Array = [
	[[0.274, 0.198, 0.138, 0.0, 0.0, 2.6], [0.195, 0.214, 0.150, 0.0, 0.0, 2.6]],
	[[0.215, 0.204, 0.140, 0.0, 0.0, 2.6], [0.130, 0.226, 0.160, 0.0, 0.0, 2.6]],
	[[0.150, 0.216, 0.155, 0.0, 0.0, 2.6], [0.061, 0.240, 0.172, 0.0, 0.0, 2.6]],
]
const MAIL_LEG: Array = [
	[0.270, 0.186, 0.128, 0.0, 0.0, 2.6],
	[0.000, 0.236, 0.165, 0.0, 0.0, 2.6],
]
const GAP := 0.30   # setengah sudut celah depan/belakang (rad)

const HELM_RINGS: Array = [
	[0.218, 0.000, 0.000, 0.005, 0.0, 2.0],
	[0.210, 0.036, 0.048, 0.005, 0.0, 2.1],
	[0.190, 0.070, 0.092, 0.005, 0.0, 2.3],
	[0.155, 0.092, 0.120, 0.004, 0.0, 2.5],
	[0.105, 0.098, 0.130, 0.004, 0.0, 2.6],
	[0.050, 0.094, 0.126, 0.004, 0.0, 2.6],
	[0.000, 0.084, 0.112, 0.000, 0.0, 2.4],
]
const VISOR_RINGS: Array = [
	[0.130, 0.094, 0.138, 0.004, 0.10, 2.3],
	[0.085, 0.092, 0.144, 0.008, 0.18, 2.3],
	[0.020, 0.072, 0.138, 0.016, 0.30, 2.3],
	[-0.025, 0.040, 0.112, 0.022, 0.45, 2.2],
]
const HELM_Y := 0.70
const HELM_Z := 0.012
# jambul: titik dasar (z, y) di bidang tengah helm + tinggi tonjolan
const CREST_BASE: Array = [
	Vector2(0.134, 0.105), Vector2(0.124, 0.155), Vector2(0.097, 0.190), Vector2(0.053, 0.210), Vector2(0.005, 0.218),
	Vector2(-0.043, 0.210), Vector2(-0.087, 0.190), Vector2(-0.116, 0.155), Vector2(-0.126, 0.105), Vector2(-0.122, 0.050),
]
const CREST_H: Array = [0.0, 0.020, 0.034, 0.040, 0.042, 0.044, 0.048, 0.050, 0.040, 0.012]

const PAULDRON_DOME: Array = [
	[0.080, 0.000, 0.000, 0.0, 0.0, 2.4],
	[0.074, 0.030, 0.050, 0.0, 0.0, 2.4],
	[0.056, 0.064, 0.100, 0.0, 0.0, 2.4],
	[0.025, 0.088, 0.130, 0.0, 0.0, 2.4],
	[-0.020, 0.098, 0.142, 0.0, 0.0, 2.4],
	[-0.070, 0.094, 0.132, 0.0, 0.0, 2.4],
	[-0.115, 0.080, 0.106, 0.0, 0.0, 2.4],
]
const PAULDRON_LAMES: Array = [
	[[-0.100, 0.080, 0.094, 0.0, 0.0, 2.4], [-0.140, 0.090, 0.102, 0.0, 0.0, 2.4]],
	[[-0.128, 0.082, 0.092, 0.0, 0.0, 2.4], [-0.178, 0.090, 0.096, 0.0, 0.0, 2.4]],
	[[-0.165, 0.083, 0.088, 0.0, 0.0, 2.4], [-0.235, 0.090, 0.094, 0.0, 0.0, 2.4]],
]
# flange lengkung di atas kubah (z, y lokal pauldron) + tinggi
const FLANGE_BASE: Array = [
	Vector2(0.110, -0.115), Vector2(0.132, -0.070), Vector2(0.142, -0.020), Vector2(0.130, 0.025), Vector2(0.100, 0.056),
	Vector2(0.050, 0.074), Vector2(0.000, 0.080), Vector2(-0.050, 0.074), Vector2(-0.100, 0.056), Vector2(-0.130, 0.025),
	Vector2(-0.142, -0.020), Vector2(-0.132, -0.070), Vector2(-0.110, -0.115),
]
const FLANGE_H: Array = [0.0, 0.012, 0.030, 0.040, 0.046, 0.050, 0.052, 0.050, 0.046, 0.040, 0.030, 0.012, 0.0]

# ================== ATLAS ==================
const ATLAS := 1024
const INSET := 3.0
const REGIONS := {
	"torso": Rect2i(8, 8, 256, 256),
	"lames": Rect2i(272, 8, 256, 128),
	"pauldron": Rect2i(536, 8, 256, 96),
	"mail": Rect2i(800, 8, 128, 128),
	"buckle": Rect2i(256, 272, 96, 96),
	"visor": Rect2i(360, 272, 128, 64),
	"helm": Rect2i(8, 400, 256, 256),
}
const SOLIDS: Array = ["steel", "steel_dark", "steel_light", "gold", "gold_dark", "burgundy", "burgundy_dark", "black", "leather", "leather_dark"]
# palet gunmetal + perunggu (mengikuti referensi); "gold" = perunggu
const SOLID_COLORS := {
	"steel": Color(0.30, 0.31, 0.34), "steel_dark": Color(0.17, 0.17, 0.19), "steel_light": Color(0.42, 0.43, 0.46),
	"gold": Color(0.52, 0.42, 0.26), "gold_dark": Color(0.32, 0.25, 0.15),
	"burgundy": Color(0.50, 0.12, 0.15), "burgundy_dark": Color(0.26, 0.07, 0.09),
	"black": Color(0.04, 0.04, 0.06),
	"leather": Color(0.32, 0.21, 0.13), "leather_dark": Color(0.20, 0.13, 0.08),
}
# (roughness, metallic) per sel polos
const SOLID_RM := {
	"steel": Vector2(0.62, 0.90), "steel_dark": Vector2(0.72, 0.90), "steel_light": Vector2(0.52, 0.90),
	"gold": Vector2(0.55, 1.0), "gold_dark": Vector2(0.68, 1.0),
	"burgundy": Vector2(0.80, 0.0), "burgundy_dark": Vector2(0.85, 0.0),
	"black": Vector2(0.90, 0.0),
	"leather": Vector2(0.75, 0.0), "leather_dark": Vector2(0.85, 0.0),
}
const SOLID_ORIGIN := Vector2i(500, 300)
const SOLID_STEP := 48
const SOLID_SIZE := 40
const NORMAL_STRENGTH := 9.0
const SOLID_TEXEL_PER_M := 350.0   # kerapatan texel utk sel polos (jambul, flange, sabuk, dll)

var _st: SurfaceTool
var _tris := 0
var _alb: Image
var _orm: Image
var _hgt: PackedFloat32Array


func _load_imported(path: String) -> Texture2D:
	var fs := EditorInterface.get_resource_filesystem()
	fs.update_file(path)
	fs.reimport_files(PackedStringArray([path]))
	var t = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	return t as Texture2D


func _tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ================== BAGIAN-BAGIAN ==================

func _torso() -> void:
	var T := Transform3D.IDENTITY
	# dada: tepi bawah berbentuk V (peascod), ujung di y ~0.28
	_loft(T, TORSO, 16, "steel", {"region": "torso", "cap_top": "black", "vtip": 0.11, "vexp": 1.0})
	# pinggang di bawah dada
	_loft(T, WAIST, 16, "steel_dark", {"region": "pauldron", "cap_bot": "black"})


func _belt_fauld() -> void:
	var T := Transform3D.IDENTITY
	_loft(T, BELT, 16, "leather")
	_loft(T, FAULD, 16, "steel", {"region": "lames"})
	_disc(T, Vector3(0.0, 0.242, 0.0), 0.034, 0.130, 0.162, 10, "buckle", "gold", "gold_dark")


func _tassets() -> void:
	var T := Transform3D.IDENTITY
	# celah di tengah depan dan belakang (lengkung kosong seperti referensi)
	var arcs: Array = [[GAP, PI - GAP], [PI + GAP, TAU - GAP]]
	for row in TASSET_ROWS:
		for a in arcs:
			_loft(T, row, 8, "steel", {"region": "lames", "a0": float(a[0]), "a1": float(a[1])})
	for a in arcs:
		_loft(T, MAIL_LEG, 8, "steel_dark", {"region": "mail", "a0": float(a[0]), "a1": float(a[1]), "scale": 0.98})


func _gorget() -> void:
	var T := Transform3D.IDENTITY
	var a: Array = [[0.718, 0.086, 0.084, 0.0, 0.0, 2.2], [0.690, 0.106, 0.100, 0.0, 0.0, 2.3]]
	var b: Array = [[0.692, 0.114, 0.104, 0.0, 0.0, 2.3], [0.652, 0.148, 0.124, 0.002, 0.0, 2.4]]
	var c: Array = [[0.672, 0.156, 0.128, 0.002, 0.0, 2.4], [0.600, 0.190, 0.142, 0.004, 0.0, 2.5]]
	_loft(T, a, 14, "steel", {"region": "pauldron"})
	_loft(T, b, 14, "steel", {"region": "pauldron", "vtip": 0.020, "vexp": 1.5})
	_loft(T, c, 14, "steel", {"region": "pauldron", "vtip": 0.045, "vexp": 1.5})


func _helm_ring(y: float) -> Array:
	for k in HELM_RINGS.size() - 1:
		var a: Array = HELM_RINGS[k]
		var b: Array = HELM_RINGS[k + 1]
		if y <= float(a[0]) and y >= float(b[0]):
			return _lerp_ring(a, b, (float(a[0]) - y) / (float(a[0]) - float(b[0])))
	return HELM_RINGS[HELM_RINGS.size() - 1]


func _helm() -> void:
	var T := Transform3D(Basis.IDENTITY, Vector3(0.0, HELM_Y, HELM_Z))
	_loft(T, HELM_RINGS, 12, "steel", {"region": "helm", "cap_bot": "black"})
	# pita alas helm
	_loft(T, [_helm_ring(0.036), _helm_ring(0.0)], 12, "steel_dark", {"scale": 1.05})
	# visor menonjol, berujung ke bawah (celah mata + rusuk tengah ada di tekstur)
	_loft(T, VISOR_RINGS, 6, "steel_light", {"region": "visor", "a0": -0.95, "a1": 0.95, "u0": 0.0, "u1": 1.0})
	# pivot bulat di sisi
	for s in [-1.0, 1.0]:
		var Tp := Transform3D(Basis(Vector3.UP, float(s) * PI * 0.5), Vector3(0.0, HELM_Y + 0.095, HELM_Z))
		_disc(Tp, Vector3.ZERO, 0.022, 0.092, 0.108, 8, "buckle", "steel_dark", "steel_dark")
	# jambul (comb) dari depan ke belakang, menebal di belakang
	_comb(T, CREST_BASE, CREST_H, 0.006, Vector2(0.0, 0.09), "steel", 0.006)


func _pauld_T(s: float) -> Transform3D:
	return Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(14.0 * s)), Vector3(0.225 * s, 0.612, 0.0))


func _pauldron(s: float) -> void:
	var T := _pauld_T(s)
	_loft(T, PAULDRON_DOME, 10, "steel", {"region": "pauldron"})
	for k in PAULDRON_LAMES.size():
		var o := {"region": "pauldron"}
		if k == PAULDRON_LAMES.size() - 1:
			o["cap_bot"] = "black"
		_loft(T, PAULDRON_LAMES[k], 10, "steel", o)
	# flange lengkung di sisi leher
	var Tf := T * Transform3D(Basis.IDENTITY, Vector3(-0.040 * s, 0.0, 0.0))
	_comb(Tf, FLANGE_BASE, FLANGE_H, 0.007, Vector2(0.0, -0.03), "steel_light", 0.010)
	# rondel di ujung depan dan belakang flange
	var Tb := T * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	_disc(T, Vector3(-0.040 * s, -0.075, 0.0), 0.030, 0.112, 0.136, 8, "buckle", "gold", "gold_dark")
	_disc(Tb, Vector3(0.040 * s, -0.075, 0.0), 0.030, 0.112, 0.136, 8, "buckle", "gold", "gold_dark")


# ================== PRIMITIF ==================

func _uv_r(region: String, local: Vector2) -> Vector2:
	var r: Rect2i = REGIONS[region]
	var p := Vector2(r.position) + Vector2(INSET, INSET) \
		+ Vector2(clampf(local.x, 0.0, 1.0), clampf(local.y, 0.0, 1.0)) * (Vector2(r.size) - Vector2(INSET * 2.0, INSET * 2.0))
	return p / float(ATLAS)


func _uv_sc(cell: String, local: Vector2) -> Vector2:
	var idx := SOLIDS.find(cell)
	var o := Vector2(SOLID_ORIGIN) + Vector2(idx * SOLID_STEP, 0) + Vector2(4.0, 4.0)
	return (o + Vector2(clampf(local.x, 0.0, 1.0), clampf(local.y, 0.0, 1.0)) * 32.0) / float(ATLAS)


func _uv_s(cell: String) -> Vector2:
	var idx := SOLIDS.find(cell)
	return (Vector2(SOLID_ORIGIN) + Vector2(idx * SOLID_STEP + SOLID_SIZE * 0.5, SOLID_SIZE * 0.5)) / float(ATLAS)


## Segitiga flat dengan winding otomatis: normal selalu menjauh dari titik `inside`.
func _emit(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, inside: Vector3) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	var cen := (a + b + c) / 3.0
	if g.dot(cen - inside) > 0.0:
		var tp := b
		b = c
		c = tp
		var tu := ub
		ub = uc
		uc = tu
		g = -g
	var n := -g.normalized()
	_st.set_normal(n)
	_st.set_uv(ua)
	_st.add_vertex(a)
	_st.set_normal(n)
	_st.set_uv(ub)
	_st.add_vertex(b)
	_st.set_normal(n)
	_st.set_uv(uc)
	_st.add_vertex(c)
	_tris += 1


## Segitiga dengan normal per-vertex (smooth). Winding mengikuti normal yang diberikan.
func _emit_n(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	if (-g).dot(na + nb + nc) < 0.0:
		var tp := b
		b = c
		c = tp
		var tu := ub
		ub = uc
		uc = tu
		var tn := nb
		nb = nc
		nc = tn
	_st.set_normal(na)
	_st.set_uv(ua)
	_st.add_vertex(a)
	_st.set_normal(nb)
	_st.set_uv(ub)
	_st.add_vertex(b)
	_st.set_normal(nc)
	_st.set_uv(uc)
	_st.add_vertex(c)
	_tris += 1


func _quad_s(p: Array, cell: String, inside: Vector3) -> void:
	var p0: Vector3 = p[0]
	var p1: Vector3 = p[1]
	var p3: Vector3 = p[3]
	var w := minf((p1 - p0).length() * SOLID_TEXEL_PER_M, 30.0)
	var h := minf((p3 - p0).length() * SOLID_TEXEL_PER_M, 30.0)
	var h1 := fposmod(sin(p0.x * 127.1 + p0.y * 311.7 + p0.z * 74.7) * 43758.5453, 1.0)
	var h2 := fposmod(sin(p0.x * 269.5 + p0.y * 183.3 + p0.z * 246.1) * 43758.5453, 1.0)
	var idx := SOLIDS.find(cell)
	var o := Vector2(SOLID_ORIGIN) + Vector2(idx * SOLID_STEP, 0) + Vector2(4.0 + h1 * (32.0 - w), 4.0 + h2 * (32.0 - h))
	var a := o / float(ATLAS)
	var b := (o + Vector2(w, 0.0)) / float(ATLAS)
	var c := (o + Vector2(w, h)) / float(ATLAS)
	var d := (o + Vector2(0.0, h)) / float(ATLAS)
	_emit(p[0], p[1], p[2], a, b, c, inside)
	_emit(p[0], p[2], p[3], a, c, d, inside)


func _lerp_ring(a: Array, b: Array, t: float) -> Array:
	var out: Array = []
	for k in a.size():
		out.append(lerpf(float(a[k]), float(b[k]), t))
	return out


func _spow(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), e)


func _u_at(a0: float, a1: float, k: int, n: int) -> float:
	var u := (a0 + (a1 - a0) * float(k) / float(n)) / TAU
	if a0 < 0.0:
		u += 1.0
	return u


func _ring_points(T: Transform3D, r: Array, n: int, cols: int, a0: float, a1: float, scl: float, o: Dictionary, is_last: bool) -> Array:
	var sq := 2.0
	if r.size() > 5:
		sq = float(r[5])
	var ridge := 0.0
	if r.size() > 4:
		ridge = float(r[4])
	var e := 2.0 / sq
	var pts: Array = []
	for i in cols:
		var a := a0 + (a1 - a0) * float(i) / float(n)
		var s := sin(a)
		var c := cos(a)
		var hd := float(r[2]) * scl * (1.0 + ridge * pow(maxf(c, 0.0), 8.0))
		var y := float(r[0])
		if is_last:
			y -= float(o.get("vtip", 0.0)) * pow(maxf(c, 0.0), float(o.get("vexp", 6.0)))   # ujung V di depan
			y -= float(o.get("wave", 0.0)) * float(i % 2)                                    # tepi bergerigi
		pts.append(T * Vector3(_spow(s, e) * float(r[1]) * scl, y, _spow(c, e) * hd + float(r[3])))
	return pts


## Loft: sambung ring superellipse (urut atas -> bawah) jadi selubung dengan normal smooth.
## opsi o: region (UV atlas) | cap_top, cap_bot (sel polos penutup) | invert | scale |
##         a0, a1 (busur sebagian, rad; 0 = depan) | u0, u1 (paksa rentang U) |
##         vtip, vexp (ujung V di ring terakhir) | wave (gerigi di ring terakhir)
func _loft(T: Transform3D, rings: Array, n: int, cell: String, o: Dictionary = {}) -> void:
	var region: String = o.get("region", "")
	var cap_top: String = o.get("cap_top", "")
	var cap_bot: String = o.get("cap_bot", "")
	var invert: bool = o.get("invert", false)
	var scl: float = o.get("scale", 1.0)
	var a0: float = o.get("a0", 0.0)
	var a1: float = o.get("a1", TAU)
	var has_u: bool = o.has("u0")
	var uu0: float = o.get("u0", 0.0)
	var uu1: float = o.get("u1", 1.0)
	var full: bool = (a1 - a0) >= TAU - 0.001
	var cols: int = n if full else n + 1
	var last: int = rings.size() - 1

	var pts: Array = []
	var ctrs: Array = []
	for j in rings.size():
		var r: Array = rings[j]
		pts.append(_ring_points(T, r, n, cols, a0, a1, scl, o, j == last))
		ctrs.append(T * Vector3(0.0, float(r[0]), float(r[3])))

	# normal smooth per titik grid
	var nrm: Array = []
	for j in rings.size():
		var row: Array = []
		var jd: int = maxi(j - 1, 0)
		var ju: int = mini(j + 1, last)
		for i in cols:
			var il: int
			var ir: int
			if full:
				il = (i - 1 + n) % n
				ir = (i + 1) % n
			else:
				il = maxi(i - 1, 0)
				ir = mini(i + 1, cols - 1)
			var tu: Vector3 = pts[j][ir] - pts[j][il]
			var tv: Vector3 = pts[ju][i] - pts[jd][i]
			var nn: Vector3 = tu.cross(tv)
			if nn.length_squared() < 1e-14:
				nn = T.basis * (Vector3.UP if j == 0 else Vector3.DOWN)
			else:
				var outv: Vector3 = pts[j][i] - ctrs[j]
				if nn.dot(outv) < 0.0:
					nn = -nn
			nn = nn.normalized()
			if invert:
				nn = -nn
			row.append(nn)
		nrm.append(row)

	for j in last:
		var v0 := float(j) / float(last)
		var v1 := float(j + 1) / float(last)
		for i in n:
			var i2: int = (i + 1) % n if full else i + 1
			var p: Array = [pts[j][i], pts[j][i2], pts[j + 1][i2], pts[j + 1][i]]
			var q: Array = [nrm[j][i], nrm[j][i2], nrm[j + 1][i2], nrm[j + 1][i]]
			var u: Array = []
			if region != "":
				var ua: float
				var ub: float
				if has_u:
					ua = uu0 + (uu1 - uu0) * float(i) / float(n)
					ub = uu0 + (uu1 - uu0) * float(i + 1) / float(n)
				else:
					ua = _u_at(a0, a1, i, n)
					ub = _u_at(a0, a1, i + 1, n)
				u = [_uv_r(region, Vector2(ua, v0)), _uv_r(region, Vector2(ub, v0)),
					_uv_r(region, Vector2(ub, v1)), _uv_r(region, Vector2(ua, v1))]
			else:
				var ca := float(i) / float(n)
				var cb := float(i + 1) / float(n)
				u = [_uv_sc(cell, Vector2(ca, v0)), _uv_sc(cell, Vector2(cb, v0)),
					_uv_sc(cell, Vector2(cb, v1)), _uv_sc(cell, Vector2(ca, v1))]
			_emit_n(p[0], p[1], p[2], u[0], u[1], u[2], q[0], q[1], q[2])
			_emit_n(p[0], p[2], p[3], u[0], u[2], u[3], q[0], q[2], q[3])

	if full:
		var core := Vector3.ZERO
		for m in ctrs:
			core += m
		core /= float(ctrs.size())
		if cap_top != "":
			var ut := _uv_s(cap_top)
			for i in n:
				_emit(ctrs[0], pts[0][i], pts[0][(i + 1) % n], ut, ut, ut, core)
		if cap_bot != "":
			var ubt := _uv_s(cap_bot)
			for i in n:
				_emit(ctrs[last], pts[last][i], pts[last][(i + 1) % n], ubt, ubt, ubt, core)


## Silinder pipih sepanjang Z. Muka depan (z1) pakai region atlas (kubah lewat normal map).
func _disc(T: Transform3D, c: Vector3, r: float, z0: float, z1: float, sides: int, front_region: String, side_cell: String, back_cell: String) -> void:
	var inside := T * Vector3(c.x, c.y, (z0 + z1) * 0.5)
	var ub := _uv_s(back_cell)
	var ctr_f := T * Vector3(c.x, c.y, z1)
	var ctr_b := T * Vector3(c.x, c.y, z0)
	for i in sides:
		var a0 := TAU * float(i) / sides
		var a1 := TAU * float(i + 1) / sides
		var p0 := Vector2(cos(a0), sin(a0))
		var p1 := Vector2(cos(a1), sin(a1))
		var f0 := T * Vector3(c.x + p0.x * r, c.y + p0.y * r, z1)
		var f1 := T * Vector3(c.x + p1.x * r, c.y + p1.y * r, z1)
		var b0 := T * Vector3(c.x + p0.x * r, c.y + p0.y * r, z0)
		var b1 := T * Vector3(c.x + p1.x * r, c.y + p1.y * r, z0)
		_emit(ctr_f, f0, f1,
			_uv_r(front_region, Vector2(0.5, 0.5)),
			_uv_r(front_region, Vector2(0.5 + 0.5 * p0.x, 0.5 - 0.5 * p0.y)),
			_uv_r(front_region, Vector2(0.5 + 0.5 * p1.x, 0.5 - 0.5 * p1.y)), inside)
		_emit(ctr_b, b0, b1, ub, ub, ub, inside)
		_quad_s([f0, f1, b1, b0], side_cell, inside)


func _zy(T: Transform3D, p: Vector2, x: float) -> Vector3:
	return T * Vector3(x, p.y, p.x)


## Jambul/flange: pita tipis mengikuti polyline di bidang (z, y), tebal 2*hz di X,
## tinggi tonjolan per titik (heights) menjauhi `ctr`. `sink` membenamkan dasar supaya tidak ada celah.
func _comb(T: Transform3D, base: Array, heights: Array, hz: float, ctr: Vector2, cell: String, sink: float = 0.0) -> void:
	var bs: Array = []
	var tops: Array = []
	for k in base.size():
		var b: Vector2 = base[k]
		var dir := (b - ctr).normalized()
		bs.append(b - dir * sink)
		tops.append(b + dir * float(heights[k]))
	for k in base.size() - 1:
		var b0: Vector2 = bs[k]
		var b1: Vector2 = bs[k + 1]
		var t0: Vector2 = tops[k]
		var t1: Vector2 = tops[k + 1]
		var mid := _zy(T, (b0 + b1) * 0.5, 0.0)
		_quad_s([_zy(T, t0, -hz), _zy(T, t1, -hz), _zy(T, t1, hz), _zy(T, t0, hz)], cell, mid)
		_quad_s([_zy(T, b0, hz), _zy(T, b1, hz), _zy(T, t1, hz), _zy(T, t0, hz)], cell, mid)
		_quad_s([_zy(T, b0, -hz), _zy(T, b1, -hz), _zy(T, t1, -hz), _zy(T, t0, -hz)], cell, mid)


# ================== LUKIS ATLAS (albedo + height + roughness/metallic) ==================

func _col(name: String) -> Color:
	return SOLID_COLORS[name]


func _px(x: int, y: int, c: Color, h: float, rough: float, metal: float) -> void:
	_alb.set_pixel(x, y, c)
	_orm.set_pixel(x, y, Color(1.0, rough, metal))
	_hgt[y * ATLAS + x] = h


func _paint_atlas() -> void:
	_alb = Image.create(ATLAS, ATLAS, false, Image.FORMAT_RGBA8)
	_orm = Image.create(ATLAS, ATLAS, false, Image.FORMAT_RGBA8)
	_hgt = PackedFloat32Array()
	_hgt.resize(ATLAS * ATLAS)
	_alb.fill(Color(0.10, 0.10, 0.12))
	_orm.fill(Color(1.0, 0.8, 0.0))
	_hgt.fill(0.5)
	for i in SOLIDS.size():
		var nm: String = SOLIDS[i]
		var rm: Vector2 = SOLID_RM[nm]
		for y in SOLID_SIZE:
			for x in SOLID_SIZE:
				_px(SOLID_ORIGIN.x + i * SOLID_STEP + x, SOLID_ORIGIN.y + y, _col(nm), 0.5, rm.x, rm.y)
	_paint_torso()
	_paint_lames()
	_paint_pauldron()
	_paint_mail()
	_paint_buckle()
	_paint_visor()
	_paint_helm()


func _paint_torso() -> void:
	var r: Rect2i = REGIONS["torso"]
	for y in r.size.y:
		for x in r.size.x:
			var u := float(x) / float(r.size.x)
			var v := float(y) / float(r.size.y)
			var a := u * TAU
			var fr := maxf(cos(a), 0.0)
			var c := _col("steel").lerp(_col("steel_light"), 0.40 * fr * fr)
			c = c.lerp(_col("steel_dark"), 0.25 * pow(absf(sin(a)), 2.0))
			var h := 0.55
			var rg := 0.40
			if v < 0.025:                           # tepi atas (tertutup gorget)
				c = _col("steel_light")
				h = 0.8
			elif v > 0.972:                         # pita perunggu di tepi bawah V
				c = _col("gold")
				h = 0.85
			elif v > 0.945:                         # alur di bawah tepi
				c = c.darkened(0.35)
				h = 0.3
			var du := minf(u, 1.0 - u)
			if du < 0.008:                          # rusuk tengah depan
				c = _col("steel_light")
				h = 0.85
			elif du < 0.022:
				h = 0.65
			_px(r.position.x + x, r.position.y + y, c, h, rg, 0.75)


func _paint_lames() -> void:
	var r: Rect2i = REGIONS["lames"]
	for y in r.size.y:
		for x in r.size.x:
			var v := float(y) / float(r.size.y)
			var c := _col("steel_light").lerp(_col("steel_dark"), v * 0.6)
			var h := 0.55
			var rg := 0.42
			if v > 0.95:                            # tepi bawah menonjol
				c = _col("steel_light")
				h = 0.88
			elif v > 0.89:                          # alur di atas tepi
				c = c.darkened(0.3)
				h = 0.3
				rg = 0.65
			_px(r.position.x + x, r.position.y + y, c, h, rg, 0.75)


func _paint_pauldron() -> void:
	var r: Rect2i = REGIONS["pauldron"]
	for y in r.size.y:
		for x in r.size.x:
			var v := float(y) / float(r.size.y)
			var c := _col("steel_light").lerp(_col("steel"), v * 0.6)
			var h := 0.55
			var rg := 0.40
			if v > 0.93:                            # pita perunggu di tepi bawah pelat
				c = _col("gold")
				h = 0.85
				rg = 0.42
			elif v > 0.87:
				c = c.darkened(0.3)
				h = 0.28
				rg = 0.6
			elif v < 0.04:
				h = 0.7
			_px(r.position.x + x, r.position.y + y, c, h, rg, 0.8)


func _paint_mail() -> void:
	var r: Rect2i = REGIONS["mail"]
	for y in r.size.y:
		for x in r.size.x:
			if y > 118:                             # tepi bawah kulit
				_px(r.position.x + x, r.position.y + y, _col("leather"), 0.8, 0.75, 0.0)
				continue
			var row := y / 6
			var xo := x + (row % 2) * 3
			var dx := float(xo % 6) - 3.0
			var dy := float(y % 6) - 3.0
			var d := sqrt(dx * dx + dy * dy)
			if d > 1.4 and d < 3.2:
				_px(r.position.x + x, r.position.y + y, _col("steel_dark").lerp(_col("steel"), 0.5), 0.8, 0.5, 0.9)
			else:
				_px(r.position.x + x, r.position.y + y, _col("black"), 0.2, 0.8, 0.3)


func _paint_buckle() -> void:
	var r: Rect2i = REGIONS["buckle"]
	for y in r.size.y:
		for x in r.size.x:
			var dx := float(x) - 48.0
			var dy := float(y) - 48.0
			var d := sqrt(dx * dx + dy * dy)
			var c := _col("gold")
			var h := 0.5
			if d > 44.0:
				c = _col("gold_dark")
				h = 0.4
			elif d > 36.0:
				h = 0.8                              # bingkai menonjol
			else:
				var t := 1.0 - d / 36.0              # kubah halus
				h = 0.55 + 0.35 * sqrt(maxf(t, 0.0))
				c = _col("gold").lerp(_col("gold_dark"), 0.3 * (d / 36.0))
			_px(r.position.x + x, r.position.y + y, c, h, 0.42, 1.0)


func _paint_visor() -> void:
	var r: Rect2i = REGIONS["visor"]
	for y in r.size.y:
		for x in r.size.x:
			var c := _col("steel_light").lerp(_col("steel"), float(y) / float(r.size.y) * 0.5)
			var h := 0.55
			var rg := 0.38
			var mt := 0.85
			if x < 3 or x > 124 or y < 2 or y > 61:
				c = _col("steel")
				h = 0.8
			elif y >= 7 and y <= 15 and x >= 8 and x <= 119:        # celah mata
				c = _col("black")
				h = 0.0
				rg = 0.9
				mt = 0.0
			elif absf(float(x) - 63.5) < 1.6:                         # rusuk tengah visor
				c = _col("steel_light")
				h = 0.8
			_px(r.position.x + x, r.position.y + y, c, h, rg, mt)


func _paint_helm() -> void:
	var r: Rect2i = REGIONS["helm"]
	var sz := float(r.size.x)
	for y in r.size.y:
		for x in r.size.x:
			var u := float(x) / float(r.size.x)
			var v := float(y) / float(r.size.y)
			var a := u * TAU
			var fr := maxf(cos(a), 0.0)
			var c := _col("steel").lerp(_col("steel_light"), 0.30 * fr * fr)
			c = c.lerp(_col("steel_dark"), 0.30 * pow(absf(sin(a)), 2.0) + 0.25 * v)
			var h := 0.55
			var rg := 0.55
			var du := minf(u, 1.0 - u)
			# ukiran filigree bergelombang (alur dangkal)
			var wv := 0.47 + 0.07 * sin(u * TAU * 6.0)
			if du > 0.05 and v > 0.22 and v < 0.72 and absf(v - wv) * sz < 1.6:
				c = _col("gold_dark")
				h = 0.2
				rg = 0.6
			if v > 0.955:                            # pita perunggu di tepi bawah
				c = _col("gold")
				h = 0.85
				rg = 0.5
			elif v > 0.90:                           # alur di atas pita
				c = c.darkened(0.4)
				h = 0.25
			if du < 0.008:                           # rusuk tengah
				c = _col("steel_light")
				h = 0.85
			elif du < 0.02:
				h = 0.65
			# baris paku keling
			var cx := roundf(float(x) / 11.0) * 11.0
			var dxr := float(x) - cx
			var dyr := float(y) - 0.82 * float(r.size.y)
			if dxr * dxr + dyr * dyr < 6.0:
				c = _col("steel_light")
				h = 0.95
				rg = 0.45
			_px(r.position.x + x, r.position.y + y, c, h, rg, 0.9)


func _blur_height(rad: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	var out := PackedFloat32Array()
	tmp.resize(ATLAS * ATLAS)
	out.resize(ATLAS * ATLAS)
	var norm := 1.0 / float(2 * rad + 1)
	for y in ATLAS:
		for x in ATLAS:
			var sm := 0.0
			for k in range(-rad, rad + 1):
				sm += _hgt[y * ATLAS + clampi(x + k, 0, ATLAS - 1)]
			tmp[y * ATLAS + x] = sm * norm
	for y in ATLAS:
		for x in ATLAS:
			var sm := 0.0
			for k in range(-rad, rad + 1):
				sm += tmp[clampi(y + k, 0, ATLAS - 1) * ATLAS + x]
			out[y * ATLAS + x] = sm * norm
	return out


## Pass weathering: butiran halus, bercak/penyok, kotoran di cekungan, aus di tepi, roughness bervariasi, baret.
## Jalan SETELAH semua _paint_*, SEBELUM _make_normal. (GDScript: beberapa detik sampai belasan detik.)
func _weather() -> void:
	var n_fine := FastNoiseLite.new()
	n_fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_fine.frequency = 0.45
	n_fine.seed = 11
	var n_mid := FastNoiseLite.new()
	n_mid.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_mid.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_mid.fractal_octaves = 3
	n_mid.frequency = 0.035
	n_mid.seed = 23
	var blur := _blur_height(3)
	var dirt := Color(0.07, 0.06, 0.05)
	for y in ATLAS:
		for x in ATLAS:
			var i := y * ATLAS + x
			var f := n_fine.get_noise_2d(x, y)
			var m := n_mid.get_noise_2d(x, y)
			var edge := clampf((_hgt[i] - blur[i]) * 6.0, -1.0, 1.0)
			var wear := maxf(edge, 0.0)
			var cav := maxf(-edge, 0.0)
			var c := _alb.get_pixel(x, y)
			var o := _orm.get_pixel(x, y)
			if o.b > 0.5:
				var k := 0.82 + 0.22 * m + 0.08 * f
				c = Color(c.r * k, c.g * k, c.b * k)
				c = c.lerp(dirt, cav * 0.55)
				c = c.lerp(c.lightened(0.35), wear * 0.5)
				o.g = clampf(o.g + 0.22 + 0.16 * m + 0.08 * f + cav * 0.25 - wear * 0.18, 0.25, 0.95)
				o.b = clampf(o.b - cav * 0.3, 0.4, 1.0)
			else:
				o.g = clampf(o.g + 0.08 * f, 0.4, 1.0)
			_alb.set_pixel(x, y, c)
			_orm.set_pixel(x, y, o)
			_hgt[i] += f * 0.025 + m * 0.04
	_scratches(450)


func _scratches(count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var names := ["torso", "lames", "pauldron", "helm"]
	for n in count:
		var key: String = names[rng.randi() % names.size()]
		var r: Rect2i = REGIONS[key]
		var p := Vector2(r.position) + Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y)
		var ang := rng.randf() * TAU
		var dir := Vector2(cos(ang), sin(ang))
		for st in rng.randi_range(8, 40):
			var q := p + dir * float(st)
			var px := int(q.x)
			var py := int(q.y)
			if px < r.position.x or py < r.position.y or px >= r.end.x or py >= r.end.y:
				break
			_alb.set_pixel(px, py, _alb.get_pixel(px, py).lerp(_col("steel_light"), 0.5))
			var o := _orm.get_pixel(px, py)
			o.g = maxf(o.g * 0.7, 0.2)
			_orm.set_pixel(px, py, o)
			_hgt[py * ATLAS + px] -= 0.06


## Height map -> normal map (konvensi OpenGL / Godot: +Y hijau = atas gambar).
func _make_normal(strength: float) -> Image:
	var img := Image.create(ATLAS, ATLAS, false, Image.FORMAT_RGBA8)
	for y in ATLAS:
		var yu := maxi(y - 1, 0)
		var yd := mini(y + 1, ATLAS - 1)
		for x in ATLAS:
			var xl := maxi(x - 1, 0)
			var xr := mini(x + 1, ATLAS - 1)
			var dx := (_hgt[y * ATLAS + xr] - _hgt[y * ATLAS + xl]) * 0.5
			var dy := (_hgt[yd * ATLAS + x] - _hgt[yu * ATLAS + x]) * 0.5
			var n := Vector3(-dx * strength, dy * strength, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return img
