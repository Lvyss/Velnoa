@tool
extends EditorScript
## Generator atlas Walls Elderbrook v4 — Terstandarisasi ke ElderbrookMaterialPalette & Painter!
## Tetap memiliki albedo campuran milik Walls sendiri (CELLS + wall_masonry + wall_plinth),
## namun 100% seragam jenis Batu (ASHLAR/CARVED/RUBBLE), Kayu (PLANK/TIMBER), dan Besi (WROUGHT).

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Walls/"
const Pal = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_palette.gd")
const Pnt = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_painter.gd")

const SIZE := 1024
const CELL := 256

const MAKE_MATERIAL := true
const MAT_FILE := "walls_atlas_mat.tres"
const MASONRY_MAT_FILE := "walls_masonry_mat.tres"
const SPECULAR := 0.50
const USE_NORMAL := true
const NORMAL_SCALE := 0.85
const EMISSION_ENERGY := 1.15

const CELLS := {
	"stone": Vector2i(0, 0), "stone_light": Vector2i(1, 0),
	"stone_dark": Vector2i(2, 0), "stone_moss": Vector2i(3, 0),
	"core": Vector2i(0, 1), "wood": Vector2i(1, 1),
	"wood_dark": Vector2i(2, 1), "iron": Vector2i(3, 1),
	"lantern_glass": Vector2i(0, 2),
}

const REGIONS := {
	"wall_masonry": Rect2i(512, 512, 512, 512),
	"wall_plinth": Rect2i(0, 768, 512, 256),
}


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	var albedo := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var orm := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8) # R=AO, G=Roughness, B=Metallic
	var emission := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var normal := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var height := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	albedo.fill(Color(0.37, 0.35, 0.32, 1.0))
	orm.fill(Color(1.0, 0.90, 0.0, 1.0))
	emission.fill(Color(0.0, 0.0, 0.0, 1.0))
	normal.fill(Color(0.5, 0.5, 1.0, 1.0))
	height.fill(Color(0.5, 0.5, 0.5, 1.0))

	for cell_key in CELLS:
		var cell := String(cell_key)
		var c: Vector2i = CELLS[cell]
		var rc := Rect2i(c.x * CELL, c.y * CELL, CELL, CELL)
		var hs := PackedFloat32Array()
		hs.resize(CELL * CELL)
		var n_str := 1.10
		for fy in CELL:
			var v := (float(fy) + 0.5) / float(CELL)
			for fx in CELL:
				var u := (float(fx) + 0.5) / float(CELL)
				var res := _sample(cell, c, u, v)
				var hv := clampf(float(res["height"]), 0.0, 1.0)
				albedo.set_pixel(rc.position.x + fx, rc.position.y + fy, res["albedo"])
				orm.set_pixel(rc.position.x + fx, rc.position.y + fy, Pnt.make_orm(res["ao"], res["rough"], res["metal"]))
				height.set_pixel(rc.position.x + fx, rc.position.y + fy, Color(hv, hv, hv, 1.0))
				hs[fy * CELL + fx] = hv
				if res.has("emi"):
					emission.set_pixel(rc.position.x + fx, rc.position.y + fy, res["emi"])
		var cell_n_str := 1.70 if cell in ["wood", "wood_dark", "iron"] else n_str
		Pnt.bake_normal_region(rc, hs, normal, cell_n_str, true, true)

	# Bake seamless multi-size ashlar masonry (chamfer 45° + celah dalam + heightmap Deep Parallax!)
	Pnt.paint_masonry_region(
		REGIONS["wall_masonry"], Pal.StoneVariant.ASHLAR, 8, 5.4,
		albedo, normal, orm,
		{
			"gap_uv": 0.009, "bevel_uv": 0.022, "corner_uv": 0.016, "wobble_uv": 0.004,
			"bottom_moss": 0.36, "normal_strength": 1.35, "wrap_x": true, "wrap_y": false, "seed": 4041
		},
		height
	)
	Pnt.paint_masonry_region(
		REGIONS["wall_plinth"], Pal.StoneVariant.RUBBLE, 2, 4.6,
		albedo, normal, orm,
		{
			"gap_uv": 0.012, "bevel_uv": 0.028, "corner_uv": 0.022, "wobble_uv": 0.005,
			"bottom_moss": 0.62, "normal_strength": 1.35, "wrap_x": true, "wrap_y": false, "seed": 5051
		},
		height
	)

	albedo.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_albedo.png"))
	orm.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_roughness.png"))
	normal.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_normal.png"))
	emission.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_emission.png"))
	height.save_png(ProjectSettings.globalize_path(OUT_DIR + "walls_atlas_height.png"))
	print("[Walls atlas v4] PNG selesai dalam %d ms." % (Time.get_ticks_msec() - t0))
	_bake_masonry_1k()
	if MAKE_MATERIAL:
		if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
			Engine.get_singleton("EditorInterface").call("get_resource_filesystem").call("scan")
		_make_material()
		_make_masonry_material()


func _sample(cell: String, c: Vector2i, u: float, v: float) -> Dictionary:
	var sd := 900 + c.x * 37 + c.y * 71
	match cell:
		"stone":
			return Pnt.sample_stone(u, v, Pal.StoneVariant.ASHLAR, {"moss": 0.16, "temp_mix": 0.50, "seed": sd})
		"stone_light":
			return Pnt.sample_stone(u, v, Pal.StoneVariant.CARVED, {"moss": 0.05, "temp_mix": 0.55, "seed": sd})
		"stone_dark":
			return Pnt.sample_stone(u, v, Pal.StoneVariant.RUBBLE, {"moss": 0.32, "temp_mix": 0.42, "seed": sd})
		"stone_moss":
			return Pnt.sample_stone(u, v, Pal.StoneVariant.ASHLAR, {"moss": 0.88, "temp_mix": 0.45, "seed": sd})
		"core":
			var g := Pnt.fbm(u, v, 8, 8, 2, sd)
			var mc := Pal.STONE_MORTAR_DARK * (0.90 + 0.20 * g)
			return {"albedo": Color(mc.r, mc.g, mc.b, 1.0), "rough": 0.96, "metal": 0.0, "ao": 0.72, "height": 0.45 + g * 0.08}
		"wood":
			return Pnt.sample_wood(u, v, Pal.WoodVariant.PLANK, {"vertical": false, "planks": 4, "wear": 0.24, "seed": sd})
		"wood_dark":
			return Pnt.sample_wood(u, v, Pal.WoodVariant.TIMBER, {"vertical": false, "planks": 0, "wear": 0.35, "seed": sd})
		"iron":
			return Pnt.sample_iron(u, v, Pal.IronVariant.WROUGHT, {"patina": 0.25, "hammer_marks": 0.55, "seed": sd})
		"lantern_glass":
			var du := (u - 0.5) * 2.0
			var dv := (v - 0.55) * 1.8
			var r := sqrt(du * du + dv * dv)
			var core := 1.0 - smoothstep(0.0, 0.38, r)
			var glow := 1.0 - smoothstep(0.15, 0.95, r)
			var col := Color(0.76, 0.42, 0.16).lerp(Color(0.98, 0.72, 0.30), glow)
			col = col.lerp(Color(1.0, 0.95, 0.76), core * 0.85)
			var em_s := 0.40 + 0.60 * glow + 0.35 * core
			return {
				"albedo": col, "rough": 0.26, "metal": 0.0, "ao": 1.0, "height": 0.5,
				"emi": Color(col.r * em_s, col.g * em_s, col.b * em_s, 1.0)
			}
	return {"albedo": Color(0.4, 0.4, 0.4, 1.0), "rough": 0.9, "metal": 0.0, "ao": 1.0, "height": 0.5}


func _make_material() -> void:
	var p_alb := OUT_DIR + "walls_atlas_albedo.png"
	var p_nrm := OUT_DIR + "walls_atlas_normal.png"
	var p_rgh := OUT_DIR + "walls_atlas_roughness.png"
	var p_emi := OUT_DIR + "walls_atlas_emission.png"
	var p_hgt := OUT_DIR + "walls_atlas_height.png"

	var t := '[gd_resource type="StandardMaterial3D" format=3 uid="uid://cynr4e007au6c"]\n\n'
	t += '[ext_resource type="Texture2D" path="%s" id="1_alb"]\n' % p_alb
	t += '[ext_resource type="Texture2D" path="%s" id="2_nrm"]\n' % p_nrm
	t += '[ext_resource type="Texture2D" path="%s" id="3_rgh"]\n' % p_rgh
	t += '[ext_resource type="Texture2D" path="%s" id="4_emi"]\n' % p_emi
	t += '[ext_resource type="Texture2D" path="%s" id="5_hgt"]\n' % p_hgt
	t += '\n[resource]\n'
	t += 'resource_name = "walls_atlas"\n'
	t += 'vertex_color_use_as_albedo = true\n'
	t += 'albedo_texture = ExtResource("1_alb")\n'
	t += 'metallic = 1.0\n'
	t += 'metallic_specular = %s\n' % SPECULAR
	t += 'metallic_texture = ExtResource("3_rgh")\n'
	t += 'metallic_texture_channel = 2\n'
	t += 'roughness = 1.0\n'
	t += 'roughness_texture = ExtResource("3_rgh")\n'
	t += 'roughness_texture_channel = 1\n'
	if USE_NORMAL:
		t += 'normal_enabled = true\n'
		t += 'normal_scale = %s\n' % NORMAL_SCALE
		t += 'normal_texture = ExtResource("2_nrm")\n'
	t += 'ao_enabled = true\n'
	t += 'ao_light_affect = 0.72\n'
	t += 'ao_texture = ExtResource("3_rgh")\n'
	t += 'ao_texture_channel = 0\n'
	t += 'heightmap_enabled = true\n'
	t += 'heightmap_scale = 4.5\n'
	t += 'heightmap_deep_parallax = true\n'
	t += 'heightmap_min_layers = 12\n'
	t += 'heightmap_max_layers = 32\n'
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
	print("[Walls atlas v4] material ditulis: ", MAT_FILE)


func _bake_masonry_1k() -> void:
	var t0 := Time.get_ticks_msec()
	var sz := 1024
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var nrm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var orm := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var hgt := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	alb.fill(Color(0.3, 0.3, 0.3, 1.0))
	nrm.fill(Color(0.5, 0.5, 1.0, 1.0))
	orm.fill(Color(1.0, 0.85, 0.0, 1.0))
	hgt.fill(Color(0.5, 0.5, 0.5, 1.0))

	Pnt.paint_masonry_region(
		Rect2i(0, 0, sz, sz), Pal.StoneVariant.ASHLAR, 8, 5.2,
		alb, nrm, orm,
		{
			"gap_uv": 0.0038, "bevel_uv": 0.015, "corner_uv": 0.011, "wobble_uv": 0.003,
			"bottom_moss": 0.26, "normal_strength": 1.35, "wrap_x": true, "wrap_y": true, "seed": 4041
		},
		hgt
	)

	# Full-range height + gradasi mortar tipis & halus (tidak tebal hitam)
	for y in sz:
		for x in sz:
			var hv := hgt.get_pixel(x, y).r
			var hn := clampf((hv - 0.06) / 0.86, 0.0, 1.0)
			var grad := lerpf(0.38, 1.0, smoothstep(0.03, 0.72, hn))
			var c := alb.get_pixel(x, y)
			alb.set_pixel(x, y, Color(c.r * grad, c.g * grad, c.b * grad, 1.0))
			hgt.set_pixel(x, y, Color(hn, hn, hn, 1.0))
			var o := orm.get_pixel(x, y)
			var ao := clampf(lerpf(0.24, o.r, smoothstep(0.03, 0.72, hn)), 0.18, 1.0)
			orm.set_pixel(x, y, Color(ao, o.g, o.b, 1.0))

	var gdir := ProjectSettings.globalize_path(OUT_DIR)
	alb.save_png(gdir + "walls_masonry_albedo.png")
	nrm.save_png(gdir + "walls_masonry_normal.png")
	orm.save_png(gdir + "walls_masonry_roughness.png")
	hgt.save_png(gdir + "walls_masonry_height.png")
	print("[Walls atlas v4] masonry 1024x1024 selesai dalam %d ms." % (Time.get_ticks_msec() - t0))


func _make_masonry_material() -> void:
	var p_alb := OUT_DIR + "walls_masonry_albedo.png"
	var p_nrm := OUT_DIR + "walls_masonry_normal.png"
	var p_rgh := OUT_DIR + "walls_masonry_roughness.png"
	var p_hgt := OUT_DIR + "walls_masonry_height.png"

	var t := '[gd_resource type="StandardMaterial3D" format=3]\n\n'
	t += '[ext_resource type="Texture2D" path="%s" id="1_alb"]\n' % p_alb
	t += '[ext_resource type="Texture2D" path="%s" id="2_nrm"]\n' % p_nrm
	t += '[ext_resource type="Texture2D" path="%s" id="3_rgh"]\n' % p_rgh
	t += '[ext_resource type="Texture2D" path="%s" id="4_hgt"]\n' % p_hgt
	t += '\n[resource]\n'
	t += 'resource_name = "walls_masonry"\n'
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
	t += 'normal_scale = 0.85\n'
	t += 'normal_texture = ExtResource("2_nrm")\n'
	t += 'ao_enabled = true\n'
	t += 'ao_light_affect = 0.38\n'
	t += 'ao_texture = ExtResource("3_rgh")\n'
	t += 'ao_texture_channel = 0\n'
	t += 'heightmap_enabled = true\n'
	t += 'heightmap_scale = 1.15\n'
	t += 'heightmap_deep_parallax = true\n'
	t += 'heightmap_min_layers = 6\n'
	t += 'heightmap_max_layers = 14\n'
	t += 'heightmap_texture = ExtResource("4_hgt")\n'
	t += 'texture_filter = 5\n'

	var f := FileAccess.open(OUT_DIR + MASONRY_MAT_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(t)
		f.close()
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").call("get_resource_filesystem").call("scan")
	print("[Walls atlas v4] material ditulis: ", MASONRY_MAT_FILE)
