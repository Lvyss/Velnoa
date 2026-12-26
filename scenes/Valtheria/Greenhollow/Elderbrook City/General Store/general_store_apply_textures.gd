@tool
extends EditorScript
## general_store_apply_textures.gd -- Pasang tekstur PBR ke General Store TANPA mengubah asset asli!
## CARA PAKAI:
##   1. Buka file ini di Script Editor Godot, lalu File > Run (Ctrl+Shift+X).
##   2. Otomatis membuat:
##        - General Store/textures/*.png  (tekstur seamless 256x256: albedo, ao, rough, normal)
##        - General Store/materials/*.tres (18 StandardMaterial3D triplanar ringan)
##        - General Store/GeneralStore_Textured.tscn (salinan scene bertekstur yang merujuk ke .res ASLI!)
##   3. TIDAK menyentuh/menimpa toserba_builder.gd, general_store_blockout.tscn, General Store.tscn,
##      folder Armor/, maupun file .res mesh asli mana pun.

const BASE_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/General Store/"
const MAT_GEN_PATH := BASE_DIR + "general_store_materials_gen.gd"
const SRC_SCENE_PATH := BASE_DIR + "general_store_blockout.tscn"
const OUT_SCENE_PATH := BASE_DIR + "GeneralStore_Textured.tscn"
const OUT_MAIN_MESH_PATH := BASE_DIR + "general_store_textured_mesh.res"  # salinan khusus agar general_store_mesh.res asli tetap utuh!

# Pemetaan 52 nama surface General Store (termasuk Atap_Teras terpisah) -> 19 material PBR ringan
const SURFACE_TO_MAT := {
	# Bangunan utama (salinan general_store_textured_mesh.res)
	"Lantai": "GS_Stone_Dark",
	"Papan_Lantai": "GS_Wood_Plank",
	"Dinding_Batu": "GS_Stone",
	"Dinding_Kayu": "GS_Wood_Plank",
	"Cerobong": "GS_Stone_Dark",
	"Teras": "GS_Timber_Dark",
	"Atap": "GS_Roof_Thatch",
	"Atap_Teras": "GS_Roof_Wood",

	# Dinding detail & tanah
	"Batu": "GS_Stone",
	"Batu_Cerobong": "GS_Stone",
	"Batu_Dinding": "GS_Stone",
	"Batu_Lantai": "GS_Stone_Dark",
	"Batu_Tepi": "GS_Stone_Dark",
	"Perapian": "GS_Stone",
	"Rangka_Kayu": "GS_Timber_Dark",
	"Kusen": "GS_Timber_Dark",
	"Tiang_Lentera": "GS_Timber_Dark",
	"Kayu_Bakar": "GS_Timber_Dark",

	# Furnitur & kayu craft
	"Meja_Kasir": "GS_Wood_Light",
	"Meja_Kayu": "GS_Wood_Light",
	"Kursi": "GS_Wood_Light",
	"Rak_Kayu": "GS_Wood_Light",
	"Rak_Sembako": "GS_Wood_Light",
	"Peti_Kayu": "GS_Wood_Light",
	"Tong": "GS_Wood_Light",
	"Kayu_Senjata": "GS_Wood_Light",
	"Perisai": "GS_Wood_Light",

	# Anyaman & karung
	"Keranjang": "GS_Wicker_Burlap",
	"Karung": "GS_Wicker_Burlap",
	"Tali": "GS_Wicker_Burlap",

	# Logam
	"Besi": "GS_Iron",
	"Zirah": "GS_Iron",
	"Perlengkapan_Kasir": "GS_Iron",
	"Tutup": "GS_Iron",
	"Koin": "GS_Gold",

	# Kain, kulit, kertas, makanan, rempah, tanah liat
	"Kain": "GS_Cloth_Red",
	"Perisai_Lambang": "GS_Cloth_Red",
	"Hiasan": "GS_Cloth_Red",
	"Kulit": "GS_Leather",
	"Tanah_Liat": "GS_Terracotta",
	"Rempah": "GS_Herb_Green",
	"Makanan": "GS_Food_Warm",
	"Kertas": "GS_Paper",
	"Lilin": "GS_Paper",
	"Bulu": "GS_Paper",

	# Kaca, air, abu, api, lentera
	"Kaca": "GS_Glass_Water",
	"Toples": "GS_Glass_Water",
	"Air": "GS_Glass_Water",
	"Abu": "GS_Ash",
	"Tinta": "GS_Ash",
	"Lentera": "GS_Glow_Amber",
	"Api": "GS_Glow_Amber",
}


func _run() -> void:
	var gen_script := ResourceLoader.load(MAT_GEN_PATH, "GDScript", ResourceLoader.CACHE_MODE_IGNORE) as GDScript
	if gen_script == null:
		push_error("general_store_apply_textures: gagal memuat %s" % MAT_GEN_PATH)
		return
	var gen = gen_script.new()
	var mats: Dictionary = gen.build_all_materials()
	print("general_store_apply_textures: %d material PBR dibuat di %smaterials/" % [mats.size(), BASE_DIR])

	var src_ps := ResourceLoader.load(SRC_SCENE_PATH) as PackedScene
	if src_ps == null:
		push_error("general_store_apply_textures: gagal memuat %s" % SRC_SCENE_PATH)
		return

	var root := src_ps.instantiate() as Node3D
	root.name = "GeneralStore"

	# Pisahkan segitiga Atap_Teras ke surface baru pada SALINAN mesh (mesh asli general_store_mesh.res tidak disentuh!)
	var bangunan_mi := root.get_node_or_null("Bangunan") as MeshInstance3D
	if bangunan_mi != null and bangunan_mi.mesh is ArrayMesh:
		var split_mesh := _split_terrace_roof(bangunan_mi.mesh as ArrayMesh)
		if ResourceSaver.save(split_mesh, OUT_MAIN_MESH_PATH) == OK:
			split_mesh.take_over_path(OUT_MAIN_MESH_PATH)
		bangunan_mi.mesh = split_mesh

	var total_surfaces := 0
	var mapped_count := 0
	var unmapped: Array[String] = []
	var used_mats: Dictionary = {}
	_apply_recursive(root, mats, used_mats, unmapped)
	for mi in _collect_meshes(root):
		if mi.mesh != null:
			total_surfaces += mi.mesh.get_surface_count()
			for i in mi.mesh.get_surface_count():
				if mi.get_surface_override_material(i) != null or mi.mesh.surface_get_material(i) != null:
					mapped_count += 1

	var out_ps := PackedScene.new()
	if out_ps.pack(root) == OK and ResourceSaver.save(out_ps, OUT_SCENE_PATH) == OK:
		print("general_store_apply_textures: SELESAI -> %s" % OUT_SCENE_PATH)
		print("  Surfaces bertekstur: %d / %d | Material unik dipakai: %d" % [mapped_count, total_surfaces, used_mats.size()])
		if not unmapped.is_empty():
			push_warning("  Surface belum terpetakan: %s" % ", ".join(unmapped))
		else:
			print("  Semua surface sudah terpetakan 100%!")
		if Engine.is_editor_hint():
			EditorInterface.get_resource_filesystem().scan()
			EditorInterface.open_scene_from_path(OUT_SCENE_PATH)
	else:
		push_error("general_store_apply_textures: gagal menyimpan %s" % OUT_SCENE_PATH)

	root.free()


func _split_terrace_roof(src: ArrayMesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	var split_tris := 0
	for s_idx in src.get_surface_count():
		var nm := src.surface_get_name(s_idx)
		var arr := src.surface_get_arrays(s_idx)
		if nm != "Atap":
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_name(out.get_surface_count() - 1, nm)
			continue

		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx = arr[Mesh.ARRAY_INDEX]
		var count: int = v.size() if idx == null else idx.size()

		var st_main := SurfaceTool.new()
		st_main.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_teras := SurfaceTool.new()
		st_teras.begin(Mesh.PRIMITIVE_TRIANGLES)

		for t in range(0, count, 3):
			var i0: int = t if idx == null else idx[t]
			var i1: int = (t + 1) if idx == null else idx[t + 1]
			var i2: int = (t + 2) if idx == null else idx[t + 2]
			var is_teras := _is_in_terrace_roof(v[i0]) and _is_in_terrace_roof(v[i1]) and _is_in_terrace_roof(v[i2])
			var target_st: SurfaceTool = st_teras if is_teras else st_main
			if is_teras:
				split_tris += 1
			for ii in [i0, i1, i2]:
				if nr.size() == v.size():
					target_st.set_normal(nr[ii])
				target_st.add_vertex(v[ii])

		st_main.commit(out)
		out.surface_set_name(out.get_surface_count() - 1, "Atap")
		if split_tris > 0:
			st_teras.commit(out)
			out.surface_set_name(out.get_surface_count() - 1, "Atap_Teras")
		print("  Pisahkan Atap_Teras -> %d segitiga (salinan: %s)" % [split_tris, OUT_MAIN_MESH_PATH])
	return out


func _is_in_terrace_roof(p: Vector3) -> bool:
	# Koordinat persis slab Atap_Teras dari toserba_builder.gd: x[0.7..5.5], z[0.7..3.1], y[2.5..3.2]
	return p.x >= 0.69 and p.x <= 5.51 and p.z >= 0.69 and p.z <= 3.11 and p.y >= 2.48 and p.y <= 3.22


func _collect_meshes(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		out.append_array(_collect_meshes(c))
	return out


func _apply_recursive(n: Node, mats: Dictionary, used_mats: Dictionary, unmapped: Array[String]) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		# Pertahankan material asli Armor/armor_mat.tres pada Zirah_1 / Zirah_2!
		if mi.name.begins_with("Zirah_"):
			print("  Lewati %s (pakai armor_mat.tres asli)" % mi.name)
		elif mi.mesh is ArrayMesh:
			var am := mi.mesh as ArrayMesh
			for i in am.get_surface_count():
				var s_name := am.surface_get_name(i)
				if SURFACE_TO_MAT.has(s_name):
					var m_key: String = SURFACE_TO_MAT[s_name]
					if mats.has(m_key):
						mi.set_surface_override_material(i, mats[m_key])
						used_mats[m_key] = true
				else:
					var tag := "%s:%s" % [mi.name, s_name]
					if not unmapped.has(tag):
						unmapped.append(tag)
	for c in n.get_children():
		_apply_recursive(c, mats, used_mats, unmapped)
