@tool
extends EditorScript
## inn_v2_builder.gd -- Penginapan E-07 Elderbrook (Alur 9 Fase)
## Fase 1-2 sudah terkunci bersama user:
##   - Ukuran bangunan: 24 x 16 m (plot referensi 32 x 27 m, tanpa pagar batu keliling)
##   - Kamera: third-person bebas putar (360° solid, dinding bertebal & tertutup)
##   - Draw call budget: <= 30 (Fase 3 = 3 surface polos, Fase 4 = 4 surface polos)
##   - Interior Opsi A: L1 lobi/tavern/resepsi + tangga + gudang + sekat KM medieval + perapian
##                      L2 lorong panjang + 3 pintu kamar Seamless Portal (tanpa isi kamar)
##   - Cerobong: keluar dari lereng atap sisi kanan
##   - Ridge atap: 11.2 m (kemiringan curam mengikuti referensi)
##
## Cara pakai di Godot:
##   - Set BUILD_PHASE = 3 untuk Blockout polos (inn_phase3_blockout.tscn)
##   - Set BUILD_PHASE = 4 untuk Mesh Sekunder polos (inn_phase4_secondary.tscn)
##   - Set BUILD_PHASE = 5 untuk Cek Teknis: UV rapi, perbaikan Z-fighting, & audit mesh otomatis
##   - Set BUILD_PHASE = 6 untuk Material PBR lukis (Albedo -> AO -> Roughness -> Normal) + cahaya game
##   - Klik kanan script di FileSystem -> Run (atau File -> Run di Script Editor)

const BUILD_PHASE := 6  # 3 = Blockout | 4 = Mesh Sekunder | 5 = Cek Teknis | 6 = Material PBR
const CHECK_UV_GRID := false  # hanya dipakai pada Fase 5
const UV_TILE_METERS := 2.0  # 1 pengulangan tekstur = 2.0 meter dunia
const INCLUDE_REF_GROUND := true
const INCLUDE_PREVIEW := true

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/"
const INN_MATS_SCRIPT_PATH := OUT_DIR + "inn_materials_gen.gd"

# --- Plot referensi (tanpa pagar keliling, sesuai gambar 10 Elderbrook) ---
const PLOT_X0 := -16.0
const PLOT_X1 := 16.0
const PLOT_Z0 := -12.0
const PLOT_Z1 := 15.0

# --- Bangunan utama 24 x 16 m ---
const X0 := -12.0
const X1 := 12.0
const Z0 := -8.0
const Z1 := 8.0
const T_BATU := 0.45
const T_TIMBER := 0.32
const FLOOR_Y := 0.16
const H1 := 3.50
const FLOOR2_Y := 3.70
const H2 := 6.75

# --- Overhang L2 (jetty) keliling ---
const OVERHANG := 0.42
const LX0 := X0 - OVERHANG   # -12.42
const LX1 := X1 + OVERHANG   #  12.42
const LZ0 := Z0 - OVERHANG   #  -8.42
const LZ1 := Z1 + OVERHANG   #   8.42

# --- Atap pelana curam (RIDGE = 11.2 m sesuai keputusan Fase 2) ---
const ROOF_EAVE_X := 13.05
const ROOF_EAVE_Z := 9.25
const ROOF_EAVE_Y := H2 - 0.18  # 6.57
const RIDGE := 11.20
const ROOF_THICK := 0.24

# --- 3 Dormer bay depan (simetris & sejajar pintu portal L2) ---
const BAY_CENTERS := [-7.6, 0.0, 7.6]
const BAY_BW := 2.15            # lebar 4.30 m tiap bay
const BAY_ZF := 8.95            # menonjol rapi 0.53 m di depan dinding L2 (LZ1 = 8.42)
const BAY_YB := 3.18            # menumpu rapat di dalam ketebalan atap teras (tidak tembus bawah)
const BAY_YT := 6.70
const BAY_RIDGE := 9.45
const BAY_EAVE_OVR_X := 0.28
const BAY_EAVE_OVR_Z := 0.34
const BAY_WALL_T := 0.24

# --- Teras depan (sepenuh lebar bangunan) ---
const TERR_X0 := -12.15
const TERR_X1 := 12.15
const TERR_Z1 := 11.45
const TERR_FLOOR_Y := 0.12
const POST_Z := 10.95
const POST_XS := [-11.55, -6.65, -2.20, 2.20, 6.65, 11.55]
const POST_TOP_Y := 2.60
const PORCH_ROOF_Y_BACK := 3.56
const PORCH_ROOF_Y_FRONT := 2.52
const PORCH_ROOF_THICK := 0.18

# --- Pintu & jendela L1 ---
const FRONT_DOOR_HALF := 1.05
const FRONT_DOOR_SPRING_Y := 1.80
const FRONT_DOOR_TOP_Y := 2.75
const BACK_DOOR_X0 := -4.20
const BACK_DOOR_X1 := -2.80
const BACK_DOOR_TOP_Y := 2.45

const L1_FRONT_WINS := [[-9.30, -7.90], [-5.10, -3.70], [3.70, 5.10], [7.90, 9.30]]
const L1_BACK_WINS := [[-8.40, -7.00], [1.20, 2.60], [6.60, 8.00]]
const L1_LEFT_WINS := [[-4.50, -3.10]]
const L1_RIGHT_WINS := [[-4.60, -3.20], [1.20, 2.60]]
const L1_WIN_Y0 := 1.05
const L1_WIN_Y1 := 2.55

# --- Jendela L2 ---
const L2_BACK_WINS := [[-8.10, -6.70], [6.70, 8.10]]
const L2_LEFT_WINS := [[-4.40, -3.00], [1.40, 2.80]]
const L2_RIGHT_WINS := [[-4.40, -3.00], [1.40, 2.80]]
const L2_WIN_Y0 := 4.65
const L2_WIN_Y1 := 6.15

# --- Interior L1: Tangga bentuk L (pintu masuk menghadap bar di sisi kiri/selatan) ---
# Flight 1 naik ke Utara (-Z) sepanjang dinding Barat (menghadap area bar di +Z)
# Landing di sudut Barat-Laut (-X, -Z)
# Flight 2 belok kanan naik ke Timur (+X) sepanjang dinding Utara (-Z) menuju lorong L2
const STAIR_W := 1.70
const STAIR_TREAD := 0.31          # sedikit dinaikkan: ~32.4° (dari ~28.6°; tetap nyaman untuk 3rd-person)
const STAIR_F1_N := 8              # 8 anak tangga x 0.31 = 2.48 m
const STAIR_F2_N := 10             # 10 anak tangga x 0.31 = 3.10 m (total 18 riser ~0.197 m)
const STAIR_F1_X0 := -11.55        # menempel dinding batu Barat (X0 + T_BATU)
const STAIR_F1_X1 := STAIR_F1_X0 + STAIR_W          # -9.85
const STAIR_Z0 := -7.55            # menempel dinding batu Utara (Z0 + T_BATU)
const STAIR_Z1 := STAIR_Z0 + STAIR_W                # -5.85
const STAIR_F1_Z_START := STAIR_Z1 + STAIR_F1_N * STAIR_TREAD  # -3.37 (menghadap bar!)
const STAIR_F2_X1 := STAIR_F1_X1 + STAIR_F2_N * STAIR_TREAD    # -6.75
const STAIR_LANDING_Y := FLOOR_Y + (FLOOR2_Y - FLOOR_Y) * float(STAIR_F1_N) / float(STAIR_F1_N + STAIR_F2_N)
const STAIR_CUT1_Z := -4.25        # lubang plafon L2 diperpanjang di atas Flight 1 agar kepala tidak terbentur

# Sekat kamar mandi medieval (isi/props ditunda ke Fase 8)
const BATH_X0 := 5.60
const BATH_X1 := X1 - T_BATU    # 11.55
const BATH_Z0 := Z0 + T_BATU    # -7.55
const BATH_Z1 := -4.20

# Gudang diperpanjang ke Barat sampai garis balok plafon x = -1.50 (tetap beri jarak lega dari pintu belakang x = -2.80)
const GUD_X0 := -1.58
const GUD_X1 := BATH_X0         # 5.60 (berbagi dinding dengan kamar mandi)
const GUD_Z0 := BATH_Z0         # -7.55
const GUD_Z1 := BATH_Z1         # -4.20 (rata depan dengan kamar mandi)
const GUD_DOOR_X0 := 3.70
const GUD_DOOR_X1 := 4.75

# Perapian L1 (dinding kanan) & cerobong keluar lereng atap sisi kanan
const HEARTH_X0 := 10.20
const HEARTH_X1 := X1 - T_BATU
const HEARTH_Z0 := -1.90
const HEARTH_Z1 := 0.30
const CHIM_X0 := 8.40
const CHIM_X1 := 9.85
const CHIM_Z0 := -1.15
const CHIM_Z1 := 0.30
const CHIM_TOP := 12.35

# --- Interior L2 (Opsi A: Lorong panjang + 3 pintu kamar Seamless Portal) ---
const HALL_WALL_Z0 := -3.15
const HALL_WALL_Z1 := -2.85
const PORTAL_DOOR_HALF := 0.62
const PORTAL_DOOR_H := 2.25

var _sts: Dictionary = {}
var _st: SurfaceTool
var _mats: Dictionary = {}


func _run() -> void:
	var tag := "phase3_blockout"
	if BUILD_PHASE == 4:
		tag = "phase4_secondary"
	elif BUILD_PHASE == 5:
		tag = "phase5_techcheck"
	elif BUILD_PHASE >= 6:
		tag = "phase6_textured"
	var mesh_path := OUT_DIR + "inn_" + tag + "_mesh.res"
	var scene_path := OUT_DIR + "inn_" + tag + ".tscn"

	print("=== inn_v2_builder: Fase %d (%s) ===" % [BUILD_PHASE, tag])
	_sts.clear()
	_st = null
	_mats.clear()

	_build_shell_phase3()
	if BUILD_PHASE >= 4:
		_build_secondary_phase4()

	var mesh := _commit_mesh()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	var err_mesh := ResourceSaver.save(mesh, mesh_path)
	if err_mesh != OK:
		push_error("inn_v2_builder: gagal simpan mesh %s (%s)" % [mesh_path, error_string(err_mesh)])
		return
	mesh.take_over_path(mesh_path)

	var root := Node3D.new()
	root.name = "Inn_Phase%d" % BUILD_PHASE

	var mi := MeshInstance3D.new()
	mi.name = "Bangunan"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root

	if INCLUDE_REF_GROUND:
		_add_ref_ground(root)

	_add_portal_doors(root)
	_add_collision(root)

	if INCLUDE_PREVIEW:
		_add_preview_cameras(root)

	var ps := PackedScene.new()
	var perr := ps.pack(root)
	var err_scene := ERR_CANT_CREATE
	if perr == OK:
		err_scene = ResourceSaver.save(ps, scene_path)
	else:
		push_error("inn_v2_builder: gagal pack scene (%s)" % error_string(perr))

	# Simpan juga prefab siap-game Inn.tscn (tanpa RefGround & tanpa PreviewEnv/Sun/Cam)
	var err_game := ERR_SKIP
	if BUILD_PHASE >= 6:
		var g_root := Node3D.new()
		g_root.name = "Inn"
		var g_mi := MeshInstance3D.new()
		g_mi.name = "Bangunan"
		g_mi.mesh = mesh
		g_root.add_child(g_mi)
		g_mi.owner = g_root
		_add_portal_doors(g_root)
		_add_collision(g_root)
		_add_interior_lights(g_root)
		var g_ps := PackedScene.new()
		if g_ps.pack(g_root) == OK:
			err_game = ResourceSaver.save(g_ps, OUT_DIR + "Inn.tscn")
		g_root.free()

	var tris: int = mesh.get_faces().size() / 3
	var surfs: int = mesh.get_surface_count()
	if BUILD_PHASE >= 5:
		_run_tech_check(mesh, root)
	root.free()

	print("Surface (draw call dasar bangunan): %d | Segitiga: %d" % [surfs, tris])
	print("Mesh : %s -> %s" % [mesh_path, "OK" if err_mesh == OK else "GAGAL"])
	print("Scene: %s -> %s" % [scene_path, "OK" if err_scene == OK else "GAGAL"])
	if BUILD_PHASE >= 6:
		print("Game : %s -> %s" % [OUT_DIR + "Inn.tscn", "OK" if err_game == OK else "GAGAL"])

	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
		if err_scene == OK:
			EditorInterface.open_scene_from_path(scene_path)


func _commit_mesh() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if BUILD_PHASE >= 6:
		var mat_script := ResourceLoader.load(INN_MATS_SCRIPT_PATH, "GDScript", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
		if mat_script == null:
			push_error("inn_v2_builder: gagal memuat %s" % INN_MATS_SCRIPT_PATH)
			return mesh
		var gen = mat_script.new()
		if gen == null or not gen.has_method("build_all_materials"):
			push_error("inn_v2_builder: inn_materials_gen.gd gagal diinisialisasi (cek error parse di Script Editor).")
			return mesh
		var gen_mats: Dictionary = gen.build_all_materials()
		for k in gen_mats:
			_mats[k] = gen_mats[k]
		var pbr_names := ["Mat_Stone", "Mat_Plaster", "Mat_Timber", "Mat_Wood_Warm",
			"Mat_Roof_Slate", "Mat_Roof_Ridge", "Mat_Glass_Warm"]
		for nm in pbr_names:
			if not _sts.has(nm):
				continue
			var st: SurfaceTool = _sts[nm]
			st.commit(mesh)
			var idx := mesh.get_surface_count() - 1
			mesh.surface_set_name(idx, nm)
			mesh.surface_set_material(idx, _mats[nm])
	else:
		var names := ["Clay_Wall", "Clay_Roof", "Clay_Dark", "Clay_Trim"]
		for nm in names:
			if not _sts.has(nm):
				continue
			var st: SurfaceTool = _sts[nm]
			st.commit(mesh)
			var idx := mesh.get_surface_count() - 1
			mesh.surface_set_name(idx, nm)
			mesh.surface_set_material(idx, _get_clay_mat(nm))
	_sts.clear()
	_st = null
	return mesh


func _surf(role: String) -> void:
	if BUILD_PHASE >= 6:
		match role:
			"stone": _use("Mat_Stone")
			"plaster": _use("Mat_Plaster")
			"timber": _use("Mat_Timber")
			"wood": _use("Mat_Wood_Warm")
			"roof": _use("Mat_Roof_Slate")
			"ridge": _use("Mat_Roof_Ridge")
			"glass": _use("Mat_Glass_Warm")
			"door_wood": _use("Mat_Wood_Warm")
			_: _use("Mat_Stone")
	else:
		match role:
			"stone", "plaster": _use("Clay_Wall")
			"roof": _use("Clay_Roof")
			"glass", "door_wood": _use("Clay_Dark")
			_: _use("Clay_Trim")


func _get_clay_mat(nm: String) -> StandardMaterial3D:
	if _mats.has(nm):
		return _mats[nm]
	var m := StandardMaterial3D.new()
	m.roughness = 0.92
	m.metallic = 0.0
	match nm:
		"Clay_Wall":
			m.albedo_color = Color(0.76, 0.74, 0.70)  # abu-abu hangat polos
		"Clay_Roof":
			m.albedo_color = Color(0.42, 0.44, 0.47)  # abu-abu gelap polos
		"Clay_Dark":
			m.albedo_color = Color(0.24, 0.25, 0.27)  # kaca/rongga tertutup polos
		"Clay_Trim":
			m.albedo_color = Color(0.56, 0.52, 0.47)  # timber/trim sekunder polos
		"Clay_PortalDoor":
			m.albedo_color = Color(0.52, 0.47, 0.41)  # panel pintu portal (node terpisah)
		"Clay_Ground":
			m.albedo_color = Color(0.40, 0.46, 0.28) if BUILD_PHASE >= 6 else Color(0.64, 0.65, 0.60)
	_mats[nm] = m
	if BUILD_PHASE >= 5 and CHECK_UV_GRID and nm != "Clay_Ground":
		m.albedo_texture = _make_uv_checker_texture(nm)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


func _make_uv_checker_texture(nm: String) -> ImageTexture:
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var cells := 8
	var cell := size / cells
	var base := Color(0.88, 0.88, 0.88)
	var alt := Color(0.55, 0.55, 0.58)
	match nm:
		"Clay_Roof":
			base = Color(0.62, 0.68, 0.76)
			alt = Color(0.32, 0.36, 0.42)
		"Clay_Trim":
			base = Color(0.76, 0.66, 0.54)
			alt = Color(0.46, 0.38, 0.30)
		"Clay_Dark":
			base = Color(0.42, 0.44, 0.48)
			alt = Color(0.20, 0.22, 0.25)
		"Clay_PortalDoor":
			base = Color(0.72, 0.58, 0.46)
			alt = Color(0.45, 0.34, 0.25)
	for y in size:
		for x in size:
			var is_alt := ((x / cell) + (y / cell)) % 2 == 1
			var col := alt if is_alt else base
			if x % cell == 0 or y % cell == 0:
				col = col.darkened(0.35)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ============================================================
# FASE 3: BLOCKOUT POLOS (proporsi, siluet, bukaan, lobi, lorong portal)
# ============================================================
func _build_shell_phase3() -> void:
	# --- Lantai L1 (papan kayu hangat di dalam, batu di luar/teras) ---
	_surf("wood")
	_pbox(Vector3(X0 + T_BATU, 0.0, Z0 + T_BATU), Vector3(X1 - T_BATU, FLOOR_Y, Z1 - T_BATU))

	# --- Teras depan (sepenuh lebar bangunan) ---
	_surf("stone")
	_pbox(Vector3(TERR_X0, 0.0, Z1), Vector3(TERR_X1, TERR_FLOOR_Y, TERR_Z1))
	_surf("timber")
	for px in POST_XS:
		_pbox(Vector3(px - 0.16, TERR_FLOOR_Y, POST_Z - 0.16),
			Vector3(px + 0.16, POST_TOP_Y, POST_Z + 0.16))
	# Balok header teras
	_pbox(Vector3(TERR_X0, POST_TOP_Y, POST_Z - 0.20),
		Vector3(TERR_X1, POST_TOP_Y + 0.24, POST_Z + 0.20))

	# --- Atap teras miring ---
	_surf("roof")
	_slab4([
		Vector3(TERR_X0, PORCH_ROOF_Y_BACK, Z1),
		Vector3(TERR_X1, PORCH_ROOF_Y_BACK, Z1),
		Vector3(TERR_X1, PORCH_ROOF_Y_FRONT, TERR_Z1),
		Vector3(TERR_X0, PORCH_ROOF_Y_FRONT, TERR_Z1),
	], PORCH_ROOF_THICK)

	# --- Lantai L2 dengan lubang tangga bentuk L (5 segmen bersih tanpa tumpang tindih) ---
	_surf("wood")
	var fi := 0.02  # inset tipis agar tepi pelat lantai tidak coplanar/Z-fighting dengan dinding luar L2
	_pbox(Vector3(LX0 + fi, H1, LZ0 + fi), Vector3(LX1 - fi, FLOOR2_Y, STAIR_Z0))
	_pbox(Vector3(STAIR_F2_X1, H1, STAIR_Z0), Vector3(LX1 - fi, FLOOR2_Y, STAIR_Z1))
	_pbox(Vector3(LX0 + fi, H1, STAIR_Z0), Vector3(STAIR_F1_X0, FLOOR2_Y, STAIR_CUT1_Z))
	_pbox(Vector3(STAIR_F1_X1, H1, STAIR_Z1), Vector3(LX1 - fi, FLOOR2_Y, STAIR_CUT1_Z))
	_pbox(Vector3(LX0 + fi, H1, STAIR_CUT1_Z), Vector3(LX1 - fi, FLOOR2_Y, LZ1 - fi))

	# --- Dinding L1 (bertebal T_BATU, bukaan pintu & jendela sejati) ---
	_surf("stone")
	var f1_holes: Array = [[-FRONT_DOOR_HALF, FRONT_DOOR_HALF, FLOOR_Y, FRONT_DOOR_TOP_Y]]
	for w in L1_FRONT_WINS:
		f1_holes.append([w[0], w[1], L1_WIN_Y0, L1_WIN_Y1])
	_wall("x", Z1 - T_BATU, Z1, X0 + T_BATU, X1 - T_BATU, 0.0, H1, f1_holes)
	# Spandrel lengkung pintu depan (siluet lengkung sudah terbaca di Fase 3)
	_arch_spandrel_x(0.0, FRONT_DOOR_HALF, FRONT_DOOR_SPRING_Y, FRONT_DOOR_TOP_Y, Z1 - T_BATU, Z1, 10)
	# Daun pintu depan
	_surf("door_wood")
	_pbox(Vector3(-FRONT_DOOR_HALF + 0.02, FLOOR_Y, Z1 - T_BATU + 0.14),
		Vector3(FRONT_DOOR_HALF - 0.02, FRONT_DOOR_TOP_Y - 0.02, Z1 - T_BATU + 0.24))
	_surf("stone")

	var b1_holes: Array = [[BACK_DOOR_X0, BACK_DOOR_X1, FLOOR_Y, BACK_DOOR_TOP_Y]]
	for w in L1_BACK_WINS:
		b1_holes.append([w[0], w[1], L1_WIN_Y0, L1_WIN_Y1])
	_wall("x", Z0, Z0 + T_BATU, X0 + T_BATU, X1 - T_BATU, 0.0, H1, b1_holes)
	_arch_spandrel_x((BACK_DOOR_X0 + BACK_DOOR_X1) * 0.5,
		(BACK_DOOR_X1 - BACK_DOOR_X0) * 0.5, 1.85, BACK_DOOR_TOP_Y, Z0, Z0 + T_BATU, 8)
	# Daun pintu belakang
	_surf("door_wood")
	_pbox(Vector3(BACK_DOOR_X0 + 0.02, FLOOR_Y, Z0 + 0.16),
		Vector3(BACK_DOOR_X1 - 0.02, BACK_DOOR_TOP_Y - 0.02, Z0 + 0.26))
	_surf("stone")

	# Kanopi pintu belakang
	_surf("roof")
	_slab4([
		Vector3(BACK_DOOR_X0 - 0.55, 2.95, Z0),
		Vector3(BACK_DOOR_X1 + 0.55, 2.95, Z0),
		Vector3(BACK_DOOR_X1 + 0.55, 2.50, Z0 - 1.15),
		Vector3(BACK_DOOR_X0 - 0.55, 2.50, Z0 - 1.15),
	], 0.14)
	_surf("stone")

	var l1_holes: Array = []
	for w in L1_LEFT_WINS:
		l1_holes.append([w[0], w[1], L1_WIN_Y0, L1_WIN_Y1])
	_wall("z", X0, X0 + T_BATU, Z0, Z1, 0.0, H1, l1_holes)

	var r1_holes: Array = []
	for w in L1_RIGHT_WINS:
		r1_holes.append([w[0], w[1], L1_WIN_Y0, L1_WIN_Y1])
	_wall("z", X1 - T_BATU, X1, Z0, Z1, 0.0, H1, r1_holes)

	# Panel kaca tertutup L1 (supaya tidak tembus dari luar/dalam)
	_surf("glass")
	for w in L1_FRONT_WINS:
		_pbox(Vector3(w[0], L1_WIN_Y0, Z1 - T_BATU * 0.5 - 0.03), Vector3(w[1], L1_WIN_Y1, Z1 - T_BATU * 0.5 + 0.03))
	for w in L1_BACK_WINS:
		_pbox(Vector3(w[0], L1_WIN_Y0, Z0 + T_BATU * 0.5 - 0.03), Vector3(w[1], L1_WIN_Y1, Z0 + T_BATU * 0.5 + 0.03))
	for w in L1_LEFT_WINS:
		_pbox(Vector3(X0 + T_BATU * 0.5 - 0.03, L1_WIN_Y0, w[0]), Vector3(X0 + T_BATU * 0.5 + 0.03, L1_WIN_Y1, w[1]))
	for w in L1_RIGHT_WINS:
		_pbox(Vector3(X1 - T_BATU * 0.5 - 0.03, L1_WIN_Y0, w[0]), Vector3(X1 - T_BATU * 0.5 + 0.03, L1_WIN_Y1, w[1]))

	# --- Dinding L2 (half-timbered shell, bertebal T_TIMBER) ---
	_surf("plaster")
	var f2_holes: Array = []
	for xc in BAY_CENTERS:
		f2_holes.append([xc - BAY_BW, xc + BAY_BW, FLOOR2_Y, H2])
	_wall("x", LZ1 - T_TIMBER, LZ1, LX0 + T_TIMBER, LX1 - T_TIMBER, H1, H2, f2_holes)

	var b2_holes: Array = []
	for w in L2_BACK_WINS:
		b2_holes.append([w[0], w[1], L2_WIN_Y0, L2_WIN_Y1])
	_wall("x", LZ0, LZ0 + T_TIMBER, LX0 + T_TIMBER, LX1 - T_TIMBER, H1, H2, b2_holes)

	var l2_holes: Array = []
	for w in L2_LEFT_WINS:
		l2_holes.append([w[0], w[1], L2_WIN_Y0, L2_WIN_Y1])
	_wall("z", LX0, LX0 + T_TIMBER, LZ0, LZ1, H1, H2, l2_holes)

	var r2_holes: Array = []
	for w in L2_RIGHT_WINS:
		r2_holes.append([w[0], w[1], L2_WIN_Y0, L2_WIN_Y1])
	_wall("z", LX1 - T_TIMBER, LX1, LZ0, LZ1, H1, H2, r2_holes)

	# Panel kaca tertutup L2 (jendela belakang & samping)
	_surf("glass")
	for w in L2_BACK_WINS:
		_pbox(Vector3(w[0], L2_WIN_Y0, LZ0 + T_TIMBER * 0.5 - 0.03), Vector3(w[1], L2_WIN_Y1, LZ0 + T_TIMBER * 0.5 + 0.03))
	for w in L2_LEFT_WINS:
		_pbox(Vector3(LX0 + T_TIMBER * 0.5 - 0.03, L2_WIN_Y0, w[0]), Vector3(LX0 + T_TIMBER * 0.5 + 0.03, L2_WIN_Y1, w[1]))
	for w in L2_RIGHT_WINS:
		_pbox(Vector3(LX1 - T_TIMBER * 0.5 - 0.03, L2_WIN_Y0, w[0]), Vector3(LX1 - T_TIMBER * 0.5 + 0.03, L2_WIN_Y1, w[1]))

	# --- Dinding segitiga gable samping kiri & kanan (tertutup rapat sampai bawah atap) ---
	_surf("plaster")
	var gable_peak_y := RIDGE - ROOF_THICK + 0.04
	var gable_eave_y := _roof_y_top(LZ1) - ROOF_THICK + 0.02
	_gable_wall_z(LX0, LX0 + T_TIMBER, LZ0, LZ1, H2 - 0.02, gable_eave_y, gable_peak_y)
	_gable_wall_z(LX1 - T_TIMBER, LX1, LZ0, LZ1, H2 - 0.02, gable_eave_y, gable_peak_y)

	# --- Plafon datar L2 (menutup rongga atap agar interior kedap 360°) ---
	_pbox(Vector3(LX0 + T_TIMBER, H2 - 0.14, LZ0 + T_TIMBER),
		Vector3(LX1 - T_TIMBER, H2, LZ1 - T_TIMBER))

	# --- Atap pelana utama (tebal ROOF_THICK) ---
	_surf("roof")
	_slab4([
		Vector3(-ROOF_EAVE_X, RIDGE, 0.0),
		Vector3(ROOF_EAVE_X, RIDGE, 0.0),
		Vector3(ROOF_EAVE_X, ROOF_EAVE_Y, ROOF_EAVE_Z),
		Vector3(-ROOF_EAVE_X, ROOF_EAVE_Y, ROOF_EAVE_Z),
	], ROOF_THICK)
	_slab4([
		Vector3(ROOF_EAVE_X, RIDGE, 0.0),
		Vector3(-ROOF_EAVE_X, RIDGE, 0.0),
		Vector3(-ROOF_EAVE_X, ROOF_EAVE_Y, -ROOF_EAVE_Z),
		Vector3(ROOF_EAVE_X, ROOF_EAVE_Y, -ROOF_EAVE_Z),
	], ROOF_THICK)

	# --- 3 Dormer bay depan (blockout) ---
	for xc in BAY_CENTERS:
		_dormer_bay_phase3(xc)

	# --- Cerobong keluar dari lereng atap sisi kanan ---
	_surf("stone")
	_pbox(Vector3(CHIM_X0, H2 - 0.2, CHIM_Z0), Vector3(CHIM_X1, CHIM_TOP, CHIM_Z1))
	_pbox(Vector3(CHIM_X0 - 0.10, CHIM_TOP - 0.28, CHIM_Z0 - 0.10),
		Vector3(CHIM_X1 + 0.10, CHIM_TOP, CHIM_Z1 + 0.10))

	# --- Interior L1: Perapian, Tangga, Gudang, Sekat KM medieval ---
	# Perapian batu (blok polos di dinding kanan, cerobong terhubung ke atas)
	_pbox(Vector3(HEARTH_X0, FLOOR_Y, HEARTH_Z0), Vector3(HEARTH_X1, FLOOR_Y + 0.22, HEARTH_Z1))
	_pbox(Vector3(HEARTH_X0 + 0.25, FLOOR_Y + 0.22, HEARTH_Z0 + 0.05), Vector3(HEARTH_X1, 2.00, HEARTH_Z0 + 0.45))
	_pbox(Vector3(HEARTH_X0 + 0.25, FLOOR_Y + 0.22, HEARTH_Z1 - 0.45), Vector3(HEARTH_X1, 2.00, HEARTH_Z1 - 0.05))
	_pbox(Vector3(HEARTH_X0 + 0.25, 1.80, HEARTH_Z0 + 0.05), Vector3(HEARTH_X1, 2.18, HEARTH_Z1 - 0.05))
	_pbox(Vector3(HEARTH_X0 + 0.55, 2.18, HEARTH_Z0 + 0.25), Vector3(HEARTH_X1, H1, HEARTH_Z1 - 0.25))

	# Tangga bentuk L (L1 -> L2)
	_surf("wood")
	var total_n := float(STAIR_F1_N + STAIR_F2_N)
	var rise := (FLOOR2_Y - FLOOR_Y) / total_n
	# Flight 1: dari Selatan (z = STAIR_F1_Z_START, menghadap bar) naik ke Utara (z = STAIR_Z1)
	for i in STAIR_F1_N:
		var z_front := STAIR_F1_Z_START - i * STAIR_TREAD
		var z_back := z_front - STAIR_TREAD - 0.01
		var top := FLOOR_Y + (i + 1) * rise
		var bot := maxf(FLOOR_Y, top - rise - 0.14)
		_pbox(Vector3(STAIR_F1_X0, bot, z_back), Vector3(STAIR_F1_X1, top, z_front))
	# Landing di sudut Barat-Laut (solid sampai lantai agar kokoh)
	_pbox(Vector3(STAIR_F1_X0, STAIR_LANDING_Y - 0.22, STAIR_Z0),
		Vector3(STAIR_F1_X1, STAIR_LANDING_Y, STAIR_Z1))
	# Tiang penopang sudut landing di lantai dasar
	_surf("timber")
	_pbox(Vector3(STAIR_F1_X1 - 0.18, FLOOR_Y, STAIR_Z1 - 0.18),
		Vector3(STAIR_F1_X1, STAIR_LANDING_Y - 0.22, STAIR_Z1))
	# Flight 2: dari Landing (x = STAIR_F1_X1) belok kanan ke Timur (x = STAIR_F2_X1)
	_surf("wood")
	for i in STAIR_F2_N:
		var x_left := STAIR_F1_X1 + i * STAIR_TREAD
		var x_right := x_left + STAIR_TREAD + 0.01
		var top := STAIR_LANDING_Y + (i + 1) * rise
		var bot := maxf(FLOOR_Y, top - rise - 0.14)
		_pbox(Vector3(x_left, bot, STAIR_Z0), Vector3(x_right, top, STAIR_Z1))
	_surf("plaster")

	# Sekat gudang (menempel di sebelah kiri kamar mandi, berbagi dinding x = BATH_X0)
	_wall("x", GUD_Z1 - 0.16, GUD_Z1, GUD_X0, GUD_X1, FLOOR_Y, H1,
		[[GUD_DOOR_X0, GUD_DOOR_X1, FLOOR_Y, FLOOR_Y + 2.10]])
	_pbox(Vector3(GUD_X0, FLOOR_Y, GUD_Z0), Vector3(GUD_X0 + 0.16, H1, GUD_Z1 - 0.16))

	# Sekat kamar mandi / WC medieval (ruangan kosong dulu; isi tema medieval di Fase 8)
	_wall("x", BATH_Z1 - 0.16, BATH_Z1, BATH_X0, BATH_X1, FLOOR_Y, H1,
		[[6.50, 7.55, FLOOR_Y, FLOOR_Y + 2.10]])
	_pbox(Vector3(BATH_X0, FLOOR_Y, BATH_Z0), Vector3(BATH_X0 + 0.16, H1, BATH_Z1 - 0.16))

	# --- Interior L2 (Opsi A): Lorong panjang + dinding partisi 3 pintu Seamless Portal ---
	var h_holes: Array = []
	for xc in BAY_CENTERS:
		h_holes.append([xc - PORTAL_DOOR_HALF, xc + PORTAL_DOOR_HALF, FLOOR2_Y, FLOOR2_Y + PORTAL_DOOR_H])
	_wall("x", HALL_WALL_Z0, HALL_WALL_Z1, LX0 + T_TIMBER, LX1 - T_TIMBER, FLOOR2_Y, H2, h_holes)

	# Pagar pembatas lubang tangga bentuk L di L2 (ujung Timur x = STAIR_F2_X1 terbuka sebagai keluar)
	_surf("wood")
	if BUILD_PHASE <= 3:
		var rail_h := 0.95
		var rail_t := 0.10
		# Sisi Utara (belakang landing & Flight 2)
		_pbox(Vector3(STAIR_F1_X0, FLOOR2_Y, STAIR_Z0 - rail_t * 0.5),
			Vector3(STAIR_F2_X1, FLOOR2_Y + rail_h, STAIR_Z0 + rail_t * 0.5))
		# Sisi Selatan Flight 2
		_pbox(Vector3(STAIR_F1_X1, FLOOR2_Y, STAIR_Z1 - rail_t * 0.5),
			Vector3(STAIR_F2_X1, FLOOR2_Y + rail_h, STAIR_Z1 + rail_t * 0.5))
		# Sisi Timur lubang Flight 1
		_pbox(Vector3(STAIR_F1_X1 - rail_t * 0.5, FLOOR2_Y, STAIR_Z1),
			Vector3(STAIR_F1_X1 + rail_t * 0.5, FLOOR2_Y + rail_h, STAIR_CUT1_Z))
		# Sisi Selatan lubang Flight 1
		_pbox(Vector3(STAIR_F1_X0, FLOOR2_Y, STAIR_CUT1_Z - rail_t * 0.5),
			Vector3(STAIR_F1_X1, FLOOR2_Y + rail_h, STAIR_CUT1_Z + rail_t * 0.5))
		# Sisi Barat (landing + lubang Flight 1)
		_pbox(Vector3(STAIR_F1_X0 - rail_t * 0.5, FLOOR2_Y, STAIR_Z0),
			Vector3(STAIR_F1_X0 + rail_t * 0.5, FLOOR2_Y + rail_h, STAIR_CUT1_Z))
	_surf("stone")


func _dormer_bay_phase3(xc: float) -> void:
	var z_back := LZ1 - T_TIMBER
	var z_front := BAY_ZF
	var bw := BAY_BW
	var t := BAY_WALL_T

	# Dinding kiri, kanan, dan depan bay
	_surf("plaster")
	_pbox(Vector3(xc - bw, BAY_YB, z_back), Vector3(xc - bw + t, BAY_YT, z_front))
	_pbox(Vector3(xc + bw - t, BAY_YB, z_back), Vector3(xc + bw, BAY_YT, z_front))
	_wall("x", z_front - t, z_front, xc - bw, xc + bw, BAY_YB, BAY_YT,
		[[xc - 0.78, xc + 0.78, 4.65, 6.20]])

	# Penutup bawah (skirt) agar rongga antara dinding bay dan atap teras tertutup rapat
	_pbox(Vector3(xc - bw, BAY_YB - 0.06, z_back), Vector3(xc + bw, BAY_YB + 0.02, z_front))

	# Segitiga gable depan dormer
	_gable_wall_x(z_front - t, z_front, xc - bw, xc + bw, BAY_YT - 0.02, BAY_YT, BAY_RIDGE - 0.18)

	# Panel kaca tertutup jendela dormer (kedap dari dalam & luar)
	_surf("glass")
	_pbox(Vector3(xc - 0.78, 4.65, z_front - t * 0.5 - 0.03),
		Vector3(xc + 0.78, 6.20, z_front - t * 0.5 + 0.03))

	# Atap cross-gable dormer (dimulai dari dalam lereng atap utama sampai z_front + overhang)
	_surf("roof")
	var z_roof_back := 3.10
	var z_roof_front := z_front + BAY_EAVE_OVR_Z
	var ex := bw + BAY_EAVE_OVR_X
	var ey := BAY_YT - 0.14
	_slab4([
		Vector3(xc, BAY_RIDGE, z_roof_back),
		Vector3(xc, BAY_RIDGE, z_roof_front),
		Vector3(xc - ex, ey, z_roof_front),
		Vector3(xc - ex, ey, z_roof_back),
	], 0.18)
	_slab4([
		Vector3(xc, BAY_RIDGE, z_roof_front),
		Vector3(xc, BAY_RIDGE, z_roof_back),
		Vector3(xc + ex, ey, z_roof_back),
		Vector3(xc + ex, ey, z_roof_front),
	], 0.18)


# ============================================================
# FASE 4: MESH SEKUNDER POLOS (pembentuk siluet, tanpa tekstur/props)
# ============================================================
func _build_secondary_phase4() -> void:
	_surf("timber")

	# 1. Knee brace melengkung di teras depan (antar tiang & samping ke dinding)
	for i in POST_XS.size():
		var px: float = POST_XS[i]
		# Alas batu tiang teras
		_surf("stone")
		_pbox(Vector3(px - 0.25, TERR_FLOOR_Y, POST_Z - 0.25),
			Vector3(px + 0.25, TERR_FLOOR_Y + 0.36, POST_Z + 0.25))
		_surf("timber")
		if i > 0:
			_curved_brace_xy(px, -1.0, 1.85, POST_TOP_Y, POST_Z, 0.72, 6)
		if i < POST_XS.size() - 1:
			_curved_brace_xy(px, 1.0, 1.85, POST_TOP_Y, POST_Z, 0.72, 6)
	# Knee brace samping teras (sejajar sumbu Z) + balok samping teras + rafter tails teras
	for px in [POST_XS[0], POST_XS[POST_XS.size() - 1]]:
		# Balok penghubung samping dari dinding L1 ke tiang teras terluar
		_pbox(Vector3(px - 0.14, POST_TOP_Y, Z1), Vector3(px + 0.14, POST_TOP_Y + 0.22, POST_Z))
		_curved_brace_zy(px, -1.0, 1.95, POST_TOP_Y + 0.04, POST_Z, 0.80, 6)
		_curved_brace_zy(px, 1.0, 1.95, POST_TOP_Y + 0.04, Z1 + 0.04, 0.80, 6)
	# Rafter tails di bawah cucuran atap teras depan
	var prx := TERR_X0 + 0.65
	while prx <= TERR_X1 - 0.60:
		_beam_between(Vector3(prx, PORCH_ROOF_Y_FRONT - 0.08, POST_Z - 0.20),
			Vector3(prx, PORCH_ROOF_Y_FRONT - 0.22, TERR_Z1 + 0.06), 0.10, 0.09)
		prx += 1.45
	# Braket/penyangga kayu kanopi pintu belakang
	for bx_can in [BACK_DOOR_X0 - 0.35, BACK_DOOR_X1 + 0.35]:
		_curved_brace_zy(bx_can, -1.0, 2.05, 2.52, Z0 - 0.04, 0.82, 5)

	# 2. Sabuk kayu atas/bawah L2 (framing horizontal)
	for y_band in [H1 - 0.04, H2 - 0.10]:
		_pbox(Vector3(LX0 - 0.06, y_band, LZ1 - 0.04), Vector3(LX1 + 0.06, y_band + 0.18, LZ1 + 0.08))
		_pbox(Vector3(LX0 - 0.06, y_band, LZ0 - 0.08), Vector3(LX1 + 0.06, y_band + 0.18, LZ0 + 0.04))
		_pbox(Vector3(LX0 - 0.08, y_band, LZ0), Vector3(LX0 + 0.04, y_band + 0.18, LZ1))
		_pbox(Vector3(LX1 - 0.04, y_band, LZ0), Vector3(LX1 + 0.08, y_band + 0.18, LZ1))

	# 3. Corbel / joist ends berderet di bawah overhang L2
	var cx := -11.6
	while cx <= 11.6:
		_pbox(Vector3(cx - 0.07, H1 - 0.20, Z1 - 0.05), Vector3(cx + 0.07, H1 - 0.02, LZ1 + 0.14))
		_pbox(Vector3(cx - 0.07, H1 - 0.20, LZ0 - 0.14), Vector3(cx + 0.07, H1 - 0.02, Z0 + 0.05))
		cx += 1.45
	var cz := -7.2
	while cz <= 7.2:
		_pbox(Vector3(LX0 - 0.14, H1 - 0.20, cz - 0.07), Vector3(X0 + 0.05, H1 - 0.02, cz + 0.07))
		_pbox(Vector3(X1 - 0.05, H1 - 0.20, cz - 0.07), Vector3(LX1 + 0.14, H1 - 0.02, cz + 0.07))
		cz += 1.45

	# Knee brace sudut besar di bawah overhang samping (tampak kiri & kanan gambar 2 & 5)
	for sx in [LX0 + 0.06, LX1 - 0.06]:
		var sdir := -1.0 if sx < 0.0 else 1.0
		for sz in [Z0 + 0.18, Z1 - 0.18]:
			_curved_brace_xy(sx - sdir * OVERHANG, sdir, H1 - 0.92, H1 - 0.04, sz, OVERHANG, 5)

	# 4. Kolom & diagonal bracing half-timbered L2 depan, belakang, samping
	for x in [-12.34, -9.75, -5.45, -2.15, 2.15, 5.45, 9.75, 12.34]:
		_pbox(Vector3(x - 0.09, H1, LZ1 - 0.04), Vector3(x + 0.09, H2, LZ1 + 0.09))
	_beam_between(Vector3(-12.2, H1 + 0.16, LZ1 + 0.05), Vector3(-9.8, H2 - 0.16, LZ1 + 0.05), 0.11, 0.08)
	_beam_between(Vector3(-5.35, H1 + 0.16, LZ1 + 0.05), Vector3(-3.80, H2 - 0.16, LZ1 + 0.05), 0.11, 0.08)
	_beam_between(Vector3(-3.80, H2 - 0.16, LZ1 + 0.05), Vector3(-2.25, H1 + 0.16, LZ1 + 0.05), 0.11, 0.08)
	_beam_between(Vector3(2.25, H1 + 0.16, LZ1 + 0.05), Vector3(3.80, H2 - 0.16, LZ1 + 0.05), 0.11, 0.08)
	_beam_between(Vector3(3.80, H2 - 0.16, LZ1 + 0.05), Vector3(5.35, H1 + 0.16, LZ1 + 0.05), 0.11, 0.08)
	_beam_between(Vector3(9.8, H2 - 0.16, LZ1 + 0.05), Vector3(12.2, H1 + 0.16, LZ1 + 0.05), 0.11, 0.08)

	# Belakang L2
	for x in [-12.34, -8.5, -6.3, -2.5, 0.0, 2.5, 6.3, 8.5, 12.34]:
		_pbox(Vector3(x - 0.09, H1, LZ0 - 0.09), Vector3(x + 0.09, H2, LZ0 + 0.04))
	_beam_between(Vector3(-6.2, H1 + 0.16, LZ0 - 0.05), Vector3(-2.6, H2 - 0.16, LZ0 - 0.05), 0.11, 0.08)
	_beam_between(Vector3(-2.4, H2 - 0.16, LZ0 - 0.05), Vector3(-0.1, H1 + 0.16, LZ0 - 0.05), 0.11, 0.08)
	_beam_between(Vector3(0.1, H1 + 0.16, LZ0 - 0.05), Vector3(2.4, H2 - 0.16, LZ0 - 0.05), 0.11, 0.08)
	_beam_between(Vector3(2.6, H2 - 0.16, LZ0 - 0.05), Vector3(6.2, H1 + 0.16, LZ0 - 0.05), 0.11, 0.08)

	# Samping kiri & kanan + gable truss
	for sx in [LX0 - 0.05, LX1 + 0.05]:
		for z in [-8.34, -4.8, -2.6, 1.0, 3.2, 8.34]:
			_pbox(Vector3(sx - 0.06, H1, z - 0.09), Vector3(sx + 0.06, H2, z + 0.09))
		_pbox(Vector3(sx - 0.06, H2, -0.09), Vector3(sx + 0.06, RIDGE - ROOF_THICK, 0.09))
		_beam_between(Vector3(sx, H2 + 0.1, -4.6), Vector3(sx, RIDGE - ROOF_THICK - 0.1, 0.0), 0.12, 0.10)
		_beam_between(Vector3(sx, H2 + 0.1, 4.6), Vector3(sx, RIDGE - ROOF_THICK - 0.1, 0.0), 0.12, 0.10)
		_beam_between(Vector3(sx, H2 + 2.1, -4.2), Vector3(sx, H2 + 2.1, 4.2), 0.10, 0.10)

	# 5. Bargeboard atap utama & ridge cap terakota
	for sx in [-ROOF_EAVE_X, ROOF_EAVE_X]:
		_beam_between(Vector3(sx, ROOF_EAVE_Y - 0.10, ROOF_EAVE_Z), Vector3(sx, RIDGE - 0.08, 0.0), 0.24, 0.12)
		_beam_between(Vector3(sx, ROOF_EAVE_Y - 0.10, -ROOF_EAVE_Z), Vector3(sx, RIDGE - 0.08, 0.0), 0.24, 0.12)
	_surf("ridge")
	_pbox(Vector3(-ROOF_EAVE_X - 0.04, RIDGE - 0.06, -0.22),
		Vector3(ROOF_EAVE_X + 0.04, RIDGE + 0.16, 0.22))
	_surf("timber")

	# 6. Dormer bay framing, gable truss, bargeboard, ridge cap, shutter & flower box kosong
	for xc in BAY_CENTERS:
		var zf := BAY_ZF
		var ex := BAY_BW + BAY_EAVE_OVR_X
		var z_rf := zf + BAY_EAVE_OVR_Z
		var ey := BAY_YT - 0.14
		# Tiang sudut & sabuk horizontal dormer bay
		_pbox(Vector3(xc - BAY_BW - 0.04, BAY_YB, zf - 0.12), Vector3(xc - BAY_BW + 0.14, BAY_YT, zf + 0.08))
		_pbox(Vector3(xc + BAY_BW - 0.14, BAY_YB, zf - 0.12), Vector3(xc + BAY_BW + 0.04, BAY_YT, zf + 0.08))
		_pbox(Vector3(xc - BAY_BW - 0.04, BAY_YT - 0.10, zf - 0.04), Vector3(xc + BAY_BW + 0.04, BAY_YT + 0.08, zf + 0.08))
		# Truss segitiga dormer + balok melintang (collar beam)
		_pbox(Vector3(xc - 0.07, BAY_YT, zf - 0.04), Vector3(xc + 0.07, BAY_RIDGE - 0.18, zf + 0.08))
		_beam_between(Vector3(xc - BAY_BW + 0.12, BAY_YT, zf + 0.04), Vector3(xc, BAY_RIDGE - 0.20, zf + 0.04), 0.10, 0.08)
		_beam_between(Vector3(xc + BAY_BW - 0.12, BAY_YT, zf + 0.04), Vector3(xc, BAY_RIDGE - 0.20, zf + 0.04), 0.10, 0.08)
		_beam_between(Vector3(xc - BAY_BW + 0.65, BAY_YT + 0.85, zf + 0.04), Vector3(xc + BAY_BW - 0.65, BAY_YT + 0.85, zf + 0.04), 0.09, 0.08)
		# Bargeboard & ridge cap dormer
		_beam_between(Vector3(xc - ex, ey - 0.08, z_rf), Vector3(xc, BAY_RIDGE - 0.08, z_rf), 0.18, 0.12)
		_beam_between(Vector3(xc + ex, ey - 0.08, z_rf), Vector3(xc, BAY_RIDGE - 0.08, z_rf), 0.18, 0.12)
		_surf("ridge")
		_pbox(Vector3(xc - 0.13, BAY_RIDGE - 0.04, 3.10), Vector3(xc + 0.13, BAY_RIDGE + 0.14, z_rf + 0.05))
		_surf("timber")
		# Shutter & flower box kosong
		_window_trim_l2("x", xc - 0.78, xc + 0.78, 4.65, 6.20, zf, 1.0)

	for w in L2_BACK_WINS:
		_window_trim_l2("x", w[0], w[1], L2_WIN_Y0, L2_WIN_Y1, LZ0, -1.0)
	for w in L2_LEFT_WINS:
		_window_trim_l2("z", w[0], w[1], L2_WIN_Y0, L2_WIN_Y1, LX0, -1.0)
	for w in L2_RIGHT_WINS:
		_window_trim_l2("z", w[0], w[1], L2_WIN_Y0, L2_WIN_Y1, LX1, 1.0)

	# 7. Rafter tails bawah cucuran atap belakang & depan (di luar area dormer)
	var rx := -12.4
	while rx <= 12.4:
		var in_bay := false
		for xc in BAY_CENTERS:
			if absf(rx - xc) <= BAY_BW + 0.30:
				in_bay = true
				break
		if not in_bay:
			_beam_between(Vector3(rx, _roof_y_top(LZ1) - 0.22, LZ1),
				Vector3(rx, ROOF_EAVE_Y - 0.14, ROOF_EAVE_Z + 0.10), 0.10, 0.12)
		_beam_between(Vector3(rx, _roof_y_top(LZ1) - 0.22, -LZ1),
			Vector3(rx, ROOF_EAVE_Y - 0.14, -ROOF_EAVE_Z - 0.10), 0.10, 0.12)
		rx += 1.45

	# 8. Quoin sudut batu L1 & bingkai jendela L1 + voussoir lengkung pintu depan
	_surf("stone")
	for corner in [[X0, Z0, 1, 1], [X0, Z1, 1, -1], [X1, Z0, -1, 1], [X1, Z1, -1, -1]]:
		for i in 5:
			var qy := 0.16 + i * 0.65
			var lx_q := 0.65 if i % 2 == 0 else 0.45
			var lz_q := 0.45 if i % 2 == 0 else 0.65
			_quoin(corner[0], corner[1], corner[2], corner[3], qy, qy + 0.50, lx_q, lz_q)

	for w in L1_FRONT_WINS:
		_window_frame_l1("x", w[0], w[1], L1_WIN_Y0, L1_WIN_Y1, Z1, 1.0)
	for w in L1_BACK_WINS:
		_window_frame_l1("x", w[0], w[1], L1_WIN_Y0, L1_WIN_Y1, Z0, -1.0)
	for w in L1_LEFT_WINS:
		_window_frame_l1("z", w[0], w[1], L1_WIN_Y0, L1_WIN_Y1, X0, -1.0)
	for w in L1_RIGHT_WINS:
		_window_frame_l1("z", w[0], w[1], L1_WIN_Y0, L1_WIN_Y1, X1, 1.0)

	# Plinth batu rendah keliling L1 (menempel di dasar dinding agar kokoh)
	_pbox(Vector3(X0 - 0.08, 0.0, Z1), Vector3(-FRONT_DOOR_HALF - 0.22, 0.46, Z1 + 0.09))
	_pbox(Vector3(FRONT_DOOR_HALF + 0.22, 0.0, Z1), Vector3(X1 + 0.08, 0.46, Z1 + 0.09))
	_pbox(Vector3(X0 - 0.08, 0.0, Z0 - 0.09), Vector3(BACK_DOOR_X0 - 0.18, 0.46, Z0))
	_pbox(Vector3(BACK_DOOR_X1 + 0.18, 0.0, Z0 - 0.09), Vector3(X1 + 0.08, 0.46, Z0))
	_pbox(Vector3(X0 - 0.09, 0.0, Z0), Vector3(X0, 0.46, Z1))
	_pbox(Vector3(X1, 0.0, Z0), Vector3(X1 + 0.09, 0.46, Z1))

	# Tiang batu pengapit & voussoir lengkung pintu depan
	_pbox(Vector3(-FRONT_DOOR_HALF - 0.22, FLOOR_Y, Z1 - 0.04), Vector3(-FRONT_DOOR_HALF, FRONT_DOOR_SPRING_Y, Z1 + 0.10))
	_pbox(Vector3(FRONT_DOOR_HALF, FLOOR_Y, Z1 - 0.04), Vector3(FRONT_DOOR_HALF + 0.22, FRONT_DOOR_SPRING_Y, Z1 + 0.10))
	for i in 9:
		var ang := deg_to_rad(10.0 + i * 20.0)
		var c := Vector3(cos(ang) * (FRONT_DOOR_HALF + 0.14),
			FRONT_DOOR_SPRING_Y + sin(ang) * (FRONT_DOOR_HALF + 0.14), Z1 + 0.04)
		_obbox(c, Vector3(0.32, 0.28, 0.18), Vector3(0, 0, rad_to_deg(ang)))

	# Kusen batu pintu belakang melengkung
	_pbox(Vector3(BACK_DOOR_X0 - 0.18, FLOOR_Y, Z0 - 0.09), Vector3(BACK_DOOR_X0, 1.85, Z0 + 0.04))
	_pbox(Vector3(BACK_DOOR_X1, FLOOR_Y, Z0 - 0.09), Vector3(BACK_DOOR_X1 + 0.18, 1.85, Z0 + 0.04))
	var bdcx := (BACK_DOOR_X0 + BACK_DOOR_X1) * 0.5
	var bdr := (BACK_DOOR_X1 - BACK_DOOR_X0) * 0.5 + 0.11
	for i in 7:
		var ang := deg_to_rad(12.0 + i * 26.0)
		var c := Vector3(bdcx + cos(ang) * bdr, 1.85 + sin(ang) * bdr, Z0 - 0.04)
		_obbox(c, Vector3(0.28, 0.24, 0.16), Vector3(0, 0, rad_to_deg(ang)))

	# 9. Kusen pintu portal L2, pintu gudang & kamar mandi L1, balustrade tangga bentuk L, & balok plafon L1
	_surf("wood")
	for d in [[GUD_DOOR_X0, GUD_DOOR_X1, GUD_Z1], [6.50, 7.55, BATH_Z1]]:
		_pbox(Vector3(d[0] - 0.10, FLOOR_Y, d[2] - 0.19), Vector3(d[0], FLOOR_Y + 2.10, d[2] + 0.03))
		_pbox(Vector3(d[1], FLOOR_Y, d[2] - 0.19), Vector3(d[1] + 0.10, FLOOR_Y + 2.10, d[2] + 0.03))
		_pbox(Vector3(d[0] - 0.12, FLOOR_Y + 2.10, d[2] - 0.21), Vector3(d[1] + 0.12, FLOOR_Y + 2.24, d[2] + 0.05))
	for xc in BAY_CENTERS:
		_pbox(Vector3(xc - PORTAL_DOOR_HALF - 0.12, FLOOR2_Y, HALL_WALL_Z0 - 0.04),
			Vector3(xc - PORTAL_DOOR_HALF, FLOOR2_Y + PORTAL_DOOR_H, HALL_WALL_Z1 + 0.04))
		_pbox(Vector3(xc + PORTAL_DOOR_HALF, FLOOR2_Y, HALL_WALL_Z0 - 0.04),
			Vector3(xc + PORTAL_DOOR_HALF + 0.12, FLOOR2_Y + PORTAL_DOOR_H, HALL_WALL_Z1 + 0.04))
		_pbox(Vector3(xc - PORTAL_DOOR_HALF - 0.16, FLOOR2_Y + PORTAL_DOOR_H, HALL_WALL_Z0 - 0.06),
			Vector3(xc + PORTAL_DOOR_HALF + 0.16, FLOOR2_Y + PORTAL_DOOR_H + 0.16, HALL_WALL_Z1 + 0.06))

	# Balustrade (tiang, pegangan, jeruji) lubang tangga bentuk L di L2 (hindari duplikat tiang sudut)
	_balustrade_line(Vector3(STAIR_F1_X0, FLOOR2_Y, STAIR_Z0), Vector3(STAIR_F2_X1, FLOOR2_Y, STAIR_Z0), 0.95, true, true)
	_balustrade_line(Vector3(STAIR_F1_X1, FLOOR2_Y, STAIR_Z1), Vector3(STAIR_F2_X1, FLOOR2_Y, STAIR_Z1), 0.95, true, true)
	_balustrade_line(Vector3(STAIR_F1_X1, FLOOR2_Y, STAIR_Z1), Vector3(STAIR_F1_X1, FLOOR2_Y, STAIR_CUT1_Z), 0.95, false, true)
	_balustrade_line(Vector3(STAIR_F1_X0, FLOOR2_Y, STAIR_CUT1_Z), Vector3(STAIR_F1_X1, FLOOR2_Y, STAIR_CUT1_Z), 0.95, true, false)
	_balustrade_line(Vector3(STAIR_F1_X0, FLOOR2_Y, STAIR_Z0), Vector3(STAIR_F1_X0, FLOOR2_Y, STAIR_CUT1_Z), 0.95, false, false)

	# Handrail & stringer miring tangga L1 -> L2
	var f1_rail_x := STAIR_F1_X1 - 0.08
	_beam_between(Vector3(f1_rail_x, FLOOR_Y + 0.05, STAIR_F1_Z_START),
		Vector3(f1_rail_x, STAIR_LANDING_Y - 0.04, STAIR_Z1), 0.24, 0.10)
	_beam_between(Vector3(f1_rail_x, FLOOR_Y + 0.95, STAIR_F1_Z_START),
		Vector3(f1_rail_x, STAIR_LANDING_Y + 0.92, STAIR_Z1), 0.08, 0.10)
	_pbox(Vector3(f1_rail_x - 0.08, FLOOR_Y, STAIR_F1_Z_START - 0.08),
		Vector3(f1_rail_x + 0.08, FLOOR_Y + 1.15, STAIR_F1_Z_START + 0.08))
	_pbox(Vector3(f1_rail_x - 0.08, STAIR_LANDING_Y, STAIR_Z1 - 0.08),
		Vector3(f1_rail_x + 0.08, STAIR_LANDING_Y + 1.10, STAIR_Z1 + 0.08))

	var f2_rail_z := STAIR_Z1 - 0.08
	_beam_between(Vector3(STAIR_F1_X1, STAIR_LANDING_Y + 0.05, f2_rail_z),
		Vector3(STAIR_F2_X1, FLOOR2_Y - 0.04, f2_rail_z), 0.24, 0.10)
	_beam_between(Vector3(STAIR_F1_X1, STAIR_LANDING_Y + 0.92, f2_rail_z),
		Vector3(STAIR_F2_X1, FLOOR2_Y + 0.92, f2_rail_z), 0.08, 0.10)
	_pbox(Vector3(STAIR_F2_X1 - 0.08, FLOOR2_Y, f2_rail_z - 0.08),
		Vector3(STAIR_F2_X1 + 0.08, FLOOR2_Y + 1.12, f2_rail_z + 0.08))

	# Balok plafon struktural L1 (menghindari lubang tangga bentuk L)
	_surf("timber")
	var bx := -10.5
	while bx <= 10.5:
		if bx > STAIR_F1_X0 and bx < STAIR_F1_X1:
			_pbox(Vector3(bx - 0.09, H1 - 0.24, STAIR_CUT1_Z), Vector3(bx + 0.09, H1, Z1 - T_BATU))
		elif bx >= STAIR_F1_X1 and bx < STAIR_F2_X1:
			_pbox(Vector3(bx - 0.09, H1 - 0.24, STAIR_Z1), Vector3(bx + 0.09, H1, Z1 - T_BATU))
		else:
			_pbox(Vector3(bx - 0.09, H1 - 0.24, Z0 + T_BATU), Vector3(bx + 0.09, H1, Z1 - T_BATU))
		bx += 1.50


# ============================================================
# NODE TERPISAH: Pintu Portal L2 (Seamless Portal ready)
# ============================================================
func _add_portal_doors(root: Node) -> void:
	var group := Node3D.new()
	group.name = "PortalDoors"
	root.add_child(group)
	group.owner = root

	for i in BAY_CENTERS.size():
		var xc: float = BAY_CENTERS[i]
		var door_mi := MeshInstance3D.new()
		door_mi.name = "PortalDoor_%d" % (i + 1)
		var bm := BoxMesh.new()
		bm.size = Vector3(PORTAL_DOOR_HALF * 2.0, PORTAL_DOOR_H, 0.08)
		bm.material = _mats["Mat_Wood_Warm"] if BUILD_PHASE >= 6 and _mats.has("Mat_Wood_Warm") else _get_clay_mat("Clay_PortalDoor")
		door_mi.mesh = bm
		door_mi.position = Vector3(xc, FLOOR2_Y + PORTAL_DOOR_H * 0.5, (HALL_WALL_Z0 + HALL_WALL_Z1) * 0.5)
		group.add_child(door_mi)
		door_mi.owner = root

		var anchor := Marker3D.new()
		anchor.name = "PortalAnchor_%d" % (i + 1)
		anchor.position = Vector3(xc, FLOOR2_Y, HALL_WALL_Z0 - 0.25)
		group.add_child(anchor)
		anchor.owner = root


func _add_interior_lights(root: Node) -> void:
	var lights := Node3D.new()
	lights.name = "InteriorLights"
	root.add_child(lights)
	lights.owner = root
	for lp in [
		["Light_Lobby_West", Vector3(-4.0, 3.0, 2.0), 14.0, 1.4],
		["Light_Lobby_East", Vector3(5.0, 3.0, 1.2), 14.0, 1.3],
		["Light_Hallway_L2", Vector3(0.0, 6.1, -5.6), 16.0, 1.5],
	]:
		var om := OmniLight3D.new()
		om.name = lp[0]
		om.position = lp[1]
		om.omni_range = lp[2]
		om.light_energy = lp[3]
		om.light_color = Color(1.0, 0.80, 0.52)
		om.shadow_enabled = false
		lights.add_child(om)
		om.owner = root


func _add_ref_ground(root: Node) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "RefGround_HapusSaatIntegrasi"
	var bm := BoxMesh.new()
	bm.size = Vector3(PLOT_X1 - PLOT_X0, 0.16, PLOT_Z1 - PLOT_Z0)
	bm.material = _get_clay_mat("Clay_Ground")
	mi.mesh = bm
	mi.position = Vector3((PLOT_X0 + PLOT_X1) * 0.5, -0.08, (PLOT_Z0 + PLOT_Z1) * 0.5)
	root.add_child(mi)
	mi.owner = root


# ============================================================
# COLLISION DASAR
# ============================================================
func _add_collision(root: Node) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	root.add_child(body)
	body.owner = root

	# Lantai L1 & teras
	_add_box_col(body, "FloorL1", Vector3(24.0, 0.4, 16.0), Vector3(0.0, FLOOR_Y - 0.2, 0.0))
	_add_box_col(body, "FloorPorch", Vector3(TERR_X1 - TERR_X0, 0.24, TERR_Z1 - Z1),
		Vector3((TERR_X0 + TERR_X1) * 0.5, TERR_FLOOR_Y - 0.12, (Z1 + TERR_Z1) * 0.5))

	# Lantai L2 (presisi sesuai lubang tangga bentuk L)
	_add_box_col(body, "FloorL2_North", Vector3(LX1 - LX0, 0.20, STAIR_Z0 - LZ0),
		Vector3((LX0 + LX1) * 0.5, FLOOR2_Y - 0.10, (STAIR_Z0 + LZ0) * 0.5))
	_add_box_col(body, "FloorL2_East", Vector3(LX1 - STAIR_F2_X1, 0.20, STAIR_Z1 - STAIR_Z0),
		Vector3((STAIR_F2_X1 + LX1) * 0.5, FLOOR2_Y - 0.10, (STAIR_Z0 + STAIR_Z1) * 0.5))
	_add_box_col(body, "FloorL2_West", Vector3(STAIR_F1_X0 - LX0, 0.20, STAIR_CUT1_Z - STAIR_Z0),
		Vector3((LX0 + STAIR_F1_X0) * 0.5, FLOOR2_Y - 0.10, (STAIR_Z0 + STAIR_CUT1_Z) * 0.5))
	_add_box_col(body, "FloorL2_Mid", Vector3(LX1 - STAIR_F1_X1, 0.20, STAIR_CUT1_Z - STAIR_Z1),
		Vector3((STAIR_F1_X1 + LX1) * 0.5, FLOOR2_Y - 0.10, (STAIR_Z1 + STAIR_CUT1_Z) * 0.5))
	_add_box_col(body, "FloorL2_Front", Vector3(LX1 - LX0, 0.20, LZ1 - STAIR_CUT1_Z),
		Vector3((LX0 + LX1) * 0.5, FLOOR2_Y - 0.10, (LZ1 + STAIR_CUT1_Z) * 0.5))

	# Ramp tangga bentuk L: Flight 1 (-Z) + Landing datar + Flight 2 (+X)
	var f1_dz := STAIR_F1_Z_START - STAIR_Z1
	var f1_dy := STAIR_LANDING_Y - FLOOR_Y
	var f1_len := sqrt(f1_dz * f1_dz + f1_dy * f1_dy)
	var cs1 := CollisionShape3D.new()
	cs1.name = "StairRamp_1"
	var sh1 := BoxShape3D.new()
	sh1.size = Vector3(STAIR_W, 0.18, f1_len)
	cs1.shape = sh1
	cs1.position = Vector3((STAIR_F1_X0 + STAIR_F1_X1) * 0.5,
		(FLOOR_Y + STAIR_LANDING_Y) * 0.5 - 0.06, (STAIR_F1_Z_START + STAIR_Z1) * 0.5)
	cs1.rotation = Vector3(atan2(f1_dy, f1_dz), 0.0, 0.0)
	body.add_child(cs1)
	cs1.owner = root

	_add_box_col(body, "StairLanding", Vector3(STAIR_W, 0.22, STAIR_W),
		Vector3((STAIR_F1_X0 + STAIR_F1_X1) * 0.5, STAIR_LANDING_Y - 0.11, (STAIR_Z0 + STAIR_Z1) * 0.5))

	var f2_dx := STAIR_F2_X1 - STAIR_F1_X1
	var f2_dy := FLOOR2_Y - STAIR_LANDING_Y
	var f2_len := sqrt(f2_dx * f2_dx + f2_dy * f2_dy)
	var cs2 := CollisionShape3D.new()
	cs2.name = "StairRamp_2"
	var sh2 := BoxShape3D.new()
	sh2.size = Vector3(f2_len, 0.18, STAIR_W)
	cs2.shape = sh2
	cs2.position = Vector3((STAIR_F1_X1 + STAIR_F2_X1) * 0.5,
		(STAIR_LANDING_Y + FLOOR2_Y) * 0.5 - 0.06, (STAIR_Z0 + STAIR_Z1) * 0.5)
	cs2.rotation = Vector3(0.0, 0.0, atan2(f2_dy, f2_dx))
	body.add_child(cs2)
	cs2.owner = root


func _add_box_col(body: StaticBody3D, nm: String, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.name = nm
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)
	cs.owner = body.get_parent()


# ============================================================
# PREVIEW CAMERAS (cek siluet 360° + interior lobi & lorong L2)
# ============================================================
func _add_preview_cameras(root: Node) -> void:
	var pv := Node3D.new()
	pv.name = "Preview"
	root.add_child(pv)
	pv.owner = root

	var env := Environment.new()
	if BUILD_PHASE >= 6:
		# Pencahayaan langit menyamakan scene game asli (Greenhollow.tscn.tscn)
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.35, 0.55, 0.85)
		sky_mat.sky_horizon_color = Color(0.75, 0.82, 0.90)
		sky_mat.ground_bottom_color = Color(0.25, 0.30, 0.28)
		sky_mat.ground_horizon_color = Color(0.55, 0.60, 0.62)
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_color = Color(0.70, 0.75, 0.85)
		env.ambient_light_energy = 0.65
	else:
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.82, 0.84, 0.87)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.86, 0.86, 0.88)
		env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.name = "PreviewEnv"
	we.environment = env
	pv.add_child(we)
	we.owner = root

	var sun := DirectionalLight3D.new()
	sun.name = "PreviewSun"
	sun.rotation_degrees = Vector3(-42, -35, 0)
	sun.light_color = Color(1.0, 0.97, 0.90) if BUILD_PHASE >= 6 else Color(1.0, 1.0, 1.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	pv.add_child(sun)
	sun.owner = root

	if BUILD_PHASE >= 6:
		# Lampu bantu interior sementara agar warna/normal interior L1 & L2 mudah dievaluasi
		for lp in [
			["Preview_IntLight_L1_A", Vector3(-3.0, 3.0, 2.0), 14.0, 1.6],
			["Preview_IntLight_L1_B", Vector3(5.0, 3.0, 1.0), 14.0, 1.4],
			["Preview_IntLight_L2_Hall", Vector3(0.0, 6.1, -5.6), 16.0, 1.6],
		]:
			var om := OmniLight3D.new()
			om.name = lp[0]
			om.position = lp[1]
			om.omni_range = lp[2]
			om.light_energy = lp[3]
			om.light_color = Color(1.0, 0.82, 0.56)
			pv.add_child(om)
			om.owner = root

	_add_cam(pv, "Cam_3Q", Vector3(20.0, 13.0, 26.0), Vector3(0.0, 4.6, 1.0), 50.0, true)
	_add_cam(pv, "Cam_Front", Vector3(0.0, 5.2, 34.0), Vector3(0.0, 5.2, 0.0), 40.0, false)
	_add_cam(pv, "Cam_Back", Vector3(0.0, 5.2, -34.0), Vector3(0.0, 5.2, 0.0), 40.0, false)
	_add_cam(pv, "Cam_Left", Vector3(-32.0, 5.2, 0.0), Vector3(0.0, 5.2, 0.0), 40.0, false)
	_add_cam(pv, "Cam_Right", Vector3(32.0, 5.2, 0.0), Vector3(0.0, 5.2, 0.0), 40.0, false)
	_add_cam(pv, "Cam_Top", Vector3(0.0, 38.0, 0.01), Vector3(0.0, 0.0, 0.0), 45.0, false)
	_add_cam(pv, "Cam_Lobby_L1", Vector3(-4.0, 2.0, 2.8), Vector3(-9.5, 1.85, -5.5), 68.0, false)
	_add_cam(pv, "Cam_Hallway_L2", Vector3(-4.5, FLOOR2_Y + 1.65, -5.2), Vector3(3.0, FLOOR2_Y + 1.35, -3.1), 68.0, false)


func _add_cam(parent: Node, nm: String, pos: Vector3, target: Vector3, fov: float, is_current: bool) -> void:
	var cam := Camera3D.new()
	cam.name = nm
	cam.fov = fov
	cam.near = 0.1
	cam.far = 250.0
	var up := Vector3.BACK if absf((target - pos).normalized().dot(Vector3.UP)) > 0.99 else Vector3.UP
	cam.transform = Transform3D(Basis.IDENTITY, pos).looking_at(target, up)
	cam.current = is_current
	parent.add_child(cam)
	cam.owner = parent.get_parent()


# ============================================================
# HELPER GEOMETRI SEKUNDER
# ============================================================
func _roof_y_top(z_abs: float) -> float:
	return RIDGE - (absf(z_abs) / ROOF_EAVE_Z) * (RIDGE - ROOF_EAVE_Y)


func _window_frame_l1(axis: String, u0: float, u1: float, y0: float, y1: float, wall_out: float, out_dir: float) -> void:
	var a := wall_out
	var b := wall_out + out_dir * 0.14
	var lo := minf(a, b)
	var hi := maxf(a, b)
	if axis == "x":
		_pbox(Vector3(u0 - 0.16, y0 - 0.14, lo), Vector3(u1 + 0.16, y0, hi + (0.04 if out_dir > 0.0 else 0.0)))
		_pbox(Vector3(u0 - 0.14, y1, lo), Vector3(u1 + 0.14, y1 + 0.14, hi))
		_pbox(Vector3(u0 - 0.14, y0, lo), Vector3(u0, y1, hi))
		_pbox(Vector3(u1, y0, lo), Vector3(u1 + 0.14, y1, hi))
	else:
		_pbox(Vector3(lo, y0 - 0.14, u0 - 0.16), Vector3(hi, y0, u1 + 0.16))
		_pbox(Vector3(lo, y1, u0 - 0.14), Vector3(hi, y1 + 0.14, u1 + 0.14))
		_pbox(Vector3(lo, y0, u0 - 0.14), Vector3(hi, y1, u0))
		_pbox(Vector3(lo, y0, u1), Vector3(hi, y1, u1 + 0.14))


func _window_trim_l2(axis: String, u0: float, u1: float, y0: float, y1: float, wall_out: float, out_dir: float) -> void:
	var f_lo := minf(wall_out, wall_out + out_dir * 0.09)
	var f_hi := maxf(wall_out, wall_out + out_dir * 0.09)
	var s_lo := minf(wall_out + out_dir * 0.03, wall_out + out_dir * 0.08)
	var s_hi := maxf(wall_out + out_dir * 0.03, wall_out + out_dir * 0.08)
	var fb_lo := minf(wall_out, wall_out + out_dir * 0.28)
	var fb_hi := maxf(wall_out, wall_out + out_dir * 0.28)
	var sw := 0.44
	if axis == "x":
		# Frame
		_pbox(Vector3(u0 - 0.08, y0 - 0.08, f_lo), Vector3(u1 + 0.08, y0, f_hi))
		_pbox(Vector3(u0 - 0.08, y1, f_lo), Vector3(u1 + 0.08, y1 + 0.08, f_hi))
		_pbox(Vector3(u0 - 0.08, y0, f_lo), Vector3(u0, y1, f_hi))
		_pbox(Vector3(u1, y0, f_lo), Vector3(u1 + 0.08, y1, f_hi))
		# Shutters polos
		_pbox(Vector3(u0 - sw - 0.06, y0, s_lo), Vector3(u0 - 0.06, y1, s_hi))
		_pbox(Vector3(u1 + 0.06, y0, s_lo), Vector3(u1 + sw + 0.06, y1, s_hi))
		# Flower box kosong
		_pbox(Vector3(u0 - 0.12, y0 - 0.34, fb_lo), Vector3(u1 + 0.12, y0 - 0.08, fb_hi))
	else:
		_pbox(Vector3(f_lo, y0 - 0.08, u0 - 0.08), Vector3(f_hi, y0, u1 + 0.08))
		_pbox(Vector3(f_lo, y1, u0 - 0.08), Vector3(f_hi, y1 + 0.08, u1 + 0.08))
		_pbox(Vector3(f_lo, y0, u0 - 0.08), Vector3(f_hi, y1, u0))
		_pbox(Vector3(f_lo, y0, u1), Vector3(f_hi, y1, u1 + 0.08))
		_pbox(Vector3(s_lo, y0, u0 - sw - 0.06), Vector3(s_hi, y1, u0 - 0.06))
		_pbox(Vector3(s_lo, y0, u1 + 0.06), Vector3(s_hi, y1, u1 + sw + 0.06))
		_pbox(Vector3(fb_lo, y0 - 0.34, u0 - 0.12), Vector3(fb_hi, y0 - 0.08, u1 + 0.12))


func _curved_brace_xy(x: float, dir: float, y_low: float, y_high: float, zc: float, span: float, segs: int) -> void:
	var prev := Vector3(x, y_low, zc)
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		# Kurva cekung ke dalam seperti lengkungan kayu tradisional
		var ang := t * (PI * 0.5)
		var px := x + dir * span * (1.0 - cos(ang))
		var py := y_low + (y_high - y_low) * sin(ang)
		var cur := Vector3(px, py, zc)
		_beam_between(prev, cur, 0.11, 0.11)
		prev = cur


func _curved_brace_zy(xc: float, dir: float, y_low: float, y_high: float, z0: float, span: float, segs: int) -> void:
	var prev := Vector3(xc, y_low, z0)
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var ang := t * (PI * 0.5)
		var pz := z0 + dir * span * (1.0 - cos(ang))
		var py := y_low + (y_high - y_low) * sin(ang)
		var cur := Vector3(xc, py, pz)
		_beam_between(prev, cur, 0.11, 0.11)
		prev = cur


func _arch_spandrel_x(cx: float, r: float, y_spring: float, y_top: float, z0: float, z1: float, segs: int) -> void:
	for i in segs:
		var a0 := PI * float(i) / float(segs)
		var a1 := PI * float(i + 1) / float(segs)
		var x0_i := cx + cos(a0) * r
		var y0_i := y_spring + sin(a0) * (y_top - y_spring)
		var x1_i := cx + cos(a1) * r
		var y1_i := y_spring + sin(a1) * (y_top - y_spring)
		# Isi bidang antara busur dan garis atas y_top (normal eksplisit per sisi)
		var pf0 := Vector3(x0_i, y0_i, z1)
		var pf1 := Vector3(x1_i, y1_i, z1)
		var tf0 := Vector3(x0_i, y_top, z1)
		var tf1 := Vector3(x1_i, y_top, z1)
		var pb0 := Vector3(x0_i, y0_i, z0)
		var pb1 := Vector3(x1_i, y1_i, z0)
		var tb0 := Vector3(x0_i, y_top, z0)
		var tb1 := Vector3(x1_i, y_top, z0)
		var mid_x := (x0_i + x1_i) * 0.5
		var mid_y := (y0_i + y1_i + y_top * 2.0) * 0.25
		_poly([pf0, pf1, tf1, tf0], Vector3(mid_x, mid_y, z0))
		_poly([pb0, tb0, tb1, pb1], Vector3(mid_x, mid_y, z1))
		_poly([pf0, pb0, pb1, pf1], Vector3(mid_x, y_top + 1.0, (z0 + z1) * 0.5))


func _gable_wall_z(x0: float, x1: float, z0: float, z1: float, y_base: float, y_eave: float, y_peak: float) -> void:
	var c := Vector3((x0 + x1) * 0.5, (y_base + y_peak) * 0.5, (z0 + z1) * 0.5)
	var l0 := Vector3(x0, y_base, z0)
	var r0 := Vector3(x0, y_base, z1)
	var el0 := Vector3(x0, y_eave, z0)
	var er0 := Vector3(x0, y_eave, z1)
	var p0 := Vector3(x0, y_peak, (z0 + z1) * 0.5)
	var l1 := Vector3(x1, y_base, z0)
	var r1 := Vector3(x1, y_base, z1)
	var el1 := Vector3(x1, y_eave, z0)
	var er1 := Vector3(x1, y_eave, z1)
	var p1 := Vector3(x1, y_peak, (z0 + z1) * 0.5)
	_solid([
		[l0, r0, er0, p0, el0],
		[l1, el1, p1, er1, r1],
		[el0, p0, p1, el1],
		[p0, er0, er1, p1],
		[l0, el0, el1, l1],
		[r0, r1, er1, er0],
		[l0, l1, r1, r0],
	], c)


func _gable_wall_x(z0: float, z1: float, x0: float, x1: float, y_base: float, y_eave: float, y_peak: float) -> void:
	var c := Vector3((x0 + x1) * 0.5, (y_base + y_peak) * 0.5, (z0 + z1) * 0.5)
	var l0 := Vector3(x0, y_base, z0)
	var r0 := Vector3(x1, y_base, z0)
	var el0 := Vector3(x0, y_eave, z0)
	var er0 := Vector3(x1, y_eave, z0)
	var p0 := Vector3((x0 + x1) * 0.5, y_peak, z0)
	var l1 := Vector3(x0, y_base, z1)
	var r1 := Vector3(x1, y_base, z1)
	var el1 := Vector3(x0, y_eave, z1)
	var er1 := Vector3(x1, y_eave, z1)
	var p1 := Vector3((x0 + x1) * 0.5, y_peak, z1)
	_solid([
		[l0, el0, p0, er0, r0],
		[l1, r1, er1, p1, el1],
		[el0, el1, p1, p0],
		[p0, p1, er1, er0],
		[l0, l1, r1, r0],
	], c)


func _balustrade_line(p0: Vector3, p1: Vector3, h: float, post_start: bool = true, post_end: bool = true) -> void:
	var d := p1 - p0
	var length := d.length()
	if length < 0.05:
		return
	# Rel bawah & pegangan atas
	_beam_between(p0 + Vector3(0, 0.08, 0), p1 + Vector3(0, 0.08, 0), 0.09, 0.09)
	_beam_between(p0 + Vector3(0, h, 0), p1 + Vector3(0, h, 0), 0.10, 0.12)
	# Tiang sudut (opsional untuk hindari overlap di pertemuan L)
	if post_start:
		_pbox(Vector3(p0.x - 0.075, p0.y, p0.z - 0.075), Vector3(p0.x + 0.075, p0.y + h + 0.12, p0.z + 0.075))
	if post_end:
		_pbox(Vector3(p1.x - 0.075, p1.y, p1.z - 0.075), Vector3(p1.x + 0.075, p1.y + h + 0.12, p1.z + 0.075))
	# Jeruji vertikal (baluster)
	var n_bal := maxi(1, int(length / 0.28))
	for i in range(1, n_bal):
		var t := float(i) / float(n_bal)
		var bp := p0.lerp(p1, t)
		_pbox(Vector3(bp.x - 0.028, bp.y + 0.08, bp.z - 0.028), Vector3(bp.x + 0.028, bp.y + h, bp.z + 0.028))


func _quoin(cx: float, cz: float, sx: int, sz: int, y0: float, y1: float, lx: float, lz: float) -> void:
	var xa := cx - sx * 0.06
	var xb := cx + sx * lx
	var za := cz - sz * 0.06
	var zb := cz + sz * lz
	_pbox(Vector3(minf(xa, xb), y0, minf(za, zb)), Vector3(maxf(xa, xb), y1, maxf(za, zb)))


# ============================================================
# PRIMITIF GEOMETRI
# ============================================================
func _use(nm: String) -> void:
	if not _sts.has(nm):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[nm] = s
	_st = _sts[nm]


func _pbox(a: Vector3, b: Vector3) -> void:
	var p000 := Vector3(a.x, a.y, a.z)
	var p100 := Vector3(b.x, a.y, a.z)
	var p010 := Vector3(a.x, b.y, a.z)
	var p110 := Vector3(b.x, b.y, a.z)
	var p001 := Vector3(a.x, a.y, b.z)
	var p101 := Vector3(b.x, a.y, b.z)
	var p011 := Vector3(a.x, b.y, b.z)
	var p111 := Vector3(b.x, b.y, b.z)
	var c := (a + b) * 0.5
	for f in [
		[p000, p001, p011, p010],
		[p100, p110, p111, p101],
		[p000, p100, p101, p001],
		[p010, p011, p111, p110],
		[p000, p010, p110, p100],
		[p001, p101, p111, p011],
	]:
		_poly(f, c)


func _obbox(c: Vector3, s: Vector3, euler_deg: Vector3) -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z)))
	_obox_basis(c, s, b)


func _obox_basis(c: Vector3, s: Vector3, b: Basis) -> void:
	var hx := s.x * 0.5
	var hy := s.y * 0.5
	var hz := s.z * 0.5
	var p000 := c + b * Vector3(-hx, -hy, -hz)
	var p100 := c + b * Vector3(hx, -hy, -hz)
	var p010 := c + b * Vector3(-hx, hy, -hz)
	var p110 := c + b * Vector3(hx, hy, -hz)
	var p001 := c + b * Vector3(-hx, -hy, hz)
	var p101 := c + b * Vector3(hx, -hy, hz)
	var p011 := c + b * Vector3(-hx, hy, hz)
	var p111 := c + b * Vector3(hx, hy, hz)
	for f in [
		[p000, p001, p011, p010],
		[p100, p110, p111, p101],
		[p000, p100, p101, p001],
		[p010, p011, p111, p110],
		[p000, p010, p110, p100],
		[p001, p101, p111, p011],
	]:
		_poly(f, c)


func _beam_between(p0: Vector3, p1: Vector3, width: float, depth: float) -> void:
	var dirv := p1 - p0
	var length := dirv.length()
	if length < 0.001:
		return
	var xaxis := dirv / length
	var ref := Vector3.BACK
	if absf(xaxis.dot(ref)) > 0.95:
		ref = Vector3.RIGHT
	var yaxis := ref.cross(xaxis).normalized()
	var zaxis := xaxis.cross(yaxis).normalized()
	_obox_basis((p0 + p1) * 0.5, Vector3(length, width, depth), Basis(xaxis, yaxis, zaxis))


func _slab4(top: Array, thick: float) -> void:
	var bot: Array = []
	for p in top:
		bot.append(p + Vector3(0, -thick, 0))
	var faces: Array = [top, [bot[3], bot[2], bot[1], bot[0]]]
	var c := Vector3.ZERO
	for p in top:
		c += p
	for p in bot:
		c += p
	c /= 8.0
	for i in 4:
		var j := (i + 1) % 4
		faces.append([top[i], top[j], bot[j], bot[i]])
	_solid(faces, c)


func _solid(faces: Array, center: Vector3) -> void:
	for f in faces:
		_poly(f, center)


func _wall(axis: String, a: float, b: float, u0: float, u1: float, y0: float, y1: float, holes: Array) -> void:
	var hs: Array = []
	for h in holes:
		var ya: float = maxf(h[2], y0)
		var yb: float = minf(h[3], y1)
		if ya < yb:
			hs.append([h[0], h[1], ya, yb])
	hs.sort_custom(func(p, q): return p[0] < q[0])
	var cur := u0
	for h in hs:
		if h[0] > cur:
			_slab(axis, a, b, cur, h[0], y0, y1)
		if h[2] > y0:
			_slab(axis, a, b, h[0], h[1], y0, h[2])
		if h[3] < y1:
			_slab(axis, a, b, h[0], h[1], h[3], y1)
		cur = h[1]
	if cur < u1:
		_slab(axis, a, b, cur, u1, y0, y1)


func _slab(axis: String, a: float, b: float, ua: float, ub: float, ya: float, yb: float) -> void:
	if axis == "x":
		_pbox(Vector3(ua, ya, a), Vector3(ub, yb, b))
	else:
		_pbox(Vector3(a, ya, ua), Vector3(b, yb, ub))


func _uv_box(pos: Vector3, n: Vector3) -> Vector2:
	var ax := absf(n.x)
	var ay := absf(n.y)
	var az := absf(n.z)
	if ay >= ax and ay >= az:
		return Vector2(pos.x, pos.z) / UV_TILE_METERS
	if ax >= az:
		return Vector2(pos.z, -pos.y) / UV_TILE_METERS
	return Vector2(pos.x, -pos.y) / UV_TILE_METERS


func _run_tech_check(mesh: ArrayMesh, root: Node3D) -> void:
	var total_verts := 0
	var total_tris := 0
	var bad_normals := 0
	var missing_uv := 0
	var uv_min := Vector2(INF, INF)
	var uv_max := Vector2(-INF, -INF)
	var bad_scale := 0

	for si in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		total_verts += verts.size()
		total_tris += verts.size() / 3
		for n in norms:
			if absf(n.length() - 1.0) > 0.05:
				bad_normals += 1
		if uvs.size() != verts.size():
			missing_uv += 1
		else:
			for uv in uvs:
				uv_min.x = minf(uv_min.x, uv.x)
				uv_min.y = minf(uv_min.y, uv.y)
				uv_max.x = maxf(uv_max.x, uv.x)
				uv_max.y = maxf(uv_max.y, uv.y)

	var stack: Array = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is Node3D and nd.scale != Vector3.ONE:
			bad_scale += 1
		for ch in nd.get_children():
			stack.append(ch)

	var aabb := mesh.get_aabb()
	print("--- AUDIT FASE 5 (CEK TEKNIS) ---")
	print("Surface bangunan : %d (budget total <= 30 draw call)" % mesh.get_surface_count())
	print("Vertex / Segitiga: %d / %d" % [total_verts, total_tris])
	print("Normal cacat     : %d" % bad_normals)
	print("Surface tanpa UV : %d | Rentang UV: %s .. %s" % [missing_uv, str(uv_min), str(uv_max)])
	print("AABB (meter)     : pos=%s size=%s" % [str(aabb.position), str(aabb.size)])
	print("Node scale != 1  : %d" % bad_scale)
	print("---------------------------------")


func _poly(f: Array, center: Vector3) -> void:
	var fc := Vector3.ZERO
	for p in f:
		fc += p
	fc /= float(f.size())
	for k in range(1, f.size() - 1):
		var a: Vector3 = f[0]
		var b: Vector3 = f[k]
		var c: Vector3 = f[k + 1]
		var n := (a - c).cross(a - b)
		if n.length() < 0.000001:
			continue
		if n.dot(fc - center) < 0.0:
			var tmp := b
			b = c
			c = tmp
			n = -n
		var nn := n.normalized()
		_st.set_normal(nn)
		_st.set_uv(_uv_box(a, nn))
		_st.add_vertex(a)
		_st.set_normal(nn)
		_st.set_uv(_uv_box(b, nn))
		_st.add_vertex(b)
		_st.set_normal(nn)
		_st.set_uv(_uv_box(c, nn))
		_st.add_vertex(c)
