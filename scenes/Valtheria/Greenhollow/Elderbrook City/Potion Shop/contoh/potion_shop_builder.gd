@tool
extends EditorScript
## Potion Shop builder (bangunan utama + furniture/prop besar saja, sesuai referensi).
## Tungku/perapian menghadap DEPAN (+Z). Detail kecil (botol mini, ramuan gantung) disederhanakan.
## Buka di Script Editor, File > Run (Ctrl+Shift+X).

# ---------------- parameter (meter) ----------------
const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Potion Shop/"

# bangunan
const WIDTH := 4.5            # X, sisi luar tiang
const DEPTH := 3.5            # Z, sisi luar tiang
const POST := 0.25
const FLOOR_Y := 0.16         # permukaan lantai papan
const GROUND_Y := 0.06        # permukaan tanah
const EAVE_Y := 2.45          # puncak tiang = bawah balok header/plate
const WALL_T := 0.10
const DIV_Y := 0.95           # balok pembagi dinding
const WIN_Y0 := 0.90          # jendela kanan: ambang bawah
const WIN_Y1 := 1.90          # jendela kanan: ambang atas
const WIN_Z := 1.55           # lebar bukaan jendela kanan
const WIN_ZC := -0.10         # pusat bukaan jendela kanan
const FRONT_PLATE_H := 0.36   # balok header depan / belakang
const SIDE_PLATE_H := 0.35    # tie beam sisi kiri / kanan (dasar gable)

# atap
const RIDGE_TOP := 4.25       # permukaan atas atap di punggung
const SLOPE := 0.78           # rise / run (sekitar 38 derajat)
const ROOF_TN := 0.12         # tebal papan atap (tegak lurus lereng)
const ROOF_RX := WIDTH * 0.5 + 0.28
const ROOF_RZ := DEPTH * 0.5 + 0.55
const ROOF_TILES_X := 3

# cerobong luar (diselaraskan tepat di atas tungku dalem: x = 1.30, z = -1.14)
const CHIM_X := 1.30
const CHIM_ZA := 1.14
const CHIM_Z := -CHIM_ZA
const CHIM_S := 0.62
const CHIM_Y0 := 3.15
const CHIM_TOP := RIDGE_TOP - SLOPE * CHIM_ZA + 0.95

# plot dasar
const PLOT_W := 6.5
const PLOT_D := 5.5
const PLOT_CZ := 0.35
const CURB_W := 0.3
const CURB_TOP := 0.2
const CURB_BLOCK := 0.55
const PATH_W := 1.55

const GENERATE_UV2 := true
const LIGHTMAP_TEXEL := 0.25
const USE_ATLAS := true
const TIMBER_VARIETY := true

# ---------------- atlas 512x512, sel 64 px ----------------
const ATLAS_SIZE := 1024.0
const CELL_PX := 128.0
const UV_INSET_PX := 0.5
const CELLS := {
	"wood_plank": Vector2i(0, 0),
	"rough_beam": Vector2i(1, 0),
	"beam_worn": Vector2i(6, 1),
	"beam_fresh": Vector2i(7, 1),
	"beam_eroded": Vector2i(0, 2),
	"plank_worn": Vector2i(1, 2),
	"plank_fresh": Vector2i(2, 2),
	"shingle": Vector2i(0, 3),
	"stone": Vector2i(1, 3),
	"cobble": Vector2i(2, 3),
	"curb": Vector2i(3, 3),
	"dirt": Vector2i(4, 3),
	"sign": Vector2i(5, 3),
}
const BEAM_VARIANTS := ["rough_beam", "rough_beam", "beam_worn", "beam_eroded", "beam_fresh"]
const PLANK_VARIANTS := ["wood_plank", "wood_plank", "plank_worn", "plank_fresh"]
const CELL_TINT := {
	"wood_plank": Color(0.59, 0.39, 0.24), "rough_beam": Color(0.52, 0.34, 0.21),
	"beam_worn": Color(0.55, 0.45, 0.36), "beam_fresh": Color(0.62, 0.42, 0.26), "beam_eroded": Color(0.46, 0.33, 0.22),
	"plank_worn": Color(0.58, 0.48, 0.38), "plank_fresh": Color(0.68, 0.46, 0.28),
	"shingle": Color(0.45, 0.36, 0.27), "stone": Color(0.55, 0.55, 0.52), "cobble": Color(0.50, 0.49, 0.46),
	"curb": Color(0.58, 0.58, 0.55), "dirt": Color(0.45, 0.36, 0.22), "sign": Color(0.50, 0.34, 0.20),
}

# ---------------- turunan ----------------
const HW := WIDTH * 0.5
const HD := DEPTH * 0.5
const PX := HW - POST * 0.5   # pusat tiang (X)
const PZ := HD - POST * 0.5   # pusat tiang (Z)

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _trng := RandomNumberGenerator.new()
var _variety := false
var _bad_winding := 0


func _run() -> void:
	print(build_all())


func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_rng.seed = 808
	_trng.seed = 2929
	_bad_winding = 0
	var report := {}
	report["body_tris"] = _save(_build_body(), "potion_shop_body.res")
	report["plot_tris"] = _save(_build_plot(), "potion_shop_plot.res")
	report["bad_winding"] = _bad_winding
	return report


# ======================= bangunan =======================
func _build_body() -> ArrayMesh:
	_begin()
	_variety = TIMBER_VARIETY
	_floor()
	_posts()
	_plates()
	_back_wall()
	_left_wall()
	_right_wall()
	_gables()
	_braces()
	_roof()
	_chimney()
	_sign()
	_interior_furniture()
	_exterior_big_props()
	var m := _finish()
	_variety = false
	return m


func _roof_tv() -> float:
	return ROOF_TN / cos(atan(SLOPE))


func _roof_under(z: float) -> float:
	return RIDGE_TOP - SLOPE * absf(z) - _roof_tv()


func _floor() -> void:
	add_box(Vector3(0, FLOOR_Y * 0.5, 0), Vector3(WIDTH - 0.02, FLOOR_Y, DEPTH - 0.02), "wood_plank", Color.WHITE, Basis.IDENTITY, ["ny"])


func _posts() -> void:
	var back_x: Array[float] = [-PX, -PX / 3.0, PX / 3.0, PX]
	for x in back_x:
		_prism_post(x, -PZ, FLOOR_Y, EAVE_Y, POST * 0.5, 0.035)
	for sx in [-1.0, 1.0]:
		var xx: float = sx * PX
		_prism_post(xx, PZ, FLOOR_Y, EAVE_Y, POST * 0.5, 0.035)


func _plates() -> void:
	for sz in [1.0, -1.0]:
		var z: float = sz * PZ
		add_box(Vector3(0, EAVE_Y + FRONT_PLATE_H * 0.5, z), Vector3(WIDTH + 0.12, FRONT_PLATE_H, 0.26), "rough_beam")
	for sx in [-1.0, 1.0]:
		var x: float = sx * PX
		add_box(Vector3(x, EAVE_Y - 0.01 + SIDE_PLATE_H * 0.5, 0.0), Vector3(0.24, SIDE_PLATE_H, DEPTH + 0.1), "rough_beam")


func _back_wall() -> void:
	var xs: Array[float] = [-PX, -PX / 3.0, PX / 3.0, PX]
	for i in 3:
		var xa: float = xs[i]
		var xb: float = xs[i + 1]
		var cx := (xa + xb) * 0.5
		var wx := xb - xa
		_wallbox(Vector3(cx, (FLOOR_Y + DIV_Y) * 0.5, -PZ), Vector3(wx, DIV_Y - FLOOR_Y, WALL_T), "wood_plank")
		_wallbox(Vector3(cx, (DIV_Y + EAVE_Y) * 0.5, -PZ), Vector3(wx, EAVE_Y - DIV_Y, WALL_T), "rough_beam")
	add_box(Vector3(0, DIV_Y, -PZ - 0.035), Vector3(PX * 2.0, 0.14, 0.15), "rough_beam")


func _left_wall() -> void:
	var x := -PX
	_wallbox(Vector3(x, (FLOOR_Y + DIV_Y) * 0.5, 0), Vector3(WALL_T, DIV_Y - FLOOR_Y, PZ * 2.0), "wood_plank")
	_wallbox(Vector3(x, (DIV_Y + EAVE_Y) * 0.5, 0), Vector3(WALL_T, EAVE_Y - DIV_Y, PZ * 2.0), "rough_beam")
	add_box(Vector3(x - 0.035, DIV_Y, 0), Vector3(0.15, 0.14, PZ * 2.0), "rough_beam")
	add_box(Vector3(x - 0.03, (FLOOR_Y + DIV_Y) * 0.5, 0), Vector3(0.08, DIV_Y - FLOOR_Y, 0.12), "rough_beam")


func _right_wall() -> void:
	var x := PX
	var zf_edge := WIN_ZC + WIN_Z * 0.5
	var zb_edge := WIN_ZC - WIN_Z * 0.5

	_wallbox(Vector3(x, (FLOOR_Y + WIN_Y0) * 0.5, 0), Vector3(WALL_T, WIN_Y0 - FLOOR_Y, PZ * 2.0), "wood_plank")
	_wallbox(Vector3(x, (WIN_Y1 + EAVE_Y) * 0.5, 0), Vector3(WALL_T, EAVE_Y - WIN_Y1, PZ * 2.0), "rough_beam")

	var seg_front := PZ - zf_edge
	if seg_front > 0.02:
		var zc_front := (zf_edge + PZ) * 0.5
		_wallbox(Vector3(x, (WIN_Y0 + WIN_Y1) * 0.5, zc_front), Vector3(WALL_T, WIN_Y1 - WIN_Y0, seg_front), "wood_plank")
	var seg_back := zb_edge - (-PZ)
	if seg_back > 0.02:
		var zc_back := (-PZ + zb_edge) * 0.5
		_wallbox(Vector3(x, (WIN_Y0 + WIN_Y1) * 0.5, zc_back), Vector3(WALL_T, WIN_Y1 - WIN_Y0, seg_back), "wood_plank")

	add_box(Vector3(x + 0.06, WIN_Y0 - 0.03, WIN_ZC), Vector3(0.24, 0.14, WIN_Z + 0.44), "rough_beam")
	add_box(Vector3(x - 0.04, WIN_Y0 + 0.02, WIN_ZC), Vector3(0.12, 0.07, WIN_Z + 0.10), "wood_plank")
	add_box(Vector3(x + 0.06, WIN_Y1 + 0.07, WIN_ZC), Vector3(0.24, 0.16, WIN_Z + 0.52), "rough_beam")
	for sz in [-1.0, 1.0]:
		var zj: float = WIN_ZC + sz * (WIN_Z * 0.5 + 0.06)
		add_box(Vector3(x + 0.05, (WIN_Y0 + WIN_Y1) * 0.5, zj), Vector3(0.20, WIN_Y1 - WIN_Y0 + 0.08, 0.14), "rough_beam")


func _gables() -> void:
	var gb := EAVE_Y - 0.01 + SIDE_PLATE_H - 0.01
	var zg := PZ - POST * 0.5
	var yz := _roof_under(zg) + 0.04
	var apex := RIDGE_TOP - _roof_tv() + 0.03
	var prof: Array[Vector2] = [Vector2(-zg, gb), Vector2(-zg, yz), Vector2(0, apex), Vector2(zg, yz), Vector2(zg, gb)]
	for sx in [-1.0, 1.0]:
		var xg: float = sx * PX
		_extrude_x(prof, xg - 0.05, xg + 0.05, "wood_plank")
		var xo: float = sx * (PX + 0.05 + 0.035)
		var nrm := Vector3(sx, 0, 0)
		var kp_bot := EAVE_Y + SIDE_PLATE_H - 0.01
		var kp_top := 3.92
		add_box(Vector3(xo, (kp_bot + kp_top) * 0.5, 0), Vector3(0.08, kp_top - kp_bot, 0.18), "rough_beam")
		for sz in [-1.0, 1.0]:
			var z_end: float = sz * 0.98
			var y_end: float = _roof_under(absf(z_end)) + 0.06
			add_beam(Vector3(xo, kp_bot + 0.22, 0), Vector3(xo, y_end, z_end), 0.13, 0.08, nrm, "rough_beam")


func _braces() -> void:
	for sx in [-1.0, 1.0]:
		var x0: float = sx * (PX - 0.1)
		var dirx: float = -sx
		_knee(x0, dirx, PZ, 0.12)
	var back_x: Array[float] = [-PX, -PX / 3.0, PX / 3.0, PX]
	var zb := -PZ - WALL_T * 0.5 - 0.05
	for i in back_x.size():
		var bx: float = back_x[i]
		if i < back_x.size() - 1:
			_knee(bx, 1.0, zb, 0.10)
		if i > 0:
			_knee(bx, -1.0, zb, 0.10)
	for i in 3:
		var xa: float = back_x[i]
		var xb: float = back_x[i + 1]
		var xm := (xa + xb) * 0.5
		add_beam(Vector3(xa + 0.16, DIV_Y + 0.18, zb), Vector3(xm - 0.08, EAVE_Y + 0.05, zb), 0.11, 0.07, Vector3.BACK, "rough_beam")
		add_beam(Vector3(xb - 0.16, DIV_Y + 0.18, zb), Vector3(xm + 0.08, EAVE_Y + 0.05, zb), 0.11, 0.07, Vector3.BACK, "rough_beam")


func _knee(x0: float, dirx: float, z: float, thick: float) -> void:
	var p0 := Vector3(x0, EAVE_Y - 0.8, z)
	var p1 := Vector3(x0 + dirx * 0.85, EAVE_Y + 0.03, z)
	var corner := Vector3(x0, EAVE_Y + 0.03, z)
	var ctrl := corner.lerp((p0 + p1) * 0.5, 0.45)
	var steps := 5
	var prev := p0
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		var q := p0 * ((1.0 - t) * (1.0 - t)) + ctrl * (2.0 * (1.0 - t) * t) + p1 * (t * t)
		var d := (q - prev).normalized()
		add_beam(prev - d * 0.03, q + d * 0.03, 0.13, thick, Vector3.BACK, "rough_beam")
		prev = q


func _roof() -> void:
	var th := atan(SLOPE)
	var c := cos(th)
	var s := sin(th)
	var length := ROOF_RZ / c
	var start := Vector3(0, RIDGE_TOP, 0)
	for sz in [1.0, -1.0]:
		var sgn: float = sz
		var dir := Vector3(0, -s, sgn * c)
		var nrm := Vector3(0, c, sgn * s)
		var center := start + dir * (length * 0.5) - nrm * (ROOF_TN * 0.5)
		var bas := Basis(Vector3.RIGHT, sgn * th)
		var w := ROOF_RX * 2.0 / float(ROOF_TILES_X)
		for i in ROOF_TILES_X:
			var skip: Array = []
			if i > 0:
				skip.append("nx")
			if i < ROOF_TILES_X - 1:
				skip.append("px")
			var x := -ROOF_RX + w * (float(i) + 0.5)
			add_box(Vector3(x, center.y, center.z), Vector3(w, ROOF_TN, length), "shingle", Color.WHITE, bas, skip, true)
		var endmid := start + dir * length - nrm * (ROOF_TN * 0.5)
		add_box(endmid - dir * 0.03, Vector3(ROOF_RX * 2.0 + 0.1, ROOF_TN + 0.1, 0.1), "rough_beam", Color.WHITE, bas)
		for sx in [-1.0, 1.0]:
			var xr: float = sx * ROOF_RX
			add_box(Vector3(xr, center.y, center.z), Vector3(0.08, ROOF_TN + 0.1, length + 0.04), "rough_beam", Color.WHITE, bas)
	add_box(Vector3(0, RIDGE_TOP - 0.06, 0), Vector3(ROOF_RX * 2.0 + 0.1, 0.2, 0.22), "rough_beam")


func _chimney() -> void:
	add_box(Vector3(CHIM_X, (CHIM_Y0 + CHIM_TOP) * 0.5, CHIM_Z), Vector3(CHIM_S, CHIM_TOP - CHIM_Y0, CHIM_S), "stone", Color.WHITE, Basis.IDENTITY, ["ny"], false, true)
	add_box(Vector3(CHIM_X, CHIM_TOP + 0.03, CHIM_Z), Vector3(CHIM_S + 0.14, 0.12, CHIM_S + 0.14), "stone", Color.WHITE, Basis.IDENTITY, ["ny"], false, true)


func _sign() -> void:
	var zf := PZ + 0.16
	add_box(Vector3(0, EAVE_Y - 0.14 - 0.27, zf + 0.04), Vector3(1.38, 0.54, 0.08), "sign", Color.WHITE, Basis.IDENTITY, [], false, true)
	add_box(Vector3(0, EAVE_Y - 0.14 - 0.01, zf + 0.04), Vector3(1.46, 0.05, 0.11), "rough_beam")
	add_box(Vector3(0, EAVE_Y - 0.14 - 0.53, zf + 0.04), Vector3(1.46, 0.05, 0.11), "rough_beam")
	for sx in [-1.0, 1.0]:
		var hx: float = sx * 0.46
		add_box(Vector3(hx, EAVE_Y - 0.03, zf), Vector3(0.06, 0.16, 0.14), "rough_beam")
		add_box(Vector3(hx, EAVE_Y - 0.12, zf + 0.06), Vector3(0.04, 0.12, 0.04), "rough_beam")
	add_box(Vector3(0, EAVE_Y - 0.14 - 0.15, zf + 0.095), Vector3(0.24, 0.10, 0.03), "stone")
	add_beam(Vector3(0.02, EAVE_Y - 0.14 - 0.12, zf + 0.095), Vector3(0.10, EAVE_Y - 0.14 - 0.02, zf + 0.095), 0.04, 0.03, Vector3.BACK, "stone")


# ======================= interior furniture & big props =======================
func _interior_furniture() -> void:
	_counter_desk()
	_side_shelf()
	_tall_shelf()
	_low_cabinet()
	_fireplace_cauldron()


## Meja/kounter display di kiri depan, menghadap DEPAN (+Z)
func _counter_desk() -> void:
	var cx := -1.05
	var cz := 0.58
	add_box(Vector3(cx, FLOOR_Y + 0.42, cz), Vector3(1.32, 0.84, 0.66), "wood_plank", Color.WHITE, Basis.IDENTITY, [], true, true)
	add_box(Vector3(cx, FLOOR_Y + 0.80, cz + 0.35), Vector3(1.40, 0.08, 0.10), "rough_beam")
	add_box(Vector3(cx, FLOOR_Y + 0.08, cz + 0.35), Vector3(1.36, 0.08, 0.08), "rough_beam")
	for sx in [-1.0, 1.0]:
		add_box(Vector3(cx + sx * 0.60, FLOOR_Y + 0.45, cz + 0.35), Vector3(0.09, 0.72, 0.08), "rough_beam")
	# riser/rak kecil di atas kounter bagian belakang
	add_box(Vector3(cx, FLOOR_Y + 1.08, cz - 0.18), Vector3(1.02, 0.44, 0.18), "wood_plank", Color.WHITE, Basis.IDENTITY, [], true, true)
	add_box(Vector3(cx, FLOOR_Y + 1.31, cz - 0.18), Vector3(1.10, 0.06, 0.24), "rough_beam")
	# buku besar terbuka + 3 botol besar di riser
	add_box(Vector3(cx + 0.14, FLOOR_Y + 0.88, cz + 0.12), Vector3(0.36, 0.05, 0.24), "sign")
	add_box(Vector3(cx - 0.36, FLOOR_Y + 0.96, cz + 0.14), Vector3(0.14, 0.18, 0.14), "curb", Color(0.8, 0.9, 1.0))
	add_box(Vector3(cx - 0.08, FLOOR_Y + 0.98, cz - 0.04), Vector3(0.13, 0.22, 0.13), "sign", Color(0.9, 0.7, 0.9))
	for i in 3:
		var bx := cx - 0.32 + float(i) * 0.32
		add_box(Vector3(bx, FLOOR_Y + 1.46, cz - 0.18), Vector3(0.14, 0.24, 0.14), "stone" if i == 0 else ("sign" if i == 1 else "curb"), Color(0.85, 0.9, 1.0) if i == 2 else Color.WHITE)
	# 2 bangku bundar di depan kounter
	for sx in [-0.26, 0.26]:
		_oct_prism(cx + sx, cz + 0.78, FLOOR_Y, FLOOR_Y + 0.42, 0.12, 0.14, "wood_plank", Color.WHITE, 8, false, true)
	# ember/keranjang kayu besar di sisi kiri kounter
	_oct_prism(cx - 0.88, cz + 0.45, FLOOR_Y, FLOOR_Y + 0.38, 0.16, 0.20, "wood_plank", Color.WHITE, 8, true, false)


## Rak samping kiri di dinding kiri, menghadap +X
func _side_shelf() -> void:
	var sx := -1.82
	var sz := -0.48
	var w := 0.32
	var d := 0.85
	var h := 1.62
	var y0 := FLOOR_Y
	for i in 4:
		var sy := y0 + 0.32 + float(i) * 0.38
		add_box(Vector3(sx + 0.02, sy, sz), Vector3(w, 0.05, d), "rough_beam")
		for j in 3:
			var bz := sz - 0.26 + float(j) * 0.26
			add_box(Vector3(sx + 0.04, sy + 0.14, bz), Vector3(0.13, 0.22, 0.13), "curb" if j == 1 else "sign", Color(0.85, 0.92, 1.0))
	add_box(Vector3(sx - w * 0.4, y0 + h * 0.5, sz), Vector3(0.05, h, d), "wood_plank", Color.WHITE, Basis.IDENTITY, [], true, true)


## Lemari rak tinggi di dinding belakang kiri-tengah
func _tall_shelf() -> void:
	var cx := -0.52
	var cz := -1.42
	var w := 1.10
	var d := 0.34
	var h := 1.82
	var y0 := FLOOR_Y
	for sx in [-1.0, 1.0]:
		add_box(Vector3(cx + sx * (w * 0.5 - 0.035), y0 + h * 0.5, cz), Vector3(0.07, h, d), "rough_beam")
	add_box(Vector3(cx, y0 + h, cz), Vector3(w, 0.07, d + 0.04), "rough_beam")
	add_box(Vector3(cx, y0 + 0.04, cz), Vector3(w, 0.08, d), "rough_beam")
	add_box(Vector3(cx, y0 + h * 0.5, cz - d * 0.5 + 0.02), Vector3(w - 0.06, h - 0.1, 0.04), "wood_plank", Color.WHITE, Basis.IDENTITY, [], true, true)
	# kabinet bawah
	add_box(Vector3(cx, y0 + 0.34, cz + 0.01), Vector3(w - 0.08, 0.56, 0.05), "wood_plank", Color.WHITE, Basis.IDENTITY, [], true, true)
	add_box(Vector3(cx, y0 + 0.34, cz + 0.05), Vector3(0.05, 0.50, 0.03), "rough_beam")
	# 4 rak
	for i in 4:
		var sy := y0 + 0.68 + float(i) * 0.30
		add_box(Vector3(cx, sy, cz + 0.01), Vector3(w - 0.10, 0.05, d - 0.05), "rough_beam")
		for j in 4:
			var bx := cx - 0.36 + float(j) * 0.24
			var bh := 0.16 + 0.04 * float((i + j) % 2)
			var cell := "sign" if (i + j) % 3 == 0 else ("curb" if (i + j) % 3 == 1 else "stone")
			var tint := Color(0.85, 0.92, 1.0) if (i + j) % 2 == 0 else Color(0.95, 0.82, 0.9)
			add_box(Vector3(bx, sy + 0.025 + bh * 0.5, cz + 0.06), Vector3(0.12, bh, 0.12), cell, tint)


## Lemari pendek/dresser di dinding belakang tengah + peti kecil di kanannya
func _low_cabinet() -> void:
	var cx := 0.22
	var cz := -1.44
	var w := 0.74
	var d := 0.32
	var h := 0.92
	var y0 := FLOOR_Y
	add_box(Vector3(cx, y0 + h * 0.5, cz), Vector3(w, h, d), "wood_plank", Color.WHITE, Basis.IDENTITY, [], true, true)
	add_box(Vector3(cx, y0 + h + 0.025, cz + 0.01), Vector3(w + 0.08, 0.06, d + 0.06), "rough_beam")
	add_box(Vector3(cx, y0 + 0.45, cz + d * 0.5), Vector3(0.04, 0.62, 0.03), "rough_beam")
	for sx in [-1.0, 1.0]:
		add_box(Vector3(cx + sx * 0.08, y0 + 0.48, cz + d * 0.5 + 0.025), Vector3(0.04, 0.10, 0.03), "rough_beam")
	add_box(Vector3(cx - 0.20, y0 + h + 0.18, cz), Vector3(0.15, 0.26, 0.15), "curb", Color(0.85, 0.92, 1.0))
	add_box(Vector3(cx, y0 + h + 0.16, cz), Vector3(0.14, 0.22, 0.14), "sign", Color(0.95, 0.8, 0.9))
	add_box(Vector3(cx + 0.20, y0 + h + 0.15, cz), Vector3(0.13, 0.20, 0.13), "stone")
	# peti kayu kecil di antara lemari & tungku
	add_box(Vector3(0.68, y0 + 0.23, -1.38), Vector3(0.24, 0.46, 0.24), "wood_plank", Color.WHITE, Basis.IDENTITY, ["ny"], true, true)


## Tungku perapian batu + kuali besar MENGHADAP DEPAN (+Z) di sudut belakang-kanan
func _fireplace_cauldron() -> void:
	var fx := 1.30
	var fz := -1.14
	# 1. Pondasi/hearth batu
	add_box(Vector3(fx, FLOOR_Y + 0.09, fz + 0.04), Vector3(1.00, 0.18, 0.68), "stone", Color.WHITE, Basis.IDENTITY, ["ny"], false, true)
	# 2. Dua pilar batu kiri-kanan bukaan api (menghadap +Z)
	for sx in [-1.0, 1.0]:
		add_box(Vector3(fx + sx * 0.39, FLOOR_Y + 0.90, fz + 0.04), Vector3(0.22, 1.44, 0.58), "stone", Color.WHITE, Basis.IDENTITY, [], false, true)
	# 3. Dinding belakang firebox (gelap/soot)
	add_box(Vector3(fx, FLOOR_Y + 0.90, fz - 0.22), Vector3(0.86, 1.44, 0.14), "stone", Color(0.26, 0.24, 0.23), Basis.IDENTITY, [], false, true)
	# 4. Lintel / arch atas + mantel batu menonjol ke depan (+Z)
	add_box(Vector3(fx, FLOOR_Y + 1.64, fz + 0.04), Vector3(1.00, 0.26, 0.64), "stone", Color.WHITE, Basis.IDENTITY, [], false, true)
	add_box(Vector3(fx, FLOOR_Y + 1.80, fz + 0.10), Vector3(1.10, 0.10, 0.76), "stone", Color.WHITE, Basis.IDENTITY, [], false, false)
	# 5. Cerobong dalam naik ke atap menuju cerobong luar (CHIM_X, CHIM_Z)
	add_box(Vector3(fx, 2.55, fz - 0.02), Vector3(0.64, 1.60, 0.58), "stone", Color.WHITE, Basis.IDENTITY, [], false, true)
	# 6. Kayu bakar & bara api di dalam firebox
	add_box(Vector3(fx, FLOOR_Y + 0.26, fz + 0.08), Vector3(0.46, 0.10, 0.36), "rough_beam", Color(1.0, 0.45, 0.20))
	# 7. Kuali besi besar + isi ramuan hijau (menghadap depan)
	var cz_pot := fz + 0.12
	_oct_prism(fx, cz_pot, FLOOR_Y + 0.32, FLOOR_Y + 0.76, 0.22, 0.34, "stone", Color(0.20, 0.20, 0.22), 8, true, true)
	_oct_prism(fx, cz_pot, FLOOR_Y + 0.76, FLOOR_Y + 0.82, 0.37, 0.37, "stone", Color(0.15, 0.15, 0.17), 8, true, true)
	_oct_prism(fx, cz_pot, FLOOR_Y + 0.78, FLOOR_Y + 0.81, 0.28, 0.28, "curb", Color(0.35, 1.0, 0.55), 8, false, true)


# ======================= exterior big props =======================
func _exterior_big_props() -> void:
	_barrel_and_logs()
	_planters()
	_lanterns()
	_aframe_sign_and_front_barrel()


func _barrel_and_logs() -> void:
	var bx := 1.92
	var bz := -1.92
	_oct_prism(bx, bz, GROUND_Y, GROUND_Y + 0.32, 0.20, 0.24, "wood_plank", Color.WHITE, 8, true, false)
	_oct_prism(bx, bz, GROUND_Y + 0.32, GROUND_Y + 0.64, 0.24, 0.20, "wood_plank", Color.WHITE, 8, false, true)
	_oct_prism(bx, bz, GROUND_Y + 0.12, GROUND_Y + 0.17, 0.225, 0.235, "stone", Color(0.35, 0.35, 0.35), 8, false, false)
	_oct_prism(bx, bz, GROUND_Y + 0.48, GROUND_Y + 0.53, 0.235, 0.225, "stone", Color(0.35, 0.35, 0.35), 8, false, false)
	var lx := 1.92
	var lz := -1.30
	var levels := [3, 2, 1]
	for row in levels.size():
		var n: int = levels[row]
		for i in n:
			var ox := (float(i) - float(n - 1) * 0.5) * 0.20
			var oy := GROUND_Y + 0.11 + float(row) * 0.17
			_log_x(Vector3(lx + ox, oy, lz), 0.58, 0.09, "wood_plank")


func _planters() -> void:
	var p1 := Vector3(-2.02, GROUND_Y, 1.92)
	var p2 := Vector3(-2.50, GROUND_Y, 2.06)
	for p in [p1, p2]:
		add_box(p + Vector3(0, 0.18, 0), Vector3(0.52, 0.36, 0.42), "wood_plank", Color.WHITE, Basis.IDENTITY, ["ny"], true, true)
		add_box(p + Vector3(0, 0.36, 0), Vector3(0.58, 0.06, 0.48), "rough_beam")
		add_box(p + Vector3(0, 0.64, 0), Vector3(0.34, 0.48, 0.30), "curb", Color(0.72, 0.62, 0.88))
		add_box(p + Vector3(-0.10, 0.92, 0.04), Vector3(0.12, 0.34, 0.12), "curb", Color(0.78, 0.68, 0.92))
		add_box(p + Vector3(0.12, 0.86, -0.03), Vector3(0.11, 0.28, 0.11), "curb", Color(0.70, 0.60, 0.86))


func _lanterns() -> void:
	for sz in [1.0, -1.0]:
		for sx in [-1.0, 1.0]:
			var z: float = sz * PZ
			var x: float = sx * PX
			var dirz: float = sz
			add_box(Vector3(x, EAVE_Y - 0.38, z + dirz * 0.16), Vector3(0.06, 0.06, 0.26), "rough_beam")
			add_box(Vector3(x, EAVE_Y - 0.56, z + dirz * 0.27), Vector3(0.15, 0.20, 0.15), "stone", Color(1.0, 0.86, 0.52))
			add_box(Vector3(x, EAVE_Y - 0.44, z + dirz * 0.27), Vector3(0.19, 0.05, 0.19), "rough_beam")
			add_box(Vector3(x, EAVE_Y - 0.68, z + dirz * 0.27), Vector3(0.17, 0.04, 0.17), "rough_beam")


func _aframe_sign_and_front_barrel() -> void:
	var sx := 0.95
	var sz := 2.02
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(-12.0))
	add_box(Vector3(sx, GROUND_Y + 0.38, sz), Vector3(0.52, 0.64, 0.06), "sign", Color(0.22, 0.20, 0.18), tilt, [], false, true)
	add_box(Vector3(sx, GROUND_Y + 0.71, sz - 0.05), Vector3(0.58, 0.06, 0.10), "rough_beam", Color.WHITE, tilt)
	add_box(Vector3(sx, GROUND_Y + 0.06, sz + 0.06), Vector3(0.58, 0.06, 0.10), "rough_beam", Color.WHITE, tilt)
	var tilt2 := Basis(Vector3.RIGHT, deg_to_rad(18.0))
	add_box(Vector3(sx, GROUND_Y + 0.34, sz - 0.16), Vector3(0.48, 0.58, 0.05), "rough_beam", Color.WHITE, tilt2)
	var bx := 1.52
	var bz := 1.88
	_oct_prism(bx, bz, GROUND_Y, GROUND_Y + 0.48, 0.18, 0.21, "wood_plank", Color.WHITE, 8, true, false)
	add_box(Vector3(bx - 0.05, GROUND_Y + 0.58, bz), Vector3(0.11, 0.22, 0.11), "curb", Color(0.85, 0.9, 1.0))
	add_box(Vector3(bx + 0.08, GROUND_Y + 0.55, bz + 0.02), Vector3(0.10, 0.18, 0.10), "sign", Color(0.95, 0.8, 0.9))


# ======================= plot =======================
func _build_plot() -> ArrayMesh:
	_begin()
	_variety = false
	add_box(Vector3(0, (GROUND_Y - 0.2) * 0.5, PLOT_CZ), Vector3(PLOT_W - 0.04, GROUND_Y + 0.2, PLOT_D - 0.04), "dirt", Color.WHITE, Basis.IDENTITY, ["ny"])
	var n_x := int(round(PLOT_W / CURB_BLOCK))
	var bw := PLOT_W / float(n_x)
	for sz in [-1.0, 1.0]:
		var z: float = PLOT_CZ + sz * (PLOT_D * 0.5 - CURB_W * 0.5)
		for i in n_x:
			var x := -PLOT_W * 0.5 + bw * (float(i) + 0.5)
			_curb_block(x, z, bw - 0.03, CURB_W)
	var inner := PLOT_D - CURB_W * 2.0
	var n_z := int(round(inner / CURB_BLOCK))
	var bl := inner / float(n_z)
	for sx in [-1.0, 1.0]:
		var x2: float = sx * (PLOT_W * 0.5 - CURB_W * 0.5)
		for i in n_z:
			var z2 := PLOT_CZ - inner * 0.5 + bl * (float(i) + 0.5)
			_curb_block(x2, z2, CURB_W, bl - 0.03)
	var z_start := HD
	var z_end := PLOT_CZ + PLOT_D * 0.5 - CURB_W + 0.05
	add_box(Vector3(0, GROUND_Y + 0.01, (z_start + z_end) * 0.5), Vector3(PATH_W, 0.04, z_end - z_start), "cobble", Color.WHITE, Basis.IDENTITY, ["ny", "nz"])
	return _finish()


func _curb_block(x: float, z: float, sx: float, sz: float) -> void:
	var top := CURB_TOP + _rng.randf_range(-0.012, 0.012)
	var k := _vary(0.08)
	add_box(Vector3(x, (top - 0.1) * 0.5, z), Vector3(sx, top + 0.1, sz), "curb", Color(k, k, k), Basis.IDENTITY, ["ny"])


# ======================= helper geometri =======================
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


func _wallbox(center: Vector3, size: Vector3, cell: String, skip: Array = []) -> void:
	add_box(center, size, cell, Color.WHITE, Basis.IDENTITY, skip, false, true)


func _prism_post(cx: float, cz: float, y0: float, y1: float, half: float, ch: float) -> void:
	var prof: Array[Vector2] = [Vector2(half - ch, half), Vector2(-half + ch, half), Vector2(-half, half - ch), Vector2(-half, -half + ch), Vector2(-half + ch, -half), Vector2(half - ch, -half), Vector2(half, -half + ch), Vector2(half, half - ch)]
	var ref := Vector3(cx, (y0 + y1) * 0.5, cz)
	var cell := _pick("rough_beam")
	for i in 8:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[(i + 1) % 8]
		_face([Vector3(cx + a.x, y0, cz + a.y), Vector3(cx + b.x, y0, cz + b.y), Vector3(cx + b.x, y1, cz + b.y), Vector3(cx + a.x, y1, cz + a.y)], ref, cell)


func _oct_prism(cx: float, cz: float, y0: float, y1: float, r0: float, r1: float, cell: String, col: Color, sides: int = 8, cap_bot: bool = true, cap_top: bool = true, basis := Basis.IDENTITY) -> void:
	cell = _pick(cell)
	var base := Vector3(cx, 0, cz)
	var ref := Vector3(cx, (y0 + y1) * 0.5, cz)
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in sides:
		var a := TAU * float(i) / float(sides)
		bot.append(base + basis * Vector3(cos(a) * r0, y0, sin(a) * r0))
		top.append(base + basis * Vector3(cos(a) * r1, y1, sin(a) * r1))
	for i in sides:
		var j := (i + 1) % sides
		_face([bot[i], bot[j], top[j], top[i]], ref, cell, col)
	var au := basis * Vector3.RIGHT
	var av := basis * Vector3.BACK
	if cap_bot:
		_poly(bot, ref, cell, col, au, av)
	if cap_top:
		_poly(top, ref, cell, col, au, av)


func _log_x(center: Vector3, length: float, radius: float, cell: String) -> void:
	cell = _pick(cell)
	var hx := length * 0.5
	var prof: Array[Vector2] = []
	var sides := 6
	for i in sides:
		var a := TAU * float(i) / float(sides)
		prof.append(Vector2(cos(a) * radius, sin(a) * radius))
	var ref := center
	var c0: Array[Vector3] = []
	var c1: Array[Vector3] = []
	for p in prof:
		c0.append(Vector3(center.x - hx, center.y + p.y, center.z + p.x))
		c1.append(Vector3(center.x + hx, center.y + p.y, center.z + p.x))
	_poly(c0, ref, cell, Color.WHITE, Vector3(0, 0, 1), Vector3(0, 1, 0))
	_poly(c1, ref, cell, Color.WHITE, Vector3(0, 0, 1), Vector3(0, 1, 0))
	for i in sides:
		var j := (i + 1) % sides
		_face([c0[i], c0[j], c1[j], c1[i]], ref, cell)


func _extrude_x(prof: Array[Vector2], x0: float, x1: float, cell: String, col := Color.WHITE) -> void:
	cell = _pick(cell)
	var n := prof.size()
	var c0: Array = []
	var c1: Array = []
	var cy := 0.0
	var cz := 0.0
	for p in prof:
		c0.append(Vector3(x0, p.y, p.x))
		c1.append(Vector3(x1, p.y, p.x))
		cy += p.y
		cz += p.x
	var ref := Vector3((x0 + x1) * 0.5, cy / float(n), cz / float(n))
	_poly(c0, ref, cell, col, Vector3(0, 0, 1), Vector3(0, 1, 0))
	_poly(c1, ref, cell, col, Vector3(0, 0, 1), Vector3(0, 1, 0))
	for i in n:
		var j := (i + 1) % n
		var au: Vector3 = (c0[j] - c0[i]).normalized()
		_poly([c0[i], c0[j], c1[j], c1[i]], ref, cell, col, au, Vector3.RIGHT)


func _poly(pts_in: Array, ref: Vector3, cell: String, col: Color, au: Vector3, av: Vector3) -> void:
	var pts: Array = pts_in.duplicate()
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	var nn := Vector3.ZERO
	for i in pts.size():
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % pts.size()]
		nn += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	nn = nn.normalized()
	if nn.dot(c - ref) < 0.0:
		pts.reverse()
		nn = -nn
	var umin := INF
	var umax := -INF
	var vmin := INF
	var vmax := -INF
	for p in pts:
		var u: float = (p as Vector3).dot(au)
		var v: float = (p as Vector3).dot(av)
		umin = minf(umin, u)
		umax = maxf(umax, u)
		vmin = minf(vmin, v)
		vmax = maxf(vmax, v)
	var du := maxf(umax - umin, 0.0001)
	var dv := maxf(vmax - vmin, 0.0001)
	var uvs: Array[Vector2] = []
	for p in pts:
		var u2: float = (p as Vector3).dot(au)
		var v2: float = (p as Vector3).dot(av)
		uvs.append(Vector2(0.05 + 0.9 * (u2 - umin) / du, 0.95 - 0.9 * (v2 - vmin) / dv))
	var r := _cell_rect(cell)
	for i in range(1, pts.size() - 1):
		for k in [0, i + 1, i]:
			_vert(pts[k], nn, r.position + r.size * uvs[k], cell, col)


func _face(pts_in: Array, ref: Vector3, cell: String, col := Color.WHITE, turn := false) -> void:
	var pts: Array = pts_in.duplicate()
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
		pts.reverse()
	_quad(pts[0], pts[1], pts[2], pts[3], cell, col, turn)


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


func _cell_rect(cell: String) -> Rect2:
	var c: Vector2i = CELLS[cell]
	var o := Vector2(c) * CELL_PX + Vector2(UV_INSET_PX, UV_INSET_PX)
	var s := Vector2(CELL_PX, CELL_PX) - Vector2(UV_INSET_PX, UV_INSET_PX) * 2.0
	return Rect2(o / ATLAS_SIZE, s / ATLAS_SIZE)


func _shade(base: Color, p: Vector3, cell: String) -> Color:
	var c := base
	if not USE_ATLAS:
		c *= CELL_TINT[cell]
	var k := 1.0
	if cell != "dirt" and cell != "cobble":
		k = lerpf(0.68, 1.0, clampf(p.y / 0.9, 0.0, 1.0))
	if absf(p.x) < HW - 0.1 and absf(p.z) < HD - 0.1 and p.y < EAVE_Y:
		k *= 0.92
	return Color(c.r * k, c.g * k, c.b * k, 1.0)


func _vert(p: Vector3, n: Vector3, uv: Vector2, cell: String, col: Color) -> void:
	_st.set_normal(n)
	_st.set_color(_shade(col, p, cell))
	_st.set_uv(uv)
	_st.add_vertex(p)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cell: String, col := Color.WHITE, turn := false, wall := false) -> void:
	var n := (b - a).cross(d - a).normalized()
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var r := _cell_rect(cell)
	var uvs: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var e1 := b - a
	var e2 := d - a
	var rot: bool
	if wall and maxf(absf(e1.y), absf(e2.y)) > 0.01:
		rot = absf(e1.y) > absf(e2.y)
	else:
		rot = (e1.length() >= e2.length()) == turn
	if rot:
		uvs = [uvs[1], uvs[2], uvs[3], uvs[0]]
	var ps := [a, b, c, d]
	for i in [0, 2, 1, 0, 3, 2]:
		_vert(ps[i], n, r.position + r.size * uvs[i], cell, col)


const _FACES := {
	"pz": [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]],
	"nz": [[1, -1, -1], [-1, -1, -1], [-1, 1, -1], [1, 1, -1]],
	"px": [[1, -1, 1], [1, -1, -1], [1, 1, -1], [1, 1, 1]],
	"nx": [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
	"py": [[-1, 1, 1], [1, 1, 1], [1, 1, -1], [-1, 1, -1]],
	"ny": [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]],
}


func add_box(center: Vector3, size: Vector3, cell: String, col := Color.WHITE, basis := Basis.IDENTITY, skip: Array = [], turn := false, wall := false) -> void:
	cell = _pick(cell)
	var h := size * 0.5
	for f in _FACES:
		if f in skip:
			continue
		var s: Array = _FACES[f]
		var pts: Array[Vector3] = []
		for v in s:
			pts.append(center + basis * Vector3(v[0] * h.x, v[1] * h.y, v[2] * h.z))
		_quad(pts[0], pts[1], pts[2], pts[3], cell, col, turn, wall)


func add_beam(a: Vector3, b: Vector3, w: float, d: float, normal: Vector3, cell: String, col := Color.WHITE, skip: Array = [], turn := false) -> void:
	var z := (b - a).normalized()
	var y := (normal - z * normal.dot(z)).normalized()
	var x := y.cross(z)
	add_box((a + b) * 0.5, Vector3(w, d, a.distance_to(b)), cell, col, Basis(x, y, z), skip, turn)
