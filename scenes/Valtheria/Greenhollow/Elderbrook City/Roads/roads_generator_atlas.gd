@tool
extends EditorScript
# AtlasGenerator (roads) - atlas tanah + bata, shader, dan material .tres
# Semua nama file diturunkan dari OUT_DIR + PREFIX (ubah PREFIX kalau mau ganti nama).
#
# Atlas 2x2 (sama dengan shader & RoadsBuilder):
#   [0 kosong][1 DIRT ]
#   [2 COBBLE][3 kosong]
# Region di mesh: UV2.x = 1 -> dirt, 2 -> cobble

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Roads/"
const PREFIX := "roads"

const TEX_ALBEDO := OUT_DIR + PREFIX + "_albedo.res"
const TEX_NORMAL := OUT_DIR + PREFIX + "_normal.res"
const TEX_ROUGH := OUT_DIR + PREFIX + "_rough.res"
const SHADER_OPAQUE := OUT_DIR + PREFIX + "_opaque.gdshader"
const SHADER_BLEND := OUT_DIR + PREFIX + "_blend.gdshader"
const MAT_OPAQUE := OUT_DIR + PREFIX + "_mat.tres"
const MAT_BLEND := OUT_DIR + PREFIX + "_mat_blend.tres"

const SAVE_PNG := false                # true -> juga simpan PNG untuk dilihat/diedit (tidak dipakai material)

# ---------------- CONFIG ----------------
const CELL := 512                      # 1 sel atlas (px) -> atlas 1024x1024
const PAD_PX := 8                      # gutter tiap sel
const TILE := CELL - 2 * PAD_PX        # area tile periodik
const SEED := 4242
const TILE_M := Vector4(4.0, 4.0, 1.6, 1.0)   # meter per tile (dirt = index 1, cobble = index 2)
											  # cobble 1.6 harus sama dengan COBBLE_TILE_M di RoadsBuilder

# --- tanah ---
const DIRT_LIGHT := Color(0.62, 0.49, 0.33)
const DIRT_DARK := Color(0.45, 0.34, 0.22)
const DIRT_MUD := Color(0.32, 0.24, 0.16)
const PEBBLE_COL := Color(0.60, 0.56, 0.50)
const DIRT_PEBBLES := 55
const DIRT_NORMAL_STRENGTH := 10.0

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

# ---------------- SHADER ----------------
const SHADER_BASE := """
shader_type spatial;
//RENDER

uniform sampler2D atlas_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;

uniform vec4 tile_m = vec4(4.0, 4.0, 1.6, 1.0);
uniform float pad_px = 8.0;
uniform float cell_px = 512.0;
uniform float max_lod_texels = 8.0;

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float rough_mul : hint_range(0.0, 1.5) = 1.0;
uniform float specular_dirt : hint_range(0.0, 1.0) = 0.15;
uniform float specular_cobble : hint_range(0.0, 1.0) = 0.35;
uniform float ao_amount : hint_range(0.0, 1.0) = 0.6;
uniform vec4 tint_dirt : source_color = vec4(1.0);
uniform vec4 tint_cobble : source_color = vec4(1.0);
uniform float variation : hint_range(0.0, 0.5) = 0.18;
uniform float dirt_warp : hint_range(0.0, 1.0) = 0.35;
uniform float edge_contrast = 2.0;
uniform float edge_noise = 0.6;
uniform float dropout_cell = 0.45;

varying flat float v_region;
varying vec2 v_world;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_region = UV2.x;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	int r = int(v_region + 0.5);
	float tile = tile_m[r];

	// tanah: UV dunia digeser noise pelan supaya pola tile tidak kelihatan berulang
	vec2 uv = UV;
	if (r == 1) {
		uv += (vec2(vnoise(v_world * 0.09), vnoise(v_world * 0.09 + 17.3)) - 0.5) * dirt_warp * tile;
	}

	vec2 local = uv / tile;
	vec2 f = fract(local);
	float pad = pad_px / cell_px;
	float k = 1.0 - 2.0 * pad;
	vec2 cell = vec2(float(r % 2), float(r / 2)) * 0.5;
	vec2 auv = cell + (vec2(pad) + f * k) * 0.5;

	// batasi LOD supaya gutter tidak habis (mencegah bocor antar-sel atlas)
	float g_cap = max_lod_texels / (cell_px * 2.0);
	vec2 gx = dFdx(local) * k * 0.5;
	vec2 gy = dFdy(local) * k * 0.5;
	gx *= min(1.0, g_cap / max(length(gx), 1e-6));
	gy *= min(1.0, g_cap / max(length(gy), 1e-6));

	vec3 base = textureGrad(atlas_albedo, auv, gx, gy).rgb;
	vec3 nrm = textureGrad(atlas_normal, auv, gx, gy).rgb;
	float rgh = textureGrad(atlas_rough, auv, gx, gy).r;

	// variasi warna skala besar
	float vn = vnoise(v_world * 0.045) * 0.6 + vnoise(v_world * 0.17 + 5.0) * 0.4;
	float shade = 1.0 + (vn - 0.5) * 2.0 * variation;
	vec3 tint = (r == 2) ? tint_cobble.rgb : tint_dirt.rgb;
	base *= tint * shade;

	ALBEDO = base;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = clamp(rgh * rough_mul, 0.0, 1.0);
	SPECULAR = (r == 2) ? specular_cobble : specular_dirt;
	METALLIC = 0.0;

	// AO palsu dari kecerahan albedo: nat dan lekukan lebih gelap
	float lum = dot(base, vec3(0.3333));
	AO = mix(1.0, smoothstep(0.06, 0.32, lum), ao_amount);
	AO_LIGHT_AFFECT = 0.6;
//ALPHA
}
"""

const ALPHA_BLEND := """
	float a = COLOR.a;
	if (r == 1) {
		// tepi tanah bergerigi (noise), tetap 0 persis di batas mesh
		float n = vnoise(v_world * 1.7) * 0.6 + vnoise(v_world * 5.3 + 3.1) * 0.4;
		a = clamp((a - 0.5) * edge_contrast + 0.5 + (n - 0.5) * edge_noise, 0.0, 1.0) * smoothstep(0.0, 0.12, a);
	} else if (r == 2 && a < 0.999) {
		// ujung jalan bata: batu hilang satu-satu
		a = step(hash21(floor(UV / dropout_cell)), a);
	}
	ALPHA = a;
"""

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
	return {"alb": alb, "h": h, "rgh": rg}

# ---------------- DIRT ----------------
func _make_dirt() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	var n_big := _noise_bytes(SEED + 11, 3.0, 3)
	var n_mid := _noise_bytes(SEED + 12, 12.0, 3)
	var n_fine := _noise_bytes(SEED + 13, 60.0, 2)
	var n_mud := _noise_bytes(SEED + 14, 5.0, 2)

	var d := _new_arrays()
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rg: PackedFloat32Array = d["rgh"]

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
		for i in n:
			var br := rng.randf_range(0.82, 1.12)
			var shift := rng.randf_range(-0.035, 0.035)
			cols.append(Color(STONE_COL.r * br + shift, STONE_COL.g * br, STONE_COL.b * br - shift))
			ho.append(rng.randf_range(0.0, 0.18))
			tx_a.append(rng.randf_range(-0.10, 0.10))
			ty_a.append(rng.randf_range(-0.10, 0.10))
		stone_col.append(cols)
		hoff.append(ho)
		tlx.append(tx_a)
		tly.append(ty_a)

	var d := _new_arrays()
	var alb: PackedColorArray = d["alb"]
	var h: PackedFloat32Array = d["h"]
	var rg: PackedFloat32Array = d["rgh"]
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

func _pack_albedo(alb: PackedColorArray) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(alb.size() * 3)
	for i in alb.size():
		out[i * 3] = _b(alb[i].r)
		out[i * 3 + 1] = _b(alb[i].g)
		out[i * 3 + 2] = _b(alb[i].b)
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

# tile periodik -> sel penuh (gutter berisi isi tile yang di-wrap)
func _to_cell(tile: Image) -> Image:
	var cell := Image.create_empty(CELL, CELL, false, Image.FORMAT_RGB8)
	for oy in [-1, 0, 1]:
		for ox in [-1, 0, 1]:
			cell.blit_rect(tile, Rect2i(0, 0, TILE, TILE), Vector2i(PAD_PX + ox * TILE, PAD_PX + oy * TILE))
	return cell

# ---------------- SAVE ----------------
func _save_tex(img: Image, path: String) -> void:
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	tex.take_over_path(path)
	var err := ResourceSaver.save(tex, path)
	if err != OK:
		push_error("Gagal simpan tekstur %s (%s)" % [path, err])

func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Gagal tulis %s (%s)" % [path, FileAccess.get_open_error()])
		return
	f.store_string(text)
	f.close()

func _shader_code(blend: bool) -> String:
	var code := SHADER_BASE
	if blend:
		code = code.replace("//RENDER", "render_mode blend_mix, diffuse_burley, specular_schlick_ggx, depth_draw_opaque, cull_back;")
		code = code.replace("//ALPHA", ALPHA_BLEND)
	else:
		code = code.replace("//RENDER", "render_mode diffuse_burley, specular_schlick_ggx, depth_draw_opaque, cull_back;")
		code = code.replace("//ALPHA", "")
	return code

# nilai default material (bisa diedit di Inspector setelah jadi)
func _params() -> Dictionary:
	return {
		"tile_m": TILE_M,
		"pad_px": float(PAD_PX),
		"cell_px": float(CELL),
		"max_lod_texels": float(PAD_PX),
		"normal_strength": 1.0,
		"rough_mul": 1.0,
		"specular_dirt": 0.15,
		"specular_cobble": 0.35,
		"ao_amount": 0.6,
		"tint_dirt": Color(1, 1, 1, 1),
		"tint_cobble": Color(1, 1, 1, 1),
		"variation": 0.18,
		"dirt_warp": 0.35,
		"edge_contrast": 2.0,
		"edge_noise": 0.6,
		"dropout_cell": 0.45,
	}

func _mat_text(shader_path: String) -> String:
	var s := "[gd_resource type=\"ShaderMaterial\" format=3]\n\n"
	s += "[ext_resource type=\"Shader\" path=\"%s\" id=\"1_shader\"]\n" % shader_path
	s += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"2_albedo\"]\n" % TEX_ALBEDO
	s += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"3_normal\"]\n" % TEX_NORMAL
	s += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"4_rough\"]\n\n" % TEX_ROUGH
	s += "[resource]\n"
	s += "shader = ExtResource(\"1_shader\")\n"
	s += "shader_parameter/atlas_albedo = ExtResource(\"2_albedo\")\n"
	s += "shader_parameter/atlas_normal = ExtResource(\"3_normal\")\n"
	s += "shader_parameter/atlas_rough = ExtResource(\"4_rough\")\n"
	var p := _params()
	for key in p:
		s += "shader_parameter/%s = %s\n" % [key, var_to_str(p[key])]
	return s

# ---------------- MAIN ----------------
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var t0 := Time.get_ticks_msec()

	var tiles: Array = [_make_flat(), _make_dirt(), _make_cobble(), _make_flat()]

	var atlas_a := Image.create_empty(CELL * 2, CELL * 2, false, Image.FORMAT_RGB8)
	var atlas_n := Image.create_empty(CELL * 2, CELL * 2, false, Image.FORMAT_RGB8)
	var atlas_r := Image.create_empty(CELL * 2, CELL * 2, false, Image.FORMAT_RGB8)

	for idx in 4:
		var t: Dictionary = tiles[idx]
		var h: PackedFloat32Array = t["h"]
		var ta := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGB8, _pack_albedo(t["alb"]))
		var tn := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGB8, _pack_normal(h, float(t["strength"])))
		var tr := Image.create_from_data(TILE, TILE, false, Image.FORMAT_RGB8, _pack_gray(t["rgh"]))
		var pos := Vector2i((idx % 2) * CELL, (idx / 2) * CELL)
		var full := Rect2i(0, 0, CELL, CELL)
		atlas_a.blit_rect(_to_cell(ta), full, pos)
		atlas_n.blit_rect(_to_cell(tn), full, pos)
		atlas_r.blit_rect(_to_cell(tr), full, pos)

	if SAVE_PNG:
		atlas_a.save_png(OUT_DIR + PREFIX + "_atlas_albedo.png")
		atlas_n.save_png(OUT_DIR + PREFIX + "_atlas_normal.png")
		atlas_r.save_png(OUT_DIR + PREFIX + "_atlas_rough.png")

	_save_tex(atlas_a, TEX_ALBEDO)
	_save_tex(atlas_n, TEX_NORMAL)
	_save_tex(atlas_r, TEX_ROUGH)

	_write_text(SHADER_OPAQUE, _shader_code(false))
	_write_text(SHADER_BLEND, _shader_code(true))
	_write_text(MAT_OPAQUE, _mat_text(SHADER_OPAQUE))
	_write_text(MAT_BLEND, _mat_text(SHADER_BLEND))

	EditorInterface.get_resource_filesystem().scan()
	print("AtlasGenerator selesai (%d ms) -> %s" % [Time.get_ticks_msec() - t0, OUT_DIR])
