@tool
extends EditorScript
## Generator atlas Stand E-06 (1024x1024) - gaya lukisan bersih, serat lurus, tanpa bercak.

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Food Stall/Body/"
const SIZE := 1024
const CELL := 128

# ---- Material otomatis (.tres) ----
const MAKE_MATERIAL := true
const MAT_FILE := "food_stall_atlas_mat.tres"
const SPECULAR := 0.35             # <0.5 = kilau non-logam lebih kalem
const NORMAL_SCALE := 1.0
const EMISSION_COLOR := Color(1.0, 0.76, 0.36)
const EMISSION_ENERGY := 1.6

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
}

const WOOD_MID := Color(0.47, 0.31, 0.19)
const WOOD_DARK := Color(0.34, 0.22, 0.13)
const WOOD_RAW := Color(0.64, 0.49, 0.32)
const CANVAS_CREAM := Color(0.89, 0.84, 0.72)
const CANVAS_RED := Color(0.71, 0.35, 0.31)

var _n := FastNoiseLite.new()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_n.seed = 6061
	_n.frequency = 1.0
	_n.fractal_octaves = 2
	_n.fractal_gain = 0.5

	var albedo := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rough := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var emission := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	emission.fill(Color(0, 0, 0, 1))
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	heights.fill(0.5)

	for cell in CELLS:
		var c: Vector2i = CELLS[cell]
		var x0: int = c.x * CELL
		var y0: int = c.y * CELL
		for fy in CELL:
			for fx in CELL:
				var u := (float(fx) + 0.5) / float(CELL)
				var v := (float(fy) + 0.5) / float(CELL)
				var res := _sample(cell, c, u, v)
				var col: Color = res["albedo"]
				var r: float = clampf(res["rough"], 0.08, 1.0)
				var ix := x0 + fx
				var iy := y0 + fy
				albedo.set_pixel(ix, iy, Color(clampf(col.r, 0, 1), clampf(col.g, 0, 1), clampf(col.b, 0, 1), 1.0))
				rough.set_pixel(ix, iy, Color(r, r, r, 1.0))
				heights[iy * SIZE + ix] = clampf(res["height"], 0.0, 1.5)
				if cell == "lantern_glass":
					emission.set_pixel(ix, iy, Color(1.0, 0.76, 0.36, 1.0))

	var normal := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for cell in CELLS:
		var c: Vector2i = CELLS[cell]
		var x0: int = c.x * CELL
		var y0: int = c.y * CELL
		for fy in CELL:
			for fx in CELL:
				var ix := x0 + fx
				var iy := y0 + fy
				var hl: float = heights[iy * SIZE + x0 + clampi(fx - 1, 0, CELL - 1)]
				var hr: float = heights[iy * SIZE + x0 + clampi(fx + 1, 0, CELL - 1)]
				var hu: float = heights[(y0 + clampi(fy - 1, 0, CELL - 1)) * SIZE + ix]
				var hd: float = heights[(y0 + clampi(fy + 1, 0, CELL - 1)) * SIZE + ix]
				var dx := (hr - hl) * 2.2
				var dy := (hd - hu) * 2.2
				var n := Vector3(-dx, dy, 1.0).normalized()
				normal.set_pixel(ix, iy, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))

	albedo.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_albedo.png"))
	rough.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_roughness.png"))
	normal.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_normal.png"))
	emission.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_emission.png"))
	print("Atlas bersih selesai.")
	if MAKE_MATERIAL:
		EditorInterface.get_resource_filesystem().scan()   # supaya PNG terdaftar dulu
		_make_material()

func _sn(x: float, y: float) -> float:
	return (_n.get_noise_2d(x, y) + 1.0) * 0.5

func _sample(cell: String, c: Vector2i, u: float, v: float) -> Dictionary:
	var ox := float(c.x) * 31.7
	var oy := float(c.y) * 47.3
	var col := WOOD_MID
	var rough := 0.82
	var height := 0.5

	match cell:
		"wood_plank", "plank_worn", "plank_fresh", "wood_dark", "rough_beam", "beam_worn", "beam_fresh", "beam_eroded":
			var vertical: bool = cell in ["wood_plank", "plank_worn", "plank_fresh", "wood_dark"]
			var across: float = u if vertical else v
			var along: float = v if vertical else u

			# Serat lurus memanjang: frekuensi tinggi melintang serat, sangat rendah sepanjang serat
			var wave := _sn(across * 2.0 + ox, along * 0.25 + oy) * 0.15
			var fiber_a := _sn(across * 16.0 + ox + wave, along * 0.22 + oy)
			var fiber_b := _sn(across * 34.0 + ox, along * 0.35 + oy)
			var grain := fiber_a * 0.65 + fiber_b * 0.35

			var k := 0.92 + 0.10 * grain
			col = Color(WOOD_MID.r * k, WOOD_MID.g * k, WOOD_MID.b * k)

			if cell == "wood_dark":
				col = col.darkened(0.10)
			elif cell == "beam_fresh" or cell == "plank_fresh":
				col = col.lightened(0.04)
			elif cell == "beam_worn" or cell == "plank_worn":
				col = col.darkened(0.04)

			# sedikit highlight tipis di serat terang
			if grain > 0.68:
				col = col.lerp(WOOD_RAW, 0.12)

			height = 0.5 + (grain - 0.5) * 0.10
			rough = 0.82
		"canvas_cream":
			var fold := _sn(u * 3.0 + ox, v * 3.0 + oy)
			var k := 0.95 + 0.06 * fold
			col = Color(CANVAS_CREAM.r * k, CANVAS_CREAM.g * k, CANVAS_CREAM.b * k)
			height = 0.48 + fold * 0.06
			rough = 0.93

		"canvas_red":
			var fold := _sn(u * 3.0 + ox, v * 3.0 + oy)
			col = CANVAS_RED
			if (u > 0.14 and u < 0.18) or (u > 0.82 and u < 0.86):
				col = CANVAS_CREAM
			var k := 0.95 + 0.06 * fold
			col = Color(col.r * k, col.g * k, col.b * k)
			height = 0.48 + fold * 0.06
			rough = 0.93

		"iron":
			var g := _sn(u * 8.0 + ox, v * 8.0 + oy)
			var base := Color(0.25, 0.26, 0.31)
			var k := 0.88 + 0.16 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50
			rough = 0.48

		"rope":
			var twist := 0.5 + 0.5 * sin((u * 5.0 + v * 11.0) * TAU)
			var base := Color(0.66, 0.53, 0.35)
			var k := 0.86 + 0.18 * twist
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.48 + twist * 0.20
			rough = 0.95

		"burlap":
			var g := _sn(u * 6.0 + ox, v * 6.0 + oy)
			var base := Color(0.62, 0.52, 0.38)
			var k := 0.90 + 0.12 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50
			rough = 0.95

		"basket":
			var w1 := 0.5 + 0.5 * sin(u * 22.0 + sin(v * 22.0) * 1.2)
			var base := Color(0.64, 0.47, 0.25)
			var k := 0.85 + 0.18 * w1
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.48 + w1 * 0.15
			rough = 0.88

		"clay":
			var g := _sn(u * 5.0 + ox, v * 5.0 + oy)
			var base := Color(0.68, 0.39, 0.26)
			var k := 0.92 + 0.10 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50
			rough = 0.60

		"bread":
			var g := _sn(u * 6.0 + ox, v * 6.0 + oy)
			var base := Color(0.78, 0.51, 0.23)
			var k := 0.88 + 0.16 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50 + (g - 0.5) * 0.10
			rough = 0.82

		"dried_herbs":
			var g := _sn(u * 9.0 + ox, v * 9.0 + oy)
			var base := Color(0.38, 0.47, 0.22)
			var k := 0.82 + 0.24 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50 + (g - 0.5) * 0.15
			rough = 0.90

		"slate":
			var g := _sn(u * 8.0 + ox, v * 8.0 + oy)
			var base := Color(0.18, 0.22, 0.20)
			var k := 0.90 + 0.12 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50
			rough = 0.86

		"lantern_glass":
			col = Color(1.0, 0.80, 0.44)
			height = 0.50
			rough = 0.28

		_:
			col = WOOD_MID

	return {"albedo": col, "rough": rough, "height": height}

func _make_material() -> void:
	var p_alb := OUT_DIR + "stand_atlas_albedo.png"
	var p_nrm := OUT_DIR + "stand_atlas_normal.png"
	var p_rgh := OUT_DIR + "stand_atlas_roughness.png"
	var p_emi := OUT_DIR + "stand_atlas_emission.png"

	# Pastikan PNG utama benar-benar ada, kalau tidak material akan kosong
	for p in [p_alb, p_nrm, p_rgh]:
		if not FileAccess.file_exists(p):
			push_error("[Atlas] file tidak ditemukan: %s (jalankan generator dulu)" % p)
			return

	var has_emi := FileAccess.file_exists(p_emi)
	var steps := 5 if has_emi else 4

	var t := '[gd_resource type="StandardMaterial3D" load_steps=%d format=3]\n\n' % steps
	t += '[ext_resource type="Texture2D" path="%s" id="1_alb"]\n' % p_alb
	t += '[ext_resource type="Texture2D" path="%s" id="2_nrm"]\n' % p_nrm
	t += '[ext_resource type="Texture2D" path="%s" id="3_rgh"]\n' % p_rgh
	if has_emi:
		t += '[ext_resource type="Texture2D" path="%s" id="4_emi"]\n' % p_emi
	t += '\n[resource]\n'
	t += 'resource_name = "food_stall_atlas"\n'
	t += 'vertex_color_use_as_albedo = true\n'
	t += 'albedo_texture = ExtResource("1_alb")\n'
	t += 'metallic = 0.0\n'
	t += 'metallic_specular = %s\n' % SPECULAR
	t += 'roughness = 1.0\n'
	t += 'roughness_texture = ExtResource("3_rgh")\n'
	t += 'roughness_texture_channel = 0\n'
	t += 'normal_enabled = true\n'
	t += 'normal_scale = %s\n' % NORMAL_SCALE
	t += 'normal_texture = ExtResource("2_nrm")\n'
	if has_emi:
		t += 'emission_enabled = true\n'
		t += 'emission_operator = 1\n'                 # 1 = Multiply (default 0 = Add, bikin kuning merata)
		t += 'emission = Color(1, 1, 1, 1)\n'          # warna sudah ada di tekstur
		t += 'emission_energy_multiplier = %s\n' % EMISSION_ENERGY
		t += 'emission_texture = ExtResource("4_emi")\n'
	t += 'texture_filter = 5\n'   # 5 = LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_write_text(OUT_DIR + MAT_FILE, t)
	EditorInterface.get_resource_filesystem().scan()
	print("[Atlas] material ditulis: ", MAT_FILE, " (emission: ", has_emi, ")")


func _write_text(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("[Atlas] gagal tulis %s (err %d)" % [path, FileAccess.get_open_error()])
		return
	f.store_string(text)
	f.close()
