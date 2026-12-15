@tool
extends EditorScript
## Potion Shop builder, versi MESH POLOS: bentuk sama, tanpa warna vertex,
## tanpa atlas/tekstur, tanpa variasi kayu. Satu surface per mesh, siap diberi
## material di Fase 6.
## Buka di Script Editor, File > Run (Ctrl+Shift+X).
## Menulis dua mesh ke OUT_DIR:
##   potion_shop_body.res : rangka, dinding, gable, atap, cerobong, papan sign,
##                          kounter, rak tinggi, lemari pendek, perapian+kuali, planter, lentera
##   potion_shop_plot.res : tanah, batu pinggir (curb), jalan cobblestone
##
## Koordinat: X = lebar (kiri -, kanan +), Z = depan (+Z, sisi terbuka) ke belakang (-Z), Y = atas.
## Pivot = tengah footprint bangunan di permukaan tanah. Kedua mesh memakai pivot yang sama.
## UV: tiap sisi diberi UV 0..1 polos (placeholder). UV2 lightmap dibuat otomatis.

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
const DIV_Y := 0.95           # balok pembagi dinding belakang
const WIN_Y0 := 0.95          # jendela kanan: ambang bawah
const WIN_Y1 := 1.85          # jendela kanan: ambang atas
const WIN_Z := 1.35           # lebar bukaan jendela
const FRONT_PLATE_H := 0.36   # balok header depan / belakang
const SIDE_PLATE_H := 0.35    # tie beam sisi kiri / kanan (dasar gable)

# atap
const RIDGE_TOP := 4.25       # permukaan atas atap di punggung
const SLOPE := 0.78           # rise / run (sekitar 38 derajat)
const ROOF_TN := 0.12         # tebal papan atap (tegak lurus lereng)
const ROOF_RX := WIDTH * 0.5 + 0.28   # setengah panjang atap (overhang samping)
const ROOF_RZ := DEPTH * 0.5 + 0.55   # run horizontal dari ridge ke tepi
const ROOF_TILES_X := 3       # atap dipecah per kolom

# cerobong (lereng belakang, dekat ujung kanan)
const CHIM_X := 1.42
const CHIM_ZA := 0.85         # jarak ke belakang dari ridge
const CHIM_Z := -CHIM_ZA
const CHIM_S := 0.62
const CHIM_Y0 := 3.3
const CHIM_TOP := RIDGE_TOP - SLOPE * CHIM_ZA + 0.95

# plot dasar
const PLOT_W := 6.5
const PLOT_D := 5.5
const PLOT_CZ := 0.35         # pusat plot digeser ke depan
const CURB_W := 0.3
const CURB_TOP := 0.2
const CURB_BLOCK := 0.55
const PATH_W := 1.55

const GENERATE_UV2 := true
const LIGHTMAP_TEXEL := 0.25

# ---------------- turunan ----------------
const HW := WIDTH * 0.5
const HD := DEPTH * 0.5
const PX := HW - POST * 0.5   # pusat tiang (X)
const PZ := HD - POST * 0.5   # pusat tiang (Z)

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _bad_winding := 0


func _run() -> void:
	print(build_all())


func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_rng.seed = 808
	_bad_winding = 0
	var report := {}
	report["body_tris"] = _save(_build_body(), "potion_shop_body.res")
	report["plot_tris"] = _save(_build_plot(), "potion_shop_plot.res")
	report["bad_winding"] = _bad_winding
	return report


# ======================= bangunan =======================
func _build_body() -> ArrayMesh:
	_begin()
	_floor()
	_posts()
	_plates()
	_back_wall()
	_right_wall()
	_left_wall()
	_gables()
	_braces()
	_roof()
	_chimney()
	_sign()
	_interior_furniture()
	_exterior_big_props()
	return _finish()


func _roof_tv() -> float:
	return ROOF_TN / cos(atan(SLOPE))


func _roof_under(z: float) -> float:
	return RIDGE_TOP - SLOPE * absf(z) - _roof_tv()


func _floor() -> void:
	add_box(Vector3(0, FLOOR_Y * 0.5, 0), Vector3(WIDTH - 0.02, FLOOR_Y, DEPTH - 0.02), Basis.IDENTITY, ["ny"])


func _posts() -> void:
	var back_x: Array[float] = [-PX, -PX / 3.0, PX / 3.0, PX]   # 3 bay di belakang
	for x in back_x:
		_prism_post(x, -PZ, FLOOR_Y, EAVE_Y, POST * 0.5, 0.035)
	for sx in [-1.0, 1.0]:
		var xx: float = sx * PX
		_prism_post(xx, PZ, FLOOR_Y, EAVE_Y, POST * 0.5, 0.035)


func _plates() -> void:
	# header depan + belakang
	for sz in [1.0, -1.0]:
		var z: float = sz * PZ
		add_box(Vector3(0, EAVE_Y + FRONT_PLATE_H * 0.5, z), Vector3(WIDTH + 0.12, FRONT_PLATE_H, 0.26))
	# tie beam sisi (dasar gable)
	for sx in [-1.0, 1.0]:
		var x: float = sx * PX
		add_box(Vector3(x, EAVE_Y - 0.01 + SIDE_PLATE_H * 0.5, 0.0), Vector3(0.24, SIDE_PLATE_H, DEPTH + 0.1))


func _back_wall() -> void:
	var xs: Array[float] = [-PX, -PX / 3.0, PX / 3.0, PX]
	for i in 3:
		var xa: float = xs[i]
		var xb: float = xs[i + 1]
		var cx := (xa + xb) * 0.5
		var wx := xb - xa
		add_box(Vector3(cx, (FLOOR_Y + DIV_Y) * 0.5, -PZ), Vector3(wx, DIV_Y - FLOOR_Y, WALL_T))
		add_box(Vector3(cx, (DIV_Y + EAVE_Y) * 0.5, -PZ), Vector3(wx, EAVE_Y - DIV_Y, WALL_T))
	# balok pembagi menonjol keluar (belakang = -Z)
	add_box(Vector3(0, DIV_Y, -PZ - 0.035), Vector3(PX * 2.0, 0.14, 0.15))


func _right_wall() -> void:
	var x := PX
	var seg := PZ - WIN_Z * 0.5
	# bawah dan atas jendela
	add_box(Vector3(x, (FLOOR_Y + WIN_Y0) * 0.5, 0), Vector3(WALL_T, WIN_Y0 - FLOOR_Y, PZ * 2.0))
	add_box(Vector3(x, (WIN_Y1 + EAVE_Y) * 0.5, 0), Vector3(WALL_T, EAVE_Y - WIN_Y1, PZ * 2.0))
	# kiri-kanan jendela
	for sz in [-1.0, 1.0]:
		var zc: float = sz * (WIN_Z * 0.5 + seg * 0.5)
		add_box(Vector3(x, (WIN_Y0 + WIN_Y1) * 0.5, zc), Vector3(WALL_T, WIN_Y1 - WIN_Y0, seg))
	# bingkai jendela besar
	add_box(Vector3(x + 0.04, WIN_Y0 - 0.04, 0), Vector3(0.18, 0.12, WIN_Z + 0.45))
	add_box(Vector3(x + 0.04, WIN_Y1 + 0.07, 0), Vector3(0.18, 0.16, WIN_Z + 0.55))
	for sz in [-1.0, 1.0]:
		var zj: float = sz * (WIN_Z * 0.5 + 0.06)
		add_box(Vector3(x + 0.03, (WIN_Y0 + WIN_Y1) * 0.5, zj), Vector3(0.16, WIN_Y1 - WIN_Y0, 0.14))
	# ambang dalam / sill tebal
	add_box(Vector3(x - 0.04, WIN_Y0 + 0.01, 0), Vector3(0.12, 0.08, WIN_Z + 0.1))


## Dinding kiri (-X): tertutup polos, tanpa jendela, satu solid dari lantai sampai balok atas.
func _left_wall() -> void:
	add_box(Vector3(-PX, (FLOOR_Y + EAVE_Y) * 0.5, 0), Vector3(WALL_T, EAVE_Y - FLOOR_Y, PZ * 2.0))


func _gables() -> void:
	var gb := EAVE_Y - 0.01 + SIDE_PLATE_H - 0.01
	var zg := PZ - POST * 0.5
	var yz := _roof_under(zg) + 0.04
	var apex := RIDGE_TOP - _roof_tv() + 0.03
	var prof: Array[Vector2] = [Vector2(-zg, gb), Vector2(-zg, yz), Vector2(0, apex), Vector2(zg, yz), Vector2(zg, gb)]
	for sx in [-1.0, 1.0]:
		var xg: float = sx * PX
		_extrude_x(prof, xg - 0.05, xg + 0.05)
		# king post + 2 strut diagonal di sisi luar (truss gable)
		var xo: float = sx * (PX + 0.05 + 0.035)
		var nrm := Vector3(sx, 0, 0)
		var kp_top := 3.95
		add_box(Vector3(xo, (gb + kp_top) * 0.5, 0), Vector3(0.08, kp_top - gb, 0.18))
		for sz in [-1.0, 1.0]:
			var zs: float = sz * 0.95
			add_beam(Vector3(xo, 3.45, 0), Vector3(xo, 2.9, zs), 0.13, 0.08, nrm)


func _braces() -> void:
	# depan: knee brace melengkung di dua tiang depan
	for sx in [-1.0, 1.0]:
		var x0: float = sx * (PX - 0.1)
		var dirx: float = -sx
		_knee(x0, dirx, PZ, 0.12)
	# belakang: knee brace tiap tiang ke arah bay
	var back_x: Array[float] = [-PX, -PX / 3.0, PX / 3.0, PX]
	var zb := -PZ - WALL_T * 0.5 - 0.05
	for i in back_x.size():
		var bx: float = back_x[i]
		if i < back_x.size() - 1:
			_knee(bx, 1.0, zb, 0.10)
		if i > 0:
			_knee(bx, -1.0, zb, 0.10)
	# diagonal ganda di tengah tiap bay belakang
	for i in 3:
		var xa: float = back_x[i]
		var xb: float = back_x[i + 1]
		var xm := (xa + xb) * 0.5
		add_beam(Vector3(xa + 0.16, DIV_Y + 0.18, zb), Vector3(xm - 0.08, EAVE_Y + 0.05, zb), 0.11, 0.07, Vector3.BACK)
		add_beam(Vector3(xb - 0.16, DIV_Y + 0.18, zb), Vector3(xm + 0.08, EAVE_Y + 0.05, zb), 0.11, 0.07, Vector3.BACK)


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
		add_beam(prev - d * 0.03, q + d * 0.03, 0.13, thick, Vector3.BACK)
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
			add_box(Vector3(x, center.y, center.z), Vector3(w, ROOF_TN, length), bas, skip)
		# fascia di tepi bawah
		var endmid := start + dir * length - nrm * (ROOF_TN * 0.5)
		add_box(endmid - dir * 0.03, Vector3(ROOF_RX * 2.0 + 0.1, ROOF_TN + 0.1, 0.1), bas)
		# papan tepi (rake) di kiri-kanan
		for sx in [-1.0, 1.0]:
			var xr: float = sx * ROOF_RX
			add_box(Vector3(xr, center.y, center.z), Vector3(0.08, ROOF_TN + 0.1, length + 0.04), bas)
	# balok ridge
	add_box(Vector3(0, RIDGE_TOP - 0.06, 0), Vector3(ROOF_RX * 2.0 + 0.1, 0.2, 0.22))


func _chimney() -> void:
	add_box(Vector3(CHIM_X, (CHIM_Y0 + CHIM_TOP) * 0.5, CHIM_Z), Vector3(CHIM_S, CHIM_TOP - CHIM_Y0, CHIM_S), Basis.IDENTITY, ["ny"])
	add_box(Vector3(CHIM_X, CHIM_TOP + 0.03, CHIM_Z), Vector3(CHIM_S + 0.14, 0.12, CHIM_S + 0.14), Basis.IDENTITY, ["ny"])


func _sign() -> void:
	# papan sign besar menggantung di header depan + relief mortar sederhana
	var zf := PZ + 0.16
	add_box(Vector3(0, EAVE_Y - 0.14 - 0.27, zf + 0.04), Vector3(1.38, 0.54, 0.08))
	add_box(Vector3(0, EAVE_Y - 0.14 - 0.01, zf + 0.04), Vector3(1.46, 0.05, 0.11))
	add_box(Vector3(0, EAVE_Y - 0.14 - 0.53, zf + 0.04), Vector3(1.46, 0.05, 0.11))
	# bracket gantungan
	for sx in [-1.0, 1.0]:
		var hx: float = sx * 0.46
		add_box(Vector3(hx, EAVE_Y - 0.03, zf), Vector3(0.06, 0.16, 0.14))
		add_box(Vector3(hx, EAVE_Y - 0.12, zf + 0.06), Vector3(0.04, 0.12, 0.04))
	# ikon mortar kecil di tengah atas papan
	add_box(Vector3(0, EAVE_Y - 0.14 - 0.15, zf + 0.095), Vector3(0.24, 0.10, 0.03))
	add_beam(Vector3(0.02, EAVE_Y - 0.14 - 0.12, zf + 0.095), Vector3(0.10, EAVE_Y - 0.14 - 0.02, zf + 0.095), 0.04, 0.03, Vector3.BACK)


# ======================= interior furniture & big props =======================
func _interior_furniture() -> void:
	_counter_desk()
	_tall_shelf()
	_low_cabinet()
	_fireplace_cauldron()


## Meja/kounter display di kiri depan dalam
func _counter_desk() -> void:
	var cx := -1.22
	var cz := 0.72
	# badan kounter
	add_box(Vector3(cx, FLOOR_Y + 0.42, cz), Vector3(1.15, 0.84, 0.68))
	# panel depan + lis atas/bawah
	add_box(Vector3(cx, FLOOR_Y + 0.80, cz + 0.36), Vector3(1.24, 0.08, 0.10))
	add_box(Vector3(cx, FLOOR_Y + 0.08, cz + 0.36), Vector3(1.20, 0.08, 0.08))
	for sx in [-1.0, 1.0]:
		add_box(Vector3(cx + sx * 0.53, FLOOR_Y + 0.45, cz + 0.36), Vector3(0.09, 0.72, 0.08))
	# riser/rak kecil di atas kounter bagian belakang
	add_box(Vector3(cx, FLOOR_Y + 1.08, cz - 0.20), Vector3(0.95, 0.44, 0.18))
	add_box(Vector3(cx, FLOOR_Y + 1.31, cz - 0.20), Vector3(1.02, 0.06, 0.24))
	# buku besar + dua botol di kounter
	add_box(Vector3(cx + 0.12, FLOOR_Y + 0.88, cz + 0.10), Vector3(0.34, 0.05, 0.24))
	add_box(Vector3(cx - 0.32, FLOOR_Y + 0.96, cz + 0.14), Vector3(0.14, 0.18, 0.14))
	add_box(Vector3(cx - 0.08, FLOOR_Y + 0.98, cz - 0.05), Vector3(0.13, 0.22, 0.13))
	# 3 botol besar di riser
	for i in 3:
		var bx := cx - 0.30 + float(i) * 0.30
		add_box(Vector3(bx, FLOOR_Y + 1.46, cz - 0.20), Vector3(0.13, 0.22, 0.13))


## Lemari rak tinggi di dinding belakang kiri-tengah
func _tall_shelf() -> void:
	var cx := -0.34
	var cz := -1.42
	var w := 1.12
	var d := 0.34
	var h := 1.82
	var y0 := FLOOR_Y
	# rangka samping, atas, bawah, dan punggung
	for sx in [-1.0, 1.0]:
		add_box(Vector3(cx + sx * (w * 0.5 - 0.035), y0 + h * 0.5, cz), Vector3(0.07, h, d))
	add_box(Vector3(cx, y0 + h, cz), Vector3(w, 0.07, d + 0.04))
	add_box(Vector3(cx, y0 + 0.04, cz), Vector3(w, 0.08, d))
	add_box(Vector3(cx, y0 + h * 0.5, cz - d * 0.5 + 0.02), Vector3(w - 0.06, h - 0.1, 0.04))
	# kabinet bawah (dua pintu)
	add_box(Vector3(cx, y0 + 0.34, cz + 0.01), Vector3(w - 0.08, 0.56, 0.05))
	add_box(Vector3(cx, y0 + 0.34, cz + 0.05), Vector3(0.05, 0.50, 0.03))
	# 4 rak tengah
	for i in 4:
		var sy := y0 + 0.68 + float(i) * 0.30
		add_box(Vector3(cx, sy, cz + 0.01), Vector3(w - 0.10, 0.05, d - 0.05))
		# deretan botol/jar besar sederhana di tiap rak
		for j in 4:
			var bx := cx - 0.36 + float(j) * 0.24
			var bh := 0.16 + 0.04 * float((i + j) % 2)
			add_box(Vector3(bx, sy + 0.025 + bh * 0.5, cz + 0.06), Vector3(0.12, bh, 0.12))


## Lemari pendek/dresser di dinding belakang kanan-tengah
func _low_cabinet() -> void:
	var cx := 0.62
	var cz := -1.44
	var w := 0.82
	var d := 0.32
	var h := 0.92
	var y0 := FLOOR_Y
	add_box(Vector3(cx, y0 + h * 0.5, cz), Vector3(w, h, d))
	add_box(Vector3(cx, y0 + h + 0.025, cz + 0.01), Vector3(w + 0.08, 0.06, d + 0.06))
	add_box(Vector3(cx, y0 + 0.45, cz + d * 0.5), Vector3(0.04, 0.62, 0.03))
	# gagang pintu
	for sx in [-1.0, 1.0]:
		add_box(Vector3(cx + sx * 0.08, y0 + 0.48, cz + d * 0.5 + 0.025), Vector3(0.04, 0.10, 0.03))
	# 3 guci/botol besar di atas lemari
	add_box(Vector3(cx - 0.24, y0 + h + 0.18, cz), Vector3(0.16, 0.26, 0.16))
	add_box(Vector3(cx, y0 + h + 0.16, cz), Vector3(0.15, 0.22, 0.15))
	add_box(Vector3(cx + 0.24, y0 + h + 0.15, cz), Vector3(0.14, 0.20, 0.14))


## Perapian batu + kuali besar di sisi kanan dalam (di bawah cerobong)
func _fireplace_cauldron() -> void:
	var fx := 1.38
	var fz := -0.86
	# pondasi/hearth
	add_box(Vector3(fx, FLOOR_Y + 0.16, fz), Vector3(0.86, 0.32, 0.88), Basis.IDENTITY, ["ny"])
	# dua pilar samping
	for sx in [-1.0, 1.0]:
		add_box(Vector3(fx + sx * 0.32, FLOOR_Y + 0.82, fz + 0.02), Vector3(0.22, 1.15, 0.78))
	# dinding belakang firebox
	add_box(Vector3(fx, FLOOR_Y + 0.82, fz - 0.34), Vector3(0.84, 1.15, 0.12))
	# lintel atas + mantel
	add_box(Vector3(fx, FLOOR_Y + 1.38, fz + 0.02), Vector3(0.92, 0.24, 0.86))
	add_box(Vector3(fx, FLOOR_Y + 1.56, fz + 0.08), Vector3(1.02, 0.10, 0.94))
	# cerobong dalam naik ke atap
	add_box(Vector3(fx, 2.35, fz - 0.06), Vector3(0.64, 1.55, 0.62))
	# blok bara api
	add_box(Vector3(fx, FLOOR_Y + 0.34, fz + 0.04), Vector3(0.42, 0.10, 0.38))
	# kuali besar (prisma segi-8 menggembung)
	_oct_prism(fx, fz + 0.06, FLOOR_Y + 0.42, FLOOR_Y + 0.86, 0.18, 0.28, 8, true, true)
	_oct_prism(fx, fz + 0.06, FLOOR_Y + 0.86, FLOOR_Y + 0.92, 0.31, 0.31, 8, true, true)
	# permukaan isi kuali
	_oct_prism(fx, fz + 0.06, FLOOR_Y + 0.88, FLOOR_Y + 0.91, 0.24, 0.24, 8, false, true)


# ======================= exterior big props =======================
func _exterior_big_props() -> void:
	_planters()
	_lanterns()


## Kotak planter besar + rumpun tanaman tinggi di depan kiri
func _planters() -> void:
	var p1 := Vector3(-2.05, GROUND_Y, 1.95)
	var p2 := Vector3(-2.52, GROUND_Y, 2.08)
	for p in [p1, p2]:
		add_box(p + Vector3(0, 0.18, 0), Vector3(0.52, 0.36, 0.42), Basis.IDENTITY, ["ny"])
		add_box(p + Vector3(0, 0.36, 0), Vector3(0.58, 0.06, 0.48))
		# rumpun tanaman disederhanakan jadi balok
		add_box(p + Vector3(0, 0.64, 0), Vector3(0.34, 0.48, 0.30))
		add_box(p + Vector3(-0.10, 0.92, 0.04), Vector3(0.12, 0.34, 0.12))
		add_box(p + Vector3(0.12, 0.86, -0.03), Vector3(0.11, 0.28, 0.11))


## Lentera gantung di tiang depan & belakang
func _lanterns() -> void:
	for sz in [1.0, -1.0]:
		for sx in [-1.0, 1.0]:
			var z: float = sz * PZ
			var x: float = sx * PX
			var dirz: float = sz
			# bracket menonjol keluar
			add_box(Vector3(x, EAVE_Y - 0.38, z + dirz * 0.16), Vector3(0.06, 0.06, 0.26))
			# badan lentera
			add_box(Vector3(x, EAVE_Y - 0.56, z + dirz * 0.27), Vector3(0.15, 0.20, 0.15))
			add_box(Vector3(x, EAVE_Y - 0.44, z + dirz * 0.27), Vector3(0.19, 0.05, 0.19))
			add_box(Vector3(x, EAVE_Y - 0.68, z + dirz * 0.27), Vector3(0.17, 0.04, 0.17))


# ======================= plot =======================
func _build_plot() -> ArrayMesh:
	_begin()
	# tanah
	add_box(Vector3(0, (GROUND_Y - 0.2) * 0.5, PLOT_CZ), Vector3(PLOT_W - 0.04, GROUND_Y + 0.2, PLOT_D - 0.04), Basis.IDENTITY, ["ny"])
	# curb depan + belakang
	var n_x := int(round(PLOT_W / CURB_BLOCK))
	var bw := PLOT_W / float(n_x)
	for sz in [-1.0, 1.0]:
		var z: float = PLOT_CZ + sz * (PLOT_D * 0.5 - CURB_W * 0.5)
		for i in n_x:
			var x := -PLOT_W * 0.5 + bw * (float(i) + 0.5)
			_curb_block(x, z, bw - 0.03, CURB_W)
	# curb kiri + kanan
	var inner := PLOT_D - CURB_W * 2.0
	var n_z := int(round(inner / CURB_BLOCK))
	var bl := inner / float(n_z)
	for sx in [-1.0, 1.0]:
		var x2: float = sx * (PLOT_W * 0.5 - CURB_W * 0.5)
		for i in n_z:
			var z2 := PLOT_CZ - inner * 0.5 + bl * (float(i) + 0.5)
			_curb_block(x2, z2, CURB_W, bl - 0.03)
	# jalan: dari tepi lantai bangunan ke curb depan
	var z_start := HD
	var z_end := PLOT_CZ + PLOT_D * 0.5 - CURB_W + 0.05
	add_box(Vector3(0, GROUND_Y + 0.01, (z_start + z_end) * 0.5), Vector3(PATH_W, 0.04, z_end - z_start), Basis.IDENTITY, ["ny", "nz"])
	return _finish()


func _curb_block(x: float, z: float, sx: float, sz: float) -> void:
	var top := CURB_TOP + _rng.randf_range(-0.012, 0.012)
	_rng.randf()  # urutan acak dijaga agar tinggi curb sama persis dengan versi berwarna
	add_box(Vector3(x, (top - 0.1) * 0.5, z), Vector3(sx, top + 0.1, sz), Basis.IDENTITY, ["ny"])


# ======================= helper geometri =======================
func _prism_post(cx: float, cz: float, y0: float, y1: float, half: float, ch: float) -> void:
	var prof: Array[Vector2] = [Vector2(half - ch, half), Vector2(-half + ch, half), Vector2(-half, half - ch), Vector2(-half, -half + ch), Vector2(-half + ch, -half), Vector2(half - ch, -half), Vector2(half, -half + ch), Vector2(half, half - ch)]
	var ref := Vector3(cx, (y0 + y1) * 0.5, cz)
	for i in 8:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[(i + 1) % 8]
		_face([Vector3(cx + a.x, y0, cz + a.y), Vector3(cx + b.x, y0, cz + b.y), Vector3(cx + b.x, y1, cz + b.y), Vector3(cx + a.x, y1, cz + a.y)], ref)


## Prisma segi-n (untuk kuali)
func _oct_prism(cx: float, cz: float, y0: float, y1: float, r0: float, r1: float, sides: int = 8, cap_bot: bool = true, cap_top: bool = true) -> void:
	var ref := Vector3(cx, (y0 + y1) * 0.5, cz)
	var bot: Array[Vector3] = []
	var top: Array[Vector3] = []
	for i in sides:
		var a := TAU * float(i) / float(sides)
		bot.append(Vector3(cx + cos(a) * r0, y0, cz + sin(a) * r0))
		top.append(Vector3(cx + cos(a) * r1, y1, cz + sin(a) * r1))
	for i in sides:
		var j := (i + 1) % sides
		_face([bot[i], bot[j], top[j], top[i]], ref)
	if cap_bot:
		_poly(bot, ref, Vector3.RIGHT, Vector3.BACK)
	if cap_top:
		_poly(top, ref, Vector3.RIGHT, Vector3.BACK)


## Prisma dari profil cembung (z, y) diekstrusi sepanjang X dari x0 ke x1.
func _extrude_x(prof: Array[Vector2], x0: float, x1: float) -> void:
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
	_poly(c0, ref, Vector3(0, 0, 1), Vector3(0, 1, 0))
	_poly(c1, ref, Vector3(0, 0, 1), Vector3(0, 1, 0))
	for i in n:
		var j := (i + 1) % n
		var au: Vector3 = (c0[j] - c0[i]).normalized()
		_poly([c0[i], c0[j], c1[j], c1[i]], ref, au, Vector3.RIGHT)


func _poly(pts_in: Array, ref: Vector3, au: Vector3, av: Vector3) -> void:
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
		uvs.append(Vector2((u2 - umin) / du, 1.0 - (v2 - vmin) / dv))
	for i in range(1, pts.size() - 1):
		for k in [0, i + 1, i]:
			_vert(pts[k], nn, uvs[k])


func _face(pts_in: Array, ref: Vector3) -> void:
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
	_quad(pts[0], pts[1], pts[2], pts[3])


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


func _vert(p: Vector3, n: Vector3, uv: Vector2) -> void:
	_st.set_normal(n)
	_st.set_uv(uv)
	_st.add_vertex(p)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (b - a).cross(d - a).normalized()
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var uvs: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var ps := [a, b, c, d]
	for i in [0, 2, 1, 0, 3, 2]:
		_vert(ps[i], n, uvs[i])


const _FACES := {
	"pz": [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]],
	"nz": [[1, -1, -1], [-1, -1, -1], [-1, 1, -1], [1, 1, -1]],
	"px": [[1, -1, 1], [1, -1, -1], [1, 1, -1], [1, 1, 1]],
	"nx": [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
	"py": [[-1, 1, 1], [1, 1, 1], [1, 1, -1], [-1, 1, -1]],
	"ny": [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]],
}


func add_box(center: Vector3, size: Vector3, basis := Basis.IDENTITY, skip: Array = []) -> void:
	var h := size * 0.5
	for f in _FACES:
		if f in skip:
			continue
		var s: Array = _FACES[f]
		var pts: Array[Vector3] = []
		for v in s:
			pts.append(center + basis * Vector3(v[0] * h.x, v[1] * h.y, v[2] * h.z))
		_quad(pts[0], pts[1], pts[2], pts[3])


func add_beam(a: Vector3, b: Vector3, w: float, d: float, normal: Vector3, skip: Array = []) -> void:
	var z := (b - a).normalized()
	var y := (normal - z * normal.dot(z)).normalized()
	var x := y.cross(z)
	add_box((a + b) * 0.5, Vector3(w, d, a.distance_to(b)), Basis(x, y, z), skip)
