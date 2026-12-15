@tool
extends EditorScript
## Generator atlas Potion Shop (1024x1024, sel 128px).
## Cell layout sama persis dengan CELLS di builder potion_shop_body / plot.

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Potion Shop/"
const SIZE := 1024
const CELL := 128

const CELLS := {
	"wood_plank": Vector2i(0, 0),
	"rough_beam": Vector2i(1, 0),
	"beam_worn": Vector2i(6, 1),
	"beam_fresh": Vector2i(7, 1),
	"beam_eroded": Vector2i(0, 2),
	"plank_worn": Vector2i(1, 2),
	"plank_fresh": Vector2i(2, 2),
	"shingle": Vector2i(0, 3),
	"stone": Vector2i(1, 3),
	"cobble": Vector2i(2, 3),
	"curb": Vector2i(3, 3),
	"dirt": Vector2i(4, 3),
	"sign": Vector2i(5, 3),
}

const WOOD_RAW := Color(0.64, 0.49, 0.32)

var _n := FastNoiseLite.new()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_n.seed = 4177
	_n.frequency = 1.0
	_n.fractal_octaves = 2
	_n.fractal_gain = 0.5

	var albedo: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rough: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var emission: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	emission.fill(Color(0, 0, 0, 1))
	var heights: PackedFloat32Array = PackedFloat32Array()
	heights.resize(SIZE * SIZE)
	heights.fill(0.5)

	for cell in CELLS:
		var c: Vector2i = CELLS[cell]
		var x0: int = c.x * CELL
		var y0: int = c.y * CELL
		for fy in CELL:
			for fx in CELL:
				var u: float = (float(fx) + 0.5) / float(CELL)
				var v: float = (float(fy) + 0.5) / float(CELL)
				var res: Dictionary = _sample(cell, c, u, v)
				var col: Color = res["albedo"]
				var r: float = clampf(float(res["rough"]), 0.08, 1.0)
				var ix: int = x0 + fx
				var iy: int = y0 + fy
				albedo.set_pixel(ix, iy, Color(clampf(col.r, 0.0, 1.0), clampf(col.g, 0.0, 1.0), clampf(col.b, 0.0, 1.0), 1.0))
				rough.set_pixel(ix, iy, Color(r, r, r, 1.0))
				heights[iy * SIZE + ix] = clampf(float(res["height"]), 0.0, 1.5)

	var normal: Image = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for cell in CELLS:
		var c: Vector2i = CELLS[cell]
		var x0: int = c.x * CELL
		var y0: int = c.y * CELL
		for fy in CELL:
			for fx in CELL:
				var ix: int = x0 + fx
				var iy: int = y0 + fy
				var hl: float = heights[iy * SIZE + x0 + clampi(fx - 1, 0, CELL - 1)]
				var hr: float = heights[iy * SIZE + x0 + clampi(fx + 1, 0, CELL - 1)]
				var hu: float = heights[(y0 + clampi(fy - 1, 0, CELL - 1)) * SIZE + ix]
				var hd: float = heights[(y0 + clampi(fy + 1, 0, CELL - 1)) * SIZE + ix]
				var dx: float = (hr - hl) * 2.2
				var dy: float = (hd - hu) * 2.2
				var n: Vector3 = Vector3(-dx, dy, 1.0).normalized()
				normal.set_pixel(ix, iy, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))

	albedo.save_png(ProjectSettings.globalize_path(OUT_DIR + "potion_shop_albedo.png"))
	rough.save_png(ProjectSettings.globalize_path(OUT_DIR + "potion_shop_roughness.png"))
	normal.save_png(ProjectSettings.globalize_path(OUT_DIR + "potion_shop_normal.png"))
	emission.save_png(ProjectSettings.globalize_path(OUT_DIR + "potion_shop_emission.png"))

	print("✅ Potion Shop atlas selesai (1024x1024, sel 128px).")


func _make_material() -> void:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	var base: String = OUT_DIR

	var tex_albedo: Texture2D = load(base + "potion_shop_albedo.png") as Texture2D
	var tex_rough: Texture2D = load(base + "potion_shop_roughness.png") as Texture2D
	var tex_normal: Texture2D = load(base + "potion_shop_normal.png") as Texture2D
	var tex_emit: Texture2D = load(base + "potion_shop_emission.png") as Texture2D

	mat.albedo_texture = tex_albedo
	mat.roughness_texture = tex_rough
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.normal_enabled = true
	mat.normal_texture = tex_normal
	mat.normal_scale = 1.0
	mat.emission_enabled = true
	mat.emission_texture = tex_emit
	mat.emission_energy_multiplier = 1.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var err: Error = ResourceSaver.save(mat, OUT_DIR + "potion_shop_material.tres")
	print("material save err=", err)


# ---------------- helpers ----------------
func _hash(x: float) -> float:
	var s: float = sin(x * 12.9898) * 43758.5453
	return s - floor(s)


func _sn(x: float, y: float) -> float:
	return (_n.get_noise_2d(x, y) + 1.0) * 0.5


func _sample(cell: String, c: Vector2i, u: float, v: float) -> Dictionary:
	var ox: float = float(c.x) * 31.7
	var oy: float = float(c.y) * 47.3
	var col: Color = Color(0.47, 0.31, 0.19)
	var rough: float = 0.82
	var height: float = 0.5

	match cell:
		"wood_plank", "plank_worn", "plank_fresh", "rough_beam", "beam_worn", "beam_fresh", "beam_eroded":
			var vertical: bool = cell in ["wood_plank", "plank_worn", "plank_fresh"]
			var across: float = u if vertical else v
			var along: float = v if vertical else u
			var wave: float = _sn(across * 2.0 + ox, along * 0.25 + oy) * 0.15
			var fiber_a: float = _sn(across * 16.0 + ox + wave, along * 0.22 + oy)
			var fiber_b: float = _sn(across * 34.0 + ox, along * 0.35 + oy)
			var grain: float = fiber_a * 0.65 + fiber_b * 0.35

			if cell == "beam_fresh" or cell == "plank_fresh":
				col = Color(0.62, 0.42, 0.26)
			elif cell == "beam_worn" or cell == "plank_worn":
				col = Color(0.55, 0.45, 0.36)
			elif cell == "beam_eroded":
				col = Color(0.46, 0.33, 0.22)
			elif cell == "rough_beam":
				col = Color(0.52, 0.34, 0.21)
			else:
				col = Color(0.59, 0.39, 0.24)

			var k: float = 0.92 + 0.10 * grain
			col = Color(col.r * k, col.g * k, col.b * k)
			if grain > 0.68:
				col = col.lerp(WOOD_RAW, 0.12)
			height = 0.5 + (grain - 0.5) * 0.10
			rough = 0.82

		"shingle":
			var rows: float = 5.0
			var rv: float = v * rows
			var rid: int = int(floor(rv))
			var rid_f: float = float(rid)
			var rf: float = rv - rid_f
			var u_off: float = u + rid_f * 0.5
			var cols: float = 4.0
			var cu: float = u_off * cols
			var cid: int = int(floor(cu))
			var cid_f: float = float(cid)
			var cf: float = cu - cid_f
			var rnd: float = _hash(cid_f * 17.3 + rid_f * 5.1 + ox * 0.01)
			var base: Color = Color(0.42, 0.33, 0.25).lerp(Color(0.56, 0.44, 0.32), rnd)
			var top_edge: float = smoothstep(0.0, 0.05, rf)
			var bot_edge: float = 1.0 - smoothstep(0.92, 1.0, rf)
			var side_l: float = smoothstep(0.0, 0.05, cf)
			var side_r: float = 1.0 - smoothstep(0.95, 1.0, cf)
			var bevel: float = minf(minf(top_edge, bot_edge), minf(side_l, side_r))
			col = base.darkened((1.0 - bevel) * 0.45)
			var moss: float = _sn(u * 3.5 + ox, v * 3.5 + oy)
			if moss > 0.70:
				col = col.lerp(Color(0.36, 0.43, 0.22), (moss - 0.70) * 2.5)
			height = 0.50 + (bevel - 0.5) * 0.22
			rough = 0.86

		"stone":
			var g: float = _sn(u * 5.0 + ox, v * 5.0 + oy)
			var rows: float = 3.0
			var cols: float = 3.0
			var rv: float = v * rows
			var rid: int = int(floor(rv))
			var rid_f: float = float(rid)
			var rf: float = rv - rid_f
			var u_off: float = u + rid_f * 0.5
			var cu: float = u_off * cols
			var cid: int = int(floor(cu))
			var cid_f: float = float(cid)
			var cf: float = cu - cid_f
			var rnd: float = _hash(cid_f * 11.7 + rid_f * 3.3 + ox * 0.02)
			var base: Color = Color(0.50, 0.49, 0.46).lerp(Color(0.62, 0.61, 0.57), rnd)
			var solid_v: float = smoothstep(0.0, 0.06, rf) * smoothstep(1.0, 0.94, rf)
			var solid_u: float = smoothstep(0.0, 0.05, cf) * smoothstep(1.0, 0.95, cf)
			var solid: float = minf(solid_v, solid_u)
			col = base.lerp(Color(0.30, 0.29, 0.27), (1.0 - solid) * 0.75)
			var k: float = 0.92 + 0.15 * g
			col = Color(col.r * k, col.g * k, col.b * k)
			height = 0.48 + (solid - 0.6) * 0.25 + (g - 0.5) * 0.05
			rough = 0.88

		"cobble":
			var g: float = _sn(u * 6.0 + ox, v * 6.0 + oy)
			var rows: float = 3.0
			var cols: float = 3.0
			var rv: float = v * rows
			var rid: int = int(floor(rv))
			var rid_f: float = float(rid)
			var rf: float = rv - rid_f
			var u_off: float = u + rid_f * 0.5
			var cu: float = u_off * cols
			var cid: int = int(floor(cu))
			var cid_f: float = float(cid)
			var cf: float = cu - cid_f
			var rnd: float = _hash(cid_f * 13.1 + rid_f * 7.7 + ox * 0.03)
			var base: Color = Color(0.46, 0.45, 0.42).lerp(Color(0.60, 0.58, 0.54), rnd)
			var dx: float = cf - 0.5
			var dy: float = rf - 0.5
			var dist: float = sqrt(dx * dx + dy * dy) * 2.0
			var mound: float = 1.0 - smoothstep(0.55, 0.90, dist)
			var gap: float = smoothstep(0.55, 0.90, dist)
			col = base.lerp(Color(0.26, 0.25, 0.22), gap * 0.75)
			var k: float = 0.92 + 0.15 * g
			col = Color(col.r * k, col.g * k, col.b * k)
			height = 0.42 + mound * 0.30
			rough = 0.86

		"curb":
			var g: float = _sn(u * 5.0 + ox, v * 5.0 + oy)
			var base: Color = Color(0.58, 0.58, 0.55)
			var k: float = 0.90 + 0.16 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			var edge: float = 1.0 - smoothstep(0.0, 0.05, u) * smoothstep(0.0, 0.05, 1.0 - u)
			col = col.darkened(edge * 0.15)
			height = 0.50 + (g - 0.5) * 0.12
			rough = 0.88

		"dirt":
			var g: float = _sn(u * 6.0 + ox, v * 6.0 + oy)
			var g2: float = _sn(u * 22.0 + ox, v * 22.0 + oy)
			var base: Color = Color(0.47, 0.37, 0.23)
			var k: float = 0.85 + 0.25 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			var speck: float = _hash(floor(u * 40.0) + floor(v * 40.0) * 100.0 + ox)
			if speck > 0.93:
				col = col.lerp(Color(0.35, 0.45, 0.22), 0.55)
			elif speck > 0.88:
				col = col.lerp(Color(0.35, 0.30, 0.22), 0.45)
			height = 0.50 + (g - 0.5) * 0.15 + (g2 - 0.5) * 0.10
			rough = 0.95

		"sign":
			var across: float = v
			var along: float = u
			var wave: float = _sn(across * 2.0 + ox, along * 0.25 + oy) * 0.15
			var fiber_a: float = _sn(across * 14.0 + ox + wave, along * 0.20 + oy)
			var fiber_b: float = _sn(across * 30.0 + ox, along * 0.30 + oy)
			var grain: float = fiber_a * 0.65 + fiber_b * 0.35
			var base: Color = Color(0.48, 0.32, 0.18)
			var k: float = 0.88 + 0.16 * grain
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50 + (grain - 0.5) * 0.12
			rough = 0.82

		_:
			col = Color(0.47, 0.31, 0.19)

	return {"albedo": col, "rough": rough, "height": height}
