@tool
extends EditorScript
# AtlasGenerator (roads, tanpa shader)
# Output: roads_albedo.png (RGBA) + roads_normal.png + roads_rough.png + roads_mat.tres
#
# Atlas 2x2 (RoadsBuilder memakai urutan ini):
#   [0 kosong][1 DIRT ]
#   [2 COBBLE][3 kosong]
# Alpha albedo dipakai untuk ALPHA_SCISSOR (tepi tanah bergerigi, batu hilang satu-satu).

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Roads/"
const PREFIX := "roads"
const TEX_ALBEDO := OUT_DIR + PREFIX + "_albedo.png"
const TEX_NORMAL := OUT_DIR + PREFIX + "_normal.png"
const TEX_ROUGH := OUT_DIR + PREFIX + "_rough.png"
const MAT_PATH := OUT_DIR + PREFIX + "_mat.tres"

# ---------------- CONFIG ----------------
const CELL := 512                      # 1 sel atlas (px) -> atlas 1024x1024
const PAD_PX := 16                     # gutter tiap sel (menahan mipmap sampai LOD 4)
const TILE := CELL - 2 * PAD_PX        # area tile periodik (480 px)
const SEED := 4242

const TILE_DIRT_M := 4.0               # 1 tile tanah = 4 m
const TILE_COBBLE_M := 1.6             # 1 tile bata = 1.6 m

# --- tanah ---
const DIRT_LIGHT := Color(0.62, 0.49, 0.33)
const DIRT_DARK := Color(0.45, 0.34, 0.22)
const DIRT_MUD := Color(0.32, 0.24, 0.16)
const PEBBLE_COL := Color(0.60, 0.56, 0.50)
const DIRT_PEBBLES := 55
const DIRT_NORMAL_STRENGTH := 10.0
const DIRT_ALPHA_MIN := 0.52           # harus > 0.5 (threshold scissor) supaya bagian dalam tidak bolong

# --- bata ---
const STONE_COL := Color(0.58, 0.58, 0.57)
const GROUT_COL := Color(0.24, 0.21, 0.17)
const COB_ROWS := 5
const COB_MIN_PER_ROW := 3
const COB_MAX_PER_ROW := 5
const COB_GROUT_PX := 3.0
const COB_BEVEL_PX := 11.0
const COB_WARP := 0.03
const COB_NORMAL_STRENGTH := 8.0
const COB_ALPHA_MIN := 0.55            # alpha tiap batu acak 0.55..1.0

# --- material ---
const MAT_SPECULAR := 0.3
const MAT_NORMAL_SCALE := 1.0
const MAT_SCISSOR := 0.5

# ---------------- UTIL ----------------
func _noise_bytes(seed_v: int, cycles: float, octaves: int) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_v
	n.frequency = cycles / float(TILE)
	if octaves > 1:
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = octaves
		n.fractal_gain = 0.5
	else:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	var img := n.get_seamless_image(TILE, TILE, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	return img.get_data()

func _new_arrays() -> Dictionary:
	var cnt := TILE * TILE
	var alb := PackedColorArray()
	alb.resize(cnt)
	var h := PackedFloat32Array()
	h.resize(cnt)
	var rg := PackedFloat32Array()
	rg.resize(cnt)
	var al := PackedFloat32Array()
	al.resize(cnt)
	al.fill(1.0)
	return {"alb": alb, "h": h, "rgh": rg, "a": al}

# ---------------- DIRT ----------------
func _make_dirt() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	var n_big := _noise_bytes(SEED + 11, 3.0, 3)
	var n_mid := _noise_bytes(SEED + 12, 12.0, 3)
	var n_fine := _noise_bytes(SEED + 13, 60.0, 2)
	var n_mud := _noise_bytes(SEED + 14, 5.0, 2)
	var n_alpha := _noise_bytes(SEED + 15, 16.0, 3)

	var d := _new_arrays()
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rg: PackedFloat32Array = d["rgh"]
	var al: PackedFloat32Array = d["a"]

	for i in TILE * TILE:
		var big := float(n_big[i]) / 255.0
		var mid := float(n_mid[i]) / 255.0
		var fine := float(n_fine[i]) / 255.0
		var mud := float(n_mud[i]) / 255.0
		var t := clampf(big * 0.55 + mid * 0.30 + fine * 0.15, 0.0, 1.0)
		var c := DIRT_DARK.lerp(DIRT_LIGHT, smoothstep(0.30, 0.70, t))
		c = c.lerp(DIRT_MUD, smoothstep(0.58, 0.82, mud) * 0.55)
		c = c * (0.90 + fine * 0.20)
		alb[i] = c
		h[i] = mid * 0.25 + fine * 0.12 + big * 0.10
		rg[i] = 0.92 + fine * 0.06
		al[i] = DIRT_ALPHA_MIN + (1.0 - DIRT_ALPHA_MIN) * smoothstep(0.38, 0.62, float(n_alpha[i]) / 255.0)

	# kerikil kecil (wrap supaya tetap tileable)
	for _k in DIRT_PEBBLES:
		var cx := rng.randf() * TILE
		var cy := rng.randf() * TILE
		var rx := rng.randf_range(2.0, 6.0)
		var ry := rx * rng.randf_range(0.7, 1.1)
		var ang := rng.randf() * PI
		var ca := cos(ang)
		var sa := sin(ang)
		var tint := rng.randf_range(0.80, 1.15)
		var warm := rng.randf_range(-0.04, 0.04)
		var pc := Color(PEBBLE_COL.r * tint + warm, PEBBLE_COL.g * tint, PEBBLE_COL.b * tint - warm)
		var ext := int(ceil(maxf(rx, ry))) + 2
		for dy in range(-ext, ext + 1):
			for dx in range(-ext, ext + 1):
				var lx := (float(dx) * ca + float(dy) * sa) / rx
				var ly := (-float(dx) * sa + float(dy) * ca) / ry
				var d2 := lx * lx + ly * ly
				if d2 > 1.2:
					continue
				var px := posmod(int(cx) + dx, TILE)
				var py := posmod(int(cy) + dy, TILE)
				var j := py * TILE + px
				if d2 <= 1.0:
					var dome := sqrt(1.0 - d2)
					h[j] = h[j] + 0.10 + 0.25 * dome
					alb[j] = alb[j].lerp(pc * (0.78 + 0.30 * dome), 0.92)
					rg[j] = 0.80
				else:
					alb[j] = alb[j] * 0.72   # bayangan kontak

	d["strength"] = DIRT_NORMAL_STRENGTH
	return d

# ---------------- COBBLE ----------------
func _make_cobble() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 2
	var n_wu := _noise_bytes(SEED + 21, 6.0, 2)
	var n_wv := _noise_bytes(SEED + 22, 6.0, 2)
	var n_grain := _noise_bytes(SEED + 23, 50.0, 2)
	var n_blot := _noise_bytes(SEED + 24, 9.0, 3)

	var bounds: Array = []
	var off := PackedFloat32Array()
	var stone_col: Array = []
	var hoff: Array = []
	var tlx: Array = []
	var tly: Array = []
	var aph: Array = []
	for r in COB_ROWS:
		var n := rng.randi_range(COB_MIN_PER_ROW, COB_MAX_PER_ROW)
		var ws := PackedFloat32Array()
		var sum := 0.0
		for i in n:
			var w := rng.randf_range(0.72, 1.28)
			ws.append(w)
			sum += w
		var cum := PackedFloat32Array([0.0])
		var acc := 0.0
		for i in n:
			acc += ws[i] / sum
			cum.append(acc)
		cum[n] = 1.0
		bounds.append(cum)
		off.append(rng.randf())
		var cols: Array = []
		var ho: Array = []
		var tx_a: Array = []
		var ty_a: Array = []
		var ap_a: Array = []
		for i in n:
			var br := rng.randf_range(0.82, 1.12)
			var shift := rng.randf_range(-0.035, 0.035)
			cols.append(Color(STONE_COL.r * br + shift, STONE_COL.g * br, STONE_COL.b * br - shift))
			ho.append(rng.randf_range(0.0, 0.18))
			tx_a.append(rng.randf_range(-0.10, 0.10))
			ty_a.append(rng.randf_range(-0.10, 0.10))
			ap_a.append(rng.randf_range(COB_ALPHA_MIN, 1.0))
		stone_col.append(cols)
		hoff.append(ho)
		tlx.append(tx_a)
		tly.append(ty_a)
		aph.append(ap_a)

	var d := _new_arrays()
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rg: PackedFloat32Array = d["rgh"]
	var al: PackedFloat32Array = d["a"]
	var hpx := float(TILE) / float(COB_ROWS)

	for y in TILE:
		for x in TILE:
			var i := y * TILE + x
			var u := (float(x) + 0.5) / float(TILE) + (float(n_wu[i]) / 255.0 - 0.5) * 2.0 * COB_WARP
			var v := (float(y) + 0.5) / float(TILE) + (float(n_wv[i]) / 255.0 - 0.5) * 2.0 * COB_WARP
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
			var wpx := sw * float(TILE)
			var dist := minf(minf(fx * wpx, (1.0 - fx) * wpx), minf(fy * hpx, (1.0 - fy) * hpx))

			var grain := float(n_grain[i]) / 255.0
			var blot := float(n_blot[i]) / 255.0

			# batu + nat di sekelilingnya punya alpha yang sama -> hilang bersamaan
			al[i] = float(aph[r][si])

			if dist < COB_GROUT_PX:
				var gc := GROUT_COL.lerp(DIRT_DARK, blot * 0.6)
				alb[i] = gc * (0.85 + 0.30 * grain)
				h[i] = grain * 0.04
				rg[i] = 1.0
			else:
				var s := clampf((dist - COB_GROUT_PX) / COB_BEVEL_PX, 0.0, 1.0)
				var dome := 1.0 - (1.0 - s) * (1.0 - s)
				var tilt: float = float(tlx[r][si]) * (fx - 0.5) + float(tly[r][si]) * (fy - 0.5)
				h[i] = 0.20 + float(hoff[r][si]) + dome * 0.45 + tilt + grain * 0.05
				var sc: Color = stone_col[r][si]
				var c := sc * (0.78 + 0.22 * s)
				c = c * (0.88 + 0.24 * grain)
				c = c.lerp(c * 0.78, smoothstep(0.55, 0.80, blot))
				c = c.lerp(GROUT_COL, (1.0 - s) * 0.25)
				alb[i] = c
				rg[i] = 0.78 + grain * 0.12 + (1.0 - s) * 0.10

	d["strength"] = COB_NORMAL_STRENGTH
	return d

func _make_flat() -> Dictionary:
	var d := _new_arrays()
	var alb: PackedColorArray = d["alb"]
	var rg: PackedFloat32Array = d["rgh"]
	for i in TILE * TILE:
		alb[i] = Color(0.5, 0.5, 0.5)
		rg[i] = 1.0
	d["strength"] = 1.0
	return d

# ---------------- ENCODE ----------------
func _b(v: float) -> int:
	return int(clampf(v, 0.0, 1.0) * 255.0 + 0.5)

func _pack_albedo(alb: PackedColorArray, a: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(alb.size() * 4)
	for i in alb.size():
		out[i * 4] = _b(alb[i].r)
		out[i * 4 + 1] = _b(alb[i].g)
		out[i * 4 + 2] = _b(alb[i].b)
		out[i * 4 + 3] = _b(a[i])
	return out

func _pack_gray(v: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(v.size() * 3)
	for i in v.size():
		var b := _b(v[i])
		out[i * 3] = b
		out[i * 3 + 1] = b
		out[i * 3 + 2] = b
	return out

# normal map format OpenGL (Y+), default Godot
func _pack_normal(h: PackedFloat32Array, strength: float) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(TILE * TILE * 3)
	for y in TILE:
		var ym := posmod(y - 1, TILE) * TILE
		var yp := posmod(y + 1, TILE) * TILE
		var yc := y * TILE
		for x in TILE:
			var xm := posmod(x - 1, TILE)
			var xp := posmod(x + 1, TILE)
			var hx := (h[yc + xp] - h[yc + xm]) * 0.5
			var hy := (h[yp + x] - h[ym + x]) * 0.5
			var n := Vector3(-hx * strength, hy * strength, 1.0).normalized()
			var o := (yc + x) * 3
			out[o] = _b(n.x * 0.5 + 0.5)
			out[o + 1] = _b(n.y * 0.5 + 0.5)
			out[o + 2] = _b(n.z * 0.5 + 0.5)
	return out

# tile periodik -> sel penuh; gutter diisi isi tile yang di-wrap (tanpa dest negatif)
func _to_cell(tile: Image, fmt: Image.Format) -> Image:
	var cell := Image.create_empty(CELL, CELL, false, fmt)
	var spans := [
		[0, TILE - PAD_PX, PAD_PX],     # [dest, src, panjang]
		[PAD_PX, 0, TILE],
		[PAD_PX + TILE, 0, PAD_PX],
	]
	for sy in spans:
		for sx in spans:
			cell.blit_rect(tile, Rect2i(sx[1], sy[1], sx[2], sy[2]), Vector2i(sx[0], sy[0]))
	return cell

# ---------------- MATERIAL (.tres teks, tidak tergantung import PNG) ----------------
func _mat_text() -> String:
	var s := "[gd_resource type=\"StandardMaterial3D\" format=3]\n\n"
	s += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1_albedo\"]\n" % TEX_ALBEDO
	s += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"2_normal\"]\n" % TEX_NORMAL
	s += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"3_rough\"]\n\n" % TEX_ROUGH
	s += "[resource]\n"
	s += "transparency = 2\n"                                   # ALPHA_SCISSOR
	s += "alpha_scissor_threshold = %s\n" % var_to_str(MAT_SCISSOR)
	s += "vertex_color_use_as_albedo = true\n"
	s += "albedo_texture = ExtResource(\"1_albedo\")\n"
	s += "metallic_specular = %s\n" % var_to_str(MAT_SPECULAR)
	s += "roughness_texture = ExtResource(\"3_rough\")\n"
	s += "roughness_texture_channel = 0\n"
	s += "normal_enabled = true\n"
	s += "normal_scale = %s\n" % var_to_str(MAT_NORMAL_SCALE)
	s += "normal_texture = ExtResource(\"2_normal\")\n"
	s += "texture_filter = 5\n"                                 # LINEAR_WITH_MIPMAPS_ANISOTROPIC
	s += "texture_repeat = false\n"
	s += "metadata/cell_px = %d\n" % CELL
	s += "metadata/pad_px = %d\n" % PAD_PX
	s += "metadata/tile_dirt_m = %s\n" % var_to_str(TILE_DIRT_M)
	s += "metadata/tile_cobble_m = %s\n" % var_to_str(TILE_COBBLE_M)
	return s

func _write_text(path: String, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Gagal tulis %s (%s)" % [path, FileAccess.get_open_error()])
		return false
	f.store_string(text)
	f.close()
	return true

func _old_files() -> Array:
	var base := OUT_DIR + PREFIX
	return [base + "_albedo.res", base + "_normal.res", base + "_rough.res",
		base + "_opaque.gdshader", base + "_blend.gdshader", base + "_mat_blend.tres"]

func _cleanup() -> void:
	for p in _old_files():
		for q in [p, p + ".uid"]:
			if FileAccess.file_exists(q):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(q))

# ---------------- MAIN ----------------
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var t0 := Time.get_ticks_msec()

	var tiles: Array = [_make_flat(), _make_dirt(), _make_cobble(), _make_flat()]

	var atlas_a := Image.create_empty(CELL * 2, CELL * 2, false, Image.FORMAT_RGBA8)
	var atlas_n := Image.create_empty(CELL * 2, CELL * 2, false, Image.FORMAT_RGB8)
	var atlas_r := Image.create_empty(CELL * 2, CELL * 2, false, Image.FORMAT_RGB8)

	for idx in 4:
		var t: Dictionary = tiles[idx]
		var h: PackedFloat32Array = t["h"]
		var ta := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGBA8, _pack_albedo(t["alb"], t["a"]))
		var tn := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGB8, _pack_normal(h, float(t["strength"])))
		var tr := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGB8, _pack_gray(t["rgh"]))
		var pos := Vector2i((idx % 2) * CELL, (idx >> 1) * CELL)
		var full := Rect2i(0, 0, CELL, CELL)
		atlas_a.blit_rect(_to_cell(ta, Image.FORMAT_RGBA8), full, pos)
		atlas_n.blit_rect(_to_cell(tn, Image.FORMAT_RGB8), full, pos)
		atlas_r.blit_rect(_to_cell(tr, Image.FORMAT_RGB8), full, pos)

	var e1 := atlas_a.save_png(TEX_ALBEDO)
	var e2 := atlas_n.save_png(TEX_NORMAL)
	var e3 := atlas_r.save_png(TEX_ROUGH)
	if e1 != OK or e2 != OK or e3 != OK:
		push_error("Gagal simpan PNG: %s %s %s" % [e1, e2, e3])
		return

	if not _write_text(MAT_PATH, _mat_text()):
		return

	_cleanup()
	EditorInterface.get_resource_filesystem().scan()
	print("AtlasGenerator selesai (%d ms) -> %s" % [Time.get_ticks_msec() - t0, OUT_DIR])
