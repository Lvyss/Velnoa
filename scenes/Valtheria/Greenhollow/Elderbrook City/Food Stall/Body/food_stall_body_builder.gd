@tool
extends EditorScript

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Food Stall/Body/"
const WIDTH := 4.0
const DEPTH := 2.8
const POST := 0.24
const DECK_TOP := 0.28
const POST_TOP := 2.13
const TIE_TOP := 2.33
const TIE_Z := 1.58
const RIDGE_H := 3.3
const SLOPE := 0.70
const RAFTER_FOOT_Z := 1.34
const RAFTER_W := 0.17
const RAFTER_D := 0.17
const BOW := 0.055
const WOOD_CLEARANCE := 0.045
const PIVOT_RIDGE_R := 0.105
const ROOF_HX := 1.98
const HEM_Z := 1.50
const HEM_DROOP := 0.13
const CLOTH_SAG := 0.05
const CLOTH_FOLD := 0.03
const COUNTER_TOP_Y := 1.0
const DECK_X0 := -2.35
const DECK_X1 := 2.12
const DECK_Z0 := -1.52
const DECK_Z1 := 1.52
const RIM_T := 0.09
const RIM_Y0 := 0.11
const GENERATE_UV2 := true
const COMPRESS_FILE := true
const LIGHTMAP_TEXEL := 0.25
const USE_ATLAS := true
const TIMBER_VARIETY := true
const EAVE_H := POST_TOP
const PROP_DETAIL := 0.6   # 1.0 = seperti sekarang, 0.6 = jauh lebih ringan

const SKIP_BOTTOM := ["ny"]              # berdiri di lantai / di atas permukaan
const SKIP_BACK := ["nz"]                # nempel dinding belakang
const SKIP_BACK_BOTTOM := ["nz", "ny"]   # nempel dinding + berdiri di lantai
const SKIP_ENDS := ["nz", "pz"]      

const ATLAS_SIZE := 512.0
const CELL_PX := 64.0
const UV_INSET_PX := 0.5
const CELLS := {
	"wood_plank": Vector2i(0, 0), "rough_beam": Vector2i(1, 0),
	"canvas_cream": Vector2i(2, 0), "canvas_red": Vector2i(3, 0),
	"iron": Vector2i(4, 0), "rope": Vector2i(5, 0),
	"burlap": Vector2i(6, 0), "basket": Vector2i(7, 0),
	"clay": Vector2i(0, 1), "bread": Vector2i(1, 1),
	"dried_herbs": Vector2i(2, 1), "lantern_glass": Vector2i(3, 1),
	"slate": Vector2i(4, 1), "wood_dark": Vector2i(5, 1),
	"beam_worn": Vector2i(6, 1), "beam_fresh": Vector2i(7, 1),
	"beam_eroded": Vector2i(0, 2), "plank_worn": Vector2i(1, 2),
	"plank_fresh": Vector2i(2, 2),
}
const BEAM_VARIANTS := ["rough_beam", "rough_beam", "beam_worn", "beam_eroded", "beam_fresh"]
const PLANK_VARIANTS := ["wood_plank", "wood_plank", "plank_worn", "plank_fresh"]
const CELL_TINT := {
	"wood_plank": Color(0.59, 0.39, 0.24), "rough_beam": Color(0.52, 0.34, 0.21),
	"canvas_cream": Color(0.91, 0.87, 0.75), "canvas_red": Color(0.79, 0.40, 0.38),
	"iron": Color(0.27, 0.28, 0.34), "rope": Color(0.70, 0.56, 0.37),
	"burlap": Color(0.64, 0.52, 0.38), "basket": Color(0.69, 0.50, 0.27),
	"clay": Color(0.72, 0.40, 0.26), "bread": Color(0.80, 0.53, 0.24),
	"dried_herbs": Color(0.36, 0.48, 0.21), "lantern_glass": Color(1.0, 0.75, 0.31),
	"slate": Color(0.18, 0.22, 0.20), "wood_dark": Color(0.38, 0.26, 0.16),
	"beam_worn": Color(0.55, 0.45, 0.36), "beam_fresh": Color(0.62, 0.42, 0.26), "beam_eroded": Color(0.46, 0.33, 0.22),
	"plank_worn": Color(0.58, 0.48, 0.38), "plank_fresh": Color(0.68, 0.46, 0.28),
}

const HW := WIDTH * 0.5
const HD := DEPTH * 0.5
const PX := HW - POST * 0.5
const PZ := HD - POST * 0.5

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _trng := RandomNumberGenerator.new()
var _variety := false
var _bad_winding := 0


func _run() -> void:
	print(build_all())

func _append_mesh(mesh: ArrayMesh) -> void:
	var arrays := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in verts.size():
		_st.set_normal(norms[i])
		_st.set_uv(uvs[i])
		_st.set_color(cols[i])
		_st.add_vertex(verts[i])
	# Note: kalau _st pakai index() di _finish, cukup tambah vertex berurutan.

func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_rng.seed = 606
	_trng.seed = 1717
	_bad_winding = 0
	var report := {}
	report["body_tris"] = _save(_build_body(), "food_stall_body.res")
	report["bad_winding"] = _bad_winding
	return report

# ======================= building =======================
func _build_body() -> ArrayMesh:
	_begin()
	_variety = TIMBER_VARIETY
	_deck()
	_posts()
	_end_wall(1.0, true)
	_end_wall(-1.0, false)
	_back_wall()
	_counter()
	_front_braces()
	_gables()
	_roof_frame()
	_roof()
	_ropes()
	_props_interior()
	_props_counter()
	_props_hanging()
	_props_exterior()
	_lanterns()
		# Bangku depan (4 stool)
	_stool_at(Vector3(-1.2, 0.0, 1.85), deg_to_rad(6.0))
	_stool_at(Vector3(-0.4, 0.0, 1.85), deg_to_rad(-4.0))
	_stool_at(Vector3(0.4, 0.0, 1.85), deg_to_rad(3.0))
	_stool_at(Vector3(1.2, 0.0, 1.85), deg_to_rad(-5.0))
	# Papan menu depan kiri
	_menu_board_at(Vector3(-1.62, 0.0, 1.72), deg_to_rad(10.0))
	var m := _finish()
	_variety = false
	return m


# ---------- helpers ----------
func _face(pts: Array, ref: Vector3, cell: String, col := Color.WHITE, turn := false) -> void:
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	var n := Vector3.ZERO
	for i in pts.size():
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % pts.size()]
		n += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	if n.dot(c - ref) < 0.0:
		pts = pts.duplicate()
		pts.reverse()
	if pts.size() == 4:
		_quad(pts[0], pts[1], pts[2], pts[3], cell, col, turn)
	else:
		for i in range(1, pts.size() - 1):
			_tri(pts[0], pts[i], pts[i + 1], Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), cell, col)


func _quad_uv(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ref: Vector3, cell: String, col: Color, uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2) -> void:
	var pts: Array = [a, b, c, d]
	var uvs: Array = [uva, uvb, uvc, uvd]
	var n := (b - a).cross(d - a).normalized()
	if n.dot((a + c) * 0.5 - ref) < 0.0:
		pts = [a, d, c, b]
		uvs = [uva, uvd, uvc, uvb]
		n = -n
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var r := _cell_rect(cell)
	for i in [0, 2, 1, 0, 3, 2]:
		var p: Vector3 = pts[i]
		var uv: Vector2 = uvs[i]
		_vert(p, n, r.position + r.size * uv, cell, col)


func _prism_post(cx: float, cz: float, y0: float, y1: float, half: float, ch: float) -> void:
	var prof: Array[Vector2] = [Vector2(half - ch, half), Vector2(-half + ch, half), Vector2(-half, half - ch), Vector2(-half, -half + ch), Vector2(-half + ch, -half), Vector2(half - ch, -half), Vector2(half, -half + ch), Vector2(half, half - ch)]
	var ref := Vector3(cx, (y0 + y1) * 0.5, cz)
	for i in 8:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[(i + 1) % 8]
		_face([Vector3(cx + a.x, y0, cz + a.y), Vector3(cx + b.x, y0, cz + b.y), Vector3(cx + b.x, y1, cz + b.y), Vector3(cx + a.x, y1, cz + a.y)], ref, _pick("rough_beam"))


func _sweep(path: Array[Vector3], right: Vector3, w: float, d: float, vert0: bool, vert1: bool, cell: String, col := Color.WHITE) -> void:
	var secs: Array = []
	var n := path.size()
	for i in n:
		var t: Vector3
		if i == 0:
			t = path[1] - path[0]
		elif i == n - 1:
			t = path[i] - path[i - 1]
		else:
			t = path[i + 1] - path[i - 1]
		t = t.normalized()
		var up := right.cross(t).normalized()
		if up.y < 0.0:
			up = -up
		var uvec := up * (d * 0.5)
		if (i == 0 and vert0) or (i == n - 1 and vert1):
			uvec = Vector3(0, 1, 0) * (d * 0.5 / maxf(absf(up.y), 0.25))
		var rv := right * (w * 0.5)
		var p: Vector3 = path[i]
		secs.append([p - rv - uvec, p + rv - uvec, p + rv + uvec, p - rv + uvec])
	for i in n - 1:
		var ref := (path[i] + path[i + 1]) * 0.5
		var s0: Array = secs[i]
		var s1: Array = secs[i + 1]
		for k in 4:
			_face([s0[k], s0[(k + 1) % 4], s1[(k + 1) % 4], s1[k]], ref, cell, col)
	_face(secs[0], path[1], cell, col)
	_face(secs[n - 1], path[n - 2], cell, col)


func _plank_wall(p0: Vector3, p1: Vector3, y0: float, y1: float, n: int, half_t: float, top: bool, caps: bool) -> void:
	var dir := p1 - p0
	var length := dir.length()
	var fwd := dir / length
	var normal := Vector3(fwd.z, 0.0, -fwd.x).normalized()
	var lift := Vector3(0, y1 - y0, 0)
	var base := Vector3(0, y0, 0)
	var ref := (p0 + p1) * 0.5 + Vector3(0, (y0 + y1) * 0.5, 0)
	var ws: Array[float] = []
	var sum := 0.0
	for i in n:
		var w := _rng.randf_range(0.82, 1.18)
		ws.append(w)
		sum += w
	var gap := 0.010
	var u0 := 0.0
	for i in n:
		var u1 := u0 + ws[i] / sum
		var seg0: float = u0 * length + (gap * 0.5 if i > 0 else 0.0)
		var seg1: float = u1 * length - (gap * 0.5 if i < n - 1 else 0.0)
		var a := p0 + fwd * seg0 + base
		var b := p0 + fwd * seg1 + base
		var k := _vary(0.08)
		var col := Color(k, k, k)
		var dark := Color(k * 0.36, k * 0.36, k * 0.36)
		var cell := _pick("wood_plank")
		var dj := _rng.randf_range(-0.0015, 0.0015)
		var of := normal * (half_t + dj)
		var ob := normal * (-half_t + dj)
		var af := a + of
		var bf := b + of
		var ab := a + ob
		var bb := b + ob
		var u_l := _rng.randf_range(0.08, 0.14)
		var u_r := _rng.randf_range(0.86, 0.92)
		if _rng.randf() < 0.5:
			var tmp := u_l; u_l = u_r; u_r = tmp
		var v_t := 0.06
		var v_b := 0.94
		if _rng.randf() < 0.5:
			var tmpv := v_t; v_t = v_b; v_b = tmpv
		for offset_pair in [[af, bf], [ab, bb]]:
			var qa: Vector3 = offset_pair[0]
			var qb: Vector3 = offset_pair[1]
			_quad_uv(qa, qb, qb + lift, qa + lift, ref, cell, col, Vector2(u_l, v_b), Vector2(u_r, v_b), Vector2(u_r, v_t), Vector2(u_l, v_t))
		_quad_uv(af, ab, ab + lift, af + lift, ref, cell, dark, Vector2(0.48, v_b), Vector2(0.52, v_b), Vector2(0.52, v_t), Vector2(0.48, v_t))
		_quad_uv(bf, bb, bb + lift, bf + lift, ref, cell, dark, Vector2(0.48, v_b), Vector2(0.52, v_b), Vector2(0.52, v_t), Vector2(0.48, v_t))
		if top:
			_quad_uv(af + lift, bf + lift, bb + lift, ab + lift, ref, cell, col, Vector2(u_l, 0.06), Vector2(u_r, 0.06), Vector2(u_r, 0.10), Vector2(u_l, 0.10))
		_quad_uv(af, bf, bb, ab, ref, cell, dark, Vector2(u_l, 0.90), Vector2(u_r, 0.90), Vector2(u_r, 0.94), Vector2(u_l, 0.94))
		u0 = u1
	if caps:
		for e in [p0, p1]:
			var q: Vector3 = e + base
			_face([q + normal * half_t, q - normal * half_t, q - normal * half_t + lift, q + normal * half_t + lift], ref, _pick("wood_plank"), Color.WHITE, true)

func _ribbon(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cell: String, col: Color) -> void:
	var ref := (a + b + c + d) * 0.25 - Vector3(0, 0.05, 0)
	_quad_uv(a, b, c, d, ref, cell, col, Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.9, 0.9), Vector2(0.1, 0.9))
	
func _axis_basis(axis: Vector3) -> Basis:
	var y := axis.normalized()
	var helper := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var x := helper.cross(y).normalized()
	return Basis(x, y, x.cross(y))


func _ring(p: Vector3, axis: Vector3, r: float, w: float) -> void:
	add_frustum(p - axis.normalized() * (w * 0.5), r, r, w, 8, "rope", Color.WHITE, _axis_basis(axis), false, false)


# ---------- props helpers ----------


func _loaf_profile(u: float) -> float:
	var x := clampf(u, 0.0, 1.0)
	var s := sin(PI * x)
	# ujung roti tumpul & gendut, nggak lancip
	var body := pow(maxf(s, 0.0), 0.38)
	var cap := smoothstep(0.0, 0.08, x) * smoothstep(0.0, 0.08, 1.0 - x)
	return maxf(body * cap, 0.26)


func _roll(p: Vector3, s_side: float, s_up: float, length: float, yaw: float, tilt_x := 0.0, tilt_z := 0.0) -> void:
	var yb := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z))
	var axis_len := yb.z
	var axis_up := yb.y
	var axis_side := yb.x

	var slashes := [
		[0.36, 0.15, 1.9, 0.16, 0.44],
		[0.64, -0.15, -1.9, 0.16, 0.44],
	]

	var rings := _seg(12, 8)
	var sides := _seg(16, 10)
	var rx := s_side
	var rz := s_up

	var grid_p: Array = []
	var grid_n: Array = []
	var grid_cut: Array = []

	for i in range(rings + 1):
		var u := float(i) / float(rings)
		var prof := pow(maxf(sin(PI * clampf(u, 0.0, 1.0)), 0.0001), 0.56)
		if u < 0.12:
			prof *= lerpf(0.64, 1.0, u / 0.12)
		var row_p: Array = []
		var row_n: Array = []
		var row_c: Array = []
		for j in sides:
			var ang := TAU * float(j) / float(sides)
			var sin_a := sin(ang)
			var cos_a := cos(ang)
			var cut := 0.0
			if cos_a > -0.1:
				for sl in slashes:
					var uc: float = float(sl[0])
					var a0: float = float(sl[1])
					var slope: float = float(sl[2])
					var wu: float = float(sl[3])
					var wa: float = float(sl[4])
					var du := (u - uc) / wu
					var line_a := a0 + (u - uc) * slope
					var da := wrapf(ang - line_a, -PI, PI) / wa
					var d2 := du * du + da * da
					if d2 < 1.0:
						cut = maxf(cut, 1.0 - d2)
			var groove := smoothstep(0.0, 1.0, cut)
			var rr_x := rx * prof * (1.0 - 0.24 * groove)
			var rr_z := rz * prof * (1.0 - 0.24 * groove)
			var pos := p - axis_len * ((u - 0.5) * length) + axis_side * (sin_a * rr_x) + axis_up * (cos_a * rr_z)
			var nl := Vector3(
				sin_a * prof / maxf(rx, 0.001),
				(0.5 - u) * 1.6 / maxf(length, 0.001) * 0.55,
				cos_a * prof / maxf(rz, 0.001)
			).normalized()
			var nw := (axis_side * nl.x + axis_len * nl.y + axis_up * nl.z).normalized()
			row_p.append(pos)
			row_n.append(nw)
			row_c.append(groove)
		grid_p.append(row_p)
		grid_n.append(row_n)
		grid_cut.append(row_c)

	var r_bread := _cell_rect("bread")
	var col_body := Color(1.0, 0.92, 0.80)
	var col_groove := Color(0.72, 0.58, 0.40)

	for i in rings:
		var v0 := 0.92 - 0.84 * float(i) / float(rings)
		var v1 := 0.92 - 0.84 * float(i + 1) / float(rings)
		for j in sides:
			var j2 := (j + 1) % sides
			var p00: Vector3 = grid_p[i][j]
			var p10: Vector3 = grid_p[i][j2]
			var p11: Vector3 = grid_p[i + 1][j2]
			var p01: Vector3 = grid_p[i + 1][j]
			var n00: Vector3 = grid_n[i][j]
			var n10: Vector3 = grid_n[i][j2]
			var n11: Vector3 = grid_n[i + 1][j2]
			var n01: Vector3 = grid_n[i + 1][j]
			var g_avg: float = (float(grid_cut[i][j]) + float(grid_cut[i][j2]) + float(grid_cut[i + 1][j2]) + float(grid_cut[i + 1][j])) * 0.25
			var col: Color = col_body.lerp(col_groove, clampf(g_avg * 1.4, 0.0, 1.0))
			var uv00 := Vector2(0.15, v0)
			var uv10 := Vector2(0.85, v0)
			var uv11 := Vector2(0.85, v1)
			var uv01 := Vector2(0.15, v1)
			var ps := [p00, p10, p11, p01]
			var ns := [n00, n10, n11, n01]
			var uvs := [uv00, uv10, uv11, uv01]
			for idx in [0, 2, 1, 0, 3, 2]:
				var ii: int = int(idx)
				_vert(ps[ii], ns[ii], r_bread.position + r_bread.size * uvs[ii], "bread", col)

func _bread_basket(p: Vector3, yaw: float, count := 2) -> void:
	var br := 0.158
	var bh := 0.095
	_basket(p, br, bh)
	var yb := Basis(Vector3.UP, yaw)
	var floor_y := p.y + bh * 0.34
	var s_side := 0.046
	var s_up := 0.038
	var length := 0.145
	if count >= 3:
		var o1 := yb * Vector3(-0.050, 0.0, -0.032)
		_roll(Vector3(p.x + o1.x, floor_y + s_up * 0.95, p.z + o1.z), s_side * 0.98, s_up * 0.98, length * 0.96, yaw + 0.62, 0.05, 0.14)
		var o2 := yb * Vector3(0.050, 0.0, -0.032)
		_roll(Vector3(p.x + o2.x, floor_y + s_up * 0.95, p.z + o2.z), s_side * 0.98, s_up * 0.98, length * 0.96, yaw - 0.62, 0.05, -0.14)
		var o3 := yb * Vector3(0.0, 0.0, 0.044)
		_roll(Vector3(p.x + o3.x, floor_y + s_up * 1.58, p.z + o3.z), s_side, s_up, length, yaw + 0.08, -0.10, 0.0)
	else:
		var o1 := yb * Vector3(-0.052, 0.0, 0.006)
		_roll(Vector3(p.x + o1.x, floor_y + s_up, p.z + o1.z), s_side * 1.04, s_up * 1.04, length * 1.02, yaw + 0.32, 0.04, 0.10)
		var o2 := yb * Vector3(0.052, 0.0, -0.006)
		_roll(Vector3(p.x + o2.x, floor_y + s_up, p.z + o2.z), s_side * 1.04, s_up * 1.04, length * 1.02, yaw - 0.32, 0.04, -0.10)
		
func _basket(p: Vector3, r: float, h: float) -> void:
	var col := Color(1.0, 0.98, 0.94)
	var dark := Color(0.62, 0.55, 0.45)
	var n := _seg(14, 8)
	add_frustum(p, r * 0.66, r * 0.98, h, n, "basket", col, Basis.IDENTITY, false, true)
	add_frustum(p + Vector3(0, h * 0.84, 0), r * 0.96, r * 1.05, h * 0.16, n, "basket", col, Basis.IDENTITY, false, false)
	add_frustum(p + Vector3(0, h, 0), r * 1.05, r * 0.88, h * 0.10, n, "basket", col.lightened(0.08), Basis.IDENTITY, false, false)
	add_frustum(p + Vector3(0, h * 0.94, 0), r * 0.88, r * 0.66, -h * 0.62, n, "basket", dark, Basis.IDENTITY, false, false)
	add_frustum(p + Vector3(0, h * 0.30, 0), r * 0.62, r * 0.66, 0.012, n, "burlap", Color(0.55, 0.48, 0.38), Basis.IDENTITY, true, false)
	
func _emit_smooth_quad(p00: Vector3, p10: Vector3, p11: Vector3, p01: Vector3, n00: Vector3, n10: Vector3, n11: Vector3, n01: Vector3, uv00: Vector2, uv10: Vector2, uv11: Vector2, uv01: Vector2, desired: Vector3, cell: String, col: Color) -> void:
	var fn := (p10 - p00).cross(p01 - p00)
	var r := _cell_rect(cell)
	var ps := [p00, p10, p11, p01]
	var ns := [n00, n10, n11, n01]
	var uvs := [uv00, uv10, uv11, uv01]
	var order := [0, 2, 1, 0, 3, 2]
	if fn.dot(desired) < 0.0:
		order = [0, 1, 2, 0, 2, 3]
	for idx in order:
		var ii: int = int(idx)
		_vert(ps[ii], ns[ii], r.position + r.size * (uvs[ii] as Vector2), cell, col)


func _dish(p: Vector3, radius: float, height: float, cell: String, col_out: Color, col_rim: Color, col_in: Color) -> void:
	var sides := _seg(18, 10)
	var prof := [
		[0.001, 0.00, col_out],
		[0.55, 0.00, col_out],
		[1.00, 0.55, col_out],
		[1.00, 1.00, col_rim],
		[0.86, 1.00, col_rim],
		[0.56, 0.54, col_in],
		[0.06, 0.40, col_in],
		[0.001, 0.40, col_in],
	]
	var np := prof.size()
	var nr_arr: Array[float] = []
	var ny_arr: Array[float] = []
	for i in np:
		var ia: int = maxi(i - 1, 0)
		var ib: int = mini(i + 1, np - 1)
		var ra: float = float(prof[ia][0]) * radius
		var ya: float = float(prof[ia][1]) * height
		var rb: float = float(prof[ib][0]) * radius
		var yb: float = float(prof[ib][1]) * height
		var dr := rb - ra
		var dy := yb - ya
		var nr := dy
		var ny := -dr
		if i == 0:
			nr = 0.0
			ny = -1.0
		elif i == np - 1:
			nr = 0.0
			ny = 1.0
		var ln := sqrt(nr * nr + ny * ny)
		if ln < 0.0001:
			nr = 0.0
			ny = 1.0
		else:
			nr /= ln
			ny /= ln
		nr_arr.append(nr)
		ny_arr.append(ny)

	var r_rect := _cell_rect(cell)
	for i in range(np - 1):
		var r0: float = float(prof[i][0]) * radius
		var r1: float = float(prof[i + 1][0]) * radius
		var y0: float = float(prof[i][1]) * height
		var y1: float = float(prof[i + 1][1]) * height
		var c0: Color = prof[i][2]
		var c1: Color = prof[i + 1][2]
		var col := c0.lerp(c1, 0.5)
		var v0 := 0.15 + 0.70 * float(i) / float(np - 1)
		var v1 := 0.15 + 0.70 * float(i + 1) / float(np - 1)
		for j in sides:
			var j2 := (j + 1) % sides
			var a0 := TAU * float(j) / float(sides)
			var a1 := TAU * float(j2) / float(sides)
			var rad0 := Vector3(sin(a0), 0.0, cos(a0))
			var rad1 := Vector3(sin(a1), 0.0, cos(a1))
			var p00 := p + rad0 * r0 + Vector3(0, y0, 0)
			var p10 := p + rad1 * r0 + Vector3(0, y0, 0)
			var p11 := p + rad1 * r1 + Vector3(0, y1, 0)
			var p01 := p + rad0 * r1 + Vector3(0, y1, 0)
			var n00 := (rad0 * nr_arr[i] + Vector3(0, ny_arr[i], 0)).normalized()
			var n10 := (rad1 * nr_arr[i] + Vector3(0, ny_arr[i], 0)).normalized()
			var n11 := (rad1 * nr_arr[i + 1] + Vector3(0, ny_arr[i + 1], 0)).normalized()
			var n01 := (rad0 * nr_arr[i + 1] + Vector3(0, ny_arr[i + 1], 0)).normalized()
			var desired := (n00 + n10 + n11 + n01).normalized()
			_emit_smooth_quad(p00, p10, p11, p01, n00, n10, n11, n01,
				Vector2(0.2, v0), Vector2(0.8, v0), Vector2(0.8, v1), Vector2(0.2, v1),
				desired, cell, col)


func _plates(p: Vector3, r: float, count: int) -> void:
	var col_out := Color(0.92, 0.90, 0.84)
	var col_rim := Color(0.96, 0.94, 0.87)
	var col_in := Color(0.60, 0.58, 0.52)
	var h := 0.022
	var gap := 0.014
	for i in count:
		var base := p + Vector3(0, float(i) * gap, 0)
		_dish(base, r, h, "clay", col_out, col_rim, col_in)


func _bowl(p: Vector3, r: float) -> void:
	_dish(p, r, r * 0.62, "clay", Color(1.0, 0.92, 0.82), Color(0.98, 0.86, 0.72), Color(0.42, 0.26, 0.16))


func _jug_handle(p: Vector3, s: float, h_total: float, r_belly: float, r_neck: float, col: Color) -> void:
	var segs := _seg(12, 6)
	var sides := _seg(8, 5)
	var a := p + Vector3(-r_neck * 0.85, h_total * 0.82, 0.0)
	var b := p + Vector3(-r_belly * 0.88, h_total * 0.36, 0.0)
	var c := p + Vector3(-r_belly * 1.78, h_total * 0.59, 0.0)
	var pts: Array[Vector3] = []
	var tans: Array[Vector3] = []
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var om := 1.0 - t
		var pos := a * (om * om) + c * (2.0 * om * t) + b * (t * t)
		var tan := (c - a) * (2.0 * om) + (b - c) * (2.0 * t)
		pts.append(pos)
		tans.append(tan.normalized())
	var rv := 0.018 * s
	var rz := 0.023 * s
	var ring_p: Array = []
	var ring_n: Array = []
	for i in range(segs + 1):
		var tv: Vector3 = tans[i]
		var side_v := tv.cross(Vector3.BACK).normalized()
		if side_v.length() < 0.1:
			side_v = Vector3.UP
		var row_p: Array = []
		var row_n: Array = []
		for j in sides:
			var ang := TAU * float(j) / float(sides)
			var ca := cos(ang)
			var sa := sin(ang)
			var off := Vector3.BACK * (ca * rz) + side_v * (sa * rv)
			row_p.append(pts[i] + off)
			row_n.append((Vector3.BACK * (ca / rz) + side_v * (sa / rv)).normalized())
		ring_p.append(row_p)
		ring_n.append(row_n)
	for i in segs:
		var v0 := 0.15 + 0.70 * float(i) / float(segs)
		var v1 := 0.15 + 0.70 * float(i + 1) / float(segs)
		for j in sides:
			var j2 := (j + 1) % sides
			var p00: Vector3 = ring_p[i][j]
			var p10: Vector3 = ring_p[i][j2]
			var p11: Vector3 = ring_p[i + 1][j2]
			var p01: Vector3 = ring_p[i + 1][j]
			var n00: Vector3 = ring_n[i][j]
			var n10: Vector3 = ring_n[i][j2]
			var n11: Vector3 = ring_n[i + 1][j2]
			var n01: Vector3 = ring_n[i + 1][j]
			var desired := (n00 + n10 + n11 + n01).normalized()
			var u0 := float(j) / float(sides)
			var u1 := float(j + 1) / float(sides)
			_emit_smooth_quad(p00, p10, p11, p01, n00, n10, n11, n01,
				Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1),
				desired, "clay", col)


func _jug(p: Vector3, s: float) -> void:
	var rings := _seg(12, 8)
	var sides := _seg(16, 10)
	var r_belly := 0.125 * s
	var r_neck := 0.056 * s
	var r_lip := 0.078 * s
	var h_total := 0.34 * s
	var h_neck_start := 0.20 * s
	var col_body := Color(1.0, 0.90, 0.80)
	var col_lip := Color(0.96, 0.82, 0.70)
	var col_in_top := Color(0.42, 0.26, 0.15)
	var col_in_bot := Color(0.14, 0.08, 0.04)
	var r_tex := _cell_rect("clay")

	var grid_p: Array = []
	var grid_n: Array = []
	for i in range(rings + 1):
		var u := float(i) / float(rings)
		var y := u * h_total
		var prof := 0.0
		if y < h_neck_start:
			var t := y / h_neck_start
			prof = maxf(sin(PI * pow(t, 0.76)) * r_belly, r_belly * 0.34)
		else:
			var t2 := (y - h_neck_start) / (h_total - h_neck_start)
			if t2 < 0.55:
				prof = lerpf(r_belly * 0.42, r_neck, t2 / 0.55)
			else:
				var t3 := (t2 - 0.55) / 0.45
				prof = lerpf(r_neck, r_lip, smoothstep(0.0, 1.0, t3))
		var row_p: Array = []
		var row_n: Array = []
		for j in sides:
			var ang := TAU * float(j) / float(sides)
			var sin_a := sin(ang)
			var cos_a := cos(ang)
			var spout := 0.0
			if y > h_total * 0.74:
				var up_f := smoothstep(0.74, 1.0, y / h_total)
				var front := smoothstep(0.55, 1.0, cos_a)
				spout = up_f * front * 0.026 * s
			var rr := prof + spout
			row_p.append(p + Vector3(sin_a * rr, y, cos_a * rr))
			row_n.append(Vector3(sin_a, (0.45 - u) * 0.55, cos_a).normalized())
		grid_p.append(row_p)
		grid_n.append(row_n)

	for i in rings:
		var v0 := 0.94 - 0.88 * float(i) / float(rings)
		var v1 := 0.94 - 0.88 * float(i + 1) / float(rings)
		var col := col_lip if i >= rings - 2 else col_body
		for j in sides:
			var j2 := (j + 1) % sides
			var ps := [grid_p[i][j], grid_p[i][j2], grid_p[i + 1][j2], grid_p[i + 1][j]]
			var ns := [grid_n[i][j], grid_n[i][j2], grid_n[i + 1][j2], grid_n[i + 1][j]]
			var uvs := [Vector2(0.15, v0), Vector2(0.85, v0), Vector2(0.85, v1), Vector2(0.15, v1)]
			for idx in [0, 2, 1, 0, 3, 2]:
				var ii: int = int(idx)
				_vert(ps[ii], ns[ii], r_tex.position + r_tex.size * uvs[ii], "clay", col)

	# bibir luar + mulut bolong gelap masuk ke dalam
	var rim_y := h_total + 0.012 * s
	var y_lip0 := h_total - 0.004 * s
	var r_lip0 := r_lip * 1.00
	var r_out_rim := r_lip * 1.04
	var r_in_rim := r_lip * 0.74
	var depth := 0.125 * s
	var y_bot := rim_y - depth
	var r_bot := r_lip * 0.30
	var lip_rect := _cell_rect("clay")

	for j in sides:
		var j2 := (j + 1) % sides
		var a0 := TAU * float(j) / float(sides)
		var a1 := TAU * float(j2) / float(sides)
		var rad0 := Vector3(sin(a0), 0.0, cos(a0))
		var rad1 := Vector3(sin(a1), 0.0, cos(a1))
		# sisi luar bibir
		var p00 := p + rad0 * r_lip0 + Vector3(0, y_lip0, 0)
		var p10 := p + rad1 * r_lip0 + Vector3(0, y_lip0, 0)
		var p11 := p + rad1 * r_out_rim + Vector3(0, rim_y, 0)
		var p01 := p + rad0 * r_out_rim + Vector3(0, rim_y, 0)
		var n0 := rad0
		var n1 := rad1
		_emit_smooth_quad(p00, p10, p11, p01, n0, n1, n1, n0,
			Vector2(0.2, 0.8), Vector2(0.8, 0.8), Vector2(0.8, 0.9), Vector2(0.2, 0.9),
			(n0 + n1).normalized(), "clay", col_lip)
		# permukaan atas bibir (ring datar)
		var q00 := p + rad0 * r_out_rim + Vector3(0, rim_y, 0)
		var q10 := p + rad1 * r_out_rim + Vector3(0, rim_y, 0)
		var q11 := p + rad1 * r_in_rim + Vector3(0, rim_y, 0)
		var q01 := p + rad0 * r_in_rim + Vector3(0, rim_y, 0)
		_emit_smooth_quad(q00, q10, q11, q01, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP,
			Vector2(0.2, 0.9), Vector2(0.8, 0.9), Vector2(0.8, 0.98), Vector2(0.2, 0.98),
			Vector3.UP, "clay", col_lip)
		# dinding dalam (turun ke bawah, normal menghadap ke dalam+atas)
		var dsegs := 4
		for k in dsegs:
			var t0 := float(k) / float(dsegs)
			var t1 := float(k + 1) / float(dsegs)
			var ry0 := lerpf(rim_y, y_bot, t0)
			var ry1 := lerpf(rim_y, y_bot, t1)
			var rr0 := lerpf(r_in_rim, r_bot, pow(t0, 0.8))
			var rr1 := lerpf(r_in_rim, r_bot, pow(t1, 0.8))
			var c_t := lerpf(0.0, 1.0, (t0 + t1) * 0.5)
			var col_in := col_in_top.lerp(col_in_bot, c_t)
			var w00 := p + rad0 * rr0 + Vector3(0, ry0, 0)
			var w10 := p + rad1 * rr0 + Vector3(0, ry0, 0)
			var w11 := p + rad1 * rr1 + Vector3(0, ry1, 0)
			var w01 := p + rad0 * rr1 + Vector3(0, ry1, 0)
			var ni0 := (-rad0 * 0.85 + Vector3(0, 0.55, 0)).normalized()
			var ni1 := (-rad1 * 0.85 + Vector3(0, 0.55, 0)).normalized()
			_emit_smooth_quad(w00, w10, w11, w01, ni0, ni1, ni1, ni0,
				Vector2(0.2, 0.2), Vector2(0.8, 0.2), Vector2(0.8, 0.5), Vector2(0.2, 0.5),
				(ni0 + ni1).normalized(), "clay", col_in)

	# dasar gelap di dalam mulut
	var center_bot := p + Vector3(0, y_bot, 0)
	for j in sides:
		var j2 := (j + 1) % sides
		var a0 := TAU * float(j) / float(sides)
		var a1 := TAU * float(j2) / float(sides)
		var b0 := p + Vector3(sin(a0) * r_bot, y_bot, cos(a0) * r_bot)
		var b1 := p + Vector3(sin(a1) * r_bot, y_bot, cos(a1) * r_bot)
		_emit_smooth_quad(center_bot, b0, b1, center_bot, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP,
			Vector2(0.5, 0.5), Vector2(0.2, 0.5), Vector2(0.8, 0.5), Vector2(0.5, 0.5),
			Vector3.UP, "clay", col_in_bot)

	# gagang mulus
	_jug_handle(p, s, h_total, r_belly, r_neck, col_body)


func _barrel(p: Vector3, r: float, h: float) -> void:
	var rings := _seg(8, 5)
	var sides := _seg(16, 10)
	var grid_p: Array = []
	var grid_n: Array = []
	var r_top := r * 0.84
	for i in range(rings + 1):
		var u := float(i) / float(rings)
		var bulge := sin(PI * u)
		var rr := lerpf(r_top, r, bulge * 1.05) * (1.0 - 0.04 * u)
		var row_p: Array = []
		var row_n: Array = []
		for j in sides:
			var ang := TAU * float(j) / float(sides)
			var sin_a := sin(ang)
			var cos_a := cos(ang)
			row_p.append(p + Vector3(sin_a * rr, u * h, cos_a * rr))
			row_n.append(Vector3(sin_a, (0.5 - u) * 0.45, cos_a).normalized())
		grid_p.append(row_p)
		grid_n.append(row_n)

	var r_wood := _cell_rect("wood_plank")
	var col_stave := Color(0.92, 0.86, 0.78)
	for i in rings:
		var v0 := 0.92 - 0.84 * float(i) / float(rings)
		var v1 := 0.92 - 0.84 * float(i + 1) / float(rings)
		for j in sides:
			var j2 := (j + 1) % sides
			var col := col_stave if j % 2 == 0 else Color(0.80, 0.72, 0.62)
			var ps := [grid_p[i][j], grid_p[i][j2], grid_p[i + 1][j2], grid_p[i + 1][j]]
			var ns := [grid_n[i][j], grid_n[i][j2], grid_n[i + 1][j2], grid_n[i + 1][j]]
			var uvs := [Vector2(0.15, v0), Vector2(0.85, v0), Vector2(0.85, v1), Vector2(0.15, v1)]
			for idx in [0, 2, 1, 0, 3, 2]:
				var ii: int = int(idx)
				_vert(ps[ii], ns[ii], r_wood.position + r_wood.size * uvs[ii], "wood_plank", col)

	# tutup atas & bawah
	add_frustum(p + Vector3(0, h - 0.015, 0), r_top * 0.92, r_top * 0.88, 0.015, sides, "wood_dark", Color(0.72, 0.62, 0.50), Basis.IDENTITY, true, false)
	add_frustum(p, r_top * 0.88, r_top * 0.92, 0.015, sides, "wood_dark", Color(0.55, 0.46, 0.36), Basis.IDENTITY, false, true)

	# 2 gelang besi biru-abu
	for fu in [0.20, 0.78]:
		var u: float = fu
		var rr := lerpf(r_top, r, sin(PI * u) * 1.05) * (1.0 - 0.04 * u) + 0.008
		var y0 := u * h - 0.022
		add_frustum(p + Vector3(0, y0, 0), rr, rr * 0.99, 0.044, sides, "iron", Color(0.62, 0.72, 0.84), Basis.IDENTITY, false, false)

func _sack_quad(p00: Vector3, p10: Vector3, p11: Vector3, p01: Vector3, n00: Vector3, n10: Vector3, n11: Vector3, n01: Vector3, uv00: Vector2, uv10: Vector2, uv11: Vector2, uv01: Vector2, desired: Vector3, cell: String, col: Color) -> void:
	var fn := (p10 - p00).cross(p01 - p00).normalized()
	var r := _cell_rect(cell)
	var ps := [p00, p10, p11, p01]
	var ns := [n00, n10, n11, n01]
	var uvs := [uv00, uv10, uv11, uv01]
	var order := [0, 2, 1, 0, 3, 2]
	if fn.dot(desired) < 0.0:
		order = [0, 1, 2, 0, 2, 3]
	for idx in order:
		var ii: int = int(idx)
		_vert(ps[ii], ns[ii], r.position + r.size * (uvs[ii] as Vector2), cell, col)


func _sack(p: Vector3, s: float) -> void:
	var rings := _seg(14, 8)
	var sides := _seg(16, 10)
	var h := 0.35 * s
	var col_body := Color(1.0, 0.94, 0.86)
	var col_dark := Color(0.72, 0.62, 0.50)
	var col_inner := Color(0.36, 0.28, 0.20)

	var grid_p: Array = []
	var grid_n: Array = []
	var grid_u: Array = []

	for i in range(rings + 1):
		var u := float(i) / float(rings)
		var row_p: Array = []
		var row_n: Array = []
		for j in sides:
			var ang := TAU * float(j) / float(sides)
			var sin_a := sin(ang)
			var cos_a := cos(ang)
			var rr := 0.0
			var y := u * h
			if u <= 0.74:
				var t := u / 0.74
				var body_r := 0.098 + 0.048 * sin(PI * pow(t, 0.82))
				var cinch := smoothstep(0.58, 1.0, t)
				rr = lerpf(body_r, 0.048, cinch) * s
				# gembung/lekuk alami per sisi
				var lobe := 1.0 + 0.075 * sin(ang * 3.0 + 0.6) * smoothstep(0.0, 0.32, t)
				# pojok bawah melebar (lipatan kain)
				var ear := maxf(0.0, cos(ang - 2.25)) * 0.040 * (1.0 - smoothstep(0.0, 0.30, t))
				# kerutan kain halus di perut
				var wrinkle := 0.005 * sin(ang * 5.0 + t * 6.0) * smoothstep(0.15, 0.5, t) * (1.0 - smoothstep(0.75, 0.95, t))
				rr = rr * lobe + (ear + wrinkle) * s
			else:
				var t2 := (u - 0.74) / 0.26
				var wave := sin(ang * 5.0 + 0.5)
				var r_base := lerpf(0.050, 0.088, pow(t2, 0.72)) * s
				rr = r_base * (1.0 + 0.16 * wave * t2)
				y = u * h + 0.012 * s * wave * t2
			row_p.append(p + Vector3(sin_a * rr, y, cos_a * rr))
		grid_p.append(row_p)

	# hitung normal halus dari grid
	for i in range(rings + 1):
		var row_n: Array = []
		var i_prev: int = maxi(i - 1, 0)
		var i_next: int = mini(i + 1, rings)
		for j in sides:
			var j_prev: int = (j - 1 + sides) % sides
			var j_next: int = (j + 1) % sides
			var du: Vector3 = (grid_p[i_next][j] as Vector3) - (grid_p[i_prev][j] as Vector3)
			var da: Vector3 = (grid_p[i][j_next] as Vector3) - (grid_p[i][j_prev] as Vector3)
			var n: Vector3 = da.cross(du).normalized()
			var center_p := Vector3(p.x, (grid_p[i][j] as Vector3).y, p.z)
			var radial: Vector3 = (grid_p[i][j] as Vector3) - center_p
			if radial.length() > 0.001 and n.dot(radial) < 0.0:
				n = -n
			elif radial.length() <= 0.001 and n.y < 0.0:
				n = -n
			row_n.append(n)
		grid_n.append(row_n)

	# emit badan + mulut mekar
	for i in range(rings):
		var v0 := 0.92 - 0.84 * float(i) / float(rings)
		var v1 := 0.92 - 0.84 * float(i + 1) / float(rings)
		var u_mid := (float(i) + 0.5) / float(rings)
		var col := col_body
		if u_mid > 0.68 and u_mid < 0.78:
			col = col_body.lerp(col_dark, 0.65) # area ikatan lebih gelap
		elif u_mid < 0.12:
			col = col_body.lerp(col_dark, 0.35)
		for j in sides:
			var j2 := (j + 1) % sides
			var p00: Vector3 = grid_p[i][j]
			var p10: Vector3 = grid_p[i][j2]
			var p11: Vector3 = grid_p[i + 1][j2]
			var p01: Vector3 = grid_p[i + 1][j]
			var n00: Vector3 = grid_n[i][j]
			var n10: Vector3 = grid_n[i][j2]
			var n11: Vector3 = grid_n[i + 1][j2]
			var n01: Vector3 = grid_n[i + 1][j]
			var desired: Vector3 = ((p00 + p11) * 0.5 - Vector3(p.x, (p00 as Vector3).y, p.z)).normalized()
			if u_mid > 0.74:
				desired = (desired + Vector3.UP * 0.35).normalized()
			_sack_quad(p00, p10, p11, p01, n00, n10, n11, n01,
				Vector2(0.15, v0), Vector2(0.85, v0), Vector2(0.85, v1), Vector2(0.15, v1),
				desired, "burlap", col)

	# tutup dasar bawah (tertutup rapat)
	var cb := p - Vector3(0, 0.001, 0)
	for j in sides:
		var j2 := (j + 1) % sides
		var p0: Vector3 = grid_p[0][j]
		var p1: Vector3 = grid_p[0][j2]
		var n0: Vector3 = grid_n[0][j]
		var n1: Vector3 = grid_n[0][j2]
		var fn := (p1 - cb).cross(p0 - cb)
		var order := [0, 2, 1] if fn.dot(Vector3.DOWN) >= 0.0 else [0, 1, 2]
		var pts := [cb, p1, p0]
		var nrm := [Vector3.DOWN, n1, n0]
		var r := _cell_rect("burlap")
		for idx in order:
			var ii: int = int(idx)
			_vert(pts[ii], nrm[ii], r.position + r.size * Vector2(0.5, 0.5), "burlap", col_dark)

	# bibir mulut + rongga dalam tertutup (biar nggak tembus dari atas)
	var top_ring: Array = grid_p[rings]
	var inner_top: Array = []
	var inner_mid: Array = []
	var inner_bot: Array = []
	for j in sides:
		var tp: Vector3 = top_ring[j]
		var loc: Vector3 = tp - p
		inner_top.append(p + Vector3(loc.x * 0.76, loc.y - 0.005 * s, loc.z * 0.76))
		var ang := TAU * float(j) / float(sides)
		inner_mid.append(p + Vector3(sin(ang) * 0.052 * s, h * 0.82, cos(ang) * 0.052 * s))
		inner_bot.append(p + Vector3(sin(ang) * 0.028 * s, h * 0.72, cos(ang) * 0.028 * s))

	for j in sides:
		var j2 := (j + 1) % sides
		# bibir atas (tebal)
		_sack_quad(top_ring[j], top_ring[j2], inner_top[j2], inner_top[j],
			Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP,
			Vector2(0.1, 0.1), Vector2(0.9, 0.1), Vector2(0.9, 0.9), Vector2(0.1, 0.9),
			Vector3.UP, "burlap", col_body)
		# dinding dalam turun ke bawah
		var it_a: Vector3 = inner_top[j]
		var it_b: Vector3 = inner_bot[j]
		var inward: Vector3 = (Vector3(p.x, h * 0.8, p.z) - ((it_a + it_b) * 0.5)).normalized()
		_sack_quad(inner_top[j], inner_top[j2], inner_mid[j2], inner_mid[j],
			-inward, -inward, -inward, -inward,
			Vector2(0.15, 0.2), Vector2(0.85, 0.2), Vector2(0.85, 0.5), Vector2(0.15, 0.5),
			inward, "burlap", col_dark)
		_sack_quad(inner_mid[j], inner_mid[j2], inner_bot[j2], inner_bot[j],
			-inward, -inward, -inward, -inward,
			Vector2(0.15, 0.5), Vector2(0.85, 0.5), Vector2(0.85, 0.8), Vector2(0.15, 0.8),
			inward, "burlap", col_inner)

	# dasar gelap di dalam mulut
	var inner_c := p + Vector3(0, h * 0.72, 0)
	for j in sides:
		var j2 := (j + 1) % sides
		var b0: Vector3 = inner_bot[j]
		var b1: Vector3 = inner_bot[j2]
		var fn := (b1 - inner_c).cross(b0 - inner_c)
		var order := [0, 2, 1] if fn.dot(Vector3.UP) >= 0.0 else [0, 1, 2]
		var pts := [inner_c, b1, b0]
		var r := _cell_rect("burlap")
		for idx in order:
			var ii: int = int(idx)
			_vert(pts[ii], Vector3.UP, r.position + r.size * Vector2(0.5, 0.5), "burlap", col_inner)

	# tali ikatan di leher karung + ujung tali menjuntai
	var tie_y := h * 0.74
	_ring(p + Vector3(0, tie_y, 0), Vector3.UP, 0.056 * s, 0.024 * s)
	var knot_p := p + Vector3(0.052 * s, tie_y, 0.020 * s)
	add_beam(knot_p, knot_p + Vector3(0.024 * s, -0.045 * s, 0.018 * s), 0.012 * s, 0.012 * s, Vector3.BACK, "rope")
	add_beam(knot_p, knot_p + Vector3(0.018 * s, -0.032 * s, -0.022 * s), 0.012 * s, 0.012 * s, Vector3.BACK, "rope")

func _crate(p: Vector3, size: Vector3, yaw: float) -> void:
	var bas := Basis(Vector3.UP, yaw)
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var frame := 0.045
	var col_wood := Color(1.0, 0.94, 0.86)
	var col_dark := Color(0.74, 0.62, 0.50)

	# badan inti (sedikit masuk biar panel tenggelam di dalam rangka)
	add_box(p + bas * Vector3(0, hy, 0), Vector3(size.x - frame * 1.2, size.y - frame * 1.2, size.z - frame * 1.2), "wood_plank", col_dark, bas, ["ny"])

	# rangka tepi 4 tiang vertikal
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var sx_f: float = float(sx)
			var sz_f: float = float(sz)
			var post_pos := p + bas * Vector3(sx_f * (hx - frame * 0.5), hy, sz_f * (hz - frame * 0.5))
			add_box(post_pos, Vector3(frame, size.y, frame), "rough_beam", col_wood, bas, ["ny"])

	# rangka horizontal atas & bawah (depan, belakang, kiri, kanan)
	for sy in [0.0, 1.0]:
		var sy_f: float = float(sy)
		var y_pos := p.y + lerpf(frame * 0.5, size.y - frame * 0.5, sy_f)
		# depan (+Z) & belakang (-Z)
		for sz in [-1.0, 1.0]:
			var sz_f: float = float(sz)
			var c := Vector3(p.x, y_pos, p.z) + bas * Vector3(0, 0, sz_f * (hz - frame * 0.5))
			add_box(c, Vector3(size.x, frame, frame), "rough_beam", col_wood, bas)
		# kiri (-X) & kanan (+X)
		for sx in [-1.0, 1.0]:
			var sx_f: float = float(sx)
			var c := Vector3(p.x, y_pos, p.z) + bas * Vector3(sx_f * (hx - frame * 0.5), 0, 0)
			add_box(c, Vector3(frame, frame, size.z - frame * 2.0), "rough_beam", col_wood, bas)

	# panel papan depan (+Z) horizontal strips
	var front_z := hz - frame * 0.35
	var strips := 4
	var inner_h := size.y - frame * 2.0
	for i in strips:
		var t := (float(i) + 0.5) / float(strips)
		var y_rel := frame + t * inner_h
		var c := p + bas * Vector3(0, y_rel, front_z)
		var k := 0.94 + 0.08 * sin(float(i) * 2.3)
		add_box(c, Vector3(size.x - frame * 2.0, inner_h / float(strips) - 0.006, 0.022), "wood_plank", Color(k, k, k), bas, ["nz"])

	# palang diagonal di panel depan (bawah) & samping
	var diag_a := p + bas * Vector3(-hx + frame, frame + inner_h * 0.25, front_z + 0.012)
	var diag_b := p + bas * Vector3(hx - frame, frame + inner_h * 0.75, front_z + 0.012)
	add_beam(diag_a, diag_b, 0.042, 0.022, bas * Vector3.BACK, "rough_beam", col_wood)

	# palang diagonal kedua (membentuk X tipis di depan)
	var diag_c := p + bas * Vector3(-hx + frame, frame + inner_h * 0.75, front_z + 0.014)
	var diag_d := p + bas * Vector3(hx - frame, frame + inner_h * 0.25, front_z + 0.014)
	add_beam(diag_c, diag_d, 0.032, 0.018, bas * Vector3.BACK, "rough_beam", col_dark)

	# palang vertikal tengah tipis di panel depan
	var mid_v_a := p + bas * Vector3(0, frame, front_z + 0.011)
	var mid_v_b := p + bas * Vector3(0, size.y - frame, front_z + 0.011)
	add_beam(mid_v_a, mid_v_b, 0.030, 0.018, bas * Vector3.BACK, "rough_beam", col_wood)

	# panel samping kiri & kanan (papan vertikal)
	for sx in [-1.0, 1.0]:
		var sx_f: float = float(sx)
		var side_x := hx - frame * 0.35
		for i in 2:
			var t := (float(i) + 0.5) / 2.0
			var z_rel := lerpf(-hz + frame, hz - frame, t)
			var c := p + bas * Vector3(sx_f * side_x, hy, z_rel)
			add_box(c, Vector3(0.022, size.y - frame * 2.0, (size.z - frame * 2.0) * 0.46), "wood_plank", col_dark, bas, ["nx" if sx < 0.0 else "px"])

	# tutup atas (papan, sedikit tenggelam dalam rangka)
	var top_y := size.y - frame * 0.55
	for i in 3:
		var t := (float(i) + 0.5) / 3.0
		var z_rel := lerpf(-hz + frame, hz - frame, t)
		var c := p + bas * Vector3(0, top_y, z_rel)
		add_box(c, Vector3(size.x - frame * 2.0, 0.022, (size.z - frame * 2.0) / 3.0 - 0.005), "wood_plank", Color(0.90, 0.85, 0.78), bas)
# ---------- props placement ----------
func _shelf(c: Vector3, size: Vector3) -> void:
	var wall_z := -1.25
	# papan rak
	add_box(c, size, "wood_plank")
	# lis depan tipis
	add_box(Vector3(c.x, c.y, c.z + size.z * 0.5 + 0.010), Vector3(size.x, size.y * 0.72, 0.022), "rough_beam")
	var shelf_bot := c.y - size.y * 0.5
	# bracket kiri & kanan (menempel dinding belakang -> bawah papan rak)
	for sx in [-1.0, 1.0]:
		var bx: float = c.x + float(sx) * (size.x * 0.5 - 0.07)
		# cleat vertikal di dinding
		add_box(Vector3(bx, shelf_bot - 0.075, wall_z + 0.025), Vector3(0.045, 0.15, 0.045), "rough_beam")
		# rel horizontal bawah papan (dari dinding ke depan)
		var z_back := wall_z + 0.03
		var z_front := c.z + size.z * 0.5 - 0.05
		add_beam(Vector3(bx, shelf_bot - 0.022, z_back), Vector3(bx, shelf_bot - 0.022, z_front), 0.042, 0.042, Vector3.UP, "rough_beam")
		# diagonal brace di bidang Y-Z (nggak nyembul ke samping)
		var a := Vector3(bx, shelf_bot - 0.13, wall_z + 0.035)
		var b := Vector3(bx, shelf_bot - 0.03, z_front - 0.03)
		add_beam(a, b, 0.034, 0.022, Vector3.RIGHT, "rough_beam")


func _props_interior() -> void:
	var wall_z := -1.25

	# ===== RAK BAWAH: SATU PAPAN PANJANG MENYAMBUNG (kiri ke kanan) =====
	var low_y := 0.78
	var low_cx := -0.10
	var low_len := 3.16
	var low_depth := 0.38
	add_box(Vector3(low_cx, low_y, wall_z + 0.20), Vector3(low_len, 0.055, low_depth), "wood_plank")
	# lis depan
	add_box(Vector3(low_cx, low_y, wall_z + 0.20 + low_depth * 0.5 + 0.010), Vector3(low_len, 0.040, 0.022), "rough_beam")
	# 4 penyangga di sepanjang rak bawah (ujung kiri, tengah-kiri, tengah-kanan, ujung kanan)
	var shelf_bot := low_y - 0.0275
	for bx in [-1.62, -0.55, 0.50, 1.40]:
		var bxf: float = float(bx)
		add_box(Vector3(bxf, shelf_bot - 0.075, wall_z + 0.025), Vector3(0.045, 0.15, 0.045), "rough_beam")
		var z_back := wall_z + 0.03
		var z_front := wall_z + 0.20 + low_depth * 0.5 - 0.05
		add_beam(Vector3(bxf, shelf_bot - 0.022, z_back), Vector3(bxf, shelf_bot - 0.022, z_front), 0.042, 0.042, Vector3.UP, "rough_beam")
		var a := Vector3(bxf, shelf_bot - 0.13, wall_z + 0.035)
		var b := Vector3(bxf, shelf_bot - 0.03, z_front - 0.03)
		add_beam(a, b, 0.034, 0.022, Vector3.RIGHT, "rough_beam")

	# ===== RAK KIRI TENGAH & ATAS (lebih pendek, bertingkat) =====
	_shelf(Vector3(-1.06, 1.18, wall_z + 0.17), Vector3(1.25, 0.055, 0.32))
	_shelf(Vector3(-1.12, 1.58, wall_z + 0.14), Vector3(1.12, 0.055, 0.28))

	# ===== RAK KANAN TENGAH & ATAS =====
	_shelf(Vector3(0.82, 1.28, wall_z + 0.18), Vector3(1.20, 0.055, 0.34))
	_shelf(Vector3(0.82, 1.68, wall_z + 0.15), Vector3(1.20, 0.055, 0.28))

	# ===== ISI RAK BAWAH PANJANG (dari kiri ke kanan) =====
	_bread_basket(Vector3(-1.50, 0.8075, -1.05), 0.28, 2)
	_jug(Vector3(-1.10, 0.8075, -1.05), 0.72)
	_jug(Vector3(-0.80, 0.8075, -1.05), 0.62)
	_bread_basket(Vector3(-0.36, 0.8075, -1.05), -0.22, 3)
	_bowl(Vector3(0.22, 0.8075, -1.05), 0.125)
	_jug(Vector3(0.64, 0.8075, -1.05), 0.76)
	_jug(Vector3(0.98, 0.8075, -1.05), 0.70)

	# ===== ISI RAK KIRI TENGAH =====
	_bread_basket(Vector3(-1.48, 1.2075, -1.08), 0.18, 2)
	_bowl(Vector3(-1.06, 1.2075, -1.08), 0.085)
	_bowl(Vector3(-0.76, 1.2075, -1.08), 0.080)
	_jug(Vector3(-0.50, 1.2075, -1.08), 0.56)

	# ===== ISI RAK KIRI ATAS =====
	_bread_basket(Vector3(-1.46, 1.6075, -1.11), -0.22, 2)
	_bread_basket(Vector3(-1.04, 1.6075, -1.11), 0.24, 3)
	_jug(Vector3(-0.66, 1.6075, -1.11), 0.72)

	# ===== ISI RAK KANAN TENGAH =====
	_plates(Vector3(0.46, 1.3075, -1.07), 0.115, 4)
	_bowl(Vector3(0.84, 1.3075, -1.07), 0.082)
	_jug(Vector3(1.18, 1.3075, -1.07), 0.64)

	# ===== ISI RAK KANAN ATAS =====
	_plates(Vector3(0.46, 1.7075, -1.10), 0.110, 4)
	_bowl(Vector3(0.84, 1.7075, -1.10), 0.082)
	_jug(Vector3(1.18, 1.7075, -1.10), 0.64)

	# ===== Bangku/rak kecil di bawah rak panjang (tengah) =====
	var deck := DECK_TOP
	var bench_top := deck + 0.34
	add_box(Vector3(0.08, bench_top, -1.00), Vector3(0.72, 0.05, 0.24), "wood_plank")
	for lx in [-0.22, 0.38]:
		var lxf: float = float(lx)
		add_box(Vector3(lxf, deck + 0.17, -1.00), Vector3(0.055, 0.34, 0.20), "rough_beam")

	# ===== Peti/box kecil kanan bawah (pakai _crate yang ada rangkanya) =====
	_crate(Vector3(0.96, deck, -0.76), Vector3(0.40, 0.36, 0.34), deg_to_rad(-4.0))
	# ===== Props lantai dalam =====
	_barrel(Vector3(-0.92, deck, -0.66), 0.16, 0.50)
	_sack(Vector3(-1.44, deck, -0.56), 0.92)
	
	
func _props_counter() -> void:
	var y := COUNTER_TOP_Y
	_jug(Vector3(-1.58, y, 1.26), 0.95)
	_jug(Vector3(-1.34, y, 1.24), 0.55)
	_jug(Vector3(1.62, y, 1.28), 0.62)
	_jug(Vector3(1.84, y, 1.26), 0.55)
	_bowl(Vector3(-0.25, y, 1.28), 0.09)
	_bowl(Vector3(0.10, y, 1.26), 0.08)
	_bowl(Vector3(0.45, y, 1.28), 0.075)

func _props_exterior() -> void:
	# right side barrels
	_barrel(Vector3(2.44, 0.0, 0.72), 0.24, 0.64)
	_barrel(Vector3(2.48, 0.0, 1.18), 0.24, 0.64)
		# Barel di kolong counter kanan & kiri
	_barrel(Vector3(1.50, DECK_TOP, 1.10), 0.165, 0.50)
	_barrel(Vector3(-1.58, DECK_TOP, 1.10), 0.165, 0.50)
	# sacks
	_sack(Vector3(2.38, 0.0, 1.56), 1.0)
	_sack(Vector3(2.62, 0.0, 1.64), 0.95)
	# crate
	_crate(Vector3(2.82, 0.0, 1.34), Vector3(0.42, 0.36, 0.38), deg_to_rad(8.0))


func _wire_arc(center: Vector3, r: float, y0: float, y1: float, a0: float, a1: float, thickness: float, col: Color) -> void:
	var segs := 7
	var prev := Vector3.ZERO
	for i in range(segs + 1):
		var t := float(i) / float(segs)
		var ang := lerpf(a0, a1, t)
		var y := lerpf(y0, y1, t)
		var rr := r * (1.0 + 0.14 * sin(PI * t))  # gembung mengikuti kaca
		var p := center + Vector3(sin(ang) * rr, y, cos(ang) * rr)
		if i > 0:
			add_beam(prev, p, thickness, thickness, (prev - center).normalized(), "iron", col)
		prev = p


func _lanterns() -> void:
	for sxi in [-1.0, 1.0]:
		var sx: float = float(sxi)
		var lcx := sx * (PX + 0.20)
		var lcz := PZ + 0.08
		var base_y := 1.43
		var c := Vector3(lcx, base_y, lcz)

		# bracket dudukan di tiang
		var post_x := sx * (PX + POST * 0.5)
		var post_z := PZ + 0.04
		add_box(Vector3(post_x, 1.84, post_z), Vector3(0.022, 0.11, 0.06), "iron", Color(0.85, 0.88, 0.92))
		add_beam(Vector3(post_x, 1.86, post_z), Vector3(lcx, 1.86, lcz), 0.026, 0.022, Vector3.BACK, "iron", Color(0.85, 0.88, 0.92))
		add_beam(Vector3(lcx, 1.86, lcz), Vector3(lcx, 1.83, lcz), 0.022, 0.022, Vector3.BACK, "iron", Color(0.85, 0.88, 0.92))
		_ring(Vector3(lcx, 1.815, lcz), Vector3.RIGHT, 0.016, 0.018)

		# bail/pengait melengkung atas
		var apex := Vector3(lcx, 1.80, lcz)
		for side in [-1.0, 1.0]:
			var sf: float = float(side)
			var p0 := c + Vector3(0, 0.385, sf * 0.032)
			var p1 := c + Vector3(0, 0.365, sf * 0.062)
			var p2 := c + Vector3(0, 0.325, sf * 0.038)
			var p3 := apex + Vector3(0, -0.005, sf * 0.008)
			add_beam(p0, p1, 0.012, 0.012, Vector3.RIGHT, "iron", Color(0.75, 0.78, 0.82))
			add_beam(p1, p2, 0.012, 0.012, Vector3.RIGHT, "iron", Color(0.75, 0.78, 0.82))
			add_beam(p2, p3, 0.012, 0.012, Vector3.RIGHT, "iron", Color(0.75, 0.78, 0.82))

		# tutup atas
		add_frustum(c + Vector3(0, 0.405, 0), 0.014, 0.010, 0.022, 8, "iron", Color(0.82, 0.85, 0.88), Basis.IDENTITY, true, false)
		add_frustum(c + Vector3(0, 0.375, 0), 0.028, 0.036, 0.032, 12, "iron", Color(0.82, 0.85, 0.88), Basis.IDENTITY, true, false)
		add_frustum(c + Vector3(0, 0.315, 0), 0.082, 0.040, 0.060, 12, "iron", Color(0.85, 0.88, 0.92), Basis.IDENTITY, true, false)
		add_frustum(c + Vector3(0, 0.285, 0), 0.056, 0.062, 0.032, 12, "iron", Color(0.85, 0.88, 0.92), Basis.IDENTITY, false, false)

		# kaca lampu
		add_frustum(c + Vector3(0, 0.115, 0), 0.048, 0.060, 0.085, 12, "lantern_glass", Color.WHITE, Basis.IDENTITY, false, false)
		add_frustum(c + Vector3(0, 0.200, 0), 0.060, 0.050, 0.090, 12, "lantern_glass", Color.WHITE, Basis.IDENTITY, false, false)

		# ===== Kawat pengaman melengkung =====
		# 4 bar vertikal melengkung mengikuti gembung kaca
		for a_deg in [45.0, 135.0, 225.0, 315.0]:
			var ang := deg_to_rad(float(a_deg))
			var cx := c.x + sin(ang) * 0.056
			var cz := c.z + cos(ang) * 0.056
			_wire_arc(Vector3(cx, c.y, cz), 0.012, 0.110, 0.295, ang - 0.18, ang + 0.18, 0.010, Color(0.74, 0.77, 0.80))

		# cincin bawah & atas kaca
		add_frustum(c + Vector3(0, 0.105, 0), 0.068, 0.066, 0.016, 12, "iron", Color(0.72, 0.75, 0.78), Basis.IDENTITY, false, false)
		add_frustum(c + Vector3(0, 0.285, 0), 0.064, 0.060, 0.014, 12, "iron", Color(0.72, 0.75, 0.78), Basis.IDENTITY, false, false)

		# kawat silang X melengkung di depan (+Z) dan belakang (-Z)
		for sz_i in [-1.0, 1.0]:
			var szf: float = float(sz_i)
			_wire_arc(c, 0.062, 0.125, 0.275, szf * 0.55, szf * -0.55, 0.008, Color(0.68, 0.71, 0.74))
			_wire_arc(c, 0.062, 0.275, 0.125, szf * 0.55, szf * -0.55, 0.008, Color(0.68, 0.71, 0.74))

		# bagian bawah: collar + tangki minyak + kaki ring
		add_frustum(c + Vector3(0, 0.085, 0), 0.062, 0.070, 0.032, 12, "iron", Color(0.82, 0.85, 0.88), Basis.IDENTITY, false, false)
		add_frustum(c + Vector3(0, 0.035, 0), 0.068, 0.058, 0.050, 12, "iron", Color(0.78, 0.81, 0.84), Basis.IDENTITY, false, false)
		add_frustum(c + Vector3(0, 0.000, 0), 0.074, 0.066, 0.035, 12, "iron", Color(0.72, 0.75, 0.78), Basis.IDENTITY, false, true)

# ---------- deck, step, walls etc (sama seperti sebelumnya) ----------
func _deck() -> void:
	var rim_h := DECK_TOP - RIM_Y0
	var rim_y := (DECK_TOP + RIM_Y0) * 0.5
	var cx := (DECK_X0 + DECK_X1) * 0.5
	var cz := (DECK_Z0 + DECK_Z1) * 0.5
	var lx := DECK_X1 - DECK_X0
	var lz := DECK_Z1 - DECK_Z0
	add_box(Vector3(cx, rim_y, DECK_Z1 - RIM_T * 0.5), Vector3(lx, rim_h, RIM_T), "rough_beam")
	add_box(Vector3(cx, rim_y, DECK_Z0 + RIM_T * 0.5), Vector3(lx, rim_h, RIM_T), "rough_beam")
	add_box(Vector3(DECK_X0 + RIM_T * 0.5, rim_y, cz), Vector3(RIM_T, rim_h, lz - 2.0 * RIM_T), "rough_beam")
	add_box(Vector3(DECK_X1 - RIM_T * 0.5, rim_y, cz), Vector3(RIM_T, rim_h, lz - 2.0 * RIM_T), "rough_beam")
	var x0 := DECK_X0 + RIM_T
	var x1 := DECK_X1 - RIM_T
	var z0 := DECK_Z0 + RIM_T
	var z1 := DECK_Z1 - RIM_T
	add_box(Vector3((x0 + x1) * 0.5, DECK_TOP - 0.11, (z0 + z1) * 0.5), Vector3(x1 - x0 - 0.02, 0.06, z1 - z0 - 0.02), "wood_dark", Color(0.65, 0.65, 0.65), Basis.IDENTITY, ["py", "px", "nx", "pz", "nz"])
	var n := 12
	var ws: Array[float] = []
	var sum := 0.0
	for i in n:
		var w := _rng.randf_range(0.82, 1.18)
		ws.append(w)
		sum += w
	var xa := x0
	var gap := 0.008
	var p_th := 0.042
	for i in n:
		var xb := xa + (x1 - x0) * ws[i] / sum
		var sx0: float = xa + (gap * 0.5 if i > 0 else 0.0)
		var sx1: float = xb - (gap * 0.5 if i < n - 1 else 0.0)
		var seam := lerpf(z0, z1, _rng.randf_range(0.32, 0.68))
		var segs := [[z0, seam], [seam, z1]]
		for si in 2:
			var za: float = float(segs[si][0]) + 0.004
			var zb: float = float(segs[si][1]) - 0.004
			var k := _vary(0.08)
			var col := Color(k, k, k)
			var dark := Color(k * 0.42, k * 0.42, k * 0.42)
			var cell := _pick("wood_plank")
			var yt := DECK_TOP + _rng.randf_range(-0.002, 0.002)
			var yb := yt - p_th
			var ref := Vector3((sx0 + sx1) * 0.5, yb, (za + zb) * 0.5)
			_quad_uv(Vector3(sx0, yt, zb), Vector3(sx1, yt, zb), Vector3(sx1, yt, za), Vector3(sx0, yt, za), ref, cell, col, Vector2(0.12, 0.06), Vector2(0.88, 0.06), Vector2(0.88, 0.94), Vector2(0.12, 0.94))
			_quad_uv(Vector3(sx0, yb, zb), Vector3(sx0, yt, zb), Vector3(sx0, yt, za), Vector3(sx0, yb, za), ref, cell, dark, Vector2(0.48, 0.94), Vector2(0.48, 0.86), Vector2(0.52, 0.86), Vector2(0.52, 0.94))
			_quad_uv(Vector3(sx1, yb, zb), Vector3(sx1, yt, zb), Vector3(sx1, yt, za), Vector3(sx1, yb, za), ref, cell, dark, Vector2(0.48, 0.94), Vector2(0.48, 0.86), Vector2(0.52, 0.86), Vector2(0.52, 0.94))
			_quad_uv(Vector3(sx0, yb, za), Vector3(sx1, yb, za), Vector3(sx1, yt, za), Vector3(sx0, yt, za), ref, cell, dark, Vector2(0.12, 0.92), Vector2(0.88, 0.92), Vector2(0.88, 0.96), Vector2(0.12, 0.96))
			_quad_uv(Vector3(sx0, yb, zb), Vector3(sx1, yb, zb), Vector3(sx1, yt, zb), Vector3(sx0, yt, zb), ref, cell, dark, Vector2(0.12, 0.92), Vector2(0.88, 0.92), Vector2(0.88, 0.96), Vector2(0.12, 0.96))
		xa = xb
	for p in [Vector2(-PX, -PZ), Vector2(PX, -PZ), Vector2(-PX, PZ), Vector2(PX, PZ), Vector2(0, -PZ), Vector2(0, PZ)]:
		add_box(Vector3(p.x, 0.1, p.y), Vector3(0.2, 0.2, 0.22), "rough_beam", Color(0.85, 0.85, 0.85), Basis.IDENTITY, ["py"])
	_step(DECK_X0, 0.4)


func _step(xd: float, zc: float) -> void:
	var len_z := 0.72
	var w := 0.42
	var cheek_t := 0.11
	var tread_top := 0.13
	var tread_th := 0.065
	var tread_w := 0.19
	var z_off := len_z * 0.5 + cheek_t * 0.5
	for s in [-1.0, 1.0]:
		_step_cheek(xd, w, 0.22, 0.135, zc + s * z_off, cheek_t)
	var tread_x := xd - w + tread_w * 0.5 + 0.055
	add_box(Vector3(tread_x, tread_top - tread_th * 0.5, zc), Vector3(tread_w, tread_th, len_z), "wood_plank", Color(0.95, 0.95, 0.95), Basis.IDENTITY, [], true)
	add_box(Vector3(tread_x + 0.035, (tread_top - tread_th) * 0.5, zc), Vector3(0.075, tread_top - tread_th, len_z - 0.03), "rough_beam", Color(0.85, 0.85, 0.85))
	add_box(Vector3(xd - w * 0.5, 0.035, zc), Vector3(w - 0.09, 0.07, len_z - 0.05), "rough_beam", Color(0.8, 0.8, 0.8))


func _step_cheek(xd: float, w: float, h_back: float, h_front: float, zc: float, t: float) -> void:
	var z0 := zc - t * 0.5
	var z1 := zc + t * 0.5
	var prof: Array[Vector2] = [
		Vector2(xd, 0.0), Vector2(xd, h_back),
		Vector2(xd - w + 0.075, h_front), Vector2(xd - w, 0.055),
		Vector2(xd - w + 0.045, 0.0),
	]
	var ref := Vector3(xd - w * 0.5, h_back * 0.4, zc)
	var pts0: Array = []
	var pts1: Array = []
	for p in prof:
		pts0.append(Vector3(p.x, p.y, z0))
		pts1.append(Vector3(p.x, p.y, z1))
	_face(pts0, ref, "rough_beam")
	_face(pts1, ref, "rough_beam")
	for i in prof.size():
		var j := (i + 1) % prof.size()
		_face([pts0[i], pts0[j], pts1[j], pts1[i]], ref, "rough_beam")


func _posts() -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_prism_post(sx * PX, sz * PZ, DECK_TOP, POST_TOP, POST * 0.5, 0.035)


func _end_wall(sx: float, closed: bool) -> void:
	var xw := sx * PX
	var zin := PZ - POST * 0.5
	var n := Vector3(sx, 0, 0)
	if closed:
		_prism_post(xw, 0.0, DECK_TOP, POST_TOP, 0.11, 0.03)
		_plank_wall(Vector3(xw + sx * 0.035, 0, -zin), Vector3(xw + sx * 0.035, 0, zin), DECK_TOP, TIE_TOP, 10, 0.05, false, false)
		var xr := xw + sx * 0.12
		add_beam(Vector3(xr, 0.98, -zin - 0.03), Vector3(xr, 0.98, zin + 0.03), 0.11, 0.07, n, "rough_beam")
		for panel in [[-zin - 0.03, -0.1], [0.1, zin + 0.03]]:
			var za: float = float(panel[0])
			var zb: float = float(panel[1])
			add_beam(Vector3(xr, 0.36, za), Vector3(xr, 0.92, zb), 0.13, 0.07, n, "rough_beam")
			add_beam(Vector3(xr, 0.36, zb), Vector3(xr, 0.92, za), 0.13, 0.07, n, "rough_beam")
		for sz in [-1.0, 1.0]:
			var szf: float = float(sz)
			add_beam(Vector3(xr, 1.58, szf * (zin + 0.03)), Vector3(xr, POST_TOP + 0.03, szf * 0.62), 0.15, 0.07, n, "rough_beam")
	else:
		var zm := -0.39
		_prism_post(xw, zm, DECK_TOP, POST_TOP, 0.11, 0.03)
		add_beam(Vector3(xw, 1.06, -zin - 0.03), Vector3(xw, 1.06, zm + 0.05), 0.11, 0.1, n, "rough_beam")
		add_beam(Vector3(xw, 0.36, -zin - 0.03), Vector3(xw, 1.0, zm + 0.05), 0.12, 0.09, n, "rough_beam")
		add_beam(Vector3(xw, 0.36, zm + 0.05), Vector3(xw, 1.0, -zin - 0.03), 0.12, 0.09, n, "rough_beam")
		add_beam(Vector3(xw, 1.6, -(zin + 0.03)), Vector3(xw, POST_TOP + 0.03, -0.68), 0.16, 0.1, n, "rough_beam")
		add_beam(Vector3(xw, 1.6, zin + 0.03), Vector3(xw, POST_TOP + 0.03, 0.58), 0.16, 0.1, n, "rough_beam")


func _back_wall() -> void:
	var zw := -PZ - 0.02
	var zin := PX - POST * 0.5
	_plank_wall(Vector3(-zin, 0, zw), Vector3(zin, 0, zw), DECK_TOP, 2.3, 13, 0.05, true, false)
	var zr := zw - 0.085
	var n := Vector3(0, 0, -1)
	for y in [0.98, 1.33]:
		var yf: float = float(y)
		add_beam(Vector3(-zin - 0.03, yf, zr), Vector3(zin + 0.03, yf, zr), 0.11, 0.05, n, "rough_beam")
	for sx in [-1.0, 1.0]:
		var sx_f: float = float(sx)
		add_beam(Vector3(sx_f * (zin + 0.03), 1.58, zr), Vector3(sx_f * 1.2, POST_TOP + 0.04, zr), 0.15, 0.05, n, "rough_beam")


func _front_braces() -> void:
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var xin: float = sxf * (PX - POST * 0.5 + 0.03)
		add_beam(Vector3(xin, 1.55, PZ), Vector3(sxf * (PX - POST * 0.5 - 0.62), POST_TOP + 0.13, PZ), 0.15, 0.1, Vector3.BACK, "rough_beam")


func _counter() -> void:
	var cx0 := -2.06
	var cx1 := 2.06
	var cz0 := 1.08
	var cz1 := 1.60
	var cy0 := COUNTER_TOP_Y - 0.09
	var cy1 := COUNTER_TOP_Y
	var z_fracs: Array[float] = [0.34, 0.33, 0.33]
	var zg := 0.008
	var zc := cz0
	for i in 3:
		var znext := zc + (cz1 - cz0) * z_fracs[i]
		var pz0: float = zc + (zg * 0.5 if i > 0 else 0.0)
		var pz1: float = znext - (zg * 0.5 if i < 2 else 0.0)
		var k := _vary(0.07)
		var col := Color(k, k, k)
		var dark := Color(k * 0.42, k * 0.42, k * 0.42)
		var cell := _pick("wood_plank")
		var ref := Vector3(0, (cy0 + cy1) * 0.5, (pz0 + pz1) * 0.5)
		_quad_uv(Vector3(cx0, cy1, pz1), Vector3(cx1, cy1, pz1), Vector3(cx1, cy1, pz0), Vector3(cx0, cy1, pz0), ref, cell, col, Vector2(0.10, 0.94), Vector2(0.10, 0.06), Vector2(0.90, 0.06), Vector2(0.90, 0.94))
		_quad_uv(Vector3(cx0, cy0, pz1), Vector3(cx1, cy0, pz1), Vector3(cx1, cy1, pz1), Vector3(cx0, cy1, pz1), ref, cell, col, Vector2(0.10, 0.94), Vector2(0.10, 0.06), Vector2(0.26, 0.06), Vector2(0.26, 0.94))
		_quad_uv(Vector3(cx0, cy0, pz0), Vector3(cx1, cy0, pz0), Vector3(cx1, cy1, pz0), Vector3(cx0, cy1, pz0), ref, cell, dark, Vector2(0.10, 0.94), Vector2(0.10, 0.06), Vector2(0.26, 0.06), Vector2(0.26, 0.94))
		_quad_uv(Vector3(cx0, cy0, pz0), Vector3(cx0, cy0, pz1), Vector3(cx0, cy1, pz1), Vector3(cx0, cy1, pz0), ref, cell, dark, Vector2(0.48, 0.94), Vector2(0.52, 0.94), Vector2(0.52, 0.06), Vector2(0.48, 0.06))
		_quad_uv(Vector3(cx1, cy0, pz0), Vector3(cx1, cy0, pz1), Vector3(cx1, cy1, pz1), Vector3(cx1, cy1, pz0), ref, cell, dark, Vector2(0.48, 0.94), Vector2(0.52, 0.94), Vector2(0.52, 0.06), Vector2(0.48, 0.06))
		_quad_uv(Vector3(cx0, cy0, pz0), Vector3(cx1, cy0, pz0), Vector3(cx1, cy0, pz1), Vector3(cx0, cy0, pz1), ref, cell, dark, Vector2(0.10, 0.94), Vector2(0.90, 0.94), Vector2(0.90, 0.98), Vector2(0.10, 0.98))
		zc = znext
	_plank_wall(Vector3(-HW, 0, 1.45), Vector3(HW, 0, 1.45), DECK_TOP, COUNTER_TOP_Y - 0.105, 16, 0.028, false, true)


func _bow(z: float) -> float:
	return -BOW * sin(PI * clampf(absf(z) / RAFTER_FOOT_Z, 0.0, 1.0))


func _gables() -> void:
	var hv := RAFTER_D * 0.5 * sqrt(1.0 + SLOPE * SLOPE)
	var zs: Array[float] = [RAFTER_FOOT_Z, 1.0, 0.66, 0.32, 0.0]
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var x: float = sxf * PX
		add_box(Vector3(x, (POST_TOP + TIE_TOP) * 0.5, 0), Vector3(0.2, TIE_TOP - POST_TOP, TIE_Z * 2.0), "rough_beam")
		var kp_top := 3.12
		add_box(Vector3(x, (TIE_TOP + kp_top) * 0.5, 0), Vector3(0.17, kp_top - TIE_TOP, 0.17), "rough_beam", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
		for sz in [-1.0, 1.0]:
			var szf: float = float(sz)
			var path: Array[Vector3] = []
			for z in zs:
				path.append(Vector3(x, _plane_y(z) - hv - WOOD_CLEARANCE + _bow(z), szf * z))
			_sweep(path, Vector3.RIGHT, RAFTER_W, RAFTER_D, true, true, "rough_beam")
			var ze := 0.55
			var yb := _plane_y(ze) - hv - WOOD_CLEARANCE + _bow(ze) - 0.02
			add_beam(Vector3(x, TIE_TOP + 0.05, szf * 0.1), Vector3(x, yb, szf * ze), 0.11, 0.11, Vector3.RIGHT, "rough_beam")


func _roof_frame() -> void:
	var hv := RAFTER_D * 0.5 * sqrt(1.0 + SLOPE * SLOPE)
	var zs: Array[float] = [RAFTER_FOOT_Z, 1.0, 0.66, 0.32, 0.0]
	var rw := RAFTER_W * 0.82
	var rd := RAFTER_D * 0.82
	for xi in [-1.25, -0.62, 0.0, 0.62, 1.25]:
		var x: float = float(xi)
		for szi in [-1.0, 1.0]:
			var sz: float = float(szi)
			var path: Array[Vector3] = []
			for z in zs:
				path.append(Vector3(x, _plane_y(z) - hv - WOOD_CLEARANCE + _bow(z), sz * z))
			_sweep(path, Vector3.RIGHT, rw, rd, true, true, "rough_beam")
	for szi in [-1.0, 1.0]:
		var sz: float = float(szi)
		var zp: float = sz * 0.66
		var yp: float = _plane_y(0.66) - hv - WOOD_CLEARANCE + _bow(0.66) - RAFTER_D * 0.45 - 0.05
		add_beam(Vector3(-PX - 0.08, yp, zp), Vector3(PX + 0.08, yp, zp), 0.11, 0.11, Vector3.UP, "rough_beam")
	var plate_y: float = POST_TOP + 0.08
	for szi in [-1.0, 1.0]:
		var sz: float = float(szi)
		add_beam(Vector3(-PX, plate_y, sz * PZ), Vector3(PX, plate_y, sz * PZ), 0.18, 0.16, Vector3.BACK, "rough_beam")
	for szi in [-1.0, 1.0]:
		var sz: float = float(szi)
		var ze: float = sz * (PZ + 0.05)
		var ye: float = _plane_y(RAFTER_FOOT_Z) - hv - WOOD_CLEARANCE - RAFTER_D * 0.45 - 0.05
		add_beam(Vector3(-PX - 0.08, ye, ze), Vector3(PX + 0.08, ye, ze), 0.10, 0.10, Vector3.UP, "rough_beam")


func _roof() -> void:
	var zs: Array[float] = [0.0, 0.5, 1.0, RAFTER_FOOT_Z, HEM_Z]
	var spans := [[-ROOF_HX, -0.31, "canvas_cream", 5], [-0.31, 0.31, "canvas_red", 2], [0.31, ROOF_HX, "canvas_cream", 5]]
	for sz in [1.0, -1.0]:
		var szf: float = float(sz)
		for sp in spans:
			var x0: float = float(sp[0])
			var x1: float = float(sp[1])
			var n_cols: int = int(sp[3])
			for ci in n_cols:
				var xa := lerpf(x0, x1, float(ci) / n_cols)
				var xb := lerpf(x0, x1, float(ci + 1) / n_cols)
				for ri in zs.size() - 1:
					_cloth_cell(xa, xb, zs[ri], zs[ri + 1], szf, sp)


func _cloth_window(x: float, zz: float) -> float:
	var w := sin(PI * clampf(zz / RAFTER_FOOT_Z, 0.0, 1.0))
	return w * clampf((ROOF_HX - 0.25 - absf(x)) / 0.7, 0.0, 1.0)


func _cloth_fold(x: float, zz: float, sz: float) -> float:
	return sin(x * 2.3 + 0.9 + zz * 0.6 + (0.0 if sz > 0.0 else 2.1))


func _cloth_pos(x: float, zz: float, sz: float) -> Vector3:
	var y := _plane_y(zz)
	y += (-CLOTH_SAG + CLOTH_FOLD * _cloth_fold(x, zz, sz)) * _cloth_window(x, zz)
	y += _bow(zz) * clampf((absf(x) - 1.65) / 0.18, 0.0, 1.0)
	var dx := ROOF_HX - absf(x)
	var dz := HEM_Z - zz
	var r := sqrt(dx * dx + dz * dz)
	var edge_fade := clampf((ROOF_HX - absf(x)) / 0.15, 0.0, 1.0)
	y += 0.022 * exp(-r / 1.0) * (0.5 + 0.5 * sin(6.0 * atan2(dz, dx) + 0.4)) * clampf(r / 0.4, 0.0, 1.0) * edge_fade
	if zz > RAFTER_FOOT_Z:
		var hh := (zz - RAFTER_FOOT_Z) / (HEM_Z - RAFTER_FOOT_Z)
		var u := clampf((x + ROOF_HX) / (2.0 * ROOF_HX), 0.0, 1.0)
		y += hh * (-HEM_DROOP * sin(PI * u))
	return Vector3(x, y, sz * zz)


func _cloth_normal(x: float, zz: float, sz: float) -> Vector3:
	var e := 0.05
	var dx := _cloth_pos(x + e, zz, sz) - _cloth_pos(x - e, zz, sz)
	var dz := _cloth_pos(x, zz + e, sz) - _cloth_pos(x, maxf(zz - e, 0.0), sz)
	var n := dx.cross(dz).normalized()
	return n if n.y >= 0.0 else -n


func _cloth_cell(xa: float, xb: float, za: float, zb: float, sz: float, sp: Array) -> void:
	var cell: String = sp[2]
	var sx0: float = float(sp[0])
	var sx1: float = float(sp[1])
	var r := _cell_rect(cell)
	var xs: Array[float] = [xa, xb, xb, xa]
	var zv: Array[float] = [za, za, zb, zb]
	var ps: Array[Vector3] = []
	var ns: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	var cols: Array[Color] = []
	for i in 4:
		ps.append(_cloth_pos(xs[i], zv[i], sz))
		ns.append(_cloth_normal(xs[i], zv[i], sz))
		uvs.append(Vector2(inverse_lerp(sx0, sx1, xs[i]), zv[i] / HEM_Z))
		var k := (0.92 if sz > 0.0 else 0.84) * (1.0 + 0.1 * _cloth_fold(xs[i], zv[i], sz) * _cloth_window(xs[i], zv[i]))
		k = minf(k, 1.0)
		cols.append(Color(k, k, k))
	for side in [1.0, -1.0]:
		for tri in [[0, 1, 2], [0, 2, 3]]:
			var ia: int = int(tri[0])
			var ib: int = int(tri[1])
			var ic: int = int(tri[2])
			var fn := (ps[ib] - ps[ia]).cross(ps[ic] - ps[ia])
			if fn.dot(ns[ia] * side) < 0.0:
				var t := ib
				ib = ic
				ic = t
			var dim := 1.0 if side > 0.0 else 0.8
			for idx in [ia, ic, ib]:
				var c: Color = cols[idx]
				_vert(ps[idx], ns[idx] * side, r.position + r.size * uvs[idx], cell, Color(c.r * dim, c.g * dim, c.b * dim))


func _ropes() -> void:
	var ridge_y := RIDGE_H + PIVOT_RIDGE_R - 0.07
	var half_len := PX + RAFTER_W * 0.5 + 0.10
	var len_ridge := 2.0 * half_len
	var b := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))
	var tip := 0.045
	add_frustum(Vector3(-half_len + tip, ridge_y, 0), PIVOT_RIDGE_R, PIVOT_RIDGE_R, len_ridge - tip * 2.0, 8, "rough_beam", Color.WHITE, b, false, false)
	add_frustum(Vector3(-half_len, ridge_y, 0), PIVOT_RIDGE_R * 0.72, PIVOT_RIDGE_R, tip, 8, "rough_beam", Color.WHITE, b, true, true)
	add_frustum(Vector3(half_len - tip, ridge_y, 0), PIVOT_RIDGE_R, PIVOT_RIDGE_R * 0.72, tip, 8, "rough_beam", Color.WHITE, b, true, true)
	for x in [-half_len + 0.14, -0.3, 0.44, half_len - 0.14]:
		_ring(Vector3(float(x), ridge_y, 0), Vector3.RIGHT, PIVOT_RIDGE_R + 0.015, 0.055)
	var ty := (POST_TOP + TIE_TOP) * 0.5
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		for sz in [-1.0, 1.0]:
			var szf: float = float(sz)
			var zc: float = szf * (TIE_Z - 0.2)
			_ring(Vector3(sxf * PX, ty, zc), Vector3.BACK, 0.16, 0.07)
			var xo: float = sxf * (PX + 0.1 + 0.012)
			var nrm := Vector3(sxf, 0, 0)
			add_beam(Vector3(xo, ty - 0.09, zc - 0.17), Vector3(xo, ty + 0.09, zc + 0.17), 0.035, 0.02, nrm, "rope")
			add_beam(Vector3(xo, ty - 0.09, zc + 0.17), Vector3(xo, ty + 0.09, zc - 0.17), 0.035, 0.02, nrm, "rope")


func _stool_at(origin: Vector3, yaw: float) -> void:
	var bas := Basis(Vector3.UP, yaw)
	var wood := Color(1.0, 0.94, 0.86)
	var wood_dark := Color(0.86, 0.78, 0.68)
	# dudukan
	add_box(origin + bas * Vector3(0.0, 0.615, 0.0), Vector3(0.42, 0.055, 0.42), "wood_plank", wood, bas, ["ny"], true)
	add_box(origin + bas * Vector3(0.0, 0.57, 0.0), Vector3(0.38, 0.035, 0.38), "wood_dark", wood_dark, bas, ["py"])
	# 4 kaki melebar
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var sxf: float = float(sx)
			var szf: float = float(sz)
			var top_p := origin + bas * Vector3(sxf * 0.13, 0.56, szf * 0.13)
			var bot_p := origin + bas * Vector3(sxf * 0.165, 0.0, szf * 0.165)
			add_beam(top_p, bot_p, 0.052, 0.052, bas * Vector3.BACK, "rough_beam", wood)
	# ruji penguat
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		add_beam(origin + bas * Vector3(sxf * 0.145, 0.22, -0.13), origin + bas * Vector3(sxf * 0.145, 0.22, 0.13), 0.026, 0.026, Vector3.UP, "rough_beam", wood_dark)
	for sz in [-1.0, 1.0]:
		var szf: float = float(sz)
		add_beam(origin + bas * Vector3(-0.14, 0.22, szf * 0.145), origin + bas * Vector3(0.14, 0.22, szf * 0.145), 0.026, 0.026, Vector3.UP, "rough_beam", wood_dark)

func _chalk_stroke(a: Vector3, b: Vector3, bas: Basis, col: Color, w := 0.007) -> void:
	# garis kapur menempel di bidang slate (sedikit di depan permukaan)
	var nrm := bas * Vector3.BACK
	add_beam(a + nrm * 0.0015, b + nrm * 0.0015, w, 0.004, nrm, "canvas_cream", col)


func _chalk_wave(a: Vector3, b: Vector3, bas: Basis, col: Color, amp := 0.006, segs := 5, w := 0.007) -> void:
	var dir := b - a
	var side := (bas * Vector3.RIGHT).normalized()
	var prev := a
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var p := a.lerp(b, t)
		var wave := sin(t * PI * 2.0 + float(i)) * amp
		p += side * wave * 0.4
		_chalk_stroke(prev, p, bas, col, w)
		prev = p


func _chalk_word(a: Vector3, bas: Basis, col: Color, seed_offset := 0.0) -> void:
	# coretan kata "MENU" abstrak (5 huruf sambung acak)
	var right := (bas * Vector3.RIGHT).normalized()
	var down := (bas * Vector3.DOWN).normalized()
	var p := a
	var letters := 5
	for i in letters:
		var fi := float(i) + seed_offset
		var h := 0.032 + 0.008 * sin(fi * 2.1)
		var w := 0.018 + 0.004 * cos(fi * 1.7)
		# 2–3 goresan per huruf
		_chalk_stroke(p, p - down * h, bas, col, 0.007)
		_chalk_stroke(p, p + right * w, bas, col, 0.006)
		_chalk_stroke(p + right * w, p + right * w - down * h * 0.55, bas, col, 0.006)
		if i % 2 == 0:
			_chalk_stroke(p + right * w - down * h * 0.55, p - down * h, bas, col, 0.006)
		p += right * (w + 0.010)


func _menu_board_at(origin: Vector3, yaw: float) -> void:
	var tilt := deg_to_rad(14.0)
	var bas_flat := Basis(Vector3.UP, yaw)
	var bas := bas_flat * Basis(Vector3.RIGHT, -tilt)
	var wood := Color(1.0, 0.94, 0.86)
	var wood_dark := Color(0.82, 0.72, 0.60)
	var chalk := Color(0.93, 0.94, 0.90)
	var c := origin + Vector3(0, 0.45, 0)

	# papan rangka kayu
	add_box(c, Vector3(0.58, 0.78, 0.045), "wood_plank", wood, bas)
	# panel slate
	var zf := bas * Vector3.BACK
	add_box(c + zf * 0.026, Vector3(0.46, 0.64, 0.014), "slate", Color.WHITE, bas, ["nz"])
	# lis bingkai
	for sy in [-1.0, 1.0]:
		var syf: float = float(sy)
		add_box(c + bas * Vector3(0, syf * 0.365, 0.025), Vector3(0.56, 0.03, 0.03), "rough_beam", wood_dark, bas)
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		add_box(c + bas * Vector3(sxf * 0.265, 0, 0.025), Vector3(0.03, 0.72, 0.03), "rough_beam", wood_dark, bas)

	# kaki depan
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var leg_top := c + bas * Vector3(sxf * 0.20, -0.35, 0.0)
		var leg_bot := origin + bas_flat * Vector3(sxf * 0.22, 0.0, 0.02)
		add_beam(leg_top, leg_bot, 0.045, 0.04, Vector3.BACK, "rough_beam", wood)
	# kaki belakang + palang
	add_beam(origin + bas_flat * Vector3(0, 0.50, -0.06), origin + bas_flat * Vector3(0, 0.02, -0.38), 0.055, 0.035, Vector3.RIGHT, "rough_beam", wood_dark)
	add_beam(origin + bas_flat * Vector3(-0.20, 0.14, -0.10), origin + bas_flat * Vector3(0.20, 0.14, -0.10), 0.03, 0.03, Vector3.UP, "rough_beam", wood_dark)

	# ===== Coretan kapur abstrak di atas slate =====
	var slate_center := c + zf * 0.0345
	var right := (bas * Vector3.RIGHT).normalized()
	var down := (bas * Vector3.DOWN).normalized()

	# judul coretan di atas ("menu" abstrak)
	var title_pos := slate_center - right * 0.18 + down * 0.22
	_chalk_word(title_pos, bas, chalk, 0.0)

	# 5 baris tulisan abstrak (garis kiri panjang + kanan pendek/harga)
	var row_count := 5
	for i in row_count:
		var fi := float(i)
		var row_y := 0.14 - fi * 0.075
		var x_off := 0.03 * sin(fi * 1.9)
		var left_a := slate_center + right * (-0.19 + x_off) + down * row_y
		var left_b := slate_center + right * (0.04 + x_off + 0.02 * cos(fi * 2.3)) + down * (row_y + 0.008 * sin(fi * 3.1))
		_chalk_wave(left_a, left_b, bas, chalk, 0.0055, 5, 0.006)
		# harga / coretan pendek kanan
		var right_a := slate_center + right * (0.13 + 0.015 * sin(fi * 1.4)) + down * row_y
		var right_b := slate_center + right * (0.19 + 0.010 * cos(fi * 2.0)) + down * (row_y + 0.004)
		_chalk_stroke(right_a, right_b, bas, chalk, 0.006)

	# coretan kecil dekoratif bawah
	var foot_a := slate_center + right * (-0.10) + down * 0.29
	var foot_b := slate_center + right * 0.12 + down * 0.29
	_chalk_wave(foot_a, foot_b, bas, chalk, 0.004, 4, 0.005)
# ======================= mesh plumbing =======================
func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish() -> ArrayMesh:
	_st.index()
	var mesh := _st.commit()
	if GENERATE_UV2:
		mesh.lightmap_unwrap(Transform3D.IDENTITY, LIGHTMAP_TEXEL)
	return mesh
	
func _save(mesh: ArrayMesh, file: String) -> int:
	var flags := ResourceSaver.FLAG_COMPRESS if COMPRESS_FILE else ResourceSaver.FLAG_NONE
	var err := ResourceSaver.save(mesh, OUT_DIR + file, flags)
	if err != OK:
		push_error("save failed %s: %d" % [file, err])
	var arrays := mesh.surface_get_arrays(0)
	print("verts: ", (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
	return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3

func _plane_y(z: float) -> float:
	return RIDGE_H - SLOPE * absf(z)


func _pick(cell: String) -> String:
	if not _variety:
		return cell
	if cell == "rough_beam":
		return BEAM_VARIANTS[_trng.randi() % BEAM_VARIANTS.size()]
	if cell == "wood_plank":
		return PLANK_VARIANTS[_trng.randi() % PLANK_VARIANTS.size()]
	return cell


func _vary(amount: float) -> float:
	return 1.0 + _rng.randf_range(-amount, amount)


func _cell_rect(cell: String) -> Rect2:
	var c: Vector2i = CELLS[cell]
	var o := Vector2(c) * CELL_PX + Vector2(UV_INSET_PX, UV_INSET_PX)
	var s := Vector2(CELL_PX, CELL_PX) - Vector2(UV_INSET_PX, UV_INSET_PX) * 2.0
	return Rect2(o / ATLAS_SIZE, s / ATLAS_SIZE)


func _shade(base: Color, p: Vector3, cell: String) -> Color:
	var c := base
	if not USE_ATLAS:
		c *= CELL_TINT[cell]
	var k := lerpf(0.68, 1.0, clampf(p.y / 0.9, 0.0, 1.0))
	if absf(p.x) < HW - 0.1 and p.z < 0.9 and p.z > -HD and p.y < EAVE_H:
		k *= 0.94
	if cell == "lantern_glass":
		k = 1.0
	return Color(c.r * k, c.g * k, c.b * k, 1.0)


func _vert(p: Vector3, n: Vector3, uv: Vector2, cell: String, col: Color) -> void:
	_st.set_normal(n)
	_st.set_color(_shade(col, p, cell))
	_st.set_uv(uv)
	_st.add_vertex(p)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cell: String, col := Color.WHITE, turn := false) -> void:
	var n := (b - a).cross(d - a).normalized()
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var r := _cell_rect(cell)
	var uvs: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var long_ab := (b - a).length() >= (d - a).length()
	if long_ab == turn:
		uvs = [uvs[1], uvs[2], uvs[3], uvs[0]]
	var ps := [a, b, c, d]
	for i in [0, 2, 1, 0, 3, 2]:
		_vert(ps[i], n, r.position + r.size * uvs[i], cell, col)


func _tri(a: Vector3, b: Vector3, c: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, cell: String, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var r := _cell_rect(cell)
	_vert(a, n, r.position + r.size * uva, cell, col)
	_vert(c, n, r.position + r.size * uvc, cell, col)
	_vert(b, n, r.position + r.size * uvb, cell, col)


const _FACES := {
	"pz": [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]],
	"nz": [[1, -1, -1], [-1, -1, -1], [-1, 1, -1], [1, 1, -1]],
	"px": [[1, -1, 1], [1, -1, -1], [1, 1, -1], [1, 1, 1]],
	"nx": [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
	"py": [[-1, 1, 1], [1, 1, 1], [1, 1, -1], [-1, 1, -1]],
	"ny": [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]],
}


func add_box(center: Vector3, size: Vector3, cell: String, col := Color.WHITE, basis := Basis.IDENTITY, skip: Array = [], turn := false) -> void:
	cell = _pick(cell)
	var h := size * 0.5
	for f in _FACES:
		if f in skip:
			continue
		var s: Array = _FACES[f]
		var pts: Array[Vector3] = []
		for v in s:
			pts.append(center + basis * Vector3(v[0] * h.x, v[1] * h.y, v[2] * h.z))
		_quad(pts[0], pts[1], pts[2], pts[3], cell, col, turn)

func add_beam(a: Vector3, b: Vector3, w: float, d: float, normal: Vector3, cell: String, col := Color.WHITE, skip: Array = [], turn := false) -> void:
	var z := (b - a).normalized()
	var y := (normal - z * normal.dot(z)).normalized()
	var x := y.cross(z)
	add_box((a + b) * 0.5, Vector3(w, d, a.distance_to(b)), cell, col, Basis(x, y, z), skip, turn)


func add_frustum(base: Vector3, r0: float, r1: float, h: float, sides: int, cell: String, col := Color.WHITE, basis := Basis.IDENTITY, cap_top := true, cap_bottom := false, turn := false) -> void:
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for i in sides + 1:
		var t := TAU * i / sides
		ring0.append(base + basis * Vector3(cos(t) * r0, 0.0, -sin(t) * r0))
		ring1.append(base + basis * Vector3(cos(t) * r1, h, -sin(t) * r1))
	for i in sides:
		_quad(ring0[i], ring0[i + 1], ring1[i + 1], ring1[i], cell, col, turn)
	var ct := base + basis * Vector3(0, h, 0)
	var cb := base
	for i in sides:
		var t0 := TAU * i / sides
		var t1 := TAU * (i + 1) / sides
		var u0 := Vector2(0.5 + 0.45 * cos(t0), 0.5 - 0.45 * sin(t0))
		var u1 := Vector2(0.5 + 0.45 * cos(t1), 0.5 - 0.45 * sin(t1))
		if cap_top:
			_tri(ct, ring1[i], ring1[i + 1], Vector2(0.5, 0.5), u0, u1, cell, col)
		if cap_bottom:
			_tri(cb, ring0[i + 1], ring0[i], Vector2(0.5, 0.5), u1, u0, cell, col)


func add_planks(origin: Vector3, along: Vector3, up: Vector3, count: int, pw: float, h: float, cell: String, col := Color.WHITE, vary := 0.08) -> void:
	for i in count:
		var k := _vary(vary)
		var p0 := origin + along * (pw * i)
		var p1 := p0 + along * pw
		_quad(p0, p1, p1 + up * h, p0 + up * h, _pick(cell), Color(col.r * k, col.g * k, col.b * k), true)


func _loaf(top: Vector3, length: float, radius: float, yaw: float, tilt_x := 0.0, tilt_z := 0.0) -> void:
	var yb := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z))
	var axis_up := yb.y
	var axis_fwd := yb.z
	var axis_side := yb.x

	var slashes := [
		[0.36, 0.0, 2.0, 0.16, 0.42],
		[0.64, 0.0, 2.0, 0.16, 0.42],
	]

	var rings := _seg(12, 7)
	var sides := _seg(16, 10)
	var rx := radius
	var rz := radius * 0.86

	var grid_p: Array = []
	var grid_n: Array = []
	var grid_cut: Array = []

	for i in range(rings + 1):
		var u := float(i) / float(rings)
		var prof := pow(maxf(sin(PI * clampf(u, 0.0, 1.0)), 0.0001), 0.56)
		if u < 0.12:
			prof *= lerpf(0.62, 1.0, u / 0.12)
		var row_p: Array = []
		var row_n: Array = []
		var row_c: Array = []
		for j in sides:
			var ang := TAU * float(j) / float(sides)
			var sin_a := sin(ang)
			var cos_a := cos(ang)
			var cut := 0.0
			if cos_a > -0.1:
				for sl in slashes:
					var uc: float = float(sl[0])
					var a0: float = float(sl[1])
					var slope: float = float(sl[2])
					var wu: float = float(sl[3])
					var wa: float = float(sl[4])
					var du := (u - uc) / wu
					var line_a := a0 + (u - uc) * slope
					var da := wrapf(ang - line_a, -PI, PI) / wa
					var d2 := du * du + da * da
					if d2 < 1.0:
						cut = maxf(cut, 1.0 - d2)
			var groove := smoothstep(0.0, 1.0, cut)
			var rr_x := rx * prof * (1.0 - 0.26 * groove)
			var rr_z := rz * prof * (1.0 - 0.26 * groove)
			var pos := top - axis_up * (u * length) + axis_side * (sin_a * rr_x) + axis_fwd * (cos_a * rr_z)
			var nl := Vector3(
				sin_a * prof / maxf(rx, 0.001),
				(0.5 - u) * 1.6 / maxf(length, 0.001) * 0.55,
				cos_a * prof / maxf(rz, 0.001)
			).normalized()
			var nw := (axis_side * nl.x + axis_up * nl.y + axis_fwd * nl.z).normalized()
			row_p.append(pos)
			row_n.append(nw)
			row_c.append(groove)
		grid_p.append(row_p)
		grid_n.append(row_n)
		grid_cut.append(row_c)

	var r_bread := _cell_rect("bread")
	var col_body := Color(1.0, 0.92, 0.80)
	var col_groove := Color(0.72, 0.58, 0.40)

	for i in rings:
		var v0 := 0.92 - 0.84 * float(i) / float(rings)
		var v1 := 0.92 - 0.84 * float(i + 1) / float(rings)
		for j in sides:
			var j2 := (j + 1) % sides
			var p00: Vector3 = grid_p[i][j]
			var p10: Vector3 = grid_p[i][j2]
			var p11: Vector3 = grid_p[i + 1][j2]
			var p01: Vector3 = grid_p[i + 1][j]
			var n00: Vector3 = grid_n[i][j]
			var n10: Vector3 = grid_n[i][j2]
			var n11: Vector3 = grid_n[i + 1][j2]
			var n01: Vector3 = grid_n[i + 1][j]
			var g_avg: float = (float(grid_cut[i][j]) + float(grid_cut[i][j2]) + float(grid_cut[i + 1][j2]) + float(grid_cut[i + 1][j])) * 0.25
			var col: Color = col_body.lerp(col_groove, clampf(g_avg * 1.4, 0.0, 1.0))
			var uv00 := Vector2(0.15, v0)
			var uv10 := Vector2(0.85, v0)
			var uv11 := Vector2(0.85, v1)
			var uv01 := Vector2(0.15, v1)
			var ps := [p00, p10, p11, p01]
			var ns := [n00, n10, n11, n01]
			var uvs := [uv00, uv10, uv11, uv01]
			for idx in [0, 2, 1, 0, 3, 2]:
				var ii: int = int(idx)
				_vert(ps[ii], ns[ii], r_bread.position + r_bread.size * uvs[ii], "bread", col)

func _rod_y(x: float) -> float:
	var x0 := -PX + 0.14
	var x1 := PX - 0.14
	var t := clampf((x - x0) / (x1 - x0), 0.0, 1.0)
	return 1.98 - 0.055 * sin(t * PI)
	
func _bread_cluster(rod_x: float, z: float) -> void:
	var ry := _rod_y(rod_x)
	_ring(Vector3(rod_x, ry, z), Vector3.RIGHT, 0.018, 0.024)
	var knot := Vector3(rod_x, ry - 0.10, z)
	add_beam(Vector3(rod_x, ry - 0.01, z), knot, 0.010, 0.010, Vector3.BACK, "rope")
	_ring(knot, Vector3.RIGHT, 0.017, 0.020)

	# kiri yaw negatif, kanan positif -> muka depan (+Z) mekar keluar, semua irisan kelihatan dari depan
	var specs := [
		[-0.046, -0.008, 1.860, 0.126, 0.042, -0.22, 0.06, -0.10],
		[0.000, 0.020, 1.852, 0.138, 0.046, 0.00, 0.04, 0.02],
		[0.048, -0.006, 1.858, 0.128, 0.043, 0.22, 0.06, 0.10],
	]
	for sp in specs:
		var ox: float = float(sp[0]) + _rng.randf_range(-0.005, 0.005)
		var oz: float = float(sp[1]) + _rng.randf_range(-0.005, 0.005)
		var top_y: float = float(sp[2]) + _rng.randf_range(-0.006, 0.006)
		var ln: float = float(sp[3]) * _rng.randf_range(0.94, 1.06)
		var rad: float = float(sp[4]) * _rng.randf_range(0.95, 1.05)
		var yaw: float = float(sp[5]) + _rng.randf_range(-0.05, 0.05)
		var tx: float = float(sp[6]) + _rng.randf_range(-0.03, 0.03)
		var tz: float = float(sp[7]) + _rng.randf_range(-0.03, 0.03)
		var top := Vector3(rod_x + ox, top_y, z + oz)
		add_beam(knot, top + Vector3(0, 0.015, 0), 0.007, 0.007, Vector3.BACK, "rope")
		_loaf(top, ln, rad, yaw, tx, tz)

func _waterskin(top: Vector3, length: float, radius: float, yaw: float, tilt_x := 0.0, tilt_z := 0.0) -> void:
	var yb := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z))
	var axis_up := yb.y
	var axis_fwd := yb.z
	var axis_side := yb.x

	var rings := 9
	var sides := 12
	var rx := radius
	var rz := radius * 0.74
	var r_tex := _cell_rect("canvas_cream")
	var col_skin := Color(0.56, 0.54, 0.50)
	var col_dark := Color(0.44, 0.42, 0.39)

	var grid_p: Array = []
	var grid_n: Array = []
	var grid_v: Array = []

	for i in range(rings + 1):
		var u := float(i) / float(rings)
		# bentuk buah pir / kantung kulit: leher ramping di atas, perut gendut di bawah
		var prof := 0.0
		if u < 0.16:
			prof = lerpf(0.18, 0.34, u / 0.16)
		else:
			var t := (u - 0.16) / 0.84
			prof = pow(maxf(sin(PI * pow(t, 0.72)), 0.0001), 0.52)
			prof = lerpf(0.34, 1.0, clampf(t / 0.45, 0.0, 1.0)) * prof if t < 0.45 else prof
		if i == rings:
			prof = 0.0
		var row_p: Array = []
		var row_n: Array = []
		for j in sides:
			var ang := TAU * float(j) / float(sides)
			var sin_a := sin(ang)
			var cos_a := cos(ang)
			var rr_x := rx * prof
			var rr_z := rz * prof
			var pos := top - axis_up * (u * length) + axis_side * (sin_a * rr_x) + axis_fwd * (cos_a * rr_z)
			var nl := Vector3(
				sin_a / maxf(rx, 0.001),
				(0.5 - u) * 1.2 / maxf(length, 0.001),
				cos_a / maxf(rz, 0.001)
			).normalized()
			var nw := (axis_side * nl.x + axis_up * nl.y + axis_fwd * nl.z).normalized()
			row_p.append(pos)
			row_n.append(nw)
		grid_p.append(row_p)
		grid_n.append(row_n)

	for i in rings:
		var v0 := 0.92 - 0.84 * float(i) / float(rings)
		var v1 := 0.92 - 0.84 * float(i + 1) / float(rings)
		var col := col_dark if i < 2 else col_skin
		for j in sides:
			var j2 := (j + 1) % sides
			var p00: Vector3 = grid_p[i][j]
			var p10: Vector3 = grid_p[i][j2]
			var p11: Vector3 = grid_p[i + 1][j2]
			var p01: Vector3 = grid_p[i + 1][j]
			var n00: Vector3 = grid_n[i][j]
			var n10: Vector3 = grid_n[i][j2]
			var n11: Vector3 = grid_n[i + 1][j2]
			var n01: Vector3 = grid_n[i + 1][j]
			var uv00 := Vector2(0.15, v0)
			var uv10 := Vector2(0.85, v0)
			var uv11 := Vector2(0.85, v1)
			var uv01 := Vector2(0.15, v1)
			var ps := [p00, p10, p11, p01]
			var ns := [n00, n10, n11, n01]
			var uvs := [uv00, uv10, uv11, uv01]
			for idx in [0, 2, 1, 0, 3, 2]:
				var ii: int = int(idx)
				_vert(ps[ii], ns[ii], r_tex.position + r_tex.size * uvs[ii], "burlap", col)

	# leher kantung + ikatan tali
	add_frustum(top - axis_up * 0.02, radius * 0.16, radius * 0.20, 0.035, 8, "burlap", col_dark, yb, true, false)
	_ring(top - axis_up * 0.02, axis_up, radius * 0.21, 0.020)


func _waterskin_cluster(rod_x: float, z: float) -> void:
	_ring(Vector3(rod_x, 1.98, z), Vector3.RIGHT, 0.020, 0.028)
	var knot := Vector3(rod_x, 1.89, z)
	add_beam(Vector3(rod_x, 1.97, z), knot, 0.010, 0.010, Vector3.BACK, "rope")
	_ring(knot, Vector3.RIGHT, 0.017, 0.020)

	# 2 kantung kulit berdampingan
	var specs := [
		[-0.048, 0.005, 1.865, 0.195, 0.068, 0.20, 0.05, 0.12],
		[0.036, 0.014, 1.850, 0.185, 0.064, -0.25, 0.06, -0.10],
	]
	for sp in specs:
		var ox: float = float(sp[0])
		var oz: float = float(sp[1])
		var ty: float = float(sp[2])
		var ln: float = float(sp[3])
		var rad: float = float(sp[4])
		var yaw: float = float(sp[5])
		var tx: float = float(sp[6])
		var tz: float = float(sp[7])
		var top := Vector3(rod_x + ox, ty, z + oz)
		add_beam(knot, top + Vector3(0, 0.015, 0), 0.007, 0.007, Vector3.BACK, "rope")
		_waterskin(top, ln, rad, yaw, tx, tz)


func _herb_bundle(rod_x: float, z: float, kind: int) -> void:
	_ring(Vector3(rod_x, 1.98, z), Vector3.RIGHT, 0.018, 0.025)
	var knot := Vector3(rod_x, 1.88, z)
	add_beam(Vector3(rod_x, 1.97, z), knot, 0.010, 0.010, Vector3.BACK, "rope")
	_ring(knot, Vector3.RIGHT, 0.016, 0.020)

	# leher ikatan batang
	var neck_len := 0.045
	add_frustum(knot - Vector3(0, neck_len, 0), 0.018, 0.028, neck_len, 8, "basket" if kind == 0 else "dried_herbs",
		Color(0.82, 0.68, 0.38) if kind == 0 else Color(0.42, 0.55, 0.25), Basis.IDENTITY, false, false)
	_ring(knot - Vector3(0, 0.008, 0), Vector3.UP, 0.024, 0.018)

	var base := knot - Vector3(0, neck_len, 0)

	if kind == 0:
		# rempah/biji kuning keemasan menggantung (ala hops/biji kering)
		var stems := 6
		for i in stems:
			var fi := float(i)
			var ang := TAU * fi / float(stems) + 0.3
			var rad_out := 0.032 + _rng.randf_range(-0.008, 0.010)
			var ln := _rng.randf_range(0.14, 0.20)
			var tip := base + Vector3(cos(ang) * rad_out * 0.55, -ln, sin(ang) * rad_out * 0.55)
			add_beam(base, tip, 0.008, 0.008, Vector3.BACK, "basket", Color(0.75, 0.60, 0.30))
			# tempel biji-biji bulat kecil memanjang di batang
			var pods := 3
			for p in pods:
				var t := (float(p) + 0.6) / float(pods)
				var pp := base.lerp(tip, t) + Vector3(cos(ang) * 0.014 * t, 0.0, sin(ang) * 0.014 * t)
				var pr := _rng.randf_range(0.012, 0.018)
				add_frustum(pp - Vector3(0, pr * 0.8, 0), pr * 0.65, pr, pr * 1.6, 5, "basket",
					Color(0.95, 0.80, 0.46), Basis.IDENTITY, true, false)
	else:
		# rempah daun hijau memanjang
		var leaves := 11
		for i in leaves:
			var fi := float(i)
			var t := fi / float(leaves - 1)
			var ang := fi * 2.35
			var spread := lerpf(0.018, 0.058, t) + _rng.randf_range(-0.006, 0.006)
			var ln := lerpf(0.11, 0.17, t) * _rng.randf_range(0.9, 1.1)
			var dir := Vector3(cos(ang) * spread, -ln, sin(ang) * spread)
			var tip := base + dir
			var col := Color(0.56, 0.72, 0.38).lerp(Color(0.38, 0.52, 0.24), _rng.randf())
			add_beam(base + Vector3(0, -0.02 * fi * 0.15, 0), tip, 0.022, 0.009, Vector3.UP, "dried_herbs", col)


func _seg(n: int, min_n := 6) -> int:
	return maxi(min_n, int(round(n * PROP_DETAIL)))
	
func _props_hanging() -> void:
	# palang gantungan di bawah atap depan
		# Tali gantungan kendur (catenary), bukan kawat lurus
	var rope_segs := 10
	var x0 := -PX + 0.14
	var x1 := PX - 0.14
	var sag := 0.055
	var prev_p := Vector3.ZERO
	for i in range(rope_segs + 1):
		var t := float(i) / float(rope_segs)
		var x := lerpf(x0, x1, t)
		var y := 1.98 - sag * sin(t * PI)
		var cur := Vector3(x, y, 1.24)
		if i > 0:
			add_beam(prev_p, cur, 0.024, 0.024, Vector3.BACK, "rope")
		prev_p = cur

	# Kiri: 2 kantong air kulit
	_waterskin_cluster(-1.18, 1.24)


	# Tengah-kiri & tengah-kanan: 2 gerombolan roti (masing-masing 3 roti dempet)
	_bread_cluster(-0.66, 1.24)
	_bread_cluster(0.62, 1.24)

	# Kanan: 2 ikatan rempah (1 kuning biji, 1 hijau daun)
	_herb_bundle(1.24, 1.24, 0)
	_herb_bundle(1.42, 1.24, 1)
