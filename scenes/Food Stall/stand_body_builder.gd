@tool
extends EditorScript
## Stand E-06 builder. Open this file in the Script Editor and press File > Run (Ctrl+Shift+X).
## Writes stand_body.res (ONE merged mesh), stand_stool.res and stand_menu_board.res to OUT_DIR.

# ---------------- parameters (metres) ----------------
const OUT_DIR := "res://scenes/Stand Food/"
const WIDTH := 4.0           # along the counter (X)
const DEPTH := 2.8           # front to back (Z). Front (open side) faces +Z
const DECK_H := 0.2
const COUNTER_H := 1.0
const COUNTER_D := 0.5
const STOOL_SEAT_H := 0.65
const EAVE_H := 2.45         # top of posts
const RIDGE_H := 3.7         # top surface of the cloth at the ridge
const POST := 0.18
const WALL_T := 0.14
const TIE_T := 0.18
const CLOTH_T := 0.03
const GENERATE_UV2 := true   # lightmap-ready (UV2) for a later LightmapGI bake
const LIGHTMAP_TEXEL := 0.25  # world units per lightmap texel (0.1 crashed xatlas on the shelves)
const USE_ATLAS := true      # false = placeholder: vertex colors carry the cell tint (TODO: paint stand_atlas.png)
const BAKE_BACK_OUTER := false  # back wall outside face is never seen by the fixed camera

# ---------------- atlas layout: 512x512, 8x8 cells of 64 px ----------------
const ATLAS_SIZE := 512.0
const CELL_PX := 64.0
const UV_INSET_PX := 0.5
const CELLS := {
	"wood_plank": Vector2i(0, 0),   # grain runs along V (vertical)
	"rough_beam": Vector2i(1, 0),   # grain runs along U (horizontal)
	"canvas_cream": Vector2i(2, 0),
	"canvas_red": Vector2i(3, 0),   # red band with cream pin-stripes, mapped across the strip width
	"iron": Vector2i(4, 0),
	"rope": Vector2i(5, 0),
	"burlap": Vector2i(6, 0),
	"basket": Vector2i(7, 0),
	"clay": Vector2i(0, 1),
	"bread": Vector2i(1, 1),
	"dried_herbs": Vector2i(2, 1),
	"lantern_glass": Vector2i(3, 1),  # emissive (see stand_atlas_emission.png)
	"slate": Vector2i(4, 1),
	"wood_dark": Vector2i(5, 1),
}
const CELL_TINT := {
	"wood_plank": Color(0.59, 0.39, 0.24), "rough_beam": Color(0.52, 0.34, 0.21),
	"canvas_cream": Color(0.91, 0.87, 0.75), "canvas_red": Color(0.79, 0.40, 0.38),
	"iron": Color(0.27, 0.28, 0.34), "rope": Color(0.70, 0.56, 0.37),
	"burlap": Color(0.64, 0.52, 0.38), "basket": Color(0.69, 0.50, 0.27),
	"clay": Color(0.72, 0.40, 0.26), "bread": Color(0.80, 0.53, 0.24),
	"dried_herbs": Color(0.36, 0.48, 0.21), "lantern_glass": Color(1.0, 0.75, 0.31),
	"slate": Color(0.18, 0.22, 0.20), "wood_dark": Color(0.38, 0.26, 0.16),
}

# ---------------- derived ----------------
const HW := WIDTH * 0.5
const HD := DEPTH * 0.5
const PX := HW - POST * 0.5          # post centre X
const PZ := HD - POST * 0.5          # post centre Z
const BEAM_TOP := EAVE_H + TIE_T
const SLOPE := (RIDGE_H - BEAM_TOP) / PZ

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _bad_winding := 0


func _run() -> void:
	print(build_all())


func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_rng.seed = 606
	_bad_winding = 0
	var report := {}
	report["body_tris"] = _save(_build_body(), "stand_body.res")
	report["stool_tris"] = _save(_build_stool(), "stand_stool.res")
	report["menu_board_tris"] = _save(_build_menu_board(), "stand_menu_board.res")
	report["bad_winding"] = _bad_winding
	return report


# ======================= scene parts =======================
func _build_body() -> ArrayMesh:
	_begin()
	_deck()
	_frame()
	_end_walls()
	_back_wall()
	_gables()
	_roof()
	_counter()
	_shelves()
	_hanging()
	_lanterns()
	_outside_props()
	return _finish()


func _deck() -> void:
	var x0 := -HW - 0.05
	var x1 := HW + 0.05
	var zb := -HD - 0.05
	var zf := HD + 0.15
	var n := 14
	var pw := (x1 - x0) / n
	for i in n:
		var xa := x0 + pw * i
		var k := _vary(0.07)
		_quad(Vector3(xa, DECK_H, zf), Vector3(xa + pw, DECK_H, zf), Vector3(xa + pw, DECK_H, zb), Vector3(xa, DECK_H, zb), "wood_plank", Color(k, k, k), true)
	add_box(Vector3((x0 + x1) * 0.5, DECK_H - 0.04, (zb + zf) * 0.5), Vector3(x1 - x0, 0.08, zf - zb), "wood_plank", Color.WHITE, Basis.IDENTITY, ["py", "ny", "nz"], true)
	for sx in [-1.0, 1.0]:
		for z in [zb + 0.12, zf - 0.12]:
			add_box(Vector3(sx * (HW - 0.1), 0.06, z), Vector3(0.16, 0.12, 0.16), "rough_beam", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
	# one step, left end
	add_box(Vector3(x0 - 0.25, 0.05, 0.1), Vector3(0.5, 0.1, 0.9), "wood_plank", Color(0.95, 0.95, 0.95), Basis.IDENTITY, ["ny", "px"], true)


func _frame() -> void:
	var post_h := EAVE_H - DECK_H
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var skip := ["py", "ny"]
			if sz < 0.0 and not BAKE_BACK_OUTER:
				skip.append("nz")
			add_box(Vector3(sx * PX, DECK_H + post_h * 0.5, sz * PZ), Vector3(POST, post_h, POST), "rough_beam", Color.WHITE, Basis.IDENTITY, skip)
	var ty := EAVE_H + TIE_T * 0.5
	for sx in [-1.0, 1.0]:
		add_beam(Vector3(sx * PX, ty, -1.6), Vector3(sx * PX, ty, 1.6), 0.2, TIE_T, Vector3.UP, "rough_beam")
	for sz in [-1.0, 1.0]:
		add_beam(Vector3(-(PX - 0.1), ty, sz * PZ), Vector3(PX - 0.1, ty, sz * PZ), 0.2, TIE_T, Vector3.UP, "rough_beam", Color.WHITE, ["pz", "nz"])
	# front braces (post -> eave beam)
	for sx in [-1.0, 1.0]:
		add_beam(Vector3(sx * (PX - POST * 0.5), 1.85, PZ), Vector3(sx * (PX - POST * 0.5 - 0.6), EAVE_H, PZ), 0.1, 0.14, Vector3.FORWARD, "rough_beam", Color.WHITE, ["pz", "nz"])
		add_beam(Vector3(sx * (PX - POST * 0.5), 1.85, -PZ + 0.04), Vector3(sx * (PX - POST * 0.5 - 0.6), EAVE_H, -PZ + 0.04), 0.1, 0.08, Vector3.FORWARD, "rough_beam", Color.WHITE, ["pz", "nz", "ny"])
	# ridge pole (6-sided log along X) + rope ties
	var ridge_y := RIDGE_H + 0.04
	var len_ridge := WIDTH + 0.6
	var b := Basis(Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1))
	add_frustum(Vector3(-len_ridge * 0.5, ridge_y, 0), 0.1, 0.1, len_ridge, 6, "rough_beam", Color.WHITE, b, true, true)
	for x in [-2.05, -0.7, 0.7, 2.05]:
		add_box(Vector3(x, ridge_y, 0), Vector3(0.06, 0.23, 0.23), "rope", Color.WHITE, Basis.IDENTITY, ["ny"])
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(sx * PX, ty, sz * 1.45), Vector3(0.24, 0.24, 0.06), "rope", Color.WHITE, Basis.IDENTITY, ["ny"])


func _end_walls() -> void:
	var h := EAVE_H - DECK_H
	var n := 10
	var pw := 2.44 / n
	for sx in [-1.0, 1.0]:
		var xo: float = sx * HW                      # outer face
		var xi: float = sx * (HW - WALL_T)           # inner face
		# outer planks: normal = (sx,0,0); inner planks: normal = (-sx,0,0)
		add_planks(Vector3(xo, DECK_H, 1.22 * sx), Vector3(0, 0, -sx), Vector3.UP, n, pw, h, "wood_plank", Color.WHITE)
		add_planks(Vector3(xi, DECK_H, -1.22 * sx), Vector3(0, 0, sx), Vector3.UP, n, pw, h, "wood_plank", Color(0.82, 0.82, 0.82))
		# outside frame: mid rail, centre stud, X braces, top corner braces
		var xf: float = sx * (HW + 0.035)
		var n_out := Vector3(sx, 0, 0)
		add_beam(Vector3(xf, 1.15, -1.22), Vector3(xf, 1.15, 1.22), 0.12, 0.07, n_out, "rough_beam", Color.WHITE, ["ny", "pz", "nz"])
		add_beam(Vector3(xf, DECK_H, 0), Vector3(xf, 1.09, 0), 0.12, 0.07, n_out, "rough_beam", Color.WHITE, ["ny", "pz", "nz"])
		for sz in [-1.0, 1.0]:
			var za: float = sz * 0.06
			var zb: float = sz * 1.22
			add_beam(Vector3(xf, 0.26, za), Vector3(xf, 1.09, zb), 0.1, 0.07, n_out, "rough_beam", Color.WHITE, ["ny", "pz", "nz"])
			add_beam(Vector3(xf, 0.26, zb), Vector3(xf, 1.09, za), 0.1, 0.07, n_out, "rough_beam", Color.WHITE, ["ny", "pz", "nz"])
			add_beam(Vector3(xf, 1.85, sz * 1.22), Vector3(xf, EAVE_H, sz * 0.6), 0.1, 0.07, n_out, "rough_beam", Color.WHITE, ["ny", "pz", "nz"])


func _back_wall() -> void:
	var h := EAVE_H - DECK_H
	var n := 14
	var pw := 3.64 / n
	var z_in := -HD + WALL_T
	add_planks(Vector3(-1.82, DECK_H, z_in), Vector3.RIGHT, Vector3.UP, n, pw, h, "wood_plank", Color(0.78, 0.78, 0.78))
	if BAKE_BACK_OUTER:
		add_planks(Vector3(1.82, DECK_H, -HD), Vector3.LEFT, Vector3.UP, n, pw, h, "wood_plank", Color.WHITE)


func _gables() -> void:
	var dy := (CLOTH_T + 0.07) * sqrt(1.0 + SLOPE * SLOPE)
	for sx in [-1.0, 1.0]:
		var x: float = sx * PX
		for sz in [-1.0, 1.0]:
			add_beam(Vector3(x, _plane_y(1.45) - dy, sz * 1.45), Vector3(x, _plane_y(0.05) - dy, sz * 0.05), 0.14, 0.14, Vector3.RIGHT, "rough_beam", Color.WHITE, ["pz"])
			add_beam(Vector3(x, BEAM_TOP + 0.06, sz * 0.08), Vector3(x, _plane_y(0.62) - dy - 0.12, sz * 0.62), 0.1, 0.1, Vector3.RIGHT, "rough_beam", Color.WHITE, ["pz", "nz"])
		var top := _plane_y(0.0) - CLOTH_T - 0.01
		add_box(Vector3(x, (BEAM_TOP + top) * 0.5, 0), Vector3(0.16, top - BEAM_TOP, 0.16), "rough_beam", Color.WHITE, Basis.IDENTITY, ["py", "ny"])


func _roof() -> void:
	var z_edge := PZ + 0.3
	var strips := [[-2.25, -0.10, "canvas_cream"], [-0.10, 0.80, "canvas_red"], [0.80, 2.25, "canvas_cream"]]
	for sz in [1.0, -1.0]:
		var f := Vector3(0, -SLOPE, sz).normalized()
		var nrm := Vector3(0, 1, sz * SLOPE).normalized()
		var bas := Basis(Vector3(sz, 0, 0), nrm, f)
		var length := Vector3(0, _plane_y(z_edge) - RIDGE_H, z_edge).length()
		var mid := Vector3(0, (RIDGE_H + _plane_y(z_edge)) * 0.5, sz * z_edge * 0.5)
		for s in strips:
			var left := "nx" if sz > 0.0 else "px"
			var right := "px" if sz > 0.0 else "nx"
			var skip := ["nz"]
			if s[0] > -2.25:
				skip.append(left)
			if s[1] < 2.25:
				skip.append(right)
			var c := Vector3((s[0] + s[1]) * 0.5, mid.y, mid.z) - nrm * CLOTH_T * 0.5
			var shade := 0.86 if sz > 0.0 else 0.78
			add_box(c, Vector3(s[1] - s[0], CLOTH_T, length), s[2], Color(shade, shade, shade), bas, skip)


func _counter() -> void:
	var n := 14
	var pw := 3.64 / n
	var zf := HD - 0.07
	add_planks(Vector3(-1.82, DECK_H, zf), Vector3.RIGHT, Vector3.UP, n, pw, COUNTER_H - 0.08 - DECK_H, "wood_plank", Color(0.95, 0.95, 0.95))
	var top_y := COUNTER_H - 0.04
	var z0 := HD + 0.05 - COUNTER_D
	var half := COUNTER_D * 0.5
	add_box(Vector3(0, top_y, z0 + half * 0.5), Vector3(3.64, 0.08, half), "wood_plank", Color(1.0, 1.0, 1.0), Basis.IDENTITY, ["ny", "px", "nx"], true)
	add_box(Vector3(0, top_y, z0 + half * 1.5), Vector3(3.64, 0.08, half), "wood_plank", Color(0.93, 0.93, 0.93), Basis.IDENTITY, ["ny", "px", "nx"], true)
	# things on the counter
	_jug(Vector3(-1.62, COUNTER_H, 1.12), 1.35)
	_cup(Vector3(-1.38, COUNTER_H, 1.15))
	_jug(Vector3(1.55, COUNTER_H, 1.1), 0.8)
	_cup(Vector3(1.3, COUNTER_H, 1.2))


func _shelves() -> void:
	var zc := -HD + WALL_T + 0.14
	var left := [1.2, 1.7, 2.15]
	var right := [1.2, 1.85]
	for y in left:
		_shelf(-1.0, y, zc)
	for y in right:
		_shelf(1.0, y, zc)
	var top := 0.025
	_basket(Vector3(-1.5, 1.2 + top, zc))
	_basket(Vector3(-0.6, 1.2 + top, zc))
	_basket(Vector3(-1.4, 1.7 + top, zc))
	_basket(Vector3(1.4, 1.2 + top, zc))
	_jug(Vector3(-1.05, 1.2 + top, zc), 1.0)
	_jug(Vector3(-0.95, 1.7 + top, zc), 1.0)
	_jug(Vector3(-0.5, 1.7 + top, zc), 0.85)
	_jug(Vector3(0.55, 1.2 + top, zc), 1.1)
	_jug(Vector3(0.95, 1.2 + top, zc), 0.9)
	_jug(Vector3(0.7, 1.85 + top, zc), 0.9)


func _shelf(x: float, y: float, zc: float) -> void:
	add_box(Vector3(x, y, zc), Vector3(1.4, 0.05, 0.28), "wood_dark", Color.WHITE, Basis.IDENTITY, ["nz", "ny"], true)
	for dx in [-0.55, 0.55]:
		add_beam(Vector3(x + dx, y - 0.17, zc - 0.12), Vector3(x + dx, y - 0.03, zc + 0.1), 0.05, 0.04, Vector3.RIGHT, "wood_dark", Color.WHITE, ["pz", "nz"])


func _hanging() -> void:
	var ry := EAVE_H - 0.05
	var rz := 0.6
	add_beam(Vector3(-(PX - 0.1), ry, rz), Vector3(PX - 0.1, ry, rz), 0.03, 0.03, Vector3.UP, "rope", Color.WHITE, ["pz", "nz"])
	for x in [-1.5, -1.25, -1.0, 0.9, 1.15]:
		var tilt := Basis(Vector3(0, 0, 1), deg_to_rad(_rng.randf_range(-8.0, 8.0)))
		add_box(Vector3(x, ry - 0.2, rz), Vector3(0.02, 0.18, 0.02), "rope", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
		add_box(Vector3(x, ry - 0.33, rz), Vector3(0.1, 0.28, 0.1), "bread", Color(_vary(0.06), _vary(0.06), 1.0), tilt, ["py"])
	for x in [1.45, 1.72]:
		add_box(Vector3(x, ry - 0.08, rz), Vector3(0.02, 0.14, 0.02), "rope", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
		add_frustum(Vector3(x, ry - 0.46, rz), 0.02, 0.08, 0.3, 5, "dried_herbs", Color.WHITE, Basis.IDENTITY, false, false)


func _lanterns() -> void:
	for sx in [-1.0, 1.0]:
		var x: float = sx * 2.22
		add_beam(Vector3(sx * HW, 1.95, PZ), Vector3(x, 1.95, PZ), 0.04, 0.04, Vector3.UP, "iron", Color.WHITE, ["nz"])
		add_box(Vector3(x, 1.905, PZ), Vector3(0.02, 0.09, 0.02), "iron", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
		add_box(Vector3(x, 1.84, PZ), Vector3(0.13, 0.04, 0.13), "iron", Color.WHITE)
		add_box(Vector3(x, 1.745, PZ), Vector3(0.09, 0.15, 0.09), "lantern_glass", Color(1, 1, 1), Basis.IDENTITY, ["py", "ny"])
		add_box(Vector3(x, 1.65, PZ), Vector3(0.13, 0.04, 0.13), "iron", Color.WHITE, Basis.IDENTITY, ["ny"])


func _outside_props() -> void:
	_barrel(Vector3(2.38, 0, 0.45))
	_barrel(Vector3(2.42, 0, -0.22))
	_sack(Vector3(2.25, 0, 1.62), 1.0)
	_sack(Vector3(2.62, 0, 1.45), 0.9)
	var c := Vector3(3.05, 0.25, 1.15)
	add_box(c, Vector3(0.5, 0.5, 0.5), "wood_plank", Color(0.9, 0.9, 0.9), Basis(Vector3.UP, 0.25), ["ny"], true)
	add_beam(c + Basis(Vector3.UP, 0.25) * Vector3(-0.2, -0.2, 0.255), c + Basis(Vector3.UP, 0.25) * Vector3(0.2, 0.2, 0.255), 0.07, 0.03, Basis(Vector3.UP, 0.25) * Vector3.BACK, "rough_beam", Color.WHITE, ["ny", "pz", "nz"])


# ======================= small props =======================
func _jug(p: Vector3, s: float) -> void:
	add_frustum(p, 0.09 * s, 0.14 * s, 0.11 * s, 6, "clay", Color.WHITE, Basis.IDENTITY, false)
	add_frustum(p + Vector3(0, 0.11 * s, 0), 0.14 * s, 0.06 * s, 0.1 * s, 6, "clay", Color.WHITE, Basis.IDENTITY, true)


func _cup(p: Vector3) -> void:
	add_frustum(p, 0.035, 0.045, 0.07, 6, "clay", Color(0.9, 0.9, 0.9), Basis.IDENTITY, true)


func _basket(p: Vector3) -> void:
	add_frustum(p, 0.1, 0.15, 0.09, 6, "basket", Color.WHITE, Basis.IDENTITY, false)
	add_frustum(p + Vector3(0, 0.07, 0), 0.13, 0.07, 0.07, 6, "bread", Color.WHITE, Basis.IDENTITY, true)


func _sack(p: Vector3, s: float) -> void:
	add_frustum(p, 0.19 * s, 0.24 * s, 0.28 * s, 6, "burlap", Color.WHITE, Basis(Vector3.UP, _rng.randf() * TAU), false)
	add_frustum(p + Vector3(0, 0.28 * s, 0), 0.24 * s, 0.09 * s, 0.15 * s, 6, "burlap", Color(0.95, 0.95, 0.95), Basis(Vector3.UP, _rng.randf() * TAU), true)


func _barrel(p: Vector3) -> void:
	add_frustum(p, 0.26, 0.31, 0.4, 8, "wood_plank", Color.WHITE, Basis.IDENTITY, false, false, true)
	add_frustum(p + Vector3(0, 0.4, 0), 0.31, 0.26, 0.4, 8, "wood_plank", Color.WHITE, Basis.IDENTITY, true, false, true)
	add_frustum(p + Vector3(0, 0.08, 0), 0.289, 0.289, 0.06, 8, "iron", Color.WHITE, Basis.IDENTITY, false)
	add_frustum(p + Vector3(0, 0.66, 0), 0.289, 0.289, 0.06, 8, "iron", Color.WHITE, Basis.IDENTITY, false)


# ======================= other meshes =======================
func _build_stool() -> ArrayMesh:
	_begin()
	add_box(Vector3(0, 0.62, 0), Vector3(0.4, 0.06, 0.4), "wood_plank", Color.WHITE, Basis.IDENTITY, ["ny"], true)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(sx * 0.14, 0.295, sz * 0.14), Vector3(0.06, 0.59, 0.06), "rough_beam", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
		add_box(Vector3(sx * 0.14, 0.25, 0), Vector3(0.03, 0.03, 0.22), "rough_beam", Color(0.9, 0.9, 0.9), Basis.IDENTITY, ["pz", "nz"])
	return _finish()


func _build_menu_board() -> ArrayMesh:
	_begin()
	var tilt := deg_to_rad(12.0)
	var bas := Basis(Vector3.RIGHT, -tilt)
	var zf := bas * Vector3.BACK
	var c := Vector3(0, 0.42, 0)
	add_box(c, Vector3(0.6, 0.8, 0.045), "wood_plank", Color.WHITE, bas, ["ny", "nz"], true)
	add_box(c + zf * 0.0305, Vector3(0.46, 0.64, 0.016), "slate", Color.WHITE, bas, ["px", "nx", "py", "ny", "nz"])
	add_beam(Vector3(0, 0.62, -0.07), Vector3(0, 0.0, -0.42), 0.07, 0.04, Vector3.RIGHT, "wood_plank", Color(0.9, 0.9, 0.9), ["pz", "nz"], true)
	return _finish()


# ======================= mesh plumbing =======================
func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)


func _finish() -> ArrayMesh:
	_st.index()
	var mesh := _st.commit()
	if GENERATE_UV2:
		mesh.lightmap_unwrap(Transform3D.IDENTITY, LIGHTMAP_TEXEL)
	return mesh


func _save(mesh: ArrayMesh, file: String) -> int:
	var err := ResourceSaver.save(mesh, OUT_DIR + file)
	if err != OK:
		push_error("save failed %s: %d" % [file, err])
	var arrays := mesh.surface_get_arrays(0)
	return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


func _plane_y(z: float) -> float:
	return RIDGE_H - SLOPE * absf(z)


func _vary(amount: float) -> float:
	return 1.0 + _rng.randf_range(-amount, amount)


func _cell_rect(cell: String) -> Rect2:
	var c: Vector2i = CELLS[cell]
	var o := Vector2(c) * CELL_PX + Vector2(UV_INSET_PX, UV_INSET_PX)
	var s := Vector2(CELL_PX, CELL_PX) - Vector2(UV_INSET_PX, UV_INSET_PX) * 2.0
	return Rect2(o / ATLAS_SIZE, s / ATLAS_SIZE)


func _shade(base: Color, p: Vector3, cell: String) -> Color:
	var c := base
	if not USE_ATLAS:
		c *= CELL_TINT[cell]
	var k := lerpf(0.68, 1.0, clampf(p.y / 0.9, 0.0, 1.0))      # baked AO: darker toward the ground
	if absf(p.x) < HW - 0.1 and p.z < 0.9 and p.z > -HD and p.y < EAVE_H:
		k *= 0.94                                                # and behind the counter
	if cell == "lantern_glass":
		k = 1.0
	return Color(c.r * k, c.g * k, c.b * k, 1.0)


func _vert(p: Vector3, n: Vector3, uv: Vector2, cell: String, col: Color) -> void:
	_st.set_normal(n)
	_st.set_color(_shade(col, p, cell))
	_st.set_uv(uv)
	_st.add_vertex(p)


## a,b,c,d are counter-clockwise as seen from the visible side. The long edge maps to U unless `turn`.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cell: String, col := Color.WHITE, turn := false) -> void:
	var n := (b - a).cross(d - a).normalized()
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var r := _cell_rect(cell)
	var uvs: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var long_ab := (b - a).length() >= (d - a).length()
	if long_ab == turn:
		uvs = [uvs[1], uvs[2], uvs[3], uvs[0]]
	var ps := [a, b, c, d]
	for i in [0, 2, 1, 0, 3, 2]:
		_vert(ps[i], n, r.position + r.size * uvs[i], cell, col)


func _tri(a: Vector3, b: Vector3, c: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, cell: String, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var r := _cell_rect(cell)
	_vert(a, n, r.position + r.size * uva, cell, col)
	_vert(c, n, r.position + r.size * uvc, cell, col)
	_vert(b, n, r.position + r.size * uvb, cell, col)


const _FACES := {
	"pz": [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]],
	"nz": [[1, -1, -1], [-1, -1, -1], [-1, 1, -1], [1, 1, -1]],
	"px": [[1, -1, 1], [1, -1, -1], [1, 1, -1], [1, 1, 1]],
	"nx": [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
	"py": [[-1, 1, 1], [1, 1, 1], [1, 1, -1], [-1, 1, -1]],
	"ny": [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]],
}


## Box with optional hidden-face removal: skip = ["px","nx","py","ny","pz","nz"] (local axes).
func add_box(center: Vector3, size: Vector3, cell: String, col := Color.WHITE, basis := Basis.IDENTITY, skip: Array = [], turn := false) -> void:
	var h := size * 0.5
	for f in _FACES:
		if f in skip:
			continue
		var s: Array = _FACES[f]
		var pts: Array[Vector3] = []
		for v in s:
			pts.append(center + basis * Vector3(v[0] * h.x, v[1] * h.y, v[2] * h.z))
		_quad(pts[0], pts[1], pts[2], pts[3], cell, col, turn)


## Box stretched from a to b. `normal` = local Y (thickness direction `d`), width `w` is local X.
func add_beam(a: Vector3, b: Vector3, w: float, d: float, normal: Vector3, cell: String, col := Color.WHITE, skip: Array = [], turn := false) -> void:
	var z := (b - a).normalized()
	var y := (normal - z * normal.dot(z)).normalized()
	var x := y.cross(z)
	add_box((a + b) * 0.5, Vector3(w, d, a.distance_to(b)), cell, col, Basis(x, y, z), skip, turn)


## Frustum / cylinder (local +Y axis, `basis` rotates it). sides = 8 by default for barrels etc.
func add_frustum(base: Vector3, r0: float, r1: float, h: float, sides: int, cell: String, col := Color.WHITE, basis := Basis.IDENTITY, cap_top := true, cap_bottom := false, turn := false) -> void:
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for i in sides + 1:
		var t := TAU * i / sides
		ring0.append(base + basis * Vector3(cos(t) * r0, 0.0, -sin(t) * r0))
		ring1.append(base + basis * Vector3(cos(t) * r1, h, -sin(t) * r1))
	for i in sides:
		_quad(ring0[i], ring0[i + 1], ring1[i + 1], ring1[i], cell, col, turn)
	var ct := base + basis * Vector3(0, h, 0)
	var cb := base
	for i in sides:
		var t0 := TAU * i / sides
		var t1 := TAU * (i + 1) / sides
		var u0 := Vector2(0.5 + 0.45 * cos(t0), 0.5 - 0.45 * sin(t0))
		var u1 := Vector2(0.5 + 0.45 * cos(t1), 0.5 - 0.45 * sin(t1))
		if cap_top:
			_tri(ct, ring1[i], ring1[i + 1], Vector2(0.5, 0.5), u0, u1, cell, col)
		if cap_bottom:
			_tri(cb, ring0[i + 1], ring0[i], Vector2(0.5, 0.5), u1, u0, cell, col)


## Row of single-plank quads (one visible face only). Normal = along x up.
func add_planks(origin: Vector3, along: Vector3, up: Vector3, count: int, pw: float, h: float, cell: String, col := Color.WHITE, vary := 0.08) -> void:
	for i in count:
		var k := _vary(vary)
		var p0 := origin + along * (pw * i)
		var p1 := p0 + along * pw
		_quad(p0, p1, p1 + up * h, p0 + up * h, cell, Color(col.r * k, col.g * k, col.b * k), true)
