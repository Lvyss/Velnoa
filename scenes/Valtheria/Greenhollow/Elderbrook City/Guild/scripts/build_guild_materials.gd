@tool
extends EditorScript
## build_guild_materials.gd - Builder MATERIAL KAYU + LAMPU untuk Adventurers Guild (Godot 4.x)
##
## Jalankan SETELAH build_guild.gd (File > Run, atau Ctrl+Shift+X).
## Yang dihasilkan:
##   1. Tekstur albedo + roughness + normal untuk 3 mesh (structure, roof, furniture)
##   2. 3 StandardMaterial3D (.tres) yang memakai tekstur tsb
##   3. Tangent pada mesh .res (wajib agar normal map bekerja; builder mesh tidak membuatnya)
##   4. guild_scene.tscn diperbarui: material terpasang + node "GuildLights"
##      (OmniLight3D + api emissive untuk 17 lentera dan chandelier)
##
## Catatan UV: mesh memakai proyeksi kotak dari posisi dunia, UV = meter * 0.25,
## jadi 1 tile tekstur = 4 x 4 meter. Semua tekstur tile mulus (seamless).
## Jika build_guild.gd dijalankan ulang, scene ditimpa -> jalankan skrip ini lagi.

const OUT := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Guild/"
const PREFIX := "guild_"
const TEX_DIR := OUT + "materials/Textures/"
const MAT_DIR := OUT + "materials/"
const MESH_DIR := OUT + "meshes/"
const SCENE_PATH := OUT + PREFIX + "scene.tscn"
const FLICKER_PATH := OUT + "scripts/" + PREFIX + "light_flicker.gd"
const SOURCE_ATLAS_PATH := TEX_DIR + "guild_source_atlas.jpg"

# ---------------- PENGATURAN ----------------
const TEX_SIZE := 512              # 512 cepat; 1024 lebih tajam (generate ~4x lebih lama)
const SAVE_PNG := true             # simpan juga .png agar bisa dibuka/diedit di luar Godot
const GRAIN_ALONG_U := true        # true: serat kayu horizontal (cocok balok panjang & lantai)
								   # false: serat vertikal (cocok tiang)
const ADD_LIGHTS := true
const FLICKER := true              # lampu berkedip halus seperti api
const LANTERN_SHADOWS := false     # 17 lentera + bayangan = berat; biarkan false
const CHANDELIER_SHADOWS := true
const LANTERN_COLOR := Color(1.0, 0.70, 0.36)
const LANTERN_ENERGY := 1.1
const LANTERN_RANGE := 5.5
const CHANDELIER_ENERGY := 2.2
const CHANDELIER_RANGE := 13.0

# Posisi nyala api lentera relatif titik pasang (sudah termasuk skala 1.28 di _mk_lantern)
const LANTERN_FLAME := Vector3(0.0, -0.34, 0.21)
# Posisi chandelier (sama dengan _place di build_furniture)
const CHANDELIER_POS := Vector3(0.0, 5.5, 0.4)

var scene_root: Node
var flicker_script: Script
var flame_mesh: SphereMesh
var flame_mat: StandardMaterial3D


# ============================================================
#  ENTRY POINT
# ============================================================
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEX_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))

	var mats := {}
	# Semua material utama dipotong langsung dari atlas 4x4 standar user (guild_source_atlas.jpg)
	# lalu normal map, roughness map, & AO map di-generate otomatis dari masing-masing tile!
	var src_atlas: Image = _load_source_atlas()
	if src_atlas != null:
		mats["structure"] = _build_from_source_tile(src_atlas, "structure", 2, 0, 0.76, 0.90, 2.2, 0.0, Color.WHITE, Color.BLACK, 0.0, 4, 1.2)
		mats["furniture"] = _build_from_source_tile(src_atlas, "furniture", 0, 0, 0.70, 0.86, 2.0, 0.0, Color.WHITE, Color.BLACK, 0.0, 4, 1.2)
		mats["plank"] = _build_from_source_tile(src_atlas, "plank", 1, 0, 0.72, 0.88, 2.6, 0.0, Color.WHITE, Color.BLACK, 0.0, 4, 2.4)
		mats["stone"] = _build_from_source_tile(src_atlas, "stone", 0, 1, 0.84, 0.96, 3.2, 0.0, Color.WHITE, Color.BLACK, 0.0, 4, 1.8)
		mats["stone_floor"] = _build_from_source_tile(src_atlas, "stone_floor", 2, 1, 0.82, 0.95, 3.0, 0.0, Color.WHITE, Color.BLACK, 0.0, 4, 3.2)
		mats["stone_solid"] = _build_from_source_tile(src_atlas, "stone_solid", 3, 1, 0.84, 0.94, 1.5, 0.0, Color.WHITE)
		mats["plaster"] = _build_from_source_tile(src_atlas, "plaster", 3, 1, 0.88, 0.96, 0.7, 0.0, Color(1.26, 1.22, 1.14))
		mats["metal"] = _build_from_source_tile(src_atlas, "metal", 0, 2, 0.36, 0.56, 1.8, 0.80, Color.WHITE)
		mats["steel_bright"] = _build_from_source_tile(src_atlas, "steel_bright", 2, 2, 0.26, 0.42, 1.2, 0.55, Color(1.55, 1.58, 1.62))
		mats["lantern_body"] = _build_from_source_tile(src_atlas, "lantern_body", 3, 1, 0.48, 0.66, 1.4, 0.35, Color(0.78, 0.71, 0.67))
		mats["lantern_glass"] = _build_from_source_tile(src_atlas, "lantern_glass", 0, 3, 0.22, 0.35, 0.4, 0.0, Color.WHITE, Color(1.0, 0.72, 0.28), 2.2, 36, 1.0, false)
		mats["paper"] = _build_from_source_tile(src_atlas, "paper", 1, 3, 0.82, 0.92, 0.8, 0.0, Color(1.28, 1.22, 1.10))
	else:
		for k in ["structure", "furniture", "plank", "stone", "stone_solid", "plaster", "metal"]:
			mats[k] = _build_material(String(k))
		mats["stone_floor"] = mats["stone"]
		mats["steel_bright"] = mats["metal"]
		mats["lantern_body"] = _build_flat_mat("lantern_body", Color(0.58, 0.52, 0.49), 0.55)
		mats["lantern_glass"] = _build_lantern_glass_mat()
		mats["paper"] = _build_flat_mat("paper", Color(0.86, 0.79, 0.64), 0.86)

	# Genteng merah-bata terracotta (tidak ada di atlas 4x4)
	mats["roof"] = _build_material("roof")

	mats["cloth"] = _build_flat_mat("cloth", Color(0.46, 0.12, 0.13), 0.90)
	mats["book_red"] = _build_flat_mat("book_red", Color(0.52, 0.14, 0.13), 0.78)
	mats["book_blue"] = _build_flat_mat("book_blue", Color(0.16, 0.25, 0.44), 0.78)
	mats["book_green"] = _build_flat_mat("book_green", Color(0.16, 0.35, 0.21), 0.78)
	mats["book_brown"] = _build_flat_mat("book_brown", Color(0.36, 0.20, 0.11), 0.80)
	mats["book_gold"] = _build_flat_mat("book_gold", Color(0.64, 0.47, 0.18), 0.76)
	mats["soot"] = _build_flat_mat("soot", Color(0.06, 0.055, 0.05), 0.98)
	mats["emblem_red"] = _build_flat_mat("emblem_red", Color(0.64, 0.10, 0.11), 0.58)
	mats["emblem_gold"] = _build_metal_flat_mat("emblem_gold", Color(0.82, 0.62, 0.28), 0.34, 0.78)
	mats["leather_dark"] = _build_flat_mat("leather_dark", Color(0.36, 0.18, 0.09), 0.74)
	mats["grip_blue"] = _build_flat_mat("grip_blue", Color(0.14, 0.21, 0.36), 0.72)

	var tangent_meshes: Array = [
		"structure", "roof", "furniture", "exterior", "props",
		"interior1", "interior2_wood", "interior2_metal", "lantern",
	]
	for tm in tangent_meshes:
		_ensure_tangents(MESH_DIR + PREFIX + String(tm) + ".res")

	_apply_to_scene(mats)
	print("== MATERIAL (KAYU, BATU, GENTENG, BESI) & LAMPU SELESAI ==")
	get_editor_interface().get_resource_filesystem().scan()


# ============================================================
#  PRESET MATERIAL (standar referensi: Gambar 1 desa & Gambar 2 armor)
# ============================================================
func _preset(kind: String) -> Dictionary:
	match kind:
		"structure":
			# Kayu oak balok / tiang / frame / pilar (Gambar 1): kayu utuh TANPA garis potongan papan, serat vertikal
			return {
				"type": "timber", "seed": 1101, "rings": 5.0, "vertical": true,
				"dark": Color(0.24, 0.155, 0.095), "light": Color(0.46, 0.315, 0.19),
				"rough": 0.82, "rough_var": 0.10, "knots": 5,
				"wear": 0.25, "normal": 1.6, "metallic": 0.0
			}
		"roof":
			# Genteng merah-bata / terracotta (Gambar 1 gedung kiri): hangat, matte, overlap tegas
			return {
				"type": "shingles", "seed": 2202, "rows": 14, "cols": 18,
				"dark": Color(0.38, 0.15, 0.10), "light": Color(0.68, 0.30, 0.19),
				"weathered": Color(0.48, 0.35, 0.28),
				"rough": 0.86, "rough_var": 0.08, "tone_var": 0.55,
				"wear": 0.25, "normal": 3.4, "metallic": 0.0
			}
		"stone":
			# Batu dinding, cerobong & lantai batu (Gambar 1): warm stone grey, nat halus agar tidak dobel hitam
			return {
				"type": "stone", "seed": 4404, "rows": 10,
				"dark": Color(0.40, 0.37, 0.33), "light": Color(0.64, 0.60, 0.54),
				"grout": Color(0.24, 0.22, 0.20), "moss": Color(0.38, 0.41, 0.31),
				"rough": 0.90, "rough_var": 0.08, "tone_var": 0.38,
				"wear": 0.28, "normal": 2.8, "metallic": 0.0
			}
		"stone_solid":
			# Batuan utuh tanpa garis bata (untuk fireplace & badan cerobong dasar)
			return {
				"type": "stone_solid", "seed": 4414,
				"dark": Color(0.38, 0.35, 0.31), "light": Color(0.62, 0.58, 0.52),
				"rough": 0.90, "rough_var": 0.08, "wear": 0.25, "normal": 1.8, "metallic": 0.0
			}
		"plaster":
			# Plester dinding lantai 2 & dormer (Gambar 1): putih-krem hangat polos dengan tekstur plester halus
			return {
				"type": "plaster", "seed": 6606,
				"dark": Color(0.76, 0.72, 0.64), "light": Color(0.91, 0.88, 0.81),
				"rough": 0.91, "rough_var": 0.06, "normal": 0.85, "metallic": 0.0
			}
		"metal":
			# Besi / baja tempa (Gambar 2 armor): abu baja netral-sejuk, goresan halus, metallic
			return {
				"type": "metal", "seed": 5505,
				"dark": Color(0.28, 0.30, 0.33), "light": Color(0.72, 0.75, 0.79),
				"patina": Color(0.36, 0.30, 0.26),
				"rough": 0.38, "rough_var": 0.16, "scratches": 90,
				"wear": 0.28, "normal": 2.2, "metallic": 0.80
			}
		"plank":
			# Papan lantai 2 (Gambar 1): model plank kayu hangat dengan alur & sambungan papan
			return {
				"type": "planks", "seed": 3313, "planks": 16, "rings": 3.5,
				"dark": Color(0.30, 0.19, 0.115), "light": Color(0.55, 0.38, 0.225),
				"rough": 0.78, "rough_var": 0.11, "groove": 1.8, "knots": 5,
				"wear": 0.22, "tone_var": 0.35, "normal": 2.4, "metallic": 0.0
			}
		_:
			# Kayu furnitur / props (Gambar 1): kayu oak hangat utuh tanpa potongan bata/papan
			return {
				"type": "timber", "seed": 3303, "rings": 4.5, "vertical": false,
				"dark": Color(0.32, 0.205, 0.125), "light": Color(0.56, 0.39, 0.235),
				"rough": 0.76, "rough_var": 0.10, "knots": 4,
				"wear": 0.18, "normal": 1.4, "metallic": 0.0
			}


# ============================================================
#  MATERIAL
# ============================================================
func _build_material(kind: String) -> StandardMaterial3D:
	var p: Dictionary = _preset(kind)
	var mtype: String = String(p["type"])
	print("Generate material '%s' (%s, %dx%d) ..." % [kind, mtype, TEX_SIZE, TEX_SIZE])
	var maps: Dictionary
	match mtype:
		"timber":
			maps = _gen_timber(p)
		"planks":
			maps = _gen_planks(p)
		"shingles":
			maps = _gen_shingles(p)
		"stone":
			maps = _gen_stone(p)
		"stone_solid":
			maps = _gen_stone_solid(p)
		"plaster":
			maps = _gen_plaster(p)
		"metal":
			maps = _gen_metal(p)
		_:
			maps = _gen_planks(p)

	var alb: PackedByteArray = maps["albedo"]
	var rgh: PackedByteArray = maps["rough"]
	var hgt: PackedFloat32Array = maps["height"]

	var do_transpose: bool = (mtype == "planks" and not GRAIN_ALONG_U) or (mtype == "timber" and bool(p.get("vertical", false)))
	if do_transpose:
		alb = _transpose_bytes(alb, 3)
		rgh = _transpose_bytes(rgh, 3)
		hgt = _transpose_floats(hgt)

	var nrm: PackedByteArray = _normal_from_height(hgt, float(p["normal"]))

	var base := PREFIX + kind
	var t_alb: Texture2D = _save_tex(_to_image(alb, false), base + "_albedo")
	var t_rgh: Texture2D = _save_tex(_to_image(rgh, false), base + "_roughness")
	var t_nrm: Texture2D = _save_tex(_to_image(nrm, true), base + "_normal")

	var m := StandardMaterial3D.new()
	m.resource_name = base
	m.albedo_texture = t_alb
	m.roughness = 1.0
	m.roughness_texture = t_rgh
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = t_nrm
	m.normal_scale = 1.0
	m.metallic = float(p.get("metallic", 0.0))
	m.metallic_specular = 0.6 if m.metallic > 0.5 else 0.35
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var path := MAT_DIR + PREFIX + "mat_" + kind + ".tres"
	var err := ResourceSaver.save(m, path)
	if err != OK:
		push_error("Gagal menyimpan material %s (error %d)" % [path, err])
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D


func _build_flat_mat(kind: String, col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = PREFIX + kind
	m.albedo_color = col
	m.roughness = rough
	m.metallic = 0.0
	var path := MAT_DIR + PREFIX + "mat_" + kind + ".tres"
	ResourceSaver.save(m, path)
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D


func _build_metal_flat_mat(kind: String, col: Color, rough: float, met: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = PREFIX + kind
	m.albedo_color = col
	m.roughness = rough
	m.metallic = met
	m.metallic_specular = 0.6
	var path := MAT_DIR + PREFIX + "mat_" + kind + ".tres"
	ResourceSaver.save(m, path)
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D


func _load_source_atlas() -> Image:
	var gpath := ProjectSettings.globalize_path(SOURCE_ATLAS_PATH)
	var img := Image.load_from_file(gpath)
	if img == null or img.is_empty():
		push_warning("Atlas sumber tidak ditemukan: " + gpath)
		return null
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	return img


func _build_from_source_tile(src: Image, kind: String, cx: int, cy: int,
		rough_lo: float, rough_hi: float, nrm_str: float, met_val: float,
		tint: Color, em_col: Color = Color.BLACK, em_energy: float = 0.0, inset_px: int = 4, uv_sc: float = 1.0, seamless: bool = true) -> StandardMaterial3D:
	var tw: int = src.get_width() / 4
	var th: int = src.get_height() / 4
	var sub: Image = src.get_region(Rect2i(cx * tw + inset_px, cy * th + inset_px, tw - inset_px * 2, th - inset_px * 2))
	sub.resize(256, 256, Image.INTERPOLATE_BILINEAR)
	var W := 256
	var H := 256

	# Tile MULUS dengan cermin 2x2 (flip X/Y): tepi atas-bawah & kiri-kanan pasti nyambung sempurna,
	# tanpa bayangan dobel/garis nat tumpang tindih. Resolusi jadi 512 px; UV diperkecil setengah agar ukuran batu tetap.
	if seamless:
		sub.convert(Image.FORMAT_RGB8)
		var fx: Image = sub.duplicate()
		fx.flip_x()
		var fy: Image = sub.duplicate()
		fy.flip_y()
		var fxy: Image = fx.duplicate()
		fxy.flip_y()
		var big := Image.create(512, 512, false, Image.FORMAT_RGB8)
		var full := Rect2i(0, 0, 256, 256)
		big.blit_rect(sub, full, Vector2i(0, 0))
		big.blit_rect(fx, full, Vector2i(256, 0))
		big.blit_rect(fy, full, Vector2i(0, 256))
		big.blit_rect(fxy, full, Vector2i(256, 256))
		sub = big
		W = 512
		H = 512

	# Hitung height (luminance) + albedo + roughness + AO per piksel
	var hgt := PackedFloat32Array()
	hgt.resize(W * H)
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(W * H * 3)
	var rgh_bytes := PackedByteArray()
	rgh_bytes.resize(W * H * 3)
	var ao_bytes := PackedByteArray()
	ao_bytes.resize(W * H * 3)

	var h_min := 1.0
	var h_max := 0.0
	for y in H:
		for x in W:
			var c: Color = sub.get_pixel(x, y)
			var lum: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			hgt[y * W + x] = lum
			h_min = minf(h_min, lum)
			h_max = maxf(h_max, lum)
			var idx: int = (y * W + x) * 3
			alb_bytes[idx] = int(clampf(c.r * tint.r, 0.0, 1.0) * 255.0)
			alb_bytes[idx + 1] = int(clampf(c.g * tint.g, 0.0, 1.0) * 255.0)
			alb_bytes[idx + 2] = int(clampf(c.b * tint.b, 0.0, 1.0) * 255.0)

	var h_span: float = maxf(h_max - h_min, 0.05)
	for i in W * H:
		var hn: float = clampf((hgt[i] - h_min) / h_span, 0.0, 1.0)
		hgt[i] = hn
		# Area gelap/celah = lebih kasar (rough_hi) & AO lebih gelap
		var rv: int = int(clampf(lerpf(rough_hi, rough_lo, hn), 0.0, 1.0) * 255.0)
		var av: int = int(clampf(lerpf(0.35, 1.0, smoothstep(0.0, 0.55, hn)), 0.0, 1.0) * 255.0)
		var idx: int = i * 3
		rgh_bytes[idx] = rv
		rgh_bytes[idx + 1] = rv
		rgh_bytes[idx + 2] = rv
		ao_bytes[idx] = av
		ao_bytes[idx + 1] = av
		ao_bytes[idx + 2] = av

	# Normal map (Sobel seamless, konvensi OpenGL/Godot Y+)
	var nrm_bytes := PackedByteArray()
	nrm_bytes.resize(W * H * 3)
	for y in H:
		var ym: int = ((y - 1 + H) % H) * W
		var yp: int = ((y + 1) % H) * W
		var yc: int = y * W
		for x in W:
			var xm: int = (x - 1 + W) % W
			var xp: int = (x + 1) % W
			var dx: float = (hgt[yc + xp] - hgt[yc + xm]) * 0.5 * nrm_str
			var dy: float = (hgt[yp + x] - hgt[ym + x]) * 0.5 * nrm_str
			var inv: float = 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			var idx: int = (yc + x) * 3
			nrm_bytes[idx] = int(clampf((-dx * inv) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			nrm_bytes[idx + 1] = int(clampf((dy * inv) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			nrm_bytes[idx + 2] = int(clampf(inv * 0.5 + 0.5, 0.0, 1.0) * 255.0)

	var img_alb := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, alb_bytes)
	img_alb.generate_mipmaps(false)
	var img_rgh := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, rgh_bytes)
	img_rgh.generate_mipmaps(false)
	var img_ao := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, ao_bytes)
	img_ao.generate_mipmaps(false)
	var img_nrm := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, nrm_bytes)
	img_nrm.generate_mipmaps(true)

	var base := PREFIX + kind
	var t_alb: Texture2D = _save_tex(img_alb, base + "_albedo")
	var t_rgh: Texture2D = _save_tex(img_rgh, base + "_roughness")
	var t_ao: Texture2D = _save_tex(img_ao, base + "_ao")
	var t_nrm: Texture2D = _save_tex(img_nrm, base + "_normal")

	var m := StandardMaterial3D.new()
	m.resource_name = base
	m.albedo_texture = t_alb
	m.roughness = 1.0
	m.roughness_texture = t_rgh
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.metallic = met_val
	m.metallic_specular = 0.55 if met_val > 0.3 else 0.35
	m.normal_enabled = true
	m.normal_texture = t_nrm
	m.normal_scale = 1.0
	m.ao_enabled = true
	m.ao_light_affect = 0.45
	m.ao_texture = t_ao
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if em_energy > 0.0:
		m.emission_enabled = true
		m.emission = em_col
		m.emission_texture = t_alb
		m.emission_energy_multiplier = em_energy
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var eff_uv: float = uv_sc * (0.5 if seamless else 1.0)
	m.uv1_scale = Vector3(eff_uv, eff_uv, eff_uv)

	var path := MAT_DIR + PREFIX + "mat_" + kind + ".tres"
	var err := ResourceSaver.save(m, path)
	if err != OK:
		push_error("Gagal menyimpan material %s (error %d)" % [path, err])
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D


func _build_lantern_glass_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = PREFIX + "lantern_glass"
	m.albedo_color = Color(1.0, 0.80, 0.38)
	m.roughness = 0.25
	m.metallic = 0.0
	m.emission_enabled = true
	m.emission = Color(1.0, 0.65, 0.20)
	m.emission_energy_multiplier = 2.4
	var path := MAT_DIR + PREFIX + "mat_lantern_glass.tres"
	ResourceSaver.save(m, path)
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D


func _to_image(bytes: PackedByteArray, is_normal: bool) -> Image:
	var img := Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps(is_normal)
	return img


func _save_tex(img: Image, tname: String) -> Texture2D:
	if SAVE_PNG:
		img.save_png(ProjectSettings.globalize_path(TEX_DIR + tname + ".png"))
	var tex := ImageTexture.create_from_image(img)
	var path := TEX_DIR + tname + ".res"
	var err := ResourceSaver.save(tex, path)
	if err != OK:
		push_error("Gagal menyimpan tekstur %s (error %d)" % [path, err])
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Texture2D


# ============================================================
#  NOISE SEAMLESS (dibaca sebagai byte 0..255)
# ============================================================
func _noise_bytes(seed_v: int, freq: float, octaves: int) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_v
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	var img: Image = n.get_seamless_image(TEX_SIZE, TEX_SIZE, false, false, 0.2)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


func _put_rgb(buf: PackedByteArray, idx: int, r: float, g: float, b: float) -> void:
	buf[idx * 3] = int(clampf(r, 0.0, 1.0) * 255.0)
	buf[idx * 3 + 1] = int(clampf(g, 0.0, 1.0) * 255.0)
	buf[idx * 3 + 2] = int(clampf(b, 0.0, 1.0) * 255.0)


# ============================================================
#  GENERATOR: KAYU BALOK UTUH / TIMBER (Gambar 1)
#  Serat kayu painterly kontinu TANPA garis potongan papan / sambungan bata.
# ============================================================
func _gen_timber(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p["seed"])
	var rings: float = float(p["rings"])
	var wear: float = float(p["wear"])
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])
	var dark: Color = p["dark"]
	var light: Color = p["light"]

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.007, 3)   # gelombang serat besar
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.024, 3)   # serat kayu halus
	var nc: PackedByteArray = _noise_bytes(int(p["seed"]) + 3, 0.010, 4)   # variasi warna & lapuk

	# Mata kayu lembut (kx, ky, rx, ry)
	var knots: Array = []
	for k in int(p["knots"]):
		var ry: float = rng.randf_range(12.0, 22.0)
		knots.append(Vector4(rng.randf() * float(S), rng.randf() * float(S), ry * 3.0, ry))

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	for y in S:
		var yn: float = float(y) / float(S)
		var row_a: int = y * S
		var row_b: int = ((y * 12) % S) * S
		var act: Array = []
		for k in knots:
			var kv: Vector4 = k
			var ddy: float = absf(float(y) - kv.y)
			ddy = minf(ddy, float(S) - ddy)
			if ddy < kv.w * 1.8:
				act.append(kv)
		for x in S:
			var idx: int = row_a + x
			var a: float = float(na[idx]) / 255.0
			var b: float = float(nb[row_b + x]) / 255.0
			var c: float = float(nc[idx]) / 255.0

			var kd: float = 0.0
			for k in act:
				var kv: Vector4 = k
				var ddx: float = absf(float(x) - kv.x)
				ddx = minf(ddx, float(S) - ddx)
				var ddy: float = absf(float(y) - kv.y)
				ddy = minf(ddy, float(S) - ddy)
				var q: float = sqrt((ddx * ddx) / (kv.z * kv.z) + (ddy * ddy) / (kv.w * kv.w))
				if q < 1.8:
					kd = maxf(kd, 1.0 - q / 1.8)

			# Serat kayu alami bergaya sapuan kuas (halus, kontinu, tanpa alur potong)
			var rr: float = 0.5 + 0.5 * sin(TAU * (yn * rings + a * 1.8 + kd * 2.2))
			rr = rr * rr
			var t: float = clampf(0.48 + (rr - 0.5) * 0.40 + (b - 0.5) * 0.42 + (c - 0.5) * 0.30 - kd * 0.32, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)

			# Sedikit efek lapuk hangat
			var wv: float = smoothstep(0.55, 0.78, c) * wear
			col = col.lerp(Color(0.46, 0.40, 0.34), wv * 0.30)

			_put_rgb(alb, idx, col.r, col.g, col.b)
			hgt[idx] = 0.5 + (b - 0.5) * 0.24 + (rr - 0.5) * 0.14 - kd * 0.16
			var r: float = clampf(rough_base + (a - 0.5) * rough_var + wv * 0.10 - kd * 0.04, 0.35, 1.0)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  GENERATOR: PAPAN KAYU (structure & furniture)
#  Serat memanjang searah U. Tiap papan: warna, geseran serat,
#  dan titik sambungan sendiri -> rapi tapi tidak monoton.
# ============================================================
func _gen_planks(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p["seed"])
	var np: int = int(p["planks"])
	var ph: float = float(S) / float(np)
	var rings: float = float(p["rings"])
	var groove_w: float = float(p["groove"])
	var wear: float = float(p["wear"])
	var tone_var: float = float(p["tone_var"])
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])
	var dark: Color = p["dark"]
	var light: Color = p["light"]

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.006, 3)   # lengkung cincin
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.020, 2)   # serat halus
	var nc: PackedByteArray = _noise_bytes(int(p["seed"]) + 3, 0.010, 4)   # bercak lapuk

	var tone := PackedFloat32Array()
	var phs := PackedFloat32Array()
	var shf := PackedInt32Array()
	var jnt := PackedInt32Array()
	for i in np:
		shf.append(rng.randi() % S)
		jnt.append(rng.randi() % S)
		for sgm in 2:
			tone.append(rng.randf())
			phs.append(rng.randf())

	# Mata kayu (kx, ky, radius_x, radius_y)
	var knots: Array = []
	for k in int(p["knots"]):
		var kp: int = rng.randi() % np
		var ry: float = ph * rng.randf_range(0.18, 0.30)
		knots.append(Vector4(rng.randf() * float(S), (float(kp) + rng.randf_range(0.4, 0.6)) * ph, ry * 2.4, ry))

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	var half: int = S / 2
	for y in S:
		var pi: int = mini(int(float(y) / ph), np - 1)
		var yin: float = float(y) - float(pi) * ph
		var ypl: float = yin / ph
		var de: float = minf(yin, ph - 1.0 - yin)
		var sh: int = shf[pi]
		var jx: int = jnt[pi]
		var jx2: int = (jx + half) % S
		var row_a: int = ((y + pi * 97) % S) * S
		var row_b: int = ((y * 20 + pi * 131) % S) * S
		var row_c: int = y * S

		# mata kayu yang menyentuh baris ini saja
		var act: Array = []
		for k in knots:
			var kv: Vector4 = k
			var ddy: float = absf(float(y) - kv.y)
			ddy = minf(ddy, float(S) - ddy)
			if ddy < kv.w * 1.7:
				act.append(kv)

		for x in S:
			var xs: int = (x + sh) % S
			var idx: int = y * S + x
			var a: float = float(na[row_a + xs]) / 255.0
			var b: float = float(nb[row_b + xs]) / 255.0
			var c: float = float(nc[row_c + x]) / 255.0

			# segmen papan (dua potongan 2 m per papan)
			var rel: int = (xs - jx + S) % S
			var si: int = pi * 2 + (0 if rel < half else 1)

			# jarak ke sambungan ujung
			var d1: float = absf(float(xs - jx))
			d1 = minf(d1, float(S) - d1)
			var d2: float = absf(float(xs - jx2))
			d2 = minf(d2, float(S) - d2)
			var dj: float = minf(d1, d2)

			# mata kayu
			var kd: float = 0.0
			for k in act:
				var kv: Vector4 = k
				var ddx: float = absf(float(x) - kv.x)
				ddx = minf(ddx, float(S) - ddx)
				var ddy: float = absf(float(y) - kv.y)
				ddy = minf(ddy, float(S) - ddy)
				var q: float = sqrt((ddx * ddx) / (kv.z * kv.z) + (ddy * ddy) / (kv.w * kv.w))
				if q < 1.7:
					kd = maxf(kd, 1.0 - q / 1.7)

			# cincin tahun (garis melengkung searah serat)
			var rr: float = 0.5 + 0.5 * sin(TAU * (ypl * rings + a * 2.2 + kd * 3.0 + phs[si]))
			rr = rr * rr

			var grain: float = rr * 0.45 + (b - 0.5) * 0.55 + (a - 0.5) * 0.35
			var t: float = clampf(0.5 + grain + (tone[si] - 0.5) * tone_var - kd * 0.35, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)

			# lapuk: bercak keabu-abuan
			var wv: float = smoothstep(0.50, 0.72, c) * wear
			col = col.lerp(Color(0.50, 0.44, 0.38), wv * 0.40)

			# alur antar papan & sambungan ujung
			var gh: float = 1.0 - smoothstep(0.0, groove_w, de)
			var gj: float = 1.0 - smoothstep(0.0, groove_w * 0.8, dj)
			var g: float = maxf(gh, gj)
			var shade: float = 1.0 - 0.6 * g

			_put_rgb(alb, idx, col.r * shade, col.g * shade, col.b * shade)

			var bev: float = minf(smoothstep(0.0, 3.0, de), smoothstep(0.0, 2.5, dj))
			hgt[idx] = bev * 0.6 + (b - 0.5) * 0.12 + rr * 0.08 - kd * 0.15

			var r: float = rough_base + (a - 0.5) * rough_var + g * 0.15 + wv * 0.12 - kd * 0.05
			r = clampf(r, 0.25, 1.0)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  GENERATOR: SIRAP KAYU (roof)
#  Baris sirap bergeser setengah lebar, tiap sirap punya warna
#  dan panjang ujung bawah sendiri. Serat searah kemiringan (V).
# ============================================================
func _gen_shingles(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p["seed"])
	var R: int = int(p["rows"])
	var C: int = int(p["cols"])
	var rh: float = float(S) / float(R)
	var cw: float = float(S) / float(C)
	var tone_var: float = float(p["tone_var"])
	var wear: float = float(p["wear"])
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])
	var dark: Color = p["dark"]
	var light: Color = p["light"]
	var weathered: Color = p.get("weathered", Color(0.42, 0.36, 0.30))

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.012, 3)
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.020, 2)
	var nc: PackedByteArray = _noise_bytes(int(p["seed"]) + 3, 0.010, 4)

	var offs := PackedInt32Array()
	for ri in R:
		var o: float = float(ri % 2) * cw * 0.5 + rng.randf() * cw * 0.3
		offs.append(int(o))
	var tone := PackedFloat32Array()
	var jag := PackedFloat32Array()
	for i in R * C:
		tone.append(rng.randf())
		jag.append(rng.randf() * 4.0)

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	for y in S:
		var ri: int = mini(int(float(y) / rh), R - 1)
		var yin: float = float(y) - float(ri) * rh
		var off: int = offs[ri]
		for x in S:
			var xs: int = (x + off) % S
			var ci: int = mini(int(float(xs) / cw), C - 1)
			var xin: float = float(xs) - float(ci) * cw
			var si: int = ri * C + ci
			var idx: int = y * S + x

			var a: float = float(na[y * S + x]) / 255.0
			var b: float = float(nb[((y + si * 61) % S) * S + ((xs * 20 + si * 53) % S)]) / 255.0
			var c: float = float(nc[y * S + x]) / 255.0

			var gap_v: float = minf(xin, cw - 1.0 - xin)
			var gap_h: float = (rh - 1.0 - yin) - jag[si]

			var t: float = clampf(0.5 + (b - 0.5) * 0.9 + (tone[si] - 0.5) * tone_var + (a - 0.5) * 0.3, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)
			if tone[si] > 0.88:
				col = col.lerp(weathered, 0.55)
			var wv: float = smoothstep(0.50, 0.72, c) * wear
			col = col.lerp(weathered, wv * 0.35)

			# bayangan: ujung bawah sirap & bagian atas yang tertutup baris di atasnya
			var gv: float = 1.0 - smoothstep(0.0, 1.8, gap_v)
			var gh: float = 1.0 - smoothstep(0.0, 3.0, gap_h)
			var top_shade: float = 1.0 - smoothstep(0.0, 6.0, yin)
			var shade: float = (1.0 - 0.6 * maxf(gv, gh)) * (1.0 - 0.25 * top_shade)

			_put_rgb(alb, idx, col.r * shade, col.g * shade, col.b * shade)

			var bev: float = minf(smoothstep(0.0, 2.5, gap_v), smoothstep(-1.0, 3.0, gap_h))
			hgt[idx] = bev * 0.6 + (b - 0.5) * 0.10 + sin(PI * yin / rh) * 0.12

			var r: float = rough_base + (a - 0.5) * rough_var + maxf(gv, gh) * 0.10 + wv * 0.08
			r = clampf(r, 0.3, 1.0)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  GENERATOR: BATU DINDING / CEROBONG (Gambar 1 - warm stone grey)
#  Blok batu selang-seling lebar acak, tepian aus, celah nat gelap (AO kuat).
# ============================================================
func _gen_stone(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p["seed"])
	var R: int = int(p["rows"])
	var rh: float = float(S) / float(R)
	var dark: Color = p["dark"]
	var light: Color = p["light"]
	var grout: Color = p["grout"]
	var moss: Color = p["moss"]
	var tone_var: float = float(p["tone_var"])
	var wear: float = float(p["wear"])
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.014, 3)   # tekstur batu kasar
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.045, 3)   # pori & butiran
	var nc: PackedByteArray = _noise_bytes(int(p["seed"]) + 3, 0.008, 4)   # bercak lapuk/lumut

	# Tiap baris punya susunan batas blok sendiri (4..6 blok per baris)
	var row_cuts: Array = []
	var row_tones: Array = []
	var row_hgts: Array = []
	for ri in R:
		var nblk: int = rng.randi_range(4, 6)
		var cuts: Array = [0.0]
		var tones: Array = []
		var hgts: Array = []
		var off: float = float(ri % 2) * (float(S) / float(nblk)) * 0.5
		for bi in nblk:
			var frac: float = (float(bi + 1) + rng.randf_range(-0.18, 0.18)) / float(nblk)
			if bi < nblk - 1:
				cuts.append(clampf(frac * float(S), cuts[bi] + 28.0, float(S) - 28.0))
			tones.append(rng.randf())
			hgts.append(rng.randf_range(0.82, 1.0))
		cuts.append(float(S))
		row_cuts.append([int(off), cuts])
		row_tones.append(tones)
		row_hgts.append(hgts)

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	for y in S:
		for x in S:
			var idx: int = y * S + x
			var a: float = float(na[idx]) / 255.0
			var b: float = float(nb[idx]) / 255.0
			var c: float = float(nc[idx]) / 255.0

			# Sedikit goyangkan koordinat tepi agar batu terasa buatan tangan / aus
			var jy: float = fposmod(float(y) + (a - 0.5) * 4.5, float(S))
			var ri: int = mini(int(jy / rh), R - 1)
			var yin: float = jy - float(ri) * rh

			var rc: Array = row_cuts[ri]
			var off: int = int(rc[0])
			var cuts: Array = rc[1]
			var jx: float = fposmod(float(x + off) + (a - 0.5) * 4.5, float(S))

			var bi: int = 0
			while bi + 1 < cuts.size() - 1 and jx >= float(cuts[bi + 1]):
				bi += 1
			var x0: float = float(cuts[bi])
			var x1: float = float(cuts[bi + 1])

			var dx_e: float = minf(jx - x0, x1 - jx)
			var dy_e: float = minf(yin, rh - yin)
			var edge_d: float = minf(dx_e, dy_e)

			# Celah nat gelap + bevel tepi batu membulat
			var is_stone: float = smoothstep(2.0, 4.8, edge_d)
			var bevel: float = smoothstep(2.0, 9.5, edge_d)

			var btone: float = float(row_tones[ri][bi])
			var bhgt: float = float(row_hgts[ri][bi])
			var t: float = clampf(0.5 + (btone - 0.5) * tone_var + (a - 0.5) * 0.42 + (b - 0.5) * 0.22, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)

			# Bercak hangat tanah & sedikit lumut samar
			var wv: float = smoothstep(0.54, 0.78, c) * wear
			col = col.lerp(moss, wv * 0.32)

			# AO di sekitar nat batu + warna nat gelap
			var ao: float = lerpf(0.68, 1.0, bevel)
			var fin: Color = grout.lerp(col * ao, is_stone)
			_put_rgb(alb, idx, fin.r, fin.g, fin.b)

			hgt[idx] = is_stone * (bevel * 0.72 * bhgt + (a - 0.5) * 0.16 + (b - 0.5) * 0.08)

			var r: float = lerpf(0.98, rough_base + (a - 0.5) * rough_var + (b - 0.5) * 0.05 + wv * 0.06, is_stone)
			r = clampf(r, 0.55, 1.0)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  GENERATOR: BATUAN UTUH (fireplace & badan cerobong tanpa garis bata)
# ============================================================
func _gen_stone_solid(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var dark: Color = p["dark"]
	var light: Color = p["light"]
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])
	var wear: float = float(p["wear"])

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.012, 4)   # tekstur batu besar
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.048, 3)   # pori & butiran halus
	var nc: PackedByteArray = _noise_bytes(int(p["seed"]) + 3, 0.008, 3)   # bercak lapuk hangat

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	for y in S:
		for x in S:
			var idx: int = y * S + x
			var a: float = float(na[idx]) / 255.0
			var b: float = float(nb[idx]) / 255.0
			var c: float = float(nc[idx]) / 255.0
			var t: float = clampf(0.50 + (a - 0.5) * 0.58 + (b - 0.5) * 0.26, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)
			var wv: float = smoothstep(0.55, 0.80, c) * wear
			col = col.lerp(Color(0.32, 0.29, 0.25), wv * 0.35)
			_put_rgb(alb, idx, col.r, col.g, col.b)
			hgt[idx] = 0.5 + (a - 0.5) * 0.35 + (b - 0.5) * 0.16
			var r: float = clampf(rough_base + (a - 0.5) * rough_var + wv * 0.05, 0.72, 1.0)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  GENERATOR: PLESTER DINDING LANTAI 2 (Gambar 1 - putih-krem hangat polos)
# ============================================================
func _gen_plaster(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var dark: Color = p["dark"]
	var light: Color = p["light"]
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.010, 3)   # variasi sapuan plester lebar
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.055, 3)   # butiran halus kapur

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	for y in S:
		for x in S:
			var idx: int = y * S + x
			var a: float = float(na[idx]) / 255.0
			var b: float = float(nb[idx]) / 255.0
			var t: float = clampf(0.55 + (a - 0.5) * 0.65 + (b - 0.5) * 0.25, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)
			_put_rgb(alb, idx, col.r, col.g, col.b)
			hgt[idx] = 0.5 + (a - 0.5) * 0.30 + (b - 0.5) * 0.14
			var r: float = clampf(rough_base + (a - 0.5) * rough_var, 0.75, 1.0)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  GENERATOR: BESI / BAJA TEMPA (Gambar 2 - armor brushed steel)
#  Abu baja netral-sejuk, sapuan kuas, goresan halus, noda kusam samar.
# ============================================================
func _gen_metal(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p["seed"])
	var dark: Color = p["dark"]
	var light: Color = p["light"]
	var patina: Color = p["patina"]
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])
	var wear: float = float(p["wear"])

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.012, 4)   # lekuk tempaan halus
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.030, 3)   # sapuan kuas / brushed
	var nc: PackedByteArray = _noise_bytes(int(p["seed"]) + 3, 0.009, 4)   # bercak kusam / patina

	# Peta goresan halus (tile seamless)
	var scr := PackedFloat32Array()
	scr.resize(S * S)
	for k in int(p["scratches"]):
		var sx: float = rng.randf() * float(S)
		var sy: float = rng.randf() * float(S)
		var ang: float = rng.randf() * TAU
		var slen: float = rng.randf_range(14.0, 58.0)
		var depth: float = rng.randf_range(0.35, 1.0)
		var steps: int = int(slen)
		var dx: float = cos(ang)
		var dy: float = sin(ang)
		for st_i in steps:
			var px: int = posmod(int(sx + dx * float(st_i)), S)
			var py: int = posmod(int(sy + dy * float(st_i)), S)
			var fade: float = sin(PI * float(st_i) / float(maxi(steps, 1)))
			var idx_s: int = py * S + px
			scr[idx_s] = maxf(scr[idx_s], depth * fade)

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	for y in S:
		var row_b: int = ((y * 6) % S) * S
		for x in S:
			var idx: int = y * S + x
			var a: float = float(na[idx]) / 255.0
			var b: float = float(nb[row_b + x]) / 255.0
			var c: float = float(nc[idx]) / 255.0
			var sc: float = scr[idx]

			var t: float = clampf(0.52 + (a - 0.5) * 0.55 + (b - 0.5) * 0.28 + sc * 0.22, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)

			# Noda kusam / karat tipis samar
			var wv: float = smoothstep(0.55, 0.80, c) * wear
			col = col.lerp(patina, wv * 0.48)

			_put_rgb(alb, idx, col.r, col.g, col.b)

			hgt[idx] = 0.5 + (a - 0.5) * 0.25 + (b - 0.5) * 0.08 - sc * 0.22

			var r: float = rough_base + (0.5 - a) * rough_var + wv * 0.24 - sc * 0.08
			r = clampf(r, 0.22, 0.72)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  NORMAL MAP dari height map (tile mulus, format OpenGL / Y+ = Godot)
# ============================================================
func _normal_from_height(h: PackedFloat32Array, strength: float) -> PackedByteArray:
	var S: int = TEX_SIZE
	var out := PackedByteArray()
	out.resize(S * S * 3)
	for y in S:
		var ym: int = ((y - 1 + S) % S) * S
		var yp: int = ((y + 1) % S) * S
		var yc: int = y * S
		for x in S:
			var xm: int = (x - 1 + S) % S
			var xp: int = (x + 1) % S
			var dx: float = (h[yc + xp] - h[yc + xm]) * 0.5 * strength
			var dy: float = (h[yp + x] - h[ym + x]) * 0.5 * strength
			var inv: float = 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			var idx: int = yc + x
			out[idx * 3] = int(clampf((-dx * inv) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			out[idx * 3 + 1] = int(clampf((dy * inv) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			out[idx * 3 + 2] = int(clampf(inv * 0.5 + 0.5, 0.0, 1.0) * 255.0)
	return out


func _transpose_bytes(src: PackedByteArray, ch: int) -> PackedByteArray:
	var S: int = TEX_SIZE
	var dst := PackedByteArray()
	dst.resize(src.size())
	for y in S:
		for x in S:
			var si: int = (y * S + x) * ch
			var di: int = (x * S + y) * ch
			for c in ch:
				dst[di + c] = src[si + c]
	return dst


func _transpose_floats(src: PackedFloat32Array) -> PackedFloat32Array:
	var S: int = TEX_SIZE
	var dst := PackedFloat32Array()
	dst.resize(src.size())
	for y in S:
		for x in S:
			dst[x * S + y] = src[y * S + x]
	return dst


# ============================================================
#  TANGENT (normal map butuh tangent; SurfaceTool di builder mesh belum membuatnya)
# ============================================================
func _ensure_tangents(path: String) -> void:
	var mesh := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		push_error("Mesh tidak ditemukan / kosong: " + path)
		return
	var need := false
	for si in mesh.get_surface_count():
		var arr: Array = mesh.surface_get_arrays(si)
		var tg = arr[Mesh.ARRAY_TANGENT]
		if not (tg is PackedFloat32Array and (tg as PackedFloat32Array).size() > 0):
			need = true
			break
	if not need:
		return
	var nm := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var sname: String = mesh.surface_get_name(si)
		var st := SurfaceTool.new()
		st.create_from(mesh, si)
		st.generate_tangents()
		var tmp: ArrayMesh = st.commit()
		nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp.surface_get_arrays(0))
		nm.surface_set_name(si, sname)
	var err := ResourceSaver.save(nm, path)
	if err != OK:
		push_error("Gagal menyimpan tangent %s (error %d)" % [path, err])
	else:
		print("Tangent dibuat (%d surface): %s" % [nm.get_surface_count(), path])


# ============================================================
#  SCENE: pasang material + lampu
# ============================================================
func _apply_to_scene(mats: Dictionary) -> void:
	var ps := ResourceLoader.load(SCENE_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if ps == null:
		push_error("Scene tidak ditemukan: " + SCENE_PATH + " (jalankan build_guild.gd dulu)")
		return
	scene_root = ps.instantiate()

	var map := {
		"GuildStructure": "structure",
		"GuildRoof": "roof",
		"GuildFurniture": "furniture",
		"GuildProps": "furniture",
		"GuildExterior": "stone",
		"GuildInterior1": "stone",
		"GuildInterior2_Wood": "plank",
		"GuildInterior2_Metal": "metal",
		"GuildInterior2_Cloth": "cloth",
		"GuildInterior2_Paper": "paper",
	}
	for nm in map.keys():
		var mi := scene_root.get_node_or_null(NodePath(String(nm))) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var scount: int = mi.mesh.get_surface_count()
		for si in scount:
			var sname: String = mi.mesh.surface_get_name(si)
			var key: String = sname if mats.has(sname) else String(map[nm])
			mi.set_surface_override_material(si, mats[key])

	# Pasang material ke MultiMeshInstance3D lentera (guild_lantern.res)
	var lant_path := MESH_DIR + PREFIX + "lantern.res"
	var lmesh := ResourceLoader.load(lant_path, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh
	if lmesh != null:
		for si in lmesh.get_surface_count():
			var sname: String = lmesh.surface_get_name(si)
			if mats.has(sname):
				lmesh.surface_set_material(si, mats[sname])
		ResourceSaver.save(lmesh, lant_path)
		var mmi := scene_root.get_node_or_null("GuildLanterns") as MultiMeshInstance3D
		if mmi and mmi.multimesh:
			mmi.multimesh.mesh = ResourceLoader.load(lant_path, "", ResourceLoader.CACHE_MODE_REPLACE)

	var old := scene_root.get_node_or_null("GuildLights")
	if old:
		scene_root.remove_child(old)
		old.free()

	if ADD_LIGHTS:
		_build_lights()

	var out := PackedScene.new()
	var perr := out.pack(scene_root)
	if perr == OK:
		var err := ResourceSaver.save(out, SCENE_PATH)
		if err != OK:
			push_error("Gagal menyimpan scene (error %d)" % err)
	else:
		push_error("Gagal pack scene (error %d)" % perr)
	scene_root.free()


# ============================================================
#  LAMPU
# ============================================================
func _prepare_flicker() -> void:
	flicker_script = null
	if not FLICKER:
		return
	if not FileAccess.file_exists(FLICKER_PATH):
		var f := FileAccess.open(FLICKER_PATH, FileAccess.WRITE)
		if f:
			f.store_string(
"""extends OmniLight3D
## Kedip api halus. Atur amount (0..0.4) dan speed di Inspector.
@export var amount: float = 0.12
@export var speed: float = 6.0
var _base: float = 1.0
var _t: float = 0.0

func _ready() -> void:
	_base = light_energy
	_t = randf() * 100.0

func _process(delta: float) -> void:
	_t += delta * speed
	light_energy = _base * (1.0 + amount * (sin(_t) * 0.6 + sin(_t * 2.7 + 1.3) * 0.4))
""")
			f.close()
	flicker_script = ResourceLoader.load(FLICKER_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Script
	if flicker_script == null:
		push_warning("Skrip kedip gagal dimuat; lampu dibuat tanpa kedip.")


func _build_lights() -> void:
	_prepare_flicker()

	flame_mesh = SphereMesh.new()
	flame_mesh.radius = 0.04
	flame_mesh.height = 0.10
	flame_mesh.radial_segments = 8
	flame_mesh.rings = 4

	flame_mat = StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.82, 0.48)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.62, 0.22)
	flame_mat.emission_energy_multiplier = 3.0

	var lights := Node3D.new()
	lights.name = "GuildLights"
	scene_root.add_child(lights)
	lights.owner = scene_root

	# --- Lentera ---
	var lant := Node3D.new()
	lant.name = "Lanterns"
	lights.add_child(lant)
	lant.owner = scene_root

	var i := 0
	for entry in _lantern_list():
		var pos: Vector3 = entry[0]
		var rot: float = float(entry[1])
		var wp: Vector3 = pos + Basis(Vector3.UP, deg_to_rad(rot)) * LANTERN_FLAME
		_add_omni(lant, "Lantern_%02d" % i, wp, LANTERN_COLOR, LANTERN_ENERGY, LANTERN_RANGE, LANTERN_SHADOWS)
		i += 1

	# --- Chandelier 2 tingkat ---
	var ch := Node3D.new()
	ch.name = "Chandelier"
	ch.position = CHANDELIER_POS
	lights.add_child(ch)
	ch.owner = scene_root

	_add_omni(ch, "ChandelierUpper", Vector3(0.0, 0.45, 0.0), Color(1.0, 0.74, 0.42), CHANDELIER_ENERGY, CHANDELIER_RANGE, CHANDELIER_SHADOWS)
	_add_omni(ch, "ChandelierLower", Vector3(0.0, -0.35, 0.0), Color(1.0, 0.70, 0.38), CHANDELIER_ENERGY * 0.5, CHANDELIER_RANGE * 0.6, false)

	# --- Efek bakar 2 fireplace (bara + api partikel ringan + lampu kedip) & asap cerobong ---
	_build_fireplaces(lights)


func _build_fireplaces(lights: Node3D) -> void:
	var fps := Node3D.new()
	fps.name = "Fireplaces"
	lights.add_child(fps)
	fps.owner = scene_root

	# Tekstur radial lembut untuk partikel api & asap (ringan 64x64)
	var glow_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx: float = (float(x) - 31.5) / 31.5
			var dy: float = (float(y) - 31.5) / 31.5
			var d: float = clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			var a: float = d * d
			glow_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	var glow_tex := ImageTexture.create_from_image(glow_img)

	# Material bara menyala di bawah gelondongan kayu
	var ember_mat := StandardMaterial3D.new()
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.albedo_color = Color(1.0, 0.34, 0.06)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.28, 0.04)
	ember_mat.emission_energy_multiplier = 2.6
	var ember_mesh := BoxMesh.new()
	ember_mesh.size = Vector3(0.32, 0.04, 0.52)

	# Material partikel api (additive billboard)
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fire_mat.vertex_color_use_as_albedo = true
	fire_mat.albedo_texture = glow_tex
	var fire_quad := QuadMesh.new()
	fire_quad.size = Vector2(0.34, 0.42)
	fire_quad.material = fire_mat

	var fire_grad := Gradient.new()
	fire_grad.colors = PackedColorArray([
		Color(1.0, 0.92, 0.45, 0.0),
		Color(1.0, 0.72, 0.18, 0.95),
		Color(0.95, 0.28, 0.04, 0.75),
		Color(0.45, 0.06, 0.01, 0.0),
	])
	fire_grad.offsets = PackedFloat32Array([0.0, 0.15, 0.65, 1.0])
	var fire_ramp := GradientTexture1D.new()
	fire_ramp.gradient = fire_grad

	var fire_proc := ParticleProcessMaterial.new()
	fire_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	fire_proc.emission_box_extents = Vector3(0.14, 0.05, 0.24)
	fire_proc.direction = Vector3(0.0, 1.0, 0.0)
	fire_proc.spread = 14.0
	fire_proc.gravity = Vector3(0.0, 0.25, 0.0)
	fire_proc.initial_velocity_min = 0.35
	fire_proc.initial_velocity_max = 0.65
	fire_proc.scale_min = 0.65
	fire_proc.scale_max = 1.15
	fire_proc.color_ramp = fire_ramp

	# 2 fireplace: lantai 1 (kanan) & lantai 2 (kiri)
	var fp_list: Array = [
		["Fireplace1", Vector3(9.38, 0.44, -4.5)],
		["Fireplace2", Vector3(-9.38, 4.84, -4.5)],
	]
	for entry in fp_list:
		var fp_node := Node3D.new()
		fp_node.name = String(entry[0])
		fp_node.position = entry[1]
		fps.add_child(fp_node)
		fp_node.owner = scene_root

		var emb := MeshInstance3D.new()
		emb.name = "Embers"
		emb.mesh = ember_mesh
		emb.material_override = ember_mat
		emb.position = Vector3(0.0, 0.03, 0.0)
		emb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fp_node.add_child(emb)
		emb.owner = scene_root

		var gp := GPUParticles3D.new()
		gp.name = "FireParticles"
		gp.position = Vector3(0.0, 0.16, 0.0)
		gp.amount = 22
		gp.lifetime = 0.85
		gp.preprocess = 1.0
		gp.process_material = fire_proc
		gp.draw_pass_1 = fire_quad
		gp.visibility_range_end = 28.0
		gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fp_node.add_child(gp)
		gp.owner = scene_root

		_add_omni(fp_node, "FireLight", Vector3(0.0, 0.42, 0.0), Color(1.0, 0.54, 0.18), 2.0, 7.5, false)

	# Asap tipis keluar dari kedua cerobong atap (seperti Gambar 1)
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.albedo_texture = glow_tex
	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(1.1, 1.1)
	smoke_quad.material = smoke_mat

	var smoke_grad := Gradient.new()
	smoke_grad.colors = PackedColorArray([
		Color(0.85, 0.85, 0.86, 0.0),
		Color(0.82, 0.82, 0.84, 0.28),
		Color(0.88, 0.88, 0.90, 0.0),
	])
	smoke_grad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	var smoke_ramp := GradientTexture1D.new()
	smoke_ramp.gradient = smoke_grad

	var smoke_proc := ParticleProcessMaterial.new()
	smoke_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	smoke_proc.emission_box_extents = Vector3(0.18, 0.05, 0.25)
	smoke_proc.direction = Vector3(0.15, 1.0, 0.05)
	smoke_proc.spread = 16.0
	smoke_proc.gravity = Vector3(0.08, 0.12, 0.0)
	smoke_proc.initial_velocity_min = 0.6
	smoke_proc.initial_velocity_max = 1.0
	smoke_proc.scale_min = 0.7
	smoke_proc.scale_max = 1.8
	smoke_proc.color_ramp = smoke_ramp

	for sx in [-1.0, 1.0]:
		var sm := GPUParticles3D.new()
		sm.name = "ChimneySmoke_%s" % ("L" if sx < 0.0 else "R")
		sm.position = Vector3(float(sx) * 9.55, 17.25, -4.5)
		sm.amount = 10
		sm.lifetime = 3.2
		sm.preprocess = 3.0
		sm.process_material = smoke_proc
		sm.draw_pass_1 = smoke_quad
		sm.visibility_range_end = 90.0
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fps.add_child(sm)
		sm.owner = scene_root


func _add_omni(parent: Node, nm: String, pos: Vector3, col: Color, energy: float, rng_m: float, shadows: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = nm
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.3
	l.light_specular = 0.4
	l.shadow_enabled = shadows
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0
	l.distance_fade_length = 10.0
	parent.add_child(l)
	l.owner = scene_root
	if flicker_script:
		l.set_script(flicker_script)
	return l


func _add_flame(parent: Node, sc: float) -> void:
	_add_flame_at(parent, "Flame", Vector3.ZERO, sc)


func _add_flame_at(parent: Node, nm: String, pos: Vector3, sc: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = flame_mesh
	mi.material_override = flame_mat
	mi.position = pos
	mi.scale = Vector3(sc, sc * 1.5, sc)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.owner = scene_root


# Posisi & rotasi lentera: SAMA dengan _place(...) + _mk_lantern() di build_guild.gd.
# Jika ada lentera yang kamu geser/tambah di sana, ubah juga daftar ini.
func _lantern_list() -> Array:
	var L: Array = []
	L.append([Vector3(-9.98, 3.2, 7.2), 90.0])
	L.append([Vector3(9.98, 3.2, 7.2), -90.0])
	L.append([Vector3(-9.98, 3.2, -7.2), 90.0])
	L.append([Vector3(-9.98, 7.55, 7.2), 90.0])
	L.append([Vector3(9.98, 7.55, 7.2), -90.0])
	L.append([Vector3(9.98, 7.55, -7.2), -90.0])
	L.append([Vector3(0.0, 7.55, 7.98), 180.0])
	L.append([Vector3(9.98, 7.55, 4.35), -90.0])
	L.append([Vector3(-9.98, 7.55, 4.35), 90.0])
	L.append([Vector3(-2.6, 7.55, -7.98), 0.0])
	L.append([Vector3(2.6, 7.55, -7.98), 0.0])
	for pz in [-6.4, 0.3, 4.5]:
		var pzf: float = float(pz)
		L.append([Vector3(-5.34, 3.2, pzf), -90.0])
		L.append([Vector3(5.34, 3.2, pzf), 90.0])
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		for bz in [-1.35, 1.35]:
			L.append([Vector3(sf * 10.51, 6.8, float(bz)), sf * 90.0])
	return L
