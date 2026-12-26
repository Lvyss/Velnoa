@tool
extends EditorScript
# RoadsBuilder.gd (Opsi A: Unified 128x128m Chunk + Splatmap Mask + Height-Blend)
# Output:
#   - roads_mask.png (1024x1024 RGBA: R=dirt, G=cobble, B=wear/track)
#   - roads.res      (128x128m grid mesh, 1 surface, 0 self-overlapping)
#   - Roads.tscn     (Node3D + RoadsMesh dengan roads_mat.tres)

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Roads/"
const MASK_PATH := OUT_DIR + "roads_mask.png"
const SCENE_PATH := OUT_DIR + "Roads.tscn"
const MAT_PATH := OUT_DIR + "roads_mat.tres"

# ---------------- CHUNK & MASK CONFIG ----------------
const CHUNK_SIZE := 128.0                      # total area -64..+64 m
const CHUNK_HALF := CHUNK_SIZE * 0.5
const CHUNK_DIVS := 4                          # 4x4 sub-chunks (32x32 m) untuk frustum & light culling
const SUB_GRID := 32                           # 1x1 m per quad -> presisi ketat hanya di jalan (minim discard overdraw!)
const MASK_SIZE := 1024                        # 12.5 cm per piksel
const BASE_Y := 0.035                          # 3,5 cm di atas terrain utama -> 0 Z-fighting dari semua jarak

# ---------------- LAYOUT CONFIG ----------------
const SEED := 1337
const STEP := 0.8
const EXIT_LEN := 18.0                         # memudar mulus menyambung ke jalan tanah GreenhollowTerrain

const PLAZA := Vector2(0.0, 4.6)
const GUILD_DOOR := Vector2(-7.6, -10.5)
const INN_DOOR := Vector2(14.2, -9.5)

const RING_OUT := 8.6
const PLAZA_SOFT := 1.1
const STUB_FADE := 6.0
const COBBLE_SOFT := 1.15
const FRAME_PAD := 1.8
const DIRT_SOFT := 4.8
const DIRT_WOBBLE := 0.55
const ROAD_WOBBLE := 0.16
const PATCH_COUNT := 0

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _wall := PackedVector2Array()

var _buf_r := PackedFloat32Array()             # Dirt
var _buf_g := PackedFloat32Array()             # Cobble
var _buf_b := PackedFloat32Array()             # Wear / track darkening


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	_noise.seed = SEED
	_noise.frequency = 0.08
	_rng.seed = SEED
	_wall = PackedVector2Array([
		Vector2(-22, -33), Vector2(22, -33), Vector2(44, -11), Vector2(46, 6),
		Vector2(22, 33), Vector2(-22, 33), Vector2(-46, 6), Vector2(-44, -11)
	])

	var cnt := MASK_SIZE * MASK_SIZE
	_buf_r.resize(cnt)
	_buf_r.fill(0.0)
	_buf_g.resize(cnt)
	_buf_g.fill(0.0)
	_buf_b.resize(cnt)
	_buf_b.fill(0.0)

	_build_dirt()
	_build_patches()
	_build_cobble()
	_apply_organic_warp()
	_save_mask()

	var mat := _load_or_update_mat()
	_build_scene(mat)
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		Engine.get_singleton("EditorInterface").get_resource_filesystem().scan()
	print("RoadsBuilder selesai (%d ms) -> %s + %s (4x4 chunks)" % [Time.get_ticks_msec() - t0, MASK_PATH, SCENE_PATH])


# ---------------- COORDINATE HELPERS ----------------
func _world_to_px(w: Vector2) -> Vector2:
	return Vector2(
		(w.x + CHUNK_HALF) / CHUNK_SIZE * float(MASK_SIZE),
		(w.y + CHUNK_HALF) / CHUNK_SIZE * float(MASK_SIZE)
	)


func _px_to_world(px: int, py: int) -> Vector2:
	return Vector2(
		(float(px) + 0.5) / float(MASK_SIZE) * CHUNK_SIZE - CHUNK_HALF,
		(float(py) + 0.5) / float(MASK_SIZE) * CHUNK_SIZE - CHUNK_HALF
	)


func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		s += p[i].x * q.y - q.x * p[i].y
	return absf(s) * 0.5


func _grow(poly: PackedVector2Array, delta: float) -> PackedVector2Array:
	var orig := _area(poly)
	var rev := PackedVector2Array()
	for i in range(poly.size() - 1, -1, -1):
		rev.append(poly[i])
	for src in [poly, rev]:
		var res := Geometry2D.offset_polygon(src, delta, Geometry2D.JOIN_MITER)
		var best := PackedVector2Array()
		var best_area := 0.0
		for p in res:
			var a := _area(p)
			if a > best_area:
				best_area = a
				best = p
		if best.size() >= 3:
			if (delta > 0.0 and best_area > orig) or (delta < 0.0 and best_area < orig):
				return best
	return poly


func _ext(a: Vector2, b: Vector2, d: float) -> Vector2:
	return b + (b - a).normalized() * d


func _pv(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in arr:
		out.append(q)
	return out


func _resample(pts: PackedVector2Array) -> PackedVector2Array:
	var n := pts.size()
	var dense := PackedVector2Array()
	for i in n - 1:
		var p0 := pts[maxi(i - 1, 0)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(i + 2, n - 1)]
		for s in 16:
			dense.append(p1.cubic_interpolate(p2, p0, p3, float(s) / 16.0))
	dense.append(pts[n - 1])
	var cum := PackedFloat32Array([0.0])
	for i in range(1, dense.size()):
		cum.append(cum[i - 1] + dense[i].distance_to(dense[i - 1]))
	var total := cum[cum.size() - 1]
	var count := maxi(2, int(ceil(total / STEP)) + 1)
	var out := PackedVector2Array()
	var j := 1
	for c in count:
		var d := total * float(c) / float(count - 1)
		while j < dense.size() - 1 and cum[j] < d:
			j += 1
		var seglen := cum[j] - cum[j - 1]
		var t := 0.0 if seglen <= 0.0 else (d - cum[j - 1]) / seglen
		out.append(dense[j - 1].lerp(dense[j], t))
	return out


# ---------------- RASTERIZERS TO MASK ----------------
func _paint_strip(pts: PackedVector2Array, width: float, channel: int, soft: float, wobble: float, head: float = 0.0, tail: float = 0.0, width_end: float = -1.0, wear: float = 0.0, max_strength: float = 1.0) -> void:
	var path := _resample(pts)
	var n := path.size()
	if n < 2:
		return

	var total := 0.0
	var cum := PackedFloat32Array([0.0])
	var halfs := PackedFloat32Array()
	for i in range(1, n):
		total += path[i].distance_to(path[i - 1])
		cum.append(total)

	for i in n:
		var base_w := width
		if width_end > 0.0:
			base_w = lerpf(width, width_end, cum[i] / maxf(total, 0.001))
		var n_macro := _noise.get_noise_2d(path[i].x * 0.28 + 3.0, path[i].y * 0.28)
		var n_micro := _noise.get_noise_2d(path[i].x * 0.9 + 11.0, path[i].y * 0.9)
		var w := base_w * (1.0 + wobble * (0.65 * n_macro + 0.35 * n_micro))
		halfs.append(maxf(0.4, w * 0.5))

	var px_per_m := float(MASK_SIZE) / CHUNK_SIZE
	for i in n - 1:
		var a := path[i]
		var b := path[i + 1]
		var ab := b - a
		var ab_len2 := ab.length_squared()
		if ab_len2 < 1e-6:
			continue

		var max_r := maxf(halfs[i], halfs[i + 1]) + soft
		var min_w := Vector2(minf(a.x, b.x) - max_r, minf(a.y, b.y) - max_r)
		var max_w := Vector2(maxf(a.x, b.x) + max_r, maxf(a.y, b.y) + max_r)
		var pmin := _world_to_px(min_w)
		var pmax := _world_to_px(max_w)
		var x0 := clampi(int(floor(pmin.x)), 0, MASK_SIZE - 1)
		var x1 := clampi(int(ceil(pmax.x)), 0, MASK_SIZE - 1)
		var y0 := clampi(int(floor(pmin.y)), 0, MASK_SIZE - 1)
		var y1 := clampi(int(ceil(pmax.y)), 0, MASK_SIZE - 1)

		for py in range(y0, y1 + 1):
			var row_idx := py * MASK_SIZE
			for px in range(x0, x1 + 1):
				var p := _px_to_world(px, py)
				var t := clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
				var proj := a + ab * t
				var dist_lat := p.distance_to(proj)
				var half := lerpf(halfs[i], halfs[i + 1], t)
				var inner := maxf(half - soft * 0.35, 0.0)
				var outer := half + soft * 0.65
				if dist_lat >= outer:
					continue

				var alpha := 1.0 - smoothstep(inner, outer, dist_lat)
				var d_along := lerpf(cum[i], cum[i + 1], t)
				var fade := 1.0
				if tail > 0.0:
					fade = minf(fade, clampf((total - d_along) / tail, 0.0, 1.0))
				if head > 0.0:
					fade = minf(fade, clampf(d_along / head, 0.0, 1.0))
				var val := alpha * fade * max_strength
				if channel == 1:
					# Jalan batu cabang: acak alami berjarak-jarak (stepping stones di pinggir & ujung, tanah menyela di tepi!)
					var n_wear := _noise.get_noise_2d(p.x * 0.55 + 41.0, p.y * 0.55 - 17.0)
					var n_patch := _noise.get_noise_2d(p.x * 0.24 - 19.0, p.y * 0.24 + 31.0)
					var edge_break := smoothstep(0.0, 0.72, alpha)
					val = clampf(edge_break * fade * max_strength * (0.64 + 0.36 * n_wear + 0.24 * n_patch), 0.0, 0.80)
				var idx := row_idx + px
				if channel == 0:
					if val > _buf_r[idx]:
						_buf_r[idx] = val
					if wear > 0.0:
						var wv := (1.0 - smoothstep(0.0, maxf(half * 0.55, 0.4), dist_lat)) * fade * wear
						if wv > _buf_b[idx]:
							_buf_b[idx] = wv
				else:
					if val > _buf_g[idx]:
						_buf_g[idx] = val
				var _unused := px_per_m


func _paint_blob(c: Vector2, r: float, strength: float = 0.85) -> void:
	var max_r := r * 1.45
	var pmin := _world_to_px(c - Vector2(max_r, max_r))
	var pmax := _world_to_px(c + Vector2(max_r, max_r))
	var x0 := clampi(int(floor(pmin.x)), 0, MASK_SIZE - 1)
	var x1 := clampi(int(ceil(pmax.x)), 0, MASK_SIZE - 1)
	var y0 := clampi(int(floor(pmin.y)), 0, MASK_SIZE - 1)
	var y1 := clampi(int(ceil(pmax.y)), 0, MASK_SIZE - 1)
	for py in range(y0, y1 + 1):
		var row_idx := py * MASK_SIZE
		for px in range(x0, x1 + 1):
			var p := _px_to_world(px, py)
			var d := p - c
			var dist := d.length()
			if dist >= max_r:
				continue
			var n := _noise.get_noise_2d(p.x * 0.8 + c.x, p.y * 0.8 + c.y)
			var rr := r * (1.0 + 0.35 * n)
			var val := (1.0 - smoothstep(rr * 0.35, rr, dist)) * strength
			var idx := row_idx + px
			if val > _buf_r[idx]:
				_buf_r[idx] = val


func _paint_plaza() -> void:
	var max_r := RING_OUT + PLAZA_SOFT + 2.8
	var pmin := _world_to_px(PLAZA - Vector2(max_r, max_r))
	var pmax := _world_to_px(PLAZA + Vector2(max_r, max_r))
	var x0 := clampi(int(floor(pmin.x)), 0, MASK_SIZE - 1)
	var x1 := clampi(int(ceil(pmax.x)), 0, MASK_SIZE - 1)
	var y0 := clampi(int(floor(pmin.y)), 0, MASK_SIZE - 1)
	var y1 := clampi(int(ceil(pmax.y)), 0, MASK_SIZE - 1)
	for py in range(y0, y1 + 1):
		var row_idx := py * MASK_SIZE
		for px in range(x0, x1 + 1):
			var p := _px_to_world(px, py)
			var dist := p.distance_to(PLAZA)
			if dist >= max_r:
				continue
			var dir := (p - PLAZA).normalized()
			var r_cob := RING_OUT + 0.25 * _noise.get_noise_2d(dir.x * 7.0, dir.y * 7.0)
			# Dalam plaza solid (1.0), tepi paling luar turun halus agar beberapa batu luar bersentuhan dengan tanah
			var val_c := 1.0 - smoothstep(r_cob - 0.85, r_cob + PLAZA_SOFT * 0.45, dist)
			var val_d := 1.0 - smoothstep(r_cob - 0.2, r_cob + 2.6, dist)
			var idx := row_idx + px
			if val_c > _buf_g[idx]:
				_buf_g[idx] = val_c
			if val_d > _buf_r[idx]:
				_buf_r[idx] = val_d


# ---------------- DATA JALAN (PERSIS REFERENSI ELDERBROOK) ----------------
func _roads() -> Array:
	return [
		# Selatan ke GateMain (jalur cobble utama, pinggir berbatu lepas & memudar alami)
		{"pts": [Vector2(0, 10.2), Vector2(-0.5, 16.5), Vector2(0.3, 24.0), Vector2(0.0, 33.0), Vector2(0.2, 43.0)],
			"w": 3.0, "w_end": 3.8, "head": 0.0, "tail": 7.5, "wobble": 0.28},
		# Aksen cobble pendek barat (memudar jadi batu-batu lepas ke arah Blacksmith)
		{"pts": [Vector2(-9.6, 4.8), Vector2(-13.8, 5.1), Vector2(-18.5, 4.6)],
			"w": 2.3, "w_end": 1.8, "head": 1.8, "tail": 6.5, "wobble": 0.26, "frame": 4.8},
		# Aksen cobble pendek timur (memudar jadi batu-batu lepas ke arah Food Stall)
		{"pts": [Vector2(9.6, 4.8), Vector2(13.6, 4.9), Vector2(18.0, 4.4)],
			"w": 2.3, "w_end": 1.8, "head": 1.8, "tail": 6.5, "wobble": 0.26, "frame": 4.8},
		# Lengan cobble pendek ke pintu Guild (ada celah tanah halus dari plaza, tidak menyatu kaku!)
		{"pts": [Vector2(-5.4, -2.6), Vector2(-6.8, -5.6), Vector2(-8.0, -9.2)],
			"w": 2.4, "w_end": 3.0, "head": 2.2, "tail": 3.2, "wobble": 0.24, "frame": 4.6},
		# Lengan cobble pendek ke pintu Inn (ada celah tanah halus dari plaza, tidak menyatu kaku!)
		{"pts": [Vector2(6.2, -2.0), Vector2(9.2, -4.8), Vector2(12.2, -7.4)],
			"w": 2.3, "w_end": 2.8, "head": 2.2, "tail": 3.2, "wobble": 0.24, "frame": 4.6},
	]


func _build_dirt() -> void:
	var gate_river := Vector2(37.41, -17.59)
	var gate_forest := Vector2(-31.91, -23.09)
	var gate_farm := Vector2(-35.15, 18.20)

	var paths: Array = []

	# 1. Jalur tanah Barat Laut -> GateForest (melebar organik & berkelok lembut)
	paths.append({"pts": [Vector2(-15.0, 4.8), Vector2(-21.0, 1.5), Vector2(-24.8, -5.5),
		Vector2(-28.4, -14.0), gate_forest, Vector2(-39.5, -30.7), Vector2(-46.0, -37.2)],
		"w": 4.4, "tail": 11.0, "wear": 0.55})

	# 2. Jalur tanah Barat Daya -> GateFarm (melebar organik menyatu ke luar kota)
	paths.append({"pts": [Vector2(-15.0, 5.0), Vector2(-23.0, 8.2), Vector2(-30.0, 12.6),
		gate_farm, Vector2(-48.0, 28.3), Vector2(-60.0, 30.8)],
		"w": 4.8, "tail": 14.0, "wear": 0.65})

	# 3. Jalur tanah Timur Laut -> GateRiver (melebar di halaman timur & menyusur ke jembatan)
	paths.append({"pts": [Vector2(14.5, 4.6), Vector2(20.5, 1.8), Vector2(26.2, -5.2),
		Vector2(32.0, -12.4), gate_river, Vector2(48.0, -28.2), Vector2(58.5, -42.5)],
		"w": 4.8, "tail": 14.0, "wear": 0.60})

	# 4. Jalur tanah Utara organik di antara Guild & Inn (melebar & memudar alami seperti referensi)
	paths.append({"pts": [Vector2(-1.0, -2.5), Vector2(-3.5, -8.5), Vector2(-7.8, -13.0), Vector2(-12.5, -15.5)],
		"w": 5.2, "tail": 7.5, "wear": 0.45})
	paths.append({"pts": [Vector2(1.5, -2.5), Vector2(3.2, -9.5), Vector2(1.2, -17.0), Vector2(-2.0, -23.5)],
		"w": 4.8, "tail": 8.0, "wear": 0.45})
	paths.append({"pts": [Vector2(4.5, -1.5), Vector2(10.5, -6.5), Vector2(16.5, -11.5), Vector2(22.0, -14.5)],
		"w": 5.2, "tail": 7.0, "wear": 0.48})

	# 5. Halaman tanah melebar ke Food Stall (Timur) & persimpangan
	paths.append({"pts": [Vector2(15.5, 4.6), Vector2(20.0, 9.2), Vector2(23.0, 13.5)],
		"w": 4.4, "tail": 4.5, "wear": 0.45})

	# 6. Jalur tanah lanjut keluar GateMain selatan
	paths.append({"pts": [Vector2(0.0, 33.0), Vector2(0.2, 46.0), Vector2(1.2, 58.0)],
		"w": 5.4, "tail": 14.0, "wear": 0.68})

	for d in paths:
		_paint_strip(_pv(d["pts"]), float(d["w"]), 0, DIRT_SOFT, DIRT_WOBBLE,
			0.0, float(d.get("tail", 0.0)), -1.0, float(d.get("wear", 0.4)), 0.86)

	# Area halaman tanah organik merata di pelataran (persimpangan, depan Guild/Inn/Blacksmith/Food Stall)
	for b in [
		[Vector2(-10.5, -11.5), 7.5, 0.72], # pelataran Guild
		[Vector2(13.5, -9.5),   7.8, 0.72], # pelataran Inn
		[Vector2(-21.5, 3.2),   7.2, 0.76], # pelataran Blacksmith
		[Vector2(20.5, 4.8),    7.0, 0.74], # pelataran Food Stall / persimpangan timur
		[Vector2(1.5, -11.0),   6.5, 0.62], # tanah tengah utara
		[Vector2(-14.0, -2.5),  5.8, 0.56], # bercak pelataran barat laut
		[Vector2(12.0, 1.5),    5.6, 0.54], # bercak pelataran timur
	]:
		_paint_blob(b[0], float(b[1]), float(b[2]))

	# Bingkai tanah halus di bawah jalan bata
	for r in _roads():
		var w: float = r["w"]
		var frame_w: float = r.get("frame", w + FRAME_PAD * 2.0)
		var frame_end := -1.0
		if float(r["w_end"]) > 0.0:
			frame_end = float(r["w_end"]) + FRAME_PAD * 1.8
		_paint_strip(_pv(r["pts"]), frame_w, 0, DIRT_SOFT, DIRT_WOBBLE, 0.0, 0.0, frame_end, 0.25, 0.85)


func _build_patches() -> void:
	var inside := _grow(_wall, -3.0)
	var placed := 0
	var tries := 0
	while placed < PATCH_COUNT and tries < 700:
		tries += 1
		var p := Vector2(_rng.randf_range(-44, 44), _rng.randf_range(-31, 31))
		if p.distance_to(PLAZA) < RING_OUT + 2.6:
			continue
		if not Geometry2D.is_point_in_polygon(p, inside):
			continue
		_paint_blob(p, _rng.randf_range(0.8, 3.2), _rng.randf_range(0.32, 0.82))
		placed += 1

	# Bercak tanah di luar tembok dihapus agar area luar 100% dikendalikan GreenhollowTerrain


func _build_cobble() -> void:
	for r in _roads():
		_paint_strip(_pv(r["pts"]), float(r["w"]) + 0.4, 1, COBBLE_SOFT * 1.45, float(r["wobble"]),
			float(r.get("head", 0.0)), float(r["tail"]), float(r["w_end"]), 0.0, 0.58)
	_paint_plaza()


func _apply_organic_warp() -> void:
	# Domain warping 2-skala pada channel Dirt (_buf_r) supaya tepi jalan & pelataran 100% organik alami (0 bentuk pipa/bulatan!)
	var src_r := _buf_r.duplicate()
	var n_big := FastNoiseLite.new()
	n_big.seed = SEED + 701
	n_big.frequency = 0.012
	n_big.fractal_octaves = 3
	var n_small := FastNoiseLite.new()
	n_small.seed = SEED + 919
	n_small.frequency = 0.045
	n_small.fractal_octaves = 2

	for py in MASK_SIZE:
		var row := py * MASK_SIZE
		for px in MASK_SIZE:
			var idx := row + px
			var wx := n_big.get_noise_2d(float(px), float(py)) * 22.0 + n_small.get_noise_2d(float(px), float(py)) * 7.5
			var wy := n_big.get_noise_2d(float(px) + 137.0, float(py) - 89.0) * 22.0 + n_small.get_noise_2d(float(px) + 53.0, float(py) + 41.0) * 7.5
			var sx := clampi(int(round(float(px) + wx)), 0, MASK_SIZE - 1)
			var sy := clampi(int(round(float(py) + wy)), 0, MASK_SIZE - 1)
			var v := src_r[sy * MASK_SIZE + sx]
			# Pastikan area di bawah cobble tetap solid
			if _buf_g[idx] > 0.15:
				v = maxf(v, minf(1.0, _buf_g[idx] * 1.25))
			_buf_r[idx] = v


# ---------------- SAVE MASK, MESH & SCENE ----------------
func _save_mask() -> void:
	var bytes := PackedByteArray()
	bytes.resize(MASK_SIZE * MASK_SIZE * 4)
	for i in MASK_SIZE * MASK_SIZE:
		bytes[i * 4] = int(clampf(_buf_r[i], 0.0, 1.0) * 255.0 + 0.5)
		bytes[i * 4 + 1] = int(clampf(_buf_g[i], 0.0, 1.0) * 255.0 + 0.5)
		bytes[i * 4 + 2] = int(clampf(_buf_b[i], 0.0, 1.0) * 255.0 + 0.5)
		bytes[i * 4 + 3] = 255
	var img := Image.create_from_data(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_RGBA8, bytes)
	img.save_png(ProjectSettings.globalize_path(MASK_PATH))


func _quad_has_road(u0: float, v0: float, u1: float, v1: float) -> bool:
	# Skip quad yang 100% berada di dalam lubang rumput tengah plaza (radius < 2.02 m)
	var wx0 := (u0 - 0.5) * CHUNK_SIZE
	var wx1 := (u1 - 0.5) * CHUNK_SIZE
	var wz0 := (v0 - 0.5) * CHUNK_SIZE
	var wz1 := (v1 - 0.5) * CHUNK_SIZE
	var d_max2 := 0.0
	for c in [Vector2(wx0, wz0), Vector2(wx1, wz0), Vector2(wx1, wz1), Vector2(wx0, wz1)]:
		d_max2 = maxf(d_max2, c.distance_squared_to(PLAZA))
	if d_max2 < 1.98 * 1.98:
		return false

	# Margin 2 px cukup agar pinggiran jalan tidak terpotong sambil memangkas area rumput kosong
	var x0 := clampi(int(floor(u0 * float(MASK_SIZE))) - 2, 0, MASK_SIZE - 1)
	var x1 := clampi(int(ceil(u1 * float(MASK_SIZE))) + 2, 0, MASK_SIZE - 1)
	var y0 := clampi(int(floor(v0 * float(MASK_SIZE))) - 2, 0, MASK_SIZE - 1)
	var y1 := clampi(int(ceil(v1 * float(MASK_SIZE))) + 2, 0, MASK_SIZE - 1)
	for py in range(y0, y1 + 1):
		var row := py * MASK_SIZE
		for px in range(x0, x1 + 1):
			var idx := row + px
			if _buf_r[idx] > 0.015 or _buf_g[idx] > 0.015:
				return true
	return false


func _build_subchunk_mesh(cx: int, cz: int) -> ArrayMesh:
	var sub_size := CHUNK_SIZE / float(CHUNK_DIVS)
	var sub_half := sub_size * 0.5
	var step := sub_size / float(SUB_GRID)
	var u_base := float(cx) / float(CHUNK_DIVS)
	var v_base := float(cz) / float(CHUNK_DIVS)
	var uv_span := 1.0 / float(CHUNK_DIVS)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads_added := 0
	for gz in SUB_GRID:
		for gx in SUB_GRID:
			var u0 := u_base + (float(gx) / float(SUB_GRID)) * uv_span
			var u1 := u_base + (float(gx + 1) / float(SUB_GRID)) * uv_span
			var v0 := v_base + (float(gz) / float(SUB_GRID)) * uv_span
			var v1 := v_base + (float(gz + 1) / float(SUB_GRID)) * uv_span
			if not _quad_has_road(u0, v0, u1, v1):
				continue

			var x0 := -sub_half + float(gx) * step
			var x1 := x0 + step
			var z0 := -sub_half + float(gz) * step
			var z1 := z0 + step

			var a := [Vector3(x0, BASE_Y, z0), Vector2(u0, v0)]
			var b := [Vector3(x1, BASE_Y, z0), Vector2(u1, v0)]
			var c := [Vector3(x1, BASE_Y, z1), Vector2(u1, v1)]
			var d := [Vector3(x0, BASE_Y, z1), Vector2(u0, v1)]

			for v in [a, b, c, a, c, d]:
				st.set_normal(Vector3.UP)
				st.set_uv(v[1])
				st.add_vertex(v[0])
			quads_added += 1
	if quads_added == 0:
		return null
	st.generate_tangents()
	return st.commit()


func _load_or_update_mat() -> Material:
	if ResourceLoader.exists(MAT_PATH):
		var m := ResourceLoader.load(MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as ShaderMaterial
		if m != null:
			if ResourceLoader.exists(MASK_PATH):
				var mask_tex := ResourceLoader.load(MASK_PATH, "", ResourceLoader.CACHE_MODE_REPLACE)
				m.set_shader_parameter("mask_tex", mask_tex)
			var lut_path := "res://scenes/Valtheria/Greenhollow/Terrain/textures/terrain_noise_lut.png"
			if ResourceLoader.exists(lut_path):
				var lut_tex := ResourceLoader.load(lut_path, "", ResourceLoader.CACHE_MODE_REPLACE)
				m.set_shader_parameter("noise_lut", lut_tex)
			ResourceSaver.save(m, MAT_PATH)
			return m
	push_warning("Material belum ada: %s. Jalankan roads_generator_textures.gd dulu." % MAT_PATH)
	var f := StandardMaterial3D.new()
	f.albedo_color = Color(0.36, 0.49, 0.19)
	return f


func _build_scene(mat: Material) -> void:
	var root := Node3D.new()
	root.name = "Roads"

	var sub_size := CHUNK_SIZE / float(CHUNK_DIVS)
	var sub_half := sub_size * 0.5
	for cz in CHUNK_DIVS:
		for cx in CHUNK_DIVS:
			var mesh := _build_subchunk_mesh(cx, cz)
			if mesh == null:
				continue
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cz]
			mi.mesh = mesh
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 185.0
			mi.position = Vector3(
				-CHUNK_HALF + sub_half + float(cx) * sub_size,
				0.0,
				-CHUNK_HALF + sub_half + float(cz) * sub_size
			)
			root.add_child(mi)
			mi.owner = root

	var ps := PackedScene.new()
	ps.pack(root)
	var err := ResourceSaver.save(ps, SCENE_PATH)
	if err != OK:
		push_error("Gagal simpan scene: %s" % err)
	root.free()
