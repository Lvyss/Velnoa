@tool
extends RefCounted
## Generator tekstur tileable hand-painted anime BERESOLUSI TINGGI (1024x1024 seamless)
## untuk GreenhollowTerrain & Elderbrook/Roads (berbagi tekstur tanah yang identik!).
## Prinsip anti-tiling & anti-blur:
##   - Resolusi 1024x1024 -> ~220 px/m native (sangat tajam dengan anisotropic filtering)
##   - TIDAK menaruh bercak gelap-terang skala besar di dalam tile agar 0 pola grid berulang!
##     (Variasi terang-gelap makro dikerjakan 100% di world-space shader.)
##   - Palet dikalibrasi persis dari referensi close-up Elderbrook: rumput zaitun-keemasan lembut
##     dan jalan tanah krem-cokelat hangat berpasir (bukan lumpur gelap).
## Format *_hr.png: R = roughness, G = height (height-blend), B = AO.

const Cfg = preload("res://scenes/Valtheria/Greenhollow/Terrain/greenhollow_terrain_config.gd")

const TEX_SIZE := 1024
const LUT_SIZE := 512
const SEED := 8317

# Palet dikalibrasi persis dari referensi close-up Elderbrook di bawah Sun energy 2.0 + ACES + sat 1.15
const GRASS_SHADOW := Color(0.34, 0.37, 0.15)
const GRASS_BASE := Color(0.45, 0.46, 0.19)
const GRASS_TIP := Color(0.57, 0.55, 0.24)

const DIRT_SHADOW := Color(0.55, 0.46, 0.30)
const DIRT_BASE := Color(0.65, 0.56, 0.37)
const DIRT_LIGHT := Color(0.75, 0.66, 0.46)

const SAND_SHADOW := Color(0.70, 0.61, 0.43)
const SAND_BASE := Color(0.83, 0.74, 0.54)
const SAND_LIGHT := Color(0.91, 0.84, 0.66)

const ROCK_DARK := Color(0.28, 0.26, 0.23)
const ROCK_MID := Color(0.46, 0.43, 0.38)
const ROCK_LIGHT := Color(0.62, 0.58, 0.51)


func generate_all(force_rebuild: bool = false) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Cfg.TEX_DIR))
	var check_img := Image.load_from_file(ProjectSettings.globalize_path(Cfg.TEX_DIR + "terrain_grass_albedo.png"))
	if not force_rebuild and check_img != null and check_img.get_width() == TEX_SIZE \
			and FileAccess.file_exists(ProjectSettings.globalize_path(Cfg.TEX_DIR + "terrain_dirt_albedo.png")) \
			and FileAccess.file_exists(ProjectSettings.globalize_path(Cfg.TEX_DIR + "terrain_noise_lut.png")):
		print("[GreenhollowTex] Tekstur %dx%d sudah up-to-date, lewati regenerasi." % [TEX_SIZE, TEX_SIZE])
		return

	var t0 := Time.get_ticks_msec()
	_save_pbr_set("terrain_grass", _make_grass(), 1.35)
	_save_pbr_set("terrain_dirt", _make_dirt(), 1.15)
	_save_pbr_set("terrain_sand", _make_sand(), 0.95)
	_save_pbr_set("terrain_rock", _make_rock(), 2.40)
	_save_noise_lut()
	print("[GreenhollowTex] Selesai generate 4 set PBR %dx%d + LUT %d dalam %d ms" % [
		TEX_SIZE, TEX_SIZE, LUT_SIZE, Time.get_ticks_msec() - t0
	])


func _noise_l8(seed_v: int, cycles: float, octaves: int, sz: int = TEX_SIZE) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_v
	n.frequency = cycles / float(sz)
	if octaves > 1:
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = octaves
		n.fractal_gain = 0.5
		n.fractal_lacunarity = 2.0
	else:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	var img := n.get_seamless_image(sz, sz, false, false, 0.14, true)
	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	return img.get_data()


func _new_set() -> Dictionary:
	var cnt := TEX_SIZE * TEX_SIZE
	var alb := PackedByteArray()
	alb.resize(cnt * 3)
	var h := PackedFloat32Array()
	h.resize(cnt)
	var rgh := PackedFloat32Array()
	rgh.resize(cnt)
	var ao := PackedFloat32Array()
	ao.resize(cnt)
	return {"alb": alb, "h": h, "rgh": rgh, "ao": ao}


# ==============================================================================
# 1. RUMPUT HAND-PAINTED ANIME (1024x1024, stratified brushstrokes -> 0 tiling, 0 Perlin blur!)
#    Lapisan dasar tenang + sapuan kuas gouache lebar + rumpun helai rumput tegas + bunga mungil hangat
# ==============================================================================
func _make_grass() -> Dictionary:
	# Hanya micro-grain sangat halus di base (TIDAK ada awan Perlin yang bikin buram/berulang!)
	var n_fine := _noise_l8(SEED + 11, 28.0, 2)
	var n_micro := _noise_l8(SEED + 12, 88.0, 2)

	var d := _new_set()
	var alb: PackedByteArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rgh: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]

	# Lapisan dasar beludru zaitun-keemasan ultra-merata (+-4% variasi saja -> 0 pola grid!)
	for y in TEX_SIZE:
		var row := y * TEX_SIZE
		for x in TEX_SIZE:
			var i := row + x
			var f := float(n_fine[i]) / 255.0
			var m := float(n_micro[i]) / 255.0
			var t := clampf(f * 0.55 + m * 0.45, 0.0, 1.0)
			var c := GRASS_SHADOW.lerp(GRASS_BASE, 0.52 + (t - 0.5) * 0.28)
			alb[i * 3] = clampi(int(c.r * 255.0), 0, 255)
			alb[i * 3 + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb[i * 3 + 2] = clampi(int(c.b * 255.0), 0, 255)
			h[i] = 0.24 + t * 0.14
			rgh[i] = 0.90 - t * 0.05
			ao[i] = 0.80 + t * 0.12

	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 101

	# Layer 1: Sapuan kuas gouache lebar terstratifikasi (50x50 grid jittered -> kepadatan 100% seragam!)
	const STROKE_GRID := 50
	var s_cell := float(TEX_SIZE) / float(STROKE_GRID)
	for gy in STROKE_GRID:
		for gx in STROKE_GRID:
			var cx := (float(gx) + rng.randf_range(0.08, 0.92)) * s_cell
			var cy := (float(gy) + rng.randf_range(0.08, 0.92)) * s_cell
			var ang := -PI * 0.5 + rng.randf_range(-0.55, 0.55)
			var slen := rng.randf_range(16.0, 30.0)
			var sw := rng.randf_range(3.2, 6.2)
			var tone := rng.randf_range(0.0, 1.0)
			var sc := GRASS_SHADOW.lerp(GRASS_BASE, 0.25 + tone * 0.65)
			if tone > 0.62:
				sc = sc.lerp(GRASS_TIP, (tone - 0.62) * 1.35)
			var steps := int(ceil(slen * 0.7))
			var ca := cos(ang); var sa := sin(ang)
			var nx := -sa; var ny := ca
			for st in steps:
				var u := float(st) / float(maxi(steps - 1, 1))
				var taper := sin(u * PI)
				var rad := int(ceil(sw * (0.45 + 0.55 * taper)))
				var px_f := cx + ca * (u * slen)
				var py_f := cy + sa * (u * slen)
				for lat in range(-rad, rad + 1):
					var fall := 1.0 - absf(float(lat)) / maxf(float(rad) + 0.5, 1.0)
					var w := taper * fall * 0.24
					if w < 0.01:
						continue
					var px := posmod(int(round(px_f + nx * float(lat))), TEX_SIZE)
					var py := posmod(int(round(py_f + ny * float(lat))), TEX_SIZE)
					var idx := py * TEX_SIZE + px
					alb[idx * 3] = clampi(int(lerpf(float(alb[idx * 3]), sc.r * 255.0, w)), 0, 255)
					alb[idx * 3 + 1] = clampi(int(lerpf(float(alb[idx * 3 + 1]), sc.g * 255.0, w)), 0, 255)
					alb[idx * 3 + 2] = clampi(int(lerpf(float(alb[idx * 3 + 2]), sc.b * 255.0, w)), 0, 255)
					h[idx] = clampf(lerpf(h[idx], 0.30 + tone * 0.26, w * 0.75), 0.1, 0.92)

	# Layer 2: Rumpun helai rumput anime tegas & lembut (66x66 grid terstratifikasi -> 4.356 rumpun!)
	# Lebar helai 2-3 px agar tetap tajam di dekat DAN tetap terbaca indah pada jarak kamera TPP!
	const TUFT_GRID := 66
	var t_cell := float(TEX_SIZE) / float(TUFT_GRID)
	for gy in TUFT_GRID:
		for gx in TUFT_GRID:
			var cx := (float(gx) + rng.randf_range(0.06, 0.94)) * t_cell
			var cy := (float(gy) + rng.randf_range(0.06, 0.94)) * t_cell
			var blades := rng.randi_range(3, 5)
			var tuft_warm := rng.randf_range(0.0, 1.0)
			var root_c := GRASS_SHADOW.lerp(GRASS_BASE, 0.15 + tuft_warm * 0.30)
			var mid_c := GRASS_BASE.lerp(GRASS_TIP, 0.25 + tuft_warm * 0.45)
			var tip_c := GRASS_BASE.lerp(GRASS_TIP, 0.58 + tuft_warm * 0.42)

			# Bayangan pangkal rumpun tipis agar helai rumput punya kedalaman lukisan 3D
			var sh_x := posmod(int(round(cx)), TEX_SIZE)
			var sh_y := posmod(int(round(cy + 1.5)), TEX_SIZE)
			for oy in range(-2, 3):
				var yy := posmod(sh_y + oy, TEX_SIZE) * TEX_SIZE
				for ox in range(-3, 4):
					var dd := sqrt(float(ox * ox) / 9.0 + float(oy * oy) / 4.0)
					if dd >= 1.0:
						continue
					var sw_b := (1.0 - dd) * 0.22
					var idx := yy + posmod(sh_x + ox, TEX_SIZE)
					alb[idx * 3] = clampi(int(lerpf(float(alb[idx * 3]), GRASS_SHADOW.r * 235.0, sw_b)), 0, 255)
					alb[idx * 3 + 1] = clampi(int(lerpf(float(alb[idx * 3 + 1]), GRASS_SHADOW.g * 235.0, sw_b)), 0, 255)
					alb[idx * 3 + 2] = clampi(int(lerpf(float(alb[idx * 3 + 2]), GRASS_SHADOW.b * 235.0, sw_b)), 0, 255)
					ao[idx] = lerpf(ao[idx], 0.58, sw_b)

			for b in blades:
				var spread := (float(b) / float(maxi(blades - 1, 1)) - 0.5) * 1.15
				var angle := -PI * 0.5 + spread + rng.randf_range(-0.22, 0.22)
				var blen := rng.randf_range(12.0, 23.0)
				var curve := spread * 0.35 + rng.randf_range(-0.18, 0.18)
				var steps := int(ceil(blen))
				var bx := cx + spread * 3.5 + rng.randf_range(-1.5, 1.5)
				var by := cy + rng.randf_range(-1.5, 1.5)

				for st in steps:
					var u := float(st) / float(maxi(steps - 1, 1))
					var ang := angle + curve * u
					bx += cos(ang)
					by += sin(ang)
					var px := posmod(int(round(bx)), TEX_SIZE)
					var py := posmod(int(round(by)), TEX_SIZE)
					var col := root_c.lerp(mid_c, minf(u * 1.6, 1.0)).lerp(tip_c, maxf((u - 0.45) / 0.55, 0.0))
					var bh := 0.36 + u * 0.56
					var alpha := (0.86 - u * 0.28) * 0.78
					var rad := 1 if u < 0.72 else 0
					for oy in range(-rad, rad + 1):
						var yy := posmod(py + oy, TEX_SIZE) * TEX_SIZE
						for ox in range(-rad, rad + 1):
							if rad > 0 and ox != 0 and oy != 0:
								continue
							var xx := posmod(px + ox, TEX_SIZE)
							var idx := yy + xx
							var w := alpha if (ox == 0 and oy == 0) else alpha * 0.55
							alb[idx * 3] = clampi(int(lerpf(float(alb[idx * 3]), col.r * 255.0, w)), 0, 255)
							alb[idx * 3 + 1] = clampi(int(lerpf(float(alb[idx * 3 + 1]), col.g * 255.0, w)), 0, 255)
							alb[idx * 3 + 2] = clampi(int(lerpf(float(alb[idx * 3 + 2]), col.b * 255.0, w)), 0, 255)
							if bh > h[idx]:
								h[idx] = lerpf(h[idx], bh, w)
							ao[idx] = lerpf(ao[idx], 0.64 + u * 0.36, w * 0.65)

	# Layer 3: Bunga liar mungil hangat & lembut (tidak mencolok seperti bintik putih!)
	for _f in 26:
		var fx := rng.randi_range(0, TEX_SIZE - 1)
		var fy := rng.randi_range(0, TEX_SIZE - 1)
		var fc := Color(0.76, 0.74, 0.50) if rng.randf() < 0.58 else Color(0.79, 0.69, 0.32)
		var cluster := rng.randi_range(1, 2)
		for _c in cluster:
			var px := posmod(fx + rng.randi_range(-6, 6), TEX_SIZE)
			var py := posmod(fy + rng.randi_range(-6, 6), TEX_SIZE)
			for oy in range(-2, 3):
				var yy := posmod(py + oy, TEX_SIZE) * TEX_SIZE
				for ox in range(-2, 3):
					var dd := sqrt(float(ox * ox + oy * oy))
					if dd > 2.1:
						continue
					var idx := yy + posmod(px + ox, TEX_SIZE)
					var w := smoothstep(2.1, 0.3, dd) * 0.68
					alb[idx * 3] = clampi(int(lerpf(float(alb[idx * 3]), fc.r * 255.0, w)), 0, 255)
					alb[idx * 3 + 1] = clampi(int(lerpf(float(alb[idx * 3 + 1]), fc.g * 255.0, w)), 0, 255)
					alb[idx * 3 + 2] = clampi(int(lerpf(float(alb[idx * 3 + 2]), fc.b * 255.0, w)), 0, 255)
					h[idx] = maxf(h[idx], 0.78)

	return d


# ==============================================================================
# 2. JALAN TANAH HAND-PAINTED (1024x1024, krem-ochre hangat & mulus, 0 lumpur, 0 tiling!)
#    Dipakai bersama 100% identik oleh GreenhollowTerrain & Elderbrook/Roads!
# ==============================================================================
func _make_dirt() -> Dictionary:
	# Hanya micro-grain tanah padat & pasir halus (TIDAK ada bercak awan Perlin besar!)
	var n_grain := _noise_l8(SEED + 21, 32.0, 2)
	var n_fine := _noise_l8(SEED + 22, 108.0, 2)

	var d := _new_set()
	var alb: PackedByteArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rgh: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]

	for y in TEX_SIZE:
		var row := y * TEX_SIZE
		for x in TEX_SIZE:
			var i := row + x
			var g := float(n_grain[i]) / 255.0
			var f := float(n_fine[i]) / 255.0
			var t := clampf(g * 0.52 + f * 0.48, 0.0, 1.0)
			# Warna dasar krem-pasir cerah & tenang (+-5% variasi saja -> 0 grid tiling!)
			var c := DIRT_SHADOW.lerp(DIRT_BASE, 0.55 + (t - 0.5) * 0.34)
			c = c.lerp(DIRT_LIGHT, smoothstep(0.55, 0.95, t) * 0.42)

			alb[i * 3] = clampi(int(c.r * 255.0), 0, 255)
			alb[i * 3 + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb[i * 3 + 2] = clampi(int(c.b * 255.0), 0, 255)
			h[i] = 0.34 + t * 0.24
			rgh[i] = 0.87 + (1.0 - t) * 0.06
			ao[i] = 0.84 + t * 0.14

	# Layer 1: Sapuan kuas tanah berpasir halus terstratifikasi (46x46 grid -> 2.116 sapuan merata!)
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 202
	const D_GRID := 46
	var d_cell := float(TEX_SIZE) / float(D_GRID)
	for gy in D_GRID:
		for gx in D_GRID:
			var sx := (float(gx) + rng.randf_range(0.08, 0.92)) * d_cell
			var sy := (float(gy) + rng.randf_range(0.08, 0.92)) * d_cell
			var ang := rng.randf_range(0.0, TAU)
			var slen := rng.randf_range(22.0, 44.0)
			var sw := rng.randf_range(3.0, 6.5)
			var is_light := rng.randf() > 0.44
			var sc := DIRT_LIGHT if is_light else DIRT_SHADOW
			var steps := int(ceil(slen * 0.65))
			var ca := cos(ang); var sa := sin(ang)
			var nx := -sa; var ny := ca
			for st in steps:
				var u := float(st) / float(maxi(steps - 1, 1))
				var env := sin(u * PI)
				var rad := int(ceil(sw * (0.45 + 0.55 * env)))
				var px_f := sx + ca * (u * slen)
				var py_f := sy + sa * (u * slen)
				for lat in range(-rad, rad + 1):
					var fall := 1.0 - absf(float(lat)) / maxf(float(rad) + 0.5, 1.0)
					var w := env * fall * 0.16
					if w < 0.01:
						continue
					var px := posmod(int(round(px_f + nx * float(lat))), TEX_SIZE)
					var py := posmod(int(round(py_f + ny * float(lat))), TEX_SIZE)
					var idx := py * TEX_SIZE + px
					alb[idx * 3] = clampi(int(lerpf(float(alb[idx * 3]), sc.r * 255.0, w)), 0, 255)
					alb[idx * 3 + 1] = clampi(int(lerpf(float(alb[idx * 3 + 1]), sc.g * 255.0, w)), 0, 255)
					alb[idx * 3 + 2] = clampi(int(lerpf(float(alb[idx * 3 + 2]), sc.b * 255.0, w)), 0, 255)
					h[idx] = clampf(h[idx] + (0.07 if is_light else -0.05) * w, 0.08, 0.92)

	# Layer 2: Kerikil gepeng hangat & natural (senada warna tanah, BUKAN bintik putih garam!)
	const P_GRID := 16
	var p_cell := float(TEX_SIZE) / float(P_GRID)
	for gy in P_GRID:
		for gx in P_GRID:
			if rng.randf() > 0.78:
				continue
			var cx := int(round((float(gx) + rng.randf_range(0.12, 0.88)) * p_cell))
			var cy := int(round((float(gy) + rng.randf_range(0.12, 0.88)) * p_cell))
			var rx := rng.randf_range(2.2, 5.2)
			var ry := rng.randf_range(1.8, 4.2)
			var pc := DIRT_BASE.lerp(DIRT_LIGHT, rng.randf_range(0.25, 0.78))
			if rng.randf() < 0.42:
				pc = DIRT_SHADOW.lerp(Color(0.50, 0.44, 0.34), 0.5)
			var ir := int(ceil(maxf(rx, ry))) + 1
			for oy in range(-ir, ir + 1):
				var yy := posmod(cy + oy, TEX_SIZE) * TEX_SIZE
				for ox in range(-ir, ir + 1):
					var dd := sqrt((float(ox) / rx) * (float(ox) / rx) + (float(oy) / ry) * (float(oy) / ry))
					if dd >= 1.2:
						continue
					var idx := yy + posmod(cx + ox, TEX_SIZE)
					if dd < 1.0:
						var dome := sqrt(maxf(0.0, 1.0 - dd * dd))
						var w := 0.48 * smoothstep(1.0, 0.38, dd)
						var lit := 0.92 + dome * 0.12
						alb[idx * 3] = clampi(int(lerpf(float(alb[idx * 3]), pc.r * lit * 255.0, w)), 0, 255)
						alb[idx * 3 + 1] = clampi(int(lerpf(float(alb[idx * 3 + 1]), pc.g * lit * 255.0, w)), 0, 255)
						alb[idx * 3 + 2] = clampi(int(lerpf(float(alb[idx * 3 + 2]), pc.b * lit * 255.0, w)), 0, 255)
						h[idx] = maxf(h[idx], 0.46 + dome * 0.32)
					else:
						ao[idx] *= 0.94

	return d


# ==============================================================================
# 3. PASIR PANTAI (1024x1024, riak lembut & krem hangat, 0 tiling!)
# ==============================================================================
func _make_sand() -> Dictionary:
	var n_soft := _noise_l8(SEED + 30, 8.0, 2)
	var n_rip := _noise_l8(SEED + 31, 14.0, 2)
	var n_fine := _noise_l8(SEED + 32, 86.0, 2)

	var d := _new_set()
	var alb: PackedByteArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rgh: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]

	for y in TEX_SIZE:
		var row := y * TEX_SIZE
		for x in TEX_SIZE:
			var i := row + x
			var s := float(n_soft[i]) / 255.0
			var rn := float(n_rip[i]) / 255.0
			var f := float(n_fine[i]) / 255.0
			var phase := (float(y) / float(TEX_SIZE)) * 18.0 * TAU + (rn - 0.5) * 4.2
			var ripple := 0.5 + 0.5 * sin(phase)
			var t := clampf(s * 0.35 + ripple * 0.45 + f * 0.20, 0.0, 1.0)

			var c := SAND_SHADOW.lerp(SAND_BASE, smoothstep(0.12, 0.58, t))
			c = c.lerp(SAND_LIGHT, smoothstep(0.56, 0.92, ripple) * 0.48)
			var spark := 0.97 + f * 0.06

			alb[i * 3] = clampi(int(c.r * spark * 255.0), 0, 255)
			alb[i * 3 + 1] = clampi(int(c.g * spark * 255.0), 0, 255)
			alb[i * 3 + 2] = clampi(int(c.b * spark * 255.0), 0, 255)
			h[i] = 0.25 + ripple * 0.42 + f * 0.14
			rgh[i] = 0.85 + (1.0 - ripple) * 0.09
			ao[i] = 0.84 + ripple * 0.16
	return d


# ==============================================================================
# 4. BATU TEBING & GUA (1024x1024, strata hand-painted anime tajam)
# ==============================================================================
func _make_rock() -> Dictionary:
	var n_st := _noise_l8(SEED + 40, 8.0, 3)
	var n_cr := _noise_l8(SEED + 41, 18.0, 4)
	var n_bl := _noise_l8(SEED + 42, 12.0, 2)
	var n_fn := _noise_l8(SEED + 43, 64.0, 2)

	var d := _new_set()
	var alb: PackedByteArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rgh: PackedFloat32Array = d["rgh"]
	var ao: PackedFloat32Array = d["ao"]

	for y in TEX_SIZE:
		var row := y * TEX_SIZE
		for x in TEX_SIZE:
			var i := row + x
			var st := float(n_st[i]) / 255.0
			var cr := float(n_cr[i]) / 255.0
			var bl := float(n_bl[i]) / 255.0
			var fn := float(n_fn[i]) / 255.0

			var sy := posmod(y + int((st - 0.5) * 64.0), TEX_SIZE)
			var layer := 0.5 + 0.5 * sin((float(sy) / float(TEX_SIZE)) * 10.0 * TAU + bl * 1.8)
			var crevice := 1.0 - smoothstep(0.0, 0.14, absf(cr - 0.5))
			var facet := clampf(layer * 0.52 + bl * 0.48 - crevice * 0.52, 0.0, 1.0)

			var c := ROCK_DARK.lerp(ROCK_MID, smoothstep(0.18, 0.60, facet))
			c = c.lerp(ROCK_LIGHT, smoothstep(0.60, 0.92, facet) * 0.72)
			c *= 0.94 + fn * 0.12

			alb[i * 3] = clampi(int(c.r * 255.0), 0, 255)
			alb[i * 3 + 1] = clampi(int(c.g * 255.0), 0, 255)
			alb[i * 3 + 2] = clampi(int(c.b * 255.0), 0, 255)
			h[i] = clampf(0.16 + facet * 0.72 + fn * 0.08, 0.0, 1.0)
			rgh[i] = 0.79 + crevice * 0.16
			ao[i] = clampf(0.48 + facet * 0.52, 0.38, 1.0)
	return d


func _save_pbr_set(prefix: String, data: Dictionary, normal_str: float) -> void:
	var alb_img := Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8, data["alb"])
	alb_img.save_png(ProjectSettings.globalize_path(Cfg.TEX_DIR + prefix + "_albedo.png"))

	var h: PackedFloat32Array = data["h"]
	var rgh: PackedFloat32Array = data["rgh"]
	var ao: PackedFloat32Array = data["ao"]
	var cnt := TEX_SIZE * TEX_SIZE
	var nrm_bytes := PackedByteArray()
	nrm_bytes.resize(cnt * 3)
	var hr_bytes := PackedByteArray()
	hr_bytes.resize(cnt * 3)

	for y in TEX_SIZE:
		var row := y * TEX_SIZE
		var y_up := ((y - 1 + TEX_SIZE) % TEX_SIZE) * TEX_SIZE
		var y_dn := ((y + 1) % TEX_SIZE) * TEX_SIZE
		for x in TEX_SIZE:
			var i := row + x
			var x_l := (x - 1 + TEX_SIZE) % TEX_SIZE
			var x_r := (x + 1) % TEX_SIZE
			var dx := (h[row + x_l] - h[row + x_r]) * normal_str
			var dy := (h[y_up + x] - h[y_dn + x]) * normal_str
			var n := Vector3(dx, dy, 1.0).normalized()
			nrm_bytes[i * 3] = clampi(int((n.x * 0.5 + 0.5) * 255.0), 0, 255)
			nrm_bytes[i * 3 + 1] = clampi(int((n.y * 0.5 + 0.5) * 255.0), 0, 255)
			nrm_bytes[i * 3 + 2] = clampi(int((n.z * 0.5 + 0.5) * 255.0), 0, 255)

			hr_bytes[i * 3] = clampi(int(rgh[i] * 255.0), 0, 255)
			hr_bytes[i * 3 + 1] = clampi(int(h[i] * 255.0), 0, 255)
			hr_bytes[i * 3 + 2] = clampi(int(ao[i] * 255.0), 0, 255)

	var nrm_img := Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8, nrm_bytes)
	nrm_img.save_png(ProjectSettings.globalize_path(Cfg.TEX_DIR + prefix + "_normal.png"))

	var hr_img := Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8, hr_bytes)
	hr_img.save_png(ProjectSettings.globalize_path(Cfg.TEX_DIR + prefix + "_hr.png"))


func _save_noise_lut() -> void:
	var r := _noise_l8(SEED + 90, 4.0, 3, LUT_SIZE)
	var g := _noise_l8(SEED + 91, 9.0, 3, LUT_SIZE)
	var b := _noise_l8(SEED + 92, 17.0, 2, LUT_SIZE)
	var a := _noise_l8(SEED + 93, 6.0, 2, LUT_SIZE)
	var cnt := LUT_SIZE * LUT_SIZE
	var bytes := PackedByteArray()
	bytes.resize(cnt * 4)
	for i in cnt:
		bytes[i * 4] = r[i]
		bytes[i * 4 + 1] = g[i]
		bytes[i * 4 + 2] = b[i]
		bytes[i * 4 + 3] = a[i]
	var img := Image.create_from_data(LUT_SIZE, LUT_SIZE, false, Image.FORMAT_RGBA8, bytes)
	img.save_png(ProjectSettings.globalize_path(Cfg.TEX_DIR + "terrain_noise_lut.png"))
