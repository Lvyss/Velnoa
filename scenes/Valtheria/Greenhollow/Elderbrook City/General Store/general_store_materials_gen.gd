@tool
extends RefCounted
## general_store_materials_gen.gd -- Generator Tekstur Lukis Procedural PBR untuk General Store
## Tidak mengubah mesh/geometry yang sudah ada!
## Semua material memakai uv1_triplanar (local object-space) agar langsung pas di mesh .res tanpa UV,
## tetap rapi saat bangunan diputar di Greenhollow.tscn.tscn.
## Semua tekstur 256x256 seamless/tileable -> disimpan ke General Store/textures/ & General Store/materials/

const TEX_SIZE := 256
const BASE_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/General Store/"
const TEX_DIR := BASE_DIR + "textures/"
const MAT_DIR := BASE_DIR + "materials/"


func build_all_materials() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEX_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))

	var specs: Array = [
		["GS_Stone", "stone", Color(0.50, 0.48, 0.46), Color(0.36, 0.35, 0.36), Color(0.18, 0.17, 0.17), 0.90, 0.0, 2.2, Vector3(0.45, 0.45, 0.45), 4.0],
		["GS_Stone_Dark", "stone", Color(0.38, 0.36, 0.34), Color(0.27, 0.26, 0.25), Color(0.14, 0.13, 0.13), 0.92, 0.0, 2.4, Vector3(0.52, 0.52, 0.52), 4.0],
		["GS_Timber_Dark", "wood_beam", Color(0.28, 0.19, 0.12), Color(0.20, 0.13, 0.08), Color(0.10, 0.06, 0.04), 0.82, 0.0, 1.8, Vector3(0.55, 0.55, 0.55), 6.0],
		["GS_Wood_Plank", "plank", Color(0.49, 0.33, 0.20), Color(0.38, 0.25, 0.15), Color(0.15, 0.09, 0.05), 0.80, 0.0, 1.9, Vector3(0.55, 0.55, 0.55), 6.0],
		["GS_Wood_Light", "plank", Color(0.58, 0.41, 0.25), Color(0.46, 0.31, 0.19), Color(0.20, 0.13, 0.08), 0.76, 0.0, 1.5, Vector3(0.85, 0.85, 0.85), 6.0],
		["GS_Roof_Thatch", "thatch", Color(0.82, 0.68, 0.38), Color(0.62, 0.47, 0.24), Color(0.30, 0.21, 0.10), 0.92, 0.0, 2.4, Vector3(0.42, 0.42, 0.42), 3.0],
		["GS_Roof_Wood", "plank", Color(0.50, 0.34, 0.21), Color(0.39, 0.25, 0.15), Color(0.14, 0.08, 0.04), 0.84, 0.0, 2.0, Vector3(0.55, 0.55, 0.55), 5.0],
		["GS_Wicker_Burlap", "weave", Color(0.64, 0.51, 0.32), Color(0.50, 0.39, 0.24), Color(0.24, 0.18, 0.10), 0.92, 0.0, 1.8, Vector3(1.6, 1.6, 1.6), 5.0],
		["GS_Iron", "metal", Color(0.24, 0.25, 0.27), Color(0.17, 0.18, 0.20), Color(0.10, 0.10, 0.11), 0.42, 0.80, 1.4, Vector3(1.2, 1.2, 1.2), 5.0],
		["GS_Cloth_Red", "weave", Color(0.62, 0.17, 0.15), Color(0.46, 0.12, 0.11), Color(0.22, 0.06, 0.06), 0.92, 0.0, 1.1, Vector3(1.8, 1.8, 1.8), 5.0],
		["GS_Leather", "grain", Color(0.42, 0.24, 0.13), Color(0.32, 0.17, 0.09), Color(0.18, 0.10, 0.05), 0.68, 0.0, 1.1, Vector3(1.5, 1.5, 1.5), 5.0],
		["GS_Terracotta", "grain", Color(0.66, 0.35, 0.23), Color(0.54, 0.27, 0.17), Color(0.30, 0.14, 0.09), 0.82, 0.0, 1.2, Vector3(1.4, 1.4, 1.4), 4.0],
		["GS_Herb_Green", "foliage", Color(0.30, 0.46, 0.22), Color(0.20, 0.34, 0.15), Color(0.11, 0.19, 0.08), 0.88, 0.0, 1.5, Vector3(2.2, 2.2, 2.2), 4.0],
		["GS_Food_Warm", "grain", Color(0.76, 0.56, 0.30), Color(0.62, 0.41, 0.20), Color(0.35, 0.21, 0.09), 0.84, 0.0, 1.2, Vector3(2.0, 2.0, 2.0), 4.0],
		["GS_Paper", "grain", Color(0.84, 0.78, 0.66), Color(0.74, 0.67, 0.54), Color(0.50, 0.44, 0.34), 0.88, 0.0, 0.6, Vector3(1.8, 1.8, 1.8), 4.0],
		["GS_Gold", "metal", Color(0.86, 0.68, 0.25), Color(0.70, 0.52, 0.16), Color(0.40, 0.28, 0.08), 0.32, 0.90, 0.9, Vector3(2.0, 2.0, 2.0), 5.0],
		["GS_Glass_Water", "grain", Color(0.46, 0.68, 0.74), Color(0.34, 0.54, 0.62), Color(0.20, 0.34, 0.42), 0.14, 0.12, 0.4, Vector3(1.5, 1.5, 1.5), 4.0],
		["GS_Ash", "grain", Color(0.22, 0.21, 0.21), Color(0.14, 0.13, 0.14), Color(0.08, 0.08, 0.09), 0.96, 0.0, 1.3, Vector3(1.8, 1.8, 1.8), 4.0],
		["GS_Glow_Amber", "glow", Color(1.00, 0.78, 0.42), Color(0.96, 0.62, 0.24), Color(0.85, 0.45, 0.12), 0.45, 0.0, 0.4, Vector3(1.0, 1.0, 1.0), 4.0],
	]

	# Tahap 1: simpan semua PNG seamless ke disk
	var png_paths := PackedStringArray()
	var built_meta: Array = []
	for sp in specs:
		var nm: String = sp[0]
		var kind: String = sp[1]
		var col_a: Color = sp[2]
		var col_b: Color = sp[3]
		var col_gap: Color = sp[4]
		var imgs := _generate_maps(kind, col_a, col_b, col_gap, float(sp[5]))
		var alb: Image = imgs[0]
		var ao: Image = imgs[1]
		var rgh: Image = imgs[2]
		var hgt: Image = imgs[3]
		var nrm := _height_to_normal(hgt, float(sp[7]))
		alb.generate_mipmaps()
		ao.generate_mipmaps()
		rgh.generate_mipmaps()
		nrm.generate_mipmaps()

		var res_base := TEX_DIR + nm.to_lower()
		var abs_base := ProjectSettings.globalize_path(res_base)
		alb.save_png(abs_base + "_albedo.png")
		ao.save_png(abs_base + "_ao.png")
		rgh.save_png(abs_base + "_rough.png")
		nrm.save_png(abs_base + "_normal.png")

		png_paths.append(res_base + "_albedo.png")
		png_paths.append(res_base + "_ao.png")
		png_paths.append(res_base + "_rough.png")
		png_paths.append(res_base + "_normal.png")
		built_meta.append([sp, res_base, alb, ao, rgh, nrm])

	# Tahap 2: daftarkan & impor PNG agar file .tres ringan (bukan embedded raw bytes!)
	if Engine.is_editor_hint():
		var fs := EditorInterface.get_resource_filesystem()
		for p in png_paths:
			fs.update_file(p)
		fs.reimport_files(png_paths)

	# Tahap 3: susun & simpan file .tres StandardMaterial3D (triplanar local object-space)
	var mats: Dictionary = {}
	var fallback_count := 0
	for entry in built_meta:
		var sp: Array = entry[0]
		var nm: String = sp[0]
		var kind: String = sp[1]
		var col_a: Color = sp[2]
		var metallic_val: float = float(sp[6])
		var uv_sc: Vector3 = sp[8]
		var tri_sharp: float = float(sp[9])
		var res_base: String = entry[1]

		var m := StandardMaterial3D.new()
		m.resource_name = nm
		var alb_res := _load_or_fallback(res_base + "_albedo.png", entry[2])
		if alb_res is ImageTexture:
			fallback_count += 1
		m.albedo_texture = alb_res
		m.ao_enabled = true
		m.ao_texture = _load_or_fallback(res_base + "_ao.png", entry[3])
		m.ao_light_affect = 0.50
		m.metallic = metallic_val
		m.roughness = 1.0
		m.roughness_texture = _load_or_fallback(res_base + "_rough.png", entry[4])
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.normal_enabled = true
		m.normal_texture = _load_or_fallback(res_base + "_normal.png", entry[5])
		m.normal_scale = 1.0
		m.uv1_triplanar = true
		m.uv1_world_triplanar = false
		m.uv1_triplanar_sharpness = tri_sharp
		m.uv1_scale = uv_sc
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if kind == "glow":
			m.emission_enabled = true
			m.emission = col_a
			m.emission_texture = m.albedo_texture
			m.emission_energy_multiplier = 2.2
		if nm == "GS_Glass_Water":
			m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX

		var mat_path := MAT_DIR + nm.to_lower() + ".tres"
		ResourceSaver.save(m, mat_path)
		m.take_over_path(mat_path)
		mats[nm] = m

	if fallback_count > 0:
		print("general_store_materials_gen: %d tekstur baru belum terimpor — jalankan script sekali lagi setelah impor selesai agar file .tres ringan." % fallback_count)

	return mats


func _load_or_fallback(res_path: String, img: Image) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var tex := ResourceLoader.load(res_path, "Texture2D") as Texture2D
		if tex != null:
			return tex
	return ImageTexture.create_from_image(img)


func _generate_maps(kind: String, col_a: Color, col_b: Color, col_gap: Color, base_rough: float) -> Array:
	var s := TEX_SIZE
	var alb := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var ao := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var rgh := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(s, s, false, Image.FORMAT_RGBA8)

	for y in s:
		var vy: float = float(y) / float(s)
		for x in s:
			var ux: float = float(x) / float(s)
			var n_lo: float = _fbm(ux * 6.0, vy * 6.0, 6, 3)
			var n_hi: float = _fbm(ux * 20.0, vy * 20.0, 20, 2)
			var h: float = 0.5
			var ao_v: float = 1.0
			var c: Color = col_a.lerp(col_b, n_lo)
			var r_v: float = base_rough + (n_hi - 0.5) * 0.14

			if kind == "stone":
				var rows: int = 6
				var cols: int = 4
				var fy: float = vy * float(rows)
				var ri: int = int(floorf(fy))
				var lv: float = fy - float(ri)
				var off: float = 0.5 if (ri % 2 == 1) else 0.0
				off += (_hash2(ri, 13, rows, 32) - 0.5) * 0.22
				var fx: float = ux * float(cols) + off
				var ci: int = posmod(int(floorf(fx)), cols)
				var lu: float = fx - floorf(fx)
				var gap_x: float = 0.055
				var gap_y: float = 0.085
				var dx: float = minf(lu, 1.0 - lu)
				var dy: float = minf(lv, 1.0 - lv)
				var mortar_x: float = smoothstep(gap_x * 0.35, gap_x * 1.4, dx)
				var mortar_y: float = smoothstep(gap_y * 0.35, gap_y * 1.4, dy)
				var mask: float = mortar_x * mortar_y
				var tone: float = _hash2(ci, ri, cols, rows)
				var stone_c: Color = col_a.lerp(col_b, tone) * (0.88 + 0.22 * n_hi)
				c = col_gap.lerp(stone_c, mask)
				h = 0.18 + mask * (0.62 + 0.20 * n_hi)
				ao_v = 0.42 + mask * 0.58
				r_v = base_rough + (1.0 - mask) * 0.08 + (n_hi - 0.5) * 0.10

			elif kind == "thatch":
				# Atap jerami berlapis organik (halus, bukan zig-zag teratur)
				var courses: int = 5
				var wave: float = sin(ux * TAU * 4.0 + 0.4) * 0.035 + sin(ux * TAU * 9.0 + 1.8) * 0.025 + sin(ux * TAU * 19.0 + 0.9) * 0.015
				var fy_t: float = vy * float(courses) + wave
				var ci_t: int = posmod(int(floorf(fy_t)), courses)
				var lv_t: float = fy_t - floorf(fy_t)
				# Serat jerami halus menurun searah lereng atap
				var straw_hi: float = _fbm(ux * 64.0 + float(ci_t) * 1.7, vy * 8.0, 64, 3)
				var straw_md: float = _fbm(ux * 24.0 + float(ci_t) * 3.1, vy * 12.0, 24, 2)
				var streak: float = _fbm(ux * 96.0 + float(ci_t) * 2.3, vy * 4.0, 96, 2)
				# Bayangan bawah tipis & ujung berjumbai lembut
				var fray_off: float = (streak - 0.5) * 0.18 + (straw_hi - 0.5) * 0.12
				var layer_shadow: float = smoothstep(0.0, 0.22, lv_t + fray_off)
				var layer_tone: float = _hash2(ci_t, 5, courses, 16)
				var straw_c: Color = col_a.lerp(col_b, straw_hi * 0.45 + straw_md * 0.25 + streak * 0.18 + layer_tone * 0.12)
				straw_c = straw_c * (0.80 + 0.26 * lv_t) * (0.90 + 0.18 * streak)
				c = col_gap.lerp(straw_c, layer_shadow)
				h = (0.18 + 0.54 * lv_t + 0.16 * straw_hi + 0.12 * streak) * (0.35 + 0.65 * layer_shadow)
				ao_v = 0.42 + 0.58 * layer_shadow * (0.80 + 0.20 * straw_hi)
				r_v = base_rough + (0.06 - 0.10 * straw_hi) + (1.0 - layer_shadow) * 0.05

			elif kind == "roof":
				var rows_r: int = 8
				var cols_r: int = 6
				var fyr: float = vy * float(rows_r)
				var rir: int = int(floorf(fyr))
				var lvr: float = fyr - float(rir)
				var offr: float = 0.5 if (rir % 2 == 1) else 0.0
				var fxr: float = ux * float(cols_r) + offr
				var cir: int = posmod(int(floorf(fxr)), cols_r)
				var lur: float = fxr - floorf(fxr)
				var edge_x: float = smoothstep(0.02, 0.09, minf(lur, 1.0 - lur))
				var step_y: float = smoothstep(0.0, 0.18, lvr)
				var tone_r: float = _hash2(cir, rir, cols_r, rows_r)
				var tile_c: Color = col_a.lerp(col_b, tone_r)
				tile_c = tile_c * (0.74 + 0.38 * lvr) * (0.92 + 0.14 * n_hi)
				c = col_gap.lerp(tile_c, edge_x * step_y)
				h = (0.15 + 0.85 * lvr) * edge_x
				ao_v = 0.48 + 0.52 * step_y * edge_x
				r_v = base_rough + (0.10 - 0.12 * lvr) + (n_hi - 0.5) * 0.08

			elif kind == "plank":
				var planks: int = 6
				var fpx: float = ux * float(planks)
				var pi: int = posmod(int(floorf(fpx)), planks)
				var lu_p: float = fpx - floorf(fpx)
				var edge_p: float = smoothstep(0.015, 0.07, minf(lu_p, 1.0 - lu_p))
				var seam_y: float = fmod(vy + _hash2(pi, 7, planks, 16), 1.0)
				var cut_p: float = smoothstep(0.005, 0.025, minf(seam_y, 1.0 - seam_y))
				var mask_p: float = edge_p * cut_p
				var grain_p: float = _fbm(ux * 28.0 + float(pi) * 2.1, vy * 4.0, 28, 3)
				var tone_p: float = _hash2(pi, 3, planks, 8)
				var wood_c: Color = col_a.lerp(col_b, tone_p * 0.6 + grain_p * 0.4) * (0.90 + 0.18 * n_hi)
				c = col_gap.lerp(wood_c, mask_p)
				h = 0.20 + mask_p * (0.58 + 0.22 * grain_p)
				ao_v = 0.48 + mask_p * 0.52
				r_v = base_rough + (grain_p - 0.5) * 0.16

			elif kind == "wood_beam":
				var grain_b: float = _fbm(ux * 4.0, vy * 28.0, 28, 3)
				c = col_a.lerp(col_b, grain_b) * (0.90 + 0.18 * n_lo)
				h = 0.35 + grain_b * 0.55
				ao_v = 0.72 + grain_b * 0.28
				r_v = base_rough + (grain_b - 0.5) * 0.15

			elif kind == "weave":
				var w_u: float = sin(ux * TAU * 12.0) * 0.5 + 0.5
				var w_v: float = sin(vy * TAU * 12.0) * 0.5 + 0.5
				var cell_a: int = posmod(int(floorf(ux * 12.0)) + int(floorf(vy * 12.0)), 2)
				var warp: float = w_u if cell_a == 0 else w_v
				var cross: float = w_v if cell_a == 0 else w_u
				var weave_h: float = 0.28 + 0.62 * warp * (0.55 + 0.45 * cross)
				c = col_gap.lerp(col_a.lerp(col_b, n_lo), clampf(weave_h, 0.0, 1.0)) * (0.90 + 0.16 * n_hi)
				h = weave_h
				ao_v = 0.52 + 0.48 * weave_h
				r_v = base_rough + (n_hi - 0.5) * 0.10

			elif kind == "metal":
				var dent: float = _fbm(ux * 10.0, vy * 10.0, 10, 3)
				var scratch: float = _fbm(ux * 32.0, vy * 6.0, 32, 2)
				c = col_a.lerp(col_b, dent * 0.7 + scratch * 0.3) * (0.90 + 0.18 * scratch)
				h = 0.35 + dent * 0.45 + scratch * 0.20
				ao_v = 0.75 + dent * 0.25
				r_v = base_rough + (dent - 0.5) * 0.18

			elif kind == "foliage":
				var lf: float = _fbm(ux * 14.0, vy * 14.0, 14, 3)
				c = col_gap.lerp(col_a.lerp(col_b, lf), smoothstep(0.18, 0.65, lf))
				h = lf
				ao_v = 0.48 + 0.52 * lf
				r_v = base_rough + (n_hi - 0.5) * 0.12

			elif kind == "glow":
				var dx_g: float = ux - 0.5
				var dy_g: float = vy - 0.5
				var rad: float = clampf(1.0 - sqrt(dx_g * dx_g + dy_g * dy_g) * 1.4, 0.0, 1.0)
				c = col_b.lerp(col_a, rad * 0.75 + n_lo * 0.25)
				h = 0.5
				ao_v = 1.0
				r_v = base_rough

			else: # "grain"
				c = col_a.lerp(col_b, n_lo * 0.65 + n_hi * 0.35)
				h = 0.35 + n_lo * 0.40 + n_hi * 0.25
				ao_v = 0.78 + n_lo * 0.22
				r_v = base_rough + (n_hi - 0.5) * 0.12

			alb.set_pixel(x, y, Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0), 1.0))
			ao_v = clampf(ao_v, 0.0, 1.0)
			ao.set_pixel(x, y, Color(ao_v, ao_v, ao_v, 1.0))
			r_v = clampf(r_v, 0.06, 1.0)
			rgh.set_pixel(x, y, Color(r_v, r_v, r_v, 1.0))
			h = clampf(h, 0.0, 1.0)
			hgt.set_pixel(x, y, Color(h, h, h, 1.0))

	return [alb, ao, rgh, hgt]


func _height_to_normal(hgt: Image, strength: float) -> Image:
	var s := hgt.get_width()
	var nrm := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		var ym := posmod(y - 1, s)
		var yp := posmod(y + 1, s)
		for x in s:
			var xm := posmod(x - 1, s)
			var xp := posmod(x + 1, s)
			var hl: float = hgt.get_pixel(xm, y).r
			var hr: float = hgt.get_pixel(xp, y).r
			var hu: float = hgt.get_pixel(x, ym).r
			var hd: float = hgt.get_pixel(x, yp).r
			var dx: float = (hl - hr) * strength
			var dy: float = (hu - hd) * strength
			var n := Vector3(dx, dy, 1.0).normalized()
			nrm.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return nrm


func _hash2(ix: int, iy: int, px: int, py: int) -> float:
	var wx: int = posmod(ix, px)
	var wy: int = posmod(iy, py)
	var h: int = (wx * 374761393 + wy * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0


func _value_noise(x: float, y: float, period: int) -> float:
	var x0: int = int(floorf(x))
	var y0: int = int(floorf(y))
	var fx: float = x - float(x0)
	var fy: float = y - float(y0)
	var sx: float = fx * fx * (3.0 - 2.0 * fx)
	var sy: float = fy * fy * (3.0 - 2.0 * fy)
	var n00: float = _hash2(x0, y0, period, period)
	var n10: float = _hash2(x0 + 1, y0, period, period)
	var n01: float = _hash2(x0, y0 + 1, period, period)
	var n11: float = _hash2(x0 + 1, y0 + 1, period, period)
	return lerpf(lerpf(n00, n10, sx), lerpf(n01, n11, sx), sy)


func _fbm(x: float, y: float, period: int, octaves: int) -> float:
	var sum: float = 0.0
	var amp: float = 0.5
	var norm: float = 0.0
	var freq: float = 1.0
	var p: int = period
	for _i in octaves:
		sum += _value_noise(x * freq, y * freq, p) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.0
		p *= 2
	return sum / maxf(norm, 0.0001)
