@tool
extends EditorScript
## Generator atlas Food Stall (Stand E-06, 1024x1024) — Terstandarisasi ke ElderbrookMaterialPalette & Painter!
## Tetap memiliki albedo campuran milik Food Stall sendiri (kayu, kain tenda, roti, herba, keranjang, lentera, tong),
## namun Kayu (PLANK/TIMBER) dan Besi (WROUGHT per-pixel metallic) 100% seragam dengan seluruh Elderbrook!

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Food Stall/Body/"
const Pal = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_palette.gd")
const Pnt = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_painter.gd")

const SIZE := 1024
const CELL := 128

const MAKE_MATERIAL := true
const MAT_FILE := "food_stall_atlas_mat.tres"
const SPECULAR := 0.50
const NORMAL_SCALE := 1.45
const EMISSION_ENERGY := 1.20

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
	"plank_fresh": Vector2i(2, 2), "crate_face": Vector2i(3, 2),
	"barrel_side": Vector2i(4, 2), "barrel_top": Vector2i(5, 2),
}

const CANVAS_CREAM := Color(0.76, 0.71, 0.61)
const CANVAS_RED := Color(0.58, 0.27, 0.24)

var _n := FastNoiseLite.new()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_n.seed = 6061
	_n.frequency = 1.0
	_n.fractal_octaves = 2
	_n.fractal_gain = 0.5

	var albedo := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var orm := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8) # R=AO, G=Roughness, B=Metallic
	var emission := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var normal := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var height := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	albedo.fill(Color(0.35, 0.25, 0.17, 1.0))
	orm.fill(Color(1.0, 0.85, 0.0, 1.0))
	emission.fill(Color(0.0, 0.0, 0.0, 1.0))
	normal.fill(Color(0.5, 0.5, 1.0, 1.0))
	height.fill(Color(0.5, 0.5, 0.5, 1.0))

	for cell_key in CELLS:
		var cell := String(cell_key)
		var c: Vector2i = CELLS[cell]
		var rc := Rect2i(c.x * CELL, c.y * CELL, CELL, CELL)
		var hs := PackedFloat32Array()
		hs.resize(CELL * CELL)
		for fy in CELL:
			var v := (float(fy) + 0.5) / float(CELL)
			for fx in CELL:
				var u := (float(fx) + 0.5) / float(CELL)
				var res := _sample(cell, c, u, v)
				var hv := clampf(float(res["height"]), 0.0, 1.0)
				albedo.set_pixel(rc.position.x + fx, rc.position.y + fy, res["albedo"])
				orm.set_pixel(rc.position.x + fx, rc.position.y + fy, Pnt.make_orm(res.get("ao", 1.0), res["rough"], res.get("metal", 0.0)))
				height.set_pixel(rc.position.x + fx, rc.position.y + fy, Color(hv, hv, hv, 1.0))
				hs[fy * CELL + fx] = hv
				if res.has("emi"):
					emission.set_pixel(rc.position.x + fx, rc.position.y + fy, res["emi"])
		var is_wi := cell in ["wood_plank", "plank_worn", "plank_fresh", "wood_dark", "rough_beam", "beam_worn", "beam_fresh", "beam_eroded", "iron", "crate_face", "barrel_side", "barrel_top"]
		Pnt.bake_normal_region(rc, hs, normal, 1.70 if is_wi else 1.25, true, true)

	albedo.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_albedo.png"))
	orm.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_roughness.png"))
	normal.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_normal.png"))
	emission.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_emission.png"))
	height.save_png(ProjectSettings.globalize_path(OUT_DIR + "stand_atlas_height.png"))
	print("[Food Stall atlas v3] Selesai dalam %d ms." % (Time.get_ticks_msec() - t0))
	if MAKE_MATERIAL:
		if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
			Engine.get_singleton("EditorInterface").call("get_resource_filesystem").call("scan")
		_make_material()


func _sn(x: float, y: float) -> float:
	return (_n.get_noise_2d(x, y) + 1.0) * 0.5


func _sample(cell: String, c: Vector2i, u: float, v: float) -> Dictionary:
	var ox := float(c.x) * 31.7
	var oy := float(c.y) * 47.3
	var sd := 600 + c.x * 37 + c.y * 71
	var col := Color(0.35, 0.25, 0.17)
	var rough := 0.84
	var metal := 0.0
	var ao := 1.0
	var height := 0.5

	match cell:
		"wood_plank", "plank_worn", "plank_fresh":
			var shift := 0.0
			var wear := 0.22
			if cell == "plank_worn":
				shift = -0.05; wear = 0.36
			elif cell == "plank_fresh":
				shift = 0.06; wear = 0.12
			return Pnt.sample_wood(u, v, Pal.WoodVariant.PLANK, {"vertical": true, "planks": 3, "wear": wear, "tint_shift": shift, "seed": sd})

		"wood_dark", "rough_beam", "beam_worn", "beam_fresh", "beam_eroded":
			var shift := 0.0
			var wear := 0.28
			if cell == "wood_dark":
				shift = -0.10; wear = 0.32
			elif cell == "beam_worn":
				shift = -0.04; wear = 0.40
			elif cell == "beam_eroded":
				shift = -0.08; wear = 0.55
			elif cell == "beam_fresh":
				shift = 0.05; wear = 0.15
			var is_vert: bool = (cell == "wood_dark")
			return Pnt.sample_wood(u, v, Pal.WoodVariant.TIMBER, {"vertical": is_vert, "planks": 0, "wear": wear, "tint_shift": shift, "seed": sd})

		"iron":
			return Pnt.sample_iron(u, v, Pal.IronVariant.WROUGHT, {"patina": 0.26, "hammer_marks": 0.55, "seed": sd})

		"canvas_cream":
			var fold := _sn(u * 3.0 + ox, v * 3.0 + oy)
			var k := 0.94 + 0.08 * fold
			col = Color(CANVAS_CREAM.r * k, CANVAS_CREAM.g * k, CANVAS_CREAM.b * k)
			height = 0.48 + fold * 0.06
			rough = 0.92

		"canvas_red":
			var fold := _sn(u * 3.0 + ox, v * 3.0 + oy)
			col = CANVAS_RED
			if (u > 0.14 and u < 0.18) or (u > 0.82 and u < 0.86):
				col = CANVAS_CREAM
			var k := 0.94 + 0.08 * fold
			col = Color(col.r * k, col.g * k, col.b * k)
			height = 0.48 + fold * 0.06
			rough = 0.92

		"rope":
			var twist := 0.5 + 0.5 * sin((u * 5.0 + v * 11.0) * TAU)
			var base := Color(0.54, 0.42, 0.27)
			var k := 0.86 + 0.18 * twist
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.48 + twist * 0.18
			rough = 0.94

		"burlap":
			var g := _sn(u * 6.0 + ox, v * 6.0 + oy)
			var base := Color(0.52, 0.42, 0.31)
			var k := 0.90 + 0.12 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50
			rough = 0.95

		"basket":
			var w1 := 0.5 + 0.5 * sin(u * 22.0 + sin(v * 22.0) * 1.2)
			var base := Color(0.52, 0.37, 0.20)
			var k := 0.85 + 0.18 * w1
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.48 + w1 * 0.14
			rough = 0.88

		"clay":
			var g := _sn(u * 5.0 + ox, v * 5.0 + oy)
			var base := Color(0.56, 0.31, 0.20)
			var k := 0.92 + 0.10 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50
			rough = 0.66

		"bread":
			var g := _sn(u * 6.0 + ox, v * 6.0 + oy)
			var base := Color(0.68, 0.43, 0.19)
			var k := 0.88 + 0.16 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50 + (g - 0.5) * 0.10
			var slash := 0.0
			for vcf in [0.36, 0.64]:
				var vc: float = float(vcf)
				var du := (u - 0.5) / 0.30
				var dv := (v - (vc + (u - 0.5) * 0.28)) / 0.065
				var d2 := du * du + dv * dv
				if d2 < 1.0:
					slash = maxf(slash, 1.0 - d2)
			if slash > 0.0:
				var gs := smoothstep(0.0, 1.0, slash)
				col = col.lerp(Color(0.86, 0.68, 0.38), gs * 0.65)
				height -= gs * 0.18
			rough = 0.82

		"dried_herbs":
			var g := _sn(u * 9.0 + ox, v * 9.0 + oy)
			var base := Color(0.29, 0.38, 0.17)
			var k := 0.82 + 0.24 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50 + (g - 0.5) * 0.14
			rough = 0.90

		"slate":
			var g := _sn(u * 8.0 + ox, v * 8.0 + oy)
			var base := Color(0.16, 0.19, 0.18)
			var k := 0.90 + 0.12 * g
			col = Color(base.r * k, base.g * k, base.b * k)
			height = 0.50
			rough = 0.86
			var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			if edge < 0.05:
				col = col.darkened(0.25)
			var chalk := 0.0
			if v > 0.15 and v < 0.25 and u > 0.20 and u < 0.76:
				var letter_x := fmod((u - 0.20) * 9.0, 1.0)
				if letter_x < 0.22 or (letter_x > 0.65 and letter_x < 0.85) or (v < 0.185 and letter_x < 0.85):
					chalk = maxf(chalk, 0.85)
			for ri in 5:
				var ry := 0.34 + float(ri) * 0.105
				var wy := ry + sin(u * 26.0 + float(ri) * 1.9) * 0.014
				var max_u := 0.58 + 0.07 * sin(float(ri) * 2.3)
				if u > 0.13 and u < max_u and absf(v - wy) < 0.015:
					chalk = maxf(chalk, 0.82)
				if u > 0.72 and u < 0.86 and absf(v - ry) < 0.015:
					chalk = maxf(chalk, 0.82)
			var fy := 0.88 + sin(u * 22.0) * 0.012
			if u > 0.25 and u < 0.75 and absf(v - fy) < 0.012:
				chalk = maxf(chalk, 0.70)
			if chalk > 0.0:
				col = col.lerp(Color(0.86, 0.87, 0.83), chalk)
				height = 0.53
				rough = 0.92

		"lantern_glass":
			var is_band := (v < 0.11 or v > 0.89 or absf(u - 0.5) > 0.44 or absf(u - 0.5) < 0.04)
			var d1 := absf((u - 0.5) * 0.85 - (v - 0.5))
			var d2 := absf((u - 0.5) * 0.85 + (v - 0.5))
			var is_wire := is_band or d1 < 0.045 or d2 < 0.045
			if is_wire:
				return Pnt.sample_iron(u, v, Pal.IronVariant.WROUGHT, {"patina": 0.22, "seed": sd})
			else:
				var r_l := Vector2((u - 0.5) * 1.9, (v - 0.54) * 1.7).length()
				var core := 1.0 - smoothstep(0.0, 0.36, r_l)
				var glow := 1.0 - smoothstep(0.12, 0.95, r_l)
				col = Color(0.76, 0.42, 0.16).lerp(Color(0.98, 0.72, 0.30), glow)
				col = col.lerp(Color(1.0, 0.95, 0.76), core * 0.85)
				var em_s := 0.42 + 0.58 * glow + 0.35 * core
				return {
					"albedo": col, "rough": 0.26, "metal": 0.0, "ao": 1.0, "height": 0.46,
					"emi": Color(col.r * em_s, col.g * em_s, col.b * em_s, 1.0)
				}

		"crate_face":
			var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var is_frame := edge < 0.11
			var d1 := absf(u - v)
			var d2 := absf(u + v - 1.0)
			var is_brace := (not is_frame) and (d1 < 0.085 or d2 < 0.085 or absf(u - 0.5) < 0.06)
			if is_frame or is_brace:
				var rw := Pnt.sample_wood(u, v, Pal.WoodVariant.TIMBER, {"vertical": edge == minf(u, 1.0 - u), "wear": 0.25, "seed": sd})
				rw["height"] = float(rw["height"]) + 0.18
				return rw
			else:
				return Pnt.sample_wood(u, v, Pal.WoodVariant.PLANK, {"vertical": false, "planks": 4, "wear": 0.26, "tint_shift": -0.06, "seed": sd + 11})

		"barrel_side":
			var is_hoop := (v > 0.17 and v < 0.27) or (v > 0.73 and v < 0.83)
			if is_hoop:
				var ir := Pnt.sample_iron(u, v, Pal.IronVariant.WROUGHT, {"patina": 0.26, "hammer_marks": 0.55, "seed": sd + 7})
				ir["height"] = float(ir["height"]) + 0.18
				return ir
			else:
				var rw := Pnt.sample_wood(u, v, Pal.WoodVariant.PLANK, {"vertical": true, "planks": 8, "wear": 0.28, "seed": sd})
				if (v > 0.13 and v <= 0.17) or (v >= 0.27 and v < 0.31) or (v > 0.69 and v <= 0.73) or (v >= 0.83 and v < 0.87):
					rw["albedo"] = (rw["albedo"] as Color).darkened(0.22)
					rw["ao"] = float(rw["ao"]) * 0.75
				return rw

		"barrel_top":
			var rw := Pnt.sample_wood(u, v, Pal.WoodVariant.PLANK, {"vertical": true, "planks": 5, "wear": 0.28, "tint_shift": -0.05, "seed": sd})
			var r_dist := Vector2(u - 0.5, v - 0.5).length()
			var rim := smoothstep(0.41, 0.48, r_dist)
			rw["albedo"] = (rw["albedo"] as Color).darkened(rim * 0.20)
			rw["height"] = float(rw["height"]) + rim * 0.12
			return rw

	return {"albedo": col, "rough": rough, "metal": metal, "ao": ao, "height": height}


func _make_material() -> void:
	var p_alb := OUT_DIR + "stand_atlas_albedo.png"
	var p_nrm := OUT_DIR + "stand_atlas_normal.png"
	var p_rgh := OUT_DIR + "stand_atlas_roughness.png"
	var p_emi := OUT_DIR + "stand_atlas_emission.png"
	var p_hgt := OUT_DIR + "stand_atlas_height.png"

	var t := '[gd_resource type="StandardMaterial3D" format=3 uid="uid://dr47f7gasg5w2"]\n\n'
	t += '[ext_resource type="Texture2D" path="%s" id="1_alb"]\n' % p_alb
	t += '[ext_resource type="Texture2D" path="%s" id="2_nrm"]\n' % p_nrm
	t += '[ext_resource type="Texture2D" path="%s" id="3_rgh"]\n' % p_rgh
	t += '[ext_resource type="Texture2D" path="%s" id="4_emi"]\n' % p_emi
	t += '[ext_resource type="Texture2D" path="%s" id="5_hgt"]\n' % p_hgt
	t += '\n[resource]\n'
	t += 'resource_name = "food_stall_atlas"\n'
	t += 'vertex_color_use_as_albedo = true\n'
	t += 'albedo_texture = ExtResource("1_alb")\n'
	t += 'metallic = 1.0\n'
	t += 'metallic_specular = %s\n' % SPECULAR
	t += 'metallic_texture = ExtResource("3_rgh")\n'
	t += 'metallic_texture_channel = 2\n'
	t += 'roughness = 1.0\n'
	t += 'roughness_texture = ExtResource("3_rgh")\n'
	t += 'roughness_texture_channel = 1\n'
	t += 'normal_enabled = true\n'
	t += 'normal_scale = %s\n' % NORMAL_SCALE
	t += 'normal_texture = ExtResource("2_nrm")\n'
	t += 'ao_enabled = true\n'
	t += 'ao_light_affect = 0.75\n'
	t += 'ao_texture = ExtResource("3_rgh")\n'
	t += 'ao_texture_channel = 0\n'
	t += 'heightmap_enabled = true\n'
	t += 'heightmap_scale = 3.2\n'
	t += 'heightmap_deep_parallax = true\n'
	t += 'heightmap_min_layers = 12\n'
	t += 'heightmap_max_layers = 28\n'
	t += 'heightmap_texture = ExtResource("5_hgt")\n'
	t += 'emission_enabled = true\n'
	t += 'emission_operator = 1\n'
	t += 'emission = Color(1, 1, 1, 1)\n'
	t += 'emission_energy_multiplier = %s\n' % EMISSION_ENERGY
	t += 'emission_texture = ExtResource("4_emi")\n'
	t += 'texture_filter = 5\n'

	var f := FileAccess.open(OUT_DIR + MAT_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(t)
		f.close()
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").call("get_resource_filesystem").call("scan")
	print("[Food Stall atlas v2] material ditulis: ", MAT_FILE)
