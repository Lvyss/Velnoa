@tool
extends EditorScript
# roads_generator_textures.gd
# Menghasilkan tekstur tileable terpisah (Grass, Dirt, Cobble, Plaza) + roads_mat.tres
# Format *_height_rough.png: R = roughness, G = height (height-blend), B = AO
# Cobble & Plaza memakai fungsi batu + palet + relief fisik yang IDENTIK agar tema 100% seiras.

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Roads/"
const SHADER_PATH := OUT_DIR + "roads.gdshader"
const MAT_PATH := OUT_DIR + "roads_mat.tres"
const Pal = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_palette.gd")

const SIZE := 512
const PLAZA_SIZE := 1024
const PLAZA_TEX_HALF := 10.0
const SEED := 4242

const GRASS_TILE_M := 6.0
const DIRT_TILE_M := 4.5
const COBBLE_TILE_M := 2.0

# ---------------- PALET GRASS (olive-sage alami ala referensi, tidak neon) ----------------
const GRASS_DEEP := Color(0.18, 0.26, 0.09)
const GRASS_BASE := Color(0.28, 0.37, 0.13)
const GRASS_WARM := Color(0.39, 0.44, 0.15)
const GRASS_SLOPE_STRENGTH := 0.22

# ---------------- PALET DIRT (tanah hangat lembut tanpa bintik kontras) ----------------
const DIRT_DARK := Color(0.39, 0.29, 0.18)
const DIRT_MID := Color(0.51, 0.40, 0.27)
const DIRT_LIGHT := Color(0.62, 0.51, 0.36)
const DIRT_SLOPE_STRENGTH := 0.16

# ---------------- PALET BATU (100% tersinkron ke ElderbrookMaterialPalette STONE_COBBLE + celah dalam!) ----------------
const STONE_COL := Color(0.41, 0.39, 0.355) # Warm olive-grey limestone senada Walls!
const GROUT_COL := Color(0.115, 0.104, 0.092) # Pal.STONE_MORTAR_DARK identik dengan Walls
const COB_ROWS := 4
const COB_MIN_PER_ROW := 3
const COB_MAX_PER_ROW := 4
const STONE_GROUT_M := 0.024
const STONE_BEVEL_M := 0.048
const STONE_CORNER_M := 0.046
const STONE_WARP_M := 0.011
const STONE_SLOPE_STRENGTH := 0.18


func _noise_bytes(seed_v: int, cycles_x: float, cycles_y: float, octaves: int) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_v
	n.frequency = 1.0 / float(SIZE)
	if octaves > 1:
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = octaves
		n.fractal_gain = 0.5
	else:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	# Gunakan domain scaling sederhana via get_seamless_image lalu resample bila perlu,
	# atau gunakan frekuensi rata-rata dan sampling bilinear untuk anisotropi.
	n.frequency = maxf(cycles_x, cycles_y) / float(SIZE)
	var img := n.get_seamless_image(SIZE, SIZE, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


func _new_arrays(sz: int = SIZE) -> Dictionary:
	var cnt := sz * sz
	var alb := PackedColorArray()
	alb.resize(cnt)
	var h := PackedFloat32Array()
	h.resize(cnt)
	var rg := PackedFloat32Array()
	rg.resize(cnt)
	var ao := PackedFloat32Array()
	ao.resize(cnt)
	ao.fill(1.0)
	return {"alb": alb, "h": h, "rgh": rg, "ao": ao, "size": sz}


# ---------------- GRASS (sapuan helai rumput terarah + gradasi + bunga liar mungil) ----------------
func _make_grass() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 100
	var n_big := _noise_bytes(SEED + 101, 3.0, 3.0, 3)
	var n_mid := _noise_bytes(SEED + 102, 10.0, 10.0, 3)
	var n_tuft := _noise_bytes(SEED + 103, 28.0, 28.0, 2)
	var n_fine := _noise_bytes(SEED + 104, 72.0, 72.0, 2)

	var d := _new_arrays()
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rg: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]

	# Sample anisotropik untuk menciptakan sapuan helai rumput miring
	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var big := float(n_big[i]) / 255.0
			var mid := float(n_mid[i]) / 255.0

			# Stretch pada sumbu Y (helai rumput memanjang) + sedikit miring
			var sx := posmod(x * 2 + int(y * 0.35), SIZE)
			var sy := posmod(int(y * 0.5), SIZE)
			var blade_a := float(n_tuft[sy * SIZE + sx]) / 255.0

			var sx2 := posmod(x * 3 - int(y * 0.25), SIZE)
			var sy2 := posmod(int(y * 0.65), SIZE)
			var blade_b := float(n_fine[sy2 * SIZE + sx2]) / 255.0

			var blades := clampf(blade_a * 0.62 + blade_b * 0.38, 0.0, 1.0)
			var c := GRASS_BASE.lerp(GRASS_WARM, smoothstep(0.32, 0.72, big))
			c = c.lerp(GRASS_DEEP, smoothstep(0.48, 0.85, 1.0 - mid) * 0.55)
			c *= 0.86 + blades * 0.26

			alb[i] = c
			# Helai rumput lebih tinggi agar menyembul organik di pinggir jalan
			h[i] = clampf(0.15 + mid * 0.30 + blades * 0.52, 0.0, 1.0)
			rg[i] = 0.89 + (1.0 - blades) * 0.08
			ao[i] = 0.62 + blades * 0.38

	# Kelompok bunga liar halus (putih, kuning lembut, biru lavender)
	for _c in 10:
		var cx := rng.randf() * SIZE
		var cy := rng.randf() * SIZE
		var kind := rng.randi() % 3
		var fcol := Color(0.86, 0.84, 0.48)
		if kind == 1:
			fcol = Color(0.76, 0.80, 0.90)
		elif kind == 2:
			fcol = Color(0.90, 0.89, 0.83)
		for _b in rng.randi_range(3, 6):
			var fx := int(cx + rng.randf_range(-6.0, 6.0))
			var fy := int(cy + rng.randf_range(-6.0, 6.0))
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if abs(dx) + abs(dy) > 1:
						continue
					var px := posmod(fx + dx, SIZE)
					var py := posmod(fy + dy, SIZE)
					var idx := py * SIZE + px
					var w := 0.65 if (dx == 0 and dy == 0) else 0.25
					alb[idx] = alb[idx].lerp(fcol, w)
					h[idx] = minf(1.0, h[idx] + 0.14 * w)

	d["strength"] = GRASS_SLOPE_STRENGTH
	d["meters"] = GRASS_TILE_M
	return d


# ---------------- DIRT (lembut menyatu, gradasi hangat tanpa titik kerikil keras) ----------------
func _make_dirt() -> Dictionary:
	var n_big := _noise_bytes(SEED + 11, 3.0, 3.0, 3)
	var n_mid := _noise_bytes(SEED + 12, 10.0, 10.0, 3)
	var n_fine := _noise_bytes(SEED + 13, 46.0, 46.0, 2)
	var n_grit := _noise_bytes(SEED + 14, 85.0, 85.0, 1)

	var d := _new_arrays()
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rg: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]

	for i in SIZE * SIZE:
		var big := float(n_big[i]) / 255.0
		var mid := float(n_mid[i]) / 255.0
		var fine := float(n_fine[i]) / 255.0
		var grit := float(n_grit[i]) / 255.0

		var t := clampf(big * 0.52 + mid * 0.34 + fine * 0.14, 0.0, 1.0)
		var c := DIRT_DARK.lerp(DIRT_MID, smoothstep(0.22, 0.55, t))
		c = c.lerp(DIRT_LIGHT, smoothstep(0.55, 0.86, t))
		# Tekstur butiran sangat halus
		c *= 0.94 + fine * 0.08 + grit * 0.04
		# Sedikit bintik tanah gelap halus (bukan kerikil putih!)
		if grit < 0.10:
			c = c.lerp(DIRT_DARK * 0.86, (0.10 - grit) * 3.0)

		alb[i] = c
		h[i] = clampf(0.20 + big * 0.24 + mid * 0.24 + fine * 0.16, 0.0, 1.0)
		rg[i] = 0.90 + fine * 0.07
		ao[i] = 0.72 + mid * 0.28

	d["strength"] = DIRT_SLOPE_STRENGTH
	d["meters"] = DIRT_TILE_M
	return d


# ---------------- FUNGSI BATU BERSAMA (dipakai Cobble & Plaza agar tema 100% seiras) ----------------
func _eval_stone_pixel(
	px_in_stone_x: float, px_in_stone_y: float,
	stone_w_m: float, stone_h_m: float,
	sc: Color, stone_base_h: float, tlx: float, tly: float,
	grain: float, blot: float
) -> Array:
	# Jarak dari tepi batu dengan sudut membulat lembut (rounded box SDF dalam meter)
	var hx := stone_w_m * 0.5 - STONE_GROUT_M * 0.5
	var hy := stone_h_m * 0.5 - STONE_GROUT_M * 0.5
	var r_c := minf(STONE_CORNER_M, minf(hx, hy) * 0.45)
	var qx := absf(px_in_stone_x) - (hx - r_c)
	var qy := absf(px_in_stone_y) - (hy - r_c)
	var out_d := Vector2(maxf(qx, 0.0), maxf(qy, 0.0)).length() + minf(maxf(qx, qy), 0.0) - r_c
	var dist_inside := -out_d

	if dist_inside <= 0.0:
		# Celah gelap dalam identik dengan Walls
		var gc := GROUT_COL * (0.86 + 0.16 * grain)
		var h := 0.02 + grain * 0.02
		return [gc, h, 0.98, 0.16]

	# Muka batu datar-pahat + chamfer 45 derajat + gradasi celah melebur halus (identik Walls!)
	var s := clampf(dist_inside / STONE_BEVEL_M, 0.0, 1.0)
	var nx := clampf(px_in_stone_x / maxf(hx, 0.01), -1.0, 1.0)
	var ny := clampf(px_in_stone_y / maxf(hy, 0.01), -1.0, 1.0)
	var tilt := tlx * nx * 0.25 + tly * ny * 0.25

	var elev_shade := 0.92 + stone_base_h * 0.14
	var h := clampf(0.10 + s * (0.76 + stone_base_h * 0.10 + tilt * 0.03 + grain * 0.025), 0.06, 0.98)
	var grad := lerpf(0.28, 1.0, smoothstep(0.05, 0.92, s))
	var c := sc * elev_shade * grad
	c *= 0.94 + 0.12 * grain
	c = c.lerp(c * 0.90, smoothstep(0.55, 0.84, blot))
	var rgh := 0.85 + grain * 0.08 + (1.0 - s) * 0.07
	var ao := clampf(lerpf(0.16, 1.0, smoothstep(0.04, 0.90, s)), 0.12, 1.0)
	return [c, h, rgh, ao]


# ---------------- COBBLE (jalan bata cabang) ----------------
func _make_cobble() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 2
	var n_wu := _noise_bytes(SEED + 21, 5.0, 5.0, 2)
	var n_wv := _noise_bytes(SEED + 22, 5.0, 5.0, 2)
	var n_grain := _noise_bytes(SEED + 23, 40.0, 40.0, 2)
	var n_blot := _noise_bytes(SEED + 24, 8.0, 8.0, 3)

	var bounds: Array = []
	var off := PackedFloat32Array()
	var stone_col: Array = []
	var stone_h: Array = []
	var tlx: Array = []
	var tly: Array = []

	for r in COB_ROWS:
		var n := rng.randi_range(COB_MIN_PER_ROW, COB_MAX_PER_ROW)
		var ws := PackedFloat32Array()
		var sum := 0.0
		for i in n:
			var w := rng.randf_range(0.78, 1.22)
			ws.append(w)
			sum += w
		var cum := PackedFloat32Array([0.0])
		var acc := 0.0
		for i in n:
			acc += ws[i] / sum
			cum.append(acc)
		cum[n] = 1.0
		bounds.append(cum)
		off.append(0.5 / float(n) * float(r % 2) + rng.randf_range(-0.10, 0.10))

		var cols: Array = []
		var sh: Array = []
		var tx_a: Array = []
		var ty_a: Array = []
		for i in n:
			var br := rng.randf_range(0.88, 1.10)
			var shift := rng.randf_range(-0.008, 0.008)
			cols.append(Color(STONE_COL.r * br + shift, STONE_COL.g * br, STONE_COL.b * br - shift))
			# Tinggi batu seragam kokoh (0.68..0.96) agar tidak tenggelam cekung
			sh.append(rng.randf_range(0.68, 0.96))
			tx_a.append(rng.randf_range(-0.35, 0.35))
			ty_a.append(rng.randf_range(-0.35, 0.35))
		stone_col.append(cols)
		stone_h.append(sh)
		tlx.append(tx_a)
		tly.append(ty_a)

	var d := _new_arrays()
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rg: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]
	var row_h_m := COBBLE_TILE_M / float(COB_ROWS)
	var warp_uv := STONE_WARP_M / COBBLE_TILE_M

	for y in SIZE:
		for x in SIZE:
			var i := y * SIZE + x
			var u := (float(x) + 0.5) / float(SIZE) + (float(n_wu[i]) / 255.0 - 0.5) * 2.0 * warp_uv
			var v := (float(y) + 0.5) / float(SIZE) + (float(n_wv[i]) / 255.0 - 0.5) * 2.0 * warp_uv
			var vr := v * float(COB_ROWS)
			var rf := floorf(vr)
			var fy := vr - rf
			var r := posmod(int(rf), COB_ROWS)
			var uu := u - off[r]
			uu -= floorf(uu)
			var cum: PackedFloat32Array = bounds[r]
			var si := 0
			while si < cum.size() - 2 and uu >= cum[si + 1]:
				si += 1
			var sw := cum[si + 1] - cum[si]
			var fx := (uu - cum[si]) / sw

			var stone_w_m := sw * COBBLE_TILE_M
			var local_x := (fx - 0.5) * stone_w_m
			var local_y := (fy - 0.5) * row_h_m
			var res := _eval_stone_pixel(
				local_x, local_y, stone_w_m, row_h_m,
				stone_col[r][si], float(stone_h[r][si]), float(tlx[r][si]), float(tly[r][si]),
				float(n_grain[i]) / 255.0, float(n_blot[i]) / 255.0
			)
			alb[i] = res[0]
			h[i] = res[1]
			rg[i] = res[2]
			ao[i] = res[3]

	d["strength"] = STONE_SLOPE_STRENGTH
	d["meters"] = COBBLE_TILE_M
	return d


# ---------------- PLAZA (cincin konsentris, ukuran & tema IDENTIK dengan cobble) ----------------
func _make_plaza() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 3
	var ps := PLAZA_SIZE
	var n_wu := _noise_bytes(SEED + 31, 6.0, 6.0, 2)
	var n_wv := _noise_bytes(SEED + 32, 6.0, 6.0, 2)
	var n_grain := _noise_bytes(SEED + 33, 40.0, 40.0, 2)
	var n_blot := _noise_bytes(SEED + 34, 8.0, 8.0, 3)

	var ring_h_m := COBBLE_TILE_M / float(COB_ROWS)    # tepat 0.50 m sama dengan cobble!
	var stone_w_m := 0.58
	var center_r_m := 0.90
	var max_rings := int(ceil((PLAZA_TEX_HALF * 1.45) / ring_h_m)) + 2

	var ring_bounds: Array = []
	var ring_off := PackedFloat32Array()
	var ring_cols: Array = []
	var ring_sh: Array = []
	var ring_tx: Array = []
	var ring_ty: Array = []
	for ri in max_rings:
		var r_mid := center_r_m + (float(ri) + 0.5) * ring_h_m
		var n := maxi(8, int(round(TAU * r_mid / stone_w_m)))
		var ws := PackedFloat32Array()
		var sum := 0.0
		for j in n:
			var w := rng.randf_range(0.78, 1.22)
			ws.append(w)
			sum += w
		var cum := PackedFloat32Array([0.0])
		var acc := 0.0
		for j in n:
			acc += ws[j] / sum
			cum.append(acc)
		cum[n] = 1.0
		ring_bounds.append(cum)
		ring_off.append(0.5 / float(n) * float(ri % 2) + rng.randf_range(-0.08, 0.08))

		var cols: Array = []
		var sh: Array = []
		var tx_a: Array = []
		var ty_a: Array = []
		for j in n:
			var br := rng.randf_range(0.88, 1.10)
			var shift := rng.randf_range(-0.008, 0.008)
			cols.append(Color(STONE_COL.r * br + shift, STONE_COL.g * br, STONE_COL.b * br - shift))
			sh.append(rng.randf_range(0.68, 0.96))
			tx_a.append(rng.randf_range(-0.35, 0.35))
			ty_a.append(rng.randf_range(-0.35, 0.35))
		ring_cols.append(cols)
		ring_sh.append(sh)
		ring_tx.append(tx_a)
		ring_ty.append(ty_a)

	var d := _new_arrays(ps)
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rg: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]

	for py in ps:
		var wy := (float(py) + 0.5) / float(ps) * (PLAZA_TEX_HALF * 2.0) - PLAZA_TEX_HALF
		var ny := posmod(int(py * 2), SIZE)
		for px in ps:
			var wx := (float(px) + 0.5) / float(ps) * (PLAZA_TEX_HALF * 2.0) - PLAZA_TEX_HALF
			var nx := posmod(int(px * 2), SIZE)
			var ni := ny * SIZE + nx
			var i := py * ps + px

			var grain := float(n_grain[ni]) / 255.0
			var blot := float(n_blot[ni]) / 255.0
			var jx := (float(n_wu[ni]) / 255.0 - 0.5) * 2.0 * STONE_WARP_M
			var jy := (float(n_wv[ni]) / 255.0 - 0.5) * 2.0 * STONE_WARP_M
			var p := Vector2(wx + jx, wy + jy)
			var r := p.length()

			# Taman cincin rumput/lumut hijau lembut di dalam ring pembatas patung (r < 2.05 m, persis referensi!)
			if r < 2.05:
				var g_col := GRASS_DEEP.lerp(GRASS_BASE, smoothstep(0.20, 0.78, blot))
				g_col = g_col.lerp(GRASS_WARM, smoothstep(0.62, 0.92, grain) * 0.45)
				# Contact shadow alami di pinggir ring batu (r ~ 2.05) & di bawah kaki patung (r < 1.35)
				var rim_shd := 1.0 - smoothstep(1.75, 2.05, r) * 0.48
				var base_shd := lerpf(0.55, 1.0, smoothstep(0.95, 1.55, r))
				var shd := rim_shd * base_shd
				alb[i] = g_col * shd * (0.92 + 0.16 * grain)
				h[i] = clampf(0.24 + blot * 0.10 + grain * 0.06, 0.18, 0.42)
				rg[i] = 0.92 + grain * 0.06
				ao[i] = clampf(0.45 + 0.55 * shd, 0.30, 1.0)
				continue

			# Ring pembatas dalam sekitar patung/sumur (r ~ 2.05..2.55m, agak menonjol ala referensi)
			if r >= 2.05 and r <= 2.55:
				var ring_c := 2.30
				var dist_ring := 0.25 - absf(r - ring_c)
				if dist_ring <= 0.0:
					alb[i] = GROUT_COL.lerp(DIRT_DARK, 0.35) * (0.86 + 0.20 * grain)
					h[i] = 0.02 + grain * 0.03
					rg[i] = 0.96
					ao[i] = 0.34
				else:
					var sr := clampf(dist_ring / STONE_BEVEL_M, 0.0, 1.0)
					var dr := 1.0 - (1.0 - sr) * (1.0 - sr)
					h[i] = clampf(0.76 + dr * 0.20 + grain * 0.03, 0.0, 1.0)
					alb[i] = (STONE_COL * 1.04 * (0.84 + 0.16 * sr) * (0.92 + 0.16 * grain)).lerp(GROUT_COL, (1.0 - sr) * 0.34)
					rg[i] = 0.78 + grain * 0.10
					ao[i] = 0.56 + 0.44 * sr
				continue

			var rf := (r - center_r_m) / ring_h_m
			var ri := clampi(int(floorf(rf)), 0, max_rings - 1)
			var fy := rf - float(ri)
			var r_mid := center_r_m + (float(ri) + 0.5) * ring_h_m

			var ang := atan2(p.y, p.x) / TAU + 0.5
			var uu := ang - ring_off[ri]
			uu -= floorf(uu)
			var cum: PackedFloat32Array = ring_bounds[ri]
			var si := 0
			while si < cum.size() - 2 and uu >= cum[si + 1]:
				si += 1
			var sw := cum[si + 1] - cum[si]
			var fx := (uu - cum[si]) / sw

			var arc_w_m := sw * TAU * r_mid
			var local_x := (fx - 0.5) * arc_w_m
			var local_y := (fy - 0.5) * ring_h_m
			var res := _eval_stone_pixel(
				local_x, local_y, arc_w_m, ring_h_m,
				ring_cols[ri][si], float(ring_sh[ri][si]), float(ring_tx[ri][si]), float(ring_ty[ri][si]),
				grain, blot
			)
			alb[i] = res[0]
			h[i] = res[1]
			rg[i] = res[2]
			ao[i] = res[3]

	d["strength"] = STONE_SLOPE_STRENGTH
	d["meters"] = PLAZA_TEX_HALF * 2.0
	return d


# ---------------- ENCODE & SAVE (Normal dihitung pakai jarak fisik dalam meter!) ----------------
func _b(v: float) -> int:
	return int(clampf(v, 0.0, 1.0) * 255.0 + 0.5)


func _save_set(prefix: String, d: Dictionary) -> void:
	var sz: int = int(d["size"])
	var meters: float = float(d["meters"])
	var dx_m := meters / float(sz)
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rgh: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]
	var slope_strength: float = float(d["strength"])

	var a_bytes := PackedByteArray()
	a_bytes.resize(sz * sz * 3)
	var hr_bytes := PackedByteArray()
	hr_bytes.resize(sz * sz * 3)
	for i in sz * sz:
		a_bytes[i * 3] = _b(alb[i].r)
		a_bytes[i * 3 + 1] = _b(alb[i].g)
		a_bytes[i * 3 + 2] = _b(alb[i].b)
		hr_bytes[i * 3] = _b(rgh[i])
		hr_bytes[i * 3 + 1] = _b(h[i])
		hr_bytes[i * 3 + 2] = _b(ao[i])

	var n_bytes := PackedByteArray()
	n_bytes.resize(sz * sz * 3)
	for y in sz:
		var ym := posmod(y - 1, sz) * sz
		var yp := posmod(y + 1, sz) * sz
		var yc := y * sz
		for x in sz:
			var xm := posmod(x - 1, sz)
			var xp := posmod(x + 1, sz)
			# Turunan fisik dh / dx_meter -> identik di semua resolusi tekstur!
			var hx := (h[yc + xp] - h[yc + xm]) / (2.0 * dx_m)
			var hy := (h[yp + x] - h[ym + x]) / (2.0 * dx_m)
			var n := Vector3(-hx * slope_strength, -hy * slope_strength, 1.0).normalized()
			var o := (yc + x) * 3
			n_bytes[o] = _b(n.x * 0.5 + 0.5)
			n_bytes[o + 1] = _b(n.y * 0.5 + 0.5)
			n_bytes[o + 2] = _b(n.z * 0.5 + 0.5)

	var img_a := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, a_bytes)
	var img_hr := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, hr_bytes)
	var img_n := Image.create_from_data(sz, sz, false, Image.FORMAT_RGB8, n_bytes)

	img_a.save_png(ProjectSettings.globalize_path(OUT_DIR + prefix + "_albedo.png"))
	img_hr.save_png(ProjectSettings.globalize_path(OUT_DIR + prefix + "_height_rough.png"))
	img_n.save_png(ProjectSettings.globalize_path(OUT_DIR + prefix + "_normal.png"))


func _save_noise_lut() -> void:
	var nsz := 256
	var make_layer := func(seed_v: int, cycles: float, octaves: int) -> PackedByteArray:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = seed_v
		n.frequency = cycles / float(nsz)
		if octaves > 1:
			n.fractal_type = FastNoiseLite.FRACTAL_FBM
			n.fractal_octaves = octaves
			n.fractal_gain = 0.5
		else:
			n.fractal_type = FastNoiseLite.FRACTAL_NONE
		var img := n.get_seamless_image(nsz, nsz, false, false, 0.1, true)
		img.convert(Image.FORMAT_L8)
		return img.get_data()

	var c0: PackedByteArray = make_layer.call(SEED + 201, 2.0, 2)
	var c1: PackedByteArray = make_layer.call(SEED + 202, 5.0, 2)
	var c2: PackedByteArray = make_layer.call(SEED + 203, 12.0, 2)
	var c3: PackedByteArray = make_layer.call(SEED + 204, 24.0, 1)

	var rgba := PackedByteArray()
	rgba.resize(nsz * nsz * 4)
	for i in nsz * nsz:
		rgba[i * 4] = c0[i]
		rgba[i * 4 + 1] = c1[i]
		rgba[i * 4 + 2] = c2[i]
		rgba[i * 4 + 3] = c3[i]
	var lut := Image.create_from_data(nsz, nsz, false, Image.FORMAT_RGBA8, rgba)
	lut.save_png(ProjectSettings.globalize_path(OUT_DIR + "noise_lut.png"))


func _write_mat() -> void:
	var t_dir := "res://scenes/Valtheria/Greenhollow/Terrain/textures/"
	var s := "[gd_resource type=\"ShaderMaterial\" format=3]\n\n"
	s += "[ext_resource type=\"Shader\" path=\"%s\" id=\"1_shader\"]\n" % SHADER_PATH
	s += "[ext_resource type=\"Texture2D\" path=\"%sterrain_dirt_albedo.png\" id=\"5_da\"]\n" % t_dir
	s += "[ext_resource type=\"Texture2D\" path=\"%sterrain_dirt_normal.png\" id=\"6_dn\"]\n" % t_dir
	s += "[ext_resource type=\"Texture2D\" path=\"%sterrain_dirt_hr.png\" id=\"7_dh\"]\n" % t_dir
	s += "[ext_resource type=\"Texture2D\" path=\"%scobble_albedo.png\" id=\"8_ca\"]\n" % OUT_DIR
	s += "[ext_resource type=\"Texture2D\" path=\"%scobble_normal.png\" id=\"9_cn\"]\n" % OUT_DIR
	s += "[ext_resource type=\"Texture2D\" path=\"%scobble_height_rough.png\" id=\"10_ch\"]\n" % OUT_DIR
	s += "[ext_resource type=\"Texture2D\" path=\"%sroads_mask.png\" id=\"11_mask\"]\n" % OUT_DIR
	s += "[ext_resource type=\"Texture2D\" path=\"%splaza_albedo.png\" id=\"12_pa\"]\n" % OUT_DIR
	s += "[ext_resource type=\"Texture2D\" path=\"%splaza_normal.png\" id=\"13_pn\"]\n" % OUT_DIR
	s += "[ext_resource type=\"Texture2D\" path=\"%splaza_height_rough.png\" id=\"14_ph\"]\n" % OUT_DIR
	s += "[ext_resource type=\"Texture2D\" path=\"%sterrain_noise_lut.png\" id=\"15_lut\"]\n\n" % t_dir

	s += "[resource]\n"
	s += "render_priority = 0\n"
	s += "shader = ExtResource(\"1_shader\")\n"
	s += "shader_parameter/mask_tex = ExtResource(\"11_mask\")\n"
	s += "shader_parameter/noise_lut = ExtResource(\"15_lut\")\n"
	s += "shader_parameter/dirt_albedo = ExtResource(\"5_da\")\n"
	s += "shader_parameter/dirt_normal = ExtResource(\"6_dn\")\n"
	s += "shader_parameter/dirt_hr = ExtResource(\"7_dh\")\n"
	s += "shader_parameter/cobble_albedo = ExtResource(\"8_ca\")\n"
	s += "shader_parameter/cobble_normal = ExtResource(\"9_cn\")\n"
	s += "shader_parameter/cobble_hr = ExtResource(\"10_ch\")\n"
	s += "shader_parameter/plaza_albedo = ExtResource(\"12_pa\")\n"
	s += "shader_parameter/plaza_normal = ExtResource(\"13_pn\")\n"
	s += "shader_parameter/plaza_hr = ExtResource(\"14_ph\")\n"
	s += "shader_parameter/dirt_tile_m = 4.6\n"
	s += "shader_parameter/cobble_tile_m = 2.0\n"
	s += "shader_parameter/plaza_center = Vector2(0, 4.6)\n"
	s += "shader_parameter/plaza_radius = 8.6\n"
	s += "shader_parameter/plaza_tex_half = %s\n" % var_to_str(PLAZA_TEX_HALF)
	s += "shader_parameter/warp_strength = 0.18\n"
	s += "shader_parameter/macro_variation = 0.12\n"
	s += "shader_parameter/dirt_edge_noise = 0.85\n"
	s += "shader_parameter/cobble_edge_noise = 0.26\n"
	s += "shader_parameter/blend_depth_cobble = 0.055\n"
	s += "shader_parameter/normal_strength = 1.05\n"
	s += "shader_parameter/parallax_depth = 0.085\n"
	s += "shader_parameter/ao_strength = 0.62\n"
	s += "shader_parameter/tint_dirt = Color(1, 1, 1, 1)\n"
	s += "shader_parameter/tint_cobble = Color(1, 1, 1, 1)\n"

	var f := FileAccess.open(MAT_PATH, FileAccess.WRITE)
	if f == null:
		push_error("Gagal tulis material: %s" % MAT_PATH)
		return
	f.store_string(s)
	f.close()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var t0 := Time.get_ticks_msec()

	_save_set("cobble", _make_cobble())
	_save_set("plaza", _make_plaza())
	_write_mat()

	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").get_resource_filesystem().scan()
	print("roads_generator_textures selesai (%d ms) -> %s" % [Time.get_ticks_msec() - t0, OUT_DIR])
