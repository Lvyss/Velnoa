@tool
extends EditorScript
## Sword TEST builder v2: "Amethyst Ring Sword" (mengikuti gambar referensi).
## Teknik sama: segitiga sedikit, detail dilukis di tekstur atlas.
## Jalankan: Script Editor -> Ctrl+Shift+X
## Output di OUT_DIR:
##   sword_test.res    -> mesh (1 surface, 1 material, 1 draw call)
##   sword_atlas.png   -> atlas yang bisa kamu lukis ulang
##   sword_test.tscn   -> scene tes (kamera, lampu, turntable, statistik)
##
## ORIENTASI: +Y atas, +Z = sisi DEPAN. ORIGIN: pusat cincin guard besar. Satuan meter.
## Pommel ~ +0.43, ujung bilah ~ -0.90 (total ~1.33 m).
##
## ATLAS LAYOUT (1024x1024):
##   blade (8,8,160x1008)   bilah, dipakai depan DAN belakang.
##                          U: 0=tepi kiri, 0.5=punggung tengah, 1=tepi kanan. V: 0=pangkal, 1=ujung.
##                          Isi: baja + jalur ungu bergaris emas + corong emas di pangkal + berlian di ujung jalur.
##   grip  (344,8,128x512)  pembungkus ungu + kawat emas spiral. U melingkar, V: 0=atas, 1=bawah.
##   solid cells: mulai (500,8), 7 kolom, step 72, ukuran 64:
##     baris 1: steel, steel_dark, gold, gold_dark, purple, purple_dark, black
##     baris 2: gem, gem_light, gem_dark, gold_light
## Material sengaja dibuat usang (kotor, karat, cat mengelupas, goresan) untuk gudang.
## Area x>=480,y>=160 dan x>=344,y>=530 masih kosong untuk aset berikutnya.

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Blacksmith/Sword/"
const Pal = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_palette.gd")
const Pnt = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_painter.gd")

# ================== BILAH ==================
# Penampang = belah ketupat (4 titik: kiri, punggung depan, kanan, punggung belakang).
# Gerigi di pangkal bilah = zig-zag di profil lebar (B_HW). Hapus pasangan ring kalau mau lebih hemat.
const BLADE_TOP := -0.090
const BLADE_LEN := 0.81
const B_T: Array = [0.0, 0.04, 0.08, 0.12, 0.155, 0.195, 0.235, 0.28, 0.88, 1.0]
const B_HW: Array = [0.040, 0.049, 0.041, 0.047, 0.038, 0.042, 0.034, 0.035, 0.020, 0.0]
const B_TH: Array = [0.011, 0.011, 0.0105, 0.0105, 0.010, 0.010, 0.0095, 0.0095, 0.006, 0.0]

# ================== CINCIN GUARD (besar) ==================
const RING_R_OUT := 0.102
const RING_R_IN := 0.082
const RING_D := 0.020          # setengah tebal di punggung cincin
const RING_SEG := 12           # 12 sudah mulus di layar (turunkan ke 10 untuk -16 segitiga)

# ================== TANDUK (2 buah, melengkung ke atas) ==================
const HORN_P: Array = [Vector2(0.030, 0.090), Vector2(0.082, 0.100), Vector2(0.120, 0.148), Vector2(0.134, 0.205)]
const HORN_W: Array = [0.026, 0.022, 0.015, 0.0]     # lebar dalam bidang
const HORN_Z: Array = [0.012, 0.011, 0.008, 0.0]     # setengah tebal

# ================== PERMATA & PENYANGGA ==================
const GEM_C := Vector3(0.0, -0.012, 0.0)
const GEM_Z := 0.014

# ================== KERAH, GAGANG, POMMEL ==================
const COLLAR_Y0 := 0.085
const COLLAR_Y1 := 0.112
const COLLAR_B := Vector2(0.036, 0.022)    # setengah ukuran bawah (x,z)
const GRIP_Y0 := 0.112
const GRIP_Y1 := 0.300
const GRIP_RB := Vector2(0.027, 0.017)     # radius elips bawah (x,z)
const GRIP_RT := Vector2(0.021, 0.014)     # radius elips atas
const GRIP_SIDES := 8
const GRIP_TURNS := 6.0                    # jumlah lilitan kawat (harus bilangan bulat)
const CUP_Y1 := 0.342
const POM_Y := 0.381                       # pusat cincin pommel
const POM_R_OUT := 0.046
const POM_R_IN := 0.036
const POM_D := 0.010
const POM_SEG := 8

# ================== ATLAS ==================
const ATLAS := 1024
const INSET := 3.0
const REGIONS := {
	"blade": Rect2i(8, 8, 160, 1008),
	"grip": Rect2i(344, 8, 128, 512),
}
const SOLIDS: Array = ["steel", "steel_dark", "gold", "gold_dark", "purple", "purple_dark", "black",
	"gem", "gem_light", "gem_dark", "gold_light"]
const SOLID_COLORS := {
	"steel": Color(0.52, 0.56, 0.60), "steel_dark": Color(0.28, 0.31, 0.35),
	"gold": Color(0.62, 0.50, 0.26), "gold_dark": Color(0.36, 0.28, 0.14), "gold_light": Color(0.80, 0.68, 0.40),
	"purple": Color(0.26, 0.14, 0.34), "purple_dark": Color(0.14, 0.08, 0.20),
	"black": Color(0.08, 0.09, 0.11),
	"gem": Color(0.42, 0.22, 0.58), "gem_light": Color(0.60, 0.42, 0.74), "gem_dark": Color(0.25, 0.13, 0.38),
}
const SOLID_ORIGIN := Vector2i(500, 8)
const SOLID_STEP := 72
const SOLID_SIZE := 64
const SOLID_COLS := 7

var _st: SurfaceTool
var _tris := 0


func _run() -> void:
	print(build_all())


func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var img := _paint_atlas()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + "sword_atlas.png"))

	_tris = 0
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_blade()
	_guard_ring()
	_collar()
	_horns()
	_arms()
	_gem()
	_grip()
	_cup()
	_ring(Vector3(0, POM_Y, 0), POM_R_OUT, POM_R_IN, POM_D, POM_SEG, ["gold", "gold_dark", "gold_dark", "gold"])
	_drop()
	var mesh := _st.commit()

	# Material + tekstur disimpan TERPISAH (sword_mat.tres -> sword_atlas.png), jangan ditanam di mesh.
	var mat := StandardMaterial3D.new()
	var tex := _load_atlas(OUT_DIR + "sword_atlas.png")
	if tex != null:
		mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.82      # logam kusam, bukan mengkilap
	mat.metallic = 0.12
	var mat_path := OUT_DIR + "sword_mat.tres"
	ResourceSaver.save(mat, mat_path)
	var mat_ext := ResourceLoader.load(mat_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	mesh.surface_set_material(0, mat_ext)

	ResourceSaver.save(mesh, OUT_DIR + "sword_test.res")
	_save_scene(mesh)
	return {"tris": _tris, "aabb": mesh.get_aabb(), "surfaces": mesh.get_surface_count()}


## Pastikan PNG ter-import (kompres VRAM dll) lalu muat sebagai resource eksternal.
func bake_textures_only() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var img := _paint_atlas()
	img.save_png(ProjectSettings.globalize_path(OUT_DIR + "sword_atlas.png"))
	print("[Sword] PNG updated -> ", OUT_DIR)


func _load_atlas(path: String) -> Texture2D:
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var fs := EditorInterface.get_resource_filesystem()
		fs.update_file(path)
		fs.reimport_files(PackedStringArray([path]))
	var t = ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_REPLACE)
	if t is Texture2D:
		return t
	push_warning("sword_atlas.png belum ter-import. Jalankan script sekali lagi.")
	return null


# ================== BAGIAN-BAGIAN ==================

func _blade() -> void:
	var rings: Array = []
	for i in B_T.size():
		var y: float = BLADE_TOP - BLADE_LEN * float(B_T[i])
		var hw: float = B_HW[i]
		var th: float = B_TH[i]
		rings.append([Vector3(-hw, y, 0.0), Vector3(0.0, y, th), Vector3(hw, y, 0.0), Vector3(0.0, y, -th)])
	# tutup pangkal bilah (tersembunyi di dalam cincin, tapi menutup lubang)
	var r0: Array = rings[0]
	_quad_s([r0[0], r0[1], r0[2], r0[3]], "steel_dark", Vector3(0, BLADE_TOP - 0.05, 0))
	var face_u: Array = [[0.0, 0.5], [0.5, 1.0], [1.0, 0.5], [0.5, 0.0]]
	for s in rings.size() - 1:
		var v0: float = B_T[s]
		var v1: float = B_T[s + 1]
		var inside := Vector3(0, BLADE_TOP - BLADE_LEN * (v0 + v1) * 0.5, 0)
		var ra: Array = rings[s]
		var rb: Array = rings[s + 1]
		for f in 4:
			var j := (f + 1) % 4
			var ur: Array = face_u[f]
			_quad_r("blade", [ra[f], ra[j], rb[j], rb[f]],
				[Vector2(ur[0], v0), Vector2(ur[1], v0), Vector2(ur[1], v1), Vector2(ur[0], v1)], inside)


func _guard_ring() -> void:
	_ring(Vector3.ZERO, RING_R_OUT, RING_R_IN, RING_D, RING_SEG, ["gold", "gold_dark", "gold_dark", "gold"])


func _collar() -> void:
	var y0 := COLLAR_Y0
	var y1 := COLLAR_Y1
	var bx := COLLAR_B.x
	var bz := COLLAR_B.y
	var tx := GRIP_RB.x
	var tz := GRIP_RB.y
	var b: Array = [Vector3(-bx, y0, -bz), Vector3(bx, y0, -bz), Vector3(bx, y0, bz), Vector3(-bx, y0, bz)]
	var t: Array = [Vector3(-tx, y1, -tz), Vector3(tx, y1, -tz), Vector3(tx, y1, tz), Vector3(-tx, y1, tz)]
	var inside := Vector3(0, (y0 + y1) * 0.5, 0)
	for i in 4:
		var j := (i + 1) % 4
		_quad_s([b[i], b[j], t[j], t[i]], "gold" if i % 2 == 0 else "gold_light", inside)
	_quad_s([t[0], t[1], t[2], t[3]], "gold_dark", inside)


func _horns() -> void:
	var face_cells: Array = ["gold", "gold_light", "gold_dark", "gold_dark"]
	for s in [-1.0, 1.0]:
		var sg: float = s
		var pts: Array = []
		for i in HORN_P.size():
			var p: Vector2 = HORN_P[i]
			pts.append(Vector3(p.x * sg, p.y, 0.0))
		var rings: Array = []
		for i in pts.size():
			var prev: Vector3 = pts[maxi(i - 1, 0)]
			var next: Vector3 = pts[mini(i + 1, pts.size() - 1)]
			var t := (next - prev).normalized()
			var nn := Vector3(-t.y, t.x, 0.0).normalized()
			var c: Vector3 = pts[i]
			var w: float = float(HORN_W[i]) * 0.5
			var z: float = HORN_Z[i]
			rings.append([c - nn * w, c + Vector3(0, 0, z), c + nn * w, c - Vector3(0, 0, z)])
		for k in rings.size() - 1:
			var pa: Vector3 = pts[k]
			var pb: Vector3 = pts[k + 1]
			var inside := (pa + pb) * 0.5
			var ra: Array = rings[k]
			var rb: Array = rings[k + 1]
			for f in 4:
				var j := (f + 1) % 4
				_quad_s([ra[f], ra[j], rb[j], rb[f]], String(face_cells[f]), inside)


func _arms() -> void:
	# dua lengan emas berbentuk "Y" dari cincin ke permata
	for s in [-1.0, 1.0]:
		var sg: float = s
		var a := Vector3(sg * 0.0762, 0.044, 0.0)
		var b := GEM_C + Vector3(sg * 0.020, 0.024, 0.0)
		_bar(a, b, 0.011, 0.012, "gold")


func _gem() -> void:
	# permata heksagon: 6 faset depan (piramida), 6 faset belakang
	var c := GEM_C
	var v: Array = [Vector2(0, 0.047), Vector2(0.023, 0.022), Vector2(0.023, -0.022),
		Vector2(0, -0.047), Vector2(-0.023, -0.022), Vector2(-0.023, 0.022)]
	var cells: Array = ["gem", "gem_dark", "gem_dark", "gem", "gem_light", "gem_light"]
	var cf := c + Vector3(0, 0, GEM_Z)
	var cb := c - Vector3(0, 0, GEM_Z)
	var ud := _uv_s("gem_dark")
	for k in 6:
		var a: Vector2 = v[k]
		var b: Vector2 = v[(k + 1) % 6]
		var pa := c + Vector3(a.x, a.y, 0.0)
		var pb := c + Vector3(b.x, b.y, 0.0)
		var cell: String = cells[k]
		var uc := _uv_s(cell)
		_emit(cf, pa, pb, uc, uc, uc, c)
		_emit(cb, pa, pb, ud, ud, ud, c)


const GRIP_A0 := -1.9634954   # -112.5 deg: sambungan tekstur jatuh di sisi belakang

func _grip() -> void:
	var n := GRIP_SIDES
	var inside := Vector3(0, (GRIP_Y0 + GRIP_Y1) * 0.5, 0)
	for i in n:
		var a0 := GRIP_A0 + TAU * float(i) / n
		var a1 := GRIP_A0 + TAU * float(i + 1) / n
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var b0 := Vector3(cos(a0) * GRIP_RB.x, GRIP_Y0, sin(a0) * GRIP_RB.y)
		var b1 := Vector3(cos(a1) * GRIP_RB.x, GRIP_Y0, sin(a1) * GRIP_RB.y)
		var t0 := Vector3(cos(a0) * GRIP_RT.x, GRIP_Y1, sin(a0) * GRIP_RT.y)
		var t1 := Vector3(cos(a1) * GRIP_RT.x, GRIP_Y1, sin(a1) * GRIP_RT.y)
		var n0 := Vector3(cos(a0) / GRIP_RB.x, 0.0, sin(a0) / GRIP_RB.y).normalized()
		var n1 := Vector3(cos(a1) / GRIP_RB.x, 0.0, sin(a1) / GRIP_RB.y).normalized()
		var ub0 := _uv_r("grip", Vector2(u0, 1.0))
		var ub1 := _uv_r("grip", Vector2(u1, 1.0))
		var ut0 := _uv_r("grip", Vector2(u0, 0.0))
		var ut1 := _uv_r("grip", Vector2(u1, 0.0))
		_emit(b0, b1, t1, ub0, ub1, ut1, inside, [n0, n1, n1])
		_emit(b0, t1, t0, ub0, ut1, ut0, inside, [n0, n1, n0])


func _cup() -> void:
	# cangkir kecil penahan cincin pommel (6 sisi + tutup atas)
	var n := 6
	var rb := Vector2(0.024, 0.0165)
	var rt := Vector2(0.028, 0.019)
	var y0 := GRIP_Y1
	var y1 := CUP_Y1
	var inside := Vector3(0, (y0 + y1) * 0.5, 0)
	var top := Vector3(0, y1, 0)
	var ucap := _uv_s("gold_light")
	for i in n:
		var a0 := TAU * float(i) / n
		var a1 := TAU * float(i + 1) / n
		var b0 := Vector3(cos(a0) * rb.x, y0, sin(a0) * rb.y)
		var b1 := Vector3(cos(a1) * rb.x, y0, sin(a1) * rb.y)
		var t0 := Vector3(cos(a0) * rt.x, y1, sin(a0) * rt.y)
		var t1 := Vector3(cos(a1) * rt.x, y1, sin(a1) * rt.y)
		_quad_s([b0, b1, t1, t0], "gold" if i % 2 == 0 else "gold_dark", inside)
		_emit(top, t0, t1, ucap, ucap, ucap, inside)


func _drop() -> void:
	# tetesan ungu yang menggantung di dalam cincin pommel (bipiramida 4 sisi)
	var top := Vector3(0, POM_Y + 0.035, 0)
	var bot := Vector3(0, POM_Y - 0.022, 0)
	var ey := POM_Y - 0.004
	var e: Array = [Vector3(0.008, ey, 0), Vector3(0, ey, 0.006), Vector3(-0.008, ey, 0), Vector3(0, ey, -0.006)]
	var cells: Array = ["gem_light", "gem", "gem_dark", "gem"]
	var inside := Vector3(0, ey, 0)
	for i in 4:
		var cell: String = cells[i]
		var u := _uv_s(cell)
		var j := (i + 1) % 4
		_emit(top, e[i], e[j], u, u, u, inside)
		_emit(bot, e[i], e[j], u, u, u, inside)


# ================== PRIMITIF ==================

func _uv_r(region: String, local: Vector2) -> Vector2:
	var r: Rect2i = REGIONS[region]
	var p := Vector2(r.position) + Vector2(INSET, INSET) \
		+ Vector2(clampf(local.x, 0.0, 1.0), clampf(local.y, 0.0, 1.0)) * (Vector2(r.size) - Vector2(INSET * 2.0, INSET * 2.0))
	return p / float(ATLAS)


@warning_ignore("integer_division")
func _solid_pos(idx: int) -> Vector2i:
	return SOLID_ORIGIN + Vector2i((idx % SOLID_COLS) * SOLID_STEP, (idx / SOLID_COLS) * SOLID_STEP)


func _uv_s(cell: String) -> Vector2:
	var idx := SOLIDS.find(cell)
	return (Vector2(_solid_pos(idx)) + Vector2(SOLID_SIZE * 0.5, SOLID_SIZE * 0.5)) / float(ATLAS)


## UV sel warna yang bergeser mengikuti posisi: bagian logam polos jadi ikut kena noda/gores di sel.
func _uv_sp(cell: String, p: Vector3) -> Vector2:
	var idx := SOLIDS.find(cell)
	var o := Vector2(_solid_pos(idx))
	var lx := 3.0 + pingpong(SOLID_SIZE * 0.5 + p.x * 160.0, SOLID_SIZE - 6.0)
	var ly := 3.0 + pingpong(SOLID_SIZE * 0.5 - p.y * 160.0, SOLID_SIZE - 6.0)
	return (o + Vector2(lx, ly)) / float(ATLAS)


## Segitiga dengan winding otomatis: normal selalu menghadap keluar dari titik `inside`.
## `nrm` (opsional, 3 normal) = normal per-titik untuk shading mulus pada benda bulat.
func _emit(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, inside: Vector3, nrm: Array = []) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	var cen := (a + b + c) / 3.0
	var has_n := nrm.size() == 3
	var na := Vector3.ZERO
	var nb := Vector3.ZERO
	var nc := Vector3.ZERO
	if has_n:
		na = nrm[0]
		nb = nrm[1]
		nc = nrm[2]
	if g.dot(cen - inside) > 0.0:
		var tp := b
		b = c
		c = tp
		var tu := ub
		ub = uc
		uc = tu
		var tn := nb
		nb = nc
		nc = tn
		g = -g
	if not has_n:
		var n := -g.normalized()
		na = n
		nb = n
		nc = n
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


func _quad_r(region: String, p: Array, uvs: Array, inside: Vector3) -> void:
	var u: Array = []
	for i in 4:
		u.append(_uv_r(region, uvs[i]))
	_emit(p[0], p[1], p[2], u[0], u[1], u[2], inside)
	_emit(p[0], p[2], p[3], u[0], u[2], u[3], inside)


func _quad_s(p: Array, cell: String, inside: Vector3) -> void:
	var u: Array = []
	for i in 4:
		u.append(_uv_sp(cell, p[i]))
	_emit(p[0], p[1], p[2], u[0], u[1], u[2], inside)
	_emit(p[0], p[2], p[3], u[0], u[2], u[3], inside)


func _quad_sn(p: Array, cell: String, inside: Vector3, nrm: Array) -> void:
	var u: Array = []
	for i in 4:
		u.append(_uv_sp(cell, p[i]))
	_emit(p[0], p[1], p[2], u[0], u[1], u[2], inside, [nrm[0], nrm[1], nrm[2]])
	_emit(p[0], p[2], p[3], u[0], u[2], u[3], inside, [nrm[0], nrm[2], nrm[3]])


## Batang pipih (penampang belah ketupat), ujung terbuka -> sembunyikan ujungnya di dalam benda lain.
func _bar(a: Vector3, b: Vector3, w: float, d: float, cell: String) -> void:
	var t := (b - a).normalized()
	var n := Vector3(-t.y, t.x, 0.0) * (w * 0.5)
	var z := Vector3(0, 0, d * 0.5)
	var ra: Array = [a - n, a + z, a + n, a - z]
	var rb: Array = [b - n, b + z, b + n, b - z]
	var inside := (a + b) * 0.5
	for f in 4:
		var j := (f + 1) % 4
		_quad_s([ra[f], ra[j], rb[j], rb[f]], cell, inside)


func _rp(c: Vector3, p: Vector2, ang: float) -> Vector3:
	return c + Vector3(cos(ang) * p.x, sin(ang) * p.x, p.y)


func _rn(n: Vector2, ang: float) -> Vector3:
	return Vector3(cos(ang) * n.x, sin(ang) * n.x, n.y)


## Cincin (torus berpenampang belah ketupat) di bidang XY, normal mulus.
## cells = 4 warna sisi: [luar-depan, dalam-depan, dalam-belakang, luar-belakang]
func _ring(c: Vector3, r_out: float, r_in: float, d: float, seg: int, cells: Array) -> void:
	var r_mid := (r_out + r_in) * 0.5
	var prof: Array = [Vector2(r_out, 0.0), Vector2(r_mid, d), Vector2(r_in, 0.0), Vector2(r_mid, -d)]
	var fnrm: Array = []
	for f in 4:
		var pa: Vector2 = prof[f]
		var pb: Vector2 = prof[(f + 1) % 4]
		var t := pb - pa
		fnrm.append(Vector2(t.y, -t.x).normalized())
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var am := (a0 + a1) * 0.5
		var inside := c + Vector3(cos(am) * r_mid, sin(am) * r_mid, 0.0)
		for f in 4:
			var j := (f + 1) % 4
			var fa: Vector2 = prof[f]
			var fb: Vector2 = prof[j]
			var fnn: Vector2 = fnrm[f]
			var n0 := _rn(fnn, a0)
			var n1 := _rn(fnn, a1)
			_quad_sn([_rp(c, fa, a0), _rp(c, fb, a0), _rp(c, fb, a1), _rp(c, fa, a1)],
				String(cells[f]), inside, [n0, n0, n1, n1])


# ================== LUKIS ATLAS (versi usang / berkarat) ==================

const DIRT := Color(0.13, 0.10, 0.08)
const RUST := Color(0.40, 0.20, 0.09)
const METALS: Array = ["steel", "steel_dark", "gold", "gold_dark", "gold_light"]

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()


func _nz(x: float, y: float, f: float, off: float) -> float:
	return _noise.get_noise_2d(x * f + off, y * f + off * 0.7)


## Penuaan: bercak gelap besar + kotoran halus + (logam) bintik karat.
func _wear(c: Color, x: float, y: float, metal: bool) -> Color:
	var b := _nz(x, y, 0.035, 0.0)
	var g := _nz(x, y, 0.12, 40.0)
	var out := c.darkened(clampf(b, 0.0, 1.0) * 0.16)
	out = out.lerp(DIRT, clampf((g - 0.22) * 0.9, 0.0, 0.22))
	if metal:
		var r := _nz(x, y, 0.07, 90.0)
		if r > 0.44:
			out = out.lerp(Color(0.44, 0.39, 0.36), clampf((r - 0.44) * 2.2, 0.0, 0.38)) # patina hangat halus ala Ref 2 (bukan karat oranye tebal!)
	return out


## Goresan acak (deterministik) di dalam rect.
func _scratches(img: Image, r: Rect2i, n: int, col: Color, lmin: float, lmax: float, mostly_vertical: bool) -> void:
	for i in n:
		var p := Vector2(_rng.randf_range(r.position.x + 2.0, r.end.x - 3.0), _rng.randf_range(r.position.y + 2.0, r.end.y - 3.0))
		var ang := _rng.randf_range(0.0, PI)
		if mostly_vertical:
			ang = PI * 0.5 + _rng.randf_range(-0.3, 0.3)
		var d := Vector2(cos(ang), sin(ang))
		var l := _rng.randf_range(lmin, lmax)
		var k := 0.0
		while k < l:
			var q := p + d * k
			var xi := int(q.x)
			var yi := int(q.y)
			if xi >= r.position.x and xi < r.end.x and yi >= r.position.y and yi < r.end.y:
				img.set_pixel(xi, yi, img.get_pixel(xi, yi).lerp(col, 0.5))
			k += 1.0


func _paint_atlas() -> Image:
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.seed = 7
	_rng.seed = 12345
	var img := Image.create(ATLAS, ATLAS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.10, 0.10, 0.12))
	for i in SOLIDS.size():
		var cell_name: String = SOLIDS[i]
		var p := _solid_pos(i)
		var base: Color = SOLID_COLORS[cell_name]
		var metal := METALS.has(cell_name)
		for y in SOLID_SIZE:
			for x in SOLID_SIZE:
				var c := base
				if cell_name != "black":
					c = _wear(base, float(p.x + x), float(p.y + y), metal)
				img.set_pixel(p.x + x, p.y + y, c)
		if metal:
			var cr := Rect2i(p.x, p.y, SOLID_SIZE, SOLID_SIZE)
			_scratches(img, cr, 14, base.lightened(0.35), 8.0, 30.0, false)
			_scratches(img, cr, 8, base.darkened(0.45), 6.0, 22.0, false)
	_paint_blade(img)
	_paint_grip(img)
	return img


func _paint_blade(img: Image) -> void:
	var r: Rect2i = REGIONS["blade"]
	var W := r.size.x
	var H := r.size.y
	var cx := float(W) * 0.5
	var steel: Color = SOLID_COLORS["steel"]
	var steel_l: Color = steel.lightened(0.18)
	var steel_d: Color = SOLID_COLORS["steel_dark"]
	var gold: Color = SOLID_COLORS["gold"]
	var purple: Color = SOLID_COLORS["purple"]
	var purple_d: Color = SOLID_COLORS["purple_dark"]
	for y in H:
		for x in W:
			var u := float(x) / float(W - 1)
			var dx := absf(float(x) + 0.5 - cx)
			var c: Color
			var enamel := false
			# sisi miring baja: kiri terang, kanan lebih gelap
			if u < 0.5:
				c = steel_l.lerp(steel, u * 2.0)
			else:
				c = steel.lerp(steel_d, (u - 0.5) * 1.6)
			if x < 4 or x >= W - 4:
				c = steel_d
			if y <= 800:
				var fw := 27.0 + maxf(0.0, 80.0 - float(y)) * 0.45
				if dx < fw:
					if dx > fw - 4.0:
						c = gold
					else:
						c = purple.lerp(purple_d, clampf(dx / fw, 0.0, 1.0) * 0.7)
						enamel = true
				if y > 795 and dx < 27.0:
					c = gold
					enamel = false
			else:
				var dd := dx / 16.0 + absf(float(y) - 830.0) / 26.0
				if dd < 1.0:
					c = gold if dd > 0.72 else purple
					enamel = dd <= 0.72
			var gx := float(r.position.x + x)
			var gy := float(r.position.y + y)
			c = _wear(c, gx, gy, true)
			# cat ungu mengelupas -> baja kusam / karat di bawahnya
			if enamel and _nz(gx, gy, 0.09, 200.0) > 0.40:
				c = steel_d.lerp(RUST, 0.35)
			# kotoran menumpuk di pangkal bilah dekat guard
			c = c.lerp(DIRT, clampf(1.0 - float(y) / 260.0, 0.0, 1.0) * 0.35)
			img.set_pixel(r.position.x + x, r.position.y + y, c)
	_scratches(img, r, 110, steel_l.lightened(0.25), 14.0, 70.0, true)
	_scratches(img, r, 60, steel_d.darkened(0.3), 10.0, 40.0, true)


func _paint_grip(img: Image) -> void:
	var r: Rect2i = REGIONS["grip"]
	var W := r.size.x
	var H := r.size.y
	var purple: Color = SOLID_COLORS["purple"]
	var purple_d: Color = SOLID_COLORS["purple_dark"]
	var gold: Color = SOLID_COLORS["gold"]
	var gold_l: Color = SOLID_COLORS["gold_light"]
	for y in H:
		var v := clampf((float(y) - INSET) / (float(H) - INSET * 2.0), 0.0, 1.0)
		for x in W:
			var u := clampf((float(x) - INSET) / (float(W) - INSET * 2.0), 0.0, 1.0)
			var c := purple.lerp(purple_d, 0.25 * (0.5 + 0.5 * cos(u * TAU * float(GRIP_SIDES))))
			var s := fposmod(v * GRIP_TURNS - u, 1.0)
			var wire := false
			if s < 0.07:
				c = gold_l if s < 0.025 else gold
				wire = true
			elif s < 0.13:
				c = purple_d
			var gx := float(r.position.x + x)
			var gy := float(r.position.y + y)
			c = _wear(c, gx, gy, wire)
			# kain pegangan: aus & berminyak (lebih gelap) di bagian tengah-bawah genggaman
			c = c.lerp(DIRT, clampf(v - 0.35, 0.0, 0.65) * 0.45)
			img.set_pixel(r.position.x + x, r.position.y + y, c)


# ================== SCENE TES ==================
## Struktur: pedang + kamera + lampu hidup di dalam SubViewport sendiri.
## Statistik dibaca dari viewport itu saja, jadi huruf label (yang digambar di viewport utama)
## TIDAK ikut terhitung. Angkanya murni biaya render 3D pedang.

func _save_scene(mesh: ArrayMesh) -> void:
	var root := Node.new()
	root.name = "SwordTest"

	# ---- viewport 3D terpisah ----
	var cont := SubViewportContainer.new()
	cont.name = "View"
	cont.stretch = true
	cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(cont)
	cont.owner = root

	var vp := SubViewport.new()
	vp.name = "Vp"
	vp.size = Vector2i(1280, 720)
	cont.add_child(vp)
	vp.owner = root

	var pivot := Node3D.new()
	pivot.name = "Turntable"
	var spin := GDScript.new()
	spin.source_code = "extends Node3D\n@export var speed := 0.6\nfunc _process(d: float) -> void:\n\trotate_y(d * speed)\n"
	spin.reload()
	pivot.set_script(spin)
	vp.add_child(pivot)
	pivot.owner = root

	var mi := MeshInstance3D.new()
	mi.name = "Sword"
	var saved := ResourceLoader.load(OUT_DIR + "sword_test.res", "", ResourceLoader.CACHE_MODE_REPLACE)
	mi.mesh = saved if saved is Mesh else mesh
	mi.position = Vector3(0, 0.236, 0)   # pusatkan (pommel +0.43 .. ujung -0.90) supaya berputar di tengah
	pivot.add_child(mi)
	mi.owner = root

	var light := DirectionalLight3D.new()
	light.name = "Sun"
	light.rotation_degrees = Vector3(-40, -30, 0)
	vp.add_child(light)
	light.owner = root

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.18, 0.19, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.62, 0.7)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.name = "Env"
	we.environment = env
	vp.add_child(we)
	we.owner = root

	var cam := Camera3D.new()
	cam.name = "Cam"
	cam.position = Vector3(0, 0, 1.7)
	vp.add_child(cam)
	cam.owner = root

	# ---- HUD (di luar viewport 3D) ----
	var hud := CanvasLayer.new()
	hud.name = "Hud"
	root.add_child(hud)
	hud.owner = root

	var lbl := Label.new()
	lbl.name = "Stats"
	lbl.position = Vector2(14, 12)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	lbl.add_theme_constant_override("outline_size", 5)
	var hud_lines: Array = [
		"extends Label",
		"const MESH_TRIS := " + str(_tris),
		"@onready var vp: SubViewport = get_node(\"../../View/Vp\")",
		"func _process(_d: float) -> void:",
		"\tvar T := Viewport.RENDER_INFO_TYPE_VISIBLE",
		"\tvar S := Viewport.RENDER_INFO_TYPE_SHADOW",
		"\tvar dc := vp.get_render_info(T, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)",
		"\tvar obj := vp.get_render_info(T, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)",
		"\tvar tri := vp.get_render_info(T, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)",
		"\tvar shadow := vp.get_render_info(S, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)",
		"\ttext = \"FPS: %d\\nDraw calls: %d\\nObjects: %d\\nTriangles (render): %d\\nTriangles (mesh): %d\\nShadow tris: %d\" % [int(Engine.get_frames_per_second()), dc, obj, tri, MESH_TRIS, shadow]",
		"",
	]
	var hud_script := GDScript.new()
	hud_script.source_code = "\n".join(hud_lines)
	hud_script.reload()
	lbl.set_script(hud_script)
	hud.add_child(lbl)
	lbl.owner = root

	var packed := PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, OUT_DIR + "sword_test.tscn")
	root.free()
