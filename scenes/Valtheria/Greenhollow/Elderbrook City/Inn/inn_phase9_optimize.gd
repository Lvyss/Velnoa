@tool
extends EditorScript
## inn_phase9_optimize.gd -- Fase 9: Optimisasi & Integrasi Penginapan E-07
## Dapat dijalankan ulang kapan saja setelah revisi inn_v2_builder.gd / inn_props_builder.gd.
##
## Yang dilakukan:
##   1. Collision lengkap & ringan (BoxShape3D sederhana, BUKAN trimesh berat):
##        - Lantai L1, Teras, Lantai L2 (lubang tangga L presisi), Ramp Tangga L + Landing
##        - Dinding luar L1 (bukaan pintu depan & pintu belakang bebas jalan!)
##        - Dinding luar L2 (Utara, Barat, Timur) + partisi lorong L2 (3 bukaan pintu portal bebas!)
##        - Pagar balustrade L2 (cegah pemain jatuh ke lubang tangga)
##        - Sekat gudang & kamar mandi medieval (bukaan pintu bebas jalan!)
##        - Tiang teras, perapian, konter bar, 15 meja lobi, barrel corner, bak mandi & privy
##   2. Optimisasi Distance Culling / Visibility Range:
##        - Bangunan utama: visibility_range_end = 180 m
##        - PropsMesh: visibility_range_end = 55 m (+ cast_shadow OFF untuk hemat shadow pass)
##        - Semua OmniLight3D (interior + lentera luar): distance_fade 32..44 m, shadow OFF
##   3. Share 1 BoxMesh untuk PortalDoor_1..3 + beri grup "inn_portal_doors" (siap Seamless Portal)
##   4. Audit akhir: draw call dasar, segitiga, jumlah collider, pivot/scale, & cek kebersihan node

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/"
const INN_PATH := OUT_DIR + "Inn.tscn"
const PROPS_PATH := OUT_DIR + "InnProps.tscn"

# Konstanta presisi selaras inn_v2_builder.gd & inn_props_builder.gd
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
const TERR_X0 := -12.15
const TERR_X1 := 12.15
const TERR_Z1 := 11.45
const TERR_FLOOR_Y := 0.12
const POST_Z := 10.95
const POST_XS := [-11.55, -6.65, -2.20, 2.20, 6.65, 11.55]

const FRONT_DOOR_HALF := 1.05
const BACK_DOOR_X0 := -4.20
const BACK_DOOR_X1 := -2.80

const STAIR_W := 1.70
const STAIR_TREAD := 0.31
const STAIR_F1_N := 8
const STAIR_F2_N := 10
const STAIR_F1_X0 := -11.55
const STAIR_F1_X1 := STAIR_F1_X0 + STAIR_W
const STAIR_Z0 := -7.55
const STAIR_Z1 := STAIR_Z0 + STAIR_W
const STAIR_F1_Z_START := STAIR_Z1 + STAIR_F1_N * STAIR_TREAD
const STAIR_F2_X1 := STAIR_F1_X1 + STAIR_F2_N * STAIR_TREAD
const STAIR_LANDING_Y := FLOOR_Y + (FLOOR2_Y - FLOOR_Y) * float(STAIR_F1_N) / float(STAIR_F1_N + STAIR_F2_N)
const STAIR_CUT1_Z := -4.25

const BATH_X0 := 5.60
const BATH_X1 := X1 - T_BATU
const BATH_Z0 := Z0 + T_BATU
const BATH_Z1 := -4.20
const GUD_X0 := -1.58
const GUD_X1 := BATH_X0
const GUD_Z0 := BATH_Z0
const GUD_Z1 := BATH_Z1
const GUD_DOOR_X0 := 3.70
const GUD_DOOR_X1 := 4.75
const BATH_DOOR_X0 := 6.50
const BATH_DOOR_X1 := 7.55

const HALL_WALL_Z0 := -3.15
const HALL_WALL_Z1 := -2.85
const BAY_CENTERS := [-7.6, 0.0, 7.6]
const PORTAL_DOOR_HALF := 0.62


func _run() -> void:
	print("=== inn_phase9_optimize: Optimisasi & Integrasi Akhir Inn E-07 ===")
	if not ResourceLoader.exists(INN_PATH):
		push_error("inn_phase9_optimize: Inn.tscn tidak ditemukan di %s" % INN_PATH)
		return

	# 1. Optimisasi InnProps.tscn (visibility range + shadow off pada props kecil + fade lampu)
	if ResourceLoader.exists(PROPS_PATH):
		_optimize_props_scene()
	else:
		push_warning("inn_phase9_optimize: InnProps.tscn tidak ditemukan, dilewati.")

	# 2. Optimisasi Inn.tscn (collision lengkap + visibility range + share PortalDoor mesh + fade lampu)
	var inn_ps := ResourceLoader.load(INN_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if inn_ps == null:
		push_error("inn_phase9_optimize: gagal memuat Inn.tscn")
		return
	var root := inn_ps.instantiate() as Node3D

	# Hapus node preview/helper kalau ada yang terbawa
	for bad_name in ["Preview", "RefGround_HapusSaatIntegrasi"]:
		var bad := root.get_node_or_null(bad_name)
		if bad != null:
			root.remove_child(bad)
			bad.free()

	# Bangunan utama: jarak pandang luas 180 m, tetap menerima & melempar bayangan
	var b_mi := root.get_node_or_null("Bangunan") as MeshInstance3D
	if b_mi != null:
		b_mi.visibility_range_end = 180.0
		b_mi.visibility_range_end_margin = 10.0
		b_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		b_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# Pasang ulang Props dari InnProps.tscn yang sudah teroptimisasi
	if ResourceLoader.exists(PROPS_PATH):
		var old_props := root.get_node_or_null("Props")
		if old_props != null:
			root.remove_child(old_props)
			old_props.free()
		var props_ps := ResourceLoader.load(PROPS_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
		if props_ps != null:
			var props_inst := props_ps.instantiate()
			props_inst.name = "Props"
			root.add_child(props_inst)
			props_inst.owner = root

	# Bagikan 1 BoxMesh untuk PortalDoor_1..3 + tandai grup untuk script Seamless Portal
	var portal_grp := root.get_node_or_null("PortalDoors")
	if portal_grp != null:
		var shared_mesh: Mesh = null
		for ch in portal_grp.get_children():
			if ch is MeshInstance3D and ch.name.begins_with("PortalDoor_"):
				if shared_mesh == null:
					shared_mesh = ch.mesh
				else:
					ch.mesh = shared_mesh
				if not ch.is_in_group("inn_portal_doors"):
					ch.add_to_group("inn_portal_doors", true)

	# Pasang node PortalSystem (Seamless Portal per-player) ke Inn.tscn
	var pm_path := OUT_DIR + "Portal/inn_portal_manager.gd"
	if ResourceLoader.exists(pm_path):
		var old_ps := root.get_node_or_null("PortalSystem")
		if old_ps != null:
			root.remove_child(old_ps)
			old_ps.free()
		var pm_node := Node3D.new()
		pm_node.name = "PortalSystem"
		pm_node.set_script(ResourceLoader.load(pm_path))
		root.add_child(pm_node)
		pm_node.owner = root

	# Fade jarak untuk lampu interior (matikan beban lampu saat pemain jauh > 44 m)
	var int_lights := root.get_node_or_null("InteriorLights")
	if int_lights != null:
		for ch in int_lights.get_children():
			if ch is OmniLight3D:
				ch.shadow_enabled = false
				ch.distance_fade_enabled = true
				ch.distance_fade_begin = 32.0
				ch.distance_fade_length = 12.0

	# Ganti StaticBody3D Collision dengan versi lengkap & terstruktur
	var old_col := root.get_node_or_null("Collision")
	if old_col != null:
		root.remove_child(old_col)
		old_col.free()
	var col_count := _build_full_collision(root)

	# Simpan kembali Inn.tscn
	var out_ps := PackedScene.new()
	var err := ERR_CANT_CREATE
	if out_ps.pack(root) == OK:
		err = ResourceSaver.save(out_ps, INN_PATH)

	# Laporan akhir Fase 9
	_print_final_report(root, col_count, err)
	root.free()

	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
		if err == OK:
			EditorInterface.open_scene_from_path(INN_PATH)


func _optimize_props_scene() -> void:
	var ps := ResourceLoader.load(PROPS_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if ps == null:
		return
	var p_root := ps.instantiate()
	var p_mi := p_root.get_node_or_null("PropsMesh") as MeshInstance3D
	if p_mi != null:
		# Distance culling props detail kecil di luar 55 m + matikan shadow pass props
		p_mi.visibility_range_end = 55.0
		p_mi.visibility_range_end_margin = 5.0
		p_mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in p_root.get_children():
		if ch is OmniLight3D:
			ch.shadow_enabled = false
			ch.distance_fade_enabled = true
			ch.distance_fade_begin = 30.0
			ch.distance_fade_length = 12.0
	var out_ps := PackedScene.new()
	if out_ps.pack(p_root) == OK:
		ResourceSaver.save(out_ps, PROPS_PATH)
	p_root.free()


# ============================================================
# COLLISION LENGKAP & RINGAN (BoxShape3D sederhana)
# ============================================================
func _build_full_collision(root: Node3D) -> int:
	var body := StaticBody3D.new()
	body.name = "Collision"
	root.add_child(body)
	body.owner = root
	var count := 0

	# --- 1. Lantai L1 & Teras ---
	count += _box(body, "FloorL1", Vector3(24.0, 0.40, 16.0), Vector3(0.0, FLOOR_Y - 0.20, 0.0))
	count += _box(body, "FloorPorch", Vector3(TERR_X1 - TERR_X0, 0.24, TERR_Z1 - Z1),
		Vector3((TERR_X0 + TERR_X1) * 0.5, TERR_FLOOR_Y - 0.12, (Z1 + TERR_Z1) * 0.5))

	# --- 2. Lantai L2 (presisi sesuai lubang tangga bentuk L) ---
	count += _box(body, "FloorL2_North", Vector3(LX1 - LX0, 0.20, STAIR_Z0 - LZ0),
		Vector3((LX0 + LX1) * 0.5, FLOOR2_Y - 0.10, (STAIR_Z0 + LZ0) * 0.5))
	count += _box(body, "FloorL2_East", Vector3(LX1 - STAIR_F2_X1, 0.20, STAIR_Z1 - STAIR_Z0),
		Vector3((STAIR_F2_X1 + LX1) * 0.5, FLOOR2_Y - 0.10, (STAIR_Z0 + STAIR_Z1) * 0.5))
	count += _box(body, "FloorL2_West", Vector3(STAIR_F1_X0 - LX0, 0.20, STAIR_CUT1_Z - STAIR_Z0),
		Vector3((LX0 + STAIR_F1_X0) * 0.5, FLOOR2_Y - 0.10, (STAIR_Z0 + STAIR_CUT1_Z) * 0.5))
	count += _box(body, "FloorL2_Mid", Vector3(LX1 - STAIR_F1_X1, 0.20, STAIR_CUT1_Z - STAIR_Z1),
		Vector3((STAIR_F1_X1 + LX1) * 0.5, FLOOR2_Y - 0.10, (STAIR_Z1 + STAIR_CUT1_Z) * 0.5))
	count += _box(body, "FloorL2_Front", Vector3(LX1 - LX0, 0.20, LZ1 - STAIR_CUT1_Z),
		Vector3((LX0 + LX1) * 0.5, FLOOR2_Y - 0.10, (LZ1 + STAIR_CUT1_Z) * 0.5))

	# --- 3. Ramp Tangga Bentuk L + Landing ---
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
	count += 1

	count += _box(body, "StairLanding", Vector3(STAIR_W, 0.22, STAIR_W),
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
	count += 1

	# --- 4. Dinding Luar L1 (bukaan pintu depan & belakang dibiarkan terbuka!) ---
	count += _span_x(body, "WallL1_FrontL", X0, -FRONT_DOOR_HALF, 0.0, H1, Z1 - T_BATU, Z1)
	count += _span_x(body, "WallL1_FrontR", FRONT_DOOR_HALF, X1, 0.0, H1, Z1 - T_BATU, Z1)
	count += _span_x(body, "WallL1_BackL", X0, BACK_DOOR_X0, 0.0, H1, Z0, Z0 + T_BATU)
	count += _span_x(body, "WallL1_BackR", BACK_DOOR_X1, X1, 0.0, H1, Z0, Z0 + T_BATU)
	count += _span_z(body, "WallL1_West", Z0, Z1, 0.0, H1, X0, X0 + T_BATU)
	count += _span_z(body, "WallL1_East", Z0, Z1, 0.0, H1, X1 - T_BATU, X1)

	# --- 5. Sekat Gudang & Kamar Mandi L1 (bukaan pintu bebas jalan!) ---
	count += _span_x(body, "WallGud_FrontL", GUD_X0, GUD_DOOR_X0, FLOOR_Y, H1, GUD_Z1 - 0.16, GUD_Z1)
	count += _span_x(body, "WallGud_FrontR", GUD_DOOR_X1, GUD_X1, FLOOR_Y, H1, GUD_Z1 - 0.16, GUD_Z1)
	count += _span_z(body, "WallGud_West", GUD_Z0, GUD_Z1 - 0.16, FLOOR_Y, H1, GUD_X0, GUD_X0 + 0.16)
	count += _span_x(body, "WallBath_FrontL", BATH_X0, BATH_DOOR_X0, FLOOR_Y, H1, BATH_Z1 - 0.16, BATH_Z1)
	count += _span_x(body, "WallBath_FrontR", BATH_DOOR_X1, BATH_X1, FLOOR_Y, H1, BATH_Z1 - 0.16, BATH_Z1)
	count += _span_z(body, "WallBath_West", BATH_Z0, BATH_Z1 - 0.16, FLOOR_Y, H1, BATH_X0, BATH_X0 + 0.16)

	# --- 6. Dinding Luar L2 + Partisi Lorong Portal L2 (3 bukaan pintu bebas!) ---
	count += _span_x(body, "WallL2_North", LX0, LX1, FLOOR2_Y, H2, LZ0, LZ0 + T_TIMBER)
	count += _span_z(body, "WallL2_West", LZ0, LZ1, FLOOR2_Y, H2, LX0, LX0 + T_TIMBER)
	count += _span_z(body, "WallL2_East", LZ0, LZ1, FLOOR2_Y, H2, LX1 - T_TIMBER, LX1)
	# Partisi lorong L2: tutup segmen antar 3 pintu portal
	var prev_x := LX0 + T_TIMBER
	for i in BAY_CENTERS.size():
		var xc: float = BAY_CENTERS[i]
		count += _span_x(body, "WallHall_%d" % i, prev_x, xc - PORTAL_DOOR_HALF,
			FLOOR2_Y, H2, HALL_WALL_Z0, HALL_WALL_Z1)
		prev_x = xc + PORTAL_DOOR_HALF
	count += _span_x(body, "WallHall_End", prev_x, LX1 - T_TIMBER, FLOOR2_Y, H2, HALL_WALL_Z0, HALL_WALL_Z1)

	# --- 7. Pagar Balustrade L2 (cegah pemain jatuh dari lubang tangga L) ---
	var rh := 1.05
	count += _box(body, "RailL2_North", Vector3(STAIR_F2_X1 - STAIR_F1_X0, rh, 0.14),
		Vector3((STAIR_F1_X0 + STAIR_F2_X1) * 0.5, FLOOR2_Y + rh * 0.5, STAIR_Z0))
	count += _box(body, "RailL2_SouthF2", Vector3(STAIR_F2_X1 - STAIR_F1_X1, rh, 0.14),
		Vector3((STAIR_F1_X1 + STAIR_F2_X1) * 0.5, FLOOR2_Y + rh * 0.5, STAIR_Z1))
	count += _box(body, "RailL2_EastF1", Vector3(0.14, rh, STAIR_CUT1_Z - STAIR_Z1),
		Vector3(STAIR_F1_X1, FLOOR2_Y + rh * 0.5, (STAIR_Z1 + STAIR_CUT1_Z) * 0.5))
	count += _box(body, "RailL2_SouthF1", Vector3(STAIR_F1_X1 - STAIR_F1_X0, rh, 0.14),
		Vector3((STAIR_F1_X0 + STAIR_F1_X1) * 0.5, FLOOR2_Y + rh * 0.5, STAIR_CUT1_Z))
	count += _box(body, "RailL2_West", Vector3(0.14, rh, STAIR_CUT1_Z - STAIR_Z0),
		Vector3(STAIR_F1_X0, FLOOR2_Y + rh * 0.5, (STAIR_Z0 + STAIR_CUT1_Z) * 0.5))

	# --- 8. Tiang Teras Depan (6 tiang) ---
	for i in POST_XS.size():
		var px: float = POST_XS[i]
		count += _box(body, "PorchPost_%d" % (i + 1), Vector3(0.36, 2.55, 0.36),
			Vector3(px, TERR_FLOOR_Y + 1.275, POST_Z))

	# --- 9. Blok Kasar Perabot Besar & Sedang (kursi tetap tembus agar tidak mudah nyangkut) ---
	count += _box(body, "Col_BarCounter", Vector3(0.95, 1.20, 6.10), Vector3(-9.75, FLOOR_Y + 0.60, 2.45))
	count += _box(body, "Col_BarBackShelf", Vector3(0.45, 2.48, 5.75), Vector3(-11.33, FLOOR_Y + 1.24, 2.30))
	for si in 5:
		count += _box(body, "Col_BarStool_%d" % (si + 1), Vector3(0.44, 0.82, 0.44),
			Vector3(-8.75, FLOOR_Y + 0.41, 0.25 + si * 1.05))
	count += _box(body, "Col_Fireplace", Vector3(1.35, 3.34, 2.20), Vector3(10.87, FLOOR_Y + 1.67, -0.80))
	count += _box(body, "Col_FirewoodIn", Vector3(0.76, 0.60, 0.82), Vector3(10.85, FLOOR_Y + 0.30, 0.95))
	count += _box(body, "Col_Washtub", Vector3(1.80, 0.80, 1.80), Vector3(10.15, FLOOR_Y + 0.40, -6.15))
	count += _box(body, "Col_PrivyBench", Vector3(1.39, 0.52, 0.83), Vector3(6.455, FLOOR_Y + 0.26, -7.135))
	count += _box(body, "Col_PrivyScreen", Vector3(0.12, 1.80, 1.40), Vector3(7.195, FLOOR_Y + 0.90, -6.80))
	count += _box(body, "Col_Washstand", Vector3(1.02, 0.82, 0.62), Vector3(8.15, FLOOR_Y + 0.41, -7.15))
	count += _box(body, "Col_BathBucket", Vector3(0.38, 0.36, 0.38), Vector3(9.05, FLOOR_Y + 0.18, -6.90))
	count += _box(body, "Col_BathStool", Vector3(0.40, 0.42, 0.46), Vector3(9.29, FLOOR_Y + 0.21, -5.425))
	count += _box(body, "Col_BarrelRack", Vector3(1.60, 1.45, 0.85), Vector3(-5.65, FLOOR_Y + 0.725, -7.00))
	count += _box(body, "Col_ConsoleL2", Vector3(5.60, 0.86, 0.62), Vector3(0.0, FLOOR2_Y + 0.43, -7.65))

	# 8 Barrel bir berdiri di sudut tangga & pintu belakang
	var b_idx := 0
	for bp in [Vector2(-10.75, -6.75), Vector2(-9.15, -6.75), Vector2(-8.40, -6.85),
			Vector2(-7.65, -6.65), Vector2(-6.95, -6.80), Vector2(-8.20, -5.80),
			Vector2(-2.12, -7.00), Vector2(-2.12, -6.15)]:
		b_idx += 1
		count += _box(body, "Col_BarrelIn_%d" % b_idx, Vector3(0.70, 0.92, 0.70),
			Vector3(bp.x, FLOOR_Y + 0.46, bp.y))

	# Gudang L1 (rak, 3 tong, peti bertumpuk, 2 karung)
	count += _box(body, "Col_GudShelfL", Vector3(1.80, 2.24, 0.52), Vector3(-0.30, FLOOR_Y + 1.12, GUD_Z0 + 0.30))
	count += _box(body, "Col_GudShelfR", Vector3(2.25, 2.24, 0.52), Vector3(3.925, FLOOR_Y + 1.12, GUD_Z0 + 0.30))
	var g_idx := 0
	for gp in [Vector2(-0.85, -5.2), Vector2(-0.10, -5.2), Vector2(0.65, -5.2)]:
		g_idx += 1
		count += _box(body, "Col_GudBarrel_%d" % g_idx, Vector3(0.70, 0.92, 0.70),
			Vector3(gp.x, FLOOR_Y + 0.46, gp.y))
	count += _box(body, "Col_GudCrates", Vector3(0.84, 1.36, 0.84), Vector3(1.55, FLOOR_Y + 0.68, -5.30))
	count += _box(body, "Col_GudSack_1", Vector3(0.56, 0.65, 0.56), Vector3(2.55, FLOOR_Y + 0.325, -5.20))
	count += _box(body, "Col_GudSack_2", Vector3(0.50, 0.58, 0.50), Vector3(3.05, FLOOR_Y + 0.29, -5.40))

	# 15 meja lobi (blok meja saja; 60 kursi sengaja tanpa collision agar mudah dilewati)
	var t_idx := 0
	for mx in [-5.75, -2.65, 2.65, 5.75, 8.85]:
		for mz in [-1.15, 2.05, 5.25]:
			t_idx += 1
			count += _box(body, "Col_Table_%d" % t_idx, Vector3(1.38, 0.78, 1.10),
				Vector3(mx, FLOOR_Y + 0.39, mz))

	# --- 10. Props Eksterior (semua barang halaman solid) ---
	count += _box(body, "Col_ExtPump", Vector3(0.90, 1.50, 0.90), Vector3(-11.20, 0.75, 13.30))
	count += _box(body, "Col_ExtPicnic", Vector3(2.55, 0.84, 2.15), Vector3(-6.60, 0.42, 13.20))
	count += _box(body, "Col_ExtBenchL", Vector3(2.32, 0.52, 0.58), Vector3(-8.50, 0.38, 8.75))
	count += _box(body, "Col_ExtBenchR", Vector3(2.32, 0.52, 0.58), Vector3(4.80, 0.38, 8.75))
	count += _box(body, "Col_ExtPlanterL", Vector3(1.80, 0.72, 0.84), Vector3(-2.80, 0.36, TERR_Z1 + 0.52))
	count += _box(body, "Col_ExtPlanterR", Vector3(1.80, 0.72, 0.84), Vector3(2.80, 0.36, TERR_Z1 + 0.52))
	count += _box(body, "Col_ExtHitching", Vector3(3.00, 1.08, 0.22), Vector3(8.29, 0.54, 13.09))
	count += _box(body, "Col_ExtTrough", Vector3(1.64, 0.58, 0.80), Vector3(11.40, 0.29, 12.975))
	count += _box(body, "Col_ExtWoodR", Vector3(0.76, 0.60, 0.82), Vector3(12.70, 0.30, -1.20))
	count += _box(body, "Col_ExtWoodB", Vector3(0.82, 0.60, 0.76), Vector3(0.0, 0.30, -8.80))
	count += _box(body, "Col_ExtCrate_1", Vector3(0.80, 0.80, 0.80), Vector3(3.20, 0.40, -8.90))
	count += _box(body, "Col_ExtCrate_2", Vector3(0.64, 0.64, 0.64), Vector3(3.95, 0.32, -8.90))
	var eb_idx := 0
	for ep in [Vector2(13.0, 5.2), Vector2(13.1, 4.2), Vector2(12.9, -5.0),
			Vector2(-12.9, 4.6), Vector2(-7.2, -8.8), Vector2(11.65, -8.65)]:
		eb_idx += 1
		count += _box(body, "Col_ExtBarrel_%d" % eb_idx, Vector3(0.70, 0.92, 0.70),
			Vector3(ep.x, 0.46, ep.y))
	var es_idx := 0
	for sp in [Vector2(13.0, 2.3), Vector2(13.4, 2.9), Vector2(-6.2, -8.8)]:
		es_idx += 1
		count += _box(body, "Col_ExtSack_%d" % es_idx, Vector3(0.58, 0.66, 0.58),
			Vector3(sp.x, 0.33, sp.y))

	return count


func _span_x(body: StaticBody3D, nm: String, x0: float, x1: float,
		y0: float, y1: float, z0: float, z1: float) -> int:
	if x1 <= x0 + 0.01:
		return 0
	return _box(body, nm, Vector3(x1 - x0, y1 - y0, z1 - z0),
		Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5))


func _span_z(body: StaticBody3D, nm: String, z0: float, z1: float,
		y0: float, y1: float, x0: float, x1: float) -> int:
	if z1 <= z0 + 0.01:
		return 0
	return _box(body, nm, Vector3(x1 - x0, y1 - y0, z1 - z0),
		Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5))


func _box(body: StaticBody3D, nm: String, size: Vector3, pos: Vector3) -> int:
	var cs := CollisionShape3D.new()
	cs.name = nm
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)
	cs.owner = body.get_parent()
	return 1


func _print_final_report(root: Node3D, col_count: int, save_err: int) -> void:
	var b_mi := root.get_node_or_null("Bangunan") as MeshInstance3D
	var b_surfs := b_mi.mesh.get_surface_count() if b_mi and b_mi.mesh else 0
	var b_tris := int(b_mi.mesh.get_faces().size() / 3) if b_mi and b_mi.mesh else 0

	var p_mi := root.get_node_or_null("Props/PropsMesh") as MeshInstance3D
	var p_surfs := p_mi.mesh.get_surface_count() if p_mi and p_mi.mesh else 0
	var p_tris := int(p_mi.mesh.get_faces().size() / 3) if p_mi and p_mi.mesh else 0

	print("--- LAPORAN AKHIR FASE 9 (INN E-07) ---")
	print("Simpan Inn.tscn       : %s" % ("OK" if save_err == OK else error_string(save_err)))
	print("Bangunan (jauh >55 m) : %d surface | %d tris | vis_end=180 m" % [b_surfs, b_tris])
	print("Props    (dekat <55 m): %d surface | %d tris | vis_end=55 m | shadow=OFF" % [p_surfs, p_tris])
	print("Total draw call dasar : %d (budget <= 30 -> %s)" % [b_surfs + p_surfs, "AMAN" if (b_surfs + p_surfs) <= 30 else "LEBIH!"])
	print("Total segitiga        : %d tris" % (b_tris + p_tris))
	print("Collision Box/Ramp    : %d shape sederhana" % col_count)
	print("Portal doors ready    : %s" % str(root.get_node_or_null("PortalDoors") != null))
	print("---------------------------------------")
