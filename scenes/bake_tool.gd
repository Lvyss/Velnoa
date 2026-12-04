@tool
extends Node

@export var sumber: PackedScene
@export var output_path := "res://AlchemistHouse_baked.tscn"
@export var kecualikan: Array[String] = ["Pintu"]

@export var jalankan := false:
	set(v):
		if v:
			jalankan = false # Reset otomatis
			_run.call_deferred()
		else:
			jalankan = false

func _run() -> void:
	if sumber == null:
		push_error("Set 'sumber' dulu di inspector.")
		return
	
	var akar := sumber.instantiate()
	if akar == null:
		push_error("Gagal instantiate scene sumber.")
		return
	
	var jumlah_sebelum := _hitung_mesh(akar)
	_gabung(akar, akar)
	var jumlah_sesudah := _hitung_mesh(akar)

	# PENTING: root harus dimiliki oleh dirinya sendiri agar ikut tersimpan
	akar.owner = akar 
	
	var packed := PackedScene.new()
	var err_pack := packed.pack(akar)
	if err_pack != OK:
		push_error("Gagal pack scene: %s" % err_pack)
		akar.free()
		return
		
	var err := ResourceSaver.save(packed, output_path)
	akar.free()

	if err == OK:
		print("=== BAKE SUKSES ===")
		print("File disimpan di: ", output_path)
		print("Mesh: ", jumlah_sebelum, " -> ", jumlah_sesudah)
	else:
		push_error("Gagal save: %s" % err)

func _gabung(induk: Node, akar: Node) -> void:
	var kelompok := {}
	var node_dihapus := []
	
	for anak in induk.get_children():
		if anak is MeshInstance3D:
			if _dikecualikan(anak, akar):
				continue
			var prim := anak.mesh as PrimitiveMesh
			if prim == null or prim.material == null:
				continue
			var bahan: Material = prim.material
			if bahan is ShaderMaterial and "NORMAL_MAP" in bahan.shader.code:
				continue
			if not kelompok.has(bahan):
				kelompok[bahan] = []
			kelompok[bahan].append(anak)
		elif anak.get_child_count() > 0:
			_gabung(anak, akar)

	for bahan in kelompok:
		var alat := SurfaceTool.new()
		alat.begin(Mesh.PRIMITIVE_TRIANGLES)
		for bagian in kelompok[bahan]:
			alat.append_from(bagian.mesh, 0, bagian.transform)
		
		var hasil := MeshInstance3D.new()
		hasil.name = "Gabung_" + str(bahan.get_instance_id())
		hasil.mesh = alat.commit()
		hasil.material_override = bahan
		induk.add_child(hasil)
		
		# Set owner agar mesh gabungan ikut tersimpan ke file .tscn
		hasil.owner = akar
		
		# Kumpulkan node yang mau dihapus
		for bagian in kelompok[bahan]:
			node_dihapus.append(bagian)
			
	# Hapus node asli setelah mesh gabungan dibuat
	for n in node_dihapus:
		induk.remove_child(n)
		n.free()

func _dikecualikan(n: Node, akar: Node) -> bool:
	var cur := n
	while cur != null and cur != akar:
		if cur.name in kecualikan:
			return true
		cur = cur.get_parent()
	return false

func _hitung_mesh(n: Node) -> int:
	var total := 0
	if n is MeshInstance3D:
		total += 1
	for c in n.get_children():
		total += _hitung_mesh(c)
	return total
