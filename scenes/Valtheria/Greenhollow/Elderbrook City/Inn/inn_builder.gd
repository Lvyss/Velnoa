@tool
extends EditorScript
## inn_builder.gd -- Blockout + Detail L1 + Interior L1 Penginapan (Fase 3-4)
## Bangunan 24 x 16 m. L1 4.0, L2 3.5, atap 2.5 (ridge 10), cerobong 11.
## Plot: depan 7, belakang 4, kiri 4, kanan 4 m.
## Output HANYA di folder Inn/: inn_mesh.res + inn_blockout.tscn (tanpa material).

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

# --- Bangunan ---
const X0 := -12.0
const X1 := 12.0
const Z0 := -8.0
const Z1 := 8.0
const H1 := 4.0
const H2 := 7.5
const RIDGE := 10.0
const CHIM_TOP := 11.0
const OVERHANG := 0.35
const T_BATU := 0.4
const T_TIMBER := 0.3
const FLOOR_Y := 0.15
const FLOOR2_Y := 4.15

var _sts: Dictionary = {}
var _st: SurfaceTool


func _run() -> void:
	print("=== inn_builder: Generate Penginapan (24x16, L1 + interior) ===")
	_sts.clear()
	_st = null
	_build_all()

	var mesh := ArrayMesh.new()
	for nm in _sts:
		var st: SurfaceTool = _sts[nm]
		st.commit(mesh)
		mesh.surface_set_name(mesh.get_surface_count() - 1, String(nm))
	_sts.clear()
	_st = null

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
	env.background_color = Color(0.72, 0.78, 0.85)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.78, 0.85)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.name = "PreviewEnv"
	we.environment = env
	pv.add_child(we)
	we.owner = root

	var sun := DirectionalLight3D.new()
	sun.name = "PreviewSun"
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	pv.add_child(sun)
	sun.owner = root

	var cam := Camera3D.new()
	cam.name = "PreviewCam"
	cam.fov = 60.0
	cam.near = 0.1
	cam.far = 250.0
	cam.transform = Transform3D(Basis.IDENTITY, Vector3(18.0, 13.0, 24.0)).looking_at(Vector3(0.0, 4.5, 2.0), Vector3.UP)
	cam.current = true
	pv.add_child(cam)
	cam.owner = root


# ============================================================
# BUILD SEMUA
# ============================================================
func _build_all() -> void:
	# ALAS
	_use("Alas")
	_pbox(Vector3(PLOT_X0, -0.15, PLOT_Z0), Vector3(PLOT_X1, 0.0, PLOT_Z1))

	# LANTAI
	_use("Lantai_Batu")
	_pbox(Vector3(X0, 0.0, Z0), Vector3(X1, FLOOR_Y, Z1))

	_use("Lantai_Kayu")
	var lx0 := X0 - OVERHANG
	var lx1 := X1 + OVERHANG
	var lz0 := Z0 - OVERHANG
	var lz1 := Z1 + OVERHANG
	# L2 floor dengan lubang tangga X -11..-9, Z -7.6..-3.6
	_pbox(Vector3(lx0, H1, -3.6), Vector3(lx1, FLOOR2_Y, lz1))
	_pbox(Vector3(lx0, H1, lz0), Vector3(lx1, FLOOR2_Y, -7.6))
	_pbox(Vector3(lx0, H1, -7.6), Vector3(-11.0, FLOOR2_Y, -3.6))
	_pbox(Vector3(-9.0, H1, -7.6), Vector3(lx1, FLOOR2_Y, -3.6))

	# DINDING L1 (batu)
	_use("Dinding_Batu")
	_wall("x", Z1 - T_BATU, Z1, X0 + T_BATU, X1 - T_BATU, 0.0, H1,
		[[-0.9, 0.9, 0.0, 2.7], [-8.0, -6.6, 1.2, 2.7], [-5.4, -4.0, 1.2, 2.7],
		 [4.0, 5.4, 1.2, 2.7], [6.6, 8.0, 1.2, 2.7]])
	_wall("x", Z0, Z0 + T_BATU, X0 + T_BATU, X1 - T_BATU, 0.0, H1,
		[[-0.6, 0.6, 0.0, 2.4], [-8.2, -6.8, 1.2, 2.5], [6.8, 8.2, 1.2, 2.5]])
	_wall("z", X0, X0 + T_BATU, Z0 + T_BATU, Z1 - T_BATU, 0.0, H1,
		[[-5.5, -4.1, 1.2, 2.6], [2.5, 3.9, 1.2, 2.6]])
	_wall("z", X1 - T_BATU, X1, Z0 + T_BATU, Z1 - T_BATU, 0.0, H1,
		[[0.5, 1.9, 1.2, 2.6], [4.5, 5.9, 1.2, 2.6]])

	# DINDING L2 (timber)
	_use("Dinding_Timber")
	_wall("x", lz1 - T_TIMBER, lz1, lx0 + T_TIMBER, lx1 - T_TIMBER, H1, H2, [])
	_wall("x", lz0, lz0 + T_TIMBER, lx0 + T_TIMBER, lx1 - T_TIMBER, H1, H2,
		[[-6.0, -4.6, 5.0, 6.4], [4.6, 6.0, 5.0, 6.4]])
	_wall("z", lx0, lx0 + T_TIMBER, lz0 + T_TIMBER, lz1 - T_TIMBER, H1, H2,
		[[-5.0, -3.6, 5.0, 6.4], [2.5, 3.9, 5.0, 6.4]])
	_wall("z", lx1 - T_TIMBER, lx1, lz0 + T_TIMBER, lz1 - T_TIMBER, H1, H2,
		[[1.0, 2.4, 5.0, 6.4], [5.0, 6.4, 5.0, 6.4]])

	# DINDING INTERIOR L1
	_use("Dinding_Interior")
	# Kamar mandi (partisi Z -7.6..-4.0 di X 4.9..5.0; depan Z -4.1..-4.0 dengan pintu)
	_wall("z", 4.9, 5.0, -7.6, -4.0, FLOOR_Y, H1, [])
	_wall("x", -4.1, -4.0, 5.0, X1 - T_BATU, FLOOR_Y, H1, [[6.0, 7.2, FLOOR_Y, 2.4]])
	# Gudang kecil (kiri-belakang) dengan pintu di sisi depan
	_pbox(Vector3(-8.6, FLOOR_Y, -7.6), Vector3(-8.5, H1, -5.4))
	_wall("x", -5.5, -5.4, -8.6, -6.4, FLOOR_Y, H1, [[-7.9, -6.9, FLOOR_Y, 2.15]])
	_pbox(Vector3(-6.5, FLOOR_Y, -7.6), Vector3(-6.4, H1, -5.4))
	# Partisi L2: pembatas 3 kamar di X -4 dan X +4
	_pbox(Vector3(-4.15, FLOOR2_Y, 0.0), Vector3(-3.85, H2, lz1 - T_TIMBER))
	_pbox(Vector3(3.85, FLOOR2_Y, 0.0), Vector3(4.15, H2, lz1 - T_TIMBER))
	# Dinding kamar vs koridor Z -0.15..0.0 dengan 3 pintu
	_wall("x", -0.15, 0.0, lx0 + T_TIMBER, lx1 - T_TIMBER, FLOOR2_Y, H2,
		[[-8.4, -7.2, FLOOR2_Y, FLOOR2_Y + 2.1], [-0.6, 0.6, FLOOR2_Y, FLOOR2_Y + 2.1],
		 [7.2, 8.4, FLOOR2_Y, FLOOR2_Y + 2.1]])

	# CEROBONG
	_use("Cerobong")
	_pbox(Vector3(11.4, 0.0, -4.2), Vector3(12.6, CHIM_TOP, -3.2))

	# ATAP UTAMA
	_use("Atap")
	var rx0 := -12.8
	var rx1 := 12.8
	var rz0 := -8.8
	var rz1 := 8.8
	var fl := Vector3(rx0, H2, rz1)
	var fr := Vector3(rx1, H2, rz1)
	var bl := Vector3(rx0, H2, rz0)
	var br := Vector3(rx1, H2, rz0)
	var rl := Vector3(rx0, RIDGE, 0.0)
	var rr := Vector3(rx1, RIDGE, 0.0)
	_solid([[fl, fr, rr, rl], [bl, br, rr, rl], [bl, fl, rl], [fr, br, rr], [bl, br, fr, fl]],
		Vector3(0.0, (H2 + RIDGE) * 0.5, 0.0))

	# DORMER 3
	_use("Dormer")
	for xd in [-7.8, 0.0, 7.8]:
		_dormer(xd)

	# DETAIL EKSTERIOR L1
	_detail_l1()

	# DETAIL INTERIOR L1
	_detail_interior_l1()

	# PROPS L2 (sederhana)
	_use("Int_Tempat_Tidur")
	for xc in [-7.8, 0.0, 7.8]:
		_pbox(Vector3(xc - 1.0, FLOOR2_Y, 2.0), Vector3(xc + 1.0, FLOOR2_Y + 0.6, 4.4))
	_use("Int_Lemari")
	for xc in [-7.8, 0.0, 7.8]:
		_pbox(Vector3(xc - 0.7, FLOOR2_Y, 6.2), Vector3(xc + 0.7, FLOOR2_Y + 1.9, 6.9))
	_use("Int_Meja_Kerja")
	for xc in [-7.8, 0.0, 7.8]:
		_pbox(Vector3(xc - 0.7, FLOOR2_Y, 0.8), Vector3(xc + 0.7, FLOOR2_Y + 0.78, 1.35))
	_use("Int_Karpet")
	for xc in [-7.8, 0.0, 7.8]:
		_pbox(Vector3(xc - 1.4, FLOOR2_Y + 0.01, 1.8), Vector3(xc + 1.4, FLOOR2_Y + 0.03, 4.8))

	# PROPS EXTERIOR
	_use("Ext_Pagar")
	_pbox(Vector3(PLOT_X0, 0.0, PLOT_Z1 - 0.5), Vector3(-1.5, 0.7, PLOT_Z1))
	_pbox(Vector3(1.5, 0.0, PLOT_Z1 - 0.5), Vector3(PLOT_X1, 0.7, PLOT_Z1))
	_pbox(Vector3(PLOT_X0, 0.0, PLOT_Z0), Vector3(-1.5, 0.7, PLOT_Z0 + 0.5))
	_pbox(Vector3(1.5, 0.0, PLOT_Z0), Vector3(PLOT_X1, 0.7, PLOT_Z0 + 0.5))
	_pbox(Vector3(PLOT_X0, 0.0, PLOT_Z0 + 0.5), Vector3(PLOT_X0 + 0.5, 0.7, PLOT_Z1 - 0.5))
	_pbox(Vector3(PLOT_X1 - 0.5, 0.0, PLOT_Z0 + 0.5), Vector3(PLOT_X1, 0.7, PLOT_Z1 - 0.5))

	_use("Ext_Jalur_Batu")
	_pbox(Vector3(-1.2, 0.0, Z1 + 0.7), Vector3(1.2, 0.1, PLOT_Z1))

	_use("Ext_Sumur")
	_frustum("y", Vector3(-10.0, 0, 12.8), 0.0, 0.55, 0.8, 0.8, 12, true, true)
	_use("Ext_Pompa")
	_frustum("y", Vector3(-10.0, 0, 12.8), 0.55, 2.1, 0.12, 0.12, 8, true, true)

	_use("Ext_Meja_Piknik")
	_pbox(Vector3(-14.5, 0.75, 11.0), Vector3(-12.0, 0.85, 12.2))
	_use("Ext_Bangku_Piknik")
	_pbox(Vector3(-14.5, 0.42, 10.5), Vector3(-12.0, 0.52, 10.85))
	_pbox(Vector3(-14.5, 0.42, 12.35), Vector3(-12.0, 0.52, 12.7))

	_use("Ext_Planter")
	_pbox(Vector3(-3.6, 0.0, 9.2), Vector3(-1.8, 0.55, 9.9))
	_pbox(Vector3(1.8, 0.0, 9.2), Vector3(3.6, 0.55, 9.9))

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
# DETAIL EKSTERIOR L1
# ============================================================
func _detail_l1() -> void:
	# --- PINTU UTAMA ---
	_use("Detail_Kayu_L1")
	for i in 5:
		var px := -0.85 + i * 0.34
		_pbox(Vector3(px, FLOOR_Y, 7.52), Vector3(px + 0.31, 1.9, 7.62))
	_half_disc(0.0, 1.9, 7.52, 7.62, 0.9, 10)
	_use("Detail_Batu_L1")
	_pbox(Vector3(-1.1, FLOOR_Y, 7.45), Vector3(-0.9, 2.7, 8.0))
	_pbox(Vector3(0.9, FLOOR_Y, 7.45), Vector3(1.1, 2.7, 8.0))
	for i in 9:
		var ang := deg_to_rad(10.0 + i * 20.0)
		var c := Vector3(cos(ang) * 1.08, 1.9 + sin(ang) * 1.08, 7.8)
		_obbox(c, Vector3(0.36, 0.42, 0.48), Vector3(0, 0, rad_to_deg(ang)))
	_pbox(Vector3(-1.4, 0.0, 8.0), Vector3(1.4, 0.14, 8.8))
	_pbox(Vector3(-1.15, FLOOR_Y, 7.45), Vector3(1.15, FLOOR_Y + 0.06, 8.0))
	_use("Detail_Besi_L1")
	_pbox(Vector3(-0.85, 0.7, 7.62), Vector3(0.0, 0.79, 7.68))
	_pbox(Vector3(-0.85, 1.4, 7.62), Vector3(0.0, 1.49, 7.68))
	_frustum("z", Vector3(0.42, 1.3, 0), 7.62, 7.7, 0.1, 0.1, 8, true, true)

	# --- JENDELA L1 ---
	_window_l1("x", -8.0, -6.6, 1.2, 2.7, 7.6, 8.0)
	_window_l1("x", -5.4, -4.0, 1.2, 2.7, 7.6, 8.0)
	_window_l1("x", 4.0, 5.4, 1.2, 2.7, 7.6, 8.0)
	_window_l1("x", 6.6, 8.0, 1.2, 2.7, 7.6, 8.0)
	_window_l1("x", -8.2, -6.8, 1.2, 2.5, -8.0, -7.6)
	_window_l1("x", 6.8, 8.2, 1.2, 2.5, -8.0, -7.6)
	_window_l1("z", -5.5, -4.1, 1.2, 2.6, -12.0, -11.6)
	_window_l1("z", 2.5, 3.9, 1.2, 2.6, -12.0, -11.6)
	_window_l1("z", 0.5, 1.9, 1.2, 2.6, 11.6, 12.0)
	_window_l1("z", 4.5, 5.9, 1.2, 2.6, 11.6, 12.0)

	# --- QUOINS & PLINTH ---
	_use("Detail_Batu_L1")
	for corner in [[X0, Z0, 1, 1], [X0, Z1, 1, -1], [X1, Z0, -1, 1], [X1, Z1, -1, -1]]:
		for i in 6:
			var qy := 0.15 + i * 0.64
			if i % 2 == 0:
				_quoin(corner[0], corner[1], corner[2], corner[3], qy, qy + 0.5, 0.65, 0.48)
			else:
				_quoin(corner[0], corner[1], corner[2], corner[3], qy, qy + 0.5, 0.48, 0.65)
	_pbox(Vector3(X0 - 0.1, 0.0, Z1), Vector3(-1.4, 0.5, Z1 + 0.1))
	_pbox(Vector3(1.4, 0.0, Z1), Vector3(X1 + 0.1, 0.5, Z1 + 0.1))
	_pbox(Vector3(X0 - 0.1, 0.0, Z0 - 0.1), Vector3(-0.9, 0.5, Z0))
	_pbox(Vector3(0.9, 0.0, Z0 - 0.1), Vector3(X1 + 0.1, 0.5, Z0))
	_pbox(Vector3(X0 - 0.1, 0.0, Z0), Vector3(X0, 0.5, Z1))
	_pbox(Vector3(X1, 0.0, Z0), Vector3(X1 + 0.1, 0.5, Z1))

	# --- TERAS DEPAN ---
	_use("Detail_Kayu_L1")
	_pbox(Vector3(-10.0, 0.1, Z1), Vector3(10.0, 0.18, 11.5))
	var posts := [-9.0, -4.5, 0.0, 4.5, 9.0]
	for x in posts:
		_pbox(Vector3(x - 0.16, 0.18, 10.94), Vector3(x + 0.16, 3.1, 11.26))
	_pbox(Vector3(-10.0, 3.1, 10.9), Vector3(10.0, 3.4, 11.3))
	for i in posts.size():
		var px2: float = posts[i]
		if i > 0:
			_knee_brace_xy(px2, -1.0, 2.2, 3.1, 11.1)
		if i < posts.size() - 1:
			_knee_brace_xy(px2, 1.0, 2.2, 3.1, 11.1)
	for i in 13:
		var rx := -9.0 + i * 1.5
		_pbox(Vector3(rx - 0.06, 2.95, 10.7), Vector3(rx + 0.06, 3.12, 11.45))
	_pbox(Vector3(-10.0, 2.9, 11.35), Vector3(10.0, 3.25, 11.5))
	_slab4([Vector3(-10.0, 4.0, Z1), Vector3(10.0, 4.0, Z1),
		Vector3(10.0, 3.15, 11.5), Vector3(-10.0, 3.15, 11.5)], 0.16)
	_use("Detail_Batu_L1")
	for x in posts:
		_pbox(Vector3(x - 0.3, 0.15, 10.8), Vector3(x + 0.3, 0.52, 11.4))

	# --- LENTERA ---
	_use("Ext_Lentera")
	_lantern(-9.0, 11.45, 2.95, true)
	_lantern(9.0, 11.45, 2.95, true)
	_lantern(-1.7, 8.15, 2.95, false)
	_lantern(1.7, 8.15, 2.95, false)

	# --- PAPAN NAMA ---
	_use("Ext_Papan_Nama")
	_pbox(Vector3(5.45, 3.15, 10.6), Vector3(5.55, 3.25, 11.15))
	_pbox(Vector3(4.9, 2.3, 11.0), Vector3(6.1, 2.9, 11.08))
	_pbox(Vector3(5.05, 2.9, 11.01), Vector3(5.12, 3.05, 11.07))
	_pbox(Vector3(5.88, 2.9, 11.01), Vector3(5.95, 3.05, 11.07))

	# --- PINTU BELAKANG ---
	_use("Detail_Kayu_L1")
	for i in 3:
		var bx := -0.55 + i * 0.38
		_pbox(Vector3(bx, FLOOR_Y, -7.62), Vector3(bx + 0.35, 2.25, -7.52))
	_slab4([Vector3(-1.1, 2.8, -7.55), Vector3(1.1, 2.8, -7.55),
		Vector3(1.1, 2.45, -8.8), Vector3(-1.1, 2.45, -8.8)], 0.12)
	_use("Detail_Batu_L1")
	_pbox(Vector3(-0.8, 0.0, -8.1), Vector3(-0.6, 2.4, -7.6))
	_pbox(Vector3(0.6, 0.0, -8.1), Vector3(0.8, 2.4, -7.6))
	_pbox(Vector3(-0.8, 2.4, -8.15), Vector3(0.8, 2.6, -7.6))
	_use("Detail_Besi_L1")
	_pbox(Vector3(-0.55, 0.6, -7.52), Vector3(0.0, 0.69, -7.46))
	_pbox(Vector3(-0.55, 1.3, -7.52), Vector3(0.0, 1.39, -7.46))

	# --- BANGKU TERAS ---
	_use("Ext_Bangku_Teras")
	_pbox(Vector3(3.0, 0.7, 8.7), Vector3(5.6, 0.8, 9.35))
	for bx in [3.2, 5.2]:
		_pbox(Vector3(bx, 0.18, 8.75), Vector3(bx + 0.14, 0.7, 9.3))
	_pbox(Vector3(3.0, 1.15, 9.3), Vector3(5.6, 1.4, 9.37))


# ============================================================
# DETAIL INTERIOR L1
# ============================================================
func _detail_interior_l1() -> void:
	# ============ 1. BAR & RESEPSIONIS ============
	_use("Int_Bar")
	_pbox(Vector3(-10.4, FLOOR_Y, -1.2), Vector3(-9.5, 1.25, 3.6))
	_pbox(Vector3(-10.46, 1.25, -1.3), Vector3(-9.34, 1.38, 3.7))
	for i in 9:
		var pz := -1.0 + i * 0.5
		_pbox(Vector3(-9.52, FLOOR_Y + 0.12, pz), Vector3(-9.46, 1.12, pz + 0.38))
	_pbox(Vector3(-9.56, FLOOR_Y, -1.28), Vector3(-9.44, 1.38, -1.16))
	_pbox(Vector3(-9.56, FLOOR_Y, 3.44), Vector3(-9.44, 1.38, 3.56))
	_frustum("z", Vector3(-9.38, 0.45, 0), -1.15, 3.55, 0.032, 0.032, 8, true, true)
	for bz in [-0.95, 0.2, 1.35, 2.5, 3.4]:
		_pbox(Vector3(-9.52, 0.42, bz - 0.03), Vector3(-9.34, 0.48, bz + 0.03))
	# Buku tamu terbuka + lonceng + 2 mug
	_pbox(Vector3(-10.15, 1.38, 2.55), Vector3(-9.75, 1.41, 2.82))
	_obbox(Vector3(-10.09, 1.43, 2.685), Vector3(0.16, 0.02, 0.24), Vector3(0, 0, 8))
	_obbox(Vector3(-9.81, 1.43, 2.685), Vector3(0.16, 0.02, 0.24), Vector3(0, 0, -8))
	_frustum("y", Vector3(-9.95, 0, 3.35), 1.38, 1.46, 0.06, 0.03, 8, true, true)
	_mug(-10.25, 1.38, 0.5)
	_mug(-9.7, 1.38, 1.1)

	# Back bar
	_pbox(Vector3(-11.6, FLOOR_Y, -0.8), Vector3(-11.35, 0.95, 3.3))
	_pbox(Vector3(-11.6, 0.95, -0.86), Vector3(-11.28, 1.01, 3.36))
	for sy in [1.55, 2.05, 2.55]:
		_pbox(Vector3(-11.6, sy, -0.7), Vector3(-11.28, sy + 0.05, 3.2))
	for dz in [-0.7, 1.25, 3.2]:
		_pbox(Vector3(-11.6, 1.01, dz - 0.03), Vector3(-11.31, 2.85, dz + 0.03))

	# Botol di rak
	_use("Int_Botol")
	for si in 3:
		var by := 1.60 + si * 0.5
		for bi in 12:
			if (si == 1 and (bi == 3 or bi == 8)) or (si == 2 and bi == 5):
				continue
			_bottle(-11.44, by, -0.45 + bi * 0.30)

	# Keran bir (3 tap)
	_use("Int_Bar")
	for ti in 3:
		var tz := 0.35 + ti * 0.75
		_frustum("y", Vector3(-9.95, 0, tz), 1.38, 1.72, 0.022, 0.022, 8, true, false)
		_frustum("x", Vector3(0, 1.70, tz), -9.95, -9.70, 0.02, 0.02, 8, false, false)
		_frustum("y", Vector3(-9.70, 0, tz), 1.58, 1.70, 0.016, 0.016, 8, false, true)
		_pbox(Vector3(-9.98, 1.72, tz - 0.02), Vector3(-9.92, 1.82, tz + 0.02))

	# Stool bar (6)
	_use("Int_Stool")
	for i in 6:
		var sz := -0.4 + i * 0.62
		_frustum("y", Vector3(-8.85, 0, sz), 0.92, 0.98, 0.21, 0.19, 8, true, true)
		_frustum("y", Vector3(-8.85, 0, sz), FLOOR_Y, 0.92, 0.045, 0.045, 6, true, false)
		_pbox(Vector3(-9.02, FLOOR_Y, sz - 0.03), Vector3(-8.68, FLOOR_Y + 0.05, sz + 0.03))
		_pbox(Vector3(-8.88, FLOOR_Y, sz - 0.17), Vector3(-8.82, FLOOR_Y + 0.05, sz + 0.17))

	# Papan kunci + 3 kunci
	_pbox(Vector3(-11.6, 1.55, 3.75), Vector3(-11.56, 2.2, 4.45))
	for ki in 3:
		var kz := 3.88 + ki * 0.22
		_frustum("x", Vector3(0, 2.05, kz), -11.56, -11.5, 0.012, 0.012, 6, true, true)
		_pbox(Vector3(-11.52, 1.78, kz - 0.03), Vector3(-11.49, 2.0, kz + 0.03))

	# Tong bir horizontal di rak
	_use("Int_Tong_Bir")
	for hz in [-3.14, -2.46]:
		_hbarrel_x(-11.5, -10.6, 0.62, hz, 0.34)
	_pbox(Vector3(-11.6, FLOOR_Y, -3.52), Vector3(-11.5, 0.9, -2.1))
	_pbox(Vector3(-10.6, FLOOR_Y, -3.52), Vector3(-10.5, 0.9, -2.1))
	_pbox(Vector3(-11.6, 0.34, -3.52), Vector3(-10.5, 0.44, -3.44))
	_pbox(Vector3(-11.6, 0.34, -2.18), Vector3(-10.5, 0.44, -2.1))
	_pbox(Vector3(-11.6, 0.72, -3.52), Vector3(-10.5, 0.82, -3.44))
	_pbox(Vector3(-11.6, 0.72, -2.18), Vector3(-10.5, 0.82, -2.1))

	# ============ 2. TANGGA ============
	_use("Int_Tangga")
	var n_step := 16
	var rise := (FLOOR2_Y - FLOOR_Y) / float(n_step)
	var run := 4.0 / float(n_step)
	for i in n_step:
		var z_hi := -3.6 - i * run
		var z_lo := z_hi - run
		var top := FLOOR_Y + (i + 1) * rise
		_pbox(Vector3(-11.0, FLOOR_Y, z_lo), Vector3(-9.0, top, z_hi))
		_pbox(Vector3(-10.98, top - 0.05, z_hi - 0.04), Vector3(-9.02, top - 0.005, z_hi + 0.035))
	for sx in [-10.95, -9.05]:
		_obbox(Vector3(sx, 2.15, -5.6), Vector3(0.09, 5.85, 0.34), Vector3(-45.0, 0, 0))
	for bi in 7:
		var step_i := 1 + bi * 2
		var bz := -3.6 - step_i * run - run * 0.5
		var by0 := FLOOR_Y + (step_i + 1) * rise
		var rail_y := 0.40 - (bz + 3.6) + 0.92
		_frustum("y", Vector3(-9.06, 0, bz), by0, rail_y, 0.022, 0.022, 6, false, false)
	_obbox(Vector3(-9.06, 3.34, -5.55), Vector3(0.075, 5.85, 0.09), Vector3(-45.0, 0, 0))
	_pbox(Vector3(-9.14, FLOOR_Y, -3.56), Vector3(-9.0, 1.35, -3.42))
	_pbox(Vector3(-9.17, 1.35, -3.59), Vector3(-8.97, 1.45, -3.39))
	_pbox(Vector3(-9.14, FLOOR2_Y, -7.62), Vector3(-9.0, 5.35, -7.48))
	_pbox(Vector3(-9.17, 5.35, -7.65), Vector3(-8.97, 5.45, -7.45))
	# Pintu gudang terbuka 35°
	_obbox(Vector3(-7.49, 1.15, -5.11), Vector3(1.0, 2.0, 0.05), Vector3(0, -35.0, 0))
	# Isi gudang
	_use("Int_Gudang")
	_pbox(Vector3(-8.45, 0.95, -7.58), Vector3(-6.55, 1.0, -7.28))
	_pbox(Vector3(-8.45, 1.55, -7.58), Vector3(-6.55, 1.6, -7.28))
	_frustum("y", Vector3(-8.02, 0, -6.0), FLOOR_Y, FLOOR_Y + 0.42, 0.28, 0.31, 8, true, false)
	_frustum("y", Vector3(-8.02, 0, -6.0), FLOOR_Y + 0.42, FLOOR_Y + 0.85, 0.31, 0.27, 8, false, true)
	_sack(-6.95, FLOOR_Y, -6.9, 0.26)
	_sack(-7.35, FLOOR_Y, -6.55, 0.24)
	_frustum("y", Vector3(-8.15, 0, -7.43), 1.0, 1.28, 0.08, 0.07, 8, true, true)
	_frustum("y", Vector3(-7.65, 0, -7.43), 1.0, 1.24, 0.07, 0.06, 8, true, true)

	# ============ 3. PERAPIAN ============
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
		_pbox(Vector3(10.82, 1.82, vz), Vector3(10.87, 2.0, vz + 0.3))
	_use("Int_Besi_L1")
	_pbox(Vector3(11.0, 0.36, -3.25), Vector3(11.04, 0.46, -2.55))
	_pbox(Vector3(11.28, 0.36, -3.25), Vector3(11.32, 0.46, -2.55))
	_use("Int_Kayu_Bakar_L1")
	for lz in [-2.95, -2.75]:
		_frustum("z", Vector3(11.15, 0.52, 0), lz - 0.35, lz + 0.35, 0.075, 0.075, 8, true, true)
	_frustum("z", Vector3(11.15, 0.65, 0), -3.2, -2.5, 0.07, 0.07, 8, true, true)
	for fz in [-1.62, -1.44, -1.26]:
		_frustum("x", Vector3(0, 0.235, fz), 10.8, 11.5, 0.085, 0.085, 8, true, true)
	for fz in [-1.53, -1.35]:
		_frustum("x", Vector3(0, 0.40, fz), 10.85, 11.45, 0.085, 0.085, 8, true, true)
	_frustum("x", Vector3(0, 0.56, -1.44), 10.9, 11.4, 0.085, 0.085, 8, true, true)

	# ============ 4. MEJA & KURSI ============
	for mx in [2.5, 6.0]:
		for mz in [-1.0, 2.0, 5.0]:
			_table_set(mx, mz)

	# ============ 5. KAMAR MANDI ============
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
	# Sekat antara wastafel & bak mandi
	_pbox(Vector3(7.25, FLOOR_Y, -7.6), Vector3(7.33, 2.2, -6.5))
	# Rel handuk + handuk
	_frustum("x", Vector3(0, 1.45, -4.18), 8.2, 9.2, 0.02, 0.02, 6, true, true)
	_pbox(Vector3(8.35, 0.9, -4.22), Vector3(9.05, 1.43, -4.18))
	# Pintu kamar mandi terbuka 35°
	_obbox(Vector3(6.6, 1.18, -4.34), Vector3(1.0, 2.05, 0.05), Vector3(0, 35.0, 0))

	# ============ 6. PLAFON BEAMS ============
	_use("Int_Plafon_Beam")
	for bi in 15:
		var bx := -10.5 + bi * 1.5
		if absf(bx + 10.5) < 0.01:
			_pbox(Vector3(bx - 0.075, 3.74, -3.6), Vector3(bx + 0.075, 3.99, 7.35))
		else:
			_pbox(Vector3(bx - 0.075, 3.74, -7.4), Vector3(bx + 0.075, 3.99, 7.35))

	# ============ 7. LAMPU DINDING INTERIOR ============
	_use("Int_Lentera_Dalam")
	_sconce(-6.0, 2.55, 7.6, -1.0)
	_sconce(6.0, 2.55, 7.6, -1.0)
	_sconce(-9.5, 2.55, 7.6, -1.0)
	_sconce(5.45, 2.55, -4.0, 1.0)


# ---------- helper interior L1 ----------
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


func _chair(x: float, z: float, yaw_deg: float) -> void:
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
		var w: Vector3 = Vector3(x, 0.0, z) + b * p0
		_obbox(w, ps, Vector3(0.0, yaw_deg, 0.0))


func _table_set(mx: float, mz: float) -> void:
	_use("Int_Meja")
	_pbox(Vector3(mx - 0.65, 0.76, mz - 0.65), Vector3(mx + 0.65, 0.83, mz + 0.65))
	for lx in [mx - 0.52, mx + 0.43]:
		for lz in [mz - 0.52, mz + 0.43]:
			_pbox(Vector3(lx, FLOOR_Y, lz), Vector3(lx + 0.09, 0.76, lz + 0.09))
	_pbox(Vector3(mx - 0.6, 0.68, mz - 0.52), Vector3(mx + 0.6, 0.76, mz - 0.47))
	_pbox(Vector3(mx - 0.6, 0.68, mz + 0.47), Vector3(mx + 0.6, 0.76, mz + 0.52))
	_pbox(Vector3(mx - 0.52, 0.68, mz - 0.6), Vector3(mx - 0.47, 0.76, mz + 0.6))
	_pbox(Vector3(mx + 0.47, 0.68, mz - 0.6), Vector3(mx + 0.52, 0.76, mz + 0.6))
	_use("Int_Kursi")
	_chair(mx - 0.95, mz, 90.0)
	_chair(mx + 0.95, mz, -90.0)
	_chair(mx, mz - 0.95, 0.0)
	_chair(mx, mz + 0.95, 180.0)
	_use("Int_Meja_Props")
	_mug(mx - 0.25, 0.83, mz + 0.18)
	_mug(mx + 0.28, 0.83, mz - 0.15)
	_bottle(mx + 0.12, 0.83, mz + 0.32)
	_candle(mx - 0.18, 0.83, mz - 0.3)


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


# ============================================================
# HELPER EKSTERIOR L1
# ============================================================
func _window_l1(axis: String, u0: float, u1: float, y0: float, y1: float, a: float, b: float) -> void:
	var amid := (a + b) * 0.5
	_use("Detail_Batu_L1")
	if axis == "x":
		_pbox(Vector3(u0 - 0.2, y0 - 0.14, a - 0.12), Vector3(u1 + 0.2, y0, b + 0.12))
		_pbox(Vector3(u0 - 0.2, y1, a - 0.08), Vector3(u1 + 0.2, y1 + 0.16, b + 0.08))
	else:
		_pbox(Vector3(a - 0.12, y0 - 0.14, u0 - 0.2), Vector3(b + 0.12, y0, u1 + 0.2))
		_pbox(Vector3(a - 0.08, y1, u0 - 0.2), Vector3(b + 0.08, y1 + 0.16, u1 + 0.2))
	_use("Detail_Kayu_L1")
	var f0 := amid - 0.06
	var f1 := amid + 0.06
	var ym := (y0 + y1) * 0.5
	if axis == "x":
		_pbox(Vector3(u0, y0, f0), Vector3(u0 + 0.07, y1, f1))
		_pbox(Vector3(u1 - 0.07, y0, f0), Vector3(u1, y1, f1))
		_pbox(Vector3(u0, y0, f0), Vector3(u1, y0 + 0.07, f1))
		_pbox(Vector3(u0, y1 - 0.07, f0), Vector3(u1, y1, f1))
		_pbox(Vector3(u0, ym - 0.03, f0), Vector3(u1, ym + 0.03, f1))
	else:
		_pbox(Vector3(f0, y0, u0), Vector3(f1, y1, u0 + 0.07))
		_pbox(Vector3(f0, y0, u1 - 0.07), Vector3(f1, y1, u1))
		_pbox(Vector3(f0, y0, u0), Vector3(f1, y0 + 0.07, u1))
		_pbox(Vector3(f0, y1 - 0.07, u0), Vector3(f1, y1, u1))
		_pbox(Vector3(f0, ym - 0.03, u0), Vector3(f1, ym + 0.03, u1))
	_use("Detail_Besi_L1")
	for i in 4:
		var uu := u0 + (u1 - u0) * (0.2 + i * 0.2)
		if axis == "x":
			_pbox(Vector3(uu - 0.018, y0 + 0.07, amid - 0.025), Vector3(uu + 0.018, y1 - 0.07, amid + 0.025))
		else:
			_pbox(Vector3(amid - 0.025, y0 + 0.07, uu - 0.018), Vector3(amid + 0.025, y1 - 0.07, uu + 0.018))
	if axis == "x":
		_pbox(Vector3(u0 + 0.07, ym - 0.02, amid - 0.025), Vector3(u1 - 0.07, ym + 0.02, amid + 0.025))
	else:
		_pbox(Vector3(amid - 0.025, ym - 0.02, u0 + 0.07), Vector3(amid + 0.025, ym + 0.02, u1 - 0.07))


func _dormer(xd: float) -> void:
	var hw := 1.2
	var hw_r := 1.4
	var zf := 4.6
	var zb := 2.4
	var yb := 7.2
	var yt := 8.6
	var yr := 9.4
	var t := 0.12
	_wall("x", zf - t, zf, xd - hw, xd + hw, yb, yt, [[xd - 0.55, xd + 0.55, 7.7, 8.4]])
	_wall("z", xd - hw, xd - hw + t, zb, zf, yb, yt, [])
	_wall("z", xd + hw - t, xd + hw, zb, zf, yb, yt, [])
	var a := Vector3(xd - hw_r, yt, zb)
	var b := Vector3(xd + hw_r, yt, zb)
	var c := Vector3(xd + hw_r, yt, zf)
	var d := Vector3(xd - hw_r, yt, zf)
	var r1 := Vector3(xd, yr, zb)
	var r2 := Vector3(xd, yr, zf)
	_solid([[a, d, r2, r1], [b, c, r2, r1], [d, c, r2], [a, b, r1]],
		Vector3(xd, (yt + yr) * 0.5, (zb + zf) * 0.5))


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
