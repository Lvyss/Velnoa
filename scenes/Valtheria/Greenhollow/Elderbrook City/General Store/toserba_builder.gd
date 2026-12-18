@tool
extends EditorScript
## toserba_builder.gd -- Blockout polos Toserba (Fase 3) + props toko bahan makanan, Godot 4.x
## CARA PAKAI:
##   1. (Opsional) Buka scene 3D dengan root Node3D. Kalau tidak ada scene terbuka,
##      skrip membuat scene baru, menyimpannya ke .tscn di bawah, lalu membukanya.
##   2. Buka file ini di Script Editor, lalu File > Run (Ctrl+Shift+X).
##   3. Muncul node "Toserba_Blockout" berisi satu MeshInstance3D "Bangunan" (+ dummy).
##   4. Otomatis tersimpan juga:
##        res://scenes/Valtheria/Greenhollow/Elderbrook City/General Store/general_store_blockout.tscn
##        res://scenes/Valtheria/Greenhollow/Elderbrook City/General Store/general_store_mesh.res
##      (SATU file .res: seluruh bangunan digabung jadi satu mesh, tiap bagian jadi surface
##       bernama: Alas, Lantai, Dinding_Batu, Dinding_Kayu, Cerobong, Teras, Atap)
##        <OUT>general_store_props_interior_makanan.res  (SATU mesh props dalam, surface per jenis)
##        <OUT>general_store_props_exterior_makanan.res  (SATU mesh props luar)
##        <OUT>general_store_props_kasir.res             (SATU mesh area kasir: meja L, kursi, perlengkapan)
##        <OUT>general_store_props_senjata.res           (SATU mesh persenjataan, zirah, perisai; detail lebih tinggi)
##      Props ada di node "Props_BahanMakanan", "Props_Kasir", dan "Props_Senjata" (terpisah dari "Bangunan", bisa dimatikan).
##      Set BUAT_PROPS / BUAT_KASIR / BUAT_SENJATA = false di bawah kalau tidak diinginkan.
##      (folder dan prefix diatur lewat konstanta OUT dan PREFIX di bawah)
##      Scene yang terbuka tetap perlu kamu simpan sendiri (Ctrl+S); mesh-nya
##      sekarang merujuk ke file .res di atas.
## Menjalankan ulang akan MENGGANTI "Toserba_Blockout" dan MENIMPA file .res/.tscn di atas
## (pindahkan/salin dulu hasil editanmu kalau mau dipertahankan).
## Jangan jalankan dari scene toserba_blockout.tscn sendiri (scene itu tidak akan ditimpa).
## Satuan meter. Origin = pusat plot di tanah. X kanan, Y atas, +Z = arah depan (pintu).
## Tanpa material/warna/UV. Ubah angka di konstanta bawah lalu Run lagi.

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
const BUAT_KASIR := true   # false = tanpa area kasir/meja transaksi
const KASIR_PATH := OUT + PREFIX + "props_kasir.res"
const BUAT_SENJATA := true  # false = tanpa area persenjataan & zirah
const SENJATA_PATH := OUT + PREFIX + "props_senjata.res"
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


func _run() -> void:
	_scene_root = get_scene()
	var standalone := false
	if _scene_root == null:
		# Tidak ada scene terbuka: bangun scene baru, simpan ke file, lalu buka.
		_scene_root = Node3D.new()
		_scene_root.name = "General_Store"
		standalone = true
		print("toserba_builder: tidak ada scene terbuka, membuat scene baru dari file .tscn.")
	elif not (_scene_root is Node3D):
		push_error("toserba_builder: root scene yang terbuka harus Node3D.")
		return
	var old := _scene_root.get_node_or_null("Toserba_Blockout")
	if old:
		_scene_root.remove_child(old)
		old.free()
	_count = 0
	_base = Node3D.new()
	_base.name = "Toserba_Blockout"
	_scene_root.add_child(_base)
	_base.owner = _scene_root

	_group("Alas")
	_box("Alas_Plot", Vector3(-6.5, -0.15, -5.25), Vector3(6.5, 0.0, 5.25))
	_group("Lantai")
	_box("Lantai_Dalam", Vector3(X0, 0.0, Z0), Vector3(X1, 0.1, Z1))
	_group("Dinding")
	_dinding()
	_group("Cerobong")
	_box("Cerobong_Pangkal", Vector3(-2.65, 0.0, -5.5), Vector3(-1.15, 3.5, -4.7))
	_box("Cerobong_Atas", Vector3(-2.4, 3.5, -5.5), Vector3(-1.4, 5.5, -4.5))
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
		_senjata()
		_pasang(_base, "Props_Senjata", _bangun_mesh())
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
			["Props_Kasir", KASIR_PATH], ["Props_Senjata", SENJATA_PATH]]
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


# ---------- Dinding ----------
func _dinding() -> void:
	var layers := [["Batu", 0.0, BASE_H, T_BATU], ["Kayu", BASE_H, H, T_KAYU]]
	for L in layers:
		var n: String = L[0]
		var y0: float = L[1]
		var y1: float = L[2]
		var t: float = L[3]
		# holes: [u_awal, u_akhir, y_bawah, y_atas]
		_wall("Kiri_" + n, "z", X0, X0 + t, Z0, Z1, y0, y1, [[-3.0, -0.8, 1.0, 2.1]])  # jendela layanan
		_wall("Kanan_" + n, "z", X1 - t, X1, Z0, Z1, y0, y1, [[-1.4, -0.2, 1.1, 2.2]])  # jendela kanan
		_wall("Belakang_" + n, "x", Z0, Z0 + t, X0 + t, X1 - t, y0, y1, [[-0.65, 0.35, 1.1, 2.2]])  # jendela belakang (di sisi kiri area senjata)
		_wall("Depan_" + n, "x", Z1 - t, Z1, X0 + t, X1 - t, y0, y1, [[-2.45, -1.15, 0.0, 2.3]])  # pintu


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
		_box("Dudukan_%.1f" % x, Vector3(x - 0.2, 0.0, 2.7), Vector3(x + 0.2, 0.3, 3.1))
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
	var gl := Vector3(-4.7, H, 1.2)
	var gr := Vector3(1.1, H, 1.2)
	var gp := Vector3(-1.8, GABLE_RIDGE, 1.2)
	var hl := Vector3(-4.7, H, -1.6)
	var hr := Vector3(1.1, H, -1.6)
	var hp := Vector3(-1.8, GABLE_RIDGE, -1.6)
	_solid("Atap_Gable", [[gl, gr, gp], [hl, hr, hp], [gl, hl, hp, gp], [gr, hr, hp, gp], [gl, gr, hr, hl]], Vector3(-1.8, 3.7, -0.2))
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
# AREA KASIR / MEJA TRANSAKSI (interior kanan-depan, di atas lantai Y = FY)
# Meja berbentuk L: lengan panjang sejajar X, kaki L menuju dinding depan.
# Sisi pelanggan = utara (-Z), kantong kasir = selatan (+Z).
# =====================================================================
func _kasir() -> void:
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
	var y0 := FY + 0.24
	_rak(0.45, 1.3, 1.0)
	_rak(1.45, 2.3, 0.9)
	_rak(2.45, 3.3, 0.9)
	_pedang_dir(Vector3(0.63, y0, z), Vector3.UP, 0.72)
	_pedang_dir(Vector3(0.81, y0, z), Vector3.UP, 0.72)
	_kapak(1.07, z, y0)
	for bx in [1.57, 1.79, 2.57, 2.79]:
		_busur(bx, z, y0 + 0.02, 0.09, 1.1)
	_tabung_panah(2.13, z, y0)
	_tabung_panah(3.13, z, y0)
	_zirah(3.74, -4.03, false)   # dudukan zirah: perisai kiri, pedang kanan
	_zirah(4.56, -4.03, true)    # dicerminkan: perisai kanan, pedang kiri
	_perisai(0.87, FY + 2.15, 0)
	_perisai(1.87, FY + 2.15, 1)
	_perisai(2.87, FY + 2.15, 0)
	# --- tong tombak & senjata panjang ---
	var bx := 4.6
	var bz := -2.75
	_use("Tong")
	_tong(bx, FY, bz, 0.34, 0.9)
	_use("Besi")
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


func _rak(x0: float, x1: float, tinggi: float) -> void:
	_use("Rak_Kayu")
	_pbox(Vector3(x0, FY, -4.28), Vector3(x1, FY + 0.22, -3.96))                      # alas berlubang
	_pbox(Vector3(x0, FY + 0.22, -4.28), Vector3(x0 + 0.045, FY + tinggi, -3.96))     # papan ujung kiri
	_pbox(Vector3(x1 - 0.045, FY + 0.22, -4.28), Vector3(x1, FY + tinggi, -3.96))     # papan ujung kanan
	_pbox(Vector3(x0, FY + 0.7, -4.28), Vector3(x1, FY + 0.78, -3.96))                # rel penahan
	_pbox(Vector3(x0, FY + tinggi - 0.06, -4.28), Vector3(x1, FY + tinggi, -4.2))     # rel atas belakang


func _pedang_dir(tip: Vector3, d: Vector3, panjang: float) -> void:
	var dn := d.normalized()
	var gd := tip + dn * panjang
	var sd := _perp_to(dn, Vector3.RIGHT)
	_use("Besi")
	_bar(tip, gd, sd, 0.004, 0.05, 0.004, 0.01)                                  # bilah meruncing
	_bar(tip + dn * 0.08, gd, sd, 0.012, 0.012, 0.014, 0.014)                   # alur tengah (fuller)
	_bar(gd - sd * 0.1, gd + sd * 0.1, dn, 0.025, 0.025, 0.025, 0.025)         # pelindung tangan
	_ellip(gd + dn * 0.15, 0.026, 0.026, 0.026, 6, 3)                           # pommel
	_use("Kulit")
	_cyl(gd + dn * 0.012, gd + dn * 0.13, 0.016, 0.016, 6, true, true)         # gagang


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


# Dudukan zirah (mengikuti referensi): alas bertingkat, dua tiang berujung runcing, balok atas berhias,
# panel papan di belakang, torso baju zirah (tanpa lengan penuh & kaki), perisai dan pedang bersandar.
# mir = false: perisai di kiri, pedang di kanan; true = dicerminkan.
func _zirah(cx: float, cz: float, mir: bool) -> void:
	var y := FY
	var yb := y + 0.6                       # tepi bawah torso
	var ss := 1.0 if mir else -1.0          # sisi perisai (-1 kiri, +1 kanan)
	var zp := cz - 0.16                     # bidang bingkai di belakang
	# --- alas bertingkat + tiang sudut ---
	_use("Rak_Kayu")
	_pbox(Vector3(cx - 0.39, y, cz - 0.25), Vector3(cx + 0.39, y + 0.16, cz + 0.25))
	_pbox(Vector3(cx - 0.22, y + 0.16, cz - 0.15), Vector3(cx + 0.22, y + 0.22, cz + 0.15))
	_pbox(Vector3(cx - 0.13, y + 0.22, cz - 0.09), Vector3(cx + 0.13, y + 0.3, cz + 0.09))
	_pbox(Vector3(cx - 0.05, y + 0.3, cz - 0.05), Vector3(cx + 0.05, yb - 0.02, cz + 0.05))      # tiang penyangga torso
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var px: float = cx + sx * 0.345
			var pz: float = cz + sz * 0.205
			_pbox(Vector3(px - 0.045, y, pz - 0.045), Vector3(px + 0.045, y + 0.2, pz + 0.045))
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
	# --- besi: ujung runcing, penutup, pita, hiasan puncak, batang helm ---
	_use("Besi")
	for sx in [-1.0, 1.0]:
		var qx: float = cx + sx * 0.34
		_pbox(Vector3(qx - 0.04, y + 1.75, zp - 0.04), Vector3(qx + 0.04, y + 1.78, zp + 0.04))
		_cyl(Vector3(qx, y + 1.78, zp), Vector3(qx, y + 1.93, zp), 0.042, 0.002, 4, true, true)  # ujung runcing
		_pbox(Vector3(qx - 0.037, y + 1.62, zp - 0.037), Vector3(qx + 0.037, y + 1.65, zp + 0.037))  # pita besi
	_cyl(Vector3(cx, y + 1.88, zp), Vector3(cx, y + 1.97, zp), 0.014, 0.014, 6, true, true)
	_ellip(Vector3(cx, y + 1.99, zp), 0.03, 0.03, 0.03, 6, 3)
	_cyl(Vector3(cx, y + 2.01, zp), Vector3(cx, y + 2.12, zp), 0.03, 0.002, 6, true, true)   # hiasan puncak
	_cyl(Vector3(cx, yb + 0.9, zp + 0.1), Vector3(cx, y + 1.62, zp + 0.03), 0.01, 0.01, 6, true, true)  # batang penahan helm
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
	# --- torso baju zirah (tanpa lengan penuh dan kaki) ---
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
	# --- perisai bersandar di depan alas ---
	_perisai_sandar(cx + ss * 0.27, cz + 0.33)
	# --- pedang bersandar di sisi seberang ---
	var sw := -ss
	_pedang_dir(Vector3(cx + sw * 0.3, y, cz + 0.34), Vector3(-sw * 0.12, 0.96, -0.25), 0.55)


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


func _perisai(cx: float, cy: float, jenis: int) -> void:
	var o := Vector3(cx, cy, -4.4825)   # belakang menempel dinding (Z = -4.5)
	var oe := Vector3(cx, cy, -4.4575)
	var zl := -4.45
	if jenis == 0:
		var pts := [Vector2(-0.23, 0.29), Vector2(0.23, 0.29), Vector2(0.23, 0.02), Vector2(0.12, -0.17),
				Vector2(0.0, -0.29), Vector2(-0.12, -0.17), Vector2(-0.23, 0.02)]
		var inner: Array = []
		for p in pts:
			inner.append(Vector2(p.x * 0.78, p.y * 0.78))
		_use("Perisai")
		_ext(pts, o, Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.035)
		_use("Perisai_Lambang")
		_ext(inner, oe, Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.015)
		_bar(Vector3(cx, cy - 0.2, zl), Vector3(cx, cy + 0.22, zl), Vector3.RIGHT, 0.04, 0.04, 0.012, 0.012)
		_bar(Vector3(cx - 0.17, cy + 0.06, zl), Vector3(cx + 0.17, cy + 0.06, zl), Vector3.UP, 0.04, 0.04, 0.012, 0.012)
		_ellip(Vector3(cx, cy + 0.06, zl), 0.055, 0.055, 0.03, 8, 4)
	else:
		var circ: Array = []
		var circ_in: Array = []
		for i in 12:
			var t := TAU * float(i) / 12.0
			circ.append(Vector2(cos(t) * 0.27, sin(t) * 0.27))
			circ_in.append(Vector2(cos(t) * 0.21, sin(t) * 0.21))
		_use("Perisai")
		_ext(circ, o, Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.035)
		_use("Perisai_Lambang")
		_ext(circ_in, oe, Vector3.RIGHT, Vector3.UP, Vector3.BACK, 0.015)
		_bar(Vector3(cx, cy - 0.2, zl), Vector3(cx, cy + 0.2, zl), Vector3.RIGHT, 0.03, 0.03, 0.012, 0.012)
		_bar(Vector3(cx - 0.2, cy, zl), Vector3(cx + 0.2, cy, zl), Vector3.UP, 0.03, 0.03, 0.012, 0.012)
		_ellip(Vector3(cx, cy, zl), 0.07, 0.07, 0.035, 8, 4)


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


# =====================================================================
# INTERIOR (di dalam bangunan, di atas lantai Y = FY)
# =====================================================================
func _interior() -> void:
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

	# --- Perapian batu, tepat di bawah cerobong (X -2.65..-1.15) ---
	_use("Perapian")
	_pbox(Vector3(-2.7, FY, -4.5), Vector3(-1.1, FY + 0.2, -3.45))         # alas
	_pbox(Vector3(-2.65, FY + 0.2, -4.5), Vector3(-2.3, FY + 1.3, -3.65))   # tiang kiri
	_pbox(Vector3(-1.5, FY + 0.2, -4.5), Vector3(-1.15, FY + 1.3, -3.65))   # tiang kanan
	_pbox(Vector3(-2.65, FY + 1.3, -4.5), Vector3(-1.15, FY + 1.5, -3.65))  # ambang
	var y0 := FY + 1.5
	var bl := Vector3(-2.65, y0, -4.5)
	var br := Vector3(-1.15, y0, -4.5)
	var fr := Vector3(-1.15, y0, -3.65)
	var fl := Vector3(-2.65, y0, -3.65)
	var tl := Vector3(-2.4, 3.0, -4.5)
	var tr := Vector3(-1.4, 3.0, -4.5)
	var tfr := Vector3(-1.4, 3.0, -4.1)
	var tfl := Vector3(-2.4, 3.0, -4.1)
	var hc := Vector3(-1.9, (y0 + 3.0) * 0.5, -4.2)
	for f in [[fl, fr, tfr, tfl], [bl, fl, tfl, tl], [br, tr, tfr, fr], [tl, tr, tfr, tfl]]:
		_poly(f, hc)

	# --- Tumpukan kayu bakar di samping perapian (batang sejajar sumbu X) ---
	_use("Kayu_Bakar")
	var rows := [[0.09, [-4.2, -4.02, -3.84]], [0.245, [-4.11, -3.93]], [0.4, [-4.02]]]
	for r in rows:
		for z in r[1]:
			_frustum("x", Vector3(0, FY + r[0], z), -0.9, -0.15, 0.09, 0.09, 8, true, true)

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
func _exterior() -> void:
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
