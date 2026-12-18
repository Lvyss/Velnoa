@tool
extends EditorScript
## Greenhollow Island terrain builder v3 — EditorScript (Ctrl+Shift+X).
## Output: res://scenes/Valtheria/Greenhollow/Terrain/greenhollow_terrain.res
## Mengikuti layout concept art: kota tengah, ladang selatan, tower hill utara-tengah,
## cave hill tenggara, mercusuar SW, danau NW, teluk sabit NE, gunung salju NE.

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Terrain/"
const OUT_FILE := "greenhollow_terrain.res"

const WORLD_W := 800.0
const WORLD_D := 450.0
const GRID_X := 400          # 2 m per vertex (ubah ke 800 kalau mau 1 m)
const GRID_Z := 225
const LIGHTMAP_TEXEL := 4.0
const SEA_LEVEL := 0.0

const SEA_DEPTH := 13.0
const PLAIN_H := 4.0
const TOWER_HILL_H := 24.5   # + plain ~ 28.5 m
const CAVE_HILL_H := 11.5    # + plain ~ 15.5 m
const NE_MOUNT_H := 70.0
const EAST_PLATEAU_H := 3.0

const ROAD_HALF := 1.75
const ROAD_BLEND := 5.5
const RIVER_HALF := 3.2
const RIVER_DEPTH := 1.2
const RIVER_BLEND := 2.5
const FLAT_MARGIN := 12.0

# Warna vertex per zona (mengikuti palet gambar)
const C_GRASS_LUSH  := Color(0.30, 0.52, 0.19)
const C_GRASS_LIGHT := Color(0.47, 0.62, 0.24)
const C_GRASS_FLAT  := Color(0.54, 0.58, 0.30)
const C_SAND        := Color(0.87, 0.80, 0.57)
const C_ROCK        := Color(0.41, 0.38, 0.35)
const C_DIRT        := Color(0.58, 0.46, 0.30)
const C_SHALLOW     := Color(0.16, 0.62, 0.63)   # tosca
const C_SEABED      := Color(0.14, 0.42, 0.45)
const C_SEA_DEEP    := Color(0.05, 0.15, 0.27)
const C_LAKE        := Color(0.10, 0.38, 0.44)
const C_SNOW        := Color(0.93, 0.95, 0.97)

# Jalan (mengikuti gambar: dari kota ke 5 arah)
var _road_paths := [
	# kota -> dusun barat -> ujung NW
	[Vector2(-15, -5), Vector2(-90, -22), Vector2(-175, -35), Vector2(-265, -85)],
	# kota -> ladang -> mercusuar SW
	[Vector2(-15, -5), Vector2(-45, 42), Vector2(-110, 72), Vector2(-185, 105), Vector2(-245, 125)],
	# kota -> bukit menara
	[Vector2(-15, -5), Vector2(15, -52), Vector2(52, -95), Vector2(75, -125)],
	# kota -> dusun timur
	[Vector2(-15, -5), Vector2(95, 5), Vector2(190, 8), Vector2(230, 25)],
	# cabang ke teluk NE
	[Vector2(95, 5), Vector2(155, -55), Vector2(215, -95)],
	# kota/ladang -> lembah bukit goa SE
	[Vector2(-10, 42), Vector2(55, 62), Vector2(110, 72)],
]

# Sungai/parit halus
var _river_paths := [
	[Vector2(55, -105), Vector2(10, -65), Vector2(-35, -25), Vector2(-95, 10), Vector2(-180, 18), Vector2(-260, 25)],
	[Vector2(-35, -25), Vector2(-130, -75), Vector2(-210, -115)],
	[Vector2(95, 5), Vector2(145, -45), Vector2(205, -90)],
]

# Titik datar untuk aset
var _flat_spots := [
	{"x": -15.0, "z": -5.0,  "rect": true, "hx": 36.0, "hz": 28.0},   # kota (72x56m)
	{"x": -45.0, "z": 42.0,  "rect": true, "hx": 42.0, "hz": 26.0},   # ladang
	{"x": -175.0, "z": -35.0, "radius": 18.0},                         # dusun barat
	{"x": 230.0, "z": 25.0,  "radius": 20.0},                          # dusun timur
	{"x": -245.0, "z": 125.0, "radius": 14.0},                         # mercusuar SW
	{"x": 75.0, "z": -125.0, "radius": 14.0},                          # puncak bukit menara
	{"x": 105.0, "z": 68.0,  "radius": 15.0},                          # kaki bukit goa
]

var _noise := FastNoiseLite.new()
var _river_points: Array = []

func _run() -> void:
	_noise.seed = 9001
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.008
	var t0 := Time.get_ticks_msec()
	var mesh := _build_mesh()
	if mesh == null:
		push_error("[Greenhollow] build gagal")
		return
	var path := _save(mesh, OUT_FILE)
	_save_collision(mesh)
	print("[Greenhollow] Saved: %s (%.2fs, %d tris)" % [path, (Time.get_ticks_msec() - t0) / 1000.0, GRID_X * GRID_Z * 2])

func _save(mesh: ArrayMesh, filename: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var out_path := OUT_DIR + filename
	var err := ResourceSaver.save(mesh, out_path)
	if err != OK:
		push_error("[Greenhollow] save gagal: %d" % err)
	return out_path

func _save_collision(mesh: ArrayMesh) -> void:
	var shape := mesh.create_trimesh_shape()
	shape.backface_collision = true
	var err := ResourceSaver.save(shape, OUT_DIR + "greenhollow_collision.res")
	if err != OK:
		push_error("[Greenhollow] save collision gagal: %d" % err)
	else:
		print("[Greenhollow] Collision saved")
		
# ===== SDF helpers =====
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
	# Gabungan landmass utama (smooth union)
	var d := _ellipse_sdf(x, z, -10, 5, 195, 105, 0, 0.06, 0.3)
	d = _smin(d, _ellipse_sdf(x, z, -215, -105, 105, 48, -12, 0.08, 1.1), 28.0)   # NW peninsula
	d = _smin(d, _ellipse_sdf(x, z, -110, -95, 85, 42, 10, 0.06, 2.0), 24.0)
	d = _smin(d, _ellipse_sdf(x, z, -235, 15, 68, 75, 5, 0.07, 0.7), 26.0)         # West coast
	d = _smin(d, _ellipse_sdf(x, z, -235, 118, 68, 36, -28, 0.06, 1.4), 22.0)      # SW lighthouse
	d = _smin(d, _ellipse_sdf(x, z, -65, 108, 115, 44, 0, 0.05, 2.5), 24.0)        # South beach
	d = _smin(d, _ellipse_sdf(x, z, 145, 72, 95, 78, 8, 0.08, 0.2), 26.0)          # SE cave lobe
	d = _smin(d, _ellipse_sdf(x, z, 225, 5, 85, 68, -5, 0.07, 1.9), 24.0)          # East plateau
	d = _smin(d, _ellipse_sdf(x, z, 75, -92, 95, 55, 8, 0.07, 0.9), 24.0)          # Tower hill lobe
	d = _smin(d, _ellipse_sdf(x, z, 205, -70, 55, 42, 20, 0.06, 2.2), 22.0)        # NE bay arm
	d = _smin(d, _ellipse_sdf(x, z, 125, -135, 65, 40, -10, 0.07, 1.5), 22.0)      # NE inner jaw

	# Teluk & lekukan (subtract)
	d = _smax(d, -_ellipse_sdf(x, z, 225, -112, 62, 48, 25, 0.05, 0.4), 14.0)      # NE crescent bay
	d = _smax(d, -_ellipse_sdf(x, z, -35, -165, 75, 35, 0, 0.05, 1.2), 14.0)       # North inlet
	d = _smax(d, -_ellipse_sdf(x, z, -285, -35, 45, 45, 0, 0.04, 0.8), 12.0)       # West bay 1
	d = _smax(d, -_ellipse_sdf(x, z, -280, 60, 42, 40, 0, 0.04, 2.1), 12.0)        # West bay 2
	d = _smax(d, -_ellipse_sdf(x, z, -165, 115, 38, 32, 0, 0.04, 0.5), 10.0)       # SW-South cove
	d = _smax(d, -_ellipse_sdf(x, z, 265, 85, 45, 38, 0, 0.05, 1.6), 12.0)         # SE-East cove

	# Selat NE memisahkan gunung salju dari pulau utama
	var ch := _seg_dist(x, z, Vector2(255, -155), Vector2(355, -112)) - 26.0
	d = _smax(d, -ch, 10.0)

	# Daratan gunung salju NE (terpisah)
	var d_mount := _ellipse_sdf(x, z, 365, -185, 90, 65, 15, 0.07, 0.6)
	d_mount = _smin(d_mount, _ellipse_sdf(x, z, 405, -150, 60, 50, -10, 0.06, 1.3), 20.0)
	d = _smin(d, d_mount, 6.0)
	return d

func _cliff_mask(x: float, z: float) -> float:
	# Area pesisir yang curam (tebing batu), 1 = cliff, 0 = pantai landai
	var m := 0.0
	m = maxf(m, 1.0 - clampf(Vector2(x + 290, z + 130).length() / 85.0, 0.0, 1.0))   # ujung NW
	m = maxf(m, 1.0 - clampf(Vector2(x - 55, z + 145).length() / 75.0, 0.0, 1.0))    # utara menara
	m = maxf(m, 1.0 - clampf(Vector2(x + 265, z - 132).length() / 65.0, 0.0, 1.0))   # ujung SW
	m = maxf(m, 1.0 - clampf(Vector2(x - 175, z - 118).length() / 95.0, 0.0, 1.0))   # SE coast
	m = maxf(m, 1.0 - clampf(Vector2(x - 290, z - 15).length() / 85.0, 0.0, 1.0))    # East coast
	m = maxf(m, 1.0 - clampf(Vector2(x - 240, z + 72).length() / 55.0, 0.0, 1.0))    # NE arm outer
	if z < -135.0 and x > 290.0:
		m = 1.0  # seluruh pantai gunung salju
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
	# Bukit menara (utara-tengah) + crag batu di sisi kiri
	h += TOWER_HILL_H * _plateau_bump(x, z, 75.0, -125.0, 82.0, 0.22)
	h += 6.0 * _bump(x, z, 48.0, -122.0, 30.0)
	# Bukit goa (tenggara) - kubah kosong tanpa goa
	h += CAVE_HILL_H * _plateau_bump(x, z, 135.0, 85.0, 58.0, 0.26)
	h += 4.0 * _bump(x, z, 158.0, 96.0, 32.0)
	# Gunung salju NE
	h += NE_MOUNT_H * _bump(x, z, 365.0, -185.0, 92.0)
	h += 55.0 * _bump(x, z, 405.0, -150.0, 68.0)
	# Dataran timur
	h += EAST_PLATEAU_H * _bump(x, z, 230.0, 12.0, 95.0)
	# Punggungan NW + cekungan danau
	h += 4.5 * _bump(x, z, -215.0, -105.0, 85.0)
	h -= 6.0 * _bump(x, z, -220.0, -118.0, 34.0)
	# Kolam timur
	h -= 3.6 * _bump(x, z, 205.0, -8.0, 16.0)
	return h

func _base_height_at(x: float, z: float) -> float:
	var sdf := _island_sdf(x, z)
	if sdf >= 0.0:
		# Dasar laut landai dekat pantai lalu turun dalam
		var t := clampf(sdf / 95.0, 0.0, 1.0)
		return -t * SEA_DEPTH - (0.25 * t)
	var d_in := -sdf
	var cliff := _cliff_mask(x, z)
	# Profil pantai: landai (pasir) vs curam (tebing)
	var beach_h := smoothstep(0.0, 42.0, d_in) * 2.2 + smoothstep(14.0, 75.0, d_in) * 2.0
	var cliff_h := smoothstep(0.0, 8.5, d_in) * 5.8 + smoothstep(5.0, 48.0, d_in) * 1.0
	var coast_h := lerpf(beach_h, cliff_h, cliff)
	var plain := PLAIN_H * smoothstep(4.0, 45.0, d_in)
	return coast_h + plain * (1.0 - cliff * 0.35) + _feature_height(x, z)

func _build_river_points() -> void:
	_river_points.clear()
	for path in _river_paths:
		for k in range(path.size() - 1):
			var p0: Vector2 = path[k]
			var p1: Vector2 = path[k + 1]
			var steps := maxi(1, int(ceil(p0.distance_to(p1) / 2.5)))
			for s in range(steps):
				_river_points.append(p0.lerp(p1, float(s) / float(steps)))

func _build_road_points() -> Array:
	var out: Array = []
	for path in _road_paths:
		for k in range(path.size() - 1):
			var p0: Vector2 = path[k]
			var p1: Vector2 = path[k + 1]
			var steps := maxi(1, int(ceil(p0.distance_to(p1) / 2.5)))
			for s in range(steps):
				var pt := p0.lerp(p1, float(s) / float(steps))
				out.append({"x": pt.x, "z": pt.y, "h": _base_height_at(pt.x, pt.y)})
		var last: Vector2 = path[path.size() - 1]
		out.append({"x": last.x, "z": last.y, "h": _base_height_at(last.x, last.y)})
	return out

func _build_mesh() -> ArrayMesh:
	var nx := GRID_X + 1
	var n_verts := nx * (GRID_Z + 1)

	var base_h := PackedFloat32Array()
	base_h.resize(n_verts)
	for j in range(GRID_Z + 1):
		for i in range(GRID_X + 1):
			var x := (float(i) / GRID_X) * WORLD_W - WORLD_W * 0.5
			var z := (float(j) / GRID_Z) * WORLD_D - WORLD_D * 0.5
			base_h[j * nx + i] = _base_height_at(x, z)

	_build_river_points()
	var river_w := PackedFloat32Array()
	river_w.resize(n_verts)
	river_w.fill(0.0)
	for rp in _river_points:
		var cx: float = rp.x
		var cz: float = rp.y
		var span := RIVER_HALF + RIVER_BLEND
		var i0 := maxi(0, int((cx - span + WORLD_W * 0.5) / WORLD_W * GRID_X))
		var i1 := mini(GRID_X, int((cx + span + WORLD_W * 0.5) / WORLD_W * GRID_X))
		var j0 := maxi(0, int((cz - span + WORLD_D * 0.5) / WORLD_D * GRID_Z))
		var j1 := mini(GRID_Z, int((cz + span + WORLD_D * 0.5) / WORLD_D * GRID_Z))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var vx := (float(i) / GRID_X) * WORLD_W - WORLD_W * 0.5
				var vz := (float(j) / GRID_Z) * WORLD_D - WORLD_D * 0.5
				var d := sqrt((vx - cx) * (vx - cx) + (vz - cz) * (vz - cz))
				if d < span:
					var w := 1.0 - clampf((d - RIVER_HALF) / RIVER_BLEND, 0.0, 1.0)
					var idx := j * nx + i
					if w > river_w[idx]:
						river_w[idx] = w

	var flat_w := PackedFloat32Array()
	var flat_h := PackedFloat32Array()
	flat_w.resize(n_verts)
	flat_h.resize(n_verts)
	flat_w.fill(0.0)
	for spot in _flat_spots:
		var cx: float = float(spot["x"])
		var cz: float = float(spot["z"])
		var c_i := clampi(int((cx + WORLD_W * 0.5) / WORLD_W * GRID_X), 0, GRID_X)
		var c_j := clampi(int((cz + WORLD_D * 0.5) / WORLD_D * GRID_Z), 0, GRID_Z)
		var target_h: float = base_h[c_j * nx + c_i]
		var is_rect: bool = spot.has("rect")
		var ex_x: float = (float(spot["hx"]) if is_rect else float(spot["radius"])) + FLAT_MARGIN
		var ex_z: float = (float(spot["hz"]) if is_rect else float(spot["radius"])) + FLAT_MARGIN
		var i0 := maxi(0, int((cx - ex_x + WORLD_W * 0.5) / WORLD_W * GRID_X))
		var i1 := mini(GRID_X, int((cx + ex_x + WORLD_W * 0.5) / WORLD_W * GRID_X))
		var j0 := maxi(0, int((cz - ex_z + WORLD_D * 0.5) / WORLD_D * GRID_Z))
		var j1 := mini(GRID_Z, int((cz + ex_z + WORLD_D * 0.5) / WORLD_D * GRID_Z))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var vx := (float(i) / GRID_X) * WORLD_W - WORLD_W * 0.5
				var vz := (float(j) / GRID_Z) * WORLD_D - WORLD_D * 0.5
				var d: float
				if is_rect:
					d = maxf(absf(vx - cx) - float(spot["hx"]), absf(vz - cz) - float(spot["hz"]))
				else:
					d = sqrt((vx - cx) * (vx - cx) + (vz - cz) * (vz - cz)) - float(spot["radius"])
				var w := clampf(1.0 - d / FLAT_MARGIN, 0.0, 1.0)
				var idx := j * nx + i
				if w > flat_w[idx]:
					flat_w[idx] = w
					flat_h[idx] = target_h

	var road_pts := _build_road_points()
	var road_w := PackedFloat32Array()
	var road_h := PackedFloat32Array()
	road_w.resize(n_verts)
	road_h.resize(n_verts)
	road_w.fill(0.0)
	for rp in road_pts:
		var cx: float = float(rp["x"])
		var cz: float = float(rp["z"])
		var rh: float = float(rp["h"])
		var i0 := maxi(0, int((cx - ROAD_BLEND + WORLD_W * 0.5) / WORLD_W * GRID_X))
		var i1 := mini(GRID_X, int((cx + ROAD_BLEND + WORLD_W * 0.5) / WORLD_W * GRID_X))
		var j0 := maxi(0, int((cz - ROAD_BLEND + WORLD_D * 0.5) / WORLD_D * GRID_Z))
		var j1 := mini(GRID_Z, int((cz + ROAD_BLEND + WORLD_D * 0.5) / WORLD_D * GRID_Z))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var vx := (float(i) / GRID_X) * WORLD_W - WORLD_W * 0.5
				var vz := (float(j) / GRID_Z) * WORLD_D - WORLD_D * 0.5
				var d := sqrt((vx - cx) * (vx - cx) + (vz - cz) * (vz - cz))
				if d < ROAD_BLEND:
					var w := 1.0 - clampf((d - ROAD_HALF) / (ROAD_BLEND - ROAD_HALF), 0.0, 1.0)
					var idx := j * nx + i
					if w > road_w[idx]:
						road_w[idx] = w
						road_h[idx] = rh

	var hmap := PackedFloat32Array()
	hmap.resize(n_verts)
	for j in range(GRID_Z + 1):
		for i in range(GRID_X + 1):
			var idx := j * nx + i
			var x := (float(i) / GRID_X) * WORLD_W - WORLD_W * 0.5
			var z := (float(j) / GRID_Z) * WORLD_D - WORLD_D * 0.5
			var h: float = base_h[idx]
			if river_w[idx] > 0.0:
				h -= RIVER_DEPTH * river_w[idx]
			if flat_w[idx] > 0.0:
				h = lerpf(h, flat_h[idx], flat_w[idx])
			if road_w[idx] > 0.0:
				h = lerpf(h, road_h[idx], road_w[idx])
			var nmask := 1.0
			nmask = minf(nmask, 1.0 - flat_w[idx])
			nmask = minf(nmask, 1.0 - road_w[idx])
			nmask = minf(nmask, 1.0 - river_w[idx])
			var sdf := _island_sdf(x, z)
			if sdf < -18.0 and nmask > 0.0:
				var n := (_noise.get_noise_2d(x, z) + _noise.get_noise_2d(x * 2.8 + 50.0, z * 2.8) * 0.35) * 0.9
				h += n * nmask
			hmap[idx] = h

	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	normals.resize(n_verts)
	colors.resize(n_verts)
	var cell_x := WORLD_W / float(GRID_X)
	var cell_z := WORLD_D / float(GRID_Z)
	for j in range(GRID_Z + 1):
		for i in range(GRID_X + 1):
			var idx := j * nx + i
			var hx1: float = hmap[j * nx + mini(i + 1, GRID_X)]
			var hx0: float = hmap[j * nx + maxi(i - 1, 0)]
			var hz1: float = hmap[mini(j + 1, GRID_Z) * nx + i]
			var hz0: float = hmap[maxi(j - 1, 0) * nx + i]
			var dx := (hx1 - hx0) / (2.0 * cell_x)
			var dz := (hz1 - hz0) / (2.0 * cell_z)
			normals[idx] = Vector3(-dx, 1.0, -dz).normalized()
			var h: float = hmap[idx]
			var slope := sqrt(dx * dx + dz * dz)
			var x := (float(i) / GRID_X) * WORLD_W - WORLD_W * 0.5
			var z := (float(j) / GRID_Z) * WORLD_D - WORLD_D * 0.5
			var cliff := _cliff_mask(x, z)
			var sdf := _island_sdf(x, z)

			var c: Color
			if h < SEA_LEVEL - 0.15:
				# Laut: tosca dangkal -> biru tua
				var depth := -h
				if depth < 3.2:
					var t := clampf((depth - 0.15) / 3.05, 0.0, 1.0)
					c = C_SHALLOW.lerp(C_SEABED, t)
				else:
					var t2 := clampf((depth - 3.2) / (SEA_DEPTH - 3.2), 0.0, 1.0)
					c = C_SEABED.lerp(C_SEA_DEEP, t2)
			elif h < 1.3 + cliff * 2.0 and cliff < 0.45:
				c = C_SAND
			elif cliff > 0.45 and sdf > -22.0:
				c = C_ROCK
			elif slope > 0.48:
				c = C_ROCK
			elif h > 42.0:
				c = C_SNOW.lerp(C_ROCK, clampf((62.0 - h) / 20.0, 0.0, 1.0))
			elif road_w[idx] > 0.5:
				c = C_DIRT
			elif flat_w[idx] > 0.5:
				c = C_GRASS_FLAT
			else:
				# Cek cekungan danau NW & kolam timur
				var d_lake := Vector2(x + 220.0, z + 118.0).length()
				var d_pond := Vector2(x - 205.0, z + 8.0).length()
				if (d_lake < 34.0 and h < 3.2) or (d_pond < 16.0 and h < 5.8):
					c = C_LAKE
				else:
					var t := _noise.get_noise_2d(x * 0.45 + 500.0, z * 0.45) * 0.5 + 0.5
					c = C_GRASS_LUSH.lerp(C_GRASS_LIGHT, t * 0.65)
			colors[idx] = c

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for idx in range(n_verts):
		var vi := idx % nx
		var vj := idx / nx
		var vx := (float(vi) / GRID_X) * WORLD_W - WORLD_W * 0.5
		var vz := (float(vj) / GRID_Z) * WORLD_D - WORLD_D * 0.5
		var uv := Vector2(float(vi) / GRID_X, float(vj) / GRID_Z)
		var uv2 := Vector2(float(vi), float(vj)) / LIGHTMAP_TEXEL
		st.set_color(colors[idx])
		st.set_uv(uv)
		st.set_uv2(uv2)
		st.set_normal(normals[idx])
		st.set_smooth_group(0)
		st.add_vertex(Vector3(vx, hmap[idx], vz))
	for j in range(GRID_Z):
		for i in range(GRID_X):
			var a := j * nx + i
			var b := a + 1
			var c := a + nx
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	st.generate_tangents()
	var mesh := st.commit()
	if mesh == null:
		push_error("[Greenhollow] commit() gagal")
		return null
	return mesh
