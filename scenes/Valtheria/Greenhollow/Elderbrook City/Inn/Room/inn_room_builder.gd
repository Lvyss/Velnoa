@tool
extends EditorScript
## inn_room_builder.gd -- Aset Tipe Kamar Tidur Penginapan (Seamless Portal Ready)
## Ukuran: 5.2 x 5.8 m (+ dormer alcove Selatan 2.6 x 0.65 m), tinggi plafon 3.05 m
## Pintu masuk (dinding Utara -Z): 1.24 x 2.25 m (EXACT match dengan PortalDoor_1..3 di Inn.tscn!)
## Material: REUSE penuh dari Inn/materials/*.tres (hemat memori & seragam dengan Inn utama)
##
## Preset Variasi (di dalam node "Variants", cukup nyalakan 1 per kamar):
##   - Variant_1_Tanaman  (default ON)  : pot tanaman di sudut dormer & peti
##   - Variant_2_Buku     (default OFF) : rak buku dinding Timur + buku & gulungan di meja
##   - Variant_3_Armchair (default OFF) : kursi santai (armchair) & meja samping + lilin
##
## Output di Inn/Room/:
##   - inn_room_shell_mesh.res (4 surface dasar)
##   - inn_room_props_mesh.res (props utama kamar, bisa on/off lewat node "Props")
##   - InnRoom.tscn            (prefab bersih siap dipakai Seamless Portal)
##   - InnRoom_Preview.tscn    (scene uji dengan kamera interior)

const BUILD_PHASE := 6  # 3 = blockout polos | 6 = bertekstur lengkap + props + 3 variasi

const INN_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/"
const MAT_DIR := INN_DIR + "materials/"
const OUT_DIR := INN_DIR + "Room/"

# --- Dimensi kamar (cozy medieval inn, pas untuk 3rd-person bebas putar) ---
const RW := 5.20
const RD := 5.80
const HX := RW * 0.5        # 2.60
const HZ := RD * 0.5        # 2.90
const H := 3.05             # tinggi plafon sama dengan L2 Inn (6.75 - 3.70 = 3.05)
const T := 0.30             # tebal dinding (solid 360°)

# --- Pintu portal Utara (-Z), 1:1 dengan Inn.tscn ---
const DOOR_HALF := 0.62     # lebar 1.24 m
const DOOR_H := 2.25

# --- Dormer alcove Selatan (+Z) sesuai denah L2 & fasad Inn ---
const BAY_HW := 1.30        # lebar 2.60 m
const BAY_DEPTH := 0.65     # menjorok ke +Z sampai 3.55
const WIN_HW := 0.72        # lebar jendela 1.44 m
const WIN_Y0 := 0.95
const WIN_Y1 := 2.50

const UV_TILE_METERS := 2.0

var _sts: Dictionary = {}
var _st: SurfaceTool
var _mats: Dictionary = {}


func _run() -> void:
	print("=== inn_room_builder: Membuat Aset Tipe Kamar Seamless Portal (Fase %d) ===" % BUILD_PHASE)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_mats.clear()

	# 1. Build Shell Kamar (terpisah dari props)
	_sts.clear()
	_st = null
	_build_shell()
	var shell_mesh := _commit_named_mesh(
		["Mat_Plaster", "Mat_Timber", "Mat_Wood_Warm", "Mat_Glass_Warm"]
		if BUILD_PHASE >= 6 else ["Clay_Wall", "Clay_Trim", "Clay_Dark"]
	)
	var shell_path := OUT_DIR + "inn_room_shell_mesh.res"
	var err_sh := ResourceSaver.save(shell_mesh, shell_path)
	if err_sh != OK:
		push_error("inn_room_builder: gagal simpan shell mesh (%s)" % error_string(err_sh))
		return
	shell_mesh.take_over_path(shell_path)

	# 2. Build Props Utama Kamar (terpisah agar bisa di-toggle/revisi bebas)
	var props_mesh: ArrayMesh = null
	var var_meshes: Dictionary = {}
	if BUILD_PHASE >= 6:
		_sts.clear()
		_st = null
		_build_base_props()
		props_mesh = _commit_named_mesh(
			["Mat_Wood_Warm", "Mat_Timber", "Prop_Red", "Prop_Cloth", "Prop_Green", "Prop_Gold", "Prop_Iron", "Prop_Lantern"]
		)
		var props_path := OUT_DIR + "inn_room_props_mesh.res"
		ResourceSaver.save(props_mesh, props_path)
		props_mesh.take_over_path(props_path)

		# 3. Build 3 Preset Variasi (tanaman, buku, armchair)
		for v_name: String in ["Variant_1_Tanaman", "Variant_2_Buku", "Variant_3_Armchair"]:
			_sts.clear()
			_st = null
			if v_name == "Variant_1_Tanaman":
				_build_variant_plant()
			elif v_name == "Variant_2_Buku":
				_build_variant_books()
			else:
				_build_variant_armchair()
			var vm := _commit_named_mesh(
				["Mat_Wood_Warm", "Mat_Timber", "Prop_Red", "Prop_Cloth", "Prop_Green", "Prop_Gold", "Prop_Iron", "Prop_Lantern"]
			)
			var vp: String = OUT_DIR + v_name.to_lower() + "_mesh.res"
			ResourceSaver.save(vm, vp)
			vm.take_over_path(vp)
			var_meshes[v_name] = vm

	# 4. Rakit prefab siap-game InnRoom.tscn (tanpa PreviewCam)
	var root := _assemble_room_node("InnRoom", shell_mesh, props_mesh, var_meshes, false)
	var ps := PackedScene.new()
	var err_room := ERR_CANT_CREATE
	if ps.pack(root) == OK:
		err_room = ResourceSaver.save(ps, OUT_DIR + "InnRoom.tscn")
	var sh_tris := int(shell_mesh.get_faces().size() / 3)
	var pr_tris := int(props_mesh.get_faces().size() / 3) if props_mesh else 0
	var sh_surfs := shell_mesh.get_surface_count()
	var pr_surfs := props_mesh.get_surface_count() if props_mesh else 0
	root.free()

	# 5. Rakit scene preview InnRoom_Preview.tscn (untuk langsung dicek di Godot!)
	var pv_root := _assemble_room_node("InnRoom_Preview", shell_mesh, props_mesh, var_meshes, true)
	var pv_ps := PackedScene.new()
	var err_pv := ERR_CANT_CREATE
	if pv_ps.pack(pv_root) == OK:
		err_pv = ResourceSaver.save(pv_ps, OUT_DIR + "InnRoom_Preview.tscn")
	pv_root.free()

	print("Shell : %d surface | %d tris" % [sh_surfs, sh_tris])
	print("Props : %d surface | %d tris" % [pr_surfs, pr_tris])
	print("Total draw call dasar (1 kamar + 1 variasi): ~%d - %d (budget <= 30)" % [sh_surfs + pr_surfs, sh_surfs + pr_surfs + 4])
	print("Prefab : %s -> %s" % [OUT_DIR + "InnRoom.tscn", "OK" if err_room == OK else "GAGAL"])
	print("Preview: %s -> %s" % [OUT_DIR + "InnRoom_Preview.tscn", "OK" if err_pv == OK else "GAGAL"])

	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
		if err_pv == OK:
			EditorInterface.open_scene_from_path(OUT_DIR + "InnRoom_Preview.tscn")


func _assemble_room_node(root_name: String, shell_mesh: ArrayMesh, props_mesh: ArrayMesh,
		var_meshes: Dictionary, with_preview: bool) -> Node3D:
	var root := Node3D.new()
	root.name = root_name

	# Shell ruangan
	var sh_mi := MeshInstance3D.new()
	sh_mi.name = "RoomShell"
	sh_mi.mesh = shell_mesh
	root.add_child(sh_mi)
	sh_mi.owner = root

	# Pintu portal Utara + Marker3D anchor (sejajar 1:1 dengan PortalAnchor_1..3 di Inn.tscn)
	var pd_grp := Node3D.new()
	pd_grp.name = "PortalDoorGroup"
	root.add_child(pd_grp)
	pd_grp.owner = root

	var d_mi := MeshInstance3D.new()
	d_mi.name = "PortalDoor"
	var bm := BoxMesh.new()
	bm.size = Vector3(DOOR_HALF * 2.0, DOOR_H, 0.08)
	bm.material = _get_mat("Mat_Wood_Warm" if BUILD_PHASE >= 6 else "Clay_Trim")
	d_mi.mesh = bm
	d_mi.position = Vector3(0.0, DOOR_H * 0.5, -HZ - T * 0.5)
	d_mi.add_to_group("inn_portal_doors", true)
	pd_grp.add_child(d_mi)
	d_mi.owner = root

	var anchor := Marker3D.new()
	anchor.name = "PortalAnchor"
	anchor.position = Vector3(0.0, 0.0, -HZ + 0.35)
	pd_grp.add_child(anchor)
	anchor.owner = root

	# Props dasar
	if props_mesh != null:
		var pr_mi := MeshInstance3D.new()
		pr_mi.name = "Props"
		pr_mi.mesh = props_mesh
		pr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pr_mi)
		pr_mi.owner = root

	# 3 Preset Variasi (default hanya Variant_1_Tanaman yang aktif)
	if not var_meshes.is_empty():
		var vg := Node3D.new()
		vg.name = "Variants"
		root.add_child(vg)
		vg.owner = root
		for v_name in ["Variant_1_Tanaman", "Variant_2_Buku", "Variant_3_Armchair"]:
			var vi := MeshInstance3D.new()
			vi.name = v_name
			vi.mesh = var_meshes[v_name]
			vi.visible = (v_name == "Variant_1_Tanaman")
			vi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vg.add_child(vi)
			vi.owner = root

	# Lampu interior hangat (ringan, tanpa shadow)
	var lights := Node3D.new()
	lights.name = "InteriorLights"
	root.add_child(lights)
	lights.owner = root
	for lp in [
		["Light_Center", Vector3(0.0, 2.35, 0.0), 10.0, 1.35, Color(1.0, 0.80, 0.52)],
		["Light_Window", Vector3(0.0, 1.90, HZ + 0.25), 6.5, 1.05, Color(1.0, 0.78, 0.44)],
		["Light_Bed", Vector3(-1.55, 1.55, 0.0), 4.8, 0.70, Color(1.0, 0.74, 0.40)],
	]:
		var om := OmniLight3D.new()
		om.name = lp[0]
		om.position = lp[1]
		om.omni_range = lp[2]
		om.light_energy = lp[3]
		om.light_color = lp[4]
		om.shadow_enabled = false
		lights.add_child(om)
		om.owner = root

	# Collision lengkap & ringan (pintu portal tetap terbuka untuk Seamless Portal!)
	_add_room_collision(root)

	if with_preview:
		var pv := Node3D.new()
		pv.name = "Preview"
		root.add_child(pv)
		pv.owner = root
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.14, 0.14, 0.16)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.65, 0.62, 0.58)
		env.ambient_light_energy = 0.42
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		var we := WorldEnvironment.new()
		we.name = "PreviewEnv"
		we.environment = env
		pv.add_child(we)
		we.owner = root

		var c1 := Camera3D.new()
		c1.name = "Cam_FromDoor"
		c1.fov = 70.0
		c1.transform = Transform3D(Basis.IDENTITY, Vector3(1.85, 1.95, -2.05)).looking_at(Vector3(-0.75, 0.95, 1.45), Vector3.UP)
		c1.current = true
		pv.add_child(c1)
		c1.owner = root

		var c2 := Camera3D.new()
		c2.name = "Cam_FromWindow"
		c2.fov = 70.0
		c2.transform = Transform3D(Basis.IDENTITY, Vector3(0.35, 1.90, 2.60)).looking_at(Vector3(-0.75, 0.95, -2.0), Vector3.UP)
		pv.add_child(c2)
		c2.owner = root

	return root


# ============================================================
# SHELL KAMAR (dinding bertebal 0.30 m, 100% kedap 360°)
# ============================================================
func _build_shell() -> void:
	# Lantai papan kayu hangat (mencakup ruang utama + alcove dormer)
	_surf("wood")
	_pbox(Vector3(-HX, -0.16, -HZ), Vector3(HX, 0.0, HZ))
	_pbox(Vector3(-BAY_HW, -0.16, HZ), Vector3(BAY_HW, 0.0, HZ + BAY_DEPTH))

	# Plafon datar
	_surf("plaster")
	_pbox(Vector3(-HX - T, H, -HZ - T), Vector3(HX + T, H + 0.18, HZ + T))
	_pbox(Vector3(-BAY_HW - T, H, HZ), Vector3(BAY_HW + T, H + 0.18, HZ + BAY_DEPTH + T))

	# Dinding Utara (-Z): bukaan pintu portal tengah
	_wall("x", -HZ - T, -HZ, -HX - T, HX + T, 0.0, H, [[-DOOR_HALF, DOOR_HALF, 0.0, DOOR_H]])
	# Dinding Barat (-X) & Timur (+X)
	_pbox(Vector3(-HX - T, 0.0, -HZ), Vector3(-HX, H, HZ))
	_pbox(Vector3(HX, 0.0, -HZ), Vector3(HX + T, H, HZ))
	# Dinding Selatan (+Z): bukaan lebar menuju alcove dormer
	_wall("x", HZ, HZ + T, -HX - T, HX + T, 0.0, H, [[-BAY_HW, BAY_HW, 0.0, H]])
	# Dinding alcove dormer (kiri, kanan, & depan berjendela)
	_pbox(Vector3(-BAY_HW - T, 0.0, HZ + T), Vector3(-BAY_HW, H, HZ + BAY_DEPTH))
	_pbox(Vector3(BAY_HW, 0.0, HZ + T), Vector3(BAY_HW + T, H, HZ + BAY_DEPTH))
	_wall("x", HZ + BAY_DEPTH, HZ + BAY_DEPTH + T, -BAY_HW - T, BAY_HW + T, 0.0, H,
		[[-WIN_HW, WIN_HW, WIN_Y0, WIN_Y1]])

	# Kaca hangat motif diamond-leaded di jendela dormer
	_surf("glass")
	_pbox(Vector3(-WIN_HW, WIN_Y0, HZ + BAY_DEPTH + T * 0.5 - 0.03),
		Vector3(WIN_HW, WIN_Y1, HZ + BAY_DEPTH + T * 0.5 + 0.03))

	# Rangka kayu struktural (tiang sudut, plinth bawah, balok plafon, kusen jendela & pintu)
	_surf("timber")
	# Plinth/skirting kayu keliling bawah
	_pbox(Vector3(-HX, 0.0, -HZ), Vector3(-DOOR_HALF, 0.14, -HZ + 0.05))
	_pbox(Vector3(DOOR_HALF, 0.0, -HZ), Vector3(HX, 0.14, -HZ + 0.05))
	_pbox(Vector3(-HX, 0.0, -HZ), Vector3(-HX + 0.05, 0.14, HZ))
	_pbox(Vector3(HX - 0.05, 0.0, -HZ), Vector3(HX, 0.14, HZ))
	_pbox(Vector3(-HX, 0.0, HZ - 0.05), Vector3(-BAY_HW, 0.14, HZ))
	_pbox(Vector3(BAY_HW, 0.0, HZ - 0.05), Vector3(HX, 0.14, HZ))
	# Tiang kayu sudut & tengah
	for pt in [
		Vector2(-HX, -HZ), Vector2(HX, -HZ), Vector2(-HX, HZ), Vector2(HX, HZ),
		Vector2(-BAY_HW, HZ), Vector2(BAY_HW, HZ),
		Vector2(-HX, 0.0), Vector2(HX, 0.0),
	]:
		_pbox(Vector3(pt.x - 0.09, 0.0, pt.y - 0.09), Vector3(pt.x + 0.09, H, pt.y + 0.09))
	# Balok plafon terekspos
	for bx in [-1.8, -0.9, 0.0, 0.9, 1.8]:
		_pbox(Vector3(bx - 0.075, H - 0.20, -HZ), Vector3(bx + 0.075, H, HZ))
	# Bingkai jendela dormer dalam
	_pbox(Vector3(-WIN_HW - 0.10, WIN_Y0 - 0.08, HZ + BAY_DEPTH - 0.06),
		Vector3(WIN_HW + 0.10, WIN_Y0, HZ + BAY_DEPTH + 0.04))
	_pbox(Vector3(-WIN_HW - 0.08, WIN_Y1, HZ + BAY_DEPTH - 0.04),
		Vector3(WIN_HW + 0.08, WIN_Y1 + 0.08, HZ + BAY_DEPTH + 0.02))
	_pbox(Vector3(-WIN_HW - 0.08, WIN_Y0, HZ + BAY_DEPTH - 0.04),
		Vector3(-WIN_HW, WIN_Y1, HZ + BAY_DEPTH + 0.02))
	_pbox(Vector3(WIN_HW, WIN_Y0, HZ + BAY_DEPTH - 0.04),
		Vector3(WIN_HW + 0.08, WIN_Y1, HZ + BAY_DEPTH + 0.02))

	# Kusen pintu portal
	_surf("wood")
	_pbox(Vector3(-DOOR_HALF - 0.12, 0.0, -HZ - T - 0.02), Vector3(-DOOR_HALF, DOOR_H, -HZ + 0.06))
	_pbox(Vector3(DOOR_HALF, 0.0, -HZ - T - 0.02), Vector3(DOOR_HALF + 0.12, DOOR_H, -HZ + 0.06))
	_pbox(Vector3(-DOOR_HALF - 0.16, DOOR_H, -HZ - T - 0.04), Vector3(DOOR_HALF + 0.16, DOOR_H + 0.16, -HZ + 0.08))


# ============================================================
# PROPS DASAR KAMAR (sesuai gambar 7 cutaway & gambar 8 denah)
# ============================================================
func _build_base_props() -> void:
	# 1. Karpet merah hangat di tengah kamar
	_use("Prop_Red")
	_pbox(Vector3(-1.25, 0.005, -1.35), Vector3(1.55, 0.028, 1.35))
	_use("Prop_Gold")
	_pbox(Vector3(-1.31, 0.004, -1.40), Vector3(-1.25, 0.022, 1.40))
	_pbox(Vector3(1.55, 0.004, -1.40), Vector3(1.61, 0.022, 1.40))

	# 2. Tempat tidur ganda (dinding Barat, kepala kasur di -X = -2.54)
	_use("Mat_Timber")
	_pbox(Vector3(-2.54, 0.0, -0.94), Vector3(-2.40, 1.12, 0.94))   # headboard
	_pbox(Vector3(-0.68, 0.0, -0.94), Vector3(-0.56, 0.54, 0.94))   # footboard
	_use("Mat_Wood_Warm")
	_pbox(Vector3(-2.44, 0.16, -0.91), Vector3(-0.62, 0.34, 0.91))  # rangka ranjang
	for lx in [-2.44, -0.68]:
		for lz in [-0.90, 0.80]:
			_pbox(Vector3(lx, 0.0, lz), Vector3(lx + 0.10, 0.16, lz + 0.10))
	_use("Prop_Cloth")
	_pbox(Vector3(-2.38, 0.34, -0.85), Vector3(-0.68, 0.56, 0.85))  # kasur krem
	_pbox(Vector3(-2.32, 0.56, -0.74), Vector3(-1.88, 0.72, -0.08)) # bantal 1
	_pbox(Vector3(-2.32, 0.56, 0.08), Vector3(-1.88, 0.72, 0.74))   # bantal 2
	_use("Prop_Red")
	_pbox(Vector3(-1.76, 0.56, -0.88), Vector3(-0.64, 0.64, 0.88))  # selimut merah hangat
	_pbox(Vector3(-1.76, 0.40, -0.89), Vector3(-0.64, 0.57, -0.85))
	_pbox(Vector3(-1.76, 0.40, 0.85), Vector3(-0.64, 0.57, 0.89))

	# 3. 2 Meja nakas + lilin di kiri-kanan kepala kasur
	for nz in [-1.26, 1.26]:
		_use("Mat_Wood_Warm")
		_pbox(Vector3(-2.50, 0.0, nz - 0.25), Vector3(-1.98, 0.54, nz + 0.25))
		_use("Mat_Timber")
		_pbox(Vector3(-2.52, 0.54, nz - 0.27), Vector3(-1.96, 0.60, nz + 0.27))
		_use("Prop_Gold")
		_pbox(Vector3(-1.98, 0.32, nz - 0.05), Vector3(-1.94, 0.37, nz + 0.05))
		_candle(-2.24, 0.60, nz)

	# 4. Lemari pakaian kayu (dinding Utara, sebelah kiri pintu portal)
	_use("Mat_Timber")
	_pbox(Vector3(-2.48, 0.0, -2.86), Vector3(-0.92, 2.12, -2.22))
	_pbox(Vector3(-2.53, 2.09, -2.89), Vector3(-0.87, 2.22, -2.18))
	_use("Mat_Wood_Warm")
	_pbox(Vector3(-2.38, 0.14, -2.22), Vector3(-1.74, 1.99, -2.17))
	_pbox(Vector3(-1.66, 0.14, -2.22), Vector3(-1.02, 1.99, -2.17))
	_use("Prop_Iron")
	_pbox(Vector3(-1.82, 0.98, -2.17), Vector3(-1.76, 1.10, -2.12))
	_pbox(Vector3(-1.64, 0.98, -2.17), Vector3(-1.58, 1.10, -2.12))

	# 5. Peti penyimpanan kayu medieval (sudut Utara-Timur)
	_use("Mat_Wood_Warm")
	_pbox(Vector3(0.98, 0.0, -2.82), Vector3(2.26, 0.56, -2.22))
	_use("Mat_Timber")
	_pbox(Vector3(0.95, 0.52, -2.85), Vector3(2.29, 0.62, -2.19))
	_use("Prop_Iron")
	_pbox(Vector3(1.18, 0.0, -2.22), Vector3(1.25, 0.62, -2.17))
	_pbox(Vector3(1.99, 0.0, -2.22), Vector3(2.06, 0.62, -2.17))
	_pbox(Vector3(1.57, 0.40, -2.22), Vector3(1.67, 0.52, -2.16))

	# 6. Meja kerja & kursi di alcove dormer Selatan (menghadap jendela hangat!)
	_use("Mat_Wood_Warm")
	_pbox(Vector3(-0.78, 0.72, 2.84), Vector3(0.78, 0.80, 3.44))
	_use("Mat_Timber")
	for lx in [-0.70, 0.62]:
		for lz in [2.90, 3.32]:
			_pbox(Vector3(lx, 0.0, lz), Vector3(lx + 0.08, 0.72, lz + 0.08))
	_pbox(Vector3(0.26, 0.44, 2.88), Vector3(0.72, 0.72, 3.38))
	_use("Prop_Iron")
	_pbox(Vector3(0.43, 0.56, 2.84), Vector3(0.55, 0.61, 2.88))
	_chair(0.0, 2.30, 0.0)
	_candle(-0.52, 0.80, 3.20)

	# 7. Lampu gantung tengah, 1 sconce kanan pintu portal, & 1 sconce dinding Barat di atas ranjang
	#    (menghindari lemari pakaian di sebelah kiri pintu portal!)
	_hang_lantern(0.0, 0.0, H - 0.04)
	_sconce(1.02, 2.02, -HZ, 1.0)
	_sconce_x(-HX, 2.05, 0.0, 1.0)


# ============================================================
# 3 PRESET VARIASI KAMAR (seperti Kamar 1-3 di denah gambar 8)
# ============================================================
func _build_variant_plant() -> void:
	# Pot tanaman sudut Tenggara & Barat-Daya
	for p in [[1.95, 2.35, 1.05], [-1.95, 2.35, 1.15]]:
		var px: float = p[0]
		var pz: float = p[1]
		var sc: float = p[2]
		_use("Mat_Timber")
		_frustum("y", Vector3(px, 0.0, pz), 0.0, 0.34 * sc, 0.16 * sc, 0.21 * sc, 8, true, true)
		_use("Prop_Green")
		_frustum("y", Vector3(px, 0.0, pz), 0.34 * sc, 0.78 * sc, 0.24 * sc, 0.14 * sc, 6, true, true)
		_frustum("y", Vector3(px - 0.10 * sc, 0.0, pz + 0.06 * sc), 0.45 * sc, 0.90 * sc, 0.18 * sc, 0.10 * sc, 6, true, true)
		_use("Prop_Red")
		_frustum("y", Vector3(px + 0.06 * sc, 0.0, pz - 0.04 * sc), 0.74 * sc, 0.86 * sc, 0.07 * sc, 0.035 * sc, 6, true, true)


func _build_variant_books() -> void:
	# Rak buku di dinding Timur + tumpukan buku & gulungan di meja kerja
	_use("Mat_Timber")
	_pbox(Vector3(2.14, 0.0, -0.95), Vector3(2.58, 2.02, 0.65))
	for sy in [0.54, 1.04, 1.54]:
		_use("Mat_Wood_Warm")
		_pbox(Vector3(2.12, sy, -0.88), Vector3(2.56, sy + 0.05, 0.58))
		_use("Prop_Red" if sy < 1.2 else "Prop_Green")
		_pbox(Vector3(2.20, sy + 0.05, -0.76), Vector3(2.46, sy + 0.35, -0.20))
		_use("Prop_Gold")
		_pbox(Vector3(2.20, sy + 0.05, -0.10), Vector3(2.46, sy + 0.31, 0.42))
	# Buku & gulungan perkamen di atas meja kerja
	_use("Prop_Red")
	_pbox(Vector3(-0.28, 0.80, 3.00), Vector3(0.08, 0.87, 3.28))
	_use("Prop_Cloth")
	_obbox(Vector3(0.32, 0.82, 3.12), Vector3(0.36, 0.03, 0.24), Vector3(0.0, 12.0, 0.0))


func _build_variant_armchair() -> void:
	# Kursi santai (armchair) empuk merah + meja samping bulat di pojok Timur/Tenggara
	var ax := 1.88
	var az := 0.95
	_use("Mat_Timber")
	_pbox(Vector3(ax - 0.40, 0.0, az - 0.38), Vector3(ax + 0.40, 0.32, az + 0.38))
	_pbox(Vector3(ax - 0.46, 0.32, az - 0.38), Vector3(ax - 0.34, 0.64, az + 0.38))
	_pbox(Vector3(ax + 0.34, 0.32, az - 0.38), Vector3(ax + 0.46, 0.64, az + 0.38))
	_pbox(Vector3(ax - 0.40, 0.32, az + 0.30), Vector3(ax + 0.40, 0.94, az + 0.42))
	_use("Prop_Red")
	_pbox(Vector3(ax - 0.34, 0.32, az - 0.34), Vector3(ax + 0.34, 0.46, az + 0.30))
	_pbox(Vector3(ax - 0.32, 0.46, az + 0.18), Vector3(ax + 0.32, 0.88, az + 0.30))
	# Meja samping bulat + lilin di sebelah selatan kursi
	_use("Mat_Wood_Warm")
	_frustum("y", Vector3(1.95, 0.0, 1.92), 0.46, 0.52, 0.26, 0.26, 10, true, true)
	_use("Mat_Timber")
	_frustum("y", Vector3(1.95, 0.0, 1.92), 0.0, 0.46, 0.07, 0.05, 8, true, false)
	_candle(1.95, 0.52, 1.92)


# ============================================================
# COLLISION LENGKAP & RINGAN (pintu portal tetap bebas dilewati)
# ============================================================
func _add_room_collision(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Collision"
	root.add_child(body)
	body.owner = root

	_box(body, "Floor", Vector3(RW, 0.20, RD), Vector3(0.0, -0.10, 0.0))
	_box(body, "FloorDormer", Vector3(BAY_HW * 2.0, 0.20, BAY_DEPTH), Vector3(0.0, -0.10, HZ + BAY_DEPTH * 0.5))
	# Dinding Utara (bukaan pintu portal -0.62..0.62 dibiarkan bebas!)
	_box(body, "WallN_L", Vector3(HX - DOOR_HALF, H, T), Vector3((-HX - DOOR_HALF) * 0.5, H * 0.5, -HZ - T * 0.5))
	_box(body, "WallN_R", Vector3(HX - DOOR_HALF, H, T), Vector3((DOOR_HALF + HX) * 0.5, H * 0.5, -HZ - T * 0.5))
	_box(body, "WallW", Vector3(T, H, RD), Vector3(-HX - T * 0.5, H * 0.5, 0.0))
	_box(body, "WallE", Vector3(T, H, RD), Vector3(HX + T * 0.5, H * 0.5, 0.0))
	_box(body, "WallS_L", Vector3(HX - BAY_HW, H, T), Vector3((-HX - BAY_HW) * 0.5, H * 0.5, HZ + T * 0.5))
	_box(body, "WallS_R", Vector3(HX - BAY_HW, H, T), Vector3((BAY_HW + HX) * 0.5, H * 0.5, HZ + T * 0.5))
	_box(body, "DormerW", Vector3(T, H, BAY_DEPTH), Vector3(-BAY_HW - T * 0.5, H * 0.5, HZ + BAY_DEPTH * 0.5))
	_box(body, "DormerE", Vector3(T, H, BAY_DEPTH), Vector3(BAY_HW + T * 0.5, H * 0.5, HZ + BAY_DEPTH * 0.5))
	_box(body, "DormerS", Vector3(BAY_HW * 2.0 + T * 2.0, H, T), Vector3(0.0, H * 0.5, HZ + BAY_DEPTH + T * 0.5))

	if BUILD_PHASE >= 6:
		_box(body, "Col_Bed", Vector3(2.00, 0.72, 1.88), Vector3(-1.55, 0.36, 0.0))
		_box(body, "Col_Nightstand_L", Vector3(0.56, 0.60, 0.54), Vector3(-2.24, 0.30, -1.26))
		_box(body, "Col_Nightstand_R", Vector3(0.56, 0.60, 0.54), Vector3(-2.24, 0.30, 1.26))
		_box(body, "Col_Wardrobe", Vector3(1.62, 2.20, 0.68), Vector3(-1.70, 1.10, -2.54))
		_box(body, "Col_Chest", Vector3(1.32, 0.62, 0.64), Vector3(1.62, 0.31, -2.52))
		_box(body, "Col_Desk", Vector3(1.60, 0.80, 0.64), Vector3(0.0, 0.40, 3.14))


func _box(body: StaticBody3D, nm: String, size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.name = nm
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	body.add_child(cs)
	cs.owner = body.get_parent()


# ============================================================
# MATERIAL (reuse Inn/materials/*.tres + warna props ringan)
# ============================================================
func _surf(role: String) -> void:
	if BUILD_PHASE >= 6:
		match role:
			"plaster": _use("Mat_Plaster")
			"timber": _use("Mat_Timber")
			"wood": _use("Mat_Wood_Warm")
			"glass": _use("Mat_Glass_Warm")
			_: _use("Mat_Plaster")
	else:
		match role:
			"plaster": _use("Clay_Wall")
			"glass": _use("Clay_Dark")
			_: _use("Clay_Trim")


func _commit_named_mesh(order: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for nm in order:
		if not _sts.has(nm):
			continue
		var st: SurfaceTool = _sts[nm]
		st.commit(mesh)
		var idx := mesh.get_surface_count() - 1
		mesh.surface_set_name(idx, nm)
		mesh.surface_set_material(idx, _get_mat(nm))
	return mesh


func _get_mat(nm: String) -> StandardMaterial3D:
	if _mats.has(nm):
		return _mats[nm]
	if nm in ["Mat_Plaster", "Mat_Timber", "Mat_Wood_Warm", "Mat_Glass_Warm"]:
		var p := MAT_DIR + nm.to_lower() + ".tres"
		if ResourceLoader.exists(p):
			var loaded := ResourceLoader.load(p) as StandardMaterial3D
			if loaded != null:
				_mats[nm] = loaded
				return loaded
	var m := StandardMaterial3D.new()
	m.resource_name = nm
	m.roughness = 0.90
	match nm:
		"Clay_Wall": m.albedo_color = Color(0.76, 0.74, 0.70)
		"Clay_Trim": m.albedo_color = Color(0.54, 0.50, 0.45)
		"Clay_Dark": m.albedo_color = Color(0.24, 0.25, 0.27)
		"Mat_Plaster": m.albedo_color = Color(0.86, 0.80, 0.68)
		"Mat_Timber": m.albedo_color = Color(0.36, 0.24, 0.14)
		"Mat_Wood_Warm": m.albedo_color = Color(0.56, 0.39, 0.23)
		"Prop_Red":
			m.albedo_color = Color(0.56, 0.20, 0.17)
			m.roughness = 0.96
		"Prop_Cloth":
			m.albedo_color = Color(0.84, 0.79, 0.68)
			m.roughness = 0.98
		"Prop_Green":
			m.albedo_color = Color(0.26, 0.44, 0.22)
			m.roughness = 0.85
		"Prop_Gold":
			m.albedo_color = Color(0.86, 0.68, 0.26)
			m.metallic = 0.35
			m.roughness = 0.45
		"Prop_Iron":
			m.albedo_color = Color(0.20, 0.21, 0.23)
			m.metallic = 0.65
			m.roughness = 0.48
		"Prop_Lantern":
			m.albedo_color = Color(1.0, 0.80, 0.38)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.68, 0.22)
			m.emission_energy_multiplier = 2.4
	_mats[nm] = m
	return m


# ============================================================
# HELPER PROPS & GEOMETRI
# ============================================================
func _chair(x: float, z: float, yaw_deg: float) -> void:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	_use("Mat_Wood_Warm")
	_obbox(Vector3(x, 0.45, z), Vector3(0.42, 0.05, 0.42), Vector3(0, yaw_deg, 0))
	_obbox(Vector3(x, 0.78, z) + b * Vector3(0, 0, -0.18), Vector3(0.40, 0.22, 0.05), Vector3(0, yaw_deg, 0))
	_use("Mat_Timber")
	for lx in [-0.16, 0.16]:
		for lz in [-0.16, 0.16]:
			_obbox(Vector3(x, 0.225, z) + b * Vector3(lx, 0, lz), Vector3(0.045, 0.45, 0.045), Vector3(0, yaw_deg, 0))
	for lx in [-0.16, 0.16]:
		_obbox(Vector3(x, 0.68, z) + b * Vector3(lx, 0, -0.18), Vector3(0.045, 0.44, 0.045), Vector3(0, yaw_deg, 0))


func _candle(x: float, y: float, z: float) -> void:
	_use("Prop_Cloth")
	_frustum("y", Vector3(x, 0.0, z), y, y + 0.14, 0.032, 0.028, 6, true, true)
	_use("Prop_Lantern")
	_frustum("y", Vector3(x, 0.0, z), y + 0.14, y + 0.22, 0.028, 0.008, 6, true, true)


func _sconce(x: float, y: float, z: float, dir: float) -> void:
	var lz := z + dir * 0.26
	_use("Prop_Iron")
	_pbox(Vector3(x - 0.08, y - 0.10, minf(z, z + dir * 0.04)), Vector3(x + 0.08, y + 0.10, maxf(z, z + dir * 0.04)))
	_pbox(Vector3(x - 0.03, y + 0.04, minf(z, lz)), Vector3(x + 0.03, y + 0.09, maxf(z, lz)))
	_frustum("y", Vector3(x, 0.0, lz), y - 0.05, y + 0.06, 0.14, 0.04, 4, true, true)
	_use("Prop_Lantern")
	_pbox(Vector3(x - 0.09, y - 0.34, lz - 0.09), Vector3(x + 0.09, y - 0.05, lz + 0.09))


func _sconce_x(x: float, y: float, z: float, dir: float) -> void:
	var lx := x + dir * 0.26
	_use("Prop_Iron")
	_pbox(Vector3(minf(x, x + dir * 0.04), y - 0.10, z - 0.08), Vector3(maxf(x, x + dir * 0.04), y + 0.10, z + 0.08))
	_pbox(Vector3(minf(x, lx), y + 0.04, z - 0.03), Vector3(maxf(x, lx), y + 0.09, z + 0.03))
	_frustum("y", Vector3(lx, 0.0, z), y - 0.05, y + 0.06, 0.14, 0.04, 4, true, true)
	_use("Prop_Lantern")
	_pbox(Vector3(lx - 0.09, y - 0.34, z - 0.09), Vector3(lx + 0.09, y - 0.05, z + 0.09))


func _hang_lantern(x: float, z: float, y_top: float) -> void:
	_use("Prop_Iron")
	_frustum("y", Vector3(x, 0.0, z), y_top - 0.38, y_top, 0.018, 0.018, 6, true, true)
	_frustum("y", Vector3(x, 0.0, z), y_top - 0.46, y_top - 0.36, 0.16, 0.04, 4, true, true)
	_frustum("y", Vector3(x, 0.0, z), y_top - 0.84, y_top - 0.76, 0.03, 0.13, 4, true, true)
	_use("Prop_Lantern")
	_pbox(Vector3(x - 0.10, y_top - 0.76, z - 0.10), Vector3(x + 0.10, y_top - 0.46, z + 0.10))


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
