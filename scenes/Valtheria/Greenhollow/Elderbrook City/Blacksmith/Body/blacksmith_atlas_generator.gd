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
const ATLAS_SIZE := 2048
const CELL_PX := 256

# ---- Gaya gambar (vibe ilustrasi bergaris) ----
const NORMAL_STRENGTH := 6.0
const FLIP_NORMAL_Y := false     # true kalau relief kebalik (tonjolan jadi lekukan)
const EDGE_PX := 12.0             # lebar garis tepi gelap per sel
const EDGE_DARKEN := 0.0        # 0 = matikan garis tepi
const POSTERIZE_LEVELS := 7.0    # kesan cat datar
const POSTERIZE_MIX := 0.0      # 0 = matikan
const EDGE_SKIP := ["lantern_glass", "canvas_cream", "canvas_red", "water"]
const METAL := { "iron": 0.60, "steel_worn": 0.70, "gold": 0.80, "gold_worn": 0.70 }

# ---- v4: material otomatis (.tres) ----
const MAKE_MATERIALS := true
const MAT_BODY_FILE := "blacksmith_atlas_mat.tres"
const AO_FILE := "blacksmith_atlas_ao.png"
const AO_CAVITY_GAIN := 55.0       # makin besar = celah/retak makin gelap
const AO_MIN := 0.35               # AO paling gelap (0..1)
const AO_LIGHT_AFFECT := 0.45      # AO ikut menggelapkan cahaya langsung (0..1)
const NORMAL_SCALE := 1.0
const SPECULAR := 0.40             # <0.5 = kilau non-logam lebih kalem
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
}

# [kind, base_color, roughness, p1, p2, p3]
#  stone_soft: p1=lumut, p2=bercak gelap, p3=retak
#  wood : p1=kontras serat, p2=retak, p3=mata kayu
#  metal: p1=karat (0..1)
#  stone: p1=lumut (0..1)
#  cloth: p1=kekuatan anyaman
const MAT := {
	"wood_plank":   ["wood", Color(0.517, 0.406, 0.299), 0.88, 0.35, 0.35, 0.6],
	"rough_beam":   ["wood", Color(0.469, 0.364, 0.265), 0.92, 0.45, 0.50, 0.7],
	"wood_dark":    ["wood", Color(0.42, 0.33, 0.25), 0.90, 0.30, 0.30, 0.0],
	"beam_worn":    ["wood", Color(0.528, 0.437, 0.334), 0.95, 0.40, 0.65, 0.5],
	"beam_fresh":   ["wood", Color(0.546, 0.450, 0.380), 0.80, 0.30, 0.15, 0.3],
	"beam_eroded":  ["wood", Color(0.464, 0.339, 0.231), 0.97, 0.50, 0.90, 0.8],
	"plank_worn":   ["wood", Color(0.596, 0.475, 0.360), 0.94, 0.35, 0.60, 0.5],
	"plank_fresh":  ["wood", Color(0.619, 0.471, 0.339), 0.80, 0.28, 0.12, 0.2],
	"iron":         ["steel_worn", Color(0.70, 0.63, 0.58), 0.55, 0.22, 0.0, 0.0],
	"water":        ["water", Color(0.42, 0.50, 0.505), 0.06, 0.0, 0.0, 0.0],
	"gold":         ["metal", Color(0.98, 0.90, 0.74), 0.36, 0.0, 0.0, 0.0],
	"slate":        ["stone", Color(0.70, 0.68, 0.64), 0.90, 0.5, 0.5, 0.0],
	"canvas_cream": ["cloth", Color(0.96, 0.94, 0.90), 0.78, 0.06, 0.0, 0.0],
	"canvas_red":   ["cloth", Color(0.79, 0.40, 0.38), 0.80, 0.20, 0.0, 0.0],
	"rope":         ["rope", Color(0.70, 0.56, 0.37), 0.92, 0.0, 0.0, 0.0],
	"burlap":       ["burlap", Color(0.70, 0.58, 0.53), 0.95, 0.0, 0.0, 0.0],
	"basket":       ["basket", Color(0.69, 0.50, 0.27), 0.90, 0.0, 0.0, 0.0],
	"clay":         ["clay", Color(0.72, 0.40, 0.26), 0.70, 0.0, 0.0, 0.0],
	"bread":        ["bread", Color(0.80, 0.53, 0.24), 0.82, 0.0, 0.0, 0.0],
	"dried_herbs":  ["herbs", Color(0.36, 0.48, 0.21), 0.92, 0.0, 0.0, 0.0],
	"lantern_glass": ["glass", Color(1.0, 0.75, 0.31), 0.12, 0.0, 0.0, 0.0],
	"steel_worn":   ["steel_worn", Color(0.50, 0.54, 0.62), 0.48, 0.8, 0.0, 0.0],
	"gold_worn":    ["gold_worn", Color(0.86, 0.66, 0.30), 0.45, 0.0, 0.0, 0.0],
	"leather_worn": ["leather_worn", Color(0.36, 0.26, 0.46), 0.78, 0.0, 0.0, 0.0],
	# v3: batu "lembut" ala ilustrasi (hangat, kontras rendah). [kind, base, rough, lumut, bercak gelap, retak]
	"slate_floor": ["stone_soft", Color(0.68, 0.626, 0.547), 0.90, 0.25, 0.45, 0.30],
	"slate_brick": ["stone_soft", Color(0.94, 0.86, 0.79), 0.92, 0.10, 0.70, 0.35],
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

	_save_png(alb, "blacksmith_atlas_albedo.png")
	_save_png(nrm, "blacksmith_atlas_normal.png")
	_save_png(rgh, "blacksmith_atlas_roughness.png")

	_save_png(rgh, "blacksmith_atlas_roughness.png")
	_save_png(_bake_ao(nrm), AO_FILE)                      # BARU

	EditorInterface.get_resource_filesystem().scan()
	print("[Atlas] selesai ...")                            # baris print lamamu
	if MAKE_MATERIALS:                                      # BARU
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
	var body := '[gd_resource type="StandardMaterial3D" load_steps=5 format=3]\n\n' + ext + '\n[resource]\n'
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
	EditorInterface.get_resource_filesystem().scan()
	print("[Atlas] material ditulis: %s" % MAT_BODY_FILE)

func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("[Atlas] gagal tulis %s (err %d)" % [path, FileAccess.get_open_error()])
		return
	f.store_string(text)
	f.close()
