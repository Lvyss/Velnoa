@tool
extends EditorScript
## Smithy (pandai besi) builder. Open in Script Editor and press File > Run (Ctrl+Shift+X).
## Writes smithy_body.res (ONE merged static mesh, one material) to OUT_DIR.

const OUT_DIR := "res://assets/smithy/"
const GENERATE_UV2 := false  # xatlas crashes on this big mesh; split the mesh first if you need a lightmap bake
const LIGHTMAP_TEXEL := 0.25
const USE_ATLAS := true       # false = placeholder: vertex colors carry the cell tint

# ---------------- atlas layout: 512x512, 8x8 cells of 64 px ----------------
const ATLAS_SIZE := 512.0
const CELL_PX := 64.0
const UV_INSET_PX := 0.5
const CELLS := {
	"wood_plank": Vector2i(0, 0), "rough_beam": Vector2i(1, 0), "roof_plank": Vector2i(2, 0), "wood_dark": Vector2i(3, 0),
	"stone_block": Vector2i(4, 0), "stone_floor": Vector2i(5, 0), "stone_brick": Vector2i(3, 3), "stone_dark": Vector2i(7, 0),
	"iron": Vector2i(0, 1), "steel": Vector2i(1, 1), "iron_plate": Vector2i(2, 1), "leather": Vector2i(3, 1),
	"log_end": Vector2i(4, 1), "stump_bark": Vector2i(5, 1), "water": Vector2i(6, 1), "coal": Vector2i(7, 1),
	"fire": Vector2i(0, 2), "ember": Vector2i(1, 2), "rope": Vector2i(2, 2), "clay": Vector2i(3, 2),
	"pot_black": Vector2i(4, 2), "lantern_glass": Vector2i(5, 2), "moss": Vector2i(6, 2), "barrel_stave": Vector2i(7, 2),
	"wood_light": Vector2i(0, 3), "grass": Vector2i(1, 3), "gravel": Vector2i(2, 3),
}
const EMISSIVE := ["fire", "ember", "lantern_glass"]
const CELL_TINT := {
	"wood_plank": Color(0.44, 0.30, 0.18), "rough_beam": Color(0.42, 0.28, 0.17), "roof_plank": Color(0.38, 0.27, 0.17), "wood_dark": Color(0.33, 0.22, 0.14),
	"stone_block": Color(0.36, 0.34, 0.33), "stone_floor": Color(0.54, 0.51, 0.45), "stone_brick": Color(0.42, 0.27, 0.24), "stone_dark": Color(0.27, 0.26, 0.26),
	"iron": Color(0.25, 0.26, 0.31), "steel": Color(0.5, 0.53, 0.58), "iron_plate": Color(0.29, 0.30, 0.35), "leather": Color(0.44, 0.27, 0.16),
	"log_end": Color(0.77, 0.59, 0.38), "stump_bark": Color(0.36, 0.24, 0.16), "water": Color(0.36, 0.5, 0.59), "coal": Color(0.11, 0.1, 0.11),
	"fire": Color(1.0, 0.7, 0.25), "ember": Color(0.9, 0.35, 0.1), "rope": Color(0.69, 0.56, 0.36), "clay": Color(0.56, 0.36, 0.25),
	"pot_black": Color(0.17, 0.17, 0.2), "lantern_glass": Color(1.0, 0.75, 0.31), "moss": Color(0.31, 0.43, 0.17), "barrel_stave": Color(0.51, 0.34, 0.2),
	"wood_light": Color(0.59, 0.42, 0.25), "grass": Color(0.27, 0.47, 0.16), "gravel": Color(0.47, 0.45, 0.42),
}

# ---------------- layout (metres). Front (open side) faces +Z, long axis = X ----------------
const FY := 0.2                 # paving top
const PX0 := -4.9
const PX1 := 4.9
const PZ0 := -2.9
const PZ1 := 2.5
const BT := 0.38                # border stone thickness
const BH := 0.3
# shelter (lean-to, high at the back)
const SXL := -4.25
const SXR := -1.65
const SZF := -0.35
const SZB := -2.55
const SSLOPE := 0.318
# forge + chimney
const FX := -0.6
const FZF := -0.35
const FZB := -2.15
const FW := 1.5
# shed (gable roof, ridge along Z)
const SX0 := 0.65
const SX1 := 4.35
const SZFR := 1.7
const SZBK := -2.75
const SXC := 2.5
const RIDGE := 4.3
const EAVE_TOP := 2.87
const SHSLOPE := (RIDGE - EAVE_TOP) / (SX1 - SXC)

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()
var _bad_winding := 0


func _run() -> void:
	print(build_all())


func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_rng.seed = 7070
	_bad_winding = 0
	var report := {}
	report["body_tris"] = _save(_build_body(), "smithy_body.res")
	report["bad_winding"] = _bad_winding
	return report


func _sh_y(z: float) -> float:
	return 3.0 + SSLOPE * (SZF - z)


func _shed_y(x: float) -> float:
	return RIDGE - SHSLOPE * absf(x - SXC)


func _build_body() -> ArrayMesh:
	_begin()
	_platform()
	_floor_tiles()
	_shelter()
	_shelter_props()
	_forge()
	_forge_props()
	_shed()
	_shed_props()
	_outdoor_props()
	return _finish()


# ======================= platform =======================
func _border_block(c: Vector3, s: Vector3, skip: Array) -> void:
	var k := _vary(0.07)
	var col := Color(k, k, k)
	if _rng.randf() < 0.3:
		col = Color(0.88 * k, 0.96 * k, 0.8 * k)
	add_box(c, s, "stone_floor", col, Basis.IDENTITY, skip, _rng.randf() < 0.5)


func _platform() -> void:
	var x := PX0
	while x < PX1 - 0.05:
		var w := minf(_rng.randf_range(0.55, 0.9), PX1 - x)
		if PX1 - (x + w) < 0.35:
			w = PX1 - x
		_border_block(Vector3(x + w * 0.5, BH * 0.5, PZ1 - BT * 0.5), Vector3(w, BH, BT), ["ny", "px", "nx"])
		_border_block(Vector3(x + w * 0.5, BH * 0.5, PZ0 + BT * 0.5), Vector3(w, BH, BT), ["ny", "px", "nx"])
		x += w
	var z := PZ0 + BT
	while z < PZ1 - BT - 0.05:
		var d := minf(_rng.randf_range(0.55, 0.9), PZ1 - BT - z)
		if PZ1 - BT - (z + d) < 0.35:
			d = PZ1 - BT - z
		_border_block(Vector3(PX0 + BT * 0.5, BH * 0.5, z + d * 0.5), Vector3(BT, BH, d), ["ny", "pz", "nz"])
		_border_block(Vector3(PX1 - BT * 0.5, BH * 0.5, z + d * 0.5), Vector3(BT, BH, d), ["ny", "pz", "nz"])
		z += d


func _floor_tiles() -> void:
	var xmin := PX0 + BT
	var xmax := PX1 - BT
	var zmax := PZ1 - BT
	var z := PZ0 + BT
	while z < zmax - 0.01:
		var d := minf(_rng.randf_range(0.5, 0.75), zmax - z)
		if zmax - (z + d) < 0.3:
			d = zmax - z
		var x := xmin
		while x < xmax - 0.01:
			var w := minf(_rng.randf_range(0.5, 0.95), xmax - x)
			if xmax - (x + w) < 0.35:
				w = xmax - x
			var k := _vary(0.08)
			_quad(Vector3(x, FY, z + d), Vector3(x + w, FY, z + d), Vector3(x + w, FY, z), Vector3(x, FY, z), "stone_floor", Color(k, k, k), _rng.randf() < 0.5, Vector3.UP)
			x += w
		z += d


func _plinth(x: float, z: float, w := 0.44) -> void:
	add_box(Vector3(x, FY + 0.12, z), Vector3(w, 0.24, w), "stone_block", Color(0.9, 0.9, 0.9), Basis.IDENTITY, ["ny"])


func _post(x: float, z: float, y1: float, w := 0.24) -> void:
	var y0 := FY + 0.24
	add_box(Vector3(x, (y0 + y1) * 0.5, z), Vector3(w, y1 - y0, w), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny", "py"])


# ======================= shelter (lean-to) =======================
func _shelter() -> void:
	for x in [SXL, SXR]:
		_plinth(x, SZF)
		_plinth(x, SZB)
		_post(x, SZF, 2.85)
		_post(x, SZB, 3.55)
	# rafters (sloped) + cross beams
	for x in [SXL, SXR]:
		add_beam(Vector3(x, _sh_y(0.1) - 0.17, 0.1), Vector3(x, _sh_y(-2.8) - 0.17, -2.8), 0.2, 0.22, Vector3.RIGHT, "rough_beam")
	for z in [SZF, SZB, -1.45]:
		add_beam(Vector3(SXL + 0.11, _sh_y(z) - 0.17, z), Vector3(SXR - 0.11, _sh_y(z) - 0.17, z), 0.2, 0.22, Vector3.UP, "rough_beam", Color.WHITE, ["pz", "nz"])
	# roof boards on the slope
	var zf2 := 0.15
	var zb2 := -2.85
	var rx0 := -4.55
	var rx1 := -1.4
	var n := 10
	var pw := (rx1 - rx0) / n
	for i in n:
		var xa := rx0 + pw * i
		var k := _vary(0.1)
		_quad(Vector3(xa, _sh_y(zf2), zf2), Vector3(xa + pw, _sh_y(zf2), zf2), Vector3(xa + pw, _sh_y(zb2), zb2), Vector3(xa, _sh_y(zb2), zb2), "roof_plank", Color(k, k, k), true, Vector3.UP)
	var f := Vector3(0, -SSLOPE, 1).normalized()
	var nrm := Vector3(0, 1, SSLOPE).normalized()
	var length := Vector3(0, _sh_y(zb2) - _sh_y(zf2), zb2 - zf2).length()
	var mid := Vector3((rx0 + rx1) * 0.5, (_sh_y(zf2) + _sh_y(zb2)) * 0.5, (zf2 + zb2) * 0.5) - nrm * 0.035
	add_box(mid, Vector3(rx1 - rx0, 0.07, length), "wood_dark", Color(0.9, 0.9, 0.9), Basis(Vector3.RIGHT, nrm, f), ["py"], true)
	# loose patch boards + front fascia lip
	for i in 3:
		var xa := _rng.randf_range(rx0 + 0.2, rx1 - 0.7)
		var za := _rng.randf_range(-2.4, -0.3)
		add_beam(Vector3(xa, _sh_y(za) + 0.025, za), Vector3(xa + 0.45, _sh_y(za) + 0.025, za - 0.0), 0.5, 0.03, Vector3.UP, "roof_plank", Color(0.95, 0.95, 0.95), [], true)
	# iron plates at the joints
	for x in [SXL, SXR]:
		add_box(Vector3(x, _sh_y(SZF) - 0.17, SZF + 0.125), Vector3(0.3, 0.3, 0.03), "iron_plate", Color.WHITE, Basis.IDENTITY, ["nz"])
		add_box(Vector3(x, _sh_y(SZB) - 0.17, SZB + 0.125), Vector3(0.3, 0.3, 0.03), "iron_plate", Color.WHITE, Basis.IDENTITY, ["nz"])
	add_box(Vector3(-2.95, _sh_y(SZF) - 0.17, SZF + 0.125), Vector3(0.26, 0.26, 0.03), "iron_plate", Color.WHITE, Basis.IDENTITY, ["nz"])
	# braces
	for sx in [-1.0, 1.0]:
		var xp: float = SXL if sx < 0.0 else SXR
		var inward: float = -sx
		add_beam(Vector3(xp + inward * 0.12, 1.95, SZF), Vector3(xp + inward * 0.85, _sh_y(SZF) - 0.3, SZF), 0.11, 0.14, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
		add_beam(Vector3(xp + inward * 0.12, 2.6, SZB), Vector3(xp + inward * 0.85, _sh_y(SZB) - 0.3, SZB), 0.11, 0.14, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
		add_beam(Vector3(xp, 1.95, SZF - 0.12), Vector3(xp, _sh_y(SZF - 0.9) - 0.3, SZF - 0.9), 0.11, 0.14, Vector3.RIGHT, "rough_beam", Color.WHITE, ["pz", "nz"])
	# low plank walls: left end + back
	var h := 1.0
	add_planks(Vector3(SXL - 0.1, FY, SZF - 0.12), Vector3(0, 0, -1), Vector3.UP, 10, 2.08 / 10.0, h, "wood_plank", Color(0.95, 0.95, 0.95), 0.1, Vector3(-1, 0, 0))
	add_planks(Vector3(SXL + 0.0, FY, SZF - 0.12), Vector3(0, 0, -1), Vector3.UP, 10, 2.08 / 10.0, h, "wood_plank", Color(0.85, 0.85, 0.85), 0.1, Vector3(1, 0, 0))
	add_beam(Vector3(SXL, FY + h + 0.04, SZB + 0.12), Vector3(SXL, FY + h + 0.04, SZF - 0.12), 0.14, 0.12, Vector3.UP, "rough_beam", Color.WHITE, ["pz", "nz"])
	add_planks(Vector3(SXL + 0.12, FY, SZB - 0.1), Vector3.RIGHT, Vector3.UP, 11, 2.26 / 11.0, 0.95, "wood_plank", Color(0.85, 0.85, 0.85), 0.1, Vector3(0, 0, -1))
	add_planks(Vector3(SXL + 0.12, FY, SZB + 0.02), Vector3.RIGHT, Vector3.UP, 11, 2.26 / 11.0, 0.95, "wood_plank", Color(0.8, 0.8, 0.8), 0.1, Vector3(0, 0, 1))
	add_beam(Vector3(SXL + 0.12, FY + 1.0, SZB - 0.04), Vector3(SXR - 0.12, FY + 1.0, SZB - 0.04), 0.14, 0.14, Vector3.UP, "rough_beam", Color.WHITE, ["pz", "nz"])
	# tool rail at the back with pegs
	add_beam(Vector3(SXL + 0.12, 1.5, SZB + 0.14), Vector3(SXR - 0.12, 1.5, SZB + 0.14), 0.1, 0.07, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
	for x in [-4.0, -3.8, -3.45, -2.9, -3.25, -3.05, -2.85]:
		add_box(Vector3(x, 1.5, SZB + 0.2), Vector3(0.03, 0.03, 0.08), "iron", Color.WHITE, Basis.IDENTITY, ["nz"])


func _hammer(top: Vector3, perp: Vector3, handle := 0.36) -> void:
	add_beam(top, top + Vector3(0, -handle, 0), 0.035, 0.035, perp, "rough_beam", Color.WHITE, ["pz", "nz"])
	add_beam(top + Vector3(0, -handle, 0) - perp * 0.08, top + Vector3(0, -handle, 0) + perp * 0.08, 0.07, 0.075, Vector3.BACK, "iron")


func _pliers(top: Vector3) -> void:
	add_beam(top + Vector3(-0.05, 0, 0), top + Vector3(0.025, -0.5, 0), 0.026, 0.03, Vector3.BACK, "iron", Color.WHITE, ["pz", "nz"])
	add_beam(top + Vector3(0.05, 0, 0), top + Vector3(-0.025, -0.5, 0), 0.026, 0.03, Vector3.BACK, "iron", Color.WHITE, ["pz", "nz"])
	add_box(top + Vector3(0, -0.34, 0), Vector3(0.05, 0.045, 0.04), "iron")


func _pot(p: Vector3, s: float, cell := "pot_black") -> void:
	add_frustum(p, 0.09 * s, 0.12 * s, 0.1 * s, 8, cell, Color.WHITE, Basis.IDENTITY, false)
	add_frustum(p + Vector3(0, 0.1 * s, 0), 0.12 * s, 0.11 * s, 0.03 * s, 8, cell, Color(1.1, 1.1, 1.1).clamp(Color(0, 0, 0), Color(1, 1, 1)), Basis.IDENTITY, true)


func _bowl(p: Vector3, s: float) -> void:
	add_frustum(p, 0.05 * s, 0.11 * s, 0.07 * s, 8, "clay", Color.WHITE, Basis.IDENTITY, false)
	add_frustum(p + Vector3(0, 0.06 * s, 0), 0.1 * s, 0.07 * s, 0.01, 8, "clay", Color(0.7, 0.7, 0.7), Basis.IDENTITY, true)


func _bucket(p: Vector3) -> void:
	add_frustum(p, 0.09, 0.11, 0.24, 8, "wood_plank", Color.WHITE, Basis.IDENTITY, false, false, true)
	add_frustum(p + Vector3(0, 0.1, 0), 0.1, 0.1, 0.03, 8, "iron", Color.WHITE, Basis.IDENTITY, false)
	for i in 4:
		var a := _rng.randf_range(-0.3, 0.3)
		add_beam(p + Vector3(_rng.randf_range(-0.04, 0.04), 0.05, _rng.randf_range(-0.04, 0.04)), p + Vector3(a * 0.3, 0.45, _rng.randf_range(-0.05, 0.05)), 0.02, 0.02, Vector3.BACK, "iron", Color.WHITE, ["pz", "nz"])


func _barrel(p: Vector3, water := false, cell := "barrel_stave") -> void:
	add_frustum(p, 0.26, 0.31, 0.4, 8, cell, Color.WHITE, Basis.IDENTITY, false, false, true)
	add_frustum(p + Vector3(0, 0.4, 0), 0.31, 0.26, 0.4, 8, cell, Color.WHITE, Basis.IDENTITY, not water, false, true)
	add_frustum(p + Vector3(0, 0.08, 0), 0.289, 0.289, 0.06, 8, "iron", Color.WHITE, Basis.IDENTITY, false)
	add_frustum(p + Vector3(0, 0.66, 0), 0.289, 0.289, 0.06, 8, "iron", Color.WHITE, Basis.IDENTITY, false)
	if water:
		add_frustum(p + Vector3(0, 0.8, 0), 0.26, 0.255, -0.12, 8, cell, Color(0.8, 0.8, 0.8), Basis.IDENTITY, false, false, true, "", true)
		add_frustum(p + Vector3(0, 0.7, 0), 0.255, 0.255, 0.002, 8, "water", Color.WHITE, Basis.IDENTITY, true)


func _shelter_props() -> void:
	# tool rack: hammers + pliers
	var ry := 1.5
	var zr := SZB + 0.24
	for x in [-4.0, -3.8, -3.45]:
		_hammer(Vector3(x, ry, zr), Vector3.RIGHT)
	_hammer(Vector3(-2.9, ry, zr), Vector3.RIGHT, 0.34)
	for x in [-3.25, -3.05, -2.85]:
		_pliers(Vector3(x, ry - 0.02, zr))
	# workbench
	var bx := -2.55
	var bz := -1.5
	var top_y := FY + 0.9
	add_box(Vector3(bx, top_y - 0.04, bz), Vector3(1.5, 0.07, 0.74), "wood_plank", Color(1.0, 1.0, 1.0), Basis.IDENTITY, ["ny"], true)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(bx + sx * 0.66, FY + 0.44, bz + sz * 0.29), Vector3(0.09, 0.88, 0.09), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny", "py"])
		add_beam(Vector3(bx + sx * 0.66, FY + 0.3, bz - 0.29), Vector3(bx + sx * 0.66, FY + 0.3, bz + 0.29), 0.05, 0.05, Vector3.UP, "rough_beam", Color.WHITE, ["pz", "nz"])
	add_box(Vector3(bx, FY + 0.3, bz), Vector3(1.32, 0.04, 0.56), "wood_plank", Color(0.9, 0.9, 0.9), Basis.IDENTITY, ["ny"], true)
	# on the bench
	_pliers_flat(Vector3(bx - 0.3, top_y, bz + 0.05))
	_hammer_flat(Vector3(bx + 0.15, top_y, bz + 0.1), 0.6)
	_hammer_flat(Vector3(bx + 0.35, top_y, bz - 0.15), -0.5)
	_bucket(Vector3(bx - 0.62, top_y, bz - 0.2))
	add_box(Vector3(bx + 0.58, top_y + 0.05, bz - 0.15), Vector3(0.14, 0.1, 0.1), "iron")
	add_box(Vector3(bx + 0.58, top_y + 0.12, bz - 0.15), Vector3(0.1, 0.05, 0.08), "iron")
	# under the bench: tools on the shelf
	_hammer_flat(Vector3(bx - 0.3, FY + 0.32, bz), 0.15)
	_hammer_flat(Vector3(bx + 0.1, FY + 0.32, bz + 0.1), -0.25)
	_pliers_flat(Vector3(bx + 0.4, FY + 0.32, bz - 0.1))
	# buckets with rods left of the bench (on the low wall side)
	_bucket(Vector3(-3.95, FY, -1.1))
	_bucket(Vector3(-3.78, FY, -0.7))
	# anvil on stump
	_anvil_stump(Vector3(-3.35, FY, 1.1))
	# water barrel + puddle
	_barrel(Vector3(-4.25, FY, 0.95), true)
	_quad(Vector3(-4.0, FY + 0.003, 0.75), Vector3(-3.55, FY + 0.003, 0.75), Vector3(-3.6, FY + 0.003, 0.4), Vector3(-4.05, FY + 0.003, 0.5), "water", Color(0.9, 0.9, 0.9), false, Vector3.UP)
	# hanging lantern
	_lantern(Vector3(-2.7, 0, SZF - 0.05))
	# tongs standing at the shelter's right post
	_tongs_standing(Vector3(-1.45, FY, 0.0))
	for p in [Vector3(-2.9, FY, 0.85), Vector3(-2.2, FY, 1.2), Vector3(-1.0, FY, 0.9)]:
		add_box(p + Vector3(0, 0.03, 0), Vector3(_rng.randf_range(0.08, 0.14), 0.06, _rng.randf_range(0.07, 0.12)), "gravel", Color.WHITE, Basis(Vector3.UP, _rng.randf() * TAU), ["ny"])


func _pliers_flat(p: Vector3) -> void:
	add_beam(p + Vector3(-0.13, 0.015, -0.05), p + Vector3(0.12, 0.015, 0.0), 0.02, 0.02, Vector3.UP, "iron", Color.WHITE, ["pz", "nz"])
	add_beam(p + Vector3(-0.13, 0.015, 0.05), p + Vector3(0.12, 0.015, 0.0), 0.02, 0.02, Vector3.UP, "iron", Color.WHITE, ["pz", "nz"])


func _hammer_flat(p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	add_beam(p + b * Vector3(-0.17, 0.02, 0), p + b * Vector3(0.17, 0.02, 0), 0.032, 0.032, Vector3.UP, "rough_beam", Color.WHITE, ["pz", "nz"])
	add_box(p + b * Vector3(0.19, 0.04, 0), Vector3(0.07, 0.075, 0.15), "iron", Color.WHITE, b, ["ny"])


func _tongs_standing(p: Vector3) -> void:
	add_beam(p + Vector3(-0.03, 0.0, 0), p + Vector3(0.02, 0.95, 0.0), 0.025, 0.03, Vector3.BACK, "iron", Color.WHITE, ["pz", "nz", "ny"])
	add_beam(p + Vector3(0.04, 0.0, 0), p + Vector3(-0.01, 0.95, 0.0), 0.025, 0.03, Vector3.BACK, "iron", Color.WHITE, ["pz", "nz", "ny"])
	add_box(p + Vector3(0.0, 0.62, 0), Vector3(0.05, 0.04, 0.04), "iron")


func _lantern(p: Vector3) -> void:
	var top := _sh_y(p.z) - 0.28
	add_beam(Vector3(p.x, top, p.z), Vector3(p.x, 2.55, p.z), 0.025, 0.025, Vector3.BACK, "rope", Color.WHITE, ["pz", "nz"])
	add_box(Vector3(p.x, 2.5, p.z), Vector3(0.1, 0.03, 0.1), "iron")
	add_box(Vector3(p.x, 2.12, p.z), Vector3(0.15, 0.035, 0.15), "iron", Color.WHITE, Basis.IDENTITY, ["ny"])
	add_box(Vector3(p.x, 2.25, p.z), Vector3(0.1, 0.22, 0.1), "lantern_glass", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(p.x + sx * 0.06, 2.25, p.z + sz * 0.06), Vector3(0.015, 0.23, 0.015), "iron", Color.WHITE, Basis.IDENTITY, ["py", "ny"])
	add_rect_frustum(Vector3(p.x, 2.365, p.z), Vector2(0.17, 0.17), Vector2(0.04, 0.04), 0.08, "iron", Color.WHITE, Vector3.ZERO, true)


func _anvil_stump(p: Vector3) -> void:
	add_frustum(p, 0.45, 0.34, 0.62, 9, "stump_bark", Color.WHITE, Basis.IDENTITY, true, false, false, "log_end")
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		add_box(p + Vector3(cos(a) * 0.4, 0.07, sin(a) * 0.4), Vector3(0.2, 0.14, 0.12), "stump_bark", Color(0.9, 0.9, 0.9), Basis(Vector3.UP, -a), ["ny"])
	var y := p.y + 0.62
	add_box(Vector3(p.x, y + 0.04, p.z), Vector3(0.34, 0.08, 0.24), "iron", Color.WHITE, Basis.IDENTITY, ["ny"])
	add_box(Vector3(p.x, y + 0.14, p.z), Vector3(0.2, 0.14, 0.17), "iron")
	add_box(Vector3(p.x, y + 0.27, p.z), Vector3(0.58, 0.12, 0.2), "steel", Color(0.55, 0.55, 0.6), Basis.IDENTITY, [])
	# horn (cone along -X)
	add_frustum(Vector3(p.x - 0.29, y + 0.27, p.z), 0.095, 0.02, 0.38, 6, "steel", Color(0.6, 0.6, 0.65), Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 1, 0)), true)
	add_box(Vector3(p.x + 0.34, y + 0.22, p.z), Vector3(0.1, 0.06, 0.16), "iron")
	add_box(Vector3(p.x + 0.12, y + 0.335, p.z + 0.04), Vector3(0.04, 0.012, 0.04), "coal")


## Stone block whose front face keeps horizontal courses even when the face is taller than wide.
func _stone_box(c: Vector3, sz: Vector3, col := Color.WHITE) -> void:
	add_box(c, sz, "stone_block", col, Basis.IDENTITY, ["ny", "pz"])
	var h := sz * 0.5
	var z := c.z + h.z
	_quad(Vector3(c.x - h.x, c.y - h.y, z), Vector3(c.x + h.x, c.y - h.y, z), Vector3(c.x + h.x, c.y + h.y, z), Vector3(c.x - h.x, c.y + h.y, z), "stone_block", col, true)


# ======================= forge + chimney =======================
func _forge() -> void:
	var zc := (FZF + FZB) * 0.5
	var depth := FZF - FZB
	var hearth := 1.3
	var ow := 0.55
	var xl0 := FX - FW * 0.5
	var xr1 := FX + FW * 0.5
	# lower block with the ash-pit arch
	_stone_box(Vector3((xl0 + FX - ow * 0.5) * 0.5, (FY + hearth) * 0.5, zc), Vector3(FX - ow * 0.5 - xl0, hearth - FY, depth))
	_stone_box(Vector3((xr1 + FX + ow * 0.5) * 0.5, (FY + hearth) * 0.5, zc), Vector3(xr1 - FX - ow * 0.5, hearth - FY, depth))
	add_box(Vector3(FX, (1.025 + hearth) * 0.5, zc), Vector3(ow, hearth - 1.025, depth), "stone_block", Color.WHITE, Basis.IDENTITY, ["px", "nx"])
	add_box(Vector3(FX, FY + 0.05, zc), Vector3(ow, 0.1, depth), "stone_dark", Color(0.7, 0.7, 0.7), Basis.IDENTITY, ["ny", "px", "nx", "py"])
	_quad(Vector3(FX - ow * 0.5, FY + 0.1, FZF), Vector3(FX + ow * 0.5, FY + 0.1, FZF), Vector3(FX + ow * 0.5, FY + 0.1, FZF - 0.9), Vector3(FX - ow * 0.5, FY + 0.1, FZF - 0.9), "coal", Color.WHITE, false, Vector3.UP)
	_quad(Vector3(FX - ow * 0.5, FY + 0.1, FZF - 0.9), Vector3(FX + ow * 0.5, FY + 0.1, FZF - 0.9), Vector3(FX + ow * 0.5, 1.025, FZF - 0.9), Vector3(FX - ow * 0.5, 1.025, FZF - 0.9), "ember", Color.WHITE, false, Vector3.BACK)
	add_arch(Vector3(FX, 0.75, FZF + 0.05), ow * 0.5, ow * 0.5 + 0.17, 0.34, 7, "stone_block", Color(0.85, 0.85, 0.85), "stone_brick")
	for sx in [-1.0, 1.0]:
		add_box(Vector3(FX + sx * (ow * 0.5 + 0.085), (0.3 + 0.75) * 0.5 - 0.05, FZF + 0.03), Vector3(0.17, 0.5, 0.3), "stone_block", Color(0.85, 0.85, 0.85), Basis.IDENTITY, ["py", "ny"])
	# hearth lip
	add_box(Vector3(FX, hearth - 0.06, FZF + 0.1), Vector3(1.7, 0.12, 0.5), "stone_floor", Color(0.85, 0.85, 0.85), Basis.IDENTITY, ["ny"], true)
	# upper fire alcove
	var aw := 0.95
	var spring := 1.78
	var atop := 2.255
	_stone_box(Vector3(xl0 + (FW * 0.5 - aw * 0.5) * 0.5, (hearth + atop) * 0.5, zc), Vector3(FW * 0.5 - aw * 0.5, atop - hearth, depth))
	_stone_box(Vector3(xr1 - (FW * 0.5 - aw * 0.5) * 0.5, (hearth + atop) * 0.5, zc), Vector3(FW * 0.5 - aw * 0.5, atop - hearth, depth))
	add_box(Vector3(FX, (atop + 2.5) * 0.5, zc), Vector3(FW, 2.5 - atop, depth), "stone_block", Color(0.9, 0.9, 0.9), Basis.IDENTITY, ["ny"])
	add_box(Vector3(FX, (hearth + atop) * 0.5, (FZB + FZF - 0.8) * 0.5), Vector3(aw, atop - hearth, FZF - 0.8 - FZB), "stone_brick", Color(0.7, 0.7, 0.7), Basis.IDENTITY, ["ny", "px", "nx", "py"])
	add_arch(Vector3(FX, spring, FZF + 0.04), aw * 0.5, aw * 0.5 + 0.2, 0.4, 9, "stone_block", Color(0.9, 0.9, 0.9), "stone_brick")
	# tunnel ceiling behind the arch ring
	var segs := 8
	for i in segs:
		var a0 := PI * i / segs
		var a1 := PI * (i + 1) / segs
		var c0 := Vector3(FX + cos(a0) * aw * 0.5, spring + sin(a0) * aw * 0.5, FZF - 0.36)
		var c1 := Vector3(FX + cos(a1) * aw * 0.5, spring + sin(a1) * aw * 0.5, FZF - 0.36)
		var mid_dir := Vector3(-cos((a0 + a1) * 0.5), -sin((a0 + a1) * 0.5), 0)
		_quad(c0, c1, c1 + Vector3(0, 0, -0.44), c0 + Vector3(0, 0, -0.44), "stone_brick", Color(0.6, 0.6, 0.6), false, mid_dir)
	# coal bed, glowing coals, flames
	_quad(Vector3(FX - aw * 0.5, hearth, FZF + 0.05), Vector3(FX + aw * 0.5, hearth, FZF + 0.05), Vector3(FX + aw * 0.5, hearth, FZF - 0.8), Vector3(FX - aw * 0.5, hearth, FZF - 0.8), "coal", Color.WHITE, false, Vector3.UP)
	for i in 14:
		var cp := Vector3(FX + _rng.randf_range(-0.38, 0.38), hearth + 0.035, FZF - _rng.randf_range(0.1, 0.7))
		add_box(cp, Vector3(_rng.randf_range(0.08, 0.14), _rng.randf_range(0.05, 0.1), _rng.randf_range(0.08, 0.12)), "coal" if _rng.randf() < 0.5 else "ember", Color.WHITE, Basis(Vector3.UP, _rng.randf() * TAU), ["ny"])
	for i in 6:
		var fp := Vector3(FX + _rng.randf_range(-0.28, 0.28), hearth + 0.08, FZF - _rng.randf_range(0.25, 0.6))
		var tilt := Basis(Vector3.BACK, _rng.randf_range(-0.25, 0.25)) * Basis(Vector3.RIGHT, _rng.randf_range(-0.2, 0.2))
		add_frustum(fp, _rng.randf_range(0.07, 0.11), 0.012, _rng.randf_range(0.28, 0.6), 5, "fire", Color.WHITE, tilt, false)
	# hood: three stepped courses into the shaft
	var shaft_z := zc - 0.33
	var c := Vector3(FX, 2.5, zc)
	add_rect_frustum(c, Vector2(FW, depth), Vector2(1.18, 1.5), 0.4, "stone_block", Color(0.85, 0.85, 0.85), Vector3(0, 0, -0.08))
	add_rect_frustum(c + Vector3(0, 0.4, -0.08), Vector2(1.18, 1.5), Vector2(0.92, 1.1), 0.4, "stone_block", Color(0.78, 0.78, 0.78), Vector3(0, 0, -0.15))
	add_rect_frustum(c + Vector3(0, 0.8, -0.23), Vector2(0.92, 1.1), Vector2(0.82, 0.82), 0.35, "stone_dark", Color(0.85, 0.85, 0.85), Vector3(0, 0, -0.1))
	# shaft courses
	var y := 3.65
	for i in 3:
		var jx := _rng.randf_range(-0.015, 0.015)
		var jz := _rng.randf_range(-0.015, 0.015)
		var kk := 0.8 - 0.05 * i
		add_box(Vector3(FX + jx, y + 0.1415, shaft_z + jz), Vector3(0.82, 0.283, 0.82), "stone_block" if i != 1 else "stone_dark", Color(kk, kk, kk), Basis.IDENTITY, ["ny", "py"])
		y += 0.283
	add_box(Vector3(FX, y + 0.1, shaft_z), Vector3(1.0, 0.2, 1.0), "stone_dark", Color(0.8, 0.8, 0.8), Basis.IDENTITY, ["ny"])
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(FX + sx * 0.36, y + 0.29, shaft_z + sz * 0.36), Vector3(0.28, 0.18, 0.28), "stone_dark", Color(0.75, 0.75, 0.75), Basis.IDENTITY, ["ny"])
	_quad(Vector3(FX - 0.22, y + 0.2, shaft_z + 0.22), Vector3(FX + 0.22, y + 0.2, shaft_z + 0.22), Vector3(FX + 0.22, y + 0.2, shaft_z - 0.22), Vector3(FX - 0.22, y + 0.2, shaft_z - 0.22), "coal", Color(0.5, 0.5, 0.5), false, Vector3.UP)
	# protruding stones on the shaft and hood (rough masonry)
	for i in 30:
		var side := _rng.randi() % 4
		var yy := _rng.randf_range(2.6, 4.45)
		var half := 0.41
		var wx := 0.82
		if yy < 3.65:
			half = lerpf(0.75, 0.41, clampf((yy - 2.5) / 1.15, 0.0, 1.0))
			wx = half * 2.0
		var cell := "stone_block"
		var r := _rng.randf()
		if r < 0.25:
			cell = "stone_brick"
		elif r < 0.5:
			cell = "stone_dark"
		var along := _rng.randf_range(-half * 0.8, half * 0.8)
		var sz := Vector3(_rng.randf_range(0.14, 0.24), _rng.randf_range(0.1, 0.16), 0.07)
		var pos := Vector3.ZERO
		var bas := Basis.IDENTITY
		var zc2 := shaft_z if yy > 3.65 else zc - 0.1
		match side:
			0: pos = Vector3(FX + along, yy, zc2 + half + 0.02)
			1:
				pos = Vector3(FX + along, yy, zc2 - half - 0.02)
				bas = Basis(Vector3.UP, PI)
			2:
				pos = Vector3(FX + half + 0.02, yy, zc2 + along)
				bas = Basis(Vector3.UP, PI * 0.5)
			3:
				pos = Vector3(FX - half - 0.02, yy, zc2 + along)
				bas = Basis(Vector3.UP, -PI * 0.5)
		if yy > 2.6 and yy < 3.6 and side < 2:
			continue
		add_box(pos, sz, cell, Color(_vary(0.1), _vary(0.1), _vary(0.1)).clamp(Color(0, 0, 0), Color(1, 1, 1)), bas, ["nz"])


func _forge_props() -> void:
	# bellows left of the forge
	var bp := Vector3(-1.5, FY, -1.3)
	for sz in [-1.0, 1.0]:
		add_box(bp + Vector3(0, 0.2, sz * 0.2), Vector3(0.08, 0.4, 0.06), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny"])
	add_box(bp + Vector3(0.0, 0.41, 0), Vector3(0.62, 0.05, 0.5), "wood_light", Color(0.85, 0.85, 0.85), Basis.IDENTITY, ["ny"], true)
	var tilt := Basis(Vector3.BACK, 0.35)
	add_box(bp + Vector3(-0.05, 0.62, 0), Vector3(0.62, 0.05, 0.48), "wood_light", Color(0.9, 0.9, 0.9), tilt, ["ny"], true)
	add_rect_frustum(bp + Vector3(0.28, 0.43, 0), Vector2(0.16, 0.46), Vector2(0.2, 0.46), 0.15, "leather", Color.WHITE, Vector3(-0.26, 0.0, 0))
	add_rect_frustum(bp + Vector3(0.0, 0.43, 0), Vector2(0.44, 0.46), Vector2(0.5, 0.46), 0.16, "leather", Color(0.9, 0.9, 0.9), Vector3(-0.1, 0.03, 0))
	add_beam(bp + Vector3(0.28, 0.5, 0), bp + Vector3(0.62, 0.62, 0), 0.05, 0.05, Vector3.UP, "iron", Color.WHITE, ["nz"])
	add_beam(bp + Vector3(-0.35, 0.66, 0), bp + Vector3(-0.72, 1.0, 0), 0.04, 0.05, Vector3.BACK, "rough_beam", Color.WHITE, ["pz"])
	# poker / shovel leaning on the right side of the forge, tongs hanging on the left
	add_beam(Vector3(0.38, FY, -0.45), Vector3(0.21, 1.55, -0.6), 0.03, 0.03, Vector3.BACK, "iron", Color.WHITE, ["ny"])
	add_beam(Vector3(0.46, FY, -0.5), Vector3(0.22, 1.5, -0.75), 0.035, 0.03, Vector3.BACK, "iron", Color.WHITE, ["ny"])
	add_box(Vector3(0.5, FY + 0.12, -0.45), Vector3(0.16, 0.24, 0.02), "iron", Color.WHITE, Basis(Vector3.BACK, 0.18), ["ny"])
	for p in [Vector3(-0.2, FY, 0.25), Vector3(0.1, FY, 0.4), Vector3(-0.45, FY, 0.15), Vector3(0.0, FY, 0.18), Vector3(-0.3, FY, 0.5)]:
		add_box(p + Vector3(0, 0.01, 0), Vector3(_rng.randf_range(0.05, 0.1), 0.02, _rng.randf_range(0.04, 0.08)), "coal", Color.WHITE, Basis(Vector3.UP, _rng.randf() * TAU), ["ny"])


# ======================= shed =======================
func _shed() -> void:
	for x in [SX0, SX1]:
		_plinth(x, SZFR, 0.46)
		_plinth(x, SZBK, 0.46)
		_post(x, SZFR, 2.68, 0.26)
		_post(x, SZBK, 2.68, 0.26)
	# wall plates + ties
	for x in [SX0, SX1]:
		add_beam(Vector3(x, EAVE_TOP - 0.11, SZBK - 0.2), Vector3(x, EAVE_TOP - 0.11, SZFR + 0.4), 0.22, 0.24, Vector3.RIGHT, "rough_beam")
	add_beam(Vector3(SX0 - 0.25, EAVE_TOP - 0.11, SZFR), Vector3(SX1 + 0.25, EAVE_TOP - 0.11, SZFR), 0.22, 0.24, Vector3.BACK, "rough_beam", Color.WHITE, ["ny"])
	add_beam(Vector3(SX0 + 0.13, EAVE_TOP - 0.11, SZBK), Vector3(SX1 - 0.13, EAVE_TOP - 0.11, SZBK), 0.22, 0.24, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
	# front gable truss
	var xc := SXC
	add_box(Vector3(xc, (EAVE_TOP + _shed_y(xc) - 0.12) * 0.5, SZFR), Vector3(0.2, _shed_y(xc) - 0.12 - EAVE_TOP, 0.2), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny", "py"])
	for sx in [-1.0, 1.0]:
		var xe: float = xc + sx * (SX1 - SXC + 0.2)
		add_beam(Vector3(xe, _shed_y(xe) - 0.11, SZFR), Vector3(xc, _shed_y(xc) - 0.13, SZFR), 0.17, 0.2, Vector3.BACK, "rough_beam", Color.WHITE, ["pz"])
		add_beam(Vector3(xc + sx * 0.12, EAVE_TOP + 0.12, SZFR), Vector3(xc + sx * 1.0, _shed_y(xc + sx * 1.0) - 0.22, SZFR), 0.13, 0.16, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
		var xp: float = SX0 if sx < 0.0 else SX1
		add_beam(Vector3(xp - sx * 0.12, 1.95, SZFR), Vector3(xp - sx * 0.95, EAVE_TOP - 0.2, SZFR), 0.12, 0.15, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
		add_beam(Vector3(xp, 1.95, SZFR - 0.13), Vector3(xp, EAVE_TOP - 0.2, SZFR - 0.95), 0.12, 0.15, Vector3.RIGHT, "rough_beam", Color.WHITE, ["pz", "nz"])
		add_box(Vector3(xe, EAVE_TOP - 0.11, SZFR), Vector3(0.1, 0.24, 0.24), "log_end", Color.WHITE, Basis.IDENTITY, [])
		add_box(Vector3(xp, EAVE_TOP - 0.11, SZFR + 0.13), Vector3(0.3, 0.3, 0.03), "iron_plate", Color.WHITE, Basis.IDENTITY, ["nz"])
	# back gable filled with planks (inside + outside)
	var n := 15
	var pw := (SX1 - SX0 - 0.26) / n
	for i in n:
		var xa := SX0 + 0.13 + pw * i
		var xm := xa + pw * 0.5
		var hh := _shed_y(xm) - 0.2 - EAVE_TOP
		var k := _vary(0.1)
		_quad(Vector3(xa, EAVE_TOP, SZBK + 0.04), Vector3(xa + pw, EAVE_TOP, SZBK + 0.04), Vector3(xa + pw, EAVE_TOP + hh, SZBK + 0.04), Vector3(xa, EAVE_TOP + hh, SZBK + 0.04), "wood_dark", Color(k, k, k), true, Vector3.BACK)
		_quad(Vector3(xa, EAVE_TOP, SZBK - 0.07), Vector3(xa + pw, EAVE_TOP, SZBK - 0.07), Vector3(xa + pw, EAVE_TOP + hh, SZBK - 0.07), Vector3(xa, EAVE_TOP + hh, SZBK - 0.07), "wood_plank", Color(k, k, k), true, Vector3.FORWARD)
	# walls: back (full), right (full), left (half)
	var wh := EAVE_TOP - 0.2 - 0.11
	add_planks(Vector3(SX0 + 0.13, FY, SZBK + 0.04), Vector3.RIGHT, Vector3.UP, 17, (SX1 - SX0 - 0.26) / 17.0, wh, "wood_dark", Color(0.8, 0.8, 0.8), 0.1, Vector3.BACK)
	add_planks(Vector3(SX0 + 0.13, FY, SZBK - 0.07), Vector3.RIGHT, Vector3.UP, 17, (SX1 - SX0 - 0.26) / 17.0, wh, "wood_plank", Color.WHITE, 0.1, Vector3.FORWARD)
	_side_wall(1.0, SZBK + 0.13, SZFR - 0.13)
	_side_wall(-1.0, SZBK + 0.13, 0.2)
	# ridge, roof slabs, planks
	add_beam(Vector3(xc, RIDGE + 0.05, SZBK - 0.45), Vector3(xc, RIDGE + 0.05, SZFR + 0.55), 0.3, 0.24, Vector3.RIGHT, "rough_beam", Color(0.95, 0.95, 0.95))
	var zlo := SZBK - 0.35
	var zhi := SZFR + 0.5
	var cnt := 16
	var zp := (zhi - zlo) / cnt
	for sx in [-1.0, 1.0]:
		var xe: float = xc + sx * 2.25
		var nrm := Vector3(SHSLOPE * sx, 1, 0).normalized()
		for i in cnt:
			var z0 := zlo + zp * i
			var k := _vary(0.12)
			_quad(Vector3(xc, RIDGE, z0), Vector3(xe, _shed_y(xe), z0), Vector3(xe, _shed_y(xe), z0 + zp), Vector3(xc, RIDGE, z0 + zp), "roof_plank", Color(k, k, k), true, Vector3.UP)
		add_beam(Vector3(xc, RIDGE, (zlo + zhi) * 0.5) - nrm * 0.05, Vector3(xe, _shed_y(xe), (zlo + zhi) * 0.5) - nrm * 0.05, zhi - zlo, 0.1, nrm, "wood_dark", Color(0.85, 0.85, 0.85), ["py", "nx", "px"], true)
		for i in 5:
			var zz := _rng.randf_range(zlo + 0.3, zhi - 0.6)
			var xa := _rng.randf_range(0.6, 1.8)
			var a := Vector3(xc + sx * xa, _shed_y(xc + sx * xa), zz) + nrm * 0.02
			var b := Vector3(xc + sx * (xa + 1.0), _shed_y(xc + sx * (xa + 1.0)), zz) + nrm * 0.02
			add_beam(a, b, 0.3, 0.035, nrm, "roof_plank", Color(0.9, 0.9, 0.9), [], true)
		# rafters under the roof
		for z in [-1.8, -0.4, 1.0]:
			add_beam(Vector3(xc + sx * 0.1, _shed_y(xc + sx * 0.1) - 0.2, z), Vector3(xe, _shed_y(xe) - 0.2, z), 0.14, 0.15, nrm, "rough_beam", Color(0.85, 0.85, 0.85), ["pz", "nz"])


func _side_wall(sx: float, z0: float, z1: float) -> void:
	var x: float = SX1 if sx > 0.0 else SX0
	var len := z1 - z0
	var wh := EAVE_TOP - 0.2 - 0.11
	var n := int(len / 0.22)
	var pw := len / n
	# inside (vertical planks) and outside (vertical lower, horizontal upper panels)
	add_planks(Vector3(x - sx * 0.0, FY, z0), Vector3(0, 0, 1), Vector3.UP, n, pw, wh, "wood_plank", Color(0.82, 0.82, 0.82), 0.1, Vector3(-sx, 0, 0))
	var xo := x + sx * 0.08
	add_planks(Vector3(xo, FY, z0), Vector3(0, 0, 1), Vector3.UP, n, pw, 1.0, "wood_plank", Color.WHITE, 0.1, Vector3(sx, 0, 0))
	add_planks(Vector3(xo, FY + 1.1, z0), Vector3(0, 1, 0), Vector3(0, 0, 1), 6, (wh - 1.1) / 6.0, len, "wood_dark", Color(1, 1, 1), 0.1, Vector3(sx, 0, 0))
	var nrm := Vector3(sx, 0, 0)
	add_beam(Vector3(xo, FY + 1.05, z0), Vector3(xo, FY + 1.05, z1), 0.13, 0.08, nrm, "rough_beam", Color.WHITE, ["pz", "nz"])
	var studs: Array[float] = [z0 + len * 0.28, z0 + len * 0.6]
	for zs in studs:
		add_beam(Vector3(xo, FY, zs), Vector3(xo, EAVE_TOP - 0.2, zs), 0.13, 0.08, nrm, "rough_beam", Color.WHITE, ["pz", "nz", "ny"])
		for yy in [0.45, 2.0]:
			add_box(Vector3(xo + sx * 0.04, yy, zs), Vector3(0.03, 0.5, 0.1), "iron_plate", Color.WHITE, Basis.IDENTITY, [])
	for zs in [z0 + 0.05, z1 - 0.05]:
		var dirc := 1.0 if zs < (z0 + z1) * 0.5 else -1.0
		add_beam(Vector3(xo, 1.9, zs), Vector3(xo, EAVE_TOP - 0.2, zs + dirc * 0.8), 0.11, 0.08, nrm, "rough_beam", Color.WHITE, ["pz", "nz"])


# ======================= shed props =======================
func _crate(c: Vector3, s: float, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	add_box(c, Vector3(s, s, s), "wood_light", Color(0.95, 0.95, 0.95), b, ["ny"], true)
	var h := s * 0.5
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(c + b * Vector3(sx * h, 0, sz * h), Vector3(0.05, s + 0.02, 0.05), "rough_beam", Color(0.85, 0.85, 0.85), b, ["ny"])
	for sg in [-1.0, 1.0]:
		add_beam(c + b * Vector3(-h * 0.85, -h * 0.85, sg * (h + 0.015)), c + b * Vector3(h * 0.85, h * 0.85, sg * (h + 0.015)), 0.06, 0.025, b * Vector3.BACK, "rough_beam", Color(0.85, 0.85, 0.85), ["pz", "nz", "ny"])


func _sword(base: Vector3, tilt: float, side: float) -> void:
	var b := Basis(Vector3.BACK, tilt) * Basis(Vector3.RIGHT, side)
	add_box(base + b * Vector3(0, 0.55, 0), Vector3(0.055, 0.9, 0.014), "steel", Color.WHITE, b, ["ny"])
	add_box(base + b * Vector3(0, 0.1, 0), Vector3(0.26, 0.035, 0.045), "iron", Color.WHITE, b)
	add_box(base + b * Vector3(0, -0.03, 0), Vector3(0.04, 0.2, 0.04), "leather", Color.WHITE, b, ["ny"])
	add_box(base + b * Vector3(0, -0.14, 0), Vector3(0.06, 0.05, 0.06), "iron", Color.WHITE, b)


func _spear(base: Vector3, top: Vector3) -> void:
	add_beam(base, top, 0.035, 0.035, Vector3.BACK, "rough_beam", Color.WHITE, ["pz"])
	var d := (top - base).normalized()
	var bas := Basis(d.cross(Vector3.BACK).normalized(), d, Vector3.BACK)
	add_rect_frustum(top, Vector2(0.075, 0.015), Vector2(0.012, 0.012), 0.3, "steel", Color.WHITE, Vector3.ZERO, false)


func _armor_stand(p: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	add_box(p + b * Vector3(0, 0.03, 0), Vector3(0.55, 0.06, 0.08), "rough_beam", Color.WHITE, b, ["ny"])
	add_box(p + b * Vector3(0, 0.03, 0), Vector3(0.08, 0.06, 0.55), "rough_beam", Color.WHITE, b, ["ny"])
	add_box(p + b * Vector3(0, 0.55, 0), Vector3(0.06, 1.0, 0.06), "rough_beam", Color.WHITE, b, ["ny"])
	add_box(p + b * Vector3(0, 1.0, 0), Vector3(0.6, 0.045, 0.05), "rough_beam", Color.WHITE, b)
	# chest plate (tapered), belt, shoulders, gorget
	var bw := b
	add_rect_frustum(p + Vector3(0, 0.6, 0), Vector2(0.4, 0.26), Vector2(0.5, 0.3), 0.42, "steel", Color(0.85, 0.85, 0.9), Vector3.ZERO, true)
	add_box(p + Vector3(0, 0.6, 0), Vector3(0.42, 0.07, 0.28), "leather", Color.WHITE)
	for sx in [-1.0, 1.0]:
		add_frustum(p + b * Vector3(sx * 0.29, 0.98, 0), 0.1, 0.07, 0.1, 6, "steel", Color(0.8, 0.8, 0.85), Basis(Vector3.BACK, sx * 0.4), true)
	add_frustum(p + Vector3(0, 1.02, 0), 0.1, 0.075, 0.1, 6, "steel", Color(0.8, 0.8, 0.85), Basis.IDENTITY, true)
	add_box(p + Vector3(0, 0.78, 0.0), Vector3(0.3, 0.2, 0.31), "iron_plate", Color(0.8, 0.8, 0.8), Basis.IDENTITY, ["py"])


func _helmet(p: Vector3) -> void:
	add_frustum(p, 0.115, 0.095, 0.15, 8, "steel", Color(0.85, 0.85, 0.9), Basis.IDENTITY, false)
	add_frustum(p + Vector3(0, 0.15, 0), 0.095, 0.03, 0.07, 8, "steel", Color(0.9, 0.9, 0.95), Basis.IDENTITY, true)
	add_box(p + Vector3(0, 0.1, 0.1), Vector3(0.12, 0.025, 0.01), "coal", Color.WHITE, Basis.IDENTITY, ["nz"])


func _shed_props() -> void:
	var zb := SZBK + 0.04
	# frying pans + rail on the back wall (left)
	add_beam(Vector3(1.0, 1.75, zb + 0.04), Vector3(2.0, 1.75, zb + 0.04), 0.07, 0.05, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
	for x in [1.25, 1.65]:
		add_beam(Vector3(x, 1.75, zb + 0.08), Vector3(x, 1.4, zb + 0.08), 0.02, 0.02, Vector3.RIGHT, "iron", Color.WHITE, ["pz", "nz"])
		add_frustum(Vector3(x, 1.05, zb + 0.07), 0.15, 0.17, 0.035, 10, "pot_black", Color.WHITE, Basis(Vector3.RIGHT, PI * 0.5), true)
	# shelf unit with pots and bowls
	var sx0 := 2.0
	var sw := 1.15
	for dx in [-sw * 0.5, sw * 0.5]:
		add_box(Vector3(sx0 + dx + 0.5, FY + 1.0, zb + 0.26), Vector3(0.06, 2.0, 0.44), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny", "nz"])
	var ys: Array[float] = [0.55, 1.0, 1.45, 1.9]
	for y in ys:
		add_box(Vector3(sx0 + 0.5, FY + y, zb + 0.26), Vector3(sw, 0.045, 0.44), "wood_plank", Color(0.9, 0.9, 0.9), Basis.IDENTITY, ["ny", "nz"], true)
	var cx := sx0 + 0.5
	_pot(Vector3(cx - 0.35, FY + 0.575, zb + 0.28), 1.2)
	_pot(Vector3(cx + 0.1, FY + 0.575, zb + 0.28), 0.8)
	_bowl(Vector3(cx + 0.38, FY + 0.575, zb + 0.28), 1.0)
	_bowl(Vector3(cx - 0.3, FY + 1.025, zb + 0.28), 1.2)
	_bowl(Vector3(cx - 0.3, FY + 1.06, zb + 0.28), 1.0)
	_pot(Vector3(cx + 0.2, FY + 1.025, zb + 0.28), 0.9)
	_pot(Vector3(cx + 0.4, FY + 1.025, zb + 0.28), 0.6)
	_pot(Vector3(cx - 0.4, FY + 1.475, zb + 0.28), 0.7)
	_pot(Vector3(cx - 0.15, FY + 1.475, zb + 0.28), 0.7)
	_pot(Vector3(cx + 0.35, FY + 1.475, zb + 0.28), 1.0)
	_pot(Vector3(cx + 0.0, FY + 1.925, zb + 0.28), 1.6)
	# crates, ingots, barrel, logs, firewood crate
	_crate(Vector3(1.2, FY + 0.4, zb + 0.55), 0.8, 0.08)
	_crate(Vector3(1.22, FY + 1.05, zb + 0.55), 0.5, -0.15)
	for r in 3:
		for i in 3 - r:
			add_box(Vector3(1.55 + 0.17 * i + 0.085 * r, FY + 0.05 + 0.1 * r, -1.55), Vector3(0.32, 0.1, 0.18), "steel", Color(0.8, 0.8, 0.85), Basis.IDENTITY, ["ny"])
	_barrel(Vector3(3.15, FY, zb + 0.45))
	var lb := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	var rows: Array = [[FY + 0.1, [1.0, 1.2, 1.4, 1.6]], [FY + 0.27, [1.1, 1.3, 1.5]], [FY + 0.44, [1.2, 1.4]]]
	for row in rows:
		for x in row[1]:
			add_frustum(Vector3(x, row[0], -0.35), 0.1, 0.1, 1.05, 6, "wood_dark", Color(_vary(0.12), _vary(0.12), _vary(0.12)).clamp(Color(0, 0, 0), Color(1, 1, 1)), lb, true, true, false, "log_end")
	# firewood crate
	var fc := Vector3(2.2, FY, 0.9)
	add_box(fc + Vector3(0, 0.03, 0), Vector3(0.7, 0.06, 0.5), "wood_light", Color(0.9, 0.9, 0.9), Basis.IDENTITY, ["ny"], true)
	for sz in [-1.0, 1.0]:
		add_box(fc + Vector3(0, 0.25, sz * 0.23), Vector3(0.7, 0.4, 0.04), "wood_light", Color(0.95, 0.95, 0.95), Basis.IDENTITY, [], true)
	for sx in [-1.0, 1.0]:
		add_box(fc + Vector3(sx * 0.33, 0.25, 0), Vector3(0.04, 0.4, 0.42), "wood_light", Color(0.9, 0.9, 0.9), Basis.IDENTITY, ["pz", "nz"], true)
	for i in 6:
		var lx := -0.22 + 0.15 * (i % 3)
		var lz := -0.1 + 0.2 * (i / 3)
		add_frustum(fc + Vector3(lx, 0.06, lz), 0.065, 0.065, _rng.randf_range(0.34, 0.5), 6, "wood_dark", Color.WHITE, Basis(Vector3.BACK, _rng.randf_range(-0.15, 0.15)), true, false, false, "log_end")
	# weapon rack: swords, spears, round shield
	var rp := Vector3(3.1, FY, -0.7)
	for sx in [-1.0, 1.0]:
		add_beam(rp + Vector3(sx * 0.45, 0.0, 0), rp + Vector3(sx * 0.4, 1.15, 0), 0.06, 0.06, Vector3.BACK, "rough_beam", Color.WHITE, ["ny"])
		add_box(rp + Vector3(sx * 0.42, 0.04, 0), Vector3(0.1, 0.07, 0.5), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny"])
	add_beam(rp + Vector3(-0.45, 0.5, 0), rp + Vector3(0.45, 0.5, 0), 0.05, 0.05, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
	add_beam(rp + Vector3(-0.43, 0.9, 0), rp + Vector3(0.43, 0.9, 0), 0.05, 0.05, Vector3.BACK, "rough_beam", Color.WHITE, ["pz", "nz"])
	_sword(rp + Vector3(-0.28, 0.62, 0.02), 0.04, 0.0)
	_sword(rp + Vector3(-0.14, 0.62, -0.02), -0.02, 0.0)
	_spear(rp + Vector3(0.12, 0.0, -0.05), rp + Vector3(0.07, 1.85, -0.05))
	_spear(rp + Vector3(0.32, 0.0, -0.05), rp + Vector3(0.27, 1.9, -0.05))
	add_frustum(rp + Vector3(0.18, 0.55, 0.24), 0.36, 0.34, 0.04, 12, "wood_light", Color(0.9, 0.9, 0.9), Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.RIGHT, 0.0), true, true, false, "iron_plate")
	# armor stands, helmets, greaves
	_armor_stand(Vector3(3.7, FY, -0.9), 0.3)
	_armor_stand(Vector3(4.02, FY, -1.1), -0.15)
	add_box(Vector3(4.05, 1.85, -2.45), Vector3(0.7, 0.04, 0.3), "wood_plank", Color.WHITE, Basis.IDENTITY, ["ny"], true)
	add_beam(Vector3(3.8, 1.7, -2.6), Vector3(3.8, 1.83, -2.35), 0.04, 0.04, Vector3.RIGHT, "rough_beam", Color.WHITE, ["pz", "nz"])
	add_beam(Vector3(4.3, 1.7, -2.6), Vector3(4.3, 1.83, -2.35), 0.04, 0.04, Vector3.RIGHT, "rough_beam", Color.WHITE, ["pz", "nz"])
	_helmet(Vector3(3.85, 1.87, -2.5))
	_helmet(Vector3(4.15, 1.87, -2.5))
	add_box(Vector3(3.8, FY + 0.02, 0.35), Vector3(0.4, 0.04, 0.06), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny"])
	add_box(Vector3(3.8, FY + 0.02, 0.35), Vector3(0.06, 0.04, 0.4), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny"])
	add_box(Vector3(3.8, FY + 0.3, 0.35), Vector3(0.04, 0.55, 0.04), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny"])
	for sg in [-1.0, 1.0]:
		add_rect_frustum(Vector3(3.8 + sg * 0.09, FY + 0.12, 0.35), Vector2(0.09, 0.1), Vector2(0.13, 0.13), 0.42, "steel", Color(0.8, 0.8, 0.85), Vector3.ZERO, true)
	# spare hooks / coil of rope on the right wall
	add_frustum(Vector3(4.2, FY + 1.3, 0.5), 0.12, 0.12, 0.05, 8, "rope", Color.WHITE, Basis(Vector3.BACK, PI * 0.5), false)


# ======================= outside scatter =======================
func _outdoor_props() -> void:
	for p in [Vector3(-4.6, 0, -2.4), Vector3(-4.7, 0, 1.9), Vector3(-1.9, 0, 2.05), Vector3(0.1, 0, 2.1), Vector3(4.55, 0, 2.15), Vector3(4.6, 0, -2.6), Vector3(-0.1, 0, -2.5), Vector3(1.6, 0, 2.1)]:
		_grass(Vector3(p.x, BH, p.z))
	for p in [Vector3(-2.2, 0, 1.8), Vector3(1.9, 0, 1.75), Vector3(-0.4, 0, 1.2), Vector3(3.5, 0, 1.4)]:
		add_box(Vector3(p.x, FY + 0.03, p.z), Vector3(_rng.randf_range(0.07, 0.13), 0.06, _rng.randf_range(0.07, 0.12)), "gravel", Color.WHITE, Basis(Vector3.UP, _rng.randf() * TAU), ["ny"])
	for p in [Vector3(-4.4, 0, 2.15), Vector3(2.9, 0, 2.2), Vector3(0.5, 0, -2.6)]:
		_quad(Vector3(p.x - 0.3, FY + 0.004, p.z + 0.12), Vector3(p.x + 0.3, FY + 0.004, p.z + 0.1), Vector3(p.x + 0.22, FY + 0.004, p.z - 0.12), Vector3(p.x - 0.28, FY + 0.004, p.z - 0.1), "moss", Color(0.9, 0.9, 0.9), false, Vector3.UP)


func _grass(p: Vector3) -> void:
	for i in 4:
		var tilt := Basis(Vector3.BACK, _rng.randf_range(-0.35, 0.35)) * Basis(Vector3.RIGHT, _rng.randf_range(-0.35, 0.35))
		add_frustum(p + Vector3(_rng.randf_range(-0.05, 0.05), 0, _rng.randf_range(-0.05, 0.05)), 0.02, 0.004, _rng.randf_range(0.14, 0.26), 3, "grass", Color.WHITE, tilt, false)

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
	if cell in EMISSIVE:
		return Color(c.r, c.g, c.b, 1.0)
	var k := lerpf(0.74, 1.0, clampf((p.y - FY) / 0.9, 0.0, 1.0))        # baked AO toward the ground
	var under_shelter := p.x > SXL - 0.3 and p.x < SXR + 0.2 and p.z < SZF + 0.1 and p.z > SZB - 0.2 and p.y < 3.0
	var under_shed := p.x > SX0 - 0.1 and p.x < SX1 + 0.1 and p.z < 1.8 and p.z > -2.9 and p.y < 2.8
	if under_shelter or under_shed:
		k *= 0.84
	# soot + warm fire light on the paving in front of the forge
	var d := Vector2(p.x - FX, p.z - (FZF + 0.8)).length()
	if p.y < 1.0 and d < 2.4:
		var w := 1.0 - d / 2.4
		c = Color(c.r, c.g * (1.0 - 0.10 * w), c.b * (1.0 - 0.38 * w))
		if p.y < FY + 0.05 and d < 1.1:
			k *= lerpf(0.62, 1.0, d / 1.1)
	return Color(c.r * k, c.g * k, c.b * k, 1.0)


func _vert(p: Vector3, n: Vector3, uv: Vector2, cell: String, col: Color) -> void:
	_st.set_normal(n)
	_st.set_color(_shade(col, p, cell))
	_st.set_uv(uv)
	_st.add_vertex(p)


## a,b,c,d counter-clockwise seen from the visible side. If `facing` is given and the quad faces away from it, it is flipped.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cell: String, col := Color.WHITE, turn := false, facing := Vector3.ZERO) -> void:
	var n := (b - a).cross(d - a).normalized()
	if facing != Vector3.ZERO and n.dot(facing) < 0.0:
		var t := b
		b = d
		d = t
		n = -n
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


## Box with hidden-face removal: skip = ["px","nx","py","ny","pz","nz"] (local axes).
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


## Box stretched from a to b. `normal` = local Y (thickness `d`), width `w` is local X.
func add_beam(a: Vector3, b: Vector3, w: float, d: float, normal: Vector3, cell: String, col := Color.WHITE, skip: Array = [], turn := false) -> void:
	var z := (b - a).normalized()
	var y := (normal - z * normal.dot(z)).normalized()
	var x := y.cross(z)
	add_box((a + b) * 0.5, Vector3(w, d, a.distance_to(b)), cell, col, Basis(x, y, z), skip, turn)


## Frustum / cylinder along local +Y. flip = inward-facing walls (barrel liner).
func add_frustum(base: Vector3, r0: float, r1: float, h: float, sides: int, cell: String, col := Color.WHITE, basis := Basis.IDENTITY, cap_top := true, cap_bottom := false, turn := false, cap_cell := "", flip := false) -> void:
	var ring0: Array[Vector3] = []
	var ring1: Array[Vector3] = []
	for i in sides + 1:
		var t := TAU * i / sides
		ring0.append(base + basis * Vector3(cos(t) * r0, 0.0, -sin(t) * r0))
		ring1.append(base + basis * Vector3(cos(t) * r1, h, -sin(t) * r1))
	for i in sides:
		if flip:
			_quad(ring0[i + 1], ring0[i], ring1[i], ring1[i + 1], cell, col, turn)
		else:
			_quad(ring0[i], ring0[i + 1], ring1[i + 1], ring1[i], cell, col, turn)
	var ct := base + basis * Vector3(0, h, 0)
	var cc := cap_cell if cap_cell != "" else cell
	for i in sides:
		var t0 := TAU * i / sides
		var t1 := TAU * (i + 1) / sides
		var u0 := Vector2(0.5 + 0.45 * cos(t0), 0.5 - 0.45 * sin(t0))
		var u1 := Vector2(0.5 + 0.45 * cos(t1), 0.5 - 0.45 * sin(t1))
		if cap_top:
			_tri(ct, ring1[i], ring1[i + 1], Vector2(0.5, 0.5), u0, u1, cc, col)
		if cap_bottom:
			_tri(base, ring0[i + 1], ring0[i], Vector2(0.5, 0.5), u1, u0, cc, col)


## Rectangular frustum (4 faces, axis aligned): w0/w1 = (x,z) widths at bottom/top, top centre shifted by `shift`.
func add_rect_frustum(base: Vector3, w0: Vector2, w1: Vector2, h: float, cell: String, col := Color.WHITE, shift := Vector3.ZERO, cap_top := false, turn := false) -> void:
	var b := func(sx: float, sz: float) -> Vector3: return base + Vector3(sx * w0.x * 0.5, 0, sz * w0.y * 0.5)
	var t := func(sx: float, sz: float) -> Vector3: return base + shift + Vector3(sx * w1.x * 0.5, h, sz * w1.y * 0.5)
	_quad(b.call(-1, 1), b.call(1, 1), t.call(1, 1), t.call(-1, 1), cell, col, turn)
	_quad(b.call(1, -1), b.call(-1, -1), t.call(-1, -1), t.call(1, -1), cell, col, turn)
	_quad(b.call(1, 1), b.call(1, -1), t.call(1, -1), t.call(1, 1), cell, col, turn)
	_quad(b.call(-1, -1), b.call(-1, 1), t.call(-1, 1), t.call(-1, -1), cell, col, turn)
	if cap_top:
		_quad(t.call(-1, 1), t.call(1, 1), t.call(1, -1), t.call(-1, -1), cell, col, turn)


## Row of single-plank quads. Planks stack along `along`, run along `up` for length `h`. Normal = along x up (or `facing`).
func add_planks(origin: Vector3, along: Vector3, up: Vector3, count: int, pw: float, h: float, cell: String, col := Color.WHITE, vary := 0.08, facing := Vector3.ZERO) -> void:
	for i in count:
		var k := _vary(vary)
		var p0 := origin + along * (pw * i)
		var p1 := p0 + along * pw
		_quad(p0, p1, p1 + up * h, p0 + up * h, cell, Color(col.r * k, col.g * k, col.b * k), true, facing)


## Semicircular arch of voussoir stones in the XY plane, front at z = center.z (stones extend `depth` backwards).
func add_arch(center: Vector3, r_in: float, r_out: float, depth: float, n: int, cell: String, col := Color.WHITE, brick_cell := "") -> void:
	var rm := (r_in + r_out) * 0.5
	for i in n:
		var th := PI * (i + 0.5) / n
		var pos := center + Vector3(cos(th) * rm, sin(th) * rm, -depth * 0.5)
		var tang := PI * rm / n * 0.985
		var k := _vary(0.08)
		var cc := cell
		if brick_cell != "" and _rng.randf() < 0.25:
			cc = brick_cell
		add_box(pos, Vector3(r_out - r_in, tang, depth), cc, Color(col.r * k, col.g * k, col.b * k), Basis(Vector3.BACK, th), [])
