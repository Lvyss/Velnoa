@tool
class_name StatueLowPolyCore
extends StatueHighPolyCore
## Game-ready ~30,000-triangle procedural low-poly statue + baked 2048x2048 PBR maps.
## Reuses StatueHighPolyCore sculpting logic without duplication, decimates SDF limbs cleanly
## via manifold QEM, unwraps UVs, and bakes Albedo / Normal / Roughness from the 927k model.
## Outputs: statue_lowpoly.res, statue_lowpoly_mat.tres, baked textures, and StatueLowPoly.tscn.

const LP_MESH_PATH := OUT_DIR + "statue_lowpoly.res"
const LP_MAT_PATH := OUT_DIR + "statue_lowpoly_mat.tres"
const LP_SCENE_PATH := OUT_DIR + "StatueLowPoly.tscn"
const LP_ALBEDO_PATH := OUT_DIR + "statue_lowpoly_albedo.png"
const LP_NORMAL_PATH := OUT_DIR + "statue_lowpoly_normal.png"
const LP_ROUGH_PATH := OUT_DIR + "statue_lowpoly_rough.png"

const TARGET_TOTAL_TRIS := 9000
const UV_TEXEL := 0.015
const BAKE_SIZE := 2048
const BAKE_ROWS := 8
const DILATION_PASSES := 24
const GRID_CELL := 0.025

const GRID_QEM_TARGETS := {
	"skirt": 1680,
	"bodice": 270,
	"hood_outer": 1280,
	"hood_inner": 720,
	"pillow_top": 320,
	"pillow_bot": 280,
	"sleeve_right": 340,
	"sleeve_left": 340,
	"head_and_neck": 200,
}

var _low_tris_built := 0
var _qem_grids_enabled := false
var _sdf_rhand: Array = []
var _sdf_lhand: Array = []
var _sdf_rfoot: Array = []

# High-poly CSR spatial grids per semantic group (0..5, 9=hood_inner)
var _grids: Array = [] # [{bmin, dims, offsets, tris, pos, nrm, col}]

# Low-poly unwrap data shared safely (read-only) across bake threads
var _lp_verts: PackedVector3Array
var _lp_norms: PackedVector3Array
var _lp_tans: PackedFloat32Array
var _lp_cols: PackedColorArray
var _lp_idx: PackedInt32Array
var _pix_tri := PackedInt32Array()
var _pix_bary := PackedVector2Array()
var _bake_chunks: Array = []
var _detail_grain := FastNoiseLite.new()
var _detail_speckle := FastNoiseLite.new()


func _configure_lowpoly_resolutions() -> void:
	_stone_sub_x = 2
	_stone_sub_y = 2
	_stone_sub_z = 2
	_mortar_sub = 3
	_cap_grid = 4
	_skip_hidden_brick_inner = true

	_skirt_u = 56
	_skirt_v = 26
	_skirt_hem_rings = 2
	_bodice_u = 24
	_bodice_v = 12

	_hood_u = 36
	_hood_v = 32
	_hood_rim_rings = 2
	_skip_hidden_hood_inner = false
	_separate_hood_inner_group = true

	_pillow_u = 22
	_pillow_v = 16
	_pillow_rim_rings = 2

	_sleeve_u = 22
	_sleeve_v = 16
	_sleeve_cuff_rows = 2

	_head_u = 20
	_head_v = 14

	_hand_step = 0.0074
	_foot_step = 0.0066
	_sdf_block = 6


func build(save_files: bool = true) -> ArrayMesh:
	var t0 := Time.get_ticks_msec()
	_configure_lowpoly_resolutions()
	_init_bake_noises()
	_stats.clear()
	_low_tris_built = 0
	_encode_group_in_alpha = true
	_capture_hi_groups = false
	_qem_grids_enabled = true

	_rng.seed = 2026
	_init_noises()
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_pedestal()
	_build_skirt()
	_build_bodice()
	_build_hood_mantle()
	_build_pillow()
	_build_sleeves_and_arms()
	_build_head_and_neck()

	_low_tris_built = _sum_stats()
	_build_hands_and_feet()
	_qem_grids_enabled = false

	_st.index()
	var raw := _st.commit()
	var raw_arr := raw.surface_get_arrays(0)
	var pre_tris: int = (raw_arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("[LP] Base+QEM mesh ready (%d tris) in %.2fs, running UV unwrap..." % [pre_tris, (Time.get_ticks_msec() - t0) / 1000.0])
	var unwrap_err := raw.lightmap_unwrap(Transform3D.IDENTITY, UV_TEXEL)
	if unwrap_err != OK:
		push_error("StatueLowPolyCore: lightmap_unwrap gagal (%d)" % unwrap_err)
		return raw

	var arr := raw.surface_get_arrays(0)
	arr[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV2]
	arr[Mesh.ARRAY_TEX_UV2] = null
	var uv_mesh := ArrayMesh.new()
	uv_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var tang_st := SurfaceTool.new()
	tang_st.create_from(uv_mesh, 0)
	tang_st.generate_tangents()
	var tangented := tang_st.commit()
	var t_lp := Time.get_ticks_msec()
	print("[LP] UV+Tangents ready at %.2fs, starting high-poly bake..." % [(t_lp - t0) / 1000.0])

	var mat := _bake_from_highpoly(tangented, save_files)
	var t_bake := Time.get_ticks_msec()

	# Strip encoded group vertex color so saved low-poly mesh uses clean baked PBR maps only
	var clean_arr := tangented.surface_get_arrays(0)
	clean_arr[Mesh.ARRAY_COLOR] = null
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, clean_arr)
	importer.generate_lods(60.0, 25.0, [])
	var final_mesh := importer.get_mesh()
	final_mesh.surface_set_material(0, mat)

	var final_arr := final_mesh.surface_get_arrays(0)
	var final_tris: int = (final_arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var final_verts: int = (final_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

	if save_files:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
		if mat.resource_path.is_empty():
			final_mesh.surface_set_material(0, null)
		if ResourceSaver.save(final_mesh, LP_MESH_PATH, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("StatueLowPolyCore: gagal menyimpan " + LP_MESH_PATH)
		final_mesh.take_over_path(LP_MESH_PATH)
		if mat.resource_path.is_empty():
			final_mesh.surface_set_material(0, mat)
		_save_lowpoly_scene(final_mesh)

	var total_s := (Time.get_ticks_msec() - t0) / 1000.0
	var mesh_s := (t_lp - t0) / 1000.0
	var bake_s := (t_bake - t_lp) / 1000.0
	print("[StatueLowPolyBuilder] Selesai %.2fs (mesh+UV %.2fs, bake %.2fs) | PreTris: %d | Verts: %d | Tris: %d | Parts: %s" % [
		total_s, mesh_s, bake_s, pre_tris, final_verts, final_tris, str(_stats)
	])
	return final_mesh


func _sum_stats() -> int:
	var s := 0
	for k in _stats:
		s += int(_stats[k])
	return s


func _emit_grid(pts: PackedVector3Array, cols: PackedColorArray, nu: int, nv: int,
		wrap_u: bool, flip_n: bool, tag: String) -> void:
	if not _qem_grids_enabled or not GRID_QEM_TARGETS.has(tag):
		super._emit_grid(pts, cols, nu, nv, wrap_u, flip_n, tag)
		return

	var target: int = int(GRID_QEM_TARGETS[tag])
	var est_tris := (nu if wrap_u else nu - 1) * (nv - 1) * 2
	if est_tris <= target:
		super._emit_grid(pts, cols, nu, nv, wrap_u, flip_n, tag)
		return

	var saved_st := _st
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	super._emit_grid(pts, cols, nu, nv, wrap_u, flip_n, tag)
	_st.index()
	var part_arr := _st.commit().surface_get_arrays(0)
	_st = saved_st

	var raw_tris: int = (part_arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	_stats[tag] = int(_stats.get(tag, 0)) - raw_tris
	_active_group = _tag_group(tag)
	var kept_tris := _add_qem_decimated(part_arr, target, true)
	_stats[tag] = int(_stats.get(tag, 0)) + kept_tris


func _emit_sdf_limb(field: Callable, bmin: Vector3, bmax: Vector3, step: float, tag: String) -> void:
	_active_group = _tag_group(tag)
	var remaining := maxi(TARGET_TOTAL_TRIS - _low_tris_built, 1450)
	var target := 560
	if tag == "right_arm_and_hand":
		target = clampi(int(round(float(remaining) * 0.35)), 520, 680)
	elif tag == "left_arm_and_hand":
		target = clampi(int(round(float(remaining) * 0.39)), 580, 740)
	else:
		target = clampi(TARGET_TOTAL_TRIS - _sum_stats(), 380, 520)

	# Extract watertight SDF surface at clean step in temporary SurfaceTool, then QEM-decimate to budget
	var saved_st := _st
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_mesh_sdf(field, bmin, bmax, step, tag)
	_st.index()
	var limb_arr := _st.commit().surface_get_arrays(0)
	_st = saved_st

	var raw_tris: int = (limb_arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	_stats[tag] = int(_stats.get(tag, 0)) - raw_tris
	var kept_tris := _add_qem_decimated(limb_arr, target, false)
	_stats[tag] = int(_stats.get(tag, 0)) + kept_tris


# ==============================================================================
# BOUNDARY-SAFE QUADRIC EDGE COLLAPSE (QEM) DECIMATION
# ==============================================================================

func _qem_err(q: PackedFloat64Array, o: int, p: Vector3) -> float:
	var x := p.x
	var y := p.y
	var z := p.z
	return q[o] * x * x + 2.0 * q[o + 1] * x * y + 2.0 * q[o + 2] * x * z + 2.0 * q[o + 3] * x \
		+ q[o + 4] * y * y + 2.0 * q[o + 5] * y * z + 2.0 * q[o + 6] * y \
		+ q[o + 7] * z * z + 2.0 * q[o + 8] * z + q[o + 9]


func _qem_neighbors(v: int, faces: Array, vf: Array) -> Dictionary:
	var out := {}
	for f in vf[v]:
		for w in faces[f]:
			if w != v:
				out[w] = true
	return out


func _qem_flips(v: int, other: int, p: Vector3, pos: Array, faces: Array, vf: Array) -> bool:
	for f in vf[v]:
		var t: Array = faces[f]
		if other in t:
			continue
		var a: Vector3 = pos[t[0]]
		var b: Vector3 = pos[t[1]]
		var c: Vector3 = pos[t[2]]
		var before := (c - a).cross(b - a)
		var blen := before.length_squared()
		if blen < 1e-14:
			return true
		before /= sqrt(blen)
		if t[0] == v:
			a = p
		elif t[1] == v:
			b = p
		else:
			c = p
		var after := (c - a).cross(b - a)
		var alen := after.length_squared()
		if alen < 1e-14:
			return true
		if (after / sqrt(alen)).dot(before) < 0.35:
			return true
	return false


func _add_qem_decimated(arr: Array, target: int, lock_boundary: bool = false) -> int:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var orig_nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var pos: Array = Array(verts)
	var col_arr: Array = Array(cols)
	var faces: Array = []
	var vf: Array = []
	vf.resize(pos.size())
	for i in pos.size():
		vf[i] = []
	var q := PackedFloat64Array()
	q.resize(pos.size() * 10)

	var n_faces := idx.size() / 3
	faces.resize(n_faces)
	for f in n_faces:
		var t := [idx[f * 3], idx[f * 3 + 1], idx[f * 3 + 2]]
		faces[f] = t
		var a: Vector3 = pos[t[0]]
		var cr: Vector3 = (pos[t[2]] - a).cross(pos[t[1]] - a)
		var cl := cr.length()
		var n := (cr / cl) if cl > 1e-8 else Vector3.UP
		var pl := [n.x, n.y, n.z, -n.dot(a)]
		for v in t:
			vf[v].append(f)
			var k: int = v * 10
			for r in 4:
				for c in range(r, 4):
					q[k] += pl[r] * pl[c]
					k += 1

	var locked := PackedByteArray()
	locked.resize(pos.size())
	if lock_boundary:
		var edge_cnt := {}
		var nv_tot := pos.size()
		for f in n_faces:
			var t: Array = faces[f]
			for e in 3:
				var ea: int = t[e]
				var eb: int = t[(e + 1) % 3]
				var ek := mini(ea, eb) * nv_tot + maxi(ea, eb)
				edge_cnt[ek] = int(edge_cnt.get(ek, 0)) + 1
		for ek in edge_cnt:
			if int(edge_cnt[ek]) == 1:
				var ea: int = int(ek) / nv_tot
				var eb: int = int(ek) % nv_tot
				locked[ea] = 1
				locked[eb] = 1

	var alive := n_faces
	var dead := PackedByteArray()
	dead.resize(n_faces)
	var used := PackedInt32Array()
	used.resize(pos.size())
	used.fill(-1)

	for pass_i in 120:
		if alive <= target:
			break
		var limit := 1e-8 * pow(1.32, pass_i)
		for f in n_faces:
			if alive <= target:
				break
			if dead[f]:
				continue
			for e in 3:
				var a: int = faces[f][e]
				var b: int = faces[f][(e + 1) % 3]
				if used[a] == pass_i or used[b] == pass_i:
					continue
				if lock_boundary and (locked[a] or locked[b]):
					continue
				var sum := PackedFloat64Array()
				sum.resize(10)
				for k in 10:
					sum[k] = q[a * 10 + k] + q[b * 10 + k]
				var best: Vector3 = (pos[a] + pos[b]) * 0.5
				var cost := _qem_err(sum, 0, best)
				for cand in [pos[a], pos[b]]:
					var cc := _qem_err(sum, 0, cand)
					if cc < cost:
						cost = cc
						best = cand
				if cost > limit:
					continue
				var shared: Array = []
				for g in vf[a]:
					if b in faces[g]:
						shared.append(g)
				if shared.size() != 2:
					continue
				var na := _qem_neighbors(a, faces, vf)
				var common := 0
				for w in _qem_neighbors(b, faces, vf):
					if na.has(w):
						common += 1
				if common != 2 or _qem_flips(a, b, best, pos, faces, vf) or _qem_flips(b, a, best, pos, faces, vf):
					continue

				for g in shared:
					dead[g] = 1
					for w in faces[g]:
						if w != b:
							vf[w].erase(g)
				for g in vf[b]:
					if dead[g]:
						continue
					faces[g][faces[g].find(b)] = a
					vf[a].append(g)
				vf[b].clear()
				pos[a] = best
				col_arr[a] = col_arr[a].lerp(col_arr[b], 0.5)
				for k in 10:
					q[a * 10 + k] = sum[k]
				used[a] = pass_i
				alive -= 2
				break

	var nrm := PackedVector3Array()
	nrm.resize(pos.size())
	nrm.fill(Vector3.ZERO)
	for f in n_faces:
		if dead[f]:
			continue
		var t: Array = faces[f]
		var fn: Vector3 = (pos[t[2]] - pos[t[0]]).cross(pos[t[1]] - pos[t[0]])
		for v in t:
			nrm[v] += fn

	var out_tris := 0
	for f in n_faces:
		if dead[f]:
			continue
		var t: Array = faces[f]
		for vi in 3:
			var idx_v: int = t[vi]
			var vn: Vector3 = orig_nrm[idx_v] if (lock_boundary and locked[idx_v]) else (nrm[idx_v].normalized() if nrm[idx_v].length_squared() > 1e-12 else Vector3.UP)
			_emit_vert(pos[idx_v], vn, col_arr[idx_v])
		out_tris += 1
	return out_tris


# ==============================================================================
# SPATIAL-HASH HIGH-POLY + CONTINUOUS SDF PBR BAKER (2048x2048)
# ==============================================================================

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
	var hi := StatueHighPolyCore.new()
	hi._rng.seed = 2026
	hi._init_noises()
	hi._skip_hidden_hood_inner = false
	hi._separate_hood_inner_group = true
	hi._capture_hi_groups = true
	hi._hi_sts.resize(10)
	for g in 10:
		var st_g := SurfaceTool.new()
		st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
		hi._hi_sts[g] = st_g

	hi._build_pedestal()
	hi._build_skirt()
	hi._build_bodice()
	hi._build_hood_mantle()
	hi._build_pillow()
	hi._build_sleeves_and_arms()
	hi._build_head_and_neck()

	_sdf_rhand = hi._define_right_arm_and_hand()
	_sdf_lhand = hi._define_left_arm_and_hand()
	_sdf_rfoot = hi._define_right_foot()

	_grids.resize(10)
	for g in 10:
		if g >= 6 and g <= 8:
			_grids[g] = {"empty": true}
			continue
		var st_g: SurfaceTool = hi._hi_sts[g]
		var g_mesh := st_g.commit()
		var g_arr := g_mesh.surface_get_arrays(0) if g_mesh.get_surface_count() > 0 else []
		if g_arr.is_empty():
			_grids[g] = {"empty": true}
		else:
			_grids[g] = _build_group_csr(g_arr[Mesh.ARRAY_VERTEX], g_arr[Mesh.ARRAY_NORMAL], g_arr[Mesh.ARRAY_COLOR])
	hi._hi_sts.clear()
	print("[LP] Hi-poly group capture + CSR grids ready in %.2fs" % [(Time.get_ticks_msec() - t_cap) / 1000.0])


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


func _bake_from_highpoly(mesh: ArrayMesh, save_files: bool) -> StandardMaterial3D:
	var arr := mesh.surface_get_arrays(0)
	_lp_verts = arr[Mesh.ARRAY_VERTEX]
	_lp_norms = arr[Mesh.ARRAY_NORMAL]
	_lp_tans = arr[Mesh.ARRAY_TANGENT]
	_lp_cols = arr[Mesh.ARRAY_COLOR]
	_lp_idx = arr[Mesh.ARRAY_INDEX]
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

	var m: StandardMaterial3D
	if save_files:
		m = _save_png_material_bundle(img_alb, img_nrm, img_rgh, LP_ALBEDO_PATH, LP_NORMAL_PATH, LP_ROUGH_PATH, LP_MAT_PATH, false)
	else:
		m = StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img_alb)
		m.normal_enabled = true
		m.normal_texture = ImageTexture.create_from_image(img_nrm)
		m.normal_scale = 1.0
		m.roughness = 1.0
		m.roughness_texture = ImageTexture.create_from_image(img_rgh)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	_grids.clear()
	_bake_chunks.clear()
	return m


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
	# Returns Vector4(bary_u_for_b, bary_v_for_c, dist_sq, unused)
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

	# Exact center cell check + AABB-pruned 3x3x3 search (zero cell-boundary contour artifacts!)
	var c_idx := cx + cy * sx + cz * sxy
	for k in range(offsets[c_idx], offsets[c_idx + 1]):
		var t := flat_tris[k]
		var i0 := t * 3
		var n_avg := nrm[i0] + nrm[i0 + 1] + nrm[i0 + 2]
		if n_avg.dot(n_low) < min_dot:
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
					var n_avg := nrm[i0] + nrm[i0 + 1] + nrm[i0 + 2]
					if n_avg.dot(n_low) < min_dot:
						continue
					var res := _closest_on_tri_bary(p, pos[i0], pos[i0 + 1], pos[i0 + 2])
					if res.z < best_d2:
						best_d2 = res.z
						best_t = t
						best_bw = res.x
						best_cw = res.y

	if best_t < 0:
		# Same-hemisphere 3x3x3 fallback first so deep folds never grab opposite walls
		for nz in range(z0, z1 + 1):
			for ny in range(y0, y1 + 1):
				for nx in range(x0, x1 + 1):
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
		# Unconstrained 3x3x3 fallback on sharp corners
		for nz in range(z0, z1 + 1):
			for ny in range(y0, y1 + 1):
				for nx in range(x0, x1 + 1):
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
		return _eval_parts(p, _sdf_rhand, 0.008)
	elif grp == 7:
		return _eval_parts(p, _sdf_lhand, 0.008)
	return _eval_foot(p, _sdf_rfoot, PED_TOP - 0.002)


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
	var hc := _shade_figure_vertex(q, occ, 0.0)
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
		tg = (tg - n * n.dot(tg))
		var tgl2 := tg.length_squared()
		if tgl2 < 1e-10:
			var ref := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
			tg = n.cross(ref).normalized()
		else:
			tg /= sqrt(tgl2)
		var bin_sgn := 1.0 if (_lp_tans[i0 * 4 + 3] * w0 + _lp_tans[i1 * 4 + 3] * w1 + _lp_tans[i2 * 4 + 3] * w2) >= 0.0 else -1.0
		var bn := n.cross(tg) * bin_sgn

		var grp := clampi(int(_lp_cols[i0].a * 16.0), 0, 9)
		var fcol := _lp_cols[i0] * w0 + _lp_cols[i1] * w1 + _lp_cols[i2] * w2
		var hit: Array = _sample_sdf_group(grp, p, n) if (grp >= 6 and grp <= 8) else _sample_highpoly_group(grp, p, n, fcol)
		var q: Vector3 = hit[0]
		var hn: Vector3 = hit[1]
		var hc: Color = hit[2]

		if grp == 0:
			hn = n.lerp(hn, 0.45).normalized()
		elif hn.dot(n) < 0.25:
			hn = n.lerp(hn, 0.55).normalized()

		# Matching subtle world-space chisel micro-grain + stone pitting across Albedo / Normal / Roughness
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
			alb[i * 3] = 152
			alb[i * 3 + 1] = 149
			alb[i * 3 + 2] = 140
			nrm[i * 3] = 128
			nrm[i * 3 + 1] = 128
			nrm[i * 3 + 2] = 255
			rgh[i] = 205


func _save_lowpoly_scene(_mesh: ArrayMesh) -> void:
	_save_scene_with_mat(LP_MESH_PATH, LP_MAT_PATH, LP_SCENE_PATH, "StatueLowPoly")
