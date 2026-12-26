@tool
extends EditorScript
## Elderbrook walls builder v3.4 — mesh .res (UV atlas) + Walls.tscn + test lighting.
## Fix see-through: bottom face batu digambar, backing slab, end cap run,
## coping gap kecil, corner cap pillar/tower.
## WAJIB jalankan walls_atlas_generator.gd dulu.

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Walls/"
const MAT_PATH := OUT_DIR + "walls_atlas_mat.tres"
const MASONRY_MAT_PATH := OUT_DIR + "walls_masonry_mat.tres"
const SCENE_PATH := OUT_DIR + "Walls.tscn"

const ADD_TEST_LIGHTING := false
const OVERWRITE_SCENE := true
const EMBED_MESHES := true
const GAP := 0.028              # celah mortar
const BEVEL := 0.014            # chamfer sudut batu
const BEVEL_K := 0.82           # warna face chamfer

# ================== LAYOUT ==================
const POLY := [
	Vector2(-22, -33), Vector2(22, -33), Vector2(44, -11), Vector2(46, 6),
	Vector2(22, 33), Vector2(-22, 33), Vector2(-46, 6), Vector2(-44, -11),
]
const GATES := [
	{"name": "GateRiver",  "edge": 1, "d": 21.8, "w": 2.5, "kind": "wood",  "h": 3.5},
	{"name": "GateMain",   "edge": 4, "d": 22.0, "w": 6.0, "kind": "tower", "h": 6.0},
	{"name": "GateFarm",   "edge": 5, "d": 19.8, "w": 5.0, "kind": "wood",  "h": 3.8},
	{"name": "GateForest", "edge": 7, "d": 17.1, "w": 3.0, "kind": "wood",  "h": 3.5},
]

# ================== PENAMPANG ==================
const CORE_T := 0.9
const PLINTH_T := 1.4
const PLINTH_H := 0.5
const BODY_TOP := 3.3
const COPING_T := 1.4
const MERLON_H := 0.6
const RUN_END_INSET := 0.7
const PILLAR_SIZE := 1.8
const PILLAR_H := 4.3
const TOWER_W := 10.0
const TOWER_D := 5.0
const TOWER_H := 6.0
const TOWER_OPEN_HALF := 3.0
const TOWER_SPRING_Y := 3.8
const TOWER_RISE := 0.7
const GENERATE_UV2 := false
const LIGHTMAP_TEXEL := 0.25

# ================== ATLAS ==================
const ATLAS_SIZE := 1024.0
const CELL_PX := 256.0
const UV_INSET_PX := 2.0
const UV_MIN := 0.05
const UV_MAX := 0.95
const PHYS_TILE_M := 2.4
const CELLS := {
	"stone": Vector2i(0, 0), "stone_light": Vector2i(1, 0),
	"stone_dark": Vector2i(2, 0), "stone_moss": Vector2i(3, 0),
	"core": Vector2i(0, 1), "wood": Vector2i(1, 1),
	"wood_dark": Vector2i(2, 1), "iron": Vector2i(3, 1),
	"lantern_glass": Vector2i(0, 2),
}
const CELL_REGIONS := {
	"wall_masonry": Rect2(512.0 / 1024.0, 518.0 / 1024.0, 512.0 / 1024.0, 500.0 / 1024.0),
	"wall_plinth": Rect2(0.0 / 1024.0, 774.0 / 1024.0, 512.0 / 1024.0, 244.0 / 1024.0),
}

const _FACES := {
	"pz": [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]],
	"nz": [[1, -1, -1], [-1, -1, -1], [-1, 1, -1], [1, 1, -1]],
	"px": [[1, -1, 1], [1, -1, -1], [1, 1, -1], [1, 1, 1]],
	"nx": [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
	"py": [[-1, 1, 1], [1, 1, 1], [1, 1, -1], [-1, 1, -1]],
	"ny": [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]],
}

var _st: SurfaceTool
var _st_m: SurfaceTool
var _has_m := false
var _rng := RandomNumberGenerator.new()
var _sk := 0.72
var _tris := 0
var _root: Node3D
var _mat: Material
var _mat_masonry: Material
var _mesh_count := 0
var _piece_count := 0


# ================== ENTRY ==================

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	if not ResourceLoader.exists(MAT_PATH):
		push_error("[Walls builder] '%s' TIDAK ADA. Jalankan walls_atlas_generator.gd dulu." % MAT_PATH)
		return
	_mat = load(MAT_PATH)
	_mat_masonry = load(MASONRY_MAT_PATH)
	if _mat == null or _mat_masonry == null:
		push_error("[Walls builder] Gagal load material: %s / %s" % [MAT_PATH, MASONRY_MAT_PATH])
		return

	_root = Node3D.new()
	_root.name = "Walls"
	_tris = 0
	_mesh_count = 0
	_piece_count = 0

	var pillar_mesh := _save_mesh(_build_pillar(), "wall_pillar.res")
	var grp_p := _group("Pillars")
	var n: int = POLY.size()
	for k in n:
		var pk: Vector2 = POLY[k]
		var prev: Vector2 = POLY[(k - 1 + n) % n]
		var nxt: Vector2 = POLY[(k + 1) % n]
		var bis := ((pk - prev).normalized() + (nxt - pk).normalized()).normalized()
		var yaw := atan2(bis.y, -bis.x)
		_add_piece(grp_p, "Pillar_%d" % k, pillar_mesh,
			Transform3D(Basis(Vector3.UP, yaw), Vector3(pk.x, 0.0, pk.y)),
			[[Vector3(0, 2.0, 0), Vector3(PILLAR_SIZE, 4.6, PILLAR_SIZE)]])

	var by_edge := {}
	for g in GATES:
		var e: int = g["edge"]
		if not by_edge.has(e):
			by_edge[e] = []
		by_edge[e].append(g)

	var grp_r := _group("Runs")
	var grp_g := _group("Gates")
	var gate_meshes := {}
	var run_i := 0

	for i in n:
		var a: Vector2 = POLY[i]
		var b: Vector2 = POLY[(i + 1) % n]
		var dir := (b - a).normalized()
		var length := a.distance_to(b)
		var bas := Basis(Vector3.UP, atan2(dir.y, -dir.x))
		var list: Array = by_edge.get(i, [])
		list.sort_custom(func(p, q): return float(p["d"]) < float(q["d"]))

		var segs: Array = []
		var cursor := RUN_END_INSET
		for g in list:
			var gd: float = g["d"]
			var half := TOWER_W * 0.5 if g["kind"] == "tower" else (float(g["w"]) + 0.9) * 0.5
			if gd - half - cursor > 0.5:
				segs.append([cursor, gd - half])
			cursor = gd + half

			var key := "%s_%s" % [g["kind"], g["w"]]
			if not gate_meshes.has(key):
				if g["kind"] == "tower":
					gate_meshes[key] = _save_mesh(_build_tower(), "gate_tower.res")
				else:
					gate_meshes[key] = _save_mesh(
						_build_wood_gate(float(g["w"]), float(g["h"]), 900 + gate_meshes.size()),
						"gate_wood_%s.res" % str(g["w"]).replace(".", "_"))
			var gp := a + dir * gd
			_add_piece(grp_g, g["name"], gate_meshes[key],
				Transform3D(bas, Vector3(gp.x, 0.0, gp.y)), _gate_shapes(g))
		segs.append([cursor, length - RUN_END_INSET])

		for sg in segs:
			var s0: float = sg[0]
			var s1: float = sg[1]
			var seg_len := s1 - s0
			if seg_len <= 0.05:
				continue
			var mid := a + dir * ((s0 + s1) * 0.5)
			var mesh := _save_mesh(_build_run(seg_len, 100 + run_i), "wall_run_%02d.res" % run_i)
			_add_piece(grp_r, "Run_%02d_e%d" % [run_i, i], mesh,
				Transform3D(bas, Vector3(mid.x, 0.0, mid.y)),
				[[Vector3(0, 2.05, 0), Vector3(seg_len, 4.1, 1.2)]])
			run_i += 1

	_add_lantern_lights()
	if ADD_TEST_LIGHTING:
		_add_test_lighting(_root)

	if OVERWRITE_SCENE:
		var ps := PackedScene.new()
		var err := ps.pack(_root)
		if err != OK:
			push_error("[Walls builder] pack gagal: %d" % err)
			_root.free()
			return
		err = ResourceSaver.save(ps, SCENE_PATH)
		if err != OK:
			push_error("[Walls builder] save scene gagal: %d" % err)
			_root.free()
			return
	_root.free()
	_root = null

	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var ei = Engine.get_singleton("EditorInterface")
		ei.call("get_resource_filesystem").call("scan")
		if OVERWRITE_SCENE:
			ei.call("open_scene_from_path", SCENE_PATH)
			ei.call("set_main_screen_editor", "3D")
	print("[Walls builder v4-opt] meshes=%d, pieces=%d, unique_tris=%d, runs=%d" % [_mesh_count, _piece_count, _tris, run_i])


# ================== BUILDERS ==================

func _build_run(L: float, seed_val: int) -> ArrayMesh:
	_begin()
	_rng.seed = seed_val
	var hl := L * 0.5
	var body_t := 1.2
	var hbt := body_t * 0.5
	var hpt := PLINTH_T * 0.5
	var plinth_col := Color(0.74, 0.73, 0.71)

	# 1. Plinth batu gelap (1 quad utuh seamless per sisi + end caps agar 0 bolong!)
	_masonry_quad(Vector3(-hl, 0, hpt), Vector3.RIGHT, Vector3.BACK, L, -0.2, PLINTH_H, 3.4, 3.4, 0.0, plinth_col)
	_masonry_quad(Vector3(hl, 0, -hpt), Vector3.LEFT, Vector3.FORWARD, L, -0.2, PLINTH_H, 3.4, 3.4, 0.0, plinth_col)
	_masonry_quad(Vector3(-hl, 0, -hpt), Vector3.BACK, Vector3.LEFT, PLINTH_T, -0.2, PLINTH_H, 3.4, 3.4, 0.0, plinth_col)
	_masonry_quad(Vector3(hl, 0, hpt), Vector3.FORWARD, Vector3.RIGHT, PLINTH_T, -0.2, PLINTH_H, 3.4, 3.4, 0.0, plinth_col)
	# Tutup atas plinth (ledge kiri & kanan) pakai tekstur batu 1024x1024 seamless (tidak blur!)
	var ledge_w := (PLINTH_T - body_t) * 0.5
	var lu := L / 3.4
	var lv := ledge_w / 3.4
	_quad_uv_m(Vector3(-hl, PLINTH_H, hbt), Vector3(hl, PLINTH_H, hbt), Vector3(hl, PLINTH_H, hpt), Vector3(-hl, PLINTH_H, hpt),
		Vector3(0, PLINTH_H - 1.0, (hbt + hpt) * 0.5), plinth_col,
		Vector2(0.0, 0.0), Vector2(lu, 0.0), Vector2(lu, lv), Vector2(0.0, lv))
	_quad_uv_m(Vector3(hl, PLINTH_H, -hbt), Vector3(-hl, PLINTH_H, -hbt), Vector3(-hl, PLINTH_H, -hpt), Vector3(hl, PLINTH_H, -hpt),
		Vector3(0, PLINTH_H - 1.0, -(hbt + hpt) * 0.5), plinth_col,
		Vector2(0.0, 0.0), Vector2(lu, 0.0), Vector2(lu, lv), Vector2(0.0, lv))

	# 2. Badan dinding utama (1 quad utuh seamless per sisi + Deep Parallax)
	_masonry_quad(Vector3(-hl, 0, hbt), Vector3.RIGHT, Vector3.BACK, L, PLINTH_H, BODY_TOP, 3.4, 3.4, 0.0, Color.WHITE)
	_masonry_quad(Vector3(hl, 0, -hbt), Vector3.LEFT, Vector3.FORWARD, L, PLINTH_H, BODY_TOP, 3.4, 3.4, 0.0, Color.WHITE)
	# End caps kiri & kanan
	_masonry_quad(Vector3(-hl, 0, -hbt), Vector3.BACK, Vector3.LEFT, body_t, PLINTH_H, BODY_TOP, 3.4, 3.4, 0.0, Color.WHITE)
	_masonry_quad(Vector3(hl, 0, hbt), Vector3.FORWARD, Vector3.RIGHT, body_t, PLINTH_H, BODY_TOP, 3.4, 3.4, 0.0, Color.WHITE)

	# 3. Coping cornice atas (1 strip utuh low-poly)
	add_box(Vector3(0, BODY_TOP + 0.1, 0), Vector3(L, 0.2, COPING_T),
		"stone_light", Color.WHITE, Basis.IDENTITY, [], 0.82, "py")

	# 4. Merlons 3D (siluet benteng)
	_crenels(Vector3(0, BODY_TOP + 0.2, 0.45), Basis.IDENTITY, L - 0.2, MERLON_H, 0.06, "stone_light")
	return _finish()


func _build_pillar() -> ArrayMesh:
	_begin()
	_rng.seed = 777
	var plinth_col := Color(0.74, 0.73, 0.71)
	# Pilar dengan sudut chamfer 45 derajat (6 cm) + UV nyambung mulus keliling 4 sisi
	_chamfered_masonry_box(Vector2.ZERO, PILLAR_SIZE, PILLAR_SIZE, -0.2, PLINTH_H, 0.06, 3.4, plinth_col)
	_chamfered_masonry_box(Vector2.ZERO, PILLAR_SIZE, PILLAR_SIZE, PLINTH_H, PILLAR_H, 0.06, 3.4, Color.WHITE)
	# Coping & taper 3D
	add_box(Vector3(0, PILLAR_H + 0.09, 0), Vector3(2.1, 0.18, 2.1),
		"stone_light", Color.WHITE, Basis.IDENTITY, [], 0.82, "py")
	_taper(Vector3(0, PILLAR_H + 0.18, 0), 0.8, 0.12, 0.55, "stone", Color.WHITE)
	return _finish()


func _build_tower() -> ArrayMesh:
	_begin()
	_rng.seed = 3131
	var hw := TOWER_W * 0.5
	var hd := TOWER_D * 0.5
	var oh := TOWER_OPEN_HALF
	var rise := TOWER_RISE
	var r_arch := (oh * oh + rise * rise) / (2.0 * rise)
	var cy := TOWER_SPRING_Y + rise - r_arch
	var pier_w := hw - oh
	var pier_cx := (oh + hw) * 0.5
	var plinth_col := Color(0.74, 0.73, 0.71)

	# Kaki menara kanan & kiri: sudut chamfer 45 derajat + UV selaras global X depan & belakang
	var tile_m := 3.4
	for sgn in [-1.0, 1.0]:
		var cx := float(sgn) * pier_cx
		var u_start := ((cx - pier_w * 0.5 + 0.06) + hw) / tile_m
		_chamfered_masonry_box(Vector2(cx, 0.0), pier_w, TOWER_D, -0.2, PLINTH_H, 0.06, tile_m, plinth_col, u_start, hw)
		_chamfered_masonry_box(Vector2(cx, 0.0), pier_w, TOWER_D, PLINTH_H, TOWER_H, 0.06, tile_m, Color.WHITE, u_start, hw)

	# Spandrel seamless wall_masonry (tepat ketemu di x = ±(oh + 0.06), nol celah & nol z-fighting!)
	var slices := 12
	var sp_half := oh + 0.06
	var step := (sp_half * 2.0) / float(slices)
	var vault_u := 0.0
	for i in slices:
		var x0 := -sp_half + float(i) * step
		var x1 := x0 + step
		var cx0 := clampf(x0, -oh, oh)
		var cx1 := clampf(x1, -oh, oh)
		var y0 := cy + sqrt(maxf(0.0, r_arch * r_arch - cx0 * cx0))
		var y1 := cy + sqrt(maxf(0.0, r_arch * r_arch - cx1 * cx1))
		var xm := (x0 + x1) * 0.5
		var ref := Vector3(xm, (y0 + TOWER_H) * 0.5, 0)
		var u0 := (x0 + hw) / tile_m
		var u1 := (x1 + hw) / tile_m
		var v_top := 1.0 - (TOWER_H - PLINTH_H) / tile_m
		var v_b0 := 1.0 - (y0 - PLINTH_H) / tile_m
		var v_b1 := 1.0 - (y1 - PLINTH_H) / tile_m
		_quad_uv_m(Vector3(x0, y0, hd), Vector3(x1, y1, hd), Vector3(x1, TOWER_H, hd), Vector3(x0, TOWER_H, hd),
			ref, Color.WHITE, Vector2(u0, v_b0), Vector2(u1, v_b1), Vector2(u1, v_top), Vector2(u0, v_top))
		var ub0 := (hw - x0) / tile_m
		var ub1 := (hw - x1) / tile_m
		_quad_uv_m(Vector3(x1, y1, -hd), Vector3(x0, y0, -hd), Vector3(x0, TOWER_H, -hd), Vector3(x1, TOWER_H, -hd),
			ref, Color.WHITE, Vector2(ub1, v_b1), Vector2(ub0, v_b0), Vector2(ub0, v_top), Vector2(ub1, v_top))
		# Vault bawah lengkungan juga pakai tekstur bata 1024x1024 seamless
		var arc_seg := Vector2(cx1 - cx0, y1 - y0).length()
		var vault_u1 := vault_u + arc_seg / tile_m
		_quad_uv_m(Vector3(cx0, y0, -hd), Vector3(cx1, y1, -hd), Vector3(cx1, y1, hd), Vector3(cx0, y0, hd),
			ref, Color(0.76, 0.76, 0.76),
			Vector2(vault_u, 0.0), Vector2(vault_u1, 0.0), Vector2(vault_u1, TOWER_D / tile_m), Vector2(vault_u, TOWER_D / tile_m))
		vault_u = vault_u1

	# 11 batu lengkung (voussoir) 3D di depan & belakang
	var theta_max := asin(oh / r_arch)
	var n_v := 11
	var t := 0.42
	for side in [1.0, -1.0]:
		var sd: float = float(side)
		for i in n_v:
			var th := -theta_max + (float(i) + 0.5) * (2.0 * theta_max / float(n_v))
			var rr := r_arch + t * 0.5
			var pos := Vector3(rr * sin(th), cy + rr * cos(th), sd * (hd - 0.05))
			var right := Vector3(cos(th), -sin(th), 0.0) * sd
			var up := Vector3(sin(th), cos(th), 0.0)
			var arc_w := 2.0 * theta_max * rr / float(n_v) * 0.92
			var k := _rng.randf_range(0.9, 1.1)
			add_box(pos, Vector3(arc_w, t, 0.3), "stone_light", Color(k, k, k),
				Basis(right, up, Vector3(0, 0, sd)), ["nz", "ny"], 0.72, "pz")

	add_box(Vector3(0, TOWER_H + 0.125, 0), Vector3(TOWER_W + 0.2, 0.25, TOWER_D + 0.2),
		"stone_light", Color.WHITE, Basis.IDENTITY, [], 0.82, "py")
	var ty := TOWER_H + 0.25
	_crenels(Vector3(0, ty, hd - 0.05), Basis.IDENTITY, TOWER_W - 0.2, MERLON_H, 0.05, "stone_light")
	_crenels(Vector3(0, ty, -hd + 0.05), Basis(Vector3.UP, PI), TOWER_W - 0.2, MERLON_H, 0.05, "stone_light")
	_crenels(Vector3(hw - 0.05, ty, 0), Basis(Vector3.UP, PI * 0.5), TOWER_D - 1.2, MERLON_H, 0.05, "stone_light")
	_crenels(Vector3(-hw + 0.05, ty, 0), Basis(Vector3.UP, -PI * 0.5), TOWER_D - 1.2, MERLON_H, 0.05, "stone_light")

	for s in [-1.0, 1.0]:
		_lantern(Vector3(float(s) * (oh + 0.45), 3.1, hd))
	return _finish()


func _build_wood_gate(w: float, h: float, seed_val: int) -> ArrayMesh:
	_begin()
	_rng.seed = seed_val
	var px := w * 0.5 + 0.225
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		add_box(Vector3(sf * px, 0.125, 0), Vector3(0.55, 0.65, 0.55), "stone_dark", Color.WHITE, Basis.IDENTITY, ["ny"], 0.8, "pz")
		var k := _rng.randf_range(0.9, 1.1)
		add_box(Vector3(sf * px, (0.45 + h) * 0.5, 0), Vector3(0.45, h - 0.45, 0.45), "wood", Color(k, k, k), Basis.IDENTITY, ["ny"])
		var run := minf(0.9, w * 0.5 - 0.3)
		add_beam(Vector3(sf * w * 0.5, h - 0.36 - 0.9, 0), Vector3(sf * (w * 0.5 - run), h - 0.36, 0),
			0.12, 0.2, Vector3.BACK, "wood", Color(0.9, 0.9, 0.9))
	add_box(Vector3(0, h - 0.18, 0), Vector3(w + 1.4, 0.36, 0.5), "wood", Color(0.95, 0.95, 0.95))
	add_box(Vector3(0, h + 0.04, 0), Vector3(w + 1.6, 0.08, 0.65), "wood_dark", Color.WHITE, Basis.IDENTITY, ["ny"], 0.7, "py")
	return _finish()


# ================== KOMPONEN ==================

func _course_face(origin: Vector3, right: Vector3, normal: Vector3, width: float,
		y0: float, y1: float, course_h: float, depth: float, wmin: float, wmax: float,
		phase: int, cell: String) -> void:
	var bas := Basis(right, Vector3.UP, normal)
	var rows := maxi(1, roundi((y1 - y0) / course_h))
	var rh := (y1 - y0) / float(rows)
	for r in rows:
		var yb := y0 + float(r) * rh
		var u := 0.0
		var first := ((r + phase) % 2 == 1)
		while u < width - 0.01:
			var w := _rng.randf_range(wmin, wmax)
			if first:
				w *= 0.5
				first = false
			if width - (u + w) < wmin * 0.6:
				w = width - u
			_put_stone(origin, right, normal, bas, u, w - GAP, yb, rh - GAP, depth, cell)
			u += w


func _put_stone(origin: Vector3, right: Vector3, normal: Vector3, bas: Basis,
		u: float, w: float, y: float, h: float, depth: float, cell: String) -> void:
	if w < 0.04 or h < 0.04:
		return
	var relief := _rng.randf_range(-0.022, 0.036)
	var c := origin + right * (u + w * 0.5) + Vector3(0, y + h * 0.5, 0) + normal * (relief - depth * 0.5)
	var k := _rng.randf_range(0.88, 1.10)
	var use_cell := cell
	if y < 1.2 and _rng.randf() < (1.2 - y) * 0.22:
		use_cell = "stone_moss"
	elif _rng.randf() < 0.025:
		use_cell = "stone_moss"
	# 10-tri 3D box (skip sisi belakang nz) — hemat 3.5x-4.4x triangle vs chamfered add_stone
	# tapi tetap 100% batu 3D asli keluar-masuk dengan celah mortar & bayangan nyata!
	add_box(c, Vector3(w, h, depth), use_cell, Color(k, k, k), bas, ["nz"], _sk, "pz")


func _crenels(origin: Vector3, bas: Basis, length: float, mh: float, chip: float, cell: String) -> void:
	var pitch := 1.3
	var n := maxi(1, int((length + 0.5) / pitch))
	var total := float(n) * pitch - 0.5
	var x0 := -total * 0.5 + 0.4
	for i in n:
		if i > 0 and i < n - 1 and _rng.randf() < chip:
			continue
		var h := mh * _rng.randf_range(0.92, 1.04)
		if _rng.randf() < 0.05:
			h *= 0.5
		var k := _rng.randf_range(0.9, 1.08)
		var c := origin + bas * Vector3(x0 + float(i) * pitch, h * 0.5, 0)
		add_box(c, Vector3(0.8, h, 0.5), cell, Color(k, k, k), bas, [], 0.78, "pz")


func _lathe_ring(c: Vector3, r0: float, r1: float, y0: float, y1: float, sides: int, cell: String, col := Color.WHITE, cap_top := false, cap_bot := false) -> void:
	var ref := c + Vector3(0, (y0 + y1) * 0.5, 0)
	var top_pts: Array = []
	var bot_pts: Array = []
	for i in sides:
		var a0 := float(i) * TAU / float(sides)
		var a1 := float(i + 1) * TAU / float(sides)
		var p0 := c + Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p1 := c + Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		var p2 := c + Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		var p3 := c + Vector3(cos(a0) * r1, y1, sin(a0) * r1)
		_face([p0, p1, p2, p3], ref, cell, col)
		if cap_top:
			top_pts.append(p3)
		if cap_bot:
			bot_pts.append(p0)
	if cap_top and sides >= 3:
		var ct := c + Vector3(0, y1, 0)
		for i in sides:
			_tri(ct, top_pts[i], top_pts[(i + 1) % sides], ref, cell, col)
	if cap_bot and sides >= 3:
		var cb := c + Vector3(0, y0, 0)
		for i in sides:
			_tri(cb, bot_pts[(i + 1) % sides], bot_pts[i], ref, cell, col)


func _lantern(p: Vector3) -> void:
	var iron_c := Color(0.92, 0.92, 0.94)
	var iron_d := Color(0.75, 0.75, 0.78)
	var sides := 8
	var cz := 0.28
	var c := p + Vector3(0, -0.24, cz) # pusat kaca lentera

	# 1. Plat dinding & kait gantung (wall bracket + hook)
	add_box(p + Vector3(0, 0.14, 0.02), Vector3(0.08, 0.16, 0.04), "iron", iron_d)
	add_beam(p + Vector3(0, 0.16, 0.02), p + Vector3(0, 0.16, cz + 0.02), 0.032, 0.032, Vector3.UP, "iron", iron_c)
	add_beam(p + Vector3(0, 0.16, cz + 0.02), p + Vector3(0, 0.12, cz), 0.028, 0.028, Vector3.RIGHT, "iron", iron_c)

	# 2. Tangki minyak bawah melebar (flared oil tank base)
	_lathe_ring(c, 0.135, 0.110, -0.22, -0.17, sides, "iron", iron_c, false, true)
	_lathe_ring(c, 0.110, 0.088, -0.17, -0.11, sides, "iron", iron_d, true, false)

	# 3. Kaca bulat menggembung menyala (bulging glowing glass globe)
	_lathe_ring(c, 0.072, 0.095, -0.11, -0.02, sides, "lantern_glass", Color.WHITE)
	_lathe_ring(c, 0.095, 0.092, -0.02,  0.05, sides, "lantern_glass", Color.WHITE)
	_lathe_ring(c, 0.092, 0.064,  0.05,  0.11, sides, "lantern_glass", Color.WHITE)

	# 4. Tudung cerobong & kubah atas (flared hood + tiered chimney cap)
	_lathe_ring(c, 0.112, 0.072, 0.11, 0.165, sides, "iron", iron_c, false, true)
	_lathe_ring(c, 0.068, 0.072, 0.165, 0.205, sides, "iron", iron_d)
	_lathe_ring(c, 0.072, 0.036, 0.205, 0.245, sides, "iron", iron_c, true, false)

	# 5. Dua pipa rangka samping (side air-tubes kiri & kanan)
	for s in [-1.0, 1.0]:
		var sx: float = float(s)
		add_beam(c + Vector3(sx * 0.105, -0.15, 0), c + Vector3(sx * 0.125, -0.09, 0), 0.024, 0.024, Vector3.BACK, "iron", iron_c)
		add_beam(c + Vector3(sx * 0.125, -0.09, 0), c + Vector3(sx * 0.118,  0.11, 0), 0.022, 0.022, Vector3.BACK, "iron", iron_c)
		add_beam(c + Vector3(sx * 0.118,  0.11, 0), c + Vector3(sx * 0.075,  0.15, 0), 0.022, 0.022, Vector3.BACK, "iron", iron_c)

	# 6. Kawat silang X pelindung kaca (depan & belakang)
	for sz in [-1.0, 1.0]:
		var zf: float = float(sz) * 0.098
		add_beam(c + Vector3(-0.078, -0.085, zf), c + Vector3( 0.078,  0.065, zf), 0.011, 0.011, Vector3.BACK, "iron", iron_d)
		add_beam(c + Vector3( 0.078, -0.085, zf), c + Vector3(-0.078,  0.065, zf), 0.011, 0.011, Vector3.BACK, "iron", iron_d)

	# 7. Gagang gantung melengkung ke atas (tall bail handle -> kait)
	for s in [-1.0, 1.0]:
		var sx: float = float(s)
		add_beam(c + Vector3(sx * 0.095, 0.14, 0), c + Vector3(sx * 0.090, 0.31, 0), 0.018, 0.018, Vector3.BACK, "iron", iron_c)
		add_beam(c + Vector3(sx * 0.090, 0.31, 0), c + Vector3(sx * 0.045, 0.38, 0), 0.018, 0.018, Vector3.BACK, "iron", iron_c)
	add_beam(c + Vector3(-0.048, 0.38, 0), c + Vector3(0.048, 0.38, 0), 0.018, 0.018, Vector3.BACK, "iron", iron_c)


func _taper(base_c: Vector3, half0: float, half1: float, h: float, cell: String, col: Color) -> void:
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var ref := base_c + Vector3(0, h * 0.5, 0)
	var top: Array = []
	for cv in corners:
		var v: Vector2 = cv
		top.append(base_c + Vector3(v.x * half1, h, v.y * half1))
	for i in 4:
		var v0: Vector2 = corners[i]
		var v1: Vector2 = corners[(i + 1) % 4]
		_face([base_c + Vector3(v0.x * half0, 0, v0.y * half0), base_c + Vector3(v1.x * half0, 0, v1.y * half0),
			top[(i + 1) % 4], top[i]], ref, cell, col)
	_face(top, ref, cell, col)


func _gate_shapes(g: Dictionary) -> Array:
	if g["kind"] == "tower":
		var cx := (TOWER_OPEN_HALF + TOWER_W * 0.5) * 0.5
		return [
			[Vector3(-cx, 2.85, 0), Vector3(TOWER_W * 0.5 - TOWER_OPEN_HALF, 6.3, TOWER_D)],
			[Vector3(cx, 2.85, 0), Vector3(TOWER_W * 0.5 - TOWER_OPEN_HALF, 6.3, TOWER_D)],
			[Vector3(0, (TOWER_SPRING_Y - 0.8 + TOWER_H) * 0.5, 0), Vector3(TOWER_OPEN_HALF * 2.0, TOWER_H - TOWER_SPRING_Y + 0.8, TOWER_D)],
		]
	var w: float = g["w"]
	var h: float = g["h"]
	var px := w * 0.5 + 0.225
	return [
		[Vector3(-px, h * 0.5, 0), Vector3(0.55, h, 0.55)],
		[Vector3(px, h * 0.5, 0), Vector3(0.55, h, 0.55)],
	]


# ================== SCENE HELPERS ==================

func _group(nm: String) -> Node3D:
	var g := Node3D.new()
	g.name = nm
	_root.add_child(g)
	g.owner = _root
	return g


func _add_piece(parent: Node3D, nm: String, mesh: Mesh, xf: Transform3D, shapes: Array) -> void:
	var body := StaticBody3D.new()
	body.name = nm
	body.transform = xf
	parent.add_child(body)
	body.owner = _root
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	body.add_child(mi)
	mi.owner = _root
	var idx := 0
	for s in shapes:
		var cs := CollisionShape3D.new()
		cs.name = "Shape%d" % idx
		idx += 1
		var bx := BoxShape3D.new()
		bx.size = s[1]
		cs.shape = bx
		cs.position = s[0]
		body.add_child(cs)
		cs.owner = _root
	_piece_count += 1


# ================== TEST LIGHTING ==================

func _add_test_lighting(root: Node3D) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.36, 0.47, 0.66)
	sky_mat.sky_horizon_color = Color(0.85, 0.78, 0.66)
	sky_mat.sky_curve = 0.15
	sky_mat.ground_bottom_color = Color(0.23, 0.20, 0.16)
	sky_mat.ground_horizon_color = Color(0.64, 0.57, 0.46)
	sky_mat.sun_angle_max = 25.0
	sky_mat.sun_curve = 0.12

	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.4
	env.ssao_power = 1.5
	env.ssao_detail = 0.5
	env.ssao_horizon = 0.06
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.80, 0.76, 0.68)
	env.fog_light_energy = 0.55
	env.fog_density = 0.004
	env.fog_sky_affect = 0.15
	env.fog_aerial_perspective = 0.3
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	root.add_child(we)
	we.owner = root

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.92, 0.78)
	sun.light_energy = 1.7
	sun.light_specular = 0.5
	sun.light_angular_distance = 0.5
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.5
	sun.shadow_blur = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.20
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_max_distance = 200.0
	sun.directional_shadow_blend_splits = true
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	root.add_child(sun)
	sun.owner = root


func _add_lantern_lights() -> void:
	var g: Node3D = _root.get_node_or_null("Gates/GateMain")
	if g == null:
		return
	for sx in [-1.0, 1.0]:
		var light := OmniLight3D.new()
		light.name = "LanternLight_%s" % ("L" if sx < 0.0 else "R")
		light.position = Vector3(sx * (TOWER_OPEN_HALF + 0.45), 2.98, TOWER_D * 0.5 + 0.30)
		light.light_color = Color(1.0, 0.70, 0.34)
		light.light_energy = 2.5
		light.light_specular = 0.3
		light.distance_fade_enabled = true
		light.distance_fade_begin = 40.0
		light.distance_fade_length = 20.0
		light.omni_range = 8.0
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		g.add_child(light)
		light.owner = _root


func _save_mesh(mesh: ArrayMesh, file: String) -> ArrayMesh:
	if GENERATE_UV2:
		mesh.lightmap_unwrap(Transform3D.IDENTITY, LIGHTMAP_TEXEL)
	mesh.resource_name = file.get_basename()
	for s in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(s)
		_tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	_mesh_count += 1
	if EMBED_MESHES:
		return mesh
	var path := OUT_DIR + file
	var err := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("[Walls builder] save gagal %s: %d" % [file, err])
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh


# ================== GEOMETRI DASAR ==================

func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_st_m = SurfaceTool.new()
	_st_m.begin(Mesh.PRIMITIVE_TRIANGLES)
	_has_m = false


func _finish() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_st.generate_tangents()
	_st.index()
	_st.commit(mesh)
	mesh.surface_set_material(0, _mat)
	if _has_m:
		_st_m.generate_tangents()
		_st_m.index()
		_st_m.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _mat_masonry)
	return mesh


func _masonry_quad(origin: Vector3, right: Vector3, normal: Vector3, width: float,
		y0: float, y1: float, tile_w: float, tile_h: float, u_off := 0.0, col := Color.WHITE) -> void:
	var p0 := origin + Vector3(0, y0, 0)
	var p1 := origin + right * width + Vector3(0, y0, 0)
	var p2 := origin + right * width + Vector3(0, y1, 0)
	var p3 := origin + Vector3(0, y1, 0)
	var ref := (p0 + p2) * 0.5 - normal * 1.0
	var u0 := u_off
	var u1 := u_off + width / tile_w
	var v_bot := 1.0 - (y0 - PLINTH_H) / tile_h
	var v_top := 1.0 - (y1 - PLINTH_H) / tile_h
	_quad_uv_m(p0, p1, p2, p3, ref, col,
		Vector2(u0, v_bot), Vector2(u1, v_bot), Vector2(u1, v_top), Vector2(u0, v_top))


func _chamfered_masonry_box(c2: Vector2, sx: float, sz: float, y0: float, y1: float,
		ch: float, tile_m: float, col: Color, u_start := 0.0, align_back_hw := 0.0) -> void:
	var hx := sx * 0.5
	var hz := sz * 0.5
	var c := minf(ch, minf(hx, hz) * 0.35)
	var ring := [
		Vector2(c2.x - hx + c, c2.y + hz),
		Vector2(c2.x + hx - c, c2.y + hz),
		Vector2(c2.x + hx,     c2.y + hz - c),
		Vector2(c2.x + hx,     c2.y - hz + c),
		Vector2(c2.x + hx - c, c2.y - hz),
		Vector2(c2.x - hx + c, c2.y - hz),
		Vector2(c2.x - hx,     c2.y - hz + c),
		Vector2(c2.x - hx,     c2.y + hz - c),
	]
	var center3 := Vector3(c2.x, (y0 + y1) * 0.5, c2.y)
	var u := u_start
	var v_bot := 1.0 - (y0 - PLINTH_H) / tile_m
	var v_top := 1.0 - (y1 - PLINTH_H) / tile_m
	for i in ring.size():
		var a2: Vector2 = ring[i]
		var b2: Vector2 = ring[(i + 1) % ring.size()]
		var seg := a2.distance_to(b2)
		var ua := u
		var ub := u + seg / tile_m
		if align_back_hw > 0.0 and i == 4:
			ua = (align_back_hw - a2.x) / tile_m
			ub = (align_back_hw - b2.x) / tile_m
		_quad_uv_m(
			Vector3(a2.x, y0, a2.y), Vector3(b2.x, y0, b2.y),
			Vector3(b2.x, y1, b2.y), Vector3(a2.x, y1, a2.y),
			center3, col,
			Vector2(ua, v_bot), Vector2(ub, v_bot), Vector2(ub, v_top), Vector2(ua, v_top))
		u = ub


func _quad_uv_m(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, ref: Vector3,
		col: Color, uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2) -> void:
	var pts := [a, b, cc, d]
	var uvs := [uva, uvb, uvc, uvd]
	var nrm := (b - a).cross(d - a)
	if nrm.length_squared() < 1e-10:
		return
	var center := (a + b + cc + d) * 0.25
	if nrm.dot(center - ref) < 0.0:
		pts = [a, d, cc, b]
		uvs = [uva, uvd, uvc, uvb]
		nrm = -nrm
	nrm = nrm.normalized()
	_has_m = true
	for i in [0, 2, 1, 0, 3, 2]:
		_st_m.set_normal(nrm)
		_st_m.set_color(col)
		_st_m.set_uv(uvs[i])
		_st_m.add_vertex(pts[i])


func _masonry_strip(origin: Vector3, right: Vector3, normal: Vector3, width: float,
		y0: float, y1: float, cell: String, tile_w: float, tile_h: float, col := Color.WHITE) -> void:
	var h_tot := y1 - y0
	var ny := maxi(1, int(ceil(h_tot / tile_h)))
	var dy := h_tot / float(ny)
	for iy in ny:
		var ya := y0 + float(iy) * dy
		var yb := ya + dy
		var v_span := clampf(dy / tile_h, 0.05, 1.0)
		var v_bot := 1.0
		var v_top := 1.0 - v_span
		if iy > 0:
			v_top = 0.0
			v_bot = v_span
		var ua := 0.0
		while ua < width - 0.001:
			var ub := minf(ua + tile_w, width)
			var u_span := clampf((ub - ua) / tile_w, 0.02, 1.0)
			var p0 := origin + right * ua + Vector3(0, ya, 0)
			var p1 := origin + right * ub + Vector3(0, ya, 0)
			var p2 := origin + right * ub + Vector3(0, yb, 0)
			var p3 := origin + right * ua + Vector3(0, yb, 0)
			var ref := (p0 + p2) * 0.5 - normal * 1.0
			_quad_uv(p0, p1, p2, p3, ref, cell, col,
				Vector2(0.0, v_bot), Vector2(u_span, v_bot), Vector2(u_span, v_top), Vector2(0.0, v_top))
			ua = ub


func _quad_uv(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, ref: Vector3,
		cell: String, col: Color, uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2) -> void:
	var pts := [a, b, cc, d]
	var uvs := [uva, uvb, uvc, uvd]
	var nrm := (b - a).cross(d - a)
	if nrm.length_squared() < 1e-10:
		return
	var center := (a + b + cc + d) * 0.25
	if nrm.dot(center - ref) < 0.0:
		pts = [a, d, cc, b]
		uvs = [uva, uvd, uvc, uvb]
		nrm = -nrm
	nrm = nrm.normalized()
	var r := _cell_rect(cell)
	for i in [0, 2, 1, 0, 3, 2]:
		var uv: Vector2 = uvs[i]
		_st.set_normal(nrm)
		_st.set_color(col)
		_st.set_uv(r.position + r.size * uv)
		_st.add_vertex(pts[i])


func add_stone(c: Vector3, size: Vector3, cell: String, col: Color, bas: Basis = Basis.IDENTITY,
		skip: Array = [], side_k: float = 1.0, lit: String = "pz") -> void:
	var h := size * 0.5
	var b := minf(BEVEL, minf(h.x, minf(h.y, h.z)) * 0.45)
	if b < 0.002:
		add_box(c, size, cell, col, bas, skip, side_k, lit)
		return

	var hx := h.x - b
	var hy := h.y - b
	var hz := h.z - b
	var hx0 := h.x
	var hy0 := h.y
	var hz0 := h.z

	var fc_side := col if side_k >= 1.0 else Color(col.r * side_k, col.g * side_k, col.b * side_k)
	var fc_bevel := Color(col.r * BEVEL_K, col.g * BEVEL_K, col.b * BEVEL_K)

	var do_pz := not ("pz" in skip)
	var do_nz := not ("nz" in skip)
	var do_px := not ("px" in skip)
	var do_nx := not ("nx" in skip)
	var do_py := not ("py" in skip)
	var do_ny := not ("ny" in skip)

	var W := func(x: float, y: float, z: float) -> Vector3:
		return c + bas * Vector3(x, y, z)

	if do_pz:
		_face([W.call(-hx, -hy, hz0), W.call(hx, -hy, hz0), W.call(hx, hy, hz0), W.call(-hx, hy, hz0)],
			c, cell, col if lit == "pz" else fc_side)
	if do_nz:
		_face([W.call(hx, -hy, -hz0), W.call(-hx, -hy, -hz0), W.call(-hx, hy, -hz0), W.call(hx, hy, -hz0)],
			c, cell, fc_side)
	if do_px:
		_face([W.call(hx0, -hy, hz), W.call(hx0, -hy, -hz), W.call(hx0, hy, -hz), W.call(hx0, hy, hz)],
			c, cell, fc_side)
	if do_nx:
		_face([W.call(-hx0, -hy, -hz), W.call(-hx0, -hy, hz), W.call(-hx0, hy, hz), W.call(-hx0, hy, -hz)],
			c, cell, fc_side)
	if do_py:
		_face([W.call(-hx, hy0, hz), W.call(hx, hy0, hz), W.call(hx, hy0, -hz), W.call(-hx, hy0, -hz)],
			c, cell, col if lit == "py" else fc_side)
	if do_ny:
		_face([W.call(-hx, -hy0, -hz), W.call(hx, -hy0, -hz), W.call(hx, -hy0, hz), W.call(-hx, -hy0, hz)],
			c, cell, fc_side)

	if do_pz and do_py:
		_face([W.call(-hx, hy, hz0), W.call(hx, hy, hz0), W.call(hx, hy0, hz), W.call(-hx, hy0, hz)], c, cell, fc_bevel)
	if do_pz and do_ny:
		_face([W.call(-hx, -hy0, hz), W.call(hx, -hy0, hz), W.call(hx, -hy, hz0), W.call(-hx, -hy, hz0)], c, cell, fc_bevel)
	if do_pz and do_px:
		_face([W.call(hx, -hy, hz0), W.call(hx, hy, hz0), W.call(hx0, hy, hz), W.call(hx0, -hy, hz)], c, cell, fc_bevel)
	if do_pz and do_nx:
		_face([W.call(-hx0, -hy, hz), W.call(-hx0, hy, hz), W.call(-hx, hy, hz0), W.call(-hx, -hy, hz0)], c, cell, fc_bevel)
	if do_nz and do_py:
		_face([W.call(-hx, hy0, -hz), W.call(hx, hy0, -hz), W.call(hx, hy, -hz0), W.call(-hx, hy, -hz0)], c, cell, fc_bevel)
	if do_nz and do_ny:
		_face([W.call(-hx, -hy, -hz0), W.call(hx, -hy, -hz0), W.call(hx, -hy0, -hz), W.call(-hx, -hy0, -hz)], c, cell, fc_bevel)
	if do_nz and do_px:
		_face([W.call(hx0, -hy, -hz), W.call(hx0, hy, -hz), W.call(hx, hy, -hz0), W.call(hx, -hy, -hz0)], c, cell, fc_bevel)
	if do_nz and do_nx:
		_face([W.call(-hx, -hy, -hz0), W.call(-hx, hy, -hz0), W.call(-hx0, hy, -hz), W.call(-hx0, -hy, -hz)], c, cell, fc_bevel)
	if do_py and do_px:
		_face([W.call(hx, hy, hz), W.call(hx0, hy, hz), W.call(hx0, hy, -hz), W.call(hx, hy, -hz)], c, cell, fc_bevel)
	if do_py and do_nx:
		_face([W.call(-hx, hy, -hz), W.call(-hx0, hy, -hz), W.call(-hx0, hy, hz), W.call(-hx, hy, hz)], c, cell, fc_bevel)
	if do_ny and do_px:
		_face([W.call(hx, -hy, -hz), W.call(hx0, -hy, -hz), W.call(hx0, -hy, hz), W.call(hx, -hy, hz)], c, cell, fc_bevel)
	if do_ny and do_nx:
		_face([W.call(-hx, -hy, hz), W.call(-hx0, -hy, hz), W.call(-hx0, -hy, -hz), W.call(-hx, -hy, -hz)], c, cell, fc_bevel)

	if do_pz and do_px and do_py:
		_tri(W.call(hx, hy, hz0), W.call(hx0, hy, hz), W.call(hx, hy0, hz), c, cell, fc_bevel)
	if do_pz and do_px and do_ny:
		_tri(W.call(hx, -hy0, hz), W.call(hx0, -hy, hz), W.call(hx, -hy, hz0), c, cell, fc_bevel)
	if do_pz and do_nx and do_py:
		_tri(W.call(-hx, hy0, hz), W.call(-hx, hy, hz0), W.call(-hx0, hy, hz), c, cell, fc_bevel)
	if do_pz and do_nx and do_ny:
		_tri(W.call(-hx0, -hy, hz), W.call(-hx, -hy0, hz), W.call(-hx, -hy, hz0), c, cell, fc_bevel)
	if do_nz and do_px and do_py:
		_tri(W.call(hx, hy, -hz0), W.call(hx, hy0, -hz), W.call(hx0, hy, -hz), c, cell, fc_bevel)
	if do_nz and do_px and do_ny:
		_tri(W.call(hx0, -hy, -hz), W.call(hx, -hy0, -hz), W.call(hx, -hy, -hz0), c, cell, fc_bevel)
	if do_nz and do_nx and do_py:
		_tri(W.call(-hx, hy, -hz0), W.call(-hx0, hy, -hz), W.call(-hx, hy0, -hz), c, cell, fc_bevel)
	if do_nz and do_nx and do_ny:
		_tri(W.call(-hx, -hy, -hz0), W.call(-hx, -hy0, -hz), W.call(-hx0, -hy, -hz), c, cell, fc_bevel)


func add_box(c: Vector3, size: Vector3, cell: String, col := Color.WHITE, bas := Basis.IDENTITY,
		skip: Array = [], side_k := 1.0, lit := "pz") -> void:
	var h := size * 0.5
	for key in _FACES:
		if key in skip:
			continue
		var pts: Array = []
		for fd in _FACES[key]:
			pts.append(c + bas * Vector3(fd[0] * h.x, fd[1] * h.y, fd[2] * h.z))
		var fc := col
		if side_k < 1.0 and key != lit:
			fc = Color(col.r * side_k, col.g * side_k, col.b * side_k)
		_face(pts, c, cell, fc)


func add_beam(a: Vector3, b: Vector3, w: float, d: float, hint: Vector3, cell: String, col := Color.WHITE) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.0001:
		return
	var t := diff / length
	var hh := hint.normalized()
	if absf(hh.dot(t)) > 0.96:
		hh = Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT
	var right := hh.cross(t).normalized()
	var up := t.cross(right).normalized()
	add_box((a + b) * 0.5, Vector3(w, d, length), cell, col, Basis(right, up, t))


func _cell_rect(cell: String) -> Rect2:
	if CELL_REGIONS.has(cell):
		return CELL_REGIONS[cell]
	var c: Vector2i = CELLS[cell]
	var o := Vector2(c) * CELL_PX + Vector2(UV_INSET_PX, UV_INSET_PX)
	var s := Vector2(CELL_PX, CELL_PX) - Vector2(UV_INSET_PX, UV_INSET_PX) * 2.0
	return Rect2(o / ATLAS_SIZE, s / ATLAS_SIZE)


func _h01(p: Vector3, salt: float) -> float:
	var s := sin(p.x * 127.1 + p.y * 311.7 + p.z * 74.7 + salt * 19.19) * 43758.5453
	return s - floorf(s)


func _face(pts: Array, ref: Vector3, cell: String, col: Color) -> void:
	var a: Vector3 = pts[0]
	var b: Vector3 = pts[1]
	var cc: Vector3 = pts[2]
	var d: Vector3 = pts[3]
	var center := (a + b + cc + d) * 0.25
	var nrm := (b - a).cross(d - a)
	if nrm.length_squared() < 1e-10:
		return
	if nrm.dot(center - ref) < 0.0:
		var tmp := b
		b = d
		d = tmp
		nrm = -nrm
	nrm = nrm.normalized()

	var len_ab := (b - a).length()
	var len_ad := (d - a).length()
	var long_ab := len_ab >= len_ad
	var span := UV_MAX - UV_MIN
	var wu := clampf(maxf(len_ab, len_ad) / PHYS_TILE_M, 0.06, span)
	var wv := clampf(minf(len_ab, len_ad) / PHYS_TILE_M, 0.06, span)
	var ou := UV_MIN + _h01(center, 1.0) * (span - wu)
	var ov := UV_MIN + _h01(center, 2.0) * (span - wv)
	var r := _cell_rect(cell)

	var loc: Array = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	if not long_ab:
		loc = [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]
	var pos := [a, b, cc, d]
	for i in [0, 2, 1, 0, 3, 2]:
		var l: Vector2 = loc[i]
		var uv := Vector2(ou + l.x * wu, ov + l.y * wv)
		_st.set_normal(nrm)
		_st.set_color(col)
		_st.set_uv(r.position + r.size * uv)
		_st.add_vertex(pos[i])


func _tri(a: Vector3, b: Vector3, c_pt: Vector3, ref: Vector3, cell: String, col: Color) -> void:
	var center := (a + b + c_pt) / 3.0
	var nrm := (b - a).cross(c_pt - a)
	if nrm.length_squared() < 1e-10:
		return
	if nrm.dot(center - ref) < 0.0:
		var tmp := b
		b = c_pt
		c_pt = tmp
		nrm = -nrm
	nrm = nrm.normalized()

	var len_ab := (b - a).length()
	var len_ac := (c_pt - a).length()
	var len_bc := (c_pt - b).length()
	var max_len := maxf(len_ab, maxf(len_ac, len_bc))
	var min_len := minf(len_ab, minf(len_ac, len_bc))
	var span := UV_MAX - UV_MIN
	var wu := clampf(max_len / PHYS_TILE_M, 0.06, span)
	var wv := clampf(min_len / PHYS_TILE_M, 0.06, span)
	var ou := UV_MIN + _h01(center, 1.0) * (span - wu)
	var ov := UV_MIN + _h01(center, 2.0) * (span - wv)
	var r := _cell_rect(cell)

	var pts := [a, b, c_pt]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)]
	for i in [0, 1, 2]:
		var l: Vector2 = uvs[i]
		var uv := Vector2(ou + l.x * wu, ov + l.y * wv)
		_st.set_normal(nrm)
		_st.set_color(col)
		_st.set_uv(r.position + r.size * uv)
		_st.add_vertex(pts[i])
