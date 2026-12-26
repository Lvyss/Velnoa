@tool
extends EditorScript
## Low-Poly Statue Body Builder (~5k tris, UV + Tangents + boundary-locked QEM).
## Jalankan via Godot Script Editor: File -> Run (Ctrl+Shift+X).
## Pasangan script: statue_atlas_generator.gd (untuk bake 2048x2048 PBR PNG & .tres).
## Orientation: +Y up, +Z front, -X figure's right (viewer's left), pivot at pedestal base (y=0).

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Statue/"
const MESH_PATH := OUT_DIR + "statue_lowpoly.res"
const MAT_PATH := OUT_DIR + "statue_lowpoly_mat.tres"
const SCENE_PATH := OUT_DIR + "StatueLowPoly.tscn"

const TOTAL_H := 5.00
const PED_TOP := 2.18

const TARGET_TOTAL_TRIS := 5000
const UV_TEXEL := 0.015
const GRID_QEM_TARGETS := {
	"skirt": 760,
	"bodice": 110,
	"hood_outer": 600,
	"hood_inner": 190,
	"pillow_top": 180,
	"pillow_bot": 140,
	"sleeve_right": 180,
	"sleeve_left": 180,
	"head_and_neck": 120,
}

const FIG_STONE := Color(0.580, 0.553, 0.510)   # Pal.STONE_SPECS[CARVED] vertical AO compensated!
const FIG_CREASE := Color(0.325, 0.302, 0.275)  # Pal.STONE_SPECS[CARVED]["crevice"]
const MORTAR_COL := Color(0.247, 0.227, 0.200)  # Pal.STONE_MORTAR_DARK

var _stone_sub_x := 2
var _stone_sub_y := 2
var _stone_sub_z := 2
var _mortar_sub := 3
var _cap_grid := 4
var _low_pedestal_hull := false
var _skip_hidden_brick_inner := true
var _skirt_u := 56
var _skirt_v := 26
var _skirt_hem_rings := 2
var _bodice_u := 24
var _bodice_v := 12
var _hood_u := 36
var _hood_v := 32
var _hood_rim_rings := 2
var _skip_hidden_hood_inner := false
var _separate_hood_inner_group := true
var _pillow_u := 22
var _pillow_v := 16
var _pillow_rim_rings := 2
var _sleeve_u := 22
var _sleeve_v := 16
var _sleeve_cuff_rows := 2
var _head_u := 20
var _head_v := 14
var _hand_step := 0.0074
var _foot_step := 0.0066
var _sdf_block := 6

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _rock_noise := FastNoiseLite.new()
var _chip_noise := FastNoiseLite.new()
var _wear_noise := FastNoiseLite.new()
var _stats := {}
var _active_group := 0
var _encode_group_in_alpha := false
var _capture_hi_groups := false
var _qem_grids_enabled := false
var _low_tris_built := 0
var _hi_sts: Array = []


func _run() -> void:
	build_body(true)
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()


func _set_resolutions(is_high: bool) -> void:
	if is_high:
		_stone_sub_x = 14
		_stone_sub_y = 8
		_stone_sub_z = 8
		_mortar_sub = 12
		_cap_grid = 34
		_skip_hidden_brick_inner = false
		_skirt_u = 460
		_skirt_v = 220
		_skirt_hem_rings = 5
		_bodice_u = 110
		_bodice_v = 60
		_hood_u = 200
		_hood_v = 230
		_hood_rim_rings = 4
		_pillow_u = 160
		_pillow_v = 120
		_pillow_rim_rings = 4
		_sleeve_u = 96
		_sleeve_v = 110
		_sleeve_cuff_rows = 5
		_head_u = 96
		_head_v = 84
		_hand_step = 0.0026
		_foot_step = 0.0026
		_low_pedestal_hull = false
	else:
		_stone_sub_x = 2
		_stone_sub_y = 2
		_stone_sub_z = 2
		_mortar_sub = 2
		_cap_grid = 4
		_low_pedestal_hull = false
		_skip_hidden_brick_inner = true
		_skirt_u = 42
		_skirt_v = 20
		_skirt_hem_rings = 2
		_bodice_u = 18
		_bodice_v = 10
		_hood_u = 24
		_hood_v = 20
		_hood_rim_rings = 2
		_pillow_u = 16
		_pillow_v = 12
		_pillow_rim_rings = 2
		_sleeve_u = 18
		_sleeve_v = 12
		_sleeve_cuff_rows = 1
		_head_u = 16
		_head_v = 12
		_hand_step = 0.0076
		_foot_step = 0.0068
	_skip_hidden_hood_inner = false
	_separate_hood_inner_group = true
	_sdf_block = 6


func build_body(save_files: bool = true) -> ArrayMesh:
	var t0 := Time.get_ticks_msec()
	_set_resolutions(false)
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
	var pre_tris: int = (raw.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("[StatueBodyBuilder] Base+QEM mesh (%d tris) in %.2fs, UV unwrap..." % [pre_tris, (Time.get_ticks_msec() - t0) / 1000.0])

	var unwrap_err := raw.lightmap_unwrap(Transform3D.IDENTITY, UV_TEXEL)
	if unwrap_err != OK:
		push_error("StatueBodyBuilder: lightmap_unwrap gagal (%d)" % unwrap_err)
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

	var clean_arr := tangented.surface_get_arrays(0)
	clean_arr[Mesh.ARRAY_COLOR] = null
	var final_mesh := ArrayMesh.new()
	final_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, clean_arr)

	var tri_groups := _map_tri_groups(final_mesh, tangented)
	final_mesh.set_meta("bake_tri_groups", tri_groups)

	var mat: Material = null
	if ResourceLoader.exists(MAT_PATH):
		mat = ResourceLoader.load(MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material
	else:
		var tmp_mat := StandardMaterial3D.new()
		tmp_mat.albedo_color = Color(0.68, 0.65, 0.59)
		tmp_mat.roughness = 0.85
		mat = tmp_mat
	final_mesh.surface_set_material(0, mat)

	var final_arr := final_mesh.surface_get_arrays(0)
	var final_tris: int = (final_arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var final_verts: int = (final_arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

	if save_files:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
		if mat.resource_path.is_empty():
			final_mesh.surface_set_material(0, null)
		if ResourceSaver.save(final_mesh, MESH_PATH, ResourceSaver.FLAG_COMPRESS) != OK:
			push_error("StatueBodyBuilder: gagal menyimpan " + MESH_PATH)
		final_mesh.take_over_path(MESH_PATH)
		if mat.resource_path.is_empty():
			final_mesh.surface_set_material(0, mat)
		_save_lowpoly_scene()

	print("[StatueBodyBuilder] Selesai %.2fs | Verts: %d | Tris: %d | Parts: %s" % [
		(Time.get_ticks_msec() - t0) / 1000.0, final_verts, final_tris, str(_stats)
	])
	return final_mesh


func build_highpoly_bake_sources() -> Dictionary:
	_set_resolutions(true)
	_rng.seed = 2026
	_init_noises()
	_encode_group_in_alpha = false
	_qem_grids_enabled = false
	_capture_hi_groups = true
	_hi_sts.resize(10)
	for g in 10:
		var st_g := SurfaceTool.new()
		st_g.begin(Mesh.PRIMITIVE_TRIANGLES)
		_hi_sts[g] = st_g

	_build_pedestal()
	_build_skirt()
	_build_bodice()
	_build_hood_mantle()
	_build_pillow()
	_build_sleeves_and_arms()
	_build_head_and_neck()
	_capture_hi_groups = false

	return {
		"hi_sts": _hi_sts,
		"rhand": _define_right_arm_and_hand(),
		"lhand": _define_left_arm_and_hand(),
		"rfoot": _define_right_foot(),
	}


func _sum_stats() -> int:
	var s := 0
	for k in _stats:
		s += int(_stats[k])
	return s


func _map_tri_groups(final_mesh: ArrayMesh, src_mesh: ArrayMesh) -> PackedByteArray:
	var src_arr := src_mesh.surface_get_arrays(0)
	var sv: PackedVector3Array = src_arr[Mesh.ARRAY_VERTEX]
	var sc: PackedColorArray = src_arr[Mesh.ARRAY_COLOR]
	var si: PackedInt32Array = src_arr[Mesh.ARRAY_INDEX]
	var cmap := {}
	for t in si.size() / 3:
		var i0 := si[t * 3]
		var c := (sv[i0] + sv[si[t * 3 + 1]] + sv[si[t * 3 + 2]]) / 3.0
		var key := Vector3i(roundi(c.x * 10000.0), roundi(c.y * 10000.0), roundi(c.z * 10000.0))
		cmap[key] = clampi(int(sc[i0].a * 16.0), 0, 9)

	var fa := final_mesh.surface_get_arrays(0)
	var fv: PackedVector3Array = fa[Mesh.ARRAY_VERTEX]
	var fi: PackedInt32Array = fa[Mesh.ARRAY_INDEX]
	var fn := fi.size() / 3
	var out := PackedByteArray()
	out.resize(fn)
	for t in fn:
		var c := (fv[fi[t * 3]] + fv[fi[t * 3 + 1]] + fv[fi[t * 3 + 2]]) / 3.0
		var key := Vector3i(roundi(c.x * 10000.0), roundi(c.y * 10000.0), roundi(c.z * 10000.0))
		out[t] = int(cmap.get(key, 1))
	return out


func _emit_grid(pts: PackedVector3Array, cols: PackedColorArray, nu: int, nv: int,
		wrap_u: bool, flip_n: bool, tag: String) -> void:
	if not _qem_grids_enabled or not GRID_QEM_TARGETS.has(tag):
		_emit_grid_raw(pts, cols, nu, nv, wrap_u, flip_n, tag)
		return

	var target: int = int(GRID_QEM_TARGETS[tag])
	var est_tris := (nu if wrap_u else nu - 1) * (nv - 1) * 2
	if est_tris <= target:
		_emit_grid_raw(pts, cols, nu, nv, wrap_u, flip_n, tag)
		return

	var saved_st := _st
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_grid_raw(pts, cols, nu, nv, wrap_u, flip_n, tag)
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
	var remaining := maxi(TARGET_TOTAL_TRIS - _low_tris_built, 820)
	var target := 345
	if tag == "right_arm_and_hand":
		target = clampi(int(round(float(remaining) * 0.35)), 290, 400)
	elif tag == "left_arm_and_hand":
		target = clampi(int(round(float(remaining) * 0.40)), 330, 440)
	else:
		target = clampi(TARGET_TOTAL_TRIS - _sum_stats(), 200, 290)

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


func _save_lowpoly_scene() -> void:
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



func _init_noises() -> void:
	_rock_noise.seed = 411
	_rock_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_rock_noise.frequency = 7.4
	_rock_noise.fractal_octaves = 5
	_rock_noise.fractal_gain = 0.58

	_chip_noise.seed = 907
	_chip_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	_chip_noise.frequency = 7.5
	_chip_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB

	_wear_noise.seed = 1733
	_wear_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_wear_noise.frequency = 11.0
	_wear_noise.fractal_octaves = 3


# ==============================================================================
# 1. MESH EMISSION HELPERS
# ==============================================================================

func _tag_group(tag: String) -> int:
	match tag:
		"pedestal_core", "pedestal_stones", "pedestal_top":
			return 0
		"skirt", "bodice":
			return 1
		"hood_outer", "hood_rim":
			return 2
		"hood_inner":
			return 9 if _separate_hood_inner_group else 2
		"pillow_top", "pillow_bot", "pillow_rim":
			return 3
		"sleeve_right", "sleeve_left":
			return 4
		"head_and_neck":
			return 5
		"right_arm_and_hand":
			return 6
		"left_arm_and_hand":
			return 7
		"right_foot":
			return 8
	return 0


func _tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		ca: Color, cb: Color, cc: Color) -> void:
	var n_avg := na + nb + nc
	var face := (c - a).cross(b - a)
	var v1 := a
	var v2 := b
	var v3 := c
	var n1 := na
	var n2 := nb
	var n3 := nc
	var c1 := ca
	var c2 := cb
	var c3 := cc
	if face.dot(n_avg) < 0.0:
		v2 = c
		v3 = b
		n2 = nc
		n3 = nb
		c2 = cc
		c3 = cb

	if _capture_hi_groups:
		var hst: SurfaceTool = _hi_sts[_active_group]
		hst.set_color(c1)
		hst.set_normal(n1.normalized())
		hst.add_vertex(v1)
		hst.set_color(c2)
		hst.set_normal(n2.normalized())
		hst.add_vertex(v2)
		hst.set_color(c3)
		hst.set_normal(n3.normalized())
		hst.add_vertex(v3)
		return

	_emit_vert(v1, n1, c1)
	_emit_vert(v2, n2, c2)
	_emit_vert(v3, n3, c3)


func _emit_vert(p: Vector3, n: Vector3, col: Color) -> void:
	var c := col
	if _encode_group_in_alpha:
		c.a = (float(_active_group) + 0.5) / 16.0
	_st.set_color(c)
	_st.set_normal(n.normalized())
	_st.add_vertex(p)


func _emit_grid_raw(pts: PackedVector3Array, cols: PackedColorArray, nu: int, nv: int,
		wrap_u: bool, flip_n: bool, tag: String) -> void:
	_active_group = _tag_group(tag)
	var norms := PackedVector3Array()
	norms.resize(nu * nv)
	for j in nv:
		var jm := maxi(j - 1, 0)
		var jp := mini(j + 1, nv - 1)
		for i in nu:
			var im := (i - 1 + nu) % nu if wrap_u else maxi(i - 1, 0)
			var ip := (i + 1) % nu if wrap_u else mini(i + 1, nu - 1)
			var du := pts[j * nu + ip] - pts[j * nu + im]
			var dv := pts[jp * nu + i] - pts[jm * nu + i]
			var n := dv.cross(du)
			if n.length_squared() < 1e-12:
				n = Vector3.UP
			else:
				n = n.normalized()
			if flip_n:
				n = -n
			norms[j * nu + i] = n

	var skip_mid_hood := (_skip_hidden_hood_inner and tag == "hood_inner")
	var u_end := nu if wrap_u else nu - 1
	var tris := 0
	for j in nv - 1:
		var v_mid := (float(j) + 0.5) / float(nv - 1)
		for i in u_end:
			if skip_mid_hood and v_mid > 0.30 and v_mid < 0.82:
				var u_mid := lerpf(-1.0, 1.0, (float(i) + 0.5) / float(nu - 1))
				if absf(u_mid) < 0.78:
					continue
			var i1 := (i + 1) % nu if wrap_u else i + 1
			var i00 := j * nu + i
			var i10 := j * nu + i1
			var i01 := (j + 1) * nu + i
			var i11 := (j + 1) * nu + i1
			_tri(pts[i00], pts[i01], pts[i11], norms[i00], norms[i01], norms[i11],
				cols[i00], cols[i01], cols[i11])
			_tri(pts[i00], pts[i11], pts[i10], norms[i00], norms[i11], norms[i10],
				cols[i00], cols[i11], cols[i10])
			tris += 2
	_stats[tag] = _stats.get(tag, 0) + tris


func _catmull(pts: Array[Vector3], t: float) -> Vector3:
	var n := pts.size()
	var seg_f := clampf(t, 0.0, 0.999999) * float(n - 1)
	var i := int(seg_f)
	var lt := seg_f - float(i)
	var p0 := pts[maxi(i - 1, 0)]
	var p1 := pts[i]
	var p2 := pts[mini(i + 1, n - 1)]
	var p3 := pts[mini(i + 2, n - 1)]
	var t2 := lt * lt
	var t3 := t2 * lt
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * lt
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


# ==============================================================================
# 2. SCULPTED PEDESTAL & SEAT MASONRY
# ==============================================================================

func _build_pedestal() -> void:
	if _low_pedestal_hull:
		_build_lowpoly_pedestal_hull()
		return
	# Core mortar body recessed inside the blocks so joints never show empty gaps
	_add_mortar_core(Vector3(0.0, 0.22, 0.0), Vector3(1.04, 0.20, 1.04), 0.03)
	_add_mortar_core(Vector3(0.0, 1.18, 0.0), Vector3(0.81, 0.78, 0.81), 0.0)
	# Reach y = 2.172 cleanly behind Course 9 vertical brick joints without piercing chipped top corner
	_add_mortar_core(Vector3(0.0, 1.94, 0.0), Vector3(0.815, 0.232, 0.815), 0.0)

	# Course 0: Bottom plinth rim (widest, small weathered stones)
	_stone_course(0.00, 0.17, 1.25, 1.25, 0.005, 8, 0.0, 0.022, false)
	# Course 1: Lower plinth step
	_stone_course(0.17, 0.43, 1.14, 1.12, 0.015, 5, 0.45, 0.026, true)
	# Course 2: Sloped cyma/chamfer molding transitioning into shaft
	_stone_course(0.43, 0.69, 1.065, 0.895, 0.012, 6, 0.18, 0.024, false, true)
	# Courses 3..7: 5 shaft ashlar courses (staggered joints + alternating corner wrap)
	for i in 5:
		var y0 := 0.69 + 0.202 * float(i)
		var y1 := y0 + 0.202
		var n_blk := 5 if (i % 2 == 0) else 4
		var shift := 0.52 if (i % 2 == 1) else 0.12
		_stone_course(y0, y1, 0.885, 0.885, 0.012, n_blk, shift, 0.025, i % 2 == 1)
	# Course 8: Projecting heavy cornice (3 bold blocks per face)
	_stone_course(1.70, 1.98, 0.985, 1.035, 0.014, 3, 0.35, 0.032, false)
	# Course 9: Top platform slab (stepped inward + top floor slabs)
	_stone_course(1.98, PED_TOP, 0.87, 0.865, 0.012, 3, 0.62, 0.028, true)
	_build_top_slab()


func _build_lowpoly_pedestal_hull() -> void:
	# Watertight stepped architectural pedestal hull (~98 tris); brick/mortar relief comes from 2048px bake
	_add_pedestal_tier(0.00, 0.17, 1.250, 1.250, 1.135, -1.0, Color(0.56, 0.54, 0.49))
	_add_pedestal_tier(0.17, 0.43, 1.135, 1.125, 0.990, -1.0, Color(0.61, 0.58, 0.52))
	_add_pedestal_tier(0.43, 0.69, 0.990, 0.895, 0.885, -1.0, Color(0.60, 0.57, 0.51))
	_add_pedestal_tier(0.69, 1.70, 0.885, 0.885, -1.0, -1.0, Color(0.58, 0.55, 0.49))
	_add_pedestal_tier(1.70, 1.98, 1.010, 1.015, 0.870, 0.885, Color(0.62, 0.59, 0.53))
	_add_pedestal_tier(1.98, PED_TOP, 0.870, 0.865, -1.0, -1.0, Color(0.65, 0.62, 0.55))
	# Bottom ground cap (2 tris)
	var bpts := PackedVector3Array([
		Vector3(-1.25, 0.0, -1.25), Vector3(1.25, 0.0, -1.25),
		Vector3(-1.25, 0.0, 1.25), Vector3(1.25, 0.0, 1.25),
	])
	var bcols := PackedColorArray([MORTAR_COL, MORTAR_COL, MORTAR_COL, MORTAR_COL])
	_emit_grid(bpts, bcols, 2, 2, false, true, "pedestal_core")
	_build_top_slab()


func _add_pedestal_tier(y0: float, y1: float, hw0: float, hw1: float,
		top_in: float, bot_in: float, col: Color) -> void:
	# 4 side faces as a single closed ring (8 tris)
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]
	for s in 4:
		var c0: Vector2 = corners[s]
		var c1: Vector2 = corners[s + 1]
		var pts := PackedVector3Array([
			Vector3(c0.x * hw0, y0, c0.y * hw0), Vector3(c1.x * hw0, y0, c1.y * hw0),
			Vector3(c0.x * hw1, y1, c0.y * hw1), Vector3(c1.x * hw1, y1, c1.y * hw1),
		])
		var cols := PackedColorArray([col, col, col, col])
		_emit_grid(pts, cols, 2, 2, false, false, "pedestal_stones")
		if top_in > 0.0:
			var tpts := PackedVector3Array([
				Vector3(c0.x * hw1, y1, c0.y * hw1), Vector3(c1.x * hw1, y1, c1.y * hw1),
				Vector3(c0.x * top_in, y1, c0.y * top_in), Vector3(c1.x * top_in, y1, c1.y * top_in),
			])
			_emit_grid(tpts, cols, 2, 2, false, false, "pedestal_stones")
		if bot_in > 0.0:
			var fpts := PackedVector3Array([
				Vector3(c0.x * bot_in, y0, c0.y * bot_in), Vector3(c1.x * bot_in, y0, c1.y * bot_in),
				Vector3(c0.x * hw0, y0, c0.y * hw0), Vector3(c1.x * hw0, y0, c1.y * hw0),
			])
			_emit_grid(fpts, cols, 2, 2, false, false, "pedestal_stones")


func _add_mortar_core(center: Vector3, half: Vector3, top_inset: float) -> void:
	var n_sub := _mortar_sub
	var cols := PackedColorArray()
	var dirs := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	var ups := [Vector3.UP, Vector3.UP, Vector3.FORWARD, Vector3.BACK, Vector3.UP, Vector3.UP]
	for f in 6:
		var d: Vector3 = dirs[f]
		var u_ax: Vector3 = ups[f]
		var r_ax: Vector3 = d.cross(u_ax).normalized()
		var pts := PackedVector3Array()
		pts.resize(n_sub * n_sub)
		cols.resize(n_sub * n_sub)
		for j in n_sub:
			var v := lerpf(-1.0, 1.0, float(j) / float(n_sub - 1))
			for i in n_sub:
				var u := lerpf(-1.0, 1.0, float(i) / float(n_sub - 1))
				var local := d + r_ax * u + u_ax * v
				var p := center + Vector3(local.x * half.x, local.y * half.y, local.z * half.z)
				if p.y > center.y:
					var t := (p.y - center.y) / maxf(half.y, 0.01)
					p.x *= (1.0 - top_inset * t / maxf(half.x, 0.1))
					p.z *= (1.0 - top_inset * t / maxf(half.z, 0.1))
				p += d * (_rock_noise.get_noise_3dv(p) * 0.012)
				if p.y > 2.11 and p.x > 0.30 and p.z > 0.28:
					p.y = minf(p.y, 2.132)
				pts[j * n_sub + i] = p
				var ao := 0.72
				if p.y > 1.56 and p.y < 1.72:
					ao *= 0.62
				cols[j * n_sub + i] = MORTAR_COL * ao
		_emit_grid(pts, cols, n_sub, n_sub, false, false, "pedestal_core")


func _stone_course(y0: float, y1: float, hw_bot: float, hw_top: float, gap: float,
		n_blocks: int, shift: float, depth_jit: float, wrap_z_corners: bool,
		is_cyma_bevel: bool = false) -> void:
	var cy := (y0 + y1) * 0.5
	var hy := (y1 - y0) * 0.5 - gap * 0.6
	var hw_mid := (hw_bot + hw_top) * 0.5
	var block_d := 0.21
	var avg_w := (hw_mid * 2.0) / float(n_blocks)

	for side in [-1.0, 1.0]:
		for along_x in [true, false]:
			var full_span: bool = (along_x != wrap_z_corners)
			var limit_half := hw_mid if full_span else (hw_mid - block_d)
			if limit_half <= 0.05:
				continue
			var joints: Array[float] = [-limit_half]
			var cur := -limit_half + avg_w * (1.0 - shift * 0.65)
			while cur < limit_half - avg_w * 0.42:
				joints.append(cur + _rng.randf_range(-avg_w * 0.14, avg_w * 0.14))
				cur += avg_w * _rng.randf_range(0.82, 1.18)
			joints.append(limit_half)

			for k in joints.size() - 1:
				var a := joints[k]
				var b := joints[k + 1]
				var w_half := (b - a) * 0.5 - gap
				if w_half < 0.04:
					continue
				var mid := (a + b) * 0.5
				var d_out := block_d * 0.5 + _rng.randf_range(-depth_jit * 0.45, depth_jit * 0.65)
				var off_face := hw_mid - d_out
				var pos := Vector3(mid, cy, side * off_face) if along_x else Vector3(side * off_face, cy, mid)
				var hsz := Vector3(w_half, hy, d_out) if along_x else Vector3(d_out, hy, w_half)
				var taper_amt := (hw_bot - hw_top)
				var taper := Vector2.ZERO
				if is_cyma_bevel:
					taper = Vector2(0.0, side * taper_amt) if along_x else Vector2(side * taper_amt, 0.0)
				elif absf(taper_amt) > 0.005:
					taper = Vector2(0.0, side * taper_amt) if along_x else Vector2(side * taper_amt, 0.0)
				var col := _pick_stone_color(y0, pos)
				_add_sculpted_stone(pos, hsz, taper, is_cyma_bevel, col,
					_stone_sub_x if along_x else _stone_sub_z,
					_stone_sub_y,
					_stone_sub_z if along_x else _stone_sub_x,
					"pedestal_stones")


func _pick_stone_color(y0: float, pos: Vector3) -> Color:
	var r := _rng.randf()
	var base: Color
	if r < 0.18:
		base = Color(0.427, 0.416, 0.396) # Pal.STONE_SPECS[ASHLAR]["cool"]
	elif r < 0.42:
		base = Color(0.541, 0.498, 0.439) # Pal.STONE_SPECS[ASHLAR]["warm"]
	elif r < 0.72:
		base = Color(0.545, 0.518, 0.478) # Pal.STONE_SPECS[CARVED]["base"]
	else:
		base = Color(0.482, 0.459, 0.420) # Pal.STONE_SPECS[ASHLAR]["base"]
	base = base.darkened(_rng.randf_range(0.0, 0.08))
	if y0 > 1.45 and y0 < 1.70:
		base = base.darkened(0.20)
	elif y0 < 0.18:
		base = base.darkened(0.10)
	if absf(pos.x) > 0.9 or absf(pos.z) > 0.9:
		base = base.lerp(Color(0.56, 0.54, 0.48), 0.15)
	return base


func _add_sculpted_stone(center: Vector3, half: Vector3, top_taper: Vector2,
		cyma: bool, base_col: Color, sx: int, sy: int, sz: int, tag: String) -> void:
	var tilt := Basis(Vector3.UP, _rng.randf_range(-0.015, 0.015)) \
		* Basis(Vector3.RIGHT, _rng.randf_range(-0.012, 0.012))
	var seed_off := Vector3(_rng.randf_range(-50, 50), _rng.randf_range(-50, 50), _rng.randf_range(-50, 50))
	var lp_stone := (_stone_sub_x <= 4)
	var bevel_r := 0.004 if lp_stone else minf(0.015, minf(half.x, minf(half.y, half.z)) * 0.22)

	# Build 6 face grids sharing exact corner/edge vertices via parametric cube mapping
	var faces := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK, sz, sy],
		[Vector3.LEFT, Vector3.UP, Vector3.FORWARD, sz, sy],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT, sx, sz],
		[Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT, sx, sz],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT, sx, sy],
		[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT, sx, sy],
	]
	for f in faces:
		var n_dir: Vector3 = f[0]
		if _skip_hidden_brick_inner:
			# Cull inward faces buried inside mortar core
			if absf(n_dir.y) < 0.1 and (center.y < 1.68 or center.y > 1.96):
				var radial_n := center.x * n_dir.x + center.z * n_dir.z
				var radial_len := Vector2(center.x, center.z).length()
				if radial_len > 0.35 and radial_n < -radial_len * 0.55:
					continue
			# Cull hidden brick bottoms (except Course 8 overhanging cornice) and buried shaft tops (Courses 3..7)
			if n_dir.y < -0.9 and (center.y < 1.68 or center.y > 1.96):
				continue
			if n_dir.y > 0.9 and center.y > 0.70 and center.y < 1.68:
				continue
		var v_dir: Vector3 = f[1]
		var u_dir: Vector3 = f[2]
		var nu: int = f[3]
		var nv: int = f[4]
		var pts := PackedVector3Array()
		var cols := PackedColorArray()
		pts.resize(nu * nv)
		cols.resize(nu * nv)

		for j in nv:
			var tv := lerpf(-1.0, 1.0, float(j) / float(nv - 1))
			for i in nu:
				var tu := lerpf(-1.0, 1.0, float(i) / float(nu - 1))
				var q := n_dir + u_dir * tu + v_dir * tv
				# Smooth rounded chamfer profile on box corners/edges
				var clamped := Vector3(
					clampf(q.x * half.x, -half.x + bevel_r, half.x - bevel_r),
					clampf(q.y * half.y, -half.y + bevel_r, half.y - bevel_r),
					clampf(q.z * half.z, -half.z + bevel_r, half.z - bevel_r)
				)
				var raw := Vector3(q.x * half.x, q.y * half.y, q.z * half.z)
				var diff := raw - clamped
				var d_len := diff.length()
				var local := raw
				var out_n := n_dir
				if d_len > 1e-5:
					out_n = diff / d_len
					local = clamped + out_n * bevel_r

				# Cyma/sloped base molding taper on upper half
				var h_t := clampf((local.y / maxf(half.y, 0.01) + 1.0) * 0.5, 0.0, 1.0)
				if cyma:
					var slope := smoothstep(0.28, 1.0, h_t)
					local.x -= top_taper.x * slope * 0.55
					local.z -= top_taper.y * slope * 0.55
				elif top_taper != Vector2.ZERO:
					local.x += top_taper.x * (h_t - 0.5) * 0.45
					local.z += top_taper.y * (h_t - 0.5) * 0.45

				# Rock chisel cleavage + edge chipping displacement
				var np := (local + seed_off) * 2.1
				var rock := _rock_noise.get_noise_3dv(np)
				var chip := _chip_noise.get_noise_3dv(np * 1.4)
				var ridge := 1.0 - absf(rock)
				var edge_w := smoothstep(0.50, 1.0, maxf(absf(tu), absf(tv)))
				var disp := (ridge - 0.45) * 0.026 + rock * 0.014 - edge_w * clampf(chip + 0.30, 0.0, 1.0) * 0.022
				if lp_stone:
					disp = (ridge - 0.45) * 0.006 + rock * 0.004
				local += out_n * disp

				var world_p := center + tilt * local
				pts[j * nu + i] = world_p

				# Stone edge highlight + recessed mortar/crevice AO
				var ao := 1.0 - edge_w * 0.24 - clampf(-rock, 0.0, 1.0) * 0.14
				var col := base_col * ao
				if ridge > 0.72 and edge_w > 0.5:
					col = col.lightened(0.08)
				cols[j * nu + i] = col

		_emit_grid(pts, cols, nu, nv, false, false, tag)


func _build_top_slab() -> void:
	var n := _cap_grid
	var hw := 0.865 if _low_pedestal_hull else 0.855
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	pts.resize(n * n)
	cols.resize(n * n)
	for j in n:
		var tz := lerpf(-1.0, 1.0, float(j) / float(n - 1))
		for i in n:
			var tx := lerpf(-1.0, 1.0, float(i) / float(n - 1))
			var x := tx * hw
			var z := tz * hw
			var y := PED_TOP + _rock_noise.get_noise_3d(x * 3.0, 1.0, z * 3.0) * 0.010
			# Chipped/stepped front-right corner matching top view reference
			var chip_d := maxf(x - 0.42, z - 0.38)
			var corner_r := Vector2(maxf(x - 0.36, 0.0), maxf(z - 0.36, 0.0)).length()
			if corner_r > 0.25 and x > 0.32 and z > 0.30:
				var drop := smoothstep(0.25, 0.52, corner_r) * 0.032
				y -= drop
			# Mortar crack lines across the top platform
			var crack := absf(z - 0.14 + sin(x * 3.2) * 0.04)
			var crack2 := absf(x + 0.22 + cos(z * 2.7) * 0.03)
			var seam := minf(crack, crack2)
			var groove := (1.0 - smoothstep(0.0, 0.025, seam)) * 0.012
			y -= groove
			pts[j * n + i] = Vector3(x, y, z)
			var col := Color(0.68, 0.64, 0.56).darkened(clampf(groove * 18.0, 0.0, 0.35))
			if chip_d > 0.05:
				col = col.darkened(0.10)
			cols[j * n + i] = col
	_emit_grid(pts, cols, n, n, false, false, "pedestal_top")


# ==============================================================================
# 3. DRAPED ROBE / LOWER GARMENT OVER HIDDEN SEAT BENCH (100% COVERED IN CLOTH)
# ==============================================================================

func _build_skirt() -> void:
	var nu := _skirt_u
	var nv := _skirt_v
	var hem_rings := _skirt_hem_rings
	var total_v := nv + hem_rings
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	pts.resize(nu * total_v)
	cols.resize(nu * total_v)

	for j in total_v:
		var v := clampf(float(j) / float(nv - 1), 0.0, 1.0)
		for i in nu:
			var theta := (float(i) / float(nu)) * TAU - PI # -PI..PI, 0 = +Z front
			var fold_data := _skirt_folds(theta, v)
			var disp: float = fold_data.x
			var d_theta: float = fold_data.y
			var crease_ao: float = fold_data.z
			var p := _skirt_base_pos(theta + d_theta, v)

			# Outward radial direction in XZ
			var radial := Vector3(p.x, 0.0, p.z - (-0.20))
			if radial.length_squared() < 1e-6:
				radial = Vector3(sin(theta), 0.0, cos(theta))
			else:
				radial = radial.normalized()

			p += radial * disp
			var foot_arch := _foot_arch_height(theta)
			var arch_h := foot_arch * smoothstep(0.68, 1.0, v)

			# Full 360-degree cloth floor puddle ("ngelampir") curving organically atop pedestal stone (no pointy shark-fin wings!)
			if v > 0.78:
				var hem_w := smoothstep(0.78, 1.0, v)
				var spill_t := pow(hem_w, 1.35)
				var puddle_mask := 1.0 - smoothstep(0.025, 0.095, foot_arch)
				var back_tuck := lerpf(1.0, 0.36, smoothstep(2.05, 2.70, absf(theta)))
				var lobe_mod := 0.78 + 0.22 * sin(theta * 5.0 + 0.4) * cos(theta * 3.0)
				var y_flat := lerpf(PED_TOP + 0.044, PED_TOP + 0.014, pow(hem_w, 0.75))
				p.y = lerpf(p.y, maxf(y_flat, p.y * 0.15 + (PED_TOP + 0.014) * 0.85), spill_t * puddle_mask * 0.85)
				var fold_roll := exp(-pow((v - 0.865) / 0.048, 2.0)) * 0.024
				var buckle := _marble_fold(theta * 14.0 + sin(theta * 5.0) * 0.9 + v * 2.8)
				var apron_out := spill_t * (0.072 * lobe_mod + clampf(buckle, -0.22, 1.0) * 0.032) + fold_roll
				p += radial * (apron_out * back_tuck + disp * 0.30 * hem_w * back_tuck) * puddle_mask
				p.y += (maxf(buckle, 0.0) * 0.020 * hem_w + fold_roll * 0.35) * puddle_mask * back_tuck

			if v > 0.68:
				p.y = maxf(p.y, PED_TOP + 0.013 + arch_h)

			# Soft horizontal rolled edge curving smoothly outward atop stone floor & seating flush over stone seams
			if j >= nv:
				var tc := float(j - (nv - 1)) / float(hem_rings)
				var ang := tc * PI
				var cuff_r := 0.014
				var p_m := (1.0 - smoothstep(0.025, 0.095, foot_arch))
				p += radial * lerpf(sin(ang) * 0.006, sin(ang * 0.75) * cuff_r * 1.15 + tc * 0.010, p_m)
				p.y -= sin(ang * 0.55) * cuff_r * 0.65 + (tc * 0.009 * p_m)
				var floor_base := PED_TOP - 0.006 * p_m + arch_h * 0.92
				p.y = maxf(p.y, floor_base)

			var occ_fold := crease_ao
			if j >= nv:
				occ_fold = maxf(occ_fold, 0.20 * (float(j - (nv - 1)) / float(hem_rings)))

			pts[j * nu + i] = p
			cols[j * nu + i] = _shade_figure_vertex(p, occ_fold, _skirt_env_ao(p, theta, v))

	_emit_grid(pts, cols, nu, total_v, true, false, "skirt")

	# Close underside behind foot arch so low front/upward views see carved stone pocket instead of culled cavity
	var au := maxi(int(round(float(nu) * 0.16)), 7)
	var av := 3
	var a_pts := PackedVector3Array()
	var a_cols := PackedColorArray()
	a_pts.resize(au * av)
	a_cols.resize(au * av)
	for j in av:
		var tv := float(j) / float(av - 1) # 0 = upper arch ceiling, 1 = pedestal floor
		for i in au:
			var th := lerpf(-0.92, 0.42, float(i) / float(au - 1))
			var b_rim := _skirt_base_pos(th, 1.0)
			var arch := _foot_arch_height(th)
			var p_top := Vector3(b_rim.x * 0.86, PED_TOP + 0.012 + arch * 0.95, minf(b_rim.z * 0.78, 0.28))
			var p_bot := Vector3(b_rim.x * 0.82, PED_TOP - 0.006, minf(b_rim.z * 0.66, 0.24))
			var p_arc := p_top.lerp(p_bot, tv)
			a_pts[j * au + i] = p_arc
			a_cols[j * au + i] = _shade_figure_vertex(p_arc, 0.58, 0.62)
	_emit_grid(a_pts, a_cols, au, av, false, true, "skirt")


func _foot_arch_height(theta: float) -> float:
	var d_r := absf(wrapf(theta - (-0.40), -PI, PI))
	var arch_r := 0.135 * exp(-(d_r * d_r) / (0.165 * 0.165))
	var d_l := absf(wrapf(theta - 0.26, -PI, PI))
	var fold_lift := 0.022 * exp(-(d_l * d_l) / (0.14 * 0.14))
	return maxf(arch_r, fold_lift)


func _skirt_base_pos(theta: float, v: float) -> Vector3:
	var sx := sin(theta)
	var cz_dir := cos(theta)
	var a_th := absf(theta)

	# Waist (v=0) joins seamlessly into forward-leaning bodice waist tie (y=3.53, cz=-0.16, rx=0.355, rz=0.245)
	var y_top := 3.53 - 0.018 * maxf(cz_dir, 0.0)
	var y_bot := PED_TOP + 0.012 + _foot_arch_height(theta)
	var y_leg := lerpf(y_top, y_bot, pow(v, 0.94))

	# Seated bench height transition around rear-flanks & back (a_th > 1.15):
	# 0.00 -> 0.35: seated hips & thigh undersides settle flat onto bench (y -> 2.95)
	# 0.35 -> 0.44: compressed horizontal "terduduki" seat crease stepping onto covered bench rim (y -> 2.915)
	# 0.44 -> 1.00: vertical drapery cascading cleanly down covered rectangular bench walls to PED_TOP
	var back_seat_w := smoothstep(0.92, 1.52, a_th)
	var y_bench: float
	if v < 0.35:
		var t_sit := smoothstep(0.0, 1.0, v / 0.35)
		y_bench = lerpf(y_top, 2.95, pow(t_sit, 0.80))
	elif v < 0.44:
		var t_ledge := (v - 0.35) / 0.09
		y_bench = lerpf(2.95, 2.915, smoothstep(0.0, 1.0, t_ledge))
	else:
		var t_drop := (v - 0.44) / 0.56
		y_bench = lerpf(2.915, y_bot, t_drop)
	var y := lerpf(y_leg, y_bench, back_seat_w)

	# Broad, full sculpted thighs & wide monumental A-line skirt (no skinny/cungkring legs or exposed box ears!)
	var flare_hip := smoothstep(0.0, 0.38, v)
	var flare_hem := smoothstep(0.54, 1.0, v) * 0.070
	var rx := lerpf(0.355, 0.495, flare_hip) + flare_hem
	var rz := lerpf(0.245, 0.435, flare_hip) + flare_hem * 0.55
	var center_z := lerpf(-0.16, -0.04, smoothstep(0.0, 0.65, v))

	# Compact seated buttocks resting squarely onto rear bench within cloak width
	var seat_back := smoothstep(0.05, -0.60, cz_dir)
	var hip_sit := seat_back * smoothstep(0.04, 0.30, v) * (1.0 - smoothstep(0.36, 0.52, v))
	rz += hip_sit * 0.025
	center_z -= hip_sit * 0.035

	# Compressed weight crease ("terduduki") right above bench rim at y~2.95
	var sit_crease := exp(-pow((v - 0.345) / 0.055, 2.0)) * back_seat_w
	rx -= sit_crease * 0.018
	rz -= sit_crease * 0.015

	var x := sx * rx
	var z := center_z + cz_dir * rz

	# Concealed rectangular bench ONLY wraps behind the full front/side thighs (a_th = 1.24..1.78) -> ZERO front box ears!
	var bench_step := smoothstep(0.35, 0.46, v) * smoothstep(1.22, 1.78, a_th)
	if bench_step > 0.001:
		var hem_flare := smoothstep(0.80, 1.0, v) * 0.036
		var bx_half := 0.470 + hem_flare
		var bz_half := 0.235 + hem_flare * 0.55
		var bz_cent := -0.310
		var dir_x := sx * bx_half
		var dir_z := cz_dir * bz_half
		var sq_norm := pow(absf(dir_x / bx_half), 3.8) + pow(absf(dir_z / bz_half), 3.8)
		var sq_scale := 1.0 / pow(maxf(sq_norm, 1e-5), 1.0 / 3.8)
		var bench_x := clampf(dir_x * sq_scale, -bx_half, bx_half)
		var bench_z := bz_cent + clampf(dir_z * sq_scale, -bz_half, bz_half)
		var rim_lip := exp(-pow((v - 0.43) / 0.032, 2.0))
		bench_x += signf(bench_x) * 0.007 * rim_lip
		bench_z += signf(bench_z - bz_cent) * 0.007 * rim_lip
		x = lerpf(x, bench_x, bench_step)
		z = lerpf(z, bench_z, bench_step)

	# --- FULL, FORWARD-PROJECTING ASYMMETRIC LEGS ("CONTONG KEDEPAN") ---
	# 1. RIGHT LEG (-X, foreground in RIGHT view, sloped down smoothly toward bare right foot):
	#    Broad full thigh emerging under pillow and sloping down-forward to knee (z~+0.47, y~3.14) -> ankle (z~+0.53)
	var d_rk := wrapf(theta - (-0.42), -PI, PI)
	var rk_w := exp(-(d_rk * d_rk) / (0.40 * 0.40))
	var rk_v := exp(-pow((v - 0.34) / 0.19, 2.0))
	var rk_shin := smoothstep(0.24, 0.56, v) * (1.0 - smoothstep(0.86, 1.0, v))
	var rk_ext := smoothstep(0.08, 0.34, v) * (1.0 - smoothstep(0.88, 1.0, v))
	var d_rth := wrapf(theta - (-0.88), -PI, PI)
	var rth_w := exp(-(d_rth * d_rth) / (0.38 * 0.38)) * exp(-pow((v - 0.28) / 0.16, 2.0))

	# 2. LEFT LEG (+X, foreground in LEFT view, RAISED HIGH KNEE shifted inward near centerline at theta~+0.18, x~+0.10):
	#    Acts as central pillar directly underneath pillow's upward arch (y~3.475, z~+0.44), shin drops vertically down!
	var lk_th := lerpf(0.18, 0.24, smoothstep(0.14, 0.85, v))
	var d_lk := wrapf(theta - lk_th, -PI, PI)
	var lk_w := exp(-(d_lk * d_lk) / (0.36 * 0.36))
	var lk_v := exp(-pow((v - 0.17) / 0.16, 2.0))
	var lk_shin := smoothstep(0.14, 0.48, v) * (1.0 - smoothstep(0.86, 1.0, v))
	# Full sweeping outer left thigh connecting hip (x~+0.48) diagonally inward-upward into centered raised knee (+0.18)
	var d_lth := wrapf(theta - lerpf(0.62, 0.82, smoothstep(0.18, 0.55, v)), -PI, PI)
	var lth_w := exp(-(d_lth * d_lth) / (0.42 * 0.42)) * exp(-pow((v - 0.24) / 0.16, 2.0))

	# Natural drapery valley between centered high left knee (+0.18) and lower right stepping leg (-0.42)
	var d_mid := wrapf(theta - lerpf(-0.15, -0.08, v), -PI, PI)
	var mid_trough := exp(-(d_mid * d_mid) / (0.18 * 0.18)) * smoothstep(0.18, 0.48, v) * (1.0 - smoothstep(0.88, 1.0, v))

	z += rk_w * (0.14 * rk_v + 0.14 * rk_ext + 0.07 * rk_shin)
	y += rk_w * 0.045 * rk_v
	z += rth_w * 0.065
	x -= rth_w * 0.025

	z += lk_w * (0.20 * lk_v + 0.15 * lk_shin)
	y += lk_w * 0.20 * lk_v
	x += lth_w * 0.045
	z += lth_w * 0.095
	y += lth_w * 0.060

	z -= mid_trough * 0.032

	return Vector3(x, y, z)


func _cloth_wave(phi: float) -> float:
	return 0.62 * cos(phi) - 0.26 * cos(2.0 * phi) + 0.06 * cos(3.0 * phi)


func _marble_fold(phi: float) -> float:
	# Rounded plush ridges (+0.50) with razor-crisp deep V-cleft grooves (-1.00) matching chiseled marble reference
	return 0.66 * cos(phi) - 0.22 * cos(2.0 * phi) + 0.09 * cos(3.0 * phi) - 0.03 * cos(4.0 * phi)


func _smooth_channel(d: float, w: float) -> float:
	var x := absf(d) / maxf(w, 0.005)
	if x >= 2.3:
		return 0.0
	return exp(-x * x * 1.6)


func _skirt_folds(theta: float, v: float) -> Vector3:
	var disp := 0.0
	var d_theta := 0.0
	var ao := 0.0

	# Sharp fine vertical gathers bursting down out of waist tie (tali ikat) into hips (v = 0.0..0.16)
	if v < 0.18:
		var wg := (1.0 - smoothstep(0.06, 0.18, v)) * (1.0 - smoothstep(1.8, 2.4, absf(theta)))
		var gw := _marble_fold(theta * 18.0 + sin(theta * 4.0) * 0.4)
		disp += gw * 0.011 * wg
		ao = maxf(ao, pow(clampf(-gw, 0.0, 1.0), 1.5) * 0.50 * wg)

	# 1. Central cascading diagonal & nested J-folds below knees (front centerpiece!)
	var front_w := smoothstep(-1.18, -0.76, theta) * (1.0 - smoothstep(0.78, 1.18, theta))
	if front_w > 0.001 and v > 0.10:
		var fv := smoothstep(0.14, 0.30, v)
		var cap_damp := 1.0 - 0.80 * exp(-pow(wrapf(theta - 0.18, -PI, PI) / 0.22, 2.0) - pow((v - 0.17) / 0.11, 2.0))
		var lcap_damp := 1.0 - 0.76 * exp(-pow(wrapf(theta + 0.42, -PI, PI) / 0.24, 2.0) - pow((v - 0.34) / 0.12, 2.0))
		var knee_mod := minf(cap_damp, lcap_damp)

		# Diagonal catenary folds sweeping from high centered knee (theta=+0.18) across toward lower right foot (-0.38)
		var pinch_bend := 0.14 * exp(-pow((theta - 0.10) / 0.20, 2.0) - pow((v - 0.54) / 0.16, 2.0))
		var phi_diag := (theta + 0.38 * v - 0.15 * sin(v * PI * 0.90) + pinch_bend) * 13.5
		var diag_mask := exp(-pow((theta - (-0.02 - 0.10 * v)) / 0.50, 2.0))
		var dw := _marble_fold(phi_diag)
		var dw_sub := _cloth_wave(phi_diag * 2.0 + 0.6) * 0.18
		disp += (dw + dw_sub) * 0.056 * fv * diag_mask * front_w * knee_mod
		d_theta += sin(phi_diag) * 0.011 * fv * diag_mask * front_w * knee_mod
		ao = maxf(ao, pow(clampf(-dw, 0.0, 1.0), 1.7) * 0.76 * fv * diag_mask * front_w * knee_mod)

		# Secondary nested pinched V-knot pocket flanking outside high knee (+X)
		if theta > 0.08 and theta < 0.85 and v > 0.34:
			var knot_m := exp(-pow((theta - 0.40) / 0.26, 2.0)) * smoothstep(0.34, 0.52, v)
			var phi_k := (theta - 0.20 * (v - 0.52)) * 20.0
			var kw := _marble_fold(phi_k)
			disp += kw * 0.040 * knot_m
			d_theta += sin(phi_k) * 0.009 * knot_m
			ao = maxf(ao, pow(clampf(-kw, 0.0, 1.0), 1.6) * 0.72 * knot_m)

		# Outer fluted columns framing lower legs & arch
		var outer_l := exp(-pow((theta + 0.68) / 0.30, 2.0))
		var outer_r := exp(-pow((theta - 0.70) / 0.30, 2.0))
		var outer_m := maxf(outer_l, outer_r)
		var phi_flute := (theta - signf(theta) * 0.07 * v) * 14.0
		var fw := _marble_fold(phi_flute)
		disp += fw * 0.044 * fv * outer_m * lcap_damp
		d_theta += sin(phi_flute) * 0.009 * fv * outer_m * lcap_damp
		ao = maxf(ao, pow(clampf(-fw, 0.0, 1.0), 1.6) * 0.68 * fv * outer_m * lcap_damp)

	# 2. RIGHT SIDE (-X, camera in RIGHT view, lower stepping leg):
	#    Shallow forward-downward thigh pleats flowing from hip/waist down toward lower knee + broad bench swag
	if theta < -0.58 and theta > -2.42:
		# Upper sloping thigh S-folds along lowered right leg
		if v > 0.04 and v < 0.44:
			var rt_m := exp(-pow((theta + 1.25) / 0.45, 2.0)) * smoothstep(0.04, 0.14, v) * (1.0 - smoothstep(0.32, 0.44, v))
			var phi_rt := (theta * 1.15 + v * 2.05) * 14.5
			var rtw := _marble_fold(phi_rt)
			disp += rtw * 0.022 * rt_m
			d_theta += sin(phi_rt) * 0.006 * rt_m
			ao = maxf(ao, pow(clampf(-rtw, 0.0, 1.0), 1.6) * 0.56 * rt_m)

		# Compressed horizontal seated crease under glute ("terduduki", v~0.35, theta < -1.15)
		if theta < -1.12 and v > 0.26 and v < 0.46:
			var rsit_m := smoothstep(-1.12, -1.45, theta) * (1.0 - smoothstep(-2.15, -2.42, theta))
			var crease_r := exp(-pow((v - 0.35) / 0.032, 2.0))
			var lip_r := exp(-pow((v - 0.42) / 0.030, 2.0))
			disp += (-0.014 * crease_r + 0.012 * lip_r) * rsit_m
			ao = maxf(ao, 0.58 * crease_r * rsit_m)

		# Below seat: sweeping curved diagonal fold from lower right shin (-0.95) back over bench + vertical rear corner column
		if v > 0.42:
			var rb_drop := smoothstep(0.42, 0.52, v)
			var rb_area := exp(-pow((theta + 1.62) / 0.48, 2.0))
			# Soft curved diagonal drape sweeping gently down toward rear bench corner (smooth, zero sharp kink)
			var swag_x := clampf((-theta - 0.95) / 1.05, 0.0, 1.0)
			var swag_win := sin(swag_x * PI)
			var v_swag_r := 0.52 + 0.15 * swag_win
			var d_rs := v - v_swag_r
			var r_rs := _smooth_channel(d_rs, 0.048)
			var v_rs := _smooth_channel(d_rs - 0.052, 0.038)
			var swag_mask := sin(swag_x * PI) * rb_drop * smoothstep(-2.15, -1.75, theta) * smoothstep(-0.85, -1.20, theta)
			disp += (r_rs * 0.015 - v_rs * 0.013) * swag_mask
			ao = maxf(ao, v_rs * 0.50 * swag_mask)
			# Crisp vertical corner & mid bench flutes hanging cleanly straight down
			var col_r := exp(-pow((theta + 2.06) / 0.22, 2.0)) + 0.8 * exp(-pow((theta + 1.50) / 0.24, 2.0))
			var bw_r := _marble_fold((theta + 0.04 * (v - 0.44)) * 18.0)
			disp += bw_r * 0.020 * col_r * rb_drop * rb_area
			d_theta += sin((theta + 0.04 * (v - 0.44)) * 18.0) * 0.005 * col_r * rb_drop * rb_area
			ao = maxf(ao, pow(clampf(-bw_r, 0.0, 1.0), 1.6) * 0.58 * col_r * rb_drop * rb_area)

	# 3. LEFT SIDE (+X, camera in LEFT view, RAISED HIGH KNEE under pillow):
	#    Tight upward-sweeping crescent hammock folds wrapping under raised thigh + sharp vertical bench corner gusset
	if theta > 0.56 and theta < 2.42:
		# Upper lifted thigh hammock folds pulling tightly UPWARD-forward toward raised left knee (v=0.04..0.44)
		if v > 0.04 and v < 0.45:
			var lt_m := exp(-pow((theta - 1.24) / 0.48, 2.0)) * smoothstep(0.04, 0.13, v) * (1.0 - smoothstep(0.32, 0.45, v))
			var phi_lt := (theta * 1.45 - v * 2.75 + 0.22 * sin(v * PI)) * 15.0
			var ltw := _marble_fold(phi_lt)
			disp += ltw * 0.026 * lt_m
			d_theta -= sin(phi_lt) * 0.007 * lt_m
			ao = maxf(ao, pow(clampf(-ltw, 0.0, 1.0), 1.6) * 0.64 * lt_m)

		# Extra crisp horizontal seated compression trough under lifted high thigh / glute ("terduduki", v~0.345)
		if theta > 1.04 and v > 0.25 and v < 0.46:
			var lsit_m := smoothstep(1.04, 1.40, theta) * (1.0 - smoothstep(2.15, 2.42, theta))
			var crease_l := exp(-pow((v - 0.345) / 0.030, 2.0))
			var lip_l := exp(-pow((v - 0.42) / 0.028, 2.0))
			disp += (-0.017 * crease_l + 0.014 * lip_l) * lsit_m
			ao = maxf(ao, 0.66 * crease_l * lsit_m)

		# Below seat: inverted-V peaked bench-corner drapery below lifted thigh + straight vertical bench flutes
		if v > 0.40:
			var lb_drop := smoothstep(0.40, 0.49, v)
			var lb_area := exp(-pow((theta - 1.56) / 0.52, 2.0))
			var corner_pk := exp(-pow((theta - 1.28) / 0.22, 2.0)) * exp(-pow((v - 0.56) / 0.16, 2.0))
			disp += corner_pk * 0.022
			var phi_lv := (absf(theta - 1.32) - 0.26 * (v - 0.44)) * 20.0
			var v_m := exp(-pow((theta - 1.32) / 0.30, 2.0)) * lb_drop
			var lvw := _marble_fold(phi_lv)
			disp += lvw * 0.022 * v_m
			ao = maxf(ao, pow(clampf(-lvw, 0.0, 1.0), 1.6) * 0.64 * v_m)
			var col_l := exp(-pow((theta - 2.05) / 0.24, 2.0)) + 0.75 * exp(-pow((theta - 1.72) / 0.22, 2.0))
			var bw_l := _marble_fold((theta - 0.04 * (v - 0.44)) * 18.0)
			disp += bw_l * 0.022 * col_l * lb_drop * lb_area
			d_theta -= sin((theta - 0.04 * (v - 0.44)) * 18.0) * 0.006 * col_l * lb_drop * lb_area
			ao = maxf(ao, pow(clampf(-bw_l, 0.0, 1.0), 1.6) * 0.64 * col_l * lb_drop * lb_area)

	# 4. BACK PANEL: crisp rectangular left/right corner pillars + recessed/flush gentle U-swags (zero giant round rings!)
	var back_d := absf(wrapf(theta - PI, -PI, PI))
	if back_d < 0.92:
		# Soft seated seat-edge ridge right below cloak hem (y~2.92, v~0.42)
		if v > 0.35 and v < 0.49:
			var shelf_lip := exp(-pow((v - 0.42) / 0.028, 2.0)) * (1.0 - smoothstep(0.68, 0.92, back_d))
			disp += shelf_lip * 0.011
			ao = maxf(ao, 0.42 * exp(-pow((v - 0.455) / 0.022, 2.0)) * (1.0 - smoothstep(0.68, 0.92, back_d)))

		if v > 0.42:
			var b_drop := smoothstep(0.42, 0.50, v)
			# Vertical bench corner columns anchoring left & right back corners (|x| ~ 0.40..0.48)
			var corner_col := exp(-pow((back_d - 0.62) / 0.16, 2.0))
			var cw := _marble_fold((back_d - 0.62) * 20.0)
			disp += (cw * 0.018 + 0.008) * corner_col * b_drop
			ao = maxf(ao, pow(clampf(-cw, 0.0, 1.0), 1.6) * 0.58 * corner_col * b_drop)

			# Subtle carved U-swags hanging naturally between the two rear corners (flush & sculpted, not bulbous!)
			if back_d < 0.66:
				var u_mask := (1.0 - smoothstep(0.46, 0.66, back_d)) * b_drop
				var u_norm := back_d / 0.62
				for k in 2:
					var v_center := 0.56 + 0.18 * float(k) - 0.13 * u_norm * u_norm
					var d_sw := v - v_center
					var r_sw := _smooth_channel(d_sw, 0.040)
					var v_sw := _smooth_channel(d_sw - 0.042, 0.032)
					disp += (r_sw * 0.008 - v_sw * 0.012) * u_mask
					ao = maxf(ao, v_sw * 0.52 * u_mask)
				# Subtle vertical gathers rising up from the floor puddle hem in the back
				if v > 0.72:
					var bh := smoothstep(0.72, 0.92, v) * (1.0 - smoothstep(0.50, 0.66, back_d))
					var bhw := _marble_fold(back_d * 18.0)
					disp += bhw * 0.012 * bh
					ao = maxf(ao, pow(clampf(-bhw, 0.0, 1.0), 1.5) * 0.48 * bh)

	return Vector3(disp, d_theta, clampf(ao, 0.0, 1.0))


func _skirt_env_ao(p: Vector3, _theta: float, v: float) -> float:
	var occ := 0.0
	# Clean soft shadow strictly tucked right underneath pillow bottom contact
	var d_pil := Vector2(p.x / 0.48, (p.z - 0.26) / 0.30).length()
	if p.y > 3.28 and p.y < 3.60 and d_pil < 1.15:
		occ = maxf(occ, 0.44 * smoothstep(3.28, 3.44, p.y) * (1.0 - smoothstep(0.65, 1.15, d_pil)))
	occ = maxf(occ, 0.28 * (1.0 - smoothstep(0.0, 0.14, v)))
	return occ


# ==============================================================================
# 4. UPPER BODICE & WAISTBAND
# ==============================================================================

func _build_bodice() -> void:
	var nu := _bodice_u
	var nv := _bodice_v
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	pts.resize(nu * nv)
	cols.resize(nu * nv)

	# Forward-leaning bloused tunic ("contong kedepan") tightening into waist tie ("tali ikat" at v=0.84, y=3.53)
	for j in nv:
		var v := float(j) / float(nv - 1) # 0 = neck y=4.22, 1 = anchored inside skirt below tie y=3.42
		var y := lerpf(4.22, 3.42, v)
		var neck_taper := smoothstep(0.0, 0.34, v)
		var blouse_swell := 1.0 + 0.16 * exp(-pow((v - 0.56) / 0.21, 2.0))
		var cinch := 1.0 - 0.12 * exp(-pow((v - 0.84) / 0.075, 2.0))
		var rx := lerpf(0.155, 0.355, neck_taper) * blouse_swell * cinch
		var rz := lerpf(0.145, 0.245, neck_taper) * blouse_swell * cinch
		var cz := lerpf(-0.04, -0.16, smoothstep(0.0, 0.86, v))
		var cx := -0.015

		for i in nu:
			var theta := (float(i) / float(nu)) * TAU - PI
			var wave := _marble_fold(theta * 14.0 + sin(theta * 3.0) * 0.45)
			var pleat_w := 0.014 * smoothstep(0.22, 0.72, v) * (1.0 - 0.55 * exp(-pow((v - 0.84) / 0.05, 2.0)))
			var belt_dip := -0.024 * exp(-pow((v - 0.83) / 0.026, 2.0)) + 0.016 * exp(-pow((v - 0.86) / 0.013, 2.0))
			var rad := Vector3(sin(theta), 0.0, cos(theta))
			var p := Vector3(cx + rad.x * rx, y, cz + rad.z * rz) + rad * (wave * pleat_w + belt_dip)
			pts[j * nu + i] = p
			var tie_ao := 0.58 * exp(-pow((absf(v - 0.845) - 0.017) / 0.011, 2.0))
			var ao := maxf(pow(clampf(-wave, 0.0, 1.0), 1.5) * 0.44 * smoothstep(0.22, 0.75, v), tie_ao)
			var env_ao := 0.28 * (1.0 - neck_taper) + 0.22 * clampf(rad.z, 0.0, 1.0) * (1.0 - smoothstep(0.25, 0.85, v))
			cols[j * nu + i] = _shade_figure_vertex(p, ao, env_ao)

	_emit_grid(pts, cols, nu, nv, true, false, "bodice")


# ==============================================================================
# 5. CONTINUOUS HOOD & BACK MANTLE (WITH REAL THICKNESS + RIM)
# ==============================================================================

func _build_hood_mantle() -> void:
	var nu := _hood_u
	var nv := _hood_v
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	var cols_o := PackedColorArray()
	var cols_i := PackedColorArray()
	outer.resize(nu * nv)
	inner.resize(nu * nv)
	cols_o.resize(nu * nv)
	cols_i.resize(nu * nv)

	for j in nv:
		var v := float(j) / float(nv - 1) # 0 = front hood rim, 1 = back bottom hem
		# Gradually soften & re-orient fold displacement across slab landing so corner never self-intersects
		var corner_t := smoothstep(0.78, 0.94, v)
		var drop_t := smoothstep(0.90, 1.00, v)
		for i in nu:
			var u := lerpf(-1.0, 1.0, float(i) / float(nu - 1)) # -1 = right (-X), +1 = left (+X)
			var fold := _hood_folds(u, v)
			var d_u: float = fold.y
			var u_f := clampf(u + d_u, -1.0, 1.0)
			var base := _hood_base_pos(u_f, v)
			var n_approx := _hood_approx_normal(u_f, v)
			var f_disp: float = fold.x

			# Blend outward fold normal smoothly into horizontal/outward slab flow in landing turn (prevents corner swallowtails)
			var n_safe := n_approx.lerp(Vector3(sin(u_f * 0.45) * 0.25, 0.22 * (1.0 - drop_t), -0.96).normalized(), corner_t * 0.78).normalized()
			var amp_corner := lerpf(1.0, 0.48, corner_t * (1.0 - drop_t * 0.45))
			var p_out := base + n_safe * (f_disp * amp_corner)
			if v > 0.72:
				p_out = _fillet_rear_bricks(p_out, 0.040)

			outer[j * nu + i] = p_out
			var env_ao := 0.0
			if v > 0.91:
				env_ao = 0.22 * smoothstep(0.91, 1.0, v)
			cols_o[j * nu + i] = _shade_figure_vertex(p_out, fold.z, env_ao)

	# Enforce gentle row monotonicity in lower cape & slab drop so dv_vec never flips backward/upward
	for j in range(int(float(nv) * 0.64), nv):
		for i in nu:
			var p_prev := outer[(j - 1) * nu + i]
			var p_cur := outer[j * nu + i]
			if p_cur.y > p_prev.y:
				p_cur.y = p_prev.y - 0.0005
			if p_cur.z > p_prev.z and p_cur.z < -0.56:
				p_cur.z = p_prev.z - 0.0003
			outer[j * nu + i] = _fillet_rear_bricks(p_cur, 0.040)

	# Compute hood_inner strictly inward from finished filleted outer mesh so inner never crosses outer or bricks
	for j in nv:
		var v := float(j) / float(nv - 1)
		var j_m := maxi(j - 1, 0)
		var j_p := mini(j + 1, nv - 1)
		for i in nu:
			var i_m := maxi(i - 1, 0)
			var i_p := mini(i + 1, nu - 1)
			var u := lerpf(-1.0, 1.0, float(i) / float(nu - 1))
			var p_out := outer[j * nu + i]
			var du_vec := outer[j * nu + i_p] - outer[j * nu + i_m]
			var dv_vec := outer[j_p * nu + i] - outer[j_m * nu + i]
			var n_approx := _hood_approx_normal(u, v)
			var n_grid := du_vec.cross(dv_vec)
			if n_grid.length_squared() > 1e-10:
				n_grid = n_grid.normalized()
				if n_grid.dot(n_approx) < 0.15:
					n_grid = n_grid.lerp(n_approx, 0.65).normalized()
			else:
				n_grid = n_approx

			var thick := lerpf(0.015, 0.020, sin(v * PI))
			if v > 0.70:
				thick = lerpf(thick, 0.012, smoothstep(0.70, 0.94, v))
			if _skip_hidden_hood_inner:
				var deep_w := smoothstep(0.24, 0.38, v) * (1.0 - smoothstep(0.84, 0.96, v)) * (1.0 - smoothstep(0.74, 0.96, absf(u)))
				thick = lerpf(thick, 0.030, deep_w)
			var p_in := p_out - n_grid * thick
			if v > 0.66:
				p_in = _fillet_rear_bricks(p_in, 0.026)
				# Ensure inner never pokes outside outer after fillet
				if (p_in - p_out).dot(n_grid) > -0.005:
					p_in = p_out - n_grid * 0.006
					p_out = _fillet_rear_bricks(p_in + n_grid * 0.012, 0.040)
					outer[j * nu + i] = p_out
			inner[j * nu + i] = p_in

			if v < 0.24 and absf(u) < 0.55:
				var rim_d := smoothstep(0.0, 0.18, v)
				cols_i[j * nu + i] = _shade_figure_vertex(p_in, 0.52, 0.42 * rim_d + 0.16)
			else:
				cols_i[j * nu + i] = _shade_figure_vertex(p_in, 0.38, 0.40)

	_emit_grid(outer, cols_o, nu, nv, false, true, "hood_outer")
	_emit_grid(inner, cols_i, nu, nv, false, false, "hood_inner")

	# Stitch rounded cloth edge thickness along all 4 shawl borders
	_stitch_border_rim(outer, inner, cols_o, cols_i, nu, nv, -1.0, false, "hood_rim", _hood_rim_rings)


func _fillet_rear_bricks(p: Vector3, radius: float) -> Vector3:
	# C1-continuous quarter-circle stone exclusion shell around Course 9 top-rear corner (-0.862, 2.144)
	var z_c := -0.862
	var y_c := PED_TOP - 0.036
	var dz := p.z - z_c
	var dy := p.y - y_c
	if dz >= 0.0:
		p.y = maxf(p.y, y_c + radius)
	elif dy <= 0.0:
		p.z = minf(p.z, z_c - radius)
	else:
		var v2 := Vector2(dz, dy)
		var l := v2.length()
		if l < radius:
			var d := Vector2(-0.7071, 0.7071) if l < 1e-5 else (v2 / l)
			p.z = z_c + d.x * radius
			p.y = y_c + d.y * radius
	return p


func _hood_approx_normal(u: float, v: float) -> Vector3:
	var eps := 0.014
	var du := _hood_base_pos(minf(u + eps, 1.0), v) - _hood_base_pos(maxf(u - eps, -1.0), v)
	var dv := _hood_base_pos(u, minf(v + eps, 1.0)) - _hood_base_pos(u, maxf(v - eps, 0.0))
	var n := du.cross(dv)
	return n.normalized() if n.length_squared() > 1e-10 else Vector3(0.0, 0.0, -1.0)


func _hood_row(u: float, pts: Array[Vector3]) -> Vector3:
	return _catmull(pts, (u + 1.0) * 0.5)


func _hood_base_pos(u: float, v: float) -> Vector3:
	# Continuous unbroken hood-to-jubah cloak cascading naturally from brow down over shoulders and behind bench.
	# Spine rows are evenly spaced in arc down to stone landing (no non-uniform spline overshoot),
	# then an analytical monotonic overhang tail settles onto the slab and spills organically over irregular hem sections.
	var r0: Array[Vector3] = [
		Vector3(-0.35, 3.74, -0.12), Vector3(-0.31, 4.02, 0.05), Vector3(-0.205, 4.04, 0.23),
		Vector3(-0.185, 4.18, 0.37), Vector3(-0.02, 4.30, 0.475), Vector3(0.165, 4.19, 0.36),
		Vector3(0.205, 4.04, 0.22), Vector3(0.31, 4.02, 0.03), Vector3(0.35, 3.74, -0.12),
	]
	var r_fore: Array[Vector3] = [
		Vector3(-0.39, 3.58, -0.21), Vector3(-0.39, 4.04, -0.03), Vector3(-0.250, 4.34, 0.22),
		Vector3(-0.200, 4.52, 0.355), Vector3(-0.025, 4.60, 0.395), Vector3(0.175, 4.53, 0.345),
		Vector3(0.250, 4.34, 0.21), Vector3(0.39, 4.04, -0.04), Vector3(0.39, 3.58, -0.21),
	]
	var r_crown: Array[Vector3] = [
		Vector3(-0.41, 3.42, -0.30), Vector3(-0.41, 4.04, -0.12), Vector3(-0.275, 4.41, 0.04),
		Vector3(-0.205, 4.65, 0.14), Vector3(-0.035, 4.73, 0.16), Vector3(0.160, 4.65, 0.14),
		Vector3(0.275, 4.41, 0.03), Vector3(0.41, 4.04, -0.13), Vector3(0.41, 3.42, -0.30),
	]
	# Soft concave nape hollow behind skull (eliminates back-of-head bubble in right/left profile views)
	var r_occ: Array[Vector3] = [
		Vector3(-0.425, 3.30, -0.35), Vector3(-0.435, 3.92, -0.20), Vector3(-0.315, 4.24, -0.09),
		Vector3(-0.195, 4.42, -0.055), Vector3(-0.035, 4.47, -0.065), Vector3(0.145, 4.42, -0.055),
		Vector3(0.300, 4.24, -0.09), Vector3(0.435, 3.92, -0.20), Vector3(0.425, 3.30, -0.35),
	]
	var r_cowl: Array[Vector3] = [
		Vector3(-0.420, 3.18, -0.43), Vector3(-0.425, 3.72, -0.355), Vector3(-0.320, 3.96, -0.29),
		Vector3(-0.185, 4.10, -0.255), Vector3(-0.03, 4.14, -0.265), Vector3(0.140, 4.10, -0.255),
		Vector3(0.315, 3.96, -0.29), Vector3(0.425, 3.72, -0.355), Vector3(0.420, 3.18, -0.43),
	]
	# Tuck flank borders smoothly behind arms/bench so front/3-4 angles never show a detached gap, and settle wings onto slab
	var r_mid: Array[Vector3] = [
		Vector3(-0.445, 2.94, -0.475), Vector3(-0.440, 3.34, -0.530), Vector3(-0.320, 3.54, -0.535),
		Vector3(-0.175, 3.60, -0.525), Vector3(-0.015, 3.62, -0.532), Vector3(0.160, 3.60, -0.525),
		Vector3(0.320, 3.54, -0.535), Vector3(0.440, 3.34, -0.530), Vector3(0.445, 2.94, -0.475),
	]
	var r_seat: Array[Vector3] = [
		Vector3(-0.472, 2.66, -0.515), Vector3(-0.475, 2.86, -0.592), Vector3(-0.345, 2.94, -0.618),
		Vector3(-0.185, 2.96, -0.628), Vector3(-0.015, 2.97, -0.632), Vector3(0.170, 2.96, -0.628),
		Vector3(0.345, 2.94, -0.618), Vector3(0.475, 2.86, -0.592), Vector3(0.472, 2.66, -0.515),
	]
	var r_calf: Array[Vector3] = [
		Vector3(-0.482, 2.48, -0.545), Vector3(-0.484, 2.54, -0.668), Vector3(-0.355, 2.56, -0.728),
		Vector3(-0.190, 2.57, -0.755), Vector3(-0.015, 2.58, -0.765), Vector3(0.175, 2.57, -0.755),
		Vector3(0.355, 2.56, -0.728), Vector3(0.484, 2.54, -0.668), Vector3(0.482, 2.48, -0.545),
	]
	var r_slab: Array[Vector3] = [
		Vector3(-0.488, 2.275, -0.562), Vector3(-0.488, 2.285, -0.708), Vector3(-0.365, 2.295, -0.785),
		Vector3(-0.195, 2.300, -0.822), Vector3(-0.015, 2.305, -0.835), Vector3(0.180, 2.300, -0.822),
		Vector3(0.365, 2.295, -0.785), Vector3(0.488, 2.285, -0.708), Vector3(0.488, 2.275, -0.562),
	]
	var r_slab2: Array[Vector3] = [
		Vector3(-0.492, PED_TOP + 0.018, -0.575), Vector3(-0.490, PED_TOP + 0.020, -0.722), Vector3(-0.368, PED_TOP + 0.024, -0.808),
		Vector3(-0.195, PED_TOP + 0.028, -0.855), Vector3(-0.015, PED_TOP + 0.030, -0.866), Vector3(0.180, PED_TOP + 0.028, -0.855),
		Vector3(0.368, PED_TOP + 0.024, -0.808), Vector3(0.490, PED_TOP + 0.020, -0.722), Vector3(0.492, PED_TOP + 0.018, -0.575),
	]
	var slice: Array[Vector3] = [
		_hood_row(u, r0),
		_hood_row(u, r_fore),
		_hood_row(u, r_crown),
		_hood_row(u, r_occ),
		_hood_row(u, r_cowl),
		_hood_row(u, r_mid),
		_hood_row(u, r_seat),
		_hood_row(u, r_calf),
		_hood_row(u, r_slab),
		_hood_row(u, r_slab2),
	]
	var p := _catmull(slice, v)

	if v < 0.12:
		var fw_b := (1.0 - smoothstep(0.0, 0.12, v))
		var brow := fw_b * exp(-(u * u) / (0.24 * 0.24))
		p.y += 0.010 * brow + 0.012 * sin(u * 5.2 + 0.4) * fw_b * (1.0 - absf(u))
		p.z += 0.018 * brow

	# Analytical strictly monotonic floor-puddle & organic asymmetric brick overhang (zero Catmull-Rom reversal!)
	if v > 0.80:
		var t_land := smoothstep(0.80, 0.96, v)
		var t_hang := smoothstep(0.88, 1.00, v)
		var au := absf(u)
		# Asymmetric irregular overhang shape: fuller cascading lobe slightly left (+0.10), softer lip right (-0.28)
		var lobe_main := exp(-pow((u - 0.10) / 0.29, 2.0))
		var lobe_sec := 0.72 * exp(-pow((u + 0.26) / 0.23, 2.0))
		# Scale noise input by ~0.18 because _wear_noise.frequency is already 11.0!
		var noise_hem := _wear_noise.get_noise_2d(u * 0.22 + 1.3, 0.42) * 0.18
		var edge_bias := clampf(maxf(lobe_main, lobe_sec) + noise_hem * (1.0 - smoothstep(0.45, 0.76, au)), 0.0, 1.0)
		var over_w := edge_bias * (1.0 - smoothstep(0.54, 0.78, au))

		# Gently spread onto stone slab first (dz <= 0) while clearing top fillet height cleanly
		var slab_ripple := _marble_fold(u * 5.2 + sin(u * 3.0) * 0.6 + v * 1.1)
		p.x += signf(u) * smoothstep(0.54, 1.0, au) * (0.014 * t_land + maxf(slab_ripple, 0.0) * 0.005 * t_land)
		p.z -= (0.020 + maxf(slab_ripple, 0.0) * 0.008) * t_land * (1.0 - 0.45 * smoothstep(0.70, 1.0, au))
		p.y -= 0.012 * t_land

		# Then hug rear brick closely & curve monotonically downward over rear stone lip (z ~ -0.942, no ducktail)
		p.z -= (0.044 + 0.012 * edge_bias) * pow(t_hang, 0.72) * over_w
		p.y -= (0.036 + 0.070 * edge_bias) * pow(t_hang, 1.75) * over_w

	return p


func _pleat_spine(u: float, v: float, u0: float, u_mid: float, u1: float,
		v0: float, v1: float, width: float, amp: float, asym_l: float, asym_r: float,
		noise_seed: float) -> Vector3:
	if v <= v0 or v >= v1:
		return Vector3.ZERO
	var tv := clampf((v - v0) / maxf(v1 - v0, 0.01), 0.0, 1.0)
	var v_env := smoothstep(0.0, 0.28, tv) * (1.0 - smoothstep(0.74, 1.0, tv))
	# Quadratic Bezier spine curving organically down the cloth + gentle low-frequency cloth meander
	var omt := 1.0 - tv
	var u_curve := omt * omt * u0 + 2.0 * omt * tv * u_mid + tv * tv * u1
	var meander := _wear_noise.get_noise_2d(v * 0.18 + noise_seed, u * 0.10 - noise_seed) * 0.060
	var w_mod := width * (0.85 + 0.25 * _rock_noise.get_noise_2d(v * 0.14 + noise_seed * 0.3, noise_seed * 0.2))
	var d := u - (u_curve + meander)
	var x := d / maxf(w_mod, 0.025)
	if absf(x) > 2.6:
		return Vector3.ZERO
	var crest := exp(-x * x * 1.35)
	var tl := exp(-pow(x + 0.92, 2.0) * 1.9)
	var tr := exp(-pow(x - 0.92, 2.0) * 1.9)
	var disp := (crest - (tl * asym_l + tr * asym_r) * 0.65) * amp * v_env
	var d_u := -x * exp(-x * x * 1.15) * w_mod * 0.13 * v_env
	var ao := maxf(tl * asym_l, tr * asym_r) * 0.60 * v_env
	return Vector3(disp, d_u, ao)


func _hood_folds(u: float, v: float) -> Vector3:
	var disp := 0.0
	var d_u := 0.0
	var ao := 0.0
	var au := absf(u)

	# 1. Sweeping asymmetric cheek & side-hood shawl folds (v = 0.04..0.52)
	var side_hood := exp(-pow((au - 0.36) / 0.18, 2.0)) * smoothstep(0.03, 0.14, v) * (1.0 - smoothstep(0.38, 0.56, v))
	var cheek_w := _cloth_wave((au - 0.22 - 0.22 * v) * 17.0 + u * 1.1)
	disp += cheek_w * 0.014 * side_hood
	ao = maxf(ao, clampf(-cheek_w, 0.0, 1.0) * 0.50 * side_hood)

	# 2. Gentle nape hollow behind head & crooked asymmetric U-cowl swags between shoulders (v = 0.30..0.62)
	var nape_dip := (1.0 - smoothstep(0.18, 0.46, au)) * exp(-pow((v - 0.33) / 0.055, 2.0))
	disp -= 0.012 * nape_dip
	ao = maxf(ao, 0.22 * nape_dip)

	var cowl_span := (1.0 - smoothstep(0.36, 0.76, au)) * smoothstep(0.36, 0.44, v) * (1.0 - smoothstep(0.58, 0.70, v))
	var cowl_warp := _wear_noise.get_noise_2d(u * 0.16 + 0.5, v * 0.14) * 0.018
	for k in 2:
		var u_shift := 0.10 if k == 0 else -0.08
		var skew := 0.045 * u if k == 0 else -0.035 * u
		var vc := (0.45 + 0.095 * float(k)) + skew - 0.105 * pow(u + u_shift, 2.0) + cowl_warp
		var dc := v - vc
		var rim_fold := _smooth_channel(dc + 0.020, 0.026)
		var cleft := _smooth_channel(dc - 0.010, 0.020)
		var sag_fill := _smooth_channel(dc - 0.036, 0.036)
		disp += (rim_fold * 0.014 - cleft * 0.016 + sag_fill * 0.009) * cowl_span
		ao = maxf(ao, cleft * 0.40 * cowl_span)

	# 3. Organic, randomized, diagonally flowing & branching back cloak pleats (ZERO straight vertical flutes!)
	if v > 0.36:
		var pleat_specs := [
			[-0.62, -0.50, -0.66, 0.36, 0.98, 0.115, 0.028, 0.55, 1.00, 1.1],
			[-0.42, -0.04, -0.22, 0.38, 0.80, 0.105, 0.030, 0.95, 0.65, 2.7],
			[ 0.06, -0.22, -0.40, 0.46, 0.99, 0.115, 0.032, 0.85, 0.80, 4.3],
			[ 0.50,  0.08,  0.26, 0.37, 0.97, 0.125, 0.034, 0.90, 0.95, 5.9],
			[ 0.64,  0.50,  0.68, 0.38, 0.98, 0.110, 0.026, 1.00, 0.55, 7.4],
			[-0.50, -0.34, -0.48, 0.58, 0.99, 0.095, 0.025, 0.70, 0.90, 9.2],
			[-0.02,  0.18,  0.04, 0.60, 0.99, 0.100, 0.028, 0.85, 0.75, 11.6],
			[ 0.42,  0.52,  0.40, 0.52, 0.99, 0.095, 0.024, 0.75, 0.85, 13.8],
			[-0.18,  0.08,  0.22, 0.42, 0.74, 0.090, 0.022, 0.65, 0.90, 15.5],
		]
		for ps in pleat_specs:
			var r: Vector3 = _pleat_spine(u, v, ps[0], ps[1], ps[2], ps[3], ps[4], ps[5], ps[6], ps[7], ps[8], ps[9])
			disp += r.x
			d_u += r.y
			ao = maxf(ao, r.z)

		# Subtle sweeping lower tension undulations without harsh dark painted stripes
		var diag1_m := (1.0 - smoothstep(0.45, 0.84, au)) * smoothstep(0.54, 0.64, v) * (1.0 - smoothstep(0.86, 0.96, v))
		var v_d1 := 0.69 + 0.13 * u - 0.05 * (u * u) + _wear_noise.get_noise_2d(u * 0.15 + 0.7, 0.32) * 0.022
		var d_v1 := v - v_d1
		var r1 := _smooth_channel(d_v1, 0.046)
		var g1 := _smooth_channel(d_v1 - 0.044, 0.032)
		disp += (r1 * 0.019 - g1 * 0.012) * diag1_m
		ao = maxf(ao, g1 * 0.34 * diag1_m)

		var diag2_m := (1.0 - smoothstep(0.42, 0.80, au)) * smoothstep(0.64, 0.74, v) * (1.0 - smoothstep(0.92, 0.99, v))
		var v_d2 := 0.82 - 0.12 * u - 0.04 * (u * u) + _wear_noise.get_noise_2d(u * 0.16 - 0.4, 0.85) * 0.020
		var d_v2 := v - v_d2
		var r2 := _smooth_channel(d_v2, 0.042)
		var g2 := _smooth_channel(d_v2 - 0.040, 0.030)
		disp += (r2 * 0.016 - g2 * 0.010) * diag2_m
		ao = maxf(ao, g2 * 0.32 * diag2_m)

		# Broad soft cloth slack undulation (low effective frequency so stone cloth stays carved-smooth, zero fur!)
		var warp_edge := (1.0 - smoothstep(0.68, 0.95, au)) * smoothstep(0.36, 0.50, v)
		var broad_slack := _wear_noise.get_noise_2d(u * 0.22 + v * 0.08, v * 0.24 - u * 0.06)
		disp += broad_slack * 0.009 * warp_edge
		ao = maxf(ao, clampf(-broad_slack, 0.0, 1.0) * 0.20 * warp_edge)

	# Subtle weathered stone pitting on crown (smooth low-scale sampling)
	if v < 0.32 and au < 0.42:
		var pit := _wear_noise.get_noise_2d(u * 0.38, v * 0.38)
		if pit < -0.18:
			disp -= (-pit - 0.18) * 0.005
			ao = maxf(ao, (-pit - 0.18) * 0.40)

	return Vector3(disp, clampf(d_u, -0.16, 0.16), clampf(ao, 0.0, 1.0))


func _stitch_border_rim(outer: PackedVector3Array, inner: PackedVector3Array,
		cols_o: PackedColorArray, cols_i: PackedColorArray, nu: int, nv: int,
		out_sign: float, flip_rim: bool, tag: String, rings: int = 4) -> void:
	# Trace perimeter indices counter-clockwise in (i, j) so rounded lip connects outer & inner cleanly
	var loop_idx: Array[int] = []
	for i in nu:
		loop_idx.append(i) # v = 0
	for j in range(1, nv):
		loop_idx.append(j * nu + (nu - 1)) # u = +1
	for i in range(nu - 2, -1, -1):
		loop_idx.append((nv - 1) * nu + i) # v = 1
	for j in range(nv - 2, 0, -1):
		loop_idx.append(j * nu) # u = -1

	var m := loop_idx.size()
	var r_pts := PackedVector3Array()
	var r_cols := PackedColorArray()
	r_pts.resize(m * rings)
	r_cols.resize(m * rings)

	for k in m:
		var idx := loop_idx[k]
		var po := outer[idx]
		var pi := inner[idx]
		var mid := (po + pi) * 0.5
		var half_t := (po - pi) * 0.5
		var prev_p := outer[loop_idx[(k - 1 + m) % m]]
		var next_p := outer[loop_idx[(k + 1) % m]]
		var tangent := (next_p - prev_p).normalized()
		var out_edge := (half_t.cross(tangent).normalized()) * out_sign
		for r in rings:
			var ang := (float(r) / float(rings - 1)) * PI
			var p := mid + half_t * cos(ang) + out_edge * (half_t.length() * 0.85 * sin(ang))
			r_pts[r * m + k] = p
			r_cols[r * m + k] = cols_o[idx].lerp(cols_i[idx], float(r) / float(rings - 1))

	_emit_grid(r_pts, r_cols, m, rings, true, flip_rim, tag)


# ==============================================================================
# 6. PILLOW (DEFORMED BY ARMS ON TOP & KNEES BELOW, WITH PIPED SEAM)
# ==============================================================================

func _build_pillow() -> void:
	var nu := _pillow_u
	var nv := _pillow_v
	# Plump feather pillow seated flush directly onto centered raised knee (x ~ +0.095 -> u ~ +0.18)
	var center := Vector3(0.01, 3.595, 0.230)
	var tilt := Basis(Vector3.UP, 0.03) * Basis(Vector3.BACK, -0.045) * Basis(Vector3.RIGHT, 0.135)

	var top_pts := PackedVector3Array()
	var bot_pts := PackedVector3Array()
	var top_cols := PackedColorArray()
	var bot_cols := PackedColorArray()
	top_pts.resize(nu * nv)
	bot_pts.resize(nu * nv)
	top_cols.resize(nu * nv)
	bot_cols.resize(nu * nv)

	for j in nv:
		var w := lerpf(-1.0, 1.0, float(j) / float(nv - 1)) # -1 back, +1 front
		for i in nu:
			var u := lerpf(-1.0, 1.0, float(i) / float(nu - 1)) # -1 right (-X), +1 left (+X)
			var u_knee := 0.18 # Exact coaxial alignment with high raised knee peak (x ~ +0.095)
			var pinch_x := 0.86 + 0.14 * pow(absf(w), 1.6)
			var pinch_z := 0.84 + 0.16 * pow(absf(u), 1.5)
			var v_notch := exp(-pow((u - u_knee) / 0.17, 2.0)) * smoothstep(0.38, 1.0, w)
			var x := u * 0.465 * pinch_x
			var wrap_z := -0.042 * (u * u) * smoothstep(-0.3, 0.9, w)
			var z := (w * 0.295 * pinch_z) + wrap_z - v_notch * 0.014

			var env_box := clampf((1.0 - u * u) * (1.0 - w * w), 0.0, 1.0)
			var puff := pow(env_box, 0.27)
			var u_k := u - u_knee

			# Unified bend arch centered strictly above the raised kneecap + natural gravity wing droop to both sides
			var spine_arch := 0.036 * exp(-pow(u_k / 0.30, 2.0)) * smoothstep(-0.35, 0.88, w)
			var grav_l := 0.060 * pow(maxf(-(u - u_knee) - 0.15, 0.0) / 1.03, 1.50)
			var grav_r := 0.086 * pow(maxf((u - u_knee) - 0.12, 0.0) / 0.70, 1.48)
			var corner_sag := 0.014 * pow(absf(u), 1.5) * pow(absf(w), 1.6)
			var spine_y := spine_arch - (grav_l + grav_r + corner_sag)

			# Top keeps cozy wrist/arm cradle height (y~3.775); underside cushions & settles down onto knee (y~3.47)
			var arm_dent := 0.025 * exp(-pow(u / 0.44, 2.0) - pow((w - 0.04) / 0.56, 2.0)) * env_box
			var knee_comp := 1.0 - 0.44 * exp(-pow(u_k / 0.28, 2.0)) * smoothstep(-0.20, 0.85, w)

			# Crisp cloth tension folds radiating smoothly from the knee peak (u_knee)
			var r_rad := Vector2(u_k * 0.82, w - 0.02).length()
			var ang := atan2(w - 0.02, u_k * 0.82)
			var crease := _marble_fold(ang * 8.0 + sin(ang * 3.0) * 0.85) * exp(-pow((r_rad - 0.52) / 0.36, 2.0)) * 0.015 * env_box
			var knee_pinch := (_smooth_channel(u_k - 0.02 + 0.05 * w, 0.075) * 0.020 \
				+ _smooth_channel(u_k + 0.12 + 0.04 * w, 0.080) * 0.017 \
				+ _smooth_channel(u_k - 0.24 - 0.09 * w, 0.090) * 0.015 \
				+ _smooth_channel(u_k + 0.26 + 0.10 * w, 0.090) * 0.015) * smoothstep(-0.15, 0.82, w) * env_box

			var ang_b := atan2(w + 0.15, u_k * 0.72)
			var r_b := Vector2(u_k * 0.72, w + 0.15).length()
			var crease_bot := _marble_fold(ang_b * 8.5 + cos(ang_b * 2.5) * 0.7) * exp(-pow((r_b - 0.56) / 0.38, 2.0)) * 0.014 * env_box

			var edge_d := minf(1.0 - absf(u), 1.0 - absf(w))
			var piping := 0.0055 * exp(-pow((edge_d - 0.012) / 0.013, 2.0)) - 0.0025 * exp(-pow((edge_d - 0.032) / 0.012, 2.0))

			var top_thick := maxf(0.007 + 0.168 * puff - arm_dent + crease + knee_pinch, 0.007)
			var bot_thick := maxf(0.007 + 0.146 * puff * knee_comp + crease_bot, 0.007)

			var y_top := spine_y + top_thick + piping - v_notch * 0.010
			var y_bot := spine_y - bot_thick - piping + v_notch * 0.006

			var pt := center + tilt * Vector3(x, y_top, z)
			var pb := center + tilt * Vector3(x, y_bot, z)
			top_pts[j * nu + i] = pt
			bot_pts[j * nu + i] = pb

			var ao_top := clampf(arm_dent * 6.5 + knee_pinch * 15.0 + pow(clampf(-crease * 22.0, 0.0, 1.0), 1.5) * 0.45, 0.0, 0.54)
			var ao_bot := clampf(0.20 + pow(clampf(-crease_bot * 22.0, 0.0, 1.0), 1.4) * 0.38 + (1.0 - knee_comp) * 0.38, 0.0, 0.60)
			top_cols[j * nu + i] = _shade_figure_vertex(pt, ao_top, 0.0)
			bot_cols[j * nu + i] = _shade_figure_vertex(pb, ao_bot, 0.16)

	_emit_grid(top_pts, top_cols, nu, nv, false, false, "pillow_top")
	_emit_grid(bot_pts, bot_cols, nu, nv, false, true, "pillow_bot")
	_stitch_border_rim(top_pts, bot_pts, top_cols, bot_cols, nu, nv, 1.0, true, "pillow_rim", _pillow_rim_rings)


# ==============================================================================
# 7. FITTED SLEEVES, FULL ANATOMICAL HEAD + NECK
# ==============================================================================

func _build_sleeves_and_arms() -> void:
	# Forward-leaning cuffed sleeves resting elbows snugly into gravity-draped pillow wings
	var r_pts: Array[Vector3] = [
		Vector3(-0.21, 4.09, -0.05),
		Vector3(-0.42, 3.81, 0.04),
		Vector3(-0.43, 3.68, 0.14),
		Vector3(-0.31, 3.79, 0.22),
		Vector3(-0.20, 3.85, 0.26),
	]
	var r_rad := [0.128, 0.130, 0.124, 0.106, 0.072]
	_build_sleeve(r_pts, r_rad, 1.0, "sleeve_right")

	var l_pts: Array[Vector3] = [
		Vector3(0.20, 4.09, -0.05),
		Vector3(0.40, 3.82, 0.05),
		Vector3(0.41, 3.68, 0.15),
		Vector3(0.29, 3.81, 0.22),
		Vector3(0.18, 3.89, 0.24),
	]
	var l_rad := [0.128, 0.130, 0.124, 0.106, 0.072]
	_build_sleeve(l_pts, l_rad, -1.0, "sleeve_left")


func _build_sleeve(ctrl: Array[Vector3], rads: Array, side_sgn: float, tag: String) -> void:
	var nu := _sleeve_u
	var nv := _sleeve_v
	var cuff_rows := _sleeve_cuff_rows
	var total_v := nv + cuff_rows
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	pts.resize(nu * total_v)
	cols.resize(nu * total_v)

	for j in total_v:
		var raw_v := float(j) / float(nv - 1)
		var v := clampf(raw_v, 0.0, 1.0)
		var center := _catmull(ctrl, v)
		var c_next := _catmull(ctrl, minf(v + 0.02, 1.0))
		var c_prev := _catmull(ctrl, maxf(v - 0.02, 0.0))
		var tang := (c_next - c_prev).normalized()
		var ref_up := Vector3.UP if absf(tang.y) < 0.92 else Vector3.FORWARD
		var bin := tang.cross(ref_up).normalized()
		var up := bin.cross(tang).normalized()

		var rf := v * float(rads.size() - 1)
		var ri := mini(int(rf), rads.size() - 2)
		var base_r := lerpf(rads[ri], rads[ri + 1], rf - float(ri))

		var inset := 0.0
		var cavity_ao := 0.0
		if j >= nv:
			var t_c := float(j - (nv - 1)) / float(cuff_rows)
			inset = t_c * 0.032
			base_r *= lerpf(1.0, 0.72, t_c)
			cavity_ao = t_c * 0.45
			center -= tang * inset

		for i in nu:
			var a := (float(i) / float(nu)) * TAU
			var dir := bin * cos(a) + up * sin(a)
			var down_w := clampf(-dir.y, 0.0, 1.0)
			var belly := pow(down_w, 1.4) * 0.044 * sin(v * PI)
			var long_f := _marble_fold(a * 6.0 + v * 3.5) * 0.008 * (1.0 - cavity_ao)
			var elbow_bend := exp(-pow((v - 0.56) / 0.16, 2.0)) * clampf(dir.dot(Vector3(-side_sgn, 0.4, 0.3).normalized()), 0.0, 1.0)
			var elbow_f := _marble_fold(v * 32.0 + a * 1.2) * 0.007 * elbow_bend
			var r := base_r + belly + long_f + elbow_f
			var p := center + dir * r
			if p.y < 3.68 and v > 0.35:
				p.y = lerpf(p.y, 3.68, 0.45)
			pts[j * nu + i] = p
			var f_ao := clampf(-long_f * 45.0, 0.0, 0.36) + clampf(-elbow_f * 40.0, 0.0, 0.38)
			cols[j * nu + i] = _shade_figure_vertex(p, maxf(f_ao, cavity_ao), 0.10 * down_w)

	_emit_grid(pts, cols, nu, total_v, true, false, tag)


func _build_head_and_neck() -> void:
	# Full human-proportioned head & cranium dome filling inside fitted hood (zero halo gap from below!)
	var nu := _head_u
	var nv := _head_v
	var pts := PackedVector3Array()
	var cols := PackedColorArray()
	pts.resize(nu * nv)
	cols.resize(nu * nv)

	var center := Vector3(-0.015, 4.195, 0.220)
	var rot := Basis(Vector3.UP, -0.04) * Basis(Vector3.BACK, 0.14) * Basis(Vector3.RIGHT, 0.45)

	for j in nv:
		var t := float(j) / float(nv - 1) # 0..0.72 = full cranium -> rounded oval chin, 0.72..1.0 = throat -> neck
		for i in nu:
			var th := (float(i) / float(nu)) * TAU
			var p := Vector3.ZERO
			var shadow := 0.0

			if t <= 0.72:
				var phi := lerpf(0.02, PI * 0.86, t / 0.72)
				var sp := sin(phi)
				var cp := cos(phi)
				var cos_th := cos(th)
				var sin_th := sin(th)
				var front_w := clampf(sin_th, 0.0, 1.0)
				var back_w := clampf(-sin_th, 0.0, 1.0)

				var dome_sp := pow(clampf(sp, 0.001, 1.0), 0.72 if cp > 0.0 else 0.96)
				var jaw_taper := lerpf(0.76, 1.04, smoothstep(-0.82, 0.22, cp))
				var rx := 0.158 * jaw_taper * dome_sp
				var ry := (0.265 if cp >= 0.0 else 0.225) * cp
				var rz := lerpf(0.155, 0.195, back_w) * dome_sp

				var cheek := exp(-pow((phi - 1.65) / 0.26, 2.0)) * front_w * pow(absf(cos_th), 0.7) * 0.006
				var local := Vector3(rx * cos_th, ry, rz * sin_th + cheek)
				p = center + rot * local
				shadow = smoothstep(4.06, 4.38, p.y) * 0.36 + (1.0 - smoothstep(0.10, 0.30, p.z)) * 0.22 + 0.08
			else:
				var u_n := (t - 0.72) / 0.28
				var phi_e := PI * 0.86
				var dome_e := pow(sin(phi_e), 0.96)
				var cp_e := cos(phi_e)
				var cos_th := cos(th)
				var sin_th := sin(th)
				var jaw_t := lerpf(0.76, 1.04, smoothstep(-0.82, 0.22, cp_e))
				var p_jaw := center + rot * Vector3(
					0.158 * jaw_t * dome_e * cos_th,
					0.225 * cp_e,
					lerpf(0.155, 0.195, clampf(-sin_th, 0.0, 1.0)) * dome_e * sin_th
				)
				var neck_c := Vector3(-0.015, lerpf(4.00, 3.82, u_n), lerpf(0.18, 0.02, u_n))
				var p_neck := neck_c + Vector3(0.115 * cos_th, 0.0, 0.125 * sin_th)
				p = p_jaw.lerp(p_neck, smoothstep(0.0, 1.0, u_n))
				shadow = 0.40 + u_n * 0.18

			pts[j * nu + i] = p
			cols[j * nu + i] = _shade_figure_vertex(p, 0.0, clampf(shadow, 0.0, 0.62))

	_emit_grid(pts, cols, nu, nv, true, true, "head_and_neck")


# ==============================================================================
# 8. HIGH-RES UNIFIED SDF SURFACE NETS (SEAMLESS ARMS+HANDS & BARE FOOT)
# ==============================================================================


func _build_hands_and_feet() -> void:
	# Lower right forearm + wrist + palm + 4 fingers curving cleanly down-right across top of pillow (ONE seamless SDF!)
	var r_arm_hand := _define_right_arm_and_hand()
	var rh_box := _parts_bounds(r_arm_hand, 0.045)
	_emit_sdf_limb(_eval_parts.bind(r_arm_hand, 0.008), rh_box.position, rh_box.end, _hand_step, "right_arm_and_hand")

	# Upper left forearm + wrist + cupped left hand wrapping over opposite forearm & sleeve cleanly (NEVER clipping right fingers!)
	var l_arm_hand := _define_left_arm_and_hand()
	var lh_box := _parts_bounds(l_arm_hand, 0.045)
	_emit_sdf_limb(_eval_parts.bind(l_arm_hand, 0.008), lh_box.position, lh_box.end, _hand_step, "left_arm_and_hand")

	# Bare right foot (-X, viewer's left): resting flat on top slab, compact sculpted toes
	var rfoot_parts := _define_right_foot()
	var rf_box := _parts_bounds(rfoot_parts, 0.05)
	_emit_sdf_limb(_eval_foot.bind(rfoot_parts, PED_TOP - 0.002), rf_box.position, rf_box.end, _foot_step, "right_foot")


func _define_right_arm_and_hand() -> Array:
	var wrist := Vector3(-0.03, 3.86, 0.295)
	var dir := Vector3(0.76, -0.42, 0.49).normalized()
	var up_hint := Vector3(0.0, 0.86, 0.50)
	var x := dir
	var y := (up_hint - x * up_hint.dot(x)).normalized()
	var z := x.cross(y).normalized()
	var bas := Basis(x, y, z)
	var parts: Array = []
	var body: Array = []

	# Continuous bare forearm from deep inside sleeve cuff (-0.27) seamlessly through wrist into palm
	body.append([Vector3(-0.27, 3.83, 0.24), Vector3(-0.15, 3.86, 0.275), 0.057, 0.052])
	body.append([Vector3(-0.15, 3.86, 0.275), wrist, 0.052, 0.045])

	var z_offs := [-0.045, -0.015, 0.015, 0.045]
	var lengths := [0.106, 0.118, 0.110, 0.090]
	var rads := [0.0165, 0.0170, 0.0160, 0.0145]

	for i in 4:
		var zo: float = z_offs[i]
		var fl: float = lengths[i]
		var r: float = rads[i]
		var knuck := wrist + bas * Vector3(0.088, -0.004 * absf(float(i) - 1.5), zo)
		body.append([wrist + bas * Vector3(0.0, 0.0, zo * 0.42), knuck, 0.036, r * 1.18])
		var finger: Array = []
		var p1 := knuck + bas * Vector3(fl * 0.40, -0.006, zo * 0.06)
		var p2 := knuck + bas * Vector3(fl * 0.72, -0.024, zo * 0.10)
		var p3 := knuck + bas * Vector3(fl * 0.96, -0.050, zo * 0.12)
		finger.append([knuck, p1, r, r * 0.90])
		finger.append([p1, p2, r * 0.90, r * 0.80])
		finger.append([p2, p3, r * 0.80, r * 0.65])
		parts.append(finger)

	var thumb: Array = []
	var t0 := wrist + bas * Vector3(0.01, -0.010, -0.028)
	var t1 := wrist + bas * Vector3(0.058, -0.024, -0.055)
	var t2 := wrist + bas * Vector3(0.095, -0.042, -0.048)
	thumb.append([t0, t1, 0.022, 0.017])
	thumb.append([t1, t2, 0.017, 0.014])
	parts.insert(0, body)
	parts.append(thumb)
	return parts


func _define_left_arm_and_hand() -> Array:
	# Upper forearm crosses OVER right wrist cleanly under chin; left hand wraps comfortably down behind right forearm
	var wrist := Vector3(-0.11, 3.92, 0.245)
	var dir := Vector3(-0.78, -0.54, -0.32).normalized()
	var up_hint := Vector3(0.0, 0.90, 0.44)
	var x := dir
	var y := (up_hint - x * up_hint.dot(x)).normalized()
	var z := -(x.cross(y).normalized())
	var bas := Basis(x, y, z)
	var parts: Array = []
	var body: Array = []

	# Forearm starts deep inside left cuff (+0.25), arches directly above right wrist at (-0.01, 3.945, 0.26), ends seamlessly in left wrist
	body.append([Vector3(0.25, 3.87, 0.22), Vector3(0.11, 3.93, 0.255), 0.057, 0.052])
	body.append([Vector3(0.11, 3.93, 0.255), Vector3(-0.01, 3.945, 0.26), 0.052, 0.047])
	body.append([Vector3(-0.01, 3.945, 0.26), wrist, 0.047, 0.042])

	var z_offs := [-0.042, -0.014, 0.014, 0.042]
	var lengths := [0.095, 0.105, 0.098, 0.080]
	var rads := [0.0155, 0.0160, 0.0150, 0.0135]

	for i in 4:
		var zo: float = z_offs[i]
		var fl: float = lengths[i]
		var r: float = rads[i]
		var knuck := wrist + bas * Vector3(0.078, -0.004 * absf(float(i) - 1.5), zo)
		body.append([wrist + bas * Vector3(0.0, 0.0, zo * 0.42), knuck, 0.035, r * 1.16])
		var finger: Array = []
		var p1 := knuck + bas * Vector3(fl * 0.40, -0.014, zo * 0.05)
		var p2 := knuck + bas * Vector3(fl * 0.72, -0.036, zo * 0.08)
		var p3 := knuck + bas * Vector3(fl * 0.94, -0.062, zo * 0.10)
		finger.append([knuck, p1, r, r * 0.90])
		finger.append([p1, p2, r * 0.90, r * 0.80])
		finger.append([p2, p3, r * 0.80, r * 0.65])
		parts.append(finger)

	var thumb: Array = []
	var t0 := wrist + bas * Vector3(0.01, -0.010, -0.026)
	var t1 := wrist + bas * Vector3(0.052, -0.026, -0.050)
	var t2 := wrist + bas * Vector3(0.086, -0.048, -0.042)
	thumb.append([t0, t1, 0.021, 0.016])
	thumb.append([t1, t2, 0.016, 0.013])
	parts.insert(0, body)
	parts.append(thumb)
	return parts


func _define_right_foot() -> Array:
	# Petite, dainty ("mungil") goddess foot in graceful tiptoe ("jinjit") pose:
	# raised heel lifted neatly under skirt shadow (~30 deg arch), ONLY forefoot ball & 5 petite toes resting on stone
	var pivot := Vector3(-0.21, PED_TOP, 0.58)
	var rot := Basis(Vector3.UP, -0.07)
	var parts: Array = []

	var body: Array = []
	var c := func(v: Vector3) -> Vector3: return pivot + rot * (v - Vector3(-0.21, PED_TOP, 0.58))
	# Elevated ankle + high gracefully arched instep sloping down to ball & toes
	body.append([c.call(Vector3(-0.21, PED_TOP + 0.140, 0.425)), c.call(Vector3(-0.21, PED_TOP + 0.088, 0.505)), 0.044, 0.038])
	body.append([c.call(Vector3(-0.21, PED_TOP + 0.088, 0.505)), c.call(Vector3(-0.21, PED_TOP + 0.042, 0.575)), 0.038, 0.030])
	body.append([c.call(Vector3(-0.21, PED_TOP + 0.042, 0.575)), c.call(Vector3(-0.21, PED_TOP + 0.018, 0.625)), 0.030, 0.022])
	# Raised heel (lifted ~6.5 cm into jinjit pose!) sweeping forward under the curved hollow plantar arch onto grounded forefoot ball
	body.append([c.call(Vector3(-0.21, PED_TOP + 0.068, 0.415)), c.call(Vector3(-0.21, PED_TOP + 0.112, 0.440)), 0.032, 0.036])
	body.append([c.call(Vector3(-0.21, PED_TOP + 0.066, 0.425)), c.call(Vector3(-0.21, PED_TOP + 0.034, 0.525)), 0.030, 0.024])
	# Grounded forefoot ball pad pressing cleanly onto pedestal surface (z = 0.555 .. 0.625)
	body.append([c.call(Vector3(-0.21, PED_TOP + 0.026, 0.555)), c.call(Vector3(-0.21, PED_TOP + 0.015, 0.625)), 0.028, 0.023])
	body.append([c.call(Vector3(-0.20, PED_TOP + 0.024, 0.555)), c.call(Vector3(-0.178, PED_TOP + 0.013, 0.630)), 0.024, 0.019])
	body.append([c.call(Vector3(-0.22, PED_TOP + 0.022, 0.555)), c.call(Vector3(-0.240, PED_TOP + 0.011, 0.610)), 0.022, 0.016])
	parts.append(body)

	# 5 petite compact toes planted comfortably atop stone slab (z ~ 0.62..0.684)
	var toes := [
		[-0.176, 0.013, 0.626, 0.682, 0.0150],
		[-0.196, 0.012, 0.628, 0.680, 0.0122],
		[-0.213, 0.011, 0.623, 0.670, 0.0114],
		[-0.228, 0.010, 0.614, 0.654, 0.0106],
		[-0.242, 0.009, 0.604, 0.636, 0.0096],
	]
	for t in toes:
		var toe: Array = []
		var x: float = t[0]
		var y_base: float = PED_TOP + t[1]
		var z0: float = t[2]
		var z1: float = t[3]
		var r: float = t[4]
		var p0: Vector3 = c.call(Vector3(x, y_base + 0.003, z0))
		var p1: Vector3 = c.call(Vector3(x, y_base - 0.002, lerpf(z0, z1, 0.55)))
		var p2: Vector3 = c.call(Vector3(x, y_base - 0.006, z1))
		toe.append([p0, p1, r, r * 0.80])
		toe.append([p1, p2, r * 0.80, r * 0.62])
		parts.append(toe)
	return parts


func _parts_bounds(parts: Array, pad: float) -> AABB:
	var box := AABB(parts[0][0][0], Vector3.ZERO)
	for list in parts:
		for c in list:
			var r: float = maxf(float(c[2]), float(c[3]))
			var rv := Vector3(r, r, r)
			box = box.expand(c[0] - rv).expand(c[0] + rv)
			box = box.expand(c[1] - rv).expand(c[1] + rv)
	return box.grow(pad)


func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


func _caps(p: Vector3, list: Array, k: float) -> float:
	var d := 9.0
	for c in list:
		var a: Vector3 = c[0]
		var ab: Vector3 = c[1] - a
		var len2 := maxf(ab.length_squared(), 1e-8)
		var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var e := p.distance_to(a + ab * t) - lerpf(c[2], c[3], t)
		d = _smin(d, e, k) if k > 0.0 else minf(d, e)
	return d


func _eval_parts(p: Vector3, parts: Array, k: float) -> float:
	var d := _caps(p, parts[0], 0.018)
	for i in range(1, parts.size()):
		d = _smin(d, _caps(p, parts[i], 0.004), k)
	return d


func _eval_foot(p: Vector3, parts: Array, floor_y: float) -> float:
	var d := _eval_parts(p, parts, 0.005)
	# Flatten sole cleanly against supporting stone surface
	return maxf(d, floor_y - p.y)


func _mesh_sdf(field: Callable, bmin: Vector3, bmax: Vector3, step: float, tag: String) -> void:
	_active_group = _tag_group(tag)
	var size := Vector3i(((bmax - bmin) / step).ceil()) + Vector3i.ONE
	var sx := size.x
	var sxy := size.x * size.y
	var off := PackedInt32Array([0, 1, sx, sx + 1, sxy, sxy + 1, sxy + sx, sxy + sx + 1])
	var val := PackedFloat32Array()
	val.resize(sxy * size.z)
	val.fill(INF)
	var verts := {}
	var norms := {}
	var cols := {}
	var cells: Array[Vector3i] = []

	for bz in range(0, size.z - 1, _sdf_block):
		for by in range(0, size.y - 1, _sdf_block):
			for bx in range(0, size.x - 1, _sdf_block):
				var mid := bmin + (Vector3(bx, by, bz) + Vector3.ONE * _sdf_block * 0.5) * step
				if absf(field.call(mid)) > step * _sdf_block * 1.75:
					continue
				for z in range(bz, mini(bz + _sdf_block, size.z - 1)):
					for y in range(by, mini(by + _sdf_block, size.y - 1)):
						for x in range(bx, mini(bx + _sdf_block, size.x - 1)):
							var id := x + y * sx + z * sxy
							var c: Array[float] = []
							var inside := 0
							for n in 8:
								var vi := id + off[n]
								if val[vi] == INF:
									val[vi] = field.call(bmin + Vector3(x + (n & 1), y + ((n >> 1) & 1), z + (n >> 2)) * step)
								c.append(val[vi])
								if val[vi] < 0.0:
									inside += 1
							if inside == 0 or inside == 8:
								continue
							var sum := Vector3.ZERO
							var count := 0
							for n in 8:
								for bit in [1, 2, 4]:
									if n & bit:
										continue
									var m: int = n | bit
									if (c[n] < 0.0) != (c[m] < 0.0):
										var t := c[n] / (c[n] - c[m])
										sum += Vector3(n & 1, (n >> 1) & 1, n >> 2).lerp(Vector3(m & 1, (m >> 1) & 1, m >> 2), t)
										count += 1
							var p := bmin + (Vector3(x, y, z) + sum / float(count)) * step
							var e := step * 0.45
							var nrm := Vector3(
								field.call(p + Vector3(e, 0, 0)) - field.call(p - Vector3(e, 0, 0)),
								field.call(p + Vector3(0, e, 0)) - field.call(p - Vector3(0, e, 0)),
								field.call(p + Vector3(0, 0, e)) - field.call(p - Vector3(0, 0, e))
							).normalized()
							var far: float = field.call(p + nrm * step * 4.0)
							var occ := clampf(1.0 - far / (step * 4.0), 0.0, 1.0)
							verts[id] = p
							norms[id] = nrm
							cols[id] = _shade_figure_vertex(p, occ, 0.0)
							cells.append(Vector3i(x, y, z))

	var step_id := [1, sx, sxy]
	var tris := 0
	for cell in cells:
		var id := cell.x + cell.y * sx + cell.z * sxy
		for axis in 3:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			if cell[u] == 0 or cell[v] == 0:
				continue
			if (val[id] < 0.0) == (val[id + step_id[axis]] < 0.0):
				continue
			var du: int = step_id[u]
			var dv: int = step_id[v]
			var q := [id, id - du, id - du - dv, id - dv]
			if not (verts.has(q[1]) and verts.has(q[2]) and verts.has(q[3])):
				continue
			for t in [[0, 1, 2], [0, 2, 3]]:
				var a: int = q[t[0]]
				var b: int = q[t[1]]
				var c: int = q[t[2]]
				_tri(verts[a], verts[b], verts[c], norms[a], norms[b], norms[c],
					cols[a], cols[b], cols[c])
				tris += 1
	_stats[tag] = _stats.get(tag, 0) + tris


# ==============================================================================
# 9. STONE SHADING
# ==============================================================================

func _shade_figure_vertex(p: Vector3, fold_ao: float, env_ao: float) -> Color:
	var occ := clampf(fold_ao * 0.72 + env_ao * 0.76, 0.0, 0.78)
	var mot := _wear_noise.get_noise_3dv(p * 0.7) * 0.5 + 0.5
	var col := FIG_STONE.darkened(clampf(mot * 0.07, 0.0, 0.11))
	return col.lerp(FIG_CREASE, occ)

