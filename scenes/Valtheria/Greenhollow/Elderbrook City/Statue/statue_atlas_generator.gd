@tool
extends EditorScript
## Generator Atlas PBR High-Poly -> Low-Poly Patung (2048x2048 PNG + 1 file .tres).
## Jalankan via Godot Script Editor: File -> Run (Ctrl+Shift+X).
## Membutuhkan statue_body_builder.gd (otomatis membangun mesh jika statue_lowpoly.res belum ada).
## Output:
##   statue_lowpoly_albedo.png / _normal.png / _rough.png
##   statue_lowpoly_mat.tres (StandardMaterial3D siap pakai)

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Statue/"
const BODY_SCRIPT_PATH := OUT_DIR + "statue_body_builder.gd"
const MESH_PATH := OUT_DIR + "statue_lowpoly.res"
const MAT_PATH := OUT_DIR + "statue_lowpoly_mat.tres"
const SCENE_PATH := OUT_DIR + "StatueLowPoly.tscn"
const ALBEDO_PATH := OUT_DIR + "statue_lowpoly_albedo.png"
const NORMAL_PATH := OUT_DIR + "statue_lowpoly_normal.png"
const ROUGH_PATH := OUT_DIR + "statue_lowpoly_rough.png"

const BAKE_SIZE := 2048
const BAKE_ROWS := 8
const DILATION_PASSES := 24
const GRID_CELL := 0.025

var _builder: RefCounted
var _sdf_rhand: Array = []
var _sdf_lhand: Array = []
var _sdf_rfoot: Array = []
var _grids: Array = []

var _lp_verts: PackedVector3Array
var _lp_norms: PackedVector3Array
var _lp_tans: PackedFloat32Array
var _lp_idx: PackedInt32Array
var _lp_tri_groups: PackedByteArray
var _pix_tri := PackedInt32Array()
var _pix_bary := PackedVector2Array()
var _bake_chunks: Array = []

var _detail_grain := FastNoiseLite.new()
var _detail_speckle := FastNoiseLite.new()


func _run() -> void:
	generate_atlas(true)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()


func generate_atlas(save_files: bool = true) -> StandardMaterial3D:
	var t0 := Time.get_ticks_msec()
	_init_bake_noises()

	_builder = _create_body_builder()

	var mesh: ArrayMesh = null
	if ResourceLoader.exists(MESH_PATH):
		mesh = ResourceLoader.load(MESH_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh
	if mesh == null or not mesh.has_meta("bake_tri_groups"):
		print("[StatueAtlasGenerator] statue_lowpoly.res belum siap/belum punya metadata bake, membangun body dulu...")
		mesh = _builder.build_body(save_files)

	var arr := mesh.surface_get_arrays(0)
	_lp_verts = arr[Mesh.ARRAY_VERTEX]
	_lp_norms = arr[Mesh.ARRAY_NORMAL]
	_lp_tans = arr[Mesh.ARRAY_TANGENT]
	_lp_idx = arr[Mesh.ARRAY_INDEX]
	_lp_tri_groups = mesh.get_meta("bake_tri_groups") as PackedByteArray
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]

	_prepare_highpoly_bake_sources()
	_rasterize_uv(uv, _lp_idx)

	var tasks := ceili(float(BAKE_SIZE) / float(BAKE_ROWS))
	_bake_chunks.resize(tasks)
	var group := WorkerThreadPool.add_group_task(_bake_rows, tasks)
	WorkerThreadPool.wait_for_group_task_completion(group)

	var alb := PackedByteArray()
	var nrm := PackedByteArray()
	var rgh := PackedByteArray()
	for chunk in _bake_chunks:
		alb.append_array(chunk[0])
		nrm.append_array(chunk[1])
		rgh.append_array(chunk[2])
	_dilate(alb, nrm, rgh, DILATION_PASSES)

	var img_alb := Image.create_from_data(BAKE_SIZE, BAKE_SIZE, false, Image.FORMAT_RGB8, alb)
	var img_nrm := Image.create_from_data(BAKE_SIZE, BAKE_SIZE, false, Image.FORMAT_RGB8, nrm)
	var img_rgh := Image.create_from_data(BAKE_SIZE, BAKE_SIZE, false, Image.FORMAT_L8, rgh)
	img_alb.generate_mipmaps(false)
	img_nrm.generate_mipmaps(true)
	img_rgh.generate_mipmaps(false)

	var mat: StandardMaterial3D
	if save_files:
		mat = _save_png_material_bundle(img_alb, img_nrm, img_rgh)
		mesh.surface_set_material(0, mat)
		ResourceSaver.save(mesh, MESH_PATH, ResourceSaver.FLAG_COMPRESS)
		mesh.take_over_path(MESH_PATH)
		_save_scene_file()
	else:
		mat = _make_runtime_material(img_alb, img_nrm, img_rgh)

	_grids.clear()
	_bake_chunks.clear()
	_pix_tri.clear()
	_pix_bary.clear()
	print("[StatueAtlasGenerator] Selesai %.2fs -> %s (2048x2048 PNG + .tres)" % [
		(Time.get_ticks_msec() - t0) / 1000.0, MAT_PATH
	])
	return mat


func _create_body_builder() -> RefCounted:
	if Engine.is_editor_hint():
		var body_script := load(BODY_SCRIPT_PATH) as GDScript
		var inst = body_script.new()
		if inst != null:
			return inst
	var fa := FileAccess.open(BODY_SCRIPT_PATH, FileAccess.READ)
	var gs := GDScript.new()
	var rx := RegEx.new()
	rx.compile("(?m)^extends\\s+EditorScript\\b")
	gs.source_code = rx.sub(fa.get_as_text(), "extends RefCounted")
	gs.reload()
	return gs.new()


func _init_bake_noises() -> void:
	_detail_grain.seed = 313
	_detail_grain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail_grain.frequency = 10.0
	_detail_grain.fractal_octaves = 2

	_detail_speckle.seed = 819
	_detail_speckle.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_detail_speckle.frequency = 22.0
	_detail_speckle.fractal_octaves = 1


func _prepare_highpoly_bake_sources() -> void:
	var t_cap := Time.get_ticks_msec()
	var src: Dictionary = _builder.build_highpoly_bake_sources()
	_sdf_rhand = src["rhand"]
	_sdf_lhand = src["lhand"]
	_sdf_rfoot = src["rfoot"]

	var hi_sts: Array = src["hi_sts"]
	_grids.resize(10)
	for g in 10:
		if g >= 6 and g <= 8:
			_grids[g] = {"empty": true}
			continue
		var st_g: SurfaceTool = hi_sts[g]
		var g_mesh := st_g.commit()
		var g_arr := g_mesh.surface_get_arrays(0) if g_mesh.get_surface_count() > 0 else []
		if g_arr.is_empty():
			_grids[g] = {"empty": true}
		else:
			_grids[g] = _build_group_csr(g_arr[Mesh.ARRAY_VERTEX], g_arr[Mesh.ARRAY_NORMAL], g_arr[Mesh.ARRAY_COLOR])
	hi_sts.clear()
	print("[StatueAtlasGenerator] High-poly CSR grids siap dalam %.2fs" % [(Time.get_ticks_msec() - t_cap) / 1000.0])


func _build_group_csr(pos: PackedVector3Array, nrm: PackedVector3Array, col: PackedColorArray) -> Dictionary:
	var n_tri := pos.size() / 3
	if n_tri == 0:
		return {"empty": true}

	var bmin := pos[0]
	var bmax := pos[0]
	for k in pos.size():
		bmin = bmin.min(pos[k])
		bmax = bmax.max(pos[k])
	bmin -= Vector3.ONE * (GRID_CELL * 1.2)
	bmax += Vector3.ONE * (GRID_CELL * 1.2)
	var span := bmax - bmin
	var dims := Vector3i(
		maxi(int(ceil(span.x / GRID_CELL)), 1),
		maxi(int(ceil(span.y / GRID_CELL)), 1),
		maxi(int(ceil(span.z / GRID_CELL)), 1)
	)
	var ncells := dims.x * dims.y * dims.z
	var counts := PackedInt32Array()
	counts.resize(ncells)

	var sx := dims.x
	var sxy := dims.x * dims.y
	for t in n_tri:
		var a := pos[t * 3]
		var b := pos[t * 3 + 1]
		var c := pos[t * 3 + 2]
		var tmin := a.min(b).min(c) - bmin
		var tmax := a.max(b).max(c) - bmin
		var x0 := clampi(int(floor(tmin.x / GRID_CELL)), 0, dims.x - 1)
		var y0 := clampi(int(floor(tmin.y / GRID_CELL)), 0, dims.y - 1)
		var z0 := clampi(int(floor(tmin.z / GRID_CELL)), 0, dims.z - 1)
		var x1 := clampi(int(floor(tmax.x / GRID_CELL)), 0, dims.x - 1)
		var y1 := clampi(int(floor(tmax.y / GRID_CELL)), 0, dims.y - 1)
		var z1 := clampi(int(floor(tmax.z / GRID_CELL)), 0, dims.z - 1)
		for cz in range(z0, z1 + 1):
			for cy in range(y0, y1 + 1):
				var base := cy * sx + cz * sxy
				for cx in range(x0, x1 + 1):
					counts[base + cx] += 1

	var offsets := PackedInt32Array()
	offsets.resize(ncells + 1)
	var running := 0
	for c in ncells:
		offsets[c] = running
		running += counts[c]
	offsets[ncells] = running

	var cursor := offsets.duplicate()
	var flat_tris := PackedInt32Array()
	flat_tris.resize(running)
	for t in n_tri:
		var a := pos[t * 3]
		var b := pos[t * 3 + 1]
		var c := pos[t * 3 + 2]
		var tmin := a.min(b).min(c) - bmin
		var tmax := a.max(b).max(c) - bmin
		var x0 := clampi(int(floor(tmin.x / GRID_CELL)), 0, dims.x - 1)
		var y0 := clampi(int(floor(tmin.y / GRID_CELL)), 0, dims.y - 1)
		var z0 := clampi(int(floor(tmin.z / GRID_CELL)), 0, dims.z - 1)
		var x1 := clampi(int(floor(tmax.x / GRID_CELL)), 0, dims.x - 1)
		var y1 := clampi(int(floor(tmax.y / GRID_CELL)), 0, dims.y - 1)
		var z1 := clampi(int(floor(tmax.z / GRID_CELL)), 0, dims.z - 1)
		for cz in range(z0, z1 + 1):
			for cy in range(y0, y1 + 1):
				var base := cy * sx + cz * sxy
				for cx in range(x0, x1 + 1):
					var idx := base + cx
					flat_tris[cursor[idx]] = t
					cursor[idx] += 1

	return {
		"empty": false,
		"bmin": bmin,
		"dims": dims,
		"offsets": offsets,
		"tris": flat_tris,
		"pos": pos,
		"nrm": nrm,
		"col": col,
	}


func _rasterize_uv(uv: PackedVector2Array, idx: PackedInt32Array) -> void:
	_pix_tri.resize(BAKE_SIZE * BAKE_SIZE)
	_pix_tri.fill(-1)
	_pix_bary.resize(BAKE_SIZE * BAKE_SIZE)
	var sz := float(BAKE_SIZE)
	for t in idx.size() / 3:
		var a := uv[idx[t * 3]] * sz
		var b := uv[idx[t * 3 + 1]] * sz
		var c := uv[idx[t * 3 + 2]] * sz
		var area := (b - a).cross(c - a)
		if absf(area) < 1e-6:
			continue
		var x0 := clampi(int(floor(minf(a.x, minf(b.x, c.x)))) - 1, 0, BAKE_SIZE - 1)
		var x1 := clampi(int(ceil(maxf(a.x, maxf(b.x, c.x)))) + 1, 0, BAKE_SIZE - 1)
		var y0 := clampi(int(floor(minf(a.y, minf(b.y, c.y)))) - 1, 0, BAKE_SIZE - 1)
		var y1 := clampi(int(ceil(maxf(a.y, maxf(b.y, c.y)))) + 1, 0, BAKE_SIZE - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var p := Vector2(float(x) + 0.5, float(y) + 0.5) - a
				var w1 := p.cross(c - a) / area
				var w2 := (b - a).cross(p) / area
				if w1 >= -0.002 and w2 >= -0.002 and w1 + w2 <= 1.002:
					var pix := y * BAKE_SIZE + x
					_pix_tri[pix] = t
					_pix_bary[pix] = Vector2(w1, w2)


func _closest_on_tri_bary(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector4:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return Vector4(0.0, 0.0, ap.length_squared(), 0.0)

	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return Vector4(1.0, 0.0, bp.length_squared(), 0.0)

	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v := d1 / maxf(d1 - d3, 1e-12)
		var q := a + ab * v
		return Vector4(v, 0.0, p.distance_squared_to(q), 0.0)

	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return Vector4(0.0, 1.0, cp.length_squared(), 0.0)

	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w := d2 / maxf(d2 - d6, 1e-12)
		var q := a + ac * w
		return Vector4(0.0, w, p.distance_squared_to(q), 0.0)

	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w := (d4 - d3) / maxf((d4 - d3) + (d5 - d6), 1e-12)
		var q := b + (c - b) * w
		return Vector4(1.0 - w, w, p.distance_squared_to(q), 0.0)

	var denom := 1.0 / maxf(va + vb + vc, 1e-12)
	var v_b := vb * denom
	var w_c := vc * denom
	var q := a + ab * v_b + ac * w_c
	return Vector4(v_b, w_c, p.distance_squared_to(q), 0.0)


func _sample_highpoly_group(grp: int, p: Vector3, n_low: Vector3, fallback_col: Color) -> Array:
	var grid: Dictionary = _grids[grp]
	if grid["empty"]:
		return [p, n_low, fallback_col]

	var bmin: Vector3 = grid["bmin"]
	var dims: Vector3i = grid["dims"]
	var offsets: PackedInt32Array = grid["offsets"]
	var flat_tris: PackedInt32Array = grid["tris"]
	var pos: PackedVector3Array = grid["pos"]
	var nrm: PackedVector3Array = grid["nrm"]
	var col: PackedColorArray = grid["col"]

	var rel := (p - bmin) / GRID_CELL
	var cx := clampi(int(floor(rel.x)), 0, dims.x - 1)
	var cy := clampi(int(floor(rel.y)), 0, dims.y - 1)
	var cz := clampi(int(floor(rel.z)), 0, dims.z - 1)
	var sx := dims.x
	var sxy := dims.x * dims.y

	var best_d2 := INF
	var best_t := -1
	var best_bw := 0.0
	var best_cw := 0.0
	var min_dot := -0.15 if grp == 0 else 0.45

	var c_idx := cx + cy * sx + cz * sxy
	for k in range(offsets[c_idx], offsets[c_idx + 1]):
		var t := flat_tris[k]
		var i0 := t * 3
		if (nrm[i0] + nrm[i0 + 1] + nrm[i0 + 2]).dot(n_low) < min_dot:
			continue
		var res := _closest_on_tri_bary(p, pos[i0], pos[i0 + 1], pos[i0 + 2])
		if res.z < best_d2:
			best_d2 = res.z
			best_t = t
			best_bw = res.x
			best_cw = res.y

	var x0 := maxi(cx - 1, 0)
	var x1 := mini(cx + 1, dims.x - 1)
	var y0 := maxi(cy - 1, 0)
	var y1 := mini(cy + 1, dims.y - 1)
	var z0 := maxi(cz - 1, 0)
	var z1 := mini(cz + 1, dims.z - 1)
	for nz in range(z0, z1 + 1):
		var cz_min := bmin.z + float(nz) * GRID_CELL
		var cz_max := cz_min + GRID_CELL
		var dz := maxf(0.0, maxf(cz_min - p.z, p.z - cz_max))
		var dz2 := dz * dz
		if dz2 >= best_d2:
			continue
		for ny in range(y0, y1 + 1):
			var cy_min := bmin.y + float(ny) * GRID_CELL
			var cy_max := cy_min + GRID_CELL
			var dy := maxf(0.0, maxf(cy_min - p.y, p.y - cy_max))
			var dzy2 := dz2 + dy * dy
			if dzy2 >= best_d2:
				continue
			for nx in range(x0, x1 + 1):
				if nx == cx and ny == cy and nz == cz:
					continue
				var cx_min := bmin.x + float(nx) * GRID_CELL
				var cx_max := cx_min + GRID_CELL
				var dx := maxf(0.0, maxf(cx_min - p.x, p.x - cx_max))
				if dzy2 + dx * dx >= best_d2:
					continue
				var n_idx := nx + ny * sx + nz * sxy
				for k in range(offsets[n_idx], offsets[n_idx + 1]):
					var t := flat_tris[k]
					var i0 := t * 3
					if (nrm[i0] + nrm[i0 + 1] + nrm[i0 + 2]).dot(n_low) < min_dot:
						continue
					var res := _closest_on_tri_bary(p, pos[i0], pos[i0 + 1], pos[i0 + 2])
					if res.z < best_d2:
						best_d2 = res.z
						best_t = t
						best_bw = res.x
						best_cw = res.y

	if best_t < 0:
		var rx0 := maxi(cx - 3, 0)
		var rx1 := mini(cx + 3, dims.x - 1)
		var ry0 := maxi(cy - 3, 0)
		var ry1 := mini(cy + 3, dims.y - 1)
		var rz0 := maxi(cz - 3, 0)
		var rz1 := mini(cz + 3, dims.z - 1)
		for nz in range(rz0, rz1 + 1):
			for ny in range(ry0, ry1 + 1):
				for nx in range(rx0, rx1 + 1):
					var f_idx := nx + ny * sx + nz * sxy
					for k in range(offsets[f_idx], offsets[f_idx + 1]):
						var t := flat_tris[k]
						var i0 := t * 3
						if (nrm[i0] + nrm[i0 + 1] + nrm[i0 + 2]).dot(n_low) < 0.0:
							continue
						var res := _closest_on_tri_bary(p, pos[i0], pos[i0 + 1], pos[i0 + 2])
						if res.z < best_d2:
							best_d2 = res.z
							best_t = t
							best_bw = res.x
							best_cw = res.y

	if best_t < 0:
		var rx0 := maxi(cx - 3, 0)
		var rx1 := mini(cx + 3, dims.x - 1)
		var ry0 := maxi(cy - 3, 0)
		var ry1 := mini(cy + 3, dims.y - 1)
		var rz0 := maxi(cz - 3, 0)
		var rz1 := mini(cz + 3, dims.z - 1)
		for nz in range(rz0, rz1 + 1):
			for ny in range(ry0, ry1 + 1):
				for nx in range(rx0, rx1 + 1):
					var f_idx := nx + ny * sx + nz * sxy
					for k in range(offsets[f_idx], offsets[f_idx + 1]):
						var t := flat_tris[k]
						var i0 := t * 3
						var res := _closest_on_tri_bary(p, pos[i0], pos[i0 + 1], pos[i0 + 2])
						if res.z < best_d2:
							best_d2 = res.z
							best_t = t
							best_bw = res.x
							best_cw = res.y

	if best_t < 0:
		return [p, n_low, fallback_col]

	var i0 := best_t * 3
	var aw := 1.0 - best_bw - best_cw
	var q := pos[i0] * aw + pos[i0 + 1] * best_bw + pos[i0 + 2] * best_cw
	var hn := (nrm[i0] * aw + nrm[i0 + 1] * best_bw + nrm[i0 + 2] * best_cw).normalized()
	var hc := col[i0] * aw + col[i0 + 1] * best_bw + col[i0 + 2] * best_cw
	return [q, hn, hc]


func _eval_limb_sdf(grp: int, p: Vector3) -> float:
	if grp == 6:
		return _builder._eval_parts(p, _sdf_rhand, 0.008)
	elif grp == 7:
		return _builder._eval_parts(p, _sdf_lhand, 0.008)
	return _builder._eval_foot(p, _sdf_rfoot, _builder.PED_TOP - 0.002)


func _sdf_grad(grp: int, p: Vector3) -> Vector3:
	const E := 0.0018
	var g := Vector3.ZERO
	for d in [Vector3(1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(1, 1, 1)]:
		var dv: Vector3 = d
		g += dv * _eval_limb_sdf(grp, p + dv * E)
	var l2 := g.length_squared()
	return g / sqrt(l2) if l2 > 1e-12 else Vector3.UP


func _sample_sdf_group(grp: int, p: Vector3, n_low: Vector3) -> Array:
	var q := p
	for step_i in 4:
		var d := _eval_limb_sdf(grp, q)
		q -= _sdf_grad(grp, q) * clampf(d, -0.022, 0.022)
	var hn := _sdf_grad(grp, q)
	if hn.dot(n_low) < 0.15:
		hn = hn.lerp(n_low, 0.6).normalized()
	var occ := 0.0
	for s in [[0.008, 0.44], [0.022, 0.36], [0.052, 0.20]]:
		var r: float = s[0]
		occ += float(s[1]) * clampf(1.0 - _eval_limb_sdf(grp, q + hn * r) / r, 0.0, 1.0)
	var hc: Color = _builder._shade_figure_vertex(q, occ, 0.0)
	return [q, hn, hc]


func _bake_rows(task: int) -> void:
	var y0 := task * BAKE_ROWS
	var rows := mini(y0 + BAKE_ROWS, BAKE_SIZE) - y0
	var count := rows * BAKE_SIZE
	var alb := PackedByteArray()
	var nrm := PackedByteArray()
	var rgh := PackedByteArray()
	alb.resize(count * 3)
	nrm.resize(count * 3)
	rgh.resize(count)

	for i in count:
		var pix := y0 * BAKE_SIZE + i
		var t := _pix_tri[pix]
		if t < 0:
			continue
		var i0 := _lp_idx[t * 3]
		var i1 := _lp_idx[t * 3 + 1]
		var i2 := _lp_idx[t * 3 + 2]
		var w1 := _pix_bary[pix].x
		var w2 := _pix_bary[pix].y
		var w0 := 1.0 - w1 - w2

		var p := _lp_verts[i0] * w0 + _lp_verts[i1] * w1 + _lp_verts[i2] * w2
		var n := (_lp_norms[i0] * w0 + _lp_norms[i1] * w1 + _lp_norms[i2] * w2).normalized()
		var tg := Vector3(_lp_tans[i0 * 4], _lp_tans[i0 * 4 + 1], _lp_tans[i0 * 4 + 2]) * w0 \
			+ Vector3(_lp_tans[i1 * 4], _lp_tans[i1 * 4 + 1], _lp_tans[i1 * 4 + 2]) * w1 \
			+ Vector3(_lp_tans[i2 * 4], _lp_tans[i2 * 4 + 1], _lp_tans[i2 * 4 + 2]) * w2
		tg = tg - n * n.dot(tg)
		var tgl2 := tg.length_squared()
		if tgl2 < 1e-10:
			var ref := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
			tg = n.cross(ref).normalized()
		else:
			tg /= sqrt(tgl2)
		var bin_sgn := 1.0 if (_lp_tans[i0 * 4 + 3] * w0 + _lp_tans[i1 * 4 + 3] * w1 + _lp_tans[i2 * 4 + 3] * w2) >= 0.0 else -1.0
		var bn := n.cross(tg) * bin_sgn

		var grp := int(_lp_tri_groups[t])
		var fcol := Color(0.24, 0.22, 0.20) if grp == 9 else Color(0.42, 0.40, 0.37)
		var hit: Array = _sample_sdf_group(grp, p, n) if (grp >= 6 and grp <= 8) else _sample_highpoly_group(grp, p, n, fcol)
		var q: Vector3 = hit[0]
		var hn: Vector3 = hit[1]
		var hc: Color = hit[2]

		if grp == 0:
			hn = n.lerp(hn, 0.55).normalized()
		elif hn.dot(n) < 0.25:
			hn = n.lerp(hn, 0.55).normalized()

		var g0 := _detail_grain.get_noise_3dv(q)
		var sp := _detail_speckle.get_noise_3dv(q)
		var pit := -0.18 * clampf(-sp - 0.24, 0.0, 1.0)
		var lum_mod := clampf(0.98 + g0 * 0.03 + pit * 0.08, 0.84, 1.00)
		var col_out := Color(hc.r * lum_mod, hc.g * lum_mod * 0.992, hc.b * lum_mod * 0.975)

		const E_B := 0.005
		var dt := _detail_grain.get_noise_3dv(q + tg * E_B) - g0
		var db := _detail_grain.get_noise_3dv(q + bn * E_B) - g0
		var bump_amp := 0.16 if grp == 0 else 0.055
		hn = (hn - tg * (dt * bump_amp) - bn * (db * bump_amp)).normalized()

		var tn := Vector3(hn.dot(tg), hn.dot(bn), maxf(hn.dot(n), 0.30)).normalized()
		var base_luma := hc.r * 0.30 + hc.g * 0.59 + hc.b * 0.11
		var max_crev := 0.14 if grp == 0 else 0.22
		var crevice := clampf((0.68 - base_luma) * 1.2, 0.0, max_crev)
		var base_rough := 0.86 if grp == 0 else 0.78
		var rough := clampf(base_rough + crevice - g0 * 0.05 - pit * 0.12, 0.62, 0.98)

		alb[i * 3] = clampi(int(round(col_out.r * 255.0)), 0, 255)
		alb[i * 3 + 1] = clampi(int(round(col_out.g * 255.0)), 0, 255)
		alb[i * 3 + 2] = clampi(int(round(col_out.b * 255.0)), 0, 255)
		nrm[i * 3] = clampi(int(round((tn.x * 0.5 + 0.5) * 255.0)), 0, 255)
		nrm[i * 3 + 1] = clampi(int(round((tn.y * 0.5 + 0.5) * 255.0)), 0, 255)
		nrm[i * 3 + 2] = clampi(int(round((tn.z * 0.5 + 0.5) * 255.0)), 0, 255)
		rgh[i] = clampi(int(round(rough * 255.0)), 0, 255)

	_bake_chunks[task] = [alb, nrm, rgh]


func _dilate(alb: PackedByteArray, nrm: PackedByteArray, rgh: PackedByteArray, passes: int) -> void:
	var filled := _pix_tri.duplicate()
	var front := PackedInt32Array()
	for i in BAKE_SIZE * BAKE_SIZE:
		if filled[i] >= 0:
			front.append(i)
	for _p in passes:
		var next := PackedInt32Array()
		for i in front:
			for off in [-1, 1, -BAKE_SIZE, BAKE_SIZE]:
				var j: int = i + off
				if j < 0 or j >= BAKE_SIZE * BAKE_SIZE or filled[j] >= 0:
					continue
				if (off == -1 and (i % BAKE_SIZE) == 0) or (off == 1 and (i % BAKE_SIZE) == BAKE_SIZE - 1):
					continue
				filled[j] = 0
				next.append(j)
				alb[j * 3] = alb[i * 3]
				alb[j * 3 + 1] = alb[i * 3 + 1]
				alb[j * 3 + 2] = alb[i * 3 + 2]
				nrm[j * 3] = nrm[i * 3]
				nrm[j * 3 + 1] = nrm[i * 3 + 1]
				nrm[j * 3 + 2] = nrm[i * 3 + 2]
				rgh[j] = rgh[i]
		front = next
	for i in BAKE_SIZE * BAKE_SIZE:
		if filled[i] < 0:
			alb[i * 3] = 102
			alb[i * 3 + 1] = 96
			alb[i * 3 + 2] = 88
			nrm[i * 3] = 128
			nrm[i * 3 + 1] = 128
			nrm[i * 3 + 2] = 255
			rgh[i] = 205


func _save_png_material_bundle(alb_img: Image, nrm_img: Image, rgh_img: Image) -> StandardMaterial3D:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	alb_img.save_png(ProjectSettings.globalize_path(ALBEDO_PATH))
	nrm_img.save_png(ProjectSettings.globalize_path(NORMAL_PATH))
	rgh_img.save_png(ProjectSettings.globalize_path(ROUGH_PATH))

	var tres_txt := "[gd_resource type=\"StandardMaterial3D\" format=3 uid=\"uid://cg8hiix104fk8\"]\n\n"
	tres_txt += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"1\"]\n" % ALBEDO_PATH
	tres_txt += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"2\"]\n" % NORMAL_PATH
	tres_txt += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"3\"]\n\n" % ROUGH_PATH
	tres_txt += "[resource]\n"
	tres_txt += "albedo_color = Color(0.95, 0.92, 0.85, 1)\n"
	tres_txt += "albedo_texture = ExtResource(\"1\")\n"
	tres_txt += "metallic_specular = 0.46\n"
	tres_txt += "roughness_texture = ExtResource(\"3\")\n"
	tres_txt += "normal_enabled = true\n"
	tres_txt += "normal_scale = 0.88\n"
	tres_txt += "normal_texture = ExtResource(\"2\")\n"
	tres_txt += "texture_filter = 5\n"

	var f := FileAccess.open(ProjectSettings.globalize_path(MAT_PATH), FileAccess.WRITE)
	if f != null:
		f.store_string(tres_txt)
		f.close()

	if ResourceLoader.exists(ALBEDO_PATH) and ResourceLoader.exists(NORMAL_PATH) and ResourceLoader.exists(ROUGH_PATH):
		var loaded := ResourceLoader.load(MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D
		if loaded != null:
			return loaded
	return _make_runtime_material(alb_img, nrm_img, rgh_img)


func _make_runtime_material(alb_img: Image, nrm_img: Image, rgh_img: Image) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(alb_img)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(nrm_img)
	m.metallic_specular = 0.50
	m.normal_scale = 1.25
	m.roughness = 1.0
	m.roughness_texture = ImageTexture.create_from_image(rgh_img)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _save_scene_file() -> void:
	var scn := "[gd_scene load_steps=3 format=3]\n\n"
	scn += "[ext_resource type=\"ArrayMesh\" path=\"%s\" id=\"1\"]\n" % MESH_PATH
	scn += "[ext_resource type=\"Material\" path=\"%s\" id=\"2\"]\n\n" % MAT_PATH
	scn += "[node name=\"StatueLowPoly\" type=\"Node3D\"]\n\n"
	scn += "[node name=\"StatueMesh\" type=\"MeshInstance3D\" parent=\".\"]\n"
	scn += "mesh = ExtResource(\"1\")\n"
	scn += "surface_material_override/0 = ExtResource(\"2\")\n"
	var f := FileAccess.open(ProjectSettings.globalize_path(SCENE_PATH), FileAccess.WRITE)
	if f != null:
		f.store_string(scn)
		f.close()
