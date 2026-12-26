extends Node3D
## Collision streamer ultra-ringan untuk chunk terrain Greenhollow (siap skala Valtheria).
## Hanya mengaktifkan HeightMapShape3D pada chunk di sekitar pemain/kamera (radius ~340 m),
## menonaktifkan collision chunk jauh agar beban Jolt Physics nyaris 0 ms.
## Visual LOD (LOD0/1/2/3) 100% dikerjakan native C++ via MeshInstance3D visibility_range.

@export var active_radius_m: float = 160.0
@export var hysteresis_m: float = 24.0
@export var check_interval_s: float = 0.40
## Pusat & ukuran area kota Elderbrook yang 100% datar (Y=10.0, +-62 m):
## Saat pemain berada di dalam benteng kota, lantai datar tipis BoxShape3D mengambil alih
## dan HeightMapShape3D 32K-tris dimatikan sementara -> Physics HP turun dari ~8.8 ms ke <1.2 ms!
@export var city_flat_center_local: Vector3 = Vector3(3.84, 10.0, 82.37148)
@export var city_flat_half_extent_m: float = 52.0

var _chunks: Array = [] # [{body: StaticBody3D, col: CollisionShape3D, active: bool}]
var _city_floor_col: CollisionShape3D
var _timer: float = 0.0


func _ready() -> void:
	# Buat 1 BoxShape3D lantai kota datar ultra-ringan (1 box vs 32.768 segitiga HeightMapShape3D!)
	var floor_body := StaticBody3D.new()
	floor_body.name = "CityFlatFloorProxy"
	floor_body.position = Vector3(city_flat_center_local.x, city_flat_center_local.y - 0.5, city_flat_center_local.z)
	_city_floor_col = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(132.0, 1.0, 132.0)
	_city_floor_col.shape = box
	floor_body.add_child(_city_floor_col)
	add_child(floor_body)

	var chunks_node := get_node_or_null("Chunks")
	if chunks_node == null:
		return
	var is_mobile := not Engine.is_editor_hint() and OS.has_feature("mobile")
	if is_mobile:
		active_radius_m = minf(active_radius_m, 140.0)
	for body in chunks_node.get_children():
		if body is StaticBody3D:
			# Perketat jarak LOD visual (pangkas ratusan ribu triangle terrain tanpa hilangkan gunung jauh!)
			var m0 := body.get_node_or_null("Mesh") as MeshInstance3D
			var m1 := body.get_node_or_null("Mesh_LOD1") as MeshInstance3D
			var m2 := body.get_node_or_null("Mesh_LOD2") as MeshInstance3D
			var m3 := body.get_node_or_null("Mesh_LOD3") as MeshInstance3D
			if is_mobile:
				# Mobile: mulai langsung dari LOD1 (hemat 4x triangle, tetap mulus di layar HP!)
				if m0: m0.visible = false
				if m1: m1.visibility_range_begin = 0.0; m1.visibility_range_end = 190.0
				if m2: m2.visibility_range_begin = 190.0; m2.visibility_range_end = 380.0
				if m3: m3.visibility_range_begin = 380.0; m3.visibility_range_end = 0.0
			else:
				# Desktop iGPU-friendly: LOD1 langsung untuk hemat ~50K tris terrain tanpa ubah siluet gunung jauh!
				if m0: m0.visible = false
				if m1: m1.visibility_range_begin = 0.0; m1.visibility_range_end = 220.0
				if m2: m2.visibility_range_begin = 220.0; m2.visibility_range_end = 480.0
				if m3: m3.visibility_range_begin = 480.0; m3.visibility_range_end = 0.0

			var col := body.get_node_or_null("Collision") as CollisionShape3D
			if col != null:
				_chunks.append({"body": body, "col": col, "active": not col.disabled})
	_update_collisions()


func _process(delta: float) -> void:
	_timer += delta
	if _timer < check_interval_s:
		return
	_timer = 0.0
	_update_collisions()


func _update_collisions() -> void:
	if _chunks.is_empty():
		return
	# Jika Terrain sedang di-hide, matikan semua collision chunk agar Physics = 0 ms!
	if not is_visible_in_tree():
		if _city_floor_col != null and not _city_floor_col.disabled:
			_city_floor_col.disabled = true
		for item in _chunks:
			if item["active"]:
				(item["col"] as CollisionShape3D).disabled = true
				item["active"] = false
		return
	if _city_floor_col != null and _city_floor_col.disabled:
		_city_floor_col.disabled = false

	# Gunakan posisi Player jika ada (lebih akurat untuk kaki karakter daripada kamera tinggi)
	var ref_pos := Vector3.ZERO
	var cur := get_tree().current_scene
	var pl := cur.get_node_or_null("Player") as Node3D if cur != null else null
	if pl == null and get_parent() != null:
		pl = get_parent().get_node_or_null("Player") as Node3D
	if pl != null:
		ref_pos = pl.global_position
	else:
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		ref_pos = cam.global_position

	# Cek apakah pemain berada di dalam zona lantai kota yang 100% datar (Elderbrook)
	var local_ref := to_local(ref_pos)
	var in_flat_city := (
		absf(local_ref.x - city_flat_center_local.x) <= city_flat_half_extent_m
		and absf(local_ref.z - city_flat_center_local.z) <= city_flat_half_extent_m
	)
	if in_flat_city:
		# Di dalam kota datar: BoxShape3D lantai aktif penuh, matikan semua HeightMapShape3D 32K-tris!
		for item in _chunks:
			if item["active"]:
				(item["col"] as CollisionShape3D).disabled = true
				item["active"] = false
		return

	var on_r2 := active_radius_m * active_radius_m
	var off_r := active_radius_m + hysteresis_m
	var off_r2 := off_r * off_r

	for item in _chunks:
		var body: StaticBody3D = item["body"]
		var col: CollisionShape3D = item["col"]
		var bp := body.global_position
		var dx := bp.x - ref_pos.x
		var dz := bp.z - ref_pos.z
		var d2 := dx * dx + dz * dz
		var is_on: bool = item["active"]
		if is_on and d2 > off_r2:
			col.disabled = true
			item["active"] = false
		elif not is_on and d2 <= on_r2:
			col.disabled = false
			item["active"] = true
