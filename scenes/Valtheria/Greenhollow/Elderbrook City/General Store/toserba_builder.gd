@tool
extends EditorScript
## toserba_builder.gd -- Blockout polos Toserba (Fase 3) + props toko bahan makanan, Godot 4.x
## CARA PAKAI:
##   1. (Opsional) Buka scene 3D dengan root Node3D. Kalau tidak ada scene terbuka atau root-nya
##      bukan Node3D, skrip membuat scene baru, menyimpannya ke .tscn di bawah, lalu membukanya.
##   2. Buka file ini di Script Editor, lalu File > Run (Ctrl+Shift+X).
##   3. Muncul node "Toserba_Blockout" berisi satu MeshInstance3D "Bangunan" (+ dummy).
##   4. Otomatis tersimpan juga:
##        res://scenes/Valtheria/Greenhollow/Elderbrook City/General Store/general_store_blockout.tscn
##        res://scenes/Valtheria/Greenhollow/Elderbrook City/General Store/general_store_mesh.res
##      (SATU file .res: seluruh bangunan digabung jadi satu mesh, tiap bagian jadi surface
##       bernama: Lantai, Papan_Lantai, Dinding_Batu, Dinding_Kayu, Cerobong, Teras, Atap)
##        <OUT>general_store_props_interior_makanan.res  (SATU mesh props dalam, surface per jenis)
##        <OUT>general_store_props_exterior_makanan.res  (SATU mesh props luar)
##        <OUT>general_store_props_kasir.res             (SATU mesh area kasir: meja L, kursi, perlengkapan)
##        <OUT>general_store_props_senjata.res           (SATU mesh persenjataan, zirah, perisai; detail lebih tinggi)
##        <OUT>general_store_props_bengkel.res           (SATU mesh teras/bengkel terbuka + exterior kanan-depan)
##      Props ada di node "Props_BahanMakanan", "Props_Kasir", "Props_Senjata", dan "Props_Bengkel" (terpisah dari "Bangunan", bisa dimatikan).
##      Set BUAT_PROPS / BUAT_KASIR / BUAT_SENJATA / BUAT_BENGKEL = false di bawah kalau tidak diinginkan.
##      (folder dan prefix diatur lewat konstanta OUT dan PREFIX di bawah)
##      Scene yang terbuka tetap perlu kamu simpan sendiri (Ctrl+S); mesh-nya
##      sekarang merujuk ke file .res di atas.
## Menjalankan ulang akan MENGGANTI "Toserba_Blockout" dan MENIMPA file .res/.tscn di atas
## (pindahkan/salin dulu hasil editanmu kalau mau dipertahankan).
## Jangan jalankan dari scene toserba_blockout.tscn sendiri (scene itu tidak akan ditimpa).
## Satuan meter. Origin = pusat plot di tanah. X kanan, Y atas, +Z = arah depan (pintu).
## Tanpa material/warna/UV. Ubah angka di konstanta bawah lalu Run lagi.
## Tidak ada alas/lantai tanah di luar bangunan: permukaan tanah = Y 0, jadi pasang scene ini di atas
## terrain yang permukaannya setinggi Y 0. Pondasi, batu tepi, dan paving sengaja terbenam beberapa cm di bawah Y 0.

const X0 := -4.2     # dinding kiri (muka luar)
const X1 := 5.4      # dinding kanan
const Z0 := -4.7     # dinding belakang
const Z1 := 0.7      # dinding depan
const H := 3.0       # tinggi dinding
const BASE_H := 1.0  # tinggi pondasi batu
const T_BATU := 0.4  # tebal dinding batu
const T_KAYU := 0.2  # tebal dinding kayu/plester
const RIDGE := 6.0   # tinggi bubungan utama
const GABLE_RIDGE := 5.0
const BUAT_PROPS := true   # false = bangunan saja, tanpa props toko bahan makanan
const FY := 0.1            # tinggi permukaan lantai dalam (untuk props interior)
const INT_PATH := OUT + PREFIX + "props_interior_makanan.res"
const EXT_PATH := OUT + PREFIX + "props_exterior_makanan.res"
const BUAT_DINDING_DETAIL := true   # detail dinding: batu, rangka kayu, lengkung pintu, jendela, cerobong batu, ujung gable
const DINDING_PATH := OUT + PREFIX + "dinding_detail.res"
const DETAIL_EXTERIOR := true   # true = props exterior versi detail + gentong detail di luar; false = versi dasar
const BUAT_TANAH := true         # batu tepi dan paving plot (mesh terpisah)
const TANAH_PATH := OUT + PREFIX + "props_tanah.res"
const DETAIL_TONG := true      # true = gentong tombak berongga dari papan (stave); false = gentong sederhana
const DETAIL_SENJATA := true  # true = area senjata & zirah versi detail; false = versi dasar
const DETAIL_KASIR := true   # true = area kasir versi detail; false = versi dasar (lebih ringan)
const BUAT_KASIR := true   # false = tanpa area kasir/meja transaksi
const KASIR_PATH := OUT + PREFIX + "props_kasir.res"
const BUAT_SENJATA := true  # false = tanpa area persenjataan & zirah
const SENJATA_PATH := OUT + PREFIX + "props_senjata.res"
const DETAIL_MAKANAN := true  # true = interior toko bahan makanan versi detail; false = versi dasar (lebih ringan)
const BUAT_BENGKEL := true  # false = tanpa teras/bengkel terbuka & props exterior kanan-depan
const BENGKEL_PATH := OUT + PREFIX + "props_bengkel.res"
# Armor (bust ksatria) dari armor_test_builder.gd: jalankan skrip armor SEKALI dulu, lalu builder ini hanya
# merujuk ke mesh hasilnya. Kalau file mesh belum ada, builder memakai torso blockout polos sebagai cadangan.
const ZIRAH_MESH_PATH := OUT + "armor/armor_test.res"
const ZIRAH_SKALA := 0.82   # armor asli lebar 0,73 m; 0,82 supaya muat di bingkai dudukan
const OUT := "res://scenes/Valtheria/Greenhollow/Elderbrook City/General Store/"
const PREFIX := "general_store_"
const MESH_PATH := OUT + PREFIX + "mesh.res"        # SATU mesh berisi seluruh bangunan
const ATAP_PATH := OUT + PREFIX + "atap_mesh.res"   # hanya dipakai kalau PISAH_ATAP = true
const PISAH_ATAP := false  # true = atap jadi mesh/objek sendiri (bisa disembunyikan saat pemain masuk)
const SCENE_PATH := OUT + PREFIX + "blockout.tscn"

var _scene_root: Node
var _base: Node3D
var _cur: Node3D
var _count := 0
var _sts := {}   # props: nama surface -> SurfaceTool
var _st: SurfaceTool
var _zirah_pos: Array = []   # posisi dasar armor (dipasang sebagai MeshInstance3D terpisah)


func _run() -> void:
	_scene_root = get_scene()
	var standalone := false
	if _scene_root == null or not (_scene_root is Node3D):
		# Tidak ada scene terbuka, atau root-nya bukan Node3D (mis. scene tes armor):
		# bangun scene baru, simpan ke file, lalu buka sebagai tab baru.
		if _scene_root == null:
			print("toserba_builder: tidak ada scene terbuka, membuat scene baru dari file .tscn.")
		else:
			print("toserba_builder: root scene yang terbuka bukan Node3D (%s), membuat scene baru dari file .tscn." % _scene_root.name)
		_scene_root = Node3D.new()
		_scene_root.name = "General_Store"
		standalone = true
	var old := _scene_root.get_node_or_null("Toserba_Blockout")
	if old:
		_scene_root.remove_child(old)
		old.free()
	_count = 0
	_base = Node3D.new()
	_base.name = "Toserba_Blockout"
	_scene_root.add_child(_base)
	_base.owner = _scene_root

	_group("Lantai")
	_box("Lantai_Dalam", Vector3(X0, 0.0, Z0), Vector3(X1, 0.07, Z1))          # lantai dasar (di bawah papan)
	_group("Papan_Lantai")
	_papan_lantai()
	_group("Dinding")
	_dinding()
	_group("Cerobong")
	if BUAT_DINDING_DETAIL:   # inti diperkecil; kulit batu dibuat di _cerobong_d()
		_box("Cerobong_Pangkal", Vector3(-2.215, 0.0, -5.44), Vector3(-0.835, 3.5, -4.7))
		_box("Cerobong_Atas", Vector3(-1.965, 3.5, -5.44), Vector3(-1.085, 5.5, -4.5))
	else:
		_box("Cerobong_Pangkal", Vector3(-2.275, 0.0, -5.5), Vector3(-0.775, 3.5, -4.7))
		_box("Cerobong_Atas", Vector3(-2.025, 3.5, -5.5), Vector3(-1.025, 5.5, -4.5))
	_group("Teras")
	_teras()
	_group("Atap")
	_atap()
	var n_bagian := _count
	var dg := _group("DUMMY_170cm")
	var cap := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.25
	cm.height = 1.7
	cap.mesh = cm
	cap.name = "Dummy"
	dg.add_child(cap)
	cap.position = Vector3(-1.8, 0.95, 2.2)
	_own(cap)
	_count += 1
	_gabung()
	if BUAT_DINDING_DETAIL:
		_dinding_detail()
		_pasang(_base, "Dinding_Detail", _bangun_mesh())
	if BUAT_PROPS:
		var pg := Node3D.new()
		pg.name = "Props_BahanMakanan"
		_base.add_child(pg)
		_own(pg)
		_interior()
		_pasang(pg, "Props_Interior", _bangun_mesh())
		_exterior()
		_pasang(pg, "Props_Exterior", _bangun_mesh())
	if BUAT_KASIR:
		_kasir()
		_pasang(_base, "Props_Kasir", _bangun_mesh())
	if BUAT_SENJATA:
		_zirah_pos.clear()
		_senjata()
		_pasang(_base, "Props_Senjata", _bangun_mesh())
		_pasang_zirah()
	if BUAT_BENGKEL:
		_bengkel()
		_pasang(_base, "Props_Bengkel", _bangun_mesh())
	if BUAT_TANAH:
		_tanah()
		_pasang(_base, "Props_Tanah", _bangun_mesh())
	var hasil := _simpan()
	print("toserba_builder: selesai, %d bagian digabung | %d file .res | scene .tscn: %s" % [
		n_bagian, hasil[0], SCENE_PATH if hasil[1] else "tidak disimpan"])
	if standalone:
		_scene_root.free()
		if hasil[1] and Engine.is_editor_hint():
			EditorInterface.open_scene_from_path(SCENE_PATH)
	else:
		print("Simpan scene yang terbuka dengan Ctrl+S.")


# ---------- Gabung semua bagian jadi satu mesh ----------
func _gabung() -> void:
	var main := ArrayMesh.new()
	var roof: ArrayMesh = ArrayMesh.new() if PISAH_ATAP else main
	var groups: Array = []
	for g in _base.get_children():
		if g.name != "DUMMY_170cm":
			groups.append(g)
	for g in groups:
		var target: ArrayMesh = roof if g.name == "Atap" else main
		var buckets := {}
		for m in g.get_children():
			var key := String(g.name)
			if g.name == "Dinding":
				key = "Dinding_Batu" if "_Batu_" in String(m.name) else "Dinding_Kayu"
			if not buckets.has(key):
				buckets[key] = []
			buckets[key].append(m)
		for key in buckets:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for m in buckets[key]:
				var mi := m as MeshInstance3D
				_append(st, mi.mesh, mi.transform)
			st.commit(target)
			target.surface_set_name(target.get_surface_count() - 1, key)
		_base.remove_child(g)
		g.free()
	var bi := MeshInstance3D.new()
	bi.name = "Bangunan"
	bi.mesh = main
	_base.add_child(bi)
	_own(bi)
	if PISAH_ATAP:
		var ai := MeshInstance3D.new()
		ai.name = "Atap"
		ai.mesh = roof
		_base.add_child(ai)
		_own(ai)


func _append(st: SurfaceTool, mesh: Mesh, xf: Transform3D) -> void:
	var arr: Array
	if mesh is ArrayMesh:
		arr = (mesh as ArrayMesh).surface_get_arrays(0)
	else:
		arr = (mesh as PrimitiveMesh).get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx = arr[Mesh.ARRAY_INDEX]
	var count: int = v.size() if idx == null else idx.size()
	for k in count:
		var i: int = k if idx == null else idx[k]
		st.set_normal(xf.basis * nr[i])
		st.add_vertex(xf * v[i])


# ---------- Simpan ke file ----------
func _simpan() -> Array:
	DirAccess.make_dir_recursive_absolute(OUT)
	var n_mesh := 0
	var daftar := [["Bangunan", MESH_PATH], ["Atap", ATAP_PATH],
			["Props_BahanMakanan/Props_Interior", INT_PATH], ["Props_BahanMakanan/Props_Exterior", EXT_PATH],
			["Props_Kasir", KASIR_PATH], ["Props_Senjata", SENJATA_PATH],
			["Props_Bengkel", BENGKEL_PATH], ["Props_Tanah", TANAH_PATH], ["Dinding_Detail", DINDING_PATH]]
	for pair in daftar:
		var mi := _base.get_node_or_null(pair[0]) as MeshInstance3D
		if mi == null:
			continue
		var p: String = pair[1]
		if ResourceSaver.save(mi.mesh, p) == OK:
			mi.mesh.take_over_path(p)  # scene merujuk ke file .res, bukan menanam mesh
			n_mesh += 1
		else:
			push_error("toserba_builder: gagal menyimpan " + p)
	var scene_ok := false
	if _scene_root.scene_file_path == SCENE_PATH:
		push_warning("toserba_builder: scene yang terbuka adalah %s sendiri, jadi tidak ditimpa. Jalankan dari scene lain." % SCENE_PATH)
	else:
		var dup := _base.duplicate() as Node3D
		var dummy := dup.get_node_or_null("DUMMY_170cm")
		if dummy:
			dup.remove_child(dummy)
			dummy.free()
		_set_owner_rec(dup, dup)
		var ps := PackedScene.new()
		if ps.pack(dup) == OK and ResourceSaver.save(ps, SCENE_PATH) == OK:
			scene_ok = true
		else:
			push_error("toserba_builder: gagal menyimpan " + SCENE_PATH)
		dup.free()
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
	return [n_mesh, scene_ok]


func _set_owner_rec(n: Node, o: Node) -> void:
	for c in n.get_children():
		c.owner = o
		_set_owner_rec(c, o)


# ---------- Lantai kayu: papan memanjang searah Z dengan sambungan acak ----------
func _papan_lantai() -> void:
	var xa := X0 + T_BATU
	var xb := X1 - T_BATU
	var za := Z0 + T_BATU
	var zb := Z1 - T_BATU
	var x := xa
	var i := 0
	while x < xb - 0.001:
		var w := 0.17 + 0.07 * _h(i + 900)
		if xb - (x + w) < 0.12:
			w = xb - x
		var xe := minf(x + w, xb)
		var cut := za + (zb - za) * (0.3 + 0.4 * _h(i + 950))
		for sg in [[za, cut], [cut, zb]]:
			var z0: float = sg[0]
			var z1: float = sg[1]
			var drop := 0.003 * _h(i * 7 + int(z0 * 10.0) + 20)
			_box("P_%d_%d" % [i, int(z0 * 100.0)], Vector3(x + 0.002, 0.07, z0 + 0.002), Vector3(xe - 0.002, FY - drop, z1 - 0.002))
		x = xe
		i += 1
	_box("Ambang_Pintu", Vector3(-2.45, 0.07, Z1 - T_BATU), Vector3(-1.15, FY, Z1))   # ambang di bawah pintu


# ---------- Dinding ----------
func _dinding() -> void:
	var layers := [["Batu", -0.3, BASE_H, T_BATU], ["Kayu", BASE_H, H, T_KAYU]]
	for L in layers:
		var n: String = L[0]
		var y0: float = L[1]
		var y1: float = L[2]
		var t: float = L[3]
		# holes: [u_awal, u_akhir, y_bawah, y_atas]
		_wall("Kiri_" + n, "z", X0, X0 + t, Z0, Z1, y0, y1, [[-3.0, -0.8, 1.0, 2.1]])  # jendela layanan
		_wall("Kanan_" + n, "z", X1 - t, X1, Z0, Z1, y0, y1, [[-1.4, -0.2, 1.1, 2.2]])  # jendela kanan
		_wall("Belakang_" + n, "x", Z0, Z0 + t, X0 + t, X1 - t, y0, y1, [])  # tanpa jendela belakang
		_wall("Depan_" + n, "x", Z1 - t, Z1, X0 + t, X1 - t, y0, y1, [[-2.45, -1.15, 0.0, 2.95 if BUAT_DINDING_DETAIL else 2.3]])  # pintu (melengkung bila detail)


func _wall(nm: String, axis: String, a: float, b: float, u0: float, u1: float, y0: float, y1: float, holes: Array) -> void:
	var hs: Array = []
	for h in holes:
		var ya: float = maxf(h[2], y0)
		var yb: float = minf(h[3], y1)
		if ya < yb:
			hs.append([h[0], h[1], ya, yb])
	hs.sort_custom(func(p, q): return p[0] < q[0])
	var cur := u0
	var i := 0
	for h in hs:
		if h[0] > cur:
			_slab("%s_%d" % [nm, i], axis, a, b, cur, h[0], y0, y1)
			i += 1
		if h[2] > y0:
			_slab("%s_%d" % [nm, i], axis, a, b, h[0], h[1], y0, h[2])
			i += 1
		if h[3] < y1:
			_slab("%s_%d" % [nm, i], axis, a, b, h[0], h[1], h[3], y1)
			i += 1
		cur = h[1]
	if cur < u1:
		_slab("%s_%d" % [nm, i], axis, a, b, cur, u1, y0, y1)


func _slab(nm: String, axis: String, a: float, b: float, ua: float, ub: float, ya: float, yb: float) -> void:
	if axis == "x":
		_box(nm, Vector3(ua, ya, a), Vector3(ub, yb, b))
	else:
		_box(nm, Vector3(a, ya, ua), Vector3(b, yb, ub))


# ---------- Teras & kanopi ----------
func _teras() -> void:
	for x in [0.9, 5.3]:
		_box("Dudukan_%.1f" % x, Vector3(x - 0.2, -0.15, 2.7), Vector3(x + 0.2, 0.3, 3.1))
		_box("Tiang_%.1f" % x, Vector3(x - 0.125, 0.3, 2.775), Vector3(x + 0.125, 2.4, 3.025))
	_box("Balok_Teras", Vector3(0.75, 2.4, 2.8), Vector3(5.45, 2.6, 3.0))
	_slab4("Kanopi", [
		Vector3(X0, 2.3, -3.3), Vector3(X0 - 1.0, 1.9, -3.3),
		Vector3(X0 - 1.0, 1.9, -0.5), Vector3(X0, 2.3, -0.5)], 0.05)


# ---------- Atap ----------
func _atap() -> void:
	# Atap utama (hip), jorokan 0.5 m
	var fl := Vector3(-4.7, H, 1.2)
	var fr := Vector3(5.9, H, 1.2)
	var bl := Vector3(-4.7, H, -5.2)
	var br := Vector3(5.9, H, -5.2)
	var rl := Vector3(-2.6, RIDGE, -3.0)
	var rr := Vector3(4.2, RIDGE, -3.0)
	_solid("Atap_Utama", [[fl, fr, rr, rl], [bl, br, rr, rl], [bl, fl, rl], [fr, br, rr], [fl, fr, br, bl]], Vector3(0.6, 4.0, -2.0))
	# Gable depan (pelana silang), bubungan di X = -1.8
	var gz := 0.7 if BUAT_DINDING_DETAIL else 1.2
	var gl := Vector3(-4.7, H, gz)
	var gr := Vector3(1.1, H, gz)
	var gp := Vector3(-1.8, GABLE_RIDGE, gz)
	var hl := Vector3(-4.7, H, -1.6)
	var hr := Vector3(1.1, H, -1.6)
	var hp := Vector3(-1.8, GABLE_RIDGE, -1.6)
	_solid("Atap_Gable", [[gl, gr, gp], [hl, hr, hp], [gl, hl, hp, gp], [gr, hr, hp, gp], [gl, gr, hr, hl]], Vector3(-1.8, 3.7, -0.2))
	if BUAT_DINDING_DETAIL:   # sorong atap gable ke depan (0.5 m) di kedua sisi lereng
		_slab4("Atap_Gable_Sorong_L", [Vector3(-4.7, H, 0.7), Vector3(-1.8, GABLE_RIDGE, 0.7), Vector3(-1.8, GABLE_RIDGE, 1.2), Vector3(-4.7, H, 1.2)], 0.1)
		_slab4("Atap_Gable_Sorong_R", [Vector3(1.1, H, 0.7), Vector3(1.1, H, 1.2), Vector3(-1.8, GABLE_RIDGE, 1.2), Vector3(-1.8, GABLE_RIDGE, 0.7)], 0.1)
	# Atap teras (lean-to)
	_slab4("Atap_Teras", [
		Vector3(0.7, 3.2, 0.7), Vector3(5.5, 3.2, 0.7),
		Vector3(5.5, 2.6, 3.1), Vector3(0.7, 2.6, 3.1)], 0.1)


# ---------- Helper ----------
func _group(nm: String) -> Node3D:
	var g := Node3D.new()
	g.name = nm
	_base.add_child(g)
	_own(g)
	_cur = g
	return g


func _own(n: Node) -> void:
	n.owner = _scene_root


func _box(nm: String, pmin: Vector3, pmax: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = pmax - pmin
	mi.mesh = bm
	mi.name = nm
	_cur.add_child(mi)
	mi.position = (pmin + pmax) * 0.5
	_own(mi)
	_count += 1


# Plat 4 titik dengan ketebalan ke bawah (untuk atap miring/kanopi)
func _slab4(nm: String, top: Array, thick: float) -> void:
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
	_solid(nm, faces, c)


# Benda padat konveks dari poligon-poligon; arah muka otomatis menghadap keluar
func _solid(nm: String, faces: Array, center: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for f in faces:
		var fc := Vector3.ZERO
		for p in f:
			fc += p
		fc /= float(f.size())
		for k in range(1, f.size() - 1):
			var a: Vector3 = f[0]
			var b: Vector3 = f[k]
			var c: Vector3 = f[k + 1]
			var n := (a - c).cross(a - b)
			if n.dot(fc - center) < 0.0:
				var tmp := b
				b = c
				c = tmp
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.name = nm
	_cur.add_child(mi)
	_own(mi)
	_count += 1


# =====================================================================
# AREA KASIR -- VERSI DETAIL (aktif bila DETAIL_KASIR = true)
# Posisi dan ukuran luar sama dengan versi dasar. Surface baru: Besi, Kertas, Kulit, Tinta, Kaca, Bulu,
# Lilin, Api, Koin, Kain, Tali (selain Meja_Kasir, Kursi, Peti_Kayu).
# =====================================================================
func _kasir() -> void:
	if DETAIL_KASIR:
		_kasir_detail()
	else:
		_kasir_dasar()


func _kasir_detail() -> void:
	var top := FY + 0.95
	_meja_kasir_d(top)
	_kursi_kasir_d()
	_peti_kasir_d()
	_perlengkapan_kasir_d(top)


# ---------- Meja kasir L: papan atas, rangka berpanel, laci ----------
func _meja_kasir_d(top: float) -> void:
	var by := FY + 0.88
	_use("Meja_Kasir")
	_pbox(Vector3(0.2, FY, -1.38), Vector3(3.9, by, -0.65))        # badan lengan panjang
	_pbox(Vector3(0.2, FY, -0.65), Vector3(0.85, by, 0.25))        # badan kaki L
	var pw := 0.85 / 5.0
	for k in 5:                                                      # papan atas lengan (5 papan sepanjang X)
		_pbox(Vector3(0.15, by, -1.45 + pw * float(k) + 0.002), Vector3(3.95, top, -1.45 + pw * float(k + 1) - 0.002))
	for k in 3:                                                      # papan atas kaki L (3 papan sepanjang Z)
		_pbox(Vector3(0.15 + float(k) * 0.25 + 0.002, by, -0.6), Vector3(0.15 + float(k + 1) * 0.25 - 0.002, top, 0.25))
	_pbox(Vector3(0.15, top, -1.45), Vector3(3.95, top + 0.022, -1.43))      # bibir tepi sisi pelanggan
	_pbox(Vector3(3.93, top, -1.45), Vector3(3.95, top + 0.022, -0.6))       # bibir ujung kanan
	# sisi pelanggan (utara): tiang, rel, panel timbul
	var n := 6
	var pwid := 3.7 / float(n)
	for k in n + 1:
		var xs := 0.2 + pwid * float(k)
		var a := clampf(xs - 0.03, 0.2, 3.84)
		_pbox(Vector3(a, FY, -1.4), Vector3(a + 0.06, by, -1.38))
	_pbox(Vector3(0.2, FY, -1.4), Vector3(3.9, FY + 0.1, -1.38))
	_pbox(Vector3(0.2, FY + 0.74, -1.4), Vector3(3.9, by, -1.38))
	for k in n:
		var xa := 0.2 + pwid * float(k) + 0.08
		_pbox(Vector3(xa, FY + 0.14, -1.392), Vector3(xa + pwid - 0.16, FY + 0.7, -1.38))
	_pbox(Vector3(3.9, FY + 0.14, -1.3), Vector3(3.912, FY + 0.7, -0.75))   # panel ujung kanan
	# sisi kasir (selatan): 3 laci
	var dx := [0.95, 1.9, 2.85]
	for k in 3:
		var x0: float = dx[k]
		_pbox(Vector3(x0, FY + 0.14, -0.668), Vector3(x0 + 0.85, FY + 0.7, -0.65))
		_pbox(Vector3(x0 + 0.08, FY + 0.22, -0.676), Vector3(x0 + 0.77, FY + 0.62, -0.668))
	_pbox(Vector3(0.85, FY, -0.65), Vector3(3.9, FY + 0.1, -0.64))          # papan tendang sisi kasir
	# kaki L: sisi barat (luar), timur (dalam, pintu), ujung selatan
	for zc in [-0.62, -0.17, 0.22]:
		_pbox(Vector3(0.18, FY, zc - 0.03), Vector3(0.2, FY + 0.88, zc + 0.03))
	_pbox(Vector3(0.18, FY, -0.65), Vector3(0.2, FY + 0.1, 0.25))
	_pbox(Vector3(0.18, FY + 0.74, -0.65), Vector3(0.2, by, 0.25))
	_pbox(Vector3(0.175, FY + 0.14, -0.55), Vector3(0.2, FY + 0.7, -0.24))
	_pbox(Vector3(0.175, FY + 0.14, -0.1), Vector3(0.2, FY + 0.7, 0.16))
	_pbox(Vector3(0.85, FY + 0.14, -0.55), Vector3(0.862, FY + 0.7, 0.15))   # pintu lemari sisi dalam
	_pbox(Vector3(0.3, FY + 0.14, 0.25), Vector3(0.75, FY + 0.7, 0.262))     # panel ujung selatan
	# gagang dan lubang kunci
	_use("Besi")
	for k in 3:
		var x1: float = float(dx[k]) + 0.425
		_frustum("z", Vector3(x1, FY + 0.42, 0), -0.676, -0.7, 0.02, 0.012, 6, true, true)
		_pbox(Vector3(x1 - 0.02, FY + 0.5, -0.68), Vector3(x1 + 0.02, FY + 0.56, -0.676))
	_frustum("x", Vector3(0, FY + 0.42, -0.2), 0.862, 0.885, 0.02, 0.012, 6, true, true)


# ---------- Kursi kasir: kaki bubut, palang, sandaran berlapis ----------
func _kursi_kasir_d() -> void:
	var sy := FY + 0.43
	_use("Kursi")
	_pbox(Vector3(1.2, sy, -0.2), Vector3(1.6, sy + 0.04, 0.2))             # papan dudukan
	for lx in [1.22, 1.58]:
		_frustum("y", Vector3(lx, 0, -0.18), FY, sy, 0.017, 0.024, 6, false, false)       # kaki depan bubut
		_ellip(Vector3(lx, FY + 0.2, -0.18), 0.027, 0.027, 0.027, 6, 3)
		_pbox(Vector3(lx - 0.02, FY, 0.16), Vector3(lx + 0.02, FY + 0.9, 0.2))            # kaki belakang + tiang sandaran
		_ellip(Vector3(lx, FY + 0.93, 0.18), 0.028, 0.03, 0.028, 6, 3)
		_bar(Vector3(lx, FY + 0.18, -0.18), Vector3(lx, FY + 0.18, 0.18), Vector3.RIGHT, 0.02, 0.02, 0.02, 0.02)   # palang samping
	_bar(Vector3(1.22, FY + 0.18, -0.18), Vector3(1.58, FY + 0.18, -0.18), Vector3.UP, 0.02, 0.02, 0.02, 0.02)
	_bar(Vector3(1.22, FY + 0.18, 0.18), Vector3(1.58, FY + 0.18, 0.18), Vector3.UP, 0.02, 0.02, 0.02, 0.02)
	_pbox(Vector3(1.24, FY + 0.6, 0.17), Vector3(1.56, FY + 0.64, 0.2))     # rel tengah sandaran
	for sx in [1.3, 1.4, 1.5]:
		_pbox(Vector3(sx - 0.015, FY + 0.64, 0.175), Vector3(sx + 0.015, FY + 0.82, 0.195))   # jeruji sandaran
	_ext([Vector2(-0.2, 0.0), Vector2(0.2, 0.0), Vector2(0.18, 0.05), Vector2(0.08, 0.085), Vector2(-0.08, 0.085), Vector2(-0.18, 0.05)],
			Vector3(1.4, FY + 0.82, 0.18), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.035)   # rel atas melengkung
	_use("Kain")
	_ellip(Vector3(1.4, sy + 0.06, 0.0), 0.17, 0.03, 0.17, 8, 3)            # bantalan dudukan


# ---------- Peti kayu berjeruji (di dekat dinding depan) ----------
func _peti_kasir_d() -> void:
	_peti_jeruji(2.7, 0.0, 3.6, 0.28, 0.3, 2)
	_peti_jeruji(4.5, -0.1, 5.0, 0.28, 0.45, 3)
	_use("Kain")
	for x in [2.8, 3.1, 3.4]:                                               # bungkusan terikat tali di dalam peti
		_pbox(Vector3(x - 0.09, FY + 0.03, 0.04), Vector3(x + 0.09, FY + 0.15, 0.24))
	_use("Tali")
	for x in [2.8, 3.1, 3.4]:
		_pbox(Vector3(x - 0.01, FY + 0.148, 0.04), Vector3(x + 0.01, FY + 0.155, 0.24))
		_pbox(Vector3(x - 0.092, FY + 0.09, 0.13), Vector3(x + 0.092, FY + 0.11, 0.15))
	_kantong(4.75, FY + 0.45, 0.09, 0.09)


func _peti_jeruji(x0: float, z0: float, x1: float, z1: float, h: float, n: int) -> void:
	_use("Peti_Kayu")
	_pbox(Vector3(x0, FY, z0), Vector3(x1, FY + 0.025, z1))
	for px in [x0, x1 - 0.035]:
		for pz in [z0, z1 - 0.035]:
			_pbox(Vector3(px, FY, pz), Vector3(px + 0.035, FY + h, pz + 0.035))
	var sh := (h - 0.06) / float(n)
	for i in n:
		var ya := FY + 0.04 + sh * float(i)
		_pbox(Vector3(x0 + 0.035, ya, z0), Vector3(x1 - 0.035, ya + sh - 0.02, z0 + 0.02))
		_pbox(Vector3(x0 + 0.035, ya, z1 - 0.02), Vector3(x1 - 0.035, ya + sh - 0.02, z1))
		_pbox(Vector3(x0, ya, z0 + 0.035), Vector3(x0 + 0.02, ya + sh - 0.02, z1 - 0.035))
		_pbox(Vector3(x1 - 0.02, ya, z0 + 0.035), Vector3(x1, ya + sh - 0.02, z1 - 0.035))


# ---------- Perlengkapan di atas meja ----------
func _perlengkapan_kasir_d(top: float) -> void:
	_timbangan(2.25, -1.03, top)
	_buku_terbuka(1.26, -1.01, top)
	_lilin(0.6, -1.05, top)
	_kotak_koin(3.2, -1.1, top)
	_kantong(2.7, top, -1.05, 0.07)
	_lonceng(3.65, -0.85, top)
	_buku_tumpuk(0.45, -0.25, top)
	_tinta_pena(0.45, 0.12, top)
	_use("Kertas")
	_pbox(Vector3(0.66, top, -0.45), Vector3(0.86, top + 0.003, -0.1))       # lembar perkamen
	_use("Kaca")
	_ellip(Vector3(0.76, top + 0.03, -0.27), 0.03, 0.03, 0.03, 6, 3)           # pemberat kaca
	_use("Besi")                                                             # anak timbangan
	for p in [Vector2(2.5, -0.82), Vector2(2.56, -0.85), Vector2(2.5, -0.88)]:
		_frustum("y", Vector3(p.x, 0, p.y), top, top + 0.03, 0.018, 0.016, 6, true, true)
	# barang dagangan kecil di atas peti
	_use("Kain")
	for x in [2.8, 3.1, 3.4]:
		_pbox(Vector3(x - 0.09, FY + 0.15, 0.06), Vector3(x + 0.09, FY + 0.2, 0.22))


func _timbangan(x: float, z: float, top: float) -> void:
	_use("Besi")
	_pbox(Vector3(x - 0.1, top, z - 0.05), Vector3(x + 0.1, top + 0.025, z + 0.05))
	_pbox(Vector3(x - 0.1, top - 0.005, z - 0.05), Vector3(x - 0.07, top, z - 0.02))
	_pbox(Vector3(x + 0.07, top - 0.005, z + 0.02), Vector3(x + 0.1, top, z + 0.05))
	_frustum("y", Vector3(x, 0, z), top + 0.025, top + 0.3, 0.016, 0.011, 6, false, false)
	_ellip(Vector3(x, top + 0.32, z), 0.018, 0.022, 0.018, 6, 3)
	_bar(Vector3(x - 0.22, top + 0.3, z), Vector3(x + 0.22, top + 0.3, z), Vector3.UP, 0.02, 0.02, 0.012, 0.012)
	_cyl(Vector3(x, top + 0.3, z), Vector3(x, top + 0.2, z), 0.004, 0.004, 4, true, true)       # jarum penunjuk
	for sx in [-1.0, 1.0]:
		var bx: float = x + float(sx) * 0.2
		_ellip(Vector3(bx + float(sx) * 0.025, top + 0.3, z), 0.012, 0.012, 0.012, 5, 3)
		_frustum("y", Vector3(bx, 0, z), top + 0.12, top + 0.135, 0.08, 0.07, 10, true, true)    # piring timbangan
		for i in 3:
			var a := TAU * float(i) / 3.0
			_cyl(Vector3(bx, top + 0.3, z), Vector3(bx + cos(a) * 0.07, top + 0.135, z + sin(a) * 0.07), 0.003, 0.003, 4, true, true)   # rantai


func _buku_terbuka(cx: float, cz: float, top: float) -> void:
	_use("Kulit")
	_pbox(Vector3(cx - 0.22, top, cz - 0.16), Vector3(cx + 0.22, top + 0.012, cz + 0.16))
	_bar(Vector3(cx, top + 0.012, cz - 0.15), Vector3(cx, top + 0.012, cz + 0.15), Vector3.RIGHT, 0.025, 0.025, 0.014, 0.014)
	_use("Kertas")
	_pbox(Vector3(cx - 0.2, top + 0.012, cz - 0.14), Vector3(cx - 0.008, top + 0.034, cz + 0.14))
	_pbox(Vector3(cx + 0.008, top + 0.012, cz - 0.14), Vector3(cx + 0.2, top + 0.03, cz + 0.14))
	_use("Tinta")
	for k in 4:
		var zz := cz - 0.1 + float(k) * 0.065
		_pbox(Vector3(cx - 0.17, top + 0.034, zz), Vector3(cx - 0.04, top + 0.036, zz + 0.012))
		_pbox(Vector3(cx + 0.04, top + 0.03, zz), Vector3(cx + 0.17, top + 0.032, zz + 0.012))
	_use("Tali")
	_pbox(Vector3(cx - 0.005, top + 0.03, cz + 0.1), Vector3(cx + 0.005, top + 0.036, cz + 0.2))     # pita penanda


func _lilin(x: float, z: float, top: float) -> void:
	_use("Besi")
	_frustum("y", Vector3(x, 0, z), top, top + 0.012, 0.07, 0.06, 10, true, true)               # alas pelita
	_cyl(Vector3(x + 0.06, top + 0.012, z), Vector3(x + 0.11, top + 0.02, z), 0.008, 0.008, 5, true, true)   # gagang pelita
	_frustum("y", Vector3(x, 0, z), top + 0.012, top + 0.045, 0.014, 0.011, 6, false, false)
	_frustum("y", Vector3(x, 0, z), top + 0.045, top + 0.06, 0.028, 0.022, 8, true, true)       # cawan
	_use("Lilin")
	_frustum("y", Vector3(x, 0, z), top + 0.06, top + 0.19, 0.016, 0.016, 6, false, true)
	_ellip(Vector3(x + 0.014, top + 0.16, z), 0.005, 0.02, 0.005, 4, 3)                         # tetesan lilin
	_use("Api")
	_cyl(Vector3(x, top + 0.19, z), Vector3(x, top + 0.23, z), 0.01, 0.002, 5, true, true)


func _tinta_pena(x: float, z: float, top: float) -> void:
	_use("Kaca")
	_frustum("y", Vector3(x, 0, z), top, top + 0.05, 0.035, 0.04, 8, true, false)
	_frustum("y", Vector3(x, 0, z), top + 0.05, top + 0.065, 0.04, 0.02, 8, false, true)
	_use("Bulu")
	var p0 := Vector3(x, top + 0.065, z)
	var p1 := Vector3(x - 0.05, top + 0.3, z + 0.05)
	_cyl(p0, p1, 0.003, 0.002, 4, true, true)
	var d := (p1 - p0).normalized()
	_ext_dir([Vector2(0.0, 0.0), Vector2(0.012, 0.05), Vector2(0.016, 0.12), Vector2(0.008, 0.19), Vector2(0.0, 0.22),
			Vector2(-0.008, 0.19), Vector2(-0.016, 0.12), Vector2(-0.012, 0.05)], p0 + d * 0.06, d, Vector3.RIGHT, 0.004)


func _kotak_koin(cx: float, cz: float, top: float) -> void:
	_use("Peti_Kayu")
	_pbox(Vector3(cx - 0.2, top, cz - 0.15), Vector3(cx + 0.2, top + 0.13, cz + 0.15))
	_ellip(Vector3(cx, top + 0.13, cz), 0.2, 0.085, 0.15, 8, 4)                                  # tutup melengkung
	_use("Besi")
	for dx in [-0.12, 0.12]:
		_pbox(Vector3(cx + dx - 0.015, top, cz - 0.153), Vector3(cx + dx + 0.015, top + 0.13, cz - 0.15))   # pita besi
	_pbox(Vector3(cx - 0.025, top + 0.06, cz - 0.156), Vector3(cx + 0.025, top + 0.125, cz - 0.15))        # pelat kunci
	for sx in [-1.0, 1.0]:
		_pbox(Vector3(cx + float(sx) * 0.2 - 0.02, top, cz - 0.155), Vector3(cx + float(sx) * 0.2 + 0.02, top + 0.04, cz - 0.14))   # sudut besi
	_use("Koin")
	for p in [Vector2(3.52, -1.2), Vector2(3.52, -1.1), Vector2(3.57, -1.0)]:
		_frustum("y", Vector3(p.x, 0, p.y), top, top + 0.02, 0.02, 0.02, 8, true, true)           # tumpukan koin
	for p in [Vector2(2.82, -0.98), Vector2(2.86, -1.08), Vector2(2.78, -1.12)]:
		_frustum("y", Vector3(p.x, 0, p.y), top, top + 0.004, 0.018, 0.018, 6, false, true)       # koin tercecer


func _kantong(x: float, y: float, z: float, r: float) -> void:
	_use("Kain")
	_ellip(Vector3(x, y + r * 0.85, z), r, r * 0.85, r, 8, 3)
	_frustum("y", Vector3(x, 0, z), y + r * 1.4, y + r * 1.9, r * 0.45, r * 0.3, 8, false, false)
	_frustum("y", Vector3(x, 0, z), y + r * 1.9, y + r * 2.4, r * 0.3, r * 0.5, 8, false, true)
	_use("Tali")
	_frustum("y", Vector3(x, 0, z), y + r * 1.6, y + r * 1.75, r * 0.34, r * 0.34, 8, true, true)


func _lonceng(x: float, z: float, top: float) -> void:
	_use("Besi")
	_frustum("y", Vector3(x, 0, z), top, top + 0.012, 0.06, 0.06, 10, true, true)
	_ellip(Vector3(x, top + 0.012, z), 0.045, 0.04, 0.045, 8, 3)
	_ellip(Vector3(x, top + 0.055, z), 0.012, 0.012, 0.012, 5, 3)
	_cyl(Vector3(x + 0.05, top + 0.012, z), Vector3(x + 0.05, top + 0.03, z), 0.008, 0.008, 5, true, true)


func _buku_tumpuk(x: float, z: float, top: float) -> void:
	for i in 3:
		var y0 := top + 0.05 * float(i)
		var ox := 0.01 * float(i % 2)
		_use("Kulit")
		_pbox(Vector3(x - 0.17 + ox, y0, z - 0.12), Vector3(x + 0.17 + ox, y0 + 0.05, z + 0.12))
		_use("Kertas")
		_pbox(Vector3(x - 0.15 + ox, y0 + 0.006, z + 0.119), Vector3(x + 0.17 + ox, y0 + 0.044, z + 0.126))
		_use("Besi")
		_pbox(Vector3(x - 0.17 + ox, y0 + 0.012, z - 0.121), Vector3(x - 0.14 + ox, y0 + 0.038, z + 0.121))   # penguat punggung buku


# =====================================================================
# AREA KASIR / MEJA TRANSAKSI (interior kanan-depan, di atas lantai Y = FY)
# Meja berbentuk L: lengan panjang sejajar X, kaki L menuju dinding depan.
# Sisi pelanggan = utara (-Z), kantong kasir = selatan (+Z).
# =====================================================================
func _kasir_dasar() -> void:
	var top := FY + 0.95   # permukaan atas meja

	# --- Meja kasir (L) ---
	_use("Meja_Kasir")
	_pbox(Vector3(0.2, FY, -1.4), Vector3(3.9, FY + 0.88, -0.65))     # badan lengan panjang
	_pbox(Vector3(0.15, FY + 0.88, -1.45), Vector3(3.95, top, -0.6))  # papan atas
	_pbox(Vector3(0.2, FY, -0.65), Vector3(0.85, FY + 0.88, 0.25))    # badan kaki L
	_pbox(Vector3(0.15, FY + 0.88, -0.6), Vector3(0.9, top, 0.25))    # papan atas kaki L
	for x in [0.4, 1.45, 2.5]:
		_pbox(Vector3(x, FY + 0.12, -0.67), Vector3(x + 0.9, FY + 0.75, -0.65))  # panel laci (sisi kasir)

	# --- Kursi kasir (menghadap utara, ke meja) ---
	_use("Kursi")
	_pbox(Vector3(1.2, FY + 0.43, -0.2), Vector3(1.6, FY + 0.47, 0.2))   # dudukan
	for lx in [1.2, 1.56]:
		_pbox(Vector3(lx, FY, -0.2), Vector3(lx + 0.04, FY + 0.43, -0.16))   # kaki depan
		_pbox(Vector3(lx, FY, 0.16), Vector3(lx + 0.04, FY + 0.9, 0.2))      # kaki belakang + tiang sandaran
	_pbox(Vector3(1.2, FY + 0.55, 0.16), Vector3(1.6, FY + 0.85, 0.2))   # sandaran

	# --- Peti kayu di dekat dinding depan ---
	_use("Peti_Kayu")
	_pbox(Vector3(2.7, FY, 0.0), Vector3(3.6, FY + 0.3, 0.28))
	_pbox(Vector3(4.5, FY, -0.1), Vector3(5.0, FY + 0.45, 0.28))

	# --- Perlengkapan di atas meja ---
	_use("Perlengkapan_Kasir")
	# timbangan logam
	_pbox(Vector3(2.17, top, -1.09), Vector3(2.33, top + 0.03, -0.97))
	_frustum("y", Vector3(2.25, 0, -1.03), top + 0.03, top + 0.3, 0.015, 0.015, 6, true, true)
	_pbox(Vector3(2.03, top + 0.3, -1.045), Vector3(2.47, top + 0.315, -1.015))
	for px in [2.05, 2.45]:
		_pbox(Vector3(px - 0.005, top + 0.135, -1.035), Vector3(px + 0.005, top + 0.3, -1.025))
		_frustum("y", Vector3(px, 0, -1.03), top + 0.12, top + 0.135, 0.08, 0.08, 10, true, true)
	# buku kas terbuka
	_pbox(Vector3(1.05, top, -1.17), Vector3(1.47, top + 0.012, -0.85))
	_pbox(Vector3(1.07, top + 0.012, -1.15), Vector3(1.255, top + 0.03, -0.87))
	_pbox(Vector3(1.265, top + 0.012, -1.15), Vector3(1.45, top + 0.03, -0.87))
	# lilin
	_frustum("y", Vector3(0.6, 0, -1.05), top, top + 0.02, 0.05, 0.05, 8, true, true)
	_frustum("y", Vector3(0.6, 0, -1.05), top + 0.02, top + 0.14, 0.02, 0.02, 8, true, true)
	# kotak koin / kasir
	_pbox(Vector3(3.0, top, -1.25), Vector3(3.4, top + 0.14, -0.95))
	_pbox(Vector3(3.0, top + 0.14, -1.25), Vector3(3.4, top + 0.2, -0.95))
	# kantong koin
	_frustum("y", Vector3(2.7, 0, -1.05), top, top + 0.1, 0.07, 0.045, 8, true, false)
	_frustum("y", Vector3(2.7, 0, -1.05), top + 0.1, top + 0.13, 0.045, 0.03, 8, false, true)
	# lonceng meja
	_frustum("y", Vector3(3.65, 0, -0.85), top, top + 0.012, 0.06, 0.06, 10, true, true)
	_frustum("y", Vector3(3.65, 0, -0.85), top + 0.012, top + 0.07, 0.05, 0.015, 10, false, true)
	# buku kedua, tinta, pena bulu di kaki L
	_pbox(Vector3(0.28, top, -0.45), Vector3(0.62, top + 0.035, -0.05))
	_frustum("y", Vector3(0.45, 0, 0.12), top, top + 0.05, 0.03, 0.03, 8, true, true)
	_pbox(Vector3(0.3, top, 0.04), Vector3(0.6, top + 0.012, 0.06))
	# barang dagangan kecil di atas peti
	for x in [2.8, 3.1, 3.4]:
		_pbox(Vector3(x, FY + 0.3, 0.04), Vector3(x + 0.2, FY + 0.4, 0.24))


# =====================================================================
# AREA PERSENJATAAN & ZIRAH (dinding belakang kanan + sudut kanan), detail lebih tinggi
# 3 rak (pedang+kapak, 2 rak busur+tabung panah), 2 dudukan zirah (torso, mengikuti referensi), 3 perisai dinding,
# tong tombak & senjata panjang. Semua menghadap +Z (ke dalam ruangan).
# =====================================================================
func _senjata() -> void:
	var z := -4.12
	var y0 := FY + 0.03                    # senjata berdiri di lantai, bersandar di balik rel rak
	_rak(0.45, 1.34, 1.0)
	_rak(1.45, 2.3, 0.9)
	_rak(2.45, 3.3, 0.9)
	_pedang_dir(Vector3(0.68, y0, z), Vector3.UP, 0.72, 0)
	_pedang_dir(Vector3(0.86, y0, z), Vector3.UP, 0.78, 1)   # pedang panjang berpommel roda
	_kapak(1.0, z, y0)
	for bx in [1.57, 1.79, 2.57, 2.79]:
		_busur(bx, z, y0 + 0.02, 0.09, 1.1)
	_tabung_panah(2.1, z - 0.05, y0)
	_tabung_panah(3.1, z - 0.05, y0)
	_zirah(3.74, -4.03, false)   # dudukan zirah: perisai kiri, pedang kanan
	_zirah(4.56, -4.03, true)    # dicerminkan: perisai kanan, pedang kiri
	_perisai(0.87, FY + 2.15, 0)
	_perisai(1.87, FY + 2.15, 1)
	_perisai(2.87, FY + 2.15, 0, -4.5, 2)   # lambang sebron (chevron)
	if DETAIL_SENJATA:
		_panji(1.37)
		_panji(2.37)
	# --- tong tombak & senjata panjang ---
	var bx := 4.6
	var bz := -2.75
	if DETAIL_TONG:
		_tong_detail(bx, FY, bz, 0.34, 0.9)
	else:
		_use("Tong")
		_tong(bx, FY, bz, 0.34, 0.9)
		_use("Besi")
		if DETAIL_SENJATA:
			for h in [0.08, 0.2, 0.62, 0.75]:
				var rr := 0.34 * (1.0 + 0.12 * (1.0 - absf(float(h) - 0.45) / 0.45)) + 0.008
				_cyl(Vector3(bx, FY + float(h), bz), Vector3(bx, FY + float(h) + 0.03, bz), rr, rr, 12, false, false)
		else:
			for h in [0.15, 0.7]:
				_cyl(Vector3(bx, FY + h, bz), Vector3(bx, FY + h + 0.04, bz), 0.362, 0.362, 12, true, true)
	var daftar := [
		[Vector2(-0.12, 0.04), Vector2(-0.26, 0.02), 2.0, 0],
		[Vector2(0.1, 0.1), Vector2(0.2, 0.22), 1.95, 0],
		[Vector2(0.0, -0.1), Vector2(0.02, -0.24), 2.1, 1],
		[Vector2(0.12, -0.08), Vector2(0.28, -0.2), 1.95, 2],
		[Vector2(-0.05, 0.12), Vector2(-0.1, 0.28), 1.7, 3]]
	for d in daftar:
		var b0: Vector2 = d[0]
		var t0: Vector2 = d[1]
		_tombak(Vector3(bx + b0.x, FY + 0.15, bz + b0.y), Vector3(bx + t0.x, FY + float(d[2]), bz + t0.y), int(d[3]))


# =====================================================================
# DETAIL DINDING (mesh terpisah "Dinding_Detail"; aktif bila BUAT_DINDING_DETAIL = true)
# Kulit batu bertingkat di pondasi, rangka kayu (half-timber) di dinding atas, lengkung batu pintu,
# bingkai/daun jendela, cerobong batu, dan rangka ujung gable. Interior: ambang, balok atas, tiang sudut.
# Surface: Batu_Dinding, Batu_Cerobong, Rangka_Kayu, Kusen, Besi.
# =====================================================================
func _dinding_detail() -> void:
	_batu_dinding()
	_rangka_kayu()
	_lengkung_pintu()
	_jendela_d()
	_cerobong_d()
	_gable_d()


# Satu baris batu kasar sepanjang dinding (sumbu u), ikatan selang-seling
func _baris_batu(axis: String, fa: float, fb: float, u0: float, u1: float, ya: float, yb: float, sd: int) -> void:
	var k := 0
	var u := u0 - 0.25 * _h(sd)
	while u < u1 - 0.001:
		var w := 0.32 + 0.3 * _h(sd + k + 1)
		var ua := maxf(u, u0)
		var ub := minf(u + w, u1)
		if ub - ua > 0.1:
			if axis == "x":
				_stone(Vector3(ua + 0.004, ya + 0.004, fa), Vector3(ub - 0.004, yb - 0.004, fb), sd * 7 + k)
			else:
				_stone(Vector3(fa, ya + 0.004, ua + 0.004), Vector3(fb, yb - 0.004, ub - 0.004), sd * 7 + k)
		u += w
		k += 1


func _batu_dinding() -> void:
	_use("Batu_Dinding")
	var rows := 5
	var rh := 1.1 / float(rows)
	for r in rows:
		var ya := -0.1 + rh * float(r)
		var yb := ya + rh
		var sd := 1000 + r * 100
		_baris_batu("x", Z1 - 0.1, Z1 + 0.02, X0 + 0.12, -2.82, ya, yb, sd)
		_baris_batu("x", Z1 - 0.1, Z1 + 0.02, -0.78, X1 - 0.12, ya, yb, sd + 20)
		_baris_batu("x", Z0 - 0.02, Z0 + 0.1, X0 + 0.12, X1 - 0.12, ya, yb, sd + 40)
		_baris_batu("z", X0 - 0.02, X0 + 0.1, Z0, Z1, ya, yb, sd + 60)
		_baris_batu("z", X1 - 0.1, X1 + 0.02, Z0, Z1, ya, yb, sd + 80)


# Rentang kedalaman (min, maks) untuk balok kayu pada dinding w: D depan, B belakang, K kiri, R kanan.
# sisi > 0 = muka luar, sisi < 0 = muka dalam.
func _ruang(w: String, sisi: int, dout: float) -> Vector2:
	var bnd := Z1
	var n := 1.0
	if w == "B":
		bnd = Z0
		n = -1.0
	elif w == "K":
		bnd = X0
		n = -1.0
	elif w == "R":
		bnd = X1
		n = 1.0
	var c0 := 0.0
	var c1 := 0.0
	if sisi > 0:
		c0 = bnd - n * 0.08
		c1 = bnd + n * dout
	else:
		c0 = (bnd - n * 0.2) + n * 0.08
		c1 = (bnd - n * 0.2) - n * dout
	return Vector2(minf(c0, c1), maxf(c0, c1))


func _bk(w: String, u0: float, u1: float, y0: float, y1: float, sisi: int, dout: float = 0.035) -> void:
	var r := _ruang(w, sisi, dout)
	if w == "D" or w == "B":
		_pbox(Vector3(u0, y0, r.x), Vector3(u1, y1, r.y))
	else:
		_pbox(Vector3(r.x, y0, u0), Vector3(r.y, y1, u1))


# Penopang miring pada bidang dinding dari (u0,y0) ke (u1,y1)
func _brace(w: String, u0: float, y0: float, u1: float, y1: float, sisi: int) -> void:
	var r := _ruang(w, sisi, 0.035)
	var c := (r.x + r.y) * 0.5
	var dep := r.y - r.x
	if w == "D" or w == "B":
		_bar(Vector3(u0, y0, c), Vector3(u1, y1, c), Vector3.BACK, dep, dep, 0.09, 0.09)
	else:
		_bar(Vector3(c, y0, u0), Vector3(c, y1, u1), Vector3.RIGHT, dep, dep, 0.09, 0.09)


func _rangka_kayu() -> void:
	_use("Rangka_Kayu")
	# tiang sudut (menonjol di muka luar dan sedikit di muka dalam)
	_pbox(Vector3(X0 - 0.035, 1.0, Z1 - 0.25), Vector3(X0 + 0.25, 3.0, Z1 + 0.035))
	_pbox(Vector3(X1 - 0.25, 1.0, Z1 - 0.25), Vector3(X1 + 0.035, 3.0, Z1 + 0.035))
	_pbox(Vector3(X0 - 0.035, 1.0, Z0 - 0.035), Vector3(X0 + 0.25, 3.0, Z0 + 0.25))
	_pbox(Vector3(X1 - 0.25, 1.0, Z0 - 0.035), Vector3(X1 + 0.035, 3.0, Z0 + 0.25))
	# ===== DEPAN (luar) =====
	for sg in [[X0 + 0.22, -2.82], [-0.78, 0.64], [0.76, X1 - 0.22]]:
		_bk("D", float(sg[0]), float(sg[1]), 1.0, 1.14, 1)
	for sg in [[X0 + 0.22, -2.7], [-0.9, 0.64], [0.76, X1 - 0.22]]:
		_bk("D", float(sg[0]), float(sg[1]), 2.86, 3.0, 1)
	_bk("D", 0.64, 0.76, 1.0, 3.0, 1)
	for x in [-3.45, -0.4, 1.15, 2.1, 2.9, 3.8]:
		_bk("D", float(x) - 0.06, float(x) + 0.06, 1.14, 2.86, 1)
	_bk("D", X0 + 0.22, -2.82, 1.95, 2.07, 1)
	_bk("D", -0.78, 0.64, 1.95, 2.07, 1)
	_brace("D", X0 + 0.22, 2.1, -3.51, 2.86, 1)
	_brace("D", -3.39, 2.86, -2.85, 2.1, 1)
	_brace("D", -0.78, 2.1, -0.46, 2.86, 1)
	_brace("D", -0.34, 2.86, 0.64, 2.0, 1)
	for x in [1.15, 2.1, 2.9, 3.8]:
		_brace("D", float(x) - 0.06, 2.4, float(x) - 0.45, 2.86, 1)
		_brace("D", float(x) + 0.06, 2.4, float(x) + 0.45, 2.86, 1)
	# ===== BELAKANG (luar) =====
	_bk("B", X0 + 0.22, X1 - 0.22, 1.0, 1.14, 1)
	_bk("B", X0 + 0.22, X1 - 0.22, 2.86, 3.0, 1)
	for x in [-3.3, 0.0, 1.4, 2.8, 4.2]:
		_bk("B", float(x) - 0.06, float(x) + 0.06, 1.14, 2.86, 1)
		_brace("B", float(x) - 0.06, 2.4, float(x) - 0.45, 2.86, 1)
		_brace("B", float(x) + 0.06, 2.4, float(x) + 0.45, 2.86, 1)
	_bk("B", X0 + 0.22, -2.3, 1.95, 2.07, 1)
	_bk("B", -0.75, X1 - 0.22, 1.95, 2.07, 1)
	_brace("B", X0 + 0.22, 2.2, X0 + 0.7, 2.86, 1)
	_brace("B", X1 - 0.22, 2.2, X1 - 0.7, 2.86, 1)
	# ===== KIRI (luar): jendela layanan Z -3.0..-0.8 =====
	_bk("K", Z0 + 0.22, -3.12, 1.0, 1.14, 1)
	_bk("K", -0.68, Z1 - 0.22, 1.0, 1.14, 1)
	_bk("K", Z0 + 0.22, Z1 - 0.22, 2.86, 3.0, 1)
	for x in [-3.8, -0.1]:
		_bk("K", float(x) - 0.06, float(x) + 0.06, 1.14, 2.86, 1)
	_bk("K", -3.12, -3.0, 1.0, 2.86, 1)
	_bk("K", -0.8, -0.68, 1.0, 2.86, 1)
	_bk("K", -3.12, -0.68, 2.1, 2.26, 1, 0.05)             # ambang atas jendela
	_bk("K", -3.12, -0.68, 0.96, 1.02, 1, 0.1)             # papan ambang bawah menonjol
	_brace("K", Z0 + 0.22, 2.1, -3.86, 2.86, 1)
	_brace("K", -3.74, 2.86, -3.12, 2.3, 1)
	_brace("K", -0.68, 2.3, -0.16, 2.86, 1)
	_brace("K", -0.04, 2.86, 0.48, 2.1, 1)
	# ===== KANAN (luar): jendela Z -1.4..-0.2 =====
	_bk("R", Z0 + 0.22, -1.52, 1.0, 1.14, 1)
	_bk("R", -0.08, Z1 - 0.22, 1.0, 1.14, 1)
	_bk("R", Z0 + 0.22, Z1 - 0.22, 2.86, 3.0, 1)
	for z in [-3.7, -2.5]:
		_bk("R", float(z) - 0.06, float(z) + 0.06, 1.14, 2.86, 1)
	_bk("R", -1.52, -1.4, 1.0, 2.86, 1)
	_bk("R", -0.2, -0.08, 1.0, 2.86, 1)
	_bk("R", -1.52, -0.08, 2.2, 2.36, 1, 0.05)
	_bk("R", -1.52, -0.08, 1.04, 1.1, 1, 0.1)
	_brace("R", Z0 + 0.22, 2.1, -3.76, 2.86, 1)
	_brace("R", -3.64, 2.86, -3.12, 2.1, 1)
	_brace("R", -2.44, 2.4, -1.9, 2.86, 1)
	# ===== MUKA DALAM: ambang, balok atas, penopang sudut =====
	for sg in [[X0 + 0.25, -2.45], [-1.15, X1 - 0.25]]:
		_bk("D", float(sg[0]), float(sg[1]), 1.0, 1.14, -1)
		_bk("D", float(sg[0]), float(sg[1]), 2.86, 3.0, -1)
	_bk("B", X0 + 0.25, X1 - 0.25, 1.0, 1.14, -1)
	_bk("B", X0 + 0.25, X1 - 0.25, 2.86, 3.0, -1)
	for sg in [[Z0 + 0.25, -3.0], [-0.8, Z1 - 0.25]]:
		_bk("K", float(sg[0]), float(sg[1]), 1.0, 1.14, -1)
	_bk("K", Z0 + 0.25, Z1 - 0.25, 2.86, 3.0, -1)
	for sg in [[Z0 + 0.25, -1.4], [-0.2, Z1 - 0.25]]:
		_bk("R", float(sg[0]), float(sg[1]), 1.0, 1.14, -1)
	_bk("R", Z0 + 0.25, Z1 - 0.25, 2.86, 3.0, -1)
	_brace("D", X0 + 0.25, 2.2, X0 + 0.75, 2.86, -1)
	_brace("D", X1 - 0.25, 2.2, X1 - 0.75, 2.86, -1)
	_brace("B", X0 + 0.25, 2.2, X0 + 0.75, 2.86, -1)
	_brace("B", X1 - 0.25, 2.2, X1 - 0.75, 2.86, -1)
	_brace("K", Z0 + 0.25, 2.2, Z0 + 0.75, 2.86, -1)
	_brace("K", Z1 - 0.25, 2.2, Z1 - 0.75, 2.86, -1)
	_brace("R", Z0 + 0.25, 2.2, Z0 + 0.75, 2.86, -1)
	_brace("R", Z1 - 0.25, 2.2, Z1 - 0.75, 2.86, -1)


# Lengkung batu pintu: batu baji, batu kunci, isian sudut, dan batu sudut di tiang pintu
func _lengkung_pintu() -> void:
	_use("Batu_Dinding")
	var cx := -1.8
	var cy := 2.3
	var rin := 0.65
	var n := 9
	for i in n:
		var a0 := PI * float(i) / float(n) + 0.012
		var a1 := PI * float(i + 1) / float(n) - 0.012
		var ro := 0.87 + 0.03 * (_h(i + 1200) - 0.5)
		if i == 4:
			ro = 0.95
		var pts := [Vector2(rin * cos(a0), rin * sin(a0)), Vector2(ro * cos(a0), ro * sin(a0)),
				Vector2(ro * cos(a1), ro * sin(a1)), Vector2(rin * cos(a1), rin * sin(a1))]
		_ext(pts, Vector3(cx, cy, 0.585), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.27)
	for side in [-1.0, 1.0]:
		var sf: float = side
		for c in 5:
			var ya := cy + 0.13 * float(c)
			var dx := sqrt(maxf(rin * rin - (ya - cy) * (ya - cy), 0.0))
			var xin := cx + sf * dx
			var xout := cx + sf * rin
			if absf(xin - xout) > 0.03:
				_stone(Vector3(minf(xin, xout), ya + 0.004, 0.46), Vector3(maxf(xin, xout), ya + 0.126, 0.72), 1300 + c + int(sf) * 7)
		for c in 10:
			var ya2 := -0.1 + 0.24 * float(c)
			var w := 0.22 if c % 2 == 0 else 0.36
			var xe := cx + sf * rin
			var x2 := xe + sf * w
			_stone(Vector3(minf(xe, x2), ya2 + 0.004, 0.45), Vector3(maxf(xe, x2), ya2 + 0.236, 0.72), 1400 + c * 3 + int(sf))


# Daun jendela kanan (terbuka menempel di dinding): papan, palang, diagonal, engsel
func _jendela_d() -> void:
	_use("Kusen")
	for lf in [[-2.02, -1.52, -1.52], [-0.08, 0.42, -0.08]]:
		var z0: float = lf[0]
		var z1: float = lf[1]
		var pw := (z1 - z0) / 3.0
		for k in 3:
			_pbox(Vector3(X1 + 0.02, 1.1, z0 + pw * float(k) + 0.004), Vector3(X1 + 0.045, 2.2, z0 + pw * float(k + 1) - 0.004))
		_pbox(Vector3(X1 + 0.045, 1.25, z0), Vector3(X1 + 0.065, 1.33, z1))
		_pbox(Vector3(X1 + 0.045, 1.97, z0), Vector3(X1 + 0.065, 2.05, z1))
		_bar(Vector3(X1 + 0.055, 1.29, z0), Vector3(X1 + 0.055, 2.01, z1), Vector3.RIGHT, 0.02, 0.02, 0.07, 0.07)
	_use("Besi")
	for hz in [-1.52, -0.08]:
		for hy in [1.29, 2.01]:
			_frustum("y", Vector3(X1 + 0.07, 0, float(hz)), float(hy) - 0.05, float(hy) + 0.05, 0.015, 0.015, 5, true, true)


# Cerobong luar dari batu bersusun (inti dikecilkan di _run, kulit batu menyamai ukuran asli)
func _cerobong_d() -> void:
	_use("Batu_Cerobong")
	var rows := 14
	var rh := 3.6 / float(rows)
	for r in rows:
		var ya := -0.1 + rh * float(r)
		var yb := ya + rh
		var sd := 1500 + r * 10
		var cuts: Array = [0.0, 0.28 + 0.1 * _h(sd), 0.62 + 0.1 * _h(sd + 1), 1.0]
		for c in 3:
			_stone(Vector3(-2.275 + 1.5 * float(cuts[c]) + 0.003, ya + 0.003, -5.5), Vector3(-2.275 + 1.5 * float(cuts[c + 1]) - 0.003, yb - 0.003, -5.4), sd + c)
		_stone(Vector3(-2.275, ya + 0.003, -5.397), Vector3(-2.175, yb - 0.003, -4.7), sd + 5)
		_stone(Vector3(-0.875, ya + 0.003, -5.397), Vector3(-0.775, yb - 0.003, -4.7), sd + 6)
	for r in 8:
		var ya2 := 3.5 + 0.25 * float(r)
		var yb2 := ya2 + 0.25
		var sd2 := 1700 + r * 10
		var cut := -2.025 + 1.0 * (0.35 + 0.3 * _h(sd2))
		_stone(Vector3(-2.025 + 0.003, ya2 + 0.003, -5.5), Vector3(cut - 0.003, yb2 - 0.003, -5.4), sd2)
		_stone(Vector3(cut + 0.003, ya2 + 0.003, -5.5), Vector3(-1.025 - 0.003, yb2 - 0.003, -5.4), sd2 + 1)
		_stone(Vector3(-2.025, ya2 + 0.003, -5.397), Vector3(-1.925, yb2 - 0.003, -4.5), sd2 + 2)
		_stone(Vector3(-1.125, ya2 + 0.003, -5.397), Vector3(-1.025, yb2 - 0.003, -4.5), sd2 + 3)
		_stone(Vector3(-1.925, ya2 + 0.003, -4.6), Vector3(-1.125, yb2 - 0.003, -4.5), sd2 + 4)
	# tutup cerobong dengan lubang asap
	_pbox(Vector3(-2.1, 5.5, -5.57), Vector3(-0.95, 5.58, -5.35))
	_pbox(Vector3(-2.1, 5.5, -4.65), Vector3(-0.95, 5.58, -4.43))
	_pbox(Vector3(-2.1, 5.5, -5.35), Vector3(-1.9, 5.58, -4.65))
	_pbox(Vector3(-1.15, 5.5, -5.35), Vector3(-0.95, 5.58, -4.65))


# Rangka ujung gable depan: balok ikat, tiang raja, penopang, tiang, dan papan angin
func _gable_d() -> void:
	_use("Rangka_Kayu")
	var zc := 0.72
	_bar(Vector3(-4.0, 3.37, zc), Vector3(0.4, 3.37, zc), Vector3.BACK, 0.05, 0.05, 0.14, 0.14)
	_bar(Vector3(-1.8, 3.44, zc), Vector3(-1.8, 4.5, zc), Vector3.BACK, 0.05, 0.05, 0.12, 0.12)
	_bar(Vector3(-1.86, 4.2, zc), Vector3(-2.7, 3.44, zc), Vector3.BACK, 0.05, 0.05, 0.09, 0.09)
	_bar(Vector3(-1.74, 4.2, zc), Vector3(-0.9, 3.44, zc), Vector3.BACK, 0.05, 0.05, 0.09, 0.09)
	for x in [-3.0, -0.6]:
		_bar(Vector3(float(x), 3.44, zc), Vector3(float(x), 4.1, zc), Vector3.BACK, 0.05, 0.05, 0.1, 0.1)
	_bar(Vector3(-4.7, 3.0, 1.2), Vector3(-1.8, 5.0, 1.2), Vector3.BACK, 0.04, 0.04, 0.2, 0.2)      # papan angin kiri
	_bar(Vector3(1.1, 3.0, 1.2), Vector3(-1.8, 5.0, 1.2), Vector3.BACK, 0.04, 0.04, 0.2, 0.2)       # papan angin kanan
	_ellip(Vector3(-1.8, 5.05, 1.2), 0.04, 0.04, 0.04, 5, 3)


# =====================================================================
# EXTERIOR -- VERSI DETAIL (aktif bila DETAIL_EXTERIOR = true)
# Mencakup exterior toko bahan makanan (kiri-depan), teras/bengkel (kanan-depan), batu tepi & paving plot.
# =====================================================================
func _exterior() -> void:
	if DETAIL_EXTERIOR:
		_exterior_detail()
	else:
		_exterior_dasar()


func _bengkel() -> void:
	if DETAIL_EXTERIOR:
		_bengkel_detail()
	else:
		_bengkel_dasar()


func _exterior_detail() -> void:
	# --- peti papan bertumpuk (sudut kiri-belakang) + peti roti di bawah kanopi ---
	_peti_papan(-4.85, -4.55, -4.25, -3.95, 0.0, 0.6, false)
	_peti_papan(-4.85, -3.9, -4.25, -3.3, 0.0, 0.6, false)
	_peti_papan(-4.8, -4.5, -4.3, -4.0, 0.6, 0.5, false)
	_peti_papan(-4.8, -2.6, -4.25, -2.0, 0.0, 0.35, true)
	_use("Makanan")
	for k in 4:
		_ellip(Vector3(-4.52, 0.1, -2.5 + 0.13 * float(k)), 0.14, 0.05, 0.05, 8, 3)
	for k in 2:
		_ellip(Vector3(-4.52, 0.18, -2.44 + 0.13 * float(k)), 0.14, 0.05, 0.05, 8, 3)
	_meja_buah_d()
	# --- gentong persediaan bertutup ---
	_tong_detail(-4.55, 0.0, 1.62, 0.34, 0.9, 1, 12, 5)
	_tong_detail(-3.8, 0.0, 1.08, 0.34, 0.9, 1, 12, 5)
	# --- undakan batu pintu masuk dari batu-batu terpisah ---
	_use("Batu")
	var wx := [0.4, 0.5, 0.45, 0.45]
	var xa := -2.7
	for k in 4:
		_stone(Vector3(xa + 0.004, 0.0, 0.7), Vector3(xa + float(wx[k]) - 0.004, 0.12, 1.5), 600 + k)
		xa += float(wx[k])
	# --- lentera di atas pintu + papan gantung toko ---
	_use("Besi")
	_bar(Vector3(-1.8, 2.7, 0.7), Vector3(-1.8, 2.7, 1.2), Vector3.UP, 0.03, 0.03, 0.03, 0.03)
	_bar(Vector3(-1.8, 2.45, 0.7), Vector3(-1.8, 2.66, 1.1), Vector3.RIGHT, 0.02, 0.02, 0.025, 0.025)
	_cyl(Vector3(-1.8, 2.7, 1.1), Vector3(-1.8, 2.62, 1.1), 0.004, 0.004, 4, true, true)
	_lentera(-1.8, 2.3, 1.1)
	_papan_gantung(-0.7)
	# --- kanopi: penyangga, tiang gulung, rusuk, dan rumbai ---
	_kanopi_d()
	# --- tiang lentera sudut kiri-belakang dan kiri-depan, palang tambat kuda ---
	_tiang_lentera_d(-5.7, -4.6, 1.0)
	_tiang_lentera_d(-5.8, 4.1, 1.0)
	_tambat(-4.2, -1.8, 4.6)


# Peti papan tertutup/terbuka: papan bercelah, tiang sudut, penguat bersilang, tutup
func _peti_papan(x0: float, z0: float, x1: float, z1: float, yb: float, h: float, buka: bool) -> void:
	_use("Peti_Kayu")
	_pbox(Vector3(x0, yb, z0), Vector3(x1, yb + 0.03, z1))
	for px in [x0, x1 - 0.04]:
		for pz in [z0, z1 - 0.04]:
			_pbox(Vector3(px, yb, pz), Vector3(px + 0.04, yb + h, pz + 0.04))
	var n := 3
	var sh := (h - 0.05) / float(n)
	for i in n:
		var ya := yb + 0.03 + sh * float(i)
		_pbox(Vector3(x0 + 0.04, ya, z0), Vector3(x1 - 0.04, ya + sh - 0.012, z0 + 0.018))
		_pbox(Vector3(x0 + 0.04, ya, z1 - 0.018), Vector3(x1 - 0.04, ya + sh - 0.012, z1))
		_pbox(Vector3(x0, ya, z0 + 0.04), Vector3(x0 + 0.018, ya + sh - 0.012, z1 - 0.04))
		_pbox(Vector3(x1 - 0.018, ya, z0 + 0.04), Vector3(x1, ya + sh - 0.012, z1 - 0.04))
	_bar(Vector3(x0 + 0.04, yb + 0.05, z1 + 0.006), Vector3(x1 - 0.04, yb + h - 0.03, z1 + 0.006), Vector3.BACK, 0.012, 0.012, 0.035, 0.035)    # penguat bersilang depan
	_bar(Vector3(x0 + 0.04, yb + 0.05, z0 - 0.006), Vector3(x1 - 0.04, yb + h - 0.03, z0 - 0.006), Vector3.BACK, 0.012, 0.012, 0.035, 0.035)    # penguat bersilang belakang
	if not buka:
		_pbox(Vector3(x0 - 0.005, yb + h, z0 - 0.005), Vector3(x1 + 0.005, yb + h + 0.025, z1 + 0.005))                                  # tutup peti
		_pbox(Vector3(x0 + 0.08, yb + h + 0.025, z0 + 0.0), Vector3(x0 + 0.12, yb + h + 0.04, z1))                                       # palang tutup
		_pbox(Vector3(x1 - 0.12, yb + h + 0.025, z0 + 0.0), Vector3(x1 - 0.08, yb + h + 0.04, z1))


# ---------- Meja peti buah & sayuran (kiri-depan, menempel dinding kiri) ----------
func _meja_buah_d() -> void:
	var x0 := -4.9
	var x1 := -4.25
	var z0 := -0.1
	var z1 := 1.2
	var ty := 0.86
	_use("Meja_Kayu")
	var wd := (x1 - x0) / 3.0
	for k in 3:
		_pbox(Vector3(x0 + wd * float(k) + 0.002, 0.8, z0), Vector3(x0 + wd * float(k + 1) - 0.002, ty, z1))
	_pbox(Vector3(x0 + 0.03, 0.72, z0 + 0.02), Vector3(x1 - 0.03, 0.8, z0 + 0.045))
	_pbox(Vector3(x0 + 0.03, 0.72, z1 - 0.045), Vector3(x1 - 0.03, 0.8, z1 - 0.02))
	_pbox(Vector3(x0 + 0.02, 0.72, z0 + 0.045), Vector3(x0 + 0.045, 0.8, z1 - 0.045))
	_pbox(Vector3(x1 - 0.045, 0.72, z0 + 0.045), Vector3(x1 - 0.02, 0.8, z1 - 0.045))
	for lx in [x0 + 0.05, x1 - 0.05]:
		for lz in [z0 + 0.05, z1 - 0.05]:
			_kaki_meja_y(lx, lz, 0.0)
	_pbox(Vector3(x0 + 0.05, 0.25, z0 + 0.05), Vector3(x1 - 0.05, 0.28, z1 - 0.05))
	_use("Kain")
	_pbox(Vector3(x0 + 0.05, ty, z0 + 0.05), Vector3(x1 - 0.05, ty + 0.006, z1 - 0.05))
	_pbox(Vector3(x0 + 0.05, ty - 0.12, z1 - 0.056), Vector3(x1 - 0.05, ty + 0.006, z1 - 0.05))
	_keranjang(-4.58, ty, 0.4, 0.17, 0.12)
	_use("Makanan")
	for i in 7:
		var a := TAU * float(i) / 7.0
		_ellip(Vector3(-4.58 + cos(a) * 0.08, ty + 0.14, 0.4 + sin(a) * 0.08), 0.034, 0.032, 0.034, 6, 3)
	_ellip(Vector3(-4.58, ty + 0.18, 0.4), 0.034, 0.032, 0.034, 6, 3)
	_toples(-4.7, ty, 0.92, 0.05, 0.12)
	_toples(-4.45, ty, 0.98, 0.05, 0.14)
	_toples(-4.62, ty, 1.07, 0.045, 0.11)
	_use("Meja_Kayu")                                                                    # papan harga kecil
	_pbox(Vector3(-4.34, ty, 0.05), Vector3(-4.32, ty + 0.26, 0.07))
	_pbox(Vector3(-4.4, ty + 0.16, 0.0), Vector3(-4.3, ty + 0.26, 0.12))
	_keranjang(-4.58, 0.28, 0.5, 0.15, 0.12)                                              # keranjang umbi di rak bawah
	_use("Makanan")
	_ellip(Vector3(-4.58, 0.43, 0.5), 0.12, 0.05, 0.12, 6, 3)
	for i in 4:
		var a2 := TAU * float(i) / 4.0
		_ellip(Vector3(-4.58 + cos(a2) * 0.05, 0.49, 0.5 + sin(a2) * 0.05), 0.04, 0.035, 0.04, 6, 3)


# ---------- Lentera kaca berbingkai (alas di y, tinggi 0.34 + atap) ----------
func _lentera(x: float, y: float, z: float) -> void:
	_use("Besi")
	_pbox(Vector3(x - 0.1, y, z - 0.1), Vector3(x + 0.1, y + 0.02, z + 0.1))
	_pbox(Vector3(x - 0.1, y + 0.32, z - 0.1), Vector3(x + 0.1, y + 0.34, z + 0.1))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_pbox(Vector3(x + float(sx) * 0.09 - 0.008, y + 0.02, z + float(sz) * 0.09 - 0.008), Vector3(x + float(sx) * 0.09 + 0.008, y + 0.32, z + float(sz) * 0.09 + 0.008))
	_cyl(Vector3(x, y + 0.34, z), Vector3(x, y + 0.44, z), 0.14, 0.02, 4, true, true)
	_ellip(Vector3(x, y + 0.46, z), 0.025, 0.025, 0.025, 5, 3)
	_use("Kaca")
	_pbox(Vector3(x - 0.085, y + 0.02, z - 0.092), Vector3(x + 0.085, y + 0.32, z - 0.088))
	_pbox(Vector3(x - 0.085, y + 0.02, z + 0.088), Vector3(x + 0.085, y + 0.32, z + 0.092))
	_pbox(Vector3(x - 0.092, y + 0.02, z - 0.085), Vector3(x - 0.088, y + 0.32, z + 0.085))
	_pbox(Vector3(x + 0.088, y + 0.02, z - 0.085), Vector3(x + 0.092, y + 0.32, z + 0.085))
	_use("Lilin")
	_cyl(Vector3(x, y + 0.02, z), Vector3(x, y + 0.1, z), 0.015, 0.015, 6, false, true)
	_use("Api")
	_cyl(Vector3(x, y + 0.1, z), Vector3(x, y + 0.17, z), 0.02, 0.003, 5, true, true)


# ---------- Tiang lentera detail: alas batu, tiang segi delapan, lengan bersiku, lentera ----------
func _tiang_lentera_d(px: float, pz: float, sx: float) -> void:
	var sd := int(absf(px) * 10.0)
	_use("Batu")
	_stone(Vector3(px - 0.17, 0.0, pz - 0.17), Vector3(px + 0.17, 0.12, pz + 0.17), 700 + sd)
	_stone(Vector3(px - 0.14, 0.12, pz - 0.14), Vector3(px + 0.14, 0.24, pz + 0.14), 710 + sd)
	_use("Tiang_Lentera")
	_frustum("y", Vector3(px, 0, pz), 0.24, 2.7, 0.09, 0.065, 8, false, false)
	for yb in [0.3, 1.2, 2.55]:
		var rr := 0.09 - 0.025 * (float(yb) - 0.24) / 2.46 + 0.014
		_frustum("y", Vector3(px, 0, pz), float(yb), float(yb) + 0.04, rr, rr, 8, true, true)
	_ellip(Vector3(px, 2.72, pz), 0.075, 0.05, 0.075, 8, 3)
	var xa: float = px + sx * 0.7
	_bar(Vector3(px, 2.49, pz), Vector3(xa, 2.49, pz), Vector3.UP, 0.03, 0.03, 0.03, 0.03)              # lengan
	_bar(Vector3(px + sx * 0.05, 2.12, pz), Vector3(px + sx * 0.45, 2.46, pz), Vector3.BACK, 0.02, 0.02, 0.025, 0.025)   # penyangga miring
	_ellip(Vector3(px + sx * 0.25, 2.28, pz), 0.035, 0.035, 0.012, 6, 3)                                  # ikal hias
	_ellip(Vector3(xa + sx * 0.02, 2.49, pz), 0.02, 0.02, 0.02, 5, 3)
	var xl: float = px + sx * 0.62
	_cyl(Vector3(xl, 2.48, pz), Vector3(xl, 2.44, pz), 0.004, 0.004, 4, true, true)
	_lentera(xl, 2.1, pz)


# ---------- Papan gantung toko (besi tempa + papan berlambang) ----------
func _papan_gantung(x: float) -> void:
	_use("Besi")
	_bar(Vector3(x, 2.55, 0.7), Vector3(x, 2.55, 1.28), Vector3.UP, 0.03, 0.03, 0.03, 0.03)
	_bar(Vector3(x, 2.15, 0.7), Vector3(x, 2.5, 1.1), Vector3.RIGHT, 0.02, 0.02, 0.025, 0.025)
	_ellip(Vector3(x, 2.33, 0.92), 0.012, 0.04, 0.04, 6, 3)
	_ellip(Vector3(x, 2.55, 1.3), 0.018, 0.018, 0.018, 5, 3)
	for zc in [1.08, 1.22]:
		_cyl(Vector3(x, 2.54, float(zc)), Vector3(x, 2.42, float(zc)), 0.004, 0.004, 4, true, true)
	_use("Rak_Kayu")
	_ext(_heater(0.5), Vector3(x, 2.3, 1.15), Vector3.BACK, Vector3.UP, Vector3.RIGHT, 0.03)
	_use("Perisai_Lambang")
	for sg in [-1.0, 1.0]:
		_ext(_heater(0.38), Vector3(x + float(sg) * 0.018, 2.31, 1.15), Vector3.BACK, Vector3.UP, Vector3.RIGHT, 0.008)
	_use("Makanan")
	_ellip(Vector3(x + 0.025, 2.34, 1.15), 0.01, 0.045, 0.07, 6, 3)                       # roti pada papan
	_use("Besi")
	_bar(Vector3(x + 0.032, 2.2, 1.09), Vector3(x + 0.032, 2.4, 1.21), Vector3.RIGHT, 0.012, 0.012, 0.012, 0.012)   # pedang bersilang
	_bar(Vector3(x + 0.032, 2.2, 1.21), Vector3(x + 0.032, 2.4, 1.09), Vector3.RIGHT, 0.012, 0.012, 0.012, 0.012)


# ---------- Kanopi bergaris (di dinding kiri): rusuk, rumbai, penyangga ----------
func _kanopi_d() -> void:
	_use("Kain")
	for k in 7:
		var zz := -3.3 + 2.8 * float(k) / 6.0
		_bar(Vector3(-4.2, 2.312, zz), Vector3(-5.2, 1.912, zz), Vector3.BACK, 0.02, 0.02, 0.012, 0.012)    # rusuk garis kanopi
	for k in 5:
		var zc := -3.3 + 0.28 + 0.56 * float(k)
		_ellip(Vector3(-5.2, 1.87, zc), 0.012, 0.09, 0.27, 8, 3)                                      # rumbai bergelombang
	_use("Besi")
	_frustum("z", Vector3(-4.19, 2.28, 0), -3.35, -0.45, 0.018, 0.018, 6, true, true)                   # tiang gulung di dinding
	for zz in [-3.2, -0.6]:
		_bar(Vector3(-4.2, 1.5, float(zz)), Vector3(-5.15, 1.88, float(zz)), Vector3.BACK, 0.025, 0.025, 0.025, 0.025)   # lengan penyangga
		_pbox(Vector3(-4.2, 1.44, float(zz) - 0.03), Vector3(-4.17, 1.56, float(zz) + 0.03))


# ---------- Palang tambat kuda: dua tiang, dua rel, tali ----------
func _tambat(xa: float, xb: float, z: float) -> void:
	_use("Rak_Kayu")
	for px in [xa, xb]:
		_frustum("y", Vector3(float(px), 0, z), 0.0, 1.05, 0.055, 0.045, 8, true, false)
		_ellip(Vector3(float(px), 1.06, z), 0.05, 0.03, 0.05, 6, 3)
	_frustum("x", Vector3(0, 0.95, z), xa, xb, 0.04, 0.04, 8, true, true)
	_frustum("x", Vector3(0, 0.55, z), xa, xb, 0.03, 0.03, 8, true, true)
	_use("Besi")
	for px in [xa, xb]:
		_frustum("y", Vector3(float(px), 0, z), 0.93, 0.97, 0.062, 0.062, 8, true, true)               # cincin besi pengikat
		_frustum("y", Vector3(float(px), 0, z), 0.53, 0.57, 0.056, 0.056, 8, true, true)
	_use("Tali")
	var xm := (xa + xb) * 0.5
	_cyl(Vector3(xm, 0.95, z), Vector3(xm, 0.55, z), 0.012, 0.012, 5, true, true)
	_ellip(Vector3(xm, 0.52, z), 0.035, 0.035, 0.035, 6, 3)
	_ellip(Vector3(xm, 0.7, z), 0.06, 0.06, 0.012, 8, 3)


# ---------- Teras & bengkel (kanan-depan) ----------
func _bengkel_detail() -> void:
	# karung terbuka/terikat di dasar dinding depan + sekop bersandar
	for p in [[Vector2(-0.55, 0.98), true], [Vector2(-0.1, 1.0), false], [Vector2(-0.33, 1.45), true]]:
		var pp: Vector2 = p[0]
		_karung_d(pp.x, 0.0, pp.y, bool(p[1]))
	var sb := Vector3(0.3, 0.0, 1.25)
	var st_ := Vector3(0.32, 1.35, 0.8)
	var sd := (st_ - sb).normalized()
	_use("Kayu_Senjata")
	_cyl(sb + sd * 0.2, st_, 0.016, 0.016, 6, true, true)
	_bar(st_ + Vector3(-0.06, 0.02, 0.0), st_ + Vector3(0.06, 0.02, 0.0), Vector3.UP, 0.016, 0.016, 0.016, 0.016)     # pegangan T
	_use("Besi")
	_ext_dir([Vector2(-0.07, 0.0), Vector2(0.07, 0.0), Vector2(0.08, 0.12), Vector2(0.0, 0.25), Vector2(-0.08, 0.12)],
			sb + sd * 0.25, -sd, Vector3.RIGHT, 0.012)
	_bar(sb + sd * 0.2, sb + sd * 0.05, Vector3.RIGHT, 0.02, 0.02, 0.016, 0.016)                                       # rusuk tengah bilah
	# tong polos bertutup + peti papan
	_tong_detail(5.8, 0.0, 1.15, 0.34, 0.9, 1, 12, 5)
	_peti_papan(5.45, 3.3, 5.95, 3.8, 0.0, 0.45, false)
	# perisai di dinding teras
	_perisai(1.7, 2.0, 0, 0.7)
	_perisai(2.5, 2.0, 1, 0.7)
	_perisai(3.3, 2.0, 0, 0.7, 2)
	# rak pedang gaya rustik di bawah teras (3 pedang)
	_rak(1.15, 2.05, 1.0, [], 1.8, 0.0)
	for k in 3:
		_pedang_dir(Vector3(1.38 + 0.22 * float(k), 0.03, 1.8), Vector3.UP, 0.72 + 0.06 * float(k % 2), k % 2)
	# papan perkakas di dinding teras, landasan tempa, peti perkakas, keranjang kayu bakar
	_papan_perkakas(4.55)
	_landasan(4.35, 2.55)
	_peti_perkakas(1.5, 3.5)
	_keranjang(2.15, 0.0, 3.5, 0.26, 0.35)
	_use("Kayu_Bakar")
	for k in 5:
		var ox := 2.15 + (float(k) - 2.0) * 0.06
		var oz := 3.5 + float(k % 2) * 0.05 - 0.02
		_cyl(Vector3(ox, 0.3, oz), Vector3(ox + (float(k) - 2.0) * 0.02, 0.75 + float(k % 3) * 0.05, oz), 0.013, 0.013, 5, true, true)
	# bak air: gentong terbuka berair + gayung
	var wx := 5.0
	var wz := 3.95
	_tong_detail(wx, 0.0, wz, 0.34, 0.9, 2, 12, 5)
	_use("Besi")
	_cyl(Vector3(wx + 0.05, 0.93, wz + 0.05), Vector3(wx + 0.42, 1.2, wz + 0.26), 0.012, 0.012, 6, true, true)
	_cyl(Vector3(wx + 0.05, 0.9, wz + 0.05), Vector3(wx + 0.05, 0.96, wz + 0.05), 0.06, 0.075, 8, true, true)
	# tiang lentera kanan-depan
	_tiang_lentera_d(5.7, 4.15, -1.0)


# Papan perkakas di dinding teras: papan, palang, kait, palu, tang, gergaji
func _papan_perkakas(cx: float) -> void:
	var zw := 0.7
	_use("Rak_Kayu")
	for k in 5:
		_pbox(Vector3(cx - 0.5 + 0.2 * float(k) + 0.004, 1.0, zw), Vector3(cx - 0.3 + 0.2 * float(k) - 0.004, 2.0, zw + 0.03))
	_pbox(Vector3(cx - 0.5, 1.2, zw + 0.03), Vector3(cx + 0.5, 1.26, zw + 0.045))
	_pbox(Vector3(cx - 0.5, 1.8, zw + 0.03), Vector3(cx + 0.5, 1.86, zw + 0.045))
	_use("Besi")
	for k in 5:
		var hx := cx - 0.4 + 0.2 * float(k)
		_cyl(Vector3(hx, 1.78, zw + 0.045), Vector3(hx, 1.78, zw + 0.09), 0.008, 0.008, 5, true, true)              # kait
	_use("Kayu_Senjata")
	_cyl(Vector3(cx - 0.4, 1.76, zw + 0.09), Vector3(cx - 0.4, 1.34, zw + 0.09), 0.012, 0.012, 6, true, true)     # gagang palu
	_use("Besi")
	_pbox(Vector3(cx - 0.46, 1.28, zw + 0.065), Vector3(cx - 0.34, 1.36, zw + 0.115))                           # kepala palu
	_bar(Vector3(cx - 0.2, 1.76, zw + 0.09), Vector3(cx - 0.24, 1.3, zw + 0.09), Vector3.BACK, 0.012, 0.012, 0.02, 0.02)  # tang
	_bar(Vector3(cx - 0.2, 1.76, zw + 0.09), Vector3(cx - 0.16, 1.3, zw + 0.09), Vector3.BACK, 0.012, 0.012, 0.02, 0.02)
	_ext([Vector2(-0.03, 0.0), Vector2(0.03, 0.0), Vector2(0.025, -0.46), Vector2(-0.025, -0.46)], Vector3(cx + 0.2, 1.78, zw + 0.09), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.004)   # bilah gergaji
	_use("Kayu_Senjata")
	_pbox(Vector3(cx + 0.17, 1.78, zw + 0.075), Vector3(cx + 0.23, 1.86, zw + 0.105))                            # pegangan gergaji


# ---------- Batu tepi plot (melengkung di sudut) dan paving ----------
func _tanah() -> void:
	_use("Batu_Tepi")
	var hx := 6.5
	var hz := 5.25
	var rc := 0.9
	var k := 0
	for sg in [-1.0, 1.0]:
		var zc: float = float(sg) * (hz - 0.15)
		var x := -hx + rc
		while x < hx - rc - 0.05:
			var w := 0.34 + 0.2 * _h(k)
			if x + w > hx - rc:
				w = hx - rc - x
			var hh := 0.11 + 0.08 * _h(k + 50)
			_stone(Vector3(x + 0.004, -0.1, zc - 0.15), Vector3(x + w - 0.004, hh, zc + 0.15), 800 + k)
			x += w
			k += 1
		var xc: float = float(sg) * (hx - 0.15)
		var z := -hz + rc
		while z < hz - rc - 0.05:
			var w2 := 0.34 + 0.2 * _h(k)
			if z + w2 > hz - rc:
				w2 = hz - rc - z
			var hh2 := 0.11 + 0.08 * _h(k + 50)
			_stone(Vector3(xc - 0.15, -0.1, z + 0.004), Vector3(xc + 0.15, hh2, z + w2 - 0.004), 800 + k)
			z += w2
			k += 1
	for cn in [[1.0, 1.0, 0.0], [-1.0, 1.0, 90.0], [-1.0, -1.0, 180.0], [1.0, -1.0, 270.0]]:
		var ccx: float = float(cn[0]) * (hx - rc)
		var ccz: float = float(cn[1]) * (hz - rc)
		var th0 := deg_to_rad(float(cn[2]))
		for i in 6:
			var ta := th0 + (PI * 0.5) * float(i) / 6.0
			var tb := th0 + (PI * 0.5) * float(i + 1) / 6.0
			var hh3 := 0.11 + 0.08 * _h(k + 50)
			var rm := rc - 0.15
			_bar(Vector3(ccx + cos(ta) * rm, (hh3 - 0.1) * 0.5, ccz + sin(ta) * rm), Vector3(ccx + cos(tb) * rm, (hh3 - 0.1) * 0.5, ccz + sin(tb) * rm),
					Vector3(cos((ta + tb) * 0.5), 0.0, sin((ta + tb) * 0.5)), 0.3, 0.3, hh3 + 0.1, hh3 + 0.1)
			k += 1
	_use("Batu_Lantai")
	var n := 0
	for rg in [[-3.6, 1.2, 1.5, 4.85], [1.2, 5.4, 0.8, 3.05]]:
		var zr: float = float(rg[2])
		var row := 0
		while zr < float(rg[3]) - 0.05:
			var rh := 0.38 + 0.18 * _h(row + 300 + n)
			if zr + rh > float(rg[3]):
				rh = float(rg[3]) - zr
			var xr: float = float(rg[0]) - 0.3 * _h(row + 500)
			while xr < float(rg[1]):
				var w3 := 0.4 + 0.3 * _h(n * 3 + 7)
				var xe := minf(xr + w3, float(rg[1]))
				if xe - xr > 0.12:
					_stone(Vector3(maxf(xr, float(rg[0])) + 0.01, -0.06, zr + 0.01), Vector3(xe - 0.01, 0.025, zr + rh - 0.01), 900 + n)
				xr += w3
				n += 1
			zr += rh
			row += 1


# ---------- Gentong tombak: berongga, tersusun dari papan melengkung (stave) ----------
# Terbuka di atas; senjata panjang berdiri di dalamnya. r = jari-jari ujung, h = tinggi; perut gentong 12% lebih lebar.
func _tong_detail(cx: float, y: float, cz: float, r: float, h: float, mode: int = 0, n: int = 14, m: int = 6) -> void:
	# mode 0 = terbuka (isi senjata), 1 = bertutup papan, 2 = terbuka berisi air
	_use("Tong")
	_tong_stave(cx, y, cz, r, h, n, m, 0.028)
	_frustum("y", Vector3(cx, 0, cz), y + 0.09, y + 0.13, 0.33, 0.33, 14, true, true)         # alas dalam (kepala gentong)
	for dd in [-0.11, 0.0, 0.11]:                                                              # sambungan papan alas
		var hl := sqrt(0.33 * 0.33 - float(dd) * float(dd)) - 0.01
		_bar(Vector3(cx - hl, y + 0.132, cz + float(dd)), Vector3(cx + hl, y + 0.132, cz + float(dd)), Vector3.BACK, 0.008, 0.008, 0.004, 0.004)
	if mode == 1:
		_frustum("y", Vector3(cx, 0, cz), y + h - 0.045, y + h - 0.015, 0.31, 0.31, 14, true, true)       # tutup papan
		for dd in [-0.1, 0.0, 0.1]:
			var hl2 := sqrt(0.31 * 0.31 - float(dd) * float(dd)) - 0.01
			_bar(Vector3(cx - hl2, y + h - 0.0135, cz + float(dd)), Vector3(cx + hl2, y + h - 0.0135, cz + float(dd)), Vector3.BACK, 0.008, 0.008, 0.004, 0.004)
		_bar(Vector3(cx - 0.25, y + h - 0.012, cz - 0.03), Vector3(cx + 0.25, y + h - 0.012, cz - 0.03), Vector3.BACK, 0.05, 0.05, 0.02, 0.02)   # palang pengikat tutup
	elif mode == 2:
		_use("Air")
		_frustum("y", Vector3(cx, 0, cz), y + h - 0.08, y + h - 0.07, 0.32, 0.32, 14, true, true)         # permukaan air
	_use("Besi")
	for f in [0.06, 0.2, 0.8, 0.94]:                                                           # empat gelang besi
		var t := float(f)
		var ro := r * (1.0 + 0.12 * (1.0 - pow(2.0 * t - 1.0, 2.0)))
		_cincin_y(cx, cz, y + h * t - 0.0175, y + h * t + 0.0175, ro + 0.016, ro - 0.002, n)
	var rt := r * (1.0 + 0.12 * (1.0 - pow(2.0 * 0.94 - 1.0, 2.0))) + 0.019
	for k in 7:                                                                                # paku keling pada gelang atas
		var a := TAU * (float(k) + 0.5) / 7.0
		_ellip(Vector3(cx + cos(a) * rt, y + h * 0.94, cz + sin(a) * rt), 0.011, 0.011, 0.011, 4, 2)
	_use("Kayu_Senjata")                                                                       # sumbat/keran kecil di sisi depan
	var rm := r * (1.0 + 0.12 * (1.0 - pow(2.0 * 0.4 - 1.0, 2.0)))
	_frustum("z", Vector3(cx, y + h * 0.4, 0), cz + rm - 0.01, cz + rm + 0.035, 0.03, 0.022, 6, false, true)


func _tong_stave(cx: float, y: float, cz: float, r: float, h: float, n: int, m: int, tt: float) -> void:
	var hs := TAU / float(n) * 0.47     # setengah lebar tiap papan (sisanya celah alur)
	for i in n:
		var ph := TAU * float(i) / float(n)
		var am := ph - hs
		var ap := ph + hs
		for j in m:
			var t0 := float(j) / float(m)
			var t1 := float(j + 1) / float(m)
			var ro0 := r * (1.0 + 0.12 * (1.0 - pow(2.0 * t0 - 1.0, 2.0)))
			var ro1 := r * (1.0 + 0.12 * (1.0 - pow(2.0 * t1 - 1.0, 2.0)))
			var y0 := y + h * t0
			var y1 := y + h * t1
			var tm := (t0 + t1) * 0.5
			var rmid := r * (1.0 + 0.12 * (1.0 - pow(2.0 * tm - 1.0, 2.0))) - tt * 0.5
			var cm := Vector3(cx + cos(ph) * rmid, (y0 + y1) * 0.5, cz + sin(ph) * rmid)
			var o0m := Vector3(cx + cos(am) * ro0, y0, cz + sin(am) * ro0)
			var o0p := Vector3(cx + cos(ap) * ro0, y0, cz + sin(ap) * ro0)
			var o1m := Vector3(cx + cos(am) * ro1, y1, cz + sin(am) * ro1)
			var o1p := Vector3(cx + cos(ap) * ro1, y1, cz + sin(ap) * ro1)
			var i0m := Vector3(cx + cos(am) * (ro0 - tt), y0, cz + sin(am) * (ro0 - tt))
			var i0p := Vector3(cx + cos(ap) * (ro0 - tt), y0, cz + sin(ap) * (ro0 - tt))
			var i1m := Vector3(cx + cos(am) * (ro1 - tt), y1, cz + sin(am) * (ro1 - tt))
			var i1p := Vector3(cx + cos(ap) * (ro1 - tt), y1, cz + sin(ap) * (ro1 - tt))
			_poly([o0m, o0p, o1p, o1m], cm)      # muka luar
			_poly([i0m, i1m, i1p, i0p], cm)      # muka dalam
			_poly([o0m, o1m, i1m, i0m], cm)      # sisi papan (-)
			_poly([o0p, i0p, i1p, o1p], cm)      # sisi papan (+)
			if j == 0:
				_poly([o0m, o0p, i0p, i0m], cm)  # ujung bawah
			if j == m - 1:
				_poly([o1m, i1m, i1p, o1p], cm)  # ujung atas


# Cincin datar bersumbu Y: dinding luar dan permukaan atas
func _cincin_y(cx: float, cz: float, ya: float, yb: float, r_out: float, r_in: float, seg: int) -> void:
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var am := (a0 + a1) * 0.5
		var rm := (r_out + r_in) * 0.5
		var cm := Vector3(cx + cos(am) * rm, (ya + yb) * 0.5, cz + sin(am) * rm)
		var ob0 := Vector3(cx + cos(a0) * r_out, ya, cz + sin(a0) * r_out)
		var ob1 := Vector3(cx + cos(a1) * r_out, ya, cz + sin(a1) * r_out)
		var ot0 := Vector3(ob0.x, yb, ob0.z)
		var ot1 := Vector3(ob1.x, yb, ob1.z)
		var it0 := Vector3(cx + cos(a0) * r_in, yb, cz + sin(a0) * r_in)
		var it1 := Vector3(cx + cos(a1) * r_in, yb, cz + sin(a1) * r_in)
		_poly([ob0, ob1, ot1, ot0], cm)
		_poly([ot0, ot1, it1, it0], cm)


func _rak(x0: float, x1: float, tinggi: float, _slots: Array = [], zp: float = -4.12, yb: float = FY) -> void:
	# Rak senjata rustik (mengikuti referensi): dua tiang kayu bulat, dua rel di depan diikat tali,
	# kaki bersilang (A) di kedua sisi, dan balok dasar. Senjata berdiri di lantai, bersandar di balik rel.
	# zp = bidang tiang (rel di depannya, arah +Z), yb = tinggi lantai.
	var zr := zp + 0.07
	var yu := yb + tinggi - 0.2
	var yl := yb + 0.34
	var xl := x0 + 0.05
	var xr := x1 - 0.05
	_use("Rak_Kayu")
	for xp in [xl, xr]:
		var px: float = xp
		_cyl(Vector3(px, yb, zp), Vector3(px, yb + tinggi, zp), 0.048, 0.04, 8, true, true)
		_ellip(Vector3(px, yb + tinggi, zp), 0.045, 0.025, 0.045, 6, 3)
		_cyl(Vector3(px, yb + 0.04, zp - 0.14), Vector3(px, yb + 0.04, zp + 0.16), 0.04, 0.04, 8, true, true)
		_cyl(Vector3(px, yb + 0.05, zp + 0.16), Vector3(px, yb + 0.3, zp + 0.035), 0.03, 0.026, 6, true, true)
		_cyl(Vector3(px, yb + 0.05, zp - 0.14), Vector3(px, yb + 0.3, zp - 0.035), 0.03, 0.026, 6, true, true)
	_frustum("x", Vector3(0, yu, zr), x0 + 0.01, x1 - 0.01, 0.037, 0.032, 8, true, true)
	_frustum("x", Vector3(0, yl, zr), x0 + 0.01, x1 - 0.01, 0.034, 0.03, 8, true, true)
	_frustum("x", Vector3(0, yb + 0.04, zp + 0.16), xl, xr, 0.035, 0.035, 8, true, true)
	_use("Tali")
	for xp in [xl, xr]:
		var px2: float = xp
		for yr in [yu, yl]:
			var yy: float = yr
			_frustum("y", Vector3(px2, 0, zp), yy - 0.045, yy + 0.045, 0.058, 0.058, 6, false, false)
			_frustum("y", Vector3(px2, 0, zp), yy - 0.02, yy - 0.01, 0.062, 0.062, 6, false, false)
			_frustum("x", Vector3(0, yy, zr), px2 - 0.04, px2 + 0.04, 0.046, 0.046, 6, false, false)
		_frustum("y", Vector3(px2, 0, zp), yb + 0.27, yb + 0.33, 0.056, 0.056, 6, false, false)


# Potong rentang [xa, xb] di sekitar posisi 'slots' (celah selebar 2*gw); hasil: daftar [a, b]
func _segmen(xa: float, xb: float, slots: Array, gw: float) -> Array:
	var out: Array = []
	var cur := xa
	var sl := slots.duplicate()
	sl.sort()
	for sx in sl:
		var a := float(sx) - gw
		var b := float(sx) + gw
		if a > cur:
			out.append([cur, a])
		cur = maxf(cur, b)
	if cur < xb:
		out.append([cur, xb])
	return out


func _pedang_dir(tip: Vector3, d: Vector3, panjang: float, tipe: int = 0) -> void:
	var dn := d.normalized()
	var gd := tip + dn * panjang
	var sd := _perp_to(dn, Vector3.RIGHT)
	_use("Besi")
	_bar(tip, gd, sd, 0.004, 0.05, 0.004, 0.01)                                  # bilah meruncing
	_bar(tip + dn * 0.08, gd, sd, 0.012, 0.012, 0.014, 0.014)                   # alur tengah (fuller)
	if not DETAIL_SENJATA:
		_bar(gd - sd * 0.1, gd + sd * 0.1, dn, 0.025, 0.025, 0.025, 0.025)
		_ellip(gd + dn * 0.15, 0.026, 0.026, 0.026, 6, 3)
		_use("Kulit")
		_cyl(gd + dn * 0.012, gd + dn * 0.13, 0.016, 0.016, 6, true, true)
		return
	var gl := 0.13 if tipe == 0 else 0.19                                         # panjang gagang
	_bar(gd - dn * 0.05, gd, sd, 0.056, 0.056, 0.012, 0.012)                    # ricasso (pangkal bilah)
	_bar(gd - sd * 0.03, gd + sd * 0.03, dn, 0.03, 0.03, 0.03, 0.03)            # blok tengah pelindung
	for sg in [-1.0, 1.0]:                                                        # lengan pelindung melengkung + bola ujung
		var e0 := gd + sd * float(sg) * 0.03
		var e1 := gd + sd * float(sg) * 0.105 - dn * 0.018
		_bar(e0, e1, dn, 0.022, 0.022, 0.02, 0.02)
		_ellip(e1 + sd * float(sg) * 0.012, 0.013, 0.013, 0.013, 4, 3)
	var pc := gd + dn * (gl + 0.025)
	if tipe == 0:
		_ellip(pc, 0.026, 0.026, 0.026, 6, 3)
	else:
		_cyl(pc - dn * 0.008, pc + dn * 0.008, 0.034, 0.034, 8, true, true)     # pommel roda
		_ellip(pc + dn * 0.022, 0.012, 0.012, 0.012, 4, 3)
	_use("Kulit")
	_cyl(gd + dn * 0.012, gd + dn * gl, 0.016, 0.016, 6, true, true)            # gagang
	for k in 3:                                                                   # lilitan gagang
		var gp := gd + dn * (0.03 + (gl - 0.05) * float(k) / 2.0)
		_cyl(gp, gp + dn * 0.008, 0.0195, 0.0195, 5, false, false)


func _kapak(x: float, z: float, y0: float) -> void:
	var top := Vector3(x, y0 + 1.15, z)
	_use("Kayu_Senjata")
	_cyl(Vector3(x, y0, z), top, 0.02, 0.02, 6, true, true)
	_use("Besi")
	_cyl(Vector3(x, y0 + 0.95, z), Vector3(x, y0 + 1.12, z), 0.032, 0.032, 6, true, true)   # sarung kepala
	var o := Vector3(x, y0 + 1.03, z)
	_ext_dir([Vector2(0.02, 0.1), Vector2(0.09, 0.16), Vector2(0.19, 0.2), Vector2(0.22, 0.05),
			Vector2(0.2, -0.12), Vector2(0.09, -0.08), Vector2(0.02, -0.05)], o, Vector3.UP, Vector3.RIGHT, 0.02)  # mata kapak
	_cyl(o + Vector3(-0.02, 0.03, 0), o + Vector3(-0.11, 0.05, 0), 0.014, 0.002, 4, true, true)  # paku belakang
	_cyl(top, top + Vector3(0, 0.13, 0), 0.016, 0.002, 4, true, true)                            # ujung atas
	if DETAIL_SENJATA:
		for sg in [-1.0, 1.0]:                                                                       # langet (pelat besi di batang)
			_bar(Vector3(x + float(sg) * 0.022, y0 + 0.7, z), Vector3(x + float(sg) * 0.022, y0 + 0.95, z), Vector3.RIGHT, 0.012, 0.012, 0.006, 0.006)
		_cyl(Vector3(x, y0, z), Vector3(x, y0 + 0.05, z), 0.026, 0.02, 6, true, true)              # tutup ujung bawah
		_use("Kulit")
		for k in 4:                                                                                  # lilitan genggaman
			var yy := y0 + 0.3 + 0.1 * float(k)
			_cyl(Vector3(x, yy, z), Vector3(x, yy + 0.012, z), 0.024, 0.024, 6, false, false)


func _busur(xc: float, z: float, yb: float, bulge: float, panjang: float) -> void:
	var pts: Array = []
	for k in 9:
		var t := -1.0 + 2.0 * float(k) / 8.0
		pts.append(Vector3(xc + bulge * (1.0 - t * t), yb + panjang * float(k) / 8.0, z))
	_use("Kayu_Senjata")
	for k in 8:
		var t0 := -1.0 + 2.0 * float(k) / 8.0
		var t1 := -1.0 + 2.0 * float(k + 1) / 8.0
		var w0 := 0.014 + 0.022 * (1.0 - absf(t0))
		var w1 := 0.014 + 0.022 * (1.0 - absf(t1))
		_bar(pts[k], pts[k + 1], Vector3.BACK, w0, w1, 0.018, 0.018)
	_use("Tali")
	_bar(pts[0], pts[8], Vector3.BACK, 0.006, 0.006, 0.004, 0.004)
	_use("Kulit")
	var gp: Vector3 = pts[4]
	_cyl(gp + Vector3(0, -0.07, 0), gp + Vector3(0, 0.07, 0), 0.022, 0.022, 6, true, true)
	if DETAIL_SENJATA:
		_use("Besi")                                                                              # ujung tanduk (nock) di kedua ujung
		_cyl(pts[0], pts[0] + (pts[0] - pts[1]).normalized() * 0.03, 0.012, 0.006, 5, true, true)
		_cyl(pts[8], pts[8] + (pts[8] - pts[7]).normalized() * 0.03, 0.012, 0.006, 5, true, true)
		_use("Kulit")
		for k in 3:                                                                               # lilitan gagang
			var g2 := gp + Vector3(0, -0.05 + 0.05 * float(k), 0)
			_cyl(g2, g2 + Vector3(0, 0.012, 0), 0.025, 0.025, 6, false, false)
		_pbox(gp + Vector3(0.018, 0.06, -0.01), gp + Vector3(0.04, 0.075, 0.01))                  # sandaran anak panah
		_use("Tali")
		_bar(Vector3(xc, yb + panjang * 0.5 - 0.08, z), Vector3(xc, yb + panjang * 0.5 + 0.08, z), Vector3.BACK, 0.01, 0.01, 0.008, 0.008)  # lilitan tali


func _tabung_panah(qx: float, z: float, y0: float) -> void:
	var base := Vector3(qx, y0, z)
	var top := Vector3(qx + 0.025, y0 + 0.55, z)
	_use("Kulit")
	_cyl(base, top, 0.06, 0.07, 8, true, true)
	_cyl(top + Vector3(0, -0.04, 0), top + Vector3(0, 0.02, 0), 0.08, 0.08, 8, true, true)   # bibir tabung
	var offs := [Vector2(-0.025, 0.0), Vector2(0.0, 0.03), Vector2(0.03, 0.0), Vector2(0.0, -0.03), Vector2(0.01, 0.0)]
	for i in 5:
		var o: Vector2 = offs[i]
		var a0 := top + Vector3(o.x, -0.1, o.y)
		var a1 := top + Vector3(o.x * 2.2 + float(i - 2) * 0.012, 0.36 + float(i % 2) * 0.04, o.y * 2.2)
		_use("Kayu_Senjata")
		_cyl(a0, a1, 0.005, 0.005, 4, true, true)
		var d := (a1 - a0).normalized()
		_use("Hiasan")
		_bar(a1 - d * 0.1, a1 - d * 0.03, Vector3.RIGHT, 0.03, 0.03, 0.002, 0.002)    # bulu panah
		_bar(a1 - d * 0.1, a1 - d * 0.03, Vector3.BACK, 0.03, 0.03, 0.002, 0.002)
		if DETAIL_SENJATA:
			_bar(a1 - d * 0.1, a1 - d * 0.03, Vector3(0.5, 0.0, 0.866), 0.03, 0.03, 0.002, 0.002)   # bulu ketiga
			_use("Besi")
			_pbox(a1 - Vector3(0.006, 0.0, 0.006), a1 + Vector3(0.006, 0.012, 0.006))               # nock
	if DETAIL_SENJATA:
		_use("Kulit")
		_cyl(base, base + Vector3(0, 0.04, 0), 0.066, 0.062, 8, true, true)                      # tutup bawah
		for h in [0.16, 0.34]:
			var rb := 0.06 + 0.01 * float(h) / 0.55 + 0.004
			var cxh := qx + 0.025 * float(h) / 0.55
			_cyl(Vector3(cxh, y0 + float(h), z), Vector3(cxh, y0 + float(h) + 0.012, z), rb, rb, 8, false, false)   # pita timbul
		_bar(Vector3(qx + 0.077, y0 + 0.5, z), Vector3(qx + 0.068, y0 + 0.06, z), Vector3.BACK, 0.03, 0.03, 0.008, 0.008)   # tali bahu
		_use("Besi")
		_pbox(Vector3(qx + 0.07, y0 + 0.28, z - 0.015), Vector3(qx + 0.082, y0 + 0.32, z + 0.015))                         # gesper


# Dudukan zirah (mengikuti referensi): alas bertingkat, dua tiang berujung runcing, balok atas berhias,
# panel papan di belakang, torso baju zirah (tanpa lengan penuh & kaki), perisai dan pedang bersandar.
# mir = false: perisai di kiri, pedang di kanan; true = dicerminkan.
func _zirah(cx: float, cz: float, mir: bool) -> void:
	var y := FY
	var ada := ResourceLoader.exists(ZIRAH_MESH_PATH)   # armor desain temanmu tersedia?
	var yb := y + (0.7 if ada else 0.6)     # tepi bawah torso / rok mail
	var ss := 1.0 if mir else -1.0          # sisi perisai (-1 kiri, +1 kanan)
	var zp := cz - (0.21 if ada else 0.16)  # bidang bingkai di belakang (lebih mundur karena armor asli lebih lebar)
	# --- alas bertingkat + tiang sudut ---
	_use("Rak_Kayu")
	_pbox(Vector3(cx - 0.39, y, cz - 0.25), Vector3(cx + 0.39, y + 0.16, cz + 0.25))
	_pbox(Vector3(cx - 0.22, y + 0.16, cz - 0.15), Vector3(cx + 0.22, y + 0.22, cz + 0.15))
	_pbox(Vector3(cx - 0.13, y + 0.22, cz - 0.09), Vector3(cx + 0.13, y + 0.3, cz + 0.09))
	var ytop: float = yb + (0.1 if ada else -0.02)
	if DETAIL_SENJATA:
		_frustum("y", Vector3(cx, 0, cz), y + 0.3, y + 0.34, 0.085, 0.085, 8, false, true)       # kerah bawah
		_frustum("y", Vector3(cx, 0, cz), y + 0.34, ytop, 0.045, 0.036, 8, false, false)          # tiang bubut
		_frustum("y", Vector3(cx, 0, cz), y + 0.5, y + 0.53, 0.058, 0.058, 8, true, true)         # cincin tengah
	else:
		_pbox(Vector3(cx - 0.05, y + 0.3, cz - 0.05), Vector3(cx + 0.05, ytop, cz + 0.05))      # tiang penyangga torso
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px: float = cx + sx * 0.345
			var pz: float = cz + sz * 0.205
			_pbox(Vector3(px - 0.045, y, pz - 0.045), Vector3(px + 0.045, y + 0.2, pz + 0.045))
	if DETAIL_SENJATA:
		_pbox(Vector3(cx - 0.41, y, cz - 0.27), Vector3(cx + 0.41, y + 0.03, cz + 0.27))          # kaki alas
		_pbox(Vector3(cx - 0.4, y + 0.16, cz + 0.25), Vector3(cx + 0.4, y + 0.19, cz + 0.275))   # lis atas depan
		for sx in [-1.0, 1.0]:
			_pbox(Vector3(minf(cx + float(sx) * 0.39, cx + float(sx) * 0.415), y + 0.16, cz - 0.25),
					Vector3(maxf(cx + float(sx) * 0.39, cx + float(sx) * 0.415), y + 0.19, cz + 0.275))
	# --- bingkai: dua tiang, balok atas, panel papan ---
	for sx in [-1.0, 1.0]:
		var qx: float = cx + sx * 0.34
		_pbox(Vector3(qx - 0.03, y + 0.2, zp - 0.03), Vector3(qx + 0.03, y + 1.75, zp + 0.03))
	_pbox(Vector3(cx - 0.37, y + 1.62, zp - 0.03), Vector3(cx + 0.37, y + 1.74, zp + 0.03))   # balok atas
	_ext([Vector2(-0.3, 0.0), Vector2(0.3, 0.0), Vector2(0.26, 0.07), Vector2(0.14, 0.12), Vector2(0.0, 0.14),
			Vector2(-0.14, 0.12), Vector2(-0.26, 0.07)], Vector3(cx, y + 1.74, zp), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.05)  # lengkung hias
	for k in 6:
		var x0 := cx - 0.31 + float(k) * 0.1033
		_pbox(Vector3(x0 + 0.003, y + 0.22, zp - 0.015), Vector3(x0 + 0.1, y + 1.1 + float(k % 2) * 0.03, zp + 0.015))  # papan belakang
	if DETAIL_SENJATA:
		for sx in [-1.0, 1.0]:
			var qx2: float = cx + float(sx) * 0.34
			_pbox(Vector3(qx2 - 0.045, y + 0.2, zp - 0.045), Vector3(qx2 + 0.045, y + 0.32, zp + 0.045))     # kaki tiang melebar
			_ext([Vector2(0, 0), Vector2(0.13, 0), Vector2(0, -0.13)], Vector3(qx2 - float(sx) * 0.03, y + 1.62, zp),
					Vector3(-float(sx), 0, 0), Vector3.UP, Vector3.BACK, 0.03)                                  # penopang siku
			var scx: float = cx + float(sx) * 0.3
			_frustum("z", Vector3(scx, y + 1.68, 0), zp + 0.03, zp + 0.045, 0.04, 0.04, 8, true, true)        # gulungan hias
			_ellip(Vector3(scx, y + 1.68, zp + 0.047), 0.014, 0.014, 0.01, 4, 3)
		_pbox(Vector3(cx - 0.31, y + 0.55, zp + 0.015), Vector3(cx + 0.31, y + 0.6, zp + 0.03))           # palang melintang papan
		_pbox(Vector3(cx - 0.31, y + 0.95, zp + 0.015), Vector3(cx + 0.31, y + 1.0, zp + 0.03))
	# --- besi: ujung runcing, penutup, pita, hiasan puncak, batang helm ---
	_use("Besi")
	for sx in [-1.0, 1.0]:
		var qx: float = cx + sx * 0.34
		_pbox(Vector3(qx - 0.04, y + 1.75, zp - 0.04), Vector3(qx + 0.04, y + 1.78, zp + 0.04))
		_cyl(Vector3(qx, y + 1.78, zp), Vector3(qx, y + 1.93, zp), 0.042, 0.002, 4, true, true)  # ujung runcing
		_pbox(Vector3(qx - 0.037, y + 1.62, zp - 0.037), Vector3(qx + 0.037, y + 1.65, zp + 0.037))  # pita besi
		if DETAIL_SENJATA:
			_pbox(Vector3(qx - 0.037, y + 0.9, zp - 0.037), Vector3(qx + 0.037, y + 0.93, zp + 0.037))
			_pbox(Vector3(qx - 0.037, y + 0.32, zp - 0.037), Vector3(qx + 0.037, y + 0.35, zp + 0.037))
			_ellip(Vector3(qx, y + 1.78, zp), 0.034, 0.02, 0.034, 6, 3)                            # kerah ujung runcing
	_cyl(Vector3(cx, y + 1.88, zp), Vector3(cx, y + 1.97, zp), 0.014, 0.014, 6, true, true)
	_ellip(Vector3(cx, y + 1.99, zp), 0.03, 0.03, 0.03, 6, 3)
	_cyl(Vector3(cx, y + 2.01, zp), Vector3(cx, y + 2.12, zp), 0.03, 0.002, 6, true, true)   # hiasan puncak
	_cyl(Vector3(cx, yb + (0.8 if ada else 0.9), zp + 0.1), Vector3(cx, y + 1.62, zp + 0.03), 0.01, 0.01, 6, true, true)  # batang penahan helm
	for sx in [-1.0, 1.0]:
		var px: float = cx + sx * 0.345
		var pz: float = cz + 0.205
		_pbox(Vector3(px - 0.05, y + 0.2, pz - 0.05), Vector3(px + 0.05, y + 0.215, pz + 0.05))   # penutup sudut depan
	# --- plakat singa di depan alas ---
	_use("Perisai_Lambang")
	_ext(_heater(0.26), Vector3(cx, y + 0.085, cz + 0.255), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.015)
	for sx in [-1.0, 1.0]:
		_bar(Vector3(cx + sx * 0.12, y + 0.08, cz + 0.254), Vector3(cx + sx * 0.3, y + 0.08, cz + 0.254), Vector3.UP, 0.035, 0.035, 0.01, 0.01)
	_ext(_heater(0.2), Vector3(cx, y + 1.72, zp + 0.035), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.012)   # plakat balok atas
	# --- torso: armor desain temanmu (mesh eksternal) atau blockout polos sebagai cadangan ---
	if ada:
		_zirah_pos.append(Vector3(cx, yb, cz))
	else:
		_zirah_blockout(cx, cz, yb)
	# --- perisai bersandar di depan alas ---
	_perisai_sandar(cx + ss * 0.27, cz + 0.33)
	# --- pedang bersandar di sisi seberang ---
	var sw := -ss
	_pedang_dir(Vector3(cx + sw * 0.3, y, cz + 0.34), Vector3(-sw * 0.12, 0.96, -0.25), 0.55, 0)


# Torso blockout polos (cadangan kalau mesh armor belum dibuat)
func _zirah_blockout(cx: float, cz: float, yb: float) -> void:
	_use("Zirah")
	for i in 4:                                                    # rok baja berlapis (tassets)
		var y0 := yb + float(i) * 0.06
		var rx0 := 0.195 - float(i) * 0.008
		var rz0 := 0.14 - float(i) * 0.006
		_ecyl(cx, cz, y0, y0 + 0.066, rx0, rz0, rx0 - 0.01, rz0 - 0.008, 12, true, true)
	_ecyl(cx, cz, yb + 0.23, yb + 0.29, 0.17, 0.125, 0.17, 0.125, 12, true, true)     # ikat pinggang
	_ellip(Vector3(cx, yb + 0.26, cz + 0.128), 0.035, 0.035, 0.02, 8, 4)               # gesper bulat
	_ellip(Vector3(cx, yb + 0.45, cz), 0.17, 0.17, 0.125, 12, 5)                       # pelindung dada
	_ecyl(cx, cz, yb + 0.56, yb + 0.6, 0.115, 0.09, 0.095, 0.08, 10, true, true)       # kerah
	_ecyl(cx, cz, yb + 0.58, yb + 0.68, 0.085, 0.075, 0.075, 0.065, 10, true, true)    # pelindung leher
	for sx in [-1.0, 1.0]:
		var sx_f: float = sx
		var px2: float = cx + sx_f * 0.23
		_ellip(Vector3(px2, yb + 0.52, cz), 0.085, 0.06, 0.085, 8, 4)                      # pelindung bahu atas
		_ellip(Vector3(px2 + sx_f * 0.01, yb + 0.45, cz), 0.08, 0.04, 0.078, 8, 4)         # lapisan bahu 2
		_ellip(Vector3(px2 + sx_f * 0.015, yb + 0.39, cz), 0.075, 0.035, 0.072, 8, 4)      # lapisan bahu 3
		_cyl(Vector3(px2, yb + 0.5, cz + 0.075), Vector3(px2, yb + 0.5, cz + 0.095), 0.028, 0.028, 8, true, true)  # rondel
		_cyl(Vector3(px2 + sx_f * 0.02, yb + 0.36, cz), Vector3(px2 + sx_f * 0.035, yb + 0.2, cz), 0.052, 0.05, 8, true, true)  # lengan atas pendek
		_cyl(Vector3(px2 + sx_f * 0.026, yb + 0.29, cz), Vector3(px2 + sx_f * 0.03, yb + 0.26, cz), 0.058, 0.058, 8, true, true)  # pita lengan
	_ellip(Vector3(cx, yb + 0.78, cz), 0.085, 0.105, 0.105, 10, 5)                     # helm
	_ellip(Vector3(cx, yb + 0.765, cz + 0.06), 0.065, 0.07, 0.055, 8, 4)               # visor
	_bar(Vector3(cx - 0.045, yb + 0.79, cz + 0.112), Vector3(cx + 0.045, yb + 0.79, cz + 0.112), Vector3.UP, 0.012, 0.012, 0.008, 0.008)  # celah mata
	_bar(Vector3(cx, yb + 0.9, cz - 0.09), Vector3(cx, yb + 0.9, cz + 0.09), Vector3.RIGHT, 0.012, 0.012, 0.03, 0.03)   # jambul helm
	# lambang singa di dada
	_use("Perisai_Lambang")
	_ext(_heater(0.3), Vector3(cx, yb + 0.45, cz + 0.122), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.012)


# Pasang armor eksternal (satu mesh dipakai bersama oleh semua dudukan)
func _pasang_zirah() -> void:
	if _zirah_pos.is_empty():
		return
	var mesh := load(ZIRAH_MESH_PATH) as Mesh
	if mesh == null:
		push_warning("toserba_builder: gagal memuat " + ZIRAH_MESH_PATH + ", memakai torso blockout.")
		return
	var g := Node3D.new()
	g.name = "Props_Zirah"
	_base.add_child(g)
	_own(g)
	var k := 1
	for p in _zirah_pos:
		var mi := MeshInstance3D.new()
		mi.name = "Zirah_%d" % k
		mi.mesh = mesh
		g.add_child(mi)
		mi.position = p
		mi.scale = Vector3.ONE * ZIRAH_SKALA
		_own(mi)
		k += 1


func _heater(sk: float) -> Array:
	var out: Array = []
	for p in [Vector2(-0.23, 0.29), Vector2(0.23, 0.29), Vector2(0.23, 0.02), Vector2(0.12, -0.17),
			Vector2(0.0, -0.29), Vector2(-0.12, -0.17), Vector2(-0.23, 0.02)]:
		out.append(Vector2(p.x * sk, p.y * sk))
	return out


# Perisai kecil bersandar miring (18 derajat) ke belakang
func _perisai_sandar(px: float, pz: float) -> void:
	var a := deg_to_rad(18.0)
	var ey := Vector3(0, cos(a), -sin(a))
	var ex := Vector3.RIGHT
	var ez := ex.cross(ey)
	var c := Vector3(px, FY + 0.2, pz)
	_use("Perisai")
	_ext(_heater(0.62), c, ex, ey, ez, 0.03)
	_use("Perisai_Lambang")
	_ext(_heater(0.48), c + ez * 0.02, ex, ey, ez, 0.012)
	_bar(c + ey * -0.12 + ez * 0.028, c + ey * 0.14 + ez * 0.028, ex, 0.025, 0.025, 0.01, 0.01)
	_bar(c + ex * -0.1 + ey * 0.04 + ez * 0.028, c + ex * 0.1 + ey * 0.04 + ez * 0.028, ey, 0.025, 0.025, 0.01, 0.01)
	_ellip(c + ey * 0.04 + ez * 0.03, 0.035, 0.035, 0.02, 8, 4)
	if DETAIL_SENJATA:
		var rp := _heater(0.58)
		_use("Perisai")
		for i in 7:                                                                          # bingkai timbul
			var ra: Vector2 = rp[i]
			var rb: Vector2 = rp[(i + 1) % 7]
			_bar(c + ex * ra.x + ey * ra.y + ez * 0.02, c + ex * rb.x + ey * rb.y + ez * 0.02, ez, 0.01, 0.01, 0.016, 0.016)
		_use("Besi")
		for i in 7:                                                                          # paku keling
			var a2: Vector2 = rp[i]
			_ellip(c + ex * a2.x * 0.9 + ey * a2.y * 0.9 + ez * 0.026, 0.011, 0.011, 0.008, 4, 2)


# Silinder elips (sumbu Y): rx0/rz0 di y0, rx1/rz1 di y1
func _ecyl(cx: float, cz: float, y0: float, y1: float, rx0: float, rz0: float, rx1: float, rz1: float, seg: int, cap0: bool, cap1: bool) -> void:
	var r0: Array = []
	var r1: Array = []
	for i in seg:
		var t := TAU * float(i) / float(seg)
		r0.append(Vector3(cx + cos(t) * rx0, y0, cz + sin(t) * rz0))
		r1.append(Vector3(cx + cos(t) * rx1, y1, cz + sin(t) * rz1))
	var mid := Vector3(cx, (y0 + y1) * 0.5, cz)
	for i in seg:
		var j := (i + 1) % seg
		_poly([r0[i], r0[j], r1[j], r1[i]], mid)
	if cap0:
		_poly(r0, mid)
	if cap1:
		_poly(r1, mid)


func _perisai(cx: float, cy: float, jenis: int, zw: float = -4.5, lambang: int = -1) -> void:
	var o := Vector3(cx, cy, zw + 0.0175)   # belakang menempel dinding (bidang Z = zw)
	var oe := Vector3(cx, cy, zw + 0.0425)
	var zl := zw + 0.05
	var lb := jenis if lambang < 0 else lambang
	if jenis == 0:
		var pts := [Vector2(-0.23, 0.29), Vector2(0.23, 0.29), Vector2(0.23, 0.02), Vector2(0.12, -0.17),
				Vector2(0.0, -0.29), Vector2(-0.12, -0.17), Vector2(-0.23, 0.02)]
		var inner: Array = []
		for p in pts:
			inner.append(Vector2(p.x * 0.78, p.y * 0.78))
		_use("Perisai")
		_ext(pts, o, Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.035)
		if DETAIL_SENJATA:
			for i in 7:                                                                       # bingkai timbul di tepi
				var a: Vector2 = pts[i]
				var b2: Vector2 = pts[(i + 1) % 7]
				_bar(Vector3(cx + a.x * 0.94, cy + a.y * 0.94, zw + 0.041), Vector3(cx + b2.x * 0.94, cy + b2.y * 0.94, zw + 0.041), Vector3.BACK, 0.012, 0.012, 0.022, 0.022)
		_use("Perisai_Lambang")
		_ext(inner, oe, Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.015)
		if DETAIL_SENJATA and lb == 2:
			_bar(Vector3(cx - 0.13, cy + 0.12, zl), Vector3(cx, cy - 0.02, zl), Vector3.BACK, 0.012, 0.012, 0.045, 0.045)   # sebron
			_bar(Vector3(cx, cy - 0.02, zl), Vector3(cx + 0.13, cy + 0.12, zl), Vector3.BACK, 0.012, 0.012, 0.045, 0.045)
			for dx in [-0.1, 0.0, 0.1]:
				_ellip(Vector3(cx + float(dx), cy + 0.2, zl), 0.02, 0.02, 0.015, 4, 3)
		else:
			_bar(Vector3(cx, cy - 0.2, zl), Vector3(cx, cy + 0.22, zl), Vector3.RIGHT, 0.04, 0.04, 0.012, 0.012)
			_bar(Vector3(cx - 0.17, cy + 0.06, zl), Vector3(cx + 0.17, cy + 0.06, zl), Vector3.UP, 0.04, 0.04, 0.012, 0.012)
			_ellip(Vector3(cx, cy + 0.06, zl), 0.055, 0.055, 0.03, 8, 4)
		if DETAIL_SENJATA:
			_use("Besi")
			for i in 7:                                                                       # paku keling di tiap sudut
				var a3: Vector2 = pts[i]
				_ellip(Vector3(cx + a3.x * 0.88, cy + a3.y * 0.88, zw + 0.047), 0.016, 0.016, 0.012, 4, 2)
	else:
		var circ: Array = []
		var circ_in: Array = []
		for i in 12:
			var t := TAU * float(i) / 12.0
			circ.append(Vector2(cos(t) * 0.27, sin(t) * 0.27))
			circ_in.append(Vector2(cos(t) * 0.21, sin(t) * 0.21))
		_use("Perisai")
		_ext(circ, o, Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.035)
		if DETAIL_SENJATA:
			_cincin(cx, cy, zw + 0.035, zw + 0.047, 0.27, 0.245, 12)                         # bibir timbul melingkar
		_use("Perisai_Lambang")
		_ext(circ_in, oe, Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.015)
		if DETAIL_SENJATA:
			_ext([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.14, 0.14), Vector2(0, 0.2)], Vector3(cx, cy, zw + 0.054), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.008)       # lambang terbagi empat
			_ext([Vector2(0, 0), Vector2(-0.2, 0), Vector2(-0.14, -0.14), Vector2(0, -0.2)], Vector3(cx, cy, zw + 0.054), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.008)
		else:
			_bar(Vector3(cx, cy - 0.2, zl), Vector3(cx, cy + 0.2, zl), Vector3.RIGHT, 0.03, 0.03, 0.012, 0.012)
			_bar(Vector3(cx - 0.2, cy, zl), Vector3(cx + 0.2, cy, zl), Vector3.UP, 0.03, 0.03, 0.012, 0.012)
		_ellip(Vector3(cx, cy, zl), 0.07, 0.07, 0.035, 8, 4)
		if DETAIL_SENJATA:
			_use("Besi")
			_cyl(Vector3(cx, cy, zw + 0.08), Vector3(cx, cy, zw + 0.12), 0.022, 0.002, 6, true, true)      # paku tengah (umbo)
			for i in 12:                                                                      # paku keling di sekeliling
				var ta := TAU * float(i) / 12.0 + 0.26
				_ellip(Vector3(cx + cos(ta) * 0.185, cy + sin(ta) * 0.185, zw + 0.058), 0.012, 0.012, 0.01, 4, 2)


# Cincin datar bersumbu Z: dinding luar, dinding dalam, dan permukaan atas (zb = dasar, zt = atas)
func _cincin(cx: float, cy: float, zb: float, zt: float, r_out: float, r_in: float, seg: int) -> void:
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var am := (a0 + a1) * 0.5
		var rm := (r_out + r_in) * 0.5
		var cm := Vector3(cx + cos(am) * rm, cy + sin(am) * rm, (zb + zt) * 0.5)
		var o0b := Vector3(cx + cos(a0) * r_out, cy + sin(a0) * r_out, zb)
		var o1b := Vector3(cx + cos(a1) * r_out, cy + sin(a1) * r_out, zb)
		var o0t := Vector3(o0b.x, o0b.y, zt)
		var o1t := Vector3(o1b.x, o1b.y, zt)
		var i0b := Vector3(cx + cos(a0) * r_in, cy + sin(a0) * r_in, zb)
		var i1b := Vector3(cx + cos(a1) * r_in, cy + sin(a1) * r_in, zb)
		var i0t := Vector3(i0b.x, i0b.y, zt)
		var i1t := Vector3(i1b.x, i1b.y, zt)
		_poly([o0b, o1b, o1t, o0t], cm)
		_poly([i0b, i0t, i1t, i1b], cm)
		_poly([o0t, o1t, i1t, i0t], cm)


# Panji kain (bendera) kecil di dinding antar perisai
func _panji(cx: float) -> void:
	_use("Kayu_Senjata")
	_bar(Vector3(cx - 0.17, FY + 2.52, -4.484), Vector3(cx + 0.17, FY + 2.52, -4.484), Vector3.UP, 0.02, 0.02, 0.02, 0.02)
	_use("Besi")
	for sg in [-1.0, 1.0]:
		_ellip(Vector3(cx + float(sg) * 0.18, FY + 2.52, -4.484), 0.016, 0.016, 0.016, 5, 3)
	_use("Kain")
	_ext([Vector2(-0.13, 0.0), Vector2(0.13, 0.0), Vector2(0.13, -0.5), Vector2(0.0, -0.6), Vector2(-0.13, -0.5)],
			Vector3(cx, FY + 2.5, -4.49), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.01)
	_use("Perisai_Lambang")
	_ext(_heater(0.2), Vector3(cx, FY + 2.22, -4.482), Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.006)


# jenis: 0 tombak daun, 1 halberd, 2 glaive, 3 lembing/pike
func _tombak(base: Vector3, top: Vector3, jenis: int) -> void:
	var d := (top - base).normalized()
	_use("Kayu_Senjata")
	_cyl(base, top, 0.016, 0.014, 6, true, true)
	_use("Besi")
	_cyl(top - d * 0.07, top + d * 0.02, 0.024, 0.022, 6, true, true)   # sarung kepala
	var o := top + d * 0.02
	match jenis:
		0:
			_ext_dir([Vector2(0, 0), Vector2(0.032, 0.05), Vector2(0.036, 0.12), Vector2(0, 0.24),
					Vector2(-0.036, 0.12), Vector2(-0.032, 0.05)], o, d, Vector3.RIGHT, 0.012)
		1:
			_cyl(o, o + d * 0.2, 0.014, 0.002, 4, true, true)   # mata tombak atas
			var ob := top - d * 0.2
			_ext_dir([Vector2(0.01, 0.0), Vector2(0.15, -0.02), Vector2(0.17, 0.1), Vector2(0.13, 0.18), Vector2(0.01, 0.16)], ob, d, Vector3.RIGHT, 0.014)
			_ext_dir([Vector2(-0.01, 0.04), Vector2(-0.1, 0.07), Vector2(-0.12, 0.13), Vector2(-0.01, 0.11)], ob, d, Vector3.RIGHT, 0.014)  # kait belakang
		2:
			_ext_dir([Vector2(0.0, 0.0), Vector2(0.04, 0.02), Vector2(0.07, 0.1), Vector2(0.06, 0.22),
					Vector2(0.0, 0.32), Vector2(-0.03, 0.12)], o, d, Vector3.RIGHT, 0.012)
		_:
			_cyl(o, o + d * 0.14, 0.016, 0.001, 4, true, true)
	if DETAIL_SENJATA:
		var sd := _perp_to(d, Vector3.RIGHT)
		for sg in [-1.0, 1.0]:                                                                # langet di batang di bawah kepala
			_bar(top - d * 0.07 + sd * float(sg) * 0.02, top - d * 0.35 + sd * float(sg) * 0.02, sd, 0.01, 0.01, 0.005, 0.005)
		if jenis == 0:
			_bar(o, o + d * 0.22, sd, 0.008, 0.008, 0.016, 0.016)                              # rusuk tengah mata tombak
			_use("Hiasan")
			_ext_dir([Vector2(0.0, 0.0), Vector2(0.2, -0.05), Vector2(0.0, -0.14)], top - d * 0.1, d, sd, 0.004)   # panji kecil
		elif jenis != 3:
			_use("Hiasan")
			_ellip(top - d * 0.12 + sd * 0.03, 0.02, 0.04, 0.02, 5, 3)                          # jumbai


# =====================================================================
# TERAS & BENGKEL TERBUKA + EXTERIOR KANAN-DEPAN (di atas alas plot, Y = 0)
# Teras (atap lean-to) ada di X 0.7..5.5, Z 0.7..3.1. Isi: rak pedang A-frame, 3 perisai di dinding,
# landasan tempa di atas tunggul. Di luar: karung & sekop dekat pintu, tong, peti, rak perkakas,
# bak air, tiang lentera.
# =====================================================================
func _bengkel_dasar() -> void:
	# --- karung di dasar dinding depan (kanan undakan pintu) + sekop bersandar ---
	_use("Karung")
	for p in [Vector2(-0.55, 0.98), Vector2(-0.1, 1.0), Vector2(-0.33, 1.45)]:
		_karung(p.x, 0.0, p.y)
	var sb := Vector3(0.3, 0.0, 1.25)
	var st_ := Vector3(0.32, 1.35, 0.8)
	var sd := (st_ - sb).normalized()
	_use("Kayu_Senjata")
	_cyl(sb + sd * 0.2, st_, 0.016, 0.016, 6, true, true)
	_use("Besi")
	_ext_dir([Vector2(-0.07, 0.0), Vector2(0.07, 0.0), Vector2(0.08, 0.12), Vector2(0.0, 0.25), Vector2(-0.08, 0.12)],
			sb + sd * 0.25, -sd, Vector3.RIGHT, 0.012)

	# --- tong polos di kanan teras + peti ---
	_use("Tong")
	_tong(5.85, 0.0, 1.15, 0.34, 0.9)
	_use("Besi")
	_pita_tong(5.85, 0.0, 1.15, 0.34, 0.9)
	_use("Peti_Kayu")
	_pbox(Vector3(5.45, 0.0, 3.3), Vector3(5.95, 0.45, 3.8))

	# --- perisai di dinding teras (menghadap +Z) ---
	_perisai(1.7, 2.0, 0, 0.7)
	_perisai(2.5, 2.0, 1, 0.7)
	_perisai(3.3, 2.0, 0, 0.7, 2)

	# --- rak pedang A-frame di bawah teras ---
	_rak_miring(1.6, 1.8)

	# --- landasan tempa di atas tunggul (di bawah teras, dekat balok depan) ---
	_landasan(4.35, 2.55)

	# --- rak perkakas (peti terbuka) + keranjang kayu bakar di depan teras kiri ---
	_peti_perkakas(1.5, 3.5)
	_use("Keranjang")
	_frustum("y", Vector3(2.15, 0, 3.5), 0.0, 0.35, 0.2, 0.26, 10, true, true)
	_use("Kayu_Bakar")
	for k in 5:
		var ox := 2.15 + (float(k) - 2.0) * 0.06
		var oz := 3.5 + float(k % 2) * 0.05 - 0.02
		_cyl(Vector3(ox, 0.3, oz), Vector3(ox + (float(k) - 2.0) * 0.02, 0.75 + float(k % 3) * 0.05, oz), 0.013, 0.013, 5, true, true)

	# --- bak air / tong pendingin (dengan air dan gayung) ---
	var wx := 5.0
	var wz := 3.95
	_use("Tong")
	_tong(wx, 0.0, wz, 0.34, 0.9)
	_use("Besi")
	_pita_tong(wx, 0.0, wz, 0.34, 0.9)
	_cyl(Vector3(wx + 0.05, 0.93, wz + 0.05), Vector3(wx + 0.42, 1.2, wz + 0.26), 0.012, 0.012, 6, true, true)       # gagang gayung
	_cyl(Vector3(wx + 0.05, 0.9, wz + 0.05), Vector3(wx + 0.05, 0.96, wz + 0.05), 0.06, 0.075, 8, true, true)        # mangkuk gayung
	_use("Air")
	_cyl(Vector3(wx, 0.9, wz), Vector3(wx, 0.912, wz), 0.285, 0.285, 12, true, true)

	# --- tiang lentera kanan-depan ---
	_tiang_lentera(5.7, 4.15, -1.0)


# Rak pedang A-frame: dua rangka A, dua rel, 3 pedang bersandar
func _rak_miring(cx: float, cz: float) -> void:
	_use("Rak_Kayu")
	for sx in [-1.0, 1.0]:
		var x: float = cx + sx * 0.45
		_bar(Vector3(x, 0.0, cz + 0.25), Vector3(x, 1.2, cz), Vector3.RIGHT, 0.05, 0.05, 0.05, 0.05)
		_bar(Vector3(x, 0.0, cz - 0.25), Vector3(x, 1.2, cz), Vector3.RIGHT, 0.05, 0.05, 0.05, 0.05)
		_bar(Vector3(x, 0.3, cz + 0.1875), Vector3(x, 0.3, cz - 0.1875), Vector3.RIGHT, 0.04, 0.04, 0.04, 0.04)
	_bar(Vector3(cx - 0.45, 1.2, cz), Vector3(cx + 0.45, 1.2, cz), Vector3.UP, 0.05, 0.05, 0.05, 0.05)
	_bar(Vector3(cx - 0.45, 0.45, cz + 0.156), Vector3(cx + 0.45, 0.45, cz + 0.156), Vector3.UP, 0.05, 0.05, 0.05, 0.05)
	_bar(Vector3(cx - 0.45, 0.95, cz + 0.052), Vector3(cx + 0.45, 0.95, cz + 0.052), Vector3.UP, 0.05, 0.05, 0.05, 0.05)
	for k in 3:
		var x2: float = cx + (float(k) - 1.0) * 0.25
		_pedang_dir(Vector3(x2, 0.05, cz + 0.3), Vector3(0.0, 1.0, -0.24), 0.62)


# Landasan tempa (tanduk menghadap -X) di atas tunggul berpita besi + palu bersandar
func _landasan(cx: float, cz: float) -> void:
	_use("Rak_Kayu")
	_cyl(Vector3(cx, 0.0, cz), Vector3(cx, 0.55, cz), 0.25, 0.22, 10, true, true)
	if DETAIL_EXTERIOR:
		for k in 6:                                                                      # akar menjalar di dasar tunggul
			var ak := TAU * float(k) / 6.0 + 0.3
			_ellip(Vector3(cx + cos(ak) * 0.25, 0.04, cz + sin(ak) * 0.25), 0.08, 0.05, 0.05, 5, 3)
	_use("Besi")
	_cyl(Vector3(cx, 0.5, cz), Vector3(cx, 0.53, cz), 0.255, 0.255, 10, true, true)            # pita besi tunggul
	_pbox(Vector3(cx - 0.17, 0.55, cz - 0.1), Vector3(cx + 0.17, 0.61, cz + 0.1))              # kaki landasan
	_pbox(Vector3(cx - 0.11, 0.61, cz - 0.07), Vector3(cx + 0.11, 0.71, cz + 0.07))            # pinggang
	_pbox(Vector3(cx - 0.21, 0.71, cz - 0.095), Vector3(cx + 0.21, 0.79, cz + 0.095))          # muka landasan
	_cyl(Vector3(cx - 0.2, 0.75, cz), Vector3(cx - 0.5, 0.745, cz), 0.07, 0.012, 8, false, true)  # tanduk
	_pbox(Vector3(cx + 0.21, 0.72, cz - 0.07), Vector3(cx + 0.3, 0.79, cz + 0.07))             # ekor
	_use("Kayu_Senjata")
	_cyl(Vector3(cx + 0.3, 0.0, cz + 0.22), Vector3(cx + 0.24, 0.52, cz + 0.2), 0.016, 0.016, 6, true, true)   # gagang palu
	_use("Besi")
	_pbox(Vector3(cx + 0.17, 0.52, cz + 0.16), Vector3(cx + 0.33, 0.6, cz + 0.24))            # kepala palu


# Peti perkakas terbuka (papan dan tiang sudut) berisi palu, tang, pahat, gergaji
func _peti_perkakas(cx: float, cz: float) -> void:
	var x0 := cx - 0.3
	var x1 := cx + 0.3
	var z0 := cz - 0.25
	var z1 := cz + 0.25
	_use("Peti_Kayu")
	_pbox(Vector3(x0, 0.0, z0), Vector3(x1, 0.03, z1))
	_pbox(Vector3(x0, 0.03, z1 - 0.03), Vector3(x1, 0.35, z1))
	_pbox(Vector3(x0, 0.03, z0), Vector3(x1, 0.35, z0 + 0.03))
	_pbox(Vector3(x0, 0.03, z0 + 0.03), Vector3(x0 + 0.03, 0.35, z1 - 0.03))
	_pbox(Vector3(x1 - 0.03, 0.03, z0 + 0.03), Vector3(x1, 0.35, z1 - 0.03))
	for px in [x0, x1 - 0.04]:
		for pz in [z0, z1 - 0.04]:
			_pbox(Vector3(px, 0.0, pz), Vector3(px + 0.04, 0.38, pz + 0.04))
	_use("Kayu_Senjata")
	_cyl(Vector3(cx - 0.15, 0.05, cz - 0.05), Vector3(cx - 0.17, 0.62, cz - 0.03), 0.014, 0.014, 6, true, true)   # gagang palu 1
	_cyl(Vector3(cx, 0.05, cz + 0.1), Vector3(cx + 0.02, 0.55, cz + 0.08), 0.014, 0.014, 6, true, true)           # gagang palu 2
	_use("Besi")
	_pbox(Vector3(cx - 0.25, 0.6, cz - 0.09), Vector3(cx - 0.09, 0.68, cz + 0.03))                               # kepala palu 1
	_pbox(Vector3(cx - 0.09, 0.53, cz + 0.04), Vector3(cx + 0.11, 0.6, cz + 0.12))                               # kepala palu 2
	_bar(Vector3(cx + 0.14, 0.05, cz - 0.1), Vector3(cx + 0.09, 0.7, cz + 0.0), Vector3.RIGHT, 0.03, 0.03, 0.012, 0.012)   # tang (bilah 1)
	_bar(Vector3(cx + 0.2, 0.05, cz - 0.02), Vector3(cx + 0.11, 0.7, cz + 0.0), Vector3.RIGHT, 0.03, 0.03, 0.012, 0.012)   # tang (bilah 2)
	_cyl(Vector3(cx - 0.05, 0.05, cz - 0.15), Vector3(cx - 0.06, 0.5, cz - 0.14), 0.012, 0.012, 6, true, true)    # pahat
	_bar(Vector3(cx + 0.22, 0.05, cz + 0.12), Vector3(cx + 0.2, 0.6, cz + 0.1), Vector3.BACK, 0.12, 0.1, 0.006, 0.006)    # gergaji


# Dua pita besi pada tong (r, h = ukuran tong dari _tong)
func _pita_tong(x: float, y0: float, z: float, r: float, h: float) -> void:
	for f in [0.17, 0.78]:
		var yy: float = y0 + h * float(f)
		_cyl(Vector3(x, yy, z), Vector3(x, yy + 0.04, z), r * 1.07, r * 1.07, 12, true, true)


# Tiang lentera; sx = arah lengan (-1 ke kiri, +1 ke kanan)
func _tiang_lentera(px: float, pz: float, sx: float) -> void:
	_use("Tiang_Lentera")
	_pbox(Vector3(px - 0.15, 0.0, pz - 0.15), Vector3(px + 0.15, 0.25, pz + 0.15))
	_pbox(Vector3(px - 0.08, 0.25, pz - 0.08), Vector3(px + 0.08, 2.7, pz + 0.08))
	var xa: float = px + sx * 0.7
	_pbox(Vector3(minf(px, xa), 2.45, pz - 0.04), Vector3(maxf(px, xa), 2.53, pz + 0.04))
	_use("Lentera")
	var xl: float = px + sx * 0.62
	_pbox(Vector3(xl - 0.12, 2.1, pz - 0.12), Vector3(xl + 0.12, 2.45, pz + 0.12))


# =====================================================================
# INTERIOR TOKO BAHAN MAKANAN -- VERSI DETAIL (aktif bila DETAIL_MAKANAN = true)
# Posisi dan ukuran luar sama dengan versi dasar; yang bertambah hanya detail:
# susunan batu perapian, rak berlis, keranjang/guci/toples bertutup, makanan, karung terbuka/terikat, dll.
# Surface baru (untuk material nanti): Toples, Tutup, Tanah_Liat, Keranjang, Rempah, Kain, Api, Abu, Besi, Tali, Lilin.
# =====================================================================
func _interior() -> void:
	if DETAIL_MAKANAN:
		_interior_detail()
	else:
		_interior_dasar()


func _interior_detail() -> void:
	_rak_sembako_d()
	_perapian_d()
	_kayu_bakar_d()
	_meja_display_d()
	_meja_layanan_d()
	_karung_dan_tong_d()


# ---------- Rak sembako (belakang kiri) ----------
func _rak_sembako_d() -> void:
	var rx0 := -3.8
	var rx1 := -2.8
	var rz0 := -4.5
	var rz1 := -3.95
	_use("Rak_Sembako")
	_pbox(Vector3(rx0, FY, rz0), Vector3(rx0 + 0.06, FY + 2.0, rz1))
	_pbox(Vector3(rx1 - 0.06, FY, rz0), Vector3(rx1, FY + 2.0, rz1))
	_pbox(Vector3(rx0, FY, rz0), Vector3(rx1, FY + 2.0, rz0 + 0.03))
	_pbox(Vector3(rx0 + 0.06, FY, rz1 - 0.03), Vector3(rx1 - 0.06, FY + 0.15, rz1))            # papan tendang
	for h in [0.15, 0.65, 1.15, 1.65, 1.96]:
		_pbox(Vector3(rx0, FY + h, rz0), Vector3(rx1, FY + h + 0.04, rz1))
		_pbox(Vector3(rx0 + 0.06, FY + h + 0.04, rz1 - 0.02), Vector3(rx1 - 0.06, FY + h + 0.075, rz1))      # bibir depan
		if h < 1.9:
			_pbox(Vector3(rx0 + 0.06, FY + h - 0.05, rz1 - 0.1), Vector3(rx1 - 0.06, FY + h, rz1 - 0.07))   # penopang bawah papan
	_pbox(Vector3(rx0 - 0.03, FY + 2.0, rz0), Vector3(rx1 + 0.03, FY + 2.05, rz1 + 0.03))     # mahkota rak
	_pbox(Vector3(rx0 - 0.015, FY + 2.05, rz0), Vector3(rx1 + 0.015, FY + 2.08, rz1 + 0.015))
	_pbox(Vector3(rx0 + 0.06, FY + 1.9, rz1), Vector3(rx1 - 0.06, FY + 1.93, rz1 + 0.03))     # rel gantung rempah
	# tingkat 1: guci tanah liat
	_pot_tanah(-3.55, FY + 0.19, -4.2, 0.13, 0.28)
	_pot_tanah(-3.18, FY + 0.19, -4.2, 0.11, 0.24)
	_pot_tanah(-2.95, FY + 0.19, -4.12, 0.07, 0.16)
	# tingkat 2: 3 keranjang berisi hasil kebun
	var xs := [-3.58, -3.28, -2.98]
	for k in 3:
		var bx: float = xs[k]
		_keranjang(bx, FY + 0.69, -4.2, 0.12, 0.1)
		_use("Makanan")
		_ellip(Vector3(bx, FY + 0.79, -4.2), 0.1, 0.04, 0.1, 6, 3)
		for i in 3:
			var a := TAU * float(i) / 3.0 + float(k)
			_ellip(Vector3(bx + cos(a) * 0.04, FY + 0.83, -4.2 + sin(a) * 0.04), 0.03, 0.028, 0.03, 6, 3)
	# tingkat 3: toples bertutup
	var jx := [-3.66, -3.5, -3.34, -3.18, -3.02]
	for k in 5:
		var jh := 0.16 + 0.04 * float(k % 2)
		_toples(jx[k], FY + 1.19, -4.2, 0.05, jh)
	# tingkat 4: guci dan toples
	_pot_tanah(-3.55, FY + 1.69, -4.2, 0.1, 0.22)
	_pot_tanah(-3.22, FY + 1.69, -4.2, 0.09, 0.2)
	_toples(-2.98, FY + 1.69, -4.2, 0.045, 0.18)
	# ikatan rempah menggantung dari rel
	for x in [-3.6, -3.3, -3.0]:
		_use("Tali")
		_cyl(Vector3(x, FY + 1.9, -3.92), Vector3(x, FY + 1.84, -3.92), 0.006, 0.006, 4, true, true)
		_use("Rempah")
		_cyl(Vector3(x, FY + 1.84, -3.92), Vector3(x, FY + 1.68, -3.92), 0.01, 0.045, 6, true, true)
		_ellip(Vector3(x, FY + 1.68, -3.92), 0.05, 0.025, 0.05, 6, 3)


# ---------- Perapian batu: tumpukan batu, tungku, kuali, perkakas ----------
func _perapian_d() -> void:
	var x0 := -2.275
	var x1 := -0.775
	var zb := -4.5
	var zf := -3.65
	_use("Perapian")
	_pbox(Vector3(x0 - 0.05, FY, zb), Vector3(x1 + 0.05, FY + 0.2, -3.55))                 # inti alas
	var wx := [0.22, 0.3, 0.26, 0.28, 0.24, 0.3]
	var xa := x0 - 0.05
	for k in 6:                                                                              # batu tepi depan alas
		_stone(Vector3(xa + 0.003, FY, -3.55), Vector3(xa + float(wx[k]) - 0.003, FY + 0.2, -3.45), 100 + k)
		xa += float(wx[k])
	var rows := 8
	var rh := 1.1 / float(rows)
	for r in rows:                                                                           # dua tiang batu (susunan selang-seling)
		var ya := FY + 0.2 + rh * float(r)
		var cuts: Array = [0.0, 0.55, 1.0] if r % 2 == 0 else [0.0, 0.4, 1.0]
		for p in [0, 1]:
			var px0: float = x0 if p == 0 else x1 - 0.35
			for c in 2:
				var xa2: float = px0 + 0.35 * float(cuts[c])
				var xb2: float = px0 + 0.35 * float(cuts[c + 1])
				_stone(Vector3(xa2 + 0.003, ya + 0.003, zb), Vector3(xb2 - 0.003, ya + rh - 0.003, zf), 200 + r * 4 + p * 2 + c)
	for k in 5:                                                                              # ambang (batu kunci lebih tinggi)
		var xa3 := x0 + 0.3 * float(k)
		var tp := FY + 1.5 + (0.03 if k == 2 else 0.0)
		_stone(Vector3(xa3 + 0.003, FY + 1.3, zb), Vector3(xa3 + 0.3 - 0.003, tp, zf), 300 + k)
	_pbox(Vector3(x0 - 0.1, FY + 1.5, zb), Vector3(x1 + 0.1, FY + 1.57, zf - 0.08))         # rak perapian (mantel)
	var layers := 11                                                                         # tudung batu bertingkat
	var lh := (3.0 - (FY + 1.57)) / float(layers)
	for i in layers:
		var t := (float(i) + 0.5) / float(layers)
		var xl := lerpf(x0, -2.025, t)
		var xr := lerpf(x1, -1.025, t)
		var zfr := lerpf(zf, -4.1, t)
		var ya4 := FY + 1.57 + lh * float(i)
		var w := xr - xl
		var cuts2: Array = [0.0, 0.28 + 0.12 * _h(i), 0.62 + 0.12 * _h(i + 40), 1.0]
		for c in 3:
			_stone(Vector3(xl + w * float(cuts2[c]) + 0.003, ya4 + 0.003, zb), Vector3(xl + w * float(cuts2[c + 1]) - 0.003, ya4 + lh - 0.003, zfr), 400 + i * 3 + c)
	# tungku: dinding belakang & lantai
	_pbox(Vector3(-1.925, FY + 0.2, zb), Vector3(-1.125, FY + 1.3, zb + 0.05))
	_pbox(Vector3(-1.925, FY + 0.2, zb), Vector3(-1.125, FY + 0.24, -3.7))
	# penyangga kayu (andiron), kayu api, bara, nyala api
	_use("Besi")
	for ax in [-1.85, -1.2]:
		_pbox(Vector3(ax - 0.015, FY + 0.24, -4.4), Vector3(ax + 0.015, FY + 0.27, -3.8))
		_cyl(Vector3(ax, FY + 0.24, -3.8), Vector3(ax, FY + 0.55, -3.8), 0.015, 0.015, 6, true, true)
		_ellip(Vector3(ax, FY + 0.57, -3.8), 0.025, 0.025, 0.025, 6, 3)
		_cyl(Vector3(ax, FY + 0.24, -4.4), Vector3(ax, FY + 0.38, -4.4), 0.015, 0.015, 6, true, true)
	_use("Kayu_Bakar")
	_frustum("x", Vector3(0, FY + 0.33, -4.22), -1.9, -1.15, 0.06, 0.06, 8, true, true)
	_frustum("x", Vector3(0, FY + 0.33, -4.0), -1.9, -1.15, 0.055, 0.055, 8, true, true)
	_frustum("x", Vector3(0, FY + 0.44, -4.11), -1.88, -1.17, 0.05, 0.05, 8, true, true)
	_use("Abu")
	_ellip(Vector3(-1.52, FY + 0.26, -4.1), 0.42, 0.03, 0.27, 8, 3)
	_use("Api")
	for f in [Vector3(-1.75, 0.0, -4.15), Vector3(-1.6, 0.0, -4.05), Vector3(-1.45, 0.0, -4.18), Vector3(-1.32, 0.0, -4.02), Vector3(-1.55, 0.0, -4.12)]:
		var fh := 0.22 + 0.14 * _h(int(f.x * 100.0))
		_cyl(Vector3(f.x, FY + 0.38, f.z), Vector3(f.x + 0.02, FY + 0.38 + fh, f.z), 0.06, 0.005, 6, true, true)
	# tiang tungku, lengan dan kuali gantung
	_use("Besi")
	_cyl(Vector3(-1.2, FY + 0.25, -4.4), Vector3(-1.2, FY + 1.25, -4.4), 0.014, 0.014, 6, true, true)
	_bar(Vector3(-1.2, FY + 1.2, -4.4), Vector3(-1.55, FY + 1.2, -4.1), Vector3.UP, 0.025, 0.025, 0.025, 0.025)
	_cyl(Vector3(-1.55, FY + 1.2, -4.1), Vector3(-1.55, FY + 0.92, -4.1), 0.004, 0.004, 4, true, true)
	_ellip(Vector3(-1.55, FY + 0.78, -4.1), 0.16, 0.13, 0.16, 10, 4)
	_frustum("y", Vector3(-1.55, 0, -4.1), FY + 0.88, FY + 0.91, 0.15, 0.15, 10, true, true)
	_bar(Vector3(-1.7, FY + 0.9, -4.1), Vector3(-1.55, FY + 0.98, -4.1), Vector3.BACK, 0.012, 0.012, 0.012, 0.012)
	_bar(Vector3(-1.55, FY + 0.98, -4.1), Vector3(-1.4, FY + 0.9, -4.1), Vector3.BACK, 0.012, 0.012, 0.012, 0.012)
	# perkakas bersandar di tiang kiri: pengorek dan sekop abu
	_cyl(Vector3(-2.2, FY, -3.55), Vector3(-2.17, FY + 1.1, -3.62), 0.01, 0.01, 6, true, true)
	_cyl(Vector3(-2.17, FY + 1.1, -3.62), Vector3(-2.1, FY + 1.1, -3.62), 0.008, 0.008, 4, true, true)
	_cyl(Vector3(-2.1, FY + 0.02, -3.55), Vector3(-2.07, FY + 1.0, -3.62), 0.01, 0.01, 6, true, true)
	_ext_dir([Vector2(-0.05, 0.0), Vector2(0.05, 0.0), Vector2(0.055, 0.1), Vector2(0.0, 0.16), Vector2(-0.055, 0.1)], Vector3(-2.1, FY + 0.02, -3.55), Vector3(0.03, 1.0, -0.07), Vector3.RIGHT, 0.01)
	# di atas rak perapian: dua kandil dan satu guci
	for cx in [-2.05, -0.85]:
		_use("Besi")
		_frustum("y", Vector3(cx, 0, -4.0), FY + 1.57, FY + 1.6, 0.05, 0.04, 8, true, true)
		_frustum("y", Vector3(cx, 0, -4.0), FY + 1.6, FY + 1.75, 0.012, 0.012, 6, false, true)
		_frustum("y", Vector3(cx, 0, -4.0), FY + 1.75, FY + 1.78, 0.03, 0.025, 8, true, true)
		_use("Lilin")
		_frustum("y", Vector3(cx, 0, -4.0), FY + 1.78, FY + 1.92, 0.015, 0.015, 6, false, true)
	_pot_tanah(-1.45, FY + 1.57, -4.05, 0.09, 0.2)


# ---------- Tumpukan kayu bakar (disusun piramida + patok penahan) ----------
func _kayu_bakar_d() -> void:
	_use("Kayu_Bakar")
	var rows := [[0.065, [-4.2, -4.07, -3.94, -3.81]], [0.178, [-4.135, -4.005, -3.875]], [0.291, [-4.07, -3.94]], [0.404, [-4.005]]]
	var n := 0
	for r in rows:
		for z in r[1]:
			var rad := 0.055 + 0.012 * _h(n)
			var lx0 := -0.52 + 0.04 * _h(n + 20)
			var lx1 := 0.2 + 0.03 * _h(n + 60)
			_frustum("x", Vector3(0, FY + float(r[0]), float(z)), lx0, lx1, rad, rad, 8, true, true)
			_frustum("x", Vector3(0, FY + float(r[0]), float(z)), lx1, lx1 + 0.004, rad * 0.55, rad * 0.55, 8, false, true)   # lingkar tahun
			n += 1
	for k in 5:                                                                              # ranting kecil bersandar di depan
		var kx := 0.02 + 0.025 * float(k)
		_cyl(Vector3(kx, FY, -3.68), Vector3(kx - 0.02, FY + 0.5, -3.77), 0.01, 0.01, 5, true, true)
	_use("Rak_Kayu")
	for px in [-0.58, 0.24]:                                                                 # patok penahan di kedua ujung
		for pz in [-4.26, -3.78]:
			_pbox(Vector3(px, FY, pz), Vector3(px + 0.04, FY + 0.58, pz + 0.04))
		_pbox(Vector3(px, FY + 0.55, -4.26), Vector3(px + 0.04, FY + 0.58, -3.74))


# ---------- Meja display bahan pangan & kelontong ----------
func _meja_display_d() -> void:
	var mx0 := -2.95
	var mx1 := -1.95
	var mz0 := -2.6
	var mz1 := -0.6
	var ty := FY + 0.86
	_use("Meja_Kayu")
	var wd := (mx1 - mx0) / 4.0
	for k in 4:                                                                              # papan atas (4 papan)
		_pbox(Vector3(mx0 + wd * float(k) + 0.002, FY + 0.8, mz0), Vector3(mx0 + wd * float(k + 1) - 0.002, ty, mz1))
	_pbox(Vector3(mx0 + 0.03, FY + 0.72, mz0 + 0.02), Vector3(mx1 - 0.03, FY + 0.8, mz0 + 0.045))      # lis bawah papan
	_pbox(Vector3(mx0 + 0.03, FY + 0.72, mz1 - 0.045), Vector3(mx1 - 0.03, FY + 0.8, mz1 - 0.02))
	_pbox(Vector3(mx0 + 0.02, FY + 0.72, mz0 + 0.045), Vector3(mx0 + 0.045, FY + 0.8, mz1 - 0.045))
	_pbox(Vector3(mx1 - 0.045, FY + 0.72, mz0 + 0.045), Vector3(mx1 - 0.02, FY + 0.8, mz1 - 0.045))
	for lx in [mx0 + 0.05, mx1 - 0.05]:
		for lz in [mz0 + 0.05, mz1 - 0.05]:
			_kaki_meja(lx, lz)
	_pbox(Vector3(mx0 + 0.05, FY + 0.25, mz0 + 0.05), Vector3(mx1 - 0.05, FY + 0.28, mz1 - 0.05))    # rak bawah
	for lx in [mx0 + 0.05, mx1 - 0.05]:
		_pbox(Vector3(lx - 0.012, FY + 0.2, mz0 + 0.05), Vector3(lx + 0.012, FY + 0.25, mz1 - 0.05))   # palang bawah
	# alas kain di atas meja dengan ujung menjuntai
	_use("Kain")
	_pbox(Vector3(-2.9, ty, mz0 + 0.05), Vector3(-2.0, ty + 0.006, mz1 - 0.05))
	_pbox(Vector3(-2.9, ty - 0.15, mz1 - 0.056), Vector3(-2.0, ty + 0.006, mz1 - 0.05))
	_pbox(Vector3(-2.9, ty - 0.15, mz0 + 0.05), Vector3(-2.0, ty + 0.006, mz0 + 0.056))
	# mangkuk apel
	_use("Meja_Kayu")
	_frustum("y", Vector3(-2.45, 0, -2.25), ty, ty + 0.08, 0.11, 0.17, 10, true, false)
	_use("Makanan")
	for i in 6:
		var a := TAU * float(i) / 6.0
		_ellip(Vector3(-2.45 + cos(a) * 0.09, ty + 0.09, -2.25 + sin(a) * 0.09), 0.036, 0.034, 0.036, 6, 3)
	for i in 3:
		var a2 := TAU * float(i) / 3.0 + 0.5
		_ellip(Vector3(-2.45 + cos(a2) * 0.04, ty + 0.13, -2.25 + sin(a2) * 0.04), 0.036, 0.034, 0.036, 6, 3)
	_ellip(Vector3(-2.45, ty + 0.16, -2.25), 0.036, 0.034, 0.036, 6, 3)
	# keju bulat + irisan segitiga + alur
	_frustum("y", Vector3(-2.15, 0, -1.75), ty, ty + 0.1, 0.2, 0.2, 12, true, true)
	_ext([Vector2(0, 0), Vector2(0.17, -0.045), Vector2(0.17, 0.045)], Vector3(-2.55, ty + 0.05, -1.95), Vector3.RIGHT, Vector3.BACK, Vector3.UP, 0.1)
	# roti bulat dengan sayatan, dua baguette
	for p in [Vector2(-2.72, -1.45), Vector2(-2.72, -1.2), Vector2(-2.55, -0.95)]:
		_ellip(Vector3(p.x, ty + 0.045, p.y), 0.11, 0.05, 0.1, 8, 3)
		_bar(Vector3(p.x - 0.07, ty + 0.09, p.y - 0.02), Vector3(p.x + 0.07, ty + 0.09, p.y + 0.02), Vector3.UP, 0.012, 0.012, 0.006, 0.006)
	_ellip(Vector3(-2.36, ty + 0.035, -1.1), 0.035, 0.035, 0.22, 6, 3)
	_ellip(Vector3(-2.27, ty + 0.035, -1.05), 0.035, 0.035, 0.22, 6, 3)
	# toples selai (bertutup, berlabel)
	for z in [-1.0, -0.88, -0.76, -0.66]:
		_toples(-2.15, ty, z, 0.05, 0.12)
		_use("Kain")
		_frustum("y", Vector3(-2.15, 0, z), ty + 0.04, ty + 0.09, 0.053, 0.053, 10, false, false)
	# di bawah meja: dua keranjang berisi umbi
	_keranjang(-2.45, FY + 0.28, -2.0, 0.16, 0.14)
	_keranjang(-2.45, FY + 0.28, -1.2, 0.15, 0.13)
	_use("Makanan")
	for bz in [-2.0, -1.2]:
		_ellip(Vector3(-2.45, FY + 0.43, bz), 0.12, 0.05, 0.12, 6, 3)
		for i in 4:
			var a3 := TAU * float(i) / 4.0
			_ellip(Vector3(-2.45 + cos(a3) * 0.05, FY + 0.49, bz + sin(a3) * 0.05), 0.04, 0.035, 0.04, 6, 3)


func _kaki_meja(x: float, z: float) -> void:
	_kaki_meja_y(x, z, FY)


# Kaki meja bubut dengan dasar di ketinggian yb
func _kaki_meja_y(x: float, z: float, yb: float) -> void:
	_use("Meja_Kayu")
	_pbox(Vector3(x - 0.035, yb + 0.7, z - 0.035), Vector3(x + 0.035, yb + 0.8, z + 0.035))
	_frustum("y", Vector3(x, 0, z), yb + 0.28, yb + 0.7, 0.026, 0.032, 8, false, false)
	_ellip(Vector3(x, yb + 0.5, z), 0.04, 0.035, 0.04, 6, 3)
	_frustum("y", Vector3(x, 0, z), yb + 0.05, yb + 0.28, 0.03, 0.026, 8, false, false)
	_pbox(Vector3(x - 0.04, yb, z - 0.04), Vector3(x + 0.04, yb + 0.05, z + 0.04))


# ---------- Meja layanan di bawah jendela kiri ----------
func _meja_layanan_d() -> void:
	var top := FY + 0.9
	_use("Meja_Kayu")
	_pbox(Vector3(-3.8, FY, -3.0), Vector3(-3.42, FY + 0.82, -0.8))             # badan (panel masuk 0.02)
	_pbox(Vector3(-3.8, FY + 0.82, -3.0), Vector3(-3.3, top, -0.8))             # papan atas
	_pbox(Vector3(-3.32, top, -3.0), Vector3(-3.3, top + 0.025, -0.8))          # bibir tepi depan
	for zc in [-2.97, -2.42, -1.87, -1.32, -0.83]:                              # tiang pembatas panel
		_pbox(Vector3(-3.42, FY, zc - 0.03), Vector3(-3.4, FY + 0.82, zc + 0.03))
	_pbox(Vector3(-3.42, FY, -3.0), Vector3(-3.4, FY + 0.08, -0.8))             # rel bawah
	_pbox(Vector3(-3.42, FY + 0.7, -3.0), Vector3(-3.4, FY + 0.82, -0.8))       # rel atas
	var bt := top
	_keranjang(-3.55, bt, -2.6, 0.15, 0.1)
	_keranjang(-3.55, bt, -1.8, 0.15, 0.1)
	_use("Makanan")
	for i in 5:                                                                  # roti kecil di keranjang pertama
		var a := TAU * float(i) / 5.0
		_ellip(Vector3(-3.55 + cos(a) * 0.07, bt + 0.11, -2.6 + sin(a) * 0.07), 0.05, 0.035, 0.045, 6, 3)
	_ellip(Vector3(-3.55, bt + 0.13, -2.6), 0.05, 0.035, 0.045, 6, 3)
	for i in 5:                                                                  # apel di keranjang kedua
		var a2 := TAU * float(i) / 5.0 + 0.4
		_ellip(Vector3(-3.55 + cos(a2) * 0.07, bt + 0.11, -1.8 + sin(a2) * 0.07), 0.036, 0.034, 0.036, 6, 3)
	_ellip(Vector3(-3.55, bt + 0.14, -1.8), 0.036, 0.034, 0.036, 6, 3)
	for z in [-1.3, -1.15, -1.0]:
		_toples(-3.55, bt, z, 0.05, 0.13)
	# cabai kering dan bawang putih menggantung di dinding kiri
	_use("Tali")
	_cyl(Vector3(-3.97, FY + 2.3, -3.12), Vector3(-3.97, FY + 1.4, -3.12), 0.004, 0.004, 4, true, true)
	_cyl(Vector3(-3.97, FY + 2.3, -0.62), Vector3(-3.97, FY + 1.55, -0.62), 0.004, 0.004, 4, true, true)
	_use("Rempah")
	for i in 10:
		var side := -1.0 if i % 2 == 0 else 1.0
		_ellip(Vector3(-3.962, FY + 2.25 - float(i) * 0.085, -3.12 + side * 0.022), 0.014, 0.05, 0.014, 5, 3)
	for i in 8:
		var side2 := -1.0 if i % 2 == 0 else 1.0
		_ellip(Vector3(-3.955, FY + 2.22 - float(i) * 0.09, -0.62 + side2 * 0.025), 0.032, 0.034, 0.032, 6, 3)


# ---------- Karung terbuka/terikat dan tong biji-bijian ----------
func _karung_dan_tong_d() -> void:
	_karung_d(-3.55, FY, -3.62, true)
	_karung_d(-3.0, FY, -3.62, false)
	_karung_d(-3.0, FY, -3.05, true)
	_karung_d(-2.95, FY, 0.05, false)
	var bx := -3.4
	var bz := -0.4
	var h := 0.8
	_use("Tong")
	_tong(bx, FY, bz, 0.3, h)
	_use("Besi")
	_pita_tong(bx, FY, bz, 0.3, h)
	_cyl(Vector3(bx, FY + h - 0.02, bz), Vector3(bx, FY + h + 0.02, bz), 0.31, 0.31, 12, false, true)       # bibir atas
	_use("Makanan")
	_ellip(Vector3(bx, FY + h + 0.01, bz), 0.26, 0.07, 0.26, 10, 3)                                         # gundukan biji
	_use("Kayu_Senjata")
	_cyl(Vector3(bx + 0.05, FY + h + 0.05, bz + 0.02), Vector3(bx + 0.3, FY + h + 0.22, bz + 0.1), 0.012, 0.012, 6, true, true)
	_frustum("y", Vector3(bx + 0.05, 0, bz + 0.02), FY + h + 0.04, FY + h + 0.09, 0.04, 0.07, 8, true, false)


func _karung_d(x: float, y: float, z: float, buka: bool) -> void:
	_use("Karung")
	_frustum("y", Vector3(x, 0, z), y, y + 0.2, 0.2, 0.235, 10, true, false)
	_frustum("y", Vector3(x, 0, z), y + 0.2, y + 0.42, 0.235, 0.2, 10, false, false)
	if buka:
		_frustum("y", Vector3(x, 0, z), y + 0.42, y + 0.5, 0.2, 0.225, 10, false, false)      # bibir digulung keluar
		_use("Makanan")
		_ellip(Vector3(x, y + 0.5, z), 0.19, 0.08, 0.19, 8, 3)                                  # gundukan biji
	else:
		_frustum("y", Vector3(x, 0, z), y + 0.42, y + 0.54, 0.2, 0.07, 10, false, false)       # leher dikerutkan
		_frustum("y", Vector3(x, 0, z), y + 0.54, y + 0.62, 0.07, 0.11, 10, false, true)       # ujung berumbai
		_use("Tali")
		_frustum("y", Vector3(x, 0, z), y + 0.5, y + 0.525, 0.08, 0.08, 10, true, true)         # tali pengikat


# ---------- Bentuk bantu interior ----------
func _h(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898 + 4.1) * 43758.5453, 1.0)


# Batu kasar: kotak dengan sisi atas agak masuk dan sudut bergetar (tetap konveks)
func _stone(a: Vector3, b: Vector3, sd: int) -> void:
	var c := (a + b) * 0.5
	var hx := (b.x - a.x) * 0.5
	var hy := (b.y - a.y) * 0.5
	var hz := (b.z - a.z) * 0.5
	var p: Array = []
	for k in 8:
		var sx := 1.0 if (k & 1) != 0 else -1.0
		var sy := 1.0 if (k & 2) != 0 else -1.0
		var sz := 1.0 if (k & 4) != 0 else -1.0
		var jx := (_h(sd * 8 + k) - 0.5) * 0.014
		var jy := (_h(sd * 8 + k + 3) - 0.5) * 0.014
		var jz := (_h(sd * 8 + k + 5) - 0.5) * 0.014
		var inset := 0.06 if sy > 0.0 else 0.0
		p.append(Vector3(c.x + sx * hx * (1.0 - inset) + jx, c.y + sy * hy + (jy if sy > 0.0 else 0.0), c.z + sz * hz * (1.0 - inset) + jz))
	for f in [[0, 4, 6, 2], [1, 3, 7, 5], [0, 1, 5, 4], [2, 6, 7, 3], [0, 2, 3, 1], [4, 5, 7, 6]]:
		_poly([p[f[0]], p[f[1]], p[f[2]], p[f[3]]], c)


func _toples(x: float, y: float, z: float, r: float, h: float) -> void:
	_use("Toples")
	_frustum("y", Vector3(x, 0, z), y, y + h * 0.72, r, r, 8, true, false)
	_frustum("y", Vector3(x, 0, z), y + h * 0.72, y + h * 0.88, r, r * 0.55, 8, false, false)
	_frustum("y", Vector3(x, 0, z), y + h * 0.88, y + h, r * 0.55, r * 0.55, 8, false, false)
	_use("Tutup")
	_frustum("y", Vector3(x, 0, z), y + h, y + h + 0.025, r * 0.62, r * 0.62, 8, false, true)
	_frustum("y", Vector3(x, 0, z), y + h + 0.025, y + h + 0.04, r * 0.15, r * 0.15, 5, false, true)


func _pot_tanah(x: float, y: float, z: float, r: float, h: float) -> void:
	_use("Tanah_Liat")
	_frustum("y", Vector3(x, 0, z), y, y + 0.025, r * 0.5, r * 0.55, 8, false, false)
	_ellip(Vector3(x, y + h * 0.42, z), r, h * 0.42, r, 8, 4)
	_frustum("y", Vector3(x, 0, z), y + h * 0.8, y + h * 0.95, r * 0.55, r * 0.62, 8, false, false)
	_frustum("y", Vector3(x, 0, z), y + h * 0.95, y + h, r * 0.7, r * 0.7, 8, false, true)
	if r > 0.085:
		for sx in [-1.0, 1.0]:
			_ellip(Vector3(x + float(sx) * r * 0.97, y + h * 0.6, z), 0.015, 0.04, 0.012, 4, 3)


func _keranjang(x: float, y: float, z: float, r: float, h: float) -> void:
	_use("Keranjang")
	_frustum("y", Vector3(x, 0, z), y, y + h, r * 0.8, r, 8, false, false)
	for fr in [0.25, 0.6]:
		var yy := y + h * float(fr)
		var rr := r * (0.8 + 0.2 * float(fr)) + 0.006
		_frustum("y", Vector3(x, 0, z), yy, yy + 0.015, rr, rr, 8, false, false)
	_frustum("y", Vector3(x, 0, z), y + h, y + h + 0.02, r * 1.02, r * 1.02, 8, false, true)


# =====================================================================
# INTERIOR (di dalam bangunan, di atas lantai Y = FY)
# =====================================================================
func _interior_dasar() -> void:
	# --- Rak penyimpanan sembako, dinding belakang kiri ---
	_use("Rak_Sembako")
	var rx0 := -3.8
	var rx1 := -2.8
	var rz0 := -4.5
	var rz1 := -3.95
	_pbox(Vector3(rx0, FY, rz0), Vector3(rx0 + 0.06, FY + 2.0, rz1))
	_pbox(Vector3(rx1 - 0.06, FY, rz0), Vector3(rx1, FY + 2.0, rz1))
	_pbox(Vector3(rx0, FY, rz0), Vector3(rx1, FY + 2.0, rz0 + 0.03))
	for h in [0.15, 0.65, 1.15, 1.65, 1.96]:
		_pbox(Vector3(rx0, FY + h, rz0), Vector3(rx1, FY + h + 0.04, rz1))

	# --- Perapian batu, tepat di bawah cerobong (X -2.275..-0.775; digeser +0.375 dari semula) ---
	_use("Perapian")
	_pbox(Vector3(-2.325, FY, -4.5), Vector3(-0.725, FY + 0.2, -3.45))         # alas
	_pbox(Vector3(-2.275, FY + 0.2, -4.5), Vector3(-1.925, FY + 1.3, -3.65))   # tiang kiri
	_pbox(Vector3(-1.125, FY + 0.2, -4.5), Vector3(-0.775, FY + 1.3, -3.65))   # tiang kanan
	_pbox(Vector3(-2.275, FY + 1.3, -4.5), Vector3(-0.775, FY + 1.5, -3.65))  # ambang
	var y0 := FY + 1.5
	var bl := Vector3(-2.275, y0, -4.5)
	var br := Vector3(-0.775, y0, -4.5)
	var fr := Vector3(-0.775, y0, -3.65)
	var fl := Vector3(-2.275, y0, -3.65)
	var tl := Vector3(-2.025, 3.0, -4.5)
	var tr := Vector3(-1.025, 3.0, -4.5)
	var tfr := Vector3(-1.025, 3.0, -4.1)
	var tfl := Vector3(-2.025, 3.0, -4.1)
	var hc := Vector3(-1.525, (y0 + 3.0) * 0.5, -4.2)
	for f in [[fl, fr, tfr, tfl], [bl, fl, tfl, tl], [br, tr, tfr, fr], [tl, tr, tfr, tfl]]:
		_poly(f, hc)

	# --- Tumpukan kayu bakar di samping perapian (batang sejajar sumbu X) ---
	_use("Kayu_Bakar")
	var rows := [[0.09, [-4.2, -4.02, -3.84]], [0.245, [-4.11, -3.93]], [0.4, [-4.02]]]
	for r in rows:
		for z in r[1]:
			_frustum("x", Vector3(0, FY + r[0], z), -0.525, 0.225, 0.09, 0.09, 8, true, true)

	# --- Meja display bahan pangan & kelontong (tengah-kiri) ---
	_use("Meja_Kayu")
	var mx0 := -2.95
	var mx1 := -1.95
	var mz0 := -2.6
	var mz1 := -0.6
	_pbox(Vector3(mx0, FY + 0.8, mz0), Vector3(mx1, FY + 0.86, mz1))        # papan atas
	_pbox(Vector3(mx0 + 0.05, FY + 0.25, mz0 + 0.05), Vector3(mx1 - 0.05, FY + 0.28, mz1 - 0.05))  # rak bawah
	for lx in [mx0 + 0.05, mx1 - 0.12]:
		for lz in [mz0 + 0.05, mz1 - 0.12]:
			_pbox(Vector3(lx, FY, lz), Vector3(lx + 0.07, FY + 0.8, lz + 0.07))
	# --- Meja layanan di bawah jendela kiri (ambang Y 1.0) ---
	_pbox(Vector3(-3.8, FY, -3.0), Vector3(-3.4, FY + 0.82, -0.8))
	_pbox(Vector3(-3.8, FY + 0.82, -3.0), Vector3(-3.3, FY + 0.9, -0.8))

	# --- Makanan, toples, keranjang ---
	_use("Makanan")
	var ty := FY + 0.86
	_frustum("y", Vector3(-2.45, 0, -2.2), ty, ty + 0.14, 0.17, 0.22, 10, true, true)   # keranjang apel
	_frustum("y", Vector3(-2.15, 0, -1.75), ty, ty + 0.1, 0.2, 0.2, 12, true, true)     # keju bulat
	for z in [-1.5, -1.25, -1.0]:
		_pbox(Vector3(-2.8, ty, z), Vector3(-2.5, ty + 0.1, z + 0.14))                   # roti
	for z in [-1.0, -0.88, -0.76, -0.64]:
		_frustum("y", Vector3(-2.15, 0, z), ty, ty + 0.13, 0.05, 0.05, 8, true, true)   # toples di meja
	for k in 3:
		for lv in [0.65, 1.15, 1.65]:
			var jx := rx0 + 0.2 + k * 0.3
			_frustum("y", Vector3(jx, 0, -4.22), FY + lv + 0.04, FY + lv + 0.2, 0.07, 0.07, 8, true, true)  # toples rak
	_frustum("y", Vector3(-3.55, 0, -2.6), FY + 0.9, FY + 1.05, 0.15, 0.2, 10, true, true)   # keranjang layanan 1
	_frustum("y", Vector3(-3.55, 0, -1.8), FY + 0.9, FY + 1.05, 0.15, 0.2, 10, true, true)   # keranjang layanan 2
	for z in [-1.3, -1.15, -1.0]:
		_frustum("y", Vector3(-3.55, 0, z), FY + 0.9, FY + 1.02, 0.05, 0.05, 8, true, true)  # toples layanan

	# --- Karung persediaan ---
	_use("Karung")
	for p in [Vector2(-3.55, -3.62), Vector2(-3.0, -3.62), Vector2(-3.0, -3.05), Vector2(-2.95, 0.05)]:
		_karung(p.x, FY, p.y)

	# --- Tong persediaan (biji-bijian) ---
	_use("Tong")
	_tong(-3.4, FY, -0.4, 0.3, 0.8)


# =====================================================================
# EXTERIOR (di luar bangunan, di atas alas plot Y = 0)
# =====================================================================
func _exterior_dasar() -> void:
	# --- Peti kayu bertumpuk (sudut kiri-belakang, sebelum kanopi) ---
	_use("Peti_Kayu")
	_pbox(Vector3(-4.85, 0.0, -4.55), Vector3(-4.25, 0.6, -3.95))
	_pbox(Vector3(-4.85, 0.0, -3.9), Vector3(-4.25, 0.6, -3.3))
	_pbox(Vector3(-4.8, 0.6, -4.5), Vector3(-4.3, 1.1, -4.0))
	_pbox(Vector3(-4.8, 0.0, -2.6), Vector3(-4.25, 0.35, -2.0))   # peti keranjang roti di bawah kanopi

	# --- Meja peti buah & sayuran (kiri-depan) ---
	_use("Meja_Kayu")
	_pbox(Vector3(-4.9, 0.8, -0.1), Vector3(-4.25, 0.86, 1.2))
	for lx in [-4.87, -4.32]:
		for lz in [-0.07, 1.13]:
			_pbox(Vector3(lx, 0.0, lz), Vector3(lx + 0.07, 0.8, lz + 0.07))

	_use("Makanan")
	for z in [-2.45, -2.3, -2.15]:
		_pbox(Vector3(-4.7, 0.35, z), Vector3(-4.4, 0.45, z + 0.12))                             # roti di peti
	_frustum("y", Vector3(-4.58, 0, 0.4), 0.86, 1.01, 0.17, 0.2, 10, true, true)             # keranjang
	for z in [0.9, 1.05]:
		_frustum("y", Vector3(-4.7, 0, z), 0.86, 0.99, 0.05, 0.05, 8, true, true)             # toples
	_frustum("y", Vector3(-4.45, 0, 1.0), 0.86, 0.99, 0.05, 0.05, 8, true, true)

	# --- Tong persediaan ---
	_use("Tong")
	_tong(-4.55, 0.0, 1.62, 0.34, 0.9)   # menempel ujung meja buah
	_tong(-3.8, 0.0, 1.08, 0.34, 0.9)    # menempel dinding depan

	# --- Undakan batu pintu masuk ---
	_use("Batu")
	_pbox(Vector3(-2.7, 0.0, 0.7), Vector3(-0.9, 0.12, 1.5))

	# --- Tiang lentera sudut kiri-belakang ---
	_use("Tiang_Lentera")
	_pbox(Vector3(-5.85, 0.0, -4.75), Vector3(-5.55, 0.25, -4.45))
	_pbox(Vector3(-5.78, 0.25, -4.68), Vector3(-5.62, 2.7, -4.52))
	_pbox(Vector3(-5.62, 2.45, -4.64), Vector3(-5.0, 2.53, -4.56))
	# --- Braket lentera di atas pintu ---
	_pbox(Vector3(-1.85, 2.7, 0.7), Vector3(-1.75, 2.78, 1.2))

	_use("Lentera")
	_pbox(Vector3(-5.12, 2.1, -4.72), Vector3(-4.88, 2.45, -4.48))
	_pbox(Vector3(-1.92, 2.35, 0.98), Vector3(-1.68, 2.7, 1.22))


# =====================================================================
# Bentuk dasar
# =====================================================================
func _karung(x: float, y: float, z: float) -> void:
	_frustum("y", Vector3(x, 0, z), y, y + 0.5, 0.22, 0.15, 10, true, false)
	_frustum("y", Vector3(x, 0, z), y + 0.5, y + 0.62, 0.15, 0.09, 10, false, true)


func _tong(x: float, y: float, z: float, r: float, h: float) -> void:
	_frustum("y", Vector3(x, 0, z), y, y + h * 0.5, r, r * 1.12, 10, true, false)
	_frustum("y", Vector3(x, 0, z), y + h * 0.5, y + h, r * 1.12, r, 10, false, true)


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


# Kerucut terpancung / silinder sepanjang sumbu "x" | "y" | "z".
# c = titik tengah pada dua sumbu lainnya. a0..a1 = rentang sepanjang sumbu.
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


# Silinder/kerucut terpancung dari titik p0 ke p1 (arah bebas)
func _cyl(p0: Vector3, p1: Vector3, r0: float, r1: float, seg: int, cap0: bool, cap1: bool) -> void:
	var a := (p1 - p0).normalized()
	var u := _perp_to(a, Vector3(0.37, 0.83, 0.41))
	var v := a.cross(u)
	var ring0: Array = []
	var ring1: Array = []
	for i in seg:
		var t := TAU * float(i) / float(seg)
		var dd := u * cos(t) + v * sin(t)
		ring0.append(p0 + dd * r0)
		ring1.append(p1 + dd * r1)
	var mid := (p0 + p1) * 0.5
	for i in seg:
		var j := (i + 1) % seg
		_poly([ring0[i], ring0[j], ring1[j], ring1[i]], mid)
	if cap0:
		_poly(ring0, mid)
	if cap1:
		_poly(ring1, mid)


# Balok pipih dari p0 ke p1; w = lebar (searah 'side'), t = tebal; boleh meruncing (w0,t0 -> w1,t1)
func _bar(p0: Vector3, p1: Vector3, side: Vector3, w0: float, w1: float, t0: float, t1: float) -> void:
	var a := (p1 - p0).normalized()
	var s := _perp_to(a, side)
	var n := a.cross(s)
	var c0: Array = [p0 - s * w0 * 0.5 - n * t0 * 0.5, p0 + s * w0 * 0.5 - n * t0 * 0.5,
			p0 + s * w0 * 0.5 + n * t0 * 0.5, p0 - s * w0 * 0.5 + n * t0 * 0.5]
	var c1: Array = [p1 - s * w1 * 0.5 - n * t1 * 0.5, p1 + s * w1 * 0.5 - n * t1 * 0.5,
			p1 + s * w1 * 0.5 + n * t1 * 0.5, p1 - s * w1 * 0.5 + n * t1 * 0.5]
	var mid := (p0 + p1) * 0.5
	for i in 4:
		var j := (i + 1) % 4
		_poly([c0[i], c0[j], c1[j], c1[i]], mid)
	_poly(c0, mid)
	_poly(c1, mid)


# Elipsoid (bola gepeng): seg = jumlah sisi keliling, rings = jumlah pita vertikal
func _ellip(c: Vector3, rx: float, ry: float, rz: float, seg: int, rings: int) -> void:
	var rows: Array = []
	for i in range(1, rings):
		var th := PI * float(i) / float(rings)
		var row: Array = []
		for j in seg:
			var ph := TAU * float(j) / float(seg)
			row.append(c + Vector3(rx * sin(th) * cos(ph), ry * cos(th), rz * sin(th) * sin(ph)))
		rows.append(row)
	var top := c + Vector3(0, ry, 0)
	var bot := c - Vector3(0, ry, 0)
	for j in seg:
		var k := (j + 1) % seg
		_poly([top, rows[0][k], rows[0][j]], c)
		_poly([bot, rows[rows.size() - 1][j], rows[rows.size() - 1][k]], c)
	for i in range(0, rows.size() - 1):
		for j in seg:
			var k := (j + 1) % seg
			_poly([rows[i][j], rows[i][k], rows[i + 1][k], rows[i + 1][j]], c)


# Poligon 2D konveks (pts) diekstrusi: titik (x,y) -> origin + ex*x + ey*y, tebal 'thick' searah ez
func _ext(pts: Array, origin: Vector3, ex: Vector3, ey: Vector3, ez: Vector3, thick: float) -> void:
	var f: Array = []
	var bk: Array = []
	var cen := Vector3.ZERO
	for p in pts:
		var q: Vector3 = origin + ex * p.x + ey * p.y
		f.append(q + ez * thick * 0.5)
		bk.append(q - ez * thick * 0.5)
		cen += q
	cen /= float(pts.size())
	_poly(f, cen)
	_poly(bk, cen)
	for i in pts.size():
		var j := (i + 1) % pts.size()
		_poly([f[i], f[j], bk[j], bk[i]], cen)


# Seperti _ext, tapi sumbu y mengikuti arah 'dir' (mis. batang tombak), sumbu x tegak lurus dir
func _ext_dir(pts: Array, origin: Vector3, dir: Vector3, side: Vector3, thick: float) -> void:
	var ey := dir.normalized()
	var ex := _perp_to(ey, side)
	_ext(pts, origin, ex, ey, ex.cross(ey), thick)


func _perp_to(a: Vector3, hint: Vector3) -> Vector3:
	var u := hint - a * hint.dot(a)
	if u.length() < 0.001:
		u = Vector3.RIGHT - a * Vector3.RIGHT.dot(a)
		if u.length() < 0.001:
			u = Vector3.BACK - a * Vector3.BACK.dot(a)
	return u.normalized()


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


# Poligon konveks -> segitiga; arah muka otomatis menghadap keluar dari titik 'center'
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


func _use(nm: String) -> void:
	if not _sts.has(nm):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_sts[nm] = s
	_st = _sts[nm]


func _bangun_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	for nm in _sts:
		(_sts[nm] as SurfaceTool).commit(m)
		m.surface_set_name(m.get_surface_count() - 1, nm)
	_sts.clear()
	_st = null
	return m


func _pasang(parent: Node, nm: String, mesh: ArrayMesh) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	parent.add_child(mi)
	_own(mi)
