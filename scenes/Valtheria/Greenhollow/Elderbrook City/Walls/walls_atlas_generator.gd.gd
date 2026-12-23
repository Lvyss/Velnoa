@tool
extends EditorScript
## Generator atlas Walls Elderbrook v3 — ochre/krem hangat, relief pillow lembut.
## Output: walls_atlas_albedo/normal/roughness/emission.png + walls_atlas_mat.tres

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Walls/"
const SIZE := 1024
const CELL := 256

const MAKE_MATERIAL := true
const MAT_FILE := "walls_atlas_mat.tres"
const SPECULAR := 0.3
const NORMAL_SCALE := 1.0
const NORMAL_STRENGTH := 4.5
const EMISSION_ENERGY := 1.8

const CELLS := {
	"stone": Vector2i(0, 0), "stone_light": Vector2i(1, 0),
	"stone_dark": Vector2i(2, 0), "stone_moss": Vector2i(3, 0),
	"core": Vector2i(0, 1), "wood": Vector2i(1, 1),
	"wood_dark": Vector2i(2, 1), "iron": Vector2i(3, 1),
	"lantern_glass": Vector2i(0, 2),
}

# ---- WARM OCHRE PALETTE ----
const STONE_BASE := Color(0.71, 0.60, 0.42)
const STONE_LIGHT := Color(0.83, 0.73, 0.53)
const STONE_DARK := Color(0.52, 0.43, 0.30)
const MOSS := Color(0.38, 0.46, 0.24)
const CORE_COL := Color(0.24, 0.20, 0.16)
const WOOD_MID := Color(0.42, 0.28, 0.17)
const IRON_COL := Color(0.22, 0.22, 0.26)

var _n := FastNoiseLite.new()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_n.seed = 9091
	_n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n.frequency = 1.0
	_n.fractal_octaves = 3
	_n.fractal_gain = 0.5

	var albedo := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rough := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var emission := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var normal := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	albedo.fill(Color(0.5, 0.5, 0.5, 1))
	rough.fill(Color(1, 1, 1, 1))
	emission.fill(Color(0, 0, 0, 1))
	normal.fill(Color(0.5, 0.5, 1.0, 1))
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
				var dx := (hr - hl) * NORMAL_STRENGTH
				var dy := (hd - hu) * NORMAL_STRENGTH
				var n := Vector3(-dx, dy, 1.0).normalized()
				normal.set_pixel(ix, iy, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))

	albedo.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_albedo.png"))
	rough.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_roughness.png"))
	normal.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_normal.png"))
	emission.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_emission.png"))
	print("[Walls atlas v3] PNG selesai.")
	if MAKE_MATERIAL:
		EditorInterface.get_resource_filesystem().scan()
		_make_material()


func _sn(x: float, y: float) -> float:
	return (_n.get_noise_2d(x, y) + 1.0) * 0.5


func _stone(base: Color, ox: float, oy: float, u: float, v: float, moss_amt: float) -> Dictionary:
	var big := _sn(u * 2.2 + ox, v * 2.2 + oy)
	var mid := _sn(u * 7.0 + ox, v * 7.0 + oy)
	var fine := _sn(u * 30.0 + ox, v * 30.0 + oy)
	var k := 0.84 + 0.16 * big + 0.10 * mid + 0.06 * fine
	var col := Color(base.r * k, base.g * k, base.b * k)

	# crack halus (hairline, tidak tebal)
	var cr := absf(_n.get_noise_2d(u * 6.0 + ox + 40.0, v * 6.0 + oy + 40.0))
	var crack := 0.0
	if cr < 0.012:
		crack = 1.0 - cr / 0.012
		col = col.darkened(0.22 * crack)

	# pitting halus
	var sp := _sn(u * 70.0 + ox, v * 70.0 + oy)
	if sp > 0.82:
		col = col.lightened(0.05)
	elif sp < 0.16:
		col = col.darkened(0.05)

	# lumut patchy
	if moss_amt > 0.0:
		var m := _sn(u * 3.5 + ox + 90.0, v * 3.5 + oy + 90.0)
		var mm := clampf((m - 0.46) * 3.0, 0.0, 1.0) * moss_amt
		col = col.lerp(Color(MOSS.r * k, MOSS.g * k, MOSS.b * k), mm * 0.85)

	# height: pillow lembut (big dominan)
	var h := 0.5 + (big - 0.5) * 0.55 + (mid - 0.5) * 0.28 + (fine - 0.5) * 0.10 - crack * 0.10
	var rg := 0.90 + (fine - 0.5) * 0.10
	return {"albedo": col, "rough": rg, "height": h}


func _sample(cell: String, c: Vector2i, u: float, v: float) -> Dictionary:
	var ox := float(c.x) * 31.7
	var oy := float(c.y) * 47.3
	match cell:
		"stone":
			return _stone(STONE_BASE, ox, oy, u, v, 0.22)
		"stone_light":
			return _stone(STONE_LIGHT, ox, oy, u, v, 0.10)
		"stone_dark":
			return _stone(STONE_DARK, ox, oy, u, v, 0.35)
		"stone_moss":
			return _stone(STONE_BASE, ox, oy, u, v, 1.0)
		"core":
			var g := _sn(u * 6.0 + ox, v * 6.0 + oy)
			var k := 0.9 + 0.2 * g
			return {"albedo": Color(CORE_COL.r * k, CORE_COL.g * k, CORE_COL.b * k), "rough": 0.95, "height": 0.5}
		"wood", "wood_dark":
			var wave := _sn(v * 2.0 + ox, u * 0.25 + oy) * 0.15
			var fa := _sn(v * 16.0 + ox + wave, u * 0.22 + oy)
			var fb := _sn(v * 34.0 + ox, u * 0.35 + oy)
			var grain := fa * 0.65 + fb * 0.35
			var k := 0.92 + 0.10 * grain
			var col := Color(WOOD_MID.r * k, WOOD_MID.g * k, WOOD_MID.b * k)
			if cell == "wood_dark":
				col = col.darkened(0.30)
			return {"albedo": col, "rough": 0.82, "height": 0.5 + (grain - 0.5) * 0.12}
		"iron":
			var g := _sn(u * 8.0 + ox, v * 8.0 + oy)
			var k := 0.88 + 0.16 * g
			return {"albedo": Color(IRON_COL.r * k, IRON_COL.g * k, IRON_COL.b * k), "rough": 0.5, "height": 0.5}
		"lantern_glass":
			return {"albedo": Color(1.0, 0.80, 0.44), "rough": 0.28, "height": 0.5}
	return {"albedo": Color(0.5, 0.5, 0.5), "rough": 1.0, "height": 0.5}


func _make_material() -> void:
	var p_alb := OUT_DIR + "walls_atlas_albedo.png"
	var p_nrm := OUT_DIR + "walls_atlas_normal.png"
	var p_rgh := OUT_DIR + "walls_atlas_roughness.png"
	var p_emi := OUT_DIR + "walls_atlas_emission.png"
	for p in [p_alb, p_nrm, p_rgh]:
		if not FileAccess.file_exists(p):
			push_error("[Walls atlas] file tidak ditemukan: %s" % p)
			return
	var has_emi := FileAccess.file_exists(p_emi)

	var t := '[gd_resource type="StandardMaterial3D" load_steps=%d format=3]\n\n' % (5 if has_emi else 4)
	t += '[ext_resource type="Texture2D" path="%s" id="1_alb"]\n' % p_alb
	t += '[ext_resource type="Texture2D" path="%s" id="2_nrm"]\n' % p_nrm
	t += '[ext_resource type="Texture2D" path="%s" id="3_rgh"]\n' % p_rgh
	if has_emi:
		t += '[ext_resource type="Texture2D" path="%s" id="4_emi"]\n' % p_emi
	t += '\n[resource]\n'
	t += 'resource_name = "walls_atlas"\n'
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
		t += 'emission_operator = 1\n'
		t += 'emission = Color(1, 1, 1, 1)\n'
		t += 'emission_energy_multiplier = %s\n' % EMISSION_ENERGY
		t += 'emission_texture = ExtResource("4_emi")\n'
	t += 'texture_filter = 5\n'

	var f := FileAccess.open(OUT_DIR + MAT_FILE, FileAccess.WRITE)
	if f == null:
		push_error("[Walls atlas] gagal tulis material (err %d)" % FileAccess.get_open_error())
		return
	f.store_string(t)
	f.close()
	EditorInterface.get_resource_filesystem().scan()
	print("[Walls atlas v3] material ditulis: ", MAT_FILE)
