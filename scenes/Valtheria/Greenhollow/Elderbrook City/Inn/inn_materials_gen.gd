@tool
extends RefCounted
## inn_materials_gen.gd -- Generator Tekstur Lukis Procedural PBR (Fase 6)
## Mengikuti urutan aturan buat aset.md:
##   1. Albedo (warna lukis hangat sesuai referensi Elderbrook Inn)
##   2. AO (ambient occlusion di sela batu, genteng, papan kayu)
##   3. Roughness map
##   4. Normal map (dari heightfield, hemat segitiga)
## Semua tekstur 256x256 seamless/tileable -> disimpan ke Inn/textures/ & Inn/materials/

const TEX_SIZE := 256
const TEX_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/textures/"
const MAT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/materials/"


func build_all_materials() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEX_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))

	var mats: Dictionary = {}
	mats["Mat_Stone"] = _make_stone()
	mats["Mat_Plaster"] = _make_plaster()
	mats["Mat_Timber"] = _make_timber()
	mats["Mat_Wood_Warm"] = _make_wood_warm()
	mats["Mat_Roof_Slate"] = _make_roof_slate()
	mats["Mat_Roof_Ridge"] = _make_roof_ridge()
	mats["Mat_Glass_Warm"] = _make_glass_warm()
	return mats


func _finish_material(nm: String, alb: Image, ao: Image, rgh: Image, hgt: Image,
		n_strength: float, uv_scale: Vector3, emit_col: Color = Color.BLACK, emit_energy: float = 0.0) -> StandardMaterial3D:
	var nrm := _height_to_normal(hgt, n_strength)
	alb.generate_mipmaps()
	ao.generate_mipmaps()
	rgh.generate_mipmaps()
	nrm.generate_mipmaps()

	var res_base := TEX_DIR + nm.to_lower()
	var base := ProjectSettings.globalize_path(res_base)
	alb.save_png(base + "_albedo.png")
	ao.save_png(base + "_ao.png")
	rgh.save_png(base + "_rough.png")
	nrm.save_png(base + "_normal.png")

	var m := StandardMaterial3D.new()
	m.resource_name = nm
	var alb_path := res_base + "_albedo.png"
	var ao_path := res_base + "_ao.png"
	var rgh_path := res_base + "_rough.png"
	var nrm_path := res_base + "_normal.png"
	m.albedo_texture = ResourceLoader.load(alb_path) if ResourceLoader.exists(alb_path) else ImageTexture.create_from_image(alb)
	m.ao_enabled = true
	m.ao_texture = ResourceLoader.load(ao_path) if ResourceLoader.exists(ao_path) else ImageTexture.create_from_image(ao)
	m.ao_light_affect = 0.55
	m.roughness = 1.0
	m.roughness_texture = ResourceLoader.load(rgh_path) if ResourceLoader.exists(rgh_path) else ImageTexture.create_from_image(rgh)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = ResourceLoader.load(nrm_path) if ResourceLoader.exists(nrm_path) else ImageTexture.create_from_image(nrm)
	m.normal_scale = 1.0
	m.uv1_scale = uv_scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if emit_energy > 0.0:
		m.emission_enabled = true
		m.emission = emit_col
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = emit_energy

	ResourceSaver.save(m, MAT_DIR + nm.to_lower() + ".tres")
	return m


# --- 1. Batu dinding L1 / cerobong / plinth / teras ---
func _make_stone() -> StandardMaterial3D:
	var s := TEX_SIZE
	var alb := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var ao := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(s, s, false, Image.FORMAT_RGBA8)

	var rows := 6
	var cols := 4
	for y in s:
		var fy := float(y) / float(s) * float(rows)
		var ri := int(floorf(fy))
		var v: float = fy - float(ri)
		var row_off := 0.5 if (ri % 2 == 1) else 0.0
		row_off += (_hash2(ri, 17, rows, 32) - 0.5) * 0.22

		for x in s:
			var fx := float(x) / float(s) * float(cols) + row_off
			var ci := posmod(int(floorf(fx)), cols)
			var u: float = fx - floorf(fx)

			# Jarak ke sela mortar (sedikit bergelombang agar terasa buatan tangan)
			var wobble := (_fbm(x, y, 8, s) - 0.5) * 0.07
			var du := minf(u, 1.0 - u) + wobble * 0.45
			var dv := minf(v, 1.0 - v) + wobble * 0.55
			var edge := minf(du * 1.15, dv)
			var mortar := smoothstep(0.035, 0.115, edge)

			var seed_v := _hash2(ci, posmod(ri, rows), cols, rows)
			var fine := _fbm(x, y, 16, s)
			var moss_n := _fbm(x + 41, y + 73, 4, s)

			var stone_col := Color(0.50, 0.49, 0.46).lerp(Color(0.60, 0.57, 0.52), seed_v)
			stone_col = stone_col.lerp(Color(0.42, 0.43, 0.42), (1.0 - fine) * 0.35)
			# Lumut lembut di sela & beberapa sisi batu
			var moss := clampf((moss_n - 0.54) * 3.2, 0.0, 1.0) * (1.0 - mortar * 0.65)
			stone_col = stone_col.lerp(Color(0.36, 0.42, 0.25), moss * 0.55)

			var mortar_col := Color(0.28, 0.27, 0.25)
			var col := mortar_col.lerp(stone_col, mortar)
			var h := clampf(0.12 + mortar * (0.62 + seed_v * 0.18 + (fine - 0.5) * 0.14), 0.0, 1.0)
			var aov := clampf(0.38 + mortar * 0.62, 0.0, 1.0)
			var r := clampf(0.95 - mortar * 0.14 + (fine - 0.5) * 0.08, 0.68, 0.98)

			alb.set_pixel(x, y, col)
			ao.set_pixel(x, y, Color(aov, aov, aov))
			rgh.set_pixel(x, y, Color(r, r, r))
			hgt.set_pixel(x, y, Color(h, h, h))

	return _finish_material("Mat_Stone", alb, ao, rgh, hgt, 3.0, Vector3(1.0, 1.0, 1.0))


# --- 2. Plester krem L2 & partisi interior ---
func _make_plaster() -> StandardMaterial3D:
	var s := TEX_SIZE
	var alb := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var ao := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(s, s, false, Image.FORMAT_RGBA8)

	for y in s:
		for x in s:
			var n_big := _fbm(x, y, 4, s)
			var n_mid := _fbm(x + 29, y + 11, 10, s)
			var n_fine := _fbm(x + 97, y + 53, 24, s)

			# Warna krem hangat dengan bercak cat lukis lembut seperti referensi
			var col := Color(0.84, 0.78, 0.66).lerp(Color(0.91, 0.86, 0.74), n_big)
			var stain := clampf((0.46 - n_mid) * 2.2, 0.0, 1.0)
			col = col.lerp(Color(0.71, 0.64, 0.51), stain * 0.42)
			var h := clampf(0.5 + (n_mid - 0.5) * 0.25 + (n_fine - 0.5) * 0.16, 0.0, 1.0)
			var aov := clampf(0.84 + n_big * 0.16 - stain * 0.12, 0.0, 1.0)
			var r := clampf(0.88 + (n_fine - 0.5) * 0.08, 0.78, 0.97)

			alb.set_pixel(x, y, col)
			ao.set_pixel(x, y, Color(aov, aov, aov))
			rgh.set_pixel(x, y, Color(r, r, r))
			hgt.set_pixel(x, y, Color(h, h, h))

	return _finish_material("Mat_Plaster", alb, ao, rgh, hgt, 1.1, Vector3(0.55, 0.55, 0.55))


# --- 3. Balok kayu gelap (framing, brace, corbel, shutter) ---
func _make_timber() -> StandardMaterial3D:
	return _make_wood_base("Mat_Timber", Color(0.32, 0.21, 0.13), Color(0.47, 0.32, 0.19),
		4, 1.9, Vector3(1.0, 1.0, 1.0), 0.74, 0.92)


# --- 4. Kayu hangat (lantai papan, tangga, pintu, portal) ---
func _make_wood_warm() -> StandardMaterial3D:
	return _make_wood_base("Mat_Wood_Warm", Color(0.50, 0.34, 0.20), Color(0.66, 0.46, 0.27),
		6, 2.2, Vector3(1.0, 1.0, 1.0), 0.66, 0.86)


func _make_wood_base(nm: String, c_dark: Color, c_light: Color, planks: int,
		n_strength: float, uv_scale: Vector3, r_min: float, r_max: float) -> StandardMaterial3D:
	var s := TEX_SIZE
	var alb := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var ao := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(s, s, false, Image.FORMAT_RGBA8)

	for y in s:
		var fy := float(y) / float(s) * float(planks)
		var pi := int(floorf(fy))
		var pv: float = fy - float(pi)
		var seam_y := smoothstep(0.0, 0.08, minf(pv, 1.0 - pv))
		var plank_tone := _hash2(pi, 3, planks, 16)

		for x in s:
			var warp := (_fbm(x, y, 4, s) - 0.5) * 0.85
			var grain := 0.5 + 0.5 * sin((float(y) / float(s) * float(planks) * 9.0 + warp) * TAU)
			var grain2 := _fbm(x, y * 4, 6, s)
			var wear := _fbm(x + 61, y + 19, 6, s)

			var mix_v := clampf(grain * 0.45 + grain2 * 0.35 + plank_tone * 0.30, 0.0, 1.0)
			var col := c_dark.lerp(c_light, mix_v)
			# Variasi terkikis lembut
			col = col.lerp(c_dark.darkened(0.22), (1.0 - wear) * 0.25)
			col = c_dark.darkened(0.45).lerp(col, seam_y)

			var h := clampf(0.22 + seam_y * (0.48 + grain * 0.18 + grain2 * 0.12), 0.0, 1.0)
			var aov := clampf(0.45 + seam_y * 0.55 - (1.0 - grain) * 0.08, 0.0, 1.0)
			var r := clampf(lerpf(r_max, r_min, grain * 0.5 + wear * 0.5), r_min, r_max)

			alb.set_pixel(x, y, col)
			ao.set_pixel(x, y, Color(aov, aov, aov))
			rgh.set_pixel(x, y, Color(r, r, r))
			hgt.set_pixel(x, y, Color(h, h, h))

	return _finish_material(nm, alb, ao, rgh, hgt, n_strength, uv_scale)


# --- 5. Genteng slate abu-biru berlapis (sesuai referensi gambar 1, 3, 4, 6) ---
func _make_roof_slate() -> StandardMaterial3D:
	var s := TEX_SIZE
	var alb := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var ao := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(s, s, false, Image.FORMAT_RGBA8)

	var rows := 8
	var cols := 6
	for y in s:
		var fy := float(y) / float(s) * float(rows)
		var ri := int(floorf(fy))
		var v: float = fy - float(ri)
		var row_off := 0.5 if (ri % 2 == 1) else 0.0

		for x in s:
			var fx := float(x) / float(s) * float(cols) + row_off
			var ci := posmod(int(floorf(fx)), cols)
			var u: float = fx - floorf(fx)

			var seed_v := _hash2(ci, posmod(ri, rows), cols, rows)
			var tint_v := _hash2(ci + 5, posmod(ri, rows) + 11, cols, rows)
			var fine := _fbm(x, y, 16, s)
			var moss_n := _fbm(x + 13, y + 83, 4, s)

			var du := smoothstep(0.0, 0.06, minf(u, 1.0 - u))
			var dv_bot := smoothstep(0.0, 0.14, v)
			var mask := du * dv_bot

			# Variasi slate biru-abu, abu hangat, sedikit kemerahan & lumut
			var tile_col := Color(0.28, 0.32, 0.37).lerp(Color(0.41, 0.43, 0.46), seed_v)
			if tint_v > 0.78:
				tile_col = tile_col.lerp(Color(0.44, 0.35, 0.32), 0.42)
			elif tint_v < 0.18:
				tile_col = tile_col.lerp(Color(0.32, 0.39, 0.27), 0.45)
			var moss := clampf((moss_n - 0.58) * 3.0, 0.0, 1.0)
			tile_col = tile_col.lerp(Color(0.34, 0.41, 0.24), moss * 0.48)
			tile_col = tile_col.lightened((v - 0.5) * 0.10 + (fine - 0.5) * 0.08)

			var shadow_col := Color(0.14, 0.16, 0.19)
			var col := shadow_col.lerp(tile_col, 0.25 + mask * 0.75)
			var h := clampf(0.15 + du * (0.25 + v * 0.60), 0.0, 1.0)
			var aov := clampf(0.34 + mask * 0.66, 0.0, 1.0)
			var r := clampf(0.74 + (1.0 - fine) * 0.16 + moss * 0.08, 0.68, 0.96)

			alb.set_pixel(x, y, col)
			ao.set_pixel(x, y, Color(aov, aov, aov))
			rgh.set_pixel(x, y, Color(r, r, r))
			hgt.set_pixel(x, y, Color(h, h, h))

	return _finish_material("Mat_Roof_Slate", alb, ao, rgh, hgt, 3.2, Vector3(1.15, 1.15, 1.15))


# --- 6. Bubungan terakota (ridge cap) ---
func _make_roof_ridge() -> StandardMaterial3D:
	var s := TEX_SIZE
	var alb := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var ao := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(s, s, false, Image.FORMAT_RGBA8)

	var segs := 6
	for y in s:
		var arch := sin(float(y) / float(s) * PI)
		for x in s:
			var fx := float(x) / float(s) * float(segs)
			var si := int(floorf(fx))
			var u: float = fx - float(si)
			var joint := smoothstep(0.0, 0.10, minf(u, 1.0 - u))
			var fine := _fbm(x, y, 12, s)
			var sv := _hash2(si, 9, segs, 16)

			var col := Color(0.58, 0.29, 0.20).lerp(Color(0.72, 0.40, 0.27), sv * 0.5 + arch * 0.5)
			col = Color(0.30, 0.16, 0.11).lerp(col, 0.30 + joint * 0.70)
			var h := clampf(0.18 + joint * (0.35 + arch * 0.47), 0.0, 1.0)
			var aov := clampf(0.42 + joint * 0.58, 0.0, 1.0)
			var r := clampf(0.72 + (fine - 0.5) * 0.16, 0.62, 0.90)

			alb.set_pixel(x, y, col)
			ao.set_pixel(x, y, Color(aov, aov, aov))
			rgh.set_pixel(x, y, Color(r, r, r))
			hgt.set_pixel(x, y, Color(h, h, h))

	return _finish_material("Mat_Roof_Ridge", alb, ao, rgh, hgt, 2.4, Vector3(1.0, 1.0, 1.0))


# --- 7. Kaca hangat berpendar motif diamond-leaded ---
func _make_glass_warm() -> StandardMaterial3D:
	var s := TEX_SIZE
	var alb := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var ao := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(s, s, false, Image.FORMAT_RGBA8)

	var cells := 4.0
	for y in s:
		for x in s:
			var u := float(x) / float(s) * cells
			var v := float(y) / float(s) * cells
			# Garis kisi timah diagonal membentuk belah ketupat (diamond lattice)
			var d1 := absf(fposmod(u + v, 1.0) - 0.5) * 2.0
			var d2 := absf(fposmod(u - v + cells * 2.0, 1.0) - 0.5) * 2.0
			var lattice := smoothstep(0.06, 0.15, minf(d1, d2))
			var glow_n := _fbm(x, y, 6, s)

			var glass_col := Color(0.95, 0.66, 0.28).lerp(Color(1.0, 0.86, 0.52), glow_n)
			var lead_col := Color(0.18, 0.14, 0.11)
			var col := lead_col.lerp(glass_col, lattice)
			var h := clampf(0.85 - lattice * 0.60, 0.0, 1.0)
			var aov := clampf(0.45 + lattice * 0.55, 0.0, 1.0)
			var r := clampf(lerpf(0.65, 0.18, lattice), 0.15, 0.70)

			alb.set_pixel(x, y, col)
			ao.set_pixel(x, y, Color(aov, aov, aov))
			rgh.set_pixel(x, y, Color(r, r, r))
			hgt.set_pixel(x, y, Color(h, h, h))

	return _finish_material("Mat_Glass_Warm", alb, ao, rgh, hgt, 1.8, Vector3(1.6, 1.6, 1.6),
		Color(1.0, 0.78, 0.40), 0.75)


# ============================================================
# HELPER NOISE & NORMAL MAP (100% tileable/periodic)
# ============================================================
func _hash2(ix: int, iy: int, px: int, py: int) -> float:
	var wx := posmod(ix, px)
	var wy := posmod(iy, py)
	var n := (wx * 374761393 + wy * 668265263) ^ 0x5bf03635
	n = ((n >> 13) ^ n) * 1274126177
	n = (n >> 16) ^ n
	return float(n & 0xFFFF) / 65535.0


func _vnoise(x: int, y: int, freq: int, size: int) -> float:
	var fx := float(x) / float(size) * float(freq)
	var fy := float(y) / float(size) * float(freq)
	var ix := int(floorf(fx))
	var iy := int(floorf(fy))
	var tx: float = fx - float(ix)
	var ty: float = fy - float(iy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a := _hash2(ix, iy, freq, freq)
	var b := _hash2(ix + 1, iy, freq, freq)
	var c := _hash2(ix, iy + 1, freq, freq)
	var d := _hash2(ix + 1, iy + 1, freq, freq)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


func _fbm(x: int, y: int, base_freq: int, size: int) -> float:
	var v := _vnoise(x, y, base_freq, size) * 0.60
	v += _vnoise(x, y, base_freq * 2, size) * 0.28
	v += _vnoise(x, y, base_freq * 4, size) * 0.12
	return v


func _height_to_normal(hgt: Image, strength: float) -> Image:
	var w := hgt.get_width()
	var h := hgt.get_height()
	var nrm := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var hl := hgt.get_pixel(posmod(x - 1, w), y).r
			var hr := hgt.get_pixel(posmod(x + 1, w), y).r
			var hu := hgt.get_pixel(x, posmod(y - 1, h)).r
			var hd := hgt.get_pixel(x, posmod(y + 1, h)).r
			var nv := Vector3((hl - hr) * strength, (hu - hd) * strength, 1.0).normalized()
			nrm.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	return nrm
