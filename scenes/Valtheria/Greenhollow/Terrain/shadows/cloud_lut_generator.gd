@tool
extends SceneTree
## Generator tekstur 512x512 seamless Perlin-Worley (cauliflower billow) khusus awan realistis Valtheria.
## Format RGBA8:
##   R = Macro Perlin-Worley (gumpalan cumulus besar membulat)
##   G = Medium Inverted Worley (kembang kol/billow tegas seperti awan cumulus congestus!)
##   B = Fine Inverted Worley (tepian kembang kol halus & detail serpihan awan)
##   A = Altocumulus/Stratocumulus broken sheet (hamparan awan pecah-pecah senja!)

const OUT_PATH := "res://scenes/Valtheria/Greenhollow/Terrain/textures/cloud_shape_lut.png"
const SZ := 512
const SEED := 5519


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	# Pre-generate tileable Worley (cellular distance) & Perlin layers
	var w_macro := _worley_fbm(SZ, 5, SEED + 1)
	var w_med := _worley_fbm(SZ, 12, SEED + 2)
	var w_fine := _worley_fbm(SZ, 26, SEED + 3)

	var p_macro := _simplex_l8(SEED + 10, 4.0, 3)
	var p_alto := _simplex_l8(SEED + 11, 8.0, 4)
	var p_alto2 := _simplex_l8(SEED + 12, 16.0, 2)

	var bytes := PackedByteArray()
	bytes.resize(SZ * SZ * 4)

	for i in SZ * SZ:
		var pm := float(p_macro[i]) / 255.0
		var wm := w_macro[i]
		var w2 := w_med[i]
		var w3 := w_fine[i]

		# R: Perlin-Worley (khas SIGGRAPH Horizon Zero Dawn: massa bulat berpunuk!)
		var pw := clampf(pm * 0.62 + wm * 0.55 - 0.14, 0.0, 1.0)
		pw = smoothstep(0.08, 0.92, pw)

		# G: Medium cauliflower billow (gabungan Worley 12 + 26 untuk gumpalan kembang kol tegas!)
		var billow := clampf(w2 * 0.72 + w3 * 0.28, 0.0, 1.0)
		billow = smoothstep(0.05, 0.95, billow)

		# B: Fine crisp cauliflower detail
		var fine := smoothstep(0.08, 0.94, w3)

		# A: Altocumulus / Stratocumulus broken patches (berombak & pecah-pecah seperti foto senja!)
		var pa := float(p_alto[i]) / 255.0
		var pa2 := float(p_alto2[i]) / 255.0
		var alto := clampf(pa * 0.58 + w2 * 0.26 + pa2 * 0.16, 0.0, 1.0)
		alto = smoothstep(0.14, 0.88, alto)

		bytes[i * 4]     = clampi(int(pw * 255.0 + 0.5), 0, 255)
		bytes[i * 4 + 1] = clampi(int(billow * 255.0 + 0.5), 0, 255)
		bytes[i * 4 + 2] = clampi(int(fine * 255.0 + 0.5), 0, 255)
		bytes[i * 4 + 3] = clampi(int(alto * 255.0 + 0.5), 0, 255)

	var img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, bytes)
	img.save_png(ProjectSettings.globalize_path(OUT_PATH))
	print("[CloudLUT] Selesai generate %dx%d Perlin-Worley LUT dalam %d ms -> %s" % [
		SZ, SZ, Time.get_ticks_msec() - t0, OUT_PATH
	])
	quit(0)


func _simplex_l8(seed_v: int, cycles: float, octaves: int) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_v
	n.frequency = cycles / float(SZ)
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_gain = 0.52
	n.fractal_lacunarity = 2.05
	var img := n.get_seamless_image(SZ, SZ, false, false, 0.15, true)
	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	return img.get_data()


func _worley_fbm(sz: int, grid_n: int, seed_v: int) -> PackedFloat32Array:
	# Tileable 2D Inverted Worley (1 - dist) -> menghasilkan kubah-kubah bulat seperti kembang kol awan!
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var pts := PackedVector2Array()
	pts.resize(grid_n * grid_n)
	for gy in grid_n:
		for gx in grid_n:
			pts[gy * grid_n + gx] = Vector2(
				float(gx) + rng.randf_range(0.08, 0.92),
				float(gy) + rng.randf_range(0.08, 0.92)
			)

	var out := PackedFloat32Array()
	out.resize(sz * sz)
	var inv_sz := float(grid_n) / float(sz)
	for py in sz:
		var fy := (float(py) + 0.5) * inv_sz
		var cy := int(floor(fy))
		var row := py * sz
		for px in sz:
			var fx := (float(px) + 0.5) * inv_sz
			var cx := int(floor(fx))
			var min_d2 := 10.0
			for oy in range(-1, 2):
				var ny := posmod(cy + oy, grid_n)
				var shift_y := float(cy + oy - ny)
				for ox in range(-1, 2):
					var nx := posmod(cx + ox, grid_n)
					var shift_x := float(cx + ox - nx)
					var p := pts[ny * grid_n + nx] + Vector2(shift_x, shift_y)
					var dx := fx - p.x
					var dy := fy - p.y
					var d2 := dx * dx + dy * dy
					if d2 < min_d2:
						min_d2 = d2
			# Inverted Euclidean -> 1.0 di puncak kubah bulat, 0.0 di celah antar gumpalan!
			var d := clampf(1.0 - sqrt(min_d2) * 1.08, 0.0, 1.0)
			out[row + px] = d * d * (3.0 - 2.0 * d)
	return out
