@tool
extends EditorScript
## Greenhollow terrain albedo builder — versi cepat (bake SDF 256² lalu upscale ke 1024²).
## Output: terrain_albedo.png, terrain_roughness.png, terrain_normal.png, terrain_emission.png

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Terrain/"
const SIZE := 1024
const BAKE := 256              # resolusi bake SDF & jarak (cukup, diinterpolasi)
const WORLD_W := 800.0
const WORLD_D := 450.0

const SEA_LEVEL := 0.0
const SEA_DEPTH := 13.0
const PLAIN_H := 4.0
const TOWER_HILL_H := 24.5
const CAVE_HILL_H := 11.5
const NE_MOUNT_H := 70.0
const EAST_PLATEAU_H := 3.0

const C_GRASS_DEEP  := Color(0.24, 0.44, 0.16)
const C_GRASS_LUSH  := Color(0.32, 0.54, 0.20)
const C_GRASS_LIGHT := Color(0.50, 0.64, 0.26)
const C_GRASS_FLAT  := Color(0.56, 0.60, 0.31)
const C_SAND        := Color(0.87, 0.80, 0.57)
const C_SAND_WET    := Color(0.72, 0.66, 0.48)
const C_ROCK        := Color(0.42, 0.39, 0.36)
const C_ROCK_DARK   := Color(0.30, 0.27, 0.25)
const C_DIRT        := Color(0.58, 0.46, 0.30)
const C_DIRT_DARK   := Color(0.42, 0.33, 0.21)
const C_SHALLOW     := Color(0.17, 0.64, 0.65)
const C_SEABED      := Color(0.13, 0.41, 0.44)
const C_SEA_DEEP    := Color(0.05, 0.15, 0.27)
const C_LAKE        := Color(0.10, 0.38, 0.44)
const C_SNOW        := Color(0.93, 0.95, 0.97)
const C_RIVER       := Color(0.14, 0.46, 0.50)

var _road_paths := [
	[Vector2(-15, -5), Vector2(-90, -22), Vector2(-175, -35), Vector2(-265, -85)],
	[Vector2(-15, -5), Vector2(-45, 42), Vector2(-110, 72), Vector2(-185, 105), Vector2(-245, 125)],
	[Vector2(-15, -5), Vector2(15, -52), Vector2(52, -95), Vector2(75, -125)],
	[Vector2(-15, -5), Vector2(95, 5), Vector2(190, 8), Vector2(230, 25)],
	[Vector2(95, 5), Vector2(155, -55), Vector2(215, -95)],
	[Vector2(-10, 42), Vector2(55, 62), Vector2(110, 72)],
]
var _river_paths := [
	[Vector2(55, -105), Vector2(10, -65), Vector2(-35, -25), Vector2(-95, 10), Vector2(-180, 18), Vector2(-260, 25)],
	[Vector2(-35, -25), Vector2(-130, -75), Vector2(-210, -115)],
	[Vector2(95, 5), Vector2(145, -45), Vector2(205, -90)],
]
var _flat_spots := [
	{"x": -15.0, "z": -5.0,  "rect": true, "hx": 36.0, "hz": 28.0},
	{"x": -45.0, "z": 42.0,  "rect": true, "hx": 42.0, "hz": 26.0},
	{"x": -175.0, "z": -35.0, "radius": 18.0},
	{"x": 230.0, "z": 25.0,  "radius": 20.0},
	{"x": -245.0, "z": 125.0, "radius": 14.0},
	{"x": 75.0, "z": -125.0, "radius": 14.0},
	{"x": 105.0, "z": 68.0,  "radius": 15.0},
]
const ROAD_HALF := 1.75
const RIVER_HALF := 3.2
const RIVER_BLEND := 2.5
const FLAT_MARGIN := 12.0

var _noise := FastNoiseLite.new()
var _n2 := FastNoiseLite.new()
var _n3 := FastNoiseLite.new()

# Bake grid (BAKE+1 x BAKE+1)
var _bake_h := PackedFloat32Array()
var _bake_sdf := PackedFloat32Array()
var _bake_cliff := PackedFloat32Array()
var _bake_river := PackedFloat32Array()
var _bake_road := PackedFloat32Array()
var _bake_flat := PackedFloat32Array()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_noise.seed = 9001
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.008
	_n2.seed = 6061
	_n2.frequency = 1.0
	_n2.fractal_octaves = 3
	_n3.seed = 17172
	_n3.frequency = 1.0
	_n3.fractal_octaves = 2

	var t0 := Time.get_ticks_msec()
	_bake_all()
	print("[Bake] selesai %.2fs" % [(Time.get_ticks_msec() - t0) / 1000.0])

	t0 = Time.get_ticks_msec()
	_paint_all()
	print("[Paint] selesai %.2fs" % [(Time.get_ticks_msec() - t0) / 1000.0])

# ===== BAKE: evaluasi SDF/jarak sekali di 256² =====
func _bake_all() -> void:
	var n := BAKE + 1
	var total := n * n
	_bake_h.resize(total)
	_bake_sdf.resize(total)
	_bake_cliff.resize(total)
	_bake_river.resize(total)
	_bake_road.resize(total)
	_bake_flat.resize(total)

	# River segments & road segments (cache awal)
	var river_segs: Array = []
	for path in _river_paths:
		for k in range(path.size() - 1):
			river_segs.append([path[k], path[k + 1]])
	var road_segs: Array = []
	for path in _road_paths:
		for k in range(path.size() - 1):
			road_segs.append([path[k], path[k + 1]])

	for j in range(n):
		var z := (float(j) / float(BAKE)) * WORLD_D - WORLD_D * 0.5
		for i in range(n):
			var x := (float(i) / float(BAKE)) * WORLD_W - WORLD_W * 0.5
			var idx := j * n + i
			var sdf := _island_sdf(x, z)
			_bake_sdf[idx] = sdf
			_bake_cliff[idx] = _cliff_mask(x, z)
			_bake_h[idx] = _base_height_from_sdf(x, z, sdf, _bake_cliff[idx])
			# Jarak sungai
			var dr := 1e9
			for seg in river_segs:
				var dd := _seg_dist(x, z, seg[0], seg[1])
				if dd < dr:
					dr = dd
			_bake_river[idx] = dr
			# Jarak jalan
			var dro := 1e9
			for seg in road_segs:
				var dd := _seg_dist(x, z, seg[0], seg[1])
				if dd < dro:
					dro = dd
			_bake_road[idx] = dro
			# Flat weight
			var fw := 0.0
			for spot in _flat_spots:
				var cx: float = float(spot["x"])
				var cz: float = float(spot["z"])
				var d: float
				if spot.has("rect"):
					d = maxf(absf(x - cx) - float(spot["hx"]), absf(z - cz) - float(spot["hz"]))
				else:
					d = sqrt((x - cx) * (x - cx) + (z - cz) * (z - cz)) - float(spot["radius"])
				var w := clampf(1.0 - d / FLAT_MARGIN, 0.0, 1.0)
				if w > fw:
					fw = w
			_bake_flat[idx] = fw

# ===== PAINT: 1024² sampling dari bake (bilinear) =====
func _paint_all() -> void:
	var albedo := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rough := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var emission := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	emission.fill(Color(0, 0, 0, 1))
	var heights := PackedFloat32Array()
	heights.resize(SIZE * SIZE)

	var n := BAKE + 1
	var scale_x := float(BAKE) / float(SIZE)
	var scale_z := float(BAKE) / float(SIZE)

	for py in SIZE:
		var bz := (float(py) + 0.5) * scale_z
		var jz := int(floor(bz))
		var fz := bz - float(jz)
		var j0 := clampi(jz, 0, BAKE)
		var j1 := clampi(jz + 1, 0, BAKE)
		for px in SIZE:
			var bx := (float(px) + 0.5) * scale_x
			var ix := int(floor(bx))
			var fx := bx - float(ix)
			var i0 := clampi(ix, 0, BAKE)
			var i1 := clampi(ix + 1, 0, BAKE)

			# Bilinear sample
			var i00 := j0 * n + i0
			var i10 := j0 * n + i1
			var i01 := j1 * n + i0
			var i11 := j1 * n + i1
			var w00 := (1.0 - fx) * (1.0 - fz)
			var w10 := fx * (1.0 - fz)
			var w01 := (1.0 - fx) * fz
			var w11 := fx * fz

			var h: float = _bake_h[i00] * w00 + _bake_h[i10] * w10 + _bake_h[i01] * w01 + _bake_h[i11] * w11
			var sdf: float = _bake_sdf[i00] * w00 + _bake_sdf[i10] * w10 + _bake_sdf[i01] * w01 + _bake_sdf[i11] * w11
			var cliff: float = _bake_cliff[i00] * w00 + _bake_cliff[i10] * w10 + _bake_cliff[i01] * w01 + _bake_cliff[i11] * w11
			var d_river: float = _bake_river[i00] * w00 + _bake_river[i10] * w10 + _bake_river[i01] * w01 + _bake_river[i11] * w11
			var d_road: float = _bake_road[i00] * w00 + _bake_road[i10] * w10 + _bake_road[i01] * w01 + _bake_road[i11] * w11
			var flat: float = _bake_flat[i00] * w00 + _bake_flat[i10] * w10 + _bake_flat[i01] * w01 + _bake_flat[i11] * w11

			var x := (float(px) + 0.5) / float(SIZE) * WORLD_W - WORLD_W * 0.5
			var z := (float(py) + 0.5) / float(SIZE) * WORLD_D - WORLD_D * 0.5
			var res := _sample_paint(x, z, h, sdf, cliff, d_river, d_road, flat)
			var col: Color = res["albedo"]
			var r: float = clampf(res["rough"], 0.08, 1.0)

			albedo.set_pixel(px, py, Color(clampf(col.r, 0, 1), clampf(col.g, 0, 1), clampf(col.b, 0, 1), 1.0))
			rough.set_pixel(px, py, Color(r, r, r, 1.0))
			heights[py * SIZE + px] = clampf((h + 13.0) / 85.0, 0.0, 1.0)

	# Normal map dari height (di 1024²)
	var normal := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var hscale := 3.3
	for py in SIZE:
		for px in SIZE:
			var hl: float = heights[py * SIZE + maxi(px - 1, 0)]
			var hr: float = heights[py * SIZE + mini(px + 1, SIZE - 1)]
			var hu: float = heights[maxi(py - 1, 0) * SIZE + px]
			var hd: float = heights[mini(py + 1, SIZE - 1) * SIZE + px]
			var dx := (hr - hl) * hscale
			var dy := (hd - hu) * hscale
			var nv := Vector3(-dx, dy, 1.0).normalized()
			normal.set_pixel(px, py, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))

	albedo.save_png(ProjectSettings.globalize_path(OUT_DIR + "terrain_albedo.png"))
	rough.save_png(ProjectSettings.globalize_path(OUT_DIR + "terrain_roughness.png"))
	normal.save_png(ProjectSettings.globalize_path(OUT_DIR + "terrain_normal.png"))
	emission.save_png(ProjectSettings.globalize_path(OUT_DIR + "terrain_emission.png"))
	print("Terrain albedo/roughness/normal/emission selesai (fast bake).")

# ===== Sample warna (ringan, tanpa SDF) =====
func _sample_paint(x: float, z: float, h: float, sdf: float, cliff: float, d_river: float, d_road: float, flat: float) -> Dictionary:
	var macro := _sn(x * 0.015 + 100.0, z * 0.015 + 200.0)
	var fine := _sn2(x * 0.06 + 50.0, z * 0.06 + 80.0)
	var micro := _sn2(x * 0.25 + 12.0, z * 0.25 + 7.0)

	var col: Color
	var rough := 0.9

	if h < SEA_LEVEL - 0.15:
		var depth := -h
		if depth < 3.2:
			var t := clampf((depth - 0.15) / 3.05, 0.0, 1.0)
			col = C_SHALLOW.lerp(C_SEABED, t)
			rough = 0.55 + 0.25 * t
		else:
			var t2 := clampf((depth - 3.2) / (SEA_DEPTH - 3.2), 0.0, 1.0)
			col = C_SEABED.lerp(C_SEA_DEEP, t2)
			rough = 0.65 + 0.15 * t2
		col = col.lerp(col.lightened(0.08), macro * 0.35)
		if d_river < RIVER_HALF + 3.0:
			col = col.lerp(C_RIVER, 0.55)
	elif h < 1.3 + cliff * 2.0 and cliff < 0.45:
		if h < 0.5:
			col = C_SAND_WET.lerp(C_SAND, clampf((h + 0.15) / 0.65, 0.0, 1.0))
		else:
			col = C_SAND
		if micro > 0.7:
			col = col.lightened(0.05)
		elif micro < 0.3:
			col = col.darkened(0.05)
		rough = 0.82
	elif cliff > 0.45 and sdf > -22.0:
		col = C_ROCK.lerp(C_ROCK_DARK, fine * 0.55)
		if micro > 0.62:
			col = col.lightened(0.10)
		elif micro < 0.32:
			col = col.darkened(0.12)
		rough = 0.94
	elif h > 42.0:
		var t := clampf((h - 42.0) / 20.0, 0.0, 1.0)
		col = C_SNOW.lerp(C_ROCK, 1.0 - t)
		rough = 0.7
	elif d_road < ROAD_HALF:
		col = C_DIRT.lerp(C_DIRT_DARK, fine * 0.45)
		if micro > 0.65:
			col = col.lightened(0.06)
		rough = 0.92
	elif flat > 0.5:
		col = C_GRASS_FLAT.lerp(C_GRASS_LUSH, macro * 0.35)
		var ladang_c := Vector2(x + 45.0, z - 42.0)
		if absf(ladang_c.x) < 42.0 and absf(ladang_c.y) < 26.0:
			var stripe := 0.5 + 0.5 * sin(ladang_c.x * 1.1)
			col = col.lerp(Color(0.66, 0.56, 0.32), stripe * 0.45)
		rough = 0.9
	else:
		var t := clampf(macro * 0.65 + fine * 0.35, 0.0, 1.0)
		col = C_GRASS_DEEP.lerp(C_GRASS_LUSH, t)
		col = col.lerp(C_GRASS_LIGHT, clampf((fine - 0.45) * 1.6, 0.0, 1.0) * 0.5)
		if micro > 0.68:
			col = col.lerp(C_GRASS_LIGHT, 0.30)
		elif micro < 0.30:
			col = col.lerp(C_GRASS_DEEP, 0.35)
		rough = 0.93

		var d_lake := Vector2(x + 220.0, z + 118.0).length()
		var d_pond := Vector2(x - 205.0, z + 8.0).length()
		if (d_lake < 34.0 and h < 3.2) or (d_pond < 16.0 and h < 5.8):
			col = C_LAKE
			rough = 0.55

	if d_river < RIVER_HALF + 1.5 and h > SEA_LEVEL:
		var w := clampf(1.0 - (d_river - RIVER_HALF) / 1.5, 0.0, 1.0)
		col = col.lerp(C_RIVER, w * 0.9)
		rough = lerpf(rough, 0.5, w)

	if h > -0.35 and h < 0.25 and sdf > -3.0 and sdf < 2.0:
		col = col.lerp(Color(0.93, 0.95, 0.95), 0.45)

	return {"albedo": col, "rough": rough}

# ===== SDF / height (sama seperti builder mesh) =====
func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

func _smax(a: float, b: float, k: float) -> float:
	return -_smin(-a, -b, k)

func _ellipse_sdf(x: float, z: float, cx: float, cz: float, rx: float, rz: float, deg: float, wobble := 0.07, phase := 0.0) -> float:
	var a := deg_to_rad(deg)
	var ca := cos(a)
	var sa := sin(a)
	var dx := x - cx
	var dz := z - cz
	var lx := dx * ca + dz * sa
	var lz := -dx * sa + dz * ca
	var ang := atan2(lz / rz, lx / rx)
	var w := 1.0 + wobble * sin(ang * 3.0 + phase) + wobble * 0.55 * sin(ang * 5.0 + phase * 1.7)
	var rn := sqrt((lx / rx) * (lx / rx) + (lz / rz) * (lz / rz)) / w
	return (rn - 1.0) * minf(rx, rz)

func _seg_dist(px: float, pz: float, a: Vector2, b: Vector2) -> float:
	var abx := b.x - a.x
	var abz := b.y - a.y
	var apx := px - a.x
	var apz := pz - a.y
	var t := clampf((apx * abx + apz * abz) / maxf(abx * abx + abz * abz, 0.0001), 0.0, 1.0)
	var qx := a.x + abx * t
	var qz := a.y + abz * t
	return sqrt((px - qx) * (px - qx) + (pz - qz) * (pz - qz))

func _island_sdf(x: float, z: float) -> float:
	var d := _ellipse_sdf(x, z, -10, 5, 195, 105, 0, 0.06, 0.3)
	d = _smin(d, _ellipse_sdf(x, z, -215, -105, 105, 48, -12, 0.08, 1.1), 28.0)
	d = _smin(d, _ellipse_sdf(x, z, -110, -95, 85, 42, 10, 0.06, 2.0), 24.0)
	d = _smin(d, _ellipse_sdf(x, z, -235, 15, 68, 75, 5, 0.07, 0.7), 26.0)
	d = _smin(d, _ellipse_sdf(x, z, -235, 118, 68, 36, -28, 0.06, 1.4), 22.0)
	d = _smin(d, _ellipse_sdf(x, z, -65, 108, 115, 44, 0, 0.05, 2.5), 24.0)
	d = _smin(d, _ellipse_sdf(x, z, 145, 72, 95, 78, 8, 0.08, 0.2), 26.0)
	d = _smin(d, _ellipse_sdf(x, z, 225, 5, 85, 68, -5, 0.07, 1.9), 24.0)
	d = _smin(d, _ellipse_sdf(x, z, 75, -92, 95, 55, 8, 0.07, 0.9), 24.0)
	d = _smin(d, _ellipse_sdf(x, z, 205, -70, 55, 42, 20, 0.06, 2.2), 22.0)
	d = _smin(d, _ellipse_sdf(x, z, 125, -135, 65, 40, -10, 0.07, 1.5), 22.0)
	d = _smax(d, -_ellipse_sdf(x, z, 225, -112, 62, 48, 25, 0.05, 0.4), 14.0)
	d = _smax(d, -_ellipse_sdf(x, z, -35, -165, 75, 35, 0, 0.05, 1.2), 14.0)
	d = _smax(d, -_ellipse_sdf(x, z, -285, -35, 45, 45, 0, 0.04, 0.8), 12.0)
	d = _smax(d, -_ellipse_sdf(x, z, -280, 60, 42, 40, 0, 0.04, 2.1), 12.0)
	d = _smax(d, -_ellipse_sdf(x, z, -165, 115, 38, 32, 0, 0.04, 0.5), 10.0)
	d = _smax(d, -_ellipse_sdf(x, z, 265, 85, 45, 38, 0, 0.05, 1.6), 12.0)
	var ch := _seg_dist(x, z, Vector2(255, -155), Vector2(355, -112)) - 26.0
	d = _smax(d, -ch, 10.0)
	var d_mount := _ellipse_sdf(x, z, 365, -185, 90, 65, 15, 0.07, 0.6)
	d_mount = _smin(d_mount, _ellipse_sdf(x, z, 405, -150, 60, 50, -10, 0.06, 1.3), 20.0)
	d = _smin(d, d_mount, 6.0)
	return d

func _cliff_mask(x: float, z: float) -> float:
	var m := 0.0
	m = maxf(m, 1.0 - clampf(Vector2(x + 290, z + 130).length() / 85.0, 0.0, 1.0))
	m = maxf(m, 1.0 - clampf(Vector2(x - 55, z + 145).length() / 75.0, 0.0, 1.0))
	m = maxf(m, 1.0 - clampf(Vector2(x + 265, z - 132).length() / 65.0, 0.0, 1.0))
	m = maxf(m, 1.0 - clampf(Vector2(x - 175, z - 118).length() / 95.0, 0.0, 1.0))
	m = maxf(m, 1.0 - clampf(Vector2(x - 290, z - 15).length() / 85.0, 0.0, 1.0))
	m = maxf(m, 1.0 - clampf(Vector2(x - 240, z + 72).length() / 55.0, 0.0, 1.0))
	if z < -135.0 and x > 290.0:
		m = 1.0
	return clampf(m, 0.0, 1.0)

func _bump(x: float, z: float, cx: float, cz: float, r: float) -> float:
	var d := sqrt((x - cx) * (x - cx) + (z - cz) * (z - cz)) / r
	if d >= 1.0:
		return 0.0
	var t := 1.0 - d
	return t * t * (3.0 - 2.0 * t)

func _plateau_bump(x: float, z: float, cx: float, cz: float, r: float, flat_inner: float) -> float:
	var d := sqrt((x - cx) * (x - cx) + (z - cz) * (z - cz)) / r
	if d >= 1.0:
		return 0.0
	if d <= flat_inner:
		return 1.0
	var t := 1.0 - (d - flat_inner) / (1.0 - flat_inner)
	return t * t * (3.0 - 2.0 * t)

func _feature_height(x: float, z: float) -> float:
	var h := 0.0
	h += TOWER_HILL_H * _plateau_bump(x, z, 75.0, -125.0, 82.0, 0.22)
	h += 6.0 * _bump(x, z, 48.0, -122.0, 30.0)
	h += CAVE_HILL_H * _plateau_bump(x, z, 135.0, 85.0, 58.0, 0.26)
	h += 4.0 * _bump(x, z, 158.0, 96.0, 32.0)
	h += NE_MOUNT_H * _bump(x, z, 365.0, -185.0, 92.0)
	h += 55.0 * _bump(x, z, 405.0, -150.0, 68.0)
	h += EAST_PLATEAU_H * _bump(x, z, 230.0, 12.0, 95.0)
	h += 4.5 * _bump(x, z, -215.0, -105.0, 85.0)
	h -= 6.0 * _bump(x, z, -220.0, -118.0, 34.0)
	h -= 3.6 * _bump(x, z, 205.0, -8.0, 16.0)
	return h

func _base_height_from_sdf(x: float, z: float, sdf: float, cliff: float) -> float:
	if sdf >= 0.0:
		var t := clampf(sdf / 95.0, 0.0, 1.0)
		return -t * SEA_DEPTH - (0.25 * t)
	var d_in := -sdf
	var beach_h := smoothstep(0.0, 42.0, d_in) * 2.2 + smoothstep(14.0, 75.0, d_in) * 2.0
	var cliff_h := smoothstep(0.0, 8.5, d_in) * 5.8 + smoothstep(5.0, 48.0, d_in) * 1.0
	var coast_h := lerpf(beach_h, cliff_h, cliff)
	var plain := PLAIN_H * smoothstep(4.0, 45.0, d_in)
	return coast_h + plain * (1.0 - cliff * 0.35) + _feature_height(x, z)

func _sn(x: float, y: float) -> float:
	return (_n2.get_noise_2d(x, y) + 1.0) * 0.5

func _sn2(x: float, y: float) -> float:
	return (_n3.get_noise_2d(x, y) + 1.0) * 0.5
