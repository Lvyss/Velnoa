@tool
extends EditorScript
## build_potion_shop_materials.gd - Generator Albedo, Roughness, & Normal Map untuk Potion Shop (Godot 4.x)
##
## Jalankan SETELAH builder_potion_shop.gd (File > Run, atau Ctrl+Shift+X).
## Basis tekstur: materials/Textures/potion_source_atlas.jpg (atlas 4x4 standar user).
## Yang dihasilkan:
##   1. Tekstur Albedo, Roughness, & Normal Map (.png + .res) per material di materials/Textures/
##   2. StandardMaterial3D (.tres) di materials/
##   3. Tangent pada setiap surface meshes/potions_shop_mesh.res (wajib agar normal map tampil tajam)
##   4. potions_shop.tscn diperbarui: material terpasang ke setiap surface BuildingMesh

const OUT := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Potion Shop/"
const PREFIX := "potion_"
const TEX_DIR := OUT + "materials/Textures/"
const MAT_DIR := OUT + "materials/"
const MESH_PATH := OUT + "meshes/potions_shop_mesh.res"
const SCENE_PATH := OUT + "potions_shop.tscn"
const SOURCE_ATLAS_PATH := TEX_DIR + "potion_source_atlas.jpg"

# Reuse lentera & script flicker dari Guild agar bentuk, albedo, & cahaya 100% sama
const GUILD_LANTERN_MESH := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Guild/meshes/guild_lantern.res"
const GUILD_FLICKER_SCRIPT := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Guild/scripts/guild_light_flicker.gd"

const LANTERN_SCALE := 0.85
const LANTERN_COLOR := Color(1.0, 0.70, 0.36)
const LANTERN_ENERGY := 1.1
const LANTERN_RANGE := 5.5
const LANTERN_FLAME := Vector3(0.0, -0.34, 0.21)

# 3 titik pasang lentera (dinding belakang + kedua tiang depan teras)
const LANTERN_SPOTS: Array = [
	[Vector3(0.68, 2.15, -1.90),  0.0],   # dinding belakang antara lemari & perapian
	[Vector3(-2.90, 2.15, 2.77),  0.0],   # tiang kiri depan teras
	[Vector3(2.90, 2.15, 2.77),   0.0],   # tiang kanan depan teras
]
# Posisi alas di bawah kuali (sama dengan _build_cauldron)
const CAULDRON_POS := Vector3(1.85, 0.22, -1.15)

const SAVE_PNG := true


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEX_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))

	var src_atlas := _load_source_atlas()
	if src_atlas == null:
		push_error("[PotionShopMat] Atlas sumber tidak ditemukan di: " + SOURCE_ATLAS_PATH)
		return

	var mats := {}
	# Semua material dipotong dari atlas 4x4 standar user (potion_source_atlas.jpg)
	# lalu dibuat seamless (mirror 2x2) + auto-generate Albedo, ORM (R=AO, G=Roughness, B=Metallic), & Normal Map.
	# Permukaan besar = 512px (tile_px=256), prop kecil = 256px (tile_px=128) demi hemat VRAM low-end.
	mats["ground"]      = _build_from_source_tile(src_atlas, "ground",      1, 3, 0.88, 0.97, 1.4, 0.0,  Color(0.62, 0.54, 0.44), 4, 1.6, true, 256)
	mats["stone"]       = _build_from_source_tile(src_atlas, "stone",       0, 1, 0.84, 0.96, 3.2, 0.0,  Color.WHITE,             4, 1.8, true, 256)
	mats["stone_solid"] = _build_from_source_tile(src_atlas, "stone_solid", 3, 1, 0.84, 0.94, 1.5, 0.0,  Color.WHITE,             4, 1.0, true, 256)
	mats["structure"]   = _build_from_source_tile(src_atlas, "structure",   2, 0, 0.76, 0.90, 2.2, 0.0,  Color.WHITE,             4, 1.4, true, 256)
	mats["plank"]       = _build_from_source_tile(src_atlas, "plank",       1, 0, 0.72, 0.88, 2.6, 0.0,  Color.WHITE,             4, 2.4, true, 256)
	mats["furniture"]   = _build_from_source_tile(src_atlas, "furniture",   0, 0, 0.70, 0.86, 2.0, 0.0,  Color.WHITE,             4, 1.4, true, 256)
	mats["roof"]        = _build_from_source_tile(src_atlas, "roof",        2, 0, 0.80, 0.94, 3.2, 0.0,  Color(0.68, 0.36, 0.28), 4, 2.0, true, 256, true)
	mats["plaster"]     = _build_from_source_tile(src_atlas, "plaster",     3, 1, 0.88, 0.96, 0.7, 0.0,  Color(1.26, 1.22, 1.14), 4, 1.0, true, 256)
	mats["metal"]       = _build_from_source_tile(src_atlas, "metal",       0, 2, 0.36, 0.56, 1.8, 0.80, Color.WHITE,             4, 1.0, true, 128)
	mats["sack"]        = _build_from_source_tile(src_atlas, "sack",        1, 3, 0.86, 0.96, 1.6, 0.0,  Color(0.96, 0.86, 0.70), 4, 2.0, true, 128)
	mats["herb"]        = _build_from_source_tile(src_atlas, "herb",        1, 3, 0.76, 0.92, 1.8, 0.0,  Color(0.30, 0.56, 0.26), 4, 2.4, true, 128)
	mats["paper"]       = _build_from_source_tile(src_atlas, "paper",       1, 3, 0.82, 0.92, 0.8, 0.0,  Color(1.28, 1.22, 1.10), 4, 1.0, true, 128)
	mats["gold"]        = _build_from_source_tile(src_atlas, "gold",        3, 1, 0.28, 0.44, 1.0, 0.78, Color(1.18, 0.92, 0.40), 4, 1.0, true, 128)
	mats["book_red"]    = _build_from_source_tile(src_atlas, "book_red",    1, 3, 0.74, 0.88, 1.0, 0.0,  Color(0.68, 0.18, 0.17), 4, 1.2, true, 128)

	_apply_to_mesh_and_scene(mats)

	EditorInterface.get_resource_filesystem().scan()
	var dt := Time.get_ticks_msec() - t0
	print("[PotionShopMat] Selesai (%d material: Albedo + ORM + Normal, hemat VRAM low-end) dalam %d ms" % [mats.size(), dt])


func _load_source_atlas() -> Image:
	var gpath := ProjectSettings.globalize_path(SOURCE_ATLAS_PATH)
	var img := Image.load_from_file(gpath)
	if img == null or img.is_empty():
		return null
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	return img


func _build_from_source_tile(src: Image, kind: String, cx: int, cy: int,
		rough_lo: float, rough_hi: float, nrm_str: float, met_val: float,
		tint: Color, inset_px: int = 4, uv_sc: float = 1.0, seamless: bool = true,
		tile_px: int = 256, shingle_overlay: bool = false) -> StandardMaterial3D:
	var tw: int = src.get_width() / 4
	var th: int = src.get_height() / 4
	var sub: Image = src.get_region(Rect2i(cx * tw + inset_px, cy * th + inset_px, tw - inset_px * 2, th - inset_px * 2))
	sub.resize(tile_px, tile_px, Image.INTERPOLATE_BILINEAR)
	var W := tile_px
	var H := tile_px

	# Tile mulus dengan cermin 2x2 (flip X/Y): sambungan tepi 100% seamless tanpa garis/ghosting
	if seamless:
		sub.convert(Image.FORMAT_RGB8)
		var fx: Image = sub.duplicate()
		fx.flip_x()
		var fy: Image = sub.duplicate()
		fy.flip_y()
		var fxy: Image = fx.duplicate()
		fxy.flip_y()
		var big := Image.create(tile_px * 2, tile_px * 2, false, Image.FORMAT_RGB8)
		var full := Rect2i(0, 0, tile_px, tile_px)
		big.blit_rect(sub, full, Vector2i(0, 0))
		big.blit_rect(fx, full, Vector2i(tile_px, 0))
		big.blit_rect(fy, full, Vector2i(0, tile_px))
		big.blit_rect(fxy, full, Vector2i(tile_px, tile_px))
		sub = big
		W = tile_px * 2
		H = tile_px * 2

	# 1. Albedo & Height (luminance) per piksel
	var hgt := PackedFloat32Array()
	hgt.resize(W * H)
	var alb_bytes := PackedByteArray()
	alb_bytes.resize(W * H * 3)
	var orm_bytes := PackedByteArray()
	orm_bytes.resize(W * H * 3)

	var h_min := 1.0
	var h_max := 0.0
	for y in H:
		for x in W:
			var c: Color = sub.get_pixel(x, y)
			var lum: float = c.r * 0.299 + c.g * 0.587 + c.b * 0.114
			var shade := 1.0
			if shingle_overlay:
				# Pola sirap atap selang-seling (menggantikan sirap 3D yg dipangkas)
				var u: float = float(x) / float(W)
				var v: float = float(y) / float(H)
				var row_f: float = v * 12.0
				var row_i: int = int(floorf(row_f))
				var rv: float = row_f - float(row_i)
				var col_f: float = (u + (0.5 / 10.0 if row_i % 2 == 1 else 0.0)) * 10.0
				var cv: float = col_f - floorf(col_f)
				var col_i: int = int(floorf(col_f))
				var tone: float = 0.88 + float(((row_i * 37 + col_i * 19) & 15)) / 15.0 * 0.24
				var h_edge: float = smoothstep(0.0, 0.10, rv) * smoothstep(1.0, 0.92, rv)
				var v_edge: float = smoothstep(0.0, 0.06, cv) * smoothstep(1.0, 0.94, cv)
				var sh_h: float = (0.28 + 0.72 * rv) * h_edge * v_edge
				lum = lum * 0.42 + sh_h * 0.58
				shade = tone * (0.62 + 0.38 * h_edge * v_edge)
			hgt[y * W + x] = lum
			h_min = minf(h_min, lum)
			h_max = maxf(h_max, lum)
			var idx: int = (y * W + x) * 3
			alb_bytes[idx]     = int(clampf(c.r * tint.r * shade, 0.0, 1.0) * 255.0)
			alb_bytes[idx + 1] = int(clampf(c.g * tint.g * shade, 0.0, 1.0) * 255.0)
			alb_bytes[idx + 2] = int(clampf(c.b * tint.b * shade, 0.0, 1.0) * 255.0)

	# 2. ORM Map (R = AO, G = Roughness, B = Metallic) — 1 tekstur untuk 3 channel, hemat VRAM mobile!
	var h_span: float = maxf(h_max - h_min, 0.05)
	var met_b: int = int(clampf(met_val, 0.0, 1.0) * 255.0)
	for i in W * H:
		var hn: float = clampf((hgt[i] - h_min) / h_span, 0.0, 1.0)
		hgt[i] = hn
		var ao_v: int = int(clampf(lerpf(0.45, 1.0, smoothstep(0.0, 0.55, hn)), 0.0, 1.0) * 255.0)
		var rgh_v: int = int(clampf(lerpf(rough_hi, rough_lo, hn), 0.0, 1.0) * 255.0)
		var idx: int = i * 3
		orm_bytes[idx]     = ao_v
		orm_bytes[idx + 1] = rgh_v
		orm_bytes[idx + 2] = met_b

	# 3. Normal Map (Sobel seamless, konvensi OpenGL/Godot Y+)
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
			nrm_bytes[idx]     = int(clampf((-dx * inv) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			nrm_bytes[idx + 1] = int(clampf((dy * inv) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			nrm_bytes[idx + 2] = int(clampf(inv * 0.5 + 0.5, 0.0, 1.0) * 255.0)

	var img_alb := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, alb_bytes)
	img_alb.generate_mipmaps(false)
	var img_orm := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, orm_bytes)
	img_orm.generate_mipmaps(false)
	var img_nrm := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, nrm_bytes)
	img_nrm.generate_mipmaps(true)

	var base := PREFIX + kind
	var t_alb: Texture2D = _save_tex(img_alb, base + "_albedo")
	var t_orm: Texture2D = _save_tex(img_orm, base + "_orm")
	var t_nrm: Texture2D = _save_tex(img_nrm, base + "_normal")

	var m := StandardMaterial3D.new()
	m.resource_name = base
	m.albedo_texture = t_alb
	m.ao_enabled = true
	m.ao_texture = t_orm
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.55
	m.roughness_texture = t_orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.roughness = 1.0
	m.metallic_texture = t_orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.metallic = 1.0 if met_val > 0.0 else 0.0
	m.normal_enabled = true
	m.normal_texture = t_nrm
	m.normal_scale = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var eff_uv: float = uv_sc * 0.5 if seamless else uv_sc
	m.uv1_scale = Vector3(eff_uv, eff_uv, eff_uv)

	var mpath := MAT_DIR + base + ".tres"
	ResourceSaver.save(m, mpath)
	return ResourceLoader.load(mpath, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D


func _save_tex(img: Image, name: String) -> Texture2D:
	if SAVE_PNG:
		img.save_png(ProjectSettings.globalize_path(TEX_DIR + name + ".png"))
	var rpath := TEX_DIR + name + ".res"
	var tex := ImageTexture.create_from_image(img)
	ResourceSaver.save(tex, rpath)
	return ResourceLoader.load(rpath, "", ResourceLoader.CACHE_MODE_REPLACE) as Texture2D


func _ensure_tangents(mesh: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in range(mesh.get_surface_count()):
		var sname: String = mesh.surface_get_name(si)
		var smat: Material = mesh.surface_get_material(si)
		var st := SurfaceTool.new()
		st.create_from(mesh, si)
		st.generate_tangents()
		var tmp: ArrayMesh = st.commit()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp.surface_get_arrays(0))
		out.surface_set_name(si, sname)
		if smat != null:
			out.surface_set_material(si, smat)
	return out


func _apply_to_mesh_and_scene(mats: Dictionary) -> void:
	# 1. Pastikan tangent + pasang material langsung ke setiap surface potions_shop_mesh.res
	var mesh := ResourceLoader.load(MESH_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh
	if mesh == null:
		push_error("[PotionShopMat] Mesh tidak ditemukan: " + MESH_PATH)
		return
	mesh = _ensure_tangents(mesh)
	for si in range(mesh.get_surface_count()):
		var sname: String = mesh.surface_get_name(si)
		var key: String = sname if mats.has(sname) else "structure"
		mesh.surface_set_material(si, mats[key])
	ResourceSaver.save(mesh, MESH_PATH)
	mesh = ResourceLoader.load(MESH_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh

	# 2. Perbarui potions_shop.tscn (hapus material_override polos & pasang surface override)
	var ps := ResourceLoader.load(SCENE_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if ps == null:
		push_error("[PotionShopMat] Scene tidak ditemukan: " + SCENE_PATH)
		return
	var root := ps.instantiate()
	var mi := root.get_node_or_null("BuildingMesh") as MeshInstance3D
	if mi != null:
		mi.mesh = mesh
		mi.material_override = null
		for si in range(mesh.get_surface_count()):
			var sname: String = mesh.surface_get_name(si)
			var key: String = sname if mats.has(sname) else "structure"
			mi.set_surface_override_material(si, mats[key])

	# Pastikan PotionBottles juga di-cull pada jarak > 32 m (hemat overdraw kaca di Android)
	var bi := root.get_node_or_null("PotionBottles") as MeshInstance3D
	if bi != null:
		bi.visibility_range_end = 32.0

	# 3. Pasang 3 lentera (MultiMeshInstance3D memakai guild_lantern.res) & lampu + api kuali
	_build_lanterns_and_lights(root)

	var packed := PackedScene.new()
	if packed.pack(root) == OK:
		ResourceSaver.save(packed, SCENE_PATH)
	root.free()


func _build_lanterns_and_lights(root: Node) -> void:
	# Bersihkan node lama agar tidak dobel saat script dijalankan ulang
	for old_name in ["PotionLanterns", "PotionLights"]:
		var old_n := root.get_node_or_null(old_name)
		if old_n != null:
			root.remove_child(old_n)
			old_n.free()

	var flicker_script := ResourceLoader.load(GUILD_FLICKER_SCRIPT) as Script

	# --- A. 2 Lentera (MultiMeshInstance3D memakai mesh & albedo Guild) ---
	var lmesh := ResourceLoader.load(GUILD_LANTERN_MESH, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh
	if lmesh != null:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = lmesh
		mm.instance_count = LANTERN_SPOTS.size()
		for i in range(LANTERN_SPOTS.size()):
			var pos: Vector3 = LANTERN_SPOTS[i][0]
			var yaw: float = float(LANTERN_SPOTS[i][1])
			var b := Basis(Vector3.UP, deg_to_rad(yaw)).scaled(Vector3.ONE * LANTERN_SCALE)
			mm.set_instance_transform(i, Transform3D(b, pos))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "PotionLanterns"
		mmi.multimesh = mm
		mmi.visibility_range_end = 45.0
		root.add_child(mmi)
		mmi.owner = root
	else:
		push_warning("[PotionShopMat] Mesh lentera Guild tidak ditemukan: " + GUILD_LANTERN_MESH)

	# --- B. Node Lampu & Api ---
	var lights := Node3D.new()
	lights.name = "PotionLights"
	root.add_child(lights)
	lights.owner = root

	# Cahaya 2 lentera (warna, energi, range, & flicker sama persis dengan Guild)
	for i in range(LANTERN_SPOTS.size()):
		var pos: Vector3 = LANTERN_SPOTS[i][0]
		var yaw: float = float(LANTERN_SPOTS[i][1])
		var wp: Vector3 = pos + Basis(Vector3.UP, deg_to_rad(yaw)) * (LANTERN_FLAME * LANTERN_SCALE)
		_add_omni(lights, root, "Lantern_%02d" % i, wp, LANTERN_COLOR, LANTERN_ENERGY, LANTERN_RANGE, flicker_script)

	# --- C. Api & Bara di Bawah Kuali ---
	_build_cauldron_fire(lights, root, flicker_script)


func _build_cauldron_fire(lights: Node3D, root: Node, flicker_script: Script) -> void:
	var cf := Node3D.new()
	cf.name = "CauldronFire"
	cf.position = CAULDRON_POS
	lights.add_child(cf)
	cf.owner = root

	# Tekstur radial lembut 64x64 untuk partikel api (ringan untuk Android & PC low-end)
	var glow_img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx: float = (float(x) - 31.5) / 31.5
			var dy: float = (float(y) - 31.5) / 31.5
			var d: float = clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			glow_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, d * d))
	var glow_tex := ImageTexture.create_from_image(glow_img)

	# Bara menyala di bawah kuali
	var ember_mat := StandardMaterial3D.new()
	ember_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ember_mat.albedo_color = Color(1.0, 0.34, 0.06)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.28, 0.04)
	ember_mat.emission_energy_multiplier = 2.6

	var ember_mesh := CylinderMesh.new()
	ember_mesh.top_radius = 0.16
	ember_mesh.bottom_radius = 0.21
	ember_mesh.height = 0.035
	ember_mesh.radial_segments = 10

	var emb := MeshInstance3D.new()
	emb.name = "Embers"
	emb.mesh = ember_mesh
	emb.material_override = ember_mat
	emb.position = Vector3(0.0, 0.018, 0.0)
	emb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cf.add_child(emb)
	emb.owner = root

	# 3 kayu bakar kecil bersilang di bawah kuali (arang gelap)
	var log_mat := StandardMaterial3D.new()
	log_mat.albedo_color = Color(0.14, 0.09, 0.06)
	log_mat.roughness = 0.95
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.022
	log_mesh.bottom_radius = 0.026
	log_mesh.height = 0.36
	log_mesh.radial_segments = 6
	for idx in range(3):
		var lg := MeshInstance3D.new()
		lg.name = "Firewood_%d" % idx
		lg.mesh = log_mesh
		lg.material_override = log_mat
		var ang := deg_to_rad(float(idx) * 60.0 + 15.0)
		lg.transform = Transform3D(Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.026, 0.0))
		lg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cf.add_child(lg)
		lg.owner = root

	# Partikel api menjilat di bawah & sekeliling dasar kuali (additive billboard, ringan)
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fire_mat.vertex_color_use_as_albedo = true
	fire_mat.albedo_texture = glow_tex

	var fire_quad := QuadMesh.new()
	fire_quad.size = Vector2(0.22, 0.28)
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
	fire_proc.emission_box_extents = Vector3(0.14, 0.02, 0.14)
	fire_proc.direction = Vector3(0.0, 1.0, 0.0)
	fire_proc.spread = 18.0
	fire_proc.gravity = Vector3(0.0, 0.20, 0.0)
	fire_proc.initial_velocity_min = 0.22
	fire_proc.initial_velocity_max = 0.44
	fire_proc.scale_min = 0.65
	fire_proc.scale_max = 1.15
	fire_proc.color_ramp = fire_ramp

	var gp := GPUParticles3D.new()
	gp.name = "FireParticles"
	gp.position = Vector3(0.0, 0.04, 0.0)
	gp.amount = 14
	gp.lifetime = 0.68
	gp.preprocess = 1.0
	gp.process_material = fire_proc
	gp.draw_pass_1 = fire_quad
	gp.visibility_range_end = 26.0
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cf.add_child(gp)
	gp.owner = root

	# Cahaya api hangat di bawah & depan kuali (berkedip halus)
	_add_omni(cf, root, "FireLight", Vector3(0.0, 0.22, 0.20), Color(1.0, 0.54, 0.18), 2.0, 7.0, flicker_script)


func _add_omni(parent: Node, root: Node, nm: String, pos: Vector3, col: Color, energy: float, rng: float, flicker_script: Script) -> void:
	var l := OmniLight3D.new()
	l.name = nm
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.2
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 28.0
	l.distance_fade_length = 8.0
	if flicker_script != null:
		l.set_script(flicker_script)
	parent.add_child(l)
	l.owner = root
