@tool
extends EditorScript
## inn_builder.gd -- Penginapan 24 x 16 m (dormer bay maju melewati tepi atap)

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/"
const MESH_PATH := OUT_DIR + "inn_mesh.res"
const SCENE_PATH := OUT_DIR + "inn_blockout.tscn"
const INCLUDE_PREVIEW := true
const OLD_FILES := ["inn_blockout.res", "inn_atap_mesh.res", "inn_props_interior.res", "inn_props_exterior.res"]

# --- Plot ---
const PLOT_X0 := -16.0
const PLOT_X1 := 16.0
const PLOT_Z0 := -12.0
const PLOT_Z1 := 15.0

# --- Bangunan 24 x 16 m ---
const X0 := -12.0
const X1 := 12.0
const Z0 := -8.0
const Z1 := 8.0
const H1 := 3.5
const H2 := 6.6
const RIDGE := 10.0
const CHIM_TOP := 11.0
const OVERHANG := 0.35
const T_BATU := 0.4
const T_TIMBER := 0.3
const FLOOR_Y := 0.15
const FLOOR2_Y := 3.65

const ROOF_RX := 13.0
const ROOF_RZ := 9.0

# --- Dormer bay depan (dimajukan melewati tepi atap utama) ---
const BAY_CENTERS := [-7.7, 0.0, 7.7]
const BAY_BW := 2.0
const BAY_ZF := 9.30
const BAY_ZB := 6.0
const BAY_YB := 3.35
const BAY_YT := 6.45
const BAY_YP := 8.10

# --- Teras depan ---
const TERR_X0 := -11.0
const TERR_X1 := 11.0
const TERR_Z1 := 11.4

# --- Tangga L1 ---
const STAIR_X0 := -10.6
const STAIR_X1 := -6.6
const STAIR_Z0 := -7.4
const STAIR_Z1 := -5.6
const STAIR_N := 16

# --- Gudang L1 ---
const GUD_X0 := -6.5
const GUD_X1 := -4.1
const GUD_Z0 := -7.6
const GUD_Z1 := -5.6

var _sts: Dictionary = {}
var _st: SurfaceTool
var _mats: Dictionary = {}


func _run() -> void:
	print("=== inn_builder: Generate Penginapan (dormer bay maju melewati atap) ===")
	_sts.clear()
	_st = null
	_mats.clear()
	_build_all()

	var mesh := ArrayMesh.new()
	for nm in _sts:
		var st: SurfaceTool = _sts[nm]
		st.commit(mesh)
		var idx := mesh.get_surface_count() - 1
		var sname := String(nm)
		mesh.surface_set_name(idx, sname)
		mesh.surface_set_material(idx, _get_mat(sname))
	_sts.clear()
	_st = null
	_mats.clear()

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	for f in OLD_FILES:
		var p: String = OUT_DIR + f
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	var err_mesh := ResourceSaver.save(mesh, MESH_PATH)
	if err_mesh != OK:
		push_error("inn_builder: gagal menyimpan %s (%s)" % [MESH_PATH, error_string(err_mesh)])
		return
	mesh.take_over_path(MESH_PATH)

	var root := Node3D.new()
	root.name = "Inn"
	var mi := MeshInstance3D.new()
	mi.name = "Bangunan"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	_add_collision(root)
	if INCLUDE_PREVIEW:
		_add_preview(root)

	var ps := PackedScene.new()
	var perr := ps.pack(root)
	var err_scene := ERR_CANT_CREATE
	if perr == OK:
		err_scene = ResourceSaver.save(ps, SCENE_PATH)
	else:
		push_error("inn_builder: gagal pack scene (%s)" % error_string(perr))
	root.free()

	var tris: int = mesh.get_faces().size() / 3
	print("Surface: %d | Segitiga: %d" % [mesh.get_surface_count(), tris])
	print("Mesh : %s -> %s" % [MESH_PATH, "OK" if err_mesh == OK else "GAGAL"])
	print("Scene: %s -> %s" % [SCENE_PATH, "OK" if err_scene == OK else "GAGAL"])

	if Engine.is_editor_hint():
		var edited := EditorInterface.get_edited_scene_root()
		if edited and edited.scene_file_path == SCENE_PATH:
			push_warning("inn_builder: inn_blockout.tscn sedang terbuka; tutup dulu sebelum Run ulang.")
		EditorInterface.get_resource_filesystem().scan()
		if err_scene == OK:
			EditorInterface.open_scene_from_path(SCENE_PATH)


func _add_preview(root: Node) -> void:
	var pv := Node3D.new()
	pv.name = "Preview"
	root.add_child(pv)
	pv.owner = root

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.74, 0.82, 0.90)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.82, 0.88)
	env.ambient_light_energy = 0.78
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.name = "PreviewEnv"
	we.environment = env
	pv.add_child(we)
	we.owner = root

	var sun := DirectionalLight3D.new()
	sun.name = "PreviewSun"
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	pv.add_child(sun)
	sun.owner = root

	var cam := Camera3D.new()
	cam.name = "PreviewCam"
	cam.fov = 60.0
	cam.near = 0.1
	cam.far = 250.0
	cam.transform = Transform3D(Basis.IDENTITY, Vector3(19.0, 13.0, 25.0)).looking_at(Vector3(0.0, 4.2, 2.0), Vector3.UP)
	cam.current = true
	pv.add_child(cam)
	cam.owner = root


# ============================================================
# COLLISION DASAR
# ============================================================
func _add_collision(root: Node) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	root.add_child(body)
	body.owner = root

	_add_box_col(body, Vector3(24.0, 1.0, 16.0), Vector3(0.0, FLOOR_Y - 0.5, 0.0))
	_add_box_col(body, Vector3(TERR_X1 - TERR_X0, 0.4, TERR_Z1 - Z1),
		Vector3((TERR_X0 + TERR_X1) * 0.5, 0.18 - 0.2, (Z1 + TERR_Z1) * 0.5))

	var lx0 := X0 - OVERHANG
	var lx1 := X1 + OVERHANG
	var lz0 := Z0 - OVERHANG
	var lz_front := BAY_ZF + 0.10
	_add_box_col(body, Vector3(lx1 - lx0, 0.3, lz_front - STAIR_Z1),
		Vector3((lx0 + lx1) * 0.5, FLOOR2_Y - 0.15, (lz_front + STAIR_Z1) * 0.5))
	_add_box_col(body, Vector3(lx1 - lx0, 0.3, STAIR_Z0 - lz0),
		Vector3((lx0 + lx1) * 0.5, FLOOR2_Y - 0.15, (STAIR_Z0 + lz0) * 0.5))
	_add_box_col(body, Vector3(STAIR_X0 - lx0, 0.3, STAIR_Z1 - STAIR_Z0),
		Vector3((lx0 + STAIR_X0) * 0.5, FLOOR2_Y - 0.15, (STAIR_Z0 + STAIR_Z1) * 0.5))
	_add_box_col(body, Vector3(lx1 - STAIR_X1, 0.3, STAIR_Z1 - STAIR_Z0),
		Vector3((STAIR_X1 + lx1) * 0.5, FLOOR2_Y - 0.15, (STAIR_Z0 + STAIR_Z1) * 0.5))

	var dx := STAIR_X1 - STAIR_X0
	var dy := FLOOR2_Y - FLOOR_Y
	var ramp_len := sqrt(dx * dx + dy * dy)
	var ang := atan2(dy, dx)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(ramp_len, 0.2, STAIR_Z1 - STAIR_Z0)
	cs.shape = sh
	cs.position = Vector3((STAIR_X0 + STAIR_X1) * 0.5, (FLOOR_Y + FLOOR2_Y) * 0.5 - 0.05,
		(STAIR_Z0 + STAIR_Z1) * 0.5)
	cs.rotation = Vector3(0.0, 0.0, ang)
	body.add_child(cs)
	cs.owner = root


func _add_box_col(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)
	cs.owner = body.get_parent()


# ============================================================
# PALET MATERIAL
# ============================================================
func _get_mat(nm: String) -> StandardMaterial3D:
	if _mats.has(nm):
		return _mats[nm]
	var m := StandardMaterial3D.new()
	m.roughness = 0.9
	m.albedo_color = Color(0.55, 0.55, 0.55)

	match nm:
		"Alas":
			m.albedo_color = Color(0.36, 0.42, 0.23)
			m.roughness = 1.0
		"Lantai_Batu":
			m.albedo_color = Color(0.44, 0.43, 0.40)
			m.roughness = 0.95
		"Lantai_Kayu":
			m.albedo_color = Color(0.56, 0.41, 0.25)
		"Dinding_Batu":
			m.albedo_color = Color(0.47, 0.48, 0.46)
			m.roughness = 0.95
		"Dinding_Interior":
			m.albedo_color = Color(0.72, 0.66, 0.54)
		"Dinding_Timber":
			m.albedo_color = Color(0.87, 0.81, 0.66)
		"Detail_Timber_L2":
			m.albedo_color = Color(0.35, 0.21, 0.11)
		"Detail_Kayu_Jendela":
			m.albedo_color = Color(0.62, 0.44, 0.26)
		"Shutter_Kayu":
			m.albedo_color = Color(0.41, 0.25, 0.14)
		"Cerobong":
			m.albedo_color = Color(0.46, 0.46, 0.44)
			m.roughness = 0.95
		"Atap":
			m.albedo_color = Color(0.30, 0.34, 0.38)
			m.roughness = 0.85
		"Atap_Ridge":
			m.albedo_color = Color(0.64, 0.33, 0.22)
		"Dormer":
			m.albedo_color = Color(0.87, 0.81, 0.66)
		"Teras":
			m.albedo_color = Color(0.44, 0.29, 0.17)
		"Detail_Batu_L1":
			m.albedo_color = Color(0.54, 0.54, 0.52)
			m.roughness = 0.95
		"Detail_Kayu_L1":
			m.albedo_color = Color(0.39, 0.24, 0.13)
		"Detail_Besi_L1":
			m.albedo_color = Color(0.18, 0.18, 0.20)
			m.roughness = 0.55
			m.metallic = 0.5
		"Jendela_Kaca":
			m.albedo_color = Color(0.74, 0.88, 0.96, 0.26)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.08
			m.metallic = 0.05
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"Ext_Lentera", "Int_Lentera_Dalam":
			m.albedo_color = Color(1.0, 0.78, 0.34)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.68, 0.22)
			m.emission_energy_multiplier = 2.2
		"Ext_Papan_Nama":
			m.albedo_color = Color(0.50, 0.33, 0.18)
		"Ext_Bangku_Teras":
			m.albedo_color = Color(0.43, 0.27, 0.15)
		"Ext_Pagar":
			m.albedo_color = Color(0.50, 0.50, 0.48)
		"Ext_Jalur_Batu":
			m.albedo_color = Color(0.52, 0.52, 0.49)
		"Ext_Sumur":
			m.albedo_color = Color(0.48, 0.48, 0.47)
		"Ext_Pompa":
			m.albedo_color = Color(0.24, 0.26, 0.28)
			m.metallic = 0.4
			m.roughness = 0.6
		"Ext_Meja_Piknik", "Ext_Bangku_Piknik":
			m.albedo_color = Color(0.46, 0.30, 0.17)
		"Ext_Planter":
			m.albedo_color = Color(0.42, 0.27, 0.15)
		"Ext_Palang_Kuda":
			m.albedo_color = Color(0.42, 0.28, 0.16)
		"Ext_Bak_Air":
			m.albedo_color = Color(0.36, 0.24, 0.14)
		"Ext_Tong", "Int_Tong_Bir":
			m.albedo_color = Color(0.40, 0.25, 0.14)
		"Ext_Kayu_Bakar", "Int_Kayu_Bakar_L1":
			m.albedo_color = Color(0.48, 0.33, 0.19)
		"Ext_Peti", "Int_Gudang":
			m.albedo_color = Color(0.52, 0.37, 0.21)
		"Ext_Karung":
			m.albedo_color = Color(0.72, 0.64, 0.48)
		"Int_Bar", "Int_Meja", "Int_Meja_Kerja", "Int_Lemari", "Int_Stool":
			m.albedo_color = Color(0.46, 0.30, 0.17)
		"Int_Botol":
			m.albedo_color = Color(0.22, 0.45, 0.24)
			m.roughness = 0.4
		"Int_Kursi":
			m.albedo_color = Color(0.42, 0.27, 0.15)
		"Int_Meja_Props":
			m.albedo_color = Color(0.68, 0.52, 0.34)
		"Int_Tangga":
			m.albedo_color = Color(0.50, 0.34, 0.20)
		"Int_Perapian":
			m.albedo_color = Color(0.44, 0.44, 0.45)
		"Int_Wastafel", "Int_Bak_Mandi", "Int_Toilet":
			m.albedo_color = Color(0.78, 0.80, 0.80)
			m.roughness = 0.6
		"Int_Karpet", "Int_Karpet_L1":
			m.albedo_color = Color(0.50, 0.22, 0.17)
			m.roughness = 1.0
		"Int_Plafon_Beam":
			m.albedo_color = Color(0.38, 0.24, 0.13)
		"Int_Tempat_Tidur":
			m.albedo_color = Color(0.62, 0.42, 0.32)
		"Int_Besi_L1":
			m.albedo_color = Color(0.18, 0.18, 0.20)
			m.metallic = 0.5
			m.roughness = 0.55
		"Int_Bantal":
			m.albedo_color = Color(0.84, 0.80, 0.70)
			m.roughness = 1.0
		"Int_Tanaman":
			m.albedo_color = Color(0.25, 0.42, 0.20)
			m.roughness = 1.0
		"Int_Bunga_Merah":
			m.albedo_color = Color(0.82, 0.28, 0.24)
			m.roughness = 0.9
		"Int_Bunga_Kuning":
			m.albedo_color = Color(0.92, 0.78, 0.24)
			m.roughness = 0.9
		"Int_Buku":
			m.albedo_color = Color(0.30, 0.24, 0.18)
			m.roughness = 0.8

	_mats[nm] = m
	return m


# ============================================================
# BUILD SEMUA
# ============================================================
func _build_all() -> void:
	_use("Alas")
	_pbox(Vector3(PLOT_X0, -0.15, PLOT_Z0), Vector3(PLOT_X1, 0.0, PLOT_Z1))

	_use("Lantai_Batu")
	_pbox(Vector3(X0, 0.0, Z0), Vector3(X1, FLOOR_Y, Z1))

	_use("Lantai_Kayu")
	var lx0 := X0 - OVERHANG
	var lx1 := X1 + OVERHANG
	var lz0 := Z0 - OVERHANG
	var lz1 := Z1 + OVERHANG
	_pbox(Vector3(lx0, H1, STAIR_Z1), Vector3(lx1, FLOOR2_Y, lz1))
	_pbox(Vector3(lx0, H1, lz0), Vector3(lx1, FLOOR2_Y, STAIR_Z0))
	_pbox(Vector3(lx0, H1, STAIR_Z0), Vector3(STAIR_X0, FLOOR2_Y, STAIR_Z1))
	_pbox(Vector3(STAIR_X1, H1, STAIR_Z0), Vector3(lx1, FLOOR2_Y, STAIR_Z1))
	# lantai bay memanjang sampai BAY_ZF (9.30)
	for xc in BAY_CENTERS:
		_pbox(Vector3(xc - BAY_BW, H1, lz1), Vector3(xc + BAY_BW, FLOOR2_Y, BAY_ZF))

	_use("Dinding_Batu")
	_wall("x", Z1 - T_BATU, Z1, X0 + T_BATU, X1 - T_BATU, 0.0, H1,
		[[-0.9, 0.9, 0.0, 2.75], [-7.6, -6.2, 0.95, 2.85], [-5.0, -3.6, 0.95, 2.85],
		 [3.6, 5.0, 0.95, 2.85], [6.2, 7.6, 0.95, 2.85]])
	_wall("x", Z0, Z0 + T_BATU, X0 + T_BATU, X1 - T_BATU, 0.0, H1,
		[[-3.5, -2.3, 0.0, 2.4], [-7.0, -5.6, 0.95, 2.85], [6.8, 8.2, 0.95, 2.85]])
	_wall("z", X0, X0 + T_BATU, Z0 + T_BATU, Z1 - T_BATU, 0.0, H1,
		[[-5.5, -4.1, 0.95, 2.85], [5.9, 7.3, 0.95, 2.85]])
	_wall("z", X1 - T_BATU, X1, Z0 + T_BATU, Z1 - T_BATU, 0.0, H1,
		[[0.5, 1.9, 0.95, 2.85], [4.5, 5.9, 0.95, 2.85]])

	_use("Dinding_Timber")
	_wall("x", lz1 - T_TIMBER, lz1, lx0 + T_TIMBER, lx1 - T_TIMBER, H1, H2,
		[[-9.7, -5.7, H1, H2], [-2.0, 2.0, H1, H2], [5.7, 9.7, H1, H2]])
	_wall("x", lz0, lz0 + T_TIMBER, lx0 + T_TIMBER, lx1 - T_TIMBER, H1, H2,
		[[-6.0, -4.6, 4.55, 6.05], [4.6, 6.0, 4.55, 6.05]])
	_wall("z", lx0, lx0 + T_TIMBER, lz0 + T_TIMBER, lz1 - T_TIMBER, H1, H2,
		[[-5.0, -3.6, 4.55, 6.05], [2.5, 3.9, 4.55, 6.05]])
	_wall("z", lx1 - T_TIMBER, lx1, lz0 + T_TIMBER, lz1 - T_TIMBER, H1, H2,
		[[1.0, 2.4, 4.55, 6.05], [5.0, 6.4, 4.55, 6.05]])

	_use("Dinding_Interior")
	_wall("z", 4.9, 5.0, -7.6, -4.0, FLOOR_Y, H1, [[-6.6, -5.8, FLOOR_Y, FLOOR_Y + 2.0]])
	_wall("x", -4.1, -4.0, 5.0, X1 - T_BATU, FLOOR_Y, H1, [[6.0, 7.2, FLOOR_Y, 2.4]])
	_wall("x", GUD_Z1 - 0.1, GUD_Z1, GUD_X0, GUD_X1, FLOOR_Y, H1,
		[[-5.8, -4.8, FLOOR_Y, FLOOR_Y + 2.0]])
	_pbox(Vector3(GUD_X0, FLOOR_Y, GUD_Z0), Vector3(GUD_X0 + 0.1, H1, GUD_Z1))
	_pbox(Vector3(GUD_X1 - 0.1, FLOOR_Y, GUD_Z0), Vector3(GUD_X1, H1, GUD_Z1))

	_use("Dinding_Interior")
	_wall("x", -3.15, -2.85, lx0 + T_TIMBER, lx1 - T_TIMBER, FLOOR2_Y, H2,
		[[-8.7, -7.5, FLOOR2_Y, FLOOR2_Y + 2.1], [-0.6, 0.6, FLOOR2_Y, FLOOR2_Y + 2.1],
		 [7.5, 8.7, FLOOR2_Y, FLOOR2_Y + 2.1]])
	_pbox(Vector3(-4.15, FLOOR2_Y, -2.85), Vector3(-3.85, H2, lz1 - T_TIMBER))
	_pbox(Vector3(3.85, FLOOR2_Y, -2.85), Vector3(4.15, H2, lz1 - T_TIMBER))
	_wall("x", -5.35, -5.05, 7.0, lx1 - T_TIMBER, FLOOR2_Y, H2,
		[[8.0, 9.0, FLOOR2_Y, FLOOR2_Y + 2.1]])
	_pbox(Vector3(6.85, FLOOR2_Y, lz0 + T_TIMBER), Vector3(7.15, H2, -5.05))

	_use("Cerobong")
	_pbox(Vector3(11.45, 0.0, -3.8), Vector3(12.45, CHIM_TOP, -2.85))
	_pbox(Vector3(11.35, 9.15, -3.9), Vector3(12.55, 9.35, -2.75))
	_pbox(Vector3(11.30, CHIM_TOP - 0.2, -3.95), Vector3(12.60, CHIM_TOP, -2.70))

	_use("Atap")
	var rx0 := -ROOF_RX
	var rx1 := ROOF_RX
	var rz0 := -ROOF_RZ
	var rz1 := ROOF_RZ
	var fl := Vector3(rx0, H2, rz1)
	var fr := Vector3(rx1, H2, rz1)
	var bl := Vector3(rx0, H2, rz0)
	var br := Vector3(rx1, H2, rz0)
	var rl := Vector3(rx0, RIDGE, 0.0)
	var rr := Vector3(rx1, RIDGE, 0.0)
	_solid([[fl, fr, rr, rl], [bl, br, rr, rl], [bl, fl, rl], [fr, br, rr], [bl, br, fr, fl]],
		Vector3(0.0, (H2 + RIDGE) * 0.5, 0.0))
	_use("Atap_Ridge")
	var cx := -12.8
	while cx < 12.8:
		_pbox(Vector3(cx, RIDGE - 0.08, -0.22), Vector3(cx + 0.70, RIDGE + 0.14, 0.22))
		cx += 0.72

	for xc in BAY_CENTERS:
		_dormer_bay(xc)

	_detail_l1()
	_detail_l2_timber()

	_window_l2("x", -6.0, -4.6, 4.55, 6.05, lz0, lz0 + T_TIMBER, false)
	_window_l2("x", 4.6, 6.0, 4.55, 6.05, lz0, lz0 + T_TIMBER, false)
	_window_l2("z", -5.0, -3.6, 4.55, 6.05, lx0, lx0 + T_TIMBER, true)
	_window_l2("z", 2.5, 3.9, 4.55, 6.05, lx0, lx0 + T_TIMBER, true)
	_window_l2("z", 1.0, 2.4, 4.55, 6.05, lx1 - T_TIMBER, lx1, true)
	_window_l2("z", 5.0, 6.4, 4.55, 6.05, lx1 - T_TIMBER, lx1, true)

	_detail_interior_l1()
	_detail_interior_l2()

	_use("Ext_Pagar")
	_pbox(Vector3(PLOT_X0, 0.0, PLOT_Z1 - 0.5), Vector3(-1.5, 0.7, PLOT_Z1))
	_pbox(Vector3(1.5, 0.0, PLOT_Z1 - 0.5), Vector3(PLOT_X1, 0.7, PLOT_Z1))
	_pbox(Vector3(PLOT_X0, 0.0, PLOT_Z0), Vector3(-1.5, 0.7, PLOT_Z0 + 0.5))
	_pbox(Vector3(1.5, 0.0, PLOT_Z0), Vector3(PLOT_X1, 0.7, PLOT_Z0 + 0.5))
	_pbox(Vector3(PLOT_X0, 0.0, PLOT_Z0 + 0.5), Vector3(PLOT_X0 + 0.5, 0.7, PLOT_Z1 - 0.5))
	_pbox(Vector3(PLOT_X1 - 0.5, 0.0, PLOT_Z0 + 0.5), Vector3(PLOT_X1, 0.7, PLOT_Z1 - 0.5))

	_use("Ext_Jalur_Batu")
	_pbox(Vector3(-1.2, 0.0, TERR_Z1 + 0.55), Vector3(1.2, 0.1, PLOT_Z1))

	_use("Ext_Sumur")
	_frustum("y", Vector3(-10.5, 0, 13.4), 0.0, 0.55, 0.8, 0.8, 12, true, true)
	_use("Ext_Pompa")
	_frustum("y", Vector3(-10.5, 0, 13.4), 0.55, 2.1, 0.12, 0.12, 8, true, true)

	_use("Ext_Meja_Piknik")
	_pbox(Vector3(-14.5, 0.75, 10.8), Vector3(-12.0, 0.85, 12.0))
	_use("Ext_Bangku_Piknik")
	_pbox(Vector3(-14.5, 0.42, 10.3), Vector3(-12.0, 0.52, 10.65))
	_pbox(Vector3(-14.5, 0.42, 12.15), Vector3(-12.0, 0.52, 12.5))

	_use("Ext_Planter")
	_pbox(Vector3(-3.6, 0.0, TERR_Z1 + 0.5), Vector3(-1.8, 0.55, TERR_Z1 + 1.2))
	_pbox(Vector3(1.8, 0.0, TERR_Z1 + 0.5), Vector3(3.6, 0.55, TERR_Z1 + 1.2))
	_use("Int_Tanaman")
	for fx in [-3.1, -2.7, -2.3, 2.3, 2.7, 3.1]:
		_frustum("y", Vector3(fx, 0, TERR_Z1 + 0.85), 0.55, 0.8, 0.2, 0.12, 6, true, true)
	_use("Int_Bunga_Merah")
	for fx in [-3.0, -2.4, 2.4, 3.0]:
		_frustum("y", Vector3(fx, 0, TERR_Z1 + 0.9), 0.78, 0.88, 0.07, 0.04, 6, true, true)
	_use("Int_Bunga_Kuning")
	for fx in [-2.7, -2.1, 2.1, 2.7]:
		_frustum("y", Vector3(fx, 0, TERR_Z1 + 0.8), 0.78, 0.88, 0.07, 0.04, 6, true, true)

	_use("Ext_Palang_Kuda")
	_pbox(Vector3(8.0, 0.0, 12.5), Vector3(11.0, 1.0, 12.9))
	_use("Ext_Bak_Air")
	_pbox(Vector3(10.5, 0.0, 13.5), Vector3(12.0, 0.6, 14.8))

	_use("Ext_Tong")
	for p in [Vector3(13.5, 0, -5.5), Vector3(14.5, 0, -5.5), Vector3(14.0, 0, -6.5), Vector3(13.5, 0, 2.0)]:
		_frustum("y", Vector3(p.x, 0, p.z), 0.0, 1.1, 0.4, 0.4, 10, true, true)

	_use("Ext_Kayu_Bakar")
	_pbox(Vector3(12.8, 0.0, -2.5), Vector3(15.0, 1.0, -1.0))

	_use("Ext_Peti")
	_pbox(Vector3(13.0, 0.0, -9.5), Vector3(14.2, 0.7, -8.5))
	_pbox(Vector3(13.2, 0.7, -9.3), Vector3(14.0, 1.2, -8.7))
	_pbox(Vector3(-15.0, 0.0, -9.0), Vector3(-13.8, 0.7, -8.0))

	_use("Ext_Karung")
	for p in [Vector3(14.5, 0, 5.0), Vector3(15.0, 0, 6.2), Vector3(14.2, 0, 7.2)]:
		_frustum("y", Vector3(p.x, 0, p.z), 0.0, 0.55, 0.28, 0.19, 10, true, false)
		_frustum("y", Vector3(p.x, 0, p.z), 0.55, 0.68, 0.19, 0.11, 10, false, true)


# ============================================================
# CROSS-GABLE BAY DEPAN L2 (dimajukan melewati tepi atap utama)
# ============================================================
func _dormer_bay(xc: float) -> void:
	var lz1 := Z1 + OVERHANG
	var zf := BAY_ZF
	var t := 0.12
	var bw := BAY_BW
	var yb := BAY_YB
	var yt := BAY_YT
	var yp := BAY_YP

	# Dinding sisi & depan bay (dari lz1 sampai zf = 9.30)
	_use("Dinding_Timber")
	_pbox(Vector3(xc - bw, yb, lz1 - 0.05), Vector3(xc - bw + t, yt, zf))
	_pbox(Vector3(xc + bw - t, yb, lz1 - 0.05), Vector3(xc + bw, yt, zf))
	_wall("x", zf - t, zf, xc - bw, xc + bw, yb, yt,
		[[xc - 0.8, xc + 0.8, 4.6, 6.2]])

	# Skirt/apron kayu di bawah dinding bay (menutup celah di atas atap teras)
	_use("Detail_Timber_L2")
	_pbox(Vector3(xc - bw, 3.20, zf - 0.14), Vector3(xc + bw, yb + 0.02, zf))
	_pbox(Vector3(xc - bw, 3.20, lz1), Vector3(xc - bw + 0.10, yb + 0.02, zf - 0.14))
	_pbox(Vector3(xc + bw - 0.10, 3.20, lz1), Vector3(xc + bw, yb + 0.02, zf - 0.14))

	# Segitiga gable
	var p_fl := Vector3(xc - bw, yt, zf - t)
	var p_fr := Vector3(xc + bw, yt, zf - t)
	var p_ft := Vector3(xc, yp, zf - t)
	var p_bl := Vector3(xc - bw, yt, zf)
	var p_br := Vector3(xc + bw, yt, zf)
	var p_bt := Vector3(xc, yp, zf)
	_use("Dinding_Timber")
	_solid([[p_fl, p_fr, p_ft], [p_bl, p_br, p_bt],
		[p_fl, p_bl, p_bt, p_ft], [p_fr, p_br, p_bt, p_ft], [p_fl, p_fr, p_br, p_bl]],
		Vector3(xc, (yt + yp) * 0.5, zf - t * 0.5))

	# Rangka gable depan
	_use("Detail_Timber_L2")
	_beam_between(Vector3(xc, yt, zf + 0.02), Vector3(xc, yp, zf + 0.02), 0.10, 0.08)
	_beam_between(Vector3(xc - bw + 0.1, yt, zf + 0.02), Vector3(xc, yp, zf + 0.02), 0.09, 0.08)
	_beam_between(Vector3(xc + bw - 0.1, yt, zf + 0.02), Vector3(xc, yp, zf + 0.02), 0.09, 0.08)
	_beam_between(Vector3(xc - bw + 0.4, yt + 0.72, zf + 0.02), Vector3(xc + bw - 0.4, yt + 0.72, zf + 0.02), 0.08, 0.08)

	# Atap cross-gable (depan 9.40 melewati tepi atap utama 9.0)
	_use("Atap")
	var z_back := BAY_ZB
	var z_front := zf + 0.10
	var ridge_y := yp + 0.12
	var eave_y := yt - 0.02
	var eave_x := bw + 0.18
	_slab4([
		Vector3(xc, ridge_y, z_back), Vector3(xc, ridge_y, z_front),
		Vector3(xc - eave_x, eave_y, z_front), Vector3(xc - eave_x, eave_y, z_back)
	], 0.14)
	_slab4([
		Vector3(xc, ridge_y, z_back), Vector3(xc, ridge_y, z_front),
		Vector3(xc + eave_x, eave_y, z_front), Vector3(xc + eave_x, eave_y, z_back)
	], 0.14)
	_use("Atap_Ridge")
	_pbox(Vector3(xc - 0.09, ridge_y - 0.03, z_back), Vector3(xc + 0.09, ridge_y + 0.12, z_front + 0.04))
	_use("Detail_Timber_L2")
	_beam_between(Vector3(xc - eave_x + 0.05, eave_y - 0.12, z_front + 0.02),
		Vector3(xc, ridge_y - 0.12, z_front + 0.02), 0.12, 0.10)
	_beam_between(Vector3(xc + eave_x - 0.05, eave_y - 0.12, z_front + 0.02),
		Vector3(xc, ridge_y - 0.12, z_front + 0.02), 0.12, 0.10)

	# Casing/oriel kayu di muka bay (z_out = zf + 0.16 = 9.46)
	var z_out := zf + 0.16
	var cx0 := xc - 1.36
	var cx1 := xc + 1.36
	var cy0 := 4.42
	var cy1 := 6.38
	_use("Detail_Timber_L2")
	_pbox(Vector3(cx0, cy0, zf - 0.02), Vector3(xc - 0.8, cy1, z_out))
	_pbox(Vector3(xc + 0.8, cy0, zf - 0.02), Vector3(cx1, cy1, z_out))
	_pbox(Vector3(xc - 0.8, cy0, zf - 0.02), Vector3(xc + 0.8, 4.6, z_out))
	_pbox(Vector3(xc - 0.8, 6.2, zf - 0.02), Vector3(xc + 0.8, cy1, z_out))
	var cx0b := cx0 - 0.03
	var cx1b := cx1 + 0.03
	var cy0b := cy0 - 0.03
	var cy1b := cy1 + 0.03
	_pbox(Vector3(cx0b, cy0b, z_out - 0.04), Vector3(cx1b, cy0b + 0.07, z_out + 0.03))
	_pbox(Vector3(cx0b, cy1b - 0.07, z_out - 0.04), Vector3(cx1b, cy1b, z_out + 0.03))
	_pbox(Vector3(cx0b, cy0b, z_out - 0.04), Vector3(cx0b + 0.07, cy1b, z_out + 0.03))
	_pbox(Vector3(cx1b - 0.07, cy0b, z_out - 0.04), Vector3(cx1b, cy1b, z_out + 0.03))

	_window_l2("x", xc - 0.8, xc + 0.8, 4.6, 6.2, z_out - 0.14, z_out, true)


# ============================================================
# RANGKA TIMBER L2 + RAFTER TAILS + CORBEL + COLLAR
# ============================================================
func _detail_l2_timber() -> void:
	_use("Detail_Timber_L2")
	var lx0 := X0 - OVERHANG
	var lx1 := X1 + OVERHANG
	var lz0 := Z0 - OVERHANG
	var lz1 := Z1 + OVERHANG

	_pbox(Vector3(lx0, H1 - 0.08, lz1 - 0.04), Vector3(lx1, H1 + 0.10, lz1 + 0.08))
	_pbox(Vector3(lx0, H1 - 0.08, lz0 - 0.08), Vector3(lx1, H1 + 0.10, lz0 + 0.04))
	_pbox(Vector3(lx0 - 0.08, H1 - 0.08, lz0), Vector3(lx0 + 0.04, H1 + 0.10, lz1))
	_pbox(Vector3(lx1 - 0.04, H1 - 0.08, lz0), Vector3(lx1 + 0.08, H1 + 0.10, lz1))

	_pbox(Vector3(lx0, H2 - 0.12, lz1 - 0.04), Vector3(lx1, H2 + 0.06, lz1 + 0.08))
	_pbox(Vector3(lx0, H2 - 0.12, lz0 - 0.08), Vector3(lx1, H2 + 0.06, lz0 + 0.04))
	_pbox(Vector3(lx0 - 0.08, H2 - 0.12, lz0), Vector3(lx0 + 0.04, H2 + 0.06, lz1))
	_pbox(Vector3(lx1 - 0.04, H2 - 0.12, lz0), Vector3(lx1 + 0.08, H2 + 0.06, lz1))

	for x in [-12.0, -9.7, -5.7, -2.0, 2.0, 5.7, 9.7, 12.0]:
		_pbox(Vector3(x - 0.08, H1, lz1 - 0.04), Vector3(x + 0.08, H2, lz1 + 0.10))

	for x in [-10.0, -7.0, -5.3, -3.0, 0.0, 3.0, 5.3, 7.0, 10.0]:
		_pbox(Vector3(x - 0.08, H1, lz0 - 0.10), Vector3(x + 0.08, H2, lz0 + 0.04))
	for z in [-6.5, -4.3, -1.0, 2.0, 4.4, 5.0]:
		_pbox(Vector3(lx0 - 0.10, H1, z - 0.08), Vector3(lx0 + 0.04, H2, z + 0.08))
		_pbox(Vector3(lx1 - 0.04, H1, z - 0.08), Vector3(lx1 + 0.10, H2, z + 0.08))

	_brace_panel_front(-11.9, -9.8, lz1 + 0.04)
	_brace_panel_front(-5.6, -2.1, lz1 + 0.04)
	_brace_panel_front(2.1, 5.6, lz1 + 0.04)
	_brace_panel_front(9.8, 11.9, lz1 + 0.04)

	for sx in [lx0 + 0.02, lx1 - 0.02]:
		_beam_between(Vector3(sx, H2 + 0.05, -4.2), Vector3(sx, RIDGE - 0.15, 0.0), 0.10, 0.09)
		_beam_between(Vector3(sx, H2 + 0.05, 4.2), Vector3(sx, RIDGE - 0.15, 0.0), 0.10, 0.09)
		_pbox(Vector3(sx - 0.07, H2, -0.08), Vector3(sx + 0.07, RIDGE - 0.1, 0.08))
		_beam_between(Vector3(sx, (H2 + RIDGE) * 0.5, -4.2), Vector3(sx, (H2 + RIDGE) * 0.5, 4.2), 0.10, 0.09)

	var y_at_dinding := H2 + (ROOF_RZ - lz1) / ROOF_RZ * (RIDGE - H2) - 0.10
	var z_eave_out := ROOF_RZ + 0.25
	var y_at_eave := H2 + (ROOF_RZ - z_eave_out) / ROOF_RZ * (RIDGE - H2) - 0.10
	var rx := -12.0
	while rx <= 12.0:
		var in_bay := false
		for xc in BAY_CENTERS:
			if absf(rx - xc) <= BAY_BW + 0.25:
				in_bay = true
				break
		if not in_bay:
			_beam_between(Vector3(rx, y_at_dinding, lz1), Vector3(rx, y_at_eave, z_eave_out), 0.10, 0.14)
		_beam_between(Vector3(rx, y_at_dinding, -lz1), Vector3(rx, y_at_eave, -z_eave_out), 0.10, 0.14)
		rx += 1.5

	var cxb := -11.5
	while cxb <= 11.5:
		_pbox(Vector3(cxb - 0.06, H1 - 0.16, Z1 - 0.12), Vector3(cxb + 0.06, H1 - 0.02, lz1 + 0.12))
		cxb += 1.5


func _brace_panel_front(xa: float, xb: float, z: float) -> void:
	var xm := (xa + xb) * 0.5
	_pbox(Vector3(xm - 0.07, H1 + 0.1, z - 0.04), Vector3(xm + 0.07, H2 - 0.12, z + 0.06))
	_beam_between(Vector3(xa + 0.08, H1 + 0.14, z), Vector3(xm - 0.05, H2 - 0.16, z), 0.10, 0.08)
	_beam_between(Vector3(xm + 0.05, H2 - 0.16, z), Vector3(xb - 0.08, H1 + 0.14, z), 0.10, 0.08)


# ============================================================
# DETAIL EKSTERIOR L1
# ============================================================
func _detail_l1() -> void:
	_use("Detail_Kayu_L1")
	for i in 3:
		var px := -0.85 + i * 0.28
		_pbox(Vector3(px, FLOOR_Y, 7.52), Vector3(px + 0.25, 1.85, 7.62))
	for i in 3:
		var px := 0.1 + i * 0.28
		_pbox(Vector3(px, FLOOR_Y, 7.52), Vector3(px + 0.25, 1.85, 7.62))
	_half_disc(0.0, 1.85, 7.52, 7.62, 0.9, 10)
	_use("Detail_Batu_L1")
	_pbox(Vector3(-1.1, FLOOR_Y, 7.45), Vector3(-0.9, 2.75, 8.0))
	_pbox(Vector3(0.9, FLOOR_Y, 7.45), Vector3(1.1, 2.75, 8.0))
	for i in 9:
		var ang := deg_to_rad(10.0 + i * 20.0)
		var c := Vector3(cos(ang) * 1.08, 1.85 + sin(ang) * 1.08, 7.8)
		_obbox(c, Vector3(0.36, 0.42, 0.48), Vector3(0, 0, rad_to_deg(ang)))
	_pbox(Vector3(-1.15, FLOOR_Y, 7.45), Vector3(1.15, FLOOR_Y + 0.06, 8.0))
	_use("Detail_Besi_L1")
	_pbox(Vector3(-0.85, 0.7, 7.62), Vector3(-0.15, 0.79, 7.68))
	_pbox(Vector3(-0.85, 1.4, 7.62), Vector3(-0.15, 1.49, 7.68))
	_pbox(Vector3(0.15, 0.7, 7.62), Vector3(0.85, 0.79, 7.68))
	_pbox(Vector3(0.15, 1.4, 7.62), Vector3(0.85, 1.49, 7.68))
	_frustum("z", Vector3(0.42, 1.25, 0), 7.62, 7.7, 0.1, 0.1, 8, true, true)
	_frustum("z", Vector3(-0.42, 1.25, 0), 7.62, 7.7, 0.1, 0.1, 8, true, true)

	_window_l1("x", -7.6, -6.2, 0.95, 2.85, 7.6, 8.0)
	_window_l1("x", -5.0, -3.6, 0.95, 2.85, 7.6, 8.0)
	_window_l1("x", 3.6, 5.0, 0.95, 2.85, 7.6, 8.0)
	_window_l1("x", 6.2, 7.6, 0.95, 2.85, 7.6, 8.0)
	_window_l1("x", -7.0, -5.6, 0.95, 2.85, -8.0, -7.6)
	_window_l1("x", 6.8, 8.2, 0.95, 2.85, -8.0, -7.6)
	_window_l1("z", -5.5, -4.1, 0.95, 2.85, -12.0, -11.6)
	_window_l1("z", 5.9, 7.3, 0.95, 2.85, -12.0, -11.6)
	_window_l1("z", 0.5, 1.9, 0.95, 2.85, 11.6, 12.0)
	_window_l1("z", 4.5, 5.9, 0.95, 2.85, 11.6, 12.0)

	_use("Detail_Batu_L1")
	for corner in [[X0, Z0, 1, 1], [X0, Z1, 1, -1], [X1, Z0, -1, 1], [X1, Z1, -1, -1]]:
		for i in 5:
			var qy := 0.15 + i * 0.64
			if i % 2 == 0:
				_quoin(corner[0], corner[1], corner[2], corner[3], qy, qy + 0.5, 0.65, 0.48)
			else:
				_quoin(corner[0], corner[1], corner[2], corner[3], qy, qy + 0.5, 0.48, 0.65)
	_pbox(Vector3(X0 - 0.1, 0.0, Z1), Vector3(-1.4, 0.5, Z1 + 0.1))
	_pbox(Vector3(1.4, 0.0, Z1), Vector3(X1 + 0.1, 0.5, Z1 + 0.1))
	_pbox(Vector3(X0 - 0.1, 0.0, Z0 - 0.1), Vector3(-3.7, 0.5, Z0))
	_pbox(Vector3(-2.1, 0.0, Z0 - 0.1), Vector3(X1 + 0.1, 0.5, Z0))
	_pbox(Vector3(X0 - 0.1, 0.0, Z0), Vector3(X0, 0.5, Z1))
	_pbox(Vector3(X1, 0.0, Z0), Vector3(X1 + 0.1, 0.5, Z1))

	_use("Detail_Kayu_L1")
	_pbox(Vector3(TERR_X0, 0.10, Z1), Vector3(TERR_X1, 0.18, TERR_Z1))
	var posts := [-10.2, -6.2, -2.2, 2.2, 6.2, 10.2]
	var post_z := TERR_Z1 - 0.55
	for x in posts:
		_pbox(Vector3(x - 0.16, 0.18, post_z - 0.16), Vector3(x + 0.16, 2.70, post_z + 0.16))
	_pbox(Vector3(TERR_X0, 2.70, post_z - 0.22), Vector3(TERR_X1, 2.94, post_z + 0.18))
	for i in posts.size():
		var px2: float = posts[i]
		if i > 0:
			_knee_brace_xy(px2, -1.0, 1.95, 2.70, post_z)
		if i < posts.size() - 1:
			_knee_brace_xy(px2, 1.0, 1.95, 2.70, post_z)
	for i in 15:
		var rx := TERR_X0 + 0.5 + i * 1.5
		_beam_between(Vector3(rx, 2.85, post_z - 0.2), Vector3(rx, 2.55, TERR_Z1 + 0.18), 0.10, 0.08)
	_pbox(Vector3(TERR_X0, 2.45, TERR_Z1 - 0.02), Vector3(TERR_X1, 2.75, TERR_Z1 + 0.10))
	_use("Atap")
	_slab4([Vector3(TERR_X0, 3.45, Z1), Vector3(TERR_X1, 3.45, Z1),
		Vector3(TERR_X1, 2.70, TERR_Z1), Vector3(TERR_X0, 2.70, TERR_Z1)], 0.16)
	_use("Detail_Batu_L1")
	for x in posts:
		_pbox(Vector3(x - 0.30, 0.16, post_z - 0.30), Vector3(x + 0.30, 0.54, post_z + 0.30))
	_pbox(Vector3(-1.5, 0.0, TERR_Z1), Vector3(1.5, 0.10, TERR_Z1 + 0.55))

	_use("Ext_Lentera")
	_lantern(-10.2, TERR_Z1 - 0.08, 2.66, true)
	_lantern(10.2, TERR_Z1 - 0.08, 2.66, true)
	_lantern(-1.7, Z1 + 0.15, 2.75, false)
	_lantern(1.7, Z1 + 0.15, 2.75, false)

	_use("Ext_Papan_Nama")
	_pbox(Vector3(5.45, 2.70, post_z), Vector3(5.55, 2.80, post_z + 0.60))
	_pbox(Vector3(4.9, 2.05, post_z + 0.40), Vector3(6.1, 2.65, post_z + 0.48))
	_pbox(Vector3(5.05, 2.65, post_z + 0.41), Vector3(5.12, 2.82, post_z + 0.47))
	_pbox(Vector3(5.88, 2.65, post_z + 0.41), Vector3(5.95, 2.82, post_z + 0.47))

	_use("Detail_Kayu_L1")
	for i in 3:
		var bx := -3.4 + i * 0.38
		_pbox(Vector3(bx, FLOOR_Y, -7.62), Vector3(bx + 0.35, 2.25, -7.52))
	_slab4([Vector3(-3.9, 2.8, -7.55), Vector3(-1.9, 2.8, -7.55),
		Vector3(-1.9, 2.45, -8.8), Vector3(-3.9, 2.45, -8.8)], 0.12)
	_use("Detail_Batu_L1")
	_pbox(Vector3(-3.7, 0.0, -8.1), Vector3(-3.5, 2.4, -7.6))
	_pbox(Vector3(-2.3, 0.0, -8.1), Vector3(-2.1, 2.4, -7.6))
	_pbox(Vector3(-3.7, 2.4, -8.15), Vector3(-2.1, 2.6, -7.6))
	_use("Detail_Besi_L1")
	_pbox(Vector3(-3.4, 0.6, -7.52), Vector3(-2.9, 0.69, -7.46))
	_pbox(Vector3(-3.4, 1.3, -7.52), Vector3(-2.9, 1.39, -7.46))

	_use("Ext_Bangku_Teras")
	_pbox(Vector3(3.0, 0.7, 8.7), Vector3(5.6, 0.8, 9.35))
	for bx in [3.2, 5.2]:
		_pbox(Vector3(bx, 0.18, 8.75), Vector3(bx + 0.14, 0.7, 9.3))
	_pbox(Vector3(3.0, 1.15, 9.3), Vector3(5.6, 1.4, 9.37))


# ============================================================
# JENDELA L1
# ============================================================
func _window_l1(axis: String, u0: float, u1: float, y0: float, y1: float, a: float, b: float) -> void:
	var amid := (a + b) * 0.5
	var w := u1 - u0
	var h := y1 - y0
	_use("Detail_Batu_L1")
	if axis == "x":
		_pbox(Vector3(u0 - 0.2, y0 - 0.14, a - 0.12), Vector3(u1 + 0.2, y0, b + 0.12))
		_pbox(Vector3(u0 - 0.2, y1, a - 0.08), Vector3(u1 + 0.2, y1 + 0.16, b + 0.08))
		_pbox(Vector3(u0 - 0.2, y0, a - 0.08), Vector3(u0, y1, b + 0.08))
		_pbox(Vector3(u1, y0, a - 0.08), Vector3(u1 + 0.2, y1, b + 0.08))
	else:
		_pbox(Vector3(a - 0.12, y0 - 0.14, u0 - 0.2), Vector3(b + 0.12, y0, u1 + 0.2))
		_pbox(Vector3(a - 0.08, y1, u0 - 0.2), Vector3(b + 0.08, y1 + 0.16, u1 + 0.2))
		_pbox(Vector3(a - 0.08, y0, u0 - 0.2), Vector3(b + 0.08, y1, u0))
		_pbox(Vector3(a - 0.08, y0, u1), Vector3(b + 0.08, y1, u1 + 0.2))

	_use("Jendela_Kaca")
	if axis == "x":
		_pbox(Vector3(u0 + 0.02, y0 + 0.02, amid - 0.015), Vector3(u1 - 0.02, y1 - 0.02, amid + 0.015))
	else:
		_pbox(Vector3(amid - 0.015, y0 + 0.02, u0 + 0.02), Vector3(amid + 0.015, y1 - 0.02, u1 - 0.02))

	_use("Detail_Kayu_L1")
	var f0 := amid - 0.06
	var f1 := amid + 0.06
	var um := (u0 + u1) * 0.5
	var ym := (y0 + y1) * 0.5
	if axis == "x":
		_pbox(Vector3(u0, y0, f0), Vector3(u0 + 0.07, y1, f1))
		_pbox(Vector3(u1 - 0.07, y0, f0), Vector3(u1, y1, f1))
		_pbox(Vector3(u0, y0, f0), Vector3(u1, y0 + 0.07, f1))
		_pbox(Vector3(u0, y1 - 0.07, f0), Vector3(u1, y1, f1))
		_pbox(Vector3(um - 0.025, y0 + 0.07, f0 - 0.01), Vector3(um + 0.025, y1 - 0.07, f1 + 0.01))
		_pbox(Vector3(u0 + 0.07, ym - 0.025, f0 - 0.01), Vector3(u1 - 0.07, ym + 0.025, f1 + 0.01))
	else:
		_pbox(Vector3(f0, y0, u0), Vector3(f1, y1, u0 + 0.07))
		_pbox(Vector3(f0, y0, u1 - 0.07), Vector3(f1, y1, u1))
		_pbox(Vector3(f0, y0, u0), Vector3(f1, y0 + 0.07, u1))
		_pbox(Vector3(f0, y1 - 0.07, u0), Vector3(f1, y1, u1))
		_pbox(Vector3(f0 - 0.01, y0 + 0.07, um - 0.025), Vector3(f1 + 0.01, y1 - 0.07, um + 0.025))
		_pbox(Vector3(f0 - 0.01, ym - 0.025, u0 + 0.07), Vector3(f1 + 0.01, ym + 0.025, u1 - 0.07))

	_use("Detail_Kayu_L1")
	var seg := 4
	for i in seg:
		var f := (float(i) + 0.5) / float(seg)
		var uu := u0 + w * f
		var yy := y0 + h * f
		var len_d := minf(w * 0.36, h * 0.36)
		if axis == "x":
			_obbox(Vector3(uu, ym, amid), Vector3(len_d, 0.018, 0.02), Vector3(0, 0, 45.0))
			_obbox(Vector3(uu, ym, amid), Vector3(len_d, 0.018, 0.02), Vector3(0, 0, -45.0))
			_obbox(Vector3(um, yy, amid), Vector3(0.018, len_d, 0.02), Vector3(0, 0, 45.0))
			_obbox(Vector3(um, yy, amid), Vector3(0.018, len_d, 0.02), Vector3(0, 0, -45.0))
		else:
			_obbox(Vector3(amid, ym, uu), Vector3(0.02, len_d, 0.018), Vector3(45.0, 0, 0))
			_obbox(Vector3(amid, ym, uu), Vector3(0.02, len_d, 0.018), Vector3(-45.0, 0, 0))
			_obbox(Vector3(amid, yy, um), Vector3(0.02, 0.018, len_d), Vector3(45.0, 0, 0))
			_obbox(Vector3(amid, yy, um), Vector3(0.02, 0.018, len_d), Vector3(-45.0, 0, 0))

	_use("Detail_Besi_L1")
	for i in 4:
		var uu := u0 + w * (0.2 + i * 0.2)
		if axis == "x":
			_pbox(Vector3(uu - 0.018, y0 + 0.07, amid - 0.03), Vector3(uu + 0.018, y1 - 0.07, amid + 0.03))
		else:
			_pbox(Vector3(amid - 0.03, y0 + 0.07, uu - 0.018), Vector3(amid + 0.03, y1 - 0.07, uu + 0.018))
	if axis == "x":
		_pbox(Vector3(u0 + 0.07, ym - 0.02, amid - 0.03), Vector3(u1 - 0.07, ym + 0.02, amid + 0.03))
	else:
		_pbox(Vector3(amid - 0.03, ym - 0.02, u0 + 0.07), Vector3(amid + 0.03, ym + 0.02, u1 - 0.07))


# ============================================================
# JENDELA L2
# ============================================================
func _window_l2(axis: String, u0: float, u1: float, y0: float, y1: float, a: float, b: float, flower_box: bool = true) -> void:
	var amid := (a + b) * 0.5
	var w := u1 - u0
	var h := y1 - y0
	var um := (u0 + u1) * 0.5
	var ym := (y0 + y1) * 0.5
	var out_dir := 1.0
	if amid < 0.0:
		out_dir = -1.0

	_use("Jendela_Kaca")
	if axis == "x":
		_pbox(Vector3(u0 + 0.02, y0 + 0.02, amid - 0.015), Vector3(u1 - 0.02, y1 - 0.02, amid + 0.015))
	else:
		_pbox(Vector3(amid - 0.015, y0 + 0.02, u0 + 0.02), Vector3(amid + 0.015, y1 - 0.02, u1 - 0.02))

	_use("Detail_Timber_L2")
	var f0 := amid - 0.075
	var f1 := amid + 0.075
	if axis == "x":
		_pbox(Vector3(u0, y0, f0), Vector3(u0 + 0.08, y1, f1))
		_pbox(Vector3(u1 - 0.08, y0, f0), Vector3(u1, y1, f1))
		_pbox(Vector3(u0, y0, f0), Vector3(u1, y0 + 0.08, f1))
		_pbox(Vector3(u0, y1 - 0.08, f0), Vector3(u1, y1, f1))
		_pbox(Vector3(um - 0.025, y0 + 0.08, f0 - 0.01), Vector3(um + 0.025, y1 - 0.08, f1 + 0.01))
		_pbox(Vector3(u0 + 0.08, ym - 0.025, f0 - 0.01), Vector3(u1 - 0.08, ym + 0.025, f1 + 0.01))
	else:
		_pbox(Vector3(f0, y0, u0), Vector3(f1, y1, u0 + 0.08))
		_pbox(Vector3(f0, y0, u1 - 0.08), Vector3(f1, y1, u1))
		_pbox(Vector3(f0, y0, u0), Vector3(f1, y0 + 0.08, u1))
		_pbox(Vector3(f0, y1 - 0.08, u0), Vector3(f1, y1, u1))
		_pbox(Vector3(f0 - 0.01, y0 + 0.08, um - 0.025), Vector3(f1 + 0.01, y1 - 0.08, um + 0.025))
		_pbox(Vector3(f0 - 0.01, ym - 0.025, u0 + 0.08), Vector3(f1 + 0.01, ym + 0.025, u1 - 0.08))

	_use("Detail_Kayu_Jendela")
	var pane_w := w * 0.5 - 0.06
	var pane_h := h * 0.5 - 0.06
	for ix in 2:
		for iy in 2:
			var pu := u0 + 0.05 + (pane_w + 0.02) * ix + pane_w * 0.5
			var py := y0 + 0.05 + (pane_h + 0.02) * iy + pane_h * 0.5
			var ld := minf(pane_w, pane_h) * 0.85
			if axis == "x":
				_obbox(Vector3(pu, py, amid), Vector3(ld, 0.018, 0.022), Vector3(0, 0, 45.0))
				_obbox(Vector3(pu, py, amid), Vector3(ld, 0.018, 0.022), Vector3(0, 0, -45.0))
			else:
				_obbox(Vector3(amid, py, pu), Vector3(0.022, ld, 0.018), Vector3(45.0, 0, 0))
				_obbox(Vector3(amid, py, pu), Vector3(0.022, ld, 0.018), Vector3(-45.0, 0, 0))

	_use("Shutter_Kayu")
	var sw := 0.48
	var sh := h + 0.04
	var sy0 := y0 - 0.02
	var sy1 := y0 + sh
	var s_a := amid + out_dir * ((b - a) * 0.5 + 0.035)
	var s_b := s_a + out_dir * 0.045
	for side in [-1.0, 1.0]:
		var su0 := u0 - sw - 0.03 if side < 0.0 else u1 + 0.03
		var su1 := u0 - 0.03 if side < 0.0 else u1 + sw + 0.03
		if axis == "x":
			var zmin := minf(s_a, s_b)
			var zmax := maxf(s_a, s_b)
			for pi in 3:
				var p_u0 := su0 + (su1 - su0) * float(pi) / 3.0
				var p_u1 := su0 + (su1 - su0) * float(pi + 1) / 3.0 - 0.012
				_pbox(Vector3(p_u0, sy0, zmin), Vector3(p_u1, sy1, zmax))
			_pbox(Vector3(su0, sy1 - 0.08, zmin - 0.01), Vector3(su1, sy1, zmax + 0.01))
			_pbox(Vector3(su0, sy0, zmin - 0.01), Vector3(su1, sy0 + 0.08, zmax + 0.01))
			_beam_between(Vector3(su0 + 0.04, sy0 + 0.12, s_a),
				Vector3(su1 - 0.04, sy1 - 0.12, s_a), 0.05, 0.03)
		else:
			var xmin := minf(s_a, s_b)
			var xmax := maxf(s_a, s_b)
			for pi in 3:
				var p_u0 := su0 + (su1 - su0) * float(pi) / 3.0
				var p_u1 := su0 + (su1 - su0) * float(pi + 1) / 3.0 - 0.012
				_pbox(Vector3(xmin, sy0, p_u0), Vector3(xmax, sy1, p_u1))
			_pbox(Vector3(xmin - 0.01, sy1 - 0.08, su0), Vector3(xmax + 0.01, sy1, su1))
			_pbox(Vector3(xmin - 0.01, sy0, su0), Vector3(xmax + 0.01, sy0 + 0.08, su1))
			_beam_between(Vector3(s_a, sy0 + 0.12, su0 + 0.04),
				Vector3(s_a, sy1 - 0.12, su1 - 0.04), 0.03, 0.05)

	if flower_box:
		_use("Ext_Planter")
		var bx0 := u0 - 0.14
		var bx1 := u1 + 0.14
		var by0 := y0 - 0.32
		var by1 := y0 - 0.06
		var b_out0 := amid + out_dir * ((b - a) * 0.5 - 0.02)
		var b_out1 := amid + out_dir * ((b - a) * 0.5 + 0.26)
		if axis == "x":
			var zmin := minf(b_out0, b_out1)
			var zmax := maxf(b_out0, b_out1)
			_pbox(Vector3(bx0, by0, zmin), Vector3(bx1, by1, zmax))
			_pbox(Vector3(bx0 - 0.02, by1 - 0.03, zmin - 0.02), Vector3(bx1 + 0.02, by1 + 0.03, zmax + 0.02))
			_use("Int_Tanaman")
			for fi in 4:
				var fx := bx0 + 0.16 + fi * (bx1 - bx0 - 0.32) / 3.0
				_frustum("y", Vector3(fx, 0, (zmin + zmax) * 0.5), by1, by1 + 0.22, 0.14, 0.09, 6, true, true)
			_use("Int_Bunga_Merah")
			for fi in 2:
				var fx := bx0 + 0.28 + fi * (bx1 - bx0 - 0.56)
				_frustum("y", Vector3(fx, 0, (zmin + zmax) * 0.5), by1 + 0.16, by1 + 0.25, 0.06, 0.035, 6, true, true)
			_use("Int_Bunga_Kuning")
			for fi in 2:
				var fx := bx0 + 0.5 + fi * (bx1 - bx0 - 1.0)
				_frustum("y", Vector3(fx, 0, (zmin + zmax) * 0.5), by1 + 0.14, by1 + 0.23, 0.055, 0.03, 6, true, true)
		else:
			var xmin := minf(b_out0, b_out1)
			var xmax := maxf(b_out0, b_out1)
			_pbox(Vector3(xmin, by0, bx0), Vector3(xmax, by1, bx1))
			_pbox(Vector3(xmin - 0.02, by1 - 0.03, bx0 - 0.02), Vector3(xmax + 0.02, by1 + 0.03, bx1 + 0.02))
			_use("Int_Tanaman")
			for fi in 4:
				var fz := bx0 + 0.16 + fi * (bx1 - bx0 - 0.32) / 3.0
				_frustum("y", Vector3((xmin + xmax) * 0.5, 0, fz), by1, by1 + 0.22, 0.14, 0.09, 6, true, true)
			_use("Int_Bunga_Merah")
			for fi in 2:
				var fz := bx0 + 0.28 + fi * (bx1 - bx0 - 0.56)
				_frustum("y", Vector3((xmin + xmax) * 0.5, 0, fz), by1 + 0.16, by1 + 0.25, 0.06, 0.035, 6, true, true)
			_use("Int_Bunga_Kuning")
			for fi in 2:
				var fz := bx0 + 0.5 + fi * (bx1 - bx0 - 1.0)
				_frustum("y", Vector3((xmin + xmax) * 0.5, 0, fz), by1 + 0.14, by1 + 0.23, 0.055, 0.03, 6, true, true)


# ============================================================
# DETAIL INTERIOR L1
# ============================================================
func _detail_interior_l1() -> void:
	_use("Lantai_Batu")
	_pbox(Vector3(X0, 0.0, Z0), Vector3(X1, FLOOR_Y, Z0 + T_BATU))
	_pbox(Vector3(X0, 0.0, Z1 - T_BATU), Vector3(X1, FLOOR_Y, Z1))
	_pbox(Vector3(X0, 0.0, Z0), Vector3(X0 + T_BATU, FLOOR_Y, Z1))
	_pbox(Vector3(X1 - T_BATU, 0.0, Z0), Vector3(X1, FLOOR_Y, Z1))

	_use("Dinding_Batu")
	_wall("z", X0 + T_BATU - 0.04, X0 + T_BATU + 0.02, Z0 + T_BATU, Z1 - T_BATU, 0.0, H1,
		[[-5.5, -4.1, 0.95, 2.85], [5.9, 7.3, 0.95, 2.85]])
	_wall("z", X1 - T_BATU - 0.02, X1 - T_BATU + 0.04, Z0 + T_BATU, Z1 - T_BATU, 0.0, H1,
		[[0.5, 1.9, 0.95, 2.85], [4.5, 5.9, 0.95, 2.85]])
	_wall("x", Z0 + T_BATU - 0.04, Z0 + T_BATU + 0.02, X0 + T_BATU, X1 - T_BATU, 0.0, H1,
		[[-3.5, -2.3, 0.0, 2.4], [-7.0, -5.6, 0.95, 2.85], [6.8, 8.2, 0.95, 2.85]])
	_wall("x", Z1 - T_BATU - 0.02, Z1 - T_BATU + 0.04, X0 + T_BATU, X1 - T_BATU, 0.0, H1,
		[[-0.9, 0.9, 0.0, 2.75], [-7.6, -6.2, 0.95, 2.85], [-5.0, -3.6, 0.95, 2.85],
		 [3.6, 5.0, 0.95, 2.85], [6.2, 7.6, 0.95, 2.85]])

	_use("Int_Bar")
	_pbox(Vector3(-11.6, FLOOR_Y, 0.4), Vector3(-9.4, FLOOR_Y + 0.12, 6.9))
	_pbox(Vector3(-11.6, FLOOR_Y + 0.12, 0.4), Vector3(-9.38, FLOOR_Y + 0.2, 0.52))
	_pbox(Vector3(-11.6, FLOOR_Y + 0.12, 6.78), Vector3(-9.38, FLOOR_Y + 0.2, 6.9))
	_pbox(Vector3(-9.5, FLOOR_Y + 0.12, 0.4), Vector3(-9.38, FLOOR_Y + 0.2, 6.9))
	_pbox(Vector3(-10.3, FLOOR_Y + 0.12, 0.6), Vector3(-9.5, 1.35, 5.0))
	_pbox(Vector3(-10.38, 1.35, 0.5), Vector3(-9.34, 1.48, 5.1))
	for i in 9:
		var pz := 0.7 + i * 0.47
		_pbox(Vector3(-9.52, FLOOR_Y + 0.34, pz), Vector3(-9.46, 1.3, pz + 0.4))
	_pbox(Vector3(-9.56, FLOOR_Y + 0.12, 0.62), Vector3(-9.44, 1.48, 0.74))
	_pbox(Vector3(-9.56, FLOOR_Y + 0.12, 4.86), Vector3(-9.44, 1.48, 4.98))
	_frustum("z", Vector3(-9.36, 0.6, 0), 0.6, 5.0, 0.032, 0.032, 8, true, true)
	for bz in [0.75, 1.85, 2.95, 4.05, 4.85]:
		_pbox(Vector3(-9.52, 0.57, bz - 0.03), Vector3(-9.32, 0.63, bz + 0.03))
	for ly in [0.55, 0.85, 1.15]:
		_pbox(Vector3(-9.7, FLOOR_Y + ly, 4.0), Vector3(-9.48, FLOOR_Y + ly + 0.22, 4.85))
		_frustum("x", Vector3(0, FLOOR_Y + ly + 0.11, 4.42), -9.46, -9.41, 0.02, 0.02, 6, true, true)
	_pbox(Vector3(-10.05, 1.48, 4.0), Vector3(-9.65, 1.51, 4.27))
	_obbox(Vector3(-9.99, 1.53, 4.135), Vector3(0.16, 0.02, 0.24), Vector3(0, 0, 8))
	_obbox(Vector3(-9.71, 1.53, 4.135), Vector3(0.16, 0.02, 0.24), Vector3(0, 0, -8))
	_frustum("y", Vector3(-9.95, 0, 4.85), 1.48, 1.56, 0.06, 0.03, 8, true, true)
	_mug(-10.18, 1.48, 1.4)
	_mug(-9.68, 1.48, 2.0)
	_frustum("y", Vector3(-9.9, 0, 2.7), 1.48, 1.55, 0.09, 0.09, 8, true, true)
	_frustum("y", Vector3(-10.2, 0, 2.95), 1.48, 1.68, 0.045, 0.05, 8, true, true)
	_frustum("x", Vector3(0, 1.67, 2.95), -10.3, -10.1, 0.014, 0.014, 6, true, true)

	_pbox(Vector3(-11.6, FLOOR_Y + 0.12, 0.8), Vector3(-11.35, 1.07, 5.2))
	_pbox(Vector3(-11.6, 1.07, 0.74), Vector3(-11.26, 1.13, 5.26))
	for sy in [1.65, 2.15, 2.65]:
		_pbox(Vector3(-11.6, sy, 0.9), Vector3(-11.26, sy + 0.05, 5.1))
	for dz in [0.9, 3.0, 5.1]:
		_pbox(Vector3(-11.6, 1.13, dz - 0.03), Vector3(-11.29, 2.95, dz + 0.03))
	for sx in [-11.1, -9.8]:
		_frustum("y", Vector3(sx, 0, 3.0), 2.9, 3.24, 0.012, 0.012, 6, true, true)
	_pbox(Vector3(-11.2, 2.35, 2.95), Vector3(-9.7, 2.95, 3.03))
	_pbox(Vector3(-11.28, 2.95, 2.91), Vector3(-9.62, 3.03, 3.07))
	_pbox(Vector3(-11.28, 2.27, 2.91), Vector3(-9.62, 2.35, 3.07))
	_pbox(Vector3(-11.5, 3.18, 2.75), Vector3(-9.6, 3.24, 3.35))
	for cx in [-11.2, -10.85, -10.5, -10.15, -9.8]:
		for cz in [2.88, 3.05, 3.22]:
			_frustum("y", Vector3(cx, 0, cz), 3.04, 3.18, 0.055, 0.042, 6, true, true)

	_use("Int_Botol")
	for si in 3:
		var by := 1.70 + si * 0.5
		for bi in 12:
			if (si == 1 and (bi == 3 or bi == 8)) or (si == 2 and bi == 5):
				continue
			_bottle(-11.42, by, 1.0 + bi * 0.30)

	_use("Int_Bar")
	for ti in 3:
		var tz := 1.75 + ti * 0.75
		_frustum("y", Vector3(-9.95, 0, tz), 1.48, 1.82, 0.022, 0.022, 8, true, false)
		_frustum("x", Vector3(0, 1.80, tz), -9.95, -9.70, 0.02, 0.02, 8, false, false)
		_frustum("y", Vector3(-9.70, 0, tz), 1.68, 1.80, 0.016, 0.016, 8, false, true)
		_pbox(Vector3(-9.98, 1.82, tz - 0.02), Vector3(-9.92, 1.92, tz + 0.02))

	_use("Int_Stool")
	for i in 6:
		var sz := 1.0 + i * 0.62
		_frustum("y", Vector3(-8.85, 0, sz), 1.02, 1.08, 0.21, 0.19, 8, true, true)
		_frustum("y", Vector3(-8.85, 0, sz), FLOOR_Y, 1.02, 0.045, 0.045, 6, true, false)
		_pbox(Vector3(-9.02, FLOOR_Y, sz - 0.03), Vector3(-8.68, FLOOR_Y + 0.05, sz + 0.03))
		_pbox(Vector3(-8.88, FLOOR_Y, sz - 0.17), Vector3(-8.82, FLOOR_Y + 0.05, sz + 0.17))

	_use("Int_Bar")
	_pbox(Vector3(-11.6, 1.65, 5.15), Vector3(-11.55, 2.3, 5.85))
	for ki in 3:
		var kz := 5.28 + ki * 0.22
		_frustum("x", Vector3(0, 2.15, kz), -11.55, -11.49, 0.012, 0.012, 6, true, true)
		_pbox(Vector3(-11.51, 1.88, kz - 0.03), Vector3(-11.48, 2.1, kz + 0.03))
	_pbox(Vector3(-11.55, 0.65, 5.95), Vector3(-11.1, 0.72, 7.25))
	for lz in [6.05, 7.15]:
		_pbox(Vector3(-11.52, 0.27, lz - 0.04), Vector3(-11.44, 0.65, lz + 0.04))
		_pbox(Vector3(-11.2, 0.27, lz - 0.04), Vector3(-11.12, 0.65, lz + 0.04))
	_pbox(Vector3(-11.57, 0.72, 5.95), Vector3(-11.51, 1.1, 7.25))
	_frustum("y", Vector3(-9.7, 0, 6.55), 0.27, 0.32, 0.18, 0.16, 8, true, true)
	_frustum("y", Vector3(-9.7, 0, 6.55), 0.32, 1.95, 0.025, 0.022, 6, true, true)
	_pbox(Vector3(-9.95, 1.82, 6.52), Vector3(-9.45, 1.87, 6.58))
	_pbox(Vector3(-9.73, 1.82, 6.3), Vector3(-9.67, 1.87, 6.8))

	_use("Int_Tangga")
	var run_x := (STAIR_X1 - STAIR_X0) / float(STAIR_N)
	var rise := (FLOOR2_Y - FLOOR_Y) / float(STAIR_N)
	for i in STAIR_N:
		var sx0 := STAIR_X0 + i * run_x
		var sx1 := sx0 + run_x
		var top := FLOOR_Y + (i + 1) * rise
		_pbox(Vector3(sx0, top - 0.07, STAIR_Z0), Vector3(sx1 + 0.03, top, STAIR_Z1))
		_pbox(Vector3(sx0, top - rise, STAIR_Z0 + 0.04), Vector3(sx0 + 0.05, top - 0.07, STAIR_Z1 - 0.04))
	for sz in [STAIR_Z0 + 0.09, STAIR_Z1 - 0.09]:
		_beam_between(Vector3(STAIR_X0, FLOOR_Y + 0.1, sz), Vector3(STAIR_X1, FLOOR2_Y - 0.05, sz), 0.30, 0.10)
	var rail_z := STAIR_Z1 - 0.14
	for bi in 7:
		var step_i := 1 + bi * 2
		var bx := STAIR_X0 + (step_i + 0.5) * run_x
		var by0 := FLOOR_Y + (step_i + 1) * rise
		var rail_y := FLOOR_Y + (bx - STAIR_X0) / (STAIR_X1 - STAIR_X0) * (FLOOR2_Y - FLOOR_Y) + 0.92
		_frustum("y", Vector3(bx, 0, rail_z), by0, rail_y, 0.022, 0.022, 6, false, false)
	_beam_between(Vector3(STAIR_X0, FLOOR_Y + 0.92, rail_z), Vector3(STAIR_X1, FLOOR2_Y + 0.92, rail_z), 0.08, 0.09)
	_pbox(Vector3(STAIR_X0 - 0.08, FLOOR_Y, rail_z - 0.08), Vector3(STAIR_X0 + 0.08, 1.35, rail_z + 0.08))
	_pbox(Vector3(STAIR_X0 - 0.11, 1.35, rail_z - 0.11), Vector3(STAIR_X0 + 0.11, 1.45, rail_z + 0.11))
	_pbox(Vector3(STAIR_X1 - 0.08, FLOOR2_Y, rail_z - 0.08), Vector3(STAIR_X1 + 0.08, FLOOR2_Y + 1.2, rail_z + 0.08))
	_pbox(Vector3(STAIR_X1 - 0.11, FLOOR2_Y + 1.2, rail_z - 0.11), Vector3(STAIR_X1 + 0.11, FLOOR2_Y + 1.3, rail_z + 0.11))

	_use("Detail_Kayu_L1")
	_obbox(Vector3(-5.28, FLOOR_Y + 1.0, -5.33), Vector3(1.0, 2.0, 0.05), Vector3(0, -70.0, 0))
	_use("Detail_Besi_L1")
	_pbox(Vector3(-4.78, FLOOR_Y + 0.95, -5.56), Vector3(-4.68, FLOOR_Y + 1.02, -5.5))
	_use("Int_Gudang")
	_pbox(Vector3(GUD_X0 + 0.1, 1.0, GUD_Z0 + 0.05), Vector3(GUD_X1 - 0.1, 1.05, GUD_Z0 + 0.35))
	_pbox(Vector3(GUD_X0 + 0.1, 1.6, GUD_Z0 + 0.05), Vector3(GUD_X1 - 0.1, 1.65, GUD_Z0 + 0.35))
	_pbox(Vector3(GUD_X0 + 0.1, 2.2, GUD_Z0 + 0.05), Vector3(GUD_X1 - 0.1, 2.25, GUD_Z0 + 0.35))
	for tx in [GUD_X0 + 0.15, GUD_X0 + 0.95, GUD_X1 - 0.15]:
		_pbox(Vector3(tx - 0.03, FLOOR_Y, GUD_Z0 + 0.05), Vector3(tx + 0.03, 2.25, GUD_Z0 + 0.11))
	for jx in [-6.2, -5.85, -5.5, -5.15, -4.8, -4.45]:
		_frustum("y", Vector3(jx, 0, -7.43), 1.05, 1.26, 0.07, 0.065, 6, true, true)
	for jx in [-6.15, -5.8, -5.45, -5.1, -4.75, -4.4]:
		_frustum("y", Vector3(jx, 0, -7.43), 1.65, 1.85, 0.06, 0.055, 6, true, true)
	for jx in [-6.1, -5.7, -5.3, -4.9, -4.5]:
		_frustum("y", Vector3(jx, 0, -7.43), 2.25, 2.42, 0.055, 0.05, 6, true, true)
	_hbarrel_x(-6.35, -5.55, 0.50, -7.0, 0.34)
	_hbarrel_x(-5.45, -4.65, 0.50, -7.0, 0.34)
	_frustum("y", Vector3(-6.2, 0, -6.3), FLOOR_Y, FLOOR_Y + 0.44, 0.28, 0.31, 8, true, false)
	_frustum("y", Vector3(-6.2, 0, -6.3), FLOOR_Y + 0.44, FLOOR_Y + 0.88, 0.31, 0.27, 8, false, true)
	_pbox(Vector3(-6.4, FLOOR_Y, -5.9), Vector3(-5.8, FLOOR_Y + 0.42, -5.7))
	_frustum("y", Vector3(-4.55, 0, -6.6), FLOOR_Y, FLOOR_Y + 0.32, 0.2, 0.24, 8, true, true)
	_sack(-4.5, FLOOR_Y, -6.0, 0.2)
	_sack(-4.85, FLOOR_Y, -5.8, 0.18)

	_use("Int_Gudang")
	_sack(-8.2, FLOOR_Y, -7.0, 0.22)
	_sack(-7.8, FLOOR_Y, -6.3, 0.2)
	_pbox(Vector3(-8.4, FLOOR_Y, -6.1), Vector3(-7.9, FLOOR_Y + 0.42, -5.8))
	_use("Int_Tong_Bir")
	_frustum("y", Vector3(-7.3, 0, -6.8), FLOOR_Y, FLOOR_Y + 0.42, 0.28, 0.31, 8, true, false)
	_frustum("y", Vector3(-7.3, 0, -6.8), FLOOR_Y + 0.42, FLOOR_Y + 0.85, 0.31, 0.27, 8, false, true)
	_frustum("y", Vector3(-7.3, 0, -6.15), FLOOR_Y, FLOOR_Y + 0.42, 0.28, 0.31, 8, true, false)
	_frustum("y", Vector3(-7.3, 0, -6.15), FLOOR_Y + 0.42, FLOOR_Y + 0.85, 0.31, 0.27, 8, false, true)

	_use("Int_Perapian")
	_pbox(Vector3(10.35, FLOOR_Y, -4.0), Vector3(11.6, 0.3, -1.75))
	_pbox(Vector3(10.85, 0.3, -3.85), Vector3(11.6, 1.8, -3.4))
	_pbox(Vector3(10.85, 0.3, -2.4), Vector3(11.6, 1.8, -1.95))
	_pbox(Vector3(10.85, 1.8, -3.85), Vector3(11.6, 2.02, -1.95))
	_pbox(Vector3(11.48, 0.3, -3.4), Vector3(11.6, 1.8, -2.4))
	_pbox(Vector3(10.85, 0.3, -3.4), Vector3(11.48, 0.36, -2.4))
	_pbox(Vector3(10.68, 2.02, -4.0), Vector3(11.6, 2.2, -1.8))
	_pbox(Vector3(10.8, 1.86, -3.78), Vector3(10.92, 2.02, -3.56))
	_pbox(Vector3(10.8, 1.86, -2.24), Vector3(10.92, 2.02, -2.02))
	_pbox(Vector3(11.1, 2.2, -3.6), Vector3(11.6, H1, -2.2))
	for vi in 5:
		var vz := -3.72 + vi * 0.36
		_obbox(Vector3(10.83, 1.91, vz + 0.15), Vector3(0.06, 0.2, 0.3), Vector3(0, 0, 0))
	_use("Int_Besi_L1")
	_pbox(Vector3(11.0, 0.36, -3.25), Vector3(11.04, 0.46, -2.55))
	_pbox(Vector3(11.28, 0.36, -3.25), Vector3(11.32, 0.46, -2.55))
	for az in [-3.3, -2.5]:
		_pbox(Vector3(11.05, 0.36, az - 0.03), Vector3(11.23, 0.55, az + 0.03))
		_frustum("y", Vector3(11.08, 0, az), 0.55, 0.68, 0.025, 0.02, 6, true, true)
	_use("Int_Kayu_Bakar_L1")
	for lz in [-2.95, -2.75]:
		_frustum("z", Vector3(11.15, 0.52, 0), lz - 0.35, lz + 0.35, 0.075, 0.075, 8, true, true)
	_frustum("z", Vector3(11.15, 0.65, 0), -3.2, -2.5, 0.07, 0.07, 8, true, true)
	for fz in [-1.62, -1.44, -1.26]:
		_frustum("x", Vector3(0, 0.235, fz), 10.8, 11.5, 0.085, 0.085, 8, true, true)
	for fz in [-1.53, -1.35]:
		_frustum("x", Vector3(0, 0.40, fz), 10.85, 11.45, 0.085, 0.085, 8, true, true)
	_frustum("x", Vector3(0, 0.56, -1.44), 10.9, 11.4, 0.085, 0.085, 8, true, true)
	_frustum("y", Vector3(10.55, 0, -2.35), FLOOR_Y, 1.15, 0.018, 0.018, 6, true, true)
	_frustum("y", Vector3(10.62, 0, -2.2), FLOOR_Y, 1.15, 0.018, 0.018, 6, true, true)

	for mx in [2.5, 6.0]:
		for mz in [0.5, 4.5]:
			_table_set(mx, mz)
	for mx in [-6.3, 0.8]:
		_table_set(mx, -5.6)
	_use("Int_Karpet_L1")
	_pbox(Vector3(-0.6, FLOOR_Y + 0.005, 0.2), Vector3(0.6, FLOOR_Y + 0.025, 6.2))
	_pbox(Vector3(-0.75, FLOOR_Y + 0.005, 0.05), Vector3(0.75, FLOOR_Y + 0.02, 0.2))
	_pbox(Vector3(-0.75, FLOOR_Y + 0.005, 6.2), Vector3(0.75, FLOOR_Y + 0.02, 6.35))
	_pbox(Vector3(4.0, FLOOR_Y + 0.005, 2.1), Vector3(8.6, FLOOR_Y + 0.025, 3.7))
	_pbox(Vector3(-7.4, FLOOR_Y + 0.005, -5.4), Vector3(1.9, FLOOR_Y + 0.02, -4.3))

	_use("Int_Bar")
	_pbox(Vector3(-3.6, FLOOR_Y, -7.5), Vector3(-1.8, 0.95, -7.1))
	_pbox(Vector3(-3.65, 0.95, -7.55), Vector3(-1.75, 1.02, -7.05))
	_pbox(Vector3(-3.55, FLOOR_Y + 0.08, -7.13), Vector3(-2.75, 0.85, -7.07))
	_pbox(Vector3(-2.65, FLOOR_Y + 0.08, -7.13), Vector3(-1.85, 0.85, -7.07))
	_mug(-3.3, 1.02, -7.3)
	_mug(-3.0, 1.02, -7.3)
	_bottle(-2.3, 1.02, -7.28)
	_pbox(Vector3(-0.4, FLOOR_Y, -7.5), Vector3(5.8, 0.95, -7.1))
	_pbox(Vector3(-0.45, 0.95, -7.55), Vector3(5.85, 1.02, -7.05))
	for i in 4:
		var px3 := -0.1 + i * 1.5
		_pbox(Vector3(px3, FLOOR_Y + 0.08, -7.13), Vector3(px3 + 1.1, 0.85, -7.07))
	_mug(0.2, 1.02, -7.28)
	_mug(1.0, 1.02, -7.28)
	_bottle(1.9, 1.02, -7.26)
	_bottle(2.2, 1.02, -7.26)
	_mug(3.6, 1.02, -7.28)
	_mug(4.6, 1.02, -7.28)
	_bottle(5.4, 1.02, -7.26)
	_pbox(Vector3(-0.2, 1.85, -7.58), Vector3(5.6, 1.9, -7.32))
	for jx in [0.2, 1.0, 1.8, 2.6, 3.4, 4.2, 5.0, 5.4]:
		_frustum("y", Vector3(jx, 0, -7.45), 1.9, 2.12, 0.07, 0.065, 6, true, true)

	_pbox(Vector3(11.05, FLOOR_Y, 4.4), Vector3(11.6, 0.95, 6.4))
	_pbox(Vector3(11.0, 0.95, 4.35), Vector3(11.6, 1.02, 6.45))
	_mug(11.3, 1.02, 4.8)
	_mug(11.3, 1.02, 5.2)
	_bottle(11.3, 1.02, 5.8)
	_use("Int_Tong_Bir")
	_frustum("y", Vector3(10.4, 0, 7.05), FLOOR_Y, FLOOR_Y + 0.42, 0.26, 0.29, 8, true, false)
	_frustum("y", Vector3(10.4, 0, 7.05), FLOOR_Y + 0.42, FLOOR_Y + 0.85, 0.29, 0.25, 8, false, true)

	_use("Int_Wastafel")
	_frustum("y", Vector3(6.4, 0, -7.33), FLOOR_Y, 0.75, 0.1, 0.09, 8, true, false)
	_pbox(Vector3(6.1, 0.75, -7.58), Vector3(6.7, 0.87, -7.1))
	_pbox(Vector3(6.1, 0.87, -7.58), Vector3(6.15, 0.90, -7.1))
	_pbox(Vector3(6.65, 0.87, -7.58), Vector3(6.7, 0.90, -7.1))
	_pbox(Vector3(6.15, 0.87, -7.58), Vector3(6.65, 0.90, -7.53))
	_pbox(Vector3(6.15, 0.87, -7.15), Vector3(6.65, 0.90, -7.1))
	_frustum("y", Vector3(6.4, 0, -7.52), 0.87, 1.08, 0.02, 0.02, 6, true, true)
	_frustum("z", Vector3(6.4, 1.07, 0), -7.52, -7.33, 0.018, 0.018, 6, true, true)
	_frustum("y", Vector3(6.4, 0, -7.33), 0.97, 1.07, 0.015, 0.015, 6, false, true)
	_pbox(Vector3(6.22, 1.25, -7.6), Vector3(6.58, 1.85, -7.56))

	_use("Int_Bak_Mandi")
	_pbox(Vector3(8.6, FLOOR_Y, -7.45), Vector3(10.4, 0.72, -7.38))
	_pbox(Vector3(8.6, FLOOR_Y, -6.82), Vector3(10.4, 0.72, -6.75))
	_pbox(Vector3(8.6, FLOOR_Y, -7.38), Vector3(8.67, 0.72, -6.82))
	_pbox(Vector3(10.33, FLOOR_Y, -7.38), Vector3(10.4, 0.72, -6.82))
	_pbox(Vector3(8.67, FLOOR_Y, -7.38), Vector3(10.33, 0.27, -6.82))
	_pbox(Vector3(8.56, 0.72, -7.49), Vector3(10.44, 0.78, -7.36))
	_pbox(Vector3(8.56, 0.72, -6.84), Vector3(10.44, 0.78, -6.71))
	_pbox(Vector3(8.56, 0.72, -7.36), Vector3(8.69, 0.78, -6.84))
	_pbox(Vector3(10.31, 0.72, -7.36), Vector3(10.44, 0.78, -6.84))
	_frustum("y", Vector3(10.2, 0, -7.05), 0.78, 1.0, 0.02, 0.02, 6, true, true)
	_frustum("y", Vector3(10.05, 0, -7.05), 0.78, 0.98, 0.02, 0.02, 6, true, true)

	_use("Int_Toilet")
	_pbox(Vector3(5.06, 0.55, -5.76), Vector3(5.24, 1.05, -5.24))
	_pbox(Vector3(5.24, FLOOR_Y, -5.66), Vector3(5.62, 0.5, -5.34))
	_pbox(Vector3(5.24, 0.5, -5.68), Vector3(5.64, 0.55, -5.32))
	_pbox(Vector3(7.25, FLOOR_Y, -7.6), Vector3(7.33, 2.2, -6.5))
	_frustum("x", Vector3(0, 1.45, -4.18), 8.2, 9.2, 0.02, 0.02, 6, true, true)
	_pbox(Vector3(8.35, 0.9, -4.22), Vector3(9.05, 1.43, -4.18))
	_use("Detail_Kayu_L1")
	_obbox(Vector3(6.6, 1.18, -4.34), Vector3(1.0, 2.05, 0.05), Vector3(0, 35.0, 0))
	_obbox(Vector3(5.08, 1.15, -6.2), Vector3(0.05, 1.95, 0.8), Vector3(0, -35.0, 0))

	_frustum("y", Vector3(11.15, 0, -7.05), FLOOR_Y, FLOOR_Y + 0.32, 0.14, 0.17, 8, true, true)
	_pbox(Vector3(10.9, 0.58, -6.45), Vector3(11.35, 0.64, -6.0))
	for bx2 in [10.95, 11.26]:
		for bz2 in [-6.42, -6.03]:
			_pbox(Vector3(bx2, FLOOR_Y, bz2 - 0.03), Vector3(bx2 + 0.05, 0.58, bz2 + 0.03))
	_pbox(Vector3(11.32, 1.35, -6.9), Vector3(11.6, 1.4, -5.9))
	for jz2 in [-6.7, -6.4, -6.1]:
		_frustum("y", Vector3(11.45, 0, jz2), 1.4, 1.62, 0.06, 0.055, 6, true, true)

	_use("Int_Plafon_Beam")
	for bi in 15:
		var bx := -10.5 + bi * 1.5
		if bx > STAIR_X0 and bx < STAIR_X1:
			_pbox(Vector3(bx - 0.075, 3.24, STAIR_Z1), Vector3(bx + 0.075, 3.49, 7.35))
			_pbox(Vector3(bx - 0.075, 3.24, -7.4), Vector3(bx + 0.075, 3.49, STAIR_Z0))
		else:
			_pbox(Vector3(bx - 0.075, 3.24, -7.4), Vector3(bx + 0.075, 3.49, 7.35))

	_use("Int_Lentera_Dalam")
	_sconce(-6.0, 2.45, 7.6, -1.0)
	_sconce(6.0, 2.45, 7.6, -1.0)
	_sconce(-9.5, 2.45, 7.6, -1.0)
	_sconce(5.45, 2.45, -4.0, 1.0)
	_hang_lantern(-3.0, 3.1, 3.22)
	_hang_lantern(4.5, 3.1, 3.22)


# ============================================================
# DETAIL INTERIOR L2
# ============================================================
func _detail_interior_l2() -> void:
	_use("Int_Tangga")
	var rail_h := 0.95
	_pbox(Vector3(STAIR_X0 - 0.05, FLOOR2_Y, STAIR_Z0), Vector3(STAIR_X0 + 0.05, FLOOR2_Y + 0.10, STAIR_Z1))
	_pbox(Vector3(STAIR_X0 - 0.05, FLOOR2_Y + rail_h, STAIR_Z0), Vector3(STAIR_X0 + 0.05, FLOOR2_Y + rail_h + 0.10, STAIR_Z1))
	var z_len := STAIR_Z1 - STAIR_Z0
	var n_bal_z := int(z_len / 0.22)
	for i in n_bal_z + 1:
		var bz := STAIR_Z0 + 0.08 + i * (z_len - 0.16) / maxf(1.0, float(n_bal_z))
		_frustum("y", Vector3(STAIR_X0, 0, bz), FLOOR2_Y, FLOOR2_Y + rail_h, 0.022, 0.022, 6, false, false)
	_pbox(Vector3(STAIR_X0, FLOOR2_Y, STAIR_Z1 - 0.05), Vector3(STAIR_X1, FLOOR2_Y + 0.10, STAIR_Z1 + 0.05))
	_pbox(Vector3(STAIR_X0, FLOOR2_Y + rail_h, STAIR_Z1 - 0.05), Vector3(STAIR_X1, FLOOR2_Y + rail_h + 0.10, STAIR_Z1 + 0.05))
	var x_len := STAIR_X1 - STAIR_X0
	var n_bal_x := int(x_len / 0.22)
	for i in n_bal_x + 1:
		var bx := STAIR_X0 + 0.08 + i * (x_len - 0.16) / maxf(1.0, float(n_bal_x))
		_frustum("y", Vector3(bx, 0, STAIR_Z1), FLOOR2_Y, FLOOR2_Y + rail_h, 0.022, 0.022, 6, false, false)
	_pbox(Vector3(STAIR_X0, FLOOR2_Y, STAIR_Z0 - 0.05), Vector3(STAIR_X1, FLOOR2_Y + 0.10, STAIR_Z0 + 0.05))
	_pbox(Vector3(STAIR_X0, FLOOR2_Y + rail_h, STAIR_Z0 - 0.05), Vector3(STAIR_X1, FLOOR2_Y + rail_h + 0.10, STAIR_Z0 + 0.05))
	for i in n_bal_x + 1:
		var bx := STAIR_X0 + 0.08 + i * (x_len - 0.16) / maxf(1.0, float(n_bal_x))
		_frustum("y", Vector3(bx, 0, STAIR_Z0), FLOOR2_Y, FLOOR2_Y + rail_h, 0.022, 0.022, 6, false, false)
	for corner in [Vector2(STAIR_X0, STAIR_Z0), Vector2(STAIR_X0, STAIR_Z1),
			Vector2(STAIR_X1, STAIR_Z1), Vector2(STAIR_X1, STAIR_Z0)]:
		_pbox(Vector3(corner.x - 0.08, FLOOR2_Y, corner.y - 0.08),
			Vector3(corner.x + 0.08, FLOOR2_Y + 1.12, corner.y + 0.08))
		_pbox(Vector3(corner.x - 0.11, FLOOR2_Y + 1.12, corner.y - 0.11),
			Vector3(corner.x + 0.11, FLOOR2_Y + 1.22, corner.y + 0.11))

	_use("Int_Karpet")
	_pbox(Vector3(-5.8, FLOOR2_Y + 0.01, -5.2), Vector3(6.4, FLOOR2_Y + 0.035, -3.6))
	_pbox(Vector3(-6.0, FLOOR2_Y + 0.01, -5.35), Vector3(-5.8, FLOOR2_Y + 0.03, -3.45))
	_pbox(Vector3(6.4, FLOOR2_Y + 0.01, -5.35), Vector3(6.6, FLOOR2_Y + 0.03, -3.45))
	_pbox(Vector3(-6.4, FLOOR2_Y + 0.01, -7.1), Vector3(-3.4, FLOOR2_Y + 0.03, -5.9))

	_use("Int_Meja")
	_pbox(Vector3(-3.2, FLOOR2_Y + 0.48, -7.85), Vector3(3.2, FLOOR2_Y + 0.56, -7.38))
	for lx in [-3.0, -1.1, 1.1, 3.0]:
		_pbox(Vector3(lx - 0.06, FLOOR2_Y, -7.8), Vector3(lx + 0.06, FLOOR2_Y + 0.48, -7.68))
	for lx in [-3.0, 3.0]:
		_pbox(Vector3(lx - 0.06, FLOOR2_Y, -7.55), Vector3(lx + 0.06, FLOOR2_Y + 0.48, -7.43))
	_use("Int_Meja_Props")
	_candle(-2.2, FLOOR2_Y + 0.56, -7.6)
	_candle(2.2, FLOOR2_Y + 0.56, -7.6)
	_bottle(-0.8, FLOOR2_Y + 0.56, -7.65)
	_bottle(0.8, FLOOR2_Y + 0.56, -7.65)

	_use("Int_Lentera_Dalam")
	_sconce(-2.0, FLOOR2_Y + 2.0, -8.03, 1.0)
	_sconce(2.0, FLOOR2_Y + 2.0, -8.03, 1.0)
	_sconce(7.02, FLOOR2_Y + 2.0, -6.8, 1.0)
	_hang_lantern(-4.5, -6.5, H2 - 0.25)
	_hang_lantern(1.5, -6.5, H2 - 0.25)
	_hang_lantern(5.5, -4.4, H2 - 0.25)

	_use("Int_Karpet")
	_pbox(Vector3(8.0, FLOOR2_Y + 0.01, -7.7), Vector3(11.3, FLOOR2_Y + 0.03, -5.9))
	_use("Int_Lemari")
	_pbox(Vector3(10.4, FLOOR2_Y, -7.9), Vector3(11.7, FLOOR2_Y + 1.35, -7.35))
	_pbox(Vector3(10.35, FLOOR2_Y + 1.35, -7.95), Vector3(11.75, FLOOR2_Y + 1.45, -7.3))
	_use("Int_Meja")
	_pbox(Vector3(7.4, FLOOR2_Y + 1.2, -8.0), Vector3(9.4, FLOOR2_Y + 1.25, -7.7))
	_pbox(Vector3(7.4, FLOOR2_Y + 1.7, -8.0), Vector3(9.4, FLOOR2_Y + 1.75, -7.7))
	_use("Int_Gudang")
	_pbox(Vector3(7.5, FLOOR2_Y, -7.1), Vector3(8.15, FLOOR2_Y + 0.45, -6.5))
	_pbox(Vector3(7.55, FLOOR2_Y + 0.45, -7.05), Vector3(8.1, FLOOR2_Y + 0.82, -6.55))
	_sack(7.6, FLOOR2_Y, -5.9, 0.22)
	_sack(7.95, FLOOR2_Y, -5.75, 0.2)
	for jx in [7.8, 8.2, 8.6, 9.0]:
		_frustum("y", Vector3(jx, 0, -7.85), FLOOR2_Y + 1.25, FLOOR2_Y + 1.48, 0.07, 0.065, 6, true, true)
	_use("Detail_Kayu_L1")
	_obbox(Vector3(8.47, FLOOR2_Y + 1.05, -5.55), Vector3(1.0, 2.0, 0.05), Vector3(0, 55.0, 0))
	_use("Detail_Besi_L1")
	_pbox(Vector3(8.9, FLOOR2_Y + 1.0, -5.42), Vector3(9.0, FLOOR2_Y + 1.07, -5.35))

	for idx in 3:
		var xc: float = -8.1 + idx * 8.1
		_use("Detail_Kayu_L1")
		var hinge_x: float = xc - 0.6
		_obbox(Vector3(hinge_x + 0.21, FLOOR2_Y + 1.05, -2.4), Vector3(0.05, 2.05, 1.15), Vector3(0, -70.0, 0))
		_use("Detail_Besi_L1")
		_pbox(Vector3(hinge_x + 0.02, FLOOR2_Y + 1.0, -2.88), Vector3(hinge_x + 0.12, FLOOR2_Y + 1.07, -2.82))

		_use("Int_Lemari")
		var wx0: float = xc - 2.6
		var wx1: float = xc - 1.2
		_pbox(Vector3(wx0, FLOOR2_Y, -2.65), Vector3(wx1, FLOOR2_Y + 2.05, -2.05))
		_pbox(Vector3(wx0 - 0.05, FLOOR2_Y + 2.05, -2.7), Vector3(wx1 + 0.05, FLOOR2_Y + 2.16, -2.0))
		_use("Int_Meja")
		_pbox(Vector3((wx0 + wx1) * 0.5 - 0.015, FLOOR2_Y + 0.12, -2.07), Vector3((wx0 + wx1) * 0.5 + 0.015, FLOOR2_Y + 1.98, -2.02))
		_use("Detail_Besi_L1")
		_pbox(Vector3((wx0 + wx1) * 0.5 - 0.12, FLOOR2_Y + 1.0, -2.05), Vector3((wx0 + wx1) * 0.5 - 0.07, FLOOR2_Y + 1.08, -1.99))
		_pbox(Vector3((wx0 + wx1) * 0.5 + 0.07, FLOOR2_Y + 1.0, -2.05), Vector3((wx0 + wx1) * 0.5 + 0.12, FLOOR2_Y + 1.08, -1.99))

		_use("Int_Karpet")
		_pbox(Vector3(xc - 1.75, FLOOR2_Y + 0.01, 0.15), Vector3(xc + 1.75, FLOOR2_Y + 0.03, 3.55))

		_use("Int_Meja")
		_pbox(Vector3(xc - 0.98, FLOOR2_Y, 0.68), Vector3(xc + 0.98, FLOOR2_Y + 0.22, 2.95))
		for lx in [xc - 0.95, xc + 0.87]:
			for lz in [0.72, 2.85]:
				_pbox(Vector3(lx, FLOOR2_Y, lz - 0.05), Vector3(lx + 0.08, FLOOR2_Y + 0.22, lz + 0.03))
		_pbox(Vector3(xc - 1.02, FLOOR2_Y + 0.15, 0.62), Vector3(xc + 1.02, FLOOR2_Y + 1.15, 0.72))
		_use("Int_Bantal")
		_pbox(Vector3(xc - 0.88, FLOOR2_Y + 0.22, 0.78), Vector3(xc + 0.88, FLOOR2_Y + 0.50, 2.85))
		_pbox(Vector3(xc - 0.74, FLOOR2_Y + 0.50, 0.92), Vector3(xc - 0.08, FLOOR2_Y + 0.66, 1.30))
		_pbox(Vector3(xc + 0.08, FLOOR2_Y + 0.50, 0.92), Vector3(xc + 0.74, FLOOR2_Y + 0.66, 1.30))
		_use("Int_Karpet")
		_pbox(Vector3(xc - 0.90, FLOOR2_Y + 0.50, 1.45), Vector3(xc + 0.90, FLOOR2_Y + 0.58, 2.88))
		_pbox(Vector3(xc - 0.90, FLOOR2_Y + 0.58, 1.45), Vector3(xc - 0.75, FLOOR2_Y + 0.62, 2.88))

		_use("Int_Meja")
		_pbox(Vector3(xc - 1.52, FLOOR2_Y, 0.72), Vector3(xc - 1.06, FLOOR2_Y + 0.55, 1.22))
		_pbox(Vector3(xc + 1.06, FLOOR2_Y, 0.72), Vector3(xc + 1.52, FLOOR2_Y + 0.55, 1.22))
		_use("Int_Meja_Props")
		_candle(xc - 1.3, FLOOR2_Y + 0.55, 0.97)
		_candle(xc + 1.3, FLOOR2_Y + 0.55, 0.97)

		_use("Int_Meja")
		_pbox(Vector3(xc - 0.78, FLOOR2_Y + 0.74, 7.15), Vector3(xc + 0.78, FLOOR2_Y + 0.82, 7.75))
		for lx in [xc - 0.72, xc + 0.64]:
			for lz in [7.2, 7.68]:
				_pbox(Vector3(lx, FLOOR2_Y, lz), Vector3(lx + 0.08, FLOOR2_Y + 0.74, lz + 0.08))
		_pbox(Vector3(xc + 0.25, FLOOR2_Y + 0.45, 7.2), Vector3(xc + 0.72, FLOOR2_Y + 0.74, 7.7))
		_use("Detail_Besi_L1")
		_pbox(Vector3(xc + 0.42, FLOOR2_Y + 0.58, 7.68), Vector3(xc + 0.56, FLOOR2_Y + 0.64, 7.73))
		_use("Int_Kursi")
		_chair(xc, 6.55, 0.0, FLOOR2_Y)

		if idx == 0:
			_use("Ext_Planter")
			_frustum("y", Vector3(xc + 1.25, 0, 6.3), FLOOR2_Y, FLOOR2_Y + 0.32, 0.14, 0.17, 8, true, true)
			_use("Int_Tanaman")
			_frustum("y", Vector3(xc + 1.25, 0, 6.3), FLOOR2_Y + 0.32, FLOOR2_Y + 0.72, 0.22, 0.16, 6, true, true)
			_frustum("y", Vector3(xc + 1.15, 0, 6.22), FLOOR2_Y + 0.45, FLOOR2_Y + 0.85, 0.18, 0.12, 6, true, true)
			_frustum("y", Vector3(xc + 1.35, 0, 6.38), FLOOR2_Y + 0.45, FLOOR2_Y + 0.80, 0.16, 0.10, 6, true, true)
		elif idx == 1:
			_use("Int_Buku")
			_pbox(Vector3(xc - 0.45, FLOOR2_Y + 0.82, 7.3), Vector3(xc - 0.05, FLOOR2_Y + 0.88, 7.55))
			_obbox(Vector3(xc - 0.25, FLOOR2_Y + 0.92, 7.42), Vector3(0.36, 0.06, 0.26), Vector3(0, 15.0, 0))
			_use("Int_Meja_Props")
			_pbox(Vector3(xc + 0.15, FLOOR2_Y + 0.82, 7.32), Vector3(xc + 0.55, FLOOR2_Y + 0.85, 7.52))
			_obbox(Vector3(xc + 0.22, FLOOR2_Y + 0.86, 7.42), Vector3(0.18, 0.02, 0.24), Vector3(0, 0, 8))
			_obbox(Vector3(xc + 0.48, FLOOR2_Y + 0.86, 7.42), Vector3(0.18, 0.02, 0.24), Vector3(0, 0, -8))
		else:
			_use("Int_Kursi")
			_pbox(Vector3(xc + 1.35, FLOOR2_Y + 0.25, 4.1), Vector3(xc + 1.95, FLOOR2_Y + 0.45, 4.7))
			_pbox(Vector3(xc + 1.35, FLOOR2_Y + 0.45, 4.62), Vector3(xc + 1.95, FLOOR2_Y + 0.95, 4.72))
			_pbox(Vector3(xc + 1.30, FLOOR2_Y + 0.45, 4.1), Vector3(xc + 1.40, FLOOR2_Y + 0.68, 4.7))
			_pbox(Vector3(xc + 1.90, FLOOR2_Y + 0.45, 4.1), Vector3(xc + 2.00, FLOOR2_Y + 0.68, 4.7))
			_use("Int_Meja")
			_pbox(Vector3(xc + 2.1, FLOOR2_Y + 0.40, 4.2), Vector3(xc + 2.5, FLOOR2_Y + 0.46, 4.6))
			_frustum("y", Vector3(xc + 2.3, 0, 4.4), FLOOR2_Y, FLOOR2_Y + 0.40, 0.06, 0.06, 6, true, true)
			_use("Int_Meja_Props")
			_candle(xc + 2.3, FLOOR2_Y + 0.46, 4.4)

		_use("Int_Lentera_Dalam")
		_sconce(xc - 1.15, FLOOR2_Y + 2.0, 8.03, -1.0)
		_sconce(xc + 1.15, FLOOR2_Y + 2.0, 8.03, -1.0)


# ============================================================
# HELPER INTERIOR
# ============================================================
func _bottle(x: float, y: float, z: float) -> void:
	_frustum("y", Vector3(x, 0, z), y, y + 0.20, 0.045, 0.045, 6, true, false)
	_frustum("y", Vector3(x, 0, z), y + 0.20, y + 0.30, 0.018, 0.016, 6, false, true)


func _mug(x: float, y: float, z: float) -> void:
	_frustum("y", Vector3(x, 0, z), y, y + 0.12, 0.05, 0.042, 6, true, true)


func _candle(x: float, y: float, z: float) -> void:
	_frustum("y", Vector3(x, 0, z), y, y + 0.13, 0.028, 0.024, 6, true, true)


func _sack(x: float, y: float, z: float, r: float) -> void:
	_frustum("y", Vector3(x, 0, z), y, y + r * 2.0, r, r * 0.72, 8, true, false)
	_frustum("y", Vector3(x, 0, z), y + r * 2.0, y + r * 2.5, r * 0.72, r * 0.4, 8, false, true)


func _hbarrel_x(x0: float, x1: float, y: float, z: float, r: float) -> void:
	var blen := x1 - x0
	var c := Vector3(0, y, z)
	_frustum("x", c, x0, x0 + blen * 0.3, r * 0.82, r, 8, true, false)
	_frustum("x", c, x0 + blen * 0.3, x0 + blen * 0.7, r, r, 8, false, false)
	_frustum("x", c, x0 + blen * 0.7, x1, r, r * 0.82, 8, false, true)


func _chair(x: float, z: float, yaw_deg: float, base_y: float = 0.0) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var parts: Array = [
		[Vector3(0, 0.605, 0), Vector3(0.44, 0.05, 0.44)],
		[Vector3(-0.18, 0.375, -0.18), Vector3(0.045, 0.45, 0.045)],
		[Vector3(0.18, 0.375, -0.18), Vector3(0.045, 0.45, 0.045)],
		[Vector3(-0.18, 0.375, 0.18), Vector3(0.045, 0.45, 0.045)],
		[Vector3(0.18, 0.375, 0.18), Vector3(0.045, 0.45, 0.045)],
		[Vector3(-0.18, 0.85, -0.2), Vector3(0.045, 0.5, 0.045)],
		[Vector3(0.18, 0.85, -0.2), Vector3(0.045, 0.5, 0.045)],
		[Vector3(0, 0.98, -0.2), Vector3(0.42, 0.16, 0.045)],
		[Vector3(0, 0.80, -0.2), Vector3(0.42, 0.07, 0.045)],
	]
	for p in parts:
		var p0: Vector3 = p[0]
		var ps: Vector3 = p[1]
		var w: Vector3 = Vector3(x, base_y, z) + b * p0
		_obbox(w, ps, Vector3(0.0, yaw_deg, 0.0))


func _table_set(mx: float, mz: float) -> void:
	_use("Int_Meja")
	_pbox(Vector3(mx - 0.65, FLOOR_Y + 0.61, mz - 0.65), Vector3(mx + 0.65, FLOOR_Y + 0.68, mz + 0.65))
	for lx in [mx - 0.52, mx + 0.43]:
		for lz in [mz - 0.52, mz + 0.43]:
			_pbox(Vector3(lx, FLOOR_Y, lz), Vector3(lx + 0.09, FLOOR_Y + 0.61, lz + 0.09))
	_pbox(Vector3(mx - 0.6, FLOOR_Y + 0.53, mz - 0.52), Vector3(mx + 0.6, FLOOR_Y + 0.61, mz - 0.47))
	_pbox(Vector3(mx - 0.6, FLOOR_Y + 0.53, mz + 0.47), Vector3(mx + 0.6, FLOOR_Y + 0.61, mz + 0.52))
	_pbox(Vector3(mx - 0.52, FLOOR_Y + 0.53, mz - 0.6), Vector3(mx - 0.47, FLOOR_Y + 0.61, mz + 0.6))
	_pbox(Vector3(mx + 0.47, FLOOR_Y + 0.53, mz - 0.6), Vector3(mx + 0.52, FLOOR_Y + 0.61, mz + 0.6))
	_use("Int_Kursi")
	_chair(mx - 0.95, mz, 90.0, FLOOR_Y)
	_chair(mx + 0.95, mz, -90.0, FLOOR_Y)
	_chair(mx, mz - 0.95, 0.0, FLOOR_Y)
	_chair(mx, mz + 0.95, 180.0, FLOOR_Y)
	_use("Int_Meja_Props")
	_mug(mx - 0.25, FLOOR_Y + 0.68, mz + 0.18)
	_mug(mx + 0.28, FLOOR_Y + 0.68, mz - 0.15)
	_bottle(mx + 0.12, FLOOR_Y + 0.68, mz + 0.32)
	_candle(mx - 0.18, FLOOR_Y + 0.68, mz - 0.3)


func _sconce(x: float, y: float, z: float, dir: float) -> void:
	_pbox(Vector3(x - 0.09, y - 0.12, z + minf(0.0, dir * 0.04)),
		Vector3(x + 0.09, y + 0.12, z + maxf(0.0, dir * 0.04)))
	var za := z + dir * 0.02
	var zb := z + dir * 0.32
	_pbox(Vector3(x - 0.03, y + 0.08, minf(za, zb)), Vector3(x + 0.03, y + 0.13, maxf(za, zb)))
	var lz := z + dir * 0.32
	_pbox(Vector3(x - 0.12, y - 0.42, lz - 0.12), Vector3(x + 0.12, y - 0.06, lz + 0.12))
	_frustum("y", Vector3(x, 0, lz), y - 0.06, y + 0.10, 0.16, 0.04, 4, true, true)
	_frustum("y", Vector3(x, 0, lz), y - 0.52, y - 0.42, 0.02, 0.12, 4, true, true)


func _hang_lantern(x: float, z: float, y_top: float) -> void:
	_frustum("y", Vector3(x, 0, z), y_top - 0.35, y_top, 0.015, 0.015, 6, true, true)
	_pbox(Vector3(x - 0.11, y_top - 0.78, z - 0.11), Vector3(x + 0.11, y_top - 0.44, z + 0.11))
	_frustum("y", Vector3(x, 0, z), y_top - 0.44, y_top - 0.34, 0.14, 0.035, 4, true, true)
	_frustum("y", Vector3(x, 0, z), y_top - 0.86, y_top - 0.78, 0.02, 0.11, 4, true, true)


# ============================================================
# HELPER EKSTERIOR
# ============================================================
func _quoin(cx: float, cz: float, sx: int, sz: int, y0: float, y1: float, lx: float, lz: float) -> void:
	var xa := cx - sx * 0.08
	var xb := cx + sx * lx
	var za := cz - sz * 0.08
	var zb := cz + sz * lz
	_pbox(Vector3(minf(xa, xb), y0, minf(za, zb)), Vector3(maxf(xa, xb), y1, maxf(za, zb)))


func _knee_brace_xy(x: float, dir: float, y_low: float, y_high: float, zc: float) -> void:
	var p0 := Vector2(x, y_low)
	var p1 := Vector2(x + dir * 0.7, y_high)
	var mid := (p0 + p1) * 0.5
	var d := p1 - p0
	var ang := rad_to_deg(atan2(d.y, d.x))
	_obbox(Vector3(mid.x, mid.y, zc), Vector3(d.length(), 0.12, 0.12), Vector3(0, 0, ang))


func _lantern(x: float, z: float, y_arm: float, from_post: bool) -> void:
	if from_post:
		_pbox(Vector3(x - 0.05, y_arm, z - 0.5), Vector3(x + 0.05, y_arm + 0.08, z + 0.03))
	else:
		_pbox(Vector3(x - 0.05, y_arm, Z1), Vector3(x + 0.05, y_arm + 0.08, z + 0.03))
	_pbox(Vector3(x - 0.15, y_arm - 0.48, z - 0.15), Vector3(x + 0.15, y_arm - 0.1, z + 0.15))
	_frustum("y", Vector3(x, 0, z), y_arm - 0.1, y_arm, 0.18, 0.06, 4, true, true)
	_frustum("y", Vector3(x, 0, z), y_arm - 0.58, y_arm - 0.48, 0.02, 0.15, 4, true, true)


func _half_disc(cx: float, cy: float, zf: float, zb: float, r: float, segs: int) -> void:
	var c := Vector3(cx, cy, (zf + zb) * 0.5)
	var cf := Vector3(cx, cy, zf)
	var cb := Vector3(cx, cy, zb)
	for i in segs:
		var a0 := PI * float(i) / segs
		var a1 := PI * float(i + 1) / segs
		var p0f := Vector3(cx + cos(a0) * r, cy + sin(a0) * r, zf)
		var p1f := Vector3(cx + cos(a1) * r, cy + sin(a1) * r, zf)
		var p0b := Vector3(p0f.x, p0f.y, zb)
		var p1b := Vector3(p1f.x, p1f.y, zb)
		_poly([cf, p0f, p1f], c)
		_poly([cb, p1b, p0b], c)
		_poly([p0f, p1f, p1b, p0b], c)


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
	for f in [[p000, p001, p011, p010], [p100, p110, p111, p101], [p000, p100, p101, p001],
			[p010, p011, p111, p110], [p000, p010, p110, p100], [p001, p101, p111, p011]]:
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


# ============================================================
# HELPER SURFACE / GEOMETRI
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
	for f in [[p000, p001, p011, p010], [p100, p110, p111, p101], [p000, p100, p101, p001],
			[p010, p011, p111, p110], [p000, p010, p110, p100], [p001, p101, p111, p011]]:
		_poly(f, c)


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
		_st.add_vertex(a)
		_st.set_normal(nn)
		_st.add_vertex(b)
		_st.set_normal(nn)
		_st.add_vertex(c)
