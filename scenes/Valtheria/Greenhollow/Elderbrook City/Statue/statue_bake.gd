@tool
extends "statue_lowpoly.gd"
# TAHAP 2: bake albedo, normal, roughness dari SDF detail + buat statue_material.tres

const SIZE := 1024          # coba dulu 1024, kalau sudah cocok ganti 2048
const ROWS := 8             # baris per tugas thread
const MAT_PATH := OUT_DIR + "statue_material.tres"

var _arr: Array
var _pix_tri := PackedInt32Array()
var _pix_bary := PackedVector2Array()
var _results: Array = []
var _boxes: Array = []
var _mottle := FastNoiseLite.new()
var _grain := FastNoiseLite.new()

func _run() -> void:
	if not ResourceLoader.exists(MESH_PATH):
		push_error("Jalankan statue_lowpoly.gd dulu")
		return
	var mesh: ArrayMesh = ResourceLoader.load(MESH_PATH, "", ResourceLoader.CACHE_MODE_REPLACE)
	_arr = mesh.surface_get_arrays(0)
	if _arr[Mesh.ARRAY_TEX_UV] == null:
		push_error("Mesh belum punya UV, jalankan statue_lowpoly.gd dulu")
		return

	_define()
	for parts in _hand + [_foot]:
		_boxes.append([_bounds(parts), parts])
	_mottle.seed = 7
	_mottle.frequency = 2.2
	_mottle.fractal_octaves = 5
	_grain.seed = 21
	_grain.frequency = 14.0

	print("Bake mulai, editor akan diam beberapa menit...")
	var start := Time.get_ticks_msec()
	_rasterize()

	var tasks := ceili(float(SIZE) / ROWS)
	_results.resize(tasks)
	var group := WorkerThreadPool.add_group_task(_bake_rows, tasks)
	WorkerThreadPool.wait_for_group_task_completion(group)

	var alb := PackedByteArray()
	var nrm := PackedByteArray()
	var rgh := PackedByteArray()
	for r in _results:
		alb.append_array(r[0])
		nrm.append_array(r[1])
		rgh.append_array(r[2])
	_dilate(alb, nrm, rgh, 8)

	var t_alb := _save_tex(alb, Image.FORMAT_RGB8, "statue_albedo.res", false)
	var t_nrm := _save_tex(nrm, Image.FORMAT_RGB8, "statue_normal.res", true)
	var t_rgh := _save_tex(rgh, Image.FORMAT_L8, "statue_rough.res", false)

	var m := StandardMaterial3D.new()
	m.albedo_texture = t_alb
	m.normal_enabled = true
	m.normal_texture = t_nrm
	m.roughness = 1.0
	m.roughness_texture = t_rgh
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	ResourceSaver.save(m, MAT_PATH)
	m.take_over_path(MAT_PATH)

	mesh.surface_set_material(0, m)
	ResourceSaver.save(mesh, MESH_PATH)
	EditorInterface.get_resource_filesystem().scan()
	print("Bake selesai dalam ", (Time.get_ticks_msec() - start) / 1000, " detik -> ", MAT_PATH)

# catat tiap piksel tekstur milik triangle yang mana
func _rasterize() -> void:
	_pix_tri.resize(SIZE * SIZE)
	_pix_tri.fill(-1)
	_pix_bary.resize(SIZE * SIZE)
	var uv: PackedVector2Array = _arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = _arr[Mesh.ARRAY_INDEX]
	for t in idx.size() / 3:
		var a := uv[idx[t * 3]] * SIZE
		var b := uv[idx[t * 3 + 1]] * SIZE
		var c := uv[idx[t * 3 + 2]] * SIZE
		var area := (b - a).cross(c - a)
		if absf(area) < 0.000001:
			continue
		var x0 := maxi(int(minf(a.x, minf(b.x, c.x))), 0)
		var x1 := mini(int(maxf(a.x, maxf(b.x, c.x))), SIZE - 1)
		var y0 := maxi(int(minf(a.y, minf(b.y, c.y))), 0)
		var y1 := mini(int(maxf(a.y, maxf(b.y, c.y))), SIZE - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var p := Vector2(x + 0.5, y + 0.5) - a
				var w1 := p.cross(c - a) / area
				var w2 := (b - a).cross(p) / area
				if w1 >= -0.001 and w2 >= -0.001 and w1 + w2 <= 1.001:
					_pix_tri[y * SIZE + x] = t
					_pix_bary[y * SIZE + x] = Vector2(w1, w2)

# SDF detail gabungan: badan + muka + tangan + kaki
func _hi(p: Vector3) -> float:
	var d := minf(_field(p), _face(p))
	for e in _boxes:
		var box: AABB = e[0]
		if box.has_point(p):
			d = minf(d, _limb(p, e[1]))
	return d

func _grad(p: Vector3) -> Vector3:
	const E := 0.004
	var g := Vector3.ZERO
	for k in [Vector3(1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(1, 1, 1)]:
		var dir: Vector3 = k
		g += dir * _hi(p + dir * E)
	return g.normalized()

func _bake_rows(task: int) -> void:
	var verts: PackedVector3Array = _arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = _arr[Mesh.ARRAY_NORMAL]
	var tans: PackedFloat32Array = _arr[Mesh.ARRAY_TANGENT]
	var cols: PackedColorArray = _arr[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = _arr[Mesh.ARRAY_INDEX]
	var y0 := task * ROWS
	var count := (mini(y0 + ROWS, SIZE) - y0) * SIZE
	var alb := PackedByteArray()
	var nrm := PackedByteArray()
	var rgh := PackedByteArray()
	alb.resize(count * 3)
	nrm.resize(count * 3)
	rgh.resize(count)

	for i in count:
		var pix := y0 * SIZE + i
		var t := _pix_tri[pix]
		if t < 0:
			continue
		var i0 := idx[t * 3]
		var i1 := idx[t * 3 + 1]
		var i2 := idx[t * 3 + 2]
		var w1 := _pix_bary[pix].x
		var w2 := _pix_bary[pix].y
		var w0 := 1.0 - w1 - w2
		var p := verts[i0] * w0 + verts[i1] * w1 + verts[i2] * w2
		var n := (norms[i0] * w0 + norms[i1] * w1 + norms[i2] * w2).normalized()
		var tg := Vector3(tans[i0 * 4], tans[i0 * 4 + 1], tans[i0 * 4 + 2]) * w0 \
			+ Vector3(tans[i1 * 4], tans[i1 * 4 + 1], tans[i1 * 4 + 2]) * w1 \
			+ Vector3(tans[i2 * 4], tans[i2 * 4 + 1], tans[i2 * 4 + 2]) * w2
		tg = (tg - n * n.dot(tg)).normalized()
		var bn := n.cross(tg) * tans[i0 * 4 + 3]

		var stone := cols[i0].a < 0.75
		var q := p
		var hn := n
		var occ := 0.0
		if not stone:
			# geser titik dari mesh kasar ke permukaan detail
			for step in 3:
				q -= _grad(q) * clampf(_hi(q), -0.03, 0.03)
			var g := _grad(q)
			if g.dot(n) > 0.2:
				hn = g
			for s in [[0.02, 0.45], [0.06, 0.35], [0.14, 0.2]]:
				var r: float = s[0]
				occ += s[1] * clampf(1.0 - _hi(q + hn * r) / r, 0.0, 1.0)

		# pori batu
		var g0 := _grain.get_noise_3dv(q)
		var bump := Vector3(
			_grain.get_noise_3dv(q + Vector3(0.01, 0, 0)) - g0,
			_grain.get_noise_3dv(q + Vector3(0, 0.01, 0)) - g0,
			_grain.get_noise_3dv(q + Vector3(0, 0, 0.01)) - g0)
		hn = (hn - bump * (1.6 if stone else 0.6)).normalized()

		# warna: dasar + bercak + celah kotor + lelehan air
		var mot := _mottle.get_noise_3dv(q)
		var col := cols[i0] if stone else STONE
		col = col.darkened(clampf(0.08 - mot * 0.28 - g0 * 0.08, 0.0, 0.35))
		var streak := _mottle.get_noise_3d(q.x * 4.0, q.y * 0.35, q.z * 4.0)
		col = col.lerp(Color(0.40, 0.38, 0.31), clampf(streak * 0.7, 0.0, 0.3))
		col = col.lerp(Color(0.24, 0.21, 0.16), clampf(occ * 0.85, 0.0, 0.75))

		var rough := clampf((0.9 if stone else 0.78) + mot * 0.15 + occ * 0.2, 0.0, 1.0)
		var tn := Vector3(hn.dot(tg), hn.dot(bn), hn.dot(n)).normalized()

		alb[i * 3] = int(clampf(col.r, 0, 1) * 255)
		alb[i * 3 + 1] = int(clampf(col.g, 0, 1) * 255)
		alb[i * 3 + 2] = int(clampf(col.b, 0, 1) * 255)
		nrm[i * 3] = int((tn.x * 0.5 + 0.5) * 255)
		nrm[i * 3 + 1] = int((tn.y * 0.5 + 0.5) * 255)
		nrm[i * 3 + 2] = int((tn.z * 0.5 + 0.5) * 255)
		rgh[i] = int(rough * 255)

	_results[task] = [alb, nrm, rgh]

# lebarkan warna ke luar pulau UV supaya sambungan tidak kelihatan
func _dilate(alb: PackedByteArray, nrm: PackedByteArray, rgh: PackedByteArray, passes: int) -> void:
	var filled := _pix_tri.duplicate()
	var front := PackedInt32Array()
	for i in SIZE * SIZE:
		if filled[i] >= 0:
			front.append(i)
	for n in passes:
		var next := PackedInt32Array()
		for i in front:
			for off in [-1, 1, -SIZE, SIZE]:
				var j: int = i + off
				if j < 0 or j >= SIZE * SIZE or filled[j] >= 0:
					continue
				filled[j] = 0
				next.append(j)
				for k in 3:
					alb[j * 3 + k] = alb[i * 3 + k]
					nrm[j * 3 + k] = nrm[i * 3 + k]
				rgh[j] = rgh[i]
		front = next

func _save_tex(data: PackedByteArray, format: Image.Format, file: String, is_normal: bool) -> ImageTexture:
	var img := Image.create_from_data(SIZE, SIZE, false, format, data)
	img.generate_mipmaps(is_normal)
	var tex := ImageTexture.create_from_image(img)
	var path := OUT_DIR + file
	ResourceSaver.save(tex, path)
	tex.take_over_path(path)
	return tex
