@tool
extends EditorScript
## Elderbrook walls builder v3.4 — mesh .res (UV atlas) + Walls.tscn + test lighting.
## Fix see-through: bottom face batu digambar, backing slab, end cap run,
## coping gap kecil, corner cap pillar/tower.
## WAJIB jalankan walls_atlas_generator.gd dulu.

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Walls/"
const MAT_PATH := OUT_DIR + "walls_atlas_mat.tres"
const SCENE_PATH := OUT_DIR + "Walls.tscn"

const ADD_TEST_LIGHTING := true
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

const _FACES := {
	"pz": [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]],
	"nz": [[1, -1, -1], [-1, -1, -1], [-1, 1, -1], [1, 1, -1]],
	"px": [[1, -1, 1], [1, -1, -1], [1, 1, -1], [1, 1, 1]],
	"nx": [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
	"py": [[-1, 1, 1], [1, 1, 1], [1, 1, -1], [-1, 1, -1]],
	"ny": [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]],
}

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _sk := 0.72
var _tris := 0
var _root: Node3D
var _mat: Material
var _mesh_count := 0
var _piece_count := 0


# ================== ENTRY ==================

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	if not ResourceLoader.exists(MAT_PATH):
		push_error("[Walls builder] '%s' TIDAK ADA. Jalankan walls_atlas_generator.gd dulu." % MAT_PATH)
		return
	_mat = load(MAT_PATH)
	if _mat == null:
		push_error("[Walls builder] Gagal load material: %s" % MAT_PATH)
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

	if ADD_TEST_LIGHTING:
		_add_test_lighting(_root)
		_add_lantern_lights()

	var ps := PackedScene.new()
	var err := ps.pack(_root)
	if err != OK:
		push_error("[Walls builder] pack gagal: %d" % err)
		_root.free()
		return
	err = ResourceSaver.save(ps, SCENE_PATH)
	_root.free()
	_root = null
	if err != OK:
		push_error("[Walls builder] save scene gagal: %d" % err)
		return

	EditorInterface.get_resource_filesystem().scan()
	print("[Walls builder v3.4] meshes=%d, pieces=%d, tris=%d, runs=%d" % [_mesh_count, _piece_count, _tris, run_i])
	print("[Walls builder v3.4] scene: ", SCENE_PATH)
	EditorInterface.open_scene_from_path(SCENE_PATH)
	EditorInterface.set_main_screen_editor("3D")


# ================== BUILDERS ==================

func _build_run(L: float, seed_val: int) -> ArrayMesh:
	_begin()
	_rng.seed = seed_val
	var hl := L * 0.5

	# Core inti gelap (tanam 0,3 m ke tanah)
	add_box(Vector3(0, 1.5, 0), Vector3(L, 3.6, CORE_T), "core", Color.WHITE, Basis.IDENTITY, ["ny"])

	# Backing slab sisi depan & belakang (di belakang celah mortar — jaring pengaman)
	add_box(Vector3(0, (PLINTH_H + BODY_TOP) * 0.5, 0.50), Vector3(L, BODY_TOP - PLINTH_H, 0.06),
		"core", Color.WHITE, Basis.IDENTITY, ["nz", "py", "ny", "px", "nx"], 1.0, "pz")
	add_box(Vector3(0, (PLINTH_H + BODY_TOP) * 0.5, -0.50), Vector3(L, BODY_TOP - PLINTH_H, 0.06),
		"core", Color.WHITE, Basis.IDENTITY, ["pz", "py", "ny", "px", "nx"], 1.0, "nz")

	# End caps: tutup ujung lorong mortar di ±hl (ramping, hanya selebar core + plinth)
	for sgn in [-1.0, 1.0]:
		add_box(Vector3(sgn * (hl - 0.01), 1.65, 0), Vector3(0.02, 3.7, 1.44),
			"stone_dark", Color.WHITE, Basis.IDENTITY, ["py", "ny"])

	_sk = 0.85
	_course_face(Vector3(-hl, 0, PLINTH_T * 0.5), Vector3.RIGHT, Vector3.BACK, L, -0.2, PLINTH_H, 0.7, 0.34, 0.7, 1.3, 0, "stone_dark")
	_course_face(Vector3(hl, 0, -PLINTH_T * 0.5), Vector3.LEFT, Vector3.FORWARD, L, -0.2, PLINTH_H, 0.7, 0.34, 0.7, 1.3, 1, "stone_dark")

	_sk = 0.72
	_course_face(Vector3(-hl, 0, 0.6), Vector3.RIGHT, Vector3.BACK, L, PLINTH_H, BODY_TOP, 0.36, 0.34, 0.55, 1.25, 0, "stone")
	_course_face(Vector3(hl, 0, -0.6), Vector3.LEFT, Vector3.FORWARD, L, PLINTH_H, BODY_TOP, 0.36, 0.34, 0.55, 1.25, 1, "stone")

	# Coping — gap kecil (0.010) supaya seam terlihat tapi tidak tembus
	var x := -hl
	while x < hl - 0.01:
		var w := _rng.randf_range(1.2, 2.2)
		if hl - (x + w) < 1.0:
			w = hl - x
		var k := _rng.randf_range(0.92, 1.08)
		add_stone(Vector3(x + w * 0.5, BODY_TOP + 0.1, 0), Vector3(w - 0.010, 0.2, COPING_T),
			"stone_light", Color(k, k, k), Basis.IDENTITY, [], 0.82, "py")
		x += w

	_crenels(Vector3(0, BODY_TOP + 0.2, 0.45), Basis.IDENTITY, L - 0.2, MERLON_H, 0.06, "stone_light")
	return _finish()


func _build_pillar() -> ArrayMesh:
	_begin()
	_rng.seed = 777
	var hs := PILLAR_SIZE * 0.5
	add_box(Vector3(0, 2.0, 0), Vector3(1.7, 4.6, 1.7), "core", Color.WHITE, Basis.IDENTITY, ["ny"])
	_sk = 0.75
	var inner_w := PILLAR_SIZE - 0.68
	_course_face(Vector3(-hs, 0, hs), Vector3.RIGHT, Vector3.BACK, PILLAR_SIZE, -0.2, PILLAR_H, 0.38, 0.34, 0.5, 0.9, 0, "stone_light")
	_course_face(Vector3(hs, 0, inner_w * 0.5), Vector3.FORWARD, Vector3.RIGHT, inner_w, -0.2, PILLAR_H, 0.38, 0.34, 0.5, 0.9, 1, "stone_light")
	_course_face(Vector3(hs, 0, -hs), Vector3.LEFT, Vector3.FORWARD, PILLAR_SIZE, -0.2, PILLAR_H, 0.38, 0.34, 0.5, 0.9, 0, "stone_light")
	_course_face(Vector3(-hs, 0, -inner_w * 0.5), Vector3.BACK, Vector3.LEFT, inner_w, -0.2, PILLAR_H, 0.38, 0.34, 0.5, 0.9, 1, "stone_light")
	# Corner caps: tutup lorong di 4 sudut pillar — kecil & tersembunyi di dalam chamfer
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(sx * 0.66, 2.05, sz * 0.66), Vector3(0.20, 4.5, 0.20),
				"stone_dark", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
	add_stone(Vector3(0, PILLAR_H + 0.09, 0), Vector3(2.1, 0.18, 2.1),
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
	var side_d := TOWER_D - 0.68

	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		add_box(Vector3(sf * (oh + hw) * 0.5, 2.85, 0), Vector3(1.4, 6.3, 4.4), "core", Color.WHITE, Basis.IDENTITY, ["ny"])
	# Corner caps 4 sudut tower — kecil & di dalam chamfer
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(sx * (hw - 0.20), 2.9, sz * (hd - 0.20)), Vector3(0.18, 6.2, 0.18),
				"stone_dark", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
	_sk = 0.75
	_course_face(Vector3(oh, 0, hd), Vector3.RIGHT, Vector3.BACK, hw - oh, -0.2, TOWER_H, 0.4, 0.34, 0.5, 0.9, 0, "stone")
	_course_face(Vector3(hw, 0, -hd), Vector3.LEFT, Vector3.FORWARD, hw - oh, -0.2, TOWER_H, 0.4, 0.34, 0.5, 0.9, 0, "stone")
	_course_face(Vector3(hw, 0, side_d * 0.5), Vector3.FORWARD, Vector3.RIGHT, side_d, -0.2, TOWER_H, 0.4, 0.34, 0.5, 0.9, 1, "stone")
	_course_face(Vector3(oh, 0, -side_d * 0.5), Vector3.BACK, Vector3.LEFT, side_d, -0.2, TOWER_SPRING_Y, 0.4, 0.34, 0.5, 0.9, 1, "stone")
	_course_face(Vector3(-hw, 0, hd), Vector3.RIGHT, Vector3.BACK, hw - oh, -0.2, TOWER_H, 0.4, 0.34, 0.5, 0.9, 1, "stone")
	_course_face(Vector3(-oh, 0, -hd), Vector3.LEFT, Vector3.FORWARD, hw - oh, -0.2, TOWER_H, 0.4, 0.34, 0.5, 0.9, 1, "stone")
	_course_face(Vector3(-hw, 0, -side_d * 0.5), Vector3.BACK, Vector3.LEFT, side_d, -0.2, TOWER_H, 0.4, 0.34, 0.5, 0.9, 0, "stone")
	_course_face(Vector3(-oh, 0, side_d * 0.5), Vector3.FORWARD, Vector3.RIGHT, side_d, -0.2, TOWER_SPRING_Y, 0.4, 0.34, 0.5, 0.9, 0, "stone")

	var slices := 24
	var step := (oh * 2.0) / float(slices)
	for i in slices:
		var x0 := -oh + float(i) * step
		var x1 := x0 + step
		var y0 := cy + sqrt(r_arch * r_arch - x0 * x0)
		var y1 := cy + sqrt(r_arch * r_arch - x1 * x1)
		var xm := (x0 + x1) * 0.5
		var ref := Vector3(xm, (y0 + TOWER_H) * 0.5, 0)
		_face([Vector3(x0, y0, hd), Vector3(x1, y1, hd), Vector3(x1, TOWER_H, hd), Vector3(x0, TOWER_H, hd)], ref, "stone", Color(0.9, 0.9, 0.9))
		_face([Vector3(x0, y0, -hd), Vector3(x1, y1, -hd), Vector3(x1, TOWER_H, -hd), Vector3(x0, TOWER_H, -hd)], ref, "stone", Color(0.9, 0.9, 0.9))
		_face([Vector3(x0, y0, -hd), Vector3(x1, y1, -hd), Vector3(x1, y1, hd), Vector3(x0, y0, hd)], ref, "stone_dark", Color(0.8, 0.8, 0.8))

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
			add_stone(pos, Vector3(arc_w, t, 0.3), "stone_light", Color(k, k, k),
				Basis(right, up, Vector3(0, 0, sd)), ["nz", "ny"], 0.72, "pz")

	add_stone(Vector3(0, TOWER_H + 0.125, 0), Vector3(TOWER_W + 0.2, 0.25, TOWER_D + 0.2),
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
		add_stone(Vector3(sf * px, 0.125, 0), Vector3(0.55, 0.65, 0.55), "stone_dark", Color.WHITE, Basis.IDENTITY, ["ny"], 0.8, "pz")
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
	var relief := _rng.randf_range(-0.015, 0.03)
	var c := origin + right * (u + w * 0.5) + Vector3(0, y + h * 0.5, 0) + normal * (relief - depth * 0.5)
	var k := _rng.randf_range(0.90, 1.08)
	var use_cell := cell
	if y < 1.2 and _rng.randf() < (1.2 - y) * 0.22:
		use_cell = "stone_moss"
	elif _rng.randf() < 0.02:
		use_cell = "stone_moss"
	# FIX: jangan skip "ny" — bottom face wajib ada supaya celah mortar tidak tembus ke dalam batu
	add_stone(c, Vector3(w, h, depth), use_cell, Color(k, k, k), bas, ["nz"], _sk, "pz")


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
		add_stone(c, Vector3(0.8, h, 0.5), cell, Color(k, k, k), bas, [], 0.78, "pz")


func _lantern(p: Vector3) -> void:
	add_box(p + Vector3(0, 0, 0.14), Vector3(0.05, 0.05, 0.28), "iron")
	var c := p + Vector3(0, -0.12, 0.28)
	add_box(c + Vector3(0, 0.12, 0), Vector3(0.18, 0.04, 0.18), "iron")
	add_box(c, Vector3(0.12, 0.20, 0.12), "lantern_glass")
	add_box(c + Vector3(0, -0.12, 0), Vector3(0.16, 0.04, 0.16), "iron")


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
		light.omni_range = 8.0
		light.omni_attenuation = 1.4
		light.shadow_enabled = false
		g.add_child(light)
		light.owner = _root


func _save_mesh(mesh: ArrayMesh, file: String) -> ArrayMesh:
	if GENERATE_UV2:
		mesh.lightmap_unwrap(Transform3D.IDENTITY, LIGHTMAP_TEXEL)
	mesh.surface_set_material(0, _mat)
	var path := OUT_DIR + file
	var err := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("[Walls builder] save gagal %s: %d" % [file, err])
	var arrays := mesh.surface_get_arrays(0)
	_tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	_mesh_count += 1
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh


# ================== GEOMETRI DASAR ==================

func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish() -> ArrayMesh:
	_st.index()
	return _st.commit()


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
