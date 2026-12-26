@tool
extends EditorScript
## inn_props_builder.gd -- Fase 8: Props & Detail Kecil Penginapan E-07
## Terpisah penuh dari mesh bangunan utama (Bangunan) agar bisa dinyalakan/dimatikan
## tanpa mengubah bangunan.
##
## Cakupan:
##   - Eksterior: pompa air + ember, meja/bangku piknik, bangku teras, planter + bunga,
##                papan nama gantung, palang kuda + bak air, tong, kayu bakar, peti, karung,
##                lentera menyala, talang air & tong hujan belakang, isi flower box L2
##   - Interior L1: Bar & resepsionis terpadu (stool, keran, rak botol, papan kunci),
##                  15 set meja makan (kanan 3x3 + kiri 3x2 sejajar di seberang karpet tengah),
##                  gudang baru (x = -1.58..5.60: rak, tong, peti, karung),
##                  KAMAR MANDI MEDIEVAL (bak mandi kayu berlilit besi, privy kayu, washstand
##                  + baskom & kendi, handuk, ember — tanpa perabot modern!)
##   - Interior L2: karpet lorong, meja konsol, sconce di dinding solid samping 3 pintu portal
##
## Output:
##   - Inn/inn_props_mesh.res
##   - Inn/InnProps.tscn (bisa dipasang sebagai child "Props" di Inn.tscn)

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/"
const MAT_DIR := OUT_DIR + "materials/"
const MESH_PATH := OUT_DIR + "inn_props_mesh.res"
const SCENE_PATH := OUT_DIR + "InnProps.tscn"
const ATTACH_TO_INN_SCENE := true

const UV_TILE_METERS := 1.5

# Konstanta selaras dengan inn_v2_builder.gd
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
const OVERHANG := 0.42
const LX0 := X0 - OVERHANG
const LX1 := X1 + OVERHANG
const LZ0 := Z0 - OVERHANG
const LZ1 := Z1 + OVERHANG
const TERR_Z1 := 11.45
const POST_Z := 10.95
const POST_XS := [-11.55, -6.65, -2.20, 2.20, 6.65, 11.55]
const BAY_CENTERS := [-7.6, 0.0, 7.6]
const BAY_ZF := 8.95
const L2_BACK_WINS := [[-8.10, -6.70], [6.70, 8.10]]
const L2_LEFT_WINS := [[-4.40, -3.00], [1.40, 2.80]]
const L2_RIGHT_WINS := [[-4.40, -3.00], [1.40, 2.80]]
const L2_WIN_Y0 := 4.65
const HALL_WALL_Z0 := -3.15
const GUD_X0 := -1.58
const GUD_X1 := 5.60
const GUD_Z0 := -7.55
const BATH_X0 := 5.60
const BATH_X1 := 11.55
const BATH_Z0 := -7.55
const BATH_Z1 := -4.20

var _sts: Dictionary = {}
var _st: SurfaceTool
var _mats: Dictionary = {}


func _run() -> void:
	print("=== inn_props_builder: Fase 8 (Props & Detail Kecil Terpisah) ===")
	_sts.clear()
	_st = null
	_mats.clear()

	_build_exterior_props()
	_build_flower_boxes_l2()
	_build_lobby_and_bar_l1()
	_build_storage_l1()
	_build_bathroom_medieval_l1()
	_build_hallway_l2()

	var mesh := ArrayMesh.new()
	var order := [
		"Mat_Wood_Warm", "Mat_Timber", "Mat_Stone",
		"Prop_Iron", "Prop_Red", "Prop_Green", "Prop_Cloth", "Prop_Gold", "Prop_Lantern",
	]
	for nm in order:
		if not _sts.has(nm):
			continue
		var st: SurfaceTool = _sts[nm]
		st.commit(mesh)
		var idx := mesh.get_surface_count() - 1
		mesh.surface_set_name(idx, nm)
		mesh.surface_set_material(idx, _get_mat(nm))
	_sts.clear()
	_st = null

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var err_m := ResourceSaver.save(mesh, MESH_PATH)
	if err_m != OK:
		push_error("inn_props_builder: gagal simpan mesh (%s)" % error_string(err_m))
		return
	mesh.take_over_path(MESH_PATH)

	var root := Node3D.new()
	root.name = "Props"
	var mi := MeshInstance3D.new()
	mi.name = "PropsMesh"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root

	# Lampu hangat untuk lentera eksterior depan (ringan, tanpa shadow)
	for lp in [
		["Lantern_FrontL", Vector3(-11.55, 2.15, POST_Z + 0.55), 10.0, 1.1],
		["Lantern_FrontR", Vector3(11.55, 2.15, POST_Z + 0.55), 10.0, 1.1],
		["Lantern_DoorL", Vector3(-1.55, 2.35, Z1 + 0.40), 8.0, 1.0],
		["Lantern_DoorR", Vector3(1.55, 2.35, Z1 + 0.40), 8.0, 1.0],
	]:
		var om := OmniLight3D.new()
		om.name = lp[0]
		om.position = lp[1]
		om.omni_range = lp[2]
		om.light_energy = lp[3]
		om.light_color = Color(1.0, 0.72, 0.34)
		om.shadow_enabled = false
		root.add_child(om)
		om.owner = root

	var ps := PackedScene.new()
	var err_s := ERR_CANT_CREATE
	if ps.pack(root) == OK:
		err_s = ResourceSaver.save(ps, SCENE_PATH)
	root.free()

	var tris: int = mesh.get_faces().size() / 3
	print("Surface Props: %d (gabung bangunan 7 -> total <= ~16 draw call dasar)" % mesh.get_surface_count())
	print("Segitiga Props: %d" % tris)
	print("Mesh : %s -> %s" % [MESH_PATH, "OK" if err_m == OK else "GAGAL"])
	print("Scene: %s -> %s" % [SCENE_PATH, "OK" if err_s == OK else "GAGAL"])

	if ATTACH_TO_INN_SCENE and err_s == OK:
		_attach_props_to_inn()

	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
		EditorInterface.open_scene_from_path(OUT_DIR + "Inn.tscn")


func _attach_props_to_inn() -> void:
	var inn_path := OUT_DIR + "Inn.tscn"
	if not ResourceLoader.exists(inn_path):
		push_warning("inn_props_builder: Inn.tscn belum ditemukan; lewati auto-attach.")
		return
	var inn_ps := ResourceLoader.load(inn_path) as PackedScene
	var props_ps := ResourceLoader.load(SCENE_PATH) as PackedScene
	if inn_ps == null or props_ps == null:
		return
	var inn_root := inn_ps.instantiate()
	var old_props := inn_root.get_node_or_null("Props")
	if old_props != null:
		inn_root.remove_child(old_props)
		old_props.free()
	var props_inst := props_ps.instantiate()
	props_inst.name = "Props"
	inn_root.add_child(props_inst)
	props_inst.owner = inn_root
	var out_ps := PackedScene.new()
	if out_ps.pack(inn_root) == OK:
		ResourceSaver.save(out_ps, inn_path)
		print("Auto-attach: Props ditambahkan ke Inn.tscn -> OK (bisa on/off lewat ikon mata!)")
	inn_root.free()


func _get_mat(nm: String) -> StandardMaterial3D:
	if _mats.has(nm):
		return _mats[nm]
	# Pakai ulang material bangunan untuk hemat memori & tampilan seragam
	if nm in ["Mat_Wood_Warm", "Mat_Timber", "Mat_Stone"]:
		var p := MAT_DIR + nm.to_lower() + ".tres"
		if ResourceLoader.exists(p):
			var loaded := ResourceLoader.load(p) as StandardMaterial3D
			if loaded != null:
				_mats[nm] = loaded
				return loaded
	var m := StandardMaterial3D.new()
	m.resource_name = nm
	m.roughness = 0.88
	match nm:
		"Mat_Wood_Warm": m.albedo_color = Color(0.56, 0.39, 0.23)
		"Mat_Timber": m.albedo_color = Color(0.36, 0.24, 0.14)
		"Mat_Stone": m.albedo_color = Color(0.50, 0.49, 0.46)
		"Prop_Iron":
			m.albedo_color = Color(0.20, 0.21, 0.23)
			m.metallic = 0.65
			m.roughness = 0.48
		"Prop_Red":
			m.albedo_color = Color(0.56, 0.20, 0.17)
			m.roughness = 0.96
		"Prop_Green":
			m.albedo_color = Color(0.26, 0.44, 0.22)
			m.roughness = 0.82
		"Prop_Cloth":
			m.albedo_color = Color(0.80, 0.74, 0.62)
			m.roughness = 0.98
		"Prop_Gold":
			m.albedo_color = Color(0.86, 0.68, 0.26)
			m.metallic = 0.35
			m.roughness = 0.45
		"Prop_Lantern":
			m.albedo_color = Color(1.0, 0.80, 0.38)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.68, 0.22)
			m.emission_energy_multiplier = 2.4
	_mats[nm] = m
	return m


# ============================================================
# EKSTERIOR (tanpa pagar keliling, sesuai gambar 1-6 & 10)
# ============================================================
func _build_exterior_props() -> void:
	# 1. Jalur batu pendek depan pintu utama & pompa air + ember (kiri depan)
	_use("Mat_Stone")
	_pbox(Vector3(-1.45, 0.0, TERR_Z1), Vector3(1.45, 0.08, TERR_Z1 + 3.2))
	_frustum("y", Vector3(-11.2, 0.0, 13.3), 0.0, 0.10, 0.95, 0.92, 10, true, true)
	_use("Prop_Iron")
	_frustum("y", Vector3(-11.2, 0.0, 13.3), 0.10, 1.45, 0.11, 0.09, 8, true, true)
	_pbox(Vector3(-11.15, 1.12, 13.24), Vector3(-10.55, 1.24, 13.36))
	_beam_between(Vector3(-11.2, 1.28, 13.3), Vector3(-11.85, 1.65, 13.3), 0.06, 0.06)
	_bucket(-10.65, 0.10, 13.3)

	# 2. Meja piknik + 2 bangku (kiri depan)
	_picnic_set(-6.6, 13.2)

	# 3. 2 Bangku teras depan (kiri & kanan pintu)
	_bench(-8.5, 8.75, 0.12)
	_bench(4.8, 8.75, 0.12)

	# 4. 2 Planter bunga besar mengapit jalur masuk
	for px in [-2.8, 2.8]:
		_use("Mat_Timber")
		_pbox(Vector3(px - 0.85, 0.0, TERR_Z1 + 0.15), Vector3(px + 0.85, 0.52, TERR_Z1 + 0.88))
		_pbox(Vector3(px - 0.90, 0.48, TERR_Z1 + 0.10), Vector3(px + 0.90, 0.56, TERR_Z1 + 0.93))
		_use("Prop_Green")
		for dx in [-0.55, -0.20, 0.20, 0.55]:
			_frustum("y", Vector3(px + dx, 0.0, TERR_Z1 + 0.52), 0.52, 0.82, 0.22, 0.13, 6, true, true)
		_use("Prop_Red")
		_frustum("y", Vector3(px - 0.35, 0.0, TERR_Z1 + 0.48), 0.78, 0.90, 0.08, 0.04, 6, true, true)
		_frustum("y", Vector3(px + 0.42, 0.0, TERR_Z1 + 0.58), 0.78, 0.90, 0.08, 0.04, 6, true, true)
		_use("Prop_Gold")
		_frustum("y", Vector3(px + 0.05, 0.0, TERR_Z1 + 0.42), 0.78, 0.90, 0.075, 0.04, 6, true, true)

	# 5. Papan nama gantung Penginapan (kanan pintu depan)
	_use("Prop_Iron")
	_pbox(Vector3(3.15, 2.48, POST_Z - 0.04), Vector3(3.25, 2.56, POST_Z + 0.65))
	_pbox(Vector3(2.85, 2.38, POST_Z + 0.42), Vector3(2.90, 2.52, POST_Z + 0.48))
	_pbox(Vector3(3.50, 2.38, POST_Z + 0.42), Vector3(3.55, 2.52, POST_Z + 0.48))
	_use("Mat_Wood_Warm")
	_pbox(Vector3(2.60, 1.78, POST_Z + 0.39), Vector3(3.80, 2.40, POST_Z + 0.51))
	_use("Prop_Gold")
	_pbox(Vector3(2.88, 1.98, POST_Z + 0.51), Vector3(3.52, 2.20, POST_Z + 0.54))

	# 6. Palang pengikat kuda + bak air (kanan depan)
	_use("Mat_Timber")
	_pbox(Vector3(7.0, 0.0, 13.0), Vector3(7.18, 1.05, 13.18))
	_pbox(Vector3(9.4, 0.0, 13.0), Vector3(9.58, 1.05, 13.18))
	_pbox(Vector3(6.8, 0.88, 13.02), Vector3(9.78, 1.02, 13.16))
	_pbox(Vector3(10.6, 0.0, 12.6), Vector3(12.2, 0.56, 13.35))
	_use("Prop_Iron")
	_pbox(Vector3(10.58, 0.14, 12.58), Vector3(12.22, 0.19, 13.37))
	_pbox(Vector3(10.58, 0.40, 12.58), Vector3(12.22, 0.45, 13.37))

	# 7. Tong, kayu bakar, peti, karung (samping kanan, kiri & belakang)
	_barrel_v(13.0, 0.0, 5.2)
	_barrel_v(13.1, 0.0, 4.2)
	_barrel_v(12.9, 0.0, -5.0)
	_barrel_v(-12.9, 0.0, 4.6)
	_barrel_v(-7.2, 0.0, -8.8)
	_firewood_stack(12.7, 0.0, -1.2, false)
	_firewood_stack(0.0, 0.0, -8.8, true)
	_sack(13.0, 0.0, 2.3, 0.28)
	_sack(13.4, 0.0, 2.9, 0.25)
	_sack(-6.2, 0.0, -8.8, 0.26)
	_crate(3.2, 0.0, -8.9, 0.78)
	_crate(3.95, 0.0, -8.9, 0.62)
	_crate(3.45, 0.78, -8.9, 0.52)

	# 8. Talang air belakang kanan & tong hujan (sesuai gambar 3)
	_use("Prop_Iron")
	_frustum("y", Vector3(11.65, 0.0, -8.65), 0.75, 6.65, 0.075, 0.075, 8, true, true)
	_barrel_v(11.65, 0.0, -8.65)

	# 9. Lentera eksterior depan & belakang
	_lantern_ext(POST_XS[0], POST_Z + 0.48, 2.52, true)
	_lantern_ext(POST_XS[POST_XS.size() - 1], POST_Z + 0.48, 2.52, true)
	_lantern_ext(-1.55, Z1 + 0.36, 2.58, false)
	_lantern_ext(1.55, Z1 + 0.36, 2.58, false)
	_lantern_ext(-4.85, Z0 - 0.36, 2.42, false)


# ============================================================
# ISI FLOWER BOX L2 (tanaman hijau + bunga merah/kuning)
# ============================================================
func _build_flower_boxes_l2() -> void:
	for xc in BAY_CENTERS:
		_flower_fill("x", xc - 0.78, xc + 0.78, 4.65 - 0.08, BAY_ZF + 0.14)
	for w in L2_BACK_WINS:
		_flower_fill("x", w[0], w[1], L2_WIN_Y0 - 0.08, LZ0 - 0.14)
	for w in L2_LEFT_WINS:
		_flower_fill("z", w[0], w[1], L2_WIN_Y0 - 0.08, LX0 - 0.14)
	for w in L2_RIGHT_WINS:
		_flower_fill("z", w[0], w[1], L2_WIN_Y0 - 0.08, LX1 + 0.14)


func _flower_fill(axis: String, u0: float, u1: float, y_top: float, mid_out: float) -> void:
	for i in 4:
		var u := lerpf(u0 + 0.15, u1 - 0.15, float(i) / 3.0)
		var p := Vector3(u, 0.0, mid_out) if axis == "x" else Vector3(mid_out, 0.0, u)
		_use("Prop_Green")
		_frustum("y", p, y_top, y_top + 0.24, 0.15, 0.09, 6, true, true)
		_use("Prop_Red" if i % 2 == 0 else "Prop_Gold")
		_frustum("y", p, y_top + 0.18, y_top + 0.29, 0.065, 0.035, 6, true, true)


# ============================================================
# INTERIOR L1: BAR & RESEPSIONIS, LOBI MAKAN, PERAPIAN
# ============================================================
func _build_lobby_and_bar_l1() -> void:
	# 1. Bar & Resepsionis Terpadu (dinding Barat, menyisakan >2.5m ke pintu tangga z = -3.37)
	_use("Mat_Wood_Warm")
	_pbox(Vector3(-10.15, FLOOR_Y, -0.55), Vector3(-9.35, 1.24, 5.45))
	_pbox(Vector3(-10.22, 1.24, -0.62), Vector3(-9.25, 1.34, 5.52))
	_pbox(Vector3(-11.55, FLOOR_Y, -0.55), Vector3(-11.12, 1.05, 5.15))
	for sy in [1.62, 2.10, 2.58]:
		_pbox(Vector3(-11.55, sy, -0.45), Vector3(-11.18, sy + 0.06, 5.05))
	# Papan gantungan kunci kamar (1, 2, 3) & buku tamu resepsi
	_use("Mat_Timber")
	_pbox(Vector3(-11.55, 1.50, 5.30), Vector3(-11.48, 2.22, 6.25))
	_use("Prop_Gold")
	for ki in 3:
		var kz := 5.52 + ki * 0.25
		_pbox(Vector3(-11.48, 1.78, kz - 0.02), Vector3(-11.44, 1.98, kz + 0.02))
	_use("Prop_Cloth")
	_pbox(Vector3(-9.95, 1.34, 4.45), Vector3(-9.50, 1.40, 4.88))

	# Keran bir & botol hijau di rak bar
	_use("Prop_Gold")
	for tz in [1.10, 1.75, 2.40]:
		_frustum("y", Vector3(-9.80, 0.0, tz), 1.34, 1.66, 0.025, 0.025, 6, true, true)
		_pbox(Vector3(-9.82, 1.60, tz - 0.02), Vector3(-9.56, 1.66, tz + 0.02))
	_use("Prop_Green")
	for sy in [1.68, 2.16, 2.64]:
		for bi in 9:
			_bottle(-11.34, sy, -0.15 + bi * 0.56)

	# 5 Bar stool
	for i in 5:
		var sz := 0.25 + i * 1.05
		_use("Mat_Wood_Warm")
		_frustum("y", Vector3(-8.75, 0.0, sz), 0.90, 0.97, 0.22, 0.20, 8, true, true)
		_use("Mat_Timber")
		for lx in [-0.14, 0.14]:
			for lz in [-0.14, 0.14]:
				_pbox(Vector3(-8.75 + lx - 0.025, FLOOR_Y, sz + lz - 0.025),
					Vector3(-8.75 + lx + 0.025, 0.90, sz + lz + 0.025))

	# 2. Set meja makan lobi: kanan 3x3 + kiri 3x2 sejajar simetris di seberang karpet tengah
	#    Ruang antar meja & kursi lega (~0.88-1.22 m); jalur bar ke kursi ~1.67 m; bebas pintu & perapian
	for mx in [-5.75, -2.65, 2.65, 5.75, 8.85]:
		for mz in [-1.15, 2.05, 5.25]:
			_table_set(mx, mz)
	_use("Prop_Red")
	_pbox(Vector3(-0.95, FLOOR_Y + 0.005, -0.2), Vector3(0.95, FLOOR_Y + 0.028, 7.1))
	_pbox(Vector3(-7.6, FLOOR_Y + 0.005, -3.60), Vector3(-3.8, FLOOR_Y + 0.028, -2.35))

	# 3. Perapian (kayu bakar & andiron besi di dinding kanan)
	_use("Prop_Iron")
	_pbox(Vector3(10.65, FLOOR_Y + 0.22, -1.25), Vector3(11.15, FLOOR_Y + 0.34, -0.35))
	for az in [-1.25, -0.35]:
		_pbox(Vector3(10.65, FLOOR_Y + 0.22, az - 0.03), Vector3(10.75, FLOOR_Y + 0.56, az + 0.03))
	_use("Mat_Timber")
	for lz in [-1.02, -0.80, -0.58]:
		_frustum("z", Vector3(10.92, FLOOR_Y + 0.42, 0.0), lz - 0.24, lz + 0.24, 0.08, 0.08, 6, true, true)
	_firewood_stack(10.85, FLOOR_Y, 0.95, false)

	# 4. Lampu gantung lobi & sconce dinding
	_hang_lantern(-3.2, 2.7, H1 - 0.02)
	_hang_lantern(3.6, 2.7, H1 - 0.02)
	_sconce(-9.4, 2.35, Z1 - T_BATU, -1.0)
	_sconce(5.8, 2.35, Z1 - T_BATU, -1.0)

	# 5. Sudut barrel bir di bawah & samping kanan Flight 2 + sebelah pintu belakang
	#    Barrel berdiri (tinggi 0.90 m, aman di bawah landing & plafon miring tangga)
	_barrel_v(-10.75, FLOOR_Y, -6.75)
	_barrel_v(-9.15, FLOOR_Y, -6.75)
	_barrel_v(-8.40, FLOOR_Y, -6.85)
	_barrel_v(-7.65, FLOOR_Y, -6.65)
	_barrel_v(-6.95, FLOOR_Y, -6.80)
	_barrel_v(-8.20, FLOOR_Y, -5.80)
	#    Rak rendah + piramida 3 barrel tidur (2 bawah + 1 atas) di antara tangga & pintu belakang
	_use("Mat_Timber")
	_pbox(Vector3(-6.45, FLOOR_Y, -7.38), Vector3(-4.85, FLOOR_Y + 0.12, -6.62))
	_barrel_h_z(-6.05, FLOOR_Y + 0.12, -7.00)
	_barrel_h_z(-5.25, FLOOR_Y + 0.12, -7.00)
	_barrel_h_z(-5.65, FLOOR_Y + 0.74, -7.00)
	#    2 barrel berdiri di sudut kanan pintu belakang (menempel dinding gudang x = -1.58)
	_barrel_v(-2.12, FLOOR_Y, -7.00)
	_barrel_v(-2.12, FLOOR_Y, -6.15)


# ============================================================
# GUDANG BARU L1 (x = -1.58..5.60, z = -7.55..-4.20)
# ============================================================
func _build_storage_l1() -> void:
	# Rak penyimpanan panjang dinding utara
	_use("Mat_Timber")
	for sx in [-1.1, 0.5, 2.9, 4.9]:
		_pbox(Vector3(sx - 0.04, FLOOR_Y, GUD_Z0 + 0.06), Vector3(sx + 0.04, 2.40, GUD_Z0 + 0.55))
	for sy in [0.95, 1.55, 2.15]:
		_pbox(Vector3(-1.20, sy, GUD_Z0 + 0.06), Vector3(0.60, sy + 0.06, GUD_Z0 + 0.56))
		_pbox(Vector3(2.80, sy, GUD_Z0 + 0.06), Vector3(5.05, sy + 0.06, GUD_Z0 + 0.56))
	# Botol & kendi di rak
	_use("Prop_Green")
	for bx in [-0.9, -0.5, -0.1, 0.3, 3.2, 3.7, 4.2, 4.7]:
		_bottle(bx, 1.01, GUD_Z0 + 0.32)
		_bottle(bx, 1.61, GUD_Z0 + 0.32)
	# Tong, peti, dan karung di dalam gudang
	_barrel_v(-0.85, FLOOR_Y, -5.2)
	_barrel_v(-0.10, FLOOR_Y, -5.2)
	_barrel_v(0.65, FLOOR_Y, -5.2)
	_crate(1.55, FLOOR_Y, -5.3, 0.80)
	_crate(1.55, FLOOR_Y + 0.80, -5.3, 0.56)
	_sack(2.55, FLOOR_Y, -5.2, 0.28)
	_sack(3.05, FLOOR_Y, -5.4, 0.24)
	_sconce(1.8, 2.35, -4.36, -1.0)


# ============================================================
# KAMAR MANDI MEDIEVAL L1 (x = 5.60..11.55, z = -7.55..-4.20)
# Tanpa perabot keramik modern!
# ============================================================
func _build_bathroom_medieval_l1() -> void:
	# 1. Bak mandi kayu bundar berlilit besi (wooden coopered washtub, solid 360° tanpa back-face bolong)
	var tx := 10.15
	var tz := -6.15
	_use("Mat_Timber")
	_frustum("y", Vector3(tx, 0.0, tz), FLOOR_Y, FLOOR_Y + 0.72, 0.78, 0.90, 12, true, true)
	# Bibir atas tebal mengelilingi bak
	_frustum("y", Vector3(tx, 0.0, tz), FLOOR_Y + 0.72, FLOOR_Y + 0.78, 0.91, 0.91, 12, true, true)
	_use("Prop_Iron")
	_frustum("y", Vector3(tx, 0.0, tz), FLOOR_Y + 0.16, FLOOR_Y + 0.22, 0.82, 0.83, 12, false, false)
	_frustum("y", Vector3(tx, 0.0, tz), FLOOR_Y + 0.54, FLOOR_Y + 0.60, 0.88, 0.89, 12, false, false)
	_bucket(9.05, FLOOR_Y, -6.90)

	# 2. Jamban / privy kayu medieval (garderobe sesuai gambar referensi 1)
	#    Bangku kayu penuh menempel dari dinding kiri (5.76) sampai sekat kayu (7.15)
	#    lengkap dengan lubang bulat asli di tengah + 2 ember kayu di kiri & kanan
	var px0 := 5.76
	var px1 := 7.15
	var pz0 := -7.55
	var pz1 := -6.72
	var py_top := FLOOR_Y + 0.50
	var py_thick := 0.06
	var hcx := (px0 + px1) * 0.5
	var hcz := (pz0 + pz1) * 0.5
	var hr := 0.17

	_use("Mat_Wood_Warm")
	# Panel depan & sisi bawah bangku (rata & kokoh)
	_pbox(Vector3(px0, FLOOR_Y + 0.04, pz1 - 0.06), Vector3(px1, py_top - py_thick, pz1))
	_pbox(Vector3(px0, FLOOR_Y + 0.04, pz0), Vector3(px0 + 0.06, py_top - py_thick, pz1 - 0.06))
	_pbox(Vector3(px1 - 0.06, FLOOR_Y + 0.04, pz0), Vector3(px1, py_top - py_thick, pz1 - 0.06))
	# Dudukan datar atas dengan lubang bulat sungguhan (16 segmen, normal rapi 360°)
	_bench_with_round_hole(px0, px1, pz0, pz1, py_top - py_thick, py_top, hcx, hcz, hr, 16)
	# Kaki balok kecil penopang bawah (seperti gambar referensi)
	_use("Mat_Stone")
	_pbox(Vector3(px0 + 0.22, FLOOR_Y, pz1 - 0.18), Vector3(px0 + 0.34, FLOOR_Y + 0.04, pz1 + 0.02))
	_pbox(Vector3(px1 - 0.34, FLOOR_Y, pz1 - 0.18), Vector3(px1 - 0.22, FLOOR_Y + 0.04, pz1 + 0.02))
	# Rongga gelap di dalam lubang privy (kedap, tidak tembus ke bawah lantai)
	_use("Prop_Iron")
	_frustum("y", Vector3(hcx, 0.0, hcz), FLOOR_Y + 0.08, py_top - py_thick, hr + 0.01, hr + 0.01, 14, true, false)
	_frustum("y", Vector3(hcx, 0.0, hcz), FLOOR_Y + 0.08, FLOOR_Y + 0.12, hr + 0.02, hr + 0.02, 14, true, true)

	# 2 ember kayu di kiri & kanan lubang duduk (sesuai referensi gambar 1)
	_bucket_tall(px0 + 0.24, py_top, hcz + 0.04)
	_bucket_rope(px1 - 0.24, py_top, hcz + 0.02)

	# Sekat kayu pendek pemisah privy
	_use("Mat_Timber")
	_pbox(Vector3(7.15, FLOOR_Y, -7.50), Vector3(7.24, 1.95, -6.10))

	# 3. Meja cuci muka kayu (washstand) + baskom & kendi tembaga
	_use("Mat_Wood_Warm")
	_pbox(Vector3(7.65, FLOOR_Y + 0.72, -7.45), Vector3(8.65, FLOOR_Y + 0.80, -6.85))
	for lx in [7.72, 8.54]:
		for lz in [-7.38, -6.92]:
			_pbox(Vector3(lx - 0.04, FLOOR_Y, lz - 0.04), Vector3(lx + 0.04, FLOOR_Y + 0.72, lz + 0.04))
	_use("Prop_Gold")
	_frustum("y", Vector3(8.02, 0.0, -7.15), FLOOR_Y + 0.80, FLOOR_Y + 0.96, 0.16, 0.24, 10, true, true)
	_frustum("y", Vector3(8.42, 0.0, -7.18), FLOOR_Y + 0.80, FLOOR_Y + 1.06, 0.08, 0.06, 8, true, true)
	# Cermin dipindah ke dinding Barat kamar mandi (tanda lingkaran kuning, x = BATH_X0 + 0.16 = 5.76)
	_use("Mat_Timber")
	_pbox(Vector3(BATH_X0 + 0.16, FLOOR_Y + 1.20, -5.90), Vector3(BATH_X0 + 0.20, FLOOR_Y + 1.90, -5.20))
	_use("Prop_Iron")
	_pbox(Vector3(BATH_X0 + 0.19, FLOOR_Y + 1.26, -5.84), Vector3(BATH_X0 + 0.22, FLOOR_Y + 1.84, -5.26))

	# 4. Gantungan handuk kain & bangku kayu kecil
	_use("Mat_Timber")
	_pbox(Vector3(9.45, FLOOR_Y + 1.15, -4.46), Vector3(10.25, FLOOR_Y + 1.21, -4.36))
	_use("Prop_Cloth")
	_pbox(Vector3(9.55, FLOOR_Y + 0.72, -4.43), Vector3(10.12, FLOOR_Y + 1.18, -4.38))
	_use("Mat_Wood_Warm")
	_pbox(Vector3(9.10, FLOOR_Y + 0.36, -5.65), Vector3(9.48, FLOOR_Y + 0.42, -5.20))
	for lx in [9.14, 9.42]:
		_pbox(Vector3(lx - 0.025, FLOOR_Y, -5.58), Vector3(lx + 0.025, FLOOR_Y + 0.36, -5.28))
	_sconce(8.8, 2.35, -4.36, -1.0)


# ============================================================
# INTERIOR L2: LORONG PANJANG + LAMPU SAMPING 3 PINTU PORTAL
# ============================================================
func _build_hallway_l2() -> void:
	# Karpet lorong panjang
	_use("Prop_Red")
	_pbox(Vector3(-5.8, FLOOR2_Y + 0.005, -5.35), Vector3(9.8, FLOOR2_Y + 0.030, -3.75))

	# Meja konsol kayu di dinding utara (tengah lorong) + lilin & botol
	_use("Mat_Wood_Warm")
	_pbox(Vector3(-2.8, FLOOR2_Y + 0.78, -7.95), Vector3(2.8, FLOOR2_Y + 0.86, -7.35))
	for lx in [-2.6, 0.0, 2.6]:
		for lz in [-7.88, -7.42]:
			_pbox(Vector3(lx - 0.04, FLOOR2_Y, lz - 0.04), Vector3(lx + 0.04, FLOOR2_Y + 0.78, lz + 0.04))
	_candle(-2.1, FLOOR2_Y + 0.86, -7.65)
	_candle(2.1, FLOOR2_Y + 0.86, -7.65)
	_use("Prop_Green")
	_bottle(-0.6, FLOOR2_Y + 0.86, -7.65)
	_bottle(0.6, FLOOR2_Y + 0.86, -7.65)

	# Sconce menempel di DINDING SOLID di sebelah kanan-kiri 3 pintu portal (tidak melayang!)
	for sx in [-9.2, -3.8, 3.8, 9.2]:
		_sconce(sx, FLOOR2_Y + 2.05, HALL_WALL_Z0, -1.0)
	_hang_lantern(-3.5, -5.6, H2 - 0.14)
	_hang_lantern(4.2, -5.6, H2 - 0.14)


# ============================================================
# HELPER PROPS
# ============================================================
func _picnic_set(cx: float, cz: float) -> void:
	_use("Mat_Wood_Warm")
	_pbox(Vector3(cx - 1.25, 0.72, cz - 0.55), Vector3(cx + 1.25, 0.80, cz + 0.55))
	_pbox(Vector3(cx - 1.25, 0.42, cz - 1.05), Vector3(cx + 1.25, 0.49, cz - 0.72))
	_pbox(Vector3(cx - 1.25, 0.42, cz + 0.72), Vector3(cx + 1.25, 0.49, cz + 1.05))
	_use("Mat_Timber")
	for dx in [-0.95, 0.95]:
		_pbox(Vector3(cx + dx - 0.06, 0.0, cz - 0.48), Vector3(cx + dx + 0.06, 0.72, cz + 0.48))
		_pbox(Vector3(cx + dx - 0.05, 0.0, cz - 0.98), Vector3(cx + dx + 0.05, 0.42, cz - 0.79))
		_pbox(Vector3(cx + dx - 0.05, 0.0, cz + 0.79), Vector3(cx + dx + 0.05, 0.42, cz + 0.98))
	_use("Prop_Cloth")
	_frustum("y", Vector3(cx - 0.25, 0.0, cz), 0.80, 0.94, 0.06, 0.055, 6, true, true)


func _bench(cx: float, cz: float, by: float) -> void:
	_use("Mat_Wood_Warm")
	_pbox(Vector3(cx - 1.15, by + 0.44, cz - 0.28), Vector3(cx + 1.15, by + 0.52, cz + 0.28))
	_use("Mat_Timber")
	for dx in [-0.92, 0.92]:
		_pbox(Vector3(cx + dx - 0.06, by, cz - 0.24), Vector3(cx + dx + 0.06, by + 0.44, cz + 0.24))


func _table_set(mx: float, mz: float) -> void:
	_use("Mat_Wood_Warm")
	_pbox(Vector3(mx - 0.68, FLOOR_Y + 0.68, mz - 0.54), Vector3(mx + 0.68, FLOOR_Y + 0.76, mz + 0.54))
	_use("Mat_Timber")
	for lx in [-0.56, 0.47]:
		for lz in [-0.42, 0.33]:
			_pbox(Vector3(mx + lx, FLOOR_Y, mz + lz), Vector3(mx + lx + 0.09, FLOOR_Y + 0.68, mz + lz + 0.09))
	_chair(mx - 0.90, mz, 90.0)
	_chair(mx + 0.90, mz, -90.0)
	_chair(mx, mz - 0.78, 0.0)
	_chair(mx, mz + 0.78, 180.0)
	_candle(mx, FLOOR_Y + 0.76, mz)
	_use("Prop_Green")
	_bottle(mx + 0.28, FLOOR_Y + 0.76, mz + 0.20)
	_use("Prop_Gold")
	_frustum("y", Vector3(mx - 0.30, 0.0, mz - 0.16), FLOOR_Y + 0.76, FLOOR_Y + 0.88, 0.05, 0.045, 6, true, true)


func _chair(x: float, z: float, yaw_deg: float) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	_use("Mat_Wood_Warm")
	_obbox(Vector3(x, FLOOR_Y + 0.45, z), Vector3(0.42, 0.05, 0.42), Vector3(0, yaw_deg, 0))
	_obbox(Vector3(x, FLOOR_Y + 0.78, z) + b * Vector3(0, 0, -0.18), Vector3(0.40, 0.22, 0.05), Vector3(0, yaw_deg, 0))
	_use("Mat_Timber")
	for lx in [-0.16, 0.16]:
		for lz in [-0.16, 0.16]:
			_obbox(Vector3(x, FLOOR_Y + 0.225, z) + b * Vector3(lx, 0, lz), Vector3(0.045, 0.45, 0.045), Vector3(0, yaw_deg, 0))
	for lx in [-0.16, 0.16]:
		_obbox(Vector3(x, FLOOR_Y + 0.68, z) + b * Vector3(lx, 0, -0.18), Vector3(0.045, 0.44, 0.045), Vector3(0, yaw_deg, 0))


func _barrel_v(x: float, by: float, z: float) -> void:
	_use("Mat_Timber")
	_frustum("y", Vector3(x, 0.0, z), by, by + 0.45, 0.30, 0.36, 10, true, false)
	_frustum("y", Vector3(x, 0.0, z), by + 0.45, by + 0.90, 0.36, 0.30, 10, false, true)
	_use("Prop_Iron")
	_frustum("y", Vector3(x, 0.0, z), by + 0.16, by + 0.21, 0.33, 0.34, 10, false, false)
	_frustum("y", Vector3(x, 0.0, z), by + 0.69, by + 0.74, 0.34, 0.33, 10, false, false)


func _barrel_h_z(x: float, by: float, z: float) -> void:
	# Barrel tidur menghadap +Z (dengan sabuk besi & keran kecil di depan)
	var cy := by + 0.36
	_use("Mat_Timber")
	_frustum("z", Vector3(x, cy, 0.0), z - 0.45, z, 0.30, 0.36, 10, true, false)
	_frustum("z", Vector3(x, cy, 0.0), z, z + 0.45, 0.36, 0.30, 10, false, true)
	_use("Prop_Iron")
	_frustum("z", Vector3(x, cy, 0.0), z - 0.28, z - 0.23, 0.33, 0.34, 10, false, false)
	_frustum("z", Vector3(x, cy, 0.0), z + 0.23, z + 0.28, 0.34, 0.33, 10, false, false)
	_use("Prop_Gold")
	_frustum("z", Vector3(x, cy - 0.12, 0.0), z + 0.45, z + 0.56, 0.032, 0.025, 6, true, true)


func _bucket(x: float, by: float, z: float) -> void:
	_use("Mat_Timber")
	_frustum("y", Vector3(x, 0.0, z), by, by + 0.34, 0.15, 0.19, 8, true, true)
	_use("Prop_Iron")
	_frustum("y", Vector3(x, 0.0, z), by + 0.22, by + 0.26, 0.185, 0.19, 8, false, false)


func _bucket_tall(x: float, by: float, z: float) -> void:
	_use("Mat_Wood_Warm")
	_frustum("y", Vector3(x, 0.0, z), by, by + 0.34, 0.125, 0.155, 10, true, false)
	_use("Mat_Timber")
	_frustum("y", Vector3(x, 0.0, z), by + 0.31, by + 0.34, 0.156, 0.158, 10, true, true)
	_frustum("y", Vector3(x, 0.0, z), by + 0.06, by + 0.095, 0.132, 0.135, 10, false, false)
	_frustum("y", Vector3(x, 0.0, z), by + 0.18, by + 0.215, 0.144, 0.147, 10, false, false)


func _bucket_rope(x: float, by: float, z: float) -> void:
	_use("Mat_Timber")
	_frustum("y", Vector3(x, 0.0, z), by, by + 0.24, 0.115, 0.14, 10, true, false)
	_frustum("y", Vector3(x, 0.0, z), by + 0.21, by + 0.24, 0.142, 0.144, 10, true, true)
	# 2 kuping kayu di kiri-kanan bibir ember
	_pbox(Vector3(x - 0.155, by + 0.20, z - 0.025), Vector3(x - 0.125, by + 0.30, z + 0.025))
	_pbox(Vector3(x + 0.125, by + 0.20, z - 0.025), Vector3(x + 0.155, by + 0.30, z + 0.025))
	# Tali pegangan melengkung di depan (seperti ember kanan di gambar referensi 1)
	_use("Prop_Cloth")
	var prev := Vector3(x - 0.14, by + 0.27, z)
	for i in range(1, 7):
		var t := float(i) / 6.0
		var ang := t * PI
		var cur := Vector3(x - cos(ang) * 0.14, by + 0.27 - sin(ang) * 0.10, z + sin(ang) * 0.15)
		_beam_between(prev, cur, 0.022, 0.022)
		prev = cur


func _bench_with_round_hole(x0: float, x1: float, z0: float, z1: float,
		y0: float, y1: float, cx: float, cz: float, r: float, segs: int) -> void:
	# Bidang atas dengan lubang bulat nyata + sudut persegi tepat (100% rapat tanpa celah sudut)
	var angles: Array = []
	for i in segs:
		angles.append(TAU * float(i) / float(segs))
	for corner in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]:
		var ang := atan2(corner.y - cz, corner.x - cx)
		if ang < 0.0:
			ang += TAU
		angles.append(ang)
	angles.sort()

	var n := angles.size()
	for i in n:
		var a0: float = angles[i]
		var a1: float = angles[(i + 1) % n]
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var i0 := Vector3(cx + d0.x * r, y1, cz + d0.y * r)
		var i1 := Vector3(cx + d1.x * r, y1, cz + d1.y * r)
		var o0_2d := _ray_rect_hit(Vector2(cx, cz), d0, x0, x1, z0, z1)
		var o1_2d := _ray_rect_hit(Vector2(cx, cz), d1, x0, x1, z0, z1)
		var o0 := Vector3(o0_2d.x, y1, o0_2d.y)
		var o1 := Vector3(o1_2d.x, y1, o1_2d.y)
		# Muka atas (normal +Y)
		_poly([i0, o0, o1, i1], Vector3((i0.x + o1.x) * 0.5, y1 - 1.0, (i0.z + o1.z) * 0.5))
		# Bibir dalam lubang (normal menghadap ke pusat lubang)
		var i0b := Vector3(i0.x, y0, i0.z)
		var i1b := Vector3(i1.x, y0, i1.z)
		var dm := (d0 + d1) * 0.5
		_poly([i0, i1, i1b, i0b], Vector3((i0.x + i1.x) * 0.5 + dm.x, (y0 + y1) * 0.5, (i0.z + i1.z) * 0.5 + dm.y))


func _ray_rect_hit(origin: Vector2, dir: Vector2, x0: float, x1: float, z0: float, z1: float) -> Vector2:
	var tx := INF
	var tz := INF
	if absf(dir.x) > 0.0001:
		tx = ((x1 if dir.x > 0.0 else x0) - origin.x) / dir.x
	if absf(dir.y) > 0.0001:
		tz = ((z1 if dir.y > 0.0 else z0) - origin.y) / dir.y
	return origin + dir * minf(tx, tz)


func _crate(x: float, by: float, z: float, sz: float) -> void:
	var h := sz * 0.5
	_use("Mat_Wood_Warm")
	_pbox(Vector3(x - h, by, z - h), Vector3(x + h, by + sz, z + h))
	_use("Mat_Timber")
	_pbox(Vector3(x - h - 0.02, by, z - h - 0.02), Vector3(x + h + 0.02, by + 0.08, z + h + 0.02))
	_pbox(Vector3(x - h - 0.02, by + sz - 0.08, z - h - 0.02), Vector3(x + h + 0.02, by + sz, z + h + 0.02))


func _sack(x: float, by: float, z: float, r: float) -> void:
	_use("Prop_Cloth")
	_frustum("y", Vector3(x, 0.0, z), by, by + r * 1.9, r, r * 0.72, 8, true, false)
	_frustum("y", Vector3(x, 0.0, z), by + r * 1.9, by + r * 2.4, r * 0.72, r * 0.38, 8, false, true)


func _firewood_stack(x: float, by: float, z: float, along_x: bool) -> void:
	_use("Mat_Timber")
	for row in 3:
		var count := 4 - row
		for i in count:
			var off := (float(i) - float(count - 1) * 0.5) * 0.20
			var cy := by + 0.10 + float(row) * 0.17
			if along_x:
				_frustum("z", Vector3(x + off, cy, 0.0), z - 0.36, z + 0.36, 0.095, 0.095, 6, true, true)
			else:
				_frustum("x", Vector3(0.0, cy, z + off), x - 0.36, x + 0.36, 0.095, 0.095, 6, true, true)


func _bottle(x: float, y: float, z: float) -> void:
	_frustum("y", Vector3(x, 0.0, z), y, y + 0.20, 0.045, 0.045, 6, true, false)
	_frustum("y", Vector3(x, 0.0, z), y + 0.20, y + 0.30, 0.018, 0.016, 6, false, true)


func _candle(x: float, y: float, z: float) -> void:
	_use("Prop_Cloth")
	_frustum("y", Vector3(x, 0.0, z), y, y + 0.14, 0.032, 0.028, 6, true, true)
	_use("Prop_Lantern")
	_frustum("y", Vector3(x, 0.0, z), y + 0.14, y + 0.22, 0.028, 0.008, 6, true, true)


func _lantern_ext(x: float, z: float, y_arm: float, from_post: bool) -> void:
	_use("Prop_Iron")
	if from_post:
		_pbox(Vector3(x - 0.04, y_arm, POST_Z), Vector3(x + 0.04, y_arm + 0.07, z + 0.04))
	else:
		_pbox(Vector3(x - 0.04, y_arm, minf(z, Z1 if z > 0.0 else Z0)),
			Vector3(x + 0.04, y_arm + 0.07, maxf(z, Z1 if z > 0.0 else Z0)))
	_frustum("y", Vector3(x, 0.0, z), y_arm - 0.10, y_arm, 0.18, 0.06, 4, true, true)
	_frustum("y", Vector3(x, 0.0, z), y_arm - 0.56, y_arm - 0.46, 0.03, 0.15, 4, true, true)
	_use("Prop_Lantern")
	_pbox(Vector3(x - 0.12, y_arm - 0.46, z - 0.12), Vector3(x + 0.12, y_arm - 0.10, z + 0.12))


func _sconce(x: float, y: float, z: float, dir: float) -> void:
	var lz := z + dir * 0.28
	_use("Prop_Iron")
	_pbox(Vector3(x - 0.08, y - 0.10, minf(z, z + dir * 0.04)), Vector3(x + 0.08, y + 0.10, maxf(z, z + dir * 0.04)))
	_pbox(Vector3(x - 0.03, y + 0.04, minf(z, lz)), Vector3(x + 0.03, y + 0.09, maxf(z, lz)))
	_frustum("y", Vector3(x, 0.0, lz), y - 0.05, y + 0.06, 0.14, 0.04, 4, true, true)
	_use("Prop_Lantern")
	_pbox(Vector3(x - 0.09, y - 0.34, lz - 0.09), Vector3(x + 0.09, y - 0.05, lz + 0.09))


func _hang_lantern(x: float, z: float, y_top: float) -> void:
	_use("Prop_Iron")
	_frustum("y", Vector3(x, 0.0, z), y_top - 0.38, y_top, 0.018, 0.018, 6, true, true)
	_frustum("y", Vector3(x, 0.0, z), y_top - 0.46, y_top - 0.36, 0.16, 0.04, 4, true, true)
	_frustum("y", Vector3(x, 0.0, z), y_top - 0.84, y_top - 0.76, 0.03, 0.13, 4, true, true)
	_use("Prop_Lantern")
	_pbox(Vector3(x - 0.10, y_top - 0.76, z - 0.10), Vector3(x + 0.10, y_top - 0.46, z + 0.10))


# ============================================================
# PRIMITIF GEOMETRI + UV RAPI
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
		[p000, p001, p011, p010], [p100, p110, p111, p101], [p000, p100, p101, p001],
		[p010, p011, p111, p110], [p000, p010, p110, p100], [p001, p101, p111, p011],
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
		[p000, p001, p011, p010], [p100, p110, p111, p101], [p000, p100, p101, p001],
		[p010, p011, p111, p110], [p000, p010, p110, p100], [p001, p101, p111, p011],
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


func _frustum(axis: String, c: Vector3, a0: float, a1: float, r0: float, r1: float, seg: int, cap0: bool, cap1: bool) -> void:
	var ring0 := _ring(axis, a0, c, r0, seg)
	var ring1 := _ring(axis, a1, c, r1, seg)
	var mid := _pt(axis, (a0 + a1) * 0.5, c)
	for i in seg:
		var j := (i + 1) % seg
		_poly([ring0[i], ring0[j], ring1[j], ring1[i]], mid)
	if cap0:
		_poly(ring0, mid)
	if cap1:
		_poly(ring1, mid)


func _pt(axis: String, along: float, c: Vector3) -> Vector3:
	if axis == "y":
		return Vector3(c.x, along, c.z)
	if axis == "x":
		return Vector3(along, c.y, c.z)
	return Vector3(c.x, c.y, along)


func _ring(axis: String, along: float, c: Vector3, r: float, seg: int) -> Array:
	var out: Array = []
	for i in seg:
		var t := TAU * float(i) / float(seg)
		var u := cos(t) * r
		var w := sin(t) * r
		if axis == "y":
			out.append(Vector3(c.x + u, along, c.z + w))
		elif axis == "x":
			out.append(Vector3(along, c.y + u, c.z + w))
		else:
			out.append(Vector3(c.x + u, c.y + w, along))
	return out


func _uv_box(pos: Vector3, n: Vector3) -> Vector2:
	var ax := absf(n.x)
	var ay := absf(n.y)
	var az := absf(n.z)
	if ay >= ax and ay >= az:
		return Vector2(pos.x, pos.z) / UV_TILE_METERS
	if ax >= az:
		return Vector2(pos.z, -pos.y) / UV_TILE_METERS
	return Vector2(pos.x, -pos.y) / UV_TILE_METERS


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
