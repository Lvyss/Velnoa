@tool
extends "StatueBuilder.gd"
# TAHAP 1: mesh ringan + UV + LOD. Jalankan dengan File > Run.
# Butuh builder v4 bernama statue_builder.gd di folder yang sama.

const LOW_BODY := 0.035    # besarkan = triangle makin sedikit
const LOW_FACE := 0.025
const LOW_LIMB := 0.016    # jari & kaki; jangan terlalu besar, jari bisa putus
const UV_TEXEL := 0.005
const TARGET_TRIS := 10000   # total patung + pedestal

var _ped_tris := 0

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var mesh := _build_mesh()
	if mesh == null:
		return
	if ResourceSaver.save(mesh, MESH_PATH) != OK:
		push_error("Gagal simpan mesh")
		return
	mesh.take_over_path(MESH_PATH)
	_save_scene(mesh)
	EditorInterface.get_resource_filesystem().scan()
	var idx: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	print("Mesh selesai, triangle: ", idx.size() / 3, ". Lanjut jalankan statue_bake.gd")

func _build_mesh() -> ArrayMesh:
	_rng.seed = 1337
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_define()
	_ped_tris = 0
	_pedestal()
	var main := _st
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_figure()
	_st.index()
	var fig := _st.commit().surface_get_arrays(0)
	_st = main
	_add_decimated(fig, maxi(TARGET_TRIS - _ped_tris, 2000))
	_st.index()
	var raw := _st.commit()

	if raw.lightmap_unwrap(Transform3D.IDENTITY, UV_TEXEL) != OK:
		push_error("Gagal membuat UV")
		return null
	# lightmap_unwrap mengisi UV2, pindahkan ke UV utama
	var arr := raw.surface_get_arrays(0)
	arr[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV2]
	arr[Mesh.ARRAY_TEX_UV2] = null
	var tmp := ArrayMesh.new()
	tmp.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

	var st := SurfaceTool.new()
	st.create_from(tmp, 0)
	st.generate_tangents()
	var tangented := st.commit()

	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tangented.surface_get_arrays(0))
	importer.generate_lods(60.0, 25.0, [])
	var mesh := importer.get_mesh()
	mesh.surface_set_material(0, _material())  # sementara, diganti saat bake
	return mesh

# pakai surface nets v4, hanya resolusinya yang dikasarkan
func _mesh(field: Callable, bmin: Vector3, bmax: Vector3, step: float) -> void:
	var s := LOW_BODY
	if step == FINE:
		s = LOW_FACE if field.get_method() == &"_face" else LOW_LIMB
	super._mesh(field, bmin, bmax, s)

# alpha 0.5 = tanda "ini batu pedestal" untuk proses bake
func _tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3, col: Color) -> void:
	col.a = 0.5
	_ped_tris += 1
	super._tri(a, b, c, out, col)

# batu jadi kotak polos (12 triangle, bukan 44)
func _stone(c: Vector3, h: Vector3) -> void:
	var col := Color(0.62, 0.59, 0.52).lerp(Color(0.72, 0.64, 0.52), _rng.randf()).darkened(_rng.randf() * 0.18)
	for axis in 3:
		for side in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var m := c + n * h[axis]
			_tri(m - u - v, m + u - v, m + u + v, n, col)
			_tri(m - u - v, m + u + v, m - u + v, n, col)

# ---------------- PENGURANG TRIANGLE (quadric edge collapse) ----------------
func _err(q: PackedFloat64Array, o: int, p: Vector3) -> float:
	var x := p.x
	var y := p.y
	var z := p.z
	return q[o] * x * x + 2.0 * q[o + 1] * x * y + 2.0 * q[o + 2] * x * z + 2.0 * q[o + 3] * x \
		+ q[o + 4] * y * y + 2.0 * q[o + 5] * y * z + 2.0 * q[o + 6] * y \
		+ q[o + 7] * z * z + 2.0 * q[o + 8] * z + q[o + 9]

func _neighbors(v: int, faces: Array, vf: Array) -> Dictionary:
	var out := {}
	for f in vf[v]:
		for w in faces[f]:
			if w != v:
				out[w] = true
	return out

func _flips(v: int, other: int, p: Vector3, pos: Array, faces: Array, vf: Array) -> bool:
	for f in vf[v]:
		var t: Array = faces[f]
		if other in t:
			continue
		var a: Vector3 = pos[t[0]]
		var b: Vector3 = pos[t[1]]
		var c: Vector3 = pos[t[2]]
		var before := (c - a).cross(b - a).normalized()
		if t[0] == v:
			a = p
		elif t[1] == v:
			b = p
		else:
			c = p
		if (c - a).cross(b - a).normalized().dot(before) < 0.3:
			return true
	return false

func _add_decimated(arr: Array, target: int) -> void:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var pos: Array = Array(verts)
	var faces: Array = []
	var vf: Array = []
	for i in pos.size():
		vf.append([])
	var q := PackedFloat64Array()
	q.resize(pos.size() * 10)

	for f in idx.size() / 3:
		var t := [idx[f * 3], idx[f * 3 + 1], idx[f * 3 + 2]]
		faces.append(t)
		var a: Vector3 = pos[t[0]]
		var n := (pos[t[2]] - a).cross(pos[t[1]] - a).normalized() as Vector3
		var pl := [n.x, n.y, n.z, -n.dot(a)]
		for v in t:
			vf[v].append(f)
			var k: int = v * 10
			for r in 4:
				for c in range(r, 4):
					q[k] += pl[r] * pl[c]
					k += 1

	var alive := faces.size()
	var dead := PackedByteArray()
	dead.resize(faces.size())
	var used := PackedInt32Array()
	used.resize(pos.size())
	used.fill(-1)

	for pass_i in 100:
		if alive <= target:
			break
		var limit := 1e-8 * pow(1.3, pass_i)
		for f in faces.size():
			if alive <= target:
				break
			if dead[f]:
				continue
			for e in 3:
				var a: int = faces[f][e]
				var b: int = faces[f][(e + 1) % 3]
				if used[a] == pass_i or used[b] == pass_i:
					continue
				var sum := PackedFloat64Array()
				sum.resize(10)
				for k in 10:
					sum[k] = q[a * 10 + k] + q[b * 10 + k]
				var best: Vector3 = (pos[a] + pos[b]) * 0.5
				var cost := _err(sum, 0, best)
				for cand in [pos[a], pos[b]]:
					var cc := _err(sum, 0, cand)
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
				var na := _neighbors(a, faces, vf)
				var common := 0
				for w in _neighbors(b, faces, vf):
					if na.has(w):
						common += 1
				if common != 2 or _flips(a, b, best, pos, faces, vf) or _flips(b, a, best, pos, faces, vf):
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
				for k in 10:
					q[a * 10 + k] = sum[k]
				used[a] = pass_i
				alive -= 2
				break

	# normal halus baru, lalu masukkan ke mesh utama
	var nrm: Array = []
	nrm.resize(pos.size())
	nrm.fill(Vector3.ZERO)
	for f in faces.size():
		if dead[f]:
			continue
		var t: Array = faces[f]
		var n: Vector3 = (pos[t[2]] - pos[t[0]]).cross(pos[t[1]] - pos[t[0]])
		for v in t:
			nrm[v] += n
	for f in faces.size():
		if dead[f]:
			continue
		for v in faces[f]:
			_st.set_color(cols[v])
			_st.set_normal(nrm[v].normalized())
			_st.add_vertex(pos[v])
