@tool
extends EditorScript
## Potions Shop Plain Mesh Generator — jalankan via File > Run (Ctrl+Shift+X)
## Output di OUT_DIR:
##   meshes/potions_shop_mesh.res  (ArrayMesh 1 surface, polos tanpa vertex color)
##   materials/potions_shop_mat.tres  (StandardMaterial3D polos 1 warna)
##   potions_shop.tscn      (opsional: MeshInstance3D + StaticBody3D blockout)

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Potion Shop/"
const MESH_DIR := OUT_DIR + "meshes/"
const MAT_DIR := OUT_DIR + "materials/"
const MESH_FILE := "potions_shop_mesh.res"
const MAT_FILE := "potions_shop_mat.tres"
const SCENE_FILE := "potions_shop.tscn"
const BOTTLES_FILE := "potions_shop_bottles.res"

## true = depan tertutup papan/pintu ganda (Gambar 1 & 2)
## false = depan terbuka dengan konter toko (Gambar 3 & 5)
const MODE_TERTUTUP := false

## Material polos (tanpa tekstur, tanpa vertex color)
const MAT_COLOR := Color(0.76, 0.73, 0.68)
const MAT_ROUGHNESS := 0.85
const MAT_METALLIC := 0.0

const SAVE_SCENE := true
const ADD_COLLISION := true

var _vcount: int = 0
var _use_multi: bool = false
var _m_st: Dictionary = {}
var _m_vc: Dictionary = {}
var _cur_mat: String = "structure"


func _mat(mname: String) -> void:
	_cur_mat = mname
	if not _m_st.has(mname):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_m_st[mname] = s
		_m_vc[mname] = 0


func _uv(p: Vector3, n: Vector3) -> Vector2:
	var ax := absf(n.x)
	var ay := absf(n.y)
	var az := absf(n.z)
	if ay >= ax and ay >= az:
		return Vector2(p.x, p.z) * 0.25
	elif ax >= az:
		return Vector2(p.z, -p.y) * 0.25
	else:
		return Vector2(p.x, -p.y) * 0.25


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MESH_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))

	var mesh := _generate_building_mesh()
	var mat := _make_plain_material()

	# Simpan material dulu agar mesh mereferensikan file eksternal (.tres)
	var mat_path := MAT_DIR + MAT_FILE
	var err_m := ResourceSaver.save(mat, mat_path)
	if err_m != OK:
		push_error("[PotionShop] Gagal simpan material: %d" % err_m)
	else:
		mat.take_over_path(mat_path)

	# Pasang material fallback ke setiap surface (akan diganti oleh build_potion_shop_materials.gd)
	for si in range(mesh.get_surface_count()):
		mesh.surface_set_material(si, mat)

	var mesh_path := MESH_DIR + MESH_FILE
	var err_mesh := ResourceSaver.save(mesh, mesh_path)
	if err_mesh != OK:
		push_error("[PotionShop] Gagal simpan mesh: %d" % err_mesh)
	else:
		mesh.take_over_path(mesh_path)

	if SAVE_SCENE:
		_save_scene(mesh, mat)

	EditorInterface.get_resource_filesystem().scan()
	var dt := Time.get_ticks_msec() - t0
	print("[PotionShop] Selesai dalam %d ms -> %s" % [dt, OUT_DIR])


func _make_plain_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = "potions_shop_plain"
	mat.albedo_color = MAT_COLOR
	mat.roughness = MAT_ROUGHNESS
	mat.metallic = MAT_METALLIC
	mat.vertex_color_use_as_albedo = false
	return mat


func _save_scene(mesh: ArrayMesh, mat: StandardMaterial3D) -> void:
	var root := Node3D.new()
	root.name = "PotionsShop"

	var mi := MeshInstance3D.new()
	mi.name = "BuildingMesh"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	
	var bottles := _generate_bottles_mesh()
	_apply_bottle_materials(bottles)
	var bottles_path := MESH_DIR + BOTTLES_FILE
	var err_b := ResourceSaver.save(bottles, bottles_path)
	if err_b != OK:
		push_error("[PotionShop] Gagal simpan mesh botol: %d" % err_b)
	else:
		bottles.take_over_path(bottles_path)
	var bi := MeshInstance3D.new()
	bi.name = "PotionBottles"
	bi.mesh = bottles          # jangan pasang material_override di sini
	bi.visibility_range_end = 32.0
	root.add_child(bi)
	bi.owner = root

	if ADD_COLLISION:
		var sb := StaticBody3D.new()
		sb.name = "StaticBody3D"
		root.add_child(sb)
		sb.owner = root
		var col_boxes: Array = [
			["ColFloor", Vector3(0.0, -0.11, 0.0), Vector3(8.4, 0.38, 6.4)],
			["ColWallBack", Vector3(0.0, 1.5, -2.0), Vector3(6.28, 3.0, 0.28)],
			["ColWallLeft", Vector3(-3.0, 1.5, -0.1), Vector3(0.28, 3.0, 4.08)],
			["ColWallRight", Vector3(3.0, 1.5, -0.1), Vector3(0.28, 3.0, 4.08)],
			["ColPostFrontL", Vector3(-2.9, 1.5, 2.65), Vector3(0.34, 3.0, 0.34)],
			["ColPostFrontR", Vector3(2.9, 1.5, 2.65), Vector3(0.34, 3.0, 0.34)],
			["ColRoof", Vector3(0.0, 3.8, 0.2), Vector3(7.2, 1.8, 6.0)],
			["ColCounter", Vector3(-1.8, 0.58, 1.15), Vector3(2.35, 1.12, 0.80)],
			["ColPotionRack", Vector3(-1.9, 1.13, -1.65), Vector3(1.80, 2.10, 0.45)],
			["ColCabinet", Vector3(-0.2, 0.69, -1.65), Vector3(1.14, 1.22, 0.54)],
			["ColFireplace", Vector3(1.85, 1.50, -1.35), Vector3(1.74, 2.85, 1.10)],
			["ColBarrelSack", Vector3(2.52, 0.50, 0.90), Vector3(0.72, 0.85, 1.25)],
		]
		for cb in col_boxes:
			var cs := CollisionShape3D.new()
			cs.name = cb[0]
			var box := BoxShape3D.new()
			box.size = cb[2]
			cs.shape = box
			cs.position = cb[1]
			sb.add_child(cs)
			cs.owner = root

	var packed := PackedScene.new()
	var err_p := packed.pack(root)
	if err_p == OK:
		var err_s := ResourceSaver.save(packed, OUT_DIR + SCENE_FILE)
		if err_s != OK:
			push_error("[PotionShop] Gagal simpan scene: %d" % err_s)
	else:
		push_error("[PotionShop] Gagal pack scene: %d" % err_p)
	root.free()


# ==============================================================================
# GENERATOR MESH (1 Surface, Polos)
# ==============================================================================

func _generate_building_mesh() -> ArrayMesh:
	_m_st.clear()
	_m_vc.clear()
	_use_multi = true
	_mat("structure")
	var dummy_st := SurfaceTool.new()

	_build_base(dummy_st)
	_build_walls_and_frame(dummy_st)
	_build_interior_blockout(dummy_st)
	_build_counter_details(dummy_st)
	_build_potion_rack(dummy_st)
	_build_wall_potion_rack(dummy_st)
	_build_wooden_cabinet(dummy_st)
	_build_mortar(dummy_st)
	_build_cauldron(dummy_st)
	_build_barrel(dummy_st)
	_build_herb_sack(dummy_st)
	_build_roof(dummy_st)
	_build_roof_gap_fill(dummy_st)   # <-- BARU
	_build_chimney_and_sign(dummy_st)
	_build_stone_curb(dummy_st)
	_build_wall_detail(dummy_st)
	_build_gable_detail(dummy_st)
	_build_roof_shingles(dummy_st)
	_build_chimney_stones(dummy_st)
	_build_fireplace_stones(dummy_st)
	_build_floor_planks(dummy_st)

	_use_multi = false
	var mesh := ArrayMesh.new()
	var sidx := 0
	var total_tris := 0
	for k in _m_st.keys():
		var s: SurfaceTool = _m_st[k]
		if int(_m_vc[k]) <= 0:
			continue
		s.generate_tangents()
		var tmp: ArrayMesh = s.commit()
		if tmp != null and tmp.get_surface_count() > 0:
			var arrs := tmp.surface_get_arrays(0)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrs)
			mesh.surface_set_name(sidx, String(k))
			var idx_arr: PackedInt32Array = arrs[Mesh.ARRAY_INDEX]
			total_tris += int(idx_arr.size() / 3.0) if idx_arr.size() > 0 else int((arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3.0)
			sidx += 1
	print("[PotionShop] BuildingMesh: %d tris, %d surface (%s)" % [total_tris, sidx, ", ".join(_m_st.keys())])
	return mesh


func _build_base(st: SurfaceTool) -> void:
	# Lantai tanah utama
	_mat("ground")
	_add_box(st, Transform3D(Basis(), Vector3(0, -0.15, 0)), Vector3(8.0, 0.3, 6.0))

	# Alas mortar kerb keliling (lebih rendah & ramping dari batu 3D kerb agar bebas z-fighting)
	_mat("stone_solid")
	var curb_h := 0.28
	var curb_w := 0.36
	_add_box(st, Transform3D(Basis(), Vector3(0, -0.17, 3.1)), Vector3(8.52, curb_h, curb_w))
	_add_box(st, Transform3D(Basis(), Vector3(0, -0.17, -3.1)), Vector3(8.52, curb_h, curb_w))
	_add_box(st, Transform3D(Basis(), Vector3(-4.1, -0.17, 0)), Vector3(curb_w, curb_h, 5.8))
	_add_box(st, Transform3D(Basis(), Vector3(4.1, -0.17, 0)), Vector3(curb_w, curb_h, 5.8))

	# Lantai dalam toko (jalur porch depan yang ditandai hijau sudah dihapus)
	_mat("plank")
	_add_box(st, Transform3D(Basis(), Vector3(0.0, 0.04, -0.2)), Vector3(5.6, 0.08, 3.6))


func _build_walls_and_frame(st: SurfaceTool) -> void:
	var wall_h := 2.8
	var w := 6.0
	var d := 3.8
	var z_back := -2.0
	var z_front := 1.8
	var porch_z := 2.65

	# Tiang sudut utama
	_mat("structure")
	var post := 0.28
	for x in [-w * 0.5, w * 0.5]:
		for z in [z_back, z_front]:
			_add_box(st, Transform3D(Basis(), Vector3(x, wall_h * 0.5, z)), Vector3(post, wall_h, post))

	# Tiang penyangga teras depan
	for x in [-w * 0.5 + 0.1, w * 0.5 - 0.1]:
		_mat("structure")
		_add_box(st, Transform3D(Basis(), Vector3(x, 1.55, porch_z)), Vector3(0.24, 2.8, 0.24))
		_mat("stone_solid")
		_add_box(st, Transform3D(Basis(), Vector3(x, 0.2, porch_z)), Vector3(0.34, 0.4, 0.34))

	# Balok header atas
	_mat("structure")
	_add_box(st, Transform3D(Basis(), Vector3(0, wall_h - 0.12, z_front)), Vector3(w + 0.4, 0.24, 0.28))
	_add_box(st, Transform3D(Basis(), Vector3(0, wall_h - 0.12, z_back)), Vector3(w + 0.4, 0.24, 0.28))
	_add_box(st, Transform3D(Basis(), Vector3(-w * 0.5, wall_h - 0.12, -0.1)), Vector3(0.28, 0.24, d + 0.4))
	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, wall_h - 0.12, -0.1)), Vector3(0.28, 0.24, d + 0.4))
	_add_box(st, Transform3D(Basis(), Vector3(0, 2.675, porch_z)), Vector3(w + 0.4, 0.45, 0.26))

	# Dinding belakang & kiri
	_mat("plaster")
	_add_box(st, Transform3D(Basis(), Vector3(0, wall_h * 0.5, z_back)), Vector3(w - 0.1, wall_h, 0.2))
	_add_box(st, Transform3D(Basis(), Vector3(-w * 0.5, wall_h * 0.5, -0.1)), Vector3(0.2, wall_h, d - 0.1))

	# Dinding kanan dengan bukaan jendela
	var win_z_min := -0.9
	var win_z_max := 0.5
	var win_y_min := 1.15
	var win_y_max := 2.25

	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, wall_h * 0.5, (win_z_max + z_front) * 0.5)),
		Vector3(0.2, wall_h, z_front - win_z_max))
	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, wall_h * 0.5, (z_back + win_z_min) * 0.5)),
		Vector3(0.2, wall_h, win_z_min - z_back))
	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, win_y_min * 0.5, (win_z_min + win_z_max) * 0.5)),
		Vector3(0.2, win_y_min, win_z_max - win_z_min))
	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, (win_y_max + wall_h) * 0.5, (win_z_min + win_z_max) * 0.5)),
		Vector3(0.2, wall_h - win_y_max, win_z_max - win_z_min))

	# Kusen jendela
	_mat("structure")
	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, win_y_min, (win_z_min + win_z_max) * 0.5)),
		Vector3(0.32, 0.12, win_z_max - win_z_min + 0.2))
	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, win_y_max, (win_z_min + win_z_max) * 0.5)),
		Vector3(0.32, 0.12, win_z_max - win_z_min + 0.2))
	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, (win_y_min + win_y_max) * 0.5, win_z_max)),
		Vector3(0.32, win_y_max - win_y_min, 0.12))
	_add_box(st, Transform3D(Basis(), Vector3(w * 0.5, (win_y_min + win_y_max) * 0.5, win_z_min)),
		Vector3(0.32, win_y_max - win_y_min, 0.12))

	# Bagian depan
	if MODE_TERTUTUP:
		_mat("plaster")
		_add_box(st, Transform3D(Basis(), Vector3(0, wall_h * 0.5, z_front)), Vector3(w - 0.1, wall_h, 0.2))
		_mat("furniture")
		_add_box(st, Transform3D(Basis(), Vector3(-1.3, 1.35, z_front + 0.08)), Vector3(2.2, 2.2, 0.08))
		_add_box(st, Transform3D(Basis(), Vector3(1.3, 1.35, z_front + 0.08)), Vector3(2.2, 2.2, 0.08))
		_mat("structure")
		_add_box(st, Transform3D(Basis(), Vector3(0, 1.35, z_front + 0.1)), Vector3(0.18, 2.3, 0.14))
		_add_box(st, Transform3D(Basis(), Vector3(0, 2.48, z_front + 0.1)), Vector3(4.7, 0.18, 0.14))
		_add_box(st, Transform3D(Basis(), Vector3(0, 0.22, z_front + 0.1)), Vector3(4.7, 0.18, 0.14))
	else:
		_mat("structure")
		_add_box(st, Transform3D(Basis(), Vector3(0, 2.65, z_front)), Vector3(w - 0.2, 0.55, 0.18))

func _build_wooden_cabinet(st: SurfaceTool) -> void:
	# Lemari kayu 2 pintu (menggantikan kotak polos tengah belakang)
	_mat("furniture")
	var cx := -0.2
	var cz := -1.65
	var w := 1.1
	var d := 0.5
	var y0 := 0.08          # permukaan lantai dalam
	var top_y := 1.30       # puncak lemari
	var plinth_h := 0.10
	var top_t := 0.04       # tebal papan atas
	var margin := 0.03      # jarak pintu ke tepi badan
	var gap := 0.012        # celah antar pintu
	var door_t := 0.025     # tebal pintu (menonjol dari badan)
	var handle_w := 0.02
	var handle_h := 0.22
	var handle_d := 0.03

	var z_front := cz + d * 0.5
	var body_bottom := y0 + plinth_h
	var body_top := top_y - top_t
	var body_h := body_top - body_bottom
	var body_y := body_bottom + body_h * 0.5

	# Alas (sedikit masuk)
	_add_box(st, Transform3D(Basis(), Vector3(cx, y0 + plinth_h * 0.5, cz)),
		Vector3(w - 0.06, plinth_h, d - 0.06))

	# Badan lemari
	_add_box(st, Transform3D(Basis(), Vector3(cx, body_y, cz)), Vector3(w, body_h, d))

	# Papan atas (menonjol 3 cm ke depan dan ke samping, rata di belakang)
	_add_box(st, Transform3D(Basis(), Vector3(cx, top_y - top_t * 0.5, cz + 0.015)),
		Vector3(w + 0.04, top_t, d + 0.03))

	# Dua pintu
	var door_w := (w - margin * 2.0 - gap) * 0.5
	var door_h := body_h - margin * 2.0
	var door_z := z_front + (door_t - 0.005) * 0.5   # mulai 5 mm di dalam badan agar menyatu
	for s in [-1.0, 1.0]:
		var door_x: float = cx + s * (gap * 0.5 + door_w * 0.5)
		_add_box(st, Transform3D(Basis(), Vector3(door_x, body_y, door_z)),
			Vector3(door_w, door_h, door_t + 0.005))

		# Gagang vertikal di sisi tengah pintu
		_mat("metal")
		var handle_x: float = cx + s * (gap * 0.5 + 0.045)
		_add_box(st, Transform3D(Basis(), Vector3(handle_x, body_y, z_front + door_t + handle_d * 0.5 - 0.005)),
			Vector3(handle_w, handle_h, handle_d))
		_mat("furniture")
			
func _build_mortar(st: SurfaceTool) -> void:
	# Lumpang kayu + alu di atas lemari kecil (permukaan atas lemari y = 1.30)
	var origin := Vector3(-0.35, 1.299, -1.64)

	# Mangkuk: dasar luar -> kaki cincin -> perut -> bibir -> dinding dalam -> dasar dalam
	_mat("furniture")
	var bowl: Array = [
		Vector2(0.00, 0.00), Vector2(0.055, 0.00), Vector2(0.062, 0.008), Vector2(0.058, 0.016),
		Vector2(0.085, 0.030), Vector2(0.112, 0.055), Vector2(0.122, 0.080), Vector2(0.120, 0.100),
		Vector2(0.097, 0.100),                                   # permukaan atas bibir
		Vector2(0.092, 0.085), Vector2(0.082, 0.060), Vector2(0.060, 0.040),
		Vector2(0.030, 0.034), Vector2(0.00, 0.032),             # dasar dalam
	]
	_add_lathe(st, origin, bowl, 16)

	# Gundukan herbal tumbuk di dasar mangkuk
	_mat("herb")
	var mound: Array = [Vector2(0, 0), Vector2(0.066, 0), Vector2(0.070, 0.008),
		Vector2(0.055, 0.020), Vector2(0.030, 0.028), Vector2(0, 0.030)]
	_add_lathe(st, origin + Vector3(0, 0.034, 0), mound, 12)

	# Alu: ujung bawah bulat, gagang menyempit, kenop di atas
	_mat("furniture")
	var pestle: Array = [
		Vector2(0.00, 0.00), Vector2(0.018, 0.003), Vector2(0.026, 0.018), Vector2(0.027, 0.07),
		Vector2(0.021, 0.13), Vector2(0.016, 0.18), Vector2(0.015, 0.20), Vector2(0.021, 0.215),
		Vector2(0.025, 0.232), Vector2(0.020, 0.248), Vector2(0.00, 0.256),
	]
	var pxf := Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(38.0)),
		origin + Vector3(0.035, 0.032, 0.0))
	_add_lathe_xf(st, pxf, pestle, 10)


func _build_potion_rack(st: SurfaceTool) -> void:
	# Rak potion menempel di dinding belakang kiri (menggantikan blockout lama)
	_mat("furniture")
	var cx := -1.9
	var cz := -1.65
	var w := 1.8          # lebar total
	var h := 2.1          # tinggi total dari lantai
	var d := 0.45         # kedalaman
	var y0 := 0.08        # permukaan lantai dalam
	var post := 0.08      # lebar tiang samping
	var board := 0.05     # tebal papan rak
	var back_t := 0.04    # tebal panel belakang
	var plinth_h := 0.30  # tinggi alas
	var lip_h := 0.06     # tinggi bibir depan rak
	var shelf_ys := [0.85, 1.30, 1.75]  # tinggi tengah papan rak (di luar alas)

	var inner_w := w - post * 2.0
	var z_front := cz + d * 0.5
	var z_back := cz - d * 0.5
	var top_y := y0 + h

	# Alas
	_add_box(st, Transform3D(Basis(), Vector3(cx, y0 + plinth_h * 0.5, cz)), Vector3(w, plinth_h, d))

	# Tiang samping kiri & kanan (dari atas alas sampai papan atas)
	var post_h := top_y - board - (y0 + plinth_h)
	var post_y := y0 + plinth_h + post_h * 0.5
	for sx in [-1.0, 1.0]:
		_add_box(st, Transform3D(Basis(), Vector3(cx + sx * (w * 0.5 - post * 0.5), post_y, cz)),
			Vector3(post, post_h, d))

	# Panel belakang
	_add_box(st, Transform3D(Basis(), Vector3(cx, y0 + h * 0.5, z_back + back_t * 0.5)),
		Vector3(inner_w + 0.02, h, back_t))

	# Papan rak (3 tingkat)
	var surfaces: Array[float] = [y0 + plinth_h]  # permukaan atas tiap tingkat
	for sy in shelf_ys:
		_add_box(st, Transform3D(Basis(), Vector3(cx, sy, cz + back_t * 0.5)),
			Vector3(inner_w + 0.02, board, d - back_t))
		surfaces.append(sy + board * 0.5)

	# Bibir depan di tiap tingkat (penahan botol)
	for sf in surfaces:
		_add_box(st, Transform3D(Basis(), Vector3(cx, sf + lip_h * 0.5, z_front - 0.015)),
			Vector3(inner_w + 0.02, lip_h, 0.03))

	# Papan atas (sedikit menonjol)
	_add_box(st, Transform3D(Basis(), Vector3(cx, top_y - board * 0.5, cz + 0.02)),
		Vector3(w + 0.10, board, d + 0.06))

func _build_wall_potion_rack(st: SurfaceTool) -> void:
	# Rak potion menempel di dinding KIRI (area kotak hijau)
	_mat("furniture")
	var x_wall := -2.90     # permukaan dalam dinding kiri (-3.0 + setengah tebal 0.2)
	var cz := -0.35         # posisi tengah sepanjang Z (di antara rak tinggi & konter)
	var w := 1.30           # lebar rak sepanjang Z (z: -1.00 .. +0.30)
	var h := 0.72           # tinggi total (y: 1.40 .. 2.12)
	var d := 0.22           # kedalaman menonjol ke +X (x: -2.90 .. -2.68)
	var y0 := 1.40          # dasar rak (di atas konter y=1.14)
	var post := 0.05
	var board := 0.04
	var back_t := 0.025
	var lip_h := 0.05
	var lip_t := 0.022

	var inner_w := w - post * 2.0
	var x_front := x_wall + d
	var top_y := y0 + h

	# Panel belakang menempel dinding kiri
	_add_box(st, Transform3D(Basis(), Vector3(x_wall + back_t * 0.5, y0 + h * 0.5, cz)),
		Vector3(back_t, h, inner_w + 0.02))

	# Tiang samping kiri & kanan (sepanjang Z)
	for sz in [-1.0, 1.0]:
		_add_box(st, Transform3D(Basis(), Vector3(x_wall + d * 0.5, y0 + h * 0.5, cz + sz * (w * 0.5 - post * 0.5))),
			Vector3(d, h, post))

	# Papan bawah (tingkat 1)
	_add_box(st, Transform3D(Basis(), Vector3(x_wall + d * 0.5, y0 + board * 0.5, cz)),
		Vector3(d, board, w))

	# Papan tengah (tingkat 2)
	var y_mid := y0 + 0.38
	_add_box(st, Transform3D(Basis(), Vector3(x_wall + back_t + (d - back_t) * 0.5, y_mid, cz)),
		Vector3(d - back_t, board, inner_w + 0.02))

	# Papan atas (sedikit menonjol)
	_add_box(st, Transform3D(Basis(), Vector3(x_wall + (d + 0.03) * 0.5, top_y - board * 0.5, cz)),
		Vector3(d + 0.03, board, w + 0.06))

	# Bibir depan penahan botol (di sisi +X)
	var surfaces := [y0 + board, y_mid + board * 0.5]
	for sf in surfaces:
		_add_box(st, Transform3D(Basis(), Vector3(x_front - lip_t * 0.5, sf + lip_h * 0.5, cz)),
			Vector3(lip_t, lip_h, inner_w + 0.02))

	# Kurung bawah rak menempel dinding
	for sz in [-1.0, 1.0]:
		_add_box(st, Transform3D(Basis(), Vector3(x_wall + 0.07, y0 - 0.06, cz + sz * 0.42)),
			Vector3(0.14, 0.12, 0.06))


func _build_potion_bottles(st: SurfaceTool, part: int) -> void:
	var cx := -1.9
	var bz := -1.62
	var surfaces := [0.38, 0.875, 1.325, 1.775]
	var xs := [-0.66, -0.33, 0.0, 0.33, 0.66]
	var kinds := [
		[2, 0, 1, 3, 0],
		[1, 3, 2, 0, 3],
		[0, 2, 1, 2, 3],
		[3, 1, 0, 2, 1],
	]
	for t in range(surfaces.size()):
		for i in range(xs.size()):
			_add_potion_bottle(st, Vector3(cx + xs[i], surfaces[t] - 0.001, bz), kinds[t][i], part)
	# Botol segitiga terbuka di atas lemari kecil, di sebelah lumpang
	_add_potion_bottle(st, Vector3(0.03, 1.299, -1.62), 4, part)
	
	# Botol di rak dinding kiri baru (area kotak hijau)
	var x_b := -2.79          # tengah kedalaman rak (-2.90 + 0.11)
	var cz2 := -0.35
	var surfaces2 := [1.439, 1.799]   # y0+board, y_mid+board*0.5
	var zs2 := [-0.44, -0.22, 0.0, 0.22, 0.44]
	var kinds2 := [
		[1, 0, 3, 2, 4],
		[0, 2, 1, 3, 0],
	]
	for t in range(surfaces2.size()):
		for i in range(zs2.size()):
			_add_potion_bottle(st, Vector3(x_b, surfaces2[t], cz2 + zs2[i]), kinds2[t][i], part)

	# 3 botol ramuan sampel di atas nampan meja konter (permukaan nampan y = 1.165)
	_add_potion_bottle(st, Vector3(-2.68, 1.164, 1.18), 1, part)
	_add_potion_bottle(st, Vector3(-2.50, 1.164, 1.12), 2, part)
	_add_potion_bottle(st, Vector3(-2.34, 1.164, 1.20), 0, part)


func _add_potion_bottle(st: SurfaceTool, pos: Vector3, kind: int, part: int) -> void:
	# Profil (radius, tinggi) dari dasar ke atas, berakhir di r=0 sebagai tutup atas
	var profile: Array = []
	match kind:
		0:  # toples pendek
			profile = [Vector2(0, 0), Vector2(0.042, 0), Vector2(0.055, 0.012), Vector2(0.055, 0.105),
				Vector2(0.040, 0.130), Vector2(0.022, 0.140), Vector2(0.022, 0.160),
				Vector2(0.030, 0.160), Vector2(0.030, 0.172), Vector2(0, 0.172)]
		1:  # labu leher panjang
			profile = [Vector2(0, 0), Vector2(0.050, 0), Vector2(0.070, 0.025), Vector2(0.078, 0.060),
				Vector2(0.070, 0.095), Vector2(0.050, 0.140), Vector2(0.030, 0.190),
				Vector2(0.020, 0.235), Vector2(0.020, 0.250), Vector2(0.028, 0.250),
				Vector2(0.028, 0.262), Vector2(0, 0.262)]
		2:  # labu bulat
			profile = [Vector2(0, 0), Vector2(0.035, 0.004), Vector2(0.060, 0.018), Vector2(0.073, 0.045),
				Vector2(0.078, 0.080), Vector2(0.073, 0.115), Vector2(0.060, 0.142),
				Vector2(0.040, 0.162), Vector2(0.022, 0.172), Vector2(0.022, 0.205),
				Vector2(0.030, 0.205), Vector2(0.030, 0.215), Vector2(0, 0.215)]
		3:  # botol telur
			profile = [Vector2(0, 0), Vector2(0.035, 0.003), Vector2(0.055, 0.018), Vector2(0.065, 0.045),
				Vector2(0.065, 0.075), Vector2(0.055, 0.105), Vector2(0.038, 0.132),
				Vector2(0.024, 0.148), Vector2(0.022, 0.165), Vector2(0.030, 0.165),
				Vector2(0.030, 0.175), Vector2(0, 0.175)]
		4:  # labu segitiga (Erlenmeyer) terbuka, berongga, tanpa sumbat
			profile = [Vector2(0, 0), Vector2(0.075, 0), Vector2(0.085, 0.010), Vector2(0.083, 0.018),
				Vector2(0.024, 0.175), Vector2(0.022, 0.230), Vector2(0.030, 0.232), Vector2(0.030, 0.245),
				Vector2(0.025, 0.245),
				Vector2(0.018, 0.230), Vector2(0.018, 0.180), Vector2(0.079, 0.020),
				Vector2(0.070, 0.008), Vector2(0, 0.008)]

	var top: Vector2 = profile[profile.size() - 1]
	var fills := [0.095, 0.070, 0.085, 0.072, 0.065]

	match part:
		0:  # kaca (7 segmen: hemat ~30% tris, tetap halus dari jarak main)
			_add_lathe(st, pos, profile, 7)
		1:  # cairan (lebih kecil 6 mm dari dinding kaca)
			_add_lathe(st, pos, _liquid_profile(profile, fills[kind], 0.006), 7)
		_:  # gabus
			if kind == 4:
				return
			var cork_h := 0.035
			var cork_r := 0.024
			var cork_profile: Array = [
				Vector2(0, 0),
				Vector2(cork_r, 0),
				Vector2(cork_r * 0.88, cork_h),
				Vector2(0, cork_h),
			]
			_add_lathe(st, pos + Vector3(0, top.y - 0.012, 0), cork_profile, 6)
			
			
func _add_lathe(st: SurfaceTool, origin: Vector3, profile: Array, segments: int) -> void:
	# Memutar profil (radius, tinggi) mengelilingi sumbu Y. Profil harus dari bawah ke atas.
	var eps := 0.0001
	for j in range(profile.size() - 1):
		var p0: Vector2 = profile[j]
		var p1: Vector2 = profile[j + 1]
		# Normal keluar pada bidang (radius, tinggi)
		var nr := p1.y - p0.y
		var ny := -(p1.x - p0.x)
		for i in range(segments):
			var t0 := TAU * float(i) / float(segments)
			var t1 := TAU * float(i + 1) / float(segments)
			var tm := (t0 + t1) * 0.5
			var hint := Vector3(nr * cos(tm), ny, nr * sin(tm))
			var a0 := origin + Vector3(cos(t0) * p0.x, p0.y, sin(t0) * p0.x)
			var a1 := origin + Vector3(cos(t1) * p0.x, p0.y, sin(t1) * p0.x)
			var b0 := origin + Vector3(cos(t0) * p1.x, p1.y, sin(t0) * p1.x)
			var b1 := origin + Vector3(cos(t1) * p1.x, p1.y, sin(t1) * p1.x)
			if p1.x > eps:
				_add_tri_out(st, a0, b0, b1, hint)
			if p0.x > eps:
				_add_tri_out(st, a0, b1, a1, hint)


func _liquid_profile(profile: Array, fill_y: float, inset: float) -> Array:
	# Salin profil kaca, kecilkan radius, potong di tinggi isi, tutup dengan permukaan datar
	var out: Array = [Vector2(0, inset)]
	for j in range(1, profile.size()):
		var p0: Vector2 = profile[j - 1]
		var p1: Vector2 = profile[j]
		if p0.y >= fill_y:
			break
		var r1 := p1.x
		var y1 := p1.y
		var last := false
		if p1.y >= fill_y:
			var t := (fill_y - p0.y) / (p1.y - p0.y)
			r1 = lerpf(p0.x, p1.x, t)
			y1 = fill_y
			last = true
		out.append(Vector2(maxf(r1 - inset, 0.0), maxf(y1, inset)))
		if last:
			out.append(Vector2(0.0, fill_y))
			break
	return out


func _generate_bottles_mesh() -> ArrayMesh:
	# 3 surface: 0 = kaca, 1 = cairan, 2 = gabus
	var mesh := ArrayMesh.new()
	for part in range(3):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_vcount = 0          # indeks tiap surface mulai dari 0
		_build_potion_bottles(st, part)
		st.commit(mesh)
	return mesh


func _apply_bottle_materials(mesh: ArrayMesh) -> void:
	var glass := StandardMaterial3D.new()
	glass.resource_name = "potion_glass"
	glass.albedo_color = Color(1.0, 1.0, 1.0, 0.22)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 0.8

	var liquid := StandardMaterial3D.new()    # HARUS buram (tidak transparan)
	liquid.resource_name = "potion_liquid"
	liquid.albedo_color = Color(0.85, 0.20, 0.20)
	liquid.roughness = 0.25
	liquid.emission_enabled = true
	liquid.emission = Color(0.85, 0.20, 0.20)
	liquid.emission_energy_multiplier = 0.25

	var cork := StandardMaterial3D.new()
	cork.resource_name = "potion_cork"
	cork.albedo_color = Color(0.62, 0.45, 0.30)
	cork.roughness = 0.9

	mesh.surface_set_material(0, glass)
	mesh.surface_set_material(1, liquid)
	mesh.surface_set_material(2, cork)


func _build_cauldron(st: SurfaceTool) -> void:
	# Kuali polos di tengah rongga api, berdiri di alas perapian (y 0.22)
	_mat("metal")
	var origin := Vector3(1.85, 0.22, -1.15)

	# Profil (radius, tinggi) menelusuri: dasar luar -> dinding luar -> bibir -> dinding dalam -> dasar dalam
	var profile: Array = [
		Vector2(0.00, 0.07), Vector2(0.10, 0.07), Vector2(0.17, 0.10), Vector2(0.225, 0.17),
		Vector2(0.255, 0.26), Vector2(0.26, 0.33), Vector2(0.245, 0.40), Vector2(0.215, 0.445),
		Vector2(0.215, 0.46),                                   # leher
		Vector2(0.245, 0.47), Vector2(0.245, 0.505),            # bibir melebar keluar
		Vector2(0.195, 0.505),                                  # permukaan atas bibir
		Vector2(0.195, 0.47), Vector2(0.205, 0.43),             # dinding dalam turun
		Vector2(0.235, 0.34), Vector2(0.23, 0.26), Vector2(0.20, 0.18),
		Vector2(0.14, 0.13), Vector2(0.00, 0.13),               # dasar dalam
	]
	_add_lathe(st, origin, profile, 14)

	# 3 kaki pendek (sudut 90, 210, 330 derajat)
	var foot: Array = [Vector2(0, 0), Vector2(0.040, 0), Vector2(0.045, 0.03),
		Vector2(0.035, 0.105), Vector2(0, 0.105)]
	for deg in [90.0, 210.0, 330.0]:
		var a := deg_to_rad(deg)
		_add_lathe(st, origin + Vector3(cos(a) * 0.165, -0.001, sin(a) * 0.165), foot, 8)

func _add_tri_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	# Segitiga dengan urutan titik otomatis dibalik bila normalnya menghadap ke dalam
	var n := -((b - a).cross(c - b)).normalized()
	if n.dot(outward) < 0.0:
		n = -n
		var t := b
		b = c
		c = t
	_add_tri(st, a, b, c, n)

func _build_roof_gap_fill(st: SurfaceTool) -> void:
	# Menutup celah antara puncak tembok (y=2.8) dan sisi bawah atap.
	_mat("plaster")
	# Konstanta atap disalin dari _build_roof(); ubah juga di sini kalau atap diubah.
	var w := 6.0
	var wall_h := 2.8
	var z_back := -2.0
	var z_front := 1.8
	var y_ridge := 4.65
	var z_ridge := 0.15
	var y_eave := 3.0
	var z_back_eave := -2.45
	var y_porch_eave := 2.75
	var z_front_eave := 2.95

	# Tinggi garis tengah bidang atap tepat di atas tembok belakang & depan
	var y_back := y_eave + (y_ridge - y_eave) * (z_back - z_back_eave) / (z_ridge - z_back_eave)
	var y_front := y_porch_eave + (y_ridge - y_porch_eave) * (z_front_eave - z_front) / (z_front_eave - z_ridge)

	# Sedikit masuk ke bawah (overlap) supaya tidak ada retakan
	var y0 := wall_h - 0.05

	# Belakang: tembok naik sampai menembus bidang atap belakang
	var h_back := y_back - y0
	_add_box(st, Transform3D(Basis(), Vector3(0, y0 + h_back * 0.5, z_back)),
		Vector3(w + 0.28, h_back, 0.28))

	# Depan: dinding loteng di atas header teras sampai bidang atap depan
	var h_front := y_front - y0
	_add_box(st, Transform3D(Basis(), Vector3(0, y0 + h_front * 0.5, z_front)),
		Vector3(w + 0.4, h_front, 0.18))

	# Samping kiri & kanan: isi antara header (y=2.8) dan dasar gable (y=3.0)
	for x in [-w * 0.5, w * 0.5]:
		_add_box(st, Transform3D(Basis(), Vector3(x, (wall_h + y_eave) * 0.5, -0.1)),
			Vector3(0.24, y_eave - wall_h, 4.2))


func _build_interior_blockout(st: SurfaceTool) -> void:
	# --- KONTER DEPAN KIRI (badan + trim panel + alas + siku besi) ---
	_mat("furniture")
	_add_box(st, Transform3D(Basis(), Vector3(-1.8, 0.58, 1.15)), Vector3(2.2, 0.95, 0.65))
	_add_box(st, Transform3D(Basis(), Vector3(-1.8, 1.08, 1.15)), Vector3(2.35, 0.12, 0.8))
	# Alas plinth & rangka panel depan agar tidak polos
	_mat("structure")
	_add_box(st, Transform3D(Basis(), Vector3(-1.8, 0.12, 1.15)), Vector3(2.28, 0.10, 0.72))
	for px in [-2.84, -2.14, -1.46, -0.76]:
		_add_box(st, Transform3D(Basis(), Vector3(px, 0.58, 1.48)), Vector3(0.08, 0.86, 0.04))
	_add_box(st, Transform3D(Basis(), Vector3(-1.8, 0.97, 1.48)), Vector3(2.22, 0.07, 0.04))
	_add_box(st, Transform3D(Basis(), Vector3(-1.8, 0.20, 1.48)), Vector3(2.22, 0.07, 0.04))
	# Siku besi sudut di tepi papan atas konter
	_mat("metal")
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_add_box(st, Transform3D(Basis(), Vector3(-1.8 + sx * 1.16, 1.08, 1.15 + sz * 0.39)), Vector3(0.06, 0.13, 0.06))

	# ==========================================================================
	# FIREPLACE DENGAN CEKUKAN API SIMETRIS (SKALA KARAKTER GODOT ±1.8m)
	# Pusat sumbu: X = 1.85, Z = -1.35
	# Rongga api: lebar 0.90m (X 1.40..2.30), tinggi 0.80m (Y 0.22..1.02),
	#             dalam 0.60m (Z -1.45..-0.85)
	# ==========================================================================
	_mat("stone_solid")
	var fp_x := 1.85
	var fp_z := -1.35

	# 1. Alas / Hearth dasar api (Y: 0.08 s/d 0.22, sedikit menonjol ke depan)
	_add_box(st, Transform3D(Basis(), Vector3(fp_x, 0.15, fp_z + 0.05)), Vector3(1.72, 0.14, 1.10))

	# 2. Pilar kiri cekukan (X: 1.05 s/d 1.40, Y: 0.08 s/d 1.02)
	_add_box(st, Transform3D(Basis(), Vector3(fp_x - 0.625, 0.55, fp_z)), Vector3(0.35, 0.94, 1.00))

	# 3. Pilar kanan cekukan (X: 2.30 s/d 2.65, Y: 0.08 s/d 1.02) — simetris
	_add_box(st, Transform3D(Basis(), Vector3(fp_x + 0.625, 0.55, fp_z)), Vector3(0.35, 0.94, 1.00))

	# 4. Dinding belakang cekukan api (Z: -1.85 s/d -1.45, Y: 0.22 s/d 1.02)
	_add_box(st, Transform3D(Basis(), Vector3(fp_x, 0.62, -1.65)), Vector3(0.90, 0.80, 0.40))

	# 5. Lintel / mantel atas cekukan (Y: 1.02 s/d 1.30, menutup atas rongga)
	_add_box(st, Transform3D(Basis(), Vector3(fp_x, 1.16, fp_z)), Vector3(1.60, 0.28, 0.98))

	# 6. Lis mantel sedikit menonjol di depan (Y: 1.30 s/d 1.38)
	_mat("structure")
	_add_box(st, Transform3D(Basis(), Vector3(fp_x, 1.34, fp_z + 0.02)), Vector3(1.74, 0.08, 1.08))


func _build_counter_details(st: SurfaceTool) -> void:
	# Properti di atas meja konter (y = 1.14) mengikuti bentuk & skala aset dari Guild (_mk_reception)
	var y0 := 1.14

	# 1. NAMPAN KAYU DISPLAY SAMPEL RAMUAN (kiri meja, tempat 3 botol sampel)
	var tx := -2.51
	var tz := 1.16
	_mat("structure")
	_add_box(st, Transform3D(Basis(), Vector3(tx, y0 + 0.0125, tz)), Vector3(0.56, 0.025, 0.34))
	for sz: float in [-1.0, 1.0]:
		_add_box(st, Transform3D(Basis(), Vector3(tx, y0 + 0.032, tz + sz * 0.16)), Vector3(0.56, 0.024, 0.024))
	for sx: float in [-1.0, 1.0]:
		_add_box(st, Transform3D(Basis(), Vector3(tx + sx * 0.268, y0 + 0.032, tz)), Vector3(0.024, 0.024, 0.30))

	# 2. BUKU TERBUKA (persis _mk_reception Guild: 0.48 x 0.34)
	var bxf := Transform3D(Basis(Vector3.UP, deg_to_rad(4.0)), Vector3(-1.80, y0, 1.10))
	_mat("book_red")
	_add_box(st, bxf * Transform3D(Basis(), Vector3(0.0, 0.006, 0.0)), Vector3(0.48, 0.012, 0.34))
	_mat("paper")
	_add_box(st, bxf * Transform3D(Basis(), Vector3(-0.115, 0.024, 0.0)), Vector3(0.21, 0.024, 0.31))
	_add_box(st, bxf * Transform3D(Basis(), Vector3(0.115, 0.024, 0.0)), Vector3(0.21, 0.024, 0.31))

	# 3. BOTOL TINTA + PENA BULU (persis _mk_reception Guild)
	var ink_xf := Transform3D(Basis(Vector3.UP, deg_to_rad(-18.0)), Vector3(-1.44, y0, 1.06))
	_mat("metal")
	var ink_prof: Array = [
		Vector2(0.0, 0.0), Vector2(0.028, 0.0), Vector2(0.022, 0.06),
		Vector2(0.016, 0.06), Vector2(0.014, 0.08), Vector2(0.0, 0.08)
	]
	_add_lathe_xf(st, ink_xf, ink_prof, 8)
	_mat("paper")
	_add_beam(st, ink_xf * Vector3(0.0, 0.04, 0.0), ink_xf * Vector3(0.07, 0.22, -0.03), 0.010, 0.010, Vector3.BACK)
	_add_box(st, ink_xf * Transform3D(Basis(Vector3.BACK, deg_to_rad(-22.0)), Vector3(0.05, 0.17, -0.02)), Vector3(0.028, 0.10, 0.005))

	# 4. LONCENG KUNINGAN + STEMPEL KAYU + KANTONG KOIN / KARUNG KECIL (persis _mk_reception Guild)
	var bell_pos := Vector3(-1.14, y0, 1.24)
	_mat("gold")
	var bell_prof: Array = [
		Vector2(0.0, 0.0), Vector2(0.065, 0.0), Vector2(0.060, 0.015),
		Vector2(0.058, 0.015), Vector2(0.025, 0.065),
		Vector2(0.014, 0.065), Vector2(0.010, 0.082), Vector2(0.0, 0.082)
	]
	_add_lathe(st, bell_pos, bell_prof, 10)

	var stamp_pos := Vector3(-1.02, y0, 1.12)
	_mat("gold")
	_add_lathe(st, stamp_pos, [Vector2(0.0, 0.0), Vector2(0.026, 0.0), Vector2(0.024, 0.018), Vector2(0.0, 0.018)], 8)
	_mat("furniture")
	_add_lathe(st, stamp_pos, [Vector2(0.0, 0.018), Vector2(0.014, 0.018), Vector2(0.020, 0.085), Vector2(0.0, 0.085)], 8)

	var pouch_pos := Vector3(-1.32, y0, 1.34)
	_mat("sack")
	var pouch_prof: Array = [
		Vector2(0.0, 0.0), Vector2(0.055, 0.0), Vector2(0.026, 0.075),
		Vector2(0.020, 0.075), Vector2(0.032, 0.100), Vector2(0.0, 0.100)
	]
	_add_lathe(st, pouch_pos, pouch_prof, 8)

	# 5. 2 BUKU CATATAN BERTUMPUK (kanan meja, persis _mk_reception Guild)
	for bk: Array in [
		[Vector3(-0.84, y0, 1.04), -10.0, 0.24, 0.046, 0.18, "book_red"],
		[Vector3(-0.84, y0 + 0.046, 1.04), 8.0, 0.21, 0.042, 0.16, "structure"],
	]:
		var bk_pos: Vector3 = bk[0]
		var bk_ang: float = float(bk[1])
		var bw: float = float(bk[2])
		var bh: float = float(bk[3])
		var bd: float = float(bk[4])
		var bk_xf := Transform3D(Basis(Vector3.UP, deg_to_rad(bk_ang)), bk_pos)
		_mat(String(bk[5]))
		_add_box(st, bk_xf * Transform3D(Basis(), Vector3(0.0, bh * 0.5, 0.0)), Vector3(bw, bh, bd))
		_mat("paper")
		_add_box(st, bk_xf * Transform3D(Basis(), Vector3(0.008, bh * 0.5, 0.0)), Vector3(bw - 0.018, bh - 0.012, bd - 0.014))

	# 6. 2 GULUNGAN SCROLL RESEP (kanan depan meja, persis _mk_scroll Guild)
	var scroll_prof: Array = [Vector2(0.0, 0.0), Vector2(0.024, 0.0), Vector2(0.024, 0.24), Vector2(0.0, 0.24)]
	var band_prof: Array = [Vector2(0.023, 0.105), Vector2(0.027, 0.105), Vector2(0.027, 0.135), Vector2(0.023, 0.135)]
	for sc: Array in [
		[Vector3(-0.96, y0 + 0.024, 1.38), 16.0],
		[Vector3(-0.92, y0 + 0.024, 1.32), 24.0],
	]:
		var sc_pos: Vector3 = sc[0]
		var sc_deg: float = float(sc[1])
		var sxf := Transform3D(Basis(Vector3.UP, deg_to_rad(sc_deg)) * Basis(Vector3(0, 0, 1), -PI * 0.5), sc_pos)
		_mat("paper")
		_add_lathe_xf(st, sxf, scroll_prof, 8)
		_mat("book_red")
		_add_lathe_xf(st, sxf, band_prof, 8)


func _build_roof(st: SurfaceTool) -> void:
	var w := 6.0
	var roof_w := w + 1.0
	var y_eave := 3.0
	var y_ridge := 4.65
	var y_porch_eave := 2.75
	var z_back_eave := -2.45
	var z_ridge := 0.15
	var z_front_eave := 2.95

	# Gable kiri & kanan
	_mat("plaster")
	_add_gable_poly_x(st, -w * 0.5, 0.2,
		z_back_eave, y_eave + 0.05,
		z_ridge, y_ridge + 0.05,
		z_front_eave, y_porch_eave + 0.05,
		2.7)
	_add_gable_poly_x(st, w * 0.5, 0.2,
		z_back_eave, y_eave + 0.05,
		z_ridge, y_ridge + 0.05,
		z_front_eave, y_porch_eave + 0.05,
		2.7)

	# Rangka truss gable kiri & kanan
	_mat("structure")
	for x in [-w * 0.5, w * 0.5]:
		var sx: float = x + (0.14 if x > 0 else -0.14)
		_add_box(st, Transform3D(Basis(), Vector3(sx, y_eave, z_ridge)), Vector3(0.12, 0.18, 3.2))
		_add_box(st, Transform3D(Basis(), Vector3(sx, (y_eave + y_ridge) * 0.5, z_ridge)), Vector3(0.12, y_ridge - y_eave, 0.18))

	# Bidang atap belakang & depan
	_mat("roof")
	_add_roof_slab(st, 0.0, roof_w, y_ridge, z_ridge, y_eave, z_back_eave, 0.16)
	_add_roof_slab(st, 0.0, roof_w, y_ridge, z_ridge, y_porch_eave, z_front_eave, 0.16)

	# Balok pucuk atap: 1 balok tunggal, ramping, tidak bertingkat
	_mat("structure")
	_add_box(st, Transform3D(Basis(), Vector3(0, y_ridge + 0.12, z_ridge)),
		Vector3(roof_w + 0.18, 0.14, 0.26))

	# Lis atap bawah (fascia)
	_add_box(st, Transform3D(Basis(), Vector3(0, y_porch_eave - 0.06, z_front_eave)), Vector3(roof_w, 0.18, 0.12))
	_add_box(st, Transform3D(Basis(), Vector3(0, y_eave - 0.06, z_back_eave)), Vector3(roof_w, 0.18, 0.12))


func _build_chimney_and_sign(st: SurfaceTool) -> void:
	_mat("stone_solid")
	var ch_x := 1.85
	var ch_z := -1.35

	# 1. Dada cerobong bawah (Y 1.38 s/d 2.80)
	_add_box(st, Transform3D(Basis(), Vector3(ch_x, 2.09, ch_z)), Vector3(1.15, 1.42, 0.80))

	# 2. Leher cerobong menembus atap (Y 2.80 s/d 4.20)
	_add_box(st, Transform3D(Basis(), Vector3(ch_x, 3.50, ch_z)), Vector3(0.85, 1.40, 0.85))

	# 3. Badan atas cerobong di atas atap (Y 4.20 s/d 5.15)
	_add_box(st, Transform3D(Basis(), Vector3(ch_x, 4.675, ch_z)), Vector3(0.78, 0.95, 0.78))

	# 4. Kepala / bibir cerobong (Y 5.15 s/d 5.37)
	_add_box(st, Transform3D(Basis(), Vector3(ch_x, 5.26, ch_z)), Vector3(0.96, 0.22, 0.96))


func _build_barrel(st: SurfaceTool) -> void:
	# Digeser maju 27 cm keluar dari dinding kanan (-X)
	_mat("furniture")
	var origin := Vector3(2.52, 0.08, 0.60)

	# Profil: dasar -> dinding luar (perut gembung) -> bibir tutup -> kepala tutup yang sedikit masuk
	var profile: Array = [
		Vector2(0.00, 0.00), Vector2(0.28, 0.00), Vector2(0.305, 0.03), Vector2(0.335, 0.14),
		Vector2(0.352, 0.30), Vector2(0.358, 0.425), Vector2(0.352, 0.55), Vector2(0.335, 0.71),
		Vector2(0.305, 0.82), Vector2(0.30, 0.85),
		Vector2(0.285, 0.85),                                    # permukaan atas bibir
		Vector2(0.285, 0.83),                                    # tutup agak masuk 2 cm
		Vector2(0.00, 0.83),                                     # kepala tutup rata
	]
	_add_lathe(st, origin, profile, 16)

	# Dua cincin besi (sedikit menonjol dari kayu)
	_mat("metal")
	for by in [0.18, 0.67]:
		var band: Array = [Vector2(0.333, by - 0.035), Vector2(0.351, by - 0.035),
			Vector2(0.351, by + 0.035), Vector2(0.333, by + 0.035)]
		_add_lathe(st, origin, band, 16)


func _build_barrel_tools(st: SurfaceTool, origin: Vector3) -> void:
	var floor_y := 0.06    # dasar dalam barrel

	# Sendok panjang (mangkuk gepeng), miring ke arah ruangan
	_add_utensil(st, Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(8.0)),
		origin + Vector3(-0.08, floor_y, 0.05)), 1.0, Vector3(0.11, 0.16, 0.035))

	# Gayung (mangkuk bulat), miring ke arah dinding
	_add_utensil(st, Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-10.0)),
		origin + Vector3(0.10, floor_y, -0.05)), 0.95, Vector3(0.12, 0.12, 0.12))

	# Batang kaca (tanpa mangkuk)
	_add_utensil(st, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(6.0)),
		origin + Vector3(-0.12, floor_y, -0.10)), 0.85, Vector3.ZERO)

	# Corong tergantung di sisi ruangan (mulut bersandar di bibir barrel)
	var funnel: Array = [Vector2(0, 0), Vector2(0.012, 0), Vector2(0.012, 0.055),
		Vector2(0.050, 0.115), Vector2(0.050, 0.125), Vector2(0.045, 0.125),
		Vector2(0.009, 0.07), Vector2(0, 0.07)]
	var fxf := Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-18.0)),
		origin + Vector3(-0.36, 0.70, 0.0))
	_add_lathe_xf(st, fxf, funnel, 10)
	
func _build_herb_sack(st: SurfaceTool) -> void:
	# Karung goni menyandar di sisi +Z barrel (miring 9 derajat ke arah barrel)
	_mat("sack")
	var base := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-9.0)), Vector3(2.52, 0.108, 1.24))

	# Badan karung: dasar -> perut -> leher mengerut -> mulut melebar -> dinding dalam
	var profile: Array = [
		Vector2(0.00, 0.00), Vector2(0.19, 0.00), Vector2(0.25, 0.04), Vector2(0.268, 0.12),
		Vector2(0.258, 0.22), Vector2(0.225, 0.31), Vector2(0.18, 0.37), Vector2(0.145, 0.41),
		Vector2(0.165, 0.45), Vector2(0.205, 0.51), Vector2(0.215, 0.54),
		Vector2(0.185, 0.54),                                    # tepi atas mulut
		Vector2(0.17, 0.52), Vector2(0.14, 0.46), Vector2(0.12, 0.41),
		Vector2(0.00, 0.41),                                     # dasar dalam (tempat herbal)
	]
	_add_lathe_xf(st, base, profile, 12)

	# Tali di leher karung
	_mat("furniture")
	var rope: Array = [Vector2(0.13, 0.389), Vector2(0.152, 0.389), Vector2(0.1633, 0.3937),
		Vector2(0.168, 0.405), Vector2(0.1633, 0.4163), Vector2(0.152, 0.421), Vector2(0.13, 0.421)]
	_add_lathe_xf(st, base, rope, 12)

	# Simpul, ujung tali, dan label (di sisi yang menghadap ruangan, -X)
	_add_box(st, base * Transform3D(Basis(), Vector3(-0.165, 0.405, 0.0)), Vector3(0.05, 0.04, 0.04))
	_add_box(st, base * Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-40.0)), Vector3(-0.197, 0.37, 0.0)),
		Vector3(0.012, 0.10, 0.012))
	_mat("paper")
	_add_box(st, base * Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-20.0)), Vector3(-0.245, 0.28, 0.0)),
		Vector3(0.012, 0.10, 0.065))

	# Herbal yang menyembul dari mulut karung (dasar di y 0.40 lokal)
	_mat("herb")
	_add_sprig(st, base * Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(18.0)), Vector3(-0.05, 0.40, 0.02)),
		0.26, 5, 0.35, 0.10, 0.07)    # mint: daun lebar
	_add_sprig(st, base * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(8.0)), Vector3(0.0, 0.40, -0.05)),
		0.28, 6, 0.30, 0.05, 0.015)   # rosemary: daun jarum
	_add_sprig(st, base * Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-12.0)), Vector3(0.05, 0.40, 0.03)),
		0.34, 4, 0.62, 0.06, 0.03)    # lavender: kuncup bertumpuk

	# Akar bercabang
	_mat("furniture")
	var root_xf := base * Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-28.0)), Vector3(0.09, 0.40, -0.03))
	var root: Array = [Vector2(0, 0), Vector2(0.03, 0), Vector2(0.034, 0.06), Vector2(0.022, 0.16),
		Vector2(0.01, 0.26), Vector2(0, 0.30)]
	_add_lathe_xf(st, root_xf, root, 8)
	var twig: Array = [Vector2(0, 0), Vector2(0.008, 0), Vector2(0, 0.09)]
	for sgn in [-1.0, 1.0]:
		_add_lathe_xf(st, root_xf * Transform3D(Basis(Vector3(0, 0, 1), sgn * deg_to_rad(35.0)),
			Vector3(0, 0.19, 0)), twig, 6)


func _add_sprig(st: SurfaceTool, xf: Transform3D, length: float, leaf_n: int, t0: float, leaf_len: float, leaf_w: float) -> void:
	# Batang tipis + daun/kuncup elipsoid gepeng bergantian kiri-kanan, mulai dari t0 (0..1) batang
	var stem: Array = [Vector2(0, 0), Vector2(0.008, 0), Vector2(0.005, length), Vector2(0, length)]
	_add_lathe_xf(st, xf, stem, 6)
	for i in range(leaf_n):
		var t := t0 + (1.0 - t0) * float(i) / float(maxi(leaf_n - 1, 1))
		var side := 1.0 if i % 2 == 0 else -1.0
		var rot := Basis(Vector3.UP, float(i) * 1.9) * Basis(Vector3(0, 0, 1), side * deg_to_rad(50.0))
		var leaf_xf := xf * Transform3D(rot * Basis().scaled(Vector3(leaf_w, leaf_len, leaf_w * 0.3)),
			Vector3(0, length * t, 0))
		_add_lathe_xf(st, leaf_xf, _ellipsoid_profile(5), 6)

# ==============================================================================
# HELPER GEOMETRI (Tanpa Vertex Color, CW Winding Godot)
# ==============================================================================

func _add_box(st: SurfaceTool, xform: Transform3D, size: Vector3) -> void:
	var h := size * 0.5
	var basis := xform.basis
	var origin := xform.origin

	var faces := [
		[Vector3(0, 0, 1),  Vector3(1, 0, 0),  Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(1, 0, 0),  Vector3(0, 0, -1), Vector3(0, 1, 0)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1),  Vector3(0, 1, 0)],
		[Vector3(0, 1, 0),  Vector3(1, 0, 0),  Vector3(0, 0, -1)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0),  Vector3(0, 0, 1)],
	]

	for f in faces:
		var n_l: Vector3 = f[0]
		var u_l: Vector3 = f[1]
		var v_l: Vector3 = f[2]

		var hn: float = absf(n_l.dot(h))
		var hu: float = absf(u_l.dot(h))
		var hv: float = absf(v_l.dot(h))

		var n_w := (basis * n_l).normalized()
		var u_w := (basis * u_l).normalized()
		var v_w := (basis * v_l).normalized()
		var c_w := origin + basis * (n_l * hn)

		var p0 := c_w - u_w * hu - v_w * hv
		var p1 := c_w - u_w * hu + v_w * hv
		var p2 := c_w + u_w * hu + v_w * hv
		var p3 := c_w + u_w * hu - v_w * hv

		var dst: SurfaceTool = (_m_st[_cur_mat] as SurfaceTool) if _use_multi else st
		var vc: int = int(_m_vc[_cur_mat]) if _use_multi else _vcount

		dst.set_normal(n_w); dst.set_uv(_uv(p0, n_w)); dst.add_vertex(p0)
		dst.set_normal(n_w); dst.set_uv(_uv(p1, n_w)); dst.add_vertex(p1)
		dst.set_normal(n_w); dst.set_uv(_uv(p2, n_w)); dst.add_vertex(p2)
		dst.set_normal(n_w); dst.set_uv(_uv(p3, n_w)); dst.add_vertex(p3)

		dst.add_index(vc + 0)
		dst.add_index(vc + 1)
		dst.add_index(vc + 2)
		dst.add_index(vc + 0)
		dst.add_index(vc + 2)
		dst.add_index(vc + 3)
		if _use_multi:
			_m_vc[_cur_mat] = vc + 4
		else:
			_vcount = vc + 4


func _add_roof_slab(st: SurfaceTool, x_center: float, width_x: float, y_top: float, z_top: float, y_bottom: float, z_bottom: float, thickness: float) -> void:
	var p_top := Vector3(x_center, y_top, z_top)
	var p_bot := Vector3(x_center, y_bottom, z_bottom)
	var dir := p_bot - p_top
	var length := dir.length()
	var z_axis := dir.normalized()
	var x_axis := Vector3.RIGHT
	var y_axis := z_axis.cross(x_axis).normalized()
	if y_axis.y < 0.0:
		y_axis = -y_axis
		z_axis = -z_axis
	var basis := Basis(x_axis, y_axis, z_axis)
	var center := (p_top + p_bot) * 0.5
	_add_box(st, Transform3D(basis, center), Vector3(width_x, thickness, length))


func _add_gable_triangle_x(st: SurfaceTool, x_center: float, thickness_x: float, z_center: float, half_depth_back: float, half_depth_front: float, y_base: float, y_peak: float) -> void:
	var hx := thickness_x * 0.5
	var q_r := Vector3(x_center + hx, y_base, z_center)
	var q_f_r := Vector3(x_center + hx, y_base, z_center + half_depth_front)
	var q_b_r := Vector3(x_center + hx, y_base, z_center - half_depth_back)
	var q_pk_r := Vector3(x_center + hx, y_peak, z_center)

	var q_l := Vector3(x_center - hx, y_base, z_center)
	var q_f_l := Vector3(x_center - hx, y_base, z_center + half_depth_front)
	var q_b_l := Vector3(x_center - hx, y_base, z_center - half_depth_back)
	var q_pk_l := Vector3(x_center - hx, y_peak, z_center)

	# Sisi +X
	_add_tri(st, q_r, q_f_r, q_pk_r, Vector3.RIGHT)
	_add_tri(st, q_r, q_pk_r, q_b_r, Vector3.RIGHT)
	# Sisi -X
	_add_tri(st, q_l, q_pk_l, q_f_l, Vector3.LEFT)
	_add_tri(st, q_l, q_b_l, q_pk_l, Vector3.LEFT)
	# Sisi miring depan
	var n_front := Vector3(0, half_depth_front, y_peak - y_base).normalized()
	_add_tri(st, q_f_l, q_pk_l, q_pk_r, n_front)
	_add_tri(st, q_f_l, q_pk_r, q_f_r, n_front)
	# Sisi miring belakang
	var n_back := Vector3(0, half_depth_back, -(y_peak - y_base)).normalized()
	_add_tri(st, q_b_l, q_b_r, q_pk_r, n_back)
	_add_tri(st, q_b_l, q_pk_r, q_pk_l, n_back)
	# Alas (menghadap bawah) supaya tidak tembus dari bawah
	_add_tri(st, q_b_l, q_f_l, q_f_r, Vector3.DOWN)
	_add_tri(st, q_b_l, q_f_r, q_b_r, Vector3.DOWN)


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	var dst: SurfaceTool = (_m_st[_cur_mat] as SurfaceTool) if _use_multi else st
	var vc: int = int(_m_vc[_cur_mat]) if _use_multi else _vcount

	dst.set_normal(normal); dst.set_uv(_uv(a, normal)); dst.add_vertex(a)
	dst.set_normal(normal); dst.set_uv(_uv(b, normal)); dst.add_vertex(b)
	dst.set_normal(normal); dst.set_uv(_uv(c, normal)); dst.add_vertex(c)

	dst.add_index(vc + 0)
	dst.add_index(vc + 1)
	dst.add_index(vc + 2)
	if _use_multi:
		_m_vc[_cur_mat] = vc + 3
	else:
		_vcount = vc + 3
	
	
func _v(x: float, p: Vector2) -> Vector3:
	return Vector3(x, p.y, p.x)   # p = (z, y)


func _add_quad_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
	# Quad satu sisi; urutan titik otomatis dibalik bila normalnya menghadap ke dalam
	var n := -((b - a).cross(c - b)).normalized()
	if n.dot(outward) < 0.0:
		n = -n
		var t := a
		a = d
		d = t
		t = b
		b = c
		c = t
	_add_tri(st, a, b, c, n)
	_add_tri(st, a, c, d, n)


func _add_roof_profile(st: SurfaceTool, x_half: float, z_b: float, y_b: float, z_r: float, y_r: float, z_f: float, y_f: float, tv: float) -> void:
	# y_b / y_r / y_f = tinggi permukaan ATAS di tepi belakang / puncak / tepi depan
	# tv = tebal vertikal atap. Tepi dipotong tegak (fascia), puncak runcing tanpa balok.
	var tb := Vector2(z_b, y_b)
	var tr := Vector2(z_r, y_r)
	var tf := Vector2(z_f, y_f)
	var bb := Vector2(z_b, y_b - tv)
	var br := Vector2(z_r, y_r - tv)
	var bf := Vector2(z_f, y_f - tv)
	var a := -x_half
	var b := x_half

	# Permukaan atas
	_add_quad_out(st, _v(a, tb), _v(a, tr), _v(b, tr), _v(b, tb), Vector3(0, 1, -0.6))
	_add_quad_out(st, _v(a, tr), _v(a, tf), _v(b, tf), _v(b, tr), Vector3(0, 1, 0.6))
	# Permukaan bawah
	_add_quad_out(st, _v(a, bb), _v(a, br), _v(b, br), _v(b, bb), Vector3(0, -1, 0.6))
	_add_quad_out(st, _v(a, br), _v(a, bf), _v(b, bf), _v(b, br), Vector3(0, -1, -0.6))
	# Fascia belakang & depan
	_add_quad_out(st, _v(a, bb), _v(a, tb), _v(b, tb), _v(b, bb), Vector3(0, 0, -1))
	_add_quad_out(st, _v(a, bf), _v(a, tf), _v(b, tf), _v(b, bf), Vector3(0, 0, 1))
	# Penutup ujung kiri & kanan
	for x in [a, b]:
		var sx: float = signf(x)
		_add_quad_out(st, _v(x, bb), _v(x, br), _v(x, tr), _v(x, tb), Vector3(sx, 0, 0))
		_add_quad_out(st, _v(x, br), _v(x, bf), _v(x, tf), _v(x, tr), Vector3(sx, 0, 0))


func _add_lathe_xf(st: SurfaceTool, xf: Transform3D, profile: Array, segments: int) -> void:
	# Seperti _add_lathe, tapi bisa dimiringkan/diskalakan lewat Transform3D
	var eps := 0.0001
	for j in range(profile.size() - 1):
		var p0: Vector2 = profile[j]
		var p1: Vector2 = profile[j + 1]
		var nr := p1.y - p0.y
		var ny := -(p1.x - p0.x)
		for i in range(segments):
			var t0 := TAU * float(i) / float(segments)
			var t1 := TAU * float(i + 1) / float(segments)
			var tm := (t0 + t1) * 0.5
			var hint := xf.basis * Vector3(nr * cos(tm), ny, nr * sin(tm))
			var a0 := xf * Vector3(cos(t0) * p0.x, p0.y, sin(t0) * p0.x)
			var a1 := xf * Vector3(cos(t1) * p0.x, p0.y, sin(t1) * p0.x)
			var b0 := xf * Vector3(cos(t0) * p1.x, p1.y, sin(t0) * p1.x)
			var b1 := xf * Vector3(cos(t1) * p1.x, p1.y, sin(t1) * p1.x)
			if p1.x > eps:
				_add_tri_out(st, a0, b0, b1, hint)
			if p0.x > eps:
				_add_tri_out(st, a0, b1, a1, hint)


func _ellipsoid_profile(steps: int) -> Array:
	# Elipsoid satuan: diameter 1, panjang 1 sepanjang sumbu Y (y 0..1). Skalakan lewat Basis.
	var out: Array = []
	for k in range(steps + 1):
		var a := PI * float(k) / float(steps)
		out.append(Vector2(0.5 * sin(a), 0.5 - 0.5 * cos(a)))
	return out


func _add_utensil(st: SurfaceTool, xf: Transform3D, length: float, bowl_scale: Vector3) -> void:
	# Gagang tipis + (opsional) mangkuk elipsoid di ujung atas. bowl_scale = ZERO -> tanpa mangkuk
	var handle: Array = [Vector2(0, 0), Vector2(0.011, 0), Vector2(0.008, length), Vector2(0, length)]
	_add_lathe_xf(st, xf, handle, 6)
	if bowl_scale != Vector3.ZERO:
		var bowl_xf := xf * Transform3D(Basis().scaled(bowl_scale), Vector3(0, length - 0.01, 0))
		_add_lathe_xf(st, bowl_xf, _ellipsoid_profile(6), 10)
		
		
func _add_gable_poly_x(st: SurfaceTool, x_center: float, thickness_x: float,
		z_back: float, y_back_top: float,
		z_ridge: float, y_peak: float,
		z_front: float, y_front_top: float,
		y_base: float) -> void:
	var hx := thickness_x * 0.5

	var zy := [
		Vector2(z_back, y_base),
		Vector2(z_front, y_base),
		Vector2(z_front, y_front_top),
		Vector2(z_ridge, y_peak),
		Vector2(z_back, y_back_top),
	]

	# Sisi +X
	var xr := x_center + hx
	var p_r := []
	for v in zy:
		p_r.append(Vector3(xr, v.y, v.x))
	_add_tri(st, p_r[0], p_r[1], p_r[2], Vector3.RIGHT)
	_add_tri(st, p_r[0], p_r[2], p_r[3], Vector3.RIGHT)
	_add_tri(st, p_r[0], p_r[3], p_r[4], Vector3.RIGHT)

	# Sisi -X
	var xl := x_center - hx
	var p_l := []
	for v in zy:
		p_l.append(Vector3(xl, v.y, v.x))
	_add_tri(st, p_l[0], p_l[2], p_l[1], Vector3.LEFT)
	_add_tri(st, p_l[0], p_l[3], p_l[2], Vector3.LEFT)
	_add_tri(st, p_l[0], p_l[4], p_l[3], Vector3.LEFT)

	# Sisi miring atap belakang
	var n_back := Vector3(0, absf(z_ridge - z_back), -(y_back_top - y_peak)).normalized()
	_add_tri(st, p_l[4], p_r[4], p_r[3], n_back)
	_add_tri(st, p_l[4], p_r[3], p_l[3], n_back)

	# Sisi miring atap depan
	var n_front := Vector3(0, absf(z_front - z_ridge), (y_front_top - y_peak)).normalized()
	_add_tri(st, p_l[3], p_r[3], p_r[2], n_front)
	_add_tri(st, p_l[3], p_r[2], p_l[2], n_front)


# ==============================================================================
# DETAIL EKSTERIOR (tempel di bawah fungsi terakhir)
# ==============================================================================

func _build_stone_curb(st: SurfaceTool) -> void:
	# Kerb batu satu per satu mengelilingi plot (batu utuh halus agar tidak dobel garis nat)
	_mat("stone_solid")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for side: float in [-1.0, 1.0]:
		_add_stone_row(st, rng, true, side * 3.1, -4.31, 4.31)    # depan & belakang
		_add_stone_row(st, rng, false, side * 4.1, -2.89, 2.89)   # kiri & kanan


func _add_stone_row(st: SurfaceTool, rng: RandomNumberGenerator, along_x: bool, fixed: float, from: float, to: float) -> void:
	var count := maxi(int(round((to - from) / 0.52)), 1)
	var step := (to - from) / count
	for i in range(count):
		var c := from + step * (i + 0.5)
		var top := 0.05 + rng.randf_range(-0.015, 0.02)
		var length := step - 0.035
		var width := 0.42 + rng.randf_range(-0.02, 0.02)
		var pos := Vector3(c, 0, fixed) if along_x else Vector3(fixed, 0, c)
		var body := Vector3(length, top + 0.27, width) if along_x else Vector3(width, top + 0.27, length)
		_add_box(st, Transform3D(Basis(), pos + Vector3(0, (top - 0.33) * 0.5, 0)), body)
		# Lapisan atas lebih kecil supaya tepi batu tampak tumpul
		_add_box(st, Transform3D(Basis(), pos + Vector3(0, top, 0)), body * Vector3(0.86, 0.0, 0.86) + Vector3(0, 0.035, 0))


func _build_roof_shingles(st: SurfaceTool) -> void:
	# Sirap datar 3D dipangkas (diganti tekstur & normal map sirap di bidang atap) demi performa low-end.
	# Tetap pertahankan lis miring (bargeboard) & ujung balok gording 3D untuk siluet atap!
	var ridge := Vector3(0, 4.65, 0.15)
	_mat("structure")
	for eave: Vector3 in [Vector3(0, 3.0, -2.45), Vector3(0, 2.75, 2.95)]:
		var down := (eave - ridge).normalized()
		var n := down.cross(Vector3.RIGHT).normalized()
		if n.y < 0.0:
			n = -n
		for sx: float in [-3.55, 3.55]:
			var a := Vector3(sx, ridge.y, ridge.z) + n * 0.03
			var b := Vector3(sx, eave.y, eave.z) + n * 0.03
			_add_beam(st, a, b, 0.24, 0.12, Vector3.RIGHT)

	# Ujung balok gording yang menonjol (puncak & dua lisplang)
	for sx: float in [-3.66, 3.66]:
		for p: Vector2 in [Vector2(0.15, 4.56), Vector2(-2.30, 2.96), Vector2(2.78, 2.72)]:
			_add_box(st, Transform3D(Basis(), Vector3(sx, p.y, p.x)), Vector3(0.12, 0.2, 0.2))


func _build_chimney_stones(st: SurfaceTool) -> void:
	# Susunan batu di bagian cerobong yang tampak di atas atap
	_mat("stone_solid")
	var rng := RandomNumberGenerator.new()
	rng.seed = 37
	var center := Vector3(1.85, 0, -1.35)
	var y := 3.45
	var row := 0
	while y < 5.14:
		var h := minf(0.17, 5.15 - y)
		var half := 0.425 if y + h * 0.5 < 4.2 else 0.39
		for face in range(4):
			var rot := Basis(Vector3.UP, face * PI * 0.5)
			var u := -half
			var first := true
			while u < half - 0.01:
				var bw := rng.randf_range(0.18, 0.30)
				if first and row % 2 == 1:
					bw *= 0.55
				first = false
				if half - (u + bw) < 0.09:
					bw = half - u
				var depth := rng.randf_range(0.05, 0.075)
				_add_box(st, Transform3D(rot, center + rot * Vector3(u + bw * 0.5, y + h * 0.5, half)),
					Vector3(bw - 0.022, h - 0.022, depth))
				u += bw
		y += h
		row += 1

	# Balok batu di kepala cerobong, tengahnya berlubang
	for face in range(4):
		var rot := Basis(Vector3.UP, face * PI * 0.5)
		for i: float in [-1.0, 1.0]:
			_add_box(st, Transform3D(rot, center + rot * Vector3(i * 0.245 - 0.12, 5.26, 0.47)),
				Vector3(0.46, 0.21, 0.09))
		_add_box(st, Transform3D(rot, center + rot * Vector3(-0.08, 5.42, 0.32)), Vector3(0.60, 0.11, 0.18))


func _build_wall_detail(st: SurfaceTool) -> void:
	# Rangka kayu 3D (tiang, rel, lengkungan, kusen, & ujung kasau) dipertahankan;
	# papan dinding datar (_add_planks) dipangkas agar ringan untuk low-end.
	_mat("structure")
	# --- BELAKANG (menghadap -Z) ---
	var back := Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -2.1))
	for bay: Vector2 in [Vector2(-2.86, -1.08), Vector2(-0.92, 0.92), Vector2(1.08, 2.86)]:
		# Penyangga lengkung di kedua sisi tiap bidang
		for side: float in [1.0, -1.0]:
			var x_post := bay.x if side > 0.0 else bay.y
			var pts := [Vector2(0.0, 1.90), Vector2(0.07, 2.17), Vector2(0.25, 2.39), Vector2(0.56, 2.57)]
			for k in range(pts.size() - 1):
				var p: Vector2 = pts[k]
				var q: Vector2 = pts[k + 1]
				_add_beam(st, back * Vector3(x_post + side * p.x, p.y, 0.035),
					back * Vector3(x_post + side * q.x, q.y, 0.035), 0.11, 0.07, Vector3.BACK)
	for px: float in [-1.0, 1.0]:
		_add_box(st, back * Transform3D(Basis(), Vector3(px, 1.28, 0.035)), Vector3(0.16, 2.56, 0.09))
	_add_box(st, back * Transform3D(Basis(), Vector3(0, 0.85, 0.035)), Vector3(5.72, 0.14, 0.08))

	# --- KIRI (menghadap -X), rangka kayu ---
	var left := Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-3.1, 0, 0))
	_add_box(st, left * Transform3D(Basis(), Vector3(-0.1, 1.28, 0.035)), Vector3(0.16, 2.56, 0.09))
	_add_box(st, left * Transform3D(Basis(), Vector3(-0.1, 0.85, 0.035)), Vector3(3.52, 0.14, 0.08))

	# --- KANAN (menghadap +X), rangka kayu & kusen jendela ---
	var right := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.1, 0, 0))
	for u: float in [-0.56, 0.96]:
		_add_box(st, right * Transform3D(Basis(), Vector3(u, 1.28, 0.04)), Vector3(0.15, 2.56, 0.1))
	_add_box(st, right * Transform3D(Basis(), Vector3(0.1, 0.85, 0.035)), Vector3(3.52, 0.14, 0.08))
	_add_box(st, right * Transform3D(Basis(), Vector3(0.2, 2.34, 0.07)), Vector3(1.84, 0.13, 0.14))
	_add_box(st, right * Transform3D(Basis(), Vector3(0.2, 1.07, 0.07)), Vector3(1.76, 0.13, 0.16))

	# Ujung kasau di bawah atap depan & belakang
	for i in range(7):
		var x := -2.4 + i * 0.8
		_add_box(st, Transform3D(Basis(), Vector3(x, 2.73, -2.23)), Vector3(0.14, 0.13, 0.22))
		_add_box(st, Transform3D(Basis(), Vector3(x, 2.54, 2.84)), Vector3(0.14, 0.13, 0.16))


func _build_gable_detail(st: SurfaceTool) -> void:
	# Segitiga atap samping: rangka balok dasar, tiang tengah, & 2 skor miring (papan datar dipangkas)
	_mat("structure")
	for s: float in [-1.0, 1.0]:
		var x := s * 3.16
		_add_box(st, Transform3D(Basis(), Vector3(x, 2.91, 0.12)), Vector3(0.12, 0.2, 4.64))
		_add_box(st, Transform3D(Basis(), Vector3(x, 3.76, 0.15)), Vector3(0.11, 1.52, 0.17))
		for dz: float in [-1.0, 1.0]:
			_add_beam(st, Vector3(x, 3.02, 0.15 + dz * 0.14), Vector3(x, 3.80, 0.15 + dz * 1.02),
				0.13, 0.09, Vector3.RIGHT)


func _add_beam(st: SurfaceTool, a: Vector3, b: Vector3, width: float, depth: float, normal: Vector3) -> void:
	# Balok miring dari titik a ke b; normal = arah tebal (tegak lurus bidang tembok)
	var y_axis := (b - a).normalized()
	var x_axis := y_axis.cross(normal).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	_add_box(st, Transform3D(Basis(x_axis, y_axis, z_axis), (a + b) * 0.5),
		Vector3(width, a.distance_to(b) + 0.03, depth))
		
func _build_fireplace_stones(st: SurfaceTool) -> void:
	# Batu pada perapian (ukuran mengikuti _build_interior_blockout & cerobong)
	_mat("stone_solid")
	var rng := RandomNumberGenerator.new()
	rng.seed = 51
	var x := 1.85
	var front := Basis()
	var right := Basis(Vector3.UP, PI * 0.5)     # menghadap +X
	var left := Basis(Vector3.UP, -PI * 0.5)     # menghadap -X

	# Alas api: satu baris di sisi depan
	_add_stone_face(st, rng, Transform3D(front, Vector3(x, 0, -0.75)), 1.72, 0.08, 0.22, 0.14)

	# Dua pilar: depan, sisi luar, dan sisi dalam rongga api
	for s: float in [-1.0, 1.0]:
		var outer := right if s > 0.0 else left
		var inner := left if s > 0.0 else right
		_add_stone_face(st, rng, Transform3D(front, Vector3(x + s * 0.625, 0, -0.85)), 0.35, 0.22, 1.02, 0.16)
		_add_stone_face(st, rng, Transform3D(outer, Vector3(x + s * 0.80, 0, -1.35)), 1.00, 0.22, 1.02, 0.16)
		_add_stone_face(st, rng, Transform3D(inner, Vector3(x + s * 0.45, 0, -1.15)), 0.58, 0.22, 1.02, 0.16, 0.025)

	# Dinding belakang rongga api
	_add_stone_face(st, rng, Transform3D(front, Vector3(x, 0, -1.45)), 0.86, 0.22, 1.02, 0.13, 0.025)

	# Lengkungan: isi sudut atas rongga lalu susun batu busur
	var cy := 0.70
	var rx := 0.45
	var ry := 0.29
	for i in range(12):
		var u := -rx + (i + 0.5) * (rx * 2.0 / 12.0)
		var arc_y := cy + ry * sqrt(maxf(1.0 - pow(u / rx, 2.0), 0.0))
		_add_box(st, Transform3D(front, Vector3(x + u, (arc_y + 1.03) * 0.5, -0.885)),
			Vector3(rx * 2.0 / 12.0, 1.03 - arc_y, 0.07))
	var n := 9
	for i in range(n):
		var a0 := PI * float(i) / n
		var a1 := PI * float(i + 1) / n
		var p := Vector2(cos(a0) * (rx + 0.04), cy + sin(a0) * (ry + 0.04))
		var q := Vector2(cos(a1) * (rx + 0.04), cy + sin(a1) * (ry + 0.04))
		var d := q - p
		var basis := Basis(Vector3(0, 0, 1), d.angle())
		_add_box(st, Transform3D(basis, Vector3(x + (p.x + q.x) * 0.5, (p.y + q.y) * 0.5, -0.83)),
			Vector3(d.length() - 0.018, 0.11, 0.08))

	# Balok atas rongga (di atas lengkungan) dan sisinya
	_add_stone_face(st, rng, Transform3D(front, Vector3(x, 0, -0.86)), 1.60, 1.09, 1.30, 0.21)
	_add_stone_face(st, rng, Transform3D(right, Vector3(x + 0.80, 0, -1.35)), 0.98, 1.02, 1.30, 0.14)
	_add_stone_face(st, rng, Transform3D(left, Vector3(x - 0.80, 0, -1.35)), 0.98, 1.02, 1.30, 0.14)

	# Badan cerobong di dalam ruangan: dada lalu leher (sampai batu cerobong luar)
	for part: Array in [[1.15, -0.95, 1.38, 2.80], [0.85, -0.925, 2.80, 3.45]]:
		var w: float = part[0]
		var zf: float = part[1]
		var depth_z := 0.80 if w > 1.0 else 0.85
		_add_stone_face(st, rng, Transform3D(front, Vector3(x, 0, zf)), w, part[2], part[3], 0.17)
		for s: float in [-1.0, 1.0]:
			var side := right if s > 0.0 else left
			_add_stone_face(st, rng, Transform3D(side, Vector3(x + s * w * 0.5, 0, zf - depth_z * 0.5)),
				depth_z, part[2], part[3], 0.17)


func _add_stone_face(st: SurfaceTool, rng: RandomNumberGenerator, face: Transform3D, width: float,
		y0: float, y1: float, row_h: float, depth: float = 0.055) -> void:
	# Susunan batu selang-seling pada satu bidang. face: +Z = keluar bidang
	var rows := maxi(int(round((y1 - y0) / row_h)), 1)
	var h := (y1 - y0) / rows
	var half := width * 0.5
	for r in range(rows):
		var u := -half
		var first := true
		while u < half - 0.001:
			var bw := rng.randf_range(0.17, 0.29)
			if first and r % 2 == 1:
				bw *= 0.55
			first = false
			if half - (u + bw) < 0.09:
				bw = half - u
			var d := depth * rng.randf_range(0.8, 1.25)
			_add_box(st, face * Transform3D(Basis(), Vector3(u + bw * 0.5, y0 + h * (r + 0.5), 0.0)),
				Vector3(bw - 0.02, h - 0.02, d))
			u += bw
			
func _build_floor_planks(st: SurfaceTool) -> void:
	# Papan & paku lantai 3D dipangkas (diganti tekstur & normal map 'plank' di lantai dasar);
	# tetap pertahankan balok tepi di sisi depan lantai.
	_mat("structure")
	_add_box(st, Transform3D(Basis(), Vector3(0, 0.055, 1.66)), Vector3(5.72, 0.11, 0.12))
