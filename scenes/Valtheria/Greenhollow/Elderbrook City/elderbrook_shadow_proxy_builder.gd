@tool
extends EditorScript
## Generator otomatis 1-Draw-Call Planar Shadow Proxy untuk seluruh Elderbrook City!
## Cara pakai: setiap kali bangunan/tembok Elderbrook diubah atau ditambah,
## buka script ini di Godot Editor -> File -> Run (Ctrl+Shift+X).
## Output:
##   - elderbrook_shadows.res (1 ArrayMesh gabungan, 1 draw call, unshaded + stencil anti-overlap)

const ELDERBROOK_SCENE_PATH := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Elderbrook.tscn"
const SHADOW_MESH_PATH := "res://scenes/Valtheria/Greenhollow/Elderbrook City/elderbrook_shadows.res"
const SHADOW_MAT_PATH := "res://scenes/Valtheria/Greenhollow/Terrain/shadows/planar_shadow_mat.tres"

# Grid penggabungan vertex (0,50 m -> pangkas bevel/subdivisi halus, siluet atap & tembok tetap persis!)
const WELD_STEP_M := 0.50
const MIN_TRI_AREA := 0.045
const SKIP_NODE_NAMES := [
	"GuildFurniture", "Props_Interior", "Props_Kasir", "Props_Senjata",
	"SwordTest", "ArmorTest", "ArmorTest2", "PlanarShadows", "Preview",
]


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var ps := ResourceLoader.load(ELDERBROOK_SCENE_PATH) as PackedScene
	if ps == null:
		push_error("Gagal memuat Elderbrook.tscn")
		return
	var root := ps.instantiate() as Node3D

	var verts := PackedVector3Array()
	var indices := PackedInt32Array()
	var src_tris := 0
	var kept_tris := 0
	var src_meshes := 0

	for grp_name in ["Buildings", "Walls", "StatueLowPoly"]:
		var grp := root.get_node_or_null(grp_name)
		if grp == null:
			print("[ElderbrookShadowProxy] Group tidak ditemukan: ", grp_name)
			continue
		var g_meshes := 0
		var g_src := 0
		var g_kept := 0
		var stack: Array = [grp]
		while stack.size() > 0:
			var n: Node = stack.pop_back()
			if String(n.name) in SKIP_NODE_NAMES:
				continue
			if n != grp and n is Node3D and not (n as Node3D).visible:
				continue
			if n is MeshInstance3D:
				var mi := n as MeshInstance3D
				if mi.mesh != null:
					src_meshes += 1
					g_meshes += 1
					var xform := _compute_local_to_root(mi, root)
					var stats := _append_simplified_mesh(mi.mesh, xform, verts, indices)
					src_tris += stats[0]
					kept_tris += stats[1]
					g_src += stats[0]
					g_kept += stats[1]
			for c in n.get_children():
				stack.append(c)
		print("  Group %-14s: %2d mesh | %6d tris -> %5d proxy tris" % [grp_name, g_meshes, g_src, g_kept])

	var mat := ResourceLoader.load(SHADOW_MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices

	var out_mesh := ArrayMesh.new()
	if indices.size() > 0:
		out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mat != null:
			out_mesh.surface_set_material(0, mat)

	ResourceSaver.save(out_mesh, SHADOW_MESH_PATH, ResourceSaver.FLAG_COMPRESS)
	root.free()

	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").get_resource_filesystem().scan()

	print("[ElderbrookShadowProxy] Selesai (%d ms) | sumber=%d mesh (%d tris) -> 1 draw call (%d tris, %d verts) -> %s" % [
		Time.get_ticks_msec() - t0, src_meshes, src_tris, kept_tris, verts.size(), SHADOW_MESH_PATH
	])


func _compute_local_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _append_simplified_mesh(mesh: Mesh, xform: Transform3D, out_verts: PackedVector3Array, out_indices: PackedInt32Array) -> Array:
	var src_tris := 0
	var kept_tris := 0
	var weld_map := {} # Vector3i -> int (indeks di out_verts)
	var tri_set := {}  # String/dedup segitiga identik setelah weld
	var inv_step := 1.0 / WELD_STEP_M

	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		if arr.size() <= Mesh.ARRAY_VERTEX or arr[Mesh.ARRAY_VERTEX] == null:
			continue
		var v_arr: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx_arr: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if (arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null) else PackedInt32Array()
		var tri_count := (idx_arr.size() / 3) if idx_arr.size() > 0 else (v_arr.size() / 3)
		src_tris += tri_count

		for t in tri_count:
			var i0 := idx_arr[t * 3] if idx_arr.size() > 0 else (t * 3)
			var i1 := idx_arr[t * 3 + 1] if idx_arr.size() > 0 else (t * 3 + 1)
			var i2 := idx_arr[t * 3 + 2] if idx_arr.size() > 0 else (t * 3 + 2)
			var p0 := xform * v_arr[i0]
			var p1 := xform * v_arr[i1]
			var p2 := xform * v_arr[i2]

			# Lewati segitiga lantai datar yang menempel tanah (<0.22 m)
			if p0.y < 0.22 and p1.y < 0.22 and p2.y < 0.22:
				continue
			p0.y = maxf(p0.y, 0.0)
			p1.y = maxf(p1.y, 0.0)
			p2.y = maxf(p2.y, 0.0)

			var k0 := Vector3i(int(round(p0.x * inv_step)), int(round(p0.y * inv_step)), int(round(p0.z * inv_step)))
			var k1 := Vector3i(int(round(p1.x * inv_step)), int(round(p1.y * inv_step)), int(round(p1.z * inv_step)))
			var k2 := Vector3i(int(round(p2.x * inv_step)), int(round(p2.y * inv_step)), int(round(p2.z * inv_step)))
			if k0 == k1 or k1 == k2 or k0 == k2:
				continue

			# Area segitiga pasca-weld -> buang micro-detail < MIN_TRI_AREA
			var w0 := Vector3(k0.x, k0.y, k0.z) * WELD_STEP_M
			var w1 := Vector3(k1.x, k1.y, k1.z) * WELD_STEP_M
			var w2 := Vector3(k2.x, k2.y, k2.z) * WELD_STEP_M
			var area := (w1 - w0).cross(w2 - w0).length() * 0.5
			if area < MIN_TRI_AREA:
				continue

			var vi0: int
			if weld_map.has(k0):
				vi0 = weld_map[k0]
			else:
				vi0 = out_verts.size()
				out_verts.append(w0)
				weld_map[k0] = vi0

			var vi1: int
			if weld_map.has(k1):
				vi1 = weld_map[k1]
			else:
				vi1 = out_verts.size()
				out_verts.append(w1)
				weld_map[k1] = vi1

			var vi2: int
			if weld_map.has(k2):
				vi2 = weld_map[k2]
			else:
				vi2 = out_verts.size()
				out_verts.append(w2)
				weld_map[k2] = vi2

			# Dedup segitiga yang jatuh ke 3 vertex yang sama (urutkan triplet indeks)
			var a := mini(vi0, mini(vi1, vi2))
			var c := maxi(vi0, maxi(vi1, vi2))
			var b := vi0 + vi1 + vi2 - a - c
			var tk := Vector3i(a, b, c)
			if tri_set.has(tk):
				continue
			tri_set[tk] = true

			out_indices.append(vi0)
			out_indices.append(vi1)
			out_indices.append(vi2)
			kept_tris += 1

	return [src_tris, kept_tris]
