@tool
extends EditorScript
## Stand E-06 builder (building only). Open in Script Editor, File > Run (Ctrl+Shift+X).
## Writes stand_body.res (ONE merged mesh), stand_stool.res and stand_menu_board.res to OUT_DIR.
## Every wall / counter / deck is a closed volume: no surface disappears when seen from behind or from inside.

# ---------------- parameters (metres) ----------------
const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Food Stall/"
const WIDTH := 4.0           # X: across the front (outer faces of the posts)
const DEPTH := 2.8           # Z: front (+Z, open side) to back
const POST := 0.24
const DECK_TOP := 0.28       # top surface of the deck above the ground
const POST_TOP := 2.13       # underside of the end ties (clear post height 1.85)
const TIE_TOP := 2.33
const TIE_Z := 1.58          # half length of the end ties (they stick out past the posts)
const RIDGE_H := 3.3         # top surface of the canvas at the ridge
const SLOPE := 0.70          # roof slope (rise / run)
const RAFTER_FOOT_Z := 1.34
const RAFTER_W := 0.17
const RAFTER_D := 0.17
const BOW := 0.055           # gable rafters slightly bowed inward (concave) matching reference
const WOOD_CLEARANCE := 0.045 # keep rafters/kingpost safely below canvas
const PIVOT_RIDGE_R := 0.105
const ROOF_HX := 1.98        # half length of the canvas
const HEM_Z := 1.50          # where the canvas hem ends (front and back)
const HEM_DROOP := 0.13      # hem sags between the tied corners
const CLOTH_SAG := 0.05
const CLOTH_FOLD := 0.03
const COUNTER_TOP_Y := 1.0
const DECK_X0 := -2.35       # left terrace (step side) is wider
const DECK_X1 := 2.12
const DECK_Z0 := -1.52
const DECK_Z1 := 1.52
const RIM_T := 0.09
const RIM_Y0 := 0.11
const GENERATE_UV2 := true
const LIGHTMAP_TEXEL := 0.25
const USE_ATLAS := true
const TIMBER_VARIETY := true
const EAVE_H := POST_TOP

# ---------------- atlas layout: 512x512, 8x8 cells of 64 px ----------------
const ATLAS_SIZE := 512.0
const CELL_PX := 64.0
const UV_INSET_PX := 0.5
const CELLS := {
	"wood_plank": Vector2i(0, 0),   # grain runs along V (vertical)
	"rough_beam": Vector2i(1, 0),   # grain runs along U (horizontal)
	"canvas_cream": Vector2i(2, 0),
	"canvas_red": Vector2i(3, 0),
	"iron": Vector2i(4, 0),
	"rope": Vector2i(5, 0),
	"burlap": Vector2i(6, 0),
	"basket": Vector2i(7, 0),
	"clay": Vector2i(0, 1),
	"bread": Vector2i(1, 1),
	"dried_herbs": Vector2i(2, 1),
	"lantern_glass": Vector2i(3, 1),
	"slate": Vector2i(4, 1),
	"wood_dark": Vector2i(5, 1),
	"beam_worn": Vector2i(6, 1),
	"beam_fresh": Vector2i(7, 1),
	"beam_eroded": Vector2i(0, 2),
	"plank_worn": Vector2i(1, 2),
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

# ---------------- derived ----------------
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


func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_rng.seed = 606
	_trng.seed = 1717
	_bad_winding = 0
	var report := {}
	report["body_tris"] = _save(_build_body(), "stand_body.res")
	report["stool_tris"] = _save(_build_stool(), "stand_stool.res")
	report["menu_board_tris"] = _save(_build_menu_board(), "stand_menu_board.res")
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
	var m := _finish()
	_variety = false
	return m


# ---------- helpers: oriented faces, prisms, sweeps ----------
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


## Quad with explicit UV per vertex, oriented away from `ref`.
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


## Chamfered square post (8 sides), caps omitted (they sit inside deck / tie).
func _prism_post(cx: float, cz: float, y0: float, y1: float, half: float, ch: float) -> void:
	var prof: Array[Vector2] = [Vector2(half - ch, half), Vector2(-half + ch, half), Vector2(-half, half - ch), Vector2(-half, -half + ch), Vector2(-half + ch, -half), Vector2(half - ch, -half), Vector2(half, -half + ch), Vector2(half, half - ch)]
	var ref := Vector3(cx, (y0 + y1) * 0.5, cz)
	for i in 8:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[(i + 1) % 8]
		_face([Vector3(cx + a.x, y0, cz + a.y), Vector3(cx + b.x, y0, cz + b.y), Vector3(cx + b.x, y1, cz + b.y), Vector3(cx + a.x, y1, cz + a.y)], ref, _pick("rough_beam"))


## Closed beam swept along `path` (needs >= 2 nodes). `right` = width direction. vert0/vert1: cut the end in a vertical plane.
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


## Row of vertical 3D planks between p0 and p1, with dark side grooves and depth variation.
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
		var dark := Color(k * 0.42, k * 0.42, k * 0.42)
		var cell := _pick("wood_plank")

		# slight depth jitter per plank
		var dj := _rng.randf_range(-0.004, 0.004)
		var of := normal * (half_t + dj)
		var ob := normal * (-half_t + dj)
		var af := a + of
		var bf := b + of
		var ab := a + ob
		var bb := b + ob

		# UV: grain vertical (V = height), U across plank width
		var u_l := _rng.randf_range(0.08, 0.14)
		var u_r := _rng.randf_range(0.86, 0.92)
		if _rng.randf() < 0.5:
			var tmp := u_l; u_l = u_r; u_r = tmp
		var v_t := 0.06
		var v_b := 0.94
		if _rng.randf() < 0.5:
			var tmpv := v_t; v_t = v_b; v_b = tmpv

		# front & back
		for offset_pair in [[af, bf], [ab, bb]]:
			var qa: Vector3 = offset_pair[0]
			var qb: Vector3 = offset_pair[1]
			_quad_uv(qa, qb, qb + lift, qa + lift, ref, cell, col,
				Vector2(u_l, v_b), Vector2(u_r, v_b), Vector2(u_r, v_t), Vector2(u_l, v_t))

		# left & right side grooves (dark)
		_quad_uv(af, ab, ab + lift, af + lift, ref, cell, dark,
			Vector2(0.48, v_b), Vector2(0.52, v_b), Vector2(0.52, v_t), Vector2(0.48, v_t))
		_quad_uv(bf, bb, bb + lift, bf + lift, ref, cell, dark,
			Vector2(0.48, v_b), Vector2(0.52, v_b), Vector2(0.52, v_t), Vector2(0.48, v_t))

		# top & bottom
		if top:
			_quad_uv(af + lift, bf + lift, bb + lift, ab + lift, ref, cell, col,
				Vector2(u_l, 0.06), Vector2(u_r, 0.06), Vector2(u_r, 0.10), Vector2(u_l, 0.10))
		_quad_uv(af, bf, bb, ab, ref, cell, dark,
			Vector2(u_l, 0.90), Vector2(u_r, 0.90), Vector2(u_r, 0.94), Vector2(u_l, 0.94))

		u0 = u1

	if caps:
		for e in [p0, p1]:
			var q: Vector3 = e + base
			_face([q + normal * half_t, q - normal * half_t, q - normal * half_t + lift, q + normal * half_t + lift], ref, _pick("wood_plank"), Color.WHITE, true)


func _axis_basis(axis: Vector3) -> Basis:
	var y := axis.normalized()
	var helper := Vector3.UP if absf(y.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var x := helper.cross(y).normalized()
	return Basis(x, y, x.cross(y))


func _ring(p: Vector3, axis: Vector3, r: float, w: float) -> void:
	add_frustum(p - axis.normalized() * (w * 0.5), r, r, w, 8, "rope", Color.WHITE, _axis_basis(axis), false, false)


# ---------- deck, feet, step ----------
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
	add_box(Vector3((x0 + x1) * 0.5, DECK_TOP - 0.07, (z0 + z1) * 0.5), Vector3(x1 - x0, 0.06, z1 - z0), "wood_dark", Color(0.65, 0.65, 0.65), Basis.IDENTITY, ["py", "px", "nx", "pz", "nz"])

	# individual 3D deck planks running front-to-back with gaps and staggered butt joints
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
			var za: float = segs[si][0] + (0.004 if si == 0 else 0.004)
			var zb: float = segs[si][1] - 0.004
			var k := _vary(0.08)
			var col := Color(k, k, k)
			var dark := Color(k * 0.42, k * 0.42, k * 0.42)
			var cell := _pick("wood_plank")
			var yt := DECK_TOP + _rng.randf_range(-0.002, 0.002)
			var yb := yt - p_th
			var ref := Vector3((sx0 + sx1) * 0.5, yb, (za + zb) * 0.5)
			# top face: grain along Z (V = Z length, U = X width)
			_quad_uv(Vector3(sx0, yt, zb), Vector3(sx1, yt, zb), Vector3(sx1, yt, za), Vector3(sx0, yt, za), ref, cell, col,
				Vector2(0.12, 0.06), Vector2(0.88, 0.06), Vector2(0.88, 0.94), Vector2(0.12, 0.94))
			# left & right side grooves (dark)
			_quad_uv(Vector3(sx0, yb, zb), Vector3(sx0, yt, zb), Vector3(sx0, yt, za), Vector3(sx0, yb, za), ref, cell, dark,
				Vector2(0.48, 0.94), Vector2(0.48, 0.86), Vector2(0.52, 0.86), Vector2(0.52, 0.94))
			_quad_uv(Vector3(sx1, yb, zb), Vector3(sx1, yt, zb), Vector3(sx1, yt, za), Vector3(sx1, yb, za), ref, cell, dark,
				Vector2(0.48, 0.94), Vector2(0.48, 0.86), Vector2(0.52, 0.86), Vector2(0.52, 0.94))
			# butt joint end faces (dark)
			_quad_uv(Vector3(sx0, yb, za), Vector3(sx1, yb, za), Vector3(sx1, yt, za), Vector3(sx0, yt, za), ref, cell, dark,
				Vector2(0.12, 0.92), Vector2(0.88, 0.92), Vector2(0.88, 0.96), Vector2(0.12, 0.96))
			_quad_uv(Vector3(sx0, yb, zb), Vector3(sx1, yb, zb), Vector3(sx1, yt, zb), Vector3(sx0, yt, zb), ref, cell, dark,
				Vector2(0.12, 0.92), Vector2(0.88, 0.92), Vector2(0.88, 0.96), Vector2(0.12, 0.96))
		xa = xb

	# six feet
	for p in [Vector2(-PX, -PZ), Vector2(PX, -PZ), Vector2(-PX, PZ), Vector2(PX, PZ), Vector2(0, -PZ), Vector2(0, PZ)]:
		add_box(Vector3(p.x, 0.1, p.y), Vector3(0.2, 0.2, 0.22), "rough_beam", Color(0.85, 0.85, 0.85), Basis.IDENTITY, ["py"])
	_step(DECK_X0, 0.4)


## Step on the left terrace: chunky side cheeks + recessed thick tread (matches reference).
func _step(xd: float, zc: float) -> void:
	var len_z := 0.72
	var w := 0.42
	var cheek_t := 0.11
	var tread_top := 0.13
	var tread_th := 0.065
	var tread_w := 0.19
	var z_off := len_z * 0.5 + cheek_t * 0.5
	for s in [-1.0, 1.0]:
		_step_cheek(xd, w, 0.22, 0.145, zc + s * z_off, cheek_t)
	var tread_x := xd - w + tread_w * 0.5 + 0.055
	add_box(Vector3(tread_x, tread_top - tread_th * 0.5, zc), Vector3(tread_w, tread_th, len_z), "wood_plank", Color(0.95, 0.95, 0.95), Basis.IDENTITY, [], true)
	add_box(Vector3(tread_x + 0.035, (tread_top - tread_th) * 0.5, zc), Vector3(0.075, tread_top - tread_th, len_z - 0.03), "rough_beam", Color(0.85, 0.85, 0.85))
	add_box(Vector3(xd - w * 0.5, 0.04, zc), Vector3(w - 0.07, 0.08, len_z - 0.03), "rough_beam", Color(0.8, 0.8, 0.8))


func _step_cheek(xd: float, w: float, h_back: float, h_front: float, zc: float, t: float) -> void:
	var z0 := zc - t * 0.5
	var z1 := zc + t * 0.5
	var prof: Array[Vector2] = [
		Vector2(xd, 0.0),
		Vector2(xd, h_back),
		Vector2(xd - w + 0.075, h_front),
		Vector2(xd - w, 0.055),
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


# ---------- posts ----------
func _posts() -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_prism_post(sx * PX, sz * PZ, DECK_TOP, POST_TOP, POST * 0.5, 0.035)


# ---------- end walls (right closed, left open) ----------
func _end_wall(sx: float, closed: bool) -> void:
	var xw := sx * PX
	var zin := PZ - POST * 0.5
	var n := Vector3(sx, 0, 0)
	if closed:
		_prism_post(xw, 0.0, DECK_TOP, POST_TOP, 0.11, 0.03)
		_plank_wall(Vector3(xw + sx * 0.02, 0, -zin), Vector3(xw + sx * 0.02, 0, zin), DECK_TOP, TIE_TOP, 10, 0.05, false, false)
		var xr := xw + sx * 0.105
		add_beam(Vector3(xr, 0.98, -zin - 0.03), Vector3(xr, 0.98, zin + 0.03), 0.11, 0.07, n, "rough_beam")
		for panel in [[-zin - 0.03, -0.1], [0.1, zin + 0.03]]:
			var za: float = panel[0]
			var zb: float = panel[1]
			add_beam(Vector3(xr, 0.36, za), Vector3(xr, 0.92, zb), 0.13, 0.07, n, "rough_beam")
			add_beam(Vector3(xr, 0.36, zb), Vector3(xr, 0.92, za), 0.13, 0.07, n, "rough_beam")
		for sz in [-1.0, 1.0]:
			add_beam(Vector3(xr, 1.58, sz * (zin + 0.03)), Vector3(xr, POST_TOP + 0.03, sz * 0.62), 0.15, 0.07, n, "rough_beam")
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
	var zr := zw - 0.05 - 0.025
	var n := Vector3(0, 0, -1)
	for y in [0.98, 1.33]:
		add_beam(Vector3(-zin - 0.03, y, zr), Vector3(zin + 0.03, y, zr), 0.11, 0.05, n, "rough_beam")
	for sx in [-1.0, 1.0]:
		add_beam(Vector3(sx * (zin + 0.03), 1.58, zr), Vector3(sx * 1.2, POST_TOP + 0.04, zr), 0.15, 0.05, n, "rough_beam")


func _front_braces() -> void:
	for sx in [-1.0, 1.0]:
		var xin: float = sx * (PX - POST * 0.5 + 0.03)
		add_beam(Vector3(xin, 1.55, PZ), Vector3(sx * (PX - POST * 0.5 - 0.62), POST_TOP + 0.13, PZ), 0.15, 0.1, Vector3.BACK, "rough_beam")


func _counter() -> void:
	# Counter top: 3 thick planks running along X with dark seams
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

		# top face (grain along X => V along X, U along Z)
		_quad_uv(Vector3(cx0, cy1, pz1), Vector3(cx1, cy1, pz1), Vector3(cx1, cy1, pz0), Vector3(cx0, cy1, pz0), ref, cell, col,
			Vector2(0.10, 0.94), Vector2(0.10, 0.06), Vector2(0.90, 0.06), Vector2(0.90, 0.94))
		# front face (+Z) & back face (-Z)
		_quad_uv(Vector3(cx0, cy0, pz1), Vector3(cx1, cy0, pz1), Vector3(cx1, cy1, pz1), Vector3(cx0, cy1, pz1), ref, cell, col,
			Vector2(0.10, 0.94), Vector2(0.10, 0.06), Vector2(0.26, 0.06), Vector2(0.26, 0.94))
		_quad_uv(Vector3(cx0, cy0, pz0), Vector3(cx1, cy0, pz0), Vector3(cx1, cy1, pz0), Vector3(cx0, cy1, pz0), ref, cell, dark,
			Vector2(0.10, 0.94), Vector2(0.10, 0.06), Vector2(0.26, 0.06), Vector2(0.26, 0.94))
		# side seams along Z (dark grooves)
		_quad_uv(Vector3(cx0, cy0, pz0), Vector3(cx0, cy0, pz1), Vector3(cx0, cy1, pz1), Vector3(cx0, cy1, pz0), ref, cell, dark,
			Vector2(0.48, 0.94), Vector2(0.52, 0.94), Vector2(0.52, 0.06), Vector2(0.48, 0.06))
		_quad_uv(Vector3(cx1, cy0, pz0), Vector3(cx1, cy0, pz1), Vector3(cx1, cy1, pz1), Vector3(cx1, cy1, pz0), ref, cell, dark,
			Vector2(0.48, 0.94), Vector2(0.52, 0.94), Vector2(0.52, 0.06), Vector2(0.48, 0.06))
		# bottom face
		_quad_uv(Vector3(cx0, cy0, pz0), Vector3(cx1, cy0, pz0), Vector3(cx1, cy0, pz1), Vector3(cx0, cy0, pz1), ref, cell, dark,
			Vector2(0.10, 0.94), Vector2(0.90, 0.94), Vector2(0.90, 0.98), Vector2(0.10, 0.98))
		zc = znext

	# apron: vertical planks with grooves (both faces + end caps)
	_plank_wall(Vector3(-HW, 0, 1.45), Vector3(HW, 0, 1.45), DECK_TOP, COUNTER_TOP_Y - 0.09, 16, 0.03, false, true)


# ---------- gables ----------
func _bow(z: float) -> float:
	return -BOW * sin(PI * clampf(absf(z) / RAFTER_FOOT_Z, 0.0, 1.0))


func _gables() -> void:
	var hv := RAFTER_D * 0.5 * sqrt(1.0 + SLOPE * SLOPE)
	var zs: Array[float] = [RAFTER_FOOT_Z, 1.0, 0.66, 0.32, 0.0]
	for sx in [-1.0, 1.0]:
		var x: float = sx * PX
		add_box(Vector3(x, (POST_TOP + TIE_TOP) * 0.5, 0), Vector3(0.2, TIE_TOP - POST_TOP, TIE_Z * 2.0), "rough_beam")
		var kp_top := 3.12
		add_box(Vector3(x, (TIE_TOP + kp_top) * 0.5, 0), Vector3(0.17, kp_top - TIE_TOP, 0.17), "rough_beam", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
		for sz in [-1.0, 1.0]:
			var path: Array[Vector3] = []
			for z in zs:
				path.append(Vector3(x, _plane_y(z) - hv - WOOD_CLEARANCE + _bow(z), sz * z))
			_sweep(path, Vector3.RIGHT, RAFTER_W, RAFTER_D, true, true, "rough_beam")
			var ze := 0.55
			var yb := _plane_y(ze) - hv - WOOD_CLEARANCE + _bow(ze) - 0.02
			add_beam(Vector3(x, TIE_TOP + 0.05, sz * 0.1), Vector3(x, yb, sz * ze), 0.11, 0.11, Vector3.RIGHT, "rough_beam")


func _roof_frame() -> void:
	var hv := RAFTER_D * 0.5 * sqrt(1.0 + SLOPE * SLOPE)
	var zs: Array[float] = [RAFTER_FOOT_Z, 1.0, 0.66, 0.32, 0.0]
	var rw := RAFTER_W * 0.82
	var rd := RAFTER_D * 0.82
	for xi in [-1.25, -0.62, 0.0, 0.62, 1.25]:
		var x: float = xi
		for szi in [-1.0, 1.0]:
			var sz: float = szi
			var path: Array[Vector3] = []
			for z in zs:
				path.append(Vector3(x, _plane_y(z) - hv - WOOD_CLEARANCE + _bow(z), sz * z))
			_sweep(path, Vector3.RIGHT, rw, rd, true, true, "rough_beam")
	for szi in [-1.0, 1.0]:
		var sz: float = szi
		var zp: float = sz * 0.66
		var yp: float = _plane_y(0.66) - hv - WOOD_CLEARANCE + _bow(0.66) - RAFTER_D * 0.45 - 0.05
		add_beam(Vector3(-PX - 0.08, yp, zp), Vector3(PX + 0.08, yp, zp), 0.11, 0.11, Vector3.UP, "rough_beam")
	var plate_y: float = POST_TOP + 0.08
	for szi in [-1.0, 1.0]:
		var sz: float = szi
		add_beam(Vector3(-PX, plate_y, sz * PZ), Vector3(PX, plate_y, sz * PZ), 0.18, 0.16, Vector3.BACK, "rough_beam")
	for szi in [-1.0, 1.0]:
		var sz: float = szi
		var ze: float = sz * (PZ + 0.05)
		var ye: float = _plane_y(RAFTER_FOOT_Z) - hv - WOOD_CLEARANCE - RAFTER_D * 0.45 - 0.05
		add_beam(Vector3(-PX - 0.08, ye, ze), Vector3(PX + 0.08, ye, ze), 0.10, 0.10, Vector3.UP, "rough_beam")


# ---------- roof canvas ----------
func _roof() -> void:
	var zs: Array[float] = [0.0, 0.5, 1.0, RAFTER_FOOT_Z, HEM_Z]
	var spans := [[-ROOF_HX, -0.31, "canvas_cream", 5], [-0.31, 0.31, "canvas_red", 2], [0.31, ROOF_HX, "canvas_cream", 5]]
	for sz in [1.0, -1.0]:
		for sp in spans:
			var x0: float = sp[0]
			var x1: float = sp[1]
			var n_cols: int = sp[3]
			for ci in n_cols:
				var xa := lerpf(x0, x1, float(ci) / n_cols)
				var xb := lerpf(x0, x1, float(ci + 1) / n_cols)
				for ri in zs.size() - 1:
					_cloth_cell(xa, xb, zs[ri], zs[ri + 1], sz, sp)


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
	var sx0: float = sp[0]
	var sx1: float = sp[1]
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
			var ia: int = tri[0]
			var ib: int = tri[1]
			var ic: int = tri[2]
			var fn := (ps[ib] - ps[ia]).cross(ps[ic] - ps[ia])
			if fn.dot(ns[ia] * side) < 0.0:
				var t := ib
				ib = ic
				ic = t
			var dim := 1.0 if side > 0.0 else 0.8
			for idx in [ia, ic, ib]:
				var c: Color = cols[idx]
				_vert(ps[idx], ns[idx] * side, r.position + r.size * uvs[idx], cell, Color(c.r * dim, c.g * dim, c.b * dim))


# ---------- ridge pole + rope lashings ----------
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
		_ring(Vector3(x, ridge_y, 0), Vector3.RIGHT, PIVOT_RIDGE_R + 0.015, 0.055)
	var ty := (POST_TOP + TIE_TOP) * 0.5
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var zc: float = sz * (TIE_Z - 0.2)
			_ring(Vector3(sx * PX, ty, zc), Vector3.BACK, 0.16, 0.07)
			var xo: float = sx * (PX + 0.1 + 0.012)
			var nrm := Vector3(sx, 0, 0)
			add_beam(Vector3(xo, ty - 0.09, zc - 0.17), Vector3(xo, ty + 0.09, zc + 0.17), 0.035, 0.02, nrm, "rope")
			add_beam(Vector3(xo, ty - 0.09, zc + 0.17), Vector3(xo, ty + 0.09, zc - 0.17), 0.035, 0.02, nrm, "rope")


func _build_stool() -> ArrayMesh:
	_begin()
	add_box(Vector3(0, 0.62, 0), Vector3(0.4, 0.06, 0.4), "wood_plank", Color.WHITE, Basis.IDENTITY, ["ny"], true)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(sx * 0.14, 0.295, sz * 0.14), Vector3(0.06, 0.59, 0.06), "rough_beam", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
		add_box(Vector3(sx * 0.14, 0.25, 0), Vector3(0.03, 0.03, 0.22), "rough_beam", Color(0.9, 0.9, 0.9), Basis.IDENTITY, ["pz", "nz"])
	return _finish()


func _build_menu_board() -> ArrayMesh:
	_begin()
	var tilt := deg_to_rad(12.0)
	var bas := Basis(Vector3.RIGHT, -tilt)
	var zf := bas * Vector3.BACK
	var c := Vector3(0, 0.42, 0)
	add_box(c, Vector3(0.6, 0.8, 0.045), "wood_plank", Color.WHITE, bas, ["ny", "nz"], true)
	add_box(c + zf * 0.0305, Vector3(0.46, 0.64, 0.016), "slate", Color.WHITE, bas, ["px", "nx", "py", "ny", "nz"])
	add_beam(Vector3(0, 0.62, -0.07), Vector3(0, 0.0, -0.42), 0.07, 0.04, Vector3.RIGHT, "wood_plank", Color(0.9, 0.9, 0.9), ["pz", "nz"], true)
	return _finish()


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
	var err := ResourceSaver.save(mesh, OUT_DIR + file)
	if err != OK:
		push_error("save failed %s: %d" % [file, err])
	var arrays := mesh.surface_get_arrays(0)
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
