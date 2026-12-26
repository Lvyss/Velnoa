@tool
extends EditorScript
## Blacksmith ATLAS generator v1 — Ctrl+Shift+X
## Output (di OUT_DIR):
##   blacksmith_atlas_albedo.png / _normal.png / _roughness.png
##   blacksmith_atlas_mat.res   (StandardMaterial3D siap pakai, tekstur ter-embed)
## Layout sel IDENTIK dengan CELLS di blacksmith layout builder (512px, sel 64px).
## Alur warna: albedo atlas x vertex color builder -> albedo dibuat TERANG/NETRAL
## di material yang di builder dikasih vertex color gelap (iron, slate, canvas_cream).
## Normal & roughness diturunkan dari height map per sel (tileable per sel).

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Blacksmith/Body/"
const Pal = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_palette.gd")
const Pnt = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_painter.gd")
const ATLAS_SIZE := 2048
const CELL_PX := 256

# ---- Gaya gambar (tersinkron ke Elderbrook 3-Material Standard) ----
const NORMAL_STRENGTH := 2.2
const FLIP_NORMAL_Y := false     # true kalau relief kebalik (tonjolan jadi lekukan)
const EDGE_PX := 12.0             # lebar garis tepi gelap per sel
const EDGE_DARKEN := 0.0        # 0 = matikan garis tepi
const POSTERIZE_LEVELS := 7.0    # kesan cat datar
const POSTERIZE_MIX := 0.0      # 0 = matikan
const EDGE_SKIP := ["lantern_glass", "canvas_cream", "canvas_red", "water"]
const METAL := { "iron": 0.44, "steel_worn": 0.38, "gold": 0.52, "gold_worn": 0.46 }

# ---- v5: material otomatis (.tres) ----
const MAKE_MATERIALS := true
const MAT_BODY_FILE := "blacksmith_atlas_mat.tres"
const AO_FILE := "blacksmith_atlas_ao.png"
const AO_CAVITY_GAIN := 38.0
const AO_MIN := 0.46
const AO_LIGHT_AFFECT := 0.34
const NORMAL_SCALE := 0.82
const SPECULAR := 0.50             # <0.5 = kilau non-logam lebih kalem
const MIP_LIMIT := 4               # cegah warna antar-sel bocor saat jauh
const TEX_FILTER := BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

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
	# BARU (opsional): emas untuk pedang. Tambahkan juga ke CELLS di builder.
	"gold": Vector2i(3, 2),
	"steel_worn": Vector2i(4, 2),
	"gold_worn": Vector2i(5, 2),
	"leather_worn": Vector2i(6, 2),
	"water": Vector2i(7, 2),
	# v3: batu dipisah (harus sama dengan CELLS di builder)
	"slate_floor": Vector2i(0, 3),
	"slate_brick": Vector2i(1, 3),
	"log_end": Vector2i(2, 3),
	"barrel_staves": Vector2i(3, 3),
	"curb_stone": Vector2i(4, 3),
}

# Multi-sel region (piksel di atlas 2048x2048, di bagian kosong baris 3-7)
const REGIONS := {
	"shield_face": Rect2i(1536, 768, 512, 512),
	"stone_masonry": Rect2i(0, 1024, 512, 1024),
	"platform_edge": Rect2i(512, 1024, 1024, 256),
	"platform_floor": Rect2i(512, 1280, 1536, 768),
}

# [kind, base_color, roughness, p1, p2, p3]
#  stone_soft: p1=lumut, p2=bercak gelap, p3=retak
#  wood : p1=kontras serat, p2=retak, p3=mata kayu
#  metal: p1=karat (0..1)
#  stone: p1=lumut (0..1)
#  cloth: p1=kekuatan anyaman
const MAT := {
	# Kayu Elderbrook (kompensasi vertex AO bawah atap shed Blacksmith agar serat kayu jelas & hangat!)
	"wood_plank":   ["wood", Color(0.445, 0.328, 0.232), 0.82, 0.28, 0.22, 0.35],
	"rough_beam":   ["wood", Color(0.365, 0.264, 0.186), 0.88, 0.32, 0.32, 0.45],
	"wood_dark":    ["wood", Color(0.295, 0.210, 0.146), 0.88, 0.24, 0.22, 0.0],
	"beam_worn":    ["wood", Color(0.348, 0.252, 0.178), 0.90, 0.28, 0.40, 0.35],
	"beam_fresh":   ["wood", Color(0.405, 0.294, 0.206), 0.78, 0.22, 0.12, 0.22],
	"beam_eroded":  ["wood", Color(0.322, 0.230, 0.162), 0.93, 0.34, 0.55, 0.50],
	"plank_worn":   ["wood", Color(0.418, 0.308, 0.218), 0.88, 0.26, 0.38, 0.35],
	"plank_fresh":  ["wood", Color(0.482, 0.356, 0.250), 0.76, 0.22, 0.10, 0.18],
	# Besi: kompensasi vertex color mesh builder (iron_col = 0.36, 0.38, 0.42 -> hasil akhir #2F3237 WROUGHT!)
	"iron":         ["steel_worn", Color(0.510, 0.518, 0.525), 0.48, 0.08, 0.0, 0.0],
	"water":        ["water", Color(0.34, 0.42, 0.44), 0.08, 0.0, 0.0, 0.0],
	"gold":         ["metal", Color(0.76, 0.62, 0.36), 0.36, 0.0, 0.0, 0.0],
	"slate":        ["stone", Color(0.365, 0.345, 0.318), 0.90, 0.35, 0.25, 0.0],
	"canvas_cream": ["cloth", Color(0.76, 0.72, 0.64), 0.84, 0.06, 0.0, 0.0],
	"canvas_red":   ["cloth", Color(0.58, 0.27, 0.25), 0.85, 0.18, 0.0, 0.0],
	"rope":         ["rope", Color(0.54, 0.42, 0.27), 0.92, 0.0, 0.0, 0.0],
	"burlap":       ["burlap", Color(0.52, 0.42, 0.32), 0.95, 0.0, 0.0, 0.0],
	"basket":       ["basket", Color(0.52, 0.37, 0.20), 0.90, 0.0, 0.0, 0.0],
	"clay":         ["clay", Color(0.56, 0.31, 0.20), 0.72, 0.0, 0.0, 0.0],
	"bread":        ["bread", Color(0.66, 0.43, 0.20), 0.82, 0.0, 0.0, 0.0],
	"dried_herbs":  ["herbs", Color(0.28, 0.37, 0.17), 0.92, 0.0, 0.0, 0.0],
	"lantern_glass": ["glass", Color(0.96, 0.70, 0.28), 0.18, 0.0, 0.0, 0.0],
	# Baja tempa terang (FORGED — selaras dengan Armor & Sword Ref 2!)
	"steel_worn":   ["steel_worn", Color(0.510, 0.541, 0.580), 0.36, 0.16, 0.0, 0.0],
	"gold_worn":    ["gold_worn", Color(0.68, 0.52, 0.24), 0.42, 0.0, 0.0, 0.0],
	"leather_worn": ["leather_worn", Color(0.32, 0.22, 0.16), 0.78, 0.0, 0.0, 0.0],
	# Batu Elderbrook (Weathered Warm Limestone — tersinkron ke Pal.STONE_SPECS!)
	"slate_floor": ["stone_soft", Color(0.455, 0.431, 0.396), 0.90, 0.22, 0.38, 0.22],
	"slate_brick": ["stone_soft", Color(0.482, 0.459, 0.420), 0.91, 0.12, 0.45, 0.25],
	"log_end": ["log_end", Color(0.62, 0.49, 0.35), 0.86, 0.0, 0.0, 0.0],
	"barrel_staves": ["barrel_staves", Color(0.439, 0.325, 0.231), 0.86, 0.0, 0.0, 0.0],
	"curb_stone": ["stone_soft", Color(0.510, 0.482, 0.443), 0.90, 0.30, 0.42, 0.25],
}

# output sementara per texel (hindari alokasi per pixel)
var _oh := 0.0
var _oc := Color.WHITE
var _or := 0.8


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var alb := Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	var nrm := Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(ATLAS_SIZE, ATLAS_SIZE, false, Image.FORMAT_RGBA8)
	alb.fill(Color(0.5, 0.5, 0.5, 1.0))
	nrm.fill(Color(0.5, 0.5, 1.0, 1.0))
	rgh.fill(Color(0.85, 0.85, 0.85, 1.0))

	for cell_name in CELLS:
		_bake_cell(String(cell_name), alb, nrm, rgh)

	var ao := _bake_ao(nrm)
	_bake_stone_masonry(alb, nrm, rgh, ao)
	_bake_shield_face(alb, nrm, rgh, ao)
	_bake_platform_floor(alb, nrm, rgh, ao)

	_save_png(alb, "blacksmith_atlas_albedo.png")
	_save_png(nrm, "blacksmith_atlas_normal.png")
	_save_png(rgh, "blacksmith_atlas_roughness.png")
	_save_png(ao, AO_FILE)

	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").call("get_resource_filesystem").call("scan")
	print("[Atlas] selesai dalam %d ms" % [Time.get_ticks_msec() - t0])
	if MAKE_MATERIALS:
		_make_materials()

func _save_png(img: Image, file: String) -> void:
	var err := img.save_png(OUT_DIR + file)
	if err != OK:
		push_error("save %s gagal: %d" % [file, err])


# ================== BAKE 1 SEL ==================

func _bake_cell(cell_name: String, alb: Image, nrm: Image, rgh: Image) -> void:
	var o: Vector2i = CELLS[cell_name] * CELL_PX
	var n := CELL_PX
	var sd := cell_name.hash() & 0xFFFF
	var skip_edge := cell_name in EDGE_SKIP
	var hs := PackedFloat32Array()
	var mtl: float = METAL.get(cell_name, 0.0)
	hs.resize(n * n)

	for y in n:
		for x in n:
			var u := (float(x) + 0.5) / float(n)
			var v := (float(y) + 0.5) / float(n)
			_texel(cell_name, u, v, sd)
			var c := _oc
			var h := _oh
			if not skip_edge:
				var ed := float(mini(mini(x, n - 1 - x), mini(y, n - 1 - y)))
				var e := 1.0 - smoothstep(0.0, EDGE_PX, ed)
				c = _mul(c, 1.0 - e * EDGE_DARKEN)
				h -= e * 0.5
			var pr := roundf(c.r * POSTERIZE_LEVELS) / POSTERIZE_LEVELS
			var pg := roundf(c.g * POSTERIZE_LEVELS) / POSTERIZE_LEVELS
			var pb := roundf(c.b * POSTERIZE_LEVELS) / POSTERIZE_LEVELS
			c = Color(
				clampf(lerpf(c.r, pr, POSTERIZE_MIX), 0.0, 1.0),
				clampf(lerpf(c.g, pg, POSTERIZE_MIX), 0.0, 1.0),
				clampf(lerpf(c.b, pb, POSTERIZE_MIX), 0.0, 1.0), 1.0)
			hs[y * n + x] = h
			alb.set_pixel(o.x + x, o.y + y, c)
			var r := clampf(_or, 0.0, 1.0)
			rgh.set_pixel(o.x + x, o.y + y, Color(r, r, mtl, 1.0))

	# Normal map dari height (wrap per sel)
	var ys := -1.0 if FLIP_NORMAL_Y else 1.0
	for y in n:
		for x in n:
			var xl := posmod(x - 1, n)
			var xr := posmod(x + 1, n)
			var yu := posmod(y - 1, n)
			var yd := posmod(y + 1, n)
			var dx := (hs[y * n + xr] - hs[y * n + xl]) * 0.5
			var dy := (hs[yd * n + x] - hs[yu * n + x]) * 0.5
			var nv := Vector3(-dx * NORMAL_STRENGTH, dy * NORMAL_STRENGTH * ys, 1.0).normalized()
			nrm.set_pixel(o.x + x, o.y + y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))


func _texel(cell_name: String, u: float, v: float, sd: int) -> void:
	var m: Array = MAT[cell_name]
	match String(m[0]):
		"wood": _t_wood(m, u, v, sd)
		"metal": _t_metal(m, u, v, sd)
		"stone": _t_stone(m, u, v, sd)
		"stone_soft": _t_stone_soft(m, u, v, sd)
		"cloth": _t_cloth(m, u, v, sd)
		"rope": _t_rope(m, u, v, sd)
		"burlap": _t_burlap(m, u, v, sd)
		"basket": _t_basket(m, u, v, sd)
		"clay": _t_clay(m, u, v, sd)
		"bread": _t_bread(m, u, v, sd)
		"herbs": _t_herbs(m, u, v, sd)
		"glass": _t_glass(m, u, v, sd)
		"steel_worn": _t_steel_worn(m, u, v, sd)
		"gold_worn": _t_gold_worn(m, u, v, sd)
		"leather_worn": _t_leather_worn(m, u, v, sd)
		"water": _t_water(m, u, v, sd)
		"log_end": _t_log_end(m, u, v, sd)
		"barrel_staves": _t_barrel_staves(m, u, v, sd)
		_:
			_oc = m[1]
			_oh = 0.0
			_or = 0.8

func _t_water(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var w1 := _fbm(u, v, 4, 4, 3, sd)
	var w2 := _fbm(u, v, 8, 8, 2, sd + 5)
	var ripple := 0.5 + 0.5 * sin((w1 * 5.0 + w2 * 2.5) * TAU)
	var glint := smoothstep(0.86, 0.98, ripple)
	var col := base.lerp(Color(0.55, 0.64, 0.65), w1 * 0.40)
	col = col.lerp(Color(0.88, 0.95, 0.96), glint * 0.30)
	_oc = col
	_oh = ripple * 0.06
	_or = clampf(r0 + w2 * 0.05, 0.0, 1.0)

# ================== MATERIAL PATTERNS ==================
# Serat/goresan memanjang searah U (sumbu panjang sisi box di builder).

func _t_wood(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var gc: float = m[3]
	var cc: float = m[4]
	var ks: float = m[5]
	var warp := _fbm(u, v, 2, 2, 2, sd + 1)
	var vw := v + (warp - 0.5) * 0.10
	var lines := 0.5 + 0.5 * sin(vw * TAU * 9.0)
	var fine := _vn(u, vw, 2, 30, sd)
	var grain := lerpf(fine, lines, 0.35)
	var crack := smoothstep(0.80, 0.90, _vn(u, v, 3, 44, sd + 7)) * cc
	var kx := 0.2 + 0.6 * _hash(1, 1, sd)
	var ky := 0.2 + 0.6 * _hash(2, 2, sd)
	var dk := Vector2((u - kx) * 0.8, (v - ky) * 2.4).length()
	var knot := (1.0 - smoothstep(0.03, 0.13, dk)) * ks
	var ring := 0.5 + 0.5 * sin(dk * 80.0)
	var blotch := _vn(u, v, 5, 5, sd + 3)
	var shade := (1.0 + (grain - 0.5) * gc) * (0.90 + 0.20 * blotch)
	shade *= 1.0 - crack * 0.55 - knot * (0.35 + 0.15 * ring)
	_oc = Color(base.r * shade, base.g * shade, base.b * shade * (0.96 + 0.08 * blotch))
	_oh = grain * 0.35 - crack * 0.9 - knot * (0.45 + 0.1 * ring)
	_or = r0 + (1.0 - grain) * 0.06 + crack * 0.08


func _t_metal(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var rust_k: float = m[3]
	var streak := _vn(u, v, 2, 40, sd)
	var dent := _vn(u, v, 4, 4, sd + 3)
	var scr := smoothstep(0.86, 0.95, _vn(u, v, 3, 56, sd + 6))
	var rust := smoothstep(0.72, 0.90, _fbm(u, v, 3, 3, 2, sd + 9)) * 0.25 * rust_k
	var shade := 0.86 + streak * 0.20 + dent * 0.12 + scr * 0.15
	_oc = _mul(base.lerp(Color(0.55, 0.32, 0.18), rust), shade)
	_oh = dent * 0.35 + streak * 0.08 - scr * 0.10
	_or = r0 + (1.0 - streak) * 0.12 + rust * 0.8 - scr * 0.12

# fbm dengan domain warp: bentuk bercak jadi organik, tetap tiling
func _warp_fbm(u: float, v: float, px: int, py: int, octaves: int, sd: int, amt: float) -> float:
	var wu := u + (_fbm(u, v, 3, 3, 2, sd + 101) - 0.5) * amt
	var wv := v + (_fbm(u, v, 3, 3, 2, sd + 202) - 0.5) * amt
	return _fbm(fposmod(wu, 1.0), fposmod(wv, 1.0), px, py, octaves, sd)
	
func _t_stone(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var moss_k: float = m[3]
	var lichen_k: float = m[4]

	# 1. bercak nada besar: terang vs gelap (batu lapuk / lembap)
	var patch := _warp_fbm(u, v, 3, 3, 3, sd, 0.35)
	var dark := smoothstep(0.42, 0.62, patch)

	# 2. butiran + bintik
	var grain := _fbm(u, v, 28, 28, 3, sd + 3)
	var fine := _vn(u, v, 110, 110, sd + 4)
	var sp := _hash(int(u * CELL_PX), int(v * CELL_PX), sd + 5)

	# 3. retak rambut
	var rn := _fbm(u, v, 5, 5, 3, sd + 21)
	var crack := 1.0 - smoothstep(0.0, 0.03, absf(rn - 0.5))
	crack *= smoothstep(0.35, 0.65, _vn(u, v, 3, 3, sd + 31))

	# 4. warna dasar: abu terang -> abu gelap dingin
	var light_c := base
	var dark_c := Color(base.r * 0.52, base.g * 0.55, base.b * 0.56)
	var col := light_c.lerp(dark_c, dark * 0.85)
	var shade := 0.90 + 0.18 * (grain - 0.5) + 0.08 * (fine - 0.5)
	shade *= 0.96 + 0.08 * sp
	shade *= 1.0 - crack * 0.40
	col = _mul(col, shade)

	# 5. lichen putih-krem, tepi tegas
	var ln := _warp_fbm(u, v, 9, 9, 3, sd + 41, 0.18)
	var lichen := smoothstep(0.64, 0.70, ln) * (1.0 - dark * 0.35) * lichen_k
	lichen *= 0.75 + 0.25 * fine
	col = col.lerp(Color(0.90, 0.88, 0.80), clampf(lichen, 0.0, 1.0) * 0.9)

	# 6. lumut hijau tua: di area gelap + retakan
	var mn := _warp_fbm(u, v, 7, 7, 3, sd + 61, 0.2)
	var moss := smoothstep(0.60, 0.70, mn) * (0.35 + 0.65 * dark)
	moss = clampf(moss + crack * 0.5 * dark, 0.0, 1.0) * moss_k
	col = col.lerp(Color(0.24, 0.40, 0.14), moss * (0.75 + 0.25 * fine))

	_oc = col
	_oh = grain * 0.40 + fine * 0.15 + lichen * 0.35 - crack * 0.60 - moss * 0.10
	_or = clampf(r0 + lichen * 0.05 - dark * 0.12 + moss * 0.05, 0.0, 1.0)
	
func _t_stone_soft(m: Array, u: float, v: float, sd: int) -> void:
	# Batu hangat bernada lembut: bercak besar halus, butiran tipis, retak rambut, lumut pudar.
	var base: Color = m[1]
	var r0: float = m[2]
	var moss_k: float = m[3]
	var patch_k: float = m[4]
	var crack_k: float = m[5]
	var patch := _warp_fbm(u, v, 3, 3, 3, sd, 0.35)
	var tone := smoothstep(0.35, 0.65, patch)
	var grain := _fbm(u, v, 28, 28, 3, sd + 3)
	var fine := _vn(u, v, 110, 110, sd + 4)
	var rn := _fbm(u, v, 5, 5, 3, sd + 21)
	var crack := 1.0 - smoothstep(0.0, 0.025, absf(rn - 0.5))
	crack *= smoothstep(0.35, 0.65, _vn(u, v, 3, 3, sd + 31))
	var light_c := Color(minf(base.r * 1.06, 1.0), minf(base.g * 1.05, 1.0), minf(base.b * 1.02, 1.0))
	var dark_c := Color(base.r * 0.84, base.g * 0.80, base.b * 0.74)    # gelap tetap hangat, bukan abu dingin
	var col := light_c.lerp(dark_c, tone * patch_k)
	var shade := 0.97 + 0.10 * (grain - 0.5) + 0.05 * (fine - 0.5)
	shade *= 1.0 - crack * crack_k
	col = _mul(col, shade)
	var mn := _warp_fbm(u, v, 7, 7, 3, sd + 61, 0.2)
	var moss := clampf(smoothstep(0.64, 0.72, mn) * (0.3 + 0.7 * tone) + crack * 0.4 * tone, 0.0, 1.0) * moss_k
	col = col.lerp(Color(0.34, 0.42, 0.18), moss * 0.6)
	_oc = col
	_oh = grain * 0.35 + fine * 0.12 - crack * 0.50
	_or = clampf(r0 - tone * 0.05, 0.0, 1.0)


func _t_cloth(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var wk: float = m[3]
	var wx := 0.5 + 0.5 * sin(u * TAU * 16.0)
	var wy := 0.5 + 0.5 * sin(v * TAU * 16.0)
	var over := (int(floor(u * 16.0)) + int(floor(v * 16.0))) % 2 == 0
	var weave := wx if over else wy
	var nz := _vn(u, v, 8, 8, sd)
	var shade := 1.0 - wk * (1.0 - weave) * 1.5 + (nz - 0.5) * wk
	_oc = _mul(base, shade)
	_oh = weave * 0.3 + nz * 0.1
	_or = r0


func _t_rope(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var t := 0.5 + 0.5 * sin((u * 6.0 + v * 2.0 + _vn(u, v, 4, 4, sd) * 0.3) * TAU)
	var fiber := _vn(u, v, 4, 48, sd + 2)
	_oc = _mul(base, 0.72 + 0.38 * t + (fiber - 0.5) * 0.15)
	_oh = t * 0.8 + fiber * 0.1
	_or = r0


func _t_burlap(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var wx := 0.5 + 0.5 * sin(u * TAU * 12.0 + _vn(u, v, 6, 6, sd) * 1.2)
	var wy := 0.5 + 0.5 * sin(v * TAU * 12.0 + _vn(u, v, 6, 6, sd + 4) * 1.2)
	var top := maxf(wx, wy)
	var gap := (1.0 - wx) * (1.0 - wy)
	_oc = _mul(base, 0.78 + 0.30 * top - gap * 0.30)
	_oh = top
	_or = r0


func _t_basket(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var fu := fposmod(u * 8.0, 1.0)
	var fv := fposmod(v * 8.0, 1.0)
	var horiz := (int(floor(u * 8.0)) + int(floor(v * 8.0))) % 2 == 0
	var f := fv if horiz else fu
	var strand := sin(f * PI)
	var fiber := _vn(u, v, 24, 24, sd)
	_oc = _mul(base, 0.55 + 0.50 * strand + (fiber - 0.5) * 0.15)
	_oh = strand
	_or = r0


func _t_clay(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var mott := _fbm(u, v, 3, 3, 3, sd)
	var speck := _hash(int(u * CELL_PX), int(v * CELL_PX), sd + 5)
	var ridge := 0.5 + 0.5 * sin(v * TAU * 5.0 + mott * 3.0)
	_oc = _mul(base, (0.88 + 0.22 * mott + 0.06 * ridge) * (0.97 + 0.06 * speck))
	_oh = mott * 0.3 + ridge * 0.15
	_or = r0 + (1.0 - mott) * 0.10


func _t_bread(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var top := _fbm(u, v, 3, 3, 3, sd)
	var crack := smoothstep(0.76, 0.90, _vn(u, v, 5, 5, sd + 4))
	var speck := _hash(int(u * CELL_PX), int(v * CELL_PX), sd + 5)
	var c := base.lerp(Color(0.95, 0.85, 0.62), crack * 0.6)
	_oc = _mul(c, (0.80 + 0.40 * top) * (0.95 + 0.10 * speck))
	_oh = top * 0.5 - crack * 0.5 + speck * 0.08
	_or = r0


func _t_herbs(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var leaf := _vn(u, v, 10, 3, sd)
	var mix := _fbm(u, v, 4, 4, 2, sd + 2)
	var c := base.lerp(Color(0.55, 0.50, 0.24), smoothstep(0.55, 0.85, mix))
	_oc = _mul(c, 0.65 + 0.55 * leaf)
	_oh = leaf
	_or = r0


func _t_glass(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var d := Vector2(u - 0.5, v - 0.5).length()
	var glow := 1.0 - smoothstep(0.0, 0.7, d)
	var swirl := _fbm(u, v, 3, 3, 2, sd)
	_oc = _mul(base.lerp(Color(1.0, 0.95, 0.70), glow * 0.6), 0.90 + 0.10 * swirl)
	_oh = 0.0
	_or = r0


func _t_log_end(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var du := u - 0.5
	var dv := v - 0.5
	var dist := sqrt(du * du + dv * dv)
	var ang := atan2(dv, du)
	var wobble := (_fbm(u, v, 4, 4, 2, sd) - 0.5) * 0.045
	var rw := dist + wobble
	var ring := 0.5 + 0.5 * sin(rw * 78.0 + _vn(u, v, 6, 6, sd + 2) * 1.4)
	var crack_ang := absf(sin(ang * 3.0 + 0.7))
	var crack := (1.0 - smoothstep(0.0, 0.045, crack_ang)) * smoothstep(0.05, 0.34, rw) * (1.0 - smoothstep(0.32, 0.42, rw))
	var heart := _mul(base, 0.86 + 0.22 * ring)
	heart = heart.lerp(Color(base.r * 0.58, base.g * 0.44, base.b * 0.32), smoothstep(0.18, 0.41, rw) * 0.45)
	var bark := _mul(Color(0.34, 0.24, 0.16), 0.85 + 0.25 * _vn(u, v, 18, 18, sd + 5))
	var bark_mix := smoothstep(0.39, 0.44, rw)
	var col := heart.lerp(bark, bark_mix)
	col = col.lerp(Color(0.18, 0.12, 0.08), crack * 0.75)
	_oc = col
	_oh = 0.25 + ring * 0.03 + bark_mix * 0.14 - crack * 0.45
	_or = clampf(r0 + bark_mix * 0.08 + crack * 0.05, 0.0, 1.0)


func _t_barrel_staves(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var n_staves := 6.0
	var su := fposmod(u * n_staves, 1.0)
	var edge := minf(su, 1.0 - su)
	var groove := 1.0 - smoothstep(0.0, 0.055, edge)
	var plank_id := int(floor(u * n_staves))
	var pshift := (_hash(plank_id, 3, sd) - 0.5) * 0.16
	var grain := _vn(v, u, 2, 34, sd + plank_id * 7)
	var shade := (0.92 + pshift + (grain - 0.5) * 0.22) * (1.0 - groove * 0.52)
	_oc = _mul(base, shade)
	_oh = 0.30 + grain * 0.15 - groove * 0.85
	_or = clampf(r0 + groove * 0.06, 0.0, 1.0)


# ================== MULTI-CELL BAKED REGIONS ==================

func _finalize_region(rect: Rect2i, hs: PackedFloat32Array, alb: Image, nrm: Image, ao: Image, wrap: bool, n_str: float) -> void:
	var w := rect.size.x
	var h := rect.size.y
	var ys := -1.0 if FLIP_NORMAL_Y else 1.0
	for y in h:
		for x in w:
			var xl := posmod(x - 1, w) if wrap else maxi(x - 1, 0)
			var xr := posmod(x + 1, w) if wrap else mini(x + 1, w - 1)
			var yu := posmod(y - 1, h) if wrap else maxi(y - 1, 0)
			var yd := posmod(y + 1, h) if wrap else mini(y + 1, h - 1)
			var dx := (hs[y * w + xr] - hs[y * w + xl]) * 0.5
			var dy := (hs[yd * w + x] - hs[yu * w + x]) * 0.5
			var nv := Vector3(-dx * n_str, dy * n_str * ys, 1.0).normalized()
			nrm.set_pixel(rect.position.x + x, rect.position.y + y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))
			var cur := hs[y * w + x]
			var avg := (hs[y * w + xl] + hs[y * w + xr] + hs[yu * w + x] + hs[yd * w + x]) * 0.25
			var cav := clampf((avg - cur) * 2.2 + maxf(-cur, 0.0) * 0.65, 0.0, 1.0)
			var ao_v := clampf(lerpf(1.0, AO_MIN, cav), AO_MIN, 1.0)
			ao.set_pixel(rect.position.x + x, rect.position.y + y, Color(ao_v, 0.0, 0.0, 1.0))
	# Edge pad 6px untuk cegah mipmap bleed di border region
	var pad := 6
	if wrap:
		# Already wraps cleanly; replicate outer 6px gutter inside edge? Keeping wrap exact keeps seam smooth.
		return
	var _unused := alb


func _rbox_sdf(px: float, py: float, hx: float, hy: float, r: float) -> float:
	var qx := absf(px) - hx + r
	var qy := absf(py) - hy + r
	var ox := maxf(qx, 0.0)
	var oy := maxf(qy, 0.0)
	return sqrt(ox * ox + oy * oy) + minf(maxf(qx, qy), 0.0) - r


# Pola pori batu 256x256 (luminansi + tinggi), tileable -> bake region cepat & bersih (tanpa lumut/retak bawaan)
func _stone_micro_cache(sd: int) -> Array:
	var n := 256
	var sh := PackedFloat32Array()
	var hh := PackedFloat32Array()
	sh.resize(n * n)
	hh.resize(n * n)
	for y in n:
		var v := (float(y) + 0.5) / float(n)
		for x in n:
			var u := (float(x) + 0.5) / float(n)
			var g := _fbm(u, v, 16, 16, 3, sd)
			var f := _vn(u, v, 64, 64, sd + 5)
			var b := _fbm(u, v, 3, 3, 2, sd + 9)
			sh[y * n + x] = 0.86 + g * 0.16 + f * 0.06 + (b - 0.5) * 0.14
			hh[y * n + x] = g * 0.5 + f * 0.2
	return [sh, hh]


func _stone_color(rng: RandomNumberGenerator, lum_lo: float, lum_hi: float, _brick_p: float) -> Color:
	# 100% satu jenis batu Elderbrook (Weathered Warm Limestone — variasi hangat buff vs sejuk slate-grey)
	var t := rng.randf()
	var spec := Pal.get_stone(Pal.StoneVariant.ASHLAR)
	var base: Color = (spec["cool"] as Color).lerp(spec["warm"] as Color, rng.randf_range(0.10, 0.92))
	base = base.lerp(spec["base"] as Color, 0.45)
	var k := lerpf(0.84, 1.14, t) * clampf((lum_lo + lum_hi) * 0.5 / 0.56, 0.82, 1.08)
	return Color(clampf(base.r * k, 0.0, 1.0), clampf(base.g * k, 0.0, 1.0), clampf(base.b * k, 0.0, 1.0), 1.0)


func _chipped_rbox_sdf(lx: float, ly: float, hx: float, hy: float, r: float, chip: Array) -> float:
	var d := _rbox_sdf(lx, ly, hx, hy, r)
	# Potongan sudut miring acak (chipped corner) agar bentuk batu alami tidak persegi kaku
	if chip.size() == 3:
		var sx: float = chip[0]
		var sy: float = chip[1]
		var cut: float = chip[2]
		var corner_d := (lx * sx + ly * sy) * 0.7071 - ((hx + hy) * 0.7071 - cut)
		d = maxf(d, corner_d)
	return d


# ---------- DINDING TUNGKU + CEROBONG: batu besar-acak tidak padat + plester lapuk + gosong asap ala referensi ----------
func _bake_stone_masonry(alb: Image, nrm: Image, rgh: Image, ao: Image) -> void:
	var rc: Rect2i = REGIONS["stone_masonry"]
	var w := rc.size.x
	var h := rc.size.y
	var by := 6
	var ih := h - by * 2
	var W := 2.30
	var H := 4.65
	var ppm_x := float(w) / W
	var ppm_y := float(ih) / H
	var sd := "stone_masonry".hash() & 0xFFFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 8842
	var cache := _stone_micro_cache(sd)
	var c_sh: PackedFloat32Array = cache[0]
	var c_h: PackedFloat32Array = cache[1]

	# Batu lebih besar & lega (~2-3 batu per sisi cerobong, tidak kepadetan)
	var stones: Array = []   # [cx, cy, hx, hy, rot, rad, col, lift, tx, ty, chip]
	var yy := -0.02
	while yy < H + 0.04:
		var ch := rng.randf_range(0.155, 0.245)
		var x_start := -rng.randf_range(0.0, 0.40)
		var x := x_start
		while x < x_start + W - 0.02:
			var sw := rng.randf_range(0.26, 0.52)
			if rng.randf() < 0.16:
				sw = rng.randf_range(0.15, 0.22)
			if x + sw > x_start + W - 0.16:
				sw = x_start + W - x
			var tall_k := rng.randf_range(1.18, 1.42) if rng.randf() < 0.22 else rng.randf_range(0.88, 1.10)
			var sh_i := ch * tall_k
			var y_jit := rng.randf_range(-0.030, 0.030)
			var chip := []
			if rng.randf() < 0.50:
				chip = [1.0 if rng.randf() < 0.5 else -1.0, 1.0 if rng.randf() < 0.5 else -1.0, rng.randf_range(0.035, 0.085)]
			stones.append([x + sw * 0.5, yy + ch * 0.5 + y_jit, sw * 0.5, sh_i * 0.5,
				rng.randf_range(-0.06, 0.06), rng.randf_range(0.024, 0.048),
				_stone_color(rng, 0.42, 0.56, 0.12), rng.randf_range(-0.12, 0.14),
				rng.randf_range(-0.75, 0.75), rng.randf_range(-0.75, 0.75), chip])
			x += sw
		yy += ch

	var n := w * h
	var d1 := PackedFloat32Array()
	var d2 := PackedFloat32Array()
	var best_s := PackedInt32Array()
	var hs := PackedFloat32Array()
	d1.resize(n); d2.resize(n); best_s.resize(n); hs.resize(n)
	var mortar := Color(0.16, 0.145, 0.13, 1.0)
	for i in n:
		d1[i] = 999.0; d2[i] = 999.0; best_s[i] = -1; hs[i] = -0.95

	# Multi-SDF minimum distance pass
	for si in stones.size():
		var s: Array = stones[si]
		var cx: float = s[0]; var cy: float = s[1]
		var hx: float = s[2]; var hy: float = s[3]
		var cr := cos(float(s[4])); var sr := sin(float(s[4]))
		var rad: float = s[5]; var chip: Array = s[10]
		var ext := maxf(hx, hy) + 0.05
		var px0 := int(floor((cx - ext) * ppm_x))
		var px1 := int(ceil((cx + ext) * ppm_x))
		var py0 := clampi(by + int(floor((cy - ext) * ppm_y)), 0, h - 1)
		var py1 := clampi(by + int(ceil((cy + ext) * ppm_y)), 0, h - 1)
		for py in range(py0, py1 + 1):
			var wy := (float(py - by) + 0.5) / ppm_y
			var dy := wy - cy
			var tv := clampf(wy / H, 0.0, 0.9999)
			for pxu in range(px0, px1 + 1):
				var px := posmod(pxu, w)
				var wx := (float(pxu) + 0.5) / ppm_x
				var dx := wx - cx
				var lx := dx * cr + dy * sr
				var ly := -dx * sr + dy * cr
				var tu := fposmod(wx / W, 1.0)
				var wob := (_vn(tu, tv, 18, 36, sd + 17) - 0.5) * 0.022 + (_vn(tu, tv, 54, 108, sd + 19) - 0.5) * 0.007
				var dist := _chipped_rbox_sdf(lx, ly, hx, hy, rad, chip) + wob
				var idx := py * w + px
				if dist < d1[idx]:
					d2[idx] = d1[idx]; d1[idx] = dist; best_s[idx] = si
				elif dist < d2[idx]:
					d2[idx] = dist

	# Shading pass: batu lega ber-bevel, tambalan plester/semen lapuk di leher & bahu hood, plus gosong & jelaga hangat
	for py in h:
		var wy := (float(py - by) + 0.5) / ppm_y
		var tv := clampf(wy / H, 0.0, 0.9999)
		var cy_m := posmod(int(fposmod(wy / 0.85, 1.0) * 256.0), 256) * 256
		for px in w:
			var tu := (float(px) + 0.5) / float(w)
			var idx := py * w + px
			var si := best_s[idx]
			var ci := cy_m + posmod(int(tu * 2.0 * 256.0), 256)
			var micro: float = c_sh[ci]

			# Tambalan plester/semen lapuk alami di tengah cerobong & bahu hood (membuat batu tidak penuh sesak)
			var pl_zone := smoothstep(0.16, 0.28, tv) * (1.0 - smoothstep(0.46, 0.58, tv))
			pl_zone = maxf(pl_zone, smoothstep(0.56, 0.64, tv) * (1.0 - smoothstep(0.72, 0.80, tv)) * 0.85)
			var pl_n := _warp_fbm(tu, tv, 3, 6, 3, sd + 67, 0.18)
			var plaster := smoothstep(0.46, 0.62, pl_n) * pl_zone

			var c := mortar
			var h_val := -0.95
			var rr := 0.94
			if si >= 0 and d1[idx] <= 0.002:
				var s: Array = stones[si]
				var edge_d := minf(-d1[idx], (d2[idx] - d1[idx]) * 0.5)
				var seam := smoothstep(0.004, 0.013, edge_d)
				var bev := smoothstep(0.005, 0.048, edge_d)
				var sc: Color = s[6]
				var wx := (float(px) + 0.5) / ppm_x
				var dlx := clampf(wx - float(s[0]), -0.30, 0.30)
				var dly := clampf(wy - float(s[1]), -0.30, 0.30)
				var facet := float(s[8]) * dlx + float(s[9]) * dly
				var chisel := (_fbm(tu, tv, 12, 24, 3, sd + 29) - 0.5) * 0.34
				var shade := micro * lerpf(0.56, 1.03, bev) * (1.0 + facet * 0.32 + chisel * 0.22)
				c = Color(sc.r * shade, sc.g * shade, sc.b * shade, 1.0)
				c = mortar.lerp(c, 0.14 + 0.86 * seam)
				h_val = -0.95 + seam * 0.45 + bev * (0.75 + float(s[7]) + facet * 0.50 + chisel + c_h[ci] * 0.35)
				rr = 0.87 + (1.0 - bev) * 0.08

			# Campurkan tambalan plester abu-kecokelatan halus
			if plaster > 0.01:
				var pl_col := Color(0.44 * micro, 0.41 * micro, 0.37 * micro, 1.0)
				c = c.lerp(pl_col, plaster * 0.82)
				h_val = lerpf(h_val, 0.28 + c_h[ci] * 0.20, plaster * 0.78)
				rr = lerpf(rr, 0.94, plaster)

			# Efek gosong/jelaga asap kuat di puncak cerobong + noda asap cokelat-hangat di leher & atas mulut tungku
			var streak := _fbm(tu, tv, 8, 3, 3, sd + 31)
			var top_char := (1.0 - smoothstep(0.02, 0.28, tv)) * (0.58 + 0.42 * streak)
			var mid_scorch := smoothstep(0.14, 0.30, tv) * (1.0 - smoothstep(0.44, 0.62, tv)) * (0.45 + 0.55 * _fbm(tu, tv, 5, 8, 3, sd + 41))
			var arch_char := smoothstep(0.58, 0.68, tv) * (1.0 - smoothstep(0.76, 0.88, tv)) * (0.40 + 0.60 * _fbm(tu, tv, 6, 10, 3, sd + 47))
			# Noda hangat cokelat-jelaga (scorch)
			c = c.lerp(Color(0.32 * micro, 0.23 * micro, 0.16 * micro, 1.0), clampf(mid_scorch * 0.52 + arch_char * 0.40, 0.0, 0.72))
			# Jelaga hitam-abu gosong di puncak & bercak asap
			var dark_soot := clampf(top_char * 0.74 + arch_char * 0.36 + smoothstep(0.62, 0.86, _fbm(tu, tv, 4, 8, 3, sd + 37)) * 0.28, 0.0, 0.82)
			c = Color(c.r * (1.0 - dark_soot), c.g * (1.0 - dark_soot * 1.02), c.b * (1.0 - dark_soot * 1.02), 1.0)
			# Lumut tipis di dasar tungku
			var moss := smoothstep(0.68, 0.84, _fbm(tu, tv, 8, 16, 2, sd + 53)) * smoothstep(0.86, 0.98, tv)
			c = c.lerp(Color(0.32, 0.42, 0.18, 1.0), moss * 0.50)

			alb.set_pixel(rc.position.x + px, rc.position.y + py, c)
			rr = clampf(rr + dark_soot * 0.06, 0.0, 1.0)
			rgh.set_pixel(rc.position.x + px, rc.position.y + py, Color(rr, rr, 0.0, 1.0))
			hs[idx] = h_val
	_finalize_region(rc, hs, alb, nrm, ao, false, 3.0)


func _bake_shield_face(alb: Image, nrm: Image, rgh: Image, ao: Image) -> void:
	# 512x512 circular shield wooden planks + iron border ring + 16 domed rivets
	var rc: Rect2i = REGIONS["shield_face"]
	var n := rc.size.x
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	var wood_m: Array = MAT["wood_plank"]
	var sd := "shield_face".hash() & 0xFFFF
	var plank_shades: Array[float] = [0.76, 0.84, 0.72, 0.88, 0.80, 0.74, 0.86, 0.78, 0.82]

	for py in n:
		var v := (float(py) + 0.5) / float(n)
		var dv := v - 0.5
		for px in n:
			var u := (float(px) + 0.5) / float(n)
			var du := u - 0.5
			var rad := sqrt(du * du + dv * dv)
			var ang := fposmod(atan2(dv, du), TAU)

			# Vertical wood planks inside r < 0.415
			var p_pos := clampf((du / 0.42 + 1.0) * 0.5 * 9.0, 0.0, 8.999)
			var pi := int(floor(p_pos))
			var pf := p_pos - float(pi)
			var p_edge := minf(pf, 1.0 - pf)
			var plank_seam := smoothstep(0.0, 0.07, p_edge)
			_t_wood(wood_m, v, u, sd + pi * 13)
			var pshade := plank_shades[pi]
			var wcol := _mul(_oc, pshade * (0.45 + 0.55 * plank_seam))
			var wh := (_oh + 0.25) * plank_seam - (1.0 - plank_seam) * 0.5

			# Iron border ring r in [0.405..0.495] with 16 normal-mapped rivets at r=0.45 (selaras Ref 2 shield!)
			var ring_in := smoothstep(0.398, 0.415, rad)
			var ir_res := Pnt.sample_iron(u * 2.0, v * 2.0, Pal.IronVariant.FORGED, {"patina": 0.20, "hammer_marks": 0.55, "seed": sd + 99})
			var icol: Color = ir_res["albedo"]
			var ih := 0.55 + (float(ir_res["height"]) - 0.5) * 0.25
			var irgh: float = ir_res["rough"]
			var imtl: float = ir_res["metal"]

			# 16 rivets on ring
			var a_seg := ang / TAU * 16.0
			var af := absf(a_seg - floor(a_seg + 0.5)) * (TAU * 0.45 / 16.0)
			var rr_dist := sqrt(af * af + (rad - 0.45) * (rad - 0.45))
			var rivet := 1.0 - smoothstep(0.008, 0.022, rr_dist)
			if rivet > 0.01:
				icol = icol.lerp(Pal.IRON_SPECS[Pal.IronVariant.FORGED]["light"], rivet * 0.78)
				ih += rivet * 0.45
				irgh = lerpf(irgh, 0.24, rivet)
				imtl = lerpf(imtl, 0.42, rivet)

			var col := wcol.lerp(icol, ring_in)
			var h_val := lerpf(wh, ih, ring_in)
			var r_val := lerpf(_or, irgh, ring_in)
			var m_val := lerpf(0.0, imtl, ring_in)
			alb.set_pixel(rc.position.x + px, rc.position.y + py, Color(col.r, col.g, col.b, 1.0))
			rgh.set_pixel(rc.position.x + px, rc.position.y + py, Color(clampf(r_val, 0.0, 1.0), clampf(r_val, 0.0, 1.0), m_val, 1.0))
			hs[py * n + px] = h_val
	_finalize_region(rc, hs, alb, nrm, ao, false, 2.6)


func _floor_stone(rng: RandomNumberGenerator, x: float, z: float, sw: float, sd_: float) -> Array:
	var crack := []
	if rng.randf() < 0.36 and sw > 0.28:
		var a := rng.randf_range(0.0, PI)
		crack = [cos(a), sin(a), rng.randf_range(-0.08, 0.08)]
	var chip := []
	if rng.randf() < 0.55:
		chip = [1.0 if rng.randf() < 0.5 else -1.0, 1.0 if rng.randf() < 0.5 else -1.0, rng.randf_range(0.04, 0.13)]
	var z_jit := rng.randf_range(-0.055, 0.055)
	return [x + sw * 0.5, z + sd_ * 0.5 + z_jit, sw * 0.5, sd_ * 0.5,
		rng.randf_range(-0.055, 0.055), rng.randf_range(0.025, 0.058),
		_stone_color(rng, 0.56, 0.69, 0.0), rng.randf_range(-0.14, 0.16), crack,
		rng.randf_range(-0.65, 0.65), rng.randf_range(-0.65, 0.65), chip]


# ---------- LANTAI + TEPI MENYATU: flagstone tak beraturan saling mengunci, sudut cuil, relief pahatan kuat ----------
func _bake_platform_floor(alb: Image, nrm: Image, rgh: Image, ao: Image) -> void:
	var rc: Rect2i = REGIONS["platform_floor"]
	var w := rc.size.x
	var h := rc.size.y
	var border := 6
	var iw := w - border * 2
	var ih := h - border * 2
	var X0 := -3.90
	var X1 := 3.40
	var Z0 := -2.00
	var Z1 := 2.00
	var LX := X1 - X0
	var LZ := Z1 - Z0
	var ppm_x := float(iw) / LX
	var ppm_z := float(ih) / LZ
	var soot_c := Vector2(-0.48, -0.875 + 0.575 + 0.32)
	var sd := "platform_floor".hash() & 0xFFFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var cache := _stone_micro_cache(sd)
	var c_sh: PackedFloat32Array = cache[0]
	var c_h: PackedFloat32Array = cache[1]

	# 1. Layout non-proporsional: batu besar & kecil saling menjorok lintas baris (tanpa garis baris lurus)
	var stones: Array = []
	var z := Z0 - rng.randf_range(0.05, 0.18)
	while z < Z1 + 0.06:
		var d := rng.randf_range(0.32, 0.48)
		var x := X0 - rng.randf_range(0.05, 0.42)
		while x < X1 + 0.06:
			var sw := rng.randf_range(0.34, 0.78)
			if rng.randf() < 0.16:
				sw = rng.randf_range(0.18, 0.28)
			if rng.randf() < 0.26 and sw > 0.38:
				var split := rng.randf_range(0.38, 0.62)
				stones.append(_floor_stone(rng, x, z, sw, d * split))
				var sw2 := sw * rng.randf_range(0.45, 0.95)
				stones.append(_floor_stone(rng, x, z + d * split, sw2, d * (1.0 - split)))
				if sw2 < sw - 0.12:
					stones.append(_floor_stone(rng, x + sw2, z + d * split, sw - sw2, d * (1.0 - split)))
			else:
				var tall_m := rng.randf_range(1.18, 1.42) if rng.randf() < 0.24 else rng.randf_range(0.92, 1.10)
				stones.append(_floor_stone(rng, x, z, sw, d * tall_m))
			x += sw
		z += d

	var n := w * h
	var d1 := PackedFloat32Array()
	var d2 := PackedFloat32Array()
	var best_s := PackedInt32Array()
	var hs := PackedFloat32Array()
	d1.resize(n); d2.resize(n); best_s.resize(n); hs.resize(n)
	for i in n:
		d1[i] = 999.0; d2[i] = 999.0; best_s[i] = -1; hs[i] = -0.95

	# 2. Multi-SDF pass: tiap batu membentuk celah polygonal alami & sudut cuil yang saling mengunci
	for si in stones.size():
		var s: Array = stones[si]
		var cx: float = s[0]; var cz: float = s[1]
		var hx: float = s[2]; var hz: float = s[3]
		var cr := cos(float(s[4])); var sr := sin(float(s[4]))
		var rad: float = s[5]; var chip: Array = s[11]
		var ext := maxf(hx, hz) + 0.06
		var px0 := clampi(border + int(floor((cx - ext - X0) * ppm_x)), 0, w - 1)
		var px1 := clampi(border + int(ceil((cx + ext - X0) * ppm_x)), 0, w - 1)
		var pz0 := clampi(border + int(floor((cz - ext - Z0) * ppm_z)), 0, h - 1)
		var pz1 := clampi(border + int(ceil((cz + ext - Z0) * ppm_z)), 0, h - 1)
		for py in range(pz0, pz1 + 1):
			var wz := Z0 + (float(py - border) + 0.5) / ppm_z
			var dz := wz - cz
			var v := clampf((wz - Z0) / LZ, 0.0, 0.9999)
			for px in range(px0, px1 + 1):
				var wx := X0 + (float(px - border) + 0.5) / ppm_x
				var dx := wx - cx
				var lx := dx * cr + dz * sr
				var lz := -dx * sr + dz * cr
				var u := clampf((wx - X0) / LX, 0.0, 0.9999)
				var wob := (_vn(u, v, 36, 20, sd + 17) - 0.5) * 0.032 + (_vn(u, v, 96, 54, sd + 19) - 0.5) * 0.008
				var dist := _chipped_rbox_sdf(lx, lz, hx, hz, rad, chip) + wob
				var idx := py * w + px
				if dist < d1[idx]:
					d2[idx] = d1[idx]; d1[idx] = dist; best_s[idx] = si
				elif dist < d2[idx]:
					d2[idx] = dist

	# 3. Shading & Chiseled Normal pass untuk top face
	var seam_col := Color(0.18, 0.16, 0.13, 1.0)
	for py in h:
		var v := clampf((float(py - border) + 0.5) / float(ih), 0.0, 0.9999)
		var wz := Z0 + v * LZ
		var cy_m := posmod(int(fposmod(wz / 1.1, 1.0) * 256.0), 256) * 256
		for px in w:
			var u := clampf((float(px - border) + 0.5) / float(iw), 0.0, 0.9999)
			var wx := X0 + u * LX
			var idx := py * w + px
			var si := best_s[idx]
			if si < 0 or d1[idx] > 0.003:
				alb.set_pixel(rc.position.x + px, rc.position.y + py, seam_col)
				rgh.set_pixel(rc.position.x + px, rc.position.y + py, Color(0.96, 0.96, 0.0, 1.0))
				continue
			var s: Array = stones[si]
			var edge_d := minf(-d1[idx], (d2[idx] - d1[idx]) * 0.5)
			var seam := smoothstep(0.0045, 0.014, edge_d)
			var bev := smoothstep(0.005, 0.055, edge_d)
			var ci := cy_m + posmod(int(fposmod(wx / 1.1, 1.0) * 256.0), 256)
			var micro: float = c_sh[ci]
			var sc: Color = s[6]
			var dlx := clampf(wx - float(s[0]), -0.35, 0.35)
			var dlz := clampf(wz - float(s[1]), -0.35, 0.35)
			var facet := float(s[9]) * dlx + float(s[10]) * dlz
			var chisel := (_fbm(u, v, 24, 14, 3, sd + 29) - 0.5) * 0.38
			var hcr := 0.0
			var crack_dk := 1.0
			var crack: Array = s[8]
			if crack.size() == 3 and edge_d > 0.025:
				var cdist := absf(dlx * float(crack[0]) + dlz * float(crack[1]) - float(crack[2])) + chisel * 0.02
				if cdist < 0.0045:
					crack_dk = 0.55
					hcr = 0.42
			var shade := micro * lerpf(0.58, 1.04, bev) * (1.0 + facet * 0.30 + chisel * 0.22) * crack_dk
			var c := Color(sc.r * shade, sc.g * shade, sc.b * shade, 1.0)

			# Lumut di tepi luar & celah antar batu
			var dp := minf(minf(wx - X0, X1 - wx), minf(wz - Z0, Z1 - wz))
			var mn := _fbm(u, v, 24, 13, 3, sd + 61)
			var moss := smoothstep(0.50, 0.68, mn) * (1.0 - smoothstep(0.08, 0.55, dp))
			if seam < 0.55:
				moss = maxf(moss, smoothstep(0.60, 0.74, mn) * 0.85)
			else:
				moss *= 0.62
			c = c.lerp(Color(0.35, 0.47, 0.19, 1.0), moss * 0.78)

			# Jelaga lembut di depan tungku + noda lapuk alami
			var ds := Vector2(wx, wz).distance_to(soot_c)
			var soot := clampf(1.0 - ds / 1.05, 0.0, 1.0) * (0.45 + 0.55 * _fbm(u, v, 20, 11, 2, sd + 89))
			var stain := smoothstep(0.60, 0.80, _fbm(u, v, 10, 6, 3, sd + 97)) * 0.16
			var dk := 1.0 - soot * 0.44 - stain
			c = Color(c.r * dk, c.g * dk, c.b * dk, 1.0)
			c = seam_col.lerp(c, 0.14 + 0.86 * seam)
			alb.set_pixel(rc.position.x + px, rc.position.y + py, c)
			var rr := clampf(0.86 + (1.0 - bev) * 0.08, 0.0, 1.0)
			rgh.set_pixel(rc.position.x + px, rc.position.y + py, Color(rr, rr, 0.0, 1.0))
			hs[idx] = -0.95 + seam * 0.45 + bev * (0.78 + float(s[7]) + facet * 0.48 + chisel + c_h[ci] * 0.38) - hcr
	_finalize_region(rc, hs, alb, nrm, ao, false, 3.2)

	# 4. Bake platform_edge (1024x256 = 4 strip sisi tegak yang 100% menyambung celah & warna batu lantai atas!)
	var erc: Rect2i = REGIONS["platform_edge"]
	var ew := erc.size.x
	var eh := erc.size.y
	var strip_h := eh / 4   # 64 px per sisi: 0=Front(z=Z1), 1=Back(z=Z0), 2=Left(x=X0), 3=Right(x=X1)
	var ehs := PackedFloat32Array()
	ehs.resize(ew * eh)
	for si_strip in 4:
		var y0_s := si_strip * strip_h
		for ly_p in strip_h:
			var v_drop := (float(ly_p) + 0.5) / float(strip_h)   # 0 = atas (DECK_TOP), 1 = bawah (tanah)
			var top_bev := smoothstep(0.0, 0.18, v_drop)
			var bot_bev := smoothstep(0.0, 0.14, 1.0 - v_drop)
			var v_bev := minf(top_bev, bot_bev)
			for px in ew:
				var u := (float(px) + 0.5) / float(ew)
				# Ambil pixel tepi persis dari platform_floor yang baru di-bake agar celah & warna 100% menyatu!
				var fx := border + int(clampf(u, 0.0, 0.999) * float(iw - 1))
				var fy := border + ih - 4
				if si_strip == 1:
					fx = border + int(clampf(1.0 - u, 0.0, 0.999) * float(iw - 1))
					fy = border + 4
				elif si_strip == 2:
					fx = border + 4
					fy = border + int(clampf(u, 0.0, 0.999) * float(ih - 1))
				elif si_strip == 3:
					fx = border + iw - 4
					fy = border + int(clampf(1.0 - u, 0.0, 0.999) * float(ih - 1))
				var top_col := alb.get_pixel(rc.position.x + fx, rc.position.y + fy)
				var top_h := hs[fy * w + fx]
				var is_seam := top_h < -0.45
				var chisel_e := (_fbm(u, v_drop, 28, 6, 3, sd + 111 + si_strip * 7) - 0.5) * 0.42
				var vert_sh := lerpf(0.84, 0.62, v_drop) * (0.85 + 0.15 * v_bev) * (1.0 + chisel_e * 0.25)
				var ec := Color(top_col.r * vert_sh, top_col.g * vert_sh, top_col.b * vert_sh, 1.0)
				if is_seam:
					ec = seam_col
				else:
					# Sedikit lumut merambat turun di sisi tegak batu
					var mn_e := _fbm(u, v_drop, 20, 4, 2, sd + 131 + si_strip * 11)
					var moss_e := smoothstep(0.62, 0.78, mn_e) * (1.0 - smoothstep(0.15, 0.72, v_drop))
					ec = ec.lerp(Color(0.30, 0.41, 0.17, 1.0), moss_e * 0.65)
				var py_out := y0_s + ly_p
				alb.set_pixel(erc.position.x + px, erc.position.y + py_out, ec)
				rgh.set_pixel(erc.position.x + px, erc.position.y + py_out, Color(0.92, 0.92, 0.0, 1.0))
				ehs[py_out * ew + px] = -0.90 if is_seam else (-0.25 + v_bev * (0.85 + chisel_e))
	_finalize_region(erc, ehs, alb, nrm, ao, false, 2.8)


# ================== NOISE (tileable per sel) ==================

func _mul(c: Color, s: float) -> Color:
	return Color(c.r * s, c.g * s, c.b * s, 1.0)


func _hash(ix: int, iy: int, sd: int) -> float:
	var h: int = ix * 374761393 + iy * 668265263 + sd * 1442695041
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFF) / 65535.0


# value noise anisotropik, periode (px, py) -> tiling sempurna di u,v 0..1
func _vn(u: float, v: float, px: int, py: int, sd: int) -> float:
	var x := u * float(px)
	var y := v * float(py)
	var x0 := int(floor(x))
	var y0 := int(floor(y))
	var fx := x - float(x0)
	var fy := y - float(y0)
	fx = fx * fx * (3.0 - 2.0 * fx)
	fy = fy * fy * (3.0 - 2.0 * fy)
	var a := _hash(posmod(x0, px), posmod(y0, py), sd)
	var b := _hash(posmod(x0 + 1, px), posmod(y0, py), sd)
	var c := _hash(posmod(x0, px), posmod(y0 + 1, py), sd)
	var d := _hash(posmod(x0 + 1, px), posmod(y0 + 1, py), sd)
	return lerpf(lerpf(a, b, fx), lerpf(c, d, fx), fy)


func _fbm(u: float, v: float, px: int, py: int, octaves: int, sd: int) -> float:
	var amp := 0.5
	var sum := 0.0
	var norm := 0.0
	for o in octaves:
		sum += amp * _vn(u, v, px << o, py << o, sd + o * 17)
		norm += amp
		amp *= 0.5
	return sum / norm


func _t_steel_worn(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var rust_k: float = m[3]
	var streak := _vn(u, v, 2, 80, sd)                       # goresan asah memanjang
	var dent := _fbm(u, v, 3, 3, 3, sd + 3)
	var scr := smoothstep(0.88, 0.96, _vn(u, v, 3, 90, sd + 6))
	var scr2 := smoothstep(0.90, 0.97, _vn(u, v, 6, 60, sd + 8))
	var pit := smoothstep(0.70, 0.88, _vn(u, v, 12, 12, sd + 9))
	var oil := smoothstep(0.50, 0.80, _fbm(u, v, 2, 2, 2, sd + 13)) * 0.25
	var rust := smoothstep(0.55, 0.78, _fbm(u, v, 3, 3, 3, sd + 11)) * rust_k * 0.85
	rust = clampf(rust + pit * 0.5 * rust_k, 0.0, 1.0)
	var sc := scr + scr2
	var shade := (0.80 + streak * 0.20 + dent * 0.18) * (1.0 - oil) + sc * 0.25
	var col := _mul(base, shade)
	col = col.lerp(_mul(Color(0.48, 0.26, 0.13), 0.7 + 0.5 * dent), rust)
	_oc = Color(col.r, col.g, col.b, 1.0)
	_oh = dent * 0.25 + streak * 0.06 - sc * 0.15 - pit * 0.3 + rust * 0.15
	_or = clampf(r0 + (1.0 - streak) * 0.10 + rust * 0.40 - sc * 0.10 + oil * 0.10, 0.0, 1.0)


func _t_gold_worn(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var dent := _fbm(u, v, 3, 3, 3, sd)
	var fine := _vn(u, v, 24, 24, sd + 2)
	var dirt := smoothstep(0.50, 0.78, _fbm(u, v, 4, 4, 3, sd + 5))     # kotoran di celah
	var wear := smoothstep(0.72, 0.90, _vn(u, v, 8, 8, sd + 7))         # bagian aus jadi terang
	var scr := smoothstep(0.88, 0.96, _vn(u, v, 4, 70, sd + 9))
	var tarn := smoothstep(0.62, 0.82, _fbm(u, v, 2, 2, 2, sd + 11))    # kusam / oksidasi
	var col := _mul(base, 0.82 + 0.30 * dent)
	col = col.lerp(Color(0.26, 0.17, 0.09), dirt * 0.55)
	col = col.lerp(Color(0.42, 0.38, 0.20), tarn * 0.35)
	col = col.lerp(Color(1.0, 0.88, 0.55), wear * 0.45 + scr * 0.15)
	_oc = Color(col.r, col.g, col.b, 1.0)
	_oh = dent * 0.30 + fine * 0.05 - scr * 0.10 - dirt * 0.10
	_or = clampf(r0 + dirt * 0.35 + tarn * 0.15 - wear * 0.15, 0.0, 1.0)


func _t_leather_worn(m: Array, u: float, v: float, sd: int) -> void:
	var base: Color = m[1]
	var r0: float = m[2]
	var grain := _vn(u, v, 28, 28, sd)
	var wrinkle := 0.5 + 0.5 * sin((v * 7.0 + _fbm(u, v, 2, 2, 3, sd) * 2.5) * TAU)
	var crack := smoothstep(0.86, 0.94, _vn(u, v, 5, 40, sd + 4))
	var fade := smoothstep(0.45, 0.75, _fbm(u, v, 3, 3, 3, sd + 6))     # pudar
	var stain := smoothstep(0.60, 0.82, _fbm(u, v, 2, 2, 3, sd + 8))    # keringat / kotoran
	var peel := smoothstep(0.78, 0.90, _fbm(u, v, 3, 3, 2, sd + 10))    # mengelupas
	var col := _mul(base, 0.80 + 0.20 * grain + 0.12 * wrinkle)
	col = col.lerp(Color(0.55, 0.47, 0.58), fade * 0.45)
	col = _mul(col, 1.0 - stain * 0.35 - crack * 0.40)
	col = col.lerp(Color(0.55, 0.42, 0.30), peel * 0.80)                # kulit mentah di bawahnya
	_oc = Color(col.r, col.g, col.b, 1.0)
	_oh = grain * 0.15 + wrinkle * 0.25 - crack * 0.60 - peel * 0.30
	_or = clampf(r0 + fade * 0.12 + peel * 0.10 - stain * 0.08, 0.0, 1.0)

# AO cavity dari normal map: area cekung (retak, pori) digelapkan.
func _bake_ao(nrm: Image) -> Image:
	var n := ATLAS_SIZE
	var d := nrm.get_data()
	var cav := PackedByteArray()
	cav.resize(n * n)
	for y in n:
		var cy := y - (y % CELL_PX)
		var ly := y - cy
		var yu := (cy + posmod(ly - 1, CELL_PX)) * n
		var yd := (cy + posmod(ly + 1, CELL_PX)) * n
		var row := y * n
		for x in n:
			var cx := x - (x % CELL_PX)
			var lx := x - cx
			var xl := cx + posmod(lx - 1, CELL_PX)
			var xr := cx + posmod(lx + 1, CELL_PX)
			var div := float(d[(row + xr) * 4]) - float(d[(row + xl) * 4]) \
					+ float(d[(yd + x) * 4 + 1]) - float(d[(yu + x) * 4 + 1])
			cav[row + x] = int(clampf(-div / 255.0 * AO_CAVITY_GAIN, 0.0, 1.0) * 255.0)
	var fine := Image.create_from_data(n, n, false, Image.FORMAT_L8, cav)
	var soft := fine.duplicate() as Image
	soft.resize(n / 4, n / 4, Image.INTERPOLATE_BILINEAR)
	soft.resize(n, n, Image.INTERPOLATE_BILINEAR)
	var fd := fine.get_data()
	var sd := soft.get_data()
	var out := PackedByteArray()
	out.resize(n * n)
	for i in n * n:
		var c := (float(fd[i]) * 0.6 + float(sd[i]) * 0.4) / 255.0
		out[i] = int(lerpf(1.0, AO_MIN, clampf(c, 0.0, 1.0)) * 255.0)
	return Image.create_from_data(n, n, false, Image.FORMAT_L8, out)


func _make_materials() -> void:
	var tex := {
		"alb": OUT_DIR + "blacksmith_atlas_albedo.png",
		"nrm": OUT_DIR + "blacksmith_atlas_normal.png",
		"rgh": OUT_DIR + "blacksmith_atlas_roughness.png",
		"ao":  OUT_DIR + AO_FILE,
	}
	var ext := ""
	ext += '[ext_resource type="Texture2D" path="%s" id="1_alb"]\n' % tex["alb"]
	ext += '[ext_resource type="Texture2D" path="%s" id="2_nrm"]\n' % tex["nrm"]
	ext += '[ext_resource type="Texture2D" path="%s" id="3_rgh"]\n' % tex["rgh"]
	ext += '[ext_resource type="Texture2D" path="%s" id="4_ao"]\n' % tex["ao"]

	# ---- BODY: albedo + normal + roughness(R) + metal(B) + AO ----
	var body := '[gd_resource type="StandardMaterial3D" load_steps=5 format=3 uid="uid://domsbdgdtrkpo"]\n\n' + ext + '\n[resource]\n'
	body += 'resource_name = "blacksmith_atlas"\n'
	body += 'vertex_color_use_as_albedo = true\n'
	body += 'albedo_texture = ExtResource("1_alb")\n'
	body += 'metallic = 1.0\n'
	body += 'metallic_specular = %s\n' % SPECULAR
	body += 'metallic_texture = ExtResource("3_rgh")\n'
	body += 'metallic_texture_channel = 2\n'          # 2 = BLUE
	body += 'roughness = 1.0\n'
	body += 'roughness_texture = ExtResource("3_rgh")\n'
	body += 'roughness_texture_channel = 0\n'         # 0 = RED
	body += 'normal_enabled = true\n'
	body += 'normal_scale = %s\n' % NORMAL_SCALE
	body += 'normal_texture = ExtResource("2_nrm")\n'
	body += 'ao_enabled = true\n'
	body += 'ao_light_affect = %s\n' % AO_LIGHT_AFFECT
	body += 'ao_texture = ExtResource("4_ao")\n'
	body += 'ao_texture_channel = 0\n'
	body += 'texture_filter = 5\n'                    # 5 = LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_write_text(OUT_DIR + MAT_BODY_FILE, body)
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").call("get_resource_filesystem").call("scan")
	print("[Atlas] material ditulis: %s" % MAT_BODY_FILE)

func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("[Atlas] gagal tulis %s (err %d)" % [path, FileAccess.get_open_error()])
		return
	f.store_string(text)
	f.close()
